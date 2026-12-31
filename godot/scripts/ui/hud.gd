class_name Hud
extends CanvasLayer
## HUD do jogo: barras, mochila, relógio, prompt contextual, notificações,
## pausa e morte. Processa com árvore pausada (process_mode ALWAYS).

var jogador: Player = null
var mundo: Mundo = null

var _raiz: Control = null
var _barras: Control = null
var _hotbar: Control = null
var _prompt: Label = null
var _notif: Label = null
var _pausa: Control = null
var _morte: Control = null
var _notif_tw: Tween = null
var _fps_lbl: Label = null
var _tempo_fps := 0.0
var _btn_qualidade: Array[Button] = []
var _btn_fps: Button = null
var _btn_oclusao: Button = null
var _btn_balanco: Button = null
var _btn_auto: Button = null
var _medidas: Label = null
var _peso_lbl: Label = null
var _idx_sel := 0
var _inventario: Inventario = null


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

	_fps_lbl = _rotulo(18, Tema.CREME, HORIZONTAL_ALIGNMENT_LEFT)
	_ancorar(_fps_lbl, Control.PRESET_TOP_LEFT, Rect2(14, 148, 150, 28))
	_fps_lbl.visible = Ajustes.mostrar_fps()

	_peso_lbl = _rotulo(15, Color(0.82, 0.86, 0.78), HORIZONTAL_ALIGNMENT_LEFT)
	_ancorar(_peso_lbl, Control.PRESET_TOP_LEFT, Rect2(14, 174, 190, 24))
	_peso_lbl.text = ""


	var mochila := Button.new()
	mochila.text = "MOCHILA"
	mochila.icon = load("res://assets/ui/ui_mochila.png") as Texture2D
	mochila.expand_icon = true
	mochila.custom_minimum_size = Vector2(128, 48)
	mochila.add_theme_font_size_override("font_size", 15)
	_ancorar(mochila, Control.PRESET_CENTER_BOTTOM, Rect2(116, -66, 228, -18))
	mochila.pressed.connect(func() -> void:
		Sfx.clique()
		alternar_inventario())
	_raiz.add_child(mochila)

	_notif = _rotulo(21, Tema.AREIA, HORIZONTAL_ALIGNMENT_CENTER)
	_ancorar(_notif, Control.PRESET_CENTER_TOP, Rect2(-170, 60, 340, 56))
	_notif.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notif.modulate.a = 0.0

	_prompt = _rotulo(21, Tema.LATIAO, HORIZONTAL_ALIGNMENT_CENTER)
	_ancorar(_prompt, Control.PRESET_CENTER_TOP, Rect2(-170, 122, 340, 56))
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_monte_pausa()
	_monte_morte()
	_inventario = Inventario.new()
	_inventario.hud = self
	_inventario.name = "Inventario"
	_raiz.add_child(_inventario)
	add_to_group("tela")
	ajustar_tela()


func ajustar_tela() -> void:
	var m := Tela.margens
	_raiz.offset_left = m.x
	_raiz.offset_top = m.y
	_raiz.offset_right = -m.z
	_raiz.offset_bottom = -m.w


func _rotulo(tamanho: int, cor: Color, alinhamento: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", tamanho)
	l.add_theme_color_override("font_color", cor)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.1, 0.14, 0.9))
	l.add_theme_constant_override("outline_size", 5)
	l.horizontal_alignment = alinhamento
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raiz.add_child(l)
	return l


func _ancorar(c: Control, preset: Control.LayoutPreset, r: Rect2) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = r.position.x
	c.offset_top = r.position.y
	c.offset_right = r.end.x
	c.offset_bottom = r.end.y


## Véu que cobre a tela toda, inclusive as faixas fora da área segura.
func _veu(cor: Color) -> ColorRect:
	var fundo := ColorRect.new()
	fundo.color = cor
	fundo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fundo.offset_left = -400.0
	fundo.offset_top = -400.0
	fundo.offset_right = 400.0
	fundo.offset_bottom = 400.0
	return fundo


func _caixa_central(pai: Control, largura: float) -> VBoxContainer:
	var rolo := ScrollContainer.new()
	rolo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rolo.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rolo.follow_focus = true
	pai.add_child(rolo)
	var centro := CenterContainer.new()
	centro.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centro.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rolo.add_child(centro)
	var caixa := VBoxContainer.new()
	caixa.custom_minimum_size = Vector2(largura, 0)
	caixa.add_theme_constant_override("separation", 6)
	centro.add_child(caixa)
	return caixa


