class_name Tela
## Tamanho físico da tela: escala a interface para que toques tenham dp reais
## e devolve as margens da área segura (notch), em unidades da interface.

const BASE := Vector2(1280.0, 720.0)
const MINIMO := Vector2(640.0, 360.0)   # menor interface que o layout suporta, em unidades

static var margens := Vector4.ZERO      # esquerda, topo, direita, base
# usados pelos testes/prints para simular um aparelho (0 / vazio = o real)
static var dpi_forcado := 0
static var insets_forcados := Vector4.ZERO   # em pixels físicos


static func dpi() -> int:
	return dpi_forcado if dpi_forcado > 0 else DisplayServer.screen_get_dpi()


## Pixels físicos por unidade antes do nosso fator (stretch canvas_items/expand).
static func escala_base(janela: Vector2) -> float:
	return minf(janela.x / BASE.x, janela.y / BASE.y)


## Fator para 1 unidade da interface valer pelo menos 1 dp.
static func fator(janela: Vector2) -> float:
	if dpi_forcado <= 0 and not OS.has_feature("mobile"):
		return 1.0
	var base := escala_base(janela)
	var por_dp := (dpi() / 160.0) / base
	var virtual := janela / base
	return maxf(minf(por_dp, minf(virtual.x / MINIMO.x, virtual.y / MINIMO.y)), 1.0)


static func _insets(janela: Vector2) -> Vector4:
	if insets_forcados != Vector4.ZERO:
		return insets_forcados
	if not OS.has_feature("android"):
		return Vector4.ZERO
	var r := DisplayServer.get_display_safe_area()
	if r.size.x <= 0 or r.size.y <= 0:
		return Vector4.ZERO
	return Vector4(maxf(r.position.x, 0.0), maxf(r.position.y, 0.0),
			maxf(janela.x - r.end.x, 0.0), maxf(janela.y - r.end.y, 0.0))


## Aplica fator e margens; devolve true se algo mudou.
static func ajustar(raiz: Window) -> bool:
	var janela := Vector2(raiz.size)
	if janela.x <= 0.0 or janela.y <= 0.0:
		return false
	var f := fator(janela)
	var m := _insets(janela) / (escala_base(janela) * f)
	if is_equal_approx(f, raiz.content_scale_factor) and m.is_equal_approx(margens):
		return false
	raiz.content_scale_factor = f
	margens = m
	return true
