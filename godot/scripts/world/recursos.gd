class_name Recursos
## Malhas e materiais PBR do mundo (assets CC0 em res://assets/mundo).
## Só usar na thread principal.

const PASTA := "res://assets/mundo/"
const CAMADA_MUNDO := 1

static var _malhas: Dictionary = {}
static var _materiais: Dictionary = {}


static func _tex(nome: String) -> Texture2D:
	return load(PASTA + nome) as Texture2D


static func malha(nome: String) -> Mesh:
	if _malhas.has(nome):
		return _malhas[nome]
	var cena: Node = (load(PASTA + nome + ".glb") as PackedScene).instantiate()
	var achados := cena.find_children("*", "MeshInstance3D", true, false)
	var m: Mesh = (achados[0] as MeshInstance3D).mesh
	cena.free()
	m.surface_set_material(0, material_de(nome))
	_malhas[nome] = m
	return m


static func material_de(nome: String) -> Material:
	var chave := nome.get_slice("_lod", 0)
	if _materiais.has(chave):
		return _materiais[chave]
	var m: Material = null
	match chave:
		"arvore_a", "arvore_b":
			m = _planta(chave + "_folhas.png", chave, 0.05)
		"moita":
			m = _planta("arvore_b_folhas.png", "", 0.03)
		"moita_frutos":
			m = _planta("arbusto_frutos.png", "", 0.03)
		"capim":
			m = _planta("capim.png", "", 0.07)
		_:
			var s := StandardMaterial3D.new()
			s.albedo_texture = _tex(chave + "_d.jpg")
			s.normal_enabled = true
			s.normal_texture = _tex(chave + "_n.jpg")
			s.roughness = 0.9
			s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			m = s
	_materiais[chave] = m
	return m


static func _planta(folhas: String, casca: String, vento: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/planta.gdshader")
	m.set_shader_parameter("folhas", _tex(folhas))
	if casca != "":
		m.set_shader_parameter("casca_d", _tex(casca + "_casca_d.jpg"))
		m.set_shader_parameter("casca_n", _tex(casca + "_casca_n.jpg"))
	m.set_shader_parameter("vento", vento)
	return m


static func material_chao() -> ShaderMaterial:
	if _materiais.has("chao"):
		return _materiais["chao"]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/terreno.gdshader")
	for n in ["sand", "grass", "forest", "mud", "rock"]:
		m.set_shader_parameter(n + "_d", _tex("chao_%s_d.jpg" % n))
		m.set_shader_parameter(n + "_n", _tex("chao_%s_n.jpg" % n))
	_materiais["chao"] = m
	return m
