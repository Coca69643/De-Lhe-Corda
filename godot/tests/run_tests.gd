extends SceneTree
## Testes headless do motor Godot — roda em CI:
##   godot --headheadless... (ver .github/workflows/godot.yml)
## Cobre: identidade JOGO, HFSM (transições + bubbling), gerador da ilha,
## stats, save com migração e criação completa do Mundo.

var falhas := 0
var total := 0


var _rodou := false


func _process(_dt: float) -> bool:
	if not _rodou:
		_rodou = true
		_rodar()
	return false


func _rodar() -> void:
	print("— testes do motor Godot —")
	_testar_identidade()
	_testar_fsm()
	_testar_gerador()
	_testar_stats()
	_testar_save()
	_testar_mundo()
	_testar_terreno()
	await _testar_fisica()
	_testar_energia()
	_testar_ajustes()
	await _testar_pulo_e_android()
	if falhas == 0:
		print("RESULTADO: todos os testes passaram ✓ (%d verificações)" % total)
	else:
		print("RESULTADO: FALHOU — %d de %d" % [falhas, total])
	quit(0 if falhas == 0 else 1)


func _ok(cond: bool, nome: String) -> void:
	total += 1
	if cond:
		print("  ✓ ", nome)
	else:
		falhas += 1
		print("  ✗ ", nome)


# ── identidade ────────────────────────────────────────────────────
func _testar_identidade() -> void:
	var sc = load("res://scripts/jogo.gd")
	var const_map: Dictionary = sc.get_script_constant_map()
	var jogo: Dictionary = const_map.get("JOGO", {})
	_ok(jogo.get("nome", "") == "Dê-lhe Corda", "JOGO.nome é 'Dê-lhe Corda'")
	_ok(jogo.get("slogan", "") == "Sobreviva. Dê corda ao tempo.", "JOGO.slogan é o oficial")
	_ok(const_map.get("VERSAO", "") == "2.0.4", "VERSAO = 2.0.4")
	_ok(ProjectSettings.get_setting("application/config/name") == "Dê-lhe Corda",
			"project.godot nome é 'Dê-lhe Corda'")
	_ok(ProjectSettings.get_setting("application/config/description")
			== "Sobrevivência 3D na ilha onde o tempo parou.",
			"descrição do projeto é a oficial")
	_ok(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch") == true,
			"emulate_mouse_from_touch ligado")


# ── HFSM ──────────────────────────────────────────────────────────
class Mock extends RefCounted:
	var intent := Vector3.ZERO
	var alvo_vel := Vector3.ZERO
	var ctrl_vertical := 0.0
	var pediu_pular := false
	var sprint_ativo := false
	var descer := false
	var morto := false
	var no_chao := true
	var piso_real := true
	var no_agua := false
	var submerso := false
	var velocity := Vector3.ZERO
	var pulos := 0

	func pode_sprintar() -> bool:
		return true

	func pular() -> void:
		pulos += 1
		velocity.y = 5.0

	func consumir_pulo() -> bool:
		return true


func _testar_fsm() -> void:
	var ps = load("res://scripts/player/player_states.gd")
	var mock := Mock.new()
	var m = ps.raiz(mock)

	_ok(m.current != null and m.current.id == "chao", "raiz inicia em 'chao'")
	_ok(m.current.sub != null and m.current.sub.current.id == "parado", "sub inicia em 'parado'")

	m.passo(mock, 0.016)
	_ok(m.current.sub.current.id == "parado", "sem input continua parado")

	mock.intent = Vector3(0.6, 0.0, 0.8)
	m.passo(mock, 0.016)
	_ok(m.current.sub.current.id == "andar", "andar com intent")

	mock.sprint_ativo = true
	m.passo(mock, 0.016)
	_ok(m.current.sub.current.id == "correr", "correr com sprint")

	# bubbling: pedido 'pular' na folha sobe até a raiz
	mock.pediu_pular = true
	m.passo(mock, 0.016)
	_ok(m.current.id == "pular", "'pular' bubbla para a raiz")
	_ok(mock.pulos == 1, "enter de 'pular' chamou p.pular()")
	_ok(m.current.sub == null, "raiz em 'pular' não tem sub-máquina")

	# aterrissar volta ao chão (novo enter da sub em 'parado')
	mock.pediu_pular = false
	mock.piso_real = true
	mock.velocity.y = -1.0
	m.passo(mock, 0.016)
	_ok(m.current.id == "chao", "aterrissar volta para 'chao'")
	_ok(m.current.sub.current.id == "parado", "sub reinicia em 'parado'")

	# morte sai de qualquer estado
	mock.morto = true
	m.passo(mock, 0.016)
	_ok(m.current.id == "morto", "'morto' vence qualquer estado")

	# saída limpa: sub contabilizou saidas
	_ok(m.saidas >= 2 and m.entradas >= 2, "entradas/saídas contabilizadas")


