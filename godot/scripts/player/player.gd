class_name Player
extends CharacterBody3D
## Jogador: CharacterBody3D sobre Jolt + HFSM em camadas (ver player_states.gd).
## Gravidade avançada: escala por entidade, corte de pulo variável, terminal
## velocity, arrasto de água e empuxo (nado) — realismo sem perder resposta.

signal morreu
signal interagir_tocado
signal pausar_tocado
signal impactou(qtd: float)

const GRAVIDADE := 9.8
const GRAV_QUEDA := 12.8        # caindo pesa ~30% mais do que subindo
const TERMINAL := 38.0          # velocidade terminal (m/s)
const ALTURA_PULO := 1.45
const CORTE_PULO := 46.0        # soltar o pulo corta a subida na hora
const DANO_IMPACTO_LIMIAR := 12.0   # m/s: abaixo disso, aterrissar não fere
const DANO_IMPACTO_FATOR := 4.0
const SLIDE_ANGULO := 0.6458    # ~37°: a partir daí o corpo escorrega
const SLIDE_ACEL := 7.0
const ACEL_CHAO := 30.0
const ACEL_AR := 16.0
const ACEL_AGUA := 10.0
const EMPUXO := 0.55          # quanta gravidade a água anula ao submergir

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
var fator_peso := 1.0         # velocidade da mochila (1 leve … 0,68 exausto)
var quilos := 0.0             # peso atual (HUD)
var yaw_inicial := 0.0        # aplicado no _ready (câmera nasce olhando certo)
var ctrl_vertical := 0.0
var nivel_agua := 0.0
var inv: Dictionary = Compendio.inv_vazio()
var gerador: Gerador = null     # ligado pelo Mundo (peso/atrito/corrente/passos)
var superficie := "grama"      # dominante sob os pés (passos, atrito)
var segurado := "fruta"        # item da mão na hotbar

var _tracao := 1.0              # atrito do chão (1 = grama seca)
var _impacto := 0.0             # impacto da aterrissagem (câmera)
var _piso_antes := false
var _vy_impacto := 0.0
var _passo_acum := 0.0

var _buffer_pulo := 0.0
var _coyote := 0.0
var _rig: CameraRig = null
var _touch: TouchControls = null
var _lia: Node3D = null          # corpo da Lia em primeira pessoa
var _anim: AnimationPlayer = null
var _anim_atual := ""
var _one_shot := ""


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

	_rig = CameraRig.new()
	# primeira pessoa: os olhos ficam ~1,5 m acima dos pés
	_rig.position = Vector3(0.0, 0.95, 0.0)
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

	_montar_lia()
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

	# passos por tipo de chão (sem som dentro d'água)
	if piso_real and not no_agua:
		var plano := Vector2(velocity.x, velocity.z).length()
		if plano > 1.2:
			_passo_acum += plano * dt
			if _passo_acum >= clampf(plano * 0.42, 1.3, 3.1):
				_passo_acum = 0.0
				Sfx.passo(superficie)

	# impacto da aterrissagem: câmera, dano e alerta
	if piso_real and not _piso_antes:
		_aterrissar(-_vy_impacto)
	_piso_antes = piso_real

	if not morto and stats.morto:
		morto = true
		maquina.solicitar("morto", self)
		morreu.emit()

	_atualizar_lia(dt)


func _mover(dt: float) -> void:
	_atualizar_peso_e_atrito()
	# aceleração horizontal rumo ao alvo dos estados (com o peso da mochila)
	var acel := ACEL_CHAO if no_chao else ACEL_AR
	if no_agua:
		acel = ACEL_AGUA
	var fator := _massa() * _tracao
	velocity.x = move_toward(velocity.x, alvo_vel.x * fator, acel * dt)
	velocity.z = move_toward(velocity.z, alvo_vel.z * fator, acel * dt)

	if submerso:
		_mover_agua(dt)
	else:
		# queda mais pesada que a subida; terminal 38 m/s
		var g := GRAVIDADE if velocity.y > 0.0 else GRAV_QUEDA
		velocity.y -= g * escala_gravidade * dt
		if velocity.y < -TERMINAL:
			velocity.y = -TERMINAL
		# pulo variável: soltar o botão corta a subida na hora (toque curto = pulo baixo)
		if velocity.y > 0.0 and not pediu_pular and not _segurando_pulo():
			velocity.y -= CORTE_PULO * dt

	# correnteza empurra quem está na água (rio para o mar; mar ao fundo)
	if no_agua and gerador != null:
		var corr: Vector3 = gerador.corrente(global_position.x, global_position.z)
		velocity.x += corr.x * dt * 1.6
		velocity.z += corr.z * dt * 1.6

	# encosta íngreme: o corpo escorrega mesmo segurando o analógico
	if piso_real and not submerso:
		var n := get_floor_normal()
		var descida := Vector3(n.x, 0.0, n.z)
		if n.angle_to(Vector3.UP) > SLIDE_ANGULO and descida.length() > 0.05:
			velocity += descida.normalized() * SLIDE_ACEL * dt

	var antes_vel := velocity
	_vy_impacto = velocity.y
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


