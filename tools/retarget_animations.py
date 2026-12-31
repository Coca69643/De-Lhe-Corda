#!/usr/bin/env python3
"""Refaz o retarget das animações da Lia (rigify DEF-* do Universal Animation
Library → Biped Bip01* do Rocketbox Female_Adult_04) fazendo do jeito certo:

  rotação em espaço de MUNDO, conjugada pela pose de descanso, convertida de
  volta para o espaço local sob os pais ANIMADOS do alvo. As translações e
  escalas locais do alvo ficam PRESAS na pose de descanso — os comprimentos
  dos ossos não podem mudar (a v1/v2.2 copiava translações/escalas do rig
  fonte e o mesh esticava até 4×, como se vê nas prints).

Uso:
  python3 tools/retarget_animations.py <AnimationLibrary.gltf> <entrada.glb> [<entrada.glb> ...]

Escreve <saída>.fixed.glb ao lado de cada entrada (não sobrescreve o original;
o chamador decide o destino).
"""

import json
import struct
import sys

import numpy as np

# fonte (UAL/Rigify) → alvo (Rocketbox Biped)
BONES = {
    "root": "Bip01",
    "DEF-hips": "Bip01 Pelvis",
    "DEF-spine.001": "Bip01 Spine",
    "DEF-spine.002": "Bip01 Spine1",
    "DEF-spine.003": "Bip01 Spine2",
    "DEF-neck": "Bip01 Neck",
    "DEF-head": "Bip01 Head",
    "DEF-shoulder.L": "Bip01 L Clavicle",
    "DEF-upper_arm.L": "Bip01 L UpperArm",
    "DEF-forearm.L": "Bip01 L Forearm",
    "DEF-hand.L": "Bip01 L Hand",
    "DEF-thigh.L": "Bip01 L Thigh",
    "DEF-shin.L": "Bip01 L Calf",
    "DEF-foot.L": "Bip01 L Foot",
    "DEF-toe.L": "Bip01 L Toe0",
    "DEF-shoulder.R": "Bip01 R Clavicle",
    "DEF-upper_arm.R": "Bip01 R UpperArm",
    "DEF-forearm.R": "Bip01 R Forearm",
    "DEF-hand.R": "Bip01 R Hand",
    "DEF-thigh.R": "Bip01 R Thigh",
    "DEF-shin.R": "Bip01 R Calf",
    "DEF-foot.R": "Bip01 R Foot",
    "DEF-toe.R": "Bip01 R Toe0",
    # dedos: .01 proximal → FingerN, .02 → FingerN1, .03 → FingerN2
    "DEF-thumb.01.L": "Bip01 L Finger0", "DEF-thumb.02.L": "Bip01 L Finger01", "DEF-thumb.03.L": "Bip01 L Finger02",
    "DEF-f_index.01.L": "Bip01 L Finger1", "DEF-f_index.02.L": "Bip01 L Finger11", "DEF-f_index.03.L": "Bip01 L Finger12",
    "DEF-f_middle.01.L": "Bip01 L Finger2", "DEF-f_middle.02.L": "Bip01 L Finger21", "DEF-f_middle.03.L": "Bip01 L Finger22",
    "DEF-f_ring.01.L": "Bip01 L Finger3", "DEF-f_ring.02.L": "Bip01 L Finger31", "DEF-f_ring.03.L": "Bip01 L Finger32",
    "DEF-f_pinky.01.L": "Bip01 L Finger4", "DEF-f_pinky.02.L": "Bip01 L Finger41", "DEF-f_pinky.03.L": "Bip01 L Finger42",
    "DEF-thumb.01.R": "Bip01 R Finger0", "DEF-thumb.02.R": "Bip01 R Finger01", "DEF-thumb.03.R": "Bip01 R Finger02",
    "DEF-f_index.01.R": "Bip01 R Finger1", "DEF-f_index.02.R": "Bip01 R Finger11", "DEF-f_index.03.R": "Bip01 R Finger12",
    "DEF-f_middle.01.R": "Bip01 R Finger2", "DEF-f_middle.02.R": "Bip01 R Finger21", "DEF-f_middle.03.R": "Bip01 R Finger22",
    "DEF-f_ring.01.R": "Bip01 R Finger3", "DEF-f_ring.02.R": "Bip01 R Finger31", "DEF-f_ring.03.R": "Bip01 R Finger32",
    "DEF-f_pinky.01.R": "Bip01 R Finger4", "DEF-f_pinky.02.R": "Bip01 R Finger41", "DEF-f_pinky.03.R": "Bip01 R Finger42",
}

