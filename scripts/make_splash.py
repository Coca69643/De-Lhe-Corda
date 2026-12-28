#!/usr/bin/env python3
"""Gera o boot splash e o ícone da splash do Android 12+ do Tidestruck.

Fonte: `godot/assets/logo_orig.png` — o logo anexado (o selo circular do
estúdio: anel, o pato e o nome). O anexo original tem a base coberta por uma
faixa cinza (artefato); aqui o selo é reconstruído inteiro e apoiado sobre um
fundo liso #0A0A0C, sem bordas borradas.

Saídas:
  godot/assets/splash.png       — boot splash 1920x1080 (fundo liso + selo)
  godot/assets/splash_icon.png  — 288x288, o pato sem texto dentro de um
                                  círculo de 192 dp (máscara do Android 12+)

Uso: pip install pillow numpy && python3 scripts/make_splash.py
"""
import pathlib

import numpy as np
from PIL import Image

RAIZ = pathlib.Path(__file__).resolve().parent.parent
GODOT = RAIZ / "godot"
ORIG = GODOT / "assets" / "logo_orig.png"

FUNDO = (10, 10, 12, 255)        # #0A0A0C
CENTRO = (739.7, 738.5)          # centro do selo (anel)
RAIO = 739.4                     # raio do anel
ESPESA = 22.0                    # espessura do anel
INTERIOR = (9, 9, 11)            # fundo dentro do selo
TELA_SPLASH = (1920, 1080)
TELA_ICON = 288                  # dp
CIRCULO_ICON = 192               # dp


def diagnosticos(a: np.ndarray) -> tuple:
    """Cor do anel e máscara de artefato (cinza) da imagem original."""
    h, w, _ = a.shape
    y, x = np.mgrid[0:h, 0:w]
    dist = np.sqrt((x - CENTRO[0]) ** 2 + (y - CENTRO[1]) ** 2)
    cinza = ((np.abs(a[:, :, 0] - 128) < 8)
             & (np.abs(a[:, :, 1] - 128) < 8)
             & (np.abs(a[:, :, 2] - 128) < 8))
    anel = (dist >= RAIO - ESPESA) & (dist <= RAIO + 2.0) & ~cinza
    cor = tuple(int(v) for v in np.median(a[anel], axis=0)) if anel.any() else (197, 138, 58)
    return dist, cinza, cor


def reconstrói_selo(a: np.ndarray) -> Image.Image:
    """Selo circular completo (o que a faixa cinza tapava é reconstruído)."""
    h, w, _ = a.shape
    dist, cinza, cor_anel = diagnosticos(a)
    rgb = a.copy()
    # onde era artefato cinza volta o fundo do selo
    rgb[cinza] = INTERIOR
    # anel inteiro (a parte visível mantém a cor original, a tapada é desenhada)
    anel = (dist >= RAIO - ESPESA) & (dist <= RAIO)
    rgb[anel] = cor_anel
    alpha = np.where(dist <= RAIO, 255, 0).astype(np.uint8)
    rgba = np.dstack([rgb, alpha])
    return Image.fromarray(rgba, "RGBA")


