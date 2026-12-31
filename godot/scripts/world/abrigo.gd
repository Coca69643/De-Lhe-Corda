class_name Abrigo
extends Node3D
## Abrigo: telhado de toras apoiadas (A-frame) sobre pedras, sem porta —
## encarar a abertura protege da chuva e do frio. Grupo "abrigo".

const RAIO_PROTECAO := 2.3

var _tempo := 0.0


func _ready() -> void:
	name = "Abrigo"
	add_to_group("abrigo")

	var malha := Recursos.malha("tronco_caido_lod0")
	# duas águas: 3 toras de cada lado apoiadas no "cumeeira"
	for lado in [-1.0, 1.0]:
		for i in 3:
			var tora := MeshInstance3D.new()
			tora.mesh = malha
			tora.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			tora.scale = Vector3(0.34, 0.62, 0.34)
			var recuo := -0.55 + float(i) * 0.55
			tora.position = Vector3(lado * 0.62, 0.62, recuo)
			tora.rotation = Vector3(0.0, 0.0, lado * (PI / 3.4))
			add_child(tora)
	# cumeeira: tora deitada no topo
	var cume := MeshInstance3D.new()
	cume.mesh = malha
	cume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cume.scale = Vector3(0.3, 0.55, 0.3)
	cume.rotation = Vector3(PI / 2.0, 0.0, 0.0)
	cume.position = Vector3(0.0, 1.18, 0.0)
	add_child(cume)
	# pedras segurando as pontas
	var pedra := Recursos.malha("rocha_b_lod1")
	for lado in [-1.0, 1.0]:
		for recuo in [-0.55, 0.55]:
			var r := MeshInstance3D.new()
			r.mesh = pedra
			r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			r.scale = Vector3(0.5, 0.34, 0.5)
			r.position = Vector3(lado * 1.05, 0.1, recuo)
			r.rotation.y = recuo * 3.0
			add_child(r)


## True se `p` está sob a cobertura (proteção da chuva e do frio).
func cobre(p: Vector3) -> bool:
	return global_position.distance_to(p) <= RAIO_PROTECAO