func _botao(txt: String, ao_tocar: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(0, 56)   # ≥ 48 dp (ver Tela)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(ao_tocar)
	return b


func _monte_pausa() -> void:
	_pausa = Control.new()
	_pausa.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pausa.visible = false
	_pausa.add_child(_veu(Color(0.04, 0.08, 0.11, 0.72)))
	var caixa := _caixa_central(_pausa, 420.0)

	var titulo := Label.new()
	titulo.text = "PAUSA"
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titulo.add_theme_font_size_override("font_size", 30)
	caixa.add_child(titulo)

	caixa.add_child(_botao("CONTINUAR", alternar_pausa))

	var linha := HBoxContainer.new()
	linha.add_theme_constant_override("separation", 6)
	for i in Ajustes.NOMES.size():
		var bq := _botao(Ajustes.NOMES[i], escolher_qualidade.bind(i))
		bq.toggle_mode = true
		_btn_qualidade.append(bq)
		linha.add_child(bq)
	caixa.add_child(linha)

	var linha2 := HBoxContainer.new()
	linha2.add_theme_constant_override("separation", 6)
	_btn_fps = _botao("", alternar_fps)
	linha2.add_child(_btn_fps)
	_btn_oclusao = _botao("", alternar_oclusao)
	linha2.add_child(_btn_oclusao)
	caixa.add_child(linha2)

	var linha3 := HBoxContainer.new()
	linha3.add_theme_constant_override("separation", 6)
	_btn_balanco = _botao("", alternar_balanco)
	linha3.add_child(_btn_balanco)
	_btn_auto = _botao("", alternar_auto)
	linha3.add_child(_btn_auto)
	caixa.add_child(linha3)

	_medidas = Label.new()
	_medidas.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_medidas.add_theme_font_size_override("font_size", 16)
	caixa.add_child(_medidas)

	var salvar_btn := _botao("SALVAR E SAIR", func() -> void:
		mundo.salvar()
		get_tree().paused = false
		mundo.sair_para_menu.emit())
	salvar_btn.icon = load("res://assets/ui/ui_salvar.png") as Texture2D
	salvar_btn.expand_icon = true
	caixa.add_child(salvar_btn)
	_raiz.add_child(_pausa)
	_marcar_opcoes()


func escolher_qualidade(q: int) -> void:
	Ajustes.definir_qualidade(q)
	mundo.aplicar_qualidade()
	_marcar_opcoes()


func alternar_fps() -> void:
	Ajustes.definir_mostrar_fps(not Ajustes.mostrar_fps())
	_fps_lbl.visible = Ajustes.mostrar_fps()
	_marcar_opcoes()


func alternar_oclusao() -> void:
	Ajustes.definir_oclusao(not Ajustes.oclusao())
	get_viewport().use_occlusion_culling = Ajustes.oclusao()
	_marcar_opcoes()


func alternar_balanco() -> void:
	Ajustes.definir_balanco(not Ajustes.balanco())
	_marcar_opcoes()


func alternar_auto() -> void:
	Ajustes.definir_auto_qualidade(not Ajustes.auto_qualidade())
	_marcar_opcoes()


func _marcar_opcoes() -> void:
	var q := Ajustes.qualidade()
	for i in _btn_qualidade.size():
		_btn_qualidade[i].set_pressed_no_signal(i == q)
	_btn_fps.text = "MOSTRAR FPS: %s" % ("SIM" if Ajustes.mostrar_fps() else "NÃO")
	_btn_oclusao.text = "OCLUSÃO: %s" % ("LIGADA" if Ajustes.oclusao() else "DESLIGADA")
	_btn_balanco.text = "BALANÇO: %s" % ("LIGADO" if Ajustes.balanco() else "DESLIGADO")
	_btn_auto.text = "QUALIDADE AUTO: %s" % ("LIGADA" if Ajustes.auto_qualidade() else "DESLIGADA")


func _monte_morte() -> void:
	_morte = Control.new()
	_morte.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_morte.visible = false
	_morte.add_child(_veu(Color(0.1, 0.05, 0.04, 0.85)))
	var caixa := _caixa_central(_morte, 420.0)

	var titulo := Label.new()
	titulo.text = "A ILHA TE ENGOLIU"
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titulo.add_theme_font_size_override("font_size", 32)
	titulo.add_theme_color_override("font_color", Tema.FERRUGEM)
	caixa.add_child(titulo)

	var sub := Label.new()
	sub.text = "Fome e sede não esperam."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 19)
	caixa.add_child(sub)

	caixa.add_child(_botao("RENASCER", func() -> void:
		_morte.visible = false
		mundo.renascer()))
	_raiz.add_child(_morte)


# ── API ───────────────────────────────────────────────────────────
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


