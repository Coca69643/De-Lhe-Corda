# 🕰️ Dê-lhe Corda

**Sobrevivência 3D premium, 100% mobile, anos 30 cartunesco.**
Inspirada na fórmula de sobrevivência do *Ark Mobile* — mas com a alma de um
cartoon de borracha dos anos 1930 (estilo Fleischer/Cuphead/Mouse: P.I. for Hire):
tinta pesada, contorno invertido, cenários pintados à mão e uma trilha ragtime
tocada em tempo real.

> **Versões oficiais moram sempre na `main`.** Cada release é um PR desta
> branch de trabalho → `main` → tag `v*` → **APK automático** publicado no
> GitHub Releases (mesmo keystore em todas as versões → instala **por cima**).

---

## O jogo

Uma tempestade **parou o tempo da ilha** — e você é um **relógio de bolso**
náufrago, o último que ainda anda. Sobreviva até reunir as peças do grande
relógio e **dar corda nele** para o meio-dia voltar:

| Sistema | Como funciona |
|---|---|
| 🍗 **Vitais** | Vida, fome, sede e vigor (correr gasta). Dormir de fome machuca. |
| 🌅 **Dia/noite** | Ciclo de 12 min. A noite escurece de verdade — lanterna, fogueiras e postes abrem “buracos” de luz no escuro. |
| 🪓 **Coleta** | Árvores, pedras (ferro/ouro), arbustos, cogumelos do sono, caixotes. Ferramenta certa rende mais. |
| 🔨 **Craft** | 18 receitas em 4 eras (galho → pedra → ferro → ouro). Estações: fogueira e bancada. |
| 🧠 **Engramas** | XP sobe de nível → pontos para desbloquear receitas (estilo Ark). |
| 🏗️ **Construção** | Fogueira (luz/cozinha), bancada, cabana (ponto de retorno). |
| 😴 **Torpor + doma** | Porrete/dardos nocauteiam; alimente a criatura inconsciente com o alimento certo e ela segue você. |
| 🐾 **Fauna** | Peru-Corredor, Capivara, Tatu-Bola, Lobo-Guará (noturno), Jacaré e o **Gato das Meia-Noites** (chefão). |
| 🎯 **Missão** | *Dê-lhe Corda*: 3 peças do relógio, um confronto noturno na praça e a corda final. |
| 💀 **Morte** | Tudo cai numa **mala** onde você morreu — volta e recupere. |
| 💾 **Save** | Autosave local + save manual na cabana. |

**Controles:** joystick à esquerda · arrasto na tela = câmera · botão **ATAQUE**
(colhe e luta) · botão contextual **INTERAGIR** (beber, pegar pista, alimentar…) ·
hotbar de 6 slots (teclas 1–6 no desktop; WASD + espaço/E também funcionam).

---

## Jogar agora

* **Web:** <https://coca69643.github.io/Prototipo-Rubber-Hose/> (GitHub Pages, serve a raiz → `www/`)
* **APK:** [Releases](https://github.com/Coca69643/Prototipo-Rubber-Hose/releases/latest) — `DeLheCorda-v1.2.0-api24.apk` (≈5 MB, API 24+, assinado, instala por cima das versões anteriores)
* Também disponível no branch **`apk`** do repositório (história única, force-push a cada build):
  `git fetch origin apk && git show origin/apk:DeLheCorda-v1.2.0-api24.apk > jogo.apk`

## Rodar localmente (web)

```bash
npm install
npm start            # http://localhost:8080  (servidor estático do www/)
npm test             # testes: dados/inventário/crafting + integração DOM
```

Nada de bundler: ES modules nativos + Three.js versionado em `www/vendor/`
(**100% offline** — sem CDN, sem fontes externas, pronto para WebView).

---

## Gerar o APK

### Automático (recomendado)

O workflow [`.github/workflows/apk.yml`](.github/workflows/apk.yml) roda em:

* **push na `main`** → artefato do APK;
* **tag `v*`** → GitHub Release com o APK anexado;
* **disparo manual** (Actions → APK → Run workflow).

Pipeline: `npm ci` → testes → `cap sync` → keystore `p12→jks` →
`./gradlew assembleRelease` (JDK 21 Temurin) → upload.

O `versionCode` é **monotônico** (`diasDesde1970×1000 + run_number`), então cada
build instala por cima do anterior — desde que assinado com o mesmo keystore,
que é exatamente o caso.

### Local

```bash
npm install
npx cap sync android
bash scripts/sign_convert.sh      # exige keytool (JDK 17+)
cd android && ./gradlew assembleRelease -PversionCode=1000001
# → android/app/build/outputs/apk/release/app-release.apk
```

Requisitos locais: Node 22+, JDK 21, Android SDK (compileSdk 36).

---

## Keystore público (de propósito)

`signing/release.p12` — senha `pato1934`, alias `pato-on` — é **versionado no
repositório** para que:

1. qualquer build (CI ou contribuidor) assine **identicamente**;
2. todas as versões oficiais possam ser **instaladas por cima** umas das outras;
3. o projeto nunca fique “órfão” de assinatura.

> ⚠️ Isso é consciente neste projeto open-game. Se um dia for publicar na Play
> Store, troque por um keystore secreto (mesmo fluxo, só não versione).

Regenerar (não faça sem motivo): `python3 scripts/make_keystore.py`.

---

## Estrutura

```
www/                     # o jogo (webDir do Capacitor)
  index.html             # telas DOM (menu, HUD, dossiê, morte, final)
  css/style.css          # tema 1930s completo
  vendor/                # three.module.js versionado (offline)
  assets/                # fontes woff2 + arte gerada
  js/
    main.js              # boot, loop, save, qualidade automática
    core/                # áudio procedural, input, save, eventos, rng
    art/                 # texturas canvas, materiais toon+ink, personagens, vfx
    world/               # worldgen (biomas/props instanciados) + ciclo dia/noite
    game/                # data (balance puro), player, criaturas, systems
    ui/                  # hud + telas/modais
android/                 # projeto Capacitor/Gradle (versionado)
signing/release.p12      # keystore público
scripts/                 # keystore, ícones, conversão p12→jks
tests/                   # smoke (lógica) + dom (integração jsdom)
.github/workflows/apk.yml
```

### Desempenho mobile (por quê é “premium” de verdade)

* Tudo procedural: **zero assets pesados**, mundo ~11 MB no total;
* `InstancedMesh` para árvores/pedras/arbustos/decoração (poucos draw calls);
* **Sem sombras em tempo real** — sombras-blob estilosas e baratas;
* Pixel-ratio limitado a 1,5 + **escala automática** (auto-ajusta se cair de 40 fps);
* Contorno por “inverted hull” compartilhado, pools de VFX, áudio 100% sintetizado
  (ragtime de dia, music-box de noite, chase na luta).

---

## Fluxo de versões (canônico)

1. Trabalhe numa branch `arena/…`;
2. `npm test` verde;
3. PR → **`main`** (a main é a versão oficial);
4. Tag `v1.0.1` na main → Release + APK automático;
5. Instale por cima no aparelho.

Roadmap: cavalgadas, baús, mais biomas, sons de voz “blablablá” de cartoon,
endless mode e liderboard de recordes.
