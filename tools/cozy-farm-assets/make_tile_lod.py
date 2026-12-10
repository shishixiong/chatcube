#!/usr/bin/env python3
"""Build low-poly LODs for the ground tiles.

Usage: python3 tools/cozy-farm-assets/make_tile_lod.py

Input : tools/cozy-farm-assets/raw/stripped/<tile>.glb
Output: tools/cozy-farm-assets/raw/lod/<tile>.glb

The five ground tiles are 1 m x 1 m slabs laid edge to edge, 284 placements in
total, and they account for roughly a third of every triangle in the scene. Most
of that geometry is invisible from the only viewpoints the camera can reach:

  * the bottom face (2 triangles, 1 m^2) faces straight down;
  * the slab walls are hidden by the neighbouring tile, except on the outer rim;
  * the bevels between paving stones stand 1-4 cm proud of the base.

What actually reads at a distance is the top surface's colour, so the LOD is a
resampled height field of that surface:

  1. keep only triangles that face up, so the bottom and the walls drop out;
  2. supersample every grid cell and take the area-weighted mean height and
     colour of whatever is on top there;
  3. emit an N x N grid whose vertices are shared (so the surface stays
     watertight) while each cell keeps its own flat colour;
  4. add a skirt around the rim, down to the slab's lowest point, so a tile
     never shows the ground plane through a gap against a lower neighbour.

Vertex positions repeat across cells because the colours differ; flat shading
derives normals per fragment, so shared positions do not change the lighting.
"""
import json
import struct
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

from strip_glb import (  # noqa: E402
    COMPONENT_SIZE,
    TYPE_COUNT,
    accessor_elements,
    read_glb,
    write_glb,
)

SRC = HERE / 'raw' / 'stripped'
OUT = HERE / 'raw' / 'lod'

# Grid resolution per tile, as (cells along x, cells along z).
#
# The plank walkway is anisotropic: its boards run along z and each board is a
# different shade, so the pattern only varies along x. A square grid averages
# the boards into one flat brown (1.6% of the original stripe contrast), and
# even 8 cells across only reaches 29%. 12 cells lands on the board boundaries
# and keeps 63% of the contrast for 32 extra triangles, which is cheap because
# the walkway is only 28 placements.
#
# The stone path gets 6 x 6 because its dark joints between paving stones are
# the highest-contrast feature of any tile and it is the most-placed part (127
# placements). 4 x 4 keeps 70% of that contrast and 10 x 10 keeps 76%, so the
# extra cells past 6 buy almost nothing: cell averaging, not resolution, is
# what limits it.
#
# The tilled soil's top face is a single flat colour (the second brown is on the
# furrow walls), and the dirt and grass tiles have almost no top-face contrast
# to begin with, so 4 x 4 loses nothing on any of them.
TILES = {
    'stone-path-tile': (6, 6),
    'tilled-soil-tile': (4, 4),
    'dirt-ground-tile': (4, 4),
    'plank-walkway-tile': (12, 2),
    'grass-ground-tile': (4, 4),
}

SAMPLES = 8          # supersampling per cell edge
HALF = 0.5           # every tile spans [-0.5, 0.5] in x and z
EPS = 1e-9


def load_triangles(path: Path):
    """Return [(p0, p1, p2, c0, c1, c2)] with float positions and colours."""
    doc, bin_chunk = read_glb(path)
    tris = []
    for mesh in doc.get('meshes', []):
        for prim in mesh.get('primitives', []):
            attrs = prim['attributes']
            raw_pos = accessor_elements(doc, bin_chunk, attrs['POSITION'])
            raw_col = accessor_elements(doc, bin_chunk, attrs['COLOR_0'])
            corner = [int.from_bytes(raw, 'little')
                      for raw in accessor_elements(doc, bin_chunk, prim['indices'])]
            pos = [struct.unpack('<3f', p) for p in raw_pos]
            col = [struct.unpack('<3f', c) for c in raw_col]
            for k in range(0, len(corner), 3):
                a, b, c = corner[k], corner[k + 1], corner[k + 2]
                tris.append((pos[a], pos[b], pos[c], col[a], col[b], col[c]))
    if not tris:
        raise ValueError(f'{path.name}: no triangles')
    return tris


