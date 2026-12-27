extends SceneTree
## Layout do menu/HUD e toque simulado em 1280x720 e 1600x720 (CI).
## Roda como `--script res://tests/run_layout.gd`: o trabalho começa no
## primeiro frame, quando a janela já está na árvore e dá para redimensionar
## o viewport (headless guarda o tamanho em `DisplayServerHeadless`).

var falhas := 0
var total := 0
var _rodou := false
var _falhei: Array[String] = []


func _process(_dt: float) -> bool:
	if not _rodou:
		_rodou = true
		_rodar()
	return false


func _rodar() -> void:
	print("— layout 1280x720 e 1600x720 —")
	for tam in [Vector2i(1280, 720), Vector2i(1600, 720)]:
		await _teste(tam)
	# aparelhos: [pixels, dpi, insets do notch em px (esq, topo, dir, base)]
	for ap in [
			[Vector2i(2400, 1080), 420, Vector4(110, 0, 0, 0)],
			[Vector2i(2340, 1080), 440, Vector4(0, 0, 100, 0)],
			[Vector2i(1280, 720), 320, Vector4(60, 0, 0, 0)],
			[Vector2i(1600, 720), 280, Vector4(0, 0, 80, 0)],
			[Vector2i(3200, 1440), 560, Vector4(130, 0, 0, 0)]]:
		await _teste_dp(ap[0], ap[1], ap[2])
	if falhas == 0:
		print("RESULTADO: layout ok ✓ (%d verificações)" % total)
	else:
		for nome in _falhei:
			print("  ✗ FALHOU: ", nome)
		print("RESULTADO: FALHOU — %d de %d" % [falhas, total])
	quit(0 if falhas == 0 else 1)


func _ok(cond: bool, nome: String) -> void:
	total += 1
	if cond:
		print("  ✓ ", nome)
	else:
		falhas += 1
		_falhei.append(nome)
		print("  ✗ ", nome)


func _teste(tam: Vector2i) -> void:
	root.size = tam
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	# dois frames: o segundo garante que os containers já ordenaram os
	# filhos (o sort é diferido) na hora de medir e clicar
	await process_frame
	await process_frame
	var tela := root.get_visible_rect().size
	print("▸ tela %s (viewport %s)" % [tam, tela])
	_ok(tela.x == tam.x and tela.y == tam.y, "viewport fica %dx%d" % [tam.x, tam.y])

	var menu: Control = main.menu
	_ok(menu.size.is_equal_approx(tela), "menu preenche o viewport inteiro")

	# só os botões visíveis: o painel de configurações (oculto) também tem
	# botões na árvore e é conferido quando se abre
	var botoes := []
	for b in menu.find_children("*", "Button", true, false):
		if (b as Control).is_visible_in_tree():
			botoes.append(b)
	_ok(botoes.size() == 3, "menu tem 3 botões (NOVO JOGO, CONTINUAR, CONFIGURAÇÕES)")
	for b in botoes:
		var bot: Control = b
		var r := bot.get_global_rect()
		_ok(r.position.x >= -0.5 and r.position.y >= -0.5 \
				and r.end.x <= tela.x + 0.5 and r.end.y <= tela.y + 0.5,
				"botão '%s' inteiro na tela" % bot.text)
		_ok(r.size.y >= 48.0, "botão '%s' com ≥ 48 unidades" % bot.text)

	# toque em NOVO JOGO inicia o mundo
	var dar: Button = null
	for b in botoes:
		if (b as Button).text == "NOVO JOGO":
			dar = b
	_ok(dar != null, "botão NOVO JOGO presente")
	if dar != null:
		_clique(dar.get_global_rect().get_center())
		await process_frame
		_ok(main.mundo != null, "toque em NOVO JOGO inicia o mundo")

	if main.mundo == null:
		main.free()
		return

	# hotbar: embaixo, no centro, inteira na tela
	var touch: TouchControls = main.mundo.jogador._touch
	touch.visible = true
	var hotbar: Control = main.mundo.hud._hotbar
	var hr := hotbar.get_global_rect()
	_ok(hr.position.y >= -0.5 and hr.end.y <= tela.y + 0.5, "hotbar inteiro na tela")
	_ok(hr.size.x >= 48.0 and hr.size.y >= 48.0, "hotbar com ≥ 48 dp")
	_ok(absf((hr.position.x + hr.size.x * 0.5) - tela.x * 0.5) <= 1.0,
			"hotbar centralizado na base")

	# toque na hotbar não pode mover o joystick
	var movidas: Array = []
	touch.mover.connect(func(v: Vector2) -> void: movidas.append(v))
	_toque(hr.get_center())
	_ok(not movidas.any(func(v: Vector2) -> bool: return v.length() > 0.01),
			"toque na hotbar não move o joystick")

	# arrastar na esquerda move o jogador
	var inicio := Vector2(tela.x * 0.18, tela.y * 0.62)
	_toque(inicio)
	_arrasta(inicio, inicio + Vector2(0.0, -70.0))
	_solta(inicio + Vector2(0.0, -70.0))
	_ok(movidas.any(func(v: Vector2) -> bool: return v.length() > 0.1),
			"arrastar na esquerda move o jogador")

	main.free()
	await process_frame


