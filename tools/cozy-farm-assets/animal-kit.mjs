// Procedural low-poly quadruped kit with skinning weights.
//
// Why this exists: the kit's own cow / goat / sheep are very boxy (their torso
// cross-sections use a super-ellipse exponent of 2.15-2.8, which reads as a
// rounded square, with only a handful of stations). No module knob changes the
// cross-section exponent, so making the animals look round means authoring the
// geometry. At the same time the kit's animals ship with a 26-bone skeleton,
// and the scene previously stripped it, leaving them frozen. Everything built
// here is skinned to the same 26 bone names, so the runtime can drive them.
//
// Output is a triangle soup with per-corner colour + skin weights; strip_glb.py
// welds identical corners afterwards. Colours are stored linear (glTF), the
// scene's sRGB LUT converts them back at render time.
import fs from 'node:fs';

export const TAU = Math.PI * 2;
export const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
export const lerp = (a, b, t) => a + (b - a) * t;
export const smooth = (t) => {
  const u = clamp(t, 0, 1);
  return u * u * (3 - 2 * u);
};
export const add = (a, b) => [a[0] + b[0], a[1] + b[1], a[2] + b[2]];
export const sub = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
export const mul = (a, s) => [a[0] * s, a[1] * s, a[2] * s];
export const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
export const cross = (a, b) => [
  a[1] * b[2] - a[2] * b[1],
  a[2] * b[0] - a[0] * b[2],
  a[0] * b[1] - a[1] * b[0]
];
export const len = (a) => Math.hypot(a[0], a[1], a[2]);
export const norm = (a) => {
  const l = len(a) || 1;
  return [a[0] / l, a[1] / l, a[2] / l];
};
export const lerp3 = (a, b, t) => [
  lerp(a[0], b[0], t), lerp(a[1], b[1], t), lerp(a[2], b[2], t)
];
export const vec = (x, y, z) => [x, y, z];

/** sRGB hex -> linear RGB triple (glTF COLOR_0 is linear). */
export function hexToLinear(hex) {
  const n = parseInt(hex.replace('#', ''), 16);
  const f = (v) => {
    const c = v / 255;
    return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
  };
  return [f((n >> 16) & 255), f((n >> 8) & 255), f(n & 255)];
}

// ---------------- weights ----------------

/** Linear blend of two weight dicts. */
export function wBlend(a, b, t) {
  const tt = clamp(t, 0, 1);
  const out = {};
  for (const k in a) out[k] = (out[k] || 0) + a[k] * (1 - tt);
  for (const k in b) out[k] = (out[k] || 0) + b[k] * tt;
  return out;
}

/**
 * Blend along a chain of bone stops, e.g. [[\"Hips\", -0.7], [\"Spine\", -0.15],
 * [\"Chest\", 0.4]]. `t` is any monotonic scalar (usually z or a limb param).
 * Before the first stop / after the last stop the end bone gets full weight.
 */
export function blendAlong(t, stops) {
  if (t <= stops[0][1]) return { [stops[0][0]]: 1 };
  for (let i = 0; i < stops.length - 1; i++) {
    const b0 = stops[i][0];
    const t0 = stops[i][1];
    const b1 = stops[i + 1][0];
    const t1 = stops[i + 1][1];
    if (t <= t1) return wBlend({ [b0]: 1 }, { [b1]: 1 }, smooth((t - t0) / (t1 - t0)));
  }
  return { [stops[stops.length - 1][0]]: 1 };
}

// ---------------- frames & sections ----------------

/**
 * Right-handed frame (u, v, d) with u x v = d. `up` is the preferred +v
 * direction; it is projected perpendicular to d.
 */
export function frameFromDir(d, up = [0, 1, 0]) {
  const dd = norm(d);
  let ref = up;
  if (Math.abs(dot(ref, dd)) > 0.95) ref = [0, 0, 1];
  let vv = sub(ref, mul(dd, dot(ref, dd)));
  if (len(vv) < 1e-6) {
    ref = [0, 0, 1];
    vv = sub(ref, mul(dd, dot(ref, dd)));
  }
  const v = norm(vv);
  const u = cross(v, dd);
  return { u, v, d: dd };
}

/**
 * A cross-section ring around `c` in the plane (u, v), parameterised
 * counter-clockwise from +u towards +v (right-handed about d = u x v).
 *
 * `sq` is the super-ellipse exponent: 2 is a true ellipse (round), larger
 * values flatten the sides towards a rounded square. Everything here uses 2.
 * `ryB` lets the lower half (sin < 0) use a different radius than the upper
 * half, which is how the belly hangs deeper than the back.
 */
