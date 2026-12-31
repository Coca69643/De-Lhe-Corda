#!/usr/bin/env python3
"""Deriva o ícone monocromático (temas do Android) do primeiro plano novo.

Os mestres `icon-192.png`, `icon-432-bg.png`, `icon-432-fg.png` e a folha
`icone-tidestruck.png` são arte oficial (Tidestruck) e ficam em `godot/`
como estão — este script NÃO os recria nem os altera. Só regenera
`icon-432-mono.png` a partir de `godot/icon-432-fg.png`:

  python3 scripts/make_godot_icons.py
"""
import pathlib

from PIL import Image

RAIZ = pathlib.Path(__file__).resolve().parent.parent
GODOT = RAIZ / "godot"


def main() -> None:
    fg = Image.open(GODOT / "icon-432-fg.png").convert("RGBA")
    alfa = fg.split()[3].point(lambda v: 255 if v > 40 else 0)
    mono = Image.new("RGBA", fg.size, (0, 0, 0, 0))
    mono.paste(Image.new("RGBA", fg.size, (255, 255, 255, 255)), (0, 0), alfa)
    mono.save(GODOT / "icon-432-mono.png")
    print("icon-432-mono.png regenerado ✓")


if __name__ == "__main__":
    main()
