// ═══════════════════════════════════════════════════════
// CRIATURAS — spawn/despawn, IA (vagar/fugir/caçar),
// torpor + doma, pets seguidores, chefão noturno.
// ═══════════════════════════════════════════════════════

import * as THREE from '../../vendor/three.module.js';
import { ESPECIES, CFG, ITENS } from './data.js';
import { Rng } from '../core/rng.js';
import { bus } from '../core/events.js';
import { Audio } from '../core/audio.js';
import { World } from '../world/worldgen.js';
import { criarBicho } from '../art/characters.js';
import { VFX } from '../art/vfx.js';
import { texZzz } from '../art/textures.js';
import { toon, blobShadow } from '../art/materials.js';
import { Jogo } from './systems.js';

let cena = null;
let seq = 1;
const rng = new Rng(Date.now() & 0xffff);
let texZ = null;

function barraSprite() {
  const bg = new THREE.Sprite(new THREE.SpriteMaterial({ color: 0x1d1509, depthWrite: false, opacity: 0.9 }));
  bg.scale.set(1.7, 0.2, 1); bg.position.y = 2.6; bg.visible = false; bg.renderOrder = 40;
  const fill = new THREE.Sprite(new THREE.SpriteMaterial({ color: 0xd9a441, depthWrite: false }));
  fill.scale.set(1.56, 0.12, 1); fill.position.y = 2.6; fill.visible = false; fill.renderOrder = 41;
  return { bg, fill };
}

