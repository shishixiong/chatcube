#!/usr/bin/env python3
"""Pack optimized preview GLBs into base64 JS data files + manifest + credits.

Usage: python3 tools/christmas-assets/pack.py
"""
import base64
import json
import shutil
import struct
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
OPT = HERE / 'optimized'
OUT = ROOT / 'entry/src/main/resources/rawfile/christmas3d'
MODELS = OUT / 'assets/models'
VENDOR_SRC = ROOT / 'entry/src/main/resources/rawfile/airport3d/assets/vendor'
VENDOR_DST = OUT / 'assets/vendor'
BUDGET_BYTES = 16 * 1024 * 1024


def glb_ok(path: Path) -> bool:
    try:
        data = path.read_bytes()
        if len(data) < 12:
            return False
        magic, version, total = struct.unpack('<III', data[:12])
        return magic == 0x46546C67 and version == 2 and total == len(data)
    except OSError:
        return False


def triangles(path: Path) -> int:
    data = path.read_bytes()
    jlen, jtype = struct.unpack('<II', data[12:20])
    if jtype != 0x4E4F534A:
        return 0
    j = json.loads(data[20:20 + jlen].decode('utf-8'))
    total = 0
    for mesh in j.get('meshes', []):
        for prim in mesh.get('primitives', []):
            idx = prim.get('indices')
            if idx is None:
                continue
            total += j['accessors'][idx]['count'] // 3
    return total


def main() -> int:
    manifest = json.loads((HERE / 'manifest.json').read_text(encoding='utf-8'))
    MODELS.mkdir(parents=True, exist_ok=True)

    packed = []
    credits = [
        '3D models: Polyfork Christmas Village Kit (https://polyfork.dev/kit/christmas-village-fbc27a)',
        'License: CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/)',
        'Changes: bundled offline as base64, animations resampled to 15 fps, repacked as JS data files, rendered with flat shading.',
        '',
    ]
    missing = []
    total_b64 = 0

    for entry in manifest:
        asset_id = entry['assetId']
        src = OPT / f'{asset_id}.glb'
        if not src.exists() or not glb_ok(src):
            missing.append(asset_id)
            continue
        b64 = base64.b64encode(src.read_bytes()).decode('ascii')
        total_b64 += len(b64)
        js = (
            "window.CHRISTMAS_MODELS = window.CHRISTMAS_MODELS || {};\n"
            f"window.CHRISTMAS_MODELS['{asset_id}'] = '{b64}';\n"
        )
        (MODELS / f'{asset_id}.js').write_text(js, encoding='ascii')
        tris = triangles(src) or entry.get('triangles', 0)
        packed.append({
            'id': asset_id,
            'file': f'assets/models/{asset_id}.js',
            'wordId': entry.get('wordId', ''),
            'triangles': tris,
            'scale': float(entry.get('scale', 1.0)),
        })
        credits.append(
            f"{entry['title']} by Polyfork (https://polyfork.dev/asset/{asset_id}), CC BY 4.0")

    if missing:
        print('MISSING optimized GLBs for: ' + ' '.join(missing), file=sys.stderr)
        print('Re-run download.py and optimize_anim.py.', file=sys.stderr)
        return 1

    (OUT / 'assets/models-manifest.js').write_text(
        'window.ChristmasModelManifest = ' +
        json.dumps(packed, ensure_ascii=False, indent=2) + ';\n',
        encoding='utf-8')
    (OUT / 'credits.txt').write_text('\n'.join(credits) + '\n', encoding='utf-8')

    if VENDOR_SRC.exists():
        if VENDOR_DST.exists():
            shutil.rmtree(VENDOR_DST)
        shutil.copytree(VENDOR_SRC, VENDOR_DST)

    if total_b64 > BUDGET_BYTES:
        print(f'OVER BUDGET base64 {total_b64 / 1e6:.1f}MB > 16.0MB', file=sys.stderr)
        return 1

    words = [p for p in packed if p['wordId']]
    print(f'PACK OK {len(packed)} assets, {len(words)} words, base64 {total_b64 / 1e6:.1f}MB')
    return 0


if __name__ == '__main__':
    sys.exit(main())
