class_name Mundo
extends Node3D
## Orquestrador da ilha: terreno, água, céu/dia-noite, props, jogador,
## HUD, interações (Grande Relógio/frutas) e save automático.

signal notificar(txt: String)
signal sair_para_menu

const DIA_SEGUNDOS := 480.0          # 8 min por ciclo completo
const VELOCIDADE_NORMAL := 1.0
const INTERVALO_CEU := 0.25          # céu/sol: 4x por segundo
const INTERVALO_CEU_ACELERADO := 0.08

var seed_v := 12345
var hora := 0.30                      # 0 = meia-noite · 0.5 = meio-dia
var relogio_correndo := false
var jogador: Player = null
var hud: Hud = null
var spawn := Vector3.ZERO

var _sol: DirectionalLight3D = null
var _ceu: ProceduralSkyMaterial = null
var _ambiente: Environment = null
var _perto_relogio := false
var _arbusto_alvo: Node3D = null
var _arbustos: Dictionary = {}        # Area3D → resta (frutas)
var _tempo_autosave := 0.0
var _ponteiros: Node3D = null
var _pedras: Array[RigidBody3D] = []
var _velocidade_dia := VELOCIDADE_NORMAL
var _tempo_ceu := 0.0


static func criar(seed_novo: int, dados: Dictionary = {}) -> Mundo:
	var m := Mundo.new()
	m.name = "Mundo"
	m.seed_v = seed_novo
	m.hora = float(dados.get("hora", 0.30))
	m.relogio_correndo = bool(dados.get("relogio_correndo", false))

	m.add_child(Terreno.criar(seed_novo))
	m.add_child(Agua.criar(Gerador.LADO * 2.0))
	m._montar_ceu()
	m._montar_props()
	m._montar_jogador(dados)
	m._montar_hud()
	return m


func _montar_ceu() -> void:
	var we := WorldEnvironment.new()
	we.name = "Ambiente"
	_ambiente = Environment.new()
	_ambiente.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	_ceu = ProceduralSkyMaterial.new()
	sky.sky_material = _ceu
	_ambiente.sky = sky
	_ambiente.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_ambiente.ambient_light_color = Color(0.55, 0.62, 0.72)
	_ambiente.ambient_light_energy = 0.6
	_ambiente.fog_enabled = true
	_ambiente.fog_light_color = Color(0.6, 0.72, 0.8)
	_ambiente.fog_density = 0.0035
	_ambiente.tonemap_mode = Environment.TONE_MAPPER_ACES
	_ambiente.tonemap_exposure = 1.05
	we.environment = _ambiente
	add_child(we)

	_sol = DirectionalLight3D.new()
	_sol.name = "Sol"
	# muda poucas vezes por segundo; interpolar refaria o céu a cada quadro
	_sol.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_sol.light_color = Color(1.0, 0.95, 0.86)
	_sol.light_energy = 1.2
	_sol.shadow_enabled = true
	_sol.directional_shadow_max_distance = 130.0
	add_child(_sol)
	_atualizar_ceu()


