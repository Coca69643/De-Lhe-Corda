extends SceneTree
## Prints do jogo para a CI (xvfb + renderização por software).
## Salva PNGs em user://prints e falha se o chão não aparecer: compara o
## quadro com e sem a malha do terreno.
## Também publica um mosaico pequeno em anotações ::notice (base64 em partes),
## legível pela API mesmo sem baixar o artefato.

const PASTA := "user://prints"
const PEDACO := 3900
const MAX_PEDACOS := 9   # limite de anotações por passo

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
	load("res://scripts/ajustes.gd").definir_auto_qualidade(false)   # prints determinísticos
	load("res://scripts/ajustes.gd").definir_mostrar_fps(false)
	DirAccess.make_dir_recursive_absolute(PASTA)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame

	main._iniciar_mundo(12345, {})
	var m = main.mundo
	var g = m.gerador
	var sp: Vector3 = g.spawn()

	# 1) praia, onde se nasce: terra adentro e um pouco de lado para o mar
	await _ir(m, Vector2(sp.x, sp.z), atan2(sp.x, sp.z) + 0.9, -0.12, 0.42)
	await _foto("1-praia")
	_conferir_chao(await _capturar(), await _sem_terreno(m), "nascimento")
	var dia := _brilho(_fotos[0])

	# save com o jogador enterrado (só a verificação do chão) — cedo, com o
	# GL limpo como no nascimento; no fim da corrida o motorista de raster
	# já acumulou estado e a medida varia abaixo do limiar
	main._iniciar_mundo(12345, {"player": {
		"x": sp.x, "y": g.altura_malha(sp.x, sp.z) - 6.0, "z": sp.z, "yaw": 2.0}})
	m = main.mundo
	await _ir(m, Vector2(sp.x, sp.z), atan2(sp.x, sp.z) + 0.9, -0.12, 0.42)
	await _assentar(m)
	await _foto("10-enterrado")
	_conferir_chao(await _capturar(), await _sem_terreno(m), "save enterrado")

	# 2) mata
	var mata: Vector2 = g.ponto_mata()
	var olhar := _rumo_da_mata(g, mata)
	await _ir(m, mata, olhar, 0.0, 0.42)
	await _foto("2-mata")

	# 3) rio, da margem, olhando rio abaixo
	var a: Vector2 = g.rio_ponto(80.0)
	var b: Vector2 = g.rio_ponto(100.0)
	var lado: Vector2 = (b - a).normalized().orthogonal()
	var margem: Vector2 = a + lado * (g.rio_largura(80.0) + 2.0)
	var rumo: Vector2 = g.rio_ponto(96.0) - margem
	await _ir(m, margem, atan2(-rumo.x, -rumo.y), -0.3, 0.42)
	await _foto("3-rio")

	# 4) noite de lua na praia, olhando para a lua
	await _ir(m, Vector2(sp.x, sp.z), atan2(sp.x, sp.z) + 0.9, -0.05, 0.0)
	var luar: Vector3 = m._lua.global_basis.z
	await _ir(m, Vector2(sp.x, sp.z), atan2(-luar.x, -luar.z), 0.38, 0.0)
	await _foto("4-noite")
	var noite := _brilho(_fotos[3])
	print("::notice title=luz::brilho de dia %.3f · de noite %.3f" % [dia, noite])
	if noite > dia * 0.7 or noite < 0.015:
		_falhou = true
		print("::error title=noite::noite clara demais ou preta (%.3f)" % noite)

	# 5) pausa num celular pequeno com notch
	Tela.dpi_forcado = 320
	Tela.insets_forcados = Vector4(60, 0, 0, 0)
	main._ajustar_tela()
	await _ir(m, mata, atan2(mata.x, mata.y), -0.05, 0.42)
	m.hud.alternar_pausa()
	for i in 6:
		await process_frame
	await _foto("5-pausa")
	m.hud.alternar_pausa()
	Tela.dpi_forcado = 0
	Tela.insets_forcados = Vector4.ZERO
	main._ajustar_tela()

	# 6) mãos em primeira pessoa, segurando uma pedra (golpe no meio)
	var j = m.jogador
	await _ir(m, Vector2(sp.x, sp.z), atan2(sp.x, sp.z) + 3.0, -0.4, 0.42)
	j.segurado = "pedra"
	j.inv["pedra"] = int(j.inv.get("pedra", 0)) + 1
	j.usar_maos("strike")
	for i in 10:
		await physics_frame
	await _foto("6-maos")

	# 7) mochila: grade com pilhas e a Lia em 3D ao lado
	j.inv["fruta"] = 23
	j.inv["pedra"] = 17
	j.inv["galho"] = 5
	m.hud.alternar_inventario()
	for i in 40:
		await process_frame
	await _foto("7-inventario")
	m.hud.alternar_inventario()

	# 8) o menu principal
	main._sair_para_menu()
	for i in 12:
		await process_frame
	await _foto("8-menu")

	# 9) rochas na encosta: procura a ladeira mais íngreme e rochosa
	main._iniciar_mundo(12345, {})
	m = main.mundo
	var g2 = m.gerador
	var melhor_xy := Vector2(sp.x, sp.z)
	var melhor_slope := 0.5
	for ky in range(-8, 9):
		for kx in range(-8, 9):
			var x: float = sp.x + kx * 9.0
			var z: float = sp.z + ky * 9.0
			var sl: float = g2.declive(x, z)
			if sl > melhor_slope:
				var p: Color = g2.pesos(x, z, g2.altura_malha(x, z), sl)
				if p.b > 0.25:
					melhor_slope = sl
					melhor_xy = Vector2(x, z)
	var gx: float = g2.altura_malha(melhor_xy.x + 1.0, melhor_xy.y) - g2.altura_malha(melhor_xy.x - 1.0, melhor_xy.y)
	var gz: float = g2.altura_malha(melhor_xy.x, melhor_xy.y + 1.0) - g2.altura_malha(melhor_xy.x, melhor_xy.y - 1.0)
	var morro_abaixo := Vector2(-gx, -gz).normalized()
	var yaw_encosta := atan2(-morro_abaixo.x, -morro_abaixo.y)
	await _ir(m, melhor_xy, yaw_encosta, -0.5, 0.42)
	await _foto("9-encosta")

	# 10) a Lia de corpo inteiro: uma pose por animação
	main._iniciar_mundo(12345, {})
	m = main.mundo
	var cc: Vector3 = m.gerador.spawn()
	var yaw_lia := atan2(cc.x, cc.z) + 0.6
	var lia_pos := Vector3(cc.x, 0.0, cc.z)
	lia_pos.y = m.gerador.altura_malha(cc.x, cc.z)
	var lia_cena := load("res://assets/lia/lia.glb") as PackedScene
	var lia: Node3D = lia_cena.instantiate() as Node3D
	lia.position = lia_pos
	lia.rotation.y = yaw_lia
	m.add_child(lia)
	var lia_anim: AnimationPlayer = lia.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	m.hud.visible = false
	m.jogador._touch.visible = false
	# câmera 3,6 m atrás da Lia, de frente para ela
	var tras := Vector3(sin(yaw_lia + PI), 0.0, cos(yaw_lia + PI))
	var cam_pos := lia_pos - tras * 3.6
	for clipe in ["idle", "walk", "run", "jump", "fall", "land", "pick", "strike", "swim", "swim_idle"]:
		var anim := lia_anim.get_animation(clipe)
		if anim != null:
			anim.loop_mode = Animation.LOOP_LINEAR
		lia_anim.play(clipe)
		for i in 14:
			await physics_frame
		await _ir(m, Vector2(cam_pos.x, cam_pos.z), atan2(-(lia_pos.x - cam_pos.x), -(lia_pos.z - cam_pos.z)), 0.02, 0.42)
		m.jogador._touch.visible = false
		m.hud.visible = false
		await _foto("10-anim-%s" % clipe)
	lia.queue_free()
	m.hud.visible = true

	# 11) fogueira à noite
	main._iniciar_mundo(12345, {})
	m = main.mundo
	var sp2: Vector3 = m.gerador.spawn()
	await _ir(m, Vector2(sp2.x, sp2.z), atan2(sp2.x, sp2.z) + 3.0, -0.18, 0.9)
	var fx := sp2.x - sin(m.jogador._rig.yaw) * 2.2
	var fz := sp2.z - cos(m.jogador._rig.yaw) * 2.2
	var fogueira_no := Fogueira.new()
	fogueira_no.position = Vector3(fx, m.gerador.altura_malha(fx, fz) + 0.02, fz)
	m.add_child(fogueira_no)
	m.jogador.inv["galho"] = 3
	m.jogador.inv["pedra"] = 2
	for i in 30:
		await physics_frame
	await _foto("11-fogueira")

	# 12) abrigo na areia
	var abrigo_no := Abrigo.new()
	abrigo_no.position = fogueira_no.position + Vector3(-1.7, 0.0, 0.4)
	m.add_child(abrigo_no)
	for i in 10:
		await physics_frame
	await _foto("12-abrigo")

	# 13) o lobo farejando
	var lobo_no := Lobo.new()
	var lpos := Vector3(sp2.x - sin(m.jogador._rig.yaw) * 4.2,
			m.gerador.altura_malha(sp2.x - sin(m.jogador._rig.yaw) * 4.2, sp2.z - cos(m.jogador._rig.yaw) * 4.2) + 0.4,
			sp2.z - cos(m.jogador._rig.yaw) * 4.2)
	lobo_no.position = lpos
	lobo_no.jogador = m.jogador
	m.add_child(lobo_no)
	for i in 25:
		await physics_frame
	await _foto("13-lobo")

	# 14) chuva de temporal
	m._chuva_tempo = 30.0
	m._chuva.definir(true)
	m.definir_hora_do_dia(0.55)
	for i in 55:
		await physics_frame
	await _foto("14-chuva")
	m._chuva.definir(false)
	m._chuva_tempo = 0.0
	m.definir_hora_do_dia(0.42)

	# 15) a bancada de criação aberta
	m.hud.alternar_inventario()
	m.hud._inventario._abrir_criar()
	for i in 12:
		await process_frame
	await _foto("15-criar")
	m.hud._inventario.fechar_criar()
	m.hud.alternar_inventario()


	_publicar_mosaico()
	print("PRINTS: %s" % ("FALHOU" if _falhou else "ok"))
	quit(1 if _falhou else 0)


