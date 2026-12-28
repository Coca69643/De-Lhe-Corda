class_name Trecho
extends Node3D
## Um chunk de 48 m. `gerar()` só produz dados (roda numa thread);
## `criar()` transforma em nós na thread principal.
## Modelos repetidos vão em MultiMesh, um por nível de detalhe.

const LADO := Gerador.TRECHO
const CELULAS := 24                  # 48 m / 2 m

## modelo → malhas do nível 0, 1, 2 ("" = some naquele nível)
const NIVEIS := {
	"arvore_a": ["arvore_a_lod0", "arvore_a_lod1", "arvore_a_lod2"],
	"arvore_b": ["arvore_b_lod0", "arvore_b_lod1", "arvore_a_lod2"],
	"rocha_a": ["rocha_a_lod0", "rocha_a_lod1", "rocha_a_lod1"],
	"rocha_b": ["rocha_b_lod0", "rocha_b_lod1", ""],
	"tronco_caido": ["tronco_caido_lod0", "tronco_caido_lod1", ""],
	"moita": ["moita", "moita", ""],
	"moita_frutos": ["moita_frutos", "moita_frutos", ""],
	"capim": ["capim", "", ""],
}
## quanto a rocha afunda no chão depois de assentada pelo ponto mais baixo
const ASSENTAR := {"rocha_a": 0.07, "rocha_b": 0.025}
static var _cascos: Dictionary = {}        # modelo → Shape3D convexo (cacheado)
## modelos que projetam sombra, e com qual malha (a mais barata que serve)
const SOMBRA := {
	"arvore_a": "arvore_a_lod1", "arvore_b": "arvore_b_lod1",
	"rocha_a": "rocha_a_lod1", "moita": "moita", "moita_frutos": "moita_frutos",
}

var coord := Vector2i.ZERO
var centro := Vector3.ZERO
var frutos: Array[Vector3] = []
var _modelos: Dictionary = {}        # nome → {t: Array, nos: Array, sombra}
var _vista := 160.0


static func coord_de(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / LADO), floori(z / LADO))


# ── dados (thread) ────────────────────────────────────────────────
static func gerar(g: Gerador, c: Vector2i) -> Dictionary:
	var ox := c.x * LADO
	var oz := c.y * LADO
	var passo := Gerador.PASSO
	var n := CELULAS + 1
	# alturas com uma borda extra, para normais sem emenda entre chunks
	var alt := PackedFloat32Array()
	alt.resize((n + 2) * (n + 2))
	var maior := -100.0
	for iz in range(-1, n + 1):
		for ix in range(-1, n + 1):
			var h := g.altura(ox + ix * passo, oz + iz * passo)
			alt[(iz + 1) * (n + 2) + ix + 1] = h
			maior = maxf(maior, h)
	var d := {"coord": c, "vazio": maior < -4.0, "instancias": {}}
	if d["vazio"]:
		return d

	var cores := PackedColorArray()
	var normais := PackedVector3Array()
	var verts := PackedVector3Array()
	for iz in n:
		for ix in n:
			var i := (iz + 1) * (n + 2) + ix + 1
			var h := alt[i]
			var dx := (alt[i + 1] - alt[i - 1]) / (2.0 * passo)
			var dz := (alt[i + n + 2] - alt[i - n - 2]) / (2.0 * passo)
			var x := ox + ix * passo
			var z := oz + iz * passo
			verts.append(Vector3(ix * passo, h, iz * passo))
			normais.append(Vector3(-dx, 1.0, -dz).normalized())
			cores.append(g.pesos(x, z, h, Vector2(dx, dz).length()))
	d["lod0"] = _grade(verts, normais, cores, 1)
	d["lod1"] = _grade(verts, normais, cores, 2)

	var faces := PackedVector3Array()
	var indices: PackedInt32Array = d["lod0"][Mesh.ARRAY_INDEX]
	var total_grade := CELULAS * CELULAS * 6      # sem as saias
	faces.resize(total_grade)
	var v0: PackedVector3Array = d["lod0"][Mesh.ARRAY_VERTEX]
	for k in total_grade:
		faces[k] = v0[indices[k]]
	d["faces"] = faces

	if maior > 3.0:
		_oclusor(d, alt, n)
	d["instancias"] = _semear(g, c)
	d["itens_soltos"] = _semear_itens(g, c)
	return d


