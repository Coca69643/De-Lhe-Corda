# Lia — avatar

## Modelo
**Female_Adult_04** — © Microsoft, licenciado sob MIT (ver `ROCKETBOX_LICENSE.txt`).
Fonte: https://github.com/microsoft/Microsoft-Rocketbox
`Assets/Avatars/Adults/Female_Adult_04` (o arquivo de 9.284 triângulos —
Female_Adult_04.fbx — com 9 texturas). "Lia" é o nome interno do jogo.

- Texturas reduzidas para 1024 px (originais 2048) e convertidas para PNG.
- `lia.glb` — corpo completo (Inventário/ícones), 9.284 triângulos.
- `lia_1p.glb` — primeira pessoa, sem as faces do material `f004_head`
  (o corte no jogo também oculta a cabeça por segurança), 5.876 triângulos.
- Conversão FBX → glTF feita com Blender (módulo `bpy`), escalas normalizadas.

## Animações
**Universal Animation Library** (Free) — © Quaternius, CC0 1.0
(ver `ANIMACOES_LICENSE_CC0.txt`). Fonte da cópia em glTF:
https://github.com/J-Ponzo/gltf-universal-animation-library
`glTF/AnimationLibrary_Godot_Standard.gltf` (apenas os clipes usados: idle,
walk, run, pick, strike, swim, swim_idle, fall, land, jump).

Retarget dos ossos `DEF-*` (rig Rigify/Quaternius) para os `Bip01 *` (3ds Max
Biped) feito em espaço de mundo, relativo à pose de descanso, com o quadril
in-place (sem translação de raiz).
