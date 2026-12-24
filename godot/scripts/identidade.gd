class_name Identidade
## Identidade única do jogo (nome/slogan/versão) acessível SEM depender do
## autoload "Jogo" — testes headless rodam em modo --script, onde os
## singletons de autoload não existem como identificador global.

const VERSAO := "2.1.0"
const JOGO := {"nome": "Dê-lhe Corda", "slogan": "Sobreviva."}


static func texto_versao() -> String:
	return "V%s — Mundo" % VERSAO
