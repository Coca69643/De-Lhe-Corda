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
	_ambiente.fog_density = q["neblina"]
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
	Sons.ambiente(gerador.costa(jogador.position.x, jogador.position.z),
			jogador.position.y)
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
		for k in ["fruta", "pedra", "galho"]:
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
	if jogador.no_agua and gerador.agua_doce(jogador.position.x, jogador.position.z):
		return "beber água do rio"
	return ""


func _tipo_do_item(no: Node3D) -> String:
	return "pedra" if str(no.name).find("pedra") >= 0 else "galho"


func tentar_interagir() -> void:
	if jogador == null or jogador.morto:
		return
	var item: Node3D = item_perto()
	if item != null:
		var tipo := _tipo_do_item(item)
		jogador.inv[tipo] = int(jogador.inv.get(tipo, 0)) + 1
		Sons.play("pegar")
		_vibrar(30)
		notificar.emit("Você pegou uma %s (%d na mochila)." % [tipo, jogador.inv[tipo]])
		item.queue_free()
		return
	var moita: Variant = moita_perto()
	if moita != null:
		var usados := int(_colhidos.get(moita, 0))
		if usados < 3:
			_colhidos[moita] = usados + 1
			Sons.play("pegar")
			_vibrar(20)
			jogador.inv["fruta"] = int(jogador.inv.get("fruta", 0)) + 1
			notificar.emit("Você colheu uma fruta (%d na mochila)." % jogador.inv["fruta"])
		else:
			notificar.emit("Esta moita está sem frutas.")
		return
	if jogador.no_agua:
		if gerador.agua_doce(jogador.position.x, jogador.position.z):
			jogador.stats.beber()
			Sons.play("sorvo")
			_vibrar(25)
			notificar.emit("Você bebeu água do rio.")
		else:
			notificar.emit("Água salgada. Procure o rio.")


func usar_item(idx: int) -> void:
	var itens := ["fruta", "pedra", "galho"]
	if idx < 0 or idx >= itens.size():
		return
	var tipo: String = itens[idx]
	if idx == 0:
		if int(jogador.inv.get("fruta", 0)) <= 0:
			notificar.emit("Sem frutas na mochila.")
			return
		jogador.inv["fruta"] = int(jogador.inv["fruta"]) - 1
		jogador.stats.comer()
		Sons.play("mordida")
		_vibrar(35)
		notificar.emit("Você comeu uma fruta. (+fome)")
		jogador.usar_maos("pick")
		return
	if int(jogador.inv.get(tipo, 0)) <= 0:
		notificar.emit("Sem %ss na mochila." % tipo)
		return
	jogador.segurado = tipo
	Sons.play("golpe")
	jogador.usar_maos("strike")
	notificar.emit("Você empunhou uma %s." % tipo)


func _ao_impactar(qtd: float) -> void:
	Sons.play("impacto")
	notificar.emit("Impacto forte! (-%d de vida)" % int(ceil(qtd)))
	_vibrar(60)


func _vibrar(ms: int) -> void:
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)


func _ao_morrer() -> void:
	Sons.play("morte")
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
	_sol.light_energy = lerpf(0.05, 1.25, dia)
	_sol.light_color = Color(1.0, 0.95, 0.86).lerp(Color(1.0, 0.55, 0.3), quente)
	_lua.light_energy = 0.85 * (1.0 - dia)

	var hor := Color(0.035, 0.06, 0.13).lerp(Color(0.62, 0.76, 0.85), dia) \
			.lerp(Color(0.95, 0.55, 0.32), quente)
	_ceu.set_shader_parameter("topo",
			Color(0.008, 0.016, 0.05).lerp(Color(0.2, 0.44, 0.75), dia))
	_ceu.set_shader_parameter("horizonte", hor)
	_ceu.set_shader_parameter("dir_sol", dir_sol)
	_ceu.set_shader_parameter("noite", 1.0 - dia)
	_ambiente.ambient_light_energy = lerpf(0.8, 0.6, dia)
	_ambiente.ambient_light_color = Color(0.22, 0.3, 0.5).lerp(Color(0.6, 0.66, 0.74), dia)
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
	})
