// Materiais toon + contorno invertido — a assinatura visual do jogo.

import * as THREE from '../../vendor/three.module.js';
import { texSombra } from './textures.js';

const COR_CONTORNO = 0x1f3a4d; // petróleo da paleta

// gradiente de 3 degraus p/ MeshToonMaterial
let _grad = null;
function gradiente() {
  if (_grad) return _grad;
  const dados = new Uint8Array([70, 70, 70, 160, 160, 160, 255, 255, 255]);
  _grad = new THREE.DataTexture(dados, 3, 1, THREE.RedFormat);
  _grad.minFilter = _grad.magFilter = THREE.NearestFilter;
  _grad.needsUpdate = true;
  return _grad;
}

const _cache = new Map();
const _objIds = new WeakMap();
let _proximoId = 1;
function idObj(o) {
  if (!_objIds.has(o)) _objIds.set(o, _proximoId++);
  return _objIds.get(o);
}
function chave(cor, opts) {
  const partes = [cor];
  for (const [k, v] of Object.entries(opts))
    partes.push(k + '=' + (v && typeof v === 'object' ? 'o' + idObj(v) : String(v)));
  return partes.join('|');
}

// material toon compartilhado por cor
export function toon(cor, opts = {}) {
  const key = chave(cor, opts);
  if (_cache.has(key)) return _cache.get(key);
  const m = new THREE.MeshToonMaterial({ color: cor, gradientMap: gradiente(), ...opts });
  _cache.set(key, m);
  return m;
}

export function basico(cor, opts = {}) {
  const key = 'b' + chave(cor, opts);
  if (_cache.has(key)) return _cache.get(key);
  const m = new THREE.MeshBasicMaterial({ color: cor, ...opts });
  _cache.set(key, m);
  return m;
}

let _matOutline = null;
export function matOutline() {
  if (!_matOutline) _matOutline = new THREE.MeshBasicMaterial({ color: COR_CONTORNO, side: THREE.BackSide });
  return _matOutline;
}

// adiciona contorno invertido como filho
export function comOutline(mesh, esp = 1.055) {
  const o = new THREE.Mesh(mesh.geometry, matOutline());
  o.scale.setScalar(esp);
  o.name = 'outline';
  o.castShadow = false; o.receiveShadow = false;
  mesh.add(o);
  return mesh;
}

// cria malha já com contorno · escala opcional nos 3 eixos
export function malha(geo, corMat, sx = 1, sy = sx, sz = sx) {
  const m = new THREE.Mesh(geo, corMat);
  m.scale.set(sx, sy, sz);
  comOutline(m, 1.055);
  return m;
}

// sombra blob (círculo macio sob entidades/props)
let _texSombra = null;
export function blobShadow(raio, opacidade = 1) {
  if (!_texSombra) _texSombra = texSombra();
  const m = new THREE.Mesh(
    new THREE.PlaneGeometry(raio * 2, raio * 2),
    new THREE.MeshBasicMaterial({ map: _texSombra, transparent: true, depthWrite: false, opacity: opacidade })
  );
  m.rotation.x = -Math.PI / 2;
  m.position.y = 0.03;
  m.renderOrder = 1;
  return m;
}
