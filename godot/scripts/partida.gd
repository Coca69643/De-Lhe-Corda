class_name Partida
## Save versionado em user:// com migração automática (campos faltantes → padrão).
## v4 = itens/mato da v2.3.0: madeira, carnes, peixes, ferramentas, árvores
## derrubadas e o medidor de calor (chuva/frio).

const CAMINHO := "user://partida.json"
const VERSAO_SAVE := 4


static func _padrao() -> Dictionary:
	return {
		"v": VERSAO_SAVE,
		"seed": 12345,
		"hora": 0.30,
		"player": {},
		"stats": {"vida": 100.0, "fome": 100.0, "sede": 100.0, "energia": 100.0, "calor": 100.0},
		"inv": _inv_padrao(),
		"arvores_caidas": [],
	}


static func _inv_padrao() -> Dictionary:
	return Compendio.inv_vazio()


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
	var mundo_antigo := int(dados.get("v", VERSAO_SAVE)) < 3
	# v2.1 → v2.2: a pilha "frutas" virou "fruta"
	# v2.2 → v2.3: madeira, carnes, peixes e ferramentas entram zerados
	var inv: Variant = dados.get("inv", {})
	if inv is Dictionary:
		var sub_inv: Dictionary = (inv as Dictionary).duplicate(true)
		if sub_inv.has("frutas") and not sub_inv.has("fruta"):
			sub_inv["fruta"] = sub_inv["frutas"]
		sub_inv.erase("frutas")
		for k in Compendio.TIPOS:
			if not sub_inv.has(k):
				sub_inv[k] = 0
		sub_inv.erase("frutas")
		dados["inv"] = sub_inv
	else:
		dados["inv"] = _inv_padrao()
	for chave in padrao.keys():
		if not dados.has(chave):
			continue
		if mundo_antigo and chave == "player":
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
