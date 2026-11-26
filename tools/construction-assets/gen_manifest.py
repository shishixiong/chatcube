#!/usr/bin/env python3
"""Build manifest.json for the polyfork Construction Site kit.

Usage: python3 tools/construction-assets/gen_manifest.py

Input : word-models.json (the only hand-edited file: word id -> asset ids)
        raw/assets-list.json (public /api/assets?kit=... dump written by fetch_meta
                              prerequisites; re-fetched here when missing)
        raw/site/assets/<id>.json (per-asset records from fetch_meta.py — the
                              `credit` line each asset must be attributed with)
Output: manifest.json — asset id, word id, title, preview URL, triangles, credit.

Every asset id in word-models.json must exist in the kit; the build stops otherwise.
"""
import gzip
import json
import re
import sys
import time
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
RAW = HERE / 'raw'
KIT_ID = 'construction-site-9e40b0'
API = f'https://polyfork.dev/api/assets?kit={KIT_ID}&per_page=100'
UA = 'chatcube-construction-assets/1.0 (+https://github.com/chatcube)'
ID_RE = re.compile(r'^[a-z0-9]+(?:-[a-z0-9]+)*-[0-9a-f]{6}$')
EXPECTED_PARTS = 62


def fetch_json(url: str, attempts: int = 5) -> dict:
    last = None
    for i in range(attempts):
        try:
            req = urllib.request.Request(url, headers={
                'User-Agent': UA,
                'Accept-Encoding': 'gzip',
                'Accept': 'application/json',
            })
            with urllib.request.urlopen(req, timeout=120) as resp:
                raw = resp.read()
                if resp.headers.get('Content-Encoding') == 'gzip':
                    raw = gzip.decompress(raw)
                return json.loads(raw.decode('utf-8'))
        except Exception as exc:  # noqa: BLE001 - report and retry
            last = exc
            print(f'  fetch attempt {i + 1} failed: {exc}', file=sys.stderr)
            time.sleep(2 * (i + 1))
    raise SystemExit(f'cannot fetch {url}: {last}')


def credit_line(asset_id: str, title: str) -> str:
    """Prefer the asset's own `credit` line; fall back to the documented format."""
    meta_path = RAW / 'site' / 'assets' / f'{asset_id}.json'
    if meta_path.exists():
        try:
            meta = json.loads(meta_path.read_text(encoding='utf-8'))
            credit = meta.get('credit')
            if isinstance(credit, str) and 'CC BY 4.0' in credit and asset_id in credit:
                return credit
        except (OSError, ValueError):
            pass
    return f'{title} by Polyfork (https://polyfork.dev/asset/{asset_id}), CC BY 4.0'


def main() -> int:
    spec = json.loads((HERE / 'word-models.json').read_text(encoding='utf-8'))
    list_path = RAW / 'assets-list.json'
    data = json.loads(list_path.read_text(encoding='utf-8')) if list_path.exists() else fetch_json(API)
    rows = {row['id']: row for row in data.get('assets', [])}
    if len(rows) != EXPECTED_PARTS:
        raise SystemExit(f'kit API returned {len(rows)} parts; expected {EXPECTED_PARTS}')

    manifest = []
    missing = []
    seen = set()
    word_seen = set()
    for entry in spec:
        word_id = entry.get('wordId', '')
        if word_id:
            if word_id in word_seen:
                raise SystemExit(f'duplicate word id in word-models.json: {word_id}')
            word_seen.add(word_id)
        assets = entry.get('assets') or []
        if word_id and not assets:
            raise SystemExit(f'word {word_id} has no primary model')
        for idx, asset_id in enumerate(assets):
            if not ID_RE.match(asset_id):
                raise SystemExit(f'malformed asset id in word-models.json: {asset_id!r}')
            if asset_id in seen:
                raise SystemExit(f'duplicate asset id in word-models.json: {asset_id}')
            seen.add(asset_id)
            row = rows.get(asset_id)
            if row is None:
                missing.append(asset_id)
                continue
            title = row.get('title') or asset_id
            manifest.append({
                'assetId': asset_id,
                'wordId': word_id if idx == 0 else '',
                'title': title,
                'previewUrl': f'https://polyfork.dev/cdn/{asset_id}-preview.glb',
                'triangles': row.get('preview_triangles') or row.get('triangles', 0),
                'credit': credit_line(asset_id, title),
            })

    if missing:
        print('missing asset ids (not in kit API):', file=sys.stderr)
        for m in missing:
            print('  ' + m, file=sys.stderr)
        return 1

    primary = [m for m in manifest if m['wordId']]
    if len(primary) != len(word_seen):
        raise SystemExit(f'primary model count {len(primary)} != words {len(word_seen)}')
    if not word_seen:
        raise SystemExit('word-models.json has no words')

    (HERE / 'manifest.json').write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(f'MANIFEST OK {len(manifest)} assets, {len(word_seen)} words')
    return 0


if __name__ == '__main__':
    sys.exit(main())
