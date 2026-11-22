#!/usr/bin/env python3
"""Resample Christmas Village GLB animations to 15 fps and rebuild the BIN.

Usage: python3 tools/christmas-assets/optimize_anim.py

Rules (see docs/superpowers/specs/2026-11-21-christmas-english-design.md §9.1):
- LINEAR samplers only (the whole kit is LINEAR)
- target 15 fps by time, original clip duration preserved
- clips already <= 15 fps are kept untouched
- Run clips are dropped; Idle / Walk / tick are kept
- the whole BIN is rebuilt from the bufferViews that remain referenced
"""
import json
import struct
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
RAW = HERE / 'raw'
OUT = HERE / 'optimized'
TARGET_FPS = 15.0
KEEP_CLIPS = {'Idle', 'Walk', 'tick'}

COMPONENTS = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT2': 4, 'MAT3': 9, 'MAT4': 16}
FORMATS = {5120: 'b', 5121: 'B', 5122: 'h', 5123: 'H', 5125: 'I', 5126: 'f'}


def read_glb(path: Path):
    data = path.read_bytes()
    if len(data) < 20:
        raise ValueError(f'{path.name}: too short')
    magic, version, total = struct.unpack('<III', data[:12])
    if magic != 0x46546C67 or version != 2 or total != len(data):
        raise ValueError(f'{path.name}: bad GLB header')
    json_len, json_type = struct.unpack('<II', data[12:20])
    if json_type != 0x4E4F534A:
        raise ValueError(f'{path.name}: first chunk is not JSON')
    j = json.loads(data[20:20 + json_len].decode('utf-8'))
    bin_off = 20 + json_len
    bin_len, bin_type = struct.unpack('<II', data[bin_off:bin_off + 8])
    if bin_type != 0x004E4942:
        raise ValueError(f'{path.name}: second chunk is not BIN')
    return j, data[bin_off + 8:bin_off + 8 + bin_len]


def write_glb(path: Path, j: dict, payload: bytes) -> None:
    json_bytes = json.dumps(j, separators=(',', ':'), ensure_ascii=False).encode('utf-8')
    json_bytes += b' ' * ((4 - len(json_bytes) % 4) % 4)
    payload += b'\x00' * ((4 - len(payload) % 4) % 4)
    total = 12 + 8 + len(json_bytes) + 8 + len(payload)
    with path.open('wb') as f:
        f.write(struct.pack('<III', 0x46546C67, 2, total))
        f.write(struct.pack('<II', len(json_bytes), 0x4E4F534A))
        f.write(json_bytes)
        f.write(struct.pack('<II', len(payload), 0x004E4942))
        f.write(payload)


def read_accessor(j: dict, payload: bytes, idx: int):
    a = j['accessors'][idx]
    bv = j['bufferViews'][a['bufferView']]
    start = bv.get('byteOffset', 0) + a.get('byteOffset', 0)
    comp = COMPONENTS[a['type']]
    fmt = FORMATS[a['componentType']]
    size = struct.calcsize('<' + fmt) * comp
    stride = bv.get('byteStride', size)
    out = []
    for i in range(a['count']):
        vals = struct.unpack_from('<' + fmt * comp, payload, start + i * stride)
        out.append(vals if comp > 1 else vals[0])
    return out


def pack_floats(values) -> bytes:
    flat = []
    for v in values:
        if isinstance(v, (tuple, list)):
            flat.extend(v)
        else:
            flat.append(v)
    return struct.pack('<' + 'f' * len(flat), *flat)


def sample_times(count: int, first: float, last: float):
    if count <= 1 or last <= first:
        return [first, last] if last > first else [first]
    times = [0.0]
    step = 1.0 / TARGET_FPS
    t = step
    while t < last - 1e-9:
        times.append(t)
        t += step
    times.append(last)
    return times


def lerp(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(len(a)))


def slerp(a, b, t):
    dot = sum(a[i] * b[i] for i in range(4))
    bb = b
    if dot < 0.0:
        bb = tuple(-x for x in b)
        dot = -dot
    if dot > 0.9995:
        return norm(lerp(a, bb, t))
    theta0 = __import__('math').acos(max(-1.0, min(1.0, dot)))
    theta = theta0 * t
    sin0 = __import__('math').sin(theta0)
    s0 = __import__('math').cos(theta) - dot * __import__('math').sin(theta) / sin0
    s1 = __import__('math').sin(theta) / sin0
    return tuple(a[i] * s0 + bb[i] * s1 for i in range(4))


def norm(q):
    length = sum(x * x for x in q) ** 0.5
    if length < 1e-9:
        return q
    return tuple(x / length for x in q)


def resample(values, times, out_times):
    result = []
    cursor = 0
    n = len(times)
    for t in out_times:
        if n == 1:
            result.append(values[0])
            continue
        while cursor < n - 2 and times[cursor + 1] < t:
            cursor += 1
        t0 = times[cursor]
        t1 = times[cursor + 1]
        alpha = 0.0 if t1 <= t0 else max(0.0, min(1.0, (t - t0) / (t1 - t0)))
        if len(values[cursor]) == 4:
            result.append(slerp(values[cursor], values[cursor + 1], alpha))
        else:
            result.append(lerp(values[cursor], values[cursor + 1], alpha))
    return result


def referenced_mesh_accessors(j: dict):
    used = set()
    for mesh in j.get('meshes', []):
        for prim in mesh.get('primitives', []):
            for idx in prim.get('attributes', {}).values():
                used.add(idx)
            if 'indices' in prim:
                used.add(prim['indices'])
    for skin in j.get('skins', []):
        if 'inverseBindMatrices' in skin:
            used.add(skin['inverseBindMatrices'])
    return used