## Pedras e galhos caídos: pequenos, pegáveis e que rolam com empurrão.
static func _semear_itens(g: Gerador, c: Vector2i) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([g.seed_v, c.x, c.y, 777])
	var saida := []
	var ox := c.x * LADO
	var oz := c.y * LADO
	var sp := g.spawn()
	var qtd_pedra := (rng.randi_range(1, 3) if rng.randf() < 0.78 else 0)
	var qtd_galho := (rng.randi_range(1, 2) if rng.randf() < 0.62 else 0)
	for i in range(qtd_pedra + qtd_galho):
		var x := ox + rng.randf() * LADO
		var z := oz + rng.randf() * LADO
		var h := g.altura_malha(x, z)
		if h < 0.35 or g.declive(x, z) > 0.55:
			continue
		if Vector2(x - sp.x, z - sp.z).length() < 5.0:
			continue
		if g.rio_dist(x, z) < g.rio_largura(sqrt(x * x + z * z)):
			continue   # não nasce dentro do rio
		var tipo := "pedra" if i < qtd_pedra else "galho"
		saida.append({"tipo": tipo, "pos": Vector3(x, h + 0.22, z),
				"yaw": rng.randf() * TAU, "tilt": rng.randf_range(-0.25, 0.25)})
	return saida


## Malha indexada da grade, pulando `salto` vértices, com saia nas bordas
## (esconde a fresta entre níveis de detalhe diferentes).
static func _grade(verts: PackedVector3Array, normais: PackedVector3Array,
		cores: PackedColorArray, salto: int) -> Array:
	var n := CELULAS + 1
	var lado := CELULAS / salto
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()
	for iz in lado + 1:
		for ix in lado + 1:
			var i := iz * salto * n + ix * salto
			v.append(verts[i])
			nn.append(normais[i])
			c.append(cores[i])
	var w := lado + 1
	for iz in lado:
		for ix in lado:
			var a := iz * w + ix
			# sentido horário visto de cima = face da frente
			idx.append_array([a, a + w + 1, a + w, a, a + 1, a + w + 1])
	var bordas: Array = [
		range(0, w), range(w * lado + lado, w * lado - 1, -1),
		range(w * lado, -1, -w), range(lado, w * w, w)]
	for borda in bordas:
		var ant := -1
		var ant_b := -1
		for i in borda:
			var b := v.size()
			v.append(v[i] - Vector3(0.0, 1.5, 0.0))
			nn.append(nn[i])
			c.append(c[i])
			if ant >= 0:
				idx.append_array([ant, ant_b, i, i, ant_b, b])
			ant = i
			ant_b = b
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = idx
	return arr


## Oclusor conservador: grade 6×6 sempre abaixo do chão desenhado.
static func _oclusor(d: Dictionary, alt: PackedFloat32Array, n: int) -> void:
	const Q := 6
	var cel := CELULAS / Q
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	for iz in Q + 1:
		for ix in Q + 1:
			var menor := 1000.0
			for kz in range(maxi(iz * cel - cel, 0), mini(iz * cel + cel, CELULAS) + 1):
				for kx in range(maxi(ix * cel - cel, 0), mini(ix * cel + cel, CELULAS) + 1):
					menor = minf(menor, alt[(kz + 1) * (n + 2) + kx + 1])
			v.append(Vector3(ix * cel * Gerador.PASSO, menor - 0.3, iz * cel * Gerador.PASSO))
	for iz in Q:
		for ix in Q:
			var a := iz * (Q + 1) + ix
			idx.append_array([a, a + Q + 2, a + Q + 1, a, a + 1, a + Q + 2])
	d["ocl_v"] = v
	d["ocl_i"] = idx


