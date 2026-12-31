extends Node
## Abertura — "Duck Dream Studio": fade in, sustentação, fade out.
## Toque/clique/tecla encerra a espera; headless (CI) pula direto para o menu.

const DUR_IN := 1.15
const HOLD := 1.5
const DUR_OUT := 0.9

var _marca: TextureRect = null
var _tween: Tween = null
var _pulou := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	var fundo := ColorRect.new()
	fundo.color = Color(0.039, 0.039, 0.047, 1.0)   # #0A0A0C, o do boot
	fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	fundo.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var camada := CanvasLayer.new()
	camada.layer = 128
	camada.add_child(fundo)
	add_child(camada)

	var tex := load("res://assets/splash_texto.png") as Texture2D
	if tex == null:
		_trocar.call_deferred()
		return

	_marca = TextureRect.new()
	_marca.texture = tex
	_marca.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_marca.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_marca.set_anchors_preset(Control.PRESET_FULL_RECT)
	_marca.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_marca.mouse_filter = Control.MOUSE_FILTER_IGNORE
	camada.add_child(_marca)

	if DisplayServer.get_name() == "headless":
		_trocar.call_deferred()
		return

	_tween = create_tween()
	_tween.tween_property(_marca, "modulate:a", 1.0, DUR_IN) \
		.from(0.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_interval(HOLD)
	_tween.tween_property(_marca, "modulate:a", 0.0, DUR_OUT) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_callback(_trocar)


func _unhandled_input(event: InputEvent) -> void:
	if _marca == null or _pulou:
		return
	var apertou := false
	if event is InputEventScreenTouch:
		apertou = event.pressed
	elif event is InputEventMouseButton:
		apertou = event.pressed
	elif event is InputEventKey:
		apertou = event.pressed and not event.echo
	if not apertou:
		return
	_pulou = true
	if _tween != null and _tween.is_valid():
		_tween.kill()
	var saida := create_tween()
	saida.tween_property(_marca, "modulate:a", 0.0, 0.28) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	saida.tween_callback(_trocar)


func _trocar() -> void:
	get_tree().change_scene_to_file("res://scenes/main.tscn")
