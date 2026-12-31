class_name Icones
## Ícones dos itens desenhados com primitivas (sem assets) — usados pela
## hotbar e pela mochila. `c` é o CanvasItem que desenha; `centro`/`tam`
## em dp.

const CORES := {
	"fruta": Color(0.78, 0.28, 0.20),
	"pedra": Color(0.60, 0.60, 0.62),
	"galho": Color(0.48, 0.33, 0.18),
	"madeira": Color(0.42, 0.28, 0.15),
	"carne_crua": Color(0.62, 0.19, 0.17),
	"carne_assada": Color(0.45, 0.24, 0.11),
	"peixe_cru": Color(0.55, 0.66, 0.68),
	"peixe_assado": Color(0.48, 0.33, 0.16),
	"machado": Color(0.48, 0.33, 0.18),
	"lanca": Color(0.48, 0.33, 0.18),
	"vara": Color(0.45, 0.35, 0.2),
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
		"madeira":
			# tora deitada: corpo + corte do anel da ponta
			var pts := PackedVector2Array([
				centro + Vector2(-tam * 0.42, tam * 0.02), centro + Vector2(-tam * 0.26, -tam * 0.22),
				centro + Vector2(tam * 0.36, -tam * 0.22), centro + Vector2(tam * 0.46, tam * 0.02),
				centro + Vector2(tam * 0.36, tam * 0.26), centro + Vector2(-tam * 0.26, tam * 0.26)])
			c.draw_colored_polygon(pts, CORES["madeira"])
			c.draw_line(centro + Vector2(-tam * 0.30, -tam * 0.10), centro + Vector2(tam * 0.36, -tam * 0.10),
				Color(0.62, 0.44, 0.26), tam * 0.05)
			c.draw_line(centro + Vector2(-tam * 0.32, tam * 0.10), centro + Vector2(tam * 0.38, tam * 0.10),
				Color(0.62, 0.44, 0.26), tam * 0.05)
		"carne_crua":
			var b := PackedVector2Array([
				centro + Vector2(-tam * 0.34, tam * 0.02), centro + Vector2(-tam * 0.18, -tam * 0.28),
				centro + Vector2(tam * 0.16, -tam * 0.30), centro + Vector2(tam * 0.36, -tam * 0.04),
				centro + Vector2(tam * 0.24, tam * 0.30), centro + Vector2(-tam * 0.14, tam * 0.30)])
			c.draw_colored_polygon(b, CORES["carne_crua"])
			c.draw_circle(centro + Vector2(tam * 0.02, -tam * 0.04), tam * 0.09, Color(0.9, 0.62, 0.6))
		"carne_assada":
			var b2 := PackedVector2Array([
				centro + Vector2(-tam * 0.34, tam * 0.02), centro + Vector2(-tam * 0.18, -tam * 0.28),
				centro + Vector2(tam * 0.16, -tam * 0.30), centro + Vector2(tam * 0.36, -tam * 0.04),
				centro + Vector2(tam * 0.24, tam * 0.30), centro + Vector2(-tam * 0.14, tam * 0.30)])
			c.draw_colored_polygon(b2, CORES["carne_assada"])
			c.draw_line(centro + Vector2(-tam * 0.2, -tam * 0.2), centro + Vector2(tam * 0.22, tam * 0.22),
				Color(0.2, 0.1, 0.05), tam * 0.06)
			c.draw_line(centro + Vector2(tam * 0.22, -tam * 0.2), centro + Vector2(-tam * 0.2, tam * 0.22),
				Color(0.2, 0.1, 0.05), tam * 0.06)
		"peixe_cru":
			var pe := PackedVector2Array([
				centro + Vector2(-tam * 0.38, 0.0), centro + Vector2(-tam * 0.05, -tam * 0.18),
				centro + Vector2(tam * 0.26, -tam * 0.10), centro + Vector2(tam * 0.38, 0.0),
				centro + Vector2(tam * 0.26, tam * 0.10), centro + Vector2(-tam * 0.05, tam * 0.18)])
			c.draw_colored_polygon(pe, CORES["peixe_cru"])
			var rabo := PackedVector2Array([
				centro + Vector2(-tam * 0.38, 0.0), centro + Vector2(-tam * 0.52, -tam * 0.15),
				centro + Vector2(-tam * 0.52, tam * 0.15)])
			c.draw_colored_polygon(rabo, CORES["peixe_cru"].darkened(0.15))
			c.draw_circle(centro + Vector2(tam * 0.18, -tam * 0.02), tam * 0.035, Color(0.1, 0.12, 0.14))
		"peixe_assado":
			var pe2 := PackedVector2Array([
				centro + Vector2(-tam * 0.38, 0.0), centro + Vector2(-tam * 0.05, -tam * 0.18),
				centro + Vector2(tam * 0.26, -tam * 0.10), centro + Vector2(tam * 0.38, 0.0),
				centro + Vector2(tam * 0.26, tam * 0.10), centro + Vector2(-tam * 0.05, tam * 0.18)])
			c.draw_colored_polygon(pe2, CORES["peixe_assado"])
			var rabo2 := PackedVector2Array([
				centro + Vector2(-tam * 0.38, 0.0), centro + Vector2(-tam * 0.52, -tam * 0.15),
				centro + Vector2(-tam * 0.52, tam * 0.15)])
			c.draw_colored_polygon(rabo2, CORES["peixe_assado"].darkened(0.2))
			c.draw_line(centro + Vector2(-tam * 0.15, -tam * 0.1), centro + Vector2(tam * 0.1, tam * 0.1),
				Color(0.2, 0.11, 0.05), tam * 0.05)
		"machado":
			c.draw_line(centro + Vector2(-tam * 0.32, tam * 0.34), centro + Vector2(tam * 0.16, -tam * 0.14),
				CORES["machado"], tam * 0.11)
			var cab := PackedVector2Array([
				centro + Vector2(tam * 0.13, -tam * 0.13), centro + Vector2(tam * 0.46, -tam * 0.1),
				centro + Vector2(tam * 0.42, tam * 0.16), centro + Vector2(tam * 0.13, tam * 0.13)])
			c.draw_colored_polygon(cab, Color(0.62, 0.63, 0.66))
		"lanca":
			c.draw_line(centro + Vector2(-tam * 0.4, tam * 0.38), centro + Vector2(tam * 0.26, -tam * 0.26),
				CORES["lanca"], tam * 0.09)
			var ponta := PackedVector2Array([
				centro + Vector2(tam * 0.26, -tam * 0.26), centro + Vector2(tam * 0.47, -tam * 0.2),
				centro + Vector2(tam * 0.3, -tam * 0.05)])
			c.draw_colored_polygon(ponta, Color(0.62, 0.63, 0.66))
		"vara":
			c.draw_line(centro + Vector2(-tam * 0.38, tam * 0.36), centro + Vector2(tam * 0.3, -tam * 0.32),
				CORES["vara"], tam * 0.07)
			c.draw_arc(centro + Vector2(tam * 0.34, -tam * 0.34), tam * 0.12, 0.6, 3.6, 8,
				Color(0.75, 0.75, 0.78), tam * 0.04)
		"fogueira":
			var fl := PackedVector2Array([
				centro + Vector2(0.0, -tam * 0.34), centro + Vector2(tam * 0.18, -tam * 0.05),
				centro + Vector2(tam * 0.12, tam * 0.14), centro + Vector2(0.0, tam * 0.26),
				centro + Vector2(-tam * 0.12, tam * 0.14), centro + Vector2(-tam * 0.18, -tam * 0.05)])
			c.draw_colored_polygon(fl, Color(0.95, 0.55, 0.1))
			var fl2 := PackedVector2Array([
				centro + Vector2(0.0, -tam * 0.12), centro + Vector2(tam * 0.09, tam * 0.05),
				centro + Vector2(0.0, tam * 0.17), centro + Vector2(-tam * 0.09, tam * 0.05)])
			c.draw_colored_polygon(fl2, Color(1.0, 0.85, 0.35))
		"abrigo":
			var telh := PackedVector2Array([
				centro + Vector2(-tam * 0.36, tam * 0.1), centro + Vector2(0.0, -tam * 0.32),
				centro + Vector2(tam * 0.36, tam * 0.1)])
			c.draw_colored_polygon(telh, Color(0.45, 0.3, 0.16))
			c.draw_line(centro + Vector2(-tam * 0.2, tam * 0.1), centro + Vector2(-tam * 0.2, tam * 0.32),
				Color(0.36, 0.24, 0.13), tam * 0.07)
			c.draw_line(centro + Vector2(tam * 0.2, tam * 0.1), centro + Vector2(tam * 0.2, tam * 0.32),
				Color(0.36, 0.24, 0.13), tam * 0.07)