# jogo → clipe no Universal Animation Library
CLIPS = {
    "idle": "Idle_Loop",
    "walk": "Walk_Loop",
    "run": "Jog_Fwd_Loop",
    "jump": "Jump_Start",
    "fall": "Jump_Loop",
    "land": "Jump_Land",
    "pick": "PickUp_Table",
    "strike": "Sword_Attack",
    "swim": "Swim_Fwd_Loop",
    "swim_idle": "Swim_Idle_Loop",
}

FPS = 30.0


def load_glb(path):
    data = open(path, "rb").read()
    magic, _version, _length = struct.unpack_from("<III", data, 0)
    assert magic == 0x46546C67, "não é GLB"
    off = 12
    chunks = []
    while off < len(data):
        clen, ctype = struct.unpack_from("<II", data, off)
        chunks.append((ctype, data[off + 8: off + 8 + clen]))
        off += 8 + clen
    js = json.loads(chunks[0][1])
    return js, (chunks[1][1] if len(chunks) > 1 else b""), chunks[0][1]


def accessor_data(js, bin_data, ai):
    a = js["accessors"][ai]
    bv = js["bufferViews"][a["bufferView"]]
    start = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    ncomp = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
    ct = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16,
          5125: np.uint32, 5126: np.float32}[a["componentType"]]
    arr = np.frombuffer(bin_data, dtype=ct, count=a["count"] * ncomp,
                        offset=start).reshape(a["count"], ncomp).astype(np.float64)
    return arr


def trs(node):
    t = np.array(node.get("translation", [0.0, 0.0, 0.0]), dtype=np.float64)
    q = np.array(node.get("rotation", [0.0, 0.0, 0.0, 1.0]), dtype=np.float64)
    q /= np.linalg.norm(q) + 1e-12
    s = np.array(node.get("scale", [1.0, 1.0, 1.0]), dtype=np.float64)
    return t, q, s


def qmat(q):
    x, y, z, w = q
    return np.array([
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]], dtype=np.float64)


def qmul(a, b):
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return np.array([
        aw * bx + ax * bw + ay * bz - az * by,
        aw * by - ax * bz + ay * bw + az * bx,
        aw * bz + ax * by - ay * bx + az * bw,
        aw * bw - ax * bx - ay * by - az * bz])


def qinv(q):
    return np.array([-q[0], -q[1], -q[2], q[3]]) / (np.dot(q, q) + 1e-12)


def slerp(a, b, t):
    if np.dot(a, b) < 0.0:
        b = -b
    d = np.dot(a, b)
    if d > 0.9995:
        v = a * (1.0 - t) + b * t
        return v / np.linalg.norm(v)
    th = np.arccos(np.clip(d, -1.0, 1.0))
    return (a * np.sin((1.0 - t) * th) + b * np.sin(t * th)) / np.sin(th)