## Posições dos modelos: grade com sorteio, só depende da seed e do chunk.
static func _semear(g: Gerador, c: Vector2i) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([g.seed_v, c.x, c.y])
	var saida := {}
	var ox := c.x * LADO
	var oz := c.y * LADO
	var sp := g.spawn()

	# [passo, função de escolha]
	var por_tipo := func(nome: String, p: Vector3, escala: float, inclina: float) -> void:
		var b := Basis(Vector3.UP, rng.randf() * TAU)
		if inclina > 0.0:
			b = b * Basis(Vector3.RIGHT, rng.randf_range(-inclina, inclina))
		if not saida.has(nome):
			saida[nome] = []
		saida[nome].append(Transform3D(b.scaled(Vector3.ONE * escala), p))

	var sortear := func(passo: float, escolher: Callable) -> void:
		var qtd := int(LADO / passo)
		var cel := LADO / qtd
		for iz in qtd:
			for ix in qtd:
				var x := ox + (ix + rng.randf_range(0.12, 0.88)) * cel
				var z := oz + (iz + rng.randf_range(0.12, 0.88)) * cel
				if Vector2(x - sp.x, z - sp.z).length() < 6.0:
					continue
				escolher.call(x, z)

	# árvores
	sortear.call(5.8, func(x: float, z: float) -> void:
		if not g.tem_mata(x, z) or g.declive(x, z) > 0.55:
			return
		var nome := "arvore_a" if rng.randf() < 0.55 else "arvore_b"
		por_tipo.call(nome, Vector3(x, g.altura_malha(x, z) - 0.12, z),
				rng.randf_range(0.8, 1.35), 0.04))

	# rochedos: encostas, manchas de pedra e alguns na praia
	sortear.call(9.6, func(x: float, z: float) -> void:
		var h := g.altura(x, z)
		var r := sqrt(x * x + z * z)
		if h < -1.2 or g.rio_dist(x, z) < g.rio_largura(r) + 2.0:
			return
		var chance := g.rochoso(x, z) * 0.6
		if g.costa(x, z) < 12.0:
			chance = maxf(chance, 0.11)
		if g.declive(x, z) > 0.5:
			chance = maxf(chance, 0.45)
		if rng.randf() < chance:
			var e := rng.randf_range(0.8, 2.8)
			por_tipo.call("rocha_a", Vector3(x, g.altura_malha(x, z), z), e, 0.2))

	# pedras menores: margens do rio, praia e mata
	sortear.call(4.8, func(x: float, z: float) -> void:
		var r := sqrt(x * x + z * z)
		var margem := g.rio_dist(x, z) - g.rio_largura(r)
		var h := g.altura(x, z)
		if h < -0.8:
			return
		var chance := 0.04 + g.rochoso(x, z) * 0.2
		if g.costa(x, z) < 20.0:
			chance = maxf(chance, 0.12)    # pedras soltas na areia
		if absf(margem) < 2.0 and g.costa(x, z) > 10.0:
			chance = 0.5
		if rng.randf() < chance:
			por_tipo.call("rocha_b", Vector3(x, g.altura_malha(x, z), z),
					rng.randf_range(2.0, 6.5), 0.3))

	# moitas (algumas com fruto) e troncos caídos
	sortear.call(5.6, func(x: float, z: float) -> void:
		var beira := g.costa(x, z) > 19.0 and g.costa(x, z) < 30.0 and rng.randf() < 0.5
		if (not beira and not g.tem_mata(x, z)) or g.declive(x, z) > 0.5 or rng.randf() > 0.55:
			return
		var p := Vector3(x, g.altura_malha(x, z) - 0.08, z)
		if rng.randf() < 0.18:
			por_tipo.call("moita_frutos", p, rng.randf_range(0.8, 1.1), 0.05)
		else:
			por_tipo.call("moita", p, rng.randf_range(0.6, 1.25), 0.05))
	sortear.call(16.0, func(x: float, z: float) -> void:
		var praia := g.costa(x, z) > 9.0 and g.costa(x, z) < 26.0      # madeira trazida
		if (g.tem_mata(x, z) or praia) and g.declive(x, z) < 0.2 and rng.randf() < 0.35:
			por_tipo.call("tronco_caido", Vector3(x, g.altura_malha(x, z) - 0.04, z),
					rng.randf_range(0.8, 1.3), 0.0))

	# capim
	sortear.call(1.7, func(x: float, z: float) -> void:
		var h := g.altura(x, z)
		if h < 1.25 or rng.randf() > 0.75:
			return
		var p := g.pesos(x, z, h, g.declive(x, z))
		var duna := g.costa(x, z) < 30.0 and rng.randf() < 0.35
		if p.g < 0.35 and not duna and not (g.tem_mata(x, z) and rng.randf() < 0.6):
			return
		if p.a > 0.2 or p.b > 0.4:
			return
		por_tipo.call("capim", Vector3(x, g.altura_malha(x, z), z),
				rng.randf_range(0.7, 1.3), 0.0))
	return saida


