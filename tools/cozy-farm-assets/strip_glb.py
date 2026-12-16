#!/usr/bin/env python3
"""Strip animations, skins and NORMAL attributes from the kit's GLBs, then weld.

Usage: python3 tools/cozy-farm-assets/strip_glb.py

Input : tools/cozy-farm-assets/raw/kit/<part>.glb   (60 parts)
Output: tools/cozy-farm-assets/raw/stripped/<part>.glb

Kept: geometry, vertex colours, indices.

Dropped:
  * NORMAL - flat shading supplies normals from shader derivatives.
  * animation tracks - the scene only rocks whole objects, never drives bones.
  * skins + JOINTS_0 + WEIGHTS_0 - with no animation left, the skeleton can
    never leave its bind pose, so skinning is a no-op that costs 24 bytes per
    vertex. Removing it is geometrically lossless; see
    test/deskin-equivalence.test.mjs, which pins that equivalence numerically.
  * unused accessors / bufferViews.

Welded: vertices are merged when their POSITION and COLOR_0 bit patterns are
identical. Flat shading derives normals per-fragment, so shared vertices do not
change shading. The kit ships most parts unindexed or with one vertex per
corner, so this roughly quarters the vertex count.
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

COMPONENT_SIZE = {5120: 1, 5121: 1, 5122: 2, 5123: 2, 5125: 4, 5126: 4}
TYPE_COUNT = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}

# The parts the kit ships with a skeleton. Mirrors SKINNED in
# test/deskin-equivalence.test.mjs.
SKINNED_PARTS = {'cow', 'farm-pig', 'sheep', 'farm-goat', 'chicken', 'farm-duck',
                 'farm-dog', 'farmer'}

# The three pasture animals keep their skeleton: the scene drives their bones at
# runtime (grazing, walking, idle tail/ear motion). Their meshes are still
# welded and lose NORMAL/animations; only skins, JOINTS_0/WEIGHTS_0 and node
# hierarchy survive. They are parsed once and cloned per placement by the
# loader, unlike the other animals which are baked flat and instanced.
KEEP_SKIN_PARTS = {'cow', 'farm-goat', 'sheep'}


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


def accessor_elements(doc: dict, bin_chunk: bytes, acc_index: int) -> list[bytes]:
    """Raw bytes of every element of an accessor, honouring byteStride."""
    acc = doc['accessors'][acc_index]
    if 'bufferView' not in acc:
        raise ValueError('sparse accessor without bufferView is not supported')
    bv = doc['bufferViews'][acc['bufferView']]
    size = COMPONENT_SIZE[acc['componentType']] * TYPE_COUNT[acc['type']]
    start = bv.get('byteOffset', 0) + acc.get('byteOffset', 0)
    stride = bv.get('byteStride') or size
    return [bin_chunk[start + i * stride:start + i * stride + size]
            for i in range(acc['count'])]


def weld(doc: dict, bin_chunk: bytes, keep_skins: bool = False) -> tuple[dict, bytes]:
    """Merge bit-identical (POSITION, COLOR_0) vertices and rebuild the buffers.

    Every primitive gets a welded POSITION / COLOR_0 pair plus an index
    accessor. Accessors with identical content are shared again, so parts that
    reused a mesh (the tractor's mirrored wheels) keep sharing it.

    With keep_skins the JOINTS_0 / WEIGHTS_0 attributes are carried through the
    same vertex remap, and the skin's inverseBindMatrices accessor is copied
    verbatim. That output only feeds test/deskin-equivalence.test.mjs.
    """
    new_bin = bytearray()
    new_views: list[dict] = []
    new_accessors: list[dict] = []
    by_content: dict[bytes, int] = {}

    def add_accessor(payload: bytes, count: int, ctype: int, atype: str,
                    minmax: tuple[list[float], list[float]] | None = None,
                    normalized: bool = False) -> int:
        key = struct.pack('<HH', ctype, len(atype)) + atype.encode() + payload
        if key in by_content:
            return by_content[key]
        while len(new_bin) % 4 != 0:
            new_bin.append(0)
        new_views.append({'buffer': 0, 'byteOffset': len(new_bin),
                          'byteLength': len(payload)})
        new_bin.extend(payload)
        acc = {'bufferView': len(new_views) - 1, 'componentType': ctype,
               'count': count, 'type': atype}
        if normalized:
            acc['normalized'] = True
        if minmax is not None:
            acc['min'], acc['max'] = minmax
        new_accessors.append(acc)
        by_content[key] = len(new_accessors) - 1
        return len(new_accessors) - 1

    for mesh in doc.get('meshes', []):
        for prim in mesh.get('primitives', []):
            if prim.get('targets'):
                raise ValueError('morph targets are not supported')
            attrs = prim.get('attributes', {})
            positions = accessor_elements(doc, bin_chunk, attrs['POSITION'])
            colors = accessor_elements(doc, bin_chunk, attrs['COLOR_0'])

            if 'indices' in prim:
                index_acc = doc['accessors'][prim['indices']]
                if index_acc['type'] != 'SCALAR':
                    raise ValueError('index accessor is not SCALAR')
                corner = [int.from_bytes(raw, 'little')
                          for raw in accessor_elements(doc, bin_chunk, prim['indices'])]
            else:
                corner = list(range(len(positions)))

            remap: dict[int, int] = {}
            unique_pos: list[bytes] = []
            unique_col: list[bytes] = []
            # Per carried-through attribute: (source elements, source accessor,
            # picked elements in welded order).
            carried: dict[str, tuple[list[bytes], dict, list[bytes]]] = {}
            if keep_skins:
                for name in ('JOINTS_0', 'WEIGHTS_0'):
                    if name in attrs:
                        carried[name] = (
                            accessor_elements(doc, bin_chunk, attrs[name]),
                            doc['accessors'][attrs[name]],
                            [])
            indices: list[int] = []
            for old_index in corner:
                key = positions[old_index] + colors[old_index]
                new_index = remap.get(key)
                if new_index is None:
                    new_index = len(unique_pos)
                    remap[key] = new_index
                    unique_pos.append(positions[old_index])
                    unique_col.append(colors[old_index])
                    for name, (elems, _, picked) in carried.items():
                        picked.append(elems[old_index])
                indices.append(new_index)

            pos_acc = doc['accessors'][attrs['POSITION']]
            col_acc = doc['accessors'][attrs['COLOR_0']]
            floats = [struct.unpack('<3f', p) for p in unique_pos]
            lo = [min(f[i] for f in floats) for i in range(3)]
            hi = [max(f[i] for f in floats) for i in range(3)]
            attrs.clear()
            attrs['POSITION'] = add_accessor(
                b''.join(unique_pos), len(unique_pos),
                pos_acc['componentType'], pos_acc['type'], (lo, hi))
            attrs['COLOR_0'] = add_accessor(
                b''.join(unique_col), len(unique_col),
                col_acc['componentType'], col_acc['type'])

            for name, (_, src_acc, picked) in carried.items():
                attrs[name] = add_accessor(
                    b''.join(picked), len(picked),
                    src_acc['componentType'], src_acc['type'],
                    normalized=bool(src_acc.get('normalized')))

            if len(unique_pos) <= 0xFFFF:
                index_bytes = struct.pack(f'<{len(indices)}H', *indices)
                index_type = 5123
            else:
                index_bytes = struct.pack(f'<{len(indices)}I', *indices)
                index_type = 5125
            prim['indices'] = add_accessor(index_bytes, len(indices), index_type, 'SCALAR')
            prim.pop('targets', None)

    if keep_skins:
        # The skin's inverse bind matrices live in an accessor the primitives do
        # not reference, so nothing above copied them. Move them into the rebuilt
        # buffer and repoint the skin.
        for skin in doc.get('skins', []):
            if 'inverseBindMatrices' not in skin:
                continue
            src = doc['accessors'][skin['inverseBindMatrices']]
            payload = b''.join(accessor_elements(doc, bin_chunk,
                                                skin['inverseBindMatrices']))
            skin['inverseBindMatrices'] = add_accessor(
                payload, src['count'], src['componentType'], src['type'])

    doc['accessors'] = new_accessors
    doc['bufferViews'] = new_views
    doc['buffers'] = [{'byteLength': len(new_bin)}]
    return doc, bytes(new_bin)


def strip(doc: dict, bin_chunk: bytes, keep_skins: bool = False) -> tuple[dict, bytes]:
    """Drop NORMAL and animations, then weld.

    With keep_skins the skin, its JOINTS_0/WEIGHTS_0 attributes and every node's
    `skin` reference survive. That output is not shippable: it exists only as the
    pre-deskin reference for test/deskin-equivalence.test.mjs, which needs a
    skinned mesh to compare against the shipped static one.
    """
    for mesh in doc.get('meshes', []):
        for prim in mesh.get('primitives', []):
            attrs = prim.get('attributes', {})
            attrs.pop('NORMAL', None)
            if not keep_skins:
                for name in ('JOINTS_0', 'WEIGHTS_0'):
                    attrs.pop(name, None)
    doc.pop('animations', None)
    if not keep_skins:
        doc.pop('skins', None)
        for node in doc.get('nodes', []):
            node.pop('skin', None)
    return weld(doc, bin_chunk, keep_skins)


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
    keep_skin = path.stem in KEEP_SKIN_PARTS
    if 'animations' in doc:
        raise ValueError(f'{path.name}: animations survived')
    if not keep_skin and 'skins' in doc:
        raise ValueError(f'{path.name}: skins survived')
    if keep_skin and 'skins' not in doc:
        raise ValueError(f'{path.name}: skeleton was dropped although the part animates')
    for node in doc.get('nodes', []):
        if not keep_skin and 'skin' in node:
            raise ValueError(f'{path.name}: a node still references a skin')
    for mesh in doc.get('meshes', []):
        for prim in mesh.get('primitives', []):
            attrs = prim.get('attributes', {})
            names = ('NORMAL',) if keep_skin else ('NORMAL', 'JOINTS_0', 'WEIGHTS_0')
            for name in names:
                if name in attrs:
                    raise ValueError(f'{path.name}: {name} survived')
            if keep_skin:
                for name in ('JOINTS_0', 'WEIGHTS_0'):
                    if name not in attrs:
                        raise ValueError(f'{path.name}: {name} missing on a skinned part')
            if 'indices' not in prim:
                raise ValueError(f'{path.name}: primitive was not indexed by the weld')
            index_acc = doc['accessors'][prim['indices']]
            vertex_acc = doc['accessors'][attrs['POSITION']]
            if index_acc['count'] % 3:
                raise ValueError(f'{path.name}: index count is not a triangle multiple')
            if vertex_acc['count'] > index_acc['count']:
                raise ValueError(f'{path.name}: weld did not reduce vertices')


def main() -> int:
    # --keep-skins writes the pre-deskin intermediate that
    # test/deskin-equivalence.test.mjs compares against. It is never packed:
    # pack.py reads raw/stripped, and this mode writes raw/stripped.bak instead.
    keep_skins = '--keep-skins' in sys.argv[1:]
    if keep_skins and len(sys.argv) > 2:
        raise SystemExit('--keep-skins takes no other arguments')

    files = sorted(SRC.glob('*.glb'))
    files = [f for f in files if f.name != 'scene.glb']
    if len(files) != 60:
        raise SystemExit(f'expected 60 part GLBs in {SRC}, found {len(files)}')

    if keep_skins:
        # Only the skinned parts need a pre-deskin reference, and it must go to
        # raw/stripped.bak: raw/stripped is what pack.py ships.
        bak = HERE / 'raw' / 'stripped.bak'
        bak.mkdir(parents=True, exist_ok=True)
        files = [f for f in files if f.stem in SKINNED_PARTS]
        for path in files:
            doc, bin_chunk = read_glb(path)
            kept, new_bin = strip(doc, bin_chunk, keep_skins=True)
            write_glb(bak / path.name, kept, new_bin)
        print(f'STRIP (keep-skins) OK {len(files)} parts -> {bak}')
        return 0

    OUT.mkdir(parents=True, exist_ok=True)

    total_before = 0
    total_after = 0
    for path in files:
        before = path.stat().st_size
        doc, bin_chunk = read_glb(path)
        stripped, new_bin = strip(doc, bin_chunk, keep_skins=path.stem in KEEP_SKIN_PARTS)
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
