#!/usr/bin/env python3
"""Generate cozy-data.js (55 words + categories + zones + camera views).

Usage: python3 tools/cozy-farm-assets/build_data.py

word-parts.json is the single source of word text; this script only adds the
categories, the five zone descriptors and the camera views.
"""
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
SPEC = HERE / 'word-parts.json'
OUT = ROOT / 'entry/src/main/resources/rawfile/cozyfarm3d/assets/cozy-data.js'

CATEGORIES = [
    {'id': 'places', 'label': '地点', 'color': '#E07A5F', 'icon': 'house'},
    {'id': 'animals', 'label': '动物', 'color': '#C3A6F5', 'icon': 'paw'},
    {'id': 'crops', 'label': '作物', 'color': '#F2C14E', 'icon': 'sprout'},
    {'id': 'machines', 'label': '工具', 'color': '#6FA8DC', 'icon': 'gear'},
    {'id': 'nature', 'label': '自然', 'color': '#7ECB6A', 'icon': 'mountain'},
    {'id': 'people', 'label': '人物', 'color': '#8FC7B0', 'icon': 'user'},
]

ZONES = [
    {'id': 'overview', 'label': '全农场', 'en': 'Overview', 'icon': 'farm',
     'hint': '转动农场，找找今天想认识谁'},
    {'id': 'farmhouse_zone', 'label': '农舍', 'en': 'Farmhouse', 'icon': 'house',
     'hint': '农舍、水井、晾衣绳和蜂箱都住在这里'},
    {'id': 'barn_zone', 'label': '谷仓', 'en': 'Barn', 'icon': 'barn',
     'hint': '红谷仓、筒仓、风车泵和拖拉机'},
    {'id': 'field_zone', 'label': '田地', 'en': 'Field', 'icon': 'sprout',
     'hint': '小麦、玉米、南瓜和稻草人'},
    {'id': 'garden_zone', 'label': '菜园', 'en': 'Garden', 'icon': 'flower',
     'hint': '温室、路边摊、果树和蜂箱'},
]

VIEWS = {
    'overview': {'target': [0, 2, -2], 'radius': 55, 'theta': 0.85, 'phi': 0.95,
                 'focus': ['farmer', 'wheat', 'cow', 'apple_tree']},
    'farmhouse_zone': {'target': [-17, 2, -8], 'radius': 18, 'theta': 0.70, 'phi': 0.95,
                       'focus': ['farmhouse', 'well', 'clothes_line', 'beehive']},
    'barn_zone': {'target': [14, 2, -11], 'radius': 18, 'theta': 0.75, 'phi': 0.92,
                  'focus': ['barn', 'silo', 'tractor', 'windpump']},
    'field_zone': {'target': [-3, 1, 2], 'radius': 22, 'theta': 0.85, 'phi': 0.95,
                   'focus': ['wheat', 'corn', 'pumpkin', 'scarecrow']},
    'garden_zone': {'target': [18, 2, 8], 'radius': 18, 'theta': 0.70, 'phi': 0.98,
                    'focus': ['greenhouse', 'farm_stand', 'apple_tree', 'sunflower']},
}


def main() -> int:
    spec = json.loads(SPEC.read_text(encoding='utf-8'))
    objects = []
    for entry in spec:
        if not entry.get('wordId'):
            continue
        objects.append({
            'id': entry['wordId'],
            'part': entry['part'],
            'word': entry['word'],
            'phonetic': entry['phonetic'],
            'zh': entry['zh'],
            'kidDefinition': entry['kidDefinition'],
            'example': entry['example'],
            'category': entry['category'],
            'zone': entry['zone'],
        })

    if len(objects) != 55:
        raise SystemExit(f'expected 55 words, got {len(objects)}')
    ids = {o['id'] for o in objects}
    for key, view in VIEWS.items():
        missing = [i for i in view['focus'] if i not in ids]
        if missing:
            raise SystemExit(f'view {key} references unknown words: {missing}')

    data = {'objects': objects, 'categories': CATEGORIES, 'zones': ZONES, 'views': VIEWS}
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text('window.CozyFarmData = '
                   + json.dumps(data, ensure_ascii=False, separators=(',', ':')) + ';\n',
                   encoding='utf-8')
    print(f'DATA OK {len(objects)} words / {len(ZONES)} zones '
          f'({OUT.stat().st_size / 1024:.0f} KB)')
    return 0


if __name__ == '__main__':
    sys.exit(main())
