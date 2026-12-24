#!/usr/bin/env python3
"""Gera godot/assets/mundo a partir dos assets CC0 (ver CREDITOS.md lá).

Uso: python3 tools/assets_mundo.py <pasta_dos_originais> <cli.js do gltfpack>
Requer numpy, pillow, scipy. Determinístico (semente fixa).
Os originais têm milhões de triângulos; aqui cada modelo fica com ≤ 5000:
troncos e rochas passam pelo gltfpack e a copa vira cartões de folhas
posicionados onde estavam as folhas do modelo original.
"""
import json
import os
import struct
import subprocess
import sys
import tempfile

import numpy as np
from PIL import Image
from scipy import ndimage

ORIG, GLTFPACK = sys.argv[1], sys.argv[2]
SAIDA = os.path.join(os.path.dirname(__file__), "..", "godot", "assets", "mundo")
LIMITE = 5000
rng = np.random.default_rng(2100)
TIPOS = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16,
         5125: np.uint32, 5126: np.float32}
NCOMP = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


# ── glTF ──────────────────────────────────────────────────────────
def abrir(caminho):
    dados = open(caminho, "rb").read()
    if dados[:4] == b"glTF":
        n = struct.unpack_from("<I", dados, 12)[0]
        g = json.loads(dados[20:20 + n])
        bufs = [dados[20 + n + 8:]]
    else:
        g = json.loads(dados)
        pasta = os.path.dirname(caminho)
        bufs = [open(os.path.join(pasta, b["uri"]), "rb").read() for b in g["buffers"]]
    return g, bufs


def ler(g, bufs, i):
    a = g["accessors"][i]
    v = g["bufferViews"][a["bufferView"]]
    tipo = TIPOS[a["componentType"]]
    nc = NCOMP[a["type"]]
    inicio = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    passo = v.get("byteStride", 0) or nc * tipo().itemsize
    bruto = np.frombuffer(bufs[v["buffer"]], np.uint8, passo * (a["count"] - 1) + nc * tipo().itemsize, inicio)
    if passo == nc * tipo().itemsize:
        arr = np.frombuffer(bruto.tobytes(), tipo).reshape(a["count"], nc)
    else:
        arr = np.stack([np.frombuffer(bruto[k * passo:k * passo + nc * tipo().itemsize].tobytes(), tipo)
                        for k in range(a["count"])])
    if a.get("normalized"):
        arr = arr.astype(np.float32) / np.iinfo(tipo).max
    return arr


