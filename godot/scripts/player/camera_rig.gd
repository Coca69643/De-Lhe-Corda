class_name CameraRig
extends SpringArm3D
## Câmera em 3ª pessoa: braço com colisão (não atravessa paredes),
## olhar por mouse (capturado) ou arrasto de toque.

const SENS_MOUSE := 0.0032
const SENS_TOQUE := 0.0045

var yaw := 0.0
var pitch := -0.22
var _cam: Camera3D = null


func _ready() -> void:
	spring_length = 4.6
	collision_mask = 1 | 4
	margin = 0.25
	rotation = Vector3(pitch, yaw, 0.0)
	_cam = Camera3D.new()
	_cam.current = true
	_cam.fov = 68.0
	add_child(_cam)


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
