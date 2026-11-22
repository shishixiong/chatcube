#!/usr/bin/env python3
"""Download every preview GLB in manifest.json, sequentially, with retries.

Polyfork's CDN rate-limits concurrent requests, so this script deliberately
downloads one file at a time.

Usage: python3 tools/christmas-assets/download.py
Safe to re-run: complete files are skipped.
"""
import json
import struct
import sys
import time
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
RAW = HERE / 'raw'
UA = 'chatcube-christmas-assets/1.0 (+https://github.com/chatcube)'
ATTEMPTS = 6
TIMEOUT = 180
PAUSE_S = 0.4


def glb_ok(path: Path) -> bool:
    try:
        data = path.read_bytes()
        if len(data) < 12:
            return False
        magic, version, total = struct.unpack('<III', data[:12])
        return magic == 0x46546C67 and version == 2 and total == len(data)
    except OSError:
        return False


def fetch_one(asset_id: str, url: str, dest: Path) -> bool:
    if dest.exists() and glb_ok(dest):
        return True
    for i in range(ATTEMPTS):
        try:
            req = urllib.request.Request(url, headers={'User-Agent': UA})
            with urllib.request.urlopen(req, timeout=TIMEOUT) as resp:
                data = resp.read()
            dest.write_bytes(data)
            if glb_ok(dest):
                return True
        except Exception as exc:  # noqa: BLE001 - retry
            print(f'  retry {i + 1}/{ATTEMPTS} {asset_id}: {exc}', file=sys.stderr, flush=True)
        time.sleep(2 * (i + 1))
    return False


def main() -> int:
    manifest = json.loads((HERE / 'manifest.json').read_text(encoding='utf-8'))
    RAW.mkdir(exist_ok=True)
    ok = 0
    failed = []
    total = len(manifest)
    for entry in manifest:
        asset_id = entry['assetId']
        dest = RAW / f"{asset_id}-preview.glb"
        if fetch_one(asset_id, entry['previewUrl'], dest):
            ok += 1
            print(f'OK {ok}/{total} {asset_id}', flush=True)
        else:
            failed.append(asset_id)
            print(f'FAIL {asset_id}', file=sys.stderr, flush=True)
        time.sleep(PAUSE_S)

    if failed:
        print(f'FAILED {len(failed)}/{total}: ' + ' '.join(failed), file=sys.stderr)
        return 1
    print(f'DOWNLOAD OK {ok}/{total}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
