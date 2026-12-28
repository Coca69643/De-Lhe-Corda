class_name Inventario
extends Control
## Mochila estilo Minecraft: grade 3×3 (pilhas de 16), toque para usar,
## arrastar para trocar/empilhar, e a Lia inteira em 3D ao lado —
## gire com o dedo (arraste na área da Lia).

const TIPOS := Compendio.TIPOS
const ROTULO := Compendio.ITENS
var _criar: Criar = null
var _peso_lbl: Label = null
const CASAS := 9
const TAM_CELULA := 76.0
const ESPACO := 8.0

var hud: Hud = null

var _grade: Array = []                # CASAS × ({tipo, qtd} | null)
var _celulas: Array[_Celula] = []
var _arrasto := -1                    # casa segurada (-1 = nenhuma)
var _inicio := Vector2.ZERO
var _arrastou := false

var _lia: Node3D = null
var _anim: AnimationPlayer = null
var _cam: Camera3D = null
var _alvo := Vector3(0.0, 0.85, 0.0)
var _yaw := 0.4
var _pitch := 0.18
var _dist := 2.6
var _girando := false
var _ultima := Vector2.ZERO


static func indice_do_tipo(tipo: String) -> int:
	return TIPOS.find(tipo)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	theme = Tema.criar()
	for i in CASAS:
		_grade.append(null)
	_montar()