# ── gerador da ilha ───────────────────────────────────────────────
func _testar_gerador() -> void:
	var g = load("res://scripts/world/world_gen.gd")
	var a1 = g.altura(12345, 40.0, -80.0)
	var a2 = g.altura(12345, 40.0, -80.0)
	_ok(a1 == a2, "altura determinística (mesmo seed → mesmo valor)")
	var b = g.altura(99999, 40.0, -80.0)
	_ok(absf(a1 - b) > 0.0001, "seed diferente → relevo diferente")
	_ok(g.altura(12345, 300.0, 0.0) < 0.0, "fora da ilha é fundo do mar")
	_ok(g.altura(12345, 460.0, 0.0) < -10.0, "oceano profundo na borda")
	var sp = g.spawn(12345)
	_ok(sp.y > 1.0, "spawn é terra firme (y > 1)")
	_ok(Vector2(sp.x, sp.z).length() < g.RAIO, "spawn dentro do raio da ilha")
	var vi = g.vila(12345)
	_ok(g.altura(12345, vi.x, vi.z) >= 0.0, "vila construída sobre terra")


# ── stats ─────────────────────────────────────────────────────────
func _testar_stats() -> void:
	var stats_sm = load("res://scripts/stats.gd")
	var s = stats_sm.new()
	_ok(s.vida == 100.0, "vida cheia no início")
	s.atualizar(60.0, false)
	_ok(s.fome < 100.0 and s.sede < 100.0, "fome/sede escorrem com o tempo")
	s.fome = 0.0
	s.sede = 0.0
	var vida_antes = s.vida
	s.atualizar(5.0, false)
	_ok(s.vida < vida_antes, "sem vitalidade o dano é contínuo")
	s.comer()
	_ok(s.fome > 0.0, "comer restaura fome")
	s.beber()
	_ok(s.sede > 0.0, "beber restaura sede")
	s.dano(999.0)
	_ok(s.morto, "dano letal marca morto")
	s.renascer()
	_ok(not s.morto and s.vida == 100.0, "renascer restaura vida")
	var d = s.serializar()
	var s2 = stats_sm.new()
	s2.carregar(d)
	_ok(is_equal_approx(s2.fome, d["fome"]), "stats roundtrip serializar→carregar")


# ── save ──────────────────────────────────────────────────────────
func _testar_save() -> void:
	var p = load("res://scripts/partida.gd")
	p.apagar()
	_ok(not p.existe(), "sem save no início")
	var dados := {
		"seed": 54321, "hora": 0.42, "relogio_correndo": true,
		"player": {"x": 10.0, "y": 5.0, "z": -3.0, "yaw": 1.2},
		"stats": {"vida": 80.0, "fome": 60.0, "sede": 70.0, "energia": 50.0},
		"inv": {"frutas": 4},
	}
	_ok(p.salvar(dados), "salvar() retorna true")
	_ok(p.existe(), "arquivo criado")
	var volta: Dictionary = p.carregar()
	_ok(int(volta.get("seed", 0)) == 54321, "seed roundtrip")
	_ok(float(volta.get("hora", 0.0)) == 0.42, "hora roundtrip")
	_ok(int(volta.get("inv", {}).get("frutas", -1)) == 4, "inventário roundtrip")
	_ok(bool(volta.get("relogio_correndo", false)), "estado do relógio roundtrip")

	# migração: save “antigo” sem campos novos → ganha padrões
	var f := FileAccess.open(p.CAMINHO, FileAccess.WRITE)
	f.store_string(JSON.stringify({"v": 1, "seed": 777}))
	f = null
	var velho: Dictionary = p.carregar()
	_ok(int(velho.get("seed", 0)) == 777, "migração preserva dado antigo")
	_ok(velho.has("stats") and velho.has("player") and velho.has("inv"), "migração injeta campos padrão")
	_ok(int(velho.get("v", 0)) == p.VERSAO_SAVE, "migração sobe para a versão atual")
	p.apagar()


