#!/usr/bin/env python3
"""Print a human-readable summary of a polyfork kit API dump.

Usage: python3 -I tools/construction-assets/inspect_kit.py <kit.json> [assets.json]

Read-only helper used while picking words for the scene. Never executes or
imports anything from raw/.
"""
import json
import sys
from collections import Counter


def shape(value, depth=0, max_depth=3, key=''):
    pad = '  ' * depth
    if isinstance(value, dict):
        print(f"{pad}{key}: dict({len(value)}) keys={list(value.keys())[:40]}")
        if depth < max_depth:
            for k, v in list(value.items())[:80]:
                if isinstance(v, (dict, list)):
                    shape(v, depth + 1, max_depth, k)
                else:
                    print(f'{pad}  {k}: {repr(v)[:110]}')
    elif isinstance(value, list):
        print(f'{pad}{key}: list({len(value)})')
        if value and depth < max_depth:
            shape(value[0], depth + 1, max_depth, key + '[0]')


def kit_parts(kit):
    parts = kit.get('parts') or kit.get('assets') or []
    return parts


def print_parts(kit):
    parts = kit_parts(kit)
    print('--- kit parts (%d) ---' % len(parts))
    for p in parts:
        size = p.get('size_m') or {}
        print('  %-40s %-40s %-9s %-24s tris=%-5s %4.1fx%4.1fx%4.1f rig=%-5s skel=%-5s free=%s' % (
            p.get('id'), (p.get('title') or '')[:40], p.get('class'), (p.get('key') or '')[:24],
            p.get('preview_triangles') or p.get('triangles'),
            size.get('x', 0), size.get('y', 0), size.get('z', 0),
            p.get('has_rig'), p.get('has_skeleton'), p.get('free')))


def main() -> int:
    for path in sys.argv[1:]:
        with open(path, encoding='utf-8') as fh:
            doc = json.load(fh)
        print('=====', path)
        shape(doc, max_depth=2)
        if isinstance(doc.get('parts'), list):
            print_parts(doc)
        if 'assets' in doc and isinstance(doc['assets'], list):
            rows = doc['assets']
            print('--- assets (%d) ---' % len(rows))
            for r in rows:
                keys = r.get('keywords') or r.get('tags') or []
                print('  %-46s %-44s tris=%-6s fp=%-22s anim=%-3s %s' % (
                    r.get('id'), (r.get('title') or '')[:44], r.get('triangles'),
                    json.dumps(r.get('footprint') or r.get('size') or ''),
                    len(r.get('animations') or []) if isinstance(r.get('animations'), list) else '-',
                    ','.join(keys)[:60]))
    return 0


if __name__ == '__main__':
    sys.exit(main())
