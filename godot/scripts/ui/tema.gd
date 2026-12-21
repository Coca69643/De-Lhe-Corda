class_name Tema
## Paleta da identidade v1.4+ aplicada ao tema do Godot (num só lugar).
## Petróleo #1F3A4D · latão #C58A3A · areia #E6DAC0 · verde-mar #3E8E7E · ferrugem #B5543C

const PETROLEO := Color("1f3a4d")
const PETROLEO_ES := Color("15293a")
const LATIAO := Color("c58a3a")
const AREIA := Color("e6dac0")
const CREME := Color("f2ead9")
const VERDE_MAR := Color("3e8e7e")
const FERRUGEM := Color("b5543c")

static func criar() -> Theme:
	var t := Theme.new()
	t.default_font_size = 17

	var btn_normal := caixa(PETROLEO, AREIA, 2, 2)
	var btn_hover := caixa(PETROLEO_ES, LATIAO, 2, 3)
	var btn_pressed := caixa(PETROLEO_ES, LATIAO, 1, 1)
	var btn_disabled := caixa(Color("2a3d4c"), Color("6d7f8c"), 2, 2)
	t.set_stylebox("normal", "Button", btn_normal)
	t.set_stylebox("hover", "Button", btn_hover)
	t.set_stylebox("pressed", "Button", btn_pressed)
	t.set_stylebox("disabled", "Button", btn_disabled)
	t.set_stylebox("focus", "Button", caixa(Color(0, 0, 0, 0), LATIAO, 2, 2))
	t.set_color("font_color", "Button", AREIA)
	t.set_color("font_hover_color", "Button", CREME)
	t.set_color("font_pressed_color", "Button", LATIAO)
	t.set_color("font_disabled_color", "Button", Color("6d7f8c"))

	var painel := caixa(Color(0.92, 0.88, 0.78, 0.97), PETROLEO, 3, 3)
	painel.content_margin_left = 20.0
	painel.content_margin_right = 20.0
	painel.content_margin_top = 16.0
	painel.content_margin_bottom = 16.0
	t.set_stylebox("panel", "PanelContainer", painel)
	t.set_stylebox("panel", "Panel", painel)

	var titulo := StyleBoxFlat.new()
	titulo.bg_color = Color(0, 0, 0, 0)
	titulo.border_color = LATIAO
	titulo.set_border_width_all(0)
	t.set_stylebox("panel", "MarginContainer", titulo)

	t.set_color("font_color", "Label", AREIA)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.55))
	t.set_constant("shadow_offset_x", "Label", 1)
	t.set_constant("shadow_offset_y", "Label", 2)
	return t


static func caixa(fundo: Color, borda: Color, esp_borda: int, raio: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fundo
	sb.border_color = borda
	sb.set_border_width_all(esp_borda)
	sb.set_corner_radius_all(raio)
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	return sb
