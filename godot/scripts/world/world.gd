class_name Mundo
extends Node3D
## Orquestrador da ilha: chunks gerados em thread, níveis de detalhe,
## céu/dia-noite, água, jogador, HUD, interações e save automático.

signal notificar(txt: String)
signal sair_para_menu

const DIA_SEGUNDOS := 480.0          # 8 min por ciclo completo
const INTERVALO_CEU := 0.25          # céu/sol: 4x por segundo
const EM_VOO := 2                    # chunks gerando ao mesmo tempo

var seed_v := 12345
var hora := 0.30                      # 0 = meia-noite · 0.5 = meio-dia
var gerador: Gerador = null
var jogador: Player = null
var hud: Hud = null
var spawn := Vector3.ZERO
var agua: Agua = null
var trechos: Dictionary = {}          # Vector2i → Trecho
var lua_acesa := false

var _sol: DirectionalLight3D = null
var _lua: DirectionalLight3D = null
var _ceu: ShaderMaterial = null
var _ambiente: Environment = null
var _sombras := true
var _vista := 150.0
var _lods := [18.0, 60.0, 30.0]
var _tarefas: Dictionary = {}         # Vector2i → id no WorkerThreadPool
var _prontos: Dictionary = {}         # Vector2i → dados (protegido pelo mutex)
var _trava := Mutex.new()
var _ultimo_olho := Vector3(1e9, 0.0, 0.0)
var _colhidos: Dictionary = {}        # posição da moita → frutos já colhidos
var _tempo_autosave := 0.0
var _tempo_ceu := 0.0
var _fps_tempo := 0.0
var _fps_frames := 0
var _fps_checa := 0.0
# v2.3.0 — clima, fogueira/abrigo, lobo, pesca, mochila pesada, árvores
var _chuva: Chuva = null
var _proxima_chuva := 38.0     # s até a próxima pancada
var _chuva_tempo := 0.0        # duração restante da chuva atual
var _quedas: Array = []        # árvores derrubadas: [{chunk, modelo, indice}]
var _quedas_anims: Array = []  # quedas em andamento (nó temporário)
var _arvores_hp: Dictionary = {}   # "cx,cz,modelo,i" → vida restante
var _lobos: Array = []
var _lobo_respawn := 45.0
var _pesca_cd := 0.0
var _pesca_em := -1.0          # s até o peixe morder (-1 = não está pescando)
var _peso_tick := 0.0
var _neblina_base := 0.0065


static func criar(seed_novo: int, dados: Dictionary = {}) -> Mundo:
	var m := Mundo.new()
	m.name = "Mundo"
	m.seed_v = seed_novo
	m.hora = float(dados.get("hora", 0.30))
	m.gerador = Gerador.new(seed_novo)
	m._vista = Ajustes.PRESETS[Ajustes.qualidade()]["vista"]
	m.agua = Agua.criar(m.gerador)
	m.add_child(m.agua)
	Flutuavel.nivel_agua_de = func(x: float, z: float) -> float: return m.gerador.nivel_agua(x, z)
	Flutuavel.corrente_de = func(x: float, z: float) -> Vector3: return m.gerador.corrente(x, z)
	m._montar_ceu()
	m._montar_jogador(dados)
	m._montar_hud()
	m._chuva = Chuva.new()
	m.add_child(m._chuva)
	# árvores derrubadas de um save antigo reaparecem em pé? não — ficam fora
	m._restaurar_quedas(dados.get("arvores_caidas", []))
	m._nascer_lobos(seed_novo)
	# o chão debaixo dos pés precisa existir antes do primeiro quadro
	var c := Trecho.coord_de(m.jogador.position.x, m.jogador.position.z)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var k := c + Vector2i(dx, dz)
			m._integrar(Trecho.gerar(m.gerador, k))
	return m


func _montar_ceu() -> void:
	var we := WorldEnvironment.new()
	we.name = "Ambiente"
	_ambiente = Environment.new()
	_ambiente.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	_ceu = ShaderMaterial.new()
	_ceu.shader = load("res://shaders/ceu.gdshader")
	sky.sky_material = _ceu
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	_ambiente.sky = sky
	_ambiente.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_ambiente.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_ambiente.fog_enabled = true
	_ambiente.fog_sky_affect = 0.0
	_ambiente.tonemap_mode = Environment.TONE_MAPPER_ACES
	_ambiente.tonemap_exposure = 0.95
	we.environment = _ambiente
	add_child(we)

	_sol = _luz("Sol", Color(1.0, 0.95, 0.86))
	_lua = _luz("Lua", Color(0.6, 0.72, 1.0))


func _luz(nome: String, cor: Color) -> DirectionalLight3D:
	var l := DirectionalLight3D.new()
	l.name = nome
	# muda poucas vezes por segundo; interpolar não ajuda
	l.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	l.light_color = cor
	l.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	l.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	l.shadow_enabled = true
	add_child(l)
	return l


func _ready() -> void:
	aplicar_qualidade()
	_atualizar_ceu()
	_distribuir(true)
	reset_physics_interpolation()


