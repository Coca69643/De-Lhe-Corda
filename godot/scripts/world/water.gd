class_name Agua
extends Node3D
## Espelho d'água com ondas no vertex shader + Area3D de empuxo:
## corpos rígidos recebem força de Archimedes proporcional à imersão.

const NIVEL := 0.0

static func criar(lado: float) -> Agua:
	var a := Agua.new()
	a.name = "Agua"

	var malha := PlaneMesh.new()
	malha.size = Vector2(lado, lado)
	malha.subdivide_width = 48
	malha.subdivide_depth = 48

	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_disabled;

uniform vec4 cor_profundo : source_color = vec4(0.06, 0.22, 0.28, 0.88);
uniform vec4 cor_raiz : source_color = vec4(0.19, 0.56, 0.55, 0.8);

void vertex() {
	float onda = sin((VERTEX.x + VERTEX.z) * 0.14 + TIME * 1.4) * 0.12;
	onda += sin(VERTEX.x * 0.31 - TIME * 2.1) * 0.05;
	VERTEX.y += onda;
}

void fragment() {
	float v = clamp(VERTEX.y * 3.0 + 0.5, 0.0, 1.0);
	ALBEDO = mix(cor_profundo.rgb, cor_raiz.rgb, v);
	ROUGHNESS = 0.08;
	METALLIC = 0.1;
	ALPHA = mix(cor_profundo.a, cor_raiz.a, v);
	SPECULAR = 0.6;
}
"""
	mat.shader = sh
	var mesh := MeshInstance3D.new()
	mesh.name = "Superficie"
	mesh.mesh = malha
	mesh.material_override = mat
	mesh.position.y = NIVEL
	a.add_child(mesh)
	a._malha_mat = mat

	var area := Area3D.new()
	area.name = "AreaAgua"
	area.collision_layer = 0
	area.collision_mask = 2 | 4   # jogador + corpos rígidos
	var caixa := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(lado, 10.0, lado)
	caixa.shape = bx
	caixa.position.y = NIVEL - 4.7
	area.add_child(caixa)
	a.add_child(area)
	a._area = area

	area.body_entered.connect(func(b: Node3D) -> void:
		if b.has_method("entrar_agua"):
			b.entrar_agua(NIVEL, true))
	area.body_exited.connect(func(b: Node3D) -> void:
		if b.has_method("entrar_agua"):
			b.entrar_agua(NIVEL, false))

	return a


var _area: Area3D = null
var _malha_mat: ShaderMaterial = null


func _physics_process(_dt: float) -> void:
	if _area == null:
		return
	for b in _area.get_overlapping_bodies():
		if b is RigidBody3D:
			_empuxo(b as RigidBody3D)


## Força de Archimedes discreta: imersão fracionada → empuxo − peso.
func _empuxo(corpo: RigidBody3D) -> void:
	var frac := clampf((NIVEL + 0.4 - corpo.global_position.y) / 1.6, 0.0, 1.0)
	if frac <= 0.0:
		corpo.linear_damp = 0.0
		return
	var g := 9.8
	var sobe := corpo.mass * g * frac * 1.35 - corpo.mass * g * 0.55
	corpo.apply_central_force(Vector3.UP * maxf(sobe, -corpo.mass * g))
	corpo.linear_damp = 3.5
	# amortecimento angular na água
	corpo.angular_damp = 2.0
