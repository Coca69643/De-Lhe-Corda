#!/usr/bin/env python3
"""Gera os ícones do projeto Godot com o relógio da identidade v1.4.0.

Fonte: `godot/assets/icone_relogio_simbolo.png` — o relógio de bolso (anel +
ponteiros) recortado da identidade de 2026-12-20. A arte do pato fica só na
splash; o ícone do app é sempre o relógio.

  icon-192.png      launcher legado 192x192 (relógio sobre petróleo #1F3A4D)
  icon-432-fg.png   primeiro plano do adaptivo 432x432 (marca na área segura)
  icon-432-bg.png   fundo do adaptivo 432x432 (petróleo liso)
  icon-432-mono.png silhueta monocromática (temas do Android)

Uso: pip install pillow && python3 scripts/make_godot_icons.py
"""
import pathlib

from PIL import Image

RAIZ = pathlib.Path(__file__).resolve().parent.parent
GODOT = RAIZ / "godot"
SIMBOLO = GODOT / "assets" / "icone_relogio_simbolo.png"

PETROLEO = (31, 58, 77, 255)          # #1F3A4D
MARCA_192 = 152                      # diâmetro do relógio no launcher legado
MARCA_432 = 204                      # diâmetro do relógio na área segura do adaptivo


def marca(tam: int) -> Image.Image:
    """Símbolo do relógio com o conteúdo (bbox) ajustado para `tam` pixels."""
    simb = Image.open(SIMBOLO).convert("RGBA")
    caixa = simb.getbbox()
    simb = simb.crop(caixa)
    return simb.resize((tam, tam), Image.LANCZOS)


def main() -> None:
    # launcher legado: relógio sobre petróleo
    base = Image.new("RGBA", (192, 192), PETROLEO)
    m = marca(MARCA_192)
    base.alpha_composite(m, ((192 - MARCA_192) // 2, (192 - MARCA_192) // 2))
    base.save(GODOT / "icon-192.png")

    # adaptivo: primeiro plano (marca transparente) + fundo liso
    fg = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    m = marca(MARCA_432)
    fg.alpha_composite(m, ((432 - MARCA_432) // 2, (432 - MARCA_432) // 2))
    fg.save(GODOT / "icon-432-fg.png")
    Image.new("RGBA", (432, 432), PETROLEO).save(GODOT / "icon-432-bg.png")

    # monocromático: silhueta branca da marca
    alfa = marca(MARCA_432).split()[3].point(lambda v: 255 if v > 40 else 0)
    mono = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    mono.paste(Image.new("RGBA", (MARCA_432, MARCA_432), (255, 255, 255, 255)),
               ((432 - MARCA_432) // 2, (432 - MARCA_432) // 2), alfa)
    mono.save(GODOT / "icon-432-mono.png")
    print("ícones do Godot gerados ✓ (relógio v1.4.0)")


if __name__ == "__main__":
    main()
