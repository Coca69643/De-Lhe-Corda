class_name Gerador
## Ilha procedural determinística: relevo + detalhe + queda radial até o mar.
## Mesmo seed → mesma ilha (teste de determinismo em tests/run_tests.gd).

const RAIO := 256.0      # raio da ilha em metros
const LADO := 512.0      # lado da malha (centro no origem)
const GRADE := 160       # células por eixo (~3,2 m por célula)

# chão aplainado sob a praça: meia-largura plana (praça 30x24 + uma célula) e rampa
const PLANO_X := 19.0
const PLANO_Z := 16.0
const RAMPA := 16.0

static var _ruidos: Dictionary = {}
static var _vilas: Dictionary = {}


static func _ruido(seed_v: int) -> FastNoiseLite:
	if _ruidos.has(seed_v):
		return _ruidos[seed_v]
	var n := FastNoiseLite.new()
	n.seed = seed_v
	n.frequency = 0.0042
	n.fractal_octaves = 5
	_ruidos[seed_v] = n
	return n


static func _detalhe(seed_v: int) -> FastNoiseLite:
	var chave := seed_v + 7919
	if _ruidos.has(chave):
		return _ruidos[chave]
	var n := FastNoiseLite.new()
	n.seed = seed_v + 7919
	n.frequency = 0.02
	n.fractal_octaves = 3
	_ruidos[chave] = n
	return n


## Altura do terreno em metros (negativo = fundo do mar), já com a vila plana.
static func altura(seed_v: int, x: float, z: float) -> float:
	var v := vila(seed_v)
	var fora := Vector2(
		maxf(absf(x - v.x) - PLANO_X, 0.0),
		maxf(absf(z - v.z) - PLANO_Z, 0.0)).length()
	if fora >= RAMPA:
		return _altura_bruta(seed_v, x, z)
	return lerpf(v.y, _altura_bruta(seed_v, x, z), smoothstep(0.0, RAMPA, fora))


## Altura da superfície desenhada/colidida: interpola os triângulos da malha
## (mesma diagonal de terrain.gd).
static func altura_malha(seed_v: int, x: float, z: float) -> float:
	var passo := LADO / float(GRADE)
	var meia := LADO / 2.0
	var gx := clampf((x + meia) / passo, 0.0, float(GRADE))
	var gz := clampf((z + meia) / passo, 0.0, float(GRADE))
	var ix := mini(int(gx), GRADE - 1)
	var iz := mini(int(gz), GRADE - 1)
	var u := gx - ix
	var w := gz - iz
	var x0 := -meia + ix * passo
	var z0 := -meia + iz * passo
	var h00 := altura(seed_v, x0, z0)
	var h11 := altura(seed_v, x0 + passo, z0 + passo)
	if w >= u:
		var h01 := altura(seed_v, x0, z0 + passo)
		return h00 + (h11 - h01) * u + (h01 - h00) * w
	var h10 := altura(seed_v, x0 + passo, z0)
	return h00 + (h10 - h00) * u + (h11 - h10) * w


static func _altura_bruta(seed_v: int, x: float, z: float) -> float:
	var d := Vector2(x, z).length() / RAIO
	if d > 1.35:
		return -22.0
	var continente := _ruido(seed_v).get_noise_2d(x, z)      # [-1,1]
	var relevo := continente * 0.5 + 0.5                     # [0,1]
	var encosta := 1.0 - smoothstep(0.48, 0.98, d)           # 1 centro → 0 borda
	var micro := _detalhe(seed_v).get_noise_2d(x, z) * 2.6
	var h := relevo * 30.0 * encosta + micro * encosta - (1.0 - encosta) * 20.0 - 1.5
	return h


## Declive aproximado (0 = plano, 1 =45°).
static func declive(seed_v: int, x: float, z: float) -> float:
	var passo := 1.5
	var dx := altura(seed_v, x + passo, z) - altura(seed_v, x - passo, z)
	var dz := altura(seed_v, x, z + passo) - altura(seed_v, x, z - passo)
	var v := Vector2(dx, dz).length() / (2.0 * passo)
	return clampf(v / 2.0, 0.0, 1.0)


# declive do relevo antes de aplainar (vila() não pode depender de si mesma)
static func _declive_bruto(seed_v: int, x: float, z: float) -> float:
	var passo := 1.5
	var dx := _altura_bruta(seed_v, x + passo, z) - _altura_bruta(seed_v, x - passo, z)
	var dz := _altura_bruta(seed_v, x, z + passo) - _altura_bruta(seed_v, x, z - passo)
	var v := Vector2(dx, dz).length() / (2.0 * passo)
	return clampf(v / 2.0, 0.0, 1.0)


## Ponto de spawn seguro (terra firme perto do centro) — determinístico.
static func spawn(seed_v: int) -> Vector3:
	var melhor := Vector3(0.0, 6.0, 0.0)
	var melhor_d := INF
	for anel in range(0, 26):
		var raio := anel * 6.0
		var passos := maxi(1, anel * 6)
		for i in passos:
			var a := TAU * float(i) / float(passos)
			var x := cos(a) * raio
			var z := sin(a) * raio
			var h := altura_malha(seed_v, x, z)
			if h >= 2.5 and h <= 12.0:
				var d := absf(h - 5.0) + raio * 0.05
				if d < melhor_d:
					melhor_d = d
					melhor = Vector3(x, h + 0.7, z)
	if melhor_d < INF:
		return melhor
	# fallback: centro da ilha
	return Vector3(0.0, altura_malha(seed_v, 0.0, 0.0) + 0.7, 0.0)


## Ponto de vila: plano firme a ~90 m do centro (o grande relógio mora aqui).
static func vila(seed_v: int) -> Vector3:
	if not _vilas.has(seed_v):
		_vilas[seed_v] = _achar_vila(seed_v)
	return _vilas[seed_v]


static func _achar_vila(seed_v: int) -> Vector3:
	var alvo := Vector2(84.0, 28.0)
	for anel in range(0, 30):
		for i in maxi(1, anel * 5):
			var a := TAU * float(i) / float(maxi(1, anel * 5))
			var off := Vector2(cos(a), sin(a)) * float(anel) * 4.0
			var p := alvo + off
			var h := _altura_bruta(seed_v, p.x, p.y)
			if h >= 2.0 and h <= 14.0 and _declive_bruto(seed_v, p.x, p.y) < 0.35:
				return Vector3(p.x, h, p.y)
	return Vector3(alvo.x, _altura_bruta(seed_v, alvo.x, alvo.y), alvo.y)
