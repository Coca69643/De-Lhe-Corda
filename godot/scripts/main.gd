extends Node
## Bootstrap: menu ↔ mundo. DELHE_SMOKE=mundo inicia a ilha direto (CI).

var menu: Menu = null
var mundo: Mundo = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	menu = Menu.new()
	menu.name = "Menu"
	add_child(menu)
	menu.novo_jogo.connect(_novo_jogo)
	menu.continuar_jogo.connect(_continuar_jogo)

	var smoke := OS.get_environment("DELHE_SMOKE")
	if smoke == "mundo":
		_iniciar_mundo(12345, {})


func _novo_jogo() -> void:
	var seed_novo := (Time.get_ticks_msec() ^ (randi() % 999983)) % 999983 + 1
	_iniciar_mundo(seed_novo, {})


func _continuar_jogo() -> void:
	var dados := Partida.carregar()
	if dados.is_empty():
		_novo_jogo()
		return
	_iniciar_mundo(int(dados.get("seed", 12345)), dados)


func _iniciar_mundo(seed_novo: int, dados: Dictionary) -> void:
	if mundo != null:
		mundo.queue_free()
	mundo = Mundo.criar(seed_novo, dados)
	mundo.name = "Mundo"
	add_child(mundo)
	mundo.sair_para_menu.connect(_sair_para_menu)
	menu.visible = false
	menu.atualizar_continuar()


func _sair_para_menu() -> void:
	if mundo != null:
		mundo.queue_free()
		mundo = null
	get_tree().paused = false
	menu.visible = true
	menu.atualizar_continuar()
