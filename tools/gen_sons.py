#!/usr/bin/env python3
"""Gera os efeitos sonoros do jogo (síntese de ruído, tudo CC0 nosso).

Uso: pip install numpy && python3 tools/gen_sons.py [pasta_saida]
Mono 16 bits, 22050 Hz. Saída: godot/assets/audio/*.wav
"""
import sys
import wave
import numpy as np

SR = 22050
DESTINO = sys.argv[1] if len(sys.argv) > 1 else "godot/assets/audio"


def _salvar(nome: str, x: np.ndarray) -> None:
    x = np.clip(x, -1.0, 1.0)
    pcm = (x * 32767.0).astype("<i2")
    with wave.open(f"{DESTINO}/{nome}.wav", "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    print("sons ok:", nome)


def _ruido(dur: float, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    return rng.standard_normal(int(SR * dur)).astype(np.float32)


def _passsaixa(x: np.ndarray, corte: float) -> np.ndarray:
    espectro = np.fft.rfft(x)
    freqs = np.fft.rfftfreq(len(x), 1.0 / SR)
    espectro[freqs > corte] = 0.0
    return np.fft.irfft(espectro, len(x)).astype(np.float32)


def _passaalta(x: np.ndarray, corte: float) -> np.ndarray:
    return x - _passsaixa(x, corte)


def _involucro(n: int, ataque: float, decaimento: float) -> np.ndarray:
    t = np.arange(n, dtype=np.float32) / SR
    env = np.exp(-t * decaimento)
    if ataque > 0.0:
        a = max(1, int(ataque * SR))
        env[:a] *= np.linspace(0.0, 1.0, a)
    return env


def _normalizar(x: np.ndarray, pico: float = 0.89) -> np.ndarray:
    m = np.max(np.abs(x))
    return x * (pico / m) if m > 0.0 else x


def passo(nome: str, grave: float, sementinha: int) -> None:
    """Passo: estalo filtrado; grave = frequência central aproximada."""
    x = _ruido(0.16, sementinha)
    # corpo do passo: ruído filtrado + "estalo" grave
    filtro = _passsaixa(x, 500.0 + grave) - _passsaixa(x, max(60.0, grave * 0.35))
    filtro = _normalizar(filtro, 0.8) * _involucro(len(x), 0.004, 34.0)
    estalo = np.sin(2 * np.pi * (42.0 + grave * 0.08) * np.arange(len(x)) / SR).astype(np.float32)
    y = filtro + 0.65 * _involucro(len(x), 0.002, 55.0) * estalo
    _salvar(nome, _normalizar(y))


def vento() -> None:
    n = int(SR * 9.0)
    rng = np.random.default_rng(20251224)
    branco = rng.standard_normal(n).astype(np.float32)
    marrom = np.cumsum(branco) * 0.02          # ruído marrom
    marrom = marrom - np.mean(marrom)
    grave = _passsaixa(marrom, 320.0)
    lfo = 0.55 + 0.30 * np.sin(2 * np.pi * 0.11 * np.arange(n) / SR) \
        + 0.15 * np.sin(2 * np.pi * 0.031 * np.arange(n) / SR + 1.7)
    _salvar("vento", _normalizar(grave * lfo, 0.62))


def mar() -> None:
    n = int(SR * 12.0)
    rng = np.random.default_rng(20251225)
    branco = rng.standard_normal(n).astype(np.float32)
    # ondulação dupla: um swell de 11 s + um de 17 s, fora de fase
    swell = 0.62 + 0.38 * np.sin(2 * np.pi * 0.091 * np.arange(n) / SR + 0.6) \
        + 0.20 * np.sin(2 * np.pi * 0.061 * np.arange(n) / SR + 2.9)
    swell = np.clip(swell, 0.12, 1.0)
    corpo = _passsaixa(branco, 700.0) * swell
    espumas = _passaalta(_passsaixa(branco, 2400.0), 700.0) * np.clip(swell - 0.45, 0, None) * 1.6
    _salvar("mar", _normalizar(corpo + espumas, 0.7))


def _senoidal(freq0: float, freq1: float, dur: float, dec: float) -> np.ndarray:
    t = np.arange(int(SR * dur), dtype=np.float32) / SR
    fase = 2 * np.pi * (freq0 * t + (freq1 - freq0) * t * t / (2 * dur))
    return np.sin(fase).astype(np.float32) * _involucro(len(t), 0.005, dec)


def impacto() -> None:
    n = int(SR * 0.45)
    t = np.arange(n, dtype=np.float32) / SR
    baque = np.sin(2 * np.pi * 52.0 * t) * np.exp(-t * 9.0)
    clique = _passaalta(_ruido(0.45, 77), 900.0) * _involucro(n, 0.001, 38.0)
    _salvar("impacto", _normalizar(baque + 0.5 * clique, 0.9))


def mordida() -> None:
    x = _passaalta(_ruido(0.09, 88), 500.0) * _involucro(int(SR * 0.09), 0.001, 60.0)
    _salvar("mordida", _normalizar(x, 0.8))


def sorvo() -> None:
    a = _senoidal(660.0, 240.0, 0.28, 7.0) * 0.8
    b = _senoidal(520.0, 190.0, 0.16, 9.0) * 0.4
    y = np.zeros(max(len(a), len(b)), dtype=np.float32)
    y[:len(a)] += a
    y[:len(b)] += b
    _salvar("sorvo", _normalizar(y * _involucro(len(y), 0.02, 3.0), 0.75))


def pegar() -> None:
    a = _senoidal(760.0, 320.0, 0.09, 16.0)
    b = _senoidal(1500.0, 800.0, 0.05, 22.0)
    y = np.zeros(max(len(a), len(b)), dtype=np.float32)
    y[:len(a)] += a
    y[:len(b)] += 0.3 * b
    _salvar("pegar", _normalizar(y, 0.7))


def golpe() -> None:
    n = int(SR * 0.16)
    faixa = _passsaixa(_passaalta(_ruido(0.16, 99), 300.0), 1600.0)
    # varre a banda para cima → sensação de coronhada
    varrido = faixa * (0.4 + 0.6 * np.linspace(0.0, 1.0, n))
    _salvar("golpe", _normalizar(varrido * _involucro(n, 0.004, 12.0), 0.8))


def clique() -> None:
    n = int(SR * 0.03)
    y = np.sign(np.sin(2 * np.pi * 2100.0 * np.arange(n) / SR)).astype(np.float32)
    _salvar("clique", _normalizar(y * _involucro(n, 0.001, 220.0), 0.5))


def morte() -> None:
    n = int(SR * 1.4)
    t = np.arange(n, dtype=np.float32) / SR
    y = np.sin(2 * np.pi * 58.0 * t) * np.exp(-t * 2.6) + 0.4 * np.sin(2 * np.pi * 29.0 * t) * np.exp(-t * 2.2)
    _salvar("morte", _normalizar(y, 0.85))


def main() -> None:
    import os
    os.makedirs(DESTINO, exist_ok=True)
    passo("passo_grama", 260.0, 11)
    passo("passo_areia", 320.0, 12)
    passo("passo_rocha", 700.0, 13)
    passo("passo_lama", 150.0, 14)
    vento()
    mar()
    impacto()
    mordida()
    sorvo()
    pegar()
    golpe()
    clique()
    morte()


if __name__ == "__main__":
    main()


def chuva() -> None:
    # chuva: chiado de alta frequência constante + pingos esparsos
    n = int(SR * 8.0)
    rng = np.random.default_rng(20251228)
    branco = rng.standard_normal(n).astype(np.float32)
    corpo = _passaalta(_passsaixa(branco, 3200.0), 400.0) * 0.5
    pingos = np.zeros(n, dtype=np.float32)
    for _ in range(int(8.0 * 9.0)):              # ~9 pingos por segundo
        t0 = rng.integers(0, n - 600)
        pingo = _senoidal(rng.uniform(1100.0, 2600.0), 700.0, 0.045, 55.0)
        pingos[t0:t0 + len(pingo)] += pingo * rng.uniform(0.1, 0.32)
    _salvar("chuva", _normalizar(corpo + pingos, 0.55))


chuva()