## Resolução 3D, sombras, distâncias de detalhe e oclusão conforme Ajustes.
func aplicar_qualidade() -> void:
	var q: Dictionary = Ajustes.PRESETS[Ajustes.qualidade()]
	get_viewport().scaling_3d_scale = q["escala"]
	get_viewport().use_occlusion_culling = Ajustes.oclusao()
	_sombras = q["sombras"]
	for l: DirectionalLight3D in [_sol, _lua]:
		l.shadow_enabled = _sombras
		l.directional_shadow_max_distance = maxf(q["sombra_dist"], 1.0)
	RenderingServer.directional_shadow_atlas_set_size(q["sombra_mapa"], true)
	_vista = q["vista"]
	_lods = [q["lod0"], q["lod1"], q["capim"]]
	_neblina_base = q["neblina"]
	_ambiente.fog_density = _neblina_base
	jogador._rig._cam.far = q["distancia"]
	for t: Trecho in trechos.values():
		t.definir_vista(_vista)
	_distribuir(true)


# ── chunks ────────────────────────────────────────────────────────
func _olho() -> Vector3:
	if is_inside_tree():
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			return cam.global_position
	return jogador.position


## Chunks que precisam existir em volta de `p`, do mais perto ao mais longe.
func necessarios(p: Vector3) -> Array[Vector2i]:
	var saida: Array[Vector2i] = []
	var c := Trecho.coord_de(p.x, p.z)
	var n := ceili(_vista / Trecho.LADO) + 1
	for dz in range(-n, n + 1):
		for dx in range(-n, n + 1):
			var k := c + Vector2i(dx, dz)
			var meio := (Vector2(k) + Vector2(0.5, 0.5)) * Trecho.LADO
			var longe := meio.distance_to(Vector2(p.x, p.z)) > _vista + 24.0
			# além da costa só há mar
			if not longe and meio.length() < Gerador.RAIO + 70.0:
				saida.append(k)
	saida.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - c).length_squared() < (b - c).length_squared())
	return saida


func _integrar(dados: Dictionary) -> void:
	var k: Vector2i = dados["coord"]
	if trechos.has(k):
		return
	var t := Trecho.criar(dados, _vista)
	trechos[k] = t
	add_child(t)
	_aplicar_quedas(t, k)
	t.distribuir(_olho(), _lods)


func _gerar_em_thread(g: Gerador, k: Vector2i) -> void:
	var dados := Trecho.gerar(g, k)
	_trava.lock()
	_prontos[k] = dados
	_trava.unlock()


## Um chunk integrado por quadro; no máximo EM_VOO na fila das threads.
func _transmitir() -> void:
	var p := jogador.position
	var querer := necessarios(p)
	for k: Vector2i in _tarefas.keys():
		if WorkerThreadPool.is_task_completed(_tarefas[k]):
			WorkerThreadPool.wait_for_task_completion(_tarefas[k])
			_tarefas.erase(k)
			break
	_trava.lock()
	var chegou: Variant = null
	for k: Vector2i in _prontos.keys():
		if not _tarefas.has(k):
			chegou = _prontos[k]
			_prontos.erase(k)
			break
	_trava.unlock()
	if chegou != null:
		_integrar(chegou)
	for k in querer:
		if _tarefas.size() >= EM_VOO:
			break
		if trechos.has(k) or _tarefas.has(k):
			continue
		_trava.lock()
		var feito := _prontos.has(k)
		_trava.unlock()
		if not feito:
			_tarefas[k] = WorkerThreadPool.add_task(_gerar_em_thread.bind(gerador, k))
	for k: Vector2i in trechos.keys():
		var meio := (Vector2(k) + Vector2(0.5, 0.5)) * Trecho.LADO
		if meio.distance_to(Vector2(p.x, p.z)) > _vista + Trecho.LADO * 1.5:
			trechos[k].queue_free()
			trechos.erase(k)


## Carrega já tudo que a posição pede (prints e medições).
func carregar_tudo(p: Vector3) -> void:
	for k in necessarios(p):
		if not trechos.has(k):
			_integrar(Trecho.gerar(gerador, k))
	_distribuir(true)


func _distribuir(forcar: bool = false) -> void:
	var olho := _olho()
	if not forcar and olho.distance_to(_ultimo_olho) < 2.5:
		return
	_ultimo_olho = olho
	for t: Trecho in trechos.values():
		# longe de todos os limites de detalhe o chunk não muda
		if forcar or Vector2(t.centro.x - olho.x, t.centro.z - olho.z).length() < 110.0:
			t.distribuir(olho, _lods)


func _exit_tree() -> void:
	for id: int in _tarefas.values():
		WorkerThreadPool.wait_for_task_completion(id)
	_tarefas.clear()


