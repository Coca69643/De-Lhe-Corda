extends SceneTree
## Renderiza no jogo os 3 ícones candidatos do v2.3.0 (512 px + 48 px +
## monocromático), sem texto, no círculo seguro do adaptativo.
## Saída: user://icones/*.png (baixados pelo CI como artefato).

const TAM := 512
const PASTA := "user://icones"

var _rodou := false


func _process(_dt: float) -> bool:
	if not _rodou:
		_rodou = true
		_rodar()
	return false


func _rodar() -> void:
	root.size = Vector2i(64, 64)
	DirAccess.make_dir_recursive_absolute(PASTA)
	await _candidato_lia()
	await _candidato_ilha()
	await _candidato_mao()
	print("ICONES: prontos em ", PASTA)
	quit(0)


func _nova_vp() -> SubViewport:
	var sv := SubViewport.new()
	sv.size = Vector2i(TAM, TAM)
	sv.own_world_3d = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.msaa_3d = Viewport.MSAA_4X
	root.add_child(sv)
	return sv


func _ambiente(sv: SubViewport, cor: Color, ambiente_cor: Color) -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = cor
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = ambiente_cor
	e.ambient_light_energy = 0.85
	env.environment = e
	sv.add_child(env)


func _lua(sv: SubViewport, pos: Vector3, raio: float) -> void:
	var lua := MeshInstance3D.new()
	var esf := SphereMesh.new()
	esf.radius = raio
	esf.height = raio * 2.0
	lua.mesh = esf
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.92, 0.94, 1.0)
	m.emission_enabled = true
	m.emission = Color(0.75, 0.8, 1.0)
	m.emission_energy_multiplier = 1.6
	m.roughness = 0.4
	lua.material_override = m
	lua.position = pos
	sv.add_child(lua)


func _salvar(sv: SubViewport, nome: String) -> void:
	for i in 4:
		await RenderingServer.frame_post_draw
	var img := sv.get_texture().get_image()
	img.save_png("%s/%s.png" % [PASTA, nome])
	var p48 := img.duplicate()
	p48.resize(48, 48, Image.INTERPOLATE_LANCZOS)
	p48.save_png("%s/%s-48.png" % [PASTA, nome])
	# monocromático: silhueta branca a partir do brilho (fundo azul-noite é escuro)
	var mono := Image.create_empty(TAM, TAM, false, Image.FORMAT_RGBA8)
	for y in TAM:
		for x in TAM:
			var lum := img.get_pixel(x, y).get_luminance()
			var a := clampf((lum - 0.10) * 2.0, 0.0, 1.0)
			mono.set_pixel(x, y, Color(1, 1, 1, a))
	mono.save_png("%s/%s-mono.png" % [PASTA, nome])
	var m48 := mono.duplicate()
	m48.resize(48, 48, Image.INTERPOLATE_LANCZOS)
	m48.save_png("%s/%s-mono-48.png" % [PASTA, nome])
	print("icone salvo: ", nome)
	sv.queue_free()


# ── A) rosto da Lia: fogo de um lado, mar azul-noite atrás ─────────
func _candidato_lia() -> void:
	var sv := _nova_vp()
	_ambiente(sv, Color(0.043, 0.078, 0.16), Color(0.22, 0.24, 0.32))

	# horizonte do mar
	var mar := MeshInstance3D.new()
	var plano := PlaneMesh.new()
	plano.size = Vector2(90.0, 50.0)
	mar.mesh = plano
	var mm := StandardMaterial3D.new()
	mm.albedo_color = Color(0.055, 0.115, 0.21)
	mm.roughness = 0.3
	mm.metallic = 0.25
	mar.material_override = mm
	mar.position = Vector3(0.0, 1.02, -4.0)
	mar.rotation_degrees.x = -90.0
	sv.add_child(mar)

	_lua(sv, Vector3(2.7, 2.35, -10.0), 0.38)

	var lia: Node3D = load("res://assets/lia/lia.glb").instantiate()
	lia.rotation.y = PI / 2.0   # o modelo olha para -X; vira para +Z (câmera)
	sv.add_child(lia)
	var players: Array = lia.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		var ap := players[0] as AnimationPlayer
		var a := ap.get_animation("idle")
		if a != null:
			a.loop_mode = Animation.LOOP_LINEAR
		ap.play("idle")

	# fogo de um lado (ela olha para o fogo), mar do outro
	var fogo := OmniLight3D.new()
	fogo.light_color = Color(1.0, 0.42, 0.13)
	fogo.light_energy = 3.4
	fogo.omni_range = 4.5
	fogo.omni_attenuation = 1.15
	fogo.position = Vector3(-0.68, 1.12, 0.42)
	sv.add_child(fogo)
	# contra-luz azulada do luar
	var frio := DirectionalLight3D.new()
	frio.light_color = Color(0.42, 0.55, 0.9)
	frio.light_energy = 0.85
	frio.rotation_degrees = Vector3(-22.0, 205.0, 0.0)
	sv.add_child(frio)

	var cam := Camera3D.new()
	cam.fov = 33.0
	cam.near = 0.05
	cam.position = Vector3(0.0, 1.31, 0.78)
	cam.look_at(Vector3(0.0, 1.24, 0.0), Vector3.UP)
	sv.add_child(cam)

	await _salvar(sv, "opcao-lia")


