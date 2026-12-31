class_name Flutuavel
extends Node
## Pedra afunda, galho boia: na água o corpo ganha empuxo e arrasto,
## e a correnteza (rio → mar) empurra o que flutua. Determinístico o
## suficiente para o mundo (não mexe no determinismo da geração).

static var nivel_agua_de: Callable = Callable()   # (x, z) → altura do espelho
static var corrente_de: Callable = Callable()     # (x, z) → Vector3

var tipo := "galho"              # "pedra" afunda, "galho" boia
var _rb: RigidBody3D = null


func _ready() -> void:
	_rb = get_parent() as RigidBody3D


func _physics_process(dt: float) -> void:
	if _rb == null:
		return
	var p := _rb.global_position
	var nivel := 0.0
	if Flutuavel.nivel_agua_de.is_valid():
		var r: Variant = Flutuavel.nivel_agua_de.call(p.x, p.z)
		if r is float or r is int:
			nivel = float(r)
	var profundidade := nivel - p.y
	if profundidade <= -0.35:
		_rb.linear_damp = 0.1
		return
	# dentro d'água (ou quase): arrasto sempre
	_rb.linear_damp = 2.0
	if tipo == "galho" or tipo == "madeira":
		# mola vertical suave: boia quase rente à superfície
		var alvo := nivel + 0.02
		var forca := (alvo - p.y) * 26.0 * _rb.mass - _rb.linear_velocity.y * 5.0 * _rb.mass
		_rb.apply_central_force(Vector3.UP * forca)
	if Flutuavel.corrente_de.is_valid():
		var r2: Variant = Flutuavel.corrente_de.call(p.x, p.z)
		if r2 is Vector3:
			var forca_corr: Vector3 = r2
			var fator := 0.9 if tipo in ["galho", "madeira"] else 0.3
			_rb.apply_central_force(forca_corr * _rb.mass * fator)