func _process(dt: float) -> void:
	_transmitir()
	_distribuir()
	agua.seguir(_olho())
	Sfx.ambiente(gerador.costa(jogador.position.x, jogador.position.z),
			jogador.position.y)
	if _chuva != null:
		_chuva.seguir(_olho())
		Sfx.chuva(_chuva.intensidade())
	_avancar_quedas(dt)
	# qualidade automática: derruba um nível se o FPS cair (30 é a meta)
	if Ajustes.auto_qualidade():
		_fps_tempo += dt
		_fps_frames += 1
		_fps_checa += dt
		if _fps_checa >= 2.5 and _fps_tempo > 0.0:
			var media := _fps_frames / _fps_tempo
			if media < 27.5 and Ajustes.qualidade() > 0:
				Ajustes.definir_qualidade(Ajustes.qualidade() - 1)
				aplicar_qualidade()
				notificar.emit("Qualidade reduzida para manter 30 FPS.")
			_fps_tempo = 0.0
			_fps_frames = 0
			_fps_checa = 0.0


## Triângulos e chamadas de desenho do último quadro (cena + sombras + UI).
func estatisticas() -> Dictionary:
	var tris := 0
	var chamadas := 0
	var vp := get_viewport()
	for tipo in [Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_TYPE_SHADOW,
			Viewport.RENDER_INFO_TYPE_CANVAS]:
		tris += vp.get_render_info(tipo, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
		chamadas += vp.get_render_info(tipo, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	return {"triangulos": tris, "chamadas": chamadas}


# ── jogador ───────────────────────────────────────────────────────
## Quem atravessou o chão (ou um save enterrado) volta à superfície.
func _proteger_do_chao() -> void:
	var p := jogador.position
	var h := gerador.altura_malha(p.x, p.z)
	if p.y < h:
		jogador.position.y = h + 0.7
		jogador.velocity.y = 0.0
		jogador.reset_physics_interpolation()


func _molhar() -> void:
	var p := jogador.position
	var nivel := gerador.nivel_agua(p.x, p.z)
	jogador.entrar_agua(nivel, p.y - 0.55 < nivel + 0.3)


func _montar_jogador(dados: Dictionary) -> void:
	spawn = gerador.spawn()
	jogador = Player.new()
	jogador.gerador = gerador
	add_child(jogador)
	var p = dados.get("player", {})
	if p is Dictionary and (p as Dictionary).has("x"):
		jogador.restaurar(p)
		# em pé, o centro fica a ≥ 0.55 do chão; menos que 0.4 é enterrado
		var chao := gerador.altura_malha(jogador.position.x, jogador.position.z)
		if jogador.position.y < chao + 0.4:
			jogador.position.y = chao + 0.7
	else:
		jogador.position = spawn
		jogador.yaw_inicial = atan2(spawn.x, spawn.z)    # olhando terra adentro
	if dados.has("stats") and dados["stats"] is Dictionary:
		jogador.stats.carregar(dados["stats"])
	if dados.has("inv") and dados["inv"] is Dictionary:
		var inv: Dictionary = dados["inv"]
		if inv.has("frutas") and not inv.has("fruta"):
			jogador.inv["fruta"] = int(inv["frutas"])   # save v2.1 → v2.2
		for k in Compendio.TIPOS:
			jogador.inv[k] = int(inv.get(k, 0))
	jogador.morreu.connect(_ao_morrer)
	jogador.impactou.connect(_ao_impactar)
	jogador.interagir_tocado.connect(tentar_interagir)
	jogador.pausar_tocado.connect(func() -> void: hud.alternar_pausa())


func _montar_hud() -> void:
	hud = Hud.criar(jogador, self)
	add_child(hud)
	notificar.connect(hud.notificar)
	# a hotbar consome o toque antes do joystick (senão arrastar nela move o jogador)
	if jogador != null and jogador._touch != null:
		jogador._touch.hud = hud


## Item solto (pedra/galho) ao alcance da mão (ou null).
func item_perto() -> Node3D:
	var p := jogador.position
	var c := Trecho.coord_de(p.x, p.z)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var t: Trecho = trechos.get(c + Vector2i(dx, dz))
			if t == null:
				continue
			for no in t.get_children():
				if not no.is_in_group("item_solto"):
					continue
				var d: Vector3 = (no as Node3D).global_position - p
				if Vector2(d.x, d.z).length() < 1.5 and absf(d.y) < 1.6:
					return no as Node3D
	return null


## Moita com frutos ao alcance da mão (ou null).
func moita_perto() -> Variant:
	var p := jogador.position
	var c := Trecho.coord_de(p.x, p.z)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var t: Trecho = trechos.get(c + Vector2i(dx, dz))
			if t == null:
				continue
			for f in t.frutos:
				if Vector2(f.x - p.x, f.z - p.z).length() < 1.7:
					return f
	return null


## Texto do prompt contextual ("" quando nada por perto).
func prompt_atual() -> String:
	if jogador == null or jogador.morto:
		return ""
	var item: Node3D = item_perto()
	if item != null:
		return "pegar %s" % _tipo_do_item(item)
	if moita_perto() != null:
		return "colher fruta"
	if jogador.segurado == "vara" and _perto_do_rio() and _pesca_em < 0.0:
		return "pescar no rio"
	if _pode_cozinhar():
		return "assar no fogo"
	if jogador.no_agua and gerador.agua_doce(jogador.position.x, jogador.position.z):
		return "beber água do rio"
	return ""


func _tipo_do_item(no: Node3D) -> String:
	var n := str(no.name)
	if n.find("madeira") >= 0:
		return "madeira"
	if n.find("carne") >= 0:
		return "carne_crua"
	if n.find("peixe") >= 0:
		return "peixe_cru"
	return "pedra" if n.find("pedra") >= 0 else "galho"


func tentar_interagir() -> void:
	if jogador == null or jogador.morto:
		return
	var item: Node3D = item_perto()
	if item != null:
		var tipo := _tipo_do_item(item)
		jogador.inv[tipo] = int(jogador.inv.get(tipo, 0)) + 1
		Sfx.play("pegar")
		_vibrar(30)
		notificar.emit("Você pegou: %s (%d na mochila)." % [Compendio.nome(tipo).to_lower(), jogador.inv[tipo]])
		item.queue_free()
		return
	# pescando com a vara no rio
	if jogador.segurado == "vara" and _perto_do_rio():
		if _pesca_cd > 0.0 or _pesca_em >= 0.0:
			notificar.emit("A linha ainda está na água…")
			return
		_pesca_em = 1.7
		notificar.emit("Pescando…")
		Sfx.play("golpe")
		return
	# assando o que está cru na fogueira
	if _pode_cozinhar():
		_cozinhar_na_fogueira()
		return
	var moita: Variant = moita_perto()
	if moita != null:
		var usados := int(_colhidos.get(moita, 0))
		if usados < 3:
			_colhidos[moita] = usados + 1
			Sfx.play("pegar")
			_vibrar(20)
			jogador.inv["fruta"] = int(jogador.inv.get("fruta", 0)) + 1
			notificar.emit("Você colheu uma fruta (%d na mochila)." % jogador.inv["fruta"])
		else:
			notificar.emit("Esta moita está sem frutas.")
		return
	if jogador.no_agua:
		if gerador.agua_doce(jogador.position.x, jogador.position.z):
			jogador.stats.beber()
			Sfx.play("sorvo")
			_vibrar(25)
			notificar.emit("Você bebeu água do rio.")
		else:
			notificar.emit("Água salgada. Procure o rio.")


func usar_item(idx: int) -> void:
	if idx < 0 or idx >= Compendio.TIPOS.size():
		return
	var tipo: String = Compendio.TIPOS[idx]
	var nome := Compendio.nome(tipo).to_lower()
	# comida: crua vira assada na fogueira; na mochila, come do jeito que está
	if Compendio.fome_de(tipo) > 0.0:
		if int(jogador.inv.get(tipo, 0)) <= 0:
			notificar.emit("Sem %s na mochila." % nome)
			return
		if tipo in ["carne_crua", "peixe_cru"] and _perto_fogueira():
			jogador.inv[tipo] = int(jogador.inv[tipo]) - 1
			var assado := "carne_assada" if tipo == "carne_crua" else "peixe_assado"
			jogador.inv[assado] = int(jogador.inv.get(assado, 0)) + 1
			Sfx.play("pegar")
			_vibrar(25)
			notificar.emit("Assada na fogueira: %s." % Compendio.nome(assado).to_lower())
			return
		jogador.inv[tipo] = int(jogador.inv[tipo]) - 1
		jogador.stats.comer(Compendio.fome_de(tipo))
		Sfx.play("mordida")
		_vibrar(35)
		notificar.emit("Você comeu %s. (+%d de fome)" % [nome, int(Compendio.fome_de(tipo))])
		jogador.usar_maos("pick")
		return
	# empunhar armas, ferramentas e vara
	if tipo in ["pedra", "galho", "machado", "lanca", "vara"]:
		if int(jogador.inv.get(tipo, 0)) <= 0:
			notificar.emit("Sem %s na mochila." % nome)
			return
		jogador.segurado = tipo
		Sfx.play("golpe")
		if tipo == "vara":
			jogador.usar_maos("pick")
			notificar.emit("Vara na mão — encoste no rio e use USAR.")
		else:
			jogador.usar_maos("strike")
			_resolver_strike()
			notificar.emit("Você empunhou: %s." % nome)
		return
	if tipo == "madeira":
		notificar.emit("Madeira serve para o CRIAR (abrigo, fogueira).")
		return
	notificar.emit("Não dá para usar isso.")


func _ao_impactar(qtd: float) -> void:
	Sfx.play("impacto")
	notificar.emit("Impacto forte! (-%d de vida)" % int(ceil(qtd)))
	_vibrar(60)


func _vibrar(ms: int) -> void:
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)


func _ao_morrer() -> void:
	Sfx.play("morte")
	if hud != null:
		hud.tela_morte()


func renascer() -> void:
	jogador.morrer_reset(spawn + Vector3(0, 1.0, 0))
	notificar.emit("Você acordou na praia.")


# ── ciclo ─────────────────────────────────────────────────────────
func _physics_process(dt: float) -> void:
	_proteger_do_chao()
	_molhar()
	hora = fposmod(hora + dt / DIA_SEGUNDOS, 1.0)
	_tempo_ceu += dt
	if _tempo_ceu >= INTERVALO_CEU:
		_tempo_ceu = 0.0
		_atualizar_ceu()

	_tempo_autosave += dt
	if _tempo_autosave >= 30.0:
		_tempo_autosave = 0.0
		salvar()

	_atualizar_clima(dt)
	_atualizar_calor(dt)
	_atualizar_pesca(dt)
	_peso_tick += dt
	if _peso_tick >= 0.35:
		_peso_tick = 0.0
		var peso := Compendio.peso_total(jogador.inv)
		jogador.quilos = peso
		jogador.fator_peso = Compendio.fator_peso(peso)
	# lobos que caem/despawnam; repovoa aos poucos
	for i in range(_lobos.size() - 1, -1, -1):
		if not is_instance_valid(_lobos[i]):
			_lobos.remove_at(i)
	_lobo_respawn -= dt
	if _lobos.size() < 2 and _lobo_respawn <= 0.0:
		_lobo_respawn = 75.0
		_spawn_lobo(false)

	if Input.is_action_just_pressed("interagir"):
		tentar_interagir()
	if Input.is_action_just_pressed("inventario") and hud != null:
		hud.alternar_inventario()
	if Input.is_action_just_pressed("pausa") and hud != null:
		if hud.voltar():
			return
		hud.alternar_pausa()


## Muda a hora e redesenha o céu na hora (prints e medições).
func definir_hora_do_dia(h: float) -> void:
	hora = h
	_atualizar_ceu()


func _atualizar_ceu() -> void:
	if _sol == null:
		return
	var alt := sin((hora - 0.25) * TAU)          # −1 noite · 0 horizonte · 1 zênite
	var azimute := deg_to_rad(-60.0) + (hora - 0.25) * PI
	# direção de onde vem o sol; a lua fica do lado oposto
	# o sol (e a lua) sobem no máximo a 45°: sombras compridas e lua à vista
	var elev := asin(clampf(alt, -1.0, 1.0)) * 0.5
	var dir_sol := Vector3(sin(azimute) * cos(elev), sin(elev), cos(azimute) * cos(elev))
	var dia := smoothstep(-0.10, 0.28, alt)       # 0 noite → 1 dia
	var quente := clampf(1.0 - absf(alt) * 3.6, 0.0, 1.0) * dia  # laranja no horizonte

	lua_acesa = alt < -0.04
	_sol.visible = not lua_acesa
	_lua.visible = lua_acesa
	# nunca rasante: sombra de luz no horizonte só faz ruído
	var rumo := -dir_sol if lua_acesa else dir_sol
	rumo.y = maxf(rumo.y, 0.18)
	var luz := _lua if lua_acesa else _sol
	luz.basis = Basis.looking_at(-rumo.normalized())
	var nuvens := _chuva.intensidade() if _chuva != null else 0.0
	_sol.light_energy = lerpf(0.05, 1.25, dia) * (1.0 - 0.38 * nuvens)
	_sol.light_color = Color(1.0, 0.95, 0.86).lerp(Color(1.0, 0.55, 0.3), quente)
	_lua.light_energy = 0.85 * (1.0 - dia) * (1.0 - 0.25 * nuvens)

	var hor := Color(0.035, 0.06, 0.13).lerp(Color(0.62, 0.76, 0.85), dia) \
			.lerp(Color(0.95, 0.55, 0.32), quente)
	_ceu.set_shader_parameter("topo",
			Color(0.008, 0.016, 0.05).lerp(Color(0.2, 0.44, 0.75), dia))
	_ceu.set_shader_parameter("horizonte", hor)
	_ceu.set_shader_parameter("dir_sol", dir_sol)
	_ceu.set_shader_parameter("noite", 1.0 - dia)
	_ambiente.ambient_light_energy = lerpf(0.8, 0.6, dia)
	_ambiente.ambient_light_color = Color(0.22, 0.3, 0.5).lerp(Color(0.6, 0.66, 0.74), dia)
	_ambiente.fog_density = _neblina_base * (1.0 + 1.1 * nuvens)
	_ambiente.fog_light_color = hor
	agua.definir_ceu(hor, dia)


# ── save ──────────────────────────────────────────────────────────
func salvar() -> bool:
	if jogador == null:
		return false
	return Partida.salvar({
		"seed": seed_v,
		"hora": hora,
		"player": jogador.serializar(),
		"stats": jogador.stats.serializar(),
		"inv": jogador.inv,
		"arvores_caidas": _quedas_salvar(),
	})

# ── v2.3.0: clima, fogo, pesca, caça, quedas ─────────────────────
func _atualizar_clima(dt: float) -> void:
	if _chuva_tempo > 0.0:
		_chuva_tempo -= dt
		if _chuva != null:
			_chuva.definir(true)
		if _chuva_tempo <= 0.0:
			notificar.emit("A chuva passou.")
			if _chuva != null:
				_chuva.definir(false)
			_proxima_chuva = randf_range(75.0, 135.0)
	else:
		if _chuva != null:
			_chuva.definir(false)
		_proxima_chuva -= dt
		if _proxima_chuva <= 0.0:
			_chuva_tempo = randf_range(24.0, 40.0)
			notificar.emit("Começou a chover.")


var _frio_aviso := 0.0

func _atualizar_calor(dt: float) -> void:
	if jogador == null:
		return
	var s := jogador.stats
	if _perto_fogueira():
		s.calor = minf(Stats.MAX, s.calor + 3.2 * dt)
	elif _perto_abrigo():
		s.calor = minf(Stats.MAX, s.calor + 1.35 * dt)
	else:
		var nuvens := _chuva.intensidade() if _chuva != null else 0.0
		var frio := nuvens * 1.5 + (0.9 if lua_acesa else 0.0)
		if frio > 0.05:
			s.calor = maxf(0.0, s.calor - frio * dt)
		else:
			s.calor = minf(Stats.MAX, s.calor + 0.45 * dt)
	if s.calor <= 0.0:
		s.dano(Stats.DANO_FRIO * dt)
		_frio_aviso -= dt
		if _frio_aviso <= 0.0:
			_frio_aviso = 6.0
			notificar.emit("Você está congelando! Procure fogo ou um abrigo.")


func _atualizar_pesca(dt: float) -> void:
	_pesca_cd = maxf(_pesca_cd - dt, 0.0)
	if _pesca_em >= 0.0:
		_pesca_em -= dt
		if _pesca_em <= 0.0:
			jogador.inv["peixe_cru"] = int(jogador.inv.get("peixe_cru", 0)) + 1
			_pesca_em = -1.0
			_pesca_cd = 2.4
			Sfx.play("pegar")
			_vibrar(30)
			notificar.emit("Você pescou um peixe cru!")


func _perto_fogueira() -> bool:
	if jogador == null:
		return false
	for f in get_tree().get_nodes_in_group("fogueira"):
		if f is Fogueira and (f as Fogueira).cobre(jogador.position):
			return true
	return false


func _perto_abrigo() -> bool:
	if jogador == null:
		return false
	for a in get_tree().get_nodes_in_group("abrigo"):
		if a is Abrigo and (a as Abrigo).cobre(jogador.position):
			return true
	return false


func _perto_do_rio() -> bool:
	if jogador == null:
		return false
	var p := jogador.position
	return gerador.rio_dist(p.x, p.z) < 3.5 and not jogador.no_agua


func _pode_cozinhar() -> bool:
	if jogador == null or not _perto_fogueira():
		return false
	return int(jogador.inv.get("carne_crua", 0)) > 0 or int(jogador.inv.get("peixe_cru", 0)) > 0


func _cozinhar_na_fogueira() -> void:
	if int(jogador.inv.get("carne_crua", 0)) > 0:
		jogador.inv["carne_crua"] = int(jogador.inv["carne_crua"]) - 1
		jogador.inv["carne_assada"] = int(jogador.inv.get("carne_assada", 0)) + 1
		Sfx.play("pegar")
		_vibrar(20)
		notificar.emit("Assada na fogueira: carne assada.")
	elif int(jogador.inv.get("peixe_cru", 0)) > 0:
		jogador.inv["peixe_cru"] = int(jogador.inv["peixe_cru"]) - 1
		jogador.inv["peixe_assado"] = int(jogador.inv.get("peixe_assado", 0)) + 1
		Sfx.play("pegar")
		_vibrar(20)
		notificar.emit("Assado na fogueira: peixe assado.")


# ── CRIAR (bancada de receitas) ──────────────────────────────────
func usar_receita(id: String) -> void:
	var receita: Variant = null
	for r in Compendio.RECEITAS:
		if str(r["id"]) == id:
			receita = r
			break
	if receita == null:
		return
	var custo: Dictionary = receita["custo"]
	if not Compendio.tem_para(jogador.inv, custo):
		notificar.emit("Faltam: %s." % Compendio.falta_texto(jogador.inv, custo))
		return
	if receita.has("colocar"):
		var frente := Vector3(-sin(jogador._rig.yaw), 0.0, -cos(jogador._rig.yaw))
		var p := jogador.position + frente * 2.4
		if gerador.altura_malha(p.x, p.z) < 0.35:
			notificar.emit("Lugar alagado — recue alguns passos.")
			return
	jogador.inv = Compendio.consumir(jogador.inv, custo)
	if receita.has("resultado"):
		var tipo: String = receita["resultado"]
		jogador.inv[tipo] = int(jogador.inv.get(tipo, 0)) + 1
		notificar.emit("Criado: %s." % Compendio.nome(tipo))
	elif receita.has("colocar"):
		_colocar(str(receita["colocar"]))
	Sfx.play("pegar")
	_vibrar(25)


func _colocar(o_que: String) -> void:
	# ponto de colocação: 2,4 m à frente do jogador, no chão
	var frente := Vector3(-sin(jogador._rig.yaw), 0.0, -cos(jogador._rig.yaw))
	var p := jogador.position + frente * 2.4
	var h := gerador.altura_malha(p.x, p.z)
	if o_que == "fogueira":
		var f := Fogueira.new()
		f.position = Vector3(p.x, h + 0.02, p.z)
		add_child(f)
		notificar.emit("Fogueira acesa.")
	elif o_que == "abrigo":
		var a := Abrigo.new()
		a.position = Vector3(p.x, h + 0.02, p.z)
		a.rotation.y = jogador._rig.yaw + PI   # abertura virada para o construtor
		add_child(a)
		notificar.emit("Abrigo montado.")


# ── lobos ─────────────────────────────────────────────────────────
func _nascer_lobos(seed_novo: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_novo * 7919 + 17
	for i in 2:
		_spawn_lobo(true, rng)


func _spawn_lobo(respawno: bool, rng: RandomNumberGenerator = null) -> void:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var origem: Vector3 = spawn
	for tentativa in 12:
		var ang := rng.randf() * TAU
		var dist := 90.0 + rng.randf() * 70.0 if not respawno else 120.0 + rng.randf() * 60.0
		var p := origem + Vector3(cos(ang), 0.0, sin(ang)) * dist
		var h := gerador.altura_malha(p.x, p.z)
		if h < 0.5 or gerador.declive(p.x, p.z) > 0.55:
			continue
		if gerador.rio_dist(p.x, p.z) < gerador.rio_largura(sqrt(p.x * p.x + p.z * p.z)) + 2.0:
			continue
		var lobo := Lobo.new()
		lobo.jogador = jogador
		lobo.position = Vector3(p.x, h + 0.4, p.z)
		lobo.golpeou.connect(_ao_lobo_golpe)
		lobo.morreu.connect(_ao_lobo_morreu)
		add_child(lobo)
		_lobos.append(lobo)
		return


func _ao_lobo_golpe(dano: float, _origem: Vector3) -> void:
	if jogador == null or jogador.morto:
		return
	jogador.stats.dano(dano)
	Sfx.play("impacto")
	_vibrar(70)
	notificar.emit("O lobo te mordeu! (-%d de vida)" % int(ceil(dano)))


func _ao_lobo_morreu(pos: Vector3) -> void:
	_drop_item("carne_crua", pos, 2 + (randi() % 2))
	notificar.emit("Um lobo abatido — carne na mão.")


# ── queda de itens (madeira, carne) ───────────────────────────────
static var _malha_carne_cache: ArrayMesh = null

static func _malha_carne() -> ArrayMesh:
	if _malha_carne_cache != null:
		return _malha_carne_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var anel: Array[Vector3] = []
	const N := 9
	for i in N:
		var a := TAU * float(i) / float(N)
		var r := 0.13 + rng.randf_range(-0.03, 0.03)
		anel.append(Vector3(cos(a) * r, sin(a) * r * 0.62, rng.randf_range(-0.05, 0.05)))
	var frente := Vector3(0.0, 0.0, 0.1)
	var trás := Vector3(0.0, 0.0, -0.1)
	for i in N:
		var j := (i + 1) % N
		st.add_vertex(anel[i]); st.add_vertex(anel[j]); st.add_vertex(frente)
		st.add_vertex(anel[j]); st.add_vertex(anel[i]); st.add_vertex(trás)
	st.generate_normals()
	var m := ArrayMesh.new()
	st.commit(m)
	_malha_carne_cache = m
	return m


func _drop_item(tipo: String, pos: Vector3, qtd: int) -> void:
	var c := Trecho.coord_de(pos.x, pos.z)
	var t: Trecho = trechos.get(c)
	for i in qtd:
		var rb := RigidBody3D.new()
		var ang := randf() * TAU
		var raio := 0.6 + randf() * 0.9
		var dx := cos(ang) * raio
		var dz := sin(ang) * raio
		var h := gerador.altura_malha(pos.x + dx, pos.z + dz)
		rb.name = "Item_%s_%d" % [tipo, Time.get_ticks_msec() % 100000 + i]
		rb.collision_layer = 4
		rb.collision_mask = 1 | 4
		rb.mass = 2.2 if tipo == "madeira" else 0.9
		rb.linear_damp = 0.1
		rb.position = Vector3(pos.x + dx, maxf(h, gerador.nivel_agua(pos.x + dx, pos.z + dz)) + 0.5, pos.z + dz)
		rb.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		rb.add_to_group("item_solto")
		var mi := MeshInstance3D.new()
		var mat := StandardMaterial3D.new()
		mat.roughness = 0.85
		if tipo == "madeira":
			mi.mesh = Recursos.malha("tronco_caido_lod2")
			mi.scale = Vector3(0.5, 0.5, 0.5)
			mi.rotation = Vector3(0.0, randf() * TAU, PI / 2.0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif tipo == "carne_crua":
			mi.mesh = _malha_carne()
			mat.albedo_color = Color(0.52, 0.15, 0.14)
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mi.material_override = mat
		elif tipo == "carne_assada":
			mi.mesh = _malha_carne()
			mat.albedo_color = Color(0.4, 0.22, 0.1)
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mi.material_override = mat
		rb.add_child(mi)
		var col := CollisionShape3D.new()
		var forma := SphereShape3D.new()
		forma.radius = 0.2 if tipo == "madeira" else 0.13
		col.shape = forma
		rb.add_child(col)
		if tipo in ["madeira", "galho"]:
			var flutuador := Flutuavel.new()
			flutuador.tipo = tipo
			rb.add_child(flutuador)
		if t != null:
			t.add_child(rb)
		else:
			add_child(rb)


# ── machado na árvore ─────────────────────────────────────────────
func _resolver_strike() -> void:
	if jogador == null:
		return
	var jp := jogador.position
	var frente := Vector3(-sin(jogador._rig.yaw), 0.0, -cos(jogador._rig.yaw))
	var dano_lobo := 0.0
	var dano_arvore := 0.0
	match jogador.segurado:
		"lanca":
			dano_lobo = 34.0
			dano_arvore = 10.0
		"machado":
			dano_lobo = 26.0
			dano_arvore = 22.0
		"pedra":
			dano_lobo = 14.0
			dano_arvore = 6.0
		_:
			dano_lobo = 9.0
			dano_arvore = 4.0
	# primeiro o lobo no caminho
	var alvo: Lobo = null
	var melhor_d := 1.9
	for l: Lobo in _lobos:
		if not is_instance_valid(l) or l.estado == "morto":
			continue
		var d := jp.distance_to(l.global_position)
		if d > melhor_d:
			continue
		var dir := l.global_position - jp
		dir.y = 0.0
		if dir.length_squared() > 0.001 and frente.dot(dir.normalized()) < 0.15:
			continue
		melhor_d = d
		alvo = l
	if alvo != null:
		alvo.sofrer_dano(dano_lobo, jp)
		return
	# senão, a árvore de pé mais próxima à nossa frente
	var melhor := {}
	for t in trechos.values():
		if not t is Trecho:
			continue
		var achado: Dictionary = (t as Trecho).arvore_perto(jp, 2.6, frente)
		if achado.is_empty():
			continue
		if melhor.is_empty() or float(achado["dist"]) < float(melhor["dist"]):
			melhor = achado.duplicate()
			melhor["t"] = t
	if melhor.is_empty():
		return
	var chave := "%d,%d,%s,%d" % [
		(Trecho.coord_de(float(melhor["transform"].origin.x), float(melhor["transform"].origin.z))).x,
		(Trecho.coord_de(float(melhor["transform"].origin.x), float(melhor["transform"].origin.z))).y,
		melhor["modelo"], int(melhor["indice"])]
	var hp := float(_arvores_hp.get(chave, 60.0)) - dano_arvore
	Sfx.play("impacto")
	if hp <= 0.0:
		_arvores_hp.erase(chave)
		_derrubar_arvore(melhor)
	else:
		_arvores_hp[chave] = hp
		if hp <= 18.0:
			notificar.emit("A árvore está rangendo…")


func _derrubar_arvore(melhor: Dictionary) -> void:
	var t: Trecho = melhor["t"]
	var modelo: String = melhor["modelo"]
	var indice: int = melhor["indice"]
	var tr: Transform3D = t.derrubar_arvore(modelo, indice)
	var p := tr.origin
	var c := Trecho.coord_de(p.x, p.z)
	_quedas.append({"chunk": c, "modelo": modelo, "indice": indice})
	# animação: a árvore tomba para longe do jogador em 1,1 s
	var dir := (p - jogador.position)
	dir.y = 0.0
	dir = dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	var eixo := Vector3(dir.z, 0.0, -dir.x).normalized()
	var no := MeshInstance3D.new()
	no.mesh = Recursos.malha("%s_lod0" % modelo)
	no.position = Vector3(p.x, p.y, p.z)
	no.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(no)
	_quedas_anims.append({"no": no, "eixo": eixo, "t": 0.0, "dur": 1.1, "pos": p, "dir": dir})
	notificar.emit("A árvore caiu!")


func _avancar_quedas(dt: float) -> void:
	for i in range(_quedas_anims.size() - 1, -1, -1):
		var q: Dictionary = _quedas_anims[i]
		var no: MeshInstance3D = q["no"]
		q["t"] = float(q["t"]) + dt / float(q["dur"])
		var t := clampf(float(q["t"]), 0.0, 1.0)
		var ang := pow(t, 2.1) * 1.42
		no.quaternion = Quaternion(q["eixo"], ang)
		if t >= 1.0:
			_quedas_anims.remove_at(i)
			var p: Vector3 = q["pos"]
			var dir: Vector3 = q["dir"]
			var pouso := p + dir * 2.0
			no.queue_free()
			Sfx.play("impacto")
			_vibrar(80)
			_drop_item("madeira", Vector3(pouso.x, gerador.altura_malha(pouso.x, pouso.z), pouso.z), 3)


# ── árvores derrubadas: salvar e restaurar ───────────────────────
func _quedas_salvar() -> Array:
	var saida: Array = []
	for q in _quedas:
		saida.append("%d,%d,%s,%d" % [q["chunk"].x, q["chunk"].y, q["modelo"], q["indice"]])
	return saida


func _restaurar_quedas(lista: Array) -> void:
	_quedas.clear()
	for item in lista:
		var partes := str(item).split(",")
		if partes.size() != 4:
			continue
		_quedas.append({"chunk": Vector2i(int(partes[0]), int(partes[1])),
				"modelo": partes[2], "indice": int(partes[3])})


func _aplicar_quedas(t: Trecho, k: Vector2i) -> void:
	for q in _quedas:
		if q["chunk"] == k:
			t.derrubar_arvore(str(q["modelo"]), int(q["indice"]))
