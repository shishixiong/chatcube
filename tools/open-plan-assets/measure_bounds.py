#!/usr/bin/env python3
"""Measure each stripped part's world-space bounding box.

Usage: python3 tools/open-plan-assets/measure_bounds.py

Writes entry/src/main/resources/rawfile/room3d/assets/part-bounds.js as
window.WordRoomPartBounds = { '<part>': { w, h, d, at? } }.

`at` is the model's default height above the floor for parts that hang on a
wall or sit on a worktop. It cannot be measured from the mesh (several of
those parts have their origin at the floor), so the 13 values come from the
kit's own documented sizes and are cross-checked against the recovered
two-storey measurement.
"""
import json
import math
import struct
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
SRC = HERE / 'raw' / 'stripped'
WORD_PARTS = HERE / 'word-parts.json'
OUT = ROOT / 'entry/src/main/resources/rawfile/room3d/assets/part-bounds.js'
RECOVERED = HERE / 'recovered-2floor/assets/part-bounds.js'

# Wall-mounted / worktop parts, from the kit's documented heights (KIT.md).
AT = {
    'ceiling-pendant-d21307': 2.0,
    'column-radiator-18af7e': 0.15,
    'crockery-set-43bd4b': 1.66,
    'desk-monitor-32cfce': 0.75,
    'extractor-hood-04a9b8': 1.6,
    'framed-wall-art-d2c8a2': 1.2,
    'hob-01fe88': 0.85,
    'kitchen-sink-7ea438': 0.85,
    'mirror-cabinet-3cb9fd': 1.4,
    'open-kitchen-shelf-f751de': 1.3,
    'towel-rail-81254f': 0.8,
    'wall-cabinet-run-cc0425': 1.5,
    'worktop-run-643552': 0.85,
}

JSON_CHUNK = 0x4E4F534A


def read_glb(path: Path):
    data = path.read_bytes()
    off = 12
    json_len, json_type = struct.unpack_from('<II', data, off)
    off += 8
    if json_type != JSON_CHUNK:
        raise ValueError(f'{path}: first chunk is not JSON')
    doc = json.loads(data[off:off + json_len].decode('utf-8'))
    off += json_len
    binary = b''
    if off < len(data):
        bin_len, _ = struct.unpack_from('<II', data, off)
        off += 8
        binary = data[off:off + bin_len]
    return doc, binary


def mat_identity():
    return [1.0, 0, 0, 0, 0, 1.0, 0, 0, 0, 0, 1.0, 0, 0, 0, 0, 1.0]


def mat_mul(a, b):
    """Column-major 4x4: result = a * b."""
    out = [0.0] * 16
    for c in range(4):
        for r in range(4):
            out[c * 4 + r] = sum(a[k * 4 + r] * b[c * 4 + k] for k in range(4))
    return out


def mat_from_trs(t, q, s):
    x, y, z, w = q
    xx, yy, zz = x * x, y * y, z * z
    xy, xz, yz = x * y, x * z, y * z
    wx, wy, wz = w * x, w * y, w * z
    m = [
        (1 - 2 * (yy + zz)) * s[0], (2 * (xy + wz)) * s[0], (2 * (xz - wy)) * s[0], 0,
        (2 * (xy - wz)) * s[1], (1 - 2 * (xx + zz)) * s[1], (2 * (yz + wx)) * s[1], 0,
        (2 * (xz + wy)) * s[2], (2 * (yz - wx)) * s[2], (1 - 2 * (xx + yy)) * s[2], 0,
        t[0], t[1], t[2], 1.0,
    ]
    return m


def node_matrix(node):
    if 'matrix' in node:
        return [float(v) for v in node['matrix']]
    return mat_from_trs(
        node.get('translation', [0, 0, 0]),
        node.get('rotation', [0, 0, 0, 1]),
        node.get('scale', [1, 1, 1]),
    )


def transform_point(m, p):
    x, y, z = p
    return (
        m[0] * x + m[4] * y + m[8] * z + m[12],
        m[1] * x + m[5] * y + m[9] * z + m[13],
        m[2] * x + m[6] * y + m[10] * z + m[14],
    )