# ── nós (thread principal) ────────────────────────────────────────
static func criar(d: Dictionary, vista: float) -> Trecho:
	var t := Trecho.new()
	var c: Vector2i = d["coord"]
	t.coord = c
	t.name = "Trecho_%d_%d" % [c.x, c.y]
	t._vista = vista
	var origem := Vector3(c.x * LADO, 0.0, c.y * LADO)
	t.centro = origem + Vector3(LADO / 2.0, 0.0, LADO / 2.0)
	t.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if d["vazio"]:
		return t

	for nivel in 2:
		var malha := ArrayMesh.new()
		malha.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, d["lod%d" % nivel])
		var mi := MeshInstance3D.new()
		mi.name = "Chao%d" % nivel
		mi.mesh = malha
		mi.material_override = Recursos.material_chao()
		mi.position = origem
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if nivel == 0:
			mi.visibility_range_end = 70.0
		else:
			mi.visibility_range_begin = 70.0
		t.add_child(mi)

	var corpo := StaticBody3D.new()
	corpo.name = "Corpo"
	corpo.collision_layer = Recursos.CAMADA_MUNDO
	corpo.collision_mask = 0
	var forma := ConcavePolygonShape3D.new()
	var faces: PackedVector3Array = d["faces"]
	forma.set_faces(faces)
	var col := CollisionShape3D.new()
	col.shape = forma
	col.position = origem
	corpo.add_child(col)
	t.add_child(corpo)

	if d.has("ocl_v"):
		t._add_oclusor(d["ocl_v"], d["ocl_i"], Transform3D(Basis(), origem))

	for it in d.get("itens_soltos", []):
		var item_corpo := _item_solto(it)
		if item_corpo != null:
			t.add_child(item_corpo)

	var inst: Dictionary = d["instancias"]
	var b: int = inst.get("arvore_b", []).size()
	if b > 0 and not inst.has("arvore_a"):
		inst["arvore_a"] = []
	for nome in inst:
		t._montar_modelo(nome, inst[nome], corpo, b)
	return t


func _add_oclusor(v: PackedVector3Array, i: PackedInt32Array, onde: Transform3D) -> void:
	var o := ArrayOccluder3D.new()
	o.set_arrays(v, i)
	var no := OccluderInstance3D.new()
	no.occluder = o
	no.transform = onde
	add_child(no)


func _montar_modelo(nome: String, lista: Array, corpo: StaticBody3D, extra: int = 0) -> void:
	# rochas assentam pelo ponto mais baixo da caixa girada, não pelo centro
	if ASSENTAR.has(nome):
		lista = _assentar(nome, lista)
	var m := {"t": lista, "nos": [], "sombra": null}
	var malhas: Array = NIVEIS[nome]
	for nivel in 3:
		if malhas[nivel] == "" or (nivel > 0 and malhas[nivel] == malhas[nivel - 1]):
			m["nos"].append(null)
			continue
		var vagas := lista.size()
		if nome == "arvore_a" and nivel == 2:
			vagas += extra
		var no := _multi(malhas[nivel], vagas)
		no.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		no.name = "%s_%d" % [nome, nivel]
		no.visibility_range_end = _alcance(nome)
		m["nos"].append(no)
	if SOMBRA.has(nome):
		var s := _multi(SOMBRA[nome], lista.size())
		s.name = nome + "_sombra"
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		s.visibility_range_end = 85.0
		m["sombra"] = s
	_modelos[nome] = m

	# colisão simples e rochas grandes como oclusoras
	for indice in lista.size():
		var tr: Transform3D = lista[indice]
		var e := tr.basis.get_scale().x
		var col: CollisionShape3D = null
		if nome.begins_with("arvore"):
			col = CollisionShape3D.new()
			var cil := CylinderShape3D.new()
			cil.radius = 0.28 * e
			cil.height = 3.0 * e
			col.shape = cil
			col.position = tr.origin + Vector3(0.0, 1.5 * e, 0.0)
			col.set_meta("arvore", {"modelo": nome, "indice": indice})
		elif nome == "rocha_a" or (nome == "rocha_b" and e > 4.0):
			col = CollisionShape3D.new()
			col.shape = _casco(NIVEIS[nome][0])
			col.transform = tr
		else:
			if nome == "moita_frutos":
				frutos.append(tr.origin)
			continue
		corpo.add_child(col)
		if nome == "rocha_a" and e > 1.6:
			_oclusor_rocha(tr)


## Octaedro menor que a rocha, por dentro dela.
func _oclusor_rocha(tr: Transform3D) -> void:
	var caixa := Recursos.malha("rocha_a_lod1").get_aabb()
	var c := caixa.get_center()
	var r := caixa.size * 0.3
	var v := PackedVector3Array([
		c + Vector3(r.x, 0, 0), c - Vector3(r.x, 0, 0), c + Vector3(0, r.y, 0),
		c - Vector3(0, r.y, 0), c + Vector3(0, 0, r.z), c - Vector3(0, 0, r.z)])
	var i := PackedInt32Array([0, 2, 4, 4, 2, 1, 1, 2, 5, 5, 2, 0,
			4, 3, 0, 1, 3, 4, 5, 3, 1, 0, 3, 5])
	_add_oclusor(v, i, tr)


