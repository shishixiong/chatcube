#!/usr/bin/env python3
"""Derive the official Cozy Farm placement layout from the kit's scene.glb.

Usage: python3 tools/cozy-farm-assets/build_layout.py

Reads only scene.glb (CC BY 4.0 "whole-kit scene") — never LAYOUT.json or the
layout API, whose text/data polyfork excludes from CC BY.
"""
import json
import math
import struct
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
SCENE = HERE / 'raw' / 'kit' / 'scene.glb'
KIT_JSON = HERE / 'raw' / 'kit' / 'kit.json'
FIXES = HERE / 'placement-fixes.json'
OUT = ROOT / 'entry/src/main/resources/rawfile/cozyfarm3d/assets/cozy-layout.js'

EXPECTED_PLACEMENTS = 617
EXPECTED_PARTS = 60
MAX_FIXES = 20


def scene_json(path: Path) -> dict:
    data = path.read_bytes()
    jlen, jtype = struct.unpack_from('<II', data, 12)
    if jtype != 0x4E4F534A:
        raise ValueError('scene.glb first chunk is not JSON')
    return json.loads(data[20:20 + jlen].decode('utf-8'))


def decompose(matrix: list[float]) -> tuple[float, float, float, float, float, float, float]:
    """Column-major 4x4 -> (x, y, z, rx, ry, rz, s) with degrees, XYZ Euler."""
    m = matrix
    tx, ty, tz = m[12], m[13], m[14]
    sx = math.sqrt(m[0] ** 2 + m[1] ** 2 + m[2] ** 2)
    sy = math.sqrt(m[4] ** 2 + m[5] ** 2 + m[6] ** 2)
    sz = math.sqrt(m[8] ** 2 + m[9] ** 2 + m[10] ** 2)
    if sx == 0 or sy == 0 or sz == 0:
        return tx, ty, tz, 0.0, 0.0, 0.0, 1.0
    # Normalized rotation columns (three.js te[0..10]).
    m11, m21, m31 = m[0] / sx, m[1] / sx, m[2] / sx
    m12, m22, m32 = m[4] / sy, m[5] / sy, m[6] / sy
    m13, m23, m33 = m[8] / sz, m[9] / sz, m[10] / sz

    clamp = max(-1.0, min(1.0, m13))
    ry = math.asin(clamp)
    if abs(m13) < 0.9999999:
        rx = math.atan2(-m23, m33)
        rz = math.atan2(-m12, m11)
    else:
        rx = math.atan2(m32, m22)
        rz = 0.0

    s = (sx + sy + sz) / 3.0
    return (tx, ty, tz,
            math.degrees(rx), math.degrees(ry), math.degrees(rz), s)


def clean(value: float) -> float:
    value = round(value, 1)
    return 0.0 if abs(value) < 0.05 else value


def main() -> int:
    if not SCENE.exists():
        raise SystemExit(f'missing {SCENE}; run fetch_kit.py first')
    doc = scene_json(SCENE)
    classes = json.loads(KIT_JSON.read_text(encoding='utf-8'))['classes']
    part_keys = set(classes.keys())

    roots = doc.get('scenes', [{}])[0].get('nodes', [])
    if not roots:
        raise SystemExit('scene.glb has no scene root')
    root = doc['nodes'][roots[0]]
    if root.get('name') != 'kit-composition':
        raise SystemExit(f'unexpected scene root: {root.get("name")}')

    placements = []
    for child_index in root.get('children', []):
        node = doc['nodes'][child_index]
        name = node.get('name', '')
        if name not in part_keys:
            continue
        matrix = node.get('matrix')
        if matrix is None:
            t = node.get('translation', [0, 0, 0])
            matrix = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, t[0], t[1], t[2], 1]
        x, y, z, rx, ry, rz, s = decompose(matrix)
        item = {'p': name, 'x': clean(x), 'y': clean(y), 'z': clean(z)}
        ry, rx, rz = clean(ry), clean(rx), clean(rz)
        if rx:
            item['rx'] = rx
        if ry:
            item['ry'] = ry
        if rz:
            item['rz'] = rz
        if abs(s - 1.0) > 0.01:
            item['s'] = round(s, 3)
        placements.append(item)

    fixes = json.loads(FIXES.read_text(encoding='utf-8')) if FIXES.exists() else []
    if len(fixes) > MAX_FIXES:
        raise SystemExit(f'placement-fixes.json has {len(fixes)} entries, max {MAX_FIXES}')
    for fix in fixes:
        idx = fix.get('index')
        if not isinstance(idx, int) or not (0 <= idx < len(placements)):
            raise SystemExit(f'placement fix index out of range: {idx}')
        item = placements[idx]
        item['x'] = clean(item['x'] + fix.get('dx', 0))
        item['y'] = clean(item['y'] + fix.get('dy', 0))
        item['z'] = clean(item['z'] + fix.get('dz', 0))
        if 'dry' in fix:
            item['ry'] = clean(item.get('ry', 0) + fix['dry'])
        if 'ds' in fix:
            item['s'] = round(item.get('s', 1.0) * fix['ds'], 3)

    if len(placements) != EXPECTED_PLACEMENTS:
        raise SystemExit(f'derived {len(placements)} placements, expected {EXPECTED_PLACEMENTS}')
    distinct = {p['p'] for p in placements}
    if len(distinct) != EXPECTED_PARTS:
        raise SystemExit(f'derived {len(distinct)} distinct parts, expected {EXPECTED_PARTS}')

    OUT.parent.mkdir(parents=True, exist_ok=True)
    body = json.dumps(placements, ensure_ascii=False, separators=(',', ':'))
    OUT.write_text(f'window.COZY_FARM_LAYOUT = {body};\n', encoding='utf-8')
    print(f'LAYOUT OK {len(placements)} placements / {len(distinct)} parts '
          f'({OUT.stat().st_size / 1024:.0f} KB)')
    return 0


if __name__ == '__main__':
    sys.exit(main())