# ── mundo completo ────────────────────────────────────────────────
func _testar_mundo() -> void:
	_ok(ResourceLoader.exists("res://scenes/main.tscn"), "main.tscn existe")
	_ok(ResourceLoader.exists("res://icon.svg"), "icon.svg existe")
	var main_sc = load("res://scenes/main.tscn")
	_ok(main_sc.can_instantiate(), "main.tscn instanciável")

	var mundo_sm = load("res://scripts/world/world.gd")
	var m = mundo_sm.criar(12345, {})
	_ok(m != null, "Mundo.criar() constrói sem erros")
	_ok(m.get_node_or_null("Terreno") != null, "terreno presente")
	_ok(m.get_node_or_null("Agua") != null, "água presente")
	_ok(m.jogador != null, "jogador presente")
	_ok(m.hud != null, "HUD presente")
	_ok(m.jogador.position.y > 1.0, "jogador nasce em terra firme")
	var dist_vila = m.jogador.position.distance_to(
		load("res://scripts/world/world_gen.gd").vila(12345))
	_ok(dist_vila < 300.0, "vila na mesma ilha que o spawn")
	# save do mundo roundtrip
	_ok(m.salvar(), "mundo salva")
	var volta: Dictionary = load("res://scripts/partida.gd").carregar()
	_ok(int(volta.get("seed", 0)) == 12345, "seed do mundo roundtrip")
	load("res://scripts/partida.gd").apagar()
	m.free()


# ── chão ──────────────────────────────────────────────────────────
func _testar_terreno() -> void:
	var t = load("res://scripts/world/terrain.gd").criar(12345)
	var normais := PackedVector3Array()
	for bloco in t.get_node("Malha").get_children():
		normais.append_array((bloco.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_NORMAL])
	_ok(t.get_node("Malha").get_child_count() == 16, "terreno em 16 blocos")
	_ok(normais.size() == 160 * 160 * 6, "blocos cobrem o terreno inteiro")
	var para_baixo := 0
	for n in normais:
		if n.y <= 0.0:
			para_baixo += 1
	_ok(normais.size() > 0 and para_baixo == 0, "normais do terreno apontam para cima")
	t.free()

	var g = load("res://scripts/world/world_gen.gd")
	for seed_v in [12345, 54321, 99999]:
		var v: Vector3 = g.vila(seed_v)
		var plano := true
		for dx in range(-15, 16, 3):
			for dz in range(-12, 13, 3):
				if absf(g.altura_malha(seed_v, v.x + dx, v.z + dz) - v.y) > 0.01:
					plano = false
		_ok(plano, "chão plano sob a praça (seed %d)" % seed_v)


func _quadros(n: int) -> void:
	for i in n:
		await physics_frame


