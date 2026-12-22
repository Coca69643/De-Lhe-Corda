class_name Hud
extends CanvasLayer
## HUD do jogo: barras, mochila, relógio, prompt contextual, notificações,
## pausa e morte. Processa com árvore pausada (process_mode ALWAYS).

var jogador: Player = null
var mundo: Mundo = null

var _raiz: Control = null
var _barras: Control = null
var _hotbar: Control = null
var _relogio_lbl: Label = null
var _prompt: Label = null
var _notif: Label = null
var _pausa: Control = null
var _morte: Control = null
var _notif_tw: Tween = null


static func criar(p: Player, m: Mundo) -> Hud:
	var h := Hud.new()
	h.name = "HUD"
	h.jogador = p
	h.mundo = m
	return h


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_raiz = Control.new()
	_raiz.name = "Raiz"
	_raiz.set_anchors_preset(Control.PRESET_FULL_RECT)
	_raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raiz.theme = Tema.criar()
	add_child(_raiz)

	_barras = _Barras.new()
	_barras.hud = self
	_raiz.add_child(_barras)

	_hotbar = _Hotbar.new()
	_hotbar.hud = self
	_raiz.add_child(_hotbar)

	_relogio_lbl = Label.new()
	_relogio_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	# termina antes do botão de pausa (que ocupa os últimos 80 px)
	_relogio_lbl.position = Vector2(-336, 14)
	_relogio_lbl.size = Vector2(240, 44)
	_relogio_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_relogio_lbl.add_theme_font_size_override("font_size", 30)
	_relogio_lbl.add_theme_color_override("font_color", Tema.CREME)
	_relogio_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	_relogio_lbl.text = "06:00"
	_raiz.add_child(_relogio_lbl)

	_prompt = Label.new()
	_prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.position = Vector2(-260, -150)
	_prompt.size = Vector2(520, 40)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_font_size_override("font_size", 20)
	_prompt.add_theme_color_override("font_color", Tema.LATIAO)
	_prompt.text = ""
	_raiz.add_child(_prompt)

	_notif = Label.new()
	_notif.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_notif.position = Vector2(-330, 64)
	_notif.size = Vector2(660, 40)
	_notif.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notif.add_theme_font_size_override("font_size", 19)
	_notif.modulate.a = 0.0
	_raiz.add_child(_notif)

	_monte_pausa()
	_monte_morte()


func _monte_pausa() -> void:
	_pausa = Control.new()
	_pausa.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pausa.visible = false
	var fundo := ColorRect.new()
	fundo.color = Color(0.04, 0.08, 0.11, 0.72)
	fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pausa.add_child(fundo)

	var caixa := VBoxContainer.new()
	caixa.set_anchors_preset(Control.PRESET_CENTER)
	caixa.position = Vector2(-170, -120)
	caixa.size = Vector2(340, 260)
	caixa.add_theme_constant_override("separation", 16)
	_pausa.add_child(caixa)

	var titulo := Label.new()
	titulo.text = "PAUSA"
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titulo.add_theme_font_size_override("font_size", 34)
	caixa.add_child(titulo)

	var b1 := Button.new()
	b1.text = "CONTINUAR"
	b1.pressed.connect(alternar_pausa)
	caixa.add_child(b1)

	var b2 := Button.new()
	b2.text = "SALVAR E SAIR"
	b2.pressed.connect(func() -> void:
		mundo.salvar()
		get_tree().paused = false
		mundo.sair_para_menu.emit())
	caixa.add_child(b2)
	_raiz.add_child(_pausa)


func _monte_morte() -> void:
	_morte = Control.new()
	_morte.set_anchors_preset(Control.PRESET_FULL_RECT)
	_morte.visible = false
	var fundo := ColorRect.new()
	fundo.color = Color(0.1, 0.05, 0.04, 0.85)
	fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_morte.add_child(fundo)

	var caixa := VBoxContainer.new()
	caixa.set_anchors_preset(Control.PRESET_CENTER)
	caixa.position = Vector2(-190, -110)
	caixa.size = Vector2(380, 240)
	caixa.add_theme_constant_override("separation", 18)
	_morte.add_child(caixa)

	var titulo := Label.new()
	titulo.text = "A ILHA TE ENGOLOU"
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titulo.add_theme_font_size_override("font_size", 32)
	titulo.add_theme_color_override("font_color", Tema.FERRUGEM)
	caixa.add_child(titulo)

	var sub := Label.new()
	sub.text = "O tempo não perdoa quem descuida da vida."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 16)
	caixa.add_child(sub)

	var b := Button.new()
	b.text = "RENASCER"
	b.pressed.connect(func() -> void:
		_morte.visible = false
		mundo.renascer())
	caixa.add_child(b)
	_raiz.add_child(_morte)


# ── API ───────────────────────────────────────────────────────────
func definir_hora(h: float) -> void:
	var total := int(h * 24.0 * 60.0)
	var hh := (total / 60) % 24
	var mm := total % 60
	_relogio_lbl.text = "%02d:%02d" % [hh, mm]