func _montar_props() -> void:
	var veg := Vegetacao.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v

	# praça da vila + Grande Relógio
	var vpos := Gerador.vila(seed_v)
	var praca := StaticBody3D.new()
	praca.name = "Praca"
	praca.collision_layer = Props.CAMADA_MUNDO
	var pcol := CollisionShape3D.new()
	var pbx := BoxShape3D.new()
	pbx.size = Vector3(30.0, 0.6, 24.0)
	pcol.shape = pbx
	pcol.position.y = 0.3
	praca.add_child(pcol)
	var pm := MeshInstance3D.new()
	var pmesh := BoxMesh.new()
	pmesh.size = Vector3(30.0, 0.6, 24.0)
	pm.mesh = pmesh
	pm.position.y = 0.3
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.8, 0.74, 0.58)
	pmat.roughness = 0.95
	pm.material_override = pmat
	praca.add_child(pm)
	# topo 10 cm acima do chão plano: dá para subir andando
	praca.position = vpos + Vector3(0, -0.5, 0)
	add_child(praca)

	var relogio := Props.relogio_de_praca(vpos + Vector3(0, 0.1, 0))
	add_child(relogio)
	_ponteiros = relogio.get_meta("ponteiros")
	var area_r: Area3D = null
	for filho in relogio.get_children():
		if filho is StaticBody3D:
			for n in filho.get_children():
				if n is Area3D:
					area_r = n
	if area_r != null:
		area_r.body_entered.connect(_entrou_relogio)
		area_r.body_exited.connect(_saiu_relogio)

	# vegetação e pedras — determinísticas pelo seed
	for i in 150:
		var a := rng.randf() * TAU
		var raio := sqrt(rng.randf()) * (Gerador.RAIO - 24.0)
		var x := cos(a) * raio
		var z := sin(a) * raio
		var h := Gerador.altura_malha(seed_v, x, z)
		var decl := Gerador.declive(seed_v, x, z)
		if h > 1.4 and h < 24.0 and decl < 0.55 and not _na_praca(x, z):
			add_child(Props.arvore(Vector3(x, h - 0.15, z), rng, veg))
	for i in 70:
		var a2 := rng.randf() * TAU
		var raio2 := sqrt(rng.randf()) * (Gerador.RAIO - 12.0)
		var x2 := cos(a2) * raio2
		var z2 := sin(a2) * raio2
		var h2 := Gerador.altura_malha(seed_v, x2, z2)
		if h2 > 0.4 and not _na_praca(x2, z2):
			var pedra := Props.pedra(Vector3(x2, h2, z2), rng)
			pedra.position.y += float(pedra.get_meta("assento"))
			add_child(pedra)
			_pedras.append(pedra)
	for i in 26:
		var a3 := rng.randf() * TAU
		var raio3 := sqrt(rng.randf()) * (Gerador.RAIO - 40.0)
		var x3 := cos(a3) * raio3
		var z3 := sin(a3) * raio3
		var h3 := Gerador.altura_malha(seed_v, x3, z3)
		if h3 > 1.4 and h3 < 14.0 and not _na_praca(x3, z3):
			var arbusto := Props.arbusto(Vector3(x3, h3, z3), rng, veg)
			add_child(arbusto)
			var area: Area3D = null
			for n in arbusto.get_children():
				if n is Area3D:
					area = n
			if area != null:
				_arbustos[area] = 3
				area.body_entered.connect(_entrou_arbusto.bind(area))
				area.body_exited.connect(_saiu_arbusto.bind(area))
	add_child(veg.montar())


func _ready() -> void:
	aplicar_qualidade()
	reset_physics_interpolation()


## Resolução 3D, sombras e distância de visão conforme Ajustes.
func aplicar_qualidade() -> void:
	var q: Dictionary = Ajustes.PRESETS[Ajustes.qualidade()]
	get_viewport().scaling_3d_scale = q["escala"]
	_sol.shadow_enabled = q["sombras"]
	_sol.directional_shadow_max_distance = maxf(q["sombra_dist"], 1.0)
	RenderingServer.directional_shadow_atlas_set_size(q["sombra_mapa"], true)
	_ambiente.fog_density = q["neblina"]
	jogador._rig._cam.far = q["distancia"]


func _na_praca(x: float, z: float) -> bool:
	var v := Gerador.vila(seed_v)
	return absf(x - v.x) < 18.0 and absf(z - v.z) < 15.0


## Quem atravessou o chão (ou um save antigo enterrado) volta à superfície.
func _proteger_do_chao() -> void:
	var p := jogador.position
	var h := Gerador.altura_malha(seed_v, p.x, p.z)
	if p.y < h:
		jogador.position.y = h + 0.7
		jogador.velocity.y = 0.0
		jogador.reset_physics_interpolation()
	for pedra in _pedras:
		if pedra.freeze or pedra.sleeping:
			continue
		var q := pedra.position
		var hq := Gerador.altura_malha(seed_v, q.x, q.z)
		if q.y < hq:
			pedra.position.y = hq + float(pedra.get_meta("raio"))
			pedra.linear_velocity.y = 0.0
			pedra.reset_physics_interpolation()


