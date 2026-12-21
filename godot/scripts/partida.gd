class_name Partida
## Save versionado em user:// com migração automática (campos faltantes → padrão).
## v2 = era Godot (v1 = saves do build web, formato diferente — fora do escopo aqui).

const CAMINHO := "user://partida.json"
const VERSAO_SAVE := 2


static func _padrao() -> Dictionary:
	return {
		"v": VERSAO_SAVE,
		"seed": 12345,
		"hora": 0.30,
		"relogio_correndo": false,
		"player": {"x": 0.0, "y": 4.0, "z": 0.0, "yaw": 0.0},
		"stats": {"vida": 100.0, "fome": 100.0, "sede": 100.0, "energia": 100.0},
		"inv": {"frutas": 0},
	}


static func salvar(dados: Dictionary) -> bool:
	var f := FileAccess.open(CAMINHO, FileAccess.WRITE)
	if f == null:
		return false
	var completos := _completar(dados)
	completos["v"] = VERSAO_SAVE
	f.store_string(JSON.stringify(completos, "\t"))
	return true


static func carregar() -> Dictionary:
	if not FileAccess.file_exists(CAMINHO):
		return {}
	var f := FileAccess.open(CAMINHO, FileAccess.READ)
	if f == null:
		return {}
	var texto := f.get_as_text()
	var parsed = JSON.parse_string(texto)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return _migrar(parsed)


static func apagar() -> void:
	if FileAccess.file_exists(CAMINHO):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CAMINHO))


static func existe() -> bool:
	return FileAccess.file_exists(CAMINHO)


## Migração: qualquer campo ausente ganha o padrão (v1 → v2, v2 → v2).
static func _migrar(dados: Dictionary) -> Dictionary:
	var padrao := _padrao()
	var saida := padrao.duplicate(true)
	for chave in padrao.keys():
		if not dados.has(chave):
			continue
		if typeof(padrao[chave]) == TYPE_DICTIONARY and typeof(dados[chave]) == TYPE_DICTIONARY:
			var sub: Dictionary = padrao[chave].duplicate(true)
			for k2 in dados[chave].keys():
				sub[k2] = dados[chave][k2]
			saida[chave] = sub
		else:
			saida[chave] = dados[chave]
	saida["v"] = VERSAO_SAVE
	return saida


static func _completar(dados: Dictionary) -> Dictionary:
	return _migrar(dados)