func _montar() -> void:
	# véu: tocar fora fecha
	var veu := ColorRect.new()
	veu.color = Color(0.03, 0.07, 0.1, 0.66)
	veu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veu.mouse_filter = Control.MOUSE_FILTER_STOP
	veu.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			fechar()
		elif ev is InputEventScreenTouch and ev.pressed:
			fechar())
	add_child(veu)

	# telas pequenas: a mochila rola em vez de clipar
	var rolo := ScrollContainer.new()
	rolo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rolo.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rolo.follow_focus = true
	add_child(rolo)
	var centro := CenterContainer.new()
	centro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centro.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centro.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rolo.add_child(centro)

	var painel := PanelContainer.new()
	painel.custom_minimum_size = Vector2(560.0, 0.0)
	painel.mouse_filter = Control.MOUSE_FILTER_STOP
	centro.add_child(painel)
	var raiz := VBoxContainer.new()
	raiz.add_theme_constant_override("separation", 10)
	painel.add_child(raiz)

	var linha := HBoxContainer.new()
	linha.add_theme_constant_override("separation", 18)
	raiz.add_child(linha)

	# ── coluna da grade ─────────────────────────────────────────────
	var esquerda := VBoxContainer.new()
	esquerda.add_theme_constant_override("separation", 8)
	linha.add_child(esquerda)

	var titulo := Label.new()
	titulo.text = "MOCHILA"
	titulo.add_theme_font_size_override("font_size", 24)
	titulo.add_theme_color_override("font_color", Tema.PETROLEO)
	esquerda.add_child(titulo)

	var grade := Control.new()
	var lado := TAM_CELULA * 3.0 + ESPACO * 2.0
	grade.custom_minimum_size = Vector2(lado, lado)
	grade.mouse_filter = Control.MOUSE_FILTER_STOP
	esquerda.add_child(grade)
	for i in CASAS:
		var cel := _Celula.new()
		var cx := int(i % 3)
		var cy := int(i / 3)
		cel.position = Vector2(cx * (TAM_CELULA + ESPACO), cy * (TAM_CELULA + ESPACO))
		cel.size = Vector2(TAM_CELULA, TAM_CELULA)
		cel.indice = i
		grade.add_child(cel)
		_celulas.append(cel)
	grade.gui_input.connect(_gui_grade.bind(grade))

	var dica := Label.new()
	dica.text = "toque: usar   ·   arraste: mover/empilhar"
	dica.add_theme_font_size_override("font_size", 12)
	dica.add_theme_color_override("font_color", Color(0.35, 0.28, 0.18))
	esquerda.add_child(dica)

	# ── coluna da Lia em 3D ─────────────────────────────────────────
	var col := VBoxContainer.new()
	var sub := SubViewportContainer.new()
	sub.custom_minimum_size = Vector2(215.0, 300.0)
	sub.stretch = true
	sub.mouse_filter = Control.MOUSE_FILTER_STOP
	sub.gui_input.connect(_gui_lia.bind(sub))

	var sv := SubViewport.new()
	sv.own_world_3d = true
	sv.transparent_bg = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.size = Vector2i(430, 600)
	sub.add_child(sv)

	var luz := DirectionalLight3D.new()
	luz.rotation_degrees = Vector3(-32.0, 28.0, 0.0)
	luz.light_energy = 1.35
	sv.add_child(luz)
	var brasa := OmniLight3D.new()
	brasa.light_color = Color(1.0, 0.55, 0.25)
	brasa.light_energy = 3.0
	brasa.omni_range = 5.0
	brasa.position = Vector3(-1.5, 1.3, -1.6)
	sv.add_child(brasa)
	var tela_ := DirectionalLight3D.new()
	tela_.rotation_degrees = Vector3(-10.0, -150.0, 0.0)
	tela_.light_energy = 0.7
	tela_.light_color = Color(0.75, 0.85, 1.0)
	sv.add_child(tela_)

	# tablado sob os pés: pedra bruta de silhueta própria (ArrayMesh) —
	# o orçamento de realismo barra primitivas visíveis (Box/Sphere/Cylinder…)
	var tab_mesh := _tablado()
	var tab := MeshInstance3D.new()
	tab.mesh = tab_mesh
	var tab_mat := StandardMaterial3D.new()
	tab_mat.albedo_color = Color(0.16, 0.2, 0.24)
	tab_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	tab.material_override = tab_mat
	tab.position = Vector3(0.0, -0.04, 0.0)
	sv.add_child(tab)

	_lia = load("res://assets/lia/lia.glb").instantiate()
	_lia.name = "Lia"
	_lia.position = Vector3.ZERO
	_lia.rotation.y = 0.4 + PI / 2.0   # de frente para a câmera inicial
	sv.add_child(_lia)
	var players := _lia.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		_anim = players[0] as AnimationPlayer
		var a := _anim.get_animation("idle")
		if a != null:
			a.loop_mode = Animation.LOOP_LINEAR
		_anim.play("idle")

	_cam = Camera3D.new()
	sv.add_child(_cam)

	var legenda := Label.new()
	legenda.text = "Lia — gire com o dedo"
	legenda.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	legenda.add_theme_font_size_override("font_size", 13)
	legenda.add_theme_color_override("font_color", Color(0.35, 0.28, 0.18))
	col.add_child(sub)
	col.add_child(legenda)
	linha.add_child(col)

	_peso_lbl = Label.new()
	_peso_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_peso_lbl.add_theme_font_size_override("font_size", 13)
	_peso_lbl.add_theme_color_override("font_color", Color(0.3, 0.26, 0.18))
	raiz.add_child(_peso_lbl)

	var linha_botoes := HBoxContainer.new()
	linha_botoes.add_theme_constant_override("separation", 8)
	var criar_btn := Button.new()
	criar_btn.text = "CRIAR"
	criar_btn.icon = load("res://assets/ui/ui_criar.png") as Texture2D
	criar_btn.expand_icon = true
	criar_btn.custom_minimum_size = Vector2(0.0, 52.0)
	criar_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	criar_btn.pressed.connect(_abrir_criar)
	linha_botoes.add_child(criar_btn)
	var fechar_btn := Button.new()
	fechar_btn.text = "FECHAR"
	fechar_btn.custom_minimum_size = Vector2(0.0, 52.0)
	fechar_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fechar_btn.pressed.connect(fechar)
	linha_botoes.add_child(fechar_btn)
	raiz.add_child(linha_botoes)

	# bancada de criação por cima da mochila
	_criar = Criar.new()
	_criar.hud = hud
	_criar.name = "Criar"
	add_child(_criar)


# ── dados ──────────────────────────────────────────────────────────
func _pilhas_do_inv() -> Array:
	var pilhas: Array = []
	if hud == null or hud.jogador == null:
		return pilhas
	for tipo in TIPOS:
		var n := int(hud.jogador.inv.get(tipo, 0))
		while n > 0:
			var leva: int = mini(n, Compendio.pilha_de(tipo))
			pilhas.append({"tipo": tipo, "qtd": leva})
			n -= leva
	return pilhas


## Reconstrói a grade a partir do inventário (ao abrir).
func abrir() -> void:
	_grade = _pilhas_do_inv()
	while _grade.size() < CASAS:
		_grade.append(null)
	_arrasto = -1
	_atualizar_celulas()
	_atualizar_peso()
	visible = true


func fechar() -> void:
	visible = false
	_arrasto = -1
	if get_tree().paused:
		get_tree().paused = false


func _atualizar_celulas() -> void:
	for i in _celulas.size():
		_celulas[i].pilha = _grade[i]
		_celulas[i].selecionada = (i == _arrasto)
		_celulas[i].queue_redraw()