export const Criaturas = {
  lista: [],
  _spawnCd: 3, _rng: rng,
  _bossTentou: false,

  init(scene) {
    cena = scene;
    texZ = texZzz();
  },

  // ───────── criação ─────────
  nova(chave, x, z, opts = {}) {
    const esp = ESPECIES[chave];
    if (!esp) return null;
    const vis = criarBicho(chave);
    const grupo = vis.root;
    grupo.position.set(x, World.deckY(x, z), z);
    grupo.userData.baseY = World.deckY(x, z);
    grupo.rotation.y = rng.ang();
    const sombra = blobShadow(esp.tam * 1.3);
    grupo.add(sombra);
    const { bg, fill } = barraSprite();
    grupo.add(bg, fill);
    cena.add(grupo);

    const cri = {
      id: seq++, chave, esp,
      grupo, vis, barra: { bg, fill },
      hp: esp.hp, hpMax: esp.hp,
      torpor: 0, torporMax: esp.torporMax,
      inconsciente: false, tempoInconsciente: 0,
      taming: 0,
      tamada: !!opts.tamada, seguindo: !!opts.tamada,
      casa: new THREE.Vector3(x, 0, z),
      estado: 'vagar', alvoPonto: null, tVagar: rng.range(2, 5),
      cdAtk: 0, windup: -1, cdGolpe: 0,
      vel: new THREE.Vector3(),
      olhar: grupo.rotation.y,
      vivo: true, dorCd: 0, boss: !!esp.boss,
      ultimoDano: 0,
    };
    if (opts.hp !== undefined) cri.hp = opts.hp;
    if (opts.tamada) this._adotar(cri);
    this.lista.push(cri);
    return cri;
  },

  _adotar(cri) {
    cri.tamada = true; cri.seguindo = true;
    cri.vis.root.scale.multiplyScalar(1.04);
  },

  spawnInicial(px, pz) {
    const mapa = [
      ['peru', 30], ['capivara', 55], ['tatu', 45], ['jacare', 90], ['lobo', 110],
      ['peru', -60], ['capivara', -80], ['tatu', 130], ['jacare', 140], ['peru', -130],
    ];
    for (const [ch, d] of mapa) {
      const ang = rng.ang();
      const x = px + Math.cos(ang) * Math.abs(d), z = pz + Math.sin(ang) * Math.abs(d) * 0.8;
      if (World.bloqueado(x, z, 1.6)) continue;
      this.nova(ch, x, z);
    }
  },

  // ───────── spawn/despawn rotineiro ─────────
  _spawn(dt, px, pz, noite) {
    this._spawnCd -= dt;
    if (this._spawnCd > 0) return;
    this._spawnCd = 4 + rng.range(0, 3);
    const selvagens = this.lista.filter(c => c.vivo && !c.tamada && !c.boss);
    if (selvagens.length >= CFG.LIMITE_CRIATURAS) return;

    // escolhe ponto no anel
    for (let tent = 0; tent < 8; tent++) {
      const ang = rng.ang();
      const dist = rng.range(CFG.SPAWN_RAIO * 0.62, CFG.SPAWN_RAIO * 0.92);
      const x = px + Math.cos(ang) * dist, z = pz + Math.sin(ang) * dist;
      const L = CFG.MUNDO;
      if (x < 8 || x > L - 8 || z < 8 || z > L - 8) continue;
      if (World.bloqueado(x, z, 1.8)) continue;
      // bioma do LAYOUT (nada de coordenadas do mapa antigo)
      let chave;
      const bio = World.biomaEm(x, z);
      const vila = World.layout?.pois?.vila;
      const pertoVila = !!vila && Math.hypot(x - vila.x, z - vila.z) < 60;
      if (bio === 'pantano') chave = rng.chance(0.75) ? 'jacare' : 'capivara';
      else if (bio === 'mata') chave = rng.pick(noite ? ['lobo', 'lobo', 'tatu', 'peru'] : ['peru', 'tatu', 'capivara', 'capivara']);
      else if (pertoVila) chave = rng.pick(['peru', 'tatu', 'capivara']);
      else chave = rng.pick(noite ? ['lobo', 'tatu', 'peru'] : ['capivara', 'peru', 'tatu']);
      if (noite && chave === 'jacare' && rng.chance(0.5)) chave = 'lobo';
      this.nova(chave, x, z);
      return;
    }
  },

  _despawn(px, pz) {
    for (let i = this.lista.length - 1; i >= 0; i--) {
      const c = this.lista[i];
      if (!c.vivo || c.tamada || c.boss || c.inconsciente) continue;
      const d = Math.hypot(c.grupo.position.x - px, c.grupo.position.z - pz);
      if (d > CFG.DESPAWN_RAIO) {
        cena.remove(c.grupo);
        this.lista.splice(i, 1);
      }
    }
  },

  // ───────── combate ─────────
  aplicarGolpe(origem, dir, dano, torpor, alcance = CFG.RAIO_ATAQUE) {
    let melhor = null, melhorD = Infinity;
    for (const c of this.lista) {
      if (!c.vivo) continue;
      const dx = c.grupo.position.x - origem.x, dz = c.grupo.position.z - origem.z;
      const d = Math.hypot(dx, dz) - c.esp.tam * 0.7;
      if (d > alcance) continue;
      const ang = Math.atan2(dz, dx);
      let diff = ang - Math.atan2(dir.z, dir.x);
      while (diff > Math.PI) diff -= Math.PI * 2;
      while (diff < -Math.PI) diff += Math.PI * 2;
      const noCone = Math.abs(diff) < 1.0;
      if (noCone && d < melhorD) { melhorD = d; melhor = c; }
      else if (!melhor && d < alcance * 0.75) { melhor = c; melhorD = d; } // perdão mobile
    }
    if (!melhor) return null;

    const c = melhor;
    let danoF = dano;
    if (c.chave === 'tatu' && (c.agachado || c.estado === 'fugir')) danoF *= 0.5;
    c.hp -= danoF;
    c.torpor = Math.min(c.torporMax, c.torpor + torpor);
    c.ultimoDano = 0;
    c.dorCd = 0.35;

    const p = c.grupo.position;
    VFX.batida(new THREE.Vector3(p.x, 1, p.z));
    Audio.sfx('pancada', 0.9);

    if (c.torporMax > 0 && c.torpor >= c.torporMax && !c.inconsciente) this._nocaute(c);
    if (c.hp <= 0 && c.vivo) this._matar(c);
    else if (!c.inconsciente && !c.tamada && c.esp.hostil !== 'nunca') c.estado = 'caçar'; // revida
    return c;
  },

  _nocaute(c) {
    c.inconsciente = true;
    c.tempoInconsciente = 0;
    c.estado = 'inconsciente';
    c.vis.update(0, 0, { inconsciente: true });
    Audio.sfx('dormir');
    VFX.spawn('estrela', new THREE.Vector3(c.grupo.position.x, 2, c.grupo.position.z), { vida: 0.9, esc0: 0.5, esc1: 0.1 });
    if (!c.boss) this.notificarCri(`${c.esp.nome} dormiu! Alimente-o.`, 'bom');
  },

  _acordar(c) {
    c.inconsciente = false;
    c.torpor = 0;
    c.taming = Math.max(0, c.taming - 34);
    c.vis.root.rotation.z = 0;
    c.vis.root.position.y = 0;
    c.estado = 'caçar';
    Audio.sfx('rugido', 0.7);
  },

  _matar(c) {
    c.vivo = false;
    const p = c.grupo.position.clone();
    VFX.poeira(new THREE.Vector3(p.x, 0.8, p.z), 8);
    VFX.spawn('pow', new THREE.Vector3(p.x, 1.8, p.z), { vida: 0.7, esc0: 0.5, esc1: 1.4 });
    Audio.sfx('quebrar', 0.8);
    // drops
    const itens = [];
    for (const [id, q] of (c.esp.drops || [])) itens.push([id, Math.max(1, Math.round(q * rng.range(0.8, 1.3)))]);
    let txt = [];
    for (const [id, q] of itens) {
      if (Jogo.add(id, q, true)) txt.push(`${q}× ${ITENS[id]?.nome || id}`);
    }
    if (txt.length) this.notificarCri(`Coletado: ${txt.join(', ')}`, 'bom');
    bus.emit('xp', c.esp.xp);
    if (c.boss) { bus.emit('boss-morto', c); VFX.estrelas(p, 14); }
    cena.remove(c.grupo);
    const i = this.lista.indexOf(c);
    if (i >= 0) this.lista.splice(i, 1);
  },

  notificarCri(txt, tipo) { bus.emit('notif', { txt, tipo }); },

  // ───────── doma ─────────
  alimentar(c, jog) {
    if (!c.inconsciente || !c.esp.alimento) return false;
    if (!jog.conta(c.esp.alimento)) { Audio.sfx('erro'); this.notificarCri(`Precisa de ${ITENS[c.esp.alimento]?.nome || c.esp.alimento}.`, 'ruim'); return false; }
    jog.remover(c.esp.alimento, 1);
    c.taming = Math.min(100, c.taming + 20 + Math.round(rng.range(0, 6)));
    Audio.sfx('comer');
    VFX.spawn('estrela', new THREE.Vector3(c.grupo.position.x, 2.2, c.grupo.position.z), { vida: 0.7, esc0: 0.4, esc1: 0.1 });
    if (c.taming >= 100) {
      c.inconsciente = false;
      c.vis.root.rotation.z = 0; c.vis.root.position.y = 0;
      c.tamada = true; c.seguindo = true;
      c.hp = c.hpMax; c.torpor = 0;
      bus.emit('criatura-domada', c);
      VFX.estrelas(c.grupo.position, 8);
    } else {
      this.notificarCri(`Domando… ${c.taming}%`, 'bom');
    }
    return true;
  },

  alternarPet(c) {
    if (!c.tamada) return;
    c.seguindo = !c.seguindo;
    Audio.sfx('clicar');
    this.notificarCri(c.seguindo ? `${c.esp.nome} vai com você!` : `${c.esp.nome} fica de guarda.`, 'bom');
  },

  // criatura mais próxima p/ interação (injetado no Jogo)
  criaturaPerto(px, pz) {
    let melhor = null, dm = 4.2;
    for (const c of this.lista) {
      if (!c.vivo) continue;
      const d = Math.hypot(c.grupo.position.x - px, c.grupo.position.z - pz);
      if (d < dm) { dm = d; melhor = c; }
    }
    return melhor;
  },

  alvoTaming(px, pz) {
    let melhor = null, dm = 9;
    for (const c of this.lista) {
      if (!c.vivo || !c.inconsciente || c.tamada) continue;
      const d = Math.hypot(c.grupo.position.x - px, c.grupo.position.z - pz);
      if (d < dm) { dm = d; melhor = c; }
    }
    return melhor;
  },

  // ───────── boss ─────────
  tryBoss(px, pz, etapa, noite) {
    if (this._bossTentou || etapa !== 3 || !noite) return;
    const vila = World.layout?.pois?.vila;
    if (!vila) return;
    if (Math.hypot(px - vila.x, pz - vila.z) > 55) return;
    this._bossTentou = true;
    // nasce na praça (offset fixo) — se o sítio não der, no ponto andável mais próximo
    const alvo = { x: vila.x, z: vila.z - 10 };
    const pos = World.bloqueado(alvo.x, alvo.z, 1.8) ? World.pontoAndavel(alvo.x, alvo.z, 24) : alvo;
    const b = this.nova('gato_sombrio', pos.x, pos.z);
    if (b) {
      Audio.sfx('boss');
      Audio.sfx('rugido');
      this.notificarCri('ALGO SE MOVE NA PRAÇA…', 'ruim');
      bus.emit('boss-spawn', b);
      VFX.estrelas(new THREE.Vector3(vila.x, 2, vila.z), 10);
    }
  },

  // ───────── update ─────────
  update(dt, jog, noite, px, pz) {
    this._spawn(dt, px, pz, noite);
    this._despawn(px, pz);
    this.tryBoss(px, pz, jog.missao.etapa, noite);

    const t = performance.now() / 1000;

    for (const c of this.lista) {
      if (!c.vivo) continue;
      const g = c.grupo;
      const dx = g.position.x, dz = g.position.z;
      const distP = Math.hypot(dx - px, dz - pz);

      // dor breve
      if (c.dorCd > 0) c.dorCd -= dt;
      c.cdAtk -= dt; c.cdGolpe -= dt;
      c.ultimoDano += dt;

      // ── inconsciente ──
      if (c.inconsciente) {
        c.tempoInconsciente += dt;
        c.torpor -= (c.torporMax / 50) * dt;
        if (c.torpor <= 0) { this._acordar(c); }
        c.vis.update(t, dt, { inconsciente: true });
        c.barra.bg.visible = true; c.barra.fill.visible = true;
        c.barra.fill.scale.x = 1.56 * Math.max(0, c.taming / 100);
        c.barra.fill.position.x = -(1.56 * (1 - Math.max(0, c.taming / 100))) / 2;
        c.barra.bg.material.color.setHex(0x1d1509);
        if (!c._zzz) {
          const z = new THREE.Sprite(new THREE.SpriteMaterial({ map: texZ, transparent: true, depthWrite: false }));
          z.scale.set(1.5, 1.3, 1); z.position.y = 3.3;
          g.add(z); c._zzz = z;
        }
        continue;
      }
      // sai da barra/zzz
      if (c.barra.bg.visible) { c.barra.bg.visible = false; c.barra.fill.visible = false; }
      if (c._zzz) { g.remove(c._zzz); c._zzz = null; }

      // ── preso na bola ──
      if (c._prendido > 0) {
        c._prendido -= dt;
        c.vis.update(t, dt, { andando: 0, olhar: c.olhar });
        if (c._prendido <= 0) { c.casa.copy(g.position); c.estado = 'vagar'; }
        continue;
      }

      // ── boss ──
      if (c.boss) {
        this._iaBoss(c, dt, px, pz, t);
        c.vis.update(t, dt, { andando: c.andando || 0, olhar: c.olhar, atacando: c.windup >= 0 ? c.windup : undefined });
        continue;
      }

      // ── pet segue/briga ──
      if (c.tamada) {
        if (c.seguindo) {
          // ataca selvagem próximo
          let inimigo = null, dm = 15;
          for (const o of this.lista) {
            if (o === c || !o.vivo || o.tamada || o.inconsciente) continue;
            const d = Math.hypot(o.grupo.position.x - dx, o.grupo.position.z - dz);
            if (d < dm && (o.esp.hostil !== 'nunca' || o.ultimoDano < 6)) { dm = d; inimigo = o; }
          }
          const alvo = inimigo || null;
          let tx = px, tz = pz;
          if (alvo) { tx = alvo.grupo.position.x; tz = alvo.grupo.position.z; }
          const dist = Math.hypot(tx - dx, tz - dz);
          const minDist = alvo ? c.esp.tam + alvo.esp.tam + 0.6 : 4.5;
          if (dist > minDist) {
            const vel = (alvo ? c.esp.vel : c.esp.vel * 0.9) * dt;
            const ax = (tx - dx) / dist, az = (tz - dz) / dist;
            this._mover(c, ax * vel, az * vel);
            c.andando = Math.min(1, dist / 6);
          } else c.andando = 0;
          c.olhar = Math.atan2(tx - dx, tz - dz);
          if (alvo && dist <= minDist + 0.4 && c.cdGolpe <= 0) {
            c.cdGolpe = 1.1;
            c.windup = 0; c._windupT = 0;
            alvo.hp -= c.esp.dano * 0.75;
            alvo.ultimoDano = 0;
            VFX.batida(new THREE.Vector3(alvo.grupo.position.x, 1, alvo.grupo.position.z));
            Audio.sfx('pancada', 0.6);
            if (alvo.hp <= 0) this._matar(alvo);
          }
        } else c.andando = 0;
        // regen
        if (c.ultimoDano > 5 && c.hp < c.hpMax) c.hp = Math.min(c.hpMax, c.hp + dt * 1.4);
        if (c.windup >= 0) { c.windup += dt * 2.6; if (c.windup > 1) c.windup = -1; }
        c.vis.update(t, dt, { andando: c.andando, olhar: c.olhar, atacando: c.windup >= 0 ? c.windup : undefined });
        continue;
      }

      // ── selvagem ──
      const hostil = c.esp.hostil === 'sempre' || (c.esp.hostil === 'noturno' && noite);
      const ferido = c.hp < c.hpMax * 0.45;

      if (ferido && c.esp.fuga) c.estado = 'fugir';
      else if (hostil && distP < (c.esp.agua ? 20 : 24)) c.estado = 'caçar';
      else if (c.estado === 'caçar' && (distP > 34 || !hostil)) c.estado = 'vagar';

      if (c.estado === 'caçar') {
        const dist = distP;
        const alcance = c.esp.tam + 1.5;
        c.olhar = Math.atan2(-dx + px, -dz + pz) + Math.PI;
        c.olhar = Math.atan2(px - dx, pz - dz);
        if (dist > alcance) {
          const vel = c.esp.vel * dt;
          this._mover(c, ((px - dx) / dist) * vel, ((pz - dz) / dist) * vel);
          c.andando = 1;
        } else {
          c.andando = 0;
          if (c.cdAtk <= 0 && c.windup < 0) { c.windup = 0; c._windupT = 0; }
        }
        if (c.windup >= 0) {
          c.windup += dt * 2.2;
          if (c.windup >= 1) {
            c.windup = -1;
            c.cdAtk = 1.5;
            const d2 = Math.hypot(c.grupo.position.x - px, c.grupo.position.z - pz);
            if (d2 < alcance + 0.7) bus.emit('dano-jogador', { dano: c.esp.dano, de: c });
          }
        }
      } else if (c.estado === 'fugir') {
        const dist = Math.max(0.1, distP);
        const vel = c.esp.vel * 1.15 * dt;
        this._mover(c, ((dx - px) / dist) * vel, ((dz - pz) / dist) * vel);
        c.andando = 1;
        c.olhar = Math.atan2(dx - px, dz - pz);
        if (dist > 46) c.estado = 'vagar';
      } else {
        // vagar
        c.tVagar -= dt;
        if (c.tVagar <= 0 || !c.alvoPonto) {
          c.tVagar = rng.range(3, 7);
          c.alvoPonto = new THREE.Vector3(
            c.casa.x + rng.range(-16, 16), 0, c.casa.z + rng.range(-16, 16));
        }
        const dxa = c.alvoPonto.x - dx, dza = c.alvoPonto.z - dz;
        const d = Math.hypot(dxa, dza);
        if (d > 1.5) {
          const vel = c.esp.vel * 0.35 * dt;
          this._mover(c, (dxa / d) * vel, (dza / d) * vel);
          c.andando = 0.5;
          c.olhar = Math.atan2(dxa, dza);
        } else c.andando = 0;
        // tatu se agacha perto do perigo
        if (c.esp.agacha && distP < 9 && noite) c.agachado = true;
        else if (c.esp.agacha) c.agachado = distP < 7;
      }

      // tatu agachado = imune a andar
      c.vis.update(t, dt, {
        andando: c.agachado ? 0 : (c.andando || 0),
        olhar: c.olhar, agachado: c.agachado,
        atacando: c.windup >= 0 ? c.windup : undefined,
      });
    }
  },

  _iaBoss(c, dt, px, pz, t) {
    const g = c.grupo;
    const dx = g.position.x, dz = g.position.z;
    const dist = Math.hypot(px - dx, pz - dz);
    c.olhar = Math.atan2(px - dx, pz - dz);
    const alcance = c.esp.tam + 1.4;

    if (!c._atk) {
      if (dist > alcance) {
        const vel = c.esp.vel * dt;
        this._mover(c, ((px - dx) / dist) * vel, ((pz - dz) / dist) * vel);
        c.andando = 1;
      } else {
        c.andando = 0;
        if (c.cdAtk <= 0) { c._atk = { fase: 'wind', t: 0 }; Audio.sfx('rugido', 0.8); }
      }
      c.windup = -1;
    } else if (c._atk.fase === 'wind') {
      // telegrafia: encolhe/agarra
      c._atk.t += dt * 1.7;
      c.andando = 0;
      if (c._atk.t >= 1) {
        if (dist > 7.5) c._atk = { fase: 'dash', t: 0, hit: false };
        else c._atk = { fase: 'sweep', t: 0, hit: false };
      }
    } else if (c._atk.fase === 'dash') {
      c._atk.t += dt;
      const vel = 14 * dt;
      this._mover(c, Math.sin(c.olhar) * vel, Math.cos(c.olhar) * vel);
      c.andando = 1;
      if (!c._atk.hit && dist < c.esp.tam + 1.8) {
        c._atk.hit = true;
        bus.emit('dano-jogador', { dano: c.esp.dano * 0.8, de: c });
        VFX.poeira(new THREE.Vector3(dx, 0.6, dz), 6);
      }
      if (c._atk.t >= 0.75) { c._atk = null; c.cdAtk = 2.4; }
    } else if (c._atk.fase === 'sweep') {
      c._atk.t += dt * 2.6;
      c.andando = 0;
      if (!c._atk.hit && c._atk.t >= 0.4) {
        c._atk.hit = true;
        VFX.poeira(new THREE.Vector3(dx, 0.5, dz), 12);
        Audio.sfx('pancada');
        if (dist < 6.8) bus.emit('dano-jogador', { dano: c.esp.dano, de: c });
      }
      if (c._atk.t >= 1) { c._atk = null; c.cdAtk = 2.1; }
    }

    // progresso p/ animação
    c.windup = c._atk
      ? (c._atk.fase === 'wind' ? c._atk.t * 0.35 : c._atk.fase === 'dash' ? 0.65 : 0.92)
      : -1;
  },

  _mover(c, ax, az) {
    const g = c.grupo;
    let nx = g.position.x + ax, nz = g.position.z + az;
    if (World.bloqueado(nx, g.position.z, c.esp.tam * 0.6)) nx = g.position.x;
    if (World.bloqueado(nx, nz, c.esp.tam * 0.6)) nz = g.position.z;
    g.position.x = nx; g.position.z = nz;
    g.position.y = World.deckY(nx, nz);
    g.userData.baseY = World.deckY(nx, nz);
  },

  // ───────── save ─────────
  serializar() {
    return this.lista.filter(c => c.tamada && c.vivo).map(c => ({
      chave: c.chave, x: c.grupo.position.x, z: c.grupo.position.z,
      hp: c.hp, seguindo: c.seguindo,
    }));
  },

  restaurar(arr) {
    for (const d of arr || []) this.nova(d.chave, d.x, d.z, { tamada: true, hp: d.hp });
  },

  limpar() {
    for (const c of this.lista) cena?.remove(c.grupo);
    this.lista = [];
    this._bossTentou = false;
    seq = 1;
  },
};