def normal_y(p0, p1, p2) -> float:
    """Y component of the (unnormalised) cross product, i.e. twice the signed
    area projected onto the xz plane."""
    ux, uz = p1[0] - p0[0], p1[2] - p0[2]
    vx, vz = p2[0] - p0[0], p2[2] - p0[2]
    return uz * vx - ux * vz


def upward_triangles(tris):
    """Keep triangles that face up, with a precomputed xz bounding box.

    Vertical walls project to zero area and are dropped along with the bottom
    face: from above, neither can ever be the top surface.
    """
    keep = []
    for p0, p1, p2, c0, c1, c2 in tris:
        if normal_y(p0, p1, p2) <= EPS:
            continue
        lo_x = min(p0[0], p1[0], p2[0])
        hi_x = max(p0[0], p1[0], p2[0])
        lo_z = min(p0[2], p1[2], p2[2])
        hi_z = max(p0[2], p1[2], p2[2])
        keep.append((p0, p1, p2, c0, c1, c2, (lo_x, hi_x, lo_z, hi_z)))
    if not keep:
        raise ValueError('no upward-facing triangles')
    return keep


def surface_at(px, pz, uptris):
    """Top-most surface point under (px, pz): (y, (r, g, b)) or None."""
    best_y = None
    best_c = None
    for p0, p1, p2, c0, c1, c2, (lo_x, hi_x, lo_z, hi_z) in uptris:
        if px < lo_x - EPS or px > hi_x + EPS or pz < lo_z - EPS or pz > hi_z + EPS:
            continue
        # Barycentric coordinates in the xz projection. The denominator is the
        # 2D determinant of the projected triangle; its sign depends on the
        # winding, so only its magnitude matters here.
        det = ((p1[2] - p2[2]) * (p0[0] - p2[0])
               + (p2[0] - p1[0]) * (p0[2] - p2[2]))
        if abs(det) < EPS:
            continue
        l0 = ((p1[2] - p2[2]) * (px - p2[0]) + (p2[0] - p1[0]) * (pz - p2[2])) / det
        l1 = ((p2[2] - p0[2]) * (px - p2[0]) + (p0[0] - p2[0]) * (pz - p2[2])) / det
        l2 = 1.0 - l0 - l1
        if l0 < -1e-6 or l1 < -1e-6 or l2 < -1e-6:
            continue
        y = l0 * p0[1] + l1 * p1[1] + l2 * p2[1]
        if best_y is None or y > best_y:
            best_y = y
            best_c = (l0 * c0[0] + l1 * c1[0] + l2 * c2[0],
                      l0 * c0[1] + l1 * c1[1] + l2 * c2[1],
                      l0 * c0[2] + l1 * c1[2] + l2 * c2[2])
    if best_y is None:
        return None
    return best_y, best_c


def resample(tris, nx, nz):
    """Return (cell_height, cell_colour) as nx x nz grids of floats / rgb."""
    uptris = upward_triangles(tris)
    step_x = 1.0 / nx
    step_z = 1.0 / nz
    heights = [[0.0] * nz for _ in range(nx)]
    colours = [[(0.0, 0.0, 0.0)] * nz for _ in range(nx)]

    for i in range(nx):
        x0 = -HALF + i * step_x
        for j in range(nz):
            z0 = -HALF + j * step_z
            acc_y = 0.0
            acc_c = [0.0, 0.0, 0.0]
            hits = 0
            for si in range(SAMPLES):
                px = x0 + (si + 0.5) / SAMPLES * step_x
                for sj in range(SAMPLES):
                    pz = z0 + (sj + 0.5) / SAMPLES * step_z
                    hit = surface_at(px, pz, uptris)
                    if hit is None:
                        continue
                    acc_y += hit[0]
                    acc_c[0] += hit[1][0]
                    acc_c[1] += hit[1][1]
                    acc_c[2] += hit[1][2]
                    hits += 1
            if hits == 0:
                # A cell the up-facing triangles do not cover (a wide gap
                # between stones, say). Fall back to the whole tile's mean so
                # the surface stays continuous instead of dipping to zero.
                heights[i][j] = None
                colours[i][j] = None
                continue
            heights[i][j] = acc_y / hits
            colours[i][j] = (acc_c[0] / hits, acc_c[1] / hits, acc_c[2] / hits)

    covered = [h for row in heights for h in row if h is not None]
    covered_c = [c for row in colours for c in row if c is not None]
    if not covered:
        raise ValueError('resampling hit nothing')
    mean_y = sum(covered) / len(covered)
    mean_c = tuple(sum(c[k] for c in covered_c) / len(covered_c) for k in range(3))
    for i in range(nx):
        for j in range(nz):
            if heights[i][j] is None:
                heights[i][j] = mean_y
                colours[i][j] = mean_c
    return heights, colours


