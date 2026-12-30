class_name Chuva
extends Node3D
## Chuva: filetes finos caindo em caixa ao redor da câmera (uma
## GPUParticles3D só), com rampa de intensidade na entrada/saída.
## O mundo liga/desliga com `definir(ativo)`; segue o olho no _process.

var _particulas: GPUParticles3D = null
var _intensidade := 0.0        # 0…1 (rampa suave)
var _ativo := false
var _olho := Vector3.ZERO
var _altura_chao := 0.0


func _ready() -> void:
	name = "Chuva"
	_particulas = GPUParticles3D.new()
	_particulas.name = "Filetes"
	_particulas.amount = 420
	_particulas.lifetime = 1.15
	_particulas.local_coords = false
	_particulas.position = Vector3(0.0, 9.0, 0.0)
	_particulas.visibility_aabb = AABB(Vector3(-16.0, -14.0, -16.0), Vector3(32.0, 20.0, 32.0))
	_particulas.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD

	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.emission_box_extents = Vector3(13.0, 0.4, 13.0)
	mat.direction = Vector3(0.06, -1.0, 0.04)
	mat.spread = 2.0
	mat.initial_velocity_min = 15.0
	mat.initial_velocity_max = 19.0
	mat.gravity = Vector3.ZERO
	mat.scale_min = 0.7
	mat.scale_max = 1.4
	mat.color = Color(0.62, 0.7, 0.82, 0.55)
	_particulas.process_material = mat
	_particulas.draw_pass_1 = _malha_filete()
	add_child(_particulas)


## Filete: um quad vertical fino com gradiente vertical (ArrayMesh própria).
static func _malha_filete() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.012
	var a := Vector3(-w, 0.32, 0.0)
	var b := Vector3(w, 0.32, 0.0)
	var c := Vector3(w, -0.32, 0.0)
	var d := Vector3(-w, -0.32, 0.0)
	for v in [a, b, c, a, c, d]:
		st.set_color(Color(1.0, 1.0, 1.0, 0.9 if v.y > 0.0 else 0.15))
		st.set_uv(Vector2(0.5, 0.0 if v.y > 0.0 else 1.0))
		st.add_vertex(v)
	st.generate_normals()
	var m := ArrayMesh.new()
	st.commit(m)
	return m


func definir(ativo: bool) -> void:
	_ativo = ativo


func seguir(olho: Vector3) -> void:
	_olho = olho
	global_position = Vector3(olho.x, olho.y + 6.5, olho.z)


func _process(dt: float) -> void:
	# rampa suave: 3 s para a chuva engrossar, 4 s para ralo
	var taxa := 0.33 if _ativo else 0.25
	_intensidade = clampf(_intensidade + (taxa if _ativo else -taxa) * dt, 0.0, 1.0)
	visible = _intensidade > 0.02
	if _particulas != null:
		_particulas.emitting = _ativo or _intensidade > 0.05
		_particulas.amount_ratio = _intensidade


func intensidade() -> float:
	return _intensidade
