#!/usr/bin/env python3
"""Gera o boot splash e a textura da abertura do Tidestruck.

Splash tipográfico (o pedido: texto escrito, fade in/out, não genérico):
sem logo de imagem — a marca é composta por tipografia sobre fundo quase
negro com um brilho quente atrás do letreiro, como metal facetado ao luar.

Composição (1920x1080):
  "DUCK DREAM"  — DejaVu Serif Bold, caixa alta, tracking largo, ouro
                  facetado em 8 bandas verticais (o eco low-poly do selo)
  filete duplo   — duas réguas finas ladeando a palavra de baixo
  "STUDIO"       — mesma família, menor, tracking ainda mais largo

Saídas:
  godot/assets/splash.png       — RGB, fundo #0A0A0C (casa com boot_splash)
  godot/assets/splash_texto.png — RGBA, só a marca (alpha), para o fade
                                  da cena de abertura (abertura.gd)

Uso: pip install pillow numpy && python3 scripts/make_splash.py
"""
import pathlib

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

RAIZ = pathlib.Path(__file__).resolve().parent.parent
GODOT = RAIZ / "godot"
A_FONTE = "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf"

FUNDO = (10, 10, 12)             # #0A0A0C — igual ao boot_splash/bg_color
LARG, ALT = 1920, 1080
Y_CENTRO_OPTICO = 536            # centro ótico do bloco (não o geométrico)

# rampa do ouro facetado (topo -> base)
PARADAS = [
    (0.00, (255, 247, 214)),
    (0.12, (250, 226, 146)),
    (0.30, (233, 190,  95)),
    (0.48, (201, 154,  68)),
    (0.66, (138,  90,  34)),
    (0.78, ( 89,  55,  26)),     # fratura central do chanfro
    (0.88, (122,  78,  31)),
    (1.00, (168, 123,  60)),
]
BANDAS = 8


def rampa(t: np.ndarray) -> np.ndarray:
    """Interpola a rampa, quantizada em BANDAS (degraus de metal)."""
    t_q = np.floor(np.clip(t, 0.0, 1.0) * BANDAS) / BANDAS + 0.5 / BANDAS
    xs = np.array([p[0] for p in PARADAS])
    out = np.empty(t_q.shape + (3,), np.float64)
    for i, canal in enumerate(range(3)):
        ys = np.array([p[1][i] for p in PARADAS], np.float64)
        out[..., i] = np.interp(t_q, xs, ys)
    return out


def desenha_tracking(draw, xy_centro, texto, fonte, tracking_px, fill):
    """Desenha o texto com tracking manual, centrado em xy_centro[0]."""
    larguras = [draw.textlength(ch, font=fonte) for ch in texto]
    total = sum(larguras) + tracking_px * (len(texto) - 1)
    x = xy_centro[0] - total / 2
    y = xy_centro[1]
    for ch, larg in zip(texto, larguras):
        draw.text((x, y), ch, font=fonte, fill=fill)
        x += larg + tracking_px
    return total


def linha_regua(x0, x1, y, alfa_corte):
    """Régua fina com pontas esmaecidas (alpha linear de fora p/ dentro)."""
    if x1 - x0 < 8:
        return None
    xs = np.arange(x0, x1)
    meio = (x0 + x1) / 2
    dist = np.abs(xs - meio) / max(1.0, (x1 - x0) / 2)
    a = (1.0 - dist**1.6) * alfa_corte
    linha = np.zeros((3, x1 - x0, 4), np.uint8)
    linha[:, :, 0] = 221
    linha[:, :, 1] = 183
    linha[:, :, 2] = 99
    linha[:, :, 3] = np.clip(a * 255, 0, 255).astype(np.uint8)
    return linha


def mede_tracking(draw, texto, fonte, tracking_px):
    return sum(draw.textlength(ch, font=fonte) for ch in texto) + tracking_px * (len(texto) - 1)


