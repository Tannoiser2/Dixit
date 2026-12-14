class_name IA
extends RefCounted
## I giocatori IA di Dixit.
##
## L'IA «vede» le carte grazie a impronte numeriche calcolate in anticipo con un modello che lega immagini e
## parole in italiano (SigLIP 2 multilingue, vedi tools/impronte.py): ogni carta e ogni parola del vocabolario
## è un vettore, e quanto una parola «sta bene» con una carta è il prodotto scalare dei due vettori.
##
## Strategie (dai consigli dei giocatori esperti raccolti in rete):
## - Narratore: l'indizio non deve essere né troppo descrittivo né troppo oscuro; per ogni carta sono già stati
##   calcolati gli indizi con la miglior speranza di punti (simulando migliaia di tavoli), e l'IA sceglie la
##   coppia carta/indizio migliore della sua mano, secondo il suo carattere (più poetico o più letterale).
## - Esca: si cala la carta della propria mano più vicina all'indizio, per attirare i voti degli altri.
## - Voto: si vota la carta più vicina all'indizio, ma tenendo conto di come gioca il Narratore: se di solito
##   lo trovano tutti è letterale, se non lo trova nessuno è ermetico, e allora la carta «ovvia» è sospetta.
## - Con il doppio voto di Odyssey si usa il secondo voto solo se due carte sono quasi alla pari.

const DATI := "res://assets/dati/"

static var _pronto := false
static var dim := 0
static var carte_v := PackedFloat32Array()   # n_carte * dim
static var parole: Dictionary = {}            # parola -> indice
static var parole_v := PackedFloat32Array()  # n_parole * dim
static var indizi: Array = []                 # per carta: [[indizio, valore, prob], ...]
static var media_c := PackedFloat32Array()    # vettore medio delle carte (per normalizzare)
const VUOTE := ["il", "lo", "la", "i", "gli", "le", "un", "uno", "una", "di", "a", "da", "in", "con", "su", "per",
	"tra", "fra", "e", "o", "ma", "che", "del", "della", "dei", "delle", "dello", "degli", "al", "alla", "ai",
	"alle", "allo", "agli", "nel", "nella", "nei", "nelle", "nello", "negli", "sul", "sulla", "sui", "sulle",
	"non", "si", "mi", "ti", "ci", "vi", "è", "sono", "come", "quando", "più", "anche", "ne", "l", "d", "un'"]

static func carica() -> void:
	if _pronto:
		return
	_pronto = true
	var info = _json(DATI + "info.json")
	if not info is Dictionary:
		push_warning("IA: impronte mancanti, l'IA gioca a caso")
		return
	dim = int(info.dim)
	carte_v = _vettori(DATI + "carte.bin", float(info.scala_carte))
	parole_v = _vettori(DATI + "parole.bin", float(info.scala_parole))
	var pl = _json(DATI + "parole.json")
	if pl is Array:
		for i in pl.size():
			parole[str(pl[i])] = i
	var ii = _json(DATI + "indizi.json")
	if ii is Array:
		indizi = ii
	media_c = PackedFloat32Array()
	media_c.resize(dim)
	var n := carte_v.size() / maxi(1, dim)
	for k in n:
		for d in dim:
			media_c[d] += carte_v[k * dim + d] / n

static func attiva() -> bool:
	carica()
	return dim > 0

static func _json(p: String):
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		return null
	return JSON.parse_string(f.get_as_text())

static func _vettori(p: String, sc: float) -> PackedFloat32Array:
	var f := FileAccess.open(p, FileAccess.READ)
	var r := PackedFloat32Array()
	if f == null:
		return r
	var b := f.get_buffer(f.get_length())
	r.resize(b.size())
	for i in b.size():
		var x := b[i]
		r[i] = float(x - 256 if x > 127 else x) / sc
	return r

# ------------------------------------------------------------------ dal testo al vettore
static func _pulisci(t: String) -> PackedStringArray:
	t = t.to_lower()
	for ch in [",", ".", ";", ":", "!", "?", "«", "»", "\"", "(", ")", "-", "…", "'", "’"]:
		t = t.replace(ch, " ")
	return t.split(" ", false)

## vettore dell'indizio: frase intera se è nel vocabolario, altrimenti media delle parole conosciute
## (con le parole sconosciute cercate per radice: «draghetti» -> «drago»)
static var _memoria: Dictionary = {}

