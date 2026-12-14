class_name Regole
extends RefCounted
## Dati fissi di Dixit: mazzi, colori dei conigli, nomi dei personaggi IA, posizioni sul percorso del tabellone.

## mazzi nell'ordine in cui stanno in web/carte/carte.json (id carta = posizione nell'elenco complessivo)
const MAZZI := [
	{"id": "base", "nome": "Dixit", "n": 148, "nota": "il gioco base con le carte promozionali"},
	{"id": "odyssey", "nome": "Odyssey", "n": 84, "nota": ""},
	{"id": "journey", "nome": "Journey", "n": 84, "nota": ""},
	{"id": "quest", "nome": "Quest", "n": 84, "nota": ""},
	{"id": "origins", "nome": "Origins", "n": 84, "nota": ""},
	{"id": "daydreams", "nome": "Daydreams", "n": 84, "nota": ""},
	{"id": "memories", "nome": "Memories", "n": 84, "nota": ""},
	{"id": "revelations", "nome": "Revelations", "n": 84, "nota": ""},
	{"id": "harmonies", "nome": "Harmonies", "n": 84, "nota": ""},
	{"id": "mirrors", "nome": "Mirrors", "n": 84, "nota": ""},
	{"id": "anniversary", "nome": "10° Anniversario", "n": 84, "nota": ""},
	{"id": "mnk", "nome": "Museo di Cracovia", "n": 84, "nota": "quadri del Museo Nazionale di Cracovia"},
	{"id": "ceremonie", "nome": "Cérémonie", "n": 84, "nota": "edizione speciale del festival di Cannes"},
	{"id": "disney", "nome": "Disney", "n": 90, "nota": ""},
	{"id": "stella", "nome": "Stella", "n": 84, "nota": "le carte di Stella (Dixit Universe)"},
	{"id": "kids", "nome": "Dixit Kids", "n": 84, "nota": "illustrazioni per i più piccoli"},
]

## colori dei conigli (come nella scatola del 2021)
const COLORI := [
	{"nome": "rosso", "c": Color("d8403a")},
	{"nome": "blu", "c": Color("3b6fd6")},
	{"nome": "giallo", "c": Color("f2c230")},
	{"nome": "verde", "c": Color("4aa556")},
	{"nome": "rosa", "c": Color("f08fb8")},
	{"nome": "viola", "c": Color("8a5bc7")},
	{"nome": "arancio", "c": Color("f08a2e")},
	{"nome": "bianco", "c": Color("f4f1ea")},
]

## i personaggi IA: ognuno con il suo modo di leggere le immagini
## lett = quanto sono letterali i suoi indizi (0 poetico, 1 descrittivo); cura = quanto ragiona (0 istintivo, 1 attento)
const PERSONAGGI := [
	{"nome": "Nonna Favola", "corto": "Nonna", "lett": 0.55, "cura": 0.85},
	{"nome": "Il Sognatore", "corto": "Sognatore", "lett": 0.25, "cura": 0.6},
	{"nome": "Maestra Ida", "corto": "Ida", "lett": 0.7, "cura": 0.9},
	{"nome": "Capitan Luna", "corto": "Capitano", "lett": 0.4, "cura": 0.7},
	{"nome": "Lo Smemorato", "corto": "Smemorato", "lett": 0.5, "cura": 0.35},
	{"nome": "Poeta Erminio", "corto": "Erminio", "lett": 0.15, "cura": 0.75},
	{"nome": "Zia Matita", "corto": "Zia Matita", "lett": 0.6, "cura": 0.65},
	{"nome": "Il Bambino", "corto": "Bambino", "lett": 0.8, "cura": 0.45},
]

## centro delle caselle 0-30 sul tabellone (immagine 910 x 904 pixel)
const PERCORSO := [
	Vector2(452, 78), Vector2(447, 222), Vector2(598, 250), Vector2(634, 117), Vector2(786, 103),
	Vector2(788, 240), Vector2(793, 390), Vector2(657, 381), Vector2(525, 386), Vector2(533, 507),
	Vector2(659, 514), Vector2(783, 548), Vector2(788, 666), Vector2(806, 792), Vector2(658, 758),
	Vector2(614, 647), Vector2(457, 632), Vector2(302, 647), Vector2(242, 767), Vector2(118, 801),
	Vector2(120, 677), Vector2(124, 551), Vector2(238, 516), Vector2(358, 507), Vector2(361, 374),
	Vector2(244, 371), Vector2(119, 350), Vector2(126, 231), Vector2(137, 107), Vector2(270, 119),
	Vector2(299, 232),
]

static func primo_id(mazzo: String) -> int:
	var t := 0
	for m in MAZZI:
		if m.id == mazzo:
			return t
		t += m.n
	return -1

static func totale_carte() -> int:
	var t := 0
	for m in MAZZI:
		t += m.n
	return t

## percorso del file della carta (relativo alla cartella web/)
static func file_carta(id: int) -> String:
	var t := 0
	for m in MAZZI:
		if id < t + m.n:
			return "carte/%s/%03d.webp" % [m.id, id - t]
		t += m.n
	return "carte/dorso.webp"

static func mazzo_di(id: int) -> String:
	var t := 0
	for m in MAZZI:
		if id < t + m.n:
			return m.nome
		t += m.n
	return ""
