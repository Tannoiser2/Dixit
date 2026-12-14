extends SceneTree
## Schermate del tabellone per controllare l'impaginazione:
## xvfb-run godot --path . --resolution 1920x1080 -s tests/foto.gd -- prova=5 io foto=build/foto/a.png dopo=6 quante=3
## altri parametri: regole=N (apre la pagina N del regolamento), diario
func _init() -> void:
	var par := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		par[kv[0]] = kv[1] if kv.size() > 1 else ""
	var scena = load("res://scenes/main.tscn").instantiate()
	root.add_child(scena)
	await create_timer(0.3).timeout
	if par.has("regole"):
		scena.sovrapposto = "regole"
		scena.pagina_regole = int(par.regole)
	if par.has("ia_scelta"):
		scena.ia_scelta = int(par.ia_scelta)
	if par.has("diario"):
		scena.sovrapposto = "diario"
	var quante := int(par.get("quante", 1))
	for i in quante:
		await create_timer(float(par.get("dopo", 3)) if i == 0 else float(par.get("ogni", par.get("dopo", 3)))).timeout
		if par.has("tutorial_avanti"):
			scena.tut_letto = scena.tut_passo
		await RenderingServer.frame_post_draw
		var f: String = par.get("foto", "build/foto/foto.png")
		if quante > 1:
			f = f.replace(".png", "_%d.png" % i)
		DirAccess.make_dir_recursive_absolute(f.get_base_dir())
		root.get_texture().get_image().save_png(f)
		print("salvata ", f)
	quit()
