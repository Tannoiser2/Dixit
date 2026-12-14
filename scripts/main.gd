extends Control
## Il tabellone di Dixit (TV, iPad o computer). Tutto è disegnato qui (_draw) e le zone toccabili stanno in «zone».
## I giocatori possono stare: sul telefono (QR code), su questo schermo (a turno, con la tendina) o essere IA.

const BLU_NOTTE := Color("0d1a36")
const BLU := Color("1c4f8c")
const BLU_CHIARO := Color("6fa4d8")
const ORO := Color("e2b858")
const ORO_SCURO := Color("9c7530")
const CREMA := Color("f8f0dc")
const INCHIOSTRO := Color("2a2140")
const ROSSO := Color("c8513e")
const VERDE := Color("4f9a5a")
const GRIGIO := Color("8d8aa0")

const PERSONAGGI_VOCE := "res://assets/img/"
const DIARIO_MAX := 26

var rete: Rete
var m := Motore.new()
var rng := RandomNumberGenerator.new()
var schermata := "menu"          # menu | gioco
var sovrapposto := ""            # "" | regole | diario | zoom | tendina
var pagina_regole := 0
var zone: Array = []
var off := Vector2.ZERO           # spostamento del disegno (il menu si centra in altezza)
var f_titolo: Font
var f_testo: Font
var f_grassetto: Font
var f_corsivo: Font
var tex_tabellone: Texture2D
var tex_coniglio: Texture2D
var tex_gettone: Texture2D
var tex_fumetto: Texture2D

# sala d'attesa
var posti: Dictionary = {}        # posto del telefono -> {uid, nome, foto}
var locali: Array = []            # nomi dei giocatori su questo schermo
var n_ia := 3
var ia_stili: Array = []          # per ogni posto IA: {stile: 0-2, brav: 0-2}
const STILI := ["Poetico", "Equilibrato", "Letterale"]
const STILI_LETT := [0.15, 0.5, 0.85]
const BRAVURE := ["Distratto", "Attento", "Esperto"]
const BRAVURE_CURA := [0.25, 0.65, 1.0]
const VOLO := 1.0                 # durata del volo di un coniglio (secondi)
const VOLO_PUNTI := 1.1           # durata del volo dei punti
const SALTO := 0.5                # un passo del coniglio sul percorso (balzo morbido da una casella all'altra)
var ia_scelta := -1               # ultimo posto IA di cui si è cambiato lo stile (per il commento)
var anim: Dictionary = {}         # animazione dell'esito: voli dei conigli e dei punti
var tex_posti: Dictionary = {}    # selfie dei telefoni: posto -> texture
var buchi: Array = []             # sagome «volto bucato»: [x, y, larghezza, altezza] del buco, in frazioni
var mazzi_sel: Array = ["base"]
var traguardo := 30
var odyssey := false              # doppio voto di Odyssey (7-8 giocatori): facoltativo, non è nel gioco base
var qr_mod := ""
var codice := ""
var salvata = null
var errore := ""

# partita
var mappa_posti: Dictionary = {}  # indice giocatore -> posto del telefono (-1 = nessuno)
var attese: Dictionary = {}       # azioni IA in programma: chiave -> tempo
var sel: Array = []               # carte scelte dal giocatore su questo schermo
var attivo := -1                  # giocatore su questo schermo che ha alzato la tendina
var zoom := -1
var zoom_azione := Callable()
var esito_t := 0.0
var err_tel: Dictionary = {}
var sug_tel: Dictionary = {}
var campo: LineEdit
var campo_nome: LineEdit
var campo_nome_i := -1

# tutorial
var tutorial := false
var tut_passo := 0
var tut_letto := -1

# carte: caricate quando servono (sul web dalla cartella carte/, altrove dal disco)
var tex: Dictionary = {}
var in_arrivo: Dictionary = {}
var coda_carico: Array = []
var richieste: Array = []
var base_url := ""

func _ready() -> void:
	rng.randomize()
	f_titolo = load("res://assets/font/BerkshireSwash-Regular.ttf")
	f_testo = _variante("res://assets/font/Alegreya.ttf", 500)
	f_grassetto = _variante("res://assets/font/Alegreya.ttf", 800)
	f_corsivo = _variante("res://assets/font/Alegreya-Italic.ttf", 600)
	tex_tabellone = load("res://assets/img/tabellone.webp")
	tex_coniglio = load("res://assets/img/coniglio.png")
	tex_gettone = load("res://assets/img/gettone.png")
	tex_fumetto = load("res://assets/img/fumetto.png")
	rete = Rete.new()
	add_child(rete)
	rete.evento.connect(_evento)
	if OS.has_feature("web"):
		base_url = str(JavaScriptBridge.eval("location.href.split('?')[0].split('#')[0].replace(/index\\.html$/, '')", true))
	for i in 4:
		var h := HTTPRequest.new()
		add_child(h)
		richieste.append(h)
		h.request_completed.connect(_arrivato.bind(h))
	campo = LineEdit.new()
	campo.placeholder_text = "Scrivi l'indizio: una parola o una frase"
	campo.max_length = 80
	campo.add_theme_font_override("font", f_corsivo)
	campo.add_theme_font_size_override("font_size", 34)
	campo.visible = false
	campo.text_changed.connect(func(_t): queue_redraw())
	campo.text_submitted.connect(func(_t): _conferma_locale())
	add_child(campo)
	campo_nome = LineEdit.new()
	campo_nome.max_length = 14
	campo_nome.add_theme_font_override("font", f_testo)
	campo_nome.add_theme_font_size_override("font_size", 28)
	campo_nome.visible = false
	campo_nome.text_submitted.connect(func(_t): _nome_fatto())
	campo_nome.focus_exited.connect(_nome_fatto)
	add_child(campo_nome)
	IA.carica()
	var fb := FileAccess.open("res://assets/dati/sagome.json", FileAccess.READ)
	if fb:
		var jb = JSON.parse_string(fb.get_as_text())
		if jb is Array:
			buchi = jb
	var p := rete.parametri()
	if p.has("prova"):
		# partita di prova da riga di comando: prova=N giocatori IA (più uno su questo schermo se c'è "io")
		n_ia = clampi(int(p.prova), 2, 8)
		if p.has("io"):
			locali = ["Stefano"]
			n_ia = mini(n_ia, 7)
		if p.has("mazzi"):
			mazzi_sel = str(p.mazzi).split(",")
		_inizia()
	elif p.has("tutorial"):
		_inizia_tutorial()
	rete.avvia(rete.carica("dixit_stanza"))
	rete.cerca_partita()

func _variante(p: String, peso: int) -> Font:
	var v := FontVariation.new()
	v.base_font = load(p)
	v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): peso}
	return v

func _ora() -> float:
	return Time.get_ticks_msec() / 1000.0

# ------------------------------------------------------------------ immagini delle carte
func _file(id: int) -> String:
	return Regole.file_carta(id)

func _t(percorso: String) -> Texture2D:
	if tex.has(percorso):
		return tex[percorso]
	if not in_arrivo.has(percorso):
		in_arrivo[percorso] = true
		if base_url != "":
			coda_carico.append(percorso)
			_carica_coda()
		else:
			var img := Image.load_from_file(ProjectSettings.globalize_path("res://web/" + percorso))
			if img:
				tex[percorso] = ImageTexture.create_from_image(img)
				return tex[percorso]
	return null

func _carica_coda() -> void:
	for h in richieste:
		if coda_carico.is_empty():
			return
		if not h.has_meta("p"):
			var p: String = coda_carico.pop_front()
			h.set_meta("p", p)
			if h.request(base_url + p) != OK:
				h.remove_meta("p")
				in_arrivo.erase(p)

func _arrivato(_r: int, codice_http: int, _h: PackedStringArray, corpo: PackedByteArray, h: HTTPRequest) -> void:
	var p: String = h.get_meta("p", "")
	h.remove_meta("p")
	if codice_http == 200:
		var img := Image.new()
		var ok := img.load_webp_from_buffer(corpo) if p.ends_with(".webp") else img.load_png_from_buffer(corpo)
		if ok == OK:
			tex[p] = ImageTexture.create_from_image(img)
			queue_redraw()
		else:
			push_warning("immagine illeggibile: %s" % p)
	else:
		push_warning("carta non arrivata: %s (%d)" % [p, codice_http])
		in_arrivo.erase(p)
	_carica_coda.call_deferred()

func _precarica(ids: Array) -> void:
	for c in ids:
		_t(_file(int(c)))

# ------------------------------------------------------------------ rete e telefoni
func _evento(e: Dictionary) -> void:
	match str(e.get("e", "")):
		"stanza":
			codice = str(e.codice)
			rete.salva("dixit_stanza", codice)
			qr_mod = rete.qr(str(e.url))
			_pubblica()
		"errore":
			errore = "Online non disponibile: " + str(e.get("msg", ""))
		"salvata":
			var testo := str(e.get("stato", ""))
			var j = JSON.parse_string(testo) if testo != "" else null
			if j is Dictionary and j.has("motore") and str(j.motore.get("fase", "fine")) != "fine":
				salvata = j
		"posto":
			var i := int(e.i)
			var nuovo := not posti.has(i)
			var foto := str(e.get("foto", ""))
			if foto != str(posti.get(i, {}).get("foto", "")):
				tex_posti[i] = _foto(foto)
			posti[i] = {"uid": e.uid, "nome": str(e.nome).strip_edges().left(14), "foto": foto, "sag": int(e.get("sag", -1))}
			if nuovo:
				rete.suono("mod")
			if schermata == "gioco":
				_posto_in_partita(i)
		"via":
			var i := int(e.i)
			posti.erase(i)
			tex_posti.erase(i)
			if schermata == "gioco":
				for g in m.n_gioc():
					if int(mappa_posti.get(g, -1)) == i:
						mappa_posti[g] = -1
						m.s.gioc[g].tipo = "ia"
						if not m.s.gioc[g].has("pers"):
							m.s.gioc[g].pers = g
						_diario_extra("%s ha lasciato il tavolo: gioca l'IA al suo posto." % m.nome(g))
		"azione":
			_azione_telefono(int(e.s), str(e.k), str(e.v))
	_pubblica()
	queue_redraw()

## un telefono entrato a partita iniziata prende il posto di un giocatore IA (o ritrova il suo)
func _posto_in_partita(i: int) -> void:
	for g in m.n_gioc():
		if int(mappa_posti.get(g, -1)) == i:
			m.s.gioc[g].nome = posti[i].nome
			return
	for g in m.n_gioc():
		if m.s.gioc[g].tipo == "ia" and int(mappa_posti.get(g, -1)) < 0:
			mappa_posti[g] = i
			m.s.gioc[g].tipo = "tel"
			var vecchio := m.nome(g)
			m.s.gioc[g].nome = posti[i].nome
			_diario_extra("%s prende il posto di %s." % [posti[i].nome, vecchio])
			return

