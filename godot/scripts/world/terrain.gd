class_name Terreno
extends Node3D
## Malha low-poly desenhada em blocos (o que está fora da vista não é
## processado) + um colisor trimesh estático — o Jolt usa BVH no terreno todo.

const BLOCO := 40   # células por bloco (128 m)

static func cor_bioma(h: float, decl: float, ruido: float) -> Color:
	if h < 0.9:
		return Color(0.84, 0.77, 0.58)                      # areia
	if decl > 0.62 or h > 26.0:
		return Color(0.5, 0.48, 0.44)                       # rocha
	if h > 15.0:
		return Color(0.23, 0.39, 0.2)                       # mata fechada
	var base := Color(0.36, 0.54, 0.27)
	return base.lerp(Color(0.45, 0.6, 0.3), ruido * 0.5 + 0.25)


static func criar(seed_v: int) -> Terreno:
	var t := Terreno.new()
	t.name = "Terreno"

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var g := Gerador.GRADE
	var lado := Gerador.LADO
	var meia := lado / 2.0
	var passo := lado / float(g)

	# amostra alturas uma vez
	var alturas := PackedFloat32Array()
	alturas.resize((g + 1) * (g + 1))
	for iz in range(g + 1):
		for ix in range(g + 1):
			var x := -meia + ix * passo
			var z := -meia + iz * passo
			alturas[iz * (g + 1) + ix] = Gerador.altura(seed_v, x, z)

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v

	for iz in range(g):
		for ix in range(g):
			var x0 := -meia + ix * passo
			var z0 := -meia + iz * passo
			var x1 := x0 + passo
			var z1 := z0 + passo
			var h00 := alturas[iz * (g + 1) + ix]
			var h10 := alturas[iz * (g + 1) + ix + 1]
			var h01 := alturas[(iz + 1) * (g + 1) + ix]
			var h11 := alturas[(iz + 1) * (g + 1) + ix + 1]

			var v00 := Vector3(x0, h00, z0)
			var v10 := Vector3(x1, h10, z0)
			var v01 := Vector3(x0, h01, z1)
			var v11 := Vector3(x1, h11, z1)

			var hx := (h10 + h11 - h00 - h01) / (2.0 * passo)
			var hz := (h01 + h11 - h00 - h10) / (2.0 * passo)
			var decl := clampf(Vector2(hx, hz).length() / 1.6, 0.0, 1.0)
			var hm := (h00 + h10 + h01 + h11) * 0.25
			var ruido := rng.randf()
			var cor := cor_bioma(hm, decl, ruido)

			# dois triângulos por célula, em sentido horário visto de cima
			# (no Godot essa é a face da frente: desenha e colide por cima)
			_tri(st, v00, v11, v01, cor)
			_tri(st, v00, v10, v11, cor)

	st.generate_normals()
	var malha := st.commit()

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true   # cor_bioma() é sRGB; sem isto o chão desbota
	mat.roughness = 0.96
	mat.metallic = 0.0
	t.add_child(_em_blocos(malha, mat, g))

	var col := CollisionShape3D.new()
	col.shape = malha.create_trimesh_shape()
	col.name = "Colisor"
	# o colisor só existe para a física se for filho de um corpo
	var corpo := StaticBody3D.new()
	corpo.name = "Corpo"
	corpo.collision_layer = Props.CAMADA_MUNDO
	corpo.collision_mask = 0
	corpo.add_child(col)
	t.add_child(corpo)
	return t


## Recorta a malha pronta (normais já calculadas, sem emendas) em blocos.
static func _em_blocos(malha: ArrayMesh, mat: Material, g: int) -> Node3D:
	var raiz := Node3D.new()
	raiz.name = "Malha"
	var arr := malha.surface_get_arrays(0)
	var vertices: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var normais: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var cores: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	assert(vertices.size() == g * g * 6, "malha do terreno inesperada")
	for bz in range(0, g, BLOCO):
		for bx in range(0, g, BLOCO):
			var v := PackedVector3Array()
			var n := PackedVector3Array()
			var c := PackedColorArray()
			for iz in range(bz, mini(bz + BLOCO, g)):
				var a := (iz * g + bx) * 6
				var b := (iz * g + mini(bx + BLOCO, g)) * 6
				v.append_array(vertices.slice(a, b))
				n.append_array(normais.slice(a, b))
				c.append_array(cores.slice(a, b))
			var dados := []
			dados.resize(Mesh.ARRAY_MAX)
			dados[Mesh.ARRAY_VERTEX] = v
			dados[Mesh.ARRAY_NORMAL] = n
			dados[Mesh.ARRAY_COLOR] = c
			var parte := ArrayMesh.new()
			parte.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, dados)
			var mi := MeshInstance3D.new()
			mi.mesh = parte
			mi.material_override = mat
			raiz.add_child(mi)
	return raiz


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, cor: Color) -> void:
	st.set_color(cor)
	st.add_vertex(a)
	st.set_color(cor)
	st.add_vertex(b)
	st.set_color(cor)
	st.add_vertex(c)
