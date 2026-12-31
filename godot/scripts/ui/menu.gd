class_name Menu
extends Control
## Menu principal: identidade JOGO (nome/slogan do autoload), Novo Jogo,
## Continuar, Configurações e a caixa de Novidades.

signal novo_jogo
signal continuar_jogo

var _btn_continuar: Button = null
var _margem: MarginContainer = null
var _painel_config: Control = null
var _btn_qualidade: Array[Button] = []
var _btn_fps: Button = null
var _btn_oclusao: Button = null
var _btn_balanco: Button = null
var _btn_auto: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Tema.criar()

	# fundo: a ilha (arte do ícone) escurecida — o texto fica legível
	var fundo := TextureRect.new()
	fundo.texture = load("res://assets/menu_fundo.png") as Texture2D
	fundo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	fundo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fundo)
	var veu := ColorRect.new()
	veu.color = Color(0.04, 0.1, 0.13, 0.38)
	veu.set_anchors_preset(Control.PRESET_FULL_RECT)
	veu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veu)

	var nome: String = Identidade.JOGO["nome"]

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
	linha.add_child(esquerda)

	var l1 := Label.new()
	l1.text = nome.to_upper()
	l1.add_theme_font_size_override("font_size", 44)
	l1.add_theme_color_override("font_color", Tema.CREME)
	l1.add_theme_color_override("font_shadow_color", Color(0.05, 0.1, 0.14))
	l1.add_theme_constant_override("shadow_offset_x", 2)
	l1.add_theme_constant_override("shadow_offset_y", 3)
	esquerda.add_child(l1)

	var slogan := Label.new()
	slogan.text = String(Identidade.JOGO["slogan"]).to_upper()
	slogan.add_theme_font_size_override("font_size", 15)
	slogan.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	slogan.add_theme_color_override("font_color", Tema.AREIA)
	esquerda.add_child(slogan)

	# caixa de novidades, sob o slogan
	var novidades := PanelContainer.new()
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.1, 0.16, 0.2, 0.85)
	estilo.border_color = Tema.LATIAO
	estilo.set_border_width_all(1)
	estilo.set_corner_radius_all(4)
	estilo.content_margin_left = 10.0
	estilo.content_margin_right = 10.0
	estilo.content_margin_top = 6.0
	estilo.content_margin_bottom = 6.0
	novidades.add_theme_stylebox_override("panel", estilo)
	esquerda.add_child(novidades)
	var novidades_texto := Label.new()
	novidades_texto.text = "NOVIDADES — v%s\n· Tidestruck: o jogo tem nome novo\n· Crie machado, lança e vara de pesca\n· Fogueira e abrigo contra chuva e frio\n· O lobo fareja e apanha; cace a carne\n· Derrube árvores: a madeira vira brasa\n· A mochila pesa — carga lenta dói" % Identidade.VERSAO
	novidades_texto.add_theme_font_size_override("font_size", 12)
	novidades_texto.add_theme_color_override("font_color", Tema.AREIA)
	novidades_texto.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	novidades.add_child(novidades_texto)

	var botoes := VBoxContainer.new()
	botoes.alignment = BoxContainer.ALIGNMENT_CENTER
	botoes.custom_minimum_size = Vector2(240, 0)
	botoes.add_theme_constant_override("separation", 12)
	linha.add_child(botoes)

	var b1 := Button.new()
	b1.text = "NOVO JOGO"
	b1.icon = load("res://assets/ui/ui_play.png") as Texture2D
	b1.expand_icon = true
	b1.custom_minimum_size = Vector2(240, 52)
	b1.pressed.connect(func() -> void: novo_jogo.emit())
	botoes.add_child(b1)

	_btn_continuar = Button.new()
	_btn_continuar.text = "CONTINUAR"
	_btn_continuar.icon = load("res://assets/ui/ui_continuar.png") as Texture2D
	_btn_continuar.expand_icon = true
	_btn_continuar.custom_minimum_size = Vector2(240, 52)
	_btn_continuar.pressed.connect(func() -> void: continuar_jogo.emit())
	botoes.add_child(_btn_continuar)

	var b3 := Button.new()
	b3.text = "CONFIGURAÇÕES"
	b3.icon = load("res://assets/ui/ui_config.png") as Texture2D
	b3.expand_icon = true
	b3.custom_minimum_size = Vector2(240, 52)
	b3.pressed.connect(_alternar_config)
	botoes.add_child(b3)

	var versao := Label.new()
	versao.text = Identidade.texto_versao()
	versao.add_theme_font_size_override("font_size", 15)
	versao.add_theme_color_override("font_color", Color(0.6, 0.66, 0.7))
	botoes.add_child(versao)

	_montar_config()
	atualizar_continuar()
	add_to_group("tela")
	ajustar_tela()


