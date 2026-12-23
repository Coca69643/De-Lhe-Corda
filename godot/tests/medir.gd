extends SceneTree
## Conta chamadas de desenho 3D (visíveis + sombras) em 3 pontos de vista.
## Roda também contra a versão anterior do jogo, para o "antes e depois".

var _rodou := false


func _process(_dt: float) -> bool:
	if not _rodou:
		_rodou = true
		_rodar()
	return false


func _rodar() -> void:
	root.size = Vector2i(1280, 720)
	var g = load("res://scripts/world/world_gen.gd")
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var aj = load("res://scripts/ajustes.gd") if ResourceLoader.exists("res://scripts/ajustes.gd") else null
	var niveis := [2, 1, 0] if aj != null else [-1]
	for q in niveis:
		if aj != null:
			aj.definir_qualidade(q)
		main._iniciar_mundo(12345, {})
		var m = main.mundo
		var v: Vector3 = g.vila(12345)
		var cam := Camera3D.new()
		m.add_child(cam)
		cam.fov = 68.0
		var vistas := {
			"nascimento": [],
			"praça": [v + Vector3(17, 9, -23), v + Vector3(0, 3, 0)],
			"do alto": [v + Vector3(45, 40, -55), v],
		}
		var linha := []
		for nome in vistas:
			for i in 40:
				await physics_frame
			m.hora = 0.42
			var jogo: Camera3D = m.jogador._rig._cam
			if vistas[nome].is_empty():
				jogo.current = true
			else:
				cam.far = jogo.far
				cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
				cam.position = vistas[nome][0]
				cam.look_at(vistas[nome][1])
				cam.current = true
			for i in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			var visivel := root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,
					Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
			var sombra := root.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,
					Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
			var tris := root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,
					Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
			linha.append("%s %d+%d sombra, %d tri" % [nome, visivel, sombra, tris])
		print("DRAW %s: %s" % [["BAIXA", "MÉDIA", "ALTA"][q] if q >= 0 else "antes", " | ".join(linha)])
	quit(0)