## Peso da mochila e atrito do chão — recalculados a cada quadro.
func _atualizar_peso_e_atrito() -> void:
	if gerador == null:
		_tracao = 1.0
		superficie = "grama"
		return
	var x := global_position.x
	var z := global_position.z
	var h := gerador.altura_malha(x, z)
	var p: Color = gerador.pesos(x, z, h, gerador.declive(x, z))
	superficie = "grama"
	var maior := p.g
	if p.r >= maior:
		maior = p.r
		superficie = "areia"
	if p.b > maior:
		maior = p.b
		superficie = "rocha"
	if p.a > maior:
		maior = p.a
		superficie = "lama"
	_tracao = clampf((1.0 - 0.55 * p.a) * (1.0 - 0.30 * p.r), 0.42, 1.0)

## Cada item da mochila deixa o corpo mais lento.
func _massa() -> float:
	var total := int(inv.get("fruta", 0)) + int(inv.get("pedra", 0)) + int(inv.get("galho", 0))
	return 1.0 / (1.0 + 0.045 * float(total))

## Aterrissagem: dano acima de DANO_IMPACTO_LIMIAR (metade na água).
func _aterrissar(queda: float) -> void:
	var f := queda - DANO_IMPACTO_LIMIAR
	if f <= 0.0:
		return
	var qtd := f * DANO_IMPACTO_FATOR
	if no_agua:
		qtd *= 0.35
	if qtd >= 1.0:
		stats.dano(qtd)
	_impacto = clampf(f / 22.0 + 0.3, 0.3, 1.0)
	_rig.receber_impacto(_impacto)
	if qtd >= 1.0:
		impactou.emit(qtd)

func pular() -> void:
	velocity.y = sqrt(2.0 * GRAVIDADE * ALTURA_PULO)


func consumir_pulo() -> void:
	_buffer_pulo = 0.0


func _segurando_pulo() -> bool:
	return _touch_segurando or Input.is_action_pressed("pular")


func pode_sprintar() -> bool:
	# mochila muito pesada tira o fôlego do bote (mas não come energia sozinha)
	if quilos >= Compendio.LIMITE_EXAUSTO:
		return false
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


# ── Lia em primeira pessoa ───────────────────────────────────────
const LIA_1P := "res://assets/lia/lia_1p.glb"
const CLIPES_LOOP := ["idle", "walk", "run", "swim", "swim_idle", "fall", "jump"]

func _montar_lia() -> void:
	if not ResourceLoader.exists(LIA_1P):
		push_warning("lia_1p.glb ausente — primeira pessoa sem corpo")
		return
	var cena := load(LIA_1P) as PackedScene
	if cena == null:
		return
	_lia = cena.instantiate() as Node3D
	_lia.name = "Lia1P"
	# o modelo tem os pés na origem; o jogador (cápsula) tem o centro a
	# 0,55 m do chão — sem isto o corpo fica suspenso na altura da cintura
	_lia.position = Vector3(0.0, -0.55, 0.0)
	add_child(_lia)
	for mi in _lia.find_children("*", "MeshInstance3D", true, false):
		var mesh_inst := mi as MeshInstance3D
		if mesh_inst != null:
			mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var players := _lia.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return
	_anim = players[0] as AnimationPlayer
	for nome in CLIPES_LOOP:
		var a := _anim.get_animation(nome)
		if a != null:
			a.loop_mode = Animation.LOOP_LINEAR


func _atualizar_lia(_dt: float) -> void:
	if _lia == null:
		return
	# o modelo olha para -X por construção; alinha com a frente da câmera
	_lia.rotation.y = _rig.yaw - PI / 2.0
	if _anim == null:
		return
	if _one_shot != "":
		if not _anim.is_playing():
			_one_shot = ""
			_anim_atual = ""
		else:
			return
	var clip := "idle"
	if submerso:
		clip = "swim" if intent.length() > 0.2 else "swim_idle"
	elif not piso_real:
		clip = "fall" if velocity.y < -1.0 else "jump"
	else:
		var plano := Vector2(velocity.x, velocity.z).length()
		if plano > 5.0:
			clip = "run"
		elif plano > 0.5:
			clip = "walk"
	if clip != _anim_atual:
		_anim_atual = clip
		_anim.play(clip)
	if clip == "walk" or clip == "run":
		var plano := Vector2(velocity.x, velocity.z).length()
		var base := 4.2 if clip == "walk" else 7.2
		_anim.speed_scale = clampf(plano / base, 0.6, 1.6)
	else:
		_anim.speed_scale = 1.0


## Um clipe de uma vez (pegar/golpear) por cima da locomoção.
func usar_maos(anim: String) -> void:
	if _anim == null:
		return
	var a := _anim.get_animation(anim)
	if a == null:
		return
	a.loop_mode = Animation.LOOP_NONE
	_one_shot = anim
	_anim_atual = anim
	_anim.play(anim)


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