func _testar_fisica() -> void:
	var mundo_sm = load("res://scripts/world/world.gd")
	var g = load("res://scripts/world/world_gen.gd")
	var props = load("res://scripts/world/props.gd")
	load("res://scripts/partida.gd").apagar()

	var m = mundo_sm.criar(12345, {})
	root.add_child(m)
	var pedras: Array = m._pedras.duplicate()
	var antes: Array = pedras.map(func(p): return p.position)
	await _quadros(180)
	var j = m.jogador
	_ok(j.is_on_floor(), "após 180 quadros o jogador está no chão")
	var h: float = g.altura_malha(12345, j.position.x, j.position.z)
	_ok(j.position.y > h and j.position.y < h + 1.2, "jogador apoiado na superfície")
	var paradas := pedras.size() > 0
	for i in pedras.size():
		if not pedras[i].freeze or pedras[i].position.distance_to(antes[i]) > 0.01:
			paradas = false
	_ok(paradas, "pedras ficam paradas (%d)" % pedras.size())

	# um raio de cima acha o chão onde a malha é desenhada
	var espaco: PhysicsDirectSpaceState3D = m.get_world_3d().direct_space_state
	var corpo = m.get_node("Terreno/Corpo")
	var acertos := 0
	for ponto in [Vector2(-150, 10), Vector2(-60, -90), Vector2(3.3, 5.1), Vector2(40, 120), Vector2(130, -40)]:
		var yc: float = g.altura_malha(12345, ponto.x, ponto.y)
		var raio := PhysicsRayQueryParameters3D.create(
				Vector3(ponto.x, 200.0, ponto.y), Vector3(ponto.x, -100.0, ponto.y), 1)
		# ignora árvores e arbustos no caminho
		var fora: Array[RID] = []
		var bateu: Dictionary = espaco.intersect_ray(raio)
		while not bateu.is_empty() and bateu["collider"] != corpo:
			fora.append(bateu["rid"])
			raio.exclude = fora
			bateu = espaco.intersect_ray(raio)
		if not bateu.is_empty() and absf(bateu["position"].y - yc) < 0.05 and bateu["normal"].y > 0.0:
			acertos += 1
	_ok(acertos == 5, "terreno colide por cima, na altura da malha (%d/5)" % acertos)

	# atravessou o chão em jogo → volta
	j.position.y = h - 4.0
	await _quadros(120)
	_ok(j.position.y > h and j.is_on_floor(), "jogador abaixo do terreno volta em jogo")

	# empurrar solta a pedra (na praça plana e vazia)
	var v: Vector3 = g.vila(12345)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var x := v.x + 8.0
	var z := v.z - 4.0
	var pedra = props.pedra(Vector3(x, v.y + 0.1, z), rng)
	pedra.position.y += float(pedra.get_meta("assento"))
	m.add_child(pedra)
	m._pedras.append(pedra)
	j.position = Vector3(x, v.y + 0.8, z + 3.0)
	j.velocity = Vector3.ZERO
	j._rig.yaw = 0.0            # frente = -Z, direto para a pedra
	await _quadros(30)
	_ok(pedra.freeze, "pedra parada antes do empurrão")
	j._touch_dir = Vector2(0.0, -1.0)
	await _quadros(90)
	j._touch_dir = Vector2.ZERO
	_ok(not pedra.freeze and pedra.position.z < z - 0.05, "empurrar solta e move a pedra")

	# pedra solta abaixo do terreno volta à superfície
	pedra.sleeping = false
	pedra.position.y = v.y - 5.0
	await _quadros(60)
	_ok(pedra.position.y > g.altura_malha(12345, pedra.position.x, pedra.position.z),
			"pedra abaixo do terreno volta à superfície")
	m.free()

	# save antigo com o jogador enterrado
	var sp: Vector3 = g.spawn(12345)
	var chao: float = g.altura_malha(12345, sp.x, sp.z)
	var m2 = mundo_sm.criar(12345, {"player": {"x": sp.x, "y": chao - 6.0, "z": sp.z, "yaw": 0.0}})
	_ok(is_equal_approx(m2.jogador.position.y, chao + 0.7), "save enterrado volta à superfície (+0.7)")
	root.add_child(m2)
	await _quadros(150)
	_ok(m2.jogador.is_on_floor(), "jogador do save enterrado fica no chão")
	m2.free()
	load("res://scripts/partida.gd").apagar()


# ── energia (v2.0.4) ──────────────────────────────────────────────
func _testar_energia() -> void:
	var sm = load("res://scripts/stats.gd")
	var andando = sm.new()
	var parado = sm.new()
	andando.energia = 40.0
	parado.energia = 40.0
	andando.atualizar(3.0, false, false)
	parado.atualizar(3.0, false, true)
	_ok(andando.energia > 40.0, "energia recarrega andando")
	_ok(parado.energia > andando.energia, "parado recarrega mais rápido")
	var s = sm.new()
	s.atualizar(2.0, true)
	_ok(s.energia < 100.0, "correr gasta energia")
	s.atualizar(100.0, true)
	_ok(not s.pode_sprintar(), "esgotado não corre")
	s.atualizar(1.0, false, true)
	_ok(not s.pode_sprintar(), "esgotado não volta a correr no mesmo instante")
	s.atualizar(5.0, false, true)
	_ok(s.pode_sprintar(), "depois de descansar volta a correr")
	s.atualizar(100.0, false, true)
	_ok(s.energia == 100.0, "recarga para em 100")


