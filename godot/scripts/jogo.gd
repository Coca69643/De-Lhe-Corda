extends Node
## Autoload "Jogo" — identidade única (nome/slogan), versão e input map.
## Espelha o JOGO do build web (www/js/game/data.js): fonte única do nome.

const VERSAO := "2.0.0"
const JOGO := {"nome": "Dê-lhe Corda", "slogan": "Sobreviva. Dê corda ao tempo."}


func _enter_tree() -> void:
	_definir_input()


func texto_versao() -> String:
	return "V%s — Motor novo" % VERSAO


func _definir_input() -> void:
	_tecla("mover_frente", KEY_W)
	_tecla("mover_frente", KEY_UP)
	_tecla("mover_tras", KEY_S)
	_tecla("mover_tras", KEY_DOWN)
	_tecla("mover_esquerda", KEY_A)
	_tecla("mover_esquerda", KEY_LEFT)
	_tecla("mover_direita", KEY_D)
	_tecla("mover_direita", KEY_RIGHT)
	_tecla("pular", KEY_SPACE)
	_tecla("correr", KEY_SHIFT)
	_tecla("interagir", KEY_F)
	_tecla("pausa", KEY_ESCAPE)
	_botao("atacar", MOUSE_BUTTON_LEFT)
	_botao("atacar", MOUSE_BUTTON_RIGHT)


func _tecla(acao: String, tecla: Key) -> void:
	if not InputMap.has_action(acao):
		InputMap.add_action(acao, 0.2)
	if InputMap.action_get_events(acao).is_empty():
		var ev := InputEventKey.new()
		ev.physical_keycode = tecla
		InputMap.action_add_event(acao, ev)


func _botao(acao: String, botao: MouseButton) -> void:
	if not InputMap.has_action(acao):
		InputMap.add_action(acao, 0.2)
	var ev := InputEventMouseButton.new()
	ev.button_index = botao
	InputMap.action_add_event(acao, ev)