def matriz(no):
    if "matrix" in no:
        return np.array(no["matrix"], np.float64).reshape(4, 4).T
    m = np.eye(4)
    x, y, z, w = no.get("rotation", [0, 0, 0, 1])
    r = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                  [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                  [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
    m[:3, :3] = r @ np.diag(no.get("scale", [1, 1, 1]))
    m[:3, 3] = no.get("translation", [0, 0, 0])
    return m


def primitivas(caminho, material=None):
    """Lista de (pos, normal, uv, indices) no espaço do modelo."""
    g, bufs = abrir(caminho)
    saida = []

    def visitar(i, pai):
        no = g["nodes"][i]
        m = pai @ matriz(no)
        if "mesh" in no:
            for p in g["meshes"][no["mesh"]]["primitives"]:
                nome = g["materials"][p["material"]]["name"] if "material" in p else ""
                if material is not None and nome != material:
                    continue
                at = p["attributes"]
                pos = ler(g, bufs, at["POSITION"]).astype(np.float64)
                nor = ler(g, bufs, at["NORMAL"]).astype(np.float64)
                uv = ler(g, bufs, at["TEXCOORD_0"]).astype(np.float64)
                idx = ler(g, bufs, p["indices"]).astype(np.int64).ravel()
                pos = pos @ m[:3, :3].T + m[:3, 3]
                nor = nor @ np.linalg.inv(m[:3, :3])
                nor /= np.linalg.norm(nor, axis=1, keepdims=True) + 1e-12
                saida.append((pos, nor, uv, idx))
        for f in no.get("children", []):
            visitar(f, m)

    for i in g["scenes"][g.get("scene", 0)].get("nodes", []):
        visitar(i, np.eye(4))
    return saida


def juntar(partes):
    pos, nor, uv, idx, base = [], [], [], [], 0
    for p, n, u, i in partes:  # noqa
        pos.append(p)
        nor.append(n)
        uv.append(u)
        idx.append(i + base)
        base += len(p)
    return (np.concatenate(pos), np.concatenate(nor), np.concatenate(uv), np.concatenate(idx))


def gravar_glb(caminho, pos, nor, uv, idx, cor=None, nome="m"):
    blocos, vistas, acessores, desloc = [], [], [], 0

    def add(arr, tipo, comp, alvo, extra=None):
        nonlocal desloc
        b = arr.tobytes()
        b += b"\0" * (-len(b) % 4)
        vistas.append({"buffer": 0, "byteOffset": desloc, "byteLength": arr.nbytes, "target": alvo})
        a = {"bufferView": len(vistas) - 1, "componentType": comp, "count": len(arr), "type": tipo}
        a.update(extra or {})
        acessores.append(a)
        blocos.append(b)
        desloc += len(b)
        return len(acessores) - 1

    p32 = pos.astype(np.float32)
    atr = {"POSITION": add(p32, "VEC3", 5126, 34962,
                           {"min": p32.min(0).tolist(), "max": p32.max(0).tolist()}),
           "NORMAL": add(nor.astype(np.float32), "VEC3", 5126, 34962),
           "TEXCOORD_0": add(uv.astype(np.float32), "VEC2", 5126, 34962)}
    if cor is not None:
        atr["COLOR_0"] = add(cor.astype(np.float32), "VEC4", 5126, 34962)
    ind = add(idx.astype(np.uint32).reshape(-1, 1), "SCALAR", 5125, 34963)
    g = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}],
         "nodes": [{"mesh": 0, "name": nome}],
         "meshes": [{"name": nome, "primitives": [{"attributes": atr, "indices": ind}]}],
         "buffers": [{"byteLength": desloc}], "bufferViews": vistas, "accessors": acessores}
    j = json.dumps(g, separators=(",", ":")).encode()
    j += b" " * (-len(j) % 4)
    corpo = b"".join(blocos)
    with open(caminho, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(j) + 8 + len(corpo)))
        f.write(struct.pack("<I4s", len(j), b"JSON") + j)
        f.write(struct.pack("<I4s", len(corpo), b"BIN\0") + corpo)


