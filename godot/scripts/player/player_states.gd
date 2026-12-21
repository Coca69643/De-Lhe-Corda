class_name EstadosJogador
## Fábrica e estados do jogador — HFSM em duas camadas:
##   raiz: chao (→ sub: parado/andar/correr) · pular · cair · nadar · morto
## Pré-alocados na fábrica: transições não alocam nada.

const VEL_ANDAR := 4.2
const VEL_CORRER := 7.2
const VEL_NADO := 3.2
const CONTROLE_AR := 0.55  # quanto o ar limita a aceleração horizontal


static func raiz(p: Object) -> StateMachine:
	var r := StateMachine.new()
	var chao := EstadoChao.new()
	chao.id = "chao"

	var sub := StateMachine.new()
	sub.parent = r
	var parado := EstadoParado.new()
	parado.id = "parado"
	var andar := EstadoAndar.new()
	andar.id = "andar"
	var correr := EstadoCorrer.new()
	correr.id = "correr"
	sub.adicionar(parado)
	sub.adicionar(andar)
	sub.adicionar(correr)
	sub.iniciar("parado", p)
	chao.sub = sub

	var pular := EstadoPular.new()
	pular.id = "pular"
	var cair := EstadoCair.new()
	cair.id = "cair"
	var nadar := EstadoNadar.new()
	nadar.id = "nadar"
	var morto := EstadoMorto.new()
	morto.id = "morto"

	r.adicionar(chao)
	r.adicionar(pular)
	r.adicionar(cair)
	r.adicionar(nadar)
	r.adicionar(morto)
	r.iniciar("chao", p)
	return r


# ── raiz: chao (pai com sub-máquina) ──────────────────────────────
class EstadoChao extends State:
	func entrar(p: Object) -> void:
		if sub != null:
			sub.iniciar("parado", p)

	func proximo(p: Object) -> String:
		if p.morto:
			return "morto"
		if p.submerso:
			return "nadar"
		if not p.no_chao:
			return "cair"
		return ""


# ── sub: parado / andar / correr ──────────────────────────────────
class EstadoParado extends State:
	func entrar(p: Object) -> void:
		p.alvo_vel = Vector3.ZERO

	func atualizar(p: Object, _dt: float) -> void:
		p.alvo_vel = Vector3.ZERO

	func proximo(p: Object) -> String:
		if p.pediu_pular:
			return "pular"
		if p.intent.length_squared() > 0.03:
			return "correr" if (p.sprint_ativo and p.pode_sprintar()) else "andar"
		return ""


class EstadoAndar extends State:
	func entrar(_p: Object) -> void:
		pass

	func atualizar(p: Object, _dt: float) -> void:
		p.alvo_vel = Vector3(p.intent.x, 0.0, p.intent.y) * VEL_ANDAR

	func proximo(p: Object) -> String:
		if p.pediu_pular:
			return "pular"
		if p.intent.length_squared() <= 0.03:
			return "parado"
		if p.sprint_ativo and p.pode_sprintar():
			return "correr"
		return ""


class EstadoCorrer extends State:
	func atualizar(p: Object, _dt: float) -> void:
		p.alvo_vel = Vector3(p.intent.x, 0.0, p.intent.y) * VEL_CORRER

	func proximo(p: Object) -> String:
		if p.pediu_pular:
			return "pular"
		if p.intent.length_squared() <= 0.03:
			return "parado"
		if not (p.sprint_ativo and p.pode_sprintar()):
			return "andar"
		return ""


# ── raiz: ar e água ───────────────────────────────────────────────
class EstadoPular extends State:
	func entrar(p: Object) -> void:
		p.pular()
		p.consumir_pulo()

	func atualizar(p: Object, _dt: float) -> void:
		p.alvo_vel = Vector3(p.intent.x, 0.0, p.intent.y) * VEL_ANDAR * CONTROLE_AR

	func proximo(p: Object) -> String:
		if p.morto:
			return "morto"
		if p.submerso:
			return "nadar"
		if p.velocity.y > 0.05:
			return ""   # subindo não sai do pulo (piso ainda verdadeiro no 1º frame)
		if p.piso_real:
			return "chao"
		return "cair"


class EstadoCair extends State:
	func atualizar(p: Object, _dt: float) -> void:
		p.alvo_vel = Vector3(p.intent.x, 0.0, p.intent.y) * VEL_ANDAR * CONTROLE_AR

	func proximo(p: Object) -> String:
		if p.morto:
			return "morto"
		if p.submerso:
			return "nadar"
		if p.piso_real:
			return "chao"
		return ""


class EstadoNadar extends State:
	func entrar(p: Object) -> void:
		p.ctrl_vertical = 0.0

	func atualizar(p: Object, _dt: float) -> void:
		p.alvo_vel = Vector3(p.intent.x, 0.0, p.intent.y) * VEL_NADO
		var subir := 1.0 if p.pediu_pular else 0.0
		var descer := 1.0 if p.descer else 0.0
		p.ctrl_vertical = subir - descer

	func proximo(p: Object) -> String:
		if p.morto:
			return "morto"
		if not p.no_agua:
			return "cair"
		if p.piso_real and not p.submerso:
			return "chao"
		return ""


class EstadoMorto extends State:
	func entrar(p: Object) -> void:
		p.alvo_vel = Vector3.ZERO
		p.ctrl_vertical = 0.0
