class_name Vegetacao
extends RefCounted
## Árvores e arbustos desenhados em MultiMesh por região: poucas chamadas de
## desenho, com malhas e materiais compartilhados. A colisão fica em Props.

const REGIAO := 128.0

var _regioes: Dictionary = {}   # Vector2i → {tipo: [[Transform3D, Color]]}


func adicionar(tipo: String, onde: Vector3, t: Transform3D, cor: Color = Color.WHITE) -> void:
	var chave := Vector2i(floori(onde.x / REGIAO), floori(onde.z / REGIAO))
	if not _regioes.has(chave):
		_regioes[chave] = {}
	if not _regioes[chave].has(tipo):
		_regioes[chave][tipo] = []
	_regioes[chave][tipo].append([t, cor])


static func _esfera(raio: float, altura: float, lados: int, aneis: int) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = raio
	m.height = altura
	m.radial_segments = lados
	m.rings = aneis
	return m


func montar() -> Node3D:
	var tronco := CylinderMesh.new()
	tronco.top_radius = 0.24
	tronco.bottom_radius = 0.34
	tronco.height = 1.0
	tronco.radial_segments = 7
	tronco.material = Props._mat(Color(0.36, 0.26, 0.17), 1.0)
	var copa := _esfera(1.0, 1.5, 8, 5)
	var mat_copa := Props._mat(Color.WHITE, 1.0)
	mat_copa.vertex_color_use_as_albedo = true
	mat_copa.vertex_color_is_srgb = true
	copa.material = mat_copa
	var moita := _esfera(0.85, 1.0, 8, 5)
	moita.material = Props._mat(Color(0.24, 0.4, 0.19), 1.0)
	var fruta := _esfera(0.11, 0.16, 6, 4)
	fruta.material = Props._mat(Color(0.71, 0.33, 0.24), 0.55)
	var malhas := {"tronco": tronco, "copa": copa, "moita": moita, "fruta": fruta}

	var raiz := Node3D.new()
	raiz.name = "Vegetacao"
	raiz.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for chave in _regioes:
		var centro := Vector3((chave.x + 0.5) * REGIAO, 0.0, (chave.y + 0.5) * REGIAO)
		for tipo in _regioes[chave]:
			var lista: Array = _regioes[chave][tipo]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = tipo == "copa"
			mm.mesh = malhas[tipo]
			mm.instance_count = lista.size()
			for i in lista.size():
				var t: Transform3D = lista[i][0]
				t.origin -= centro
				mm.set_instance_transform(i, t)
				if mm.use_colors:
					mm.set_instance_color(i, lista[i][1])
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.position = centro
			raiz.add_child(mi)
	return raiz
