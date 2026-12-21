#!/usr/bin/env python3
"""Gera os ícones do projeto Godot (launcher + adaptivo + monochrome).

Mesma identidade do build web: fundo liso petróleo (#1F3A4D), símbolo do
relógio em latão (#C58A3A), camada monocromática branca.

Uso: pip install pillow && python3 scripts/make_godot_icons.py
"""
import math
import pathlib

from PIL import Image, ImageDraw

RAIZ = pathlib.Path(__file__).resolve().parent.parent
GODOT = RAIZ / "godot"

PETROLEO = (31, 58, 77, 255)
LATIAO = (197, 138, 58, 255)
BRANCO = (255, 255, 255, 255)


def relogio(d: int, cor, fundo=None, raio_anel: float = 0.42,
            esp_anel: float = 0.085) -> Image.Image:
    im = Image.new("RGBA", (d, d), fundo if fundo else (0, 0, 0, 0))
    dr = ImageDraw.Draw(im)
    cx = cy = d / 2
    r = d * raio_anel
    anel = max(2, int(d * esp_anel))
    dr.ellipse([cx - r, cy - r, cx + r, cy + r], outline=cor, width=anel)
    w = max(2, int(d * 0.07))
    for comp, ang in ((r * 0.62, 60), (r * 0.46, -60)):
        a = math.radians(ang)
        dr.line([cx, cy, cx + math.sin(a) * comp, cy - math.cos(a) * comp],
                fill=cor, width=w)
    hub = max(2, int(d * 0.05))
    dr.ellipse([cx - hub, cy - hub, cx + hub, cy + hub], fill=cor)
    return im


def main() -> None:
    # launcher quadrado (fundo liso + símbolo)
    principal = relogio(192, LATIAO, fundo=PETROLEO, raio_anel=0.36, esp_anel=0.075)
    principal.save(GODOT / "icon-192.png")

    # adaptivo: fundo liso
    Image.new("RGBA", (432, 432), PETROLEO).save(GODOT / "icon-432-bg.png")

    # adaptivo: símbolo na área segura (66/108 → 264/432)
    simbolo = relogio(264, LATIAO)
    fg = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    fg.paste(simbolo, ((432 - 264) // 2, (432 - 264) // 2), simbolo)
    fg.save(GODOT / "icon-432-fg.png")

    # monochrome branco p/ temas do sistema
    mono = relogio(264, BRANCO)
    m = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    m.paste(mono, ((432 - 264) // 2, (432 - 264) // 2), mono)
    m.save(GODOT / "icon-432-mono.png")
    print("ícones do Godot gerados ✓")


if __name__ == "__main__":
    main()
