extends Node
## Bootstrap: menu ↔ mundo. DELHE_SMOKE=mundo inicia a ilha direto (CI).

var menu: Menu = null
var mundo: Mundo = null
var _quadros := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	menu = Menu.new()
	menu.name = "Menu"
	add_child(menu)
	menu.novo_jogo.connect(_novo_jogo)
	menu.continuar_jogo.connect(_continuar_jogo)
	get_tree().root.size_changed.connect(_ajustar_tela)
	_ajustar_tela()

	var smoke := OS.get_environment("DELHE_SMOKE")
	if smoke == "mundo":
		_iniciar_mundo(12345, {})


func _ajustar_tela() -> void:
	if Tela.ajustar(get_tree().root):
		get_tree().call_group("tela", "ajustar_tela")


# virar o aparelho em 180° move o notch sem mudar o tamanho da janela
func _process(_dt: float) -> void:
	_quadros += 1
	if _quadros % 30 == 0:
		_ajustar_tela()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			# no jogo, Voltar abre (e fecha) a pausa; no menu, sai do app
			if mundo != null:
				if not mundo.hud.voltar():
					mundo.hud.alternar_pausa()
			else:
				get_tree().quit()
		NOTIFICATION_APPLICATION_PAUSED:
			# o Android pode matar o app em segundo plano sem avisar
			if mundo != null and not mundo.jogador.stats.morto:
				mundo.salvar()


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
