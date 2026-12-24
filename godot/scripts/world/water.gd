class_name Agua
extends Node3D
## Mar (disco que acompanha o jogador) e rio (faixa que segue o leito).
## O nível da água em cada ponto vem do Gerador.

const NIVEL := 0.0
const ANEIS := 26
const SETORES := 48

var mar: MeshInstance3D = null
var rio: MeshInstance3D = null


static func criar(g: Gerador) -> Agua:
	var a := Agua.new()
	a.name = "Agua"
	a.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	a.mar = a._superficie("Mar", _disco(), 0.11, 0.0)
	a.rio = a._superficie("Rio", _faixa(g), 0.035, 1.2)
	return a


func _superficie(nome: String, malha: ArrayMesh, onda: float, correnteza: float) -> MeshInstance3D:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/agua.gdshader")
	mat.set_shader_parameter("altura_onda", onda)
	mat.set_shader_parameter("correnteza", correnteza)
	var mi := MeshInstance3D.new()
	mi.name = nome
	mi.mesh = malha
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func seguir(p: Vector3) -> void:
	mar.position = Vector3(snappedf(p.x, 8.0), NIVEL, snappedf(p.z, 8.0))


func definir_ceu(cor: Color, luz: float) -> void:
	for s: MeshInstance3D in [mar, rio]:
		var mat := s.material_override as ShaderMaterial
		mat.set_shader_parameter("cor_ceu", cor)
		mat.set_shader_parameter("cor_funda", Color(0.02, 0.17, 0.23) * lerpf(0.25, 1.0, luz))


## Anéis mais densos perto do centro, até o horizonte.
static func _disco() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var raios := PackedFloat32Array([0.0])
	for i in range(1, ANEIS + 1):
		raios.append(2.0 * pow(1.265, i))
	for r in raios:
		for k in SETORES:
			var a := TAU * k / SETORES
			st.set_uv(Vector2.ZERO)
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(cos(a) * r, 0.0, sin(a) * r))
	for i in ANEIS:
		for k in SETORES:
			var a := i * SETORES + k
			var b := i * SETORES + (k + 1) % SETORES
			for v in [a, b, a + SETORES, b, b + SETORES, a + SETORES]:
				st.add_index(v)
	return st.commit()


static func _faixa(g: Gerador) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pontos: Array[Vector2] = []
	var r := Gerador.FONTE - 3.0
	while r <= Gerador.RAIO - 30.0:
		pontos.append(g.rio_ponto(r))
		r += 3.0
	for i in pontos.size():
		var p := pontos[i]
		var frente := (pontos[mini(i + 1, pontos.size() - 1)] - pontos[maxi(i - 1, 0)]).normalized()
		var lado := Vector2(-frente.y, frente.x) * g.rio_largura(p.length()) * 0.96
		var nivel := g.rio_nivel(p.length()) + 0.02
		for s in [-1.0, 1.0]:
			var q: Vector2 = p + lado * s
			# UV = direção da correnteza (usada pelo shader)
			st.set_uv(frente)
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(q.x, nivel, q.y))
	for i in pontos.size() - 1:
		var a := i * 2
		for v in [a, a + 2, a + 1, a + 1, a + 2, a + 3]:
			st.add_index(v)
	return st.commit()
