// ═══════════════════════════════════════════════════════
// DÊ-LHE CORDA — orquestrador
// boot → menu → jogo → morte/final · loop, save, qualidade
// ═══════════════════════════════════════════════════════

import * as THREE from '../vendor/three.module.js';
import { CFG, VERSAO, JOGO } from './game/data.js';
import { bus } from './core/events.js';
import { Audio } from './core/audio.js';
import { Input } from './core/input.js';
import { Config, salvarPartida, carregarPartida, temPartida } from './core/save.js';
import { World } from './world/worldgen.js';
import { Ciclo } from './world/daynight.js';
import { VFX } from './art/vfx.js';
import { Jogo } from './game/systems.js';
import { Criaturas } from './game/creatures.js';
import { Jogador } from './game/player.js';
import { HUD } from './ui/hud.js';
import { Screens } from './ui/screens.js';

const $ = (id) => document.getElementById(id);

export const App = {
  estado: 'loading',   // loading | menu | jogo | morte | final
  uiAberta: false,
  renderer: null, scene: null, camera: null,
  seed: 12345,
  escala: 1, _fpsMedia: 60, _fpsCont: 0, _fpsTmp: 0,
  _saveTmp: 0, _ghost: null, _ghostRot: 0,
  _noiteAntes: false, _musicaAtual: 'off',
  tempoJogo: 0,

  // ───────────────── BOOT ─────────────────
  async boot() {
    const fase = (p, txt) => {
      $('barra-progresso-fill').style.width = p + '%';
      $('loading-fase').textContent = txt;
    };

    fase(8, 'Carregando as fontes…');
    try {
      await Promise.all([
        document.fonts.load('24px "Barlow Condensed"'),
        document.fonts.load('16px "Barlow Condensed"'),
        document.fonts.load('16px "Nunito Sans"'),
        document.fonts.ready,
      ]);
    } catch (e) { /* segue com fallback */ }

    fase(20, 'Ligando o projetor…');
    this.initRenderer();

    fase(38, 'Pintando o cenário…');
    this.gerarMundo(this.seed);

    fase(60, 'Erguendo os personagens…');
    Config.carregar();
    Audio.setVol(Config.dados.som / 100, Config.dados.musica / 100);
    Jogo.init();
    Jogo._pos = () => ({ x: Jogador.x, z: Jogador.z });
    Jogo._criaturaPerto = (x, z) => Criaturas.criaturaPerto(x, z);
    Criaturas.init(this.scene);
    Jogador.init(this.scene, this.camera);
    VFX.init(this.scene);

    window.__mundo = { App: this, World, Jogador, Jogo, THREE };

    fase(78, 'Afinando a banda…');
    HUD.init();
    Screens.init();
    Input.init($('palco3d').querySelector('canvas') || this.renderer.domElement);
    this.wire();

    fase(94, 'Dando corda nos engrenagens…');
    await new Promise(r => setTimeout(r, 350));
    fase(100, 'Pronto!');
    await new Promise(r => setTimeout(r, 300));

    $('tela-loading').classList.add('oculta');
    // identidade: nome/slogan do JOGO na UI (loading, menu, sobre)
    document.title = JOGO.nome;
    const nome = JOGO.nome.toUpperCase();
    const corte = nome.lastIndexOf(' ');
    const l1 = $('menu-nome-1');
    if (l1) {
      l1.textContent = nome.slice(0, corte);
      $('menu-nome-2').textContent = nome.slice(corte + 1);
    }
    const ld = $('loading-nome');
    if (ld) ld.textContent = nome;
    const sg = $('sobre-slogan');
    if (sg) sg.textContent = JOGO.slogan;

    this.estado = 'menu';
    $('tela-menu').classList.remove('oculta');
    Audio.setMusic('menu');   // inicia após o primeiro gesto (init nos botões)
    Screens.onNovo = () => this.novoJogo();
    Screens.onContinuar = () => this.continuarJogo();
    Screens.onSairMenu = () => this.irMenu();

    // loop
    this._last = performance.now();
    requestAnimationFrame((t) => this.loop(t));
  },

  initRenderer() {
    const renderer = new THREE.WebGLRenderer({ antialias: false, powerPreference: 'high-performance', alpha: false });
    renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 1.5));
    renderer.setSize(window.innerWidth, window.innerHeight);
    renderer.setClearColor(0x0d0b06);
    renderer.outputColorSpace = THREE.SRGBColorSpace;
    $('palco3d').appendChild(renderer.domElement);
    this.renderer = renderer;

    this.scene = new THREE.Scene();
    this.scene.fog = new THREE.Fog(0xd8cfa8, 130, 330);

    this.camera = new THREE.PerspectiveCamera(58, window.innerWidth / window.innerHeight, 0.4, 1400);
    this.camera.position.set(0, 14, 190);

    Ciclo.init(this.scene, this.camera);

    window.addEventListener('resize', () => this.resize());
    window.addEventListener('orientationchange', () => setTimeout(() => this.resize(), 250));
    document.addEventListener('visibilitychange', () => {
      if (document.hidden && this.estado === 'jogo') { this.salvar(); Audio.setMusic('off'); }
      else if (!document.hidden && this.estado === 'jogo') Audio.retomar();
    });
    this.resize();
  },

  gerarMundo(seed) {
    if (World.raiz) this.scene.remove(World.raiz);
    World.gerar(seed);
    this.scene.add(World.raiz);
    Ciclo.ceuMat = World._ceu?.material || null;
    Ciclo.nuvens = World._nuvens;
    Ciclo.aguaMats = World._aguaMats;
    Ciclo.ligarLampadas(World.lampadas);
    Ciclo.fontes = [];
    // restaura ciclo visual
    Ciclo.tempo = 60; // manhã
    Ciclo.fator = 0;
  },

  resize() {
    const w = window.innerWidth, h = window.innerHeight;
    this.renderer.setSize(w, h);
    this.camera.aspect = w / h;
    this.camera.updateProjectionMatrix();
    // aviso de retrato (só durante o jogo)
    const retrato = h > w;
    const mostrar = retrato && this.estado === 'jogo';
    $('aviso-rotacao').classList.toggle('oculta', !mostrar);
  },

  // ───────────────── WIRING ─────────────────
  wire() {
    Input.onHotbar = (i) => { Jogo.equipar(i); HUD.renderHotbar(); };
    Input.onAbrirMochila = () => {
      if (this.estado !== 'jogo') return;
      if ($('modal-inv').classList.contains('oculta')) Screens.abrir('modal-inv');
      else Screens.fechar('modal-inv');
    };
    Input.onToqueMundo = () => {
      // toque no mundo: interage se houver algo perto (sem botão extra)
      if (this.estado !== 'jogo' || this.uiAberta || Jogo.morto) return;
      Jogador.interagir();
    };
    Input.onEsc = () => {
      const aberto = [...document.querySelectorAll('.modal')].find(m => !m.classList.contains('oculta'));
      if (aberto) Screens.fechar(aberto.id);
      else if (this.estado === 'jogo' && !Jogo.place) Screens.abrir('modal-config');
    };

    bus.on('ui-aberta', (v) => { this.uiAberta = v; });

    bus.on('morreu', (razao) => {
      this.estado = 'morte';
      Screens.mostrarMorte(razao);
      HUD.renderHotbar();
    });

    bus.on('respawn', () => {
      this.estado = 'jogo';
      Screens.esconderMorte();
      this.uiAberta = false;
    });

    bus.on('caso-encerrado', () => {
      this.estado = 'final';
      const seg = Math.floor((Date.now() - (Jogo.stats.inicio || Date.now())) / 1000);
      const min = Math.floor(seg / 60), h = Math.floor(min / 60);
      Screens.mostrarFinal(
        `Nível final: <b>${Jogo.nivel}</b><br>` +
        `Tempo de caso: <b>${h > 0 ? h + 'h ' : ''}${min % 60}min</b><br>` +
        `Colheitas: ${Jogo.stats.colhido} · Criações: ${Jogo.stats.craft}<br>` +
        `Domadas: ${Jogo.stats.domado} · Mortes: ${Jogo.stats.mortes}<br>` +
        `Versão ${VERSAO} — Obrigado por jogar.`);
      Audio.setMusic('menu');
      this.salvar();
    });

    bus.on('dano-jogador', () => {}); // player já escuta
    bus.on('xp', (n) => Jogo.ganharXp(n, 'kill'));
    bus.on('kill', () => {});

    // construção
    bus.on('place-iniciou', (rec) => this.criarGhost(rec));
    bus.on('place-cancelou', () => this.removerGhost());
    bus.on('place-confirmar', () => {
      if (!this._ghost) return;
      const p = this._ghost.position;
      if (Jogo.confirmarPlace(p.x, p.z, this._ghostRot)) this.removerGhost();
    });
    bus.on('place-girar', () => { this._ghostRot += Math.PI / 2; if (this._ghost) this._ghost.rotation.y = this._ghostRot; });

    bus.on('qualidade', (v) => {
      if (v === 'alta') this.aplicarEscala(1);
      else if (v === 'baixa') this.aplicarEscala(0.62);
      else this.aplicarEscala(1);
    });
    bus.on('mao', (v) => document.body.classList.toggle('mao-esquerda', v === 'esquerda'));

    // doma conta p/ missão
    bus.on('criatura-domada', () => { Jogo.stats.domado++; });

    if (Config.dados.mao === 'esquerda') document.body.classList.add('mao-esquerda');
  },

  // ───────────────── FLUXO ─────────────────
  novoJogo() {
    this.seed = (Date.now() ^ (Math.random() * 0x7fffffff)) >>> 0;
    Jogo.init();          // reseta estado
    Jogo.reset();
    Jogo.seed = this.seed;
    Criaturas.limpar();
    this.gerarMundo(this.seed);
    const sp = World.layout?.spawn ?? { x: CFG.MUNDO / 2, z: CFG.MUNDO / 2 };
    Jogador.x = sp.x; Jogador.z = sp.z;
    Jogador.y = World.deckY(sp.x, sp.z);
    Jogador.grupo.position.set(sp.x, Jogador.y, sp.z);
    Jogador.grupo.userData.baseY = Jogador.y;
    // olha p/ o píer (costa mais próxima)
    const pi = World.layout?.pois?.pier;
    Jogador.yaw = pi ? Math.atan2(-(pi.x - sp.x), -(pi.z - sp.z)) : Math.PI;
    Jogador.grupo.rotation.set(0, Jogador.yaw + Math.PI, 0);
    Criaturas.spawnInicial(sp.x, sp.z);
    this.iniciarPartida();
    HUD.notificar('Um novo caso começa na praia…', 'bom');
    HUD.mostrarDica(HUD.dicas[0]);
  },

  continuarJogo() {
    const s = carregarPartida();
    if (!s) { HUD.notificar?.('Nenhum save encontrado.', 'ruim'); return; }
    Jogo.init();
    Jogo.reset();
    this.seed = s.seed || 12345;
    Criaturas.limpar();
    this.gerarMundo(this.seed);
    // gate: save de outra versão do mundo não carrega posição/estruturas antigas
    if ((s.wg ?? 0) !== (World.layout?.versao ?? 0)) this._migrarMundoAntigo(s);
    Jogo.restaurar(s.sys);
    Criaturas.restaurar(s.cri);
    Ciclo.tempo = s.tempo ?? 60;
    Ciclo.dia = s.dia ?? 1;
    Jogador.x = s.px ?? World.layout.spawn.x; Jogador.z = s.pz ?? World.layout.spawn.z;
    Jogador.y = World.deckY(Jogador.x, Jogador.z);
    Jogador.grupo.position.set(Jogador.x, Jogador.y, Jogador.z);
    Jogador.grupo.userData.baseY = Jogador.y;
    Jogador.yaw = s.yaw ?? Math.PI;
    this.iniciarPartida();
    HUD.notificar('Caso retomado!', 'bom');
  },

  // save de worldgen antigo (ou sem `wg`): o layout mudou — reposiciona no spawn
  // e descarta o que era do mapa antigo (estruturas/respawn/mala em coordenadas velhas)
  _migrarMundoAntigo(s) {
    const sp = World.layout?.spawn;
    if (sp) { s.px = sp.x; s.pz = sp.z; s.yaw = Jogador.yaw; }
    if (s.sys) {
      s.sys.estruturas = [];
      s.sys.respawn = null;
      s.sys.mala = null;
    }
    HUD.notificar?.('Mundo regenerado — o caso continua.', 'bom');
  },

  iniciarPartida() {
    $('tela-menu').classList.add('oculta');
    $('tela-morte').classList.add('oculta');
    $('tela-final').classList.add('oculta');
    $('tela-jogo').classList.remove('oculta');
    this.estado = 'jogo';
    this.uiAberta = false;
    this.tempoJogo = 0;
    this._saveTmp = 0;
    this._noiteAntes = false;
    HUD.renderHotbar();
    HUD.renderXp();
    Audio.init();
    Audio.setMusic('dia');
    this.resize();
    // some com dicas antigas
    $('hud-dica').classList.add('oculta');
  },

  irMenu() {
    this.salvar();
    this.estado = 'menu';
    $('tela-final').classList.add('oculta');
    $('tela-morte').classList.add('oculta');
    $('tela-jogo').classList.add('oculta');
    $('tela-menu').classList.remove('oculta');
    $('btn-continuar').disabled = !temPartida();
    Audio.setMusic('menu');
  },

  salvar() {
    if (this.estado !== 'jogo' && this.estado !== 'morte') return;
    const dados = {
      v: 1,
      wg: World.layout?.versao ?? 0,
      seed: this.seed,
      sys: Jogo.serializar(),
      cri: Criaturas.serializar(),
      tempo: Ciclo.tempo,
      dia: Ciclo.dia,
      px: Jogador.x, pz: Jogador.z, yaw: Jogador.yaw,
      t: Date.now(),
    };
    salvarPartida(dados);
  },

  // ───────────────── GHOST DE CONSTRUÇÃO ─────────────────
  criarGhost(rec) {
    this.removerGhost();
    const est = World.criarEstrutura(rec.id);
    this._ghost = est.grupo;
    this._ghostRot = 0;
    // tingimento translúcido
    this._ghost.traverse((c) => {
      if (c.isMesh && c.material) {
        c.userData.matReal = c.material;
        c.material = new THREE.MeshBasicMaterial({
          color: 0x6fd36f, transparent: true, opacity: 0.55, depthWrite: false,
        });
      }
    });
    this.scene.add(this._ghost);
  },

  removerGhost() {
    if (this._ghost) { this.scene.remove(this._ghost); this._ghost = null; }
  },

  atualizarGhost() {
    if (!this._ghost || !Jogo.place) return;
    const dir = Jogador.dirFrente();
    let gx = Math.round((Jogador.x + dir.x * 4.6) * 2) / 2;
    let gz = Math.round((Jogador.z + dir.z * 4.6) * 2) / 2;
    const valido = !World.bloqueado(gx, gz, 1.4);
    this._ghost.position.set(gx, 0, gz);
    this._ghost.rotation.y = this._ghostRot;
    this._ghost.traverse((c) => {
      if (c.isMesh && c.material && c.material.color)
        c.material.color.setHex(valido ? 0x6fd36f : 0xd9524c);
    });
    this._ghostValido = valido;
  },

  // ───────────────── QUALIDADE AUTO ─────────────────
  aplicarEscala(k) {
    this.escala = k;
    const pr = Math.min(window.devicePixelRatio || 1, 1.5) * k;
    this.renderer.setPixelRatio(pr);
    this.renderer.setSize(window.innerWidth, window.innerHeight);
  },

  qualidadeAuto(dt) {
    if (Config.dados.qualidade !== 'auto') return;
    this._fpsTmp += dt; this._fpsCont++;
    if (this._fpsTmp >= 2) {
      const fps = this._fpsCont / this._fpsTmp;
      this._fpsTmp = 0; this._fpsCont = 0;
      if (fps < 40 && this.escala > 0.55) this.aplicarEscala(Math.max(0.55, this.escala - 0.15));
      else if (fps > 56 && this.escala < 1) this.aplicarEscala(Math.min(1, this.escala + 0.12));
    }
  },

  // ───────────────── LOOP ─────────────────
  loop(now) {
    requestAnimationFrame((t) => this.loop(t));
    let dt = (now - this._last) / 1000;
    this._last = now;
    if (dt > 0.05) dt = 0.05;
    if (dt <= 0) return;

    if (this.estado === 'menu' || this.estado === 'loading') {
      // menu: tela DOM cobre tudo — sem render 3D (economiza bateria)
      return;
    }

    const rodando = this.estado === 'jogo' && !this.uiAberta && window.innerHeight <= window.innerWidth;

    if (rodando) {
      this.tempoJogo += dt;
      Jogador.updateTimers(dt);
      Jogador.update(dt);

      const noite = Ciclo.ehNoite();
      Criaturas.update(dt, Jogo, noite, Jogador.x, Jogador.z);

      // estruturas (fogueiras etc.)
      for (const e of Jogo.estruturas) e.atualizar?.(dt);
      Jogo.atualizarMala();

      World.atualizarRespawns(dt);

      // ciclo dia/noite
      const r = Ciclo.update(dt, Jogador.grupo.position);
      if (r.virouDia) HUD.notificar('Amanheceu na ilha.', 'bom');
      if (noite && !this._noiteAntes) { HUD.notificar('A noite caiu… fique perto do fogo.', 'ruim'); Audio.sfx('noite'); }
      this._noiteAntes = noite;

      // música dinâmica
      const bossPerto = Criaturas.lista.some(c => c.boss && c.vivo &&
        Math.hypot(c.grupo.position.x - Jogador.x, c.grupo.position.z - Jogador.z) < 34);
      const alvoMusica = bossPerto ? 'luta' : noite ? 'noite' : (this.tempoJogo < 400 ? 'dia' : 'dia');
      if (alvoMusica !== this._musicaAtual && Audio.pronto) {
        this._musicaAtual = alvoMusica;
        Audio.setMusic(alvoMusica);
      }

      // ambiente
      let pertoFogo = 0;
      for (const e of Jogo.estruturas)
        if (e.tipo === 'fogueira' && Math.hypot(e.grupo.position.x - Jogador.x, e.grupo.position.z - Jogador.z) < 12) pertoFogo = 1;
      Audio.ambiente(dt, noite, pertoFogo);

      // ghost
      this.atualizarGhost();

      // autosave
      this._saveTmp += dt;
      if (this._saveTmp >= CFG.AUTOSAVE_S) { this._saveTmp = 0; this.salvar(); }

      VFX.update(dt);
      World.atualizar(dt, this.camera);
    } else if (this.estado === 'morte' || this.estado === 'final') {
      VFX.update(dt);
      World.atualizar(dt, this.camera);
      if (this.estado === 'morte') Jogador.update(dt); // anima tombo
    }

    // HUD sempre (para telas de jogo)
    if (this.estado === 'jogo' || this.estado === 'morte') {
      HUD.update(dt, {
        px: Jogador.x, pz: Jogador.z, yaw: Jogador.yaw,
        emJogo: this.estado === 'jogo' && !this.uiAberta,
        labelInteracao: () => Jogador.labelInteracao(),
      });
    }

    this.qualidadeAuto(dt);
    this.renderer.render(this.scene, this.camera);
  },
};

// ───────────────── ERROS ─────────────────
window.addEventListener('error', (e) => {
  console.error('Erro no jogo:', e.message, e.filename, e.lineno);
});

// ───────────────── START ─────────────────
App.boot().catch((e) => {
  console.error(e);
  const f = document.getElementById('loading-fase');
  if (f) { f.textContent = 'Falha ao iniciar: ' + e.message; f.style.color = '#b3312c'; }
});

window.App = App;
