# 🏝️ Tidestruck

> Ninguém vem. Sobreviva.

## O que é

**Tidestruck** é um jogo de sobrevivência 3D em primeira pessoa para Android,
feito em Godot 4.8 (física Jolt) e jogável 100% offline. Você acorda numa
praia sem ninguém: beba do rio, coma o que a ilha dá, derrube árvores, acenda
fogueira, monte abrigo e enfrente a chuva, o frio e o lobo. Cada seed gera
uma ilha diferente. Grátis e sem anúncios.

> ℹ️ **Mudou de nome:** *Ilhada* agora é **Tidestruck**. O `appId`
> (`com.coca.patoesonho`) continua o mesmo, mas a **assinatura do APK
> mudou** — desinstale antes de atualizar (veja "Como baixar").

## Changelog

### [2.3.0] "Tidestruck" - 2026-12-28

#### Mudança de nome

- **Tidestruck** — novo nome, novo ícone (a Lia e a ilha), abertura
  tipográfica **Duck Dream Studio** (fade in e fade out), menu com a ilha
  ao fundo.

#### Adicionado

- **Abertura "Duck Dream Studio"** — marca tipográfica dourada (fade in,
  sustentação e fade out) na primeira tela; toque/clique pula a espera;
  gerada por `scripts/make_splash.py` (o selo original da Duck Dream
  Studio é preservado em `godot/assets/logo.png`, mas não é mais exibido).
- **Ferramentas** criáveis: **machado** (derruba árvores), **lança** e
  **vara de pesca** (pesque no rio) — a bancada **CRIAR** abre pela mochila.
- **Árvore cai** com o golpe: vira 3 toras de **madeira** que boiam na água.
- **Fogueira**: luz, calor, cozinha carne e peixe crus.
- **Abrigo**: telhado de toras — protege da chuva e do frio.
- **Chuva e frio**: medidor de **CALOR** no HUD; a noite e a chuva gelam;
  a hipotermia mata.
- **O lobo**: ronda, fareja, caça e morde; ferido, recua; a carne alimenta.
- **Comida**: carne e peixe, crus ou assados na fogueira.
- **Mochila pesada**: acima de 10 kg o passo fica lento; acima de 14 kg, sem correr.
- **Save v4**: madeira, carnes, peixes, ferramentas e árvores derrubadas
  migram sem perder o progresso.

#### Corrigido

- **Primeira pessoa**: o corpo não flutua mais na altura da cintura — os
  pés ficam no chão e os olhos na altura certa.
- **Animações**: retarget refeito do zero; os ossos não esticam mais em
  nenhuma animação (andar, nadar, apanhar, golpear…).
- **Menu** com a ilha ao fundo e botões com ícones; **USAR** só aparece
  quando há ação ao alcance (um botão por alvo).
- **Configurações e mochila** não clipam em telas pequenas; os painéis rolam.

#### Alterado

- **Baixa qualidade** mais leve (0,5× de resolução, vista curta, sem capim
  longe) rumo a **30 FPS** em aparelhos fracos; a meta de FPS é 30.
- **CI de assinatura**: a release assina só com os secrets do repositório
  (`KEYSTORE_BASE64` / `KEYSTORE_PASSWORD`, alias `tidestruck`); sem os
  secrets a build **falha** — nunca há chave de fallback.

### [2.2.0] "Ilhada" - 2026-12-24

#### Mudança de nome

- **Ilhada** — "Ninguém vem. Sobreviva." Nome novo em tudo (APK, rótulo,
  menu, README, CI). Fora o relógio da identidade; ícones novos sem texto.

#### Corrigido

- **Pedras assentadas** pelo ponto mais baixo da caixa girada (antes pelo
  centro), sem frestas e com colisão convexa; capim com o declive real.
- **Splash** com o logo completo em no máximo 55% da altura.

### [2.1.0] "Mundo" - 2026-12-22

#### Alterado

- Mundo refeito: ilha gerada pela seed (praia, mata, rochas e rio), em chunks
  montados numa thread, com modelos e texturas PBR CC0 (ver
  `godot/assets/mundo/CREDITOS.md`).
- Primeira pessoa. Água com ondas, sombras e noite com luar.
- MultiMesh com níveis de detalhe, visibility range e occlusion culling; a
  pausa mostra FPS, triângulos e chamadas de desenho.
- APK só `arm64-v8a`.
- Saves antigos mantêm mochila e medidores; a posição volta para a praia.

#### Removido

- O Grande Relógio, a história da corda e as pedras empurráveis.

### [2.0.4] "Fluidez" - 2026-12-22

#### Corrigido

- **Energia recarrega** andando e mais rápido parado; CORRER apaga quando não dá.
- **Pulo no toque** — segurar PULAR dá o pulo alto, como no teclado.
- **Voltar do Android** abre a pausa; o jogo salva ao ir para segundo plano.
- **Toques de 48 dp reais**, textos maiores e respeito ao notch.

#### Alterado

- Interpolação de física, com a câmera seguindo a posição interpolada.
- Vegetação em MultiMesh, terreno em blocos, céu atualizado 4x por segundo.
- Qualidade Baixa/Média/Alta (automática na 1ª vez) e opção de mostrar FPS.
- APK passa a incluir `armeabi-v7a`.

