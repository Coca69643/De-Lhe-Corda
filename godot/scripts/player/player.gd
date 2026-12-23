class_name Player
extends CharacterBody3D
## Jogador: CharacterBody3D sobre Jolt + HFSM em camadas (ver player_states.gd).
## Gravidade avançada: escala por entidade, corte de pulo variável, terminal
## velocity, arrasto de água e empuxo (nado) — realismo sem perder resposta.

signal morreu
signal interagir_tocado
signal pausar_tocado

const GRAVIDADE := 9.8
const TERMINAL := 55.0
const ALTURA_PULO := 1.45
const ACEL_CHAO := 30.0
const ACEL_AR := 16.0
const ACEL_AGUA := 10.0
const EMPUXO := 0.55          # quanta gravidade a água anula ao submergir
const ACEL_ROTACAO := 10.0

var stats := Stats.new()
var maquina: StateMachine = null
var intent := Vector3.ZERO   # direção-alvo no espaço do mundo (y=0)
var alvo_vel := Vector3.ZERO
var pediu_pular := false
var sprint_ativo := false
var descer := false
var morto := false
var no_chao := false   # com coyote time (estados de chão)
var piso_real := false # contato real com o solo (aterrissagem)
var no_agua := false
var submerso := false
var escala_gravidade := 1.0   # por entidade (itens podem flutuar/ser pesados)
var yaw_inicial := 0.0        # aplicado no _ready (câmera nasce olhando certo)
var ctrl_vertical := 0.0
var nivel_agua := 0.0
var inv := {"frutas": 0}

var _buffer_pulo := 0.0
var _coyote := 0.0
var _visual: Node3D = null
var _rig: CameraRig = null
var _touch: TouchControls = null
var _angulo_visual := 0.0


func _ready() -> void:
	name = "Jogador"
	collision_layer = 2   # bit 2 — fora do mask da câmera (não colide consigo)
	collision_mask = 1 | 4  # mundo (1) + corpos rígidos (4)
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(50.0)
	floor_stop_on_slope = true
	max_slides = 6

	var caps := CapsuleShape3D.new()
	caps.radius = 0.32
	caps.height = 1.1
	var col := CollisionShape3D.new()
	col.shape = caps
	add_child(col)

	_montar_visual()

	_rig = CameraRig.new()
	_rig.position = Vector3(0.0, 1.0, 0.0)
	add_child(_rig)

	_tocavel = DisplayServer.is_touchscreen_available()
	_touch = TouchControls.new()
	_touch.name = "Toques"
	add_child(_touch)
	_touch.mover.connect(func(v: Vector2) -> void: _touch_dir = v)
	_touch.pular.connect(func() -> void:
		_touch_segurando = true
		_buffer_pulo = 0.14)
	_touch.pular_solto.connect(func() -> void: _touch_segurando = false)
	_touch.sprint.connect(func(v: bool) -> void: _touch_sprint = v)
	_touch.interagir.connect(func() -> void: interagir_tocado.emit())
	_touch.pausar.connect(func() -> void: pausar_tocado.emit())
	_touch.olhar.connect(func(d: Vector2) -> void: _rig.olhar_toque(d))

	_rig.yaw = yaw_inicial
	_rig.rotation.y = yaw_inicial
	maquina = EstadosJogador.raiz(self)
	_nivelar()
	reset_physics_interpolation()


var _touch_dir := Vector2.ZERO
var _touch_segurando := false   # botão PULAR ainda apertado
var _touch_sprint := false


func _nivelar() -> void:
	velocity = Vector3.ZERO


# ── entrada ───────────────────────────────────────────────────────
var _tocavel := false

