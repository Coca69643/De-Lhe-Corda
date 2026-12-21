class_name Menu
extends Control
## Menu principal: identidade JOGO (nome/slogan do autoload), Dar Corda,
## Continuar e Sobre — fundo com o anel do relógio desenhado à mão.

signal novo_jogo
signal continuar_jogo

var _btn_continuar: Button = null
var _sobre: Control = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = Tema.criar()

	# fundo sólido (o anel vem no _draw por cima)
	var fundo := ColorRect.new()
	fundo.color = Tema.PETROLEO_ES
	fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	fundo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fundo)

	var nome: String = Identidade.JOGO["nome"]
	var partes := nome.to_upper().split(" ")

	var esquerda := VBoxContainer.new()
	esquerda.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	esquerda.position = Vector2(72, -90)
	esquerda.size = Vector2(460, 220)
	esquerda.add_theme_constant_override("separation", 0)
	add_child(esquerda)

	var l1 := Label.new()
	l1.text = partes[0] if partes.size() > 0 else nome
	l1.add_theme_font_size_override("font_size", 74)
	l1.add_theme_color_override("font_color", Tema.CREME)
	l1.add_theme_color_override("font_shadow_color", Color(0.05, 0.1, 0.14))
	l1.add_theme_constant_override("shadow_offset_x", 3)
	l1.add_theme_constant_override("shadow_offset_y", 4)
	esquerda.add_child(l1)

	var l2 := Label.new()
	l2.text = " ".join(partes.slice(1)) if partes.size() > 1 else ""
	l2.add_theme_font_size_override("font_size", 74)
	l2.add_theme_color_override("font_color", Tema.LATIAO)
	l2.add_theme_color_override("font_shadow_color", Color(0.05, 0.1, 0.14))
	l2.add_theme_constant_override("shadow_offset_x", 3)
	l2.add_theme_constant_override("shadow_offset_y", 4)
	esquerda.add_child(l2)

	var slogan := Label.new()
	slogan.text = String(Identidade.JOGO["slogan"]).to_upper()
	slogan.add_theme_font_size_override("font_size", 18)
	slogan.add_theme_color_override("font_color", Tema.AREIA)
	esquerda.add_child(slogan)

	var botoes := VBoxContainer.new()
	botoes.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	botoes.position = Vector2(-360, -90)
	botoes.size = Vector2(320, 240)
	botoes.add_theme_constant_override("separation", 14)
	add_child(botoes)

	var b1 := Button.new()
	b1.text = "DAR CORDA"
	b1.custom_minimum_size = Vector2(320, 58)
	b1.pressed.connect(func() -> void: novo_jogo.emit())
	botoes.add_child(b1)

	_btn_continuar = Button.new()
	_btn_continuar.text = "CONTINUAR"
	_btn_continuar.custom_minimum_size = Vector2(320, 58)
	_btn_continuar.pressed.connect(func() -> void: continuar_jogo.emit())
	botoes.add_child(_btn_continuar)

	var b3 := Button.new()
	b3.text = "SOBRE"
	b3.custom_minimum_size = Vector2(320, 58)
	b3.pressed.connect(_abrir_sobre)
	botoes.add_child(b3)

	var versao := Label.new()
	versao.text = Identidade.texto_versao()
	versao.add_theme_font_size_override("font_size", 14)
	versao.add_theme_color_override("font_color", Color(0.6, 0.66, 0.7))
	botoes.add_child(versao)

	_monte_sobre()
	atualizar_continuar()
	resized.connect(queue_redraw)


func atualizar_continuar() -> void:
	if _btn_continuar != null:
		_btn_continuar.disabled = not Partida.existe()


func _abrir_sobre() -> void:
	_sobre.visible = true


func _monte_sobre() -> void:
	_sobre = Control.new()
	_sobre.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sobre.visible = false
	var fundo := ColorRect.new()
	fundo.color = Color(0.03, 0.06, 0.08, 0.8)
	fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sobre.add_child(fundo)

	var painel := PanelContainer.new()
	painel.set_anchors_preset(Control.PRESET_CENTER)
	painel.position = Vector2(-280, -160)
	painel.size = Vector2(560, 320)
	_sobre.add_child(painel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	painel.add_child(v)

	var t := Label.new()
	t.text = "SOBRE O JOGO"
	t.add_theme_font_size_override("font_size", 28)
	v.add_child(t)

	var corpo := Label.new()
	corpo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	corpo.custom_minimum_size = Vector2(500, 0)
	corpo.text = "Uma tempestade sem nome parou o tempo da ilha: os relógios morreram e a noite não quer acabar. Você é um relógio de bolso náufrago — o último que ainda anda.\n\nSobreviva à ilha: coma, beba, forge ferramentas e dê corda no Grande Relógio da praça para o meio-dia voltar.\n\n" + Identidade.texto_versao()
	v.add_child(corpo)

	var fechar := Button.new()
	fechar.text = "FECHAR"
	fechar.pressed.connect(func() -> void: _sobre.visible = false)
	v.add_child(fechar)
	add_child(_sobre)


func _draw() -> void:
	# anel gigante do relógio (marca d'água), como o splash do build web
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