export function ellipseRing(c, u, v, rx, ry, n, opts = {}) {
  const sq = opts.sq ?? 2.0;
  const e = 2 / sq;
  const ryB = opts.ryB ?? ry;
  const start = opts.start ?? 0;
  const pts = [];
  for (let k = 0; k < n; k++) {
    const a = start + (k * TAU) / n;
    const ca = Math.cos(a);
    const sa = Math.sin(a);
    const x = rx * Math.sign(ca) * Math.pow(Math.abs(ca), e);
    const yy = (sa < 0 ? ryB : ry) * Math.sign(sa) * Math.pow(Math.abs(sa), e);
    pts.push([
      c[0] + u[0] * x + v[0] * yy,
      c[1] + u[1] * x + v[1] * yy,
      c[2] + u[2] * x + v[2] * yy
    ]);
  }
  return pts;
}

/** Stationed horizontal ring around a z-section of a torso (axis +z). */
export function zRing(z, cy, rx, ryT, ryB, n, opts = {}) {
  return ellipseRing([0, cy, z], [1, 0, 0], [0, 1, 0], rx, ryT, n, { ...opts, ryB });
}

/**
 * Swept rings along a polyline. Returns [{ c, frame, rx, ry }] so callers can
 * turn each into an ellipseRing and attach per-station weights/colours.
 */
export function strokeFrames(pts, up = [0, 1, 0]) {
  const out = [];
  for (let i = 0; i < pts.length; i++) {
    let t;
    if (i === 0) t = sub(pts[1], pts[0]);
    else if (i === pts.length - 1) t = sub(pts[i], pts[i - 1]);
    else t = add(norm(sub(pts[i], pts[i - 1])), norm(sub(pts[i + 1], pts[i])));
    out.push(frameFromDir(t, up));
  }
  return out;
}

// ---------------- builder ----------------

function normalizeWeights(w, boneIndex) {
  const entries = Object.entries(w).filter(([, v]) => v > 1e-6);
  entries.sort((a, b) => b[1] - a[1]);
  const top = entries.slice(0, 4);
  let sum = 0;
  for (const [, v] of top) sum += v;
  const idx = [0, 0, 0, 0];
  const val = [0, 0, 0, 0];
  for (let i = 0; i < top.length; i++) {
    const bi = boneIndex.get(top[i][0]);
    if (bi === undefined) throw new Error('unknown bone ' + top[i][0]);
    idx[i] = bi;
    val[i] = top[i][1] / sum;
  }
  return { idx, val };
}

export class AnimalBuilder {
  constructor(boneNames) {
    this.boneNames = boneNames;
    this.boneIndex = new Map(boneNames.map((n, i) => [n, i]));
    this.pos = [];
    this.col = [];
    this.si = [];
    this.sw = [];
    this.idx = [];
    this.lookup = new Map();
    this.side = 1;
    this.linCache = new Map();
  }

  /** Accepts either a '#rrggbb' hex or a linear RGB triple already resolved. */
  lin(color) {
    if (Array.isArray(color)) return color;
    let c = this.linCache.get(color);
    if (!c) {
      c = hexToLinear(color);
      this.linCache.set(color, c);
    }
    return c;
  }

  vertex(p, color, w) {
    const x = this.side < 0 ? -p[0] : p[0];
    const lin = this.lin(color);
    const wn = normalizeWeights(w, this.boneIndex);
    // A weight spec whose bones are not in the skeleton (or sums to zero)
    // would write all-zero weights, which a GPU reads as "unskinned" and the
    // part would detach from the body. Fail at build time instead.
    const wsum = wn.val[0] + wn.val[1] + wn.val[2] + wn.val[3];
    if (!(wsum > 0.999 && wsum < 1.001)) {
      throw new Error('vertex at ' + p.map((v) => v.toFixed(3)).join(',') + ' has zero skin weight');
    }
    const ckey = lin[0].toFixed(5) + ',' + lin[1].toFixed(5) + ',' + lin[2].toFixed(5);
    const key = x.toFixed(5) + ',' + p[1].toFixed(5) + ',' + p[2].toFixed(5)
      + '|' + ckey + '|' + wn.idx.join(',') + '|' + wn.val.map((v) => v.toFixed(4)).join(',');
    const hit = this.lookup.get(key);
    if (hit !== undefined) return hit;
    const i = this.pos.length / 3;
    this.pos.push(x, p[1], p[2]);
    this.col.push(lin[0], lin[1], lin[2]);
    this.si.push(wn.idx[0], wn.idx[1], wn.idx[2], wn.idx[3]);
    this.sw.push(wn.val[0], wn.val[1], wn.val[2], wn.val[3]);
    this.lookup.set(key, i);
    return i;
  }

