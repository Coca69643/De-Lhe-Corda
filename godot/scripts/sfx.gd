class_name Sfx
## Fachada estática para o autoload "Sons".
##
## Sons é um autoload (extends Node) sem class_name: os scripts do jogo
## chamavam `Sons.x()` diretamente, o que só compila quando os autoloads
## já registaram no compilador. No CI o Godot carrega a cadeia
## testes/run_layout.gd -> touch_controls -> hud no arranque, antes de
## registar os autoloads, e a compilação morria com
## "Identifier not found: Sons". Esta fachada resolve o autoload
## pelo caminho na árvore em tempo de execução — compila sempre e
## silencia em vez de partir se o autoload não existir.

## Devolve o nó do autoload "Sons" (ou null fora da árvore/sem o autoload).
static func _sons() -> Node:
	var arvore := Engine.get_main_loop() as SceneTree
	if arvore == null:
		return null
	return arvore.root.get_node_or_null("Sons")


static func play(nome: String) -> void:
	var s := _sons()
	if s != null:
		s.call("play", nome)


static func passo(superficie: String) -> void:
	var s := _sons()
	if s != null:
		s.call("passo", superficie)


static func clique() -> void:
	var s := _sons()
	if s != null:
		s.call("clique")


static func ambiente(costa: float, altura: float) -> void:
	var s := _sons()
	if s != null:
		s.call("ambiente", costa, altura)


static func chuva(intensidade: float) -> void:
	var s := _sons()
	if s != null:
		s.call("set_chuva", intensidade)