class Rig:
    """Árvore de nós com pose de descanso e utilidades de avaliação."""

    def __init__(self, js, bin_data):
        self.js = js
        self.nodes = js["nodes"]
        self.parent = {}
        for i, node in enumerate(self.nodes):
            for c in node.get("children", []):
                self.parent[c] = i
        self.name_to_idx = {node.get("name"): i for i, node in enumerate(self.nodes)}
        self.rest = [trs(node) for node in self.nodes]
        self.rest_world = self._world(self.rest)

    def _world(self, locals_):
        n = len(locals_)
        world = [None] * n

        def build(i):
            if world[i] is not None:
                return world[i]
            t, q, s = locals_[i]
            m = np.eye(4)
            m[:3, :3] = qmat(q) * s
            m[:3, 3] = t
            p = self.parent.get(i)
            world[i] = (build(p) @ m) if p is not None else m
            return world[i]

        for i in range(n):
            build(i)
        return world

    def channels(self, anim):
        """node → path → (tempos, valores)"""
        out = {}
        for ch, smp in zip(anim["channels"], anim["samplers"]):
            node = ch["target"]["node"]
            path = ch["target"]["path"]
            t = accessor_data(self.js, self.bin_data, smp["input"]).flatten()
            v = accessor_data(self.js, self.bin_data, smp["output"])
            out.setdefault(node, {})[path] = (t, v)
        return out

    def duration(self, anim):
        best = 0.0
        for smp in anim["samplers"]:
            t = accessor_data(self.js, self.bin_data, smp["input"]).flatten()
            best = max(best, float(t[-1]) if len(t) else 0.0)
        return best


def evaluate(rig, anim, grid):
    """Avalia as rotações do clipe nos tempos de `grid`.
    Devolve world_quat[k][node] (quaternião de mundo). Translações e escalas
    não afetam a composição de ROTAÇÕES — ficam de fora."""
    chans = rig.channels(anim)
    n = len(rig.nodes)
    rot = [None] * n
    for i in range(n):
        if "rotation" not in chans.get(i, {}):
            continue
        tt, vv = chans[i]["rotation"]
        vv = vv / (np.linalg.norm(vv, axis=1, keepdims=True) + 1e-12)
        out = []
        for u in grid:
            if u <= tt[0]:
                out.append(vv[0])
                continue
            if u >= tt[-1]:
                out.append(vv[-1])
                continue
            k = int(np.searchsorted(tt, u)) - 1
            span = tt[k + 1] - tt[k]
            f = 0.0 if span <= 0.0 else (u - tt[k]) / span
            out.append(slerp(vv[k], vv[k + 1], float(f)))
        rot[i] = np.array(out)
    world_quat_at = []
    for k in range(len(grid)):
        wq = [None] * n

        def build(i):
            if wq[i] is not None:
                return wq[i]
            lq = rot[i][k] if rot[i] is not None else rig.rest[i][1]
            p = rig.parent.get(i)
            if p is None:
                wq[i] = lq
            else:
                wq[i] = qmul(build(p), lq)
            return wq[i]

        for i in range(n):
            build(i)
        world_quat_at.append(wq)
    return world_quat_at


def rest_world_quat(rig):
    n = len(rig.nodes)
    out = [None] * n

    def build(i):
        if out[i] is not None:
            return out[i]
        _t, q, _s = rig.rest[i]
        p = rig.parent.get(i)
        out[i] = q if p is None else qmul(build(p), q)
        return out[i]

    for i in range(n):
        build(i)
    return out