func _gioc_del_posto(p: int) -> int:
	for g in m.n_gioc():
		if int(mappa_posti.get(g, -1)) == p:
			return g
	return -1

func _azione_telefono(p: int, k: String, v: String) -> void:
	if schermata != "gioco":
		return
	var g := _gioc_del_posto(p)
	if g < 0:
		return
	var d = JSON.parse_string(v) if v != "" else {}
	if not d is Dictionary:
		d = {}
	var e := ""
	match k:
		"nar":
			if g == int(m.s.narr):
				e = m.narra(int(d.get("c", -1)), str(d.get("t", "")))
		"gio":
			e = m.gioca(g, d.get("c", []))
		"vot":
			e = m.vota(g, d.get("v", []))
		"avanti":
			if m.s.fase == "esito":
				_prossimo()
				return
		"ia":
			_decide_ia(g)
			return
		"sug":
			if m.s.fase == "narratore" and g == int(m.s.narr):
				var dd := IA.narra(m.s.gioc[g].mano, {"lett": 0.5, "cura": 1.0}, rng, _indizi_usati())
				sug_tel = {"p": g, "c": int(dd.carta), "t": str(dd.indizio), "n": Time.get_ticks_msec()}
			return
	if e != "":
		err_tel = {"p": g, "msg": e, "n": Time.get_ticks_msec()}
	else:
		_dopo_azione()

func _pubblica() -> void:
	if schermata != "gioco":
		var pp: Array = []
		for i in posti:
			pp.append(posti[i].nome)
		rete.stato({"fase": "attesa", "codice": codice, "posti": pp, "mazzi": mazzi_sel})
		rete.fase("attesa")
		return
	var d := m.pubblico()
	for i in d.gioc.size():
		d.gioc[i]["s"] = int(mappa_posti.get(i, -1))
	d["err"] = err_tel
	d["sug"] = sug_tel
	d["codice"] = codice
	d["mazzi"] = m.s.opz.mazzi
	rete.stato(d)
	rete.fase(str(m.s.fase))

func _salva() -> void:
	if tutorial:
		return
	if schermata == "gioco" and m.s.fase != "fine":
		rete.salva_partita({"motore": m.s, "posti": mappa_posti})
	else:
		rete.salva_partita({})

