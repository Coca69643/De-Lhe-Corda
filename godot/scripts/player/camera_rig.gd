class_name CameraRig
extends Node3D
## Câmera em primeira pessoa nos olhos do jogador: olhar por mouse
## (capturado) ou arrasto de toque.

const SENS_MOUSE := 0.0032
const SENS_TOQUE := 0.0045

var yaw := 0.0
var pitch := -0.05
var _cam: Camera3D = null
var _alvo: Node3D = null
var _altura := Vector3.ZERO

# humanização: balanço, respiração, inclinação, impacto e FOV de corrida
var _t_bob := 0.0
var _impacto := 0.0
var _incl := 0.0
var _fov_ao := 0.0
var _resp := 0.0


func _ready() -> void:
	rotation = Vector3(pitch, yaw, 0.0)
	_cam = Camera3D.new()
	_cam.current = true
	_cam.fov = 68.0
	_cam.near = 0.1
	add_child(_cam)
	# interpolação de física: a câmera fica solta do jogador e segue, a cada
	# quadro, a posição interpolada dele; o olhar não é interpolado
	_alvo = get_parent() as Node3D
	_altura = position
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level = true
	_seguir()


func _process(dt: float) -> void:
	_seguir()
	_humanizar(dt)


## Balanço leve, respiração (cansado e parado), inclinação lateral,
## impacto da aterrissagem e FOV de quem corre. Pode ser desligado.
func _humanizar(dt: float) -> void:
	if _alvo == null or not is_instance_of(_alvo, Player):
		return
	var p := _alvo as Player
	var vel := p.velocity
	var horizontal := Vector2(vel.x, vel.z).length()
	_impacto = move_toward(_impacto, 0.0, dt * 1.6)
	_incl = lerpf(_incl, clampf(-_lateral_vel() * 0.018, -0.06, 0.06), dt * 8.0)
	var corr := p.esta_correndo()
	_fov_ao = lerpf(_fov_ao, 5.0 if corr else 0.0, dt * 6.0)
	_cam.fov = 68.0 + _fov_ao
	rotation.z = _incl
	if not Ajustes.balanco():
		_cam.position = Vector3(0.0, -_impacto * 0.30, 0.0)
		return
	# passo conforme a velocidade (parado não balança)
	var ritmo := 0.0
	if horizontal > 0.4:
		ritmo = horizontal * (0.34 if horizontal < 5.0 else 0.42)
		_t_bob += dt * ritmo
	var amp := clampf(horizontal / 4.2, 0.0, 1.0) * (0.030 if horizontal < 5.0 else 0.036)
	# cansado e parado: respira fundo, devagar
	_resp += dt
	var respiro := 0.0
	if horizontal < 0.4 and p.stats.energia < 35.0:
		respiro = sin(_resp * TAU * 0.22) * 0.017
	_cam.position = Vector3(0.0, sin(_t_bob) * amp + respiro - _impacto * 0.30, 0.0)


func _lateral_vel() -> float:
	# componente da velocidade na lateral da câmera (para inclinar o corpo)
	var frente := frente_plano()
	var direita := Vector3(frente.z, 0.0, -frente.x)
	var p := _alvo as Player
	return p.velocity.dot(direita)


## Aterrissagem forte: mergulho da câmera que decai sozinho.
func receber_impacto(f: float) -> void:
	_impacto = maxf(_impacto, f)


func _seguir() -> void:
	if _alvo != null and _alvo.is_inside_tree():
		global_position = _alvo.get_global_transform_interpolated().origin + _altura


func olhar(delta: Vector2) -> void:
	yaw -= delta.x * SENS_MOUSE
	pitch = clampf(pitch - delta.y * SENS_MOUSE, -1.35, 1.35)
	rotation.x = pitch
	rotation.y = yaw


func olhar_toque(delta: Vector2) -> void:
	yaw -= delta.x * SENS_TOQUE
	pitch = clampf(pitch - delta.y * SENS_TOQUE, -1.35, 1.35)
	rotation.x = pitch
	rotation.y = yaw


func frente_plano() -> Vector3:
	# direção horizontal para onde a câmera aponta (para o movimento)
	return Vector3(-sin(yaw), 0.0, -cos(yaw)).normalized()


func lateral_plano() -> Vector3:
	return Vector3(cos(yaw), 0.0, -sin(yaw)).normalized()
