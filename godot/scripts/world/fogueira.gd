class_name Fogueira
extends Node3D
## Fogueira: pilha de toras (tronco_caido do mundo), chama em partículas,
## brasa e luz quente com tremular. Grupo "fogueira" — o mundo usa a
## distância para aquecer e para cozinhar.

const RAIO_CALOR := 2.7
const RAIO_USO := 2.4

var _luz: OmniLight3D = null
var _tempo := 0.0


func _ready() -> void:
	name = "Fogueira"
	add_to_group("fogueira")

	# pilha: 4 toras apoiadas num cone baixo + 1 de base
	var malha := Recursos.malha("tronco_caido_lod0")
	var base := MeshInstance3D.new()
	base.mesh = malha
	base.rotation = Vector3(0.0, 0.7, PI / 2.0)
	base.scale = Vector3(0.32, 0.5, 0.32)
	base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(base)
	for i in 4:
		var angulo := TAU * float(i) / 4.0 + 0.4
		var tora := MeshInstance3D.new()
		tora.mesh = malha
		tora.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tora.scale = Vector3(0.26, 0.4, 0.26)
		tora.rotation = Vector3(PI / 4.6, angulo, PI / 2.0 - 0.42)
		tora.position = Vector3(cos(angulo) * 0.24, 0.16, sin(angulo) * 0.24)
		add_child(tora)

	# chama
	var chama := GPUParticles3D.new()
	chama.name = "Chama"
	chama.amount = 46
	chama.lifetime = 0.85
	chama.position = Vector3(0.0, 0.34, 0.0)
	chama.visibility_aabb = AABB(Vector3(-1.0, -0.2, -1.0), Vector3(2.0, 2.4, 2.0))
	chama.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = 0.13
	mat.direction = Vector3(0.0, 1.0, 0.0)
	mat.spread = 16.0
	mat.initial_velocity_min = 1.15
	mat.initial_velocity_max = 1.75
	mat.gravity = Vector3(0.0, 0.9, 0.0)   # flutuando para cima
	mat.scale_min = 0.55
	mat.scale_max = 1.15
	var rampa := Gradient.new()
	rampa.set_color(0, Color(1.0, 0.95, 0.62, 1.0))
	rampa.set_color(1, Color(0.98, 0.42, 0.08, 0.0))
	var textura_rampa := GradientTexture1D.new()
	textura_rampa.gradient = rampa
	mat.color_ramp = textura_rampa
	chama.process_material = mat
	chama.draw_pass_1 = _malha_chama()
	add_child(chama)

	# brasas saltando
	var brasas := GPUParticles3D.new()
	brasas.name = "Brasas"
	brasas.amount = 14
	brasas.lifetime = 0.9
	brasas.position = Vector3(0.0, 0.4, 0.0)
	brasas.visibility_aabb = AABB(Vector3(-1.0, -0.2, -1.0), Vector3(2.0, 2.4, 2.0))
	brasas.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD
	var bmat := ParticleProcessMaterial.new()
	bmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	bmat.emission_sphere_radius = 0.1
	bmat.direction = Vector3(0.0, 1.0, 0.0)
	bmat.spread = 32.0
	bmat.initial_velocity_min = 1.4
	bmat.initial_velocity_max = 2.6
	bmat.gravity = Vector3(0.0, -4.0, 0.0)
	bmat.scale_min = 0.4
	bmat.scale_max = 0.9
	bmat.color = Color(1.0, 0.62, 0.15, 1.0)
	brasas.process_material = bmat
	brasas.draw_pass_1 = _malha_brasa()
	add_child(brasas)

	# luz quente tremulando
	_luz = OmniLight3D.new()
	_luz.name = "Luz"
	_luz.light_color = Color(1.0, 0.6, 0.24)
	_luz.light_energy = 1.7
	_luz.omni_range = 4.6
	_luz.shadow_enabled = false
	_luz.position = Vector3(0.0, 0.75, 0.0)
	add_child(_luz)


static func _malha_chama() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.075
	var h := 0.21
	var a := Vector3(-w, 0.0, 0.0)
	var b := Vector3(w, 0.0, 0.0)
	var c := Vector3(0.0, h, 0.0)
	for v in [a, b, c]:
		st.add_vertex(v)
	var m := ArrayMesh.new()
	st.commit(m)
	return m


static func _malha_brasa() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.02
	var a := Vector3(-w, -w, 0.0)
	var b := Vector3(w, -w, 0.0)
	var c := Vector3(0.0, w * 1.7, 0.0)
	for v in [a, b, c]:
		st.add_vertex(v)
	var m := ArrayMesh.new()
	st.commit(m)
	return m


func _process(dt: float) -> void:
	_tempo += dt
	if _luz != null:
		_luz.light_energy = 1.62 \
			+ 0.38 * sin(_tempo * 9.0) + 0.22 * sin(_tempo * 17.0 + 1.7)


## True se `p` está no raio de calor (ouvindo cozinha) da fogueira.
func cobre(p: Vector3) -> bool:
	return global_position.distance_to(p) <= RAIO_CALOR