# ------------------------------------------------------------------ ritratti e selfie
func _foto(s_: String) -> Texture2D:
	var k := s_.find("base64,")
	if k < 0:
		return null
	var img := Image.new()
	if img.load_jpg_from_buffer(Marshalls.base64_to_raw(s_.substr(k + 7))) != OK:
		return null
	var lato := mini(img.get_width(), img.get_height())
	if lato < 8:
		return null
	img = img.get_region(Rect2i((img.get_width() - lato) / 2, (img.get_height() - lato) / 2, lato, lato))
	img.resize(192, 192, Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(img)

func _tex_ia(pers: int) -> Texture2D:
	return _t("img/ritratti/%d.webp" % (pers % Regole.PERSONAGGI.size()))

func _tex_menu(g: Dictionary) -> Texture2D:
	match g.tipo:
		"tel":
			return tex_posti.get(int(g.posto))
		"ia":
			return _tex_ia(int(g.pers))
	return null

func _tex_gioc(i: int) -> Texture2D:
	var g: Dictionary = m.s.gioc[i]
	if g.tipo == "ia":
		return _tex_ia(int(g.get("pers", i)))
	var p := int(mappa_posti.get(i, -1))
	return tex_posti.get(p) if p >= 0 else null

func _sag_menu(g: Dictionary) -> int:
	return int(posti.get(int(g.posto), {}).get("sag", -1)) if g.tipo == "tel" else -1

func _sag_gioc(i: int) -> int:
	if m.s.gioc[i].tipo != "tel":
		return -1
	return int(posti.get(int(mappa_posti.get(i, -1)), {}).get("sag", -1))

## selfie dentro la sagoma «volto bucato», ritagliati in un cerchio: prima la foto nel buco, poi la sagoma sopra
func _sagoma(c: Vector2, raggio: float, foto: Texture2D, sag: int, col: Color) -> void:
	draw_circle(c, raggio + 4, INCHIOSTRO)
	draw_circle(c, raggio + 2, col)
	draw_circle(c, raggio, Color(CREMA))
	var r := Rect2(c - Vector2(raggio, raggio), Vector2(raggio, raggio) * 2)
	var punti := PackedVector2Array()
	for k in 48:
		var a := TAU * k / 48.0
		punti.append(c + Vector2(cos(a), sin(a)) * raggio)
	if foto and sag < buchi.size() and buchi[sag] is Array:
		var b: Array = buchi[sag]
		var hr := Rect2(r.position + Vector2(b[0], b[1]) * r.size.x, Vector2(b[2], b[3]) * r.size.x)
		var lato := maxf(hr.size.x, hr.size.y) * 1.08
		var fr := Rect2(hr.get_center() - Vector2(lato, lato) / 2, Vector2(lato, lato))
		var uv := PackedVector2Array()
		for p in punti:
			uv.append(((p - fr.position) / fr.size).clamp(Vector2.ZERO, Vector2.ONE))
		draw_colored_polygon(punti, Color.WHITE, uv, foto)
	var ts := _t("img/sagome/%d.webp" % sag)
	if ts:
		var uv2 := PackedVector2Array()
		for p in punti:
			uv2.append((p - r.position) / r.size)
		draw_colored_polygon(punti, Color.WHITE, uv2, ts)

## ritratto rotondo con il bordo del colore del giocatore (senza ritratto: un cerchio con l'iniziale)
func _ritratto(c: Vector2, raggio: float, t: Texture2D, col: Color, iniziale := "") -> void:
	draw_circle(c, raggio + 4, INCHIOSTRO)
	draw_circle(c, raggio + 2, col)
	if t:
		# disegno a spicchi: la texture si ritaglia in un cerchio con un poligono
		var punti := PackedVector2Array()
		var uv := PackedVector2Array()
		for k in 40:
			var a := TAU * k / 40.0
			var d := Vector2(cos(a), sin(a))
			punti.append(c + d * raggio)
			uv.append(Vector2(0.5, 0.5) + d * 0.5)
		draw_colored_polygon(punti, Color.WHITE, uv, t)
	else:
		draw_circle(c, raggio, Color(CREMA, 0.9))
		if iniziale != "":
			_scritta(Rect2(c - Vector2(raggio, raggio), Vector2(raggio, raggio) * 2), iniziale, f_titolo, int(raggio * 1.1), INCHIOSTRO, HORIZONTAL_ALIGNMENT_CENTER)

# ------------------------------------------------------------------ animazione dell'esito
## i voti volano uno alla volta (coniglio dal giocatore alla carta); poi si svela la carta del Narratore;
## poi i punti volano dalle carte ai giocatori e i conigli avanzano sul percorso
func _prepara_animazione() -> void:
	var t0 := _ora() + 0.4
	var voli: Array = []
	var k := 0
	for i in m.n_gioc():
		if not m.s.voti.has(str(i)):
			continue
		for c in m.s.voti[str(i)]:
			voli.append({"g": i, "c": int(c), "t": t0 + k * 0.55})
			k += 1
	var dopo_voti := t0 + maxi(0, k - 1) * 0.55 + VOLO + 0.3
	var rivela := dopo_voti
	var e: Dictionary = m.s.esito
	var cn := int(e.cn)
	var n := m.n_gioc()
	var narr := int(m.s.narr)
	# posizione di ogni coniglio nella pila della sua carta (dal basso)
	var pila: Dictionary = {}
	for v in voli:
		v["j"] = int(pila.get(v.c, 0))
		pila[v.c] = v.j + 1
	# i punti, ognuno dalla sua origine:
	# - il Narratore: dal suo nome sotto la sua carta (3 o 0);
	# - chi ha votato: il suo coniglio sulla carta votata diventa i punti presi con il voto (3, 3+1 con un voto
	#   solo di Odyssey, 2 se l'hanno trovata tutti o nessuno, 0 se ha sbagliato), che si sdoppiano e volano;
	# - le esche: i punti bonus (1 per ogni voto ricevuto) partono dal nome sotto la propria carta.
	var punti: Array = []    # {g, pt, c (carta), j (posto nella pila; -1 = nome sotto la carta), t}
	var voto_pt: Dictionary = {}
	var tp := rivela + 1.6
	var pn := int(e.punti[narr])
	punti.append({"g": narr, "pt": pn, "c": cn, "j": -1, "t": tp})
	tp += 0.7
	var visti: Dictionary = {}
	for v in voli:
		if visti.has(v.g):
			continue
		visti[v.g] = true
		v["primo"] = true
		var pv := int(e.punti[v.g]) - int(e.bonus[v.g])
		voto_pt[v.g] = pv
		punti.append({"g": int(v.g), "pt": pv, "c": int(v.c), "j": int(v.j), "t": tp})
		tp += 0.6
	tp += 0.3
	var bonus_t: Dictionary = {}
	for i in n:
		var bb := int(e.bonus[i])
		if bb <= 0:
			continue
		var mia := -1
		for kk in m.s.tavolo.size():
			if int(m.s.tavolo[kk].di) == i and mia < 0:
				mia = kk
		punti.append({"g": i, "pt": bb, "c": mia, "j": -1, "t": tp})
		bonus_t[i] = tp
		tp += 0.6
	var arrivi: Dictionary = {}
	var cambio: Dictionary = {}   # quando il nome sul coniglio lascia il posto ai punti del voto
	for x in punti:
		arrivi[x.g] = maxf(float(arrivi.get(x.g, 0.0)), float(x.t) + VOLO_PUNTI)
		if int(x.j) >= 0 or int(x.g) == narr:
			cambio[x.g] = float(x.t)
	var fine := tp + VOLO_PUNTI
	for i in n:
		if arrivi.has(i):
			fine = maxf(fine, float(arrivi[i]) + SALTO * int(e.punti[i]) + 0.4)
	anim = {"voli": voli, "rivela": rivela, "punti": punti, "arrivi": arrivi, "cambio": cambio, "fine": fine,
		"voto_pt": voto_pt, "bonus_t": bonus_t}
	rete.suono("round")

## punti mostrati in questo momento (durante l'animazione il coniglio avanza un passo alla volta)
func _punti_mostrati(i: int) -> int:
	var tot := int(m.s.gioc[i].punti)
	if m.s.fase != "esito" or anim.is_empty():
		return tot
	var guad := int(m.s.esito.punti[i])
	var prima := tot - guad
	if not anim.arrivi.has(i):
		return tot
	var t := _ora() - float(anim.arrivi[i])
	if t < 0:
		return prima
	return mini(tot, prima + int(t / SALTO))

## posizione «continua» sul percorso (per il balzo morbido da una casella all'altra)
func _punti_continui(i: int) -> float:
	var tot := float(m.s.gioc[i].punti)
	if m.s.fase != "esito" or anim.is_empty() or not anim.arrivi.has(i):
		return tot
	var prima := tot - float(m.s.esito.punti[i])
	var t := _ora() - float(anim.arrivi[i])
	if t < 0:
		return prima
	return minf(tot, prima + t / SALTO)

func _nome_corto(i: int) -> String:
	var nn := m.nome(i)
	if m.s.gioc[i].tipo == "ia":
		for p in Regole.PERSONAGGI:
			if p.nome == nn:
				return str(p.corto)
	if nn.length() <= 10:
		return nn
	var primo := nn.split(" ")[0]
	return primo if primo.length() <= 10 else nn.left(9) + "."

## pila dei conigli sulla carta: misure comuni a disegno e voli
func _pila(r: Rect2, j: int, quanti: int) -> Rect2:
	var hp := clampf(r.size.x / 4.2, 30.0, 44.0)
	hp = minf(hp, (r.size.y - 70.0) / maxf(1, quanti) - 4.0)
	hp = maxf(hp, 22.0)
	return Rect2(r.position.x + 5, r.end.y - 8 - (j + 1) * (hp + 4), r.size.x - 10, hp)

func _riga_giocatore(i: int) -> Rect2:
	var y := 600.0
	var h := minf(56.0 + maxf(0, get_size().y - 1080) / 10.0, (get_size().y - 10.0 - y) / maxf(1, m.n_gioc()))
	return Rect2(20, y + i * h, 580, h - 6)

## posizione di un gettone di voto sopra la carta (in basso, in fila)
func _gettone(r: Rect2, j: int) -> Dictionary:
	var rg := clampf(r.size.x / 7.0, 14.0, 24.0)
	var per_riga := maxi(1, int((r.size.x - 8) / (rg * 2 + 4)))
	return {"c": r.position + Vector2(rg + 6 + (j % per_riga) * (rg * 2 + 4), r.size.y - rg - 8 - (j / per_riga) * (rg * 2 + 4)), "r": rg}

func _prima_carta(i: int) -> int:
	for kk in m.s.tavolo.size():
		if int(m.s.tavolo[kk].di) == i:
			return kk
	return -1

func _badge_punti(c: Vector2, rg: float, pt: int, i: int) -> void:
	draw_circle(c, rg + 2, INCHIOSTRO)
	draw_circle(c, rg, _colore(i) if pt > 0 else Color(GRIGIO, 0.9))
	_scritta(Rect2(c - Vector2(rg, rg), Vector2(rg, rg) * 2), "+%d" % pt, f_titolo, int(rg * 1.05), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 6, INCHIOSTRO)

func _gettone_disegna(c: Vector2, rg: float, i: int) -> void:
	draw_circle(c, rg, INCHIOSTRO)
	draw_circle(c, rg - 3, _colore(i))
	_coniglio(c, rg * 1.25, Color(1, 1, 1, 0.9))

## tutto ciò che vola sopra il tavolo durante l'esito
func _disegna_voli(geo: Array) -> void:
	var ora := _ora()
	# i conigli dei voti
	var arrivati: Dictionary = {}
	for v in anim.voli:
		var t: float = (ora - float(v.t)) / VOLO
		if t < 0.0 or t >= 1.0:
			continue
		var r: Rect2 = geo[v.c]
		var da := _riga_giocatore(v.g)
		var p0 := da.position + Vector2(da.size.x - 110, da.size.y / 2)
		var p1 := r.get_center()
		var e := t * t * (3.0 - 2.0 * t)
		var p := p0.lerp(p1, e) + Vector2(0, -sin(PI * e) * 160.0)
		var scala := 1.0 + 0.6 * sin(PI * e)
		draw_circle(p + Vector2(4, 8), 30 * scala, Color(0, 0, 0, 0.25))
		_coniglio(p, 62 * scala, _colore(v.g))
		var et := Rect2(p + Vector2(-80, 36 * scala), Vector2(160, 30))
		_box(et, Color(CREMA, 0.95), _colore(v.g), 2, 10)
		_scritta(et, m.nome(v.g), f_grassetto, 20, INCHIOSTRO, HORIZONTAL_ALIGNMENT_CENTER)
	# i punti: dal coniglio sulla carta (o dal nome del Narratore) al punteggio del giocatore
	for x in anim.punti:
		var t: float = (ora - float(x.t)) / VOLO_PUNTI
		if t < 0.0 or t >= 1.0 or int(x.pt) <= 0:
			continue
		var p0: Vector2
		var rc: Rect2 = geo[int(x.c)] if int(x.c) >= 0 and int(x.c) < geo.size() else Rect2(_area_tavolo().get_center(), Vector2.ONE)
		if int(x.j) >= 0:
			var quanti := 0
			for v in anim.voli:
				if int(v.c) == int(x.c):
					quanti += 1
			var pr := _pila(rc, int(x.j), quanti)
			p0 = pr.position + Vector2(pr.size.y / 2, pr.size.y / 2)
		else:
			p0 = Vector2(rc.end.x - 12, rc.end.y + 28)
		var dst := _riga_giocatore(x.g)
		var p1 := dst.position + Vector2(dst.size.x - 40, dst.size.y / 2)
		var e := t * t * (3.0 - 2.0 * t)
		var p := p0.lerp(p1, e) + Vector2(0, -sin(PI * e) * 110.0)
		var raggio := 26.0 + 14.0 * sin(PI * e)
		_badge_punti(p, raggio, int(x.pt), int(x.g))

# ------------------------------------------------------------------ inizio partita
func _giocatori_menu() -> Array:
	var r: Array = []
	for i in posti:
		r.append({"nome": posti[i].nome, "tipo": "tel", "posto": i})
	for n in locali:
		r.append({"nome": n, "tipo": "schermo", "posto": -1})
	for k in n_ia:
		var st := _stile_ia(k)
		r.append({"nome": Regole.PERSONAGGI[k % Regole.PERSONAGGI.size()].nome, "tipo": "ia", "posto": -1, "pers": k,
			"lett": STILI_LETT[st.stile], "cura": BRAVURE_CURA[st.brav], "k": k})
	return r.slice(0, 8)

## stile di gioco del posto IA k (all'inizio quello del suo personaggio)
func _stile_ia(k: int) -> Dictionary:
	while ia_stili.size() <= k:
		var p: Dictionary = Regole.PERSONAGGI[ia_stili.size() % Regole.PERSONAGGI.size()]
		var st := 0 if p.lett < 0.35 else (2 if p.lett > 0.65 else 1)
		var br := 0 if p.cura < 0.45 else (2 if p.cura > 0.8 else 1)
		ia_stili.append({"stile": st, "brav": br})
	return ia_stili[k]

func _inizia() -> void:
	var gs := _giocatori_menu()
	if gs.size() < 3:
		errore = "Servono almeno 3 giocatori: aggiungi l'IA o un giocatore su questo schermo."
		queue_redraw()
		return
	var pers_libere: Array = range(Regole.PERSONAGGI.size())
	var lista: Array = []
	mappa_posti = {}
	for i in gs.size():
		var g: Dictionary = gs[i]
		var d := {"nome": g.nome, "colore": i, "tipo": g.tipo}
		if g.has("pers"):
			d.pers = int(g.pers)
			pers_libere.erase(int(g.pers))
		if g.has("lett"):
			d.lett = g.lett
			d.cura = g.cura
		lista.append(d)
		mappa_posti[i] = int(g.posto)
	for d in lista:
		if not d.has("pers"):
			d.pers = pers_libere.pop_front() if pers_libere.size() else 0
	m = Motore.new()
	m.nuova(lista, {"mazzi": mazzi_sel, "traguardo": traguardo, "odyssey": odyssey})
	_entra_in_gioco()

func _entra_in_gioco() -> void:
	schermata = "gioco"
	sovrapposto = ""
	attese = {}
	sel = []
	attivo = -1
	errore = ""
	_dopo_azione()

func _riprendi() -> void:
	if salvata == null:
		return
	m = Motore.new()
	m.carica(salvata.motore)
	mappa_posti = {}
	for k in salvata.posti:
		mappa_posti[int(k)] = int(salvata.posti[k])
	# i telefoni che non ci sono più: al loro posto l'IA finché non rientrano
	for g in m.n_gioc():
		var p := int(mappa_posti.get(g, -1))
		if p >= 0 and not posti.has(p):
			mappa_posti[g] = -1
			if m.s.gioc[g].tipo == "tel":
				m.s.gioc[g].tipo = "ia"
	salvata = null
	_entra_in_gioco()

func _inizia_tutorial() -> void:
	tutorial = true
	tut_passo = 0
	var lista := [
		{"nome": "Tu", "colore": 0, "tipo": "schermo", "pers": 0},
		{"nome": "Nonna Favola", "colore": 1, "tipo": "ia", "pers": 0},
		{"nome": "Il Sognatore", "colore": 2, "tipo": "ia", "pers": 1},
		{"nome": "Maestra Ida", "colore": 3, "tipo": "ia", "pers": 2},
	]
	m = Motore.new()
	m.nuova(lista, {"mazzi": ["base"], "traguardo": 30, "odyssey": true}, 2026)
	m.s.narr = 1
	m.s.diario = []
	m._diario("Tutorial: Narratore Nonna Favola.")
	mappa_posti = {0: -1, 1: -1, 2: -1, 3: -1}
	_entra_in_gioco()

func _torna_al_menu() -> void:
	if schermata == "gioco" and m.s.fase != "fine" and not tutorial:
		_salva()
		salvata = {"motore": m.s.duplicate(true), "posti": mappa_posti.duplicate()}
	schermata = "menu"
	tutorial = false
	sovrapposto = ""
	campo.visible = false
	_pubblica()
	queue_redraw()

# ------------------------------------------------------------------ svolgimento
func _dopo_azione() -> void:
	sel = []
	if m.s.fase == "esito" and esito_t <= 0.0:
		esito_t = _ora()
		_prepara_animazione()
	if m.s.fase != "esito":
		esito_t = 0.0
		anim = {}
	# le carte si scaricano in anticipo: quelle già calate (coperte) e le mani di chi gioca qui
	var ids: Array = []
	for k in m.s.giocate:
		ids.append_array(m.s.giocate[k])
	for t in m.s.tavolo:
		ids.append(t.c)
	for g in m.s.gioc:
		if g.tipo == "schermo":
			ids.append_array(g.mano)
	_precarica(ids)
	if m.s.fase == "fine":
		rete.suono("vittoria")
	# la tendina si riabbassa quando il giocatore su questo schermo ha finito
	if attivo >= 0 and not attivo in m.mancano():
		attivo = -1
	_salva()
	_pubblica()
	queue_redraw()

func _prossimo() -> void:
	m.prossimo()
	if m.s.fase == "narratore":
		rete.suono("tocca")
	_dopo_azione()

func _diario_extra(t: String) -> void:
	m._diario(t)

func _stile(narr: int) -> float:
	var st: Dictionary = m.s.stat.get(str(narr), {"t": 0, "trov": 0.0})
	return 0.5 if int(st.t) == 0 else float(st.trov) / float(st.t)

func _pers(i: int) -> Dictionary:
	var g: Dictionary = m.s.gioc[i]
	if g.has("lett"):
		return {"lett": float(g.lett), "cura": float(g.cura)}
	return Regole.PERSONAGGI[int(g.get("pers", i)) % Regole.PERSONAGGI.size()]

func _decide_ia(i: int) -> void:
	var g: Dictionary = m.s.gioc[i]
	match m.s.fase:
		"narratore":
			if i == int(m.s.narr):
				var d := IA.narra(g.mano, _pers(i), rng, _indizi_usati())
				m.narra(d.carta, d.indizio)
				rete.suono("carta")
		"carte":
			if i != int(m.s.narr):
				m.gioca(i, IA.gioca(g.mano, m.s.indizio, m.carte_da_giocare(), _pers(i), rng))
				rete.suono("carta")
		"voto":
			if i != int(m.s.narr):
				# solo i giocatori esperti tengono conto dello stile del Narratore
				var stile := _stile(int(m.s.narr)) if float(_pers(i).cura) >= 0.9 else 0.5
				m.vota(i, IA.vota(m.s.tavolo, m.proprie(i), m.s.indizio, stile, m.voti_max(), _pers(i), rng))
	_dopo_azione()

func _indizi_usati() -> Array:
	var r: Array = []
	for d in m.s.diario:
		var x := str(d.x)
		var a := x.find("«")
		if a >= 0:
			r.append(x.substr(a + 1, x.find("»") - a - 1).to_lower())
	return r

func _process(_d: float) -> void:
	if schermata != "gioco":
		queue_redraw()
		return
	if tutorial and not _tutorial_lascia_andare():
		queue_redraw()
		return
	# le mosse dell'IA, con un po' di attesa «umana»
	if m.s.fase in ["narratore", "carte", "voto"]:
		for i in m.mancano():
			if m.s.gioc[i].tipo != "ia":
				continue
			var k := "%s:%d:%d" % [m.s.fase, m.s.turno, i]
			if not attese.has(k):
				var base := 2.4 if m.s.fase == "narratore" else 1.0
				attese[k] = _ora() + base + rng.randf_range(0.4, 2.6)
			elif _ora() >= float(attese[k]):
				attese.erase(k)
				_decide_ia(i)
				break
	elif m.s.fase == "esito" and not tutorial:
		if _ora() - float(anim.get("fine", esito_t)) > 25.0:
			_prossimo()
	queue_redraw()

# ------------------------------------------------------------------ input
func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		for i in range(zone.size() - 1, -1, -1):
			if zone[i].r.has_point(ev.position):
				rete.suono("click")
				zone[i].f.call()
				accept_event()
				queue_redraw()
				return

func _zona(r: Rect2, f: Callable) -> void:
	zone.append({"r": Rect2(r.position + off, r.size), "f": f})

# ------------------------------------------------------------------ attrezzi di disegno
func _box(r: Rect2, col: Color, bordo := Color.TRANSPARENT, spess := 0, raggio := 18, ombra := false) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.set_corner_radius_all(raggio)
	if spess > 0:
		s.border_color = bordo
		s.set_border_width_all(spess)
	if ombra:
		s.shadow_color = Color(0, 0, 0, 0.35)
		s.shadow_size = 12
		s.shadow_offset = Vector2(0, 5)
	s.anti_aliasing = true
	draw_style_box(s, r)

## una riga di testo dentro un rettangolo: si rimpicciolisce se non ci sta (mai a capo, mai tagliata)
func _scritta(r: Rect2, txt: String, font: Font, px: int, col: Color, allinea := HORIZONTAL_ALIGNMENT_LEFT, contorno := 0, col_contorno := INCHIOSTRO) -> void:
	if txt == "" or r.size.x < 4:
		return
	var s := px
	var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
	if w > r.size.x:
		s = maxi(10, int(floor(s * r.size.x / w)))
		w = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
	var x := r.position.x
	if allinea == HORIZONTAL_ALIGNMENT_CENTER:
		x += (r.size.x - w) / 2.0
	elif allinea == HORIZONTAL_ALIGNMENT_RIGHT:
		x += r.size.x - w
	var y := r.position.y + (r.size.y - font.get_height(s)) / 2.0 + font.get_ascent(s)
	if contorno > 0:
		draw_string_outline(font, Vector2(x, y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, s, contorno, col_contorno)
	draw_string(font, Vector2(x, y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, s, col)

## testo su più righe dentro un rettangolo: si rimpicciolisce finché non ci sta in altezza
func _paragrafo(r: Rect2, txt: String, font: Font, px: int, col: Color, allinea := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var s := px
	while s > 12 and font.get_multiline_string_size(txt, allinea, r.size.x, s).y > r.size.y:
		s -= 1
	draw_multiline_string(font, r.position + Vector2(0, font.get_ascent(s)), txt, allinea, r.size.x, s, -1, col)

func _bottone(r: Rect2, txt: String, f: Callable, col := ROSSO, px := 34, attivo_b := true) -> void:
	_box(r, col if attivo_b else Color(col, 0.35), INCHIOSTRO, 3, 16, attivo_b)
	_scritta(r.grow_individual(-14, 0, -14, 0), txt, f_grassetto, px, Color.WHITE if attivo_b else Color(1, 1, 1, 0.6), HORIZONTAL_ALIGNMENT_CENTER, 4 if attivo_b else 0, Color(0, 0, 0, 0.35))
	if attivo_b:
		_zona(r, f)

func _scelta(r: Rect2, txt: String, acceso: bool, f: Callable, px := 26) -> void:
	_box(r, ORO if acceso else Color(CREMA, 0.9), INCHIOSTRO, 4 if acceso else 2, 14)
	_scritta(r.grow_individual(-10, 0, -10, 0), txt, f_grassetto, px, INCHIOSTRO, HORIZONTAL_ALIGNMENT_CENTER)
	_zona(r, f)

func _coniglio(c: Vector2, alto: float, col: Color) -> void:
	var lato := Vector2(alto * 0.8, alto)
	var r := Rect2(c - lato / 2, lato)
	for o in [Vector2(-2, 0), Vector2(2, 0), Vector2(0, -2), Vector2(0, 2)]:
		draw_texture_rect(tex_coniglio, Rect2(r.position + o * alto / 40.0, r.size), false, Color(INCHIOSTRO, 0.85))
	draw_texture_rect(tex_coniglio, r, false, col)

func _colore(i: int) -> Color:
	return Regole.COLORI[int(m.s.gioc[i].colore) % 8].c

## una carta: immagine (o dorso finché non arriva), bordo, ombra
func _carta(r: Rect2, id: int, spenta := false, evidenza := false, bordo := INCHIOSTRO) -> void:
	var t := _t(_file(id)) if id >= 0 else _t("carte/dorso.webp")
	_box(Rect2(r.position + Vector2(4, 6), r.size), Color(0, 0, 0, 0.35), Color.TRANSPARENT, 0, 12)
	_box(r.grow(3), bordo, Color.TRANSPARENT, 0, 12)
	if t:
		draw_texture_rect(t, r, false, Color(0.5, 0.5, 0.55) if spenta else Color.WHITE)
	else:
		draw_rect(r, Color("7a4a2a"))
		_scritta(r, "...", f_titolo, 40, CREMA, HORIZONTAL_ALIGNMENT_CENTER)
	if evidenza:
		var a := 0.55 + 0.45 * sin(_ora() * 6.0)
		draw_rect(r.grow(6), Color(ORO, a), false, 8.0)

## lente per vedere la carta in grande (un cerchio con il «+» disegnato, niente simboli dei font)
func _lente(r: Rect2, id: int) -> void:
	var c := r.position + Vector2(r.size.x - 30, 30)
	draw_circle(c, 24, Color(INCHIOSTRO, 0.8))
	draw_circle(c, 20, Color(CREMA, 0.95))
	draw_arc(c + Vector2(-2, -2), 9, 0, TAU, 24, INCHIOSTRO, 3.0)
	draw_line(c + Vector2(5, 5), c + Vector2(12, 12), INCHIOSTRO, 4.0)
	_zona(Rect2(c - Vector2(30, 30), Vector2(60, 60)), func(): zoom = id; sovrapposto = "zoom"; zoom_azione = Callable())

func _sfondo() -> void:
	var s := get_size()
	draw_rect(Rect2(Vector2.ZERO, s), BLU_NOTTE)
	# un cielo di stelle e nuvole a strati (deterministico)
	var r := RandomNumberGenerator.new()
	r.seed = 11
	for i in 9:
		var c := Vector2(r.randf() * s.x, r.randf() * s.y)
		draw_circle(c, r.randf_range(180, 420), Color(BLU, 0.18))
	for i in 140:
		var c := Vector2(r.randf() * s.x, r.randf() * s.y)
		var a := 0.25 + 0.35 * (0.5 + 0.5 * sin(_ora() * r.randf_range(0.5, 1.8) + i))
		draw_circle(c, r.randf_range(0.8, 2.4), Color(1, 0.95, 0.8, a))

# ------------------------------------------------------------------ disegno
func _draw() -> void:
	zone = []
	_sfondo()
	if schermata == "menu":
		_disegna_menu()
	else:
		_disegna_gioco()
	match sovrapposto:
		"regole":
			_disegna_regole()
		"diario":
			_disegna_diario()
		"zoom":
			_disegna_zoom()
	_posiziona_campi()

# ------------------------------------------------------------------ sala d'attesa
func _disegna_menu() -> void:
	var s := get_size()
	off = Vector2(0, maxf(0, (s.y - 1080.0) / 2.0))
	draw_set_transform(off)
	_disegna_menu_dentro()
	draw_set_transform(Vector2.ZERO)
	off = Vector2.ZERO

func _disegna_menu_dentro() -> void:
	var s := get_size()
	var x0 := (s.x - 1920.0) / 2.0
	_scritta(Rect2(x0 + 60, 20, 700, 150), "Dixit", f_titolo, 140, ORO, HORIZONTAL_ALIGNMENT_LEFT, 10, INCHIOSTRO)
	_scritta(Rect2(x0 + 66, 160, 700, 40), "Un'immagine vale più di mille parole", f_corsivo, 30, CREMA)
	# giocatori
	var pg := Rect2(x0 + 50, 220, 700, 790)
	_box(pg, Color(CREMA, 0.95), ORO, 4, 22, true)
	_scritta(Rect2(pg.position + Vector2(24, 12), Vector2(500, 56)), "Al tavolo", f_titolo, 44, INCHIOSTRO)
	var gs := _giocatori_menu()
	_scritta(Rect2(pg.position + Vector2(400, 18), Vector2(276, 46)), "%d su 8 (minimo 3)" % gs.size(), f_testo, 26, GRIGIO, HORIZONTAL_ALIGNMENT_RIGHT)
	var y := pg.position.y + 80
	for i in gs.size():
		var g: Dictionary = gs[i]
		var riga := Rect2(pg.position.x + 20, y, pg.size.x - 40, 70)
		_box(riga, Color(1, 1, 1, 0.75), Color(INCHIOSTRO, 0.2), 2, 14)
		_coniglio(riga.position + Vector2(30, 35), 50, Regole.COLORI[i].c)
		if _sag_menu(g) >= 0:
			_sagoma(riga.position + Vector2(86, 35), 30, _tex_menu(g), _sag_menu(g), Regole.COLORI[i].c)
		else:
			_ritratto(riga.position + Vector2(86, 35), 28, _tex_menu(g), Regole.COLORI[i].c)
		if g.tipo == "ia":
			# stile di gioco dell'IA: si cambia toccando i due riquadri
			_scritta(Rect2(riga.position + Vector2(122, 4), Vector2(170, 62)), str(g.nome), f_grassetto, 28, INCHIOSTRO)
			var st := _stile_ia(int(g.k))
			var kk := int(g.k)
			_scelta(Rect2(riga.position.x + 300, riga.position.y + 10, 136, 50), STILI[st.stile], kk == ia_scelta, func(): st.stile = (st.stile + 1) % 3; ia_scelta = kk, 22)
			_scelta(Rect2(riga.position.x + 444, riga.position.y + 10, 136, 50), BRAVURE[st.brav], kk == ia_scelta, func(): st.brav = (st.brav + 1) % 3; ia_scelta = kk, 22)
		else:
			var tipo: String = {"tel": "telefono", "schermo": "su questo schermo"}[g.tipo]
			_scritta(Rect2(riga.position + Vector2(122, 4), Vector2(290, 62)), str(g.nome), f_grassetto, 32, INCHIOSTRO)
			_scritta(Rect2(riga.position + Vector2(420, 4), Vector2(170, 62)), tipo, f_corsivo, 24, GRIGIO, HORIZONTAL_ALIGNMENT_RIGHT)
		var via := Rect2(riga.end.x - 60, riga.position.y + 10, 50, 50)
		_box(via, Color(ROSSO, 0.9), INCHIOSTRO, 2, 25)
		draw_line(via.get_center() - Vector2(10, 10), via.get_center() + Vector2(10, 10), Color.WHITE, 4)
		draw_line(via.get_center() + Vector2(-10, 10), via.get_center() + Vector2(10, -10), Color.WHITE, 4)
		var gg := g
		_zona(via, func(): _togli(gg))
		if g.tipo == "schermo":
			var ii := locali.find(g.nome)
			_zona(Rect2(riga.position + Vector2(120, 0), Vector2(290, 70)), func(): _modifica_nome(ii))
		y += 80
	if n_ia > 0:
		var commento := "Tocca lo stile o la bravura di un giocatore IA per cambiarli: qui comparirà come gioca."
		if ia_scelta >= 0 and ia_scelta < n_ia:
			var st := _stile_ia(ia_scelta)
			commento = "%s: %s %s" % [Regole.PERSONAGGI[ia_scelta % Regole.PERSONAGGI.size()].nome, Testi.STILI_IA[st.stile], Testi.BRAVURE_IA[st.brav]]
		_box(Rect2(pg.position.x + 20, pg.end.y - 226, pg.size.x - 40, 128), Color(ORO, 0.18), Color(ORO, 0.6), 2, 12)
		_paragrafo(Rect2(pg.position.x + 34, pg.end.y - 218, pg.size.x - 68, 116), commento, f_corsivo, 25, INCHIOSTRO)
	var yb := pg.end.y - 90
	_bottone(Rect2(pg.position.x + 20, yb, 320, 70), "+ su questo schermo", _aggiungi_locale, BLU, 26, gs.size() < 8)
	_bottone(Rect2(pg.position.x + 360, yb, 320, 70), "+ giocatore IA", func(): n_ia += 1, VERDE, 26, gs.size() < 8)
	# mazzi
	var pm := Rect2(x0 + 780, 220, 660, 790)
	_box(pm, Color(CREMA, 0.95), ORO, 4, 22, true)
	_scritta(Rect2(pm.position + Vector2(24, 12), Vector2(400, 56)), "Le carte", f_titolo, 44, INCHIOSTRO)
	var tot := 0
	for mm in Regole.MAZZI:
		if mm.id in mazzi_sel:
			tot += mm.n
	_scritta(Rect2(pm.position + Vector2(330, 18), Vector2(306, 46)), "%d carte scelte" % tot, f_testo, 26, GRIGIO, HORIZONTAL_ALIGNMENT_RIGHT)
	for k in Regole.MAZZI.size():
		var mm: Dictionary = Regole.MAZZI[k]
		var cella := Rect2(pm.position.x + 22 + (k % 4) * 156, pm.position.y + 78 + (k / 4) * 176, 146, 168)
		var acceso: bool = mm.id in mazzi_sel
		_box(cella, ORO if acceso else Color(1, 1, 1, 0.5), INCHIOSTRO if acceso else Color(INCHIOSTRO, 0.15), 3 if acceso else 1, 12)
		var t := _t("img/scatole/%s.webp" % mm.id)
		var area := Rect2(cella.position + Vector2(8, 6), Vector2(cella.size.x - 16, 122))
		if t:
			var sc := minf(area.size.x / t.get_width(), area.size.y / t.get_height())
			var dim := Vector2(t.get_width(), t.get_height()) * sc
			draw_texture_rect(t, Rect2(area.position + (area.size - dim) / 2, dim), false, Color.WHITE if acceso else Color(1, 1, 1, 0.45))
		_scritta(Rect2(cella.position.x + 4, cella.end.y - 38, cella.size.x - 8, 34), mm.nome, f_grassetto, 22, INCHIOSTRO, HORIZONTAL_ALIGNMENT_CENTER)
		var id: String = mm.id
		_zona(cella, func(): _mazzo(id))
	# destra: QR e opzioni
	var pd := Rect2(x0 + 1470, 220, 400, 790)
	_box(pd, Color(CREMA, 0.95), ORO, 4, 22, true)
	var q := Rect2(pd.position.x + 70, pd.position.y + 20, 260, 260)
	_qr(q)
	_scritta(Rect2(pd.position.x + 20, q.end.y + 4, 360, 50), codice if codice != "" else "senza rete", f_titolo, 46, INCHIOSTRO, HORIZONTAL_ALIGNMENT_CENTER)
	_scritta(Rect2(pd.position.x + 20, q.end.y + 52, 360, 30), "inquadra con il telefono per entrare", f_corsivo, 22, GRIGIO, HORIZONTAL_ALIGNMENT_CENTER)
	var yo := q.end.y + 96
	_scritta(Rect2(pd.position.x + 24, yo, 360, 34), "Si vince a", f_grassetto, 26, INCHIOSTRO)
	var tr := [[20, "20"], [30, "30"], [40, "40"], [0, "mazzo"]]
	for k in tr.size():
		var v: int = tr[k][0]
		_scelta(Rect2(pd.position.x + 24 + k * 88, yo + 38, 80, 54), tr[k][1], traguardo == v, func(): traguardo = v, 24)
	yo += 104
	_scelta(Rect2(pd.position.x + 24, yo, 352, 54), "Doppio voto da 7 giocatori: " + ("sì" if odyssey else "no"), odyssey, func(): odyssey = not odyssey, 22)
	yo += 70
	_bottone(Rect2(pd.position.x + 24, yo, 352, 84), "Inizia", _inizia, ROSSO, 46, gs.size() >= 3 and not mazzi_sel.is_empty())
	yo += 96
	if salvata != null:
		_bottone(Rect2(pd.position.x + 24, yo, 352, 60), "Riprendi la partita", _riprendi, VERDE, 28)
		yo += 70
	_bottone(Rect2(pd.position.x + 24, yo, 170, 60), "Tutorial", _inizia_tutorial, BLU, 26)
	_bottone(Rect2(pd.position.x + 206, yo, 170, 60), "Regole", func(): sovrapposto = "regole"; pagina_regole = 0, BLU, 26)
	_bottone(Rect2(x0 + 1700, 40, 170, 56), "Schermo", func(): rete.schermo_intero(), Color(BLU, 0.8), 24)
	if errore != "":
		_box(Rect2(x0 + 50, 1020, 1820, 46), Color(ROSSO, 0.9), INCHIOSTRO, 2, 12)
		_scritta(Rect2(x0 + 70, 1022, 1780, 42), errore, f_grassetto, 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)

func _qr(r: Rect2) -> void:
	_box(r, Color.WHITE, INCHIOSTRO, 3, 12)
	if qr_mod == "":
		_scritta(r, "QR", f_titolo, 40, GRIGIO, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var n := int(sqrt(float(qr_mod.length())))
	var lato := (minf(r.size.x, r.size.y) - 24.0) / n
	var o := r.position + (r.size - Vector2(lato, lato) * n) / 2.0
	for yy in n:
		for xx in n:
			if qr_mod[yy * n + xx] == "1":
				draw_rect(Rect2(o + Vector2(xx, yy) * lato, Vector2(lato + 0.6, lato + 0.6)), Color.BLACK)

func _togli(g: Dictionary) -> void:
	match g.tipo:
		"tel":
			rete.caccia(int(g.posto))
			posti.erase(int(g.posto))
		"schermo":
			locali.erase(g.nome)
		"ia":
			n_ia = maxi(0, n_ia - 1)
	_pubblica()

func _aggiungi_locale() -> void:
	var n := "Giocatore %d" % (locali.size() + 1)
	while n in locali:
		n += "+"
	locali.append(n)
	_modifica_nome(locali.size() - 1)

func _modifica_nome(i: int) -> void:
	if i < 0 or i >= locali.size():
		return
	campo_nome_i = i
	campo_nome.text = locali[i]
	campo_nome.visible = true
	campo_nome.grab_focus()
	campo_nome.select_all()

func _nome_fatto() -> void:
	if campo_nome_i >= 0 and campo_nome_i < locali.size():
		var t := campo_nome.text.strip_edges().left(14)
		if t != "":
			locali[campo_nome_i] = t
	campo_nome_i = -1
	campo_nome.visible = false
	queue_redraw()

func _mazzo(id: String) -> void:
	if id in mazzi_sel:
		mazzi_sel.erase(id)
	else:
		mazzi_sel.append(id)

func _posiziona_campi() -> void:
	if campo_nome.visible and schermata == "menu" and campo_nome_i >= 0:
		var gs := _giocatori_menu()
		var idx := posti.size() + campo_nome_i
		var x0 := (get_size().x - 1920.0) / 2.0
		campo_nome.position = Vector2(x0 + 190, 300 + idx * 80 + 8 + maxf(0, (get_size().y - 1080.0) / 2.0))
		campo_nome.size = Vector2(290, 54)
		if idx >= gs.size():
			campo_nome.visible = false

# ------------------------------------------------------------------ partita
## geometria della schermata di gioco
func _area_tavolo() -> Rect2:
	var s := get_size()
	var alto := get_size().y - 236.0 - 86.0
	if _mano_aperta():
		alto -= 470.0
	return Rect2(620, 236, s.x - 640, alto)

func _locale_di_turno() -> int:
	if m.s.fase in ["esito", "fine"]:
		return -1
	for i in m.mancano():
		if m.s.gioc[i].tipo == "schermo":
			return i
	return -1

func _locali_in_partita() -> int:
	var n := 0
	for g in m.s.gioc:
		if g.tipo == "schermo":
			n += 1
	return n

func _mano_aperta() -> bool:
	var i := _locale_di_turno()
	if i < 0:
		return false
	if _locali_in_partita() > 1 and attivo != i:
		return false
	return m.s.fase in ["narratore", "carte"]

func _disegna_gioco() -> void:
	var s := get_size()
	_disegna_sinistra()
	_disegna_indizio()
	_disegna_tavolo()
	var li := _locale_di_turno()
	if li >= 0 and _locali_in_partita() > 1 and attivo != li:
		_disegna_tendina(li)
	elif _mano_aperta():
		_disegna_mano(li)
	else:
		campo.visible = false
	if tutorial:
		_disegna_tutorial()
	# barra in basso: diario e comandi
	var b := Rect2(620, s.y - 76, s.x - 640, 64)
	_box(b, Color(CREMA, 0.93), ORO, 3, 16)
	var ultime: Array = m.s.diario.slice(maxi(0, m.s.diario.size() - 1))
	var testo := str(ultime[0].x) if ultime.size() else ""
	if m.s.fase == "esito" and not anim.is_empty() and _ora() < float(anim.fine):
		testo = "Si contano i voti..." if _ora() < float(anim.rivela) else "Si assegnano i punti..."
	_scritta(Rect2(b.position + Vector2(20, 4), Vector2(b.size.x - 560, 56)), testo, f_testo, 26, INCHIOSTRO)
	_zona(Rect2(b.position, Vector2(b.size.x - 540, b.size.y)), func(): sovrapposto = "diario")
	var bx := b.end.x - 530
	_bottone(Rect2(bx, b.position.y + 6, 120, 52), "Diario", func(): sovrapposto = "diario", BLU, 22)
	_bottone(Rect2(bx + 130, b.position.y + 6, 120, 52), "Regole", func(): sovrapposto = "regole"; pagina_regole = 0, BLU, 22)
	_bottone(Rect2(bx + 260, b.position.y + 6, 130, 52), "Schermo", func(): rete.schermo_intero(), BLU, 22)
	_bottone(Rect2(bx + 400, b.position.y + 6, 120, 52), "Menu", _torna_al_menu, ROSSO, 22)

## a sinistra: il tabellone segnapunti con i conigli e l'elenco dei giocatori
func _disegna_sinistra() -> void:
	var tb := Rect2(20, 14, 580, 576)
	if not tutorial or tut_passo >= 99:
		draw_texture_rect(tex_tabellone, tb, false)
		var sc := tb.size.x / 910.0
		var per_casella: Dictionary = {}
		var in_volo: Array = []
		for i in m.n_gioc():
			var pc := _punti_continui(i)
			if absf(pc - roundf(pc)) > 0.001 and pc < 30.0:
				in_volo.append(i)
				continue
			var p := mini(int(roundf(pc)), 30)
			per_casella[p] = per_casella.get(p, []) + [i]
		for p in per_casella:
			var lista: Array = per_casella[p]
			for k in lista.size():
				var off := Vector2((k % 3 - 1) * 24, (k / 3) * 20 - 10 * (lista.size() > 3 as int))
				_coniglio(tb.position + Regole.PERCORSO[p] * sc + off, 42, _colore(lista[k]))
		# chi sta avanzando: balzo morbido da una casella alla successiva
		for i in in_volo:
			var pc := _punti_continui(i)
			var k0 := int(floor(pc))
			var f := pc - k0
			var ef := f * f * (3.0 - 2.0 * f)
			var a: Vector2 = Regole.PERCORSO[mini(k0, 30)]
			var b2: Vector2 = Regole.PERCORSO[mini(k0 + 1, 30)]
			var pos: Vector2 = tb.position + a.lerp(b2, ef) * sc + Vector2(0, -sin(PI * f) * 26.0)
			draw_circle(tb.position + a.lerp(b2, ef) * sc + Vector2(3, 10), 12.0 * (1.0 - 0.4 * sin(PI * f)), Color(0, 0, 0, 0.3))
			_coniglio(pos, 46.0 + 8.0 * sin(PI * f), _colore(i))
	# giocatori
	var y := 600.0
	var h := minf(56.0 + maxf(0, get_size().y - 1080) / 10.0, (get_size().y - 10.0 - y) / maxf(1, m.n_gioc()))
	for i in m.n_gioc():
		var g: Dictionary = m.s.gioc[i]
		var r := Rect2(20, y, 580, h - 6)
		var narr: bool = i == int(m.s.narr)
		_box(r, Color(CREMA, 0.95) if not narr else ORO, INCHIOSTRO if narr else Color(ORO, 0.6), 3 if narr else 2, 12)
		# coniglio, ritratto e nome in fila, misurati sull'altezza della riga (niente sovrapposizioni)
		var hc := r.size.y * 0.75
		_coniglio(r.position + Vector2(8 + hc * 0.4, r.size.y / 2), hc, _colore(i))
		var rr := r.size.y * 0.42
		var cx := 8 + hc * 0.8 + 10 + rr
		if _sag_gioc(i) >= 0:
			_sagoma(r.position + Vector2(cx, r.size.y / 2), rr, _tex_gioc(i), _sag_gioc(i), _colore(i))
		else:
			_ritratto(r.position + Vector2(cx, r.size.y / 2), rr, _tex_gioc(i), _colore(i), str(g.nome).left(1))
		var xn := cx + rr + 14
		_scritta(Rect2(r.position + Vector2(xn, 0), Vector2(320 - xn, r.size.y)), str(g.nome), f_grassetto, 28, INCHIOSTRO)
		var stato := _stato_giocatore(i)
		_scritta(Rect2(r.position + Vector2(325, 0), Vector2(175, r.size.y)), stato, f_corsivo, 22, Color(INCHIOSTRO, 0.75), HORIZONTAL_ALIGNMENT_RIGHT)
		_scritta(Rect2(r.end.x - 70, r.position.y, 60, r.size.y), str(_punti_mostrati(i)), f_titolo, 34, INCHIOSTRO, HORIZONTAL_ALIGNMENT_RIGHT)
		y += h

func _stato_giocatore(i: int) -> String:
	var narr: bool = i == int(m.s.narr)
	var t: String = {"ia": "IA", "tel": "telefono", "schermo": "qui"}[m.s.gioc[i].tipo]
	match m.s.fase:
		"narratore":
			return ("pensa all'indizio" if narr else t)
		"carte":
			if narr:
				return "Narratore"
			return "ha scelto" if m.s.giocate.has(str(i)) else "sceglie..."
		"voto":
			if narr:
				return "Narratore"
			return "ha votato" if m.s.voti.has(str(i)) else "vota..."
		"esito":
			var pronto: bool = anim.is_empty() or _ora() >= float(anim.get("arrivi", {}).get(i, anim.get("fine", 0.0)))
			return ("Narratore " if narr else "") + ("+%d" % int(m.s.esito.punti[i]) if pronto else "")
	return t

## in alto: chi è il Narratore e il suo indizio, dentro il fumetto
func _disegna_indizio() -> void:
	var s := get_size()
	var r := Rect2(620, 14, s.x - 640, 150)
	draw_texture_rect(tex_fumetto, r, false)
	var narr := int(m.s.narr)
	if _sag_gioc(narr) >= 0:
		_sagoma(r.position + Vector2(74, 66), 54, _tex_gioc(narr), _sag_gioc(narr), _colore(narr))
	else:
		_ritratto(r.position + Vector2(74, 66), 50, _tex_gioc(narr), _colore(narr), m.nome(narr).left(1))
	_coniglio(r.position + Vector2(112, 100), 40, _colore(narr))
	if m.s.fase == "fine":
		var v := m.vincitori()
		var nn: Array = []
		for i in v:
			nn.append(m.nome(i))
		_scritta(Rect2(r.position + Vector2(130, 14), Vector2(r.size.x - 180, 100)), "Vince " + " e ".join(nn) + "!", f_titolo, 64, INCHIOSTRO, HORIZONTAL_ALIGNMENT_CENTER)
		return
	_scritta(Rect2(r.position + Vector2(130, 8), Vector2(r.size.x - 180, 40)), "Turno %d - Narratore: %s" % [m.s.turno, m.nome(narr)], f_grassetto, 28, Color(INCHIOSTRO, 0.8))
	if m.s.indizio != "":
		_scritta(Rect2(r.position + Vector2(130, 46), Vector2(r.size.x - 180, 76)), "«" + str(m.s.indizio) + "»", f_corsivo, 62, INCHIOSTRO, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		var puntini := ".".repeat(1 + int(_ora() * 2) % 3)
		_scritta(Rect2(r.position + Vector2(130, 46), Vector2(r.size.x - 180, 76)), m.nome(narr) + " sceglie una carta e pensa all'indizio" + puntini, f_corsivo, 40, Color(INCHIOSTRO, 0.7), HORIZONTAL_ALIGNMENT_CENTER)
	# sotto il fumetto: cosa succede adesso
	var info := ""
	match m.s.fase:
		"carte":
			info = "Tutti tranne il Narratore scelgono dalla mano la carta che sta meglio con l'indizio" + (" (due carte a testa)" if m.carte_da_giocare() == 2 else "") + "."
		"voto":
			info = "Trovate la carta del Narratore! Non si può votare la propria." + (" Si può dare un secondo voto (facoltativo)." if m.voti_max() == 2 else "")
		"esito" when not anim.is_empty() and _ora() < float(anim.rivela):
			info = "Ecco i voti: ogni coniglio vola sulla carta scelta dal suo giocatore."
		"esito":
			match str(m.s.esito.caso):
				"tutti":
					info = "L'hanno trovata tutti: indizio troppo facile. Il Narratore resta a 0, gli altri prendono 2 punti."
				"nessuno":
					info = "Non l'ha trovata nessuno: indizio troppo difficile. Il Narratore resta a 0, gli altri prendono 2 punti."
				_:
					info = "Alcuni l'hanno trovata: 3 punti al Narratore e a chi l'ha trovata. +1 per ogni voto ingannato."
	_box(Rect2(620, 172, s.x - 640, 56), Color(INCHIOSTRO, 0.55), Color(ORO, 0.5), 2, 14)
	_scritta(Rect2(640, 174, s.x - 680, 52), info, f_testo, 28, CREMA, HORIZONTAL_ALIGNMENT_CENTER)

## al centro: le carte calate (coperte, poi scoperte e numerate) con i voti
func _disegna_tavolo() -> void:
	var a := _area_tavolo()
	var f: String = m.s.fase
	if f in ["narratore", "carte"]:
		# carte coperte già calate
		var n := 0
		for k in m.s.giocate:
			n += m.s.giocate[k].size()
		var tot := (m.n_gioc() - 1) * m.carte_da_giocare() + 1
		var geo := _griglia(a, tot)
		for k in tot:
			var r: Rect2 = geo[k]
			if k < n:
				_carta(r, -1)
			else:
				_box(r, Color(1, 1, 1, 0.06), Color(ORO, 0.35), 2, 12)
		return
	if f == "fine":
		_disegna_classifica(a)
		return
	var bottoni := Rect2(a.position.x, a.end.y - 74, a.size.x, 70)
	a.size.y -= 70
	var geo := _griglia(a, m.s.tavolo.size(), 48.0 if f == "esito" else 0.0)
	var cn := m.casella_narratore()
	var li := _locale_di_turno()
	var vota_qui := f == "voto" and li >= 0 and (_locali_in_partita() == 1 or attivo == li)
	for k in m.s.tavolo.size():
		var r: Rect2 = geo[k]
		var t: Dictionary = m.s.tavolo[k]
		var mia: bool = vota_qui and int(t.di) == li
		var scelta: bool = k in sel
		var svela: bool = f == "esito" and (anim.is_empty() or _ora() >= float(anim.rivela))
		_carta(r, int(t.c), mia, scelta or (svela and k == cn), ORO if (svela and k == cn) else INCHIOSTRO)
		# numero della casella
		var c := r.position + Vector2(0, 0)
		draw_circle(c, 30, ORO_SCURO)
		draw_circle(c, 26, ORO)
		_scritta(Rect2(c - Vector2(26, 26), Vector2(52, 52)), str(k + 1), f_titolo, 34, INCHIOSTRO, HORIZONTAL_ALIGNMENT_CENTER)
		_lente(r, int(t.c))
		if mia:
			_box(Rect2(r.position.x + 10, r.end.y - 56, r.size.x - 20, 44), Color(INCHIOSTRO, 0.85), ORO, 2, 10)
			_scritta(Rect2(r.position.x + 14, r.end.y - 54, r.size.x - 28, 40), "la tua carta", f_grassetto, 24, CREMA, HORIZONTAL_ALIGNMENT_CENTER)
		elif vota_qui:
			var kk: int = k
			_zona(Rect2(r.position + Vector2(0, 60), r.size - Vector2(0, 60)), func(): _tocca_voto(kk))
		if f == "esito":
			# di chi era (dopo i voti) e chi l'ha votata (i gettoni compaiono quando il coniglio arriva)
			if svela:
				var di := int(t.di)
				var et := Rect2(r.position.x - 4, r.end.y + 8, r.size.x + 8, 40)
				_box(et, ORO if k == cn else Color(CREMA, 0.95), INCHIOSTRO, 2, 10)
				_coniglio(et.position + Vector2(22, 20), 32, _colore(di))
				_scritta(Rect2(et.position + Vector2(40, 0), Vector2(et.size.x - 80, 40)), _nome_corto(di), f_grassetto, 26, INCHIOSTRO, HORIZONTAL_ALIGNMENT_CENTER)
			var j := 0
			var quanti := 0
			for v in (anim.get("voli", []) if not anim.is_empty() else []):
				if int(v.c) == k:
					quanti += 1
			for v in (anim.get("voli", []) if not anim.is_empty() else []):
				if int(v.c) != k:
					continue
				if _ora() >= float(v.t) + VOLO:
					var g := int(v.g)
					var pr := _pila(r, int(v.j), quanti)
					var hp := pr.size.y
					var cc := pr.position + Vector2(hp / 2, hp / 2)
					if _ora() < float(anim.cambio.get(g, 1e9)):
						# il coniglio con il nome del giocatore
						_box(pr, Color(CREMA, 0.96), _colore(g), 3, int(hp / 2))
						draw_circle(cc, hp / 2 - 1, _colore(g))
						_coniglio(cc, hp * 0.85, Color(1, 1, 1, 0.95))
						_scritta(Rect2(pr.position + Vector2(hp + 5, 0), Vector2(pr.size.x - hp - 10, hp)), _nome_corto(g), f_grassetto, int(hp * 0.72), INCHIOSTRO)
					elif v.get("primo", false):
						# al posto del coniglio resta il punteggio del giocatore (sul lato sinistro della carta)
						_badge_punti(cc, hp / 2 + 2, int(anim.voto_pt.get(g, 0)), g)
					else:
						var gt := _gettone(r, int(v.j))
						_gettone_disegna(cc, hp / 2 - 1, g)
				j += 1
			# i punti del Narratore restano accanto al suo nome
			if svela and not anim.is_empty():
				var di2 := int(t.di)
				if k == cn and _ora() >= float(anim.cambio.get(di2, 1e9)):
					_badge_punti(Vector2(r.end.x - 12, r.end.y + 28), 22, int(m.s.esito.punti[di2]), di2)
				elif k != cn and anim.bonus_t.has(di2) and _ora() >= float(anim.bonus_t[di2]) and _prima_carta(di2) == k:
					_badge_punti(Vector2(r.end.x - 12, r.end.y + 28), 22, int(m.s.esito.bonus[di2]), di2)
			if anim.is_empty():
				for vv in m.s.voti:
					if k in m.s.voti[vv]:
						var gt := _gettone(r, j)
						_gettone_disegna(gt.c, gt.r, int(vv))
						j += 1
	if f == "esito" and not anim.is_empty():
		_disegna_voli(geo)
	if vota_qui:
		var serve := 1
		var ok := sel.size() >= serve and sel.size() <= m.voti_max()
		var testo := "Vota la carta %s" % ", ".join(sel.map(func(x): return str(x + 1))) if ok else ("Tocca la carta che pensi sia del Narratore" + (" (anche due)" if m.voti_max() == 2 else ""))
		_bottone(Rect2(bottoni.get_center().x - 340, bottoni.position.y, 680, 66), testo, _conferma_locale, VERDE if ok else GRIGIO, 30, ok)
	if f == "esito" and not tutorial:
		var rest := mini(25, maxi(0, 25 - int(_ora() - float(anim.get("fine", esito_t)))))
		_bottone(Rect2(bottoni.end.x - 400, bottoni.position.y, 390, 66), "Prossimo turno (%d)" % rest, _prossimo, ROSSO, 28)
	elif f == "esito" and tutorial and tut_passo >= 99:
		_bottone(Rect2(bottoni.end.x - 400, bottoni.position.y, 390, 66), "Prossimo turno", _prossimo, ROSSO, 28)

func _griglia(a: Rect2, n: int, extra := 0.0) -> Array:
	# disposizione migliore: righe e colonne che rendono le carte più grandi possibile (rapporto 2:3)
	var migliore := []
	var lato := 0.0
	for righe in range(1, 4):
		var col := ceili(float(n) / righe)
		var gap := 26.0
		var w := (a.size.x - gap * (col + 1)) / col
		var h := (a.size.y - 60 - gap * (righe + 1) - extra * righe) / righe
		w = minf(w, h / 1.5)
		if w > lato:
			lato = w
			migliore = []
			for k in n:
				var rr := k / col
				var cc := k % col
				var in_riga := mini(col, n - rr * col)
				var x0 := a.position.x + (a.size.x - in_riga * w - (in_riga - 1) * gap) / 2.0
				var y0 := a.position.y + 30 + (a.size.y - 60 - righe * (w * 1.5 + extra) - (righe - 1) * gap) / 2.0
				migliore.append(Rect2(x0 + cc * (w + gap), y0 + rr * (w * 1.5 + gap + extra), w, w * 1.5))
	return migliore

func _tocca_voto(k: int) -> void:
	if k in sel:
		sel.erase(k)
	elif m.voti_max() == 2:
		if sel.size() >= 2:
			sel.pop_front()
		sel.append(k)
	else:
		sel = [k]

## la mano del giocatore su questo schermo (si apre quando tocca a lui): carte in fila, comandi sotto
func _disegna_mano(i: int) -> void:
	var s := get_size()
	var g: Dictionary = m.s.gioc[i]
	var r := Rect2(620, s.y - 76 - 470, s.x - 640, 460)
	_box(r, Color(INCHIOSTRO, 0.92), ORO, 3, 18, true)
	var narr: bool = i == int(m.s.narr)
	var quante := 1 if narr else m.carte_da_giocare()
	var testo := ""
	if narr:
		testo = "%s, sei il Narratore: tocca una carta e scrivi l'indizio" % g.nome
	else:
		testo = "%s, scegli %s che sta meglio con «%s»" % [g.nome, "la carta" if quante == 1 else "le due carte", m.s.indizio]
	_scritta(Rect2(r.position + Vector2(24, 4), Vector2(r.size.x - 48, 44)), testo, f_grassetto, 30, CREMA)
	var mano: Array = g.mano
	var gap := 16.0
	var cw := minf(200.0, (r.size.x - 40 - (mano.size() - 1) * gap) / mano.size())
	var ch := cw * 1.5
	var largh := mano.size() * cw + (mano.size() - 1) * gap
	var x0 := r.position.x + (r.size.x - largh) / 2
	for k in mano.size():
		var c := int(mano[k])
		var scelta: bool = c in sel
		var cr := Rect2(x0 + k * (cw + gap), r.position.y + 56 - (12 if scelta else 0), cw, ch)
		_carta(cr, c, false, scelta)
		_lente(cr, c)
		var cc := c
		_zona(Rect2(cr.position + Vector2(0, 60), cr.size - Vector2(0, 60)), func(): _tocca_mano(cc, quante))
	var yb := r.end.y - 84
	if not tutorial:
		_bottone(Rect2(r.position.x + 20, yb, 220, 66), "Decide l'IA", func(): _decide_ia(i), Color(GRIGIO, 0.9), 24)
	if narr:
		campo.visible = true
		campo.position = Vector2(r.position.x + 260, yb)
		campo.size = Vector2(r.size.x - 260 - 560, 66)
		var ok := sel.size() == 1 and campo.text.strip_edges() != ""
		_bottone(Rect2(r.end.x - 540, yb, 220, 66), "Suggerimento", _suggerisci, BLU, 24)
		_bottone(Rect2(r.end.x - 300, yb, 280, 66), "Racconta", _conferma_locale, VERDE if ok else GRIGIO, 32, ok)
	else:
		campo.visible = false
		var ok := sel.size() == quante
		_bottone(Rect2(r.end.x - 420, yb, 400, 66), "Gioca la carta" if quante == 1 else "Gioca le carte", _conferma_locale, VERDE if ok else GRIGIO, 32, ok)

func _tocca_mano(c: int, quante: int) -> void:
	if c in sel:
		sel.erase(c)
	else:
		if sel.size() >= quante:
			sel.pop_front()
		sel.append(c)

func _suggerisci() -> void:
	var i := _locale_di_turno()
	if i < 0:
		return
	var d := IA.narra(m.s.gioc[i].mano, {"lett": 0.5, "cura": 1.0}, rng, _indizi_usati())
	sel = [int(d.carta)]
	campo.text = str(d.indizio)

func _conferma_locale() -> void:
	var i := _locale_di_turno()
	if i < 0:
		return
	var e := ""
	match m.s.fase:
		"narratore":
			if sel.size() != 1:
				return
			e = m.narra(int(sel[0]), campo.text)
			if e == "":
				campo.text = ""
				campo.visible = false
		"carte":
			e = m.gioca(i, sel)
		"voto":
			e = m.vota(i, sel)
	if e != "":
		errore = e
	else:
		rete.suono("carta")
		attivo = -1
		_dopo_azione()

## più giocatori su questo schermo: una tendina nasconde le carte finché il giocatore giusto non la alza
func _disegna_tendina(i: int) -> void:
	var s := get_size()
	var r := Rect2(620, s.y - 76 - 260, s.x - 640, 250)
	_box(r, Color(INCHIOSTRO, 0.95), ORO, 3, 18, true)
	_coniglio(r.position + Vector2(80, 125), 140, _colore(i))
	var cosa: String = {"narratore": "scegliere la carta e l'indizio", "carte": "scegliere la carta", "voto": "votare"}[m.s.fase]
	_scritta(Rect2(r.position + Vector2(160, 30), Vector2(r.size.x - 600, 70)), "Tocca a %s: %s" % [m.nome(i), cosa], f_titolo, 46, ORO)
	_scritta(Rect2(r.position + Vector2(160, 110), Vector2(r.size.x - 600, 50)), "Gli altri non guardino lo schermo.", f_corsivo, 32, CREMA)
	_bottone(Rect2(r.end.x - 420, r.position.y + 70, 380, 100), "Sono " + m.nome(i), func(): attivo = i; sel = [], VERDE, 38)

func _disegna_classifica(a: Rect2) -> void:
	var ord: Array = range(m.n_gioc())
	ord.sort_custom(func(x, y): return int(m.s.gioc[x].punti) > int(m.s.gioc[y].punti))
	var r := Rect2(a.get_center().x - 420, a.position.y + 20, 840, minf(a.size.y - 40, 90.0 * ord.size() + 40))
	_box(r, Color(CREMA, 0.96), ORO, 4, 22, true)
	for k in ord.size():
		var i: int = ord[k]
		var rr := Rect2(r.position.x + 30, r.position.y + 20 + k * 90, r.size.x - 60, 80)
		_scritta(Rect2(rr.position, Vector2(60, 80)), "%d." % (k + 1), f_titolo, 40, INCHIOSTRO)
		_coniglio(rr.position + Vector2(100, 40), 64, _colore(i))
		_scritta(Rect2(rr.position + Vector2(150, 0), Vector2(460, 80)), m.nome(i), f_grassetto, 38, INCHIOSTRO)
		_scritta(Rect2(rr.end.x - 160, rr.position.y, 150, 80), "%d punti" % m.s.gioc[i].punti, f_titolo, 36, INCHIOSTRO, HORIZONTAL_ALIGNMENT_RIGHT)
	_bottone(Rect2(a.get_center().x - 200, r.end.y + 20, 400, 76), "Nuova partita", _torna_al_menu, ROSSO, 36)

# ------------------------------------------------------------------ finestre sovrapposte
func _velo() -> void:
	draw_rect(Rect2(Vector2.ZERO, get_size()), Color(0, 0, 0, 0.72))
	_zona(Rect2(Vector2.ZERO, get_size()), func(): pass)

func _disegna_zoom() -> void:
	_velo()
	var s := get_size()
	var h := s.y - 80
	var r := Rect2((s.x - h / 1.5) / 2, 40, h / 1.5, h)
	_carta(r, zoom)
	_scritta(Rect2(r.end.x + 20, r.position.y, 400, 40), Regole.mazzo_di(zoom), f_corsivo, 28, CREMA)
	_zona(Rect2(Vector2.ZERO, s), func(): sovrapposto = ""; zoom = -1)

func _disegna_diario() -> void:
	_velo()
	var s := get_size()
	var r := Rect2(s.x / 2 - 700, 60, 1400, 960)
	_box(r, CREMA, ORO, 4, 22, true)
	_scritta(Rect2(r.position + Vector2(30, 10), Vector2(800, 64)), "Diario della partita", f_titolo, 48, INCHIOSTRO)
	var righe: Array = m.s.diario.slice(maxi(0, m.s.diario.size() - DIARIO_MAX))
	var y := r.position.y + 84
	var turno := -1
	var alterna := false
	for d in righe:
		if int(d.t) != turno:
			turno = int(d.t)
			alterna = not alterna
		var rr := Rect2(r.position.x + 24, y, r.size.x - 48, 32)
		if alterna:
			draw_rect(rr, Color(ORO, 0.22))
		_scritta(Rect2(rr.position + Vector2(10, 0), Vector2(110, 32)), "Turno %d" % d.t, f_grassetto, 22, ORO_SCURO)
		_scritta(Rect2(rr.position + Vector2(130, 0), Vector2(rr.size.x - 140, 32)), str(d.x), f_testo, 24, INCHIOSTRO)
		y += 33
	_bottone(Rect2(r.end.x - 230, r.position.y + 14, 200, 56), "Chiudi", func(): sovrapposto = "", ROSSO, 26)

# ------------------------------------------------------------------ regolamento (a pagine, senza scorrere)
func _disegna_regole() -> void:
	_velo()
	var s := get_size()
	var r := Rect2(s.x / 2 - 820, 30, 1640, 1020)
	_box(r, CREMA, ORO, 5, 24, true)
	var pagine := Testi.REGOLE
	pagina_regole = clampi(pagina_regole, 0, pagine.size() - 1)
	var p: Dictionary = pagine[pagina_regole]
	_scritta(Rect2(r.position + Vector2(40, 16), Vector2(r.size.x - 340, 70)), str(p.titolo), f_titolo, 52, INCHIOSTRO)
	_scritta(Rect2(r.end.x - 300, r.position.y + 26, 260, 50), "pagina %d di %d" % [pagina_regole + 1, pagine.size()], f_corsivo, 26, GRIGIO, HORIZONTAL_ALIGNMENT_RIGHT)
	_paragrafo(Rect2(r.position + Vector2(50, 100), Vector2(r.size.x - 100, r.size.y - 210)), str(p.testo), f_testo, 30, INCHIOSTRO)
	# indice delle pagine
	var x := r.position.x + 40
	for k in pagine.size():
		var kk: int = k
		_scelta(Rect2(x + k * 70, r.end.y - 86, 60, 60), str(k + 1), k == pagina_regole, func(): pagina_regole = kk, 26)
	_bottone(Rect2(r.end.x - 600, r.end.y - 90, 180, 66), "Indietro", func(): pagina_regole -= 1, BLU, 28, pagina_regole > 0)
	_bottone(Rect2(r.end.x - 410, r.end.y - 90, 180, 66), "Avanti", func(): pagina_regole += 1, BLU, 28, pagina_regole < pagine.size() - 1)
	_bottone(Rect2(r.end.x - 220, r.end.y - 90, 180, 66), "Chiudi", func(): sovrapposto = "", ROSSO, 28)

# ------------------------------------------------------------------ tutorial guidato
## il tutorial tiene ferma la partita finché il giocatore non ha letto la spiegazione del passo
func _tutorial_lascia_andare() -> bool:
	return tut_letto >= tut_passo or tut_passo >= 99

func _disegna_tutorial() -> void:
	_aggiorna_passo()
	if tut_passo >= 99:
		return
	var r := Rect2(20, 14, 580, 576)
	_box(r, Color(CREMA, 0.97), ORO, 4, 20, true)
	var p := Testi.tutorial(tut_passo, self)
	_scritta(Rect2(r.position + Vector2(24, 10), Vector2(r.size.x - 48, 56)), str(p.titolo), f_titolo, 38, INCHIOSTRO)
	_paragrafo(Rect2(r.position + Vector2(24, 74), Vector2(r.size.x - 48, r.size.y - 170)), str(p.testo), f_testo, 26, INCHIOSTRO)
	if bool(p.get("avanti", true)) and tut_letto < tut_passo:
		_bottone(Rect2(r.end.x - 250, r.end.y - 82, 226, 64), "Ho capito", func(): tut_letto = tut_passo, VERDE, 30)
	elif tut_passo == 90:
		_bottone(Rect2(r.position.x + 24, r.end.y - 82, 250, 64), "Gioca", func(): tut_passo = 99; tut_letto = 99, VERDE, 30)
		_bottone(Rect2(r.end.x - 274, r.end.y - 82, 250, 64), "Menu", _torna_al_menu, ROSSO, 30)

## sceglie il passo del tutorial dallo stato della partita
func _aggiorna_passo() -> void:
	if tut_passo >= 99:
		return
	var f: String = m.s.fase
	var t := int(m.s.turno)
	var nuovo := tut_passo
	if t == 1:
		match f:
			"narratore":
				nuovo = 0 if tut_letto < 0 else (1 if tut_letto < 1 else 2)
			"carte":
				nuovo = 3
			"voto":
				nuovo = 4
			"esito":
				nuovo = 5
	elif t == 2:
		match f:
			"narratore":
				nuovo = 6
			"carte", "voto":
				nuovo = 7
			"esito":
				nuovo = 8
	else:
		nuovo = 90
	if nuovo != tut_passo:
		tut_passo = nuovo
	# il passo 5 (risultato del primo turno): poi si passa al turno dopo
	if tut_passo == 5 and tut_letto >= 5:
		_prossimo()
	if tut_passo == 8 and tut_letto >= 8:
		_prossimo()
