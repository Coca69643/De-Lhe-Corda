class_name Menu
extends Control
## Menu principal: identidade JOGO (nome/slogan do autoload), Dar Corda e
## Continuar — fundo com o anel do relógio desenhado à mão.

signal novo_jogo
signal continuar_jogo

var _btn_continuar: Button = null
var _margem: MarginContainer = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Tema.criar()

	# fundo sólido (o anel vem no _draw por cima)
	var fundo := ColorRect.new()
	fundo.color = Tema.PETROLEO_ES
	fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	fundo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fundo)

	var nome: String = Identidade.JOGO["nome"]
	var partes := nome.to_upper().split(" ")

	# título à esquerda e botões à direita, dentro da área segura
	_margem = MarginContainer.new()
	_margem.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_margem)
	var linha := HBoxContainer.new()
	linha.add_theme_constant_override("separation", 24)
	_margem.add_child(linha)

	var esquerda := VBoxContainer.new()
	esquerda.alignment = BoxContainer.ALIGNMENT_CENTER
	esquerda.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	esquerda.add_theme_constant_override("separation", 0)
	linha.add_child(esquerda)

	var l1 := Label.new()
	l1.text = partes[0] if partes.size() > 0 else nome
	l1.add_theme_font_size_override("font_size", 66)
	l1.add_theme_color_override("font_color", Tema.CREME)
	l1.add_theme_color_override("font_shadow_color", Color(0.05, 0.1, 0.14))
	l1.add_theme_constant_override("shadow_offset_x", 3)
	l1.add_theme_constant_override("shadow_offset_y", 4)
	esquerda.add_child(l1)

	var l2 := Label.new()
	l2.text = " ".join(partes.slice(1)) if partes.size() > 1 else ""
	l2.add_theme_font_size_override("font_size", 66)
	l2.add_theme_color_override("font_color", Tema.LATIAO)
	l2.add_theme_color_override("font_shadow_color", Color(0.05, 0.1, 0.14))
	l2.add_theme_constant_override("shadow_offset_x", 3)
	l2.add_theme_constant_override("shadow_offset_y", 4)
	esquerda.add_child(l2)

	var slogan := Label.new()
	slogan.text = String(Identidade.JOGO["slogan"]).to_upper()
	slogan.add_theme_font_size_override("font_size", 19)
	slogan.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	slogan.add_theme_color_override("font_color", Tema.AREIA)
	esquerda.add_child(slogan)

	var botoes := VBoxContainer.new()
	botoes.alignment = BoxContainer.ALIGNMENT_CENTER
	botoes.custom_minimum_size = Vector2(260, 0)
	botoes.add_theme_constant_override("separation", 14)
	linha.add_child(botoes)

	var b1 := Button.new()
	b1.text = "DAR CORDA"
	b1.custom_minimum_size = Vector2(260, 60)
	b1.pressed.connect(func() -> void: novo_jogo.emit())
	botoes.add_child(b1)

	_btn_continuar = Button.new()
	_btn_continuar.text = "CONTINUAR"
	_btn_continuar.custom_minimum_size = Vector2(260, 60)
	_btn_continuar.pressed.connect(func() -> void: continuar_jogo.emit())
	botoes.add_child(_btn_continuar)

	var versao := Label.new()
	versao.text = Identidade.texto_versao()
	versao.add_theme_font_size_override("font_size", 17)
	versao.add_theme_color_override("font_color", Color(0.6, 0.66, 0.7))
	botoes.add_child(versao)

	atualizar_continuar()
	resized.connect(queue_redraw)
	add_to_group("tela")
	ajustar_tela()


func ajustar_tela() -> void:
	var m := Tela.margens
	_margem.add_theme_constant_override("margin_left", int(m.x) + 40)
	_margem.add_theme_constant_override("margin_top", int(m.y) + 16)
	_margem.add_theme_constant_override("margin_right", int(m.z) + 40)
	_margem.add_theme_constant_override("margin_bottom", int(m.w) + 16)


func atualizar_continuar() -> void:
	if _btn_continuar != null:
		_btn_continuar.disabled = not Partida.existe()


func _draw() -> void:
	# anel gigante do relógio (marca d'água), como o selo do splash
	var c := Vector2(size.x * 0.28, size.y * 0.42)
	var r := size.y * 0.55
	draw_arc(c, r, 0.0, TAU, 72, Color(Tema.LATIAO.r, Tema.LATIAO.g, Tema.LATIAO.b, 0.16), 14.0)
	for i in 12:
		var a := TAU * i / 12.0 - PI / 2.0
		var dir := Vector2(cos(a), sin(a))
		draw_line(c + dir * (r - 34.0), c + dir * (r - 70.0),
			Color(Tema.LATIAO.r, Tema.LATIAO.g, Tema.LATIAO.b, 0.16), 10.0)
	# ponteiros 10:10
	draw_line(c, c + Vector2(-r * 0.42, -r * 0.24), Color(Tema.LATIAO.r, Tema.LATIAO.g, Tema.LATIAO.b, 0.2), 16.0)
	draw_line(c, c + Vector2(r * 0.45, -r * 0.26), Color(Tema.LATIAO.r, Tema.LATIAO.g, Tema.LATIAO.b, 0.2), 16.0)
