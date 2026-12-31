class_name Criar
extends Control
## Bancada de criação: receitas do Compendio com custo e estado (dá para
## criar / faltam itens). Abre por cima da mochila (o inventário pausa).

signal fechado

var hud: Hud = null
var _lista: VBoxContainer = null
var _peso_lbl: Label = null

## Ícone grande da receita (desenhado à mão no _draw).
class _Icone extends Control:
	var tipo := "machado"

	func _ready() -> void:
		custom_minimum_size = Vector2(56.0, 56.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE


	func _draw() -> void:
		Icones.desenhar(self, Vector2(size.x * 0.5, size.y * 0.5), 44.0, tipo)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	theme = Tema.criar()

	var veu := ColorRect.new()
	veu.color = Color(0.02, 0.05, 0.08, 0.62)
	veu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veu.mouse_filter = Control.MOUSE_FILTER_STOP
	veu.gui_input.connect(func(ev: InputEvent) -> void:
		if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed):
			fechar())
	add_child(veu)

	var centro := CenterContainer.new()
	centro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centro)
	var painel := PanelContainer.new()
	painel.custom_minimum_size = Vector2(560.0, 0.0)
	painel.mouse_filter = Control.MOUSE_FILTER_STOP
	centro.add_child(painel)
	var raiz := VBoxContainer.new()
	raiz.add_theme_constant_override("separation", 8)
	painel.add_child(raiz)

	var titulo := Label.new()
	titulo.text = "CRIAR"
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titulo.add_theme_font_size_override("font_size", 26)
	titulo.add_theme_color_override("font_color", Tema.PETROLEO)
	raiz.add_child(titulo)

	_peso_lbl = Label.new()
	_peso_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_peso_lbl.add_theme_font_size_override("font_size", 13)
	_peso_lbl.add_theme_color_override("font_color", Color(0.35, 0.28, 0.18))
	raiz.add_child(_peso_lbl)

	var rolo := ScrollContainer.new()
	rolo.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rolo.follow_focus = true
	rolo.custom_minimum_size = Vector2(0.0, 300.0)
	raiz.add_child(rolo)
	_lista = VBoxContainer.new()
	_lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lista.add_theme_constant_override("separation", 6)
	rolo.add_child(_lista)

	var fechar_btn := Button.new()
	fechar_btn.text = "FECHAR"
	fechar_btn.custom_minimum_size = Vector2(0.0, 52.0)
	fechar_btn.pressed.connect(fechar)
	raiz.add_child(fechar_btn)


func abrir() -> void:
	_atualizar()
	visible = true


func fechar() -> void:
	visible = false
	fechado.emit()


func _atualizar() -> void:
	if hud == null or hud.jogador == null:
		return
	var j := hud.jogador
	var peso := Compendio.peso_total(j.inv)
	_peso_lbl.text = "peso da mochila: %.1f kg" % peso
	for filho in _lista.get_children():
		filho.queue_free()
	for receita in Compendio.RECEITAS:
		_lista.add_child(_linha(receita, j.inv))


func _linha(receita: Dictionary, inv: Dictionary) -> Control:
	var linha := HBoxContainer.new()
	linha.add_theme_constant_override("separation", 10)

	var icone := _Icone.new()
	icone.tipo = str(receita.get("resultado", receita.get("colocar", "fogueira")))
	linha.add_child(icone)

	var meio := VBoxContainer.new()
	meio.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var nome := Label.new()
	nome.text = str(receita["nome"])
	nome.add_theme_font_size_override("font_size", 17)
	nome.add_theme_color_override("font_color", Tema.PETROLEO)
	meio.add_child(nome)
	var desc := Label.new()
	desc.text = str(receita.get("desc", ""))
	desc.add_theme_font_size_override("font_size", 12)
	desc.add_theme_color_override("font_color", Color(0.35, 0.3, 0.24))
	meio.add_child(desc)
	var custo := RichTextLabel.new()
	custo.bbcode_enabled = true
	custo.fit_content = true
	custo.add_theme_font_size_override("normal_font_size", 13)
	custo.text = _texto_custo(inv, receita["custo"])
	meio.add_child(custo)
	linha.add_child(meio)

	var botao := Button.new()
	var pode := Compendio.tem_para(inv, receita["custo"])
	botao.text = "CRIAR"
	botao.custom_minimum_size = Vector2(96.0, 52.0)
	botao.disabled = not pode
	botao.pressed.connect(_criar.bind(str(receita["id"])))
	linha.add_child(botao)
	return linha


func _texto_custo(inv: Dictionary, custo: Dictionary) -> String:
	var pedacos: Array[String] = []
	for tipo in custo:
		var tenho := int(inv.get(tipo, 0))
		var preciso := int(custo[tipo])
		var cor := "3f7a34" if tenho >= preciso else "a33b2a"
		pedacos.append("[color=#%s]%d× %s[/color]" % [cor, preciso, Compendio.nome(tipo).to_lower()])
	return "[center]" + "  ·  ".join(pedacos) + "[/center]"


func _criar(id: String) -> void:
	if hud == null or hud.mundo == null:
		return
	hud.mundo.usar_receita(id)
	if hud._inventario != null and hud._inventario.has_method("_sincronizar"):
		hud._inventario.call("_sincronizar")
	_atualizar()
