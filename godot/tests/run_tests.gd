extends SceneTree
## Testes headless do motor Godot — roda em CI:
##   godot --headheadless... (ver .github/workflows/godot.yml)
## Cobre: identidade JOGO, HFSM (transições + bubbling), gerador da ilha,
## stats, save com migração e criação completa do Mundo.

var falhas := 0
var total := 0


func _init() -> void:
	print("— testes do motor Godot —")
	_testar_identidade()
	_testar_fsm()
	_testar_gerador()
	_testar_stats()
	_testar_save()
	_testar_mundo()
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
	_ok(const_map.get("VERSAO", "") == "2.0.2", "VERSAO = 2.0.2")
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
