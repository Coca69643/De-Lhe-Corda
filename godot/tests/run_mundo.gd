extends SceneTree
## Worldgen em 100 seeds: mesma seed = mesmo mapa (inclusive o chunk gerado
## numa thread), spawn em terra firme (conferido também com um raio na física)
## e toda ilha com praia, mata e rio.

const SEEDS := 100

var falhas := 0
var _rodou := false


func _process(_dt: float) -> bool:
	if not _rodou:
		_rodou = true
		_rodar()
	return false


func _ok(cond: bool, nome: String) -> void:
	if not cond:
		falhas += 1
		print("  ✗ ", nome)


func _rodar() -> void:
	var gs = load("res://scripts/world/world_gen.gd")
	var tr = load("res://scripts/world/chunk.gd")
	var vistas := {}
	for i in SEEDS:
		var s := 1 + i * 9973
		var a = gs.new(s)
		var b = gs.new(s)
		var assinatura: int = a.assinatura()
		_ok(assinatura == b.assinatura(), "seed %d: mapa igual" % s)
		_ok(not vistas.has(assinatura), "seed %d: mapa repetido de outra seed" % s)
		vistas[assinatura] = s

		var sp: Vector3 = a.spawn()
		_ok(sp == b.spawn(), "seed %d: spawn igual" % s)
		var h: float = a.altura_malha(sp.x, sp.z)
		_ok(h >= 0.7 and sp.y > h, "seed %d: spawn acima do mar (h=%.2f)" % [s, h])
		_ok(not a.agua_doce(sp.x, sp.z) and a.nivel_agua(sp.x, sp.z) < h,
				"seed %d: spawn fora d'água" % s)
		_ok(a.declive(sp.x, sp.z) < 0.2, "seed %d: spawn em chão plano" % s)

		var k: Vector2i = tr.coord_de(sp.x, sp.z)
		var direto: Dictionary = tr.gerar(a, k)
		var caixa := [null]
		var id := WorkerThreadPool.add_task(func() -> void: caixa[0] = tr.gerar(b, k))
		WorkerThreadPool.wait_for_task_completion(id)
		_ok(caixa[0] != null and var_to_bytes(direto) == var_to_bytes(caixa[0]),
				"seed %d: chunk do spawn igual na thread" % s)

		# terra firme de verdade: o raio de cima bate primeiro no chão
		var t = tr.criar(direto, 145.0)
		root.add_child(t)
		await physics_frame
		await physics_frame
		var raio := PhysicsRayQueryParameters3D.create(
				Vector3(sp.x, 100.0, sp.z), Vector3(sp.x, -50.0, sp.z), 1)
		var bateu := root.world_3d.direct_space_state.intersect_ray(raio)
		_ok(not bateu.is_empty() and absf(bateu["position"].y - h) < 0.05,
				"seed %d: spawn sobre chão sólido" % s)
		t.free()

		var m: Vector2 = a.ponto_mata()
		_ok(a.tem_mata(m.x, m.y), "seed %d: tem mata" % s)
		var r: Vector2 = a.rio_ponto(80.0)
		_ok(a.agua_doce(r.x, r.y) and a.altura_malha(r.x, r.y) < a.nivel_agua(r.x, r.y),
				"seed %d: tem rio" % s)
		var praia: float = a.pesos(sp.x, sp.z, h, 0.0).r
		_ok(praia > 0.5, "seed %d: nasce na areia" % s)
	print("::notice title=mundo::%d seeds testadas, %d falhas" % [SEEDS, falhas])
	print("RESULTADO: %s" % ("ok" if falhas == 0 else "FALHOU (%d)" % falhas))
	quit(0 if falhas == 0 else 1)
