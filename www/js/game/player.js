// ═══════════════════════════════════════════════════════
// JOGADOR — movimento relativo à câmera, vitais, coleta,
// ataques (corpo a corpo + à distância), dano e morte.
// ═══════════════════════════════════════════════════════

import * as THREE from '../../vendor/three.module.js';
import { CFG, ITENS } from './data.js';
import { bus } from '../core/events.js';
import { Audio } from '../core/audio.js';
import { Input } from '../core/input.js';
import { Config } from '../core/save.js';
import { World } from '../world/worldgen.js';
import { Ciclo } from '../world/daynight.js';
import { Criaturas } from './creatures.js';
import { Jogo } from './systems.js';
import { VFX } from '../art/vfx.js';
import { criarNaMao } from '../art/characters.js';
import { personagemPorId } from './personagens.js';

const TRACERS = 8;

export const Jogador = {
  x: 0, z: 0, y: 0,
  raioCol: 0.62,
  yaw: Math.PI, pitch: 0.52, dist: 15.5,
  grupo: null, vis: null,
  itemMao: null, itemId: null,
  cdAtacar: 0, cdInvuln: 0, cdFome: 0,
  atkAnim: -1,
  andando: 0, correndo: false,
  camera: null,
  _tracers: [], _tracerIdx: 0,
  morteAnim: 0,

  init(scene, camera) {
    this.camera = camera;
    this.vis = personagemPorId(Jogo.personagemAtivo).modelo();
    this.grupo = this.vis.root;
    this.grupo.position.set(this.x, 0, this.z);
    scene.add(this.grupo);
    // tracers de tiro
    for (let i = 0; i < TRACERS; i++) {
      const m = new THREE.Mesh(
        new THREE.PlaneGeometry(1, 0.07),
        new THREE.MeshBasicMaterial({ color: 0xf5e9b0, transparent: true, opacity: 0, depthWrite: false })
      );
      m.visible = false; m.renderOrder = 950;
      scene.add(m);
      this._tracers.push({ mesh: m, vida: 0 });
    }
    // lanterna (sempre de dia é fraca; à noite brilha)
    this.lanterna = new THREE.PointLight(0xffe0a0, 0, 13, 1.9);
    this.lanterna.position.set(0, 2, 0);
    this.grupo.add(this.lanterna);

    bus.on('dano-jogador', ({ dano, de }) => this.receberDano(dano, de));
    bus.on('colher', (no) => this.colher(no));
    bus.on('respawn', ({ x, z }) => {
      this.x = x; this.z = z; this.morteAnim = 0;
      this.grupo.position.set(x, World.deckY(x, z), z);
      this.grupo.userData.baseY = World.deckY(x, z);
      this.grupo.rotation.z = 0;
      this.grupo.visible = true;
    });
  },

  definirItem(item) {
    const id = item?.id || null;
    if (id === this.itemId) return;
    this.itemId = id;
    if (this.itemMao) { this.vis.maoDir.remove(this.itemMao); this.itemMao = null; }
    if (id && id !== 'cantil') {
      this.itemMao = criarNaMao(id);
      this.vis.maoDir.add(this.itemMao);
    }
  },

  // ───────── update ─────────
  update(dt) {
    if (Jogo.morto) { this._animMorte(dt); this.atualizarCamera(dt); return; }

    // câmera
    const cam = Input.consomeCam();
    this.yaw -= cam.dx;
    this.pitch = Math.min(1.15, Math.max(0.16, this.pitch + cam.dy));

    // movimento
    const mv = Input.moveRelativo(this.yaw);
    const forca = mv.forca;
    const movendo = forca > 0.08;
    // correr automático (Regra 8): segurado firme já liga; mantém com
    // o polegar mais suave (0,5) até soltar — sem botão extra
    const querCorrer = ((forca > 0.82) || (this.correndo && forca > 0.5)) && Jogo.vigor > 1;
    this.correndo = movendo && querCorrer;
    const velBase = this.correndo ? CFG.VEL_CORRER : CFG.VEL_ANDAR;
    const vel = velBase * Math.max(forca, movendo ? 0.35 : 0);

    let andou = false;
    if (movendo) {
      const nx = this.x + mv.x * vel * dt;
      const nz = this.z + mv.y * vel * dt;
      if (!World.bloqueado(nx, this.z, this.raioCol)) { this.x = nx; andou = true; }
      if (!World.bloqueado(this.x, nz, this.raioCol)) { this.z = nz; andou = true; }
      // rotação suave p/ direção do movimento
      const alvo = Math.atan2(mv.x, mv.y);
      let d = alvo - this.grupo.rotation.y;
      while (d > Math.PI) d -= Math.PI * 2;
      while (d < -Math.PI) d += Math.PI * 2;
      this.grupo.rotation.y += d * Math.min(1, dt * 12);
    }
    this.andando = andou ? Math.max(0.35, forca) : 0;

    // deck / altura
    this.y = World.deckY(this.x, this.z);
    this.grupo.position.set(this.x, this.y, this.z);
    this.grupo.userData.baseY = this.y;

    // vitais
    this._vitais(dt, andou);

    // ataque / interação
    this.cdAtacar -= dt;
    if (this.atkAnim >= 0) { this.atkAnim += dt * 3.4; if (this.atkAnim > 1) this.atkAnim = -1; }
    if (Input.atacar && this.cdAtacar <= 0 && !this._uiAberta) this.atacar();
    if (Input.consomeInteragir() && !this._uiAberta) this.interagir();

    // item na mão
    this.definirItem(Jogo.itemSel());

    // lanterna: mais forte à noite
    const fator = Ciclo.fator;
    this.lanterna.intensity = fator * 2.6 + 0.15;

    // animação
    const st = {
      andando: this.andando,
      olhar: this.grupo.rotation.y,
      atacando: this.atkAnim >= 0 ? this.atkAnim : undefined,
    };
    this.vis.update(performance.now() / 1000, dt, st);

    // missão: chegou na cidade?
    Jogo.checarMissaoCidade(this.x, this.z);

    this.atualizarCamera(dt);
  },

  _vitais(dt, andou) {
    const j = Jogo;
    // ritmo por dificuldade (Regra 8): Tranquilo drena 0,6× · Difícil 1,4×
    const kDren = CFG.DIFIC[Config.dados.dific]?.drenagem ?? 1;
    j.fome = Math.max(0, j.fome - CFG.DRA_FOME_S * dt * (this.correndo ? 1.6 : andou ? 1 : 0.75) * kDren);
    j.sede = Math.max(0, j.sede - CFG.DRA_SEDE_S * dt * (this.correndo ? 1.7 : andou ? 1 : 0.8) * kDren);

    if (this.correndo) j.vigor = Math.max(0, j.vigor - CFG.DRA_VIGOR_CORRIDA * dt);
    else j.vigor = Math.min(CFG.VIGOR_MAX, j.vigor + CFG.REGEN_VIGOR * dt * (andou ? 0.55 : 1));

    // dano por privação
    if (j.fome <= 0 || j.sede <= 0) {
      this.cdFome += dt;
      if (this.cdFome >= 1) {
        this.cdFome = 0;
        j.vida = Math.max(0, j.vida - CFG.DANO_FOME);
        VFX.spawn('poeira', new THREE.Vector3(this.x, 1.6, this.z), { vida: 0.5, esc0: 0.5, esc1: 1.1, vy: 1.6 });
      }
    } else if (j.fome > 25 && j.sede > 25 && j.vida < CFG.VIDA_MAX) {
      j.vida = Math.min(CFG.VIDA_MAX, j.vida + CFG.REGEN_VIDA_FOME * dt);
    }
    if (j.vida <= 0) this.morrer(j.sede <= 0 ? 'A sede venceu.' : j.fome <= 0 ? 'A fome venceu.' : 'A ilha foi mais forte.');
  },

  morrer(razao) {
    if (Jogo.morto) return;
    Jogo.morrer(razao);
    this.morteAnim = 0;
    Audio.sfx('morte');
    Input.vibrar([80, 60, 120]);
  },

  receberDano(dano, de) {
    if (Jogo.morto || this.cdInvuln > 0) return;
    dano *= CFG.DIFIC[Config.dados.dific]?.dano ?? 1; // Tranquilo 0,6× · Difícil 1,5×
    this.cdInvuln = 0.6;
    Jogo.vida = Math.max(0, Jogo.vida - dano);
    VFX.treme(0.55);
    Audio.sfx('machucar');
    Input.vibrar(60);
    // recuo
    if (de) {
      const dx = this.x - de.grupo.position.x, dz = this.z - de.grupo.position.z;
      const d = Math.hypot(dx, dz) || 1;
      const nx = this.x + (dx / d) * 1.1, nz = this.z + (dz / d) * 1.1;
      if (!World.bloqueado(nx, nz, this.raioCol)) { this.x = nx; this.z = nz; }
    }
    if (Jogo.vida <= 0) this.morrer(de?.esp ? `Derrubado por ${de.esp.nome}.` : 'A ilha venceu.');
  },

  updateTimers(dt) { this.cdInvuln = Math.max(0, this.cdInvuln - dt); },

  _animMorte(dt) {
    this.morteAnim = Math.min(1, this.morteAnim + dt * 2.2);
    this.grupo.rotation.z = (Math.PI / 2.2) * this.morteAnim;
    this.grupo.userData.baseY = this.y + Math.sin(this.morteAnim * Math.PI) * 0.4;
    this.grupo.position.y = this.grupo.userData.baseY;
  },

  // ───────── CÂMERA ─────────
  atualizarCamera(dt) {
    const alvo = new THREE.Vector3(this.x, this.y + 1.6, this.z);
    const cp = Math.cos(this.pitch), sp = Math.sin(this.pitch);
    const off = new THREE.Vector3(Math.sin(this.yaw) * cp, sp, Math.cos(this.yaw) * cp).multiplyScalar(this.dist);
    const pos = alvo.clone().add(off);
    pos.y = Math.max(pos.y, this.y + 1.4, World.alturaEm(pos.x, pos.z) + 1.3);
    // tremor
    const tr = VFX.tremor();
    if (tr > 0.001) {
      pos.x += (Math.random() - 0.5) * tr * 0.7;
      pos.y += (Math.random() - 0.5) * tr * 0.55;
      pos.z += (Math.random() - 0.5) * tr * 0.7;
    }
    // suaviza
    if (!this._camPos) this._camPos = pos.clone();
    this._camPos.lerp(pos, Math.min(1, dt * 11));
    this.camera.position.copy(this._camPos);
    this.camera.lookAt(alvo);
    // atualiza tracers
    for (const t of this._tracers) {
      if (t.vida > 0) {
        t.vida -= dt;
        t.mesh.material.opacity = Math.max(0, t.vida / 0.14);
        if (t.vida <= 0) t.mesh.visible = false;
      }
    }
  },

  // direção "para frente" da câmera no plano
  dirFrente() {
    return new THREE.Vector3(-Math.sin(this.yaw), 0, -Math.cos(this.yaw));
  },

  // ───────── ATAQUE ─────────
  atacar() {
    const item = Jogo.itemSel();
    const def = item ? ITENS[item.id] : null;
    this.cdAtacar = 0.52;
    this.atkAnim = 0;

    // — à distância —
    if (def?.ranged) {
      const tipo = def.ranged;
      // munição
      if (tipo === 'bala' && item.id === 'revolvel' && Jogo.conta('bala') <= 0) {
        Audio.sfx('erro'); Jogo.notificar('Sem balas! Forje na bancada.', 'ruim'); this.cdAtacar = 0.7; return;
      }
      if (tipo === 'pedra' && Jogo.conta('pedra') <= 0) {
        Audio.sfx('erro'); Jogo.notificar('Sem pedrinhas no bolso.', 'ruim'); this.cdAtacar = 0.7; return;
      }
      if (tipo === 'bola' && (item.qtd ?? 0) <= 0) return;
      if (tipo === 'dardo' && (item.qtd ?? 0) <= 0) {
        Audio.sfx('erro'); Jogo.notificar('Sem dardos.', 'ruim'); return;
      }

      const origem = new THREE.Vector3(this.x, this.y + 1.3, this.z);
      const dir = this.dirFrente();
      // alvo: criatura no cone em até 22m
      let melhor = null, melhorD = 22;
      for (const c of Criaturas.lista) {
        if (!c.vivo) continue;
        const dx = c.grupo.position.x - this.x, dz = c.grupo.position.z - this.z;
        const d = Math.hypot(dx, dz);
        if (d > melhorD) continue;
        const ang = Math.atan2(dz, dx), fAng = Math.atan2(dir.z, dir.x);
        let diff = ang - fAng;
        while (diff > Math.PI) diff -= Math.PI * 2;
        while (diff < -Math.PI) diff += Math.PI * 2;
        if (Math.abs(diff) < 0.42) { melhor = c; melhorD = d; }
      }

      // gasta munição
      if (tipo === 'bala') Jogo.remover('bala', 1);
      if (tipo === 'pedra') Jogo.remover('pedra', 1);
      if (tipo === 'bola' || tipo === 'dardo') {
        item.qtd--;
        if (item.qtd <= 0) Jogo.slots[Jogo.sel] = null;
        bus.emit('inv-mudou');
      }
      Jogo.gastarDur(item, 1);

      Audio.sfx(tipo === 'bala' ? 'tiro' : tipo === 'dardo' ? 'sopro' : 'estilingue');
      Input.vibrar(30);

      // tracer
      const alvoPos = melhor
        ? new THREE.Vector3(melhor.grupo.position.x, melhor.grupo.position.y + 1.1, melhor.grupo.position.z)
        : origem.clone().addScaledVector(dir, 20);
      this._tracer(origem, alvoPos);

      if (melhor) {
        const dano = def.dano, torp = def.torcor ?? def.torpor ?? 0;
        const atingido = Criaturas.aplicarGolpe(origem, dir, dano, tipo === 'bola' ? 0 : torp, 24);
        if (atingido && tipo === 'bola' && !atingido.boss && !atingido.tamada) {
          atingido._prendido = 9;
          atingido.casa.copy(atingido.grupo.position);
          Jogo.notificar('Prendeu!', 'bom');
        }
      } else if (tipo !== 'bola') {
        VFX.poeira(origem.clone().addScaledVector(dir, Math.min(12, 20)), 2);
      }
      return;
    }

    // — corpo a corpo / coleta —
    // mira assistida (Regra 7): encara criatura próxima já quase na mira
    for (const c of Criaturas.lista) {
      if (!c.vivo) continue;
      const dx = c.grupo.position.x - this.x, dz = c.grupo.position.z - this.z;
      if (Math.hypot(dx, dz) > 6 + (c.esp?.tam ?? 1)) continue;
      const yawAlvo = Math.atan2(-dx, -dz);
      let dif = yawAlvo - this.yaw;
      while (dif > Math.PI) dif -= Math.PI * 2;
      while (dif < -Math.PI) dif += Math.PI * 2;
      if (Math.abs(dif) < 0.6) { this.yaw = yawAlvo; break; }
    }
    const dir = this.dirFrente();
    // 1) nó de recurso na frente?
    const no = this._noNaFrente(dir);
    if (no) { this.colher(no, def); return; }

    // 2) criatura
    const origem = new THREE.Vector3(this.x, this.y + 1.2, this.z);
    const dano = def?.dano ?? 4;
    const torp = def?.torpor ?? 0;
    const hit = Criaturas.aplicarGolpe(origem, dir, dano, torp, CFG.RAIO_ATAQUE);
    if (hit) {
      Jogo.gastarDur(item, 1);
      VFX.treme(0.3);
      Input.vibrar(40);
    } else {
      Audio.sfx('sopro', 0.5);
    }
  },

  _noNaFrente(dir) {
    let melhor = null, melhorD = CFG.RAIO_INTERACAO + 0.6;
    for (const n of World.nos) {
      if (!n.ativo) continue;
      const dx = n.x - this.x, dz = n.z - this.z;
      const d = Math.hypot(dx, dz) - n.r * 0.4;
      if (d > melhorD) continue;
      const ang = Math.atan2(dz, dx), fAng = Math.atan2(dir.z, dir.x);
      let diff = ang - fAng;
      while (diff > Math.PI) diff -= Math.PI * 2;
      while (diff < -Math.PI) diff += Math.PI * 2;
      if (Math.abs(diff) < 1.15) { melhor = n; melhorD = d; }
    }
    return melhor;
  },

  colher(no, def = null) {
    if (!no || !no.ativo) return;
    def = def || (Jogo.itemSel() ? ITENS[Jogo.itemSel().id] : null);
    const forca = def?.colher ? def.forca : 0.5;
    const minerando = no.sub === 'pedra' || no.sub === 'ferro' || no.sub === 'ouro';
    const certa = (def?.colher === no.sub) || (minerando && def?.colher === 'pedra');
    Audio.sfx(no.sub === 'arvore' ? 'cortar' : no.sub === 'pedra' || no.sub === 'ferro' || no.sub === 'ouro' ? 'cutucar' : 'cutucar');
    if (certa) Jogo.gastarDur(Jogo.itemSel(), 1);
    VFX.poeira(new THREE.Vector3(no.x, 0.7, no.z), 3);

    const qtdBase = no.sub === 'arvore' ? 1 + (forca >= 1.6 ? 1 : 0) + (forca >= 2.4 ? 1 : 0)
      : no.sub === 'pedra' || no.sub === 'ferro' || no.sub === 'ouro' ? 1 + (forca >= 1.6 ? 1 : 0)
      : no.sub === 'arbusto' ? 2 : 1;

    let item = null, qtd = qtdBase;
    switch (no.sub) {
      case 'arvore': item = 'madeira'; break;
      case 'pedra': item = 'pedra'; break;
      case 'ferro': item = 'ferro'; qtd = Math.max(1, qtd - 1); break;
      case 'ouro': item = 'ouro'; qtd = 1; break;
      case 'arbusto': item = Math.random() < 0.55 ? 'fruta' : 'fibra'; break;
      case 'caixote': item = Math.random() < 0.5 ? 'fibra' : 'madeira'; qtd = 3; break;
      case 'barril': item = Math.random() < 0.5 ? 'fruta' : 'couro'; qtd = 2; break;
      case 'cogumelo': item = 'soro'; qtd = 1; break;
      default: item = 'fibra';
    }
    if (!certa && (no.sub === 'arvore' || no.sub === 'pedra' || no.sub === 'ferro' || no.sub === 'ouro')) {
      // ferramenta errada: rende menos
      qtd = 1;
      if (Math.random() < 0.45) { Jogo.notificar('Ferramenta errada…', 'ruim'); }
    }
    if (Jogo.add(item, qtd, true)) {
      Jogo.stats.colhido++;
      Jogo.ganharXp(certa ? 3 : 1, 'colher');
      bus.emit('inv-mudou');
      // destroçou?
      no.vida -= certa ? 1 : 0.5;
      if (no.vida <= 0) {
        World.desativarNo(no);
        Jogo.ganharXp(11, 'no-quebrado');
        if (no.sub === 'arbusto' || no.sub === 'caixote' || no.sub === 'barril') Audio.sfx('quebrar', 0.7);
      }
    }
  },

  _tracer(a, b) {
    const t = this._tracers[this._tracerIdx];
    this._tracerIdx = (this._tracerIdx + 1) % TRACERS;
    const m = t.mesh;
    const mid = a.clone().add(b).multiplyScalar(0.5);
    const len = a.distanceTo(b);
    m.position.copy(mid);
    m.lookAt(this.camera.position);
    m.scale.set(len, 1, 1);
    // orienta no eixo X p/ câmera
    m.rotation.z = Math.atan2(b.y - a.y, Math.hypot(b.x - a.x, b.z - a.z));
    m.visible = true;
    m.material.opacity = 1;
    t.vida = 0.14;
  },

  // ───────── INTERAÇÃO ─────────
  interagir() {
    const it = Jogo.interacao(this.x, this.z);
    if (!it) return;
    Jogo.executarInteracao(it, this.x, this.z);
    if (it.tipo !== 'coleta') Audio.sfx('clicar', 0.8);
    Input.vibrar(25);
  },

  labelInteracao() {
    if (Jogo.morto) return null;
    const it = Jogo.interacao(this.x, this.z);
    return it;
  },
};
