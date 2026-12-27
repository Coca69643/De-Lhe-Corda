class_name Icones
## Ícones dos itens desenhados com primitivas (sem assets) — usados pela
## hotbar e pela mochila. `c` é o CanvasItem que desenha; `centro`/`tam`
## em dp.

const CORES := {
	"fruta": Color(0.78, 0.28, 0.20),
	"pedra": Color(0.60, 0.60, 0.62),
	"galho": Color(0.48, 0.33, 0.18),
}

static func desenhar(c: CanvasItem, centro: Vector2, tam: float, tipo: String) -> void:
	match tipo:
		"fruta":
			c.draw_circle(centro, tam * 0.34, CORES["fruta"])
			var haste := PackedVector2Array([centro + Vector2(0.0, -tam * 0.33), centro + Vector2(0.0, -tam * 0.46)])
			c.draw_line(haste[0], haste[1], Color(0.3, 0.42, 0.2), tam * 0.07)
			c.draw_circle(centro + Vector2(-tam * 0.12, -tam * 0.12), tam * 0.09, Color(0.9, 0.5, 0.4, 0.8))
		"pedra":
			var pts := PackedVector2Array([
				centro + Vector2(-tam * 0.36, tam * 0.22), centro + Vector2(-tam * 0.26, -tam * 0.28),
				centro + Vector2(tam * 0.10, -tam * 0.40), centro + Vector2(tam * 0.38, -tam * 0.06),
				centro + Vector2(tam * 0.33, tam * 0.26)])
			c.draw_colored_polygon(pts, CORES["pedra"])
			var f0 := centro + Vector2(-tam * 0.22, -tam * 0.18)
			var f1 := centro + Vector2(tam * 0.05, -tam * 0.27)
			c.draw_line(f0, f1, Color(0.78, 0.78, 0.8, 0.9), tam * 0.06)
		"galho":
			var g0 := centro + Vector2(-tam * 0.40, tam * 0.26)
			var g1 := centro + Vector2(tam * 0.40, -tam * 0.30)
			var g2 := centro + Vector2(-tam * 0.02, -tam * 0.06)
			var g3 := centro + Vector2(tam * 0.13, -tam * 0.40)
			c.draw_line(g0, g1, CORES["galho"], tam * 0.16)
			c.draw_line(g2, g3, CORES["galho"], tam * 0.10)