## Entre 16 rumos, o que tem mais mata pela frente.
func _rumo_da_mata(g, de: Vector2) -> float:
	var melhor := 0.0
	var mais := -1
	for i in 16:
		var yaw := i * TAU / 16.0
		var frente := Vector2(-sin(yaw), -cos(yaw))
		var n := 0
		for d in range(4, 48, 4):
			if g.tem_mata(de.x + frente.x * d, de.y + frente.y * d):
				n += 1
		if n > mais:
			mais = n
			melhor = yaw
	return melhor


func _ir(m, onde: Vector2, yaw: float, pitch: float, hora: float) -> void:
	var j = m.jogador
	j.position = Vector3(onde.x, m.gerador.altura_malha(onde.x, onde.y) + 0.7, onde.y)
	j.velocity = Vector3.ZERO
	j.reset_physics_interpolation()
	j._rig.yaw = yaw
	j._rig.rotation = Vector3(pitch, yaw, 0.0)
	await physics_frame
	m.carregar_tudo(j.position)
	await _assentar(m)
	m.definir_hora_do_dia(hora)
	for i in 4:
		await process_frame


func _brilho(img: Image) -> float:
	var soma := 0.0
	var n := 0
	for y in range(img.get_height() / 4, img.get_height() * 3 / 4, 8):
		for x in range(img.get_width() / 4, img.get_width() * 3 / 4, 8):
			soma += img.get_pixel(x, y).get_luminance()
			n += 1
	return soma / n


