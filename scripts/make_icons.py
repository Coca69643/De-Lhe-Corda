#!/usr/bin/env python3
"""Gera os ícones Android (mipmaps + adaptive + monochrome).

Identidade v1.4.0: fundo liso petróleo (#1F3A4D), símbolo do relógio em
latão (#C58A3A) com54 dp na tela adaptiva de108 dp (dentro da área segura
de 66×66) e camada <monochrome> branca para os temas do sistema.

Uso: pip install pillow && python3 scripts/make_icons.py
"""
import pathlib
from PIL import Image, ImageDraw

RAIZ = pathlib.Path(__file__).resolve().parent.parent
ARTE = RAIZ / "www" / "assets" / "art"
FONTE = ARTE / "icon-512.png"          # ícone completo (fundo + símbolo)
SIMB = ARTE / "icon-simbolo.png"       # só o símbolo, transparente
RES = RAIZ / "android" / "app" / "src" / "main" / "res"

PETROLEO = (31, 58, 77, 255)           # #1F3A4D — fundo liso
LATIAO = (197, 138, 58, 255)           # #C58A3A — relógio

# densities: nome → tamanho do ícone comum
ICONS = {
    "mipmap-mdpi": 48, "mipmap-hdpi": 72, "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144, "mipmap-xxhdpi": 144, "mipmap-xxxhdpi": 192,
}
# adaptive: baseline108 dp → densidades
FOREG = {
    "mipmap-mdpi": 108, "mipmap-hdpi": 162, "mipmap-xhdpi": 216,
    "mipmap-xxhdpi": 324, "mipmap-xxxhdpi": 432,
}
# símbolo do relógio:54 dp na tela de108 dp (48–66 dp · área segura66)
ESCALA_SIMB = 54 / 108


def desenhar_relogio(d: int, cor) -> Image.Image:
    """Relógio de ponteiros minimalista centralizado num canvas d×d."""
    im = Image.new("RGBA", (d, d), (0, 0, 0, 0))
    dr = ImageDraw.Draw(im)
    cx = cy = d / 2
    r = d * 0.47
    anel = max(2, int(d * 0.085))
    dr.ellipse([cx - r, cy - r, cx + r, cy + r], outline=cor, width=anel)
    # ponteiros (10:10): minuto p/ as2, hora p/ as10
    branco = cor
    w = max(2, int(d * 0.07))
    rmin, rhora = r * 0.64, r * 0.46
    import math
    for comp, ang in ((rmin, 60), (rhora, -60)):
        a = math.radians(ang)
        x = cx + math.sin(a) * comp
        y = cy - math.cos(a) * comp
        dr.line([cx, cy, x, y], fill=branco, width=w)
    hub = max(2, int(d * 0.05))
    dr.ellipse([cx - hub, cy - hub, cx + hub, cy + hub], fill=branco)
    return im


def main() -> None:
    ARTE.mkdir(parents=True, exist_ok=True)
    # fonte: ícone completo (fundo liso + símbolo) e símbolo isolado
    base = Image.new("RGBA", (512, 512), PETROLEO)
    simbolo = desenhar_relogio(512, LATIAO)
    base.alpha_composite(simbolo)
    base.save(FONTE)
    simbolo.save(SIMB)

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
        inner = int(size * ESCALA_SIMB)
        red = simbolo.resize((inner, inner), Image.LANCZOS)
        off = (size - inner) // 2
        canvas.paste(red, (off, off), red)
        canvas.save(destino / "ic_launcher_foreground.png")

    # fundo do adaptive: liso, petróleo da paleta
    bg = RES / "values" / "ic_launcher_background.xml"
    bg.write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
        '    <color name="ic_launcher_background">#1F3A4D</color>\n</resources>\n',
        encoding="utf-8",
    )

    # camada <monochrome> (vetor branco p/ temas do sistema)
    mono = RES / "drawable" / "ic_launcher_monochrome.xml"
    mono.parent.mkdir(parents=True, exist_ok=True)
    mono.write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<vector xmlns:android="http://schemas.android.com/apk/res/android"\n'
        '    android:width="108dp" android:height="108dp"\n'
        '    android:viewportWidth="108" android:viewportHeight="108">\n'
        '    <path android:fillColor="#FFFFFFFF" android:fillType="evenOdd"\n'
        '        android:pathData="M27,54 a27,27 0 1,0 54,0 a27,27 0 1,0 -54,0'
        ' M32.5,54 a21.5,21.5 0 1,1 43,0 a21.5,21.5 0 1,1 -43,0"/>\n'
        '    <path android:strokeColor="#FFFFFFFF" android:strokeWidth="5"\n'
        '        android:strokeLineCap="round" android:fillColor="#00000000"\n'
        '        android:pathData="M54,54 L54,37 M54,54 L41.5,46.5"/>\n'
        '</vector>\n',
        encoding="utf-8",
    )
    print("ícones gerados ✓ (mipmaps + adaptive + monochrome)")


if __name__ == "__main__":
    main()
