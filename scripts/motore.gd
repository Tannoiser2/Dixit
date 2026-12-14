class_name Motore
extends RefCounted
## Le regole di Dixit (edizione 2021), con la partita a 3 e il doppio voto di Odyssey da 7 giocatori in su.
## Lo stato è un dizionario semplice (si salva e si manda ai telefoni così com'è, in JSON).
##
## Fasi: "narratore" (il Narratore sceglie la carta e dice l'indizio), "carte" (gli altri scelgono la loro),
##       "voto" (tutti tranne il Narratore votano), "esito" (punteggio del turno), "fine".

var s: Dictionary = {}
var rng := RandomNumberGenerator.new()

## giocatori: [{nome, colore, tipo ("ia"/"tel"/"schermo"), pers (personaggio IA)}]
## opz: {mazzi: [id], traguardo: 30 (0 = fino alla fine del mazzo), odyssey: true/false}
func nuova(giocatori: Array, opz: Dictionary, seme: int = 0) -> void:
	if seme == 0:
		rng.randomize()
	else:
		rng.seed = seme
	var mazzo: Array = []
	for m in opz.get("mazzi", ["base"]):
		var p := Regole.primo_id(m)
		if p < 0:
			continue
		for mm in Regole.MAZZI:
			if mm.id == m:
				for i in mm.n:
					mazzo.append(p + i)
	_mescola(mazzo)
	var n := giocatori.size()
	var gs: Array = []
	for g in giocatori:
		var d: Dictionary = g.duplicate()
		d["punti"] = 0
		d["mano"] = []
		d["ultimi"] = 0
		gs.append(d)
	s = {
		"gioc": gs,
		"opz": {"mazzi": opz.get("mazzi", ["base"]), "traguardo": int(opz.get("traguardo", 30)),
			"odyssey": bool(opz.get("odyssey", true))},
		"pesca": mazzo, "scarti": [],
		"narr": rng.randi_range(0, n - 1),
		"turno": 1, "fase": "narratore",
		"indizio": "", "cn": -1,
		"giocate": {}, "tavolo": [], "voti": {}, "esito": {},
		"diario": [], "stat": {},
	}
	for g in s.gioc:
		for i in mano_piena():
			g.mano.append(_pesca())
	_diario("Inizia la partita: %d giocatori, %d carte nel mazzo." % [n, mazzo.size()])
	_diario("Primo Narratore: %s." % nome(s.narr))

func carica(d: Dictionary) -> void:
	s = d
	rng.randomize()

func n_gioc() -> int:
	return s.gioc.size()

func nome(i: int) -> String:
	return str(s.gioc[i].nome)

## carte in mano: 7 a tre giocatori, altrimenti 6
func mano_piena() -> int:
	return 7 if n_gioc() == 3 else 6

## quante carte cala ogni giocatore che non è il Narratore
func carte_da_giocare() -> int:
	return 2 if n_gioc() == 3 else 1

## voti per giocatore: 2 (il secondo facoltativo) da 7 giocatori in su con la regola di Odyssey
func voti_max() -> int:
	return 2 if n_gioc() >= 7 and bool(s.opz.get("odyssey", true)) else 1

# ------------------------------------------------------------------ azioni
## il Narratore sceglie la carta e dice l'indizio
func narra(carta: int, indizio: String) -> String:
	if s.fase != "narratore":
		return "non è il momento dell'indizio"
	var g: Dictionary = s.gioc[s.narr]
	if not carta in g.mano:
		return "la carta non è nella tua mano"
	indizio = indizio.strip_edges()
	if indizio == "":
		return "scrivi l'indizio"
	if indizio.length() > 80:
		indizio = indizio.substr(0, 80)
	s.cn = carta
	s.indizio = indizio
	s.giocate = {str(s.narr): [carta]}
	g.mano.erase(carta)
	s.fase = "carte"
	_diario("%s è il Narratore: «%s»." % [nome(s.narr), indizio])
	return ""