# ── B) ilha com fogueira, vista de cima ────────────────────────────
func _candidato_ilha() -> void:
	var sv := _nova_vp()
	_ambiente(sv, Color(0.03, 0.055, 0.13), Color(0.16, 0.18, 0.3))

	var mar := MeshInstance3D.new()
	var plano := PlaneMesh.new()
	plano.size = Vector2(160.0, 160.0)
	mar.mesh = plano
	var mm := StandardMaterial3D.new()
	mm.albedo_color = Color(0.045, 0.095, 0.18)
	mm.roughness = 0.22
	mm.metallic = 0.35
	mar.material_override = mm
	mar.rotation_degrees.x = -90.0
	sv.add_child(mar)

	# morro da ilha (dois estágios)
	var base := MeshInstance3D.new()
	var cb := CylinderMesh.new()
	cb.top_radius = 1.15
	cb.bottom_radius = 3.6
	cb.height = 2.1
	base.mesh = cb
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.10, 0.17, 0.11)
	bm.roughness = 0.95
	base.material_override = bm
	base.position = Vector3(0.0, 1.0, 0.0)
	sv.add_child(base)
	var cume := MeshInstance3D.new()
	var cc := CylinderMesh.new()
	cc.top_radius = 0.42
	cc.bottom_radius = 1.15
	cc.height = 1.0
	cume.mesh = cc
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.32, 0.30, 0.29)
	rm.roughness = 0.9
	cume.material_override = rm
	cume.position = Vector3(0.0, 2.45, 0.0)
	sv.add_child(cume)

	# fogueira no topo
	var lenha := MeshInstance3D.new()
	var lc := CylinderMesh.new()
	lc.top_radius = 0.24
	lc.bottom_radius = 0.28
	lc.height = 0.14
	lenha.mesh = lc
	var lm := StandardMaterial3D.new()
	lm.albedo_color = Color(0.2, 0.12, 0.06)
	lm.roughness = 1.0
	lenha.material_override = lm
	lenha.position = Vector3(0.0, 2.98, 0.0)
	sv.add_child(lenha)
	var chama := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.02
	cone.bottom_radius = 0.19
	cone.height = 0.52
	chama.mesh = cone
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(1.0, 0.55, 0.08)
	fm.emission_enabled = true
	fm.emission = Color(1.0, 0.45, 0.05)
	fm.emission_energy_multiplier = 3.2
	chama.material_override = fm
	chama.position = Vector3(0.0, 3.25, 0.0)
	sv.add_child(chama)
	var fogo := OmniLight3D.new()
	fogo.light_color = Color(1.0, 0.5, 0.12)
	fogo.light_energy = 4.0
	fogo.omni_range = 7.0
	fogo.position = Vector3(0.0, 3.3, 0.0)
	sv.add_child(fogo)

	_lua(sv, Vector3(-11.0, 13.0, -26.0), 1.1)
	var luar := DirectionalLight3D.new()
	luar.light_color = Color(0.45, 0.55, 0.95)
	luar.light_energy = 0.7
	luar.rotation_degrees = Vector3(-38.0, -155.0, 0.0)
	sv.add_child(luar)

	var cam := Camera3D.new()
	cam.fov = 38.0
	cam.near = 0.05
	cam.position = Vector3(0.0, 6.2, 10.6)
	cam.look_at(Vector3(0.0, 1.7, 0.0), Vector3.UP)
	sv.add_child(cam)

	await _salvar(sv, "opcao-ilha")


