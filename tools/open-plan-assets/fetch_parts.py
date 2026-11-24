#!/usr/bin/env python3
"""Download the 55 CC BY Open Plan part GLBs listed in word-parts.json.

Usage: python3 tools/open-plan-assets/fetch_parts.py
No key, no kit zip: every part's .glb answers 200 anonymously on /cdn.
"""
import gzip
import json
import sys
import time
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
RAW = HERE / 'raw' / 'glb'
WORD_PARTS = HERE / 'word-parts.json'
UA = 'chatcube-open-plan-assets/1.0 (+https://github.com/chatcube)'
CDN = 'https://polyfork.dev/cdn/{}.glb'


def fetch(url: str, timeout: int = 180, attempts: int = 5) -> bytes:
    last = None
    for i in range(attempts):
        try:
            req = urllib.request.Request(url, headers={'User-Agent': UA, 'Accept-Encoding': 'gzip'})
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                raw = resp.read()
                if resp.headers.get('Content-Encoding') == 'gzip':
                    raw = gzip.decompress(raw)
                return raw
        except Exception as exc:  # noqa: BLE001 - report and retry
            last = exc
            print(f'  attempt {i + 1}/{attempts} failed: {exc}', file=sys.stderr)
            time.sleep(2 * (i + 1))
    raise SystemExit(f'cannot fetch {url}: {last}')


def main() -> int:
    parts = json.loads(WORD_PARTS.read_text(encoding='utf-8'))
    if len(parts) != 55:
        raise SystemExit(f'word-parts.json lists {len(parts)} parts, expected 55')
    RAW.mkdir(parents=True, exist_ok=True)
    downloaded = 0
    for item in parts:
        part = item['part']
        target = RAW / f'{part}.glb'
        if target.exists() and target.stat().st_size > 0:
            continue
        print(f'downloading {part} ...')
        target.write_bytes(fetch(CDN.format(part)))
        downloaded += 1
    present = [p for p in parts if (RAW / f"{p['part']}.glb").exists()]
    if len(present) != 55:
        raise SystemExit(f'only {len(present)}/55 part GLBs present')
    print(f'PARTS OK: 55/55 present ({downloaded} downloaded this run)')
    return 0


if __name__ == '__main__':
    sys.exit(main())
