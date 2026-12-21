class_name State
extends RefCounted
## Estado base da HFSM: entrar/sair/atualizar + pedido de transição (proximo).
## Estados são pré-alocados na construção da máquina — zero alocação em runtime.

var id := ""
var maquina: StateMachine = null
var sub: StateMachine = null  # máquina filha hierárquica (opcional)


func entrar(_p: Object) -> void:
	pass


func sair(_p: Object) -> void:
	pass


func atualizar(_p: Object, _dt: float) -> void:
	pass


## Retorna o id do próximo estado ("", ou seja, continua). O pedido sobe a
## hierarquia quando a máquina atual não conhece o id (bubbling HFSM).
func proximo(_p: Object) -> String:
	return ""