func _unhandled_input(event: InputEvent) -> void:
	if _tocavel:
		# em telas de toque a câmera é olhada pelo TouchControls (arrasto)
		if event.is_action_pressed("pular"):
			_buffer_pulo = 0.14
		return
	if event is InputEventMouseMotion:
		var mov := event as InputEventMouseMotion
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_rig.olhar(mov.relative)
	elif event is InputEventMouseButton:
		var botao := event as InputEventMouseButton
		if botao.pressed:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("pular"):
		_buffer_pulo = 0.14
	elif event.is_action_pressed("pausa"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _ler_input() -> void:
	var i := Input.get_vector("mover_esquerda", "mover_direita", "mover_tras", "mover_frente")
	if _touch_dir.length_squared() > 0.01:
		# eixo Y do toque é invertido (pra cima na tela = frente)
		i = Vector2(_touch_dir.x, -_touch_dir.y)
	# relativo à câmera: frente da câmera vira -Z do mundo
	var frente := _rig.frente_plano()
	var lateral := _rig.lateral_plano()
	intent = lateral * i.x + frente * i.y
	intent.y = 0.0
	if intent.length() > 1.0:
		intent = intent.normalized()
	sprint_ativo = Input.is_action_pressed("correr") or _touch_sprint
	descer = Input.is_action_pressed("correr") or _touch_sprint


# ── ciclo ─────────────────────────────────────────────────────────
func _physics_process(dt: float) -> void:
	if maquina == null:
		return
	_ler_input()
	# segurar o botão mantém o buffer vivo: corte variável + subida no nado
	if _segurando_pulo():
		_buffer_pulo = maxf(_buffer_pulo, 0.12)
	pediu_pular = _buffer_pulo > 0.0

	# piso real x “chão efetivo” (coyote time para os estados de chão)
	piso_real = is_on_floor()
	if piso_real:
		_coyote = 0.12
	else:
		_coyote = maxf(_coyote - dt, 0.0)
	no_chao = piso_real or _coyote > 0.0

	submerso = no_agua and global_position.y < nivel_agua - 0.15

	var correndo := sprint_ativo and intent.length() > 0.3 and pode_sprintar() and not submerso
	if not morto:
		stats.atualizar(dt, correndo, no_chao and intent.length() < 0.1)
	_touch.definir_pode_correr(pode_sprintar())

	maquina.passo(self, dt)
	_buffer_pulo = maxf(_buffer_pulo - dt, 0.0)

	_mover(dt)
	piso_real = is_on_floor()
	_girar_visual(dt)

	if not morto and stats.morto:
		morto = true
		maquina.solicitar("morto", self)
		morreu.emit()


func _mover(dt: float) -> void:
	# aceleração horizontal rumo ao alvo dos estados
	var acel := ACEL_CHAO if no_chao else ACEL_AR
	if no_agua:
		acel = ACEL_AGUA
	velocity.x = move_toward(velocity.x, alvo_vel.x, acel * dt)
	velocity.z = move_toward(velocity.z, alvo_vel.z, acel * dt)

	if submerso:
		_mover_agua(dt)
	else:
		velocity.y -= GRAVIDADE * escala_gravidade * dt
		if velocity.y < -TERMINAL:
			velocity.y = -TERMINAL
		# pulo variável: soltar o botão corta a subida
		if velocity.y > 0.0 and not pediu_pular and not _segurando_pulo():
			velocity.y -= 24.0 * dt

	var antes_vel := velocity
	move_and_slide()

	# empurrar corpos rígidos com o próprio corpo (Jolt resolve o resto)
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var rb := col.get_collider() as RigidBody3D
		if rb != null and rb.freeze:
			# só um empurrão de lado solta a pedra (pisar em cima não)
			var n := col.get_normal()
			if absf(n.y) < 0.7 and Vector2(antes_vel.x, antes_vel.z).dot(-Vector2(n.x, n.z)) > 1.0:
				# parada ela fica meio assentada; sobe até o raio antes de soltar
				rb.position.y += maxf(float(rb.get_meta("raio", 0.0)) - float(rb.get_meta("assento", 0.0)), 0.0)
				rb.freeze = false
				rb.reset_physics_interpolation()
		if rb != null and not rb.freeze \
				and absf(antes_vel.y) + Vector2(antes_vel.x, antes_vel.z).length() > 2.0:
			var impulso := -col.get_normal() * 2.2 + Vector3.UP * 0.6
			rb.apply_impulse(impulso * rb.mass * 0.15, col.get_position() - rb.global_position)


func _mover_agua(dt: float) -> void:
	var estado := ""
	if maquina.current != null:
		estado = maquina.current.id
	if estado == "nadar":
		var alvo_y := ctrl_vertical * 2.8 + 0.5   # leve empuxo de flutuação
		velocity.y = move_toward(velocity.y, alvo_y, 9.0 * dt)
	else:
		# dentro d'água sem estado de nado: afunda devagar, com arrasto
		velocity.y = move_toward(velocity.y, -1.4, 3.5 * dt)
	velocity.x = move_toward(velocity.x, alvo_vel.x, ACEL_AGUA * dt)
	velocity.z = move_toward(velocity.z, alvo_vel.z, ACEL_AGUA * dt)
	# arrasto vertical extra
	velocity.y *= 1.0 - 1.2 * dt


func pular() -> void:
	velocity.y = sqrt(2.0 * GRAVIDADE * ALTURA_PULO)


func consumir_pulo() -> void:
	_buffer_pulo = 0.0


func _segurando_pulo() -> bool:
	return _touch_segurando or Input.is_action_pressed("pular")


func pode_sprintar() -> bool:
	return stats.pode_sprintar()


func esta_correndo() -> bool:
	if maquina == null or maquina.current == null:
		return false
	if maquina.current.id != "chao":
		return false
	var sub := maquina.current.sub
	return sub != null and sub.current != null and sub.current.id == "correr"


func estado_atual() -> String:
	if maquina == null or maquina.current == null:
		return ""
	if maquina.current.id == "chao" and maquina.current.sub != null and maquina.current.sub.current != null:
		return maquina.current.sub.current.id
	return maquina.current.id


# ┯─ integração com o mundo ────────────────────────────────────────
func entrar_agua(nivel: float, dentro: bool) -> void:
	no_agua = dentro
	nivel_agua = nivel


func morrer_reset(pos: Vector3) -> void:
	morto = false
	stats.renascer()
	global_position = pos
	velocity = Vector3.ZERO
	reset_physics_interpolation()
	maquina.solicitar("chao", self)


func serializar() -> Dictionary:
	# position == global no jogo (Mundo na origem); evita erro fora da árvore
	var pos := position
	return {
		"x": pos.x, "y": pos.y, "z": pos.z,
		"yaw": _rig.yaw if _rig != null else yaw_inicial,
	}


func restaurar(d: Dictionary) -> void:
	position = Vector3(float(d.get("x", 0.0)), float(d.get("y", 4.0)), float(d.get("z", 0.0)))
	var y := float(d.get("yaw", 0.0))
	if _rig != null:
		_rig.yaw = y
		_rig.rotation.y = y
	else:
		yaw_inicial = y


func _girar_visual(dt: float) -> void:
	var h := Vector2(velocity.x, velocity.z)
	if h.length() > 0.4:
		var alvo := atan2(-velocity.x, -velocity.z)
		_angulo_visual = lerp_angle(_angulo_visual, alvo, ACEL_ROTACAO * dt)
		_visual.rotation.y = _angulo_visual


func _montar_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)

	var mat_corpo := _mat(Tema.PETROLEO, 0.35, 0.85)
	var mat_areia := _mat(Tema.CREME, 0.9, 0.0)
	var mat_latao := _mat(Tema.LATIAO, 0.45, 0.65)

	# corpo = relógio de bolso (disco na vertical, mostrador para frente)
	var disco := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 0.34
	dm.bottom_radius = 0.34
	dm.height = 0.34
	dm.radial_segments = 28
	disco.mesh = dm
	disco.rotation.x = PI / 2.0
	disco.material_override = mat_corpo
	_visual.add_child(disco)

	var mostrador := MeshInstance3D.new()
	var mm := CylinderMesh.new()
	mm.top_radius = 0.27
	mm.bottom_radius = 0.27
	mm.height = 0.03
	mm.radial_segments = 28
	mostrador.mesh = mm
	mostrador.rotation.x = PI / 2.0
	mostrador.position = Vector3(0.0, 0.0, -0.18)
	mostrador.material_override = mat_areia
	_visual.add_child(mostrador)

	# ponteiros (10:10)
	for specs in [[0.16, -0.5, -0.2], [0.11, 1.05, -0.2]]:
		var ponteiro := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.035, specs[0], 0.02)
		ponteiro.mesh = bm
		ponteiro.position = Vector3(0.0, specs[0] * 0.3, -0.2)
		ponteiro.rotation.z = specs[1]
		ponteiro.material_override = mat_latao
		_visual.add_child(ponteiro)

	var botao := MeshInstance3D.new()
	var bm2 := BoxMesh.new()
	bm2.size = Vector3(0.1, 0.08, 0.1)
	botao.mesh = bm2
	botao.position = Vector3(0.0, 0.38, 0.0)
	botao.material_override = mat_latao
	_visual.add_child(botao)


func _mat(cor: Color, brilho: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = cor
	m.roughness = 1.0 - brilho
	m.metallic = metal
	return m