def simplificar(malha, alvo):
    """gltfpack até caber em `alvo` triângulos (solda por posição antes)."""
    pos, nor, uv, idx = malha
    total = len(idx) // 3
    if total <= alvo:
        return malha
    with tempfile.TemporaryDirectory() as t:
        ent, sai = os.path.join(t, "e.glb"), os.path.join(t, "s.glb")
        gravar_glb(ent, pos, nor, uv, idx)
        razao = alvo / total
        for tentativa in range(8):
            extra = ["-sa"] + (["-sp"] if tentativa > 2 else [])
            subprocess.run(["node", GLTFPACK, "-i", ent, "-o", sai, "-noq", "-kv",
                            "-si", "%.6f" % razao, "-se", "1"] + extra,
                           check=True, stdout=subprocess.DEVNULL)
            partes = primitivas(sai)
            if not partes:          # sumiu tudo: razão pequena demais
                razao *= 1.6
                continue
            r = juntar(partes)
            if len(r[3]) // 3 <= alvo:
                return r
            razao *= 0.75
    raise SystemExit("gltfpack não chegou a %d (parou em %d)" % (alvo, len(r[3]) // 3))


# ── texturas ──────────────────────────────────────────────────────
def jpg(origem, nome, lado, ganho=1.0, cinza=0.0):
    im = Image.open(os.path.join(ORIG, origem)).convert("RGB").resize((lado, lado), Image.LANCZOS)
    if cinza:
        im = Image.blend(im, im.convert("L").convert("RGB"), cinza)
    if ganho != 1.0:
        im = im.point(lambda v: min(255, int(v * ganho)))
    im.save(os.path.join(SAIDA, nome), quality=90)


def recortar(origem, area=None, abre=1):
    """Atlas sobre fundo preto → RGBA."""
    im = np.array(Image.open(os.path.join(ORIG, origem)).convert("RGB"))
    if area:
        im = im[area[1]:area[3], area[0]:area[2]]
    a = ndimage.binary_opening(im.max(axis=2) > 22, iterations=abre)
    return np.dstack([im, (a * 255).astype(np.uint8)])


def sangrar(rgba):
    """Espalha a cor das folhas pelo transparente (evita borda preta nos mipmaps)."""
    vazio = rgba[:, :, 3] < 128
    _, (iy, ix) = ndimage.distance_transform_edt(vazio, return_indices=True)
    saida = rgba.copy()
    saida[:, :, :3] = rgba[iy, ix, :3]
    return saida


def folhas_soltas(rgba, minimo=1500, cheio=0.0):
    rotulos, n = ndimage.label(rgba[:, :, 3] > 0)
    saida = []
    for i, fatia in enumerate(ndimage.find_objects(rotulos)):
        m = rotulos[fatia] == i + 1
        if m.sum() >= minimo and m.mean() >= cheio:
            f = rgba[fatia].copy()
            f[:, :, 3] = m * 255
            saida.append(Image.fromarray(f, "RGBA"))
    return saida


def ramo(folhas, lado=512, n=46, frutos=0):
    """Um cartão = um maço de folhas (e frutos) dentro de um disco."""
    im = Image.new("RGBA", (lado, lado), (0, 0, 0, 0))
    for k in range(n):
        f = folhas[rng.integers(len(folhas))]
        ang = rng.uniform(0, 2 * np.pi)
        raio = np.sqrt(rng.uniform()) * lado * 0.34
        comp = lado * rng.uniform(0.2, 0.28)
        e = comp / max(f.size)
        g = f.resize((max(1, int(f.width * e)), max(1, int(f.height * e))), Image.LANCZOS)
        g = g.rotate(np.degrees(-ang) - 90 + rng.uniform(-40, 40), expand=True, resample=Image.BICUBIC)
        luz = 0.72 + 0.35 * k / n
        g = Image.merge("RGBA", [c.point(lambda v: min(255, int(v * luz))) for c in g.split()[:3]]
                        + [g.split()[3]])
        x = int(lado / 2 + np.cos(ang) * raio - g.width / 2)
        y = int(lado / 2 + np.sin(ang) * raio - g.height / 2)
        im.alpha_composite(g, (max(0, min(x, lado - g.width)), max(0, min(y, lado - g.height))))
    a = np.array(im)
    yy, xx = np.mgrid[0:lado, 0:lado]
    for _ in range(frutos):
        ang, raio = rng.uniform(0, 2 * np.pi), np.sqrt(rng.uniform()) * lado * 0.3
        cx, cy, r = lado / 2 + np.cos(ang) * raio, lado / 2 + np.sin(ang) * raio, lado * 0.016
        for _ in range(4):          # cachinho
            bx, by = cx + rng.uniform(-1.8, 1.8) * r, cy + rng.uniform(-1.8, 1.8) * r
            m = np.hypot((xx - bx) / (r * 0.8), (yy - by) / (r * 1.15)) <= 1
            a[m, :3] = np.array([128, 24, 46]) * rng.uniform(0.75, 1.15)
            a[m, 3] = 255
    a[:, :, 3] = (a[:, :, 3] > 110) * 255
    return Image.fromarray(sangrar(a), "RGBA")


# ── geometria de cartões ──────────────────────────────────────────
def grupos(pontos, k):
    centros = pontos[rng.choice(len(pontos), k, replace=False)].copy()
    for _ in range(8):
        d = ((pontos[:, None, :] - centros[None, :, :]) ** 2).sum(2) if len(pontos) * k < 4e6 else None
        if d is None:
            dono = np.concatenate([((b[:, None, :] - centros[None]) ** 2).sum(2).argmin(1)
                                   for b in np.array_split(pontos, 20)])
        else:
            dono = d.argmin(1)
        for i in range(k):
            sel = pontos[dono == i]
            if len(sel):
                centros[i] = sel.mean(0)
    return centros


def cartoes(centros, lado, miolo):
    """Quadrados texturizados; a normal aponta para fora da copa (luz suave)."""
    pos, nor, uv, idx = [], [], [], []
    for i, c in enumerate(centros):
        fora = c - miolo
        fora /= np.linalg.norm(fora) + 1e-9
        face = fora * 0.5 + rng.normal(size=3)
        face /= np.linalg.norm(face)
        u = np.cross(face, [0, 1, 0] if abs(face[1]) < 0.9 else [1, 0, 0])
        u /= np.linalg.norm(u)
        v = np.cross(face, u)
        g = rng.uniform(0, 2 * np.pi)
        u, v = u * np.cos(g) + v * np.sin(g), v * np.cos(g) - u * np.sin(g)
        s = lado * rng.uniform(0.8, 1.2) / 2
        n = fora * 0.8 + np.array([0, 0.5, 0])
        n /= np.linalg.norm(n)
        for du, dv in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            pos.append(c + (u * du + v * dv) * s)
            nor.append(n)
            uv.append(((du + 1) / 2, (dv + 1) / 2))
        idx += [i * 4, i * 4 + 1, i * 4 + 2, i * 4, i * 4 + 2, i * 4 + 3]
    return (np.array(pos), np.array(nor), np.array(uv), np.array(idx))


def salvar_modelo(nome, malha, folha=False):
    pos, nor, uv, idx = malha
    tris = len(idx) // 3
    assert tris <= LIMITE, "%s com %d triângulos" % (nome, tris)
    cor = None
    if folha is not False:
        cor = np.zeros((len(pos), 4))
        cor[:, 0] = folha          # 1 = folha, 0 = casca
        cor[:, 1] = np.clip(pos[:, 1] / max(pos[:, 1].max(), 1e-6), 0, 1)   # balanço
        cor[:, 3] = 1
    gravar_glb(os.path.join(SAIDA, nome + ".glb"), pos, nor, uv, idx, cor, nome)
    print("%-18s %5d triângulos" % (nome, tris))


def tronco_cartoes(altura):
    pos, nor, uv, idx = [], [], [], []
    for k in range(2):
        u = np.array([1.0, 0, 0] if k == 0 else [0, 0, 1.0]) * 0.17
        base = len(pos)
        for du, dv in ((-1, 0), (1, 0), (1, 1), (-1, 1)):
            pos.append(u * du + [0, dv * altura, 0])
            nor.append([0, 0, 1] if k == 0 else [1, 0, 0])
            uv.append(((du + 1) / 2, (1 - dv) * 3))
        idx += [base, base + 1, base + 2, base, base + 2, base + 3]
    return (np.array(pos), np.array(nor, float), np.array(uv, float), np.array(idx))


def arvore(nome, modelo, mat_tronco, mat_folhas, lods):
    base = os.path.join(ORIG, modelo, "1k", modelo + "_1k.gltf")
    tronco = juntar(primitivas(base, mat_tronco))
    pf = juntar(primitivas(base, mat_folhas))[0]
    pontos = pf[rng.choice(len(pf), 12000, replace=False)]
    miolo = pontos.mean(0)
    for lod, (t_tronco, n_cartoes, lado) in enumerate(lods):
        # de longe o tronco são dois cartões cruzados com a casca
        t = tronco_cartoes(miolo[1]) if t_tronco == 0 else simplificar(tronco, t_tronco)
        c = cartoes(grupos(pontos, n_cartoes), lado, miolo)
        junto = juntar([t, c])
        marca = np.concatenate([np.zeros(len(t[0])), np.ones(len(c[0]))])
        salvar_modelo("%s_lod%d" % (nome, lod), junto, marca)


def modelo_simples(nome, modelo, lods):
    malha = juntar(primitivas(os.path.join(ORIG, modelo, "1k", modelo + "_1k.gltf")))
    for lod, alvo in enumerate(lods):
        salvar_modelo("%s_lod%d" % (nome, lod), simplificar(malha, alvo))


def moita(nome, n, lado, raio, altura):
    d = rng.normal(size=(n, 3))
    d /= np.linalg.norm(d, axis=1, keepdims=True)
    d *= np.cbrt(rng.uniform(0.2, 1.0, (n, 1)))
    centros = d * [raio, altura / 2, raio] + [0, altura / 2 + 0.05, 0]
    c = cartoes(centros, lado, np.array([0, altura * 0.3, 0]))
    salvar_modelo(nome, c, np.ones(len(c[0])))


def tufo(nome):
    """Capim: três cartões cruzados com um tufo renderizado do atlas."""
    pos, nor, uv, idx = [], [], [], []
    for k in range(3):
        a = k * np.pi / 3
        u = np.array([np.cos(a), 0, np.sin(a)]) * 0.45
        base = len(pos)
        for du, dv in ((-1, 0), (1, 0), (1, 1), (-1, 1)):
            pos.append(u * du + [0, dv * 0.55 - 0.03, 0])
            nor.append([0, 1, 0])
            uv.append(((du + 1) / 2, 1 - dv))
        idx += [base, base + 1, base + 2, base, base + 2, base + 3]
    m = (np.array(pos), np.array(nor, float), np.array(uv, float), np.array(idx))
    salvar_modelo(nome, m, np.ones(len(pos)))


def main():
    os.makedirs(SAIDA, exist_ok=True)

    for n in ("sand", "grass", "forest", "mud", "rock"):
        ganho, cinza = {"rock": (0.8, 0.6), "forest": (0.72, 0.15),
                        "sand": (1.18, 0.0)}.get(n, (1.0, 0.0))
        jpg("tex/%s_d.jpg" % n, "chao_%s_d.jpg" % n, 1024, ganho, cinza)
        jpg("tex/%s_n.jpg" % n, "chao_%s_n.jpg" % n, 512)

    # árvores
    t1 = "island_tree_01/1k/textures/island_tree_01"
    t2 = "tree_small_02/1k/textures/tree_small_02"
    jpg(t1 + "_diff_1k.jpg", "arvore_a_casca_d.jpg", 512, 1.15)
    jpg(t1 + "_nor_gl_1k.jpg", "arvore_a_casca_n.jpg", 512)
    jpg(t2 + "_diff_1k.jpg", "arvore_b_casca_d.jpg", 512)
    jpg(t2 + "_nor_gl_1k.jpg", "arvore_b_casca_n.jpg", 512)
    folhas_a = folhas_soltas(recortar(t1 + "_leaves_diff_1k.jpg"))
    folhas_b = folhas_soltas(recortar(t2 + "_leaves_diff_1k.jpg", (0, 0, 660, 1024), 9), 900, 0.45)
    print("folhas recortadas:", len(folhas_a), len(folhas_b))
    ramo(folhas_a).save(os.path.join(SAIDA, "arvore_a_folhas.png"), optimize=True)
    ramo(folhas_b).save(os.path.join(SAIDA, "arvore_b_folhas.png"), optimize=True)
    ramo(folhas_b, 256, 40, 16).save(os.path.join(SAIDA, "arbusto_frutos.png"), optimize=True)
    arvore("arvore_a", "island_tree_01", "island_tree_01", "island_tree_01_leaves",
           [(2400, 650, 0.85), (260, 110, 1.6), (0, 30, 2.6)])
    arvore("arvore_b", "tree_small_02", "tree_small_02_trunk", "tree_small_02_leaves",
           [(2400, 600, 0.75), (260, 100, 1.45), (0, 28, 2.3)])

    moita("moita", 70, 0.55, 0.75, 1.1)
    moita("moita_frutos", 80, 0.5, 0.65, 1.05)

    # capim: recorte dos tufos prontos no pé do atlas
    atlas = recortar("grass_medium_01/1k/textures/grass_medium_01_diff_1k.jpg", (0, 760, 860, 1024))
    pedacos = sorted(folhas_soltas(atlas, 1200), key=lambda i: -i.width * i.height)
    p = pedacos[0]
    print("tufos:", [i.size for i in pedacos[:6]])
    Image.fromarray(sangrar(np.array(p.resize((256, 160), Image.LANCZOS))), "RGBA").save(
        os.path.join(SAIDA, "capim.png"), optimize=True)
    tufo("capim")

    for nome, modelo, lods in (
            ("rocha_a", "namaqualand_boulder_02", [3000, 600]),
            ("rocha_b", "rock_07", [1500, 220]),
            ("tronco_caido", "dead_tree_trunk", [1500, 250])):
        modelo_simples(nome, modelo, lods)
        t = "%s/1k/textures/%s" % (modelo, modelo)
        lado = 512 if nome != "rocha_a" else 1024
        jpg(t + "_diff_1k.jpg", nome + "_d.jpg", lado)
        jpg(t + "_nor_gl_1k.jpg", nome + "_n.jpg", 512)


main()
