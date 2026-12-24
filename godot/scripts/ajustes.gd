class_name Ajustes
## Preferências do aparelho (fora do save): qualidade gráfica e mostrar FPS.

const CAMINHO := "user://ajustes.cfg"
const NOMES: Array[String] = ["BAIXA", "MÉDIA", "ALTA"]
const PRESETS: Array[Dictionary] = [
	{"escala": 0.6, "sombras": false, "sombra_dist": 0.0, "sombra_mapa": 1024,
		"distancia": 400.0, "neblina": 0.0105, "vista": 100.0,
		"lod0": 10.0, "lod1": 40.0, "capim": 18.0},
	{"escala": 0.8, "sombras": true, "sombra_dist": 28.0, "sombra_mapa": 1024,
		"distancia": 500.0, "neblina": 0.008, "vista": 125.0,
		"lod0": 14.0, "lod1": 48.0, "capim": 24.0},
	{"escala": 1.0, "sombras": true, "sombra_dist": 36.0, "sombra_mapa": 2048,
		"distancia": 700.0, "neblina": 0.0065, "vista": 145.0,
		"lod0": 17.0, "lod1": 55.0, "capim": 28.0},
]


## Escolha da primeira vez, pelo aparelho. ram ≤ 0 = desconhecida.
static func escolher(ram: int, nucleos: int, arquitetura: String) -> int:
	var gib := ram / 1073741824.0
	if arquitetura == "arm32" or nucleos <= 4 or (ram > 0 and gib < 3.5):
		return 0
	if ram <= 0 or gib < 6.5:
		return 1
	return 2


static func _ler() -> ConfigFile:
	var c := ConfigFile.new()
	c.load(CAMINHO)
	return c


static func _gravar(chave: String, valor: Variant) -> void:
	var c := _ler()
	c.set_value("video", chave, valor)
	c.save(CAMINHO)


static func qualidade() -> int:
	var c := _ler()
	if c.has_section_key("video", "qualidade"):
		return clampi(int(c.get_value("video", "qualidade")), 0, PRESETS.size() - 1)
	var q := escolher(int(OS.get_memory_info().get("physical", -1)),
			OS.get_processor_count(), Engine.get_architecture_name())
	definir_qualidade(q)
	return q


static func definir_qualidade(q: int) -> void:
	_gravar("qualidade", clampi(q, 0, PRESETS.size() - 1))


static func mostrar_fps() -> bool:
	return bool(_ler().get_value("video", "mostrar_fps", false))


static func definir_mostrar_fps(v: bool) -> void:
	_gravar("mostrar_fps", v)


static func oclusao() -> bool:
	return bool(_ler().get_value("video", "oclusao", true))


static func definir_oclusao(v: bool) -> void:
	_gravar("oclusao", v)