  triW(a, b, c, color, wa, wb, wc) {
    const ia = this.vertex(a, color, wa);
    const ib = this.vertex(b, color, wb);
    const ic = this.vertex(c, color, wc);
    if (this.side < 0) this.idx.push(ia, ic, ib);
    else this.idx.push(ia, ib, ic);
  }

  /** Triangle with one colour and one weight spec (dict or fn(point)). */
  tri(a, b, c, color, w) {
    const fn = typeof w === 'function' ? w : () => w;
    this.triW(a, b, c, color, fn(a), fn(b), fn(c));
  }

  /** Triangle with a per-corner colour (smooth gradients / soft spot edges). */
  triVC(a, b, c, ca, cb, cc, w) {
    const fn = typeof w === 'function' ? w : () => w;
    const ia = this.vertex(a, ca, fn(a));
    const ib = this.vertex(b, cb, fn(b));
    const ic = this.vertex(c, cc, fn(c));
    if (this.side < 0) this.idx.push(ia, ic, ib);
    else this.idx.push(ia, ib, ic);
  }

  /** Quad a-b-c-d (counter-clockwise seen from outside). */
  quad(a, b, c, d, hex, w) {
    this.tri(a, b, c, hex, w);
    this.tri(a, c, d, hex, w);
  }

  /**
   * Loft a list of rings. Ring: { pts, w, wArr? } where `w` is a weight dict
   * (or function) applied to all points, or `wArr` per point.
   * `color(centroid, i, k)` returns the face colour.
   */
  loft(rings, opts = {}) {
    const colorOf = opts.color;
    const n = rings[0].pts.length;
    const wOf = (ring, k, p) => (ring.wArr ? ring.wArr[k] : (typeof ring.w === 'function' ? ring.w(p, k) : ring.w));
    const perVertex = typeof opts.colorPoint === 'function';
    const colOf = (ring, k, p) => (ring.colArr ? ring.colArr[k] : opts.colorPoint(p, k, ring));
    for (let i = 0; i < rings.length - 1; i++) {
      const A = rings[i];
      const B = rings[i + 1];
      for (let k = 0; k < n; k++) {
        const k2 = (k + 1) % n;
        const a = A.pts[k];
        const b = A.pts[k2];
        const c = B.pts[k2];
        const d = B.pts[k];
        if (perVertex) {
          const ha = colOf(A, k, a), hb = colOf(A, k2, b), hc = colOf(B, k2, c), hd = colOf(B, k, d);
          this.triVC(a, b, c, ha, hb, hc, wOf(A, k, a));
          this.triVC(a, c, d, ha, hc, hd, wOf(A, k, a));
        } else {
          const cen = [
            (a[0] + b[0] + c[0] + d[0]) / 4,
            (a[1] + b[1] + c[1] + d[1]) / 4,
            (a[2] + b[2] + c[2] + d[2]) / 4
          ];
          const hex = colorOf(cen, i, k);
          this.triW(a, b, c, hex, wOf(A, k, a), wOf(A, k2, b), wOf(B, k2, c));
          this.triW(a, c, d, hex, wOf(A, k, a), wOf(B, k2, c), wOf(B, k, d));
        }
      }
    }
    if (opts.capStart) this.cap(rings[0], opts.capStart, colorOf, wOf, true);
    if (opts.capEnd) this.cap(rings[rings.length - 1], opts.capEnd, colorOf, wOf, false);
  }

  cap(ring, spec, colorOf, wOf, reverse) {
    const n = ring.pts.length;
    let c = [0, 0, 0];
    for (const p of ring.pts) c = add(c, p);
    c = mul(c, 1 / n);
    const hex = typeof spec === 'string' ? spec : spec.color;
    // A cap weight may be a dict or the same per-point function as the ring;
    // calling it at the centre keeps a function-weight cap skinned.
    const cw = spec.weight
      ? (typeof spec.weight === 'function' ? spec.weight(c) : spec.weight)
      : wOf(ring, 0, c);
    for (let k = 0; k < n; k++) {
      const k2 = (k + 1) % n;
      const p0 = ring.pts[k];
      const p1 = ring.pts[k2];
      const w0 = wOf(ring, k, p0);
      const w1 = wOf(ring, k2, p1);
      if (reverse) this.triW(c, p1, p0, hex, cw, w1, w0);
      else this.triW(c, p0, p1, hex, cw, w0, w1);
    }
  }

