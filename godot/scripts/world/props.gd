class_name Props
extends RefCounted
## Fábricas de props: pedras rígidas (empurráveis), árvores estáticas,
## arbustos com frutas e o Grande Relógio da praça (objetivo do jogo).

const CAMADA_MUNDO := 1
const CAMADA_JOGADOR := 2
const CAMADA_RIGIDO := 4


static func _mat(cor: Color, brilho: float = 0.9, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = cor
	m.roughness = brilho
	m.metallic = metal
	return m


static func pedra(pos: Vector3, rng: RandomNumberGenerator) -> RigidBody3D:
	var r := RigidBody3D.new()
	r.name = "Pedra"
	r.collision_layer = CAMADA_RIGIDO
	r.collision_mask = CAMADA_MUNDO | CAMADA_JOGADOR | CAMADA_RIGIDO
	r.mass = rng.randf_range(30.0, 110.0)
	r.continuous_cd = true
	# parada até ser empurrada (senão rola ladeira abaixo até o mar)
	r.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	r.freeze = true
	var esc := rng.randf_range(0.5, 1.6)
	var forma := CollisionShape3D.new()
	var esfera := SphereShape3D.new()
	esfera.radius = 0.75 * esc
	forma.shape = esfera
	r.add_child(forma)
	r.set_meta("raio", esfera.radius)
	r.set_meta("assento", 0.3 * esc)   # centro acima do chão enquanto parada

	var mesh := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.78 * esc
	sm.height = 1.2 * esc
	sm.radial_segments = 7
	sm.rings = 4
	mesh.mesh = sm
	var cor := Color(0.34, 0.33, 0.31).lerp(Color(0.45, 0.42, 0.38), rng.randf())
	mesh.material_override = _mat(cor, 1.0)
	mesh.scale = Vector3(1.0, rng.randf_range(0.6, 0.85), 1.0)
	r.add_child(mesh)
	r.position = pos
	r.rotation.y = rng.randf() * TAU
	return r


static func arvore(pos: Vector3, rng: RandomNumberGenerator) -> StaticBody3D:
	var a := StaticBody3D.new()
	a.name = "Arvore"
	a.collision_layer = CAMADA_MUNDO
	a.collision_mask = 0

	var alt := rng.randf_range(3.4, 6.2)
	var tronco := CollisionShape3D.new()
	var cil := CylinderShape3D.new()
	cil.radius = 0.28
	cil.height = alt
	tronco.shape = cil
	tronco.position.y = alt / 2.0
	a.add_child(tronco)

	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.24
	cm.bottom_radius = 0.34
	cm.height = alt
	cm.radial_segments = 7
	mi.mesh = cm
	mi.position.y = alt / 2.0
	mi.material_override = _mat(Color(0.36, 0.26, 0.17), 1.0)
	a.add_child(mi)

	var verdes := [Color(0.2, 0.36, 0.18), Color(0.26, 0.44, 0.2), Color(0.17, 0.32, 0.16)]
	for i in 3:
		var copa := MeshInstance3D.new()
		var esf := SphereMesh.new()
		var raio := rng.randf_range(1.2, 2.1)
		esf.radius = raio
		esf.height = raio * 1.5
		esf.radial_segments = 8
		esf.rings = 5
		copa.mesh = esf
		copa.position = Vector3(
			rng.randf_range(-0.7, 0.7),
			alt + rng.randf_range(-0.4, 0.9),
			rng.randf_range(-0.7, 0.7))
		copa.material_override = _mat(verdes[i], 1.0)
		a.add_child(copa)

	a.position = pos
	return a


## Arbusto com frutas: Area3D detecta o jogador; interagir colhe.
static func arbusto(pos: Vector3, rng: RandomNumberGenerator) -> Node3D:
	var raiz := Node3D.new()
	raiz.name = "Arbusto"
	raiz.position = pos

	var corpo := StaticBody3D.new()
	corpo.collision_layer = CAMADA_MUNDO
	var col := CollisionShape3D.new()
	var esf := SphereShape3D.new()
	esf.radius = 0.8
	col.shape = esf
	corpo.add_child(col)
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.85
	sm.height = 1.0
	sm.radial_segments = 8
	sm.rings = 5
	mi.mesh = sm
	mi.position.y = 0.3
	mi.material_override = _mat(Color(0.24, 0.4, 0.19), 1.0)
	corpo.add_child(mi)
	raiz.add_child(corpo)

	for i in 4:
		var fruta := MeshInstance3D.new()
		var fs := SphereMesh.new()
		fs.radius = 0.11
		fs.height = 0.16
		fs.radial_segments = 6
		fs.rings = 4
		fruta.mesh = fs
		var a := rng.randf() * TAU
		fruta.position = Vector3(cos(a) * 0.6, 0.45 + rng.randf() * 0.4, sin(a) * 0.6)
		fruta.material_override = _mat(Color(0.71, 0.33, 0.24), 0.55)
		corpo.add_child(fruta)

	var area := Area3D.new()
	area.name = "Colheita"
	area.collision_layer = 0
	area.collision_mask = CAMADA_JOGADOR
	var acol := CollisionShape3D.new()
	var aesf := SphereShape3D.new()
	aesf.radius = 1.6
	acol.shape = aesf
	acol.position.y = 0.3
	area.add_child(acol)
	raiz.add_child(area)
	return raiz


## O Grande Relógio da praça: estático + área de interação.
## Node expõe `ponteiros` (anima rotação ao dar corda).
static func relogio_de_praca(pos: Vector3) -> Node3D:
	var raiz := Node3D.new()
	raiz.name = "GrandeRelogio"
	raiz.position = pos

	var base := StaticBody3D.new()
	base.collision_layer = CAMADA_MUNDO

	var pedestal := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(3.4, 1.0, 3.4)
	pedestal.shape = bx
	pedestal.position.y = 0.5
	base.add_child(pedestal)
	var pm := MeshInstance3D.new()
	var pmesh := BoxMesh.new()
	pmesh.size = Vector3(3.4, 1.0, 3.4)
	pm.mesh = pmesh
	pm.position.y = 0.5
	pm.material_override = _mat(Color(0.55, 0.53, 0.48), 0.95)
	base.add_child(pm)

	var torre := CollisionShape3D.new()
	var bxt := BoxShape3D.new()
	bxt.size = Vector3(1.6, 7.0, 1.6)
	torre.shape = bxt
	torre.position.y = 4.5
	base.add_child(torre)
	var tm := MeshInstance3D.new()
	var tmesh := BoxMesh.new()
	tmesh.size = Vector3(1.6, 7.0, 1.6)
	tm.mesh = tmesh
	tm.position.y = 4.5
	tm.material_override = _mat(Color(0.12, 0.23, 0.3), 0.85, 0.15)
	base.add_child(tm)

	# mostrador virado para o sul (-Z)
	var mostrador := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 1.5
	dm.bottom_radius = 1.5
	dm.height = 0.3
	dm.radial_segments = 32
	mostrador.mesh = dm
	mostrador.rotation.x = PI / 2.0
	mostrador.position = Vector3(0.0, 7.4, -0.85)
	mostrador.material_override = _mat(Color(0.95, 0.92, 0.83), 0.9)
	base.add_child(mostrador)

	var ponteiros := Node3D.new()
	ponteiros.name = "Ponteiros"
	ponteiros.position = Vector3(0.0, 7.4, -1.02)
	for specs in [[1.1, 0.0], [0.75, -1.05]]:
		var p := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.12, specs[0], 0.06)
		p.mesh = bm
		p.position.y = specs[0] * 0.4
		p.rotation.z = specs[1]
		p.material_override = _mat(Color(0.77, 0.54, 0.23), 0.35, 0.8)
		ponteiros.add_child(p)
	base.add_child(ponteiros)

	var area := Area3D.new()
	area.name = "Interacao"
	area.collision_layer = 0
	area.collision_mask = CAMADA_JOGADOR
	var acol := CollisionShape3D.new()
	var abx := BoxShape3D.new()
	abx.size = Vector3(7.0, 10.0, 7.0)
	acol.shape = abx
	acol.position.y = 5.0
	area.add_child(acol)
	base.add_child(area)

	raiz.add_child(base)
	raiz.set_meta("ponteiros", ponteiros)
	return raiz
