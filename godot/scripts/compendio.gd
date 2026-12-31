class_name Compendio
## Registro de itens e receitas do Tidestruck: nome, peso (kg), pilha máxima
## e o que dá para criar. Pesos alimentam a encumbrance (mochila pesada) e as
## receitas são consumidas pela bancada de CRIAR (ui/criar.gd).

# tipo → {nome, peso, pilha?}  (pilha padrão 16; ferramentas não empilham)
const ITENS := {
	"fruta":        {"nome": "Fruta",        "peso": 0.2},
	"pedra":        {"nome": "Pedra",        "peso": 1.4},
	"galho":        {"nome": "Galho",        "peso": 0.5},
	"madeira":      {"nome": "Madeira",      "peso": 1.2},
	"carne_crua":   {"nome": "Carne crua",   "peso": 0.8},
	"carne_assada": {"nome": "Carne assada", "peso": 0.7},
	"peixe_cru":    {"nome": "Peixe cru",    "peso": 0.5},
	"peixe_assado": {"nome": "Peixe assado", "peso": 0.4},
	"machado":      {"nome": "Machado",      "peso": 1.5, "pilha": 1},
	"lanca":        {"nome": "Lança",        "peso": 1.2, "pilha": 1},
	"vara":         {"nome": "Vara de pesca", "peso": 0.6, "pilha": 1},
}

# ordem estável (grade, hotbar, save)
const TIPOS: Array[String] = [
	"fruta", "pedra", "galho", "madeira",
	"carne_crua", "carne_assada", "peixe_cru", "peixe_assado",
	"machado", "lanca", "vara",
]

const PILHA_PADRAO := 16

## Limites da mochila pesada (kg).
const LIMITE_PESADO := 10.0    # ≥ 10 kg: andar mais lento
const LIMITE_EXAUSTO := 14.0   # ≥ 14 kg: não corre

## Receitas: custo em materiais; um resultado na mochila OU uma entidade
## no mundo ("colocar"). Ferramentas não empilham.
const RECEITAS: Array[Dictionary] = [
	{"id": "machado", "nome": "Machado", "resultado": "machado",
		"custo": {"galho": 2, "pedra": 1},
		"desc": "Corta árvores de pé. Golpe forte em animais."},
	{"id": "lanca", "nome": "Lança", "resultado": "lanca",
		"custo": {"galho": 3, "pedra": 1},
		"desc": "Perfura animais à distância de um braço."},
	{"id": "vara", "nome": "Vara de pesca", "resultado": "vara",
		"custo": {"galho": 2},
		"desc": "Com ela na mão, encoste no rio e use USAR."},
	{"id": "fogueira", "nome": "Fogueira", "colocar": "fogueira",
		"custo": {"galho": 3, "pedra": 2},
		"desc": "Luz, calor e cozinha carne e peixe."},
	{"id": "abrigo", "nome": "Abrigo", "colocar": "abrigo",
		"custo": {"madeira": 4, "galho": 2},
		"desc": "Telhado de toras: tira o frio e a chuva."},
]


static func inv_vazio() -> Dictionary:
	var inv := {}
	for tipo in TIPOS:
		inv[tipo] = 0
	return inv


static func nome(tipo: String) -> String:
	return str(ITENS.get(tipo, {}).get("nome", tipo))


static func peso(tipo: String) -> float:
	return float(ITENS.get(tipo, {}).get("peso", 0.5))


static func pilha_de(tipo: String) -> int:
	return int(ITENS.get(tipo, {}).get("pilha", PILHA_PADRAO))


static func peso_total(inv: Dictionary) -> float:
	var total := 0.0
	for tipo in TIPOS:
		total += float(inv.get(tipo, 0)) * peso(tipo)
	return total


## Multiplicador de velocidade da mochila (1 = leve, menor = mais pesado).
static func fator_peso(quilos: float) -> float:
	if quilos >= LIMITE_EXAUSTO:
		return 0.68
	if quilos >= LIMITE_PESADO:
		return 0.85
	return 1.0


static func tem_para(inv: Dictionary, custo: Dictionary) -> bool:
	for tipo in custo:
		if int(inv.get(tipo, 0)) < int(custo[tipo]):
			return false
	return true


static func consumir(inv: Dictionary, custo: Dictionary) -> Dictionary:
	var novo := inv.duplicate(true)
	for tipo in custo:
		novo[tipo] = int(novo.get(tipo, 0)) - int(custo[tipo])
	return novo


## "faltam 2 galhos, 1 pedra" — vazio quando dá para criar.
static func falta_texto(inv: Dictionary, custo: Dictionary) -> String:
	var faltas: Array[String] = []
	for tipo in custo:
		var falta := int(custo[tipo]) - int(inv.get(tipo, 0))
		if falta > 0:
			var n := nome(tipo).to_lower()
			faltas.append("%d %s" % [falta, n])
	return ", ".join(faltas)


## Peso de um item comido cru → recuperação de fome (o cozido é melhor).
const FOME_COMIDA := {
	"fruta": 22.0, "carne_crua": 9.0, "carne_assada": 26.0,
	"peixe_cru": 7.0, "peixe_assado": 20.0,
}

static func fome_de(tipo: String) -> float:
	return float(FOME_COMIDA.get(tipo, 0.0))