func _contar_grade(tipo: String) -> int:
	var n := 0
	for s in _grade:
		if s != null and s["tipo"] == tipo:
			n += int(s["qtd"])
	return n


## Alinha a grade com o inventário depois de usar um item.
func _atualizar_peso() -> void:
	if hud == null or hud.jogador == null or _peso_lbl == null:
		return
	var peso := Compendio.peso_total(hud.jogador.inv)
	var aviso := ""
	if peso >= Compendio.LIMITE_EXAUSTO:
		aviso = " — EXAUSTO, sem correr"
	elif peso >= Compendio.LIMITE_PESADO:
		aviso = " — pesada, passos lentos"
	_peso_lbl.text = "peso: %.1f kg%s" % [peso, aviso]


func _abrir_criar() -> void:
	if _criar != null:
		_criar.hud = hud
		_criar.abrir()


func criar_visivel() -> bool:
	return _criar != null and _criar.visible


func fechar_criar() -> void:
	if _criar != null:
		_criar.fechar()


func _sincronizar() -> void:
	if hud == null or hud.jogador == null:
		return
	for tipo in TIPOS:
		var falta := int(hud.jogador.inv.get(tipo, 0)) - _contar_grade(tipo)
		if falta > 0:
			# sobra — põe em pilhas existentes do mesmo tipo, senão em casas livres
			var pilha_tipo := Compendio.pilha_de(tipo)
			for i in _grade.size():
				if falta <= 0:
					break
				if _grade[i] != null and _grade[i]["tipo"] == tipo:
					var cabe: int = mini(pilha_tipo - int(_grade[i]["qtd"]), falta)
					_grade[i]["qtd"] = int(_grade[i]["qtd"]) + cabe
					falta -= cabe
			while falta > 0:
				var livre := _grade.find(null)
				if livre < 0:
					break
				var leva: int = mini(falta, pilha_tipo)
				_grade[livre] = {"tipo": tipo, "qtd": leva}
				falta -= leva
		elif falta < 0:
			# faltou — remove de trás para frente
			for i in range(_grade.size() - 1, -1, -1):
				if falta >= 0:
					break
				if _grade[i] != null and _grade[i]["tipo"] == tipo:
					var tira: int = mini(int(_grade[i]["qtd"]), -falta)
					_grade[i]["qtd"] = int(_grade[i]["qtd"]) - tira
					falta += tira
					if int(_grade[i]["qtd"]) <= 0:
						_grade[i] = null
	_atualizar_celulas()
	_atualizar_peso()


# ── interação da grade ─────────────────────────────────────────────
func _casa_em(pos: Vector2) -> int:
	var lado := TAM_CELULA + ESPACO
	var cx := int(pos.x / lado)
	var cy := int(pos.y / lado)
	if cx < 0 or cx > 2 or cy < 0 or cy > 2:
		return -1
	return cy * 3 + cx


func _gui_grade(ev: InputEvent, grade: Control) -> void:
	var pressed := false
	var released := false
	var pos := Vector2.ZERO
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := ev as InputEventMouseButton
		pressed = mb.pressed
		released = not mb.pressed
		pos = mb.position
	elif ev is InputEventScreenTouch:
		var st := ev as InputEventScreenTouch
		pressed = st.pressed
		released = not st.pressed
		pos = st.position
	elif ev is InputEventScreenDrag:
		var sd := ev as InputEventScreenDrag
		if _arrasto >= 0 and sd.position.distance_to(_inicio) > 14.0:
			_arrastou = true
		_atualizar_celulas()
		return
	else:
		return
	if pressed:
		var i := _casa_em(pos)
		if i >= 0 and _grade[i] != null:
			_arrasto = i
			_inicio = pos
			_arrastou = false
	elif released:
		var destino := _casa_em(pos)
		if _arrasto >= 0:
			if not _arrastou and destino == _arrasto:
				_usar(_arrasto)
			elif destino >= 0 and destino != _arrasto:
				_mover(_arrasto, destino)
		_arrasto = -1
		_atualizar_celulas()


func _mover(origem: int, destino: int) -> void:
	var a: Variant = _grade[origem]
	var b: Variant = _grade[destino]
	if a == null:
		return
	if b == null:
		_grade[destino] = a
		_grade[origem] = null
	elif str(b["tipo"]) == str(a["tipo"]):
		var tot := int(a["qtd"]) + int(b["qtd"])
		var maxima := Compendio.pilha_de(str(a["tipo"]))
		if tot <= maxima:
			_grade[destino] = {"tipo": a["tipo"], "qtd": tot}
			_grade[origem] = null
		else:
			_grade[destino] = {"tipo": a["tipo"], "qtd": maxima}
			_grade[origem] = {"tipo": a["tipo"], "qtd": tot - maxima}
	else:
		_grade[destino] = a
		_grade[origem] = b
	Sfx.clique()