static func vettore(indizio: String) -> PackedFloat32Array:
	if _memoria.has(indizio):
		return _memoria[indizio]
	var r := _vettore(indizio)
	if _memoria.size() > 64:
		_memoria.clear()
	_memoria[indizio] = r
	return r

static func _vettore(indizio: String) -> PackedFloat32Array:
	var v := PackedFloat32Array()
	if not attiva():
		return v
	v.resize(dim)
	var intera := indizio.strip_edges().to_lower()
	if parole.has(intera):
		return _in_deviazioni(_riga(parole_v, parole[intera]))
	var n := 0
	for w in _pulisci(indizio):
		if w in VUOTE or w.length() < 2:
			continue
		var k := _cerca(w)
		if k < 0:
			continue
		var r := _riga(parole_v, k)
		for d in dim:
			v[d] += r[d]
		n += 1
	if n == 0:
		v.resize(0)
		return v
	return _in_deviazioni(v)

## riscala il vettore perché i punteggi sulle carte siano in «deviazioni standard» (come nella simulazione)
static func _in_deviazioni(v: PackedFloat32Array) -> PackedFloat32Array:
	var n := carte_v.size() / dim
	var somma := 0.0
	var somma2 := 0.0
	for k in n:
		var x := 0.0
		var o := k * dim
		for d in dim:
			x += v[d] * carte_v[o + d]
		somma += x
		somma2 += x * x
	var media := somma / n
	var dev := sqrt(maxf(somma2 / n - media * media, 1e-9))
	for d in dim:
		v[d] /= dev
	return v

static func _cerca(w: String) -> int:
	if parole.has(w):
		return parole[w]
	# radice: si toglie la desinenza e si cerca la parola più frequente che comincia allo stesso modo
	for taglio in [1, 2, 3]:
		if w.length() - taglio < 4:
			break
		var rad := w.substr(0, w.length() - taglio)
		var migliore := -1
		for p in [rad + "o", rad + "a", rad + "e", rad + "i", rad + "are", rad + "ere", rad + "ire", rad]:
			if parole.has(p) and (migliore < 0 or parole[p] < migliore):
				migliore = parole[p]
		if migliore >= 0:
			return migliore
	return -1

static func _riga(a: PackedFloat32Array, k: int) -> PackedFloat32Array:
	return a.slice(k * dim, (k + 1) * dim)

## quanto la carta sta bene con l'indizio (prodotto scalare; le carte sono già centrate)
static func somiglianza(v: PackedFloat32Array, carta: int) -> float:
	if v.is_empty() or dim == 0 or (carta + 1) * dim > carte_v.size():
		return 0.0
	var s := 0.0
	var o := carta * dim
	for d in dim:
		s += v[d] * carte_v[o + d]
	return s

# ------------------------------------------------------------------ decisioni
## temperatura delle scelte: più il personaggio è attento, meno sbaglia per distrazione
static func _temp(pers: Dictionary) -> float:
	return lerpf(1.2, 0.4, float(pers.get("cura", 0.6)))

static func _scegli_pesata(valori: Array, temp: float, rng: RandomNumberGenerator) -> int:
	if valori.is_empty():
		return -1
	var mx: float = valori.max()
	var pesi: Array = []
	var tot := 0.0
	for x in valori:
		var p := exp((float(x) - mx) / maxf(temp, 1e-4))
		pesi.append(p)
		tot += p
	var r := rng.randf() * tot
	for i in pesi.size():
		r -= pesi[i]
		if r <= 0:
			return i
	return pesi.size() - 1

