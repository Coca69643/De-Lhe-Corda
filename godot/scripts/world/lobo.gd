class_name Lobo
extends CharacterBody3D
## Lobo (Kenney, CC0): ronda, fareja, caça e golpeia. Apanha vira
## agressivo; aos 30% de vida recua. Serve de caça (carne) e de perigo.
## Movimento por código — o modelo é estático (Kenney), a animação vem
## do balanço do corpo no eixo.

signal morreu(pos: Vector3)
signal golpeou(dano: float, origem: Vector3)

const VIDA_MAX := 46.0
const VEL_RONDA := 1.5
const VEL_CACA := 4.6
const VEL_FUGA := 5.4
const AGGRO := 6.5             # metros: cheirou o jogador
const ALCANCE_GOLPE := 1.7     # metros: mordida
const DANO_GOLPE := 9.0
const CD_GOLPE := 1.35         # segundos entre mordidas
const FUGA_LIMIAR := 14.0      # 30% da vida: recua
const FUGA_DIST := 24.0        # longe o bastante para voltar a rondar

var vida := VIDA_MAX
var estado := "ronda"          # ronda · caca · golpe · fuga · morto
var provocado := false          # apanhou: aggro não desliga
var _alvo := Vector3.ZERO      # destino na ronda
var _muda_em := 0.0            # quando troca o alvo da ronda
var _cd_golpe := 0.0
var _tempo := 0.0
var _empurrao := 0.0            # segundos restantes de recuo por dano/mordida
var _recuo := Vector3.ZERO      # direção do recuo (normalizado)
var jogador: Player = null
var _corpo: Node3D = null
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	name = "Lobo"
	collision_layer = 8
	collision_mask = 1 | 2
	floor_stop_on_slope = true
	_rng.randomize()
	var caps := CapsuleShape3D.new()
	caps.radius = 0.34
	caps.height = 0.75
	var col := CollisionShape3D.new()
	col.shape = caps
	col.position = Vector3(0.0, 0.38, 0.0)
	add_child(col)
	var cena := load("res://assets/mundo/lobo.glb") as PackedScene
	if cena != null:
		_corpo = cena.instantiate() as Node3D
		_corpo.name = "Corpo"
		_corpo.scale = Vector3.ONE * 1.15
		# metallic→0 para o lobo ler como animal, não como cromado
		for mi in _corpo.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var oficial := StandardMaterial3D.new()
			oficial.albedo_color = Color(0.32, 0.31, 0.28)
			oficial.roughness = 0.95
			oficial.metallic = 0.0
			m.material_override = oficial
		add_child(_corpo)
	add_to_group("lobo")
	_sortear_alvo()


func _sortear_alvo() -> void:
	var ang := _rng.randf() * TAU
	var dist := _rng.randf_range(5.0, 11.0)
	_alvo = global_position + Vector3(cos(ang), 0.0, sin(ang)) * dist
	_muda_em = _tempo + _rng.randf_range(3.0, 6.0)


func sofrer_dano(qtd: float, de: Vector3) -> void:
	if estado == "morto":
		return
	vida = maxf(vida - qtd, 0.0)
	provocado = true
	# empurrão para trás + som de golpe
	_recuo = (global_position - de)
	_recuo.y = 0.0
	_recuo = _recuo.normalized() if _recuo.length_squared() > 0.001 else Vector3.BACK
	_empurrao = 0.38
	velocity.y = 2.5
	Sfx.play("impacto")
	if vida <= 0.0:
		_morrer()
	elif vida <= FUGA_LIMIAR and estado != "fuga":
		estado = "fuga"


func _morrer() -> void:
	estado = "morto"
	collision_layer = 0
	collision_mask = 0
	morreu.emit(global_position)
	# tomba para o lado e afunda o corpo alguns cm — leitura de “abatido”
	if _corpo != null:
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(_corpo, "rotation:z", PI / 2.0 * 0.9, 0.6) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(_corpo, "position:y", -0.18, 0.7)
	# some sozinho depois de um tempo
	get_tree().create_timer(25.0).timeout.connect(func() -> void:
		if is_inside_tree():
			queue_free())


func _physics_process(dt: float) -> void:
	_tempo += dt
	_cd_golpe = maxf(_cd_golpe - dt, 0.0)
	if not is_on_floor():
		velocity.y -= 12.5 * dt
	var dist_jogador := INF
	if jogador != null:
		dist_jogador = global_position.distance_to(jogador.global_position)

	var plano := Vector3.ZERO
	match estado:
		"ronda":
			if provocado or dist_jogador < AGGRO:
				estado = "caca"
			else:
				if _tempo >= _muda_em or global_position.distance_to(_alvo) < 1.5:
					_sortear_alvo()
				plano = (_alvo - global_position)
				plano.y = 0.0
				if plano.length() > 0.5:
					plano = plano.normalized() * VEL_RONDA
				else:
					plano = Vector3.ZERO
		"caca":
			if jogador == null:
				estado = "ronda"
			elif not provocado and dist_jogador > AGGRO * 1.6:
				estado = "ronda"   # perdeu o faro
			elif dist_jogador <= ALCANCE_GOLPE:
				estado = "golpe"
			else:
				var dir := jogador.global_position - global_position
				dir.y = 0.0
				plano = dir.normalized() * VEL_CACA
		"golpe":
			if jogador == null:
				estado = "ronda"
			elif dist_jogador > ALCANCE_GOLPE * 1.35:
				estado = "caca"
			elif _cd_golpe <= 0.0:
				_cd_golpe = CD_GOLPE
				golpeou.emit(DANO_GOLPE, global_position)
				Sfx.play("mordida")
				# bote para a frente no bote da mordida
				var dir := jogador.global_position - global_position
				dir.y = 0.0
				_recuo = dir.normalized() if dir.length_squared() > 0.001 else Vector3.BACK
				_empurrao = 0.3
				velocity.y = 1.2
		"fuga":
			if jogador != null:
				var dir := global_position - jogador.global_position
				dir.y = 0.0
				if dir.length() > FUGA_DIST:
					estado = "ronda"
				else:
					plano = dir.normalized() * VEL_FUGA
			else:
				estado = "ronda"
		"morto":
			plano = Vector3.ZERO

	if _empurrao > 0.0:
		_empurrao -= dt
		var forca := 6.0 * (_empurrao / 0.38)
		plano += _recuo * forca
	velocity.x = plano.x
	velocity.z = plano.z
	move_and_slide()

	# chassi olhando para onde anda; balanço para não parecer deslizando
	if plano.length_squared() > 0.2:
		var alvo_yaw := atan2(plano.x, plano.z)
		rotation.y = lerp_angle(rotation.y, alvo_yaw, clampf(dt * 6.0, 0.0, 1.0))
		if _corpo != null:
			var t := _tempo * (9.0 if estado != "ronda" else 6.0)
			_corpo.position.y = absf(sin(t)) * 0.09
			_corpo.rotation.x = sin(t) * 0.06
	elif _corpo != null:
		_corpo.position.y = lerp(_corpo.position.y, 0.0, clampf(dt * 8.0, 0.0, 1.0))
		_corpo.rotation.x = lerp(_corpo.rotation.x, 0.0, clampf(dt * 8.0, 0.0, 1.0))