## un giocatore cala la sua carta (due a tre giocatori)
func gioca(i: int, carte: Array) -> String:
	if s.fase != "carte":
		return "non è il momento di scegliere la carta"
	if i == s.narr:
		return "il Narratore ha già scelto"
	if s.giocate.has(str(i)):
		return "hai già scelto"
	var g: Dictionary = s.gioc[i]
	var cc: Array = []
	for c in carte:
		c = int(c)
		if c in g.mano and not c in cc:
			cc.append(c)
	if cc.size() != carte_da_giocare():
		return "scegli %d carta" % carte_da_giocare() if carte_da_giocare() == 1 else "scegli 2 carte"
	for c in cc:
		g.mano.erase(c)
	s.giocate[str(i)] = cc
	if s.giocate.size() == n_gioc():
		_scopri()
	return ""

## chi manca ancora nella fase in corso
func mancano() -> Array:
	var m: Array = []
	for i in n_gioc():
		if i == s.narr and s.fase != "narratore":
			continue
		if s.fase == "narratore" and i == s.narr:
			m.append(i)
		elif s.fase == "carte" and not s.giocate.has(str(i)):
			m.append(i)
		elif s.fase == "voto" and not s.voti.has(str(i)):
			m.append(i)
	return m

## mescola le carte calate e le mette sul tavolo nelle caselle numerate
func _scopri() -> void:
	var t: Array = []
	for k in s.giocate:
		for c in s.giocate[k]:
			t.append({"c": c, "di": int(k)})
	for i in range(t.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var x = t[i]
		t[i] = t[j]
		t[j] = x
	s.tavolo = t
	s.voti = {}
	s.fase = "voto"
	_diario("Sul tavolo %d carte: si vota." % t.size())

## caselle (0..n-1) per cui il giocatore i non può votare: le sue
func proprie(i: int) -> Array:
	var r: Array = []
	for k in s.tavolo.size():
		if int(s.tavolo[k].di) == i:
			r.append(k)
	return r

func vota(i: int, caselle: Array) -> String:
	if s.fase != "voto":
		return "non è il momento di votare"
	if i == s.narr:
		return "il Narratore non vota"
	if s.voti.has(str(i)):
		return "hai già votato"
	var v: Array = []
	for c in caselle:
		c = int(c)
		if c < 0 or c >= s.tavolo.size():
			return "carta inesistente"
		if c in proprie(i):
			return "non puoi votare la tua carta"
		if not c in v:
			v.append(c)
	if v.is_empty() or v.size() > voti_max():
		return "scegli una carta"
	s.voti[str(i)] = v
	if s.voti.size() == n_gioc() - 1:
		_conta()
	return ""

# ------------------------------------------------------------------ punteggio
func casella_narratore() -> int:
	for k in s.tavolo.size():
		if int(s.tavolo[k].c) == int(s.cn):
			return k
	return -1

func _conta() -> void:
	var n := n_gioc()
	var cn := casella_narratore()
	var odys := voti_max() == 2
	var punti: Array = []
	punti.resize(n)
	punti.fill(0)
	var trovato: Array = []
	for k in s.voti:
		if cn in s.voti[k]:
			trovato.append(int(k))
	var caso := ""
	if trovato.size() == 0 or trovato.size() == n - 1:
		caso = "tutti" if trovato.size() > 0 else "nessuno"
		for i in n:
			if i != s.narr:
				punti[i] += 2
	else:
		caso = "alcuni"
		punti[s.narr] += 3
		for i in trovato:
			punti[i] += 3
			if odys and s.voti[str(i)].size() == 1:
				punti[i] += 1
	# un punto per ogni voto ricevuto dalla propria carta (al massimo 3 con la regola di Odyssey)
	var bonus: Array = []
	bonus.resize(n)
	bonus.fill(0)
	for k in s.voti:
		for c in s.voti[k]:
			var di := int(s.tavolo[c].di)
			if di != s.narr:
				bonus[di] += 1
	for i in n:
		if odys:
			bonus[i] = mini(bonus[i], 3)
		punti[i] += bonus[i]
	for i in n:
		s.gioc[i].punti += punti[i]
		s.gioc[i].ultimi = punti[i]
	s.esito = {"caso": caso, "trovato": trovato, "punti": punti, "bonus": bonus, "cn": cn}
	s.fase = "esito"
	# statistiche per l'IA: come gioca ogni Narratore (quanti lo trovano)
	var st: Dictionary = s.stat.get(str(s.narr), {"t": 0, "trov": 0.0})
	st.t += 1
	st.trov += float(trovato.size()) / float(maxi(1, n - 1))
	s.stat[str(s.narr)] = st
	match caso:
		"tutti":
			_diario("Tutti hanno trovato la carta di %s: indizio troppo facile, 0 punti al Narratore e 2 agli altri." % nome(s.narr))
		"nessuno":
			_diario("Nessuno ha trovato la carta di %s: indizio troppo difficile, 0 punti al Narratore e 2 agli altri." % nome(s.narr))
		_:
			var nn: Array = []
			for i in trovato:
				nn.append(nome(i))
			_diario("Hanno trovato la carta di %s: %s. 3 punti a loro e al Narratore." % [nome(s.narr), ", ".join(nn)])
	for i in n:
		if bonus[i] > 0:
			_diario("%s inganna %d giocator%s: +%d." % [nome(i), bonus[i], "e" if bonus[i] == 1 else "i", bonus[i]])

## fine del turno: scarti, si pesca, nuovo Narratore (o fine della partita)
func prossimo() -> void:
	if s.fase != "esito":
		return
	for t in s.tavolo:
		s.scarti.append(t.c)
	s.tavolo = []
	s.giocate = {}
	s.voti = {}
	var trag := int(s.opz.traguardo)
	var finito := false
	if trag > 0:
		for g in s.gioc:
			if int(g.punti) >= trag:
				finito = true
	# si pesca fino a tornare a mano piena
	var serve := 0
	for g in s.gioc:
		serve += mano_piena() - g.mano.size()
	if s.pesca.size() < serve:
		if trag == 0:
			finito = true
		else:
			s.pesca.append_array(s.scarti)
			s.scarti = []
			_mescola(s.pesca)
			_diario("Il mazzo è finito: si rimescolano gli scarti.")
	if finito:
		s.fase = "fine"
		var v := vincitori()
		var nn: Array = []
		for i in v:
			nn.append(nome(i))
		_diario("Fine della partita! Vince %s con %d punti." % [" e ".join(nn), s.gioc[v[0]].punti])
		return
	for g in s.gioc:
		while g.mano.size() < mano_piena() and s.pesca.size() > 0:
			g.mano.append(_pesca())
	s.narr = (int(s.narr) + 1) % n_gioc()
	s.turno = int(s.turno) + 1
	s.indizio = ""
	s.cn = -1
	s.esito = {}
	s.fase = "narratore"
	_diario("Turno %d: Narratore %s." % [s.turno, nome(s.narr)])

func vincitori() -> Array:
	var mx := -1
	for g in s.gioc:
		mx = maxi(mx, int(g.punti))
	var r: Array = []
	for i in n_gioc():
		if int(s.gioc[i].punti) == mx:
			r.append(i)
	return r

## vista per un telefono: tutto lo stato pubblico più la propria mano (le altre mani restano nascoste)
func pubblico() -> Dictionary:
	var gs: Array = []
	for g in s.gioc:
		gs.append({"nome": g.nome, "colore": g.colore, "tipo": g.tipo, "punti": g.punti, "ultimi": g.ultimi, "pers": g.get("pers", 0),
			"nm": g.mano.size(), "mano": g.mano if g.tipo != "ia" else []})
	var tav: Array = []
	for t in s.tavolo:
		tav.append({"c": t.c, "di": t.di if s.fase in ["esito", "fine"] else -1, "mia": t.di})
	return {"gioc": gs, "narr": s.narr, "fase": s.fase, "turno": s.turno, "indizio": s.indizio,
		"tavolo": tav, "giocato": s.giocate.keys(), "votato": s.voti.keys(),
		"voti": s.voti if s.fase in ["esito", "fine"] else {}, "esito": s.esito,
		"cp": carte_da_giocare(), "vm": voti_max(), "trag": s.opz.traguardo,
		"pesca": s.pesca.size(), "diario": s.diario.slice(maxi(0, s.diario.size() - 30))}

# ------------------------------------------------------------------ utilità
func _pesca() -> int:
	return int(s.pesca.pop_back())

func _mescola(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var x = a[i]
		a[i] = a[j]
		a[j] = x

func _diario(t: String) -> void:
	s.diario.append({"t": int(s.get("turno", 1)), "x": t})
