# 🕰️ Dê-lhe Corda

> Sobreviva. Dê corda ao tempo.

## O que é

**Dê-lhe Corda** é um jogo de sobrevivência 3D para Android, jogável 100% offline.
Você é um relógio de bolso náufrago numa ilha onde o tempo parou — colete recursos,
fabrique ferramentas, domue criaturas e **dê corda no grande relógio** para o
meio-dia voltar. Grátis e sem anúncios.

## Changelog

### [2.0.1] - 2026-12-22

#### Alterado

- **Splash screen com a arte do jogo** — a imagem de divulgação (o relógio
  de bolso dentro do anel) virou o boot splash do Godot e o ícone da tela
  de lançamento do Android 12+, sobre fundo quase preto.
- **Ícone do launcher novo** — derivado da mesma arte, com camada
  monocromática para os temas do Android.
- **Nome do artefato** — o APK passou a se chamar
  `De-Lhe-Corda-Godot-…` (antes `DeLheCorda-Godot-…`). O nome do app
  continua **Dê-lhe Corda**.

### [2.0.0] - 2026-12-21

#### Alterado

- **Motor novo: Godot 4.8 + Jolt Physics** — o jogo ganha física rígida de
  verdade (pedras empurráveis, colisor de terreno, CCD), gravidade avançada
  (escala por entidade, pulo variável, empuxo na água) e Renderer Mobile
  (Vulkan) com sombras e ciclo dia/noite dinâmico.
- **Máquina de estados hierárquica (HFSM)** para o jogador: chão
  (parado/andar/correr) com sub-máquina, ar (pular/cair), nado e morte —
  transições com entrada/saída limpas e pedidos que sobem a hierarquia.
- **Otimização extrema:** malha low-poly com normais por face, colisor
  trimesh estático (BVH do Jolt), sombra direcional com distância limitada,
  budget de draw calls e build só para arm64.

#### Adicionado

- Ilha procedural determinística (512 m, biomas por altura/declive), praça
  com o **Grande Relógio** (dar corda acelera o tempo até o meio-dia),
  arbustos com frutas, beber água e renascimento.
- HUD completo (barras, mochila, relógio, pausa, morte), menu com a
  identidade JOGO (nome/slogan) e controles de toque (joystick dinâmico).
- Save versionado com migração (`user://partida.json`) e autosave.
- **Testes headless do motor** (HFSM, gerador, save, mundo) + workflow
  `Godot` na CI que roda os testes e exporta o APK arm64 assinado.

### [1.4.0] - 2026-12-20

#### Alterado

- **Nova identidade visual:** paleta única (petróleo, latão, areia, verde-mar e
  ferrugem) e tipografia Barlow Condensed + Nunito Sans embutidas no jogo —
  sem molduras decorativas nem texturas de papel ou grão.
- **Ícone adaptivo novo:** símbolo do relógio dentro da área segura, fundo liso
  e camada monocromática para os temas do Android.

#### Adicionado

- **Catálogo do elenco:** os personagens ganharam dados próprios (nome, lore e
  modelo) em um arquivo só — o save passou a guardar personagem ativo, desbloqueios
  e moedas, com migração automática das partidas da 1.3.x.

### [1.3.1] - 2026-12-20

#### Corrigido

- **Chão embaixo de tudo:** o terreno agora existe do primeiro ao último
  canto da ilha — spawn, píer, vila e torre não flutuam mais no vazio.
- **Nascer de volta no lugar certo:** ao morrer, você renasce na cabana ou
  na praia do spawn — nunca dentro d'água.
- **Construções no terreno nivelado:** fogueira, bancada e cabana só vão
  onde o chão está firme e reto; em terreno irregular o jogo avisa.
- Criaturas e o Gato aparecem onde o mapa manda (biomas e praça), não em
  coordenadas de uma ilha antiga.

### [1.3.0] - 2026-12-20

#### Adicionado

- **Ilha nova a cada caso:** relevo, praias, pântanos, colinas, vila, píer,
  naufrágio e quatro guardiões mudam com a semente do mundo.
- **Caminhos e ruas** ligam a vila aos pontos do mapa; dá pra ir a pé sem virar.
- **Água em volta de tudo:** o píer agora avança sobre o mar de verdade — dá pra
  pescar e olhar o horizonte de cima das tábuas.
- Marcos de missão (toco, caixa submersa) aparecem onde o mundo manda.

#### Alterado

- **O terreno ondula:** praia sobe, colina desce — a câmera nunca mais entra
  debaixo do chão e o personagem acompanha o relevo.
- **Spawn novo:** você acorda na praia mais bonita da ilha, olhando pro píer.

### [1.2.1] - 2026-12-20

Sem mudanças no jogo.

### [1.2.0] - 2026-12-20

#### Adicionado

- Três ritmos de jogo nos Ajustes: **Tranquilo**, **Normal** e **Difícil**.
- Opções de tamanho da **interface** e do **texto** (Normal/Grande), e **mira assistida** nos golpes.
- Tocar direto no mundo interage com o que está perto — sem botão extra.
- Dicas de começo que aparecem na sua primeira ação e somem sozinhas.

#### Alterado

- **O menu cabe em qualquer tela**, do celular minúsculo ao computador, em tela cheia.
- **Joystick flutuante** que nasce onde o dedo toca; botões maiores e mais afastados.
- **Tela mais limpa:** uma ação principal em destaque por vez, avisos curtos e interface que se recolhe em repouso.
- **Texto mais legível:** nada abaixo de 12 px, ícones nas etiquetas e nas notificações.
- **Começo gentil:** fome e sede duram bem mais logo no início.
- **Correr é automático:** firme no joystick que ele acelera, sem botão extra.

#### Corrigido

- A escuridão da noite deixou de depender do ângulo da câmera.
- O botão da mochila não respondia ao toque.

### [1.1.0] - 2026-12-19

#### Adicionado

- Versão para jogar no **navegador**, além do APK.

#### Alterado

- **Novo nome e nova identidade: Dê-lhe Corda** — você agora é um relógio de bolso náufrago, e a missão final é dar corda no grande relógio da ilha.
- Arte nova em alto contraste: tinta preta, papel e âmbar.

#### Corrigido

- Travamento na abertura do jogo em alguns aparelhos.

### [1.0.0] - 2026-12-19

#### Adicionado

- O jogo completo de sobrevivência 3D: **vitais** (vida, fome, sede, vigor), **dia e noite** com escuro de verdade, **coleta**, **fabricação** com engramas, **construção**, **torpor e doma** de criaturas, **fauna da ilha** com chefão noturno, a **missão principal** para salvar o tempo da ilha, **morte com mala** para recuperar o que caiu e **salvamento automático**.

## Como baixar

1. Baixe o APK mais recente na página de **[Releases](https://github.com/Coca69643/De-Lhe-Corda/releases)**:
   - `De-Lhe-Corda-Godot-…-api28.apk` — **motor novo (recomendado)**, requer Android 9+;
   - `DeLheCorda-…-api24.apk` — build web legado, Android 7+.
2. Ao abrir, o Android pede permissão para instalar apps **dessa fonte** (Arquivos ou Navegador): toque em **permitir** — a pergunta aparece uma vez.
3. Toque em **Instalar**.
4. Instala **por cima da versão anterior**, com seu progresso intacto. Para atualizar, baixe a versão nova e instale do mesmo jeito.
