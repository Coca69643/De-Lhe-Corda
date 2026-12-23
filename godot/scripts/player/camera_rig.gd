class_name CameraRig
extends SpringArm3D
## Câmera em 3ª pessoa: braço com colisão (não atravessa paredes),
## olhar por mouse (capturado) ou arrasto de toque.

const SENS_MOUSE := 0.0032
const SENS_TOQUE := 0.0045

var yaw := 0.0
var pitch := -0.22
var _cam: Camera3D = null
var _alvo: Node3D = null
var _altura := Vector3.ZERO


func _ready() -> void:
	spring_length = 4.6
	collision_mask = 1 | 4
	margin = 0.25
	rotation = Vector3(pitch, yaw, 0.0)
	_cam = Camera3D.new()
	_cam.current = true
	_cam.fov = 68.0
	add_child(_cam)
	# interpolação de física: o braço fica solto do jogador e segue, a cada
	# quadro, a posição interpolada dele; o olhar não é interpolado
	_alvo = get_parent() as Node3D
	_altura = position
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level = true
	_seguir()


func _process(_dt: float) -> void:
	_seguir()


func _seguir() -> void:
	if _alvo != null and _alvo.is_inside_tree():
		global_position = _alvo.get_global_transform_interpolated().origin + _altura


func olhar(delta: Vector2) -> void:
	yaw -= delta.x * SENS_MOUSE
	pitch = clampf(pitch - delta.y * SENS_MOUSE, -1.15, 0.55)
	rotation.x = pitch
	rotation.y = yaw


func olhar_toque(delta: Vector2) -> void:
	yaw -= delta.x * SENS_TOQUE
	pitch = clampf(pitch - delta.y * SENS_TOQUE, -1.15, 0.55)
	rotation.x = pitch
	rotation.y = yaw


func frente_plano() -> Vector3:
	# direção horizontal para onde a câmera aponta (para o movimento)
	return Vector3(-sin(yaw), 0.0, -cos(yaw)).normalized()


func lateral_plano() -> Vector3:
	return Vector3(cos(yaw), 0.0, -sin(yaw)).normalized()