func _montar_config() -> void:
	_painel_config = Control.new()
	_painel_config.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_painel_config.visible = false
	var veu := ColorRect.new()
	veu.color = Color(0.04, 0.08, 0.11, 0.7)
	veu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_painel_config.add_child(veu)

	var rolo := ScrollContainer.new()
	rolo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rolo.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rolo.follow_focus = true
	_painel_config.add_child(rolo)
	var centro := CenterContainer.new()
	centro.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centro.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rolo.add_child(centro)
	var caixa := VBoxContainer.new()
	caixa.custom_minimum_size = Vector2(420.0, 0)
	caixa.add_theme_constant_override("separation", 8)
	centro.add_child(caixa)

	var titulo := Label.new()
	titulo.text = "CONFIGURAÇÕES"
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titulo.add_theme_font_size_override("font_size", 24)
	caixa.add_child(titulo)

	var linha_q := HBoxContainer.new()
	linha_q.add_theme_constant_override("separation", 6)
	for i in Ajustes.NOMES.size():
		var bq := Button.new()
		bq.text = Ajustes.NOMES[i]
		bq.custom_minimum_size = Vector2(0, 52)
		bq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bq.toggle_mode = true
		bq.pressed.connect(_escolher_qualidade.bind(i))
		_btn_qualidade.append(bq)
		linha_q.add_child(bq)
	caixa.add_child(linha_q)

	_btn_fps = _alternancia("MOSTRAR FPS", _alternar_fps)
	caixa.add_child(_btn_fps)
	_btn_balanco = _alternancia("BALANÇO DA CÂMERA", _alternar_balanco)
	caixa.add_child(_btn_balanco)
	_btn_auto = _alternancia("QUALIDADE AUTOMÁTICA", _alternar_auto)
	caixa.add_child(_btn_auto)
	_btn_oclusao = _alternancia("OCLUSÃO", _alternar_oclusao)
	caixa.add_child(_btn_oclusao)

	var fechar := Button.new()
	fechar.text = "VOLTAR"
	fechar.custom_minimum_size = Vector2(0, 52)
	fechar.pressed.connect(_alternar_config)
	caixa.add_child(fechar)
	add_child(_painel_config)
	_marcar_config()


func _alternancia(texto: String, ao_tocar: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 52)
	b.pressed.connect(ao_tocar)
	b.set_meta("rotulo", texto)
	return b


func _alternar_config() -> void:
	_painel_config.visible = not _painel_config.visible
	_marcar_config()


func _escolher_qualidade(q: int) -> void:
	Ajustes.definir_qualidade(q)
	_marcar_config()


func _alternar_fps() -> void:
	Ajustes.definir_mostrar_fps(not Ajustes.mostrar_fps())
	_marcar_config()


func _alternar_balanco() -> void:
	Ajustes.definir_balanco(not Ajustes.balanco())
	_marcar_config()


func _alternar_auto() -> void:
	Ajustes.definir_auto_qualidade(not Ajustes.auto_qualidade())
	_marcar_config()


func _alternar_oclusao() -> void:
	Ajustes.definir_oclusao(not Ajustes.oclusao())
	_marcar_config()


func _marcar_config() -> void:
	var q := Ajustes.qualidade()
	for i in _btn_qualidade.size():
		_btn_qualidade[i].set_pressed_no_signal(i == q)
	_btn_fps.text = "MOSTRAR FPS: %s" % ("SIM" if Ajustes.mostrar_fps() else "NÃO")
	_btn_balanco.text = "BALANÇO DA CÂMERA: %s" % ("LIGADO" if Ajustes.balanco() else "DESLIGADO")
	_btn_auto.text = "QUALIDADE AUTOMÁTICA: %s" % ("LIGADA" if Ajustes.auto_qualidade() else "DESLIGADA")
	_btn_oclusao.text = "OCLUSÃO: %s" % ("LIGADA" if Ajustes.oclusao() else "DESLIGADA")


func ajustar_tela() -> void:
	var m := Tela.margens
	_margem.add_theme_constant_override("margin_left", int(m.x) + 40)
	_margem.add_theme_constant_override("margin_top", int(m.y) + 16)
	_margem.add_theme_constant_override("margin_right", int(m.z) + 40)
	_margem.add_theme_constant_override("margin_bottom", int(m.w) + 16)


func atualizar_continuar() -> void:
	if _btn_continuar != null:
		_btn_continuar.disabled = not Partida.existe()