func _multi(malha: String, qtd: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = Recursos.malha(malha)
	mm.instance_count = qtd
	mm.visible_instance_count = 0
	var no := MultiMeshInstance3D.new()
	no.multimesh = mm
	no.visible = false
	# as instâncias estão em coordenadas do mundo; o nó fica no centro do
	# chunk, que é o ponto usado pelo visibility range
	no.position = centro
	no.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(no)
	return no


## Até onde o modelo aparece (o nó é medido pelo centro do chunk).
func _alcance(nome: String) -> float:
	if nome == "capim":
		return 70.0
	if nome in ["moita", "moita_frutos", "tronco_caido", "rocha_b"]:
		return 80.0
	return _vista + LADO * 0.75


func definir_vista(vista: float) -> void:
	_vista = vista
	for nome in _modelos:
		for no in _modelos[nome]["nos"]:
			if no != null:
				no.visibility_range_end = _alcance(nome)


var _ultimo_olho := Vector3.ZERO
var _lods: Array = [18.0, 60.0, 30.0]


## Distribui as instâncias pelos níveis de detalhe conforme a distância.
## `d` = [fim do nível 0, fim do nível 1, fim do capim].
func distribuir(olho: Vector3, d: Array) -> void:
	_ultimo_olho = olho
	_lods = d
	var baldes := {}
	for nome in _modelos:
		var m: Dictionary = _modelos[nome]
		var nos: Array = m["nos"]
		var niveis: Array = [[], [], []]
		var sombra: Array = []
		var malhas: Array = NIVEIS[nome]
		for tr: Transform3D in m["t"]:
			var dist := Vector2(tr.origin.x - olho.x, tr.origin.z - olho.z).length()
			var nivel := 0 if dist < d[0] else (1 if dist < d[1] else 2)
			if nome == "capim":
				if dist < d[2]:
					niveis[0].append(tr)
				continue
			if malhas[nivel] == "":
				continue
			while nivel > 0 and nos[nivel] == null:
				nivel -= 1
			niveis[nivel].append(tr)
			if dist < 29.0:
				sombra.append(tr)
		baldes[nome] = niveis
		if m["sombra"] != null:
			_preencher(m["sombra"], sombra)
	if baldes.has("arvore_b"):
		baldes["arvore_a"][2].append_array(baldes["arvore_b"][2])
		baldes["arvore_b"][2] = []
	for nome in baldes:
		var nos: Array = _modelos[nome]["nos"]
		for nivel in 3:
			if nos[nivel] != null:
				_preencher(nos[nivel], baldes[nome][nivel])


## Remove a árvore `indice` de `modelo` ( MultiMesh + colisor ) e devolve a
## transformação original (para a queda animada). Silencioso: o mundo salva
## a lista de árvores derrubadas e reaplica no load.
func derrubar_arvore(modelo: String, indice: int) -> Transform3D:
	var m: Dictionary = _modelos.get(modelo, {})
	if m.is_empty():
		return Transform3D()
	var lista: Array = m["t"]
	if indice < 0 or indice >= lista.size():
		return Transform3D()
	var tr: Transform3D = lista[indice]
	# sentinela: escala ~0 bem abaixo do chão (não chega a ser medida)
	lista[indice] = Transform3D(Basis().scaled(Vector3(0.001, 0.001, 0.001)),
			Vector3(0.0, -1000.0, 0.0))
	for filho in get_children():
		if filho is StaticBody3D:
			for col in filho.get_children():
				if col.has_meta("arvore"):
					var d: Dictionary = col.get_meta("arvore")
					if str(d.get("modelo", "")) == modelo and int(d.get("indice", -1)) == indice:
						col.queue_free()
	distribuir(_ultimo_olho, _lods)
	return tr


## Árvore (a mais próxima) ao alcance de `pos`, de preferência à frente.
## Devolve {modelo, indice, transform, dist} ou {} quando não há.
func arvore_perto(pos: Vector3, raio: float, frente: Vector3) -> Dictionary:
	var melhor := {}
	var melhor_d := raio
	for modelo in ["arvore_a", "arvore_b"]:
		var m: Dictionary = _modelos.get(modelo, {})
		if m.is_empty():
			continue
		var lista: Array = m["t"]
		for i in lista.size():
			var tr: Transform3D = lista[i]
			if tr.origin.y < -100.0:
				continue   # já derrubada
			var d := Vector2(tr.origin.x - pos.x, tr.origin.z - pos.z).length()
			if d > melhor_d:
				continue
			var dir := Vector3(tr.origin.x - pos.x, 0.0, tr.origin.z - pos.z)
			if dir.length_squared() > 0.001 and frente.dot(dir.normalized()) < -0.35:
				continue   # atrás de quem bate (machado de costas não derruba)
			melhor_d = d
			melhor = {"modelo": modelo, "indice": i, "transform": tr, "dist": d}
	return melhor


func _preencher(no: MultiMeshInstance3D, lista: Array) -> void:
	var mm := no.multimesh
	var desloc := Transform3D(Basis(), -no.position)
	for i in lista.size():
		mm.set_instance_transform(i, desloc * lista[i])
	mm.visible_instance_count = lista.size()
	no.visible = not lista.is_empty()
	if no.visible:
		# caixa real das instâncias visíveis: sem isto o corte por câmera erra
		var caixa := AABB(desloc * (lista[0] as Transform3D).origin, Vector3.ZERO)
		for tr: Transform3D in lista:
			caixa = caixa.expand(desloc * tr.origin)
		no.custom_aabb = caixa.grow(8.0)


## Um item solto: pedra afunda, galho boia; os dois rolam na ladeira.
static func _item_solto(it) -> RigidBody3D:
	var tipo := str(it["tipo"])
	var rb := RigidBody3D.new()
	rb.name = "Item_%s" % tipo
	rb.collision_layer = 4          # bit 3 — o jogador empurra
	rb.collision_mask = 1 | 4
	rb.mass = 9.0 if tipo == "pedra" else 1.4
	rb.linear_damp = 0.1
	rb.angular_damp = 0.25
	rb.position = it["pos"]
	rb.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	rb.rotation = Vector3(it["tilt"], it["yaw"], it["tilt"] * 0.6)
	rb.add_to_group("item_solto")
	var malha := "rocha_b_lod1" if tipo == "pedra" else "tronco_caido_lod1"
	var mi := MeshInstance3D.new()
	mi.mesh = Recursos.malha(malha)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if tipo == "pedra":
		mi.scale = Vector3.ONE * 2.1
		mi.position = Vector3(0.0, 0.05, 0.0)
	else:
		mi.rotation_degrees.z = 90.0
		mi.scale = Vector3(0.45, 0.45, 0.45)
		mi.position = Vector3(0.0, 0.05, 0.0)
	rb.add_child(mi)
	var col := CollisionShape3D.new()
	col.position = Vector3(0.0, 0.05, 0.0)
	if tipo == "pedra":
		var esf := SphereShape3D.new()
		esf.radius = 0.17
		col.shape = esf
	else:
		col.rotation_degrees.z = 90.0    # deitado
		var cap := CapsuleShape3D.new()
		cap.radius = 0.075
		cap.height = 0.9
		col.shape = cap
	rb.add_child(col)
	var fl := Flutuavel.new()
	fl.tipo = tipo
	rb.add_child(fl)
	return rb


## Abaixa cada rocha até o ponto mais baixo da caixa girada tocar o chão.
## O `origin.y` de cada transformação passou a guardar a altura do terreno.
static func _assentar(nome: String, lista: Array) -> Array:
	var caixa: AABB = Recursos.malha(NIVEIS[nome][0]).get_aabb()
	var cantos := PackedVector3Array()
	for k in 8:
		cantos.append(caixa.get_endpoint(k))
	var saida := []
	for tr: Transform3D in lista:
		var b := tr.basis
		var menor := INF
		for cv in cantos:
			menor = minf(menor, (b * cv).y)
		var t := Transform3D(b, Vector3(tr.origin.x,
				tr.origin.y - menor - ASSENTAR[nome], tr.origin.z))
		saida.append(t)
	return saida


## Casco convexo único por modelo (cacheado; calculado pelo motor).
static func _casco(modelo: String) -> Shape3D:
	if _cascos.has(modelo):
		return _cascos[modelo]
	var malha := Recursos.malha(modelo)
	var s: Shape3D = malha.create_convex_shape(true, false)
	if s == null:   # malha vazia → esfera pelo AABB, nunca quebra o chunk
		var esf := SphereShape3D.new()
		esf.radius = maxf(malha.get_aabb().size.length() * 0.3, 0.2)
		s = esf
	_cascos[modelo] = s
	return s