### [2.0.3] "Chão" - 2026-12-22

#### Corrigido

- **O chão aparece e segura** — os triângulos do terreno estavam virados para
  baixo e o colisor não tinha corpo físico. As cores também saíam desbotadas.
- **Save antigo enterrado** — o jogador volta à superfície; a mesma proteção
  vale em jogo para o jogador e as pedras.
- **Pedras paradas** até serem empurradas, sem rolar até o mar.
- **Praça e Grande Relógio** sobre chão aplainado.
- **Relógio das horas** não cobre mais o botão de pausa.

### [2.0.2] - 2026-12-22

#### Corrigido

- **Menu e controles de toque do tamanho da tela** — o menu e a camada de toque
  (joystick e botões) agora se ancoram de verdade no viewport: o joystick não
  some mais e os botões ficam dentro da tela.
- **Hotbar embaixo e no centro** — a mochila deixava de aparecer acima da tela,
  agora fica centralizada na base e **não move mais o joystick** quando tocada.
- **Toque de verdade nos botões** — `emulate_mouse_from_touch` ligado; a hotbar
  trata o toque e o mouse emulado como um só evento (sem usar o item duas vezes).
- **Botão e tela "Sobre" removidos** — o rodapé do menu mostra só a versão.

#### Alterado

- **Splash com o logo original** — o selo inteiro (anel, pato e nome), sobre
  fundo liso `#0A0A0C`, sem bordas borradas. Na splash do Android 12+, só o
  pato (sem texto), dentro do círculo de 192 dp.
- **Ícone de volta ao relógio** da identidade de 2026-12-20, em todas as
  camadas (launcher, adaptativo e monocromático). O pato fica só na splash.
- **Nome do APK** — `De-Lhe-Corda-v2.0.2.apk`.
- **Só Godot na `main`** — o build web (Capacitor/`www`), os testes web e o
  workflow `apk.yml` saíram de cena (o refúgio é a tag `v1.4.0`); quem cria a
  Release e anexa o APK é o workflow `Godot`.

### [2.0.1] - 2026-12-22

#### Alterado

- **Splash screen com a arte do jogo** — a imagem de divulgação (o relógio de
  bolso dentro do anel) virou o boot splash do Godot e o ícone da tela de
  lançamento do Android 12+, sobre fundo quase preto.
- **Ícone do launcher novo** — derivado da mesma arte, com camada
  monocromática para os temas do Android.
- **Nome do artefato** — o APK passou a se chamar `De-Lhe-Corda-Godot-…`
  (antes `DeLheCorda-Godot-…`). O nome do app continua **Dê-lhe Corda**.

### [2.0.0] - 2026-12-21

#### Alterado

- **Motor novo: Godot 4.8 + Jolt Physics** — física rígida de verdade (pedras
  empurráveis, colisor de terreno, CCD), gravidade avançada (escala por
  entidade, pulo variável, empuxo na água) e Renderer Mobile (Vulkan) com
  sombras e ciclo dia/noite dinâmico.
- **Máquina de estados hierárquica (HFSM)** para o jogador: chão
  (parado/andar/correr) com sub-máquina, ar (pular/cair), nado e morte —
  transições com entrada/saída limpas e pedidos que sobem a hierarquia.
- **Otimização extrema:** malha low-poly com normais por face, colisor
  trimesh estático (BVH do Jolt), sombra direcional com distância limitada,
  budget de draw calls e build só para arm64.

#### Adicionado

- Ilha procedural determinística (512 m, biomas por altura/declive), praça com
  o **Grande Relógio** (dar corda acelera o tempo até o meio-dia), arbustos com
  frutas, beber água e renascimento.
- HUD completo (barras, mochila, relógio, pausa, morte), menu com a identidade
  do jogo (nome/slogan) e controles de toque (joystick dinâmico).
- Save versionado com migração (`user://partida.json`) e autosave.
- **Testes headless do motor** (HFSM, gerador, save, mundo, layout) + workflow
  `Godot` na CI que roda os testes e exporta o APK arm64 assinado.

### Versão legada (web)

A versão de navegador/Capacitor da 1.4.0 continua disponível na tag
[`v1.4.0`](https://github.com/Coca69643/De-Lhe-Corda/releases/tag/v1.4.0)
(`DeLheCorda-v1.4.0-api24.apk`). A `main` é só Godot.

## Como baixar

1. Baixe o APK mais recente na página de **[Releases](https://github.com/Coca69643/Tidestruck/releases)**:
   `Tidestruck-v2.3.0.apk` — motor Godot, requer Android 9+.
2. **A assinatura mudou no v2.3.0**: desinstale antes a versão anterior
   (*Ilhada* ou *Dê-lhe Corda*) — a atualização por cima é recusada pelo
   Android. O save local é perdido na desinstalação.
3. Ao abrir, o Android pede permissão para instalar apps **dessa fonte**
   (Arquivos ou Navegador): toque em **permitir** — a pergunta aparece uma vez.
4. Toque em **Instalar**.