def retarget_clip(src, dst, src_rig, dst_rig, src_anim, dst_name):
    dur = src_rig.duration(src_anim)
    n_keys = max(2, int(dur * FPS) + 1)
    grid = np.linspace(0.0, dur, n_keys)
    src_world_quats = evaluate(src_rig, src_anim, grid)
    src_rest_q = rest_world_quat(src_rig)
    dst_rest_q = rest_world_quat(dst_rig)
    # local do alvo por tempo: T e S presos no descanso; R retargetada
    dst_animated = set(BONES.values())
    dst_idx = dst_rig.name_to_idx
    src_idx = src_rig.name_to_idx
    # mundo animado do alvo por tempo (para converter de volta a local)
    parent = dst_rig.parent
    world_anim = []

    for k in range(n_keys):
        wq = [None] * len(dst_rig.nodes)

        def build(i):
            if wq[i] is not None:
                return wq[i]
            node = dst_rig.nodes[i]
            p = parent.get(i)
            name = node.get("name")
            q_rest = dst_rig.rest[i][1]
            if name in dst_animated:
                # acha a fonte
                src_name = next((s for s, d in BONES.items() if d == name), None)
                j = src_idx[src_name]
                qs = src_world_quats[k][j]
                qs0 = src_rest_q[j]
                qt0 = dst_rest_q[i]
                # mundo do alvo = mundo da fonte conjugado pelos descansos
                delta = qmul(qs, qinv(qs0))
                wq[i] = qmul(delta, qt0)
            else:
                if p is None:
                    wq[i] = dst_rest_q[i]
                else:
                    wq[i] = qmul(build(p), q_rest)
            return wq[i]

        for i in range(len(dst_rig.nodes)):
            build(i)
        world_anim.append(wq)

    # canais locais do alvo
    channels = []
    for i, node in enumerate(dst_rig.nodes):
        name = node.get("name")
        if name not in dst_animated:
            continue
        p = parent.get(i)
        local_q = []
        for k in range(n_keys):
            if p is None:
                local_q.append(world_anim[k][i])
            else:
                local_q.append(qmul(qinv(world_anim[k][p]), world_anim[k][i]))
        channels.append((i, np.array(local_q)))

    # empacotar GLB: reaproveita o BIN; anexa os novos dados no fim
    return grid, channels


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        sys.exit(1)
    src_path = sys.argv[1]
    src_js = json.load(open(src_path))
    src_bin = open(src_path.rsplit(".gltf", 1)[0] + ".bin", "rb").read()
    src_rig = Rig(src_js, src_bin)
    src_rig.bin_data = src_bin

    for glb_path in sys.argv[2:]:
        js, bin_data, json_bytes = load_glb(glb_path)
        dst_rig = Rig(js, bin_data)
        dst_rig.bin_data = bin_data
        anims = []
        buffer = bytearray(bin_data)
        views = list(js["bufferViews"])
        accessors = list(js["accessors"])
        animations = []

        def put_accessor(data, acc_type):
            nonlocal buffer
            data = np.ascontiguousarray(data, dtype=np.float32)
            if acc_type == "SCALAR":
                data = data.flatten()
            pad = (4 - (len(buffer) % 4)) % 4
            buffer += b"\x00" * pad
            offset = len(buffer)
            buffer += data.tobytes()
            views.append({"buffer": 0, "byteOffset": offset, "byteLength": data.nbytes})
            acc = {"bufferView": len(views) - 1, "componentType": 5126,
                   "count": int(data.shape[0]), "type": acc_type}
            if acc_type == "SCALAR":
                acc["min"] = [float(data.min())]
                acc["max"] = [float(data.max())]
            accessors.append(acc)
            return len(accessors) - 1

        for dst_name, src_name in CLIPS.items():
            src_anim = next((a for a in src_js["animations"] if a["name"] == src_name), None)
            if src_anim is None:
                print("aviso: clipe %s não encontrado na fonte" % src_name)
                continue
            grid, channels = retarget_clip(src_rig, dst_rig, src_rig, dst_rig, src_anim, dst_name)
            times = put_accessor(grid, "SCALAR")
            samplers = []
            anim_channels = []
            for node, quats in channels:
                out = put_accessor(quats, "VEC4")
                samplers.append({"input": times, "output": out, "interpolation": "LINEAR"})
                anim_channels.append({"sampler": len(samplers) - 1,
                                      "target": {"node": node, "path": "rotation"}})
            animations.append({"name": dst_name, "samplers": samplers, "channels": anim_channels})
            print("  %-10s ← %-16s %d ossos, %d chaves" % (dst_name, src_name, len(channels), len(grid)))

        js["animations"] = animations
        js["bufferViews"] = views
        js["accessors"] = accessors
        js["buffers"] = [{"byteLength": len(buffer)}]
        new_json = json.dumps(js, separators=(",", ":")).encode("utf-8")
        pad = (4 - (len(new_json) % 4)) % 4
        new_json += b" " * pad
        out_path = glb_path.rsplit(".glb", 1)[0] + ".fixed.glb"
        with open(out_path, "wb") as f:
            f.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(new_json) + 8 + len(buffer)))
            f.write(struct.pack("<II", len(new_json), 0x4E4F534A))
            f.write(new_json)
            f.write(struct.pack("<II", len(buffer), 0x004E4942))
            f.write(buffer)
        print("escrito", out_path)


if __name__ == "__main__":
    main()
