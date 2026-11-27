#!/usr/bin/env python3
"""Base64-pack whatever preview GLBs are already in raw/ for the dev-only model inspector.

Usage: python3 tools/construction-assets/pack_preview.py
Output: raw/packs/<id>.js  (window.CONSTRUCTION_MODELS['<id>'] = '<base64>'), git-ignored.

Unlike pack.py this never touches the shipped rawfile dir and does not require the
whole manifest to be present — it exists so models can be inspected while the CDN
download is still running.
"""
import base64
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
RAW = HERE / 'raw'
OUT = RAW / 'packs'


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    for old in OUT.glob('*.js'):
        old.unlink()
    count = 0
    for src in sorted(RAW.glob('*-preview.glb')):
        asset_id = src.name[:-len('-preview.glb')]
        if not asset_id.replace('-', '').isalnum():
            continue
        b64 = base64.b64encode(src.read_bytes()).decode('ascii')
        (OUT / f'{asset_id}.js').write_text(
            "window.CONSTRUCTION_MODELS = window.CONSTRUCTION_MODELS || {};\n"
            f"window.CONSTRUCTION_MODELS['{asset_id}'] = '{b64}';\n", encoding='ascii')
        count += 1
    print(f'PREVIEW PACKS {count}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
