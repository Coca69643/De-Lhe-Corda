class_name StateMachine
extends RefCounted
## Máquina de estados hierárquica (HFSM): cada Estado pode hospedar uma máquina
## filha (sub). Pedidos que a máquina filha não conhece sobem para o pai até a
## raiz — um “pular” pedido em `andar` troca a raiz para `pular` e derruba a
## sub-árvore inteira com saída limpa.

var states: Dictionary = {}
var current: State = null
var parent: StateMachine = null
var raiz: StateMachine = null  # aponta para a máquina raiz (para pedidos)
var entradas := 0
var saidas := 0


func adicionar(s: State) -> void:
	states[s.id] = s
	s.maquina = self


func iniciar(id: String, p: Object) -> void:
	assert(states.has(id), "estado desconhecido: " + id)
	current = states[id]
	entradas += 1
	current.entrar(p)


func parar(p: Object) -> void:
	if current != null:
		if current.sub != null:
			current.sub.parar(p)
		saidas += 1
		current.sair(p)
		current = null


func solicitar(id: String, p: Object) -> bool:
	if states.has(id):
		_trocar(id, p)
		return true
	if parent != null:
		return parent.solicitar(id, p)
	return false


func _trocar(id: String, p: Object) -> void:
	if current != null and current.id == id:
		return
	if current != null:
		if current.sub != null:
			current.sub.parar(p)
		saidas += 1
		current.sair(p)
	current = states[id]
	entradas += 1
	current.entrar(p)


func passo(p: Object, dt: float) -> void:
	if current == null:
		return
	current.atualizar(p, dt)
	if current.sub != null:
		current.sub.passo(p, dt)
	var quer := current.proximo(p)
	if quer != "":
		solicitar(quer, p)
