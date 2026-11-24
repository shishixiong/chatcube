#!/usr/bin/env python3
"""Fetch the polyfork Open Plan kit (models + whole-kit scene) for offline packing.

Usage:
  POLYFORK_API_KEY=... python3 tools/open-plan-assets/fetch_kit.py

The key is a free-account API key; it is only used to download the kit zip and is
never written to disk. This download is for manual reference/measurement only;
the shipped build uses the public part GLBs and never reads the zip.

License note: the Open Plan scene.glb says "Polyfork licence, not CC BY", so it is
NOT an input to the shipped build. Part GLBs are CC BY 4.0 (our choice). This zip
download is only for manual reference/measurement; the build pipeline neither reads
nor ships scene.glb, LAYOUT.json, PARTS.json or the .mjs modules.
"""
import gzip
import json
import os
import sys
import time
import urllib.request
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
RAW = HERE / 'raw'
KIT = RAW / 'kit'
KIT_ID = 'open-plan-b2ebd3'
ZIP_URL = f'https://polyfork.dev/dl/kit-{KIT_ID}.zip'
API_URL = f'https://polyfork.dev/api/assets?kit={KIT_ID}&per_page=100'
UA = 'chatcube-open-plan-assets/1.0 (+https://github.com/chatcube)'
EXPECTED_GLB = 61


def fetch(url: str, api_key: str = '', timeout: int = 240, attempts: int = 5) -> bytes:
    last = None
    headers = {'User-Agent': UA, 'Accept-Encoding': 'gzip'}
    if api_key:
        headers['Authorization'] = f'Bearer {api_key}'
    for i in range(attempts):
        try:
            req = urllib.request.Request(url, headers=headers)
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                raw = resp.read()
                if resp.headers.get('Content-Encoding') == 'gzip':
                    raw = gzip.decompress(raw)
                return raw
        except Exception as exc:  # noqa: BLE001 - report and retry
            last = exc
            print(f'  fetch attempt {i + 1}/{attempts} failed: {exc}', file=sys.stderr)
            time.sleep(2 * (i + 1))
    raise SystemExit(f'cannot fetch {url}: {last}')


def main() -> int:
    api_key = os.environ.get('POLYFORK_API_KEY', '').strip()
    if not api_key:
        raise SystemExit(
            'POLYFORK_API_KEY is required (free polyfork account key). '
            'Run: POLYFORK_API_KEY=... python3 tools/open-plan-assets/fetch_kit.py')

    RAW.mkdir(parents=True, exist_ok=True)
    zip_path = RAW / 'kit.zip'
    print(f'downloading {ZIP_URL} ...')
    zip_path.write_bytes(fetch(ZIP_URL, api_key=api_key))

    with zipfile.ZipFile(zip_path) as zf:
        names = zf.namelist()
        glbs = [n for n in names if n.endswith('.glb') and n != 'scene.glb']
        if len(glbs) != EXPECTED_GLB:
            raise SystemExit(f'kit zip has {len(glbs)} part GLBs, expected {EXPECTED_GLB}')
        for required in ('scene.glb', 'kit.json'):
            if required not in names:
                raise SystemExit(f'kit zip is missing {required}')
        KIT.mkdir(parents=True, exist_ok=True)
        zf.extractall(KIT)
        kit_json = json.loads((KIT / 'kit.json').read_text(encoding='utf-8'))

    parts = sorted(kit_json.get('classes', {}).keys())
    if len(parts) != EXPECTED_GLB:
        raise SystemExit(f'kit.json lists {len(parts)} parts, expected {EXPECTED_GLB}')

    api = json.loads(fetch(API_URL).decode('utf-8'))
    (KIT / 'parts-api.json').write_text(
        json.dumps(api, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')

    # Informational only: the zip's LAYOUT count is never an input to the build.
    layout_path = KIT / 'LAYOUT.json'
    if layout_path.exists():
        rows = json.loads(layout_path.read_text(encoding='utf-8'))
        print(f'kit reports {len(rows)} placements (not used by the build)')

    print(f'KIT OK {len(glbs)} parts')
    return 0


if __name__ == '__main__':
    sys.exit(main())