def optimize(path: Path) -> tuple[int, int]:
    j, payload = read_glb(path)
    old_size = path.stat().st_size

    used_old_accessors = referenced_mesh_accessors(j)

    new_bvs = []
    old_bv_to_new = {}

    def new_bv(data: bytes, stride=None, target=None) -> int:
        entry = {'buffer': 0, 'byteLength': len(data)}
        if stride is not None:
            entry['byteStride'] = stride
        if target is not None:
            entry['target'] = target
        new_bvs.append({'entry': entry, 'data': data})
        return len(new_bvs) - 1

    new_accessors = []
    old_acc_to_new = {}

    def copy_old_accessor(idx: int) -> int:
        nonlocal new_accessors, old_bv_to_new
        if idx in old_acc_to_new:
            return old_acc_to_new[idx]
        a = dict(j['accessors'][idx])
        old_bv_idx = a['bufferView']
        if old_bv_idx not in old_bv_to_new:
            bv = j['bufferViews'][old_bv_idx]
            start = bv.get('byteOffset', 0)
            data = payload[start:start + bv['byteLength']]
            old_bv_to_new[old_bv_idx] = new_bv(data, bv.get('byteStride'), bv.get('target'))
        a['bufferView'] = old_bv_to_new[old_bv_idx]
        new_accessors.append(a)
        old_acc_to_new[idx] = len(new_accessors) - 1
        return old_acc_to_new[idx]

    animations = []
    for anim in j.get('animations', []):
        name = anim.get('name', '')
        if name == 'Run' or name not in KEEP_CLIPS:
            continue
        new_samplers = []
        # One resampled input accessor can be shared by all samplers of a clip.
        input_cache = {}
        for sampler in anim['samplers']:
            old_in = sampler['input']
            old_out = sampler['output']
            times = read_accessor(j, payload, old_in)
            values = read_accessor(j, payload, old_out)
            count = len(times)
            first = times[0]
            last = times[-1]
            source_fps = (count - 1) / (last - first) if count > 1 and last > first else 0.0
            interpolation = sampler.get('interpolation', 'LINEAR')

            if interpolation != 'LINEAR' or source_fps <= TARGET_FPS:
                new_in = copy_old_accessor(old_in)
                new_out = copy_old_accessor(old_out)
            else:
                out_times = sample_times(count, first, last)
                if old_in in input_cache:
                    new_in = input_cache[old_in]
                else:
                    in_data = pack_floats(out_times)
                    bv_idx = new_bv(in_data, None, 34962)
                    new_accessors.append({
                        'bufferView': bv_idx,
                        'componentType': 5126,
                        'count': len(out_times),
                        'type': 'SCALAR',
                        'min': [out_times[0]],
                        'max': [out_times[-1]],
                    })
                    new_in = len(new_accessors) - 1
                    input_cache[old_in] = new_in
                sampled = resample(values, times, out_times)
                out_type = j['accessors'][old_out]['type']
                out_data = pack_floats(sampled)
                bv_idx = new_bv(out_data, None, 34962)
                new_accessors.append({
                    'bufferView': bv_idx,
                    'componentType': 5126,
                    'count': len(sampled),
                    'type': out_type,
                })
                new_out = len(new_accessors) - 1

            new_samplers.append({
                'input': new_in,
                'output': new_out,
                'interpolation': 'LINEAR',
            })
        new_anim = dict(anim)
        new_anim['samplers'] = new_samplers
        new_anim['channels'] = [dict(ch) for ch in anim.get('channels', [])]
        animations.append(new_anim)

    # Any mesh/skin accessor not yet copied must still be copied.
    for idx in sorted(used_old_accessors):
        copy_old_accessor(idx)

    def remap_acc(idx):
        return old_acc_to_new[idx]

    # Remap mesh primitives and skins.
    for mesh in j.get('meshes', []):
        for prim in mesh.get('primitives', []):
            attrs = prim.get('attributes', {})
            prim['attributes'] = {k: remap_acc(v) for k, v in attrs.items()}
            if 'indices' in prim:
                prim['indices'] = remap_acc(prim['indices'])
    for skin in j.get('skins', []):
        if 'inverseBindMatrices' in skin:
            skin['inverseBindMatrices'] = remap_acc(skin['inverseBindMatrices'])

    j['animations'] = animations
    j['accessors'] = new_accessors

    # Build the new BIN and finalize bufferView offsets.
    bin_out = bytearray()
    final_bvs = []
    for item in new_bvs:
        while len(bin_out) % 4 != 0:
            bin_out.append(0)
        entry = dict(item['entry'])
        entry['byteOffset'] = len(bin_out)
        bin_out.extend(item['data'])
        final_bvs.append(entry)
    while len(bin_out) % 4 != 0:
        bin_out.append(0)
    j['bufferViews'] = final_bvs
    j['buffers'] = [{'byteLength': len(bin_out)}]

    out_path = OUT / (path.name.replace('-preview.glb', '.glb'))
    write_glb(out_path, j, bytes(bin_out))
    return old_size, out_path.stat().st_size


def main() -> int:
    OUT.mkdir(exist_ok=True)
    files = sorted(RAW.glob('*-preview.glb'))
    if not files:
        print(f'FAIL no GLBs in {RAW}', file=sys.stderr)
        return 1
    old_total = 0
    new_total = 0
    for f in files:
        old, new = optimize(f)
        old_total += old
        new_total += new
        print(f'OK {f.name.replace("-preview.glb", "")} {old / 1e6:.2f}MB -> {new / 1e6:.2f}MB')
    print(f'OPTIMIZE OK {len(files)} files, raw {old_total / 1e6:.1f}MB -> {new_total / 1e6:.1f}MB')
    return 0


if __name__ == '__main__':
    sys.exit(main())
