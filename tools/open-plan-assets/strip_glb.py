#!/usr/bin/env python3
"""Strip animation tracks from the Open Plan part GLBs.

Usage: python3 tools/open-plan-assets/strip_glb.py

Keeps POSITION / NORMAL / COLOR_0 and the index buffer. Only the `animations`
array is removed: these props are static, and the track data doubles the size.
The JSON chunk is padded with spaces, the BIN chunk with zeros, as glTF requires.
"""
import json
import struct
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
SRC = HERE / 'raw' / 'glb'
DST = HERE / 'raw' / 'stripped'
WORD_PARTS = HERE / 'word-parts.json'

JSON_CHUNK = 0x4E4F534A
BIN_CHUNK = 0x004E4942


def read_glb(path: Path):
    data = path.read_bytes()
    magic, version, length = struct.unpack_from('<III', data, 0)
    if magic != 0x46546C67 or version != 2:
        raise ValueError(f'{path}: not a glTF 2.0 binary')
    off = 12
    json_len, json_type = struct.unpack_from('<II', data, off)
    off += 8
    if json_type != JSON_CHUNK:
        raise ValueError(f'{path}: first chunk is not JSON')
    doc = json.loads(data[off:off + json_len].decode('utf-8'))
    off += json_len
    binary = b''
    if off < length:
        bin_len, bin_type = struct.unpack_from('<II', data, off)
        off += 8
        if bin_type != BIN_CHUNK:
            raise ValueError(f'{path}: second chunk is not BIN')
        binary = data[off:off + bin_len]
    return doc, binary


def write_glb(path: Path, doc: dict, binary: bytes) -> None:
    raw = json.dumps(doc, separators=(',', ':')).encode('utf-8')
    raw += b' ' * ((4 - len(raw) % 4) % 4)
    bin_pad = b'\x00' * ((4 - len(binary) % 4) % 4)
    body = binary + bin_pad
    total = 12 + 8 + len(raw) + (8 + len(body) if body else 0)
    out = bytearray()
    out += struct.pack('<III', 0x46546C67, 2, total)
    out += struct.pack('<II', len(raw), JSON_CHUNK)
    out += raw
    if body:
        out += struct.pack('<II', len(body), BIN_CHUNK)
        out += body
    path.write_bytes(bytes(out))


def main() -> int:
    parts = json.loads(WORD_PARTS.read_text(encoding='utf-8'))
    DST.mkdir(parents=True, exist_ok=True)
    for item in parts:
        part = item['part']
        src = SRC / f'{part}.glb'
        if not src.exists():
            raise SystemExit(f'missing {src}; run fetch_parts.py first')
        doc, binary = read_glb(src)
        stripped = dict(doc)
        stripped.pop('animations', None)
        write_glb(DST / f'{part}.glb', stripped, binary)
    print(f'STRIP OK: 55 models -> {DST}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
