class_name TouchControls
extends Control
## Controles de toque: joystick dinâmico à esquerda, arrasto à direita olha a
## câmera e botões desenhados à mão (pular/correr/interagir/pausa).

signal mover(v: Vector2)
signal pular
signal pular_solto
signal sprint(ativo: bool)
signal olhar(delta: Vector2)
signal interagir
signal pausar

const RAIO_STICK := 62.0      # unidades ≈ dp (ver Tela)
const RAIO_KNOB := 28.0

var _stick_id := -1
var _stick_origem := Vector2.ZERO
var _stick_atual := Vector2.ZERO
var _look_id := -1
var _look_ultima := Vector2.ZERO
var _sprint_on := false
var _pulo_id := -1
var _pode_correr := true
var _usar_visivel := true   # USAR só aparece quando há algo ao alcance

var _botoes: Array[Dictionary] = []
var hud: Hud = null          # para não roubar o toque da hotbar


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = DisplayServer.is_touchscreen_available()
	add_to_group("tela")
	resized.connect(_posicionar_botoes)
	_posicionar_botoes()


## True se o toque cai numa área que a interface (hotbar) consome antes.
func _consumido_pela_ui(pos: Vector2) -> bool:
	if hud != null:
		if hud.modal_aberto():
			return true
		if hud.hotbar_rect().has_point(pos):
			return true
	return false


func _posicionar_botoes() -> void:
	# cantos da área segura (notch); tudo acima da hotbar
	var m := Tela.margens
	var d := size.x - m.z
	var b := size.y - m.w
	_botoes = [
		{"id": "pular", "c": Vector2(d - 64, b - 110), "r": 32.0, "rot": "PULAR"},
		{"id": "correr", "c": Vector2(d - 158, b - 100), "r": 26.0, "rot": "CORRER"},
		{"id": "interagir", "c": Vector2(d - 64, b - 196), "r": 24.0, "rot": "USAR"},
		{"id": "pausar", "c": Vector2(d - 40, m.y + 36), "r": 24.0, "rot": "II"},
	]
	queue_redraw()


func ajustar_tela() -> void:
	_posicionar_botoes()


## Sem energia o CORRER desliga sozinho e fica apagado.
func definir_pode_correr(pode: bool) -> void:
	if pode == _pode_correr:
		return
	_pode_correr = pode
	if not pode and _sprint_on:
		_sprint_on = false
		sprint.emit(false)
	queue_redraw()


## O botão USAR só existe quando há uma ação ao alcance (um por alvo).
func definir_usar(v: bool) -> void:
	if v == _usar_visivel:
		return
	_usar_visivel = v
	queue_redraw()


## Ao pausar, a soltura do dedo não chega aqui: larga tudo.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		for id in [_stick_id, _look_id, _pulo_id]:
			if id >= 0:
				_toque_fim(id)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_toque_iniciou(event.index, event.position)
		else:
			_toque_fim(event.index)
	elif event is InputEventScreenDrag:
		var arrasto := event as InputEventScreenDrag
		if arrasto.index == _stick_id:
			var d := arrasto.position - _stick_origem
			if d.length() > RAIO_STICK:
				d = d.normalized() * RAIO_STICK
			_stick_atual = _stick_origem + d
			mover.emit((_stick_atual - _stick_origem) / RAIO_STICK)
			queue_redraw()
		elif arrasto.index == _look_id:
			olhar.emit(arrasto.position - _look_ultima)
			_look_ultima = arrasto.position


func _toque_iniciou(idx: int, pos: Vector2) -> void:
	if _consumido_pela_ui(pos):
		return
	for b in _botoes:
		if b["id"] == "interagir" and not _usar_visivel:
			continue
		if pos.distance_to(b["c"]) <= b["r"]:
			if b["id"] == "pular":
				_pulo_id = idx
			_apertar(b["id"])
			return
	if pos.x < size.x * 0.45:
		_stick_id = idx
		_stick_origem = pos
		_stick_atual = pos
	else:
		_look_id = idx
		_look_ultima = pos
	queue_redraw()


func _toque_fim(idx: int) -> void:
	if idx == _pulo_id:
		_pulo_id = -1
		pular_solto.emit()
	elif idx == _stick_id:
		_stick_id = -1
		mover.emit(Vector2.ZERO)
	elif idx == _look_id:
		_look_id = -1
	queue_redraw()


func _apertar(id: String) -> void:
	match id:
		"pular":
			pular.emit()
		"correr":
			if not _pode_correr and not _sprint_on:
				return
			_sprint_on = not _sprint_on
			sprint.emit(_sprint_on)
		"interagir":
			interagir.emit()
		"pausar":
			pausar.emit()


func _draw() -> void:
	if not visible:
		return
	if _stick_id >= 0:
		draw_circle(_stick_origem, RAIO_STICK, Color(1, 1, 1, 0.18))
		draw_circle(_stick_origem, RAIO_STICK, Color(0.9, 0.85, 0.7, 0.35), false, 3.0)
		draw_circle(_stick_atual, RAIO_KNOB, Color(0.77, 0.54, 0.23, 0.85))
	for b in _botoes:
		var id := str(b["id"])
		if id == "interagir" and not _usar_visivel:
			continue
		var ativo := id == "correr" and _sprint_on
		var cor := Color(0.77, 0.54, 0.23, 0.85) if ativo else Color(0.12, 0.23, 0.3, 0.62)
		var apagado := id == "correr" and not _pode_correr
		if apagado:
			cor.a = 0.25
		draw_circle(b["c"], b["r"], cor)
		draw_arc(b["c"], b["r"], 0.0, TAU, 40, Color(0.9, 0.85, 0.75, 0.25 if apagado else 0.75), 3.0)
		var rot: String = b["rot"]
		var font := ThemeDB.fallback_font
		var tw := font.get_string_size(rot, HORIZONTAL_ALIGNMENT_CENTER, -1, 18).x
		draw_string(font, b["c"] + Vector2(-tw / 2.0, 6), rot,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.96, 0.93, 0.85, 0.35 if apagado else 1.0))
