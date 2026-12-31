class_name Identidade
## Identidade única do jogo (nome/slogan/versão) acessível SEM depender do
## autoload "Jogo" — testes headless rodam em modo --script, onde os
## singletons de autoload não existem como identificador global.

const VERSAO := "2.3.0"
const JOGO := {"nome": "Tidestruck", "slogan": "Ninguém vem. Sobreviva."}


static func texto_versao() -> String:
	return "V%s — Tidestruck" % VERSAO
