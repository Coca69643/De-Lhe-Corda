extends SceneTree
## Diagnóstico do export_presets.cfg: carrega com ConfigFile e imprime
## os bytes exatos das linhas em torno do erro (CI via ::notice::).


func _init() -> void:
	var cf := ConfigFile.new()
	var err := cf.load("res://export_presets.cfg")
	print("CFG-LOAD-ERR=", err)
	if err == OK:
		for sec in cf.get_sections():
			print("SEC=", sec)
	var fa := FileAccess.open("res://export_presets.cfg", FileAccess.READ)
	var n := 0
	while not fa.eof_reached():
		var linha := fa.get_line()
		n += 1
		if n >= 20 and n <= 27:
			print("L", n, " len=", linha.length(),
				" hex=", linha.to_utf8_buffer().hex_encode())
	print("TOTAL-LINHAS=", n)
	quit(0)