func _usar(casa: int) -> void:
	var s: Variant = _grade[casa]
	if s == null or hud == null or hud.mundo == null:
		return
	var idx := indice_do_tipo(str(s["tipo"]))
	if idx < 0:
		return
	hud.mundo.usar_item(idx)   # fruta come; pedra/galho equipa
	_sincronizar()


# ── giro da Lia ────────────────────────────────────────────────────
func _gui_lia(ev: InputEvent, area: Control) -> void:
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_girando = (ev as InputEventMouseButton).pressed
		_ultima = (ev as InputEventMouseButton).position
	elif ev is InputEventScreenTouch:
		var st := ev as InputEventScreenTouch
		_girando = st.pressed
		_ultima = st.position
	elif ev is InputEventMouseMotion and _girando:
		var me := ev as InputEventMouseMotion
		_girar(me.position - _ultima)
		_ultima = me.position
	elif ev is InputEventScreenDrag and _girando:
		var sd := ev as InputEventScreenDrag
		_girar(sd.position - _ultima)
		_ultima = sd.position


func _girar(delta: Vector2) -> void:
	_yaw -= delta.x * 0.011
	_pitch = clampf(_pitch + delta.y * 0.006, -0.12, 0.75)


func _process(_dt: float) -> void:
	if _cam == null:
		return
	var r := _dist * cos(_pitch + 0.28)
	var y := _alvo.y + _dist * sin(_pitch + 0.28)
	_cam.global_position = _alvo + Vector3(sin(_yaw) * r, y - _alvo.y, cos(_yaw) * r)
	_cam.look_at(_alvo, Vector3.UP)


# ── célula desenhada à mão ─────────────────────────────────────────
class _Celula extends Control:
	var indice := -1
	var pilha: Variant = null
	var selecionada := false

	func _draw() -> void:
		var fundo := Color(0.07, 0.13, 0.17, 0.85)
		var borda := Tema.LATIAO if selecionada else Color(0.85, 0.8, 0.68, 0.55)
		draw_rect(Rect2(0, 0, size.x, size.y), fundo)
		draw_rect(Rect2(0, 0, size.x, size.y), borda, false, 2.0 if selecionada else 1.5)
		if pilha != null:
			var tipo := str(pilha["tipo"])
			Icones.desenhar(self, size * 0.5 + Vector2(0.0, -6.0), 40.0, tipo)
			var font := ThemeDB.fallback_font
			var txt := str(int(pilha["qtd"]))
			draw_string_outline(font, Vector2(size.x - 8.0, size.y - 8.0), txt,
				HORIZONTAL_ALIGNMENT_RIGHT, -1, 18, 4, Color(0.0, 0.0, 0.0, 0.9))
			draw_string(font, Vector2(size.x - 8.0, size.y - 8.0), txt,
				HORIZONTAL_ALIGNMENT_RIGHT, -1, 18, Tema.CREME)


## Tablado de pedra bruta: anel irregular de 14 lados, ~8 cm de altura —
## silhueta própria em ArrayMesh (nada de primitivas da lista proibida).
static func _tablado() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240513
	const N := 14
	const ALTURA := 0.08
	var anel: Array[Vector3] = []
	for i in N:
		var ang := TAU * float(i) / float(N)
		var r := 0.9 + rng.randf_range(-0.07, 0.07)
		anel.append(Vector3(cos(ang) * r, 0.0, sin(ang) * r))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var centro := Vector3(0.0, 0.0, 0.0)
	for i in N:
		var j := (i + 1) % N
		st.add_vertex(centro)
		st.add_vertex(anel[j])
		st.add_vertex(anel[i])
	for i in N:
		var j := (i + 1) % N
		var baixo_i := Vector3(anel[i].x, -ALTURA, anel[i].z)
		var baixo_j := Vector3(anel[j].x, -ALTURA, anel[j].z)
		st.add_vertex(anel[i])
		st.add_vertex(baixo_i)
		st.add_vertex(baixo_j)
		st.add_vertex(anel[i])
		st.add_vertex(baixo_j)
		st.add_vertex(anel[j])
	st.generate_normals()
	var malha := ArrayMesh.new()
	st.commit(malha)
	return malha