def build(tris, nx, nz):
    """Return (positions, colours, indices) for the LOD mesh."""
    heights, colours = resample(tris, nx, nz)
    step_x = 1.0 / nx
    step_z = 1.0 / nz
    base_y = min(p[1] for tri in tris for p in tri[:3])

    # Node heights: the mean of the cells that touch the node, so the surface
    # is continuous and no crack can open between neighbouring cells.
    node_y = [[0.0] * (nz + 1) for _ in range(nx + 1)]
    for i in range(nx + 1):
        for j in range(nz + 1):
            vals = []
            for ci in (i - 1, i):
                for cj in (j - 1, j):
                    if 0 <= ci < nx and 0 <= cj < nz:
                        vals.append(heights[ci][cj])
            node_y[i][j] = sum(vals) / len(vals)

    positions = []
    colours_out = []
    indices = []

    def add(p, c):
        positions.append(p)
        colours_out.append(c)
        return len(positions) - 1

    def quad(a, b, c, d, colour, outward):
        """Add a quad, flipping the winding if it faces away from `outward`."""
        ux, uy, uz = b[0] - a[0], b[1] - a[1], b[2] - a[2]
        vx, vy, vz = c[0] - a[0], c[1] - a[1], c[2] - a[2]
        nx_, ny, nz_ = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
        if nx_ * outward[0] + ny * outward[1] + nz_ * outward[2] >= 0:
            order = (a, b, c, a, c, d)
        else:
            order = (a, c, b, a, d, c)
        for p in order:
            indices.append(add(p, colour))

    # Top surface: one flat-coloured quad per cell.
    for i in range(nx):
        for j in range(nz):
            x0 = -HALF + i * step_x
            x1 = x0 + step_x
            z0 = -HALF + j * step_z
            z1 = z0 + step_z
            quad((x0, node_y[i][j], z0), (x1, node_y[i + 1][j], z0),
                 (x1, node_y[i + 1][j + 1], z1), (x0, node_y[i][j + 1], z1),
                 colours[i][j], (0, 1, 0))

    # Skirt: every rim edge drops to the slab's lowest point so a tile never
    # reveals the ground plane beside a lower neighbour.
    for i in range(nx):
        x0 = -HALF + i * step_x
        x1 = x0 + step_x
        for (zj, top, outward) in ((-HALF, lambda k: node_y[k][0], (0, 0, -1)),
                                   (HALF, lambda k: node_y[k][nz], (0, 0, 1))):
            quad((x0, top(i), zj), (x1, top(i + 1), zj),
                 (x1, base_y, zj), (x0, base_y, zj),
                 colours[i][0 if zj < 0 else nz - 1], outward)
    for j in range(nz):
        z0 = -HALF + j * step_z
        z1 = z0 + step_z
        for (xi, top, outward) in ((-HALF, lambda k: node_y[0][k], (-1, 0, 0)),
                                   (HALF, lambda k: node_y[nx][k], (1, 0, 0))):
            quad((xi, top(j), z0), (xi, top(j + 1), z0),
                 (xi, base_y, z1), (xi, base_y, z0),
                 colours[0 if xi < 0 else nx - 1][j], outward)

    return positions, colours_out, indices


