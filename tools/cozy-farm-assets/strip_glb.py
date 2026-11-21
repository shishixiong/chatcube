#!/usr/bin/env python3
"""Strip animations and NORMAL attributes from the kit's GLBs.

Usage: python3 tools/cozy-farm-assets/strip_glb.py

Input : tools/cozy-farm-assets/raw/kit/<part>.glb   (60 parts)
Output: tools/cozy-farm-assets/raw/stripped/<part>.glb

Kept: geometry, vertex colours, indices, skins (bind pose). Dropped: animation
tracks, NORMAL (flat shading supplies normals from shader derivatives) and every
accessor / bufferView only those used.
"""
import json
import struct
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
SRC = HERE / 'raw' / 'kit'
OUT = HERE / 'raw' / 'stripped'
KIT_ID = 'cozy-farm-cc979f'
GLB_MAGIC = 0x46546C67
CHUNK_JSON = 0x4E4F534A
CHUNK_BIN = 0x004E4942


def read_glb(path: Path):
    data = path.read_bytes()
    magic, version, total = struct.unpack_from('<III', data, 0)
    if magic != GLB_MAGIC or version != 2 or total != len(data):
        raise ValueError(f'{path.name}: not a valid GLB')
    off = 12
    jlen, jtype = struct.unpack_from('<II', data, off)
    off += 8
    if jtype != CHUNK_JSON:
        raise ValueError(f'{path.name}: first chunk is not JSON')
    doc = json.loads(data[off:off + jlen].decode('utf-8'))
    off += jlen
    bin_chunk = b''
    if off < len(data):
        blen, btype = struct.unpack_from('<II', data, off)
        off += 8
        if btype != CHUNK_BIN:
            raise ValueError(f'{path.name}: second chunk is not BIN')
        bin_chunk = data[off:off + blen]
    return doc, bin_chunk


def used_accessors(doc: dict) -> list[int]:
    used: set[int] = set()
    for mesh in doc.get('meshes', []):
        for prim in mesh.get('primitives', []):
            for idx in prim.get('attributes', {}).values():
                used.add(idx)
            if 'indices' in prim:
                used.add(prim['indices'])
            for target in prim.get('targets', []):
                for idx in target.values():
                    used.add(idx)
    for skin in doc.get('skins', []):
        if 'inverseBindMatrices' in skin:
            used.add(skin['inverseBindMatrices'])
    return sorted(used)


def strip(doc: dict, bin_chunk: bytes) -> tuple[dict, bytes]:
    for mesh in doc.get('meshes', []):
        for prim in mesh.get('primitives', []):
            prim.get('attributes', {}).pop('NORMAL', None)
    doc.pop('animations', None)

    keep = used_accessors(doc)
    acc_map = {old: new for new, old in enumerate(keep)}

    # Accessor indices are compacted, so every reference must be remapped too.
    for mesh in doc.get('meshes', []):
        for prim in mesh.get('primitives', []):
            attrs = prim.get('attributes', {})
            for name in list(attrs.keys()):
                attrs[name] = acc_map[attrs[name]]
            if 'indices' in prim:
                prim['indices'] = acc_map[prim['indices']]
            for target in prim.get('targets', []):
                for name in list(target.keys()):
                    target[name] = acc_map[target[name]]
    for skin in doc.get('skins', []):
        if 'inverseBindMatrices' in skin:
            skin['inverseBindMatrices'] = acc_map[skin['inverseBindMatrices']]

    old_to_new_bv: dict[int, int] = {}
    new_views = []
    new_bin = bytearray()
    new_accessors = []
    for old in keep:
        acc = dict(doc['accessors'][old])
        if 'bufferView' in acc:
            old_bv = acc['bufferView']
            if old_bv not in old_to_new_bv:
                bv = dict(doc['bufferViews'][old_bv])
                start = bv.get('byteOffset', 0)
                length = bv['byteLength']
                while len(new_bin) % 4 != 0:
                    new_bin.append(0)
                bv['byteOffset'] = len(new_bin)
                new_bin.extend(bin_chunk[start:start + length])
                old_to_new_bv[old_bv] = len(new_views)
                new_views.append(bv)
            acc['bufferView'] = old_to_new_bv[old_bv]
        else:
            raise ValueError('sparse accessor without bufferView is not supported')
        new_accessors.append(acc)

    doc['accessors'] = new_accessors
    doc['bufferViews'] = new_views
    doc['buffers'] = [{'byteLength': len(new_bin)}]
    doc.pop('animations', None)
    return doc, bytes(new_bin)


def write_glb(path: Path, doc: dict, bin_chunk: bytes) -> None:
    while len(bin_chunk) % 4 != 0:
        bin_chunk += b'\x00'
    js = json.dumps(doc, separators=(',', ':')).encode('utf-8')
    while len(js) % 4 != 0:
        js += b' '
    total = 12 + 8 + len(js) + (8 + len(bin_chunk) if bin_chunk else 0)
    out = bytearray()
    out.extend(struct.pack('<III', GLB_MAGIC, 2, total))
    out.extend(struct.pack('<II', len(js), CHUNK_JSON))
    out.extend(js)
    if bin_chunk:
        out.extend(struct.pack('<II', len(bin_chunk), CHUNK_BIN))
        out.extend(bin_chunk)
    path.write_bytes(bytes(out))


def assert_stripped(path: Path) -> None:
    doc, _ = read_glb(path)
    if 'animations' in doc:
        raise ValueError(f'{path.name}: animations survived')
    for mesh in doc.get('meshes', []):
        for prim in mesh.get('primitives', []):
            if 'NORMAL' in prim.get('attributes', {}):
                raise ValueError(f'{path.name}: NORMAL survived')


def main() -> int:
    files = sorted(SRC.glob('*.glb'))
    files = [f for f in files if f.name != 'scene.glb']
    if len(files) != 60:
        raise SystemExit(f'expected 60 part GLBs in {SRC}, found {len(files)}')
    OUT.mkdir(parents=True, exist_ok=True)

    total_before = 0
    total_after = 0
    for path in files:
        before = path.stat().st_size
        doc, bin_chunk = read_glb(path)
        stripped, new_bin = strip(doc, bin_chunk)
        dest = OUT / path.name
        write_glb(dest, stripped, new_bin)
        assert_stripped(dest)
        after = dest.stat().st_size
        total_before += before
        total_after += after
        print(f'{path.name:34s} {before / 1024:8.1f} KB -> {after / 1024:8.1f} KB')

    print(f'STRIP OK total {total_after / 1e6:.2f} MB (was {total_before / 1e6:.2f} MB)')
    return 0


if __name__ == '__main__':
    sys.exit(main())
