#!/usr/bin/env python3
"""Gera os ícones Android (mipmaps + adaptive) a partir de www/assets/art/icon-512.png.

Uso: pip install pillow && python3 scripts/make_icons.py
"""
import pathlib
from PIL import Image

RAIZ = pathlib.Path(__file__).resolve().parent.parent
FONTE = RAIZ / "www" / "assets" / "art" / "icon-512.png"
RES = RAIZ / "android" / "app" / "src" / "main" / "res"

# densities: nome → tamanho do ícone comum
ICONS = {
    "mipmap-mdpi": 48, "mipmap-hdpi": 72, "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144, "mipmap-xxxhdpi": 192,
}
# adaptive foreground (baseline 108)
FOREG = {
    "mipmap-mdpi": 108, "mipmap-hdpi": 162, "mipmap-xhdpi": 216,
    "mipmap-xxhdpi": 324, "mipmap-xxxhdpi": 432,
}
ESCALA_SAFE = 0.74  # cabe no círculo seguro do adaptive icon

def main() -> None:
    base = Image.open(FONTE).convert("RGBA")
    for pasta, size in ICONS.items():
        destino = RES / pasta
        destino.mkdir(parents=True, exist_ok=True)
        red = base.resize((size, size), Image.LANCZOS)
        red.save(destino / "ic_launcher.png")
        red.save(destino / "ic_launcher_round.png")

    for pasta, size in FOREG.items():
        destino = RES / pasta
        destino.mkdir(parents=True, exist_ok=True)
        canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        inner = int(size * ESCALA_SAFE)
        red = base.resize((inner, inner), Image.LANCZOS)
        off = (size - inner) // 2
        canvas.paste(red, (off, off), red)
        canvas.save(destino / "ic_launcher_foreground.png")

    # fundo do adaptive icon na cor do papel do jogo
    bg = RES / "values" / "ic_launcher_background.xml"
    bg.write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
        '    <color name="ic_launcher_background">#EFE3C8</color>\n</resources>\n',
        encoding="utf-8",
    )
    print("ícones gerados em", RES)

if __name__ == "__main__":
    main()
