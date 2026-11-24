#!/usr/bin/env python3
"""Pack the stripped part GLBs into base64 JS modules for ArkWeb.

Usage: python3 tools/open-plan-assets/pack.py

Writes:
  entry/src/main/resources/rawfile/room3d/assets/models/<part>.js
  entry/src/main/resources/rawfile/room3d/assets/models-manifest.js
"""
import base64
import json
import struct
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
SRC = HERE / 'raw' / 'stripped'
WORD_PARTS = HERE / 'word-parts.json'
OUT_DIR = ROOT / 'entry/src/main/resources/rawfile/room3d/assets/models'
MANIFEST = ROOT / 'entry/src/main/resources/rawfile/room3d/assets/models-manifest.js'

JSON_CHUNK = 0x4E4F534A


def glb_json(path: Path) -> dict:
    data = path.read_bytes()
    off = 12
    json_len, json_type = struct.unpack_from('<II', data, off)
    off += 8
    if json_type != JSON_CHUNK:
        raise ValueError(f'{path}: first chunk is not JSON')
    return json.loads(data[off:off + json_len].decode('utf-8'))


def triangles(doc: dict) -> int:
    acc = doc.get('accessors', [])
    total = 0
    for mesh in doc.get('meshes', []):
        for prim in mesh.get('primitives', []):
            if 'indices' in prim:
                total += acc[prim['indices']]['count'] // 3
            elif 'POSITION' in prim.get('attributes', {}):
                total += acc[prim['attributes']['POSITION']]['count'] // 3
    return total


def main() -> int:
    parts = json.loads(WORD_PARTS.read_text(encoding='utf-8'))
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    manifest = []
    for item in parts:
        part = item['part']
        src = SRC / f'{part}.glb'
        if not src.exists():
            raise SystemExit(f'missing {src}; run strip_glb.py first')
        doc = glb_json(src)
        raw = base64.b64encode(src.read_bytes()).decode('ascii')
        out = OUT_DIR / f'{part}.js'
        out.write_text(
            'window.OPEN_PLAN_MODELS = window.OPEN_PLAN_MODELS || {};\n'
            f"window.OPEN_PLAN_MODELS['{part}'] = '{raw}';\n",
            encoding='utf-8',
        )
        manifest.append({
            'id': part,
            'file': f'assets/models/{part}.js',
            'triangles': triangles(doc),
        })

    lines = ['window.OPEN_PLAN_MANIFEST = [']
    for row in manifest:
        lines.append(
            '  { "id": %s, "file": %s, "triangles": %d },'
            % (json.dumps(row['id']), json.dumps(row['file']), row['triangles'])
        )
    lines.append('];')
    MANIFEST.write_text('\n'.join(lines) + '\n', encoding='utf-8')
    total = sum(row['triangles'] for row in manifest)
    size_kb = sum(f.stat().st_size for f in OUT_DIR.glob('*.js')) // 1024
    print(f'PACK OK: {len(manifest)} models / {total} triangles / {size_kb} KB')
    return 0


if __name__ == '__main__':
    sys.exit(main())
