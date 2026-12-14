extends SceneTree
## Partite automatiche tutte IA: controlla che le regole non si blocchino e che i punteggi tornino.
## Uso: godot --headless --path . -s tests/sim.gd -- [corto]

func _init() -> void:
	var corto := "corto" in OS.get_cmdline_user_args()
	var partite := 6 if corto else 40
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	IA.carica()
	print("IA con impronte: ", IA.attiva(), " vocabolario ", IA.parole.size())
	var vittorie := {}
	var errori := 0
	var narr_tot := 0.0
	var narr_n := 0
	var casi := {}
	for p in partite:
		var n := 3 + p % 6
		var gs: Array = []
		for i in n:
			gs.append({"nome": Regole.PERSONAGGI[i].nome, "colore": i, "tipo": "ia", "pers": i})
		var m := Motore.new()
		var mazzi := ["base", "odyssey"] if n >= 6 else ["base"]
		m.nuova(gs, {"mazzi": mazzi, "traguardo": 30, "odyssey": p % 2 == 0}, 100 + p)
		var passi := 0
		while m.s.fase != "fine" and passi < 2000:
			passi += 1
			var e := ""
			match m.s.fase:
				"narratore":
					var g: Dictionary = m.s.gioc[m.s.narr]
					var d := IA.narra(g.mano, Regole.PERSONAGGI[g.pers], rng)
					e = m.narra(d.carta, d.indizio)
					if p < 2:
						print("   ", Regole.file_carta(d.carta), " -> ", d.indizio)
				"carte":
					for i in m.mancano():
						var g: Dictionary = m.s.gioc[i]
						e = m.gioca(i, IA.gioca(g.mano, m.s.indizio, m.carte_da_giocare(), Regole.PERSONAGGI[g.pers], rng))
						if e != "":
							break
				"voto":
					for i in m.mancano():
						var st: Dictionary = m.s.stat.get(str(m.s.narr), {"t": 0, "trov": 0.0})
						var stile: float = 0.5 if st.t == 0 else st.trov / st.t
						e = m.vota(i, IA.vota(m.s.tavolo, m.proprie(i), m.s.indizio, stile, m.voti_max(), Regole.PERSONAGGI[m.s.gioc[i].pers], rng))
						if e != "":
							break
				"esito":
					casi[m.s.esito.caso] = casi.get(m.s.esito.caso, 0) + 1
					if m.s.esito.caso == "alcuni":
						narr_tot += 1
					narr_n += 1
					m.prossimo()
			if e != "":
				print("ERRORE: ", e, " fase ", m.s.fase)
				errori += 1
				break
			# controllo: nessuna carta persa o duplicata
		var tutte: Array = m.s.pesca + m.s.scarti
		for g in m.s.gioc:
			tutte += g.mano
		var unici := {}
		for c in tutte:
			unici[c] = true
		if unici.size() != tutte.size():
			print("ERRORE: carte duplicate")
			errori += 1
		var v := m.vincitori()
		print("partita %d: %d giocatori, %d turni, vince %s con %d punti" % [p, n, m.s.turno, m.nome(v[0]), m.s.gioc[v[0]].punti])
		vittorie[m.nome(v[0])] = vittorie.get(m.nome(v[0]), 0) + 1
		if m.s.fase != "fine":
			print("ERRORE: partita bloccata")
			errori += 1
	print("Narratore a segno (alcuni ma non tutti): %.0f%%" % (100.0 * narr_tot / maxf(1, narr_n)))
	print("esiti: ", casi)
	print("vittorie: ", vittorie)
	print("errori: ", errori)
	quit(1 if errori else 0)