def write_lod(path: Path, positions, colours, indices) -> None:
    pos_bytes = b''.join(struct.pack('<3f', *p) for p in positions)
    col_bytes = b''.join(struct.pack('<3f', *c) for c in colours)
    if len(positions) <= 0xFFFF:
        idx_bytes = struct.pack(f'<{len(indices)}H', *indices)
        idx_type = 5123
    else:
        idx_bytes = struct.pack(f'<{len(indices)}I', *indices)
        idx_type = 5125

    views = []
    blob = bytearray()
    accessors = []

    def push(payload, count, ctype, atype, minmax=None):
        while len(blob) % 4:
            blob.append(0)
        views.append({'buffer': 0, 'byteOffset': len(blob), 'byteLength': len(payload)})
        blob.extend(payload)
        acc = {'bufferView': len(views) - 1, 'componentType': ctype,
               'count': count, 'type': atype}
        if minmax:
            acc['min'], acc['max'] = minmax
        accessors.append(acc)
        return len(accessors) - 1

    lo = [min(p[k] for p in positions) for k in range(3)]
    hi = [max(p[k] for p in positions) for k in range(3)]
    pos_acc = push(pos_bytes, len(positions), 5126, 'VEC3', (lo, hi))
    col_acc = push(col_bytes, len(colours), 5126, 'VEC3')
    idx_acc = push(idx_bytes, len(indices), idx_type, 'SCALAR')

    doc = {
        'asset': {'version': '2.0', 'generator': 'cozy-farm make_tile_lod.py'},
        'scene': 0,
        'scenes': [{'nodes': [0]}],
        'nodes': [{'name': path.stem, 'mesh': 0}],
        'meshes': [{'name': path.stem, 'primitives': [{
            'attributes': {'POSITION': pos_acc, 'COLOR_0': col_acc},
            'indices': idx_acc,
            'mode': 4,
        }]}],
        'accessors': accessors,
        'bufferViews': views,
        'buffers': [{'byteLength': len(blob)}],
    }
    write_glb(path, doc, bytes(blob))


def assert_lod(path: Path, nx: int, nz: int) -> None:
    doc, _ = read_glb(path)
    if doc.get('animations') or doc.get('skins'):
        raise ValueError(f'{path.name}: unexpected animation or skin data')
    prim = doc['meshes'][0]['primitives'][0]
    attrs = prim['attributes']
    if 'NORMAL' in attrs:
        raise ValueError(f'{path.name}: NORMAL survived')
    tri_count = doc['accessors'][prim['indices']]['count'] // 3
    expected = 2 * nx * nz + 4 * (nx + nz)
    if tri_count != expected:
        raise ValueError(f'{path.name}: {tri_count} triangles, expected {expected}')
    pos = doc['accessors'][attrs['POSITION']]
    for axis in (0, 2):
        if pos['min'][axis] < -HALF - 1e-6 or pos['max'][axis] > HALF + 1e-6:
            raise ValueError(f'{path.name}: geometry leaves the 1 m tile footprint')


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    total_before = 0
    total_after = 0
    for name, (nx, nz) in sorted(TILES.items()):
        src = SRC / f'{name}.glb'
        if not src.exists():
            raise SystemExit(f'missing {src}; run strip_glb.py first')
        tris = load_triangles(src)
        positions, colours, indices = build(tris, nx, nz)
        dest = OUT / f'{name}.glb'
        write_lod(dest, positions, colours, indices)
        assert_lod(dest, nx, nz)
        before = len(tris)
        after = len(indices) // 3
        total_before += before
        total_after += after
        print(f'{name:22s} {before:5d} -> {after:4d} triangles '
              f'({dest.stat().st_size / 1024:5.1f} KB)')
    print(f'LOD OK {len(TILES)} tiles, {total_before} -> {total_after} triangles '
          f'({total_after / total_before * 100:.0f}%)')
    return 0


if __name__ == '__main__':
    sys.exit(main())
