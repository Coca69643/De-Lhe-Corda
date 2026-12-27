class_name Gerador
extends RefCounted
## Worldgen v1: uma ilha inteira a partir da seed — praia, mata, rochas e rio.
## Só lê os ruídos depois de criado, então pode ser usado por várias threads.

const RAIO := 220.0          # raio médio da costa
const PASSO := 2.0           # grade do chão (malha e colisão)
const TRECHO := 48.0         # lado de um chunk
const FONTE := 30.0          # o rio nasce a este raio do centro

var seed_v := 0
var _ondula := FastNoiseLite.new()
var _relevo := FastNoiseLite.new()
var _pedra := FastNoiseLite.new()
var _mata := FastNoiseLite.new()
var _detalhe := FastNoiseLite.new()
var _rio_ang := 0.0
var _fase1 := 0.0
var _fase2 := 0.0
var _spawn := Vector3.ZERO


func _init(seed_novo: int = 1) -> void:
	seed_v = seed_novo
	var ruidos: Array = [[_ondula, 0.012], [_relevo, 0.011], [_pedra, 0.021],
			[_mata, 0.017], [_detalhe, 0.09]]
	for i in ruidos.size():
		var n: FastNoiseLite = ruidos[i][0]
		n.seed = seed_novo * 31 + i * 1009
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.fractal_octaves = 3
		n.frequency = ruidos[i][1]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_novo
	_rio_ang = rng.randf() * TAU
	_fase1 = rng.randf() * TAU
	_fase2 = rng.randf() * TAU
	_spawn = _achar_spawn()


# ── rio ───────────────────────────────────────────────────────────
func rio_angulo(r: float) -> float:
	return _rio_ang + 0.35 * sin(r * 0.028 + _fase1) + 0.14 * sin(r * 0.07 + _fase2)


func rio_ponto(r: float) -> Vector2:
	var a := rio_angulo(r)
	return Vector2(cos(a), sin(a)) * r


## Distância (no plano) até o eixo do rio.
func rio_dist(x: float, z: float) -> float:
	var r := sqrt(x * x + z * z)
	if r < FONTE:
		return Vector2(x, z).distance_to(rio_ponto(FONTE))
	return absf(wrapf(atan2(z, x) - rio_angulo(r), -PI, PI)) * r


func rio_largura(r: float) -> float:
	return 3.5 + smoothstep(FONTE, RAIO, r) * 3.0


## Altura do espelho do rio: desce da nascente (4 m) até o mar (0).
func rio_nivel(r: float) -> float:
	return clampf((RAIO - 32.0 - r) * 0.035, 0.0, 4.0)


## Correnteza: no rio, em direção ao mar (mais forte no leito);
## no mar, um empurrão suave para a praia e ao longo da costa.
func corrente(x: float, z: float) -> Vector3:
	var r := sqrt(x * x + z * z)
	var d := rio_dist(x, z)
	var larg := rio_largura(r)
	if d < larg + 0.5 and r >= FONTE - 4.0:
		var a := rio_angulo(r)
		var eixo := Vector2(cos(a), sin(a))
		var centro := clampf(1.0 - pow(d / maxf(larg, 0.1), 2.0), 0.25, 1.0)
		return Vector3(eixo.x, 0.0, eixo.y) * (0.9 * centro)
	var dentro := costa(x, z) > -14.0   # na água do mar
	if not dentro:
		return Vector3.ZERO
	var fluxo := Vector2(cos(_fase1), sin(_fase1)) * 0.22  # empurrão para a praia
	var ao_longo := Vector2(-sin(_fase1), cos(_fase1)) * 0.14
	var v := (fluxo + ao_longo) * 0.5
	return Vector3(v.x, 0.0, v.y)


## Nível da água no ponto: o rio dentro do leito, o mar no resto.
func nivel_agua(x: float, z: float) -> float:
	var r := sqrt(x * x + z * z)
	if rio_dist(x, z) < rio_largura(r) + 0.5:
		return rio_nivel(r)
	return 0.0


func agua_doce(x: float, z: float) -> bool:
	var r := sqrt(x * x + z * z)
	return r < RAIO - 8.0 and rio_dist(x, z) < rio_largura(r) + 1.0


# ── relevo ────────────────────────────────────────────────────────
## Metros terra adentro a partir da linha do mar (negativo = mar).
func costa(x: float, z: float) -> float:
	return RAIO - (sqrt(x * x + z * z) + _ondula.get_noise_2d(x, z) * 24.0)


func rochoso(x: float, z: float) -> float:
	return smoothstep(0.22, 0.5, _pedra.get_noise_2d(x, z))