## il Narratore: sceglie carta e indizio. Ritorna {carta, indizio}
static func narra(mano: Array, pers: Dictionary, rng: RandomNumberGenerator, usati: Array = []) -> Dictionary:
	carica()
	var lett := float(pers.get("lett", 0.5))
	var cand: Array = []   # [valore, carta, indizio]
	for c in mano:
		c = int(c)
		if c < indizi.size() and indizi[c] is Array:
			for x in indizi[c]:
				if str(x[0]) in usati:
					continue
				# x = [indizio, punti attesi, probabilità che un giocatore attento la trovi, astrattezza 0-1,
				#      tipo: 0 parola comune, 1 parola evocativa, 2 frase/proverbio/titolo]
				# punti attesi: simulati contro giocatori attenti (né troppo facile né troppo difficile)
				# stile: il poetico preferisce parole evocative, astratte e citazioni; il letterale parole concrete
				var astr := float(x[3]) if x.size() > 3 else 0.5
				var tipo := int(x[4]) if x.size() > 4 else 0
				var val := float(x[1])
				val += (0.5 - lett) * 1.2 * (astr - 0.4)
				if tipo > 0:
					val += lerpf(0.35, -0.1, lett)
				if tipo == 2:
					val += 0.1   # una citazione ben scelta fa sempre effetto
				cand.append([val, c, str(x[0])])
	if cand.is_empty():
		var c: int = int(mano[rng.randi_range(0, mano.size() - 1)])
		var generici := ["Sogno", "Viaggio", "Mistero", "Nostalgia", "Attesa", "Libertà", "Segreto", "Coraggio"]
		return {"carta": c, "indizio": generici[rng.randi_range(0, generici.size() - 1)]}
	var vals: Array = []
	for x in cand:
		vals.append(x[0])
	var k := _scegli_pesata(vals, lerpf(0.45, 0.06, float(pers.get("cura", 0.6))), rng)
	var ind: String = cand[k][2]
	return {"carta": cand[k][1], "indizio": ind.substr(0, 1).to_upper() + ind.substr(1)}

## sceglie la carta (o le due carte a tre giocatori) da calare come esca
static func gioca(mano: Array, indizio: String, quante: int, pers: Dictionary, rng: RandomNumberGenerator) -> Array:
	var v := vettore(indizio)
	var resto := mano.duplicate()
	var r: Array = []
	for q in quante:
		var vals: Array = []
		for c in resto:
			vals.append(somiglianza(v, int(c)) if not v.is_empty() else rng.randf())
		var k := _scegli_pesata(vals, _temp(pers), rng)
		r.append(int(resto[k]))
		resto.remove_at(k)
	return r

## probabilità che ogni carta del tavolo sia quella del Narratore, dal punto di vista del giocatore
## stile = quota media di giocatori che trovano questo Narratore (0.5 se non si sa ancora)
static func probabilita(tavolo: Array, proprie: Array, indizio: String, stile: float, pers: Dictionary) -> Array:
	var v := vettore(indizio)
	var sims: Array = []
	for t in tavolo:
		sims.append(somiglianza(v, int(t.c)) if not v.is_empty() else 0.0)
	var ordinate: Array = []
	for k in sims.size():
		if not k in proprie:
			ordinate.append(sims[k])
	ordinate.sort()
	ordinate.reverse()
	var p: Array = []
	var tot := 0.0
	var t := _temp(pers)
	for k in sims.size():
		if k in proprie:
			p.append(0.0)
			continue
		var x: float = exp((sims[k] - (ordinate[0] if ordinate.size() else 0.0)) / t)
		# Narratore ermetico (lo trovano in pochi): la carta più ovvia è un po' meno probabile
		if stile < 0.35 and ordinate.size() > 1 and is_equal_approx(sims[k], ordinate[0]):
			x *= lerpf(0.6, 1.0, stile / 0.35)
		p.append(x)
		tot += x
	for k in p.size():
		p[k] = p[k] / tot if tot > 0 else 0.0
	return p

static func vota(tavolo: Array, proprie: Array, indizio: String, stile: float, voti_max: int, pers: Dictionary,
		rng: RandomNumberGenerator) -> Array:
	var p := probabilita(tavolo, proprie, indizio, stile, pers)
	var lib: Array = []
	for k in p.size():
		if not k in proprie:
			lib.append(k)
	if lib.is_empty():
		return []
	var vals: Array = []
	for k in lib:
		vals.append(log(maxf(p[k], 1e-6)))
	var i := _scegli_pesata(vals, 1.0, rng)
	var r: Array = [lib[i]]
	if voti_max >= 2:
		# il secondo voto rinuncia al punto in più del voto singolo: conviene solo se la seconda carta è quasi alla pari
		var seconda := -1
		for k in lib:
			if k != lib[i] and (seconda < 0 or p[k] > p[seconda]):
				seconda = k
		if seconda >= 0 and p[seconda] > 0.8 * p[lib[i]] and p[lib[i]] < 0.45:
			r.append(seconda)
	return r
