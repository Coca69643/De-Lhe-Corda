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
	await _testar_fisica_avancada()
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
	_ok(jogo.get("nome", "") == "Tidestruck", "JOGO.nome é 'Tidestruck'")
	_ok(jogo.get("slogan", "") == "Ninguém vem. Sobreviva.", "JOGO.slogan é o oficial")
	_ok(const_map.get("VERSAO", "") == "2.3.0", "VERSAO = 2.3.0")
	_ok(ProjectSettings.get_setting("application/config/name") == "Tidestruck",
			"project.godot nome é 'Tidestruck'")
	_ok(ProjectSettings.get_setting("application/config/description")
			== "Sobrevivência 3D numa ilha selvagem.",
			"descrição do projeto é a oficial")
	_ok(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch") == true,
			"emulate_mouse_from_touch ligado")


# ── HFSM ──────────────────────────────────────────────────────────
class Mock extends RefCounted:
	var intent := Vector3.ZERO
	var alvo_vel := Vector3.ZERO
	var fator_peso := 1.0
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
	var sm = load("res://scripts/world/world_gen.gd")
	var g = sm.new(12345)
	var a1 = g.altura(40.0, -80.0)
	var a2 = sm.new(12345).altura(40.0, -80.0)
	_ok(a1 == a2, "altura determinística (mesmo seed → mesmo valor)")
	var b = sm.new(99999).altura(40.0, -80.0)
	_ok(absf(a1 - b) > 0.0001, "seed diferente → relevo diferente")
	_ok(g.altura(300.0, 0.0) < 0.0, "fora da ilha é fundo do mar")
	_ok(g.altura(460.0, 0.0) < -10.0, "oceano profundo na borda")
	var sp = g.spawn()
	_ok(sp.y > 1.0, "spawn é terra firme (y > 1)")
	_ok(Vector2(sp.x, sp.z).length() < g.RAIO + 30.0, "spawn na ilha")
	var rio: Vector2 = g.rio_ponto(80.0)
	_ok(g.agua_doce(rio.x, rio.y) and g.altura(rio.x, rio.y) < g.nivel_agua(rio.x, rio.y),
			"rio com leito abaixo do espelho d'água")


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
		"seed": 54321, "hora": 0.42,
		"player": {"x": 10.0, "y": 5.0, "z": -3.0, "yaw": 1.2},
		"stats": {"vida": 80.0, "fome": 60.0, "sede": 70.0, "energia": 50.0},
		"inv": {"frutas": 4},   # formato antigo: a migração converte para "fruta"
	}
	_ok(p.salvar(dados), "salvar() retorna true")
	_ok(p.existe(), "arquivo criado")
	var volta: Dictionary = p.carregar()
	_ok(int(volta.get("seed", 0)) == 54321, "seed roundtrip")
	_ok(float(volta.get("hora", 0.0)) == 0.42, "hora roundtrip")
	_ok(int(volta.get("inv", {}).get("fruta", -1)) == 4, "inventário roundtrip (frutas→fruta)")
	_ok(not volta.get("inv", {}).has("frutas"), "save novo não carrega a chave antiga")
	_ok(float(volta.get("player", {}).get("x", 0.0)) == 10.0, "posição roundtrip")

	# save do mundo antigo: a posição não vale no mapa novo, o resto vale
	var fa := FileAccess.open(p.CAMINHO, FileAccess.WRITE)
	fa.store_string(JSON.stringify({"v": 2, "seed": 5, "player": {"x": 1.0, "y": 2.0, "z": 3.0},
			"inv": {"frutas": 2}}))
	fa = null
	var v2: Dictionary = p.carregar()
	_ok(not v2["player"].has("x") and int(v2["inv"]["fruta"]) == 2,
			"save v2 perde só a posição")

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
	_ok(m.trechos.size() == 9, "9 chunks de chão sob o jogador")
	_ok(m.get_node_or_null("Agua") != null, "água presente")
	_ok(m.jogador != null, "jogador presente")
	_ok(m.hud != null, "HUD presente")
	_ok(m.jogador.position.y > 1.0, "jogador nasce em terra firme")
	# save do mundo roundtrip
	_ok(m.salvar(), "mundo salva")
	var volta: Dictionary = load("res://scripts/partida.gd").carregar()
	_ok(int(volta.get("seed", 0)) == 12345, "seed do mundo roundtrip")
	load("res://scripts/partida.gd").apagar()
	m.free()


