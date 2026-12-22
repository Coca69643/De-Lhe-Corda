#!/usr/bin/env python3
"""Gera os ícones do projeto Godot a partir da arte do jogo.

A arte (`godot/assets/arte.png`) é a imagem de divulgação "Dê-lhe Corda":
o relógio de bolso náufrago dentro do anel, com o logotipo embaixo. O
ícone recorta a arte (sem a faixa cinza de rodapé) e a apoia sobre um
fundo quase preto, igual às bordas da própria arte.

Uso: pip install pillow && python3 scripts/make_godot_icons.py
"""
import pathlib

from PIL import Image

RAIZ = pathlib.Path(__file__).resolve().parent.parent
GODOT = RAIZ / "godot"
ARTE = GODOT / "assets" / "arte.png"

FUNDO = (10, 10, 12, 255)          # quase preto, igual às bordas da arte
RECORTE = (106, 0, 1372, 1266)     # arte menos a faixa cinza (1266²)
TEOR = 264                         # marca preenchendo a área segura do adaptivo


def marca() -> Image.Image:
    """Arte recortada em quadrado (a marca do jogo)."""
    arte = Image.open(ARTE).convert("RGBA")
    return arte.crop(RECORTE)


def main() -> None:
    m = marca()

    # launcher quadrado (legado)
    m.resize((192, 192), Image.LANCZOS).save(GODOT / "icon-192.png")

    # fundo do adaptivo
    Image.new("RGBA", (432, 432), FUNDO).save(GODOT / "icon-432-bg.png")

    # primeiro plano: marca centralizada na área segura
    fg = m.resize((TEOR, TEOR), Image.LANCZOS)
    tela = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    tela.paste(fg, ((432 - TEOR) // 2, (432 - TEOR) // 2), fg)
    tela.save(GODOT / "icon-432-fg.png")

    # monocromático: silhueta branca da marca (para os temas do sistema)
    mascara = m.convert("L").resize((TEOR, TEOR), Image.LANCZOS)
    mascara = mascara.point(lambda v: 255 if v > 60 else 0)
    mono = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    mono.paste(Image.new("RGBA", (TEOR, TEOR), (255, 255, 255, 255)),
               ((432 - TEOR) // 2, (432 - TEOR) // 2), mascara)
    mono.save(GODOT / "icon-432-mono.png")
    print("ícones do Godot gerados ✓")


if __name__ == "__main__":
    main()
