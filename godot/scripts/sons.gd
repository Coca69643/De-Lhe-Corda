extends Node
## Efeitos sonoros e ambiente — todos sintetizados por nós
## (tools/gen_sons.py, domínio público/CC0). Ver assets/audio/CREDITOS.md.

const PASTA := "res://assets/audio/"
const SFX := [
	"passo_grama", "passo_areia", "passo_rocha", "passo_lama",
	"impacto", "mordida", "sorvo", "pegar", "golpe", "clique", "morte",
]

var _cache: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _idx_pool := 0
var _vento: AudioStreamPlayer = null
var _mar: AudioStreamPlayer = null
var _chuva: AudioStreamPlayer = null
var _chuva_alvo: float = -80.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for nome in SFX:
		_cache[nome] = load(PASTA + nome + ".wav")
	for i in 6:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_pool.append(p)
	_vento = _loop("vento", -22.0)
	_mar = _loop("mar", -16.0)
	_chuva = _loop("chuva", -80.0)


func _loop(nome: String, volume_db: float) -> AudioStreamPlayer:
	var stream: AudioStreamWAV = load(PASTA + nome + ".wav")
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = stream.data.size() / 2
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = volume_db
	p.autoplay = true
	add_child(p)
	return p


func play(nome: String) -> void:
	var stream: AudioStream = _cache.get(nome)
	if stream == null:
		return
	var p := _pool[_idx_pool]
	_idx_pool = (_idx_pool + 1) % _pool.size()
	p.stream = stream
	p.volume_db = 0.0
	p.play()


func passo(superficie: String) -> void:
	play("passo_" + superficie)


func clique() -> void:
	play("clique")


## Ajuste contínuo do ambiente: costa < 0 é mar aberto, costa > 0 é terra.
## Chuva contínua: 0 (seca) … 1 (torrencial) — volume suavizado no process.
func set_chuva(intensidade: float) -> void:
	_chuva_alvo = linear_to_db(clampf(intensidade, 0.0, 1.0) * 0.55)

	if _chuva_alvo < -39.0:
		_chuva_alvo = -80.0


func _process(dt: float) -> void:
	if _chuva == null:
		return
	_chuva.volume_db = move_toward(_chuva.volume_db, _chuva_alvo, dt * 40.0)


func ambiente(costa: float, altura: float) -> void:
	if _vento == null or _mar == null:
		return
	var mar := clampf(1.0 - absf(costa) / 42.0, 0.04, 1.0)
	var vento := clampf(0.30 + altura * 0.045 + (0.25 if costa < 0.0 else 0.0), 0.18, 1.0)
	_mar.volume_db = linear_to_db(mar * 0.85)
	_vento.volume_db = linear_to_db(vento * 0.7)