func _montar_jogador(dados: Dictionary) -> void:
	spawn = Gerador.spawn(seed_v)
	jogador = Player.new()
	jogador.nivel_agua = Agua.NIVEL
	add_child(jogador)
	var p = dados.get("player", {})
	if p is Dictionary and (p as Dictionary).has("x"):
		jogador.restaurar(p)
		# em pé, o centro fica a ≥ 0.55 do chão; menos que 0.4 é enterrado
		var chao := Gerador.altura_malha(seed_v, jogador.position.x, jogador.position.z)
		if jogador.position.y < chao + 0.4:
			jogador.position.y = chao + 0.7
	else:
		jogador.position = spawn
	# câmera olhando para a vila (aplicada no _ready do jogador)
	var vpos := Gerador.vila(seed_v)
	var dir := vpos - jogador.position
	jogador.yaw_inicial = atan2(-dir.x, -dir.z) - PI
	if dados.has("stats") and dados["stats"] is Dictionary:
		jogador.stats.carregar(dados["stats"])
	if dados.has("inv") and dados["inv"] is Dictionary:
		var inv: Dictionary = dados["inv"]
		jogador.inv["frutas"] = int(inv.get("frutas", 0))
	jogador.morreu.connect(_ao_morrer)
	jogador.interagir_tocado.connect(tentar_interagir)
	jogador.pausar_tocado.connect(func() -> void: hud.alternar_pausa())


func _montar_hud() -> void:
	hud = Hud.criar(jogador, self)
	add_child(hud)
	notificar.connect(hud.notificar)
	# a hotbar consome o toque antes do joystick (senão arrastar nela move o jogador)
	if jogador != null and jogador._touch != null:
		jogador._touch.hud = hud


## Texto do prompt contextual ("" quando nada por perto).
func prompt_atual() -> String:
	if jogador == null or jogador.morto:
		return ""
	if _perto_relogio:
		return "o tempo acelera até o meio-dia" if relogio_correndo else "dar corda ao Grande Relógio"
	if _arbusto_alvo != null:
		return "colher fruta"
	if jogador.no_agua and jogador.submerso:
		return "beber água da ilha"
	return ""


# ── interações ────────────────────────────────────────────────────
func _entrou_relogio(b: Node3D) -> void:
	if b == jogador:
		_perto_relogio = true


func _saiu_relogio(b: Node3D) -> void:
	if b == jogador:
		_perto_relogio = false


func _entrou_arbusto(b: Node3D, area: Area3D) -> void:
	if b == jogador:
		_arbusto_alvo = area


func _saiu_arbusto(b: Node3D, area: Area3D) -> void:
	if b == jogador and _arbusto_alvo == area:
		_arbusto_alvo = null


func tentar_interagir() -> void:
	if jogador == null or jogador.morto:
		return
	if _perto_relogio:
		if not relogio_correndo:
			relogio_correndo = true
			_velocidade_dia = 26.0
			notificar.emit("Você deu corda ao Grande Relógio… o tempo acelera!")
			if _ponteiros != null:
				var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
				tw.tween_property(_ponteiros, "rotation:z", _ponteiros.rotation.z - TAU * 2.0, 2.4)
		else:
			notificar.emit("O relógio já está correndo.")
		return
	if _arbusto_alvo != null:
		var resta := int(_arbustos.get(_arbusto_alvo, 0))
		if resta > 0:
			_arbustos[_arbusto_alvo] = resta - 1
			jogador.inv["frutas"] = int(jogador.inv.get("frutas", 0)) + 1
			notificar.emit("Você colheu uma fruta (%d na mochila)." % jogador.inv["frutas"])
		else:
			notificar.emit("O arbusto está sem frutas por enquanto.")
		return
	if jogador.no_agua:
		jogador.stats.beber()
		notificar.emit("Você bebeu água da ilha.")
		return


