extends SceneTree
## Prints do jogo para a CI (xvfb + renderização por software).
## Salva PNGs em user://prints e falha se o chão não aparecer: compara o
## quadro com e sem a malha do terreno.
## Também publica um mosaico pequeno em anotações ::notice (base64 em partes),
## legível pela API mesmo sem baixar o artefato.

const PASTA := "user://prints"
const PEDACO := 3900
const MAX_PEDACOS := 9

var _rodou := false
var _falhou := false
var _fotos: Array[Image] = []


func _process(_dt: float) -> bool:
	if not _rodou:
		_rodou = true
		_rodar()
	return false


func _rodar() -> void:
	root.size = Vector2i(1280, 720)
	load("res://scripts/ajustes.gd").definir_qualidade(2)
	load("res://scripts/ajustes.gd").definir_mostrar_fps(false)
	DirAccess.make_dir_recursive_absolute(PASTA)
	var g = load("res://scripts/world/world_gen.gd")
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame

	# 1) chão no ponto de nascimento, com HUD e botões de toque
	main._iniciar_mundo(12345, {})
	var m = main.mundo
	await _assentar(m)
	await _foto("1-chao")
	_conferir_chao(await _capturar(), await _sem_terreno(m), "nascimento")

	# 2) praça e Grande Relógio
	var v: Vector3 = g.vila(12345)
	var cam := Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	m.add_child(cam)
	cam.position = v + Vector3(17.0, 9.0, -23.0)
	cam.look_at(v + Vector3(0.0, 3.0, 0.0))
	cam.current = true
	await _assentar(m)
	await _foto("2-praca")

	# 3) vila vista do alto
	cam.position = v + Vector3(45.0, 40.0, -55.0)
	cam.look_at(v)
	await _assentar(m)
	await _foto("3-vila-do-alto")

	# 4) qualidade Baixa
	m.hud.escolher_qualidade(0)
	m.jogador._rig._cam.current = true
	await _assentar(m)
	await _foto("4-qualidade-baixa")
	m.hud.escolher_qualidade(2)

	# 5 e 6) celular pequeno com notch: jogo e pausa
	Tela.dpi_forcado = 320
	Tela.insets_forcados = Vector4(60, 0, 0, 0)
	main._ajustar_tela()
	m.hud.alternar_fps()
	await _assentar(m)
	await _foto("5-celular-notch")
	m.hud.alternar_pausa()
	for i in 6:
		await process_frame
	await _foto("6-celular-pausa")
	m.hud.alternar_pausa()
	m.hud.alternar_fps()
	Tela.dpi_forcado = 0
	Tela.insets_forcados = Vector4.ZERO
	main._ajustar_tela()

	# save antigo com o jogador enterrado (só a verificação do chão)
	var sp: Vector3 = g.spawn(12345)
	main._iniciar_mundo(12345, {"player": {
		"x": sp.x, "y": g.altura_malha(12345, sp.x, sp.z) - 6.0, "z": sp.z, "yaw": 2.0}})
	m = main.mundo
	await _assentar(m)
	_conferir_chao(await _capturar(), await _sem_terreno(m), "save enterrado")

	_publicar_mosaico()
	print("PRINTS: %s" % ("FALHOU" if _falhou else "ok"))
	quit(1 if _falhou else 0)


func _assentar(m) -> void:
	# mostra os botões de toque, como no celular (inclui o de pausa)
	m.jogador._touch.visible = true
	for i in 90:
		await physics_frame
	m.hora = 0.42   # fim de manhã: luz boa e comparável
	for i in 4:
		await process_frame


func _capturar() -> Image:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	return img


func _foto(nome: String) -> void:
	var img := await _capturar()
	img.save_png("%s/%s.png" % [PASTA, nome])
	_fotos.append(img)
	print("print salvo: ", nome)


func _sem_terreno(m) -> Image:
	var malha: Node3D = m.get_node("Terreno/Malha")
	malha.visible = false
	for i in 3:
		await process_frame
	var img := await _capturar()
	malha.visible = true
	return img


## Na metade de baixo, quantos pixels dependem do terreno.
func _conferir_chao(com: Image, sem: Image, onde: String) -> void:
	var difere := 0
	var total := 0
	for y in range(com.get_height() / 2, com.get_height(), 4):
		for x in range(0, com.get_width(), 4):
			var a := com.get_pixel(x, y)
			var b := sem.get_pixel(x, y)
			total += 1
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.08:
				difere += 1
	var pct := 100.0 * difere / total
	print("chão %s: terreno ocupa %.0f%% da metade de baixo" % [onde, pct])
	if pct < 25.0:
		_falhou = true
		print("::error title=chao::o chão não aparece (%s: %.0f%%)" % [onde, pct])


func _publicar_mosaico() -> void:
	var mosaico := Image.create_empty(640, 540, false, Image.FORMAT_RGB8)
	for i in _fotos.size():
		var mini_img: Image = _fotos[i].duplicate()
		mini_img.resize(320, 180, Image.INTERPOLATE_LANCZOS)
		mosaico.blit_rect(mini_img, Rect2i(0, 0, 320, 180), Vector2i((i % 2) * 320, (i / 2) * 180))
	var b64 := ""
	for q in [0.7, 0.55, 0.4, 0.3, 0.2]:
		b64 = Marshalls.raw_to_base64(mosaico.save_jpg_to_buffer(q))
		if b64.length() <= PEDACO * MAX_PEDACOS:
			break
	var partes := ceili(b64.length() / float(PEDACO))
	for i in mini(partes, MAX_PEDACOS):
		print("::notice title=mosaico-%d-de-%d::%s" % [i + 1, partes, b64.substr(i * PEDACO, PEDACO)])
