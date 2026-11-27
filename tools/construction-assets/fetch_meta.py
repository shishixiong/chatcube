#!/usr/bin/env python3
"""Fetch per-asset metadata for the polyfork Construction Site kit.

Usage: python3 tools/construction-assets/fetch_meta.py

Inputs:  (first run) https://polyfork.dev/api/assets?kit=construction-site-9e40b0
         raw/assets-list.json — that public listing, kept afterwards
Output:  raw/site/assets/<id>.json — the full /api/assets/<id> record

The records carry what the build needs per asset: the exact `credit` line each
GLB must be attributed with, `rigged_parts` (animated pivots) and a plain-text
`description` used to write the kid-facing definitions.

polyfork's CDN throttles per connection, so concurrency comes from fetching many
records at once (CONSTRUCTION_FETCH_WORKERS, default 16).
Safe to re-run: complete files are skipped. Everything under raw/ is data only —
nothing in there is ever imported or executed.
"""
import json
import os
import re
import sys
import time
import urllib.request
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

HERE = Path(__file__).resolve().parent
RAW = HERE / 'raw'
SITE = RAW / 'site'
KIT_ID = 'construction-site-9e40b0'
LIST_URL = f'https://polyfork.dev/api/assets?kit={KIT_ID}&per_page=100'
EXPECTED_PARTS = 62
UA = 'chatcube-construction-assets/1.0 (+https://github.com/chatcube)'
WORKERS = max(1, min(32, int(os.environ.get('CONSTRUCTION_FETCH_WORKERS', '16'))))
ATTEMPTS = 5
ID_RE = re.compile(r'^[a-z0-9]+(?:-[a-z0-9]+)*$')


def fetch(url: str, timeout: int = 90) -> bytes:
    last = None
    for i in range(ATTEMPTS):
        try:
            req = urllib.request.Request(url, headers={'User-Agent': UA})
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                return resp.read()
        except Exception as exc:  # noqa: BLE001 - retry
            last = exc
        time.sleep(1.5 * (i + 1))
    raise RuntimeError(f'{url}: {last}')


def load_asset_ids() -> list:
    """The public per-kit asset listing; fetched once and kept in raw/assets-list.json."""
    list_path = RAW / 'assets-list.json'
    if not list_path.exists():
        RAW.mkdir(parents=True, exist_ok=True)
        list_path.write_bytes(fetch(LIST_URL, timeout=180))
    doc = json.loads(list_path.read_text(encoding='utf-8'))
    ids = []
    for row in doc.get('assets', []):
        asset_id = str(row.get('id', ''))
        if not ID_RE.match(asset_id):
            raise SystemExit(f'refusing asset id {asset_id!r}: unexpected characters')
        ids.append(asset_id)
    if len(ids) != EXPECTED_PARTS:
        raise SystemExit(f'kit listing has {len(ids)} parts; expected {EXPECTED_PARTS} '
                         '(delete raw/assets-list.json to refresh, then update this check)')
    return ids


def valid_json(path: Path) -> bool:
    try:
        return isinstance(json.loads(path.read_text(encoding='utf-8')), dict)
    except (OSError, ValueError):
        return False


def grab(asset_id: str) -> str:
    meta = SITE / 'assets' / f'{asset_id}.json'
    if not (meta.exists() and valid_json(meta)):
        meta.write_bytes(fetch(f'https://polyfork.dev/api/assets/{asset_id}'))
    return asset_id


def main() -> int:
    (SITE / 'assets').mkdir(parents=True, exist_ok=True)
    ids = load_asset_ids()
    failed = []
    done = 0
    with ThreadPoolExecutor(max_workers=WORKERS) as pool:
        futures = {pool.submit(grab, i): i for i in ids}
        for fut in as_completed(futures):
            asset_id = futures[fut]
            try:
                fut.result()
                done += 1
                print(f'OK {done}/{len(ids)} {asset_id}', flush=True)
            except Exception as exc:  # noqa: BLE001 - report
                failed.append(asset_id)
                print(f'FAIL {asset_id}: {exc}', file=sys.stderr)
    if failed:
        print(f'META FAILED {len(failed)}/{len(ids)}: ' + ' '.join(failed))
        return 1
    print(f'META OK {done}/{len(ids)}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