func usar_item(idx: int) -> void:
	if idx != 0:
		return
	if int(jogador.inv.get("frutas", 0)) <= 0:
		notificar.emit("Sem frutas na mochila.")
		return
	jogador.inv["frutas"] = int(jogador.inv["frutas"]) - 1
	jogador.stats.comer()
	notificar.emit("Você comeu uma fruta. (+fome)")


func _ao_morrer() -> void:
	if hud != null:
		hud.tela_morte()


func renascer() -> void:
	jogador.morrer_reset(spawn + Vector3(0, 1.0, 0))
	notificar.emit("O tempo te devolveu à ilha.")


# ── ciclo ─────────────────────────────────────────────────────────
func _physics_process(dt: float) -> void:
	_proteger_do_chao()
	if hud != null:
		hud.definir_hora(hora)
	var antes := hora
	hora = fposmod(hora + dt / DIA_SEGUNDOS * _velocidade_dia, 1.0)
	if relogio_correndo and _cruzou_meio_dia(antes, hora):
		relogio_correndo = false
		_velocidade_dia = VELOCIDADE_NORMAL
		notificar.emit("Meio-dia voltou à ilha. O sol está no zênite!")
	_tempo_ceu += dt
	if _tempo_ceu >= (INTERVALO_CEU_ACELERADO if relogio_correndo else INTERVALO_CEU):
		_tempo_ceu = 0.0
		_atualizar_ceu()

	_tempo_autosave += dt
	if _tempo_autosave >= 30.0:
		_tempo_autosave = 0.0
		salvar()

	if Input.is_action_just_pressed("interagir"):
		tentar_interagir()
	if Input.is_action_just_pressed("pausa") and hud != null:
		hud.alternar_pausa()


func _cruzou_meio_dia(a: float, b: float) -> bool:
	return a < 0.5 and b >= 0.5


func _atualizar_ceu() -> void:
	if _sol == null:
		return
	var alt := sin((hora - 0.25) * TAU)          # −1 noite · 0 horizonte · 1 zênite
	var elev := asin(clampf(alt, -1.0, 1.0))
	_sol.rotation = Vector3(-elev, deg_to_rad(-60.0) + (hora - 0.25) * PI, 0.0)

	var dia := smoothstep(-0.10, 0.28, alt)       # 0 noite → 1 dia
	var quente := clampf(1.0 - absf(alt) * 3.6, 0.0, 1.0) * dia  # laranja no horizonte
	_sol.light_energy = lerpf(0.05, 1.3, dia)
	_sol.light_color = Color(1.0, 0.95, 0.86).lerp(Color(1.0, 0.55, 0.3), quente)

	var topo_noite := Color(0.01, 0.02, 0.06)
	var topo_dia := Color(0.2, 0.44, 0.75)
	var hor_noite := Color(0.03, 0.05, 0.11)
	var hor_dia := Color(0.62, 0.76, 0.85)
	_ceu.sky_top_color = topo_noite.lerp(topo_dia, dia)
	_ceu.sky_horizon_color = hor_noite.lerp(hor_dia, dia).lerp(Color(0.95, 0.55, 0.32), quente)
	_ceu.ground_bottom_color = Color(0.05, 0.07, 0.09).lerp(Color(0.3, 0.34, 0.3), dia)

	_ambiente.ambient_light_energy = lerpf(0.18, 0.75, dia)
	_ambiente.ambient_light_color = Color(0.3, 0.36, 0.5).lerp(Color(0.6, 0.66, 0.74), dia)
	_ambiente.fog_light_color = hor_noite.lerp(hor_dia, dia).lerp(Color(0.9, 0.55, 0.35), quente)


# ── save ──────────────────────────────────────────────────────────
func salvar() -> bool:
	if jogador == null:
		return false
	return Partida.salvar({
		"seed": seed_v,
		"hora": hora,
		"relogio_correndo": relogio_correndo,
		"player": jogador.serializar(),
		"stats": jogador.stats.serializar(),
		"inv": jogador.inv,
	})