  /**
   * Ellipsoid built from latitude rings. `deform(p, ringIdx, k)` can nudge
   * points (used for lumpy wool). Poles are capped.
   */
  ellipsoid(center, rx, ry, rz, nLon, nLat, hex, w, opts = {}) {
    const rings = [];
    for (let j = 0; j <= nLat; j++) {
      const lat = -Math.PI / 2 + (j * Math.PI) / nLat;
      const cr = Math.cos(lat);
      const sy = Math.sin(lat);
      const pts = [];
      for (let k = 0; k < nLon; k++) {
        const lon = (k * TAU) / nLon + (opts.lonOffset || 0);
        let p = [
          center[0] + rx * cr * Math.cos(lon),
          center[1] + ry * sy,
          center[2] + rz * cr * Math.sin(lon)
        ];
        if (opts.deform) p = opts.deform(p, j, k, lat, lon);
        pts.push(p);
      }
      rings.push({ pts, w });
    }
    const colorOf = typeof hex === 'function' ? hex : () => hex;
    // rings go bottom -> top; the ring parameterisation is counter-clockwise
    // seen from +y (u x v = +y with u=+x, v=-z?) — use explicit orientation:
    // pts[k] at lon increasing from +x towards +z is clockwise seen from +y,
    // so flip the loft direction by reversing rings.
    const asc = rings.map((r) => ({ pts: r.pts.slice().reverse(), w: r.w }));
    this.loft(asc, {
      color: (cen, i, k) => colorOf(cen, i, k),
      capStart: { color: colorOf(asc[0].pts[0], 0, 0), weight: w },
      capEnd: { color: colorOf(asc[asc.length - 1].pts[0], 0, 0), weight: w }
    });
  }
}

// ---------------- GLB writer ----------------

/**
 * Write an indexed, skinned GLB (no normals, no animations) with:
 *   POSITION / COLOR_0 / JOINTS_0 / WEIGHTS_0 + indices, one skin.
 * `bones`: [{ name, parent, world: [x, y, z] }] in bind pose, parents before
 * children, first entry must be the root (Hips). All positions are in the
 * animal's model space (the origin is on the ground between the hoofs).
 */