def monta_marca():
    """Devolve a marca (RGBA) no tamanho do canvas e o fundo transparente."""
    ssaa = 2
    W, H = LARG * ssaa, ALT * ssaa
    fundo = Image.new("RGBA", (W, H), (0, 0, 0, 0))

    # ── tamanhos com ajuste de largura (nada encosta nas bordas) ─────
    scratch = Image.new("L", (8, 8))
    d = ImageDraw.Draw(scratch)
    size_marca = 206
    while size_marca > 40:
        f = ImageFont.truetype(A_FONTE, size_marca)
        larg = mede_tracking(d, "DUCK DREAM", f, size_marca * 0.215)
        if larg <= 1700:
            break
        size_marca -= 2
    size_studio = 66
    while size_studio > 20:
        f = ImageFont.truetype(A_FONTE, size_studio)
        larg = mede_tracking(d, "STUDIO", f, size_studio * 0.60)
        if larg <= 760:
            break
        size_studio -= 1

    fonte_marca = ImageFont.truetype(A_FONTE, size_marca * ssaa)
    fonte_studio = ImageFont.truetype(A_FONTE, size_studio * ssaa)
    track_marca = int(size_marca * 0.215 * ssaa)
    track_studio = int(size_studio * 0.60 * ssaa)

    medida = ImageDraw.Draw(fundo)
    bbox_m = medida.textbbox((0, 0), "DUCK DREAM", font=fonte_marca)
    alt_marca = bbox_m[3] - bbox_m[1]
    bbox_s = medida.textbbox((0, 0), "STUDIO", font=fonte_studio)
    alt_studio = bbox_s[3] - bbox_s[1]

    Y0 = Y_CENTRO_OPTICO * ssaa
    # métricas texto→máscara: textbbox diz onde a tinta cai vs. a origem
    topo_marca = Y0 - (alt_marca // 2) - int(30 * ssaa) - bbox_m[1]
    base_marca = topo_marca + bbox_m[1] + alt_marca

    def mask_text(fonte, tracking, texto, y_origem):
        m = Image.new("L", (W, H), 0)
        dm = ImageDraw.Draw(m)
        desenha_tracking(dm, (W / 2, y_origem), texto, fonte, tracking, 255)
        return m

    m_marca = mask_text(fonte_marca, track_marca, "DUCK DREAM", topo_marca)
    gap_s = int(size_studio * 1.02 * ssaa)
    topo_studio = base_marca + gap_s - bbox_s[1]
    m_studio = mask_text(fonte_studio, track_studio, "STUDIO", topo_studio)

    def chiseled(mask, multiplicador=1.0):
        """Preenche a máscara com o ouro facetado (8 degraus verticais)."""
        arr = np.asarray(mask, np.float32) / 255.0
        ys, _ = np.where(arr > 0)
        y_min, y_max = int(ys.min()), int(ys.max())
        t = np.clip((np.arange(H, dtype=np.float32)[:, None] - y_min)
                    / max(1, y_max - y_min), 0.0, 1.0)
        ouro = rampa(np.broadcast_to(t, (H, W))) * multiplicador
        return np.dstack([np.clip(ouro, 0, 255).astype(np.uint8),
                          (arr * 255).astype(np.uint8)])

    uniao = np.clip(np.asarray(m_marca, np.float32)
                    + np.asarray(m_studio, np.float32), 0, 255)
    uniao_img = Image.fromarray(uniao.astype(np.uint8), "L")

    # 1 · brilho ambiente dourado atrás da marca
    halo = uniao_img.filter(ImageFilter.GaussianBlur(int(48 * ssaa)))
    halo_cor = Image.new("RGBA", (W, H), (226, 178, 92, 0))
    halo_cor.putalpha(halo.point(lambda v: int(v * 0.26)))

    # 2 · sombra projetada
    sh = uniao_img.filter(ImageFilter.GaussianBlur(int(10 * ssaa)))
    sh_cor = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sh_cor.putalpha(sh.point(lambda v: int(v * 0.62)))
    arr_sh = np.asarray(sh_cor)
    off = int(10 * ssaa)
    arr_sh = np.roll(arr_sh, off, axis=0)
    arr_sh[:off] = 0
    sombra_img = Image.fromarray(arr_sh, "RGBA")

    # 3 · a "costura" escura 3 px abaixo — o canto inferior do chanfro
    costura = Image.new("RGBA", (W, H), (18, 10, 5, 235))
    costura.putalpha(uniao_img)
    arr_co = np.asarray(costura)
    off = int(3 * ssaa)
    arr_co = np.roll(arr_co, off, axis=0)
    arr_co[:off, :, 3] = 0
    costura = Image.fromarray(arr_co, "RGBA")

    ouro_marca = Image.fromarray(chiseled(m_marca, 1.00), "RGBA")
    ouro_studio = Image.fromarray(chiseled(m_studio, 0.86), "RGBA")

    marca = Image.alpha_composite(fundo, halo_cor)
    marca = Image.alpha_composite(marca, sombra_img)
    marca = Image.alpha_composite(marca, costura)
    marca = Image.alpha_composite(marca, ouro_studio)
    marca = Image.alpha_composite(marca, ouro_marca)

    # 4 · filete duplo ladeando STUDIO (medido de verdade, não estimado)
    md = ImageDraw.Draw(marca)
    studio_w = mede_tracking(md, "STUDIO", fonte_studio, track_studio)
    y_regua = topo_studio + bbox_s[1] + alt_studio // 2 - int(1 * ssaa)
    gap = studio_w / 2 + int(40 * ssaa)
    comp = int(258 * ssaa)
    for x_de, x_ate in ((int(W / 2 - gap - comp), int(W / 2 - gap)),
                        (int(W / 2 + gap), int(W / 2 + gap + comp))):
        faixa = linha_regua(x_de, x_ate, y_regua, 0.9)
        if faixa is not None:
            marca.alpha_composite(Image.fromarray(faixa, "RGBA"), (x_de, y_regua))

    marca = marca.resize((LARG, ALT), Image.LANCZOS)
    return marca


def monta_fundo():
    """Fundo quase negro com brilho quente atrás do letreiro + vinheta."""
    y, x = np.mgrid[0:ALT, 0:LARG].astype(np.float32)
    cx, cy = LARG / 2, ALT * 0.56
    dist = np.sqrt(((x - cx) / (LARG * 0.62)) ** 2 + ((y - cy) / (ALT * 0.62)) ** 2)
    brilho = np.clip(1.0 - dist, 0.0, 1.0) ** 2.1
    base = np.array(FUNDO, np.float32)
    # halo quente bem sutil (areia/brasa apagada, não amarelo chapado)
    halo = np.array([26.0, 20.0, 12.5], np.float32)
    cor = base[None, None, :] + (halo[None, None, :] - base[None, None, :]) * brilho[..., None]
    # vinheta dos cantos
    dist_c = np.sqrt(((x - LARG / 2) / (LARG * 0.72)) ** 2 + ((y - ALT / 2) / (ALT * 0.72)) ** 2)
    cor *= (1.0 - 0.16 * np.clip(dist_c - 0.55, 0.0, 1.0) ** 1.6)[..., None]
    # grão fino anti-banding
    rng = np.random.default_rng(20261222)
    cor += rng.normal(0.0, 1.35, size=cor.shape[:2])[..., None]
    return Image.fromarray(np.clip(cor, 0, 255).astype(np.uint8), "RGB")


def main() -> None:
    marca = monta_marca()
    fundo = monta_fundo().convert("RGBA")
    boot = Image.alpha_composite(fundo, marca).convert("RGB")
    boot.save(GODOT / "assets" / "splash.png", optimize=True)
    marca.save(GODOT / "assets" / "splash_texto.png", optimize=True)
    print("splash.png (boot) e splash_texto.png (fade da abertura) gerados ✓")


if __name__ == "__main__":
    main()