def _componentes_grandes(mask: np.ndarray, f: int = 4, minimo: int = 120) -> np.ndarray:
    """Mantém só os pedaços grandes da máscara (o pato), soltando arcos do anel."""
    h, w = mask.shape
    grade = mask[: h // f * f, : w // f * f].reshape(h // f, f, w // f, f).any(axis=(1, 3))
    hh, ww = grade.shape
    lab = np.zeros((hh, ww), np.int32)
    tamanho: dict = {}
    atual = 0
    for i in range(hh):
        for j in range(ww):
            if not grade[i, j] or lab[i, j]:
                continue
            atual += 1
            pilha = [(i, j)]
            lab[i, j] = atual
            while pilha:
                yy, xx = pilha.pop()
                for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    ny, nx = yy + dy, xx + dx
                    if 0 <= ny < hh and 0 <= nx < ww and grade[ny, nx] and not lab[ny, nx]:
                        lab[ny, nx] = atual
                        pilha.append((ny, nx))
            tamanho[atual] = int((lab == atual).sum())
    keep = np.isin(lab, [c for c, n in tamanho.items() if n >= minimo])
    saida = np.zeros_like(mask)
    saida[: h // f * f, : w // f * f] = np.repeat(np.repeat(keep, f, 0), f, 1)
    return saida


def main() -> None:
    bruto = Image.open(ORIG).convert("RGB")
    a = np.asarray(bruto).astype(np.uint8)
    selo = reconstrói_selo(a)

    # selo inteiro num quadrado (o anel nasce cortado 2 px no topo do anexo)
    selo = selo.crop((0, 0, 1478, 1478))
    selo.save(GODOT / "assets" / "logo.png")

    # ── boot splash: fundo liso + selo inteiro centralizado ──────────
    tela = Image.new("RGBA", TELA_SPLASH, FUNDO)
    disp_h = TELA_SPLASH[1] * 0.55      # o logo ocupa no máximo 55% da altura
    disp_w = TELA_SPLASH[0] * 0.80
    escala = min(disp_w / selo.width, disp_h / selo.height)
    novo = (max(1, round(selo.width * escala)), max(1, round(selo.height * escala)))
    selo_sp = selo.resize(novo, Image.LANCZOS)
    tela.alpha_composite(selo_sp, ((TELA_SPLASH[0] - novo[0]) // 2,
                                   (TELA_SPLASH[1] - novo[1]) // 2))
    tela.convert("RGB").save(GODOT / "assets" / "splash.png")

    # ── ícone Android 12+: o pato, sem texto, dentro do círculo ──────
    dist, cinza, _ = diagnosticos(a)
    y, x = np.mgrid[0:a.shape[0], 0:a.shape[1]]
    pato = ((x - CENTRO[0]) ** 2 + (y - CENTRO[1]) ** 2) < (RAIO - ESPESA - 14) ** 2
    pato &= y < 1085                       # corta o nome do estúdio
    pato &= (a[:, :, 0] > 60) & (a[:, :, 0] > a[:, :, 2] + 20)
    pato = _componentes_grandes(pato)      # solta arcos do anel soltos
    ys, xs = np.where(pato)
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    recorte = selo.crop((x0, y0, x1, y1))
    # o recorte é o bbox; a máscara é que separa o pato do anel
    recorte.putalpha(Image.fromarray((pato[y0:y1, x0:x1] * 255).astype(np.uint8), "L"))

    # cabe inteiro dentro do círculo de 192 dp (a diagonal do recorte ≤ o diâmetro)
    escala = (CIRCULO_ICON - 8) / float(np.hypot(recorte.width, recorte.height))
    tam = (max(1, round(recorte.width * escala)), max(1, round(recorte.height * escala)))
    pato_img = recorte.resize(tam, Image.LANCZOS)

    icone = Image.new("RGBA", (TELA_ICON, TELA_ICON), (0, 0, 0, 0))
    icone.alpha_composite(pato_img, ((TELA_ICON - tam[0]) // 2, (TELA_ICON - tam[1]) // 2))
    # máscara do círculo de 192 dp (o sistema também recorta, mas garante)
    yy, xx = np.mgrid[0:TELA_ICON, 0:TELA_ICON]
    fora = (xx - TELA_ICON / 2) ** 2 + (yy - TELA_ICON / 2) ** 2 > (CIRCULO_ICON / 2) ** 2
    arr = np.array(icone)
    arr[fora, 3] = 0
    Image.fromarray(arr, "RGBA").save(GODOT / "assets" / "splash_icon.png")

    print(f"selo {selo.size} · pato {recorte.size} → ícone {tam}")
    print("splash e splash_icon gerados ✓")


if __name__ == "__main__":
    main()
