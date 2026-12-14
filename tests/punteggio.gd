extends SceneTree
## Controlla il punteggio con casi costruiti a mano (regolamento 2021 e doppio voto di Odyssey).
func _caso(n: int, odyssey: bool, narr: int, tavolo: Array, voti: Dictionary, atteso: Array, nome: String) -> int:
	var m := Motore.new()
	var gs: Array = []
	for i in n:
		gs.append({"nome": "G%d" % i, "colore": i, "tipo": "ia", "pers": i})
	m.nuova(gs, {"mazzi": ["base"], "odyssey": odyssey}, 1)
	m.s.narr = narr
	m.s.cn = 100 + narr
	m.s.tavolo = []
	for di in tavolo:
		m.s.tavolo.append({"c": 100 + di, "di": di})
	m.s.fase = "voto"
	for k in voti:
		var e := m.vota(int(k), voti[k])
		if e != "":
			print(nome, " errore voto: ", e)
			return 1
	var p: Array = m.s.esito.punti
	if p != atteso:
		print("SBAGLIATO ", nome, ": ", p, " atteso ", atteso)
		return 1
	print("ok ", nome, ": ", p)
	return 0

func _init() -> void:
	var err := 0
	# 6 giocatori, Narratore 0, carte nelle caselle 0..5 di proprietà 0..5
	# esempio del regolamento: trovano 1 e 2; 3 vota la carta di 4; 4 vota la carta di 1; 5 vota la carta di 4
	err += _caso(6, false, 0, [0, 1, 2, 3, 4, 5], {"1": [0], "2": [0], "3": [4], "4": [1], "5": [4]}, [3, 4, 3, 0, 2, 0], "esempio regolamento")
	# tutti trovano: Narratore 0, gli altri 2
	err += _caso(4, false, 0, [0, 1, 2, 3], {"1": [0], "2": [0], "3": [0]}, [0, 2, 2, 2], "tutti")
	# nessuno trova: 2 a tutti + bonus per i voti ricevuti
	err += _caso(4, false, 0, [0, 1, 2, 3], {"1": [2], "2": [3], "3": [2]}, [0, 2, 4, 3], "nessuno")
	# Odyssey 7 giocatori: 1 trova con un voto solo (+1), 2 trova con due voti, gli altri sbagliano
	err += _caso(7, true, 0, [0, 1, 2, 3, 4, 5, 6], {"1": [0], "2": [0, 3], "3": [1], "4": [1], "5": [1], "6": [1, 2]}, [3, 7, 4, 1, 0, 0, 0], "odyssey")
	print("errori: ", err)
	quit(err)
