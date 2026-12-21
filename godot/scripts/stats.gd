class_name Stats
extends RefCounted
## Sobrevivência: vida/fome/sede/energia com vazão contínua, penalidades e recuperação.
## Física do “corpo”: sem fome/sede o dano é contínuo; sprint consome energia.

const MAX := 100.0
const VAZAO_FOME := 0.28       # por segundo (~6 min para zero)
const VAZAO_SEDE := 0.40       # por segundo (~4 min para zero)
const VAZAO_ENERGIA_PARADO := 0.15
const VAZAO_ENERGIA_SPRINT := 1.6
const DANO_SEM_VITALIDADE := 1.8
const RECUPERO_COMIDA := 22.0
const RECUPERO_AGUA := 30.0

var vida := MAX
var fome := MAX
var sede := MAX
var energia := MAX
var morto := false


func atualizar(dt: float, correndo: bool) -> void:
	if morto:
		return
	fome = maxf(fome - VAZAO_FOME * dt, 0.0)
	sede = maxf(sede - VAZAO_SEDE * dt, 0.0)
	var vazao := VAZAO_ENERGIA_SPRINT if correndo else VAZAO_ENERGIA_PARADO
	energia = maxf(energia - vazao * dt, 0.0)
	if fome <= 0.0 or sede <= 0.0:
		dano(DANO_SEM_VITALIDADE * dt)


func dano(qtd: float) -> void:
	if morto:
		return
	vida = maxf(vida - qtd, 0.0)
	if vida <= 0.0:
		morto = true


func comer() -> void:
	if morto:
		return
	fome = minf(fome + RECUPERO_COMIDA, MAX)
	energia = minf(energia + 8.0, MAX)


func beber() -> void:
	if morto:
		return
	sede = minf(sede + RECUPERO_AGUA, MAX)


func renascer() -> void:
	vida = MAX
	fome = maxf(fome, 45.0)
	sede = maxf(sede, 45.0)
	energia = MAX
	morto = false


func pode_sprintar() -> bool:
	return energia > 1.0 and not morto


func serializar() -> Dictionary:
	return {"vida": vida, "fome": fome, "sede": sede, "energia": energia}


func carregar(d: Dictionary) -> void:
	vida = float(d.get("vida", MAX))
	fome = float(d.get("fome", MAX))
	sede = float(d.get("sede", MAX))
	energia = float(d.get("energia", MAX))
	morto = vida <= 0.0