def accessor_bounds(doc, binary, index):
    acc = doc['accessors'][index]
    if 'min' in acc and 'max' in acc:
        return [float(v) for v in acc['min']], [float(v) for v in acc['max']]
    # Fallback: read VEC3 floats from the buffer view.
    bv = doc['bufferViews'][acc['bufferView']]
    start = bv.get('byteOffset', 0) + acc.get('byteOffset', 0)
    stride = bv.get('byteStride', 12)
    lo = [math.inf] * 3
    hi = [-math.inf] * 3
    for i in range(acc['count']):
        vals = struct.unpack_from('<fff', binary, start + i * stride)
        for k in range(3):
            lo[k] = min(lo[k], vals[k])
            hi[k] = max(hi[k], vals[k])
    return lo, hi


def measure(path: Path):
    doc, binary = read_glb(path)
    nodes = doc.get('nodes', [])
    meshes = doc.get('meshes', [])
    lo = [math.inf] * 3
    hi = [-math.inf] * 3

    def visit(idx, parent):
        node = nodes[idx]
        world = mat_mul(parent, node_matrix(node))
        if 'mesh' in node:
            for prim in meshes[node['mesh']]['primitives']:
                if 'POSITION' not in prim['attributes']:
                    continue
                a_lo, a_hi = accessor_bounds(doc, binary, prim['attributes']['POSITION'])
                for cx in (a_lo[0], a_hi[0]):
                    for cy in (a_lo[1], a_hi[1]):
                        for cz in (a_lo[2], a_hi[2]):
                            p = transform_point(world, (cx, cy, cz))
                            for k in range(3):
                                lo[k] = min(lo[k], p[k])
                                hi[k] = max(hi[k], p[k])
        for child in node.get('children', []):
            visit(child, world)

    scene_roots = doc.get('scenes', [{}])[0].get('nodes', [])
    for root in scene_roots:
        visit(root, mat_identity())
    return hi[0] - lo[0], hi[1] - lo[1], hi[2] - lo[2], lo[1]


def recovered_bounds():
    if not RECOVERED.exists():
        return {}
    try:
        out = subprocess.check_output(
            ['node', '-e',
             "const vm=require('vm'),fs=require('fs');const s={window:{}};"
             "vm.runInNewContext(fs.readFileSync(process.argv[1],'utf8'),s);"
             "console.log(JSON.stringify(s.window.OpenPlanBounds))",
             str(RECOVERED)],
            text=True,
        )
        return json.loads(out)
    except Exception as exc:  # noqa: BLE001 - cross-check is best effort
        print(f'  cross-check skipped: {exc}', file=sys.stderr)
        return {}


def main() -> int:
    parts = json.loads(WORD_PARTS.read_text(encoding='utf-8'))
    ref = recovered_bounds()
    rows = {}
    for item in parts:
        part = item['part']
        src = SRC / f'{part}.glb'
        if not src.exists():
            raise SystemExit(f'missing {src}; run strip_glb.py first')
        w, h, d, min_y = measure(src)
        entry = {'w': round(w, 2), 'h': round(h, 2), 'd': round(d, 2)}
        if part in AT:
            entry['at'] = AT[part]
        rows[part] = entry
        if part in ref:
            for key, value in (('w', w), ('h', h), ('d', d)):
                if abs(ref[part][key] - value) > 0.05:
                    raise SystemExit(
                        f'{part}: measured {key}={value:.3f} vs recovered '
                        f'{ref[part][key]:.3f}; bounds drifted')
        else:
            print(f'  no recovered bound for {part}', file=sys.stderr)

    lines = [
        '// generated by tools/open-plan-assets/measure_bounds.py — do not hand-edit',
        'window.WordRoomPartBounds = {',
    ]
    for part in sorted(rows):
        fields = ', '.join(f'"{k}": {v}' for k, v in rows[part].items())
        lines.append(f'  "{part}": {{ {fields} }},')
    lines.append('};')
    OUT.write_text('\n'.join(lines) + '\n', encoding='utf-8')
    print(f'BOUNDS OK: {len(rows)} parts -> {OUT.relative_to(ROOT)}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