func _assentar(m) -> void:
	# mostra os botões de toque, como no celular (inclui o de pausa)
	m.jogador._touch.visible = true
	for i in 60:
		await physics_frame
	m.definir_hora_do_dia(0.42)   # fim de manhã: luz boa e comparável
	for i in 4:
		await process_frame


func _capturar() -> Image:
	# dois frame_post_draw por tentativa: no llvmpipe o sinal pode chegar
	# antes do céu rasterizar. Quadro totalmente preto é recapturado (até 3x).
	var img: Image = null
	for tent in 3:
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		img = root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		if _pico(img) > 0.004:
			break
	return img


## Luminância máxima amostrada — distingue captura boa de quadro preto.
func _pico(img: Image) -> float:
	var m := 0.0
	for y in range(0, img.get_height(), 24):
		for x in range(0, img.get_width(), 24):
			m = maxf(m, img.get_pixel(x, y).get_luminance())
	return m


func _foto(nome: String) -> void:
	var img := await _capturar()
	img.save_png("%s/%s.png" % [PASTA, nome])
	_fotos.append(img)
	print("print salvo: ", nome)


func _sem_terreno(m) -> Image:
	var malhas: Array = m.find_children("Chao*", "MeshInstance3D", true, false)
	for x: MeshInstance3D in malhas:
		x.visible = false
	for i in 3:
		await process_frame
	var img := await _capturar()
	for x: MeshInstance3D in malhas:
		x.visible = true
	return img


## Na metade de baixo, quantos pixels dependem do terreno.
const CHAO_MIN := 25.0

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
	if pct < CHAO_MIN:
		_falhou = true
		print("::error title=chao::o chão não aparece (%s: %.0f%%)" % [onde, pct])


func _publicar_mosaico() -> void:
	var mosaico := Image.create_empty(1280, 1080, false, Image.FORMAT_RGB8)
	for i in _fotos.size():
		var mini_img: Image = _fotos[i].duplicate()
		mini_img.resize(320, 180, Image.INTERPOLATE_LANCZOS)
		var col := i % 4
		var lin := i / 4
		if lin < 6:
			mosaico.blit_rect(mini_img, Rect2i(0, 0, 320, 180), Vector2i(col * 320, lin * 180))
	var b64 := ""
	for q in [0.7, 0.55, 0.4, 0.3, 0.2]:
		b64 = Marshalls.raw_to_base64(mosaico.save_jpg_to_buffer(q))
		if b64.length() <= PEDACO * MAX_PEDACOS:
			break
	var partes := ceili(b64.length() / float(PEDACO))
	for i in mini(partes, MAX_PEDACOS):
		print("::notice title=mosaico-%d-de-%d::%s" % [i + 1, partes, b64.substr(i * PEDACO, PEDACO)])