func alternar_inventario() -> void:
	if _morte.visible:
		return
	var abrindo := not _inventario.visible
	if abrindo:
		_inventario.abrir()
		get_tree().paused = true
	else:
		_inventario.fechar()


## Botão Voltar/ESC: fecha a mochila se estiver aberta. Devolve true se consumiu.
func voltar() -> bool:
	if _inventario != null and _inventario.visible:
		if _inventario.criar_visivel():
			_inventario.fechar_criar()
		else:
			alternar_inventario()
		return true
	return false


## true quando alguma camada modal está na frente do jogo.
func modal_aberto() -> bool:
	if _pausa.visible or _morte.visible:
		return true
	return _inventario != null and _inventario.visible


func alternar_pausa() -> void:
	if _morte.visible:
		return
	var pausado := not get_tree().paused
	get_tree().paused = pausado
	_pausa.visible = pausado


func _process(dt: float) -> void:
	if _pausa.visible and mundo != null:
		var e := mundo.estatisticas()
		_medidas.text = "%d FPS · %d triângulos · %d chamadas de desenho" % [
				Engine.get_frames_per_second(), e["triangulos"], e["chamadas"]]
	_tempo_fps += dt
	if _fps_lbl.visible and _tempo_fps >= 0.5:
		_tempo_fps = 0.0
		_fps_lbl.text = "%d FPS" % Engine.get_frames_per_second()
	if jogador != null and _peso_lbl != null:
		var p: float = jogador.quilos
		var txt := "%.1f kg" % p
		if p >= Compendio.LIMITE_EXAUSTO:
			txt += " — exausto"
		elif p >= Compendio.LIMITE_PESADO:
			txt += " — pesada"
		if _peso_lbl.text != txt:
			_peso_lbl.text = txt
	if jogador == null:
		return
	# prompt contextual
	var txt := mundo.prompt_atual() if mundo != null else ""
	if txt != "":
		_prompt.text = "F · " + txt if not DisplayServer.is_touchscreen_available() else "USAR · " + txt
	else:
		_prompt.text = ""
	if jogador != null and jogador._touch != null:
		jogador._touch.definir_usar(txt != "")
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
		size = Vector2(230, 122)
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
			["CALOR", s.calor / Stats.MAX, Color(0.98, 0.62, 0.28)],
		]
		var font := ThemeDB.fallback_font
		for i in itens.size():
			var y := i * 25.0
			var fundo := Rect2(74, y + 3, 146, 9)
			draw_rect(fundo, Color(0.07, 0.13, 0.17, 0.82))
			var frac: float = clampf(itens[i][1], 0.0, 1.0)
			draw_rect(Rect2(74, y + 3, 146.0 * frac, 9.0), itens[i][2])
			draw_rect(fundo, Tema.PETROLEO, false, 1.5)
			# contorno: o rótulo precisa ser lido contra o céu claro
			draw_string_outline(font, Vector2(0, y + 13), itens[i][0],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 5, Color(0.05, 0.1, 0.14, 0.9))
			draw_string(font, Vector2(0, y + 13), itens[i][0],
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
		offset_left = -100.0
		offset_top = -66.0
		offset_right = 100.0
		offset_bottom = -8.0
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _draw() -> void:
		var font := ThemeDB.fallback_font
		var itens := ["fruta", "pedra", "galho"]
		for i in 3:
			var x := i * 68.0
			var cor := Tema.LATIAO if hud != null and hud._idx_sel == i \
					else Color(0.85, 0.8, 0.68, 0.55)
			draw_rect(Rect2(x, 2, 60, 56), Color(0.07, 0.13, 0.17, 0.85))
			draw_rect(Rect2(x, 2, 60, 56), cor, false, 2.0)
			Icones.desenhar(self, Vector2(x + 30, 24.0), 34.0, itens[i])
			if hud != null and hud.jogador != null:
				var n := int(hud.jogador.inv.get(itens[i][0], 0))
				var rotulo := str(n)
				draw_string_outline(font, Vector2(x + 46, 52), rotulo,
					HORIZONTAL_ALIGNMENT_RIGHT, -1, 16, 4, Color(0, 0, 0, 0.9))
				draw_string(font, Vector2(x + 46, 52), rotulo,
					HORIZONTAL_ALIGNMENT_RIGHT, -1, 16, Tema.CREME)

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
		var idx := int(pos.x / 68.0)
		var agora := Time.get_ticks_msec()
		if idx == _ult_toque_idx and agora - _ult_toque_ms < 200:
			return
		_ult_toque_ms = agora
		_ult_toque_idx = idx
		if hud != null and hud.mundo != null:
			if idx >= 0 and idx < 3:
				hud._idx_sel = idx
				hud.mundo.usar_item(idx)
				hud.queue_redraw_barras()
