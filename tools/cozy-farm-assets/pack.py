#!/usr/bin/env python3
"""Pack stripped GLBs into base64 JS data files + manifest + credits.

Usage: python3 tools/cozy-farm-assets/pack.py
"""
import base64
import json
import struct
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
RAW = HERE / 'raw' / 'stripped'
LOD = HERE / 'raw' / 'lod'
API = HERE / 'raw' / 'kit' / 'parts-api.json'
OUT = ROOT / 'entry/src/main/resources/rawfile/cozyfarm3d'
MODELS = OUT / 'assets' / 'models'
KIT_URL = 'https://polyfork.dev/kit/cozy-farm-cc979f'

# Kit part keys (zip filenames) that do not slugify to their polyfork asset title.
TITLE_ALIASES = {
    'dirt-ground-tile': 'dirt-tile',
    'grass-ground-tile': 'grass-tile',
    'produce-basket': 'basket-of-produce',
    'farm-stand': 'roadside-farm-stand',
    'farm-duck': 'duck',
    'farm-pig': 'pig',
    'farm-goat': 'goat',
    'farmhouse': 'gabled-farmhouse',
    'lantern': 'farm-lantern',
    'hoe': 'garden-hoe',
    'tomato-crop': 'staked-tomato-crop',
    'fence-gate': 'farm-gate',
    'fence-section': 'wooden-fence-section',
}


def triangles(path: Path) -> int:
    data = path.read_bytes()
    jlen, _ = struct.unpack_from('<II', data, 12)
    doc = json.loads(data[20:20 + jlen].decode('utf-8'))
    total = 0
    for mesh in doc.get('meshes', []):
        for prim in mesh.get('primitives', []):
            if 'indices' in prim:
                total += doc['accessors'][prim['indices']]['count'] // 3
    return total


def main() -> int:
    files = sorted(RAW.glob('*.glb'))
    if len(files) != 60:
        raise SystemExit(f'expected 60 stripped GLBs in {RAW}, found {len(files)}')

    api = json.loads(API.read_text(encoding='utf-8')).get('assets', [])
    by_slug = {}
    for row in api:
        asset_id = row.get('id', '')
        by_slug[asset_id.rsplit('-', 1)[0]] = row

    MODELS.mkdir(parents=True, exist_ok=True)
    for stale in MODELS.glob('*.js'):
        stale.unlink()

    manifest = []
    credits = [
        f'3D models: Polyfork Cozy Farm Kit ({KIT_URL})',
        'License: CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/)',
        "Source: the kit's whole-kit scene (scene.glb); placements read from its node transforms. "
        'polyfork LAYOUT.json data is not used or redistributed.',
        'Changes: bundled offline as base64, repacked as JS data files, animations and normals '
        'removed, skins and skin weights removed (no animation tracks remain, so the skeleton '
        'stays at its bind pose), duplicate vertices welded, rendered with flat shading, '
        'ground tiles additionally ship a resampled low-poly level of detail, '
        'cow / goat / sheep re-baked from the kit\'s own parametric modules with adjusted '
        'shape proportions (larger head and ears, shorter cow horns), brightened zone '
        'colours, and the goat\'s horns shortened along their arc after baking, '
        'other authored variation knobs (season / colorway / seed) not reproduced.',
        '',
    ]

    total = 0
    for path in files:
        part = path.stem
        b64 = base64.b64encode(path.read_bytes()).decode('ascii')
        total += len(b64)
        js = ("window.COZY_FARM_MODELS = window.COZY_FARM_MODELS || {};\n"
              f"window.COZY_FARM_MODELS['{part}'] = '{b64}';\n")
        (MODELS / f'{part}.js').write_text(js, encoding='ascii')
        entry = {
            'id': part,
            'file': f'assets/models/{part}.js',
            'triangles': triangles(path),
        }
        lod_path = LOD / f'{part}.glb'
        if lod_path.exists():
            lod_b64 = base64.b64encode(lod_path.read_bytes()).decode('ascii')
            total += len(lod_b64)
            lod_js = ("window.COZY_FARM_MODELS_LOD = window.COZY_FARM_MODELS_LOD || {};\n"
                      f"window.COZY_FARM_MODELS_LOD['{part}'] = '{lod_b64}';\n")
            (MODELS / f'{part}.lod.js').write_text(lod_js, encoding='ascii')
            entry['lod'] = {
                'file': f'assets/models/{part}.lod.js',
                'triangles': triangles(lod_path),
            }
        manifest.append(entry)
        row = by_slug.get(part) or by_slug.get(TITLE_ALIASES.get(part, ''))
        if row is None:
            raise SystemExit(f'no polyfork asset row for part {part}')
        credits.append(f"{row.get('title') or part} by Polyfork ({row.get('page')}), CC BY 4.0")

    (OUT / 'assets' / 'models-manifest.js').write_text(
        'window.CozyFarmModelManifest = '
        + json.dumps(manifest, ensure_ascii=False, indent=2) + ';\n',
        encoding='utf-8')
    (OUT / 'credits.txt').write_text('\n'.join(credits) + '\n', encoding='utf-8')

    lods = sum(1 for m in manifest if 'lod' in m)
    print(f'PACK OK {len(manifest)} models ({lods} with LOD), {total / 1e6:.2f} MB base64')
    return 0


if __name__ == '__main__':
    sys.exit(main())
