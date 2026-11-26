#!/usr/bin/env python3
"""Download every preview GLB in manifest.json, with retries and resume-by-skip.

Usage: python3 tools/construction-assets/download.py [--all-parts]
Safe to re-run: complete files are skipped. `--all-parts` fetches every part of the
kit listed in raw/assets-list.json (handy while the word list is still changing).

polyfork's CDN throttles per connection (~1-3 KB/s each) and ignores Range
requests, so throughput comes from fetching many different files at once. The
concurrency is CONSTRUCTION_FETCH_WORKERS (default 16, capped at 32).

Only the `-preview.glb` mesh is fetched. polyfork's `.mjs` source modules and the
HD editions are Polyfork-licence-only and are never downloaded by this pipeline.
"""
import json
import os
import re
import struct
import sys
import time
import urllib.request
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

HERE = Path(__file__).resolve().parent
RAW = HERE / 'raw'
UA = 'chatcube-construction-assets/1.0 (+https://github.com/chatcube)'
WORKERS = max(1, min(32, int(os.environ.get('CONSTRUCTION_FETCH_WORKERS', '16'))))
ATTEMPTS = 6
# Socket timeout. The CDN also stalls connections outright (no bytes at all), so keep this
# short enough that a stalled connection is retried instead of blocking a worker.
TIMEOUT = max(20, int(os.environ.get('CONSTRUCTION_FETCH_TIMEOUT', '120')))
ID_RE = re.compile(r'^[a-z0-9]+(?:-[a-z0-9]+)*-[0-9a-f]{6}$')


def glb_ok(path: Path) -> bool:
    try:
        data = path.read_bytes()
        if len(data) < 12:
            return False
        magic, version, total = struct.unpack('<III', data[:12])
        return magic == 0x46546C67 and version == 2 and total == len(data)
    except OSError:
        return False


def fetch_one(asset_id: str, dest: Path) -> bool:
    url = f'https://polyfork.dev/cdn/{asset_id}-preview.glb'
    if dest.exists() and glb_ok(dest):
        return True
    last = None
    for i in range(ATTEMPTS):
        try:
            req = urllib.request.Request(url, headers={'User-Agent': UA})
            with urllib.request.urlopen(req, timeout=TIMEOUT) as resp:
                data = resp.read()
            if data[:4] != b'glTF':
                raise RuntimeError(f'not a GLB ({len(data)} bytes)')
            tmp = dest.with_suffix('.part')
            tmp.write_bytes(data)
            tmp.replace(dest)
            if glb_ok(dest):
                return True
            last = RuntimeError(f'bad GLB ({len(data)} bytes)')
        except Exception as exc:  # noqa: BLE001 - retry
            last = exc
        time.sleep(2 * (i + 1))
    print(f'FAIL {asset_id}: {last}', file=sys.stderr)
    return False


def main() -> int:
    if '--all-parts' in sys.argv[1:]:
        listing = json.loads((RAW / 'assets-list.json').read_text(encoding='utf-8'))
        todo = [{'assetId': row['id']} for row in listing.get('assets', [])]
    else:
        todo = json.loads((HERE / 'manifest.json').read_text(encoding='utf-8'))
    RAW.mkdir(exist_ok=True)
    for stale in RAW.glob('*.part'):
        stale.unlink()
    for m in todo:
        if not ID_RE.match(m['assetId']):
            raise SystemExit(f'malformed asset id: {m["assetId"]!r}')
    ok = 0
    failed = []
    with ThreadPoolExecutor(max_workers=WORKERS) as pool:
        futures = {
            pool.submit(fetch_one, m['assetId'], RAW / f"{m['assetId']}-preview.glb"): m['assetId']
            for m in todo
        }
        for fut in as_completed(futures):
            asset_id = futures[fut]
            if fut.result():
                ok += 1
                print(f'OK {ok}/{len(todo)} {asset_id}', flush=True)
            else:
                failed.append(asset_id)

    if failed:
        print(f'FAILED {len(failed)}/{len(todo)}: ' + ' '.join(failed))
        return 1
    print(f'DOWNLOAD OK {ok}/{len(todo)}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