export function writeAnimalGlb(file, { name, builder, bones }) {
  const boneNames = bones.map((b) => b.name);
  if (builder.boneNames.join(',') !== boneNames.join(',')) {
    throw new Error('builder bones and bone table disagree');
  }
  const world = new Map(bones.map((b) => [b.name, b.world]));
  for (const b of bones) {
    if (b.parent && !world.has(b.parent)) {
      throw new Error(`bone ${b.name} parent ${b.parent} must precede it`);
    }
  }

  const bin = [];
  let byteLength = 0;
  const views = [];
  const accessors = [];

  function pushView(bytes, target) {
    while (byteLength % 4 !== 0) {
      bin.push(Buffer.from([0]));
      byteLength += 1;
    }
    const view = { buffer: 0, byteOffset: byteLength, byteLength: bytes.length };
    if (target) view.target = target;
    views.push(view);
    bin.push(bytes);
    byteLength += bytes.length;
    return views.length - 1;
  }

  function addAccessor(bytes, { componentType, type, count, min, max, normalized }, target) {
    const bufferView = pushView(bytes, target);
    const acc = { bufferView, componentType, count, type };
    if (normalized) acc.normalized = true;
    if (min) acc.min = min;
    if (max) acc.max = max;
    accessors.push(acc);
    return accessors.length - 1;
  }

  const n = builder.pos.length / 3;
  const pos = new Float32Array(builder.pos);
  const col = new Float32Array(builder.col);
  const si = new Uint16Array(builder.si);
  const sw = new Float32Array(builder.sw);
  const indexWidth = n <= 0xffff ? 2 : 4;
  const idx = indexWidth === 2 ? new Uint16Array(builder.idx) : new Uint32Array(builder.idx);

  const min = [Infinity, Infinity, Infinity];
  const max = [-Infinity, -Infinity, -Infinity];
  for (let i = 0; i < pos.length; i += 3) {
    for (let c = 0; c < 3; c++) {
      min[c] = Math.min(min[c], pos[i + c]);
      max[c] = Math.max(max[c], pos[i + c]);
    }
  }

  const POSITION = addAccessor(Buffer.from(pos.buffer, 0, pos.byteLength),
    { componentType: 5126, type: 'VEC3', count: n, min, max }, 34962);
  const COLOR_0 = addAccessor(Buffer.from(col.buffer, 0, col.byteLength),
    { componentType: 5126, type: 'VEC3', count: n }, 34962);
  const JOINTS_0 = addAccessor(Buffer.from(si.buffer, 0, si.byteLength),
    { componentType: 5123, type: 'VEC4', count: n }, 34962);
  const WEIGHTS_0 = addAccessor(Buffer.from(sw.buffer, 0, sw.byteLength),
    { componentType: 5126, type: 'VEC4', count: n }, 34962);
  const INDICES = addAccessor(Buffer.from(idx.buffer, 0, idx.byteLength),
    { componentType: indexWidth === 2 ? 5123 : 5125, type: 'SCALAR', count: idx.length }, 34963);

  // inverse bind matrices: column-major translate(-worldPos)
  const ibm = new Float32Array(bones.length * 16);
  bones.forEach((b, i) => {
    const p = world.get(b.name);
    const off = i * 16;
    ibm[off] = 1; ibm[off + 5] = 1; ibm[off + 10] = 1; ibm[off + 15] = 1;
    ibm[off + 12] = -p[0]; ibm[off + 13] = -p[1]; ibm[off + 14] = -p[2];
  });
  const IBM = addAccessor(Buffer.from(ibm.buffer, 0, ibm.byteLength),
    { componentType: 5126, type: 'MAT4', count: bones.length });

  // node 0 = animal root, node 1 = body mesh, nodes 2.. = bones in order.
  // Bone translations are parent->child world deltas, so every bone node is
  // identity-rotated and the hierarchy reproduces the bind pose exactly.
  const boneNode = new Map(bones.map((b, i) => [b.name, 2 + i]));

  const nodes = [
    { name, children: [1] },
    { name: 'body', mesh: 0, skin: 0, children: [boneNode.get('Hips')] }
  ];
  bones.forEach((b) => {
    const p = world.get(b.name);
    const pp = b.parent ? world.get(b.parent) : [0, 0, 0];
    const node = {
      name: b.name,
      translation: [
        +(p[0] - pp[0]).toFixed(6),
        +(p[1] - pp[1]).toFixed(6),
        +(p[2] - pp[2]).toFixed(6)
      ]
    };
    const kids = [];
    for (const other of bones) if (other.parent === b.name) kids.push(boneNode.get(other.name));
    if (kids.length) node.children = kids;
    nodes.push(node);
  });

  const doc = {
    asset: { version: '2.0', generator: 'cozy-farm pasture animals' },
    scene: 0,
    scenes: [{ nodes: [0] }],
    nodes,
    meshes: [{
      name: 'body',
      primitives: [{
        attributes: {
          POSITION, COLOR_0, JOINTS_0, WEIGHTS_0
        },
        indices: INDICES,
        mode: 4
      }]
    }],
    skins: [{
      inverseBindMatrices: IBM,
      joints: bones.map((b) => boneNode.get(b.name)),
      skeleton: boneNode.get('Hips')
    }],
    accessors,
    bufferViews: views,
    buffers: [{ byteLength }]
  };

  let json = Buffer.from(JSON.stringify(doc), 'utf8');
  while (json.length % 4 !== 0) json = Buffer.concat([json, Buffer.from(' ')]);
  let binBuf = Buffer.concat(bin);
  while (binBuf.length % 4 !== 0) binBuf = Buffer.concat([binBuf, Buffer.from([0])]);

  const total = 12 + 8 + json.length + 8 + binBuf.length;
  const out = Buffer.alloc(total);
  let o = 0;
  out.writeUInt32LE(0x46546c67, o); o += 4;
  out.writeUInt32LE(2, o); o += 4;
  out.writeUInt32LE(total, o); o += 4;
  out.writeUInt32LE(json.length, o); o += 4;
  out.writeUInt32LE(0x4e4f534a, o); o += 4;
  json.copy(out, o); o += json.length;
  out.writeUInt32LE(binBuf.length, o); o += 4;
  out.writeUInt32LE(0x004e4942, o); o += 4;
  binBuf.copy(out, o);
  fs.writeFileSync(file, out);
  return { bytes: total, vertices: n, triangles: idx.length / 3 };
}