## Toques medidos em dp reais (px físicos ÷ dpi/160) e dentro da área segura.
func _teste_dp(tam: Vector2i, dpi: int, insets: Vector4) -> void:
	Tela.dpi_forcado = dpi
	Tela.insets_forcados = insets
	root.size = tam
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 3:
		await process_frame
	var tela := root.get_visible_rect().size
	var dp_por_un := (tam.y / tela.y) / (dpi / 160.0)
	var m := Tela.margens
	var segura := Rect2(m.x, m.y, tela.x - m.x - m.z, tela.y - m.y - m.w).grow(0.5)
	print("▸ aparelho %s @%d dpi (interface %s, %.2f dp/un)" % [tam, dpi, tela, dp_por_un])

	_conferir(main.menu.find_children("*", "Button", true, false), dp_por_un, segura, "menu")
	main._iniciar_mundo(12345, {})
	for i in 3:
		await process_frame
	var hud = main.mundo.hud
	var touch: TouchControls = main.mundo.jogador._touch
	touch.visible = true

	var areas := {}
	for b in touch._botoes:
		var r: float = b["r"]
		areas[b["id"]] = Rect2(touch.global_position + b["c"] - Vector2(r, r), Vector2(r, r) * 2.0)
	var hr: Rect2 = hud.hotbar_rect()
	for id in areas:
		var a: Rect2 = areas[id]
		_ok(a.size.x * dp_por_un >= 47.9, "%s com %.0f dp" % [id, a.size.x * dp_por_un])
		_ok(segura.encloses(a), "%s dentro da área segura" % id)
		_ok(not a.intersects(hr), "%s não cobre a hotbar" % id)
		for outro in areas:
			if id < outro:
				var folga: float = (a.get_center().distance_to(areas[outro].get_center())
						- (a.size.x + areas[outro].size.x) / 2.0)
				_ok(folga >= 0.0, "%s e %s não se sobrepõem" % [id, outro])
	_ok(56.0 * dp_por_un >= 47.9 and segura.encloses(hr),
			"hotbar: casas de %.0f dp, na área segura" % (56.0 * dp_por_un))
	_ok(segura.encloses(hud._barras.get_global_rect()), "barras na área segura")

	hud.alternar_pausa()
	for i in 3:
		await process_frame
	_conferir(hud._pausa.find_children("*", "Button", true, false), dp_por_un, segura, "pausa")
	hud.alternar_pausa()

	main.free()
	Tela.dpi_forcado = 0
	Tela.insets_forcados = Vector4.ZERO
	Tela.margens = Vector4.ZERO
	root.content_scale_factor = 1.0
	await process_frame


func _conferir(botoes: Array, dp_por_un: float, segura: Rect2, onde: String) -> void:
	_ok(not botoes.is_empty(), "%s tem botões" % onde)
	for b in botoes:
		var btn: Control = b
		# botões de um painel fechado (ex.: configurações) não estão visíveis
		# e não têm geometria confiável — quem abre precisa tocar antes
		if not btn.is_visible_in_tree():
			continue
		var r: Rect2 = btn.get_global_rect()
		var grande: bool = r.size.y * dp_por_un >= 47.9 and r.size.x * dp_por_un >= 47.9
		# conteúdo rolável (pausa/configurações em telas minúsculas) pode
		# ultrapassar a área segura: chega-se rolando até ele
		var rolavel := false
		var no: Node = btn
		while no != null:
			if no is ScrollContainer:
				rolavel = true
				break
			no = no.get_parent()
		var cabe: bool = grande and (rolavel or segura.encloses(r))
		_ok(cabe,
				"%s '%s': %.0f dp de altura, na área segura" % [onde, btn.text, r.size.y * dp_por_un])


# ── entrada simulada ──────────────────────────────────────────────
func _toque(pos: Vector2, pressionado: bool = true) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = 0
	ev.position = pos
	ev.pressed = pressionado
	root.push_input(ev)


func _arrasta(de: Vector2, para: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = 0
	ev.position = para
	root.push_input(ev)


func _solta(pos: Vector2) -> void:
	_toque(pos, false)


func _clique(pos: Vector2) -> void:
	# o que um toque vira na interface com emulate_mouse_from_touch=true
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = pos
	ev.global_position = pos
	root.push_input(ev)
	var fim := InputEventMouseButton.new()
	fim.button_index = MOUSE_BUTTON_LEFT
	fim.pressed = false
	fim.position = pos
	fim.global_position = pos
	root.push_input(fim)