func altura(x: float, z: float) -> float:
	var s := costa(x, z)
	var h := 0.0
	if s < 0.0:
		h = maxf(s * 0.09, -14.0)
	elif s < 18.0:
		h = s * 0.065                    # praia larga e suave
	else:
		var t := smoothstep(18.0, 85.0, s)
		var morro := 3.0 + 5.0 * (_relevo.get_noise_2d(x, z) * 0.5 + 0.5) \
				+ rochoso(x, z) * 8.0
		h = 1.17 + t * morro
	h += _detalhe.get_noise_2d(x, z) * 0.3 * smoothstep(8.0, 30.0, s)

	var r := sqrt(x * x + z * z)
	var d := rio_dist(x, z)
	var larg := rio_largura(r)
	if d < larg + 14.0 and s > -6.0:
		var nivel := rio_nivel(r)
		var leito := 0.0
		if d < larg:
			var q := d / larg
			leito = nivel + 0.45 - 1.7 * (1.0 - q * q)
		else:
			leito = lerpf(nivel + 0.45, h, smoothstep(larg, larg + 14.0, d))
		h = lerpf(h, leito, smoothstep(-6.0, 8.0, s))
	return h


## Altura da superfície desenhada (mesma triangulação da malha e da colisão).
func altura_malha(x: float, z: float) -> float:
	var x0 := floorf(x / PASSO) * PASSO
	var z0 := floorf(z / PASSO) * PASSO
	var fx := (x - x0) / PASSO
	var fz := (z - z0) / PASSO
	var h00 := altura(x0, z0)
	var h11 := altura(x0 + PASSO, z0 + PASSO)
	if fx >= fz:
		var h10 := altura(x0 + PASSO, z0)
		return h00 + (h10 - h00) * fx + (h11 - h10) * fz
	var h01 := altura(x0, z0 + PASSO)
	return h00 + (h11 - h01) * fx + (h01 - h00) * fz


func declive(x: float, z: float) -> float:
	var dx := altura(x + 1.0, z) - altura(x - 1.0, z)
	var dz := altura(x, z + 1.0) - altura(x, z - 1.0)
	return Vector2(dx, dz).length() * 0.5


## Pesos do chão: (areia, grama, rocha, lama); o que sobra é folhagem de mata.
func pesos(x: float, z: float, h: float, inclin: float) -> Color:
	var areia := 1.0 - smoothstep(1.1, 2.1, h)
	var rocha := maxf(smoothstep(0.42, 0.75, inclin), rochoso(x, z) * 0.7)
	var grama := smoothstep(0.05, -0.3, _mata.get_noise_2d(x, z))
	var r := sqrt(x * x + z * z)
	var lama := 0.0
	if costa(x, z) > 14.0:
		lama = 1.0 - smoothstep(rio_largura(r), rio_largura(r) + 2.5, rio_dist(x, z))
	areia *= 1.0 - lama
	rocha *= (1.0 - lama) * (1.0 - areia * 0.8)
	grama *= (1.0 - areia) * (1.0 - rocha) * (1.0 - lama)
	return Color(areia, grama, rocha, lama)


func tem_mata(x: float, z: float) -> bool:
	if costa(x, z) < 27.0 or _mata.get_noise_2d(x, z) < -0.12:
		return false
	var r := sqrt(x * x + z * z)
	return rio_dist(x, z) > rio_largura(r) + 3.0 and altura(x, z) > 1.6


# ── pontos de interesse ───────────────────────────────────────────
func spawn() -> Vector3:
	return _spawn


## Primeiro ponto de areia firme caminhando do mar para dentro.
func _achar_spawn() -> Vector3:
	for volta in 24:
		var a := _rio_ang + PI * 0.65 + volta * 0.26
		var dir := Vector2(cos(a), sin(a))
		var r := RAIO + 40.0
		while r > RAIO - 60.0:
			var p := dir * r
			var h := altura_malha(p.x, p.y)
			if h >= 0.75:
				if declive(p.x, p.y) < 0.2 and not agua_doce(p.x, p.y):
					return Vector3(p.x, h + 0.7, p.y)
				break
			r -= 1.0
	push_error("seed %d sem praia para nascer" % seed_v)
	return Vector3(0.0, altura_malha(0.0, 0.0) + 0.7, 0.0)


## Um lugar fechado de mata, o mais perto possível do lado do spawn.
func ponto_mata() -> Vector2:
	var base := atan2(_spawn.z, _spawn.x)
	for r: float in [120.0, 100.0, 140.0, 80.0, 160.0, 60.0]:
		for i in 32:
			var a: float = base + (i + 1) / 2 * 0.2 * (1 if i % 2 == 0 else -1)
			var p := Vector2(cos(a), sin(a)) * r
			var ok := declive(p.x, p.y) < 0.35
			for k in 8:
				var q := p + Vector2.from_angle(k * TAU / 8.0) * 9.0
				ok = ok and tem_mata(q.x, q.y)
			if ok:
				return p
	return Vector2(_spawn.x, _spawn.z) * 0.6


## Resumo do mapa: igual para a mesma seed, diferente para outra.
func assinatura() -> int:
	var v := PackedFloat32Array()
	for iz in range(-12, 13):
		for ix in range(-12, 13):
			var x := ix * 19.0
			var z := iz * 19.0
			var h := altura(x, z)
			var p := pesos(x, z, h, 0.0)
			v.append_array([h, p.r, p.g, p.b, p.a, 1.0 if tem_mata(x, z) else 0.0])
	v.append_array([_spawn.x, _spawn.y, _spawn.z])
	return hash(v.to_byte_array())