func notificar(txt: String) -> void:
	_notif.text = txt
	_notif.modulate.a = 1.0
	if _notif_tw != null and _notif_tw.is_valid():
		_notif_tw.kill()
	_notif_tw = create_tween()
	_notif_tw.tween_interval(2.6)
	_notif_tw.tween_property(_notif, "modulate:a", 0.0, 0.7)


func tela_morte() -> void:
	_morte.visible = true
	get_tree().paused = true


func alternar_pausa() -> void:
	if _morte.visible:
		return
	var pausado := not get_tree().paused
	get_tree().paused = pausado
	_pausa.visible = pausado


func _process(_dt: float) -> void:
	if jogador == null:
		return
	# prompt contextual
	var txt := mundo.prompt_atual() if mundo != null else ""
	if txt != "":
		_prompt.text = "F · " + txt if not DisplayServer.is_touchscreen_available() else "USAR · " + txt
	else:
		_prompt.text = ""
	queue_redraw_barras()


## Rect global da hotbar — os controles de toque ignoram toques dentro dele.
func hotbar_rect() -> Rect2:
	if _hotbar == null:
		return Rect2()
	return _hotbar.get_global_rect()


func queue_redraw_barras() -> void:
	if _barras != null:
		_barras.queue_redraw()
	if _hotbar != null:
		_hotbar.queue_redraw()


# ── sub-controles desenhados à mão ────────────────────────────────
class _Barras extends Control:
	var hud: Hud = null

	func _ready() -> void:
		set_anchors_preset(Control.PRESET_TOP_LEFT)
		position = Vector2(14, 14)
		size = Vector2(250, 132)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if hud == null or hud.jogador == null:
			return
		var s := hud.jogador.stats
		var itens := [
			["VIDA", s.vida / Stats.MAX, Tema.FERRUGEM],
			["FOME", s.fome / Stats.MAX, Tema.LATIAO],
			["SEDE", s.sede / Stats.MAX, Tema.VERDE_MAR],
			["ENERGIA", s.energia / Stats.MAX, Tema.AREIA],
		]
		var font := ThemeDB.fallback_font
		for i in itens.size():
			var y := i * 33.0
			var fundo := Rect2(64, y + 4, 176, 18)
			draw_rect(fundo, Color(0.07, 0.13, 0.17, 0.82))
			var frac: float = clampf(itens[i][1], 0.0, 1.0)
			draw_rect(Rect2(64, y + 4, 176.0 * frac, 18.0), itens[i][2])
			draw_rect(fundo, Tema.PETROLEO, false, 2.0)
			draw_string(font, Vector2(0, y + 19), itens[i][0],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Tema.CREME)


class _Hotbar extends Control:
	var hud: Hud = null
	var _ult_toque_ms := -1000000
	var _ult_toque_idx := -1

	func _ready() -> void:
		# embaixo, no centro — ancorado na base da tela. Os offsets são
		# relativos à âncora (0.5, 1.0), então a hotbar fica centralizada na
		# base em qualquer resolução (sem depender do tamanho da tela).
		set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		offset_left = -215.0
		offset_top = -92.0
		offset_right = 215.0
		offset_bottom = -12.0
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _draw() -> void:
		var font := ThemeDB.fallback_font
		for i in 6:
			var x := i * 70.0
			var cor := Tema.LATIAO if i == 0 else Color(0.85, 0.8, 0.68, 0.55)
			draw_rect(Rect2(x, 4, 62, 62), Color(0.07, 0.13, 0.17, 0.85))
			draw_rect(Rect2(x, 4, 62, 62), cor, false, 2.0)
			draw_string(font, Vector2(x + 6, 22), str(i + 1),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.8, 0.78, 0.7))
		if hud != null and hud.jogador != null:
			var n := int(hud.jogador.inv.get("frutas", 0))
			draw_string(font, Vector2(8, 46), "fruta x%d" % n,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Tema.CREME)

	func _gui_input(event: InputEvent) -> void:
		var apertou := false
		var pos := Vector2.ZERO
		if event is InputEventMouseButton and event.pressed \
				and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			apertou = true
			pos = (event as InputEventMouseButton).position
		elif event is InputEventScreenTouch and event.pressed:
			apertou = true
			pos = (event as InputEventScreenTouch).position
		if not apertou:
			return
		# com emulate_mouse_from_touch o mesmo toque chega duas vezes
		# (toque cru + mouse emulado) — só o primeiro vale
		var idx := int(pos.x / 70.0)
		var agora := Time.get_ticks_msec()
		if idx == _ult_toque_idx and agora - _ult_toque_ms < 200:
			return
		_ult_toque_ms = agora
		_ult_toque_idx = idx
		if hud != null and hud.mundo != null:
			if idx >= 0 and idx < 6:
				hud.mundo.usar_item(idx)
				hud.queue_redraw_barras()
