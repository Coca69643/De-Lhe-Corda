extends SceneTree
## Layout do menu/HUD e toque simulado em 1280x720 e 1600x720 (CI).
## Roda como `--script res://tests/run_layout.gd`: o trabalho começa no
## primeiro frame, quando a janela já está na árvore e dá para redimensionar
## o viewport (headless guarda o tamanho em `DisplayServerHeadless`).

var falhas := 0
var total := 0
var _rodou := false


func _process(_dt: float) -> bool:
	if not _rodou:
		_rodou = true
		_rodar()
	return false


func _rodar() -> void:
	print("— layout 1280x720 e 1600x720 —")
	for tam in [Vector2i(1280, 720), Vector2i(1600, 720)]:
		await _teste(tam)
	if falhas == 0:
		print("RESULTADO: layout ok ✓ (%d verificações)" % total)
	else:
		print("RESULTADO: FALHOU — %d de %d" % [falhas, total])
	quit(0 if falhas == 0 else 1)


func _ok(cond: bool, nome: String) -> void:
	total += 1
	if cond:
		print("  ✓ ", nome)
	else:
		falhas += 1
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

	for c in menu.find_children("*", "VBoxContainer", true, false):
		print("DIAG vbox ", c.name, " rect=", c.get_global_rect(),
			" anch=", [c.anchor_left, c.anchor_top, c.anchor_right, c.anchor_bottom],
			" off=", [c.offset_left, c.offset_top, c.offset_right, c.offset_bottom])
	print("DIAG menu size=", menu.size, " anch=", [menu.anchor_left, menu.anchor_top, menu.anchor_right, menu.anchor_bottom])
	var botoes := menu.find_children("*", "Button", true, false)
	_ok(botoes.size() == 2, "menu tem 2 botões (sem SOBRE)")
	for b in botoes:
		var bot: Control = b
		var r := bot.get_global_rect()
		_ok(r.position.x >= -0.5 and r.position.y >= -0.5 \
				and r.end.x <= tela.x + 0.5 and r.end.y <= tela.y + 0.5,
				"botão '%s' inteiro na tela" % bot.text)
		_ok(r.size.y >= 48.0, "botão '%s' com ≥ 48 dp" % bot.text)

	for b in botoes:
		print("DIAG btn ", (b as Button).text, " rect=", (b as Control).get_global_rect())
	# toque em DAR CORDA inicia o mundo
	var dar: Button = null
	for b in botoes:
		if (b as Button).text == "DAR CORDA":
			dar = b
	_ok(dar != null, "botão DAR CORDA presente")
	if dar != null:
		_clique(dar.get_global_rect().get_center())
		await process_frame
		_ok(main.mundo != null, "toque em DAR CORDA inicia o mundo")

	if main.mundo == null:
		main.free()
		return

	var raiz: Control = main.mundo.hud._raiz
	print("DIAG raiz=", raiz.get_class(), " size=", raiz.size, " rect=", raiz.get_global_rect(),
		" anch=", [raiz.anchor_left, raiz.anchor_top, raiz.anchor_right, raiz.anchor_bottom])
	# hotbar: embaixo, no centro, inteira na tela
	var touch: TouchControls = main.mundo.jogador._touch
	touch.visible = true
	var hotbar: Control = main.mundo.hud._hotbar
	var hr := hotbar.get_global_rect()
	print("DIAG hotbar rect=", hr, " anch=", [hotbar.anchor_left, hotbar.anchor_top, hotbar.anchor_right, hotbar.anchor_bottom],
		" off=", [hotbar.offset_left, hotbar.offset_top, hotbar.offset_right, hotbar.offset_bottom])
	_ok(hr.position.y >= -0.5 and hr.end.y <= tela.y + 0.5, "hotbar inteiro na tela")
	_ok(hr.size.x >= 48.0 and hr.size.y >= 48.0, "hotbar com ≥ 48 dp")
	_ok(absf((hr.position.x + hr.size.x * 0.5) - tela.x * 0.5) <= 1.0,
			"hotbar centralizado na base")

	print("DIAG touch size=", touch.size, " rect=", touch.get_global_rect())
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
