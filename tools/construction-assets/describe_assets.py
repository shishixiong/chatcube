#!/usr/bin/env python3
"""Print the per-asset notes used to write kid-facing definitions and animations.

Usage: python3 -I tools/construction-assets/describe_assets.py [raw/site/assets]

Read-only: prints title, description, rig (pivot -> axis/range), detachable parts and
animation notes for every /api/assets/<id> record fetched by fetch_meta.py.
"""
import json
import sys
from pathlib import Path


def main() -> int:
    src = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parent / 'raw/site/assets'
    for path in sorted(src.glob('*.json')):
        try:
            a = json.loads(path.read_text(encoding='utf-8'))
        except (OSError, ValueError):
            continue
        size = a.get('size_m') or {}
        print('### %s — %s [%s] %sx%sx%s' % (
            a.get('id'), a.get('title'), a.get('class'),
            size.get('x'), size.get('y'), size.get('z')))
        desc = (a.get('description') or '').replace('\n', ' ')
        print('   desc: ' + desc[:520])
        rig = a.get('rigged_parts')
        if isinstance(rig, dict) and rig:
            parts = []
            for name, spec in list(rig.items())[:14]:
                if isinstance(spec, dict):
                    parts.append('%s(%s %s..%s)' % (name, spec.get('axis'), (spec.get('range') or [''])[0],
                                                     (spec.get('range') or ['', ''])[-1]))
            print('   rig : ' + ', '.join(parts) + (' …' if len(rig) > 14 else ''))
        if a.get('detachable_parts'):
            print('   detach: ' + ', '.join(a['detachable_parts']))
        if a.get('has_skeleton'):
            print('   skeleton: yes')
    return 0


if __name__ == '__main__':
    sys.exit(main())