# ── chão ──────────────────────────────────────────────────────────
func _testar_terreno() -> void:
	var g = load("res://scripts/world/world_gen.gd").new(12345)
	var tr = load("res://scripts/world/chunk.gd")
	var k: Vector2i = tr.coord_de(g.spawn().x, g.spawn().z)
	var d: Dictionary = tr.gerar(g, k)
	var normais: PackedVector3Array = d["lod0"][Mesh.ARRAY_NORMAL]
	var para_baixo := 0
	for n in normais:
		if n.y <= 0.0:
			para_baixo += 1
	_ok(normais.size() > 625 and para_baixo == 0, "normais do terreno apontam para cima")
	var faces: PackedVector3Array = d["faces"]
	var erro := 0.0
	var ox: float = k.x * g.TRECHO
	var oz: float = k.y * g.TRECHO
	for i in range(0, faces.size(), 3):
		var meio := (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0
		erro = maxf(erro, absf(meio.y - g.altura_malha(ox + meio.x, oz + meio.z)))
	_ok(faces.size() == 24 * 24 * 6 and erro < 0.01, "altura_malha = malha desenhada")
	var caixa := [null]
	var id := WorkerThreadPool.add_task(func() -> void: caixa[0] = tr.gerar(g, k))
	WorkerThreadPool.wait_for_task_completion(id)
	_ok(caixa[0] != null and var_to_bytes(caixa[0]) == var_to_bytes(d),
			"chunk gerado na thread é idêntico")


func _quadros(n: int) -> void:
	for i in n:
		await physics_frame


func _testar_fisica() -> void:
	var mundo_sm = load("res://scripts/world/world.gd")
	var g = load("res://scripts/world/world_gen.gd").new(12345)
	load("res://scripts/partida.gd").apagar()

	var m = mundo_sm.criar(12345, {})
	root.add_child(m)
	await _quadros(180)
	var j = m.jogador
	_ok(j.is_on_floor(), "após 180 quadros o jogador está no chão")
	var h: float = g.altura_malha(j.position.x, j.position.z)
	_ok(j.position.y > h and j.position.y < h + 1.2, "jogador apoiado na superfície")

	# um raio de cima acha o chão onde a malha é desenhada
	var espaco: PhysicsDirectSpaceState3D = m.get_world_3d().direct_space_state
	var acertos := 0
	var sp: Vector3 = g.spawn()
	for d in [Vector2(2, 1), Vector2(-3, 2), Vector2(1, -4), Vector2(-2, -2), Vector2(4, 3)]:
		var x: float = sp.x + d.x
		var z: float = sp.z + d.y
		var yc: float = g.altura_malha(x, z)
		var raio := PhysicsRayQueryParameters3D.create(
				Vector3(x, 200.0, z), Vector3(x, -100.0, z), 1)
		var bateu: Dictionary = espaco.intersect_ray(raio)
		if not bateu.is_empty() and absf(bateu["position"].y - yc) < 0.05 and bateu["normal"].y > 0.0:
			acertos += 1
	_ok(acertos == 5, "terreno colide por cima, na altura da malha (%d/5)" % acertos)

	# atravessou o chão em jogo → volta
	j.position.y = h - 4.0
	await _quadros(120)
	_ok(j.position.y > h and j.is_on_floor(), "jogador abaixo do terreno volta em jogo")

	# no rio a água é doce: dá para beber
	var rio: Vector2 = g.rio_ponto(90.0)
	j.position = Vector3(rio.x, g.altura_malha(rio.x, rio.y) + 0.8, rio.y)
	j.reset_physics_interpolation()
	m.carregar_tudo(j.position)
	await _quadros(10)
	j.stats.sede = 40.0
	m.tentar_interagir()
	_ok(j.stats.sede > 40.0, "beber água do rio")
	m.free()

	# save antigo com o jogador enterrado
	var chao: float = g.altura_malha(sp.x, sp.z)
	var m2 = mundo_sm.criar(12345, {"player": {"x": sp.x, "y": chao - 6.0, "z": sp.z, "yaw": 0.0}})
	_ok(is_equal_approx(m2.jogador.position.y, chao + 0.7), "save enterrado volta à superfície (+0.7)")
	root.add_child(m2)
	await _quadros(150)
	_ok(m2.jogador.is_on_floor(), "jogador do save enterrado fica no chão")
	m2.free()
	load("res://scripts/partida.gd").apagar()


# ── física avançada: itens 1, 5 e 6 (v2.2.0) ───────────────────────
func _testar_fisica_avancada() -> void:
	var g = load("res://scripts/world/world_gen.gd").new(12345)
	var tr = load("res://scripts/world/chunk.gd")
	var sp: Vector3 = g.spawn()
	var k: Vector2i = tr.coord_de(sp.x, sp.z)

	# 1) itens soltos (pedra/galho): determinísticos, em terra, fora do spawn
	var d1: Dictionary = tr.gerar(g, k)
	var d2: Dictionary = tr.gerar(g, k)
	var i1: Array = d1.get("itens_soltos", [])
	_ok(var_to_bytes(i1) == var_to_bytes(d2.get("itens_soltos", [])),
			"itens soltos determinísticos (mesma seed)")
	var local_ok := true
	for it: Dictionary in i1:
		var p: Vector3 = it["pos"]
		if g.altura_malha(p.x, p.z) < 0.3:
			local_ok = false
		if Vector2(p.x - sp.x, p.z - sp.z).length() < 5.0:
			local_ok = false
	_ok(local_ok, "itens soltos em terra firme e fora do raio de spawn")
	var total_itens := 0
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			total_itens += tr.gerar(g, k + Vector2i(dx, dz)).get("itens_soltos", []).size()
	print("::notice title=itens2::%d pedras/galhos soltos nos 9 chunks ao redor do spawn" % total_itens)
	_ok(total_itens >= 3, "arredores com itens soltos (%d)" % total_itens)

	# 1b) capim com o declive real: na praia a areia pesa mais que zero
	var achada := false
	var areia := 0.0
	for r in range(60, 280, 4):
		var ang := 0.9
		var x := cos(ang) * float(r)
		var z := sin(ang) * float(r)
		var h: float = g.altura(x, z)
		if h > 0.2 and h < 1.0:
			areia = g.pesos(x, z, h, g.declive(x, z)).r
			achada = true
			break
	_ok(achada and areia > 0.5, "praia com areia dominante (%.2f)" % areia)

	# 1c) pedra assentada pelo ponto mais baixo, não pelo centro
	var caixa: AABB = Recursos.malha("rocha_a_lod1").get_aabb()
	var trng := Transform3D(Basis(Vector3.UP, 0.7), Vector3(3.0, 10.0, -2.0))
	var assentadas: Array = tr._assentar("rocha_a", [trng])
	var b: Basis = (assentadas[0] as Transform3D).basis
	var menor := INF
	for canto in 8:
		menor = minf(menor, (b * caixa.get_endpoint(canto)).y)
	var baixo: float = assentadas[0].origin.y + menor
	_ok(absf(baixo - (trng.origin.y - 0.07)) < 0.001,
			"pedra assentada: ponto mais baixo encosta no chão (%.4f)" % baixo)

	# mundo novo para a física dinâmica
	load("res://scripts/partida.gd").apagar()
	var m = load("res://scripts/world/world.gd").criar(12345, {})
	root.add_child(m)
	await _quadros(30)
	var j = m.jogador

	# 6a) correnteza no rio empurra para o mar
	var rio: Vector2 = g.rio_ponto(80.0)
	var corr: Vector3 = g.corrente(rio.x, rio.y)
	_ok(Vector2(corr.x, corr.z).length() > 0.2,
			"correnteza no rio (%.2f m/s)" % Vector2(corr.x, corr.z).length())

	# 6b) peso da mochila deixa o corpo mais lento
	j.inv = {"fruta": 0, "pedra": 0, "galho": 0}
	var massa0: float = j._massa()
	j.inv = {"fruta": 10, "pedra": 8, "galho": 4}   # 22 itens
	var massa1: float = j._massa()
	print("::notice title=peso::massa com 0 itens %.3f · com 22 itens %.3f" % [massa0, massa1])
	_ok(massa0 == 1.0 and massa1 < massa0 and massa1 > 0.4,
			"mochila pesada deixa o corpo mais lento (%.2f → %.2f)" % [massa0, massa1])

	# 6c) atrito por tipo de chão: sempre dentro do piso de tração
	j.inv = {"fruta": 0, "pedra": 0, "galho": 0}
	j._atualizar_peso_e_atrito()
	_ok(j.superficie in ["grama", "areia", "rocha", "lama"],
			"superfície reconhecida (%s)" % j.superficie)
	_ok(j._tracao >= 0.42 and j._tracao <= 1.0,
			"tração no intervalo [0.42, 1.0] (%.2f)" % j._tracao)

	# 5a) queda livre acelera e trava no terminal de 38 m/s
	j.position = Vector3(j.position.x, j.position.y + 150.0, j.position.z)
	j.velocity = Vector3.ZERO
	j.reset_physics_interpolation()
	var menor_v := 0.0
	for i in 200:
		await physics_frame
		menor_v = minf(menor_v, j.velocity.y)
	print("::notice title=terminal::queda atingiu no mínimo %.1f m/s (limite 38.0)" % menor_v)
	_ok(menor_v <= -20.0, "queda acumula velocidade (%.1f m/s)" % menor_v)
	_ok(menor_v >= -38.01, "velocidade terminal respeitada (%.1f m/s)" % menor_v)

	# 5b) dano de impacto: limiar de 12 m/s, fator 4, zero abaixo do limiar
	var vida0: float = j.stats.vida
	j._aterrissar(11.0)
	_ok(is_equal_approx(j.stats.vida, vida0), "aterrar a 11 m/s não causa dano")
	j._aterrissar(20.0)
	var esperado := vida0 - (20.0 - 12.0) * 4.0
	print("::notice title=impacto::queda de 20 m/s → vida %.0f (esperado %.0f)" % [j.stats.vida, esperado])
	_ok(absf(j.stats.vida - esperado) < 0.01,
			"impacto de 20 m/s → %.0f de dano" % ((20.0 - 12.0) * 4.0))

	m.free()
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
	var g = load("res://scripts/world/world_gen.gd").new(12345)
	partida.apagar()
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._iniciar_mundo(12345, {})
	var m = main.mundo
	var j = m.jogador
	var sp: Vector3 = g.spawn()
	j.position = sp   # praia livre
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
	j.inv["fruta"] = 5
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_ok(partida.existe() and int(partida.carregar()["inv"]["fruta"]) == 5,
			"salva ao ir para segundo plano")

	# pausa: trocar qualidade e FPS
	m.hud.escolher_qualidade(0)
	_ok(is_equal_approx(root.scaling_3d_scale, 0.5) and not m._sol.shadow_enabled,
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
