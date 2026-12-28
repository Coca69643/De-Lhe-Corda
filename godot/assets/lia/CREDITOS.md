# Lia — avatar

## Modelo
**Female_Adult_04** — © Microsoft, licenciado sob MIT (ver `ROCKETBOX_LICENSE.txt`).
Fonte: https://github.com/microsoft/Microsoft-Rocketbox
`Assets/Avatars/Adults/Female_Adult_04` (o arquivo de 9.284 triângulos —
Female_Adult_04.fbx — com 9 texturas). "Lia" é o nome interno do jogo.

- Texturas reduzidas para 1024 px (originais 2048) e convertidas para PNG.
- `lia.glb` — corpo completo (Inventário/ícones), 9.284 triângulos.
- `lia_1p.glb` — primeira pessoa, SEM o primitive `f004_opacity` (o mesh das
  cílias, que flutuava na frente da câmera) e SEM `f004_head`, 4.774
  triângulos.
- Conversão FBX → glTF feita com Blender (módulo `bpy`), escalas normalizadas.

## Animações
**Universal Animation Library** (Free) — © Quaternius, CC0 1.0
(ver `ANIMACOES_LICENSE_CC0.txt`). Fonte da cópia em glTF:
https://github.com/J-Ponzo/gltf-universal-animation-library
`glTF/AnimationLibrary_Godot_Standard.gltf` (clipes usados: idle, walk, run
(Jog_Fwd_Loop), jump (Jump_Start), fall (Jump_Loop), land, pick, strike
(Sword_Attack), swim, swim_idle, reamostrados a 30 FPS).

Retarget dos ossos `DEF-*` (rig Rigify/Quaternius) para os `Bip01 *` (3ds Max
Biped) feito em espaço de MUNDO, conjugado pela pose de descanso de cada rig
e convertido de volta ao espaço local sob os pais animados do alvo —

  q_alvo_mundo(t) = q_fonte_mundo(t) · q_fonte_mundo(descanso)⁻¹ · q_alvo_mundo(descanso)
  q_alvo_local(t) = q_alvo_pai_mundo(t)⁻¹ · q_alvo_mundo(t)

— com translações e escalas locais do ALVO presas na pose de descanso (quadril
in-place, sem translação de raiz; comprimentos dos ossos invariantes por
construção). A versão anterior copiava translações/escalas do rig fonte e o
mesh esticava até 4×; o `tools/retarget_animations.py` refaz o bake e o
verificador embutido confere que nenhum osso muda de comprimento.