func _testar_ajustes() -> void:
	var a = load("res://scripts/ajustes.gd")
	var gib := 1073741824
	_ok(a.escolher(2 * gib, 8, "arm64") == 0, "pouca memória → Baixa")
	_ok(a.escolher(8 * gib, 8, "arm32") == 0, "arm32 → Baixa")
	_ok(a.escolher(4 * gib, 8, "arm64") == 1, "intermediário → Média")
	_ok(a.escolher(12 * gib, 8, "arm64") == 2, "aparelho forte → Alta")


# ── pulo no toque e integração com o Android (v2.0.4) ─────────────
func _botao_toque(touch, id: String) -> Vector2:
	for b in touch._botoes:
		if b["id"] == id:
			return b["c"]
	return Vector2.ZERO


func _altura_do_pulo(j, segurar: bool) -> float:
	await _quadros(30)
	var y0: float = j.position.y
	var onde := _botao_toque(j._touch, "pular")
	j._touch._toque_iniciou(3, onde)
	if not segurar:
		j._touch._toque_fim(3)
	var topo := y0
	for i in 60:
		await physics_frame
		topo = maxf(topo, j.position.y)
	if segurar:
		j._touch._toque_fim(3)
	await _quadros(30)
	return topo - y0


func _testar_pulo_e_android() -> void:
	var partida = load("res://scripts/partida.gd")
	var g = load("res://scripts/world/world_gen.gd")
	partida.apagar()
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._iniciar_mundo(12345, {})
	var m = main.mundo
	var j = m.jogador
	var v: Vector3 = g.vila(12345)
	j.position = Vector3(v.x - 9.0, v.y + 0.8, v.z + 6.0)   # praça livre
	j.reset_physics_interpolation()
	await _quadros(60)

	var alto: float = await _altura_do_pulo(j, true)
	var baixo: float = await _altura_do_pulo(j, false)
	print("::notice title=pulo::no toque, segurando %.2f m · toque curto %.2f m" % [alto, baixo])
	_ok(alto > 1.25 and alto < 1.6, "segurar PULAR = pulo alto (~1,4 m)")
	_ok(baixo > 0.25 and baixo < 0.7, "toque curto = pulo baixo")

	# CORRER desliga e apaga sem energia
	var correr := _botao_toque(j._touch, "correr")
	j._touch._toque_iniciou(4, correr)
	_ok(j._touch._sprint_on, "CORRER liga")
	j.stats.energia = 1.5
	j._touch_dir = Vector2(0.0, -1.0)
	await _quadros(90)
	j._touch_dir = Vector2.ZERO
	_ok(not j._touch._sprint_on and not j._touch_sprint, "CORRER desliga sem energia")
	j._touch._toque_iniciou(4, correr)
	_ok(not j._touch._sprint_on or j.stats.pode_sprintar(), "CORRER não liga sem energia")

	# botão Voltar
	_ok(ProjectSettings.get_setting("application/config/quit_on_go_back") == false,
			"Voltar não fecha o app no jogo")
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_ok(paused and m.hud._pausa.visible, "Voltar abre a pausa")
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_ok(not paused and not m.hud._pausa.visible, "Voltar de novo fecha a pausa")

	# segundo plano
	partida.apagar()
	j.inv["frutas"] = 5
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_ok(partida.existe() and int(partida.carregar()["inv"]["frutas"]) == 5,
			"salva ao ir para segundo plano")

	# pausa: trocar qualidade e FPS
	m.hud.escolher_qualidade(0)
	_ok(is_equal_approx(root.scaling_3d_scale, 0.6) and not m._sol.shadow_enabled,
			"qualidade Baixa aplicada")
	m.hud.escolher_qualidade(2)
	_ok(is_equal_approx(root.scaling_3d_scale, 1.0) and m._sol.shadow_enabled,
			"qualidade Alta aplicada")
	var fps_antes: bool = load("res://scripts/ajustes.gd").mostrar_fps()
	m.hud.alternar_fps()
	_ok(m.hud._fps_lbl.visible != fps_antes, "mostrar FPS alterna")
	m.hud.alternar_fps()
	_ok(ProjectSettings.get_setting("physics/common/physics_interpolation") == true,
			"interpolação de física ligada")
	_ok(j._rig.top_level, "câmera segue a posição interpolada")
	main.free()
	partida.apagar()