# ── C) mão com machado de pedra, em pleno golpe ────────────────────
func _machado() -> Node3D:
	var n := Node3D.new()
	var cabo := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.020
	cm.bottom_radius = 0.026
	cm.height = 0.5
	cabo.mesh = cm
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(0.30, 0.20, 0.12)
	cmat.roughness = 0.95
	cabo.material_override = cmat
	n.add_child(cabo)
	var cabeca := MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3(0.19, 0.14, 0.075)
	cabeca.mesh = bx
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.52, 0.52, 0.55)
	smat.roughness = 0.6
	smat.metallic = 0.2
	cabeca.material_override = smat
	cabeca.position = Vector3(0.0, 0.28, 0.0)
	n.add_child(cabeca)
	var fio := MeshInstance3D.new()
	var pr := PrismMesh.new()
	pr.size = Vector3(0.19, 0.10, 0.05)
	fio.mesh = pr
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.68, 0.68, 0.7)
	fmat.roughness = 0.35
	fmat.metallic = 0.3
	fio.material_override = fmat
	fio.position = Vector3(0.0, 0.335, -0.055)
	fio.rotation_degrees.x = 90.0
	n.add_child(fio)
	return n


func _candidato_mao() -> void:
	var sv := _nova_vp()
	_ambiente(sv, Color(0.043, 0.078, 0.16), Color(0.22, 0.24, 0.32))

	# horizonte do mar, bem longe
	var mar := MeshInstance3D.new()
	var plano := PlaneMesh.new()
	plano.size = Vector2(90.0, 50.0)
	mar.mesh = plano
	var mm := StandardMaterial3D.new()
	mm.albedo_color = Color(0.055, 0.115, 0.21)
	mm.roughness = 0.3
	mm.metallic = 0.25
	mar.material_override = mm
	mar.position = Vector3(0.0, 0.6, -8.0)
	mar.rotation_degrees.x = -90.0
	sv.add_child(mar)

	var lia: Node3D = load("res://assets/lia/lia_1p.glb").instantiate()
	sv.add_child(lia)
	var players: Array = lia.find_children("*", "AnimationPlayer", true, false)
	var mao: Node3D = null
	if not players.is_empty():
		var ap := players[0] as AnimationPlayer
		var strike := ap.get_animation("strike")
		if strike != null:
			ap.play("strike")
			ap.seek(strike.length * 0.38, true)
			ap.speed_scale = 0.0
	mao = lia.find_child("Bip01 R Hand", true, false) as Node3D
	if mao != null:
		var machado := _machado()
		mao.add_child(machado)
		machado.position = Vector3(0.0, 0.06, 0.0)
		machado.rotation_degrees = Vector3(14.0, 0.0, -18.0)

	# fogo de um lado
	var fogo := OmniLight3D.new()
	fogo.light_color = Color(1.0, 0.42, 0.13)
	fogo.light_energy = 3.6
	fogo.omni_range = 5.0
	fogo.omni_attenuation = 1.1
	fogo.position = Vector3(-1.1, 1.5, 1.0)
	sv.add_child(fogo)
	var luar := DirectionalLight3D.new()
	luar.light_color = Color(0.42, 0.55, 0.9)
	luar.light_energy = 0.75
	luar.rotation_degrees = Vector3(-20.0, 200.0, 0.0)
	sv.add_child(luar)

	# câmera rente à mão (lado de fora do braço)
	var mp := Vector3(0.45, 1.15, 0.25)
	if mao != null:
		for i in 2:
			await RenderingServer.frame_post_draw
		mp = mao.global_transform.origin
	var peito := Vector3(0.0, 1.0, 0.0)
	var fora := mp - peito
	fora.y = 0.0
	if fora.length() < 0.05:
		fora = Vector3(0.0, 0.0, 1.0)
	fora = fora.normalized()
	var cam := Camera3D.new()
	cam.fov = 46.0
	cam.near = 0.02
	cam.position = mp + fora * 0.62 + Vector3(0.0, 0.10, 0.0)
	cam.look_at(mp + Vector3(0.0, 0.12, 0.0), Vector3.UP)
	sv.add_child(cam)

	await _salvar(sv, "opcao-mao")
