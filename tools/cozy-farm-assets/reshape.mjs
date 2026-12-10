/**
 * Post-bake local reshaping for the pasture animals.
 *
 * Why this exists: the kit's parametric modules clamp every shape knob, and the
 * goat's horn clamp floor (0.75) is still long enough to read as a wild ibex.
 * There is no knob that fixes it, so the horn is shortened *after* baking, by
 * scaling only the horn's own vertices towards the ring where it meets the
 * skull.
 *
 * The selection is exact rather than geometric: the modules paint each part
 * with its own palette colour, and the baked vertex colours are that palette
 * converted to linear, so matching a part by colour is exact (verified to
 * 0.0000 distance). Nothing else on the animal can be caught by it.
 *
 * Every entry is a uniform scale about a pivot, so it cannot shear, twist or
 * self-intersect the part: a horn scaled towards its root stays a horn, just
 * shorter and thinner at the tip in proportion.
 */

/** sRGB hex -> linear RGB triple, matching what the modules write to COLOR_0. */
export function hexToLinear(hex) {
  const n = parseInt(hex.replace('#', ''), 16);
  const f = (v) => (v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4));
  return [f(((n >> 16) & 255) / 255), f(((n >> 8) & 255) / 255), f((n & 255) / 255)];
}

const EPS = 1e-4;

/**
 * The palette a module actually paints with, given the options passed to
 * createAsset().
 *
 * This has to mirror createAsset() exactly, because the modules resolve
 * colours in a specific order:
 *
 *   const colors = { ...palette, ...o.palette };
 *   for (const key of Object.keys(palette)) if (o[key] !== undefined) colors[key] = o[key];
 *
 * so a top-level option wins over `o.palette`, and `o.palette` wins over the
 * module default. Selecting vertices with the module default when the variant
 * overrides a colour finds nothing, which is how the first version of this
 * silently selected zero horn vertices and then threw.
 */
export function effectivePalette(modulePalette, knobs = {}) {
  const colors = { ...modulePalette, ...(knobs.palette || {}) };
  for (const key of Object.keys(modulePalette)) {
    if (knobs[key] !== undefined) colors[key] = knobs[key];
  }
  return colors;
}

/** Indices of every vertex painted with `paletteKey`, across all meshes. */
export function vertsOfPart(geometry, palette, paletteKey) {
  const want = hexToLinear(palette[paletteKey]);
  const col = geometry.attributes.color;
  const out = [];
  for (let i = 0; i < col.count; i++) {
    if (Math.abs(col.getX(i) - want[0]) < EPS
      && Math.abs(col.getY(i) - want[1]) < EPS
      && Math.abs(col.getZ(i) - want[2]) < EPS) out.push(i);
  }
  return out;
}

/**
 * Scale one part towards its own root, in place, handling left/right pairs.
 *
 * `pivot` is derived, not authored: it is the centroid of the lowest slice of
 * the part, which for a horn is the ring seated on the skull. Deriving it means
 * a knob change upstream cannot leave the pivot behind and tear the root open.
 *
 * Paired parts are split by the sign of x and each side gets its own pivot. A
 * single shared pivot would drag both horns towards the midline and make them
 * interpenetrate, which is exactly the kind of damage this function exists to
 * avoid.
 *
 * The root slice itself is left untouched (`pin`), so the part stays attached
 * to the body exactly as the module built it. The scale is uniform, so it cannot
 * shear or twist: a horn comes out shorter with the same curve.
 */
export function scalePartTowardsRoot(geometry, index, scale, opts = {}) {
  const slice = opts.slice ?? 0.08;
  const pin = opts.pin ?? true;
  const axis = opts.axis ?? 'y';
  const pos = geometry.attributes.position;
  if (!index.length) throw new Error('scalePartTowardsRoot: empty selection');
  const comp = axis === 'y' ? 1 : axis === 'x' ? 0 : 2;
  const get = (i) => (comp === 0 ? pos.getX(i) : comp === 1 ? pos.getY(i) : pos.getZ(i));

  const sides = [[], []];
  for (const i of index) sides[pos.getX(i) < 0 ? 0 : 1].push(i);

  let moved = 0;
  const pivots = [];
  for (const side of sides) {
    if (!side.length) continue;
    let lo = Infinity;
    let hi = -Infinity;
    for (const i of side) {
      lo = Math.min(lo, get(i));
      hi = Math.max(hi, get(i));
    }
    const band = lo + (hi - lo) * slice;
    const root = side.filter((i) => get(i) <= band);
    if (!root.length) throw new Error('scalePartTowardsRoot: no root ring found');

    const pivot = [0, 0, 0];
    for (const i of root) {
      pivot[0] += pos.getX(i);
      pivot[1] += pos.getY(i);
      pivot[2] += pos.getZ(i);
    }
    for (let k = 0; k < 3; k++) pivot[k] /= root.length;
    pivots.push(pivot);

    const pinned = new Set(pin ? root : []);
    for (const i of side) {
      if (pinned.has(i)) continue;
      pos.setXYZ(i,
        pivot[0] + (pos.getX(i) - pivot[0]) * scale,
        pivot[1] + (pos.getY(i) - pivot[1]) * scale,
        pivot[2] + (pos.getZ(i) - pivot[2]) * scale);
      moved++;
    }
  }
  pos.needsUpdate = true;
  return { pivots, moved, total: index.length };
}

/**
 * Shorten a curved part along its own arc while keeping its thickness.
 *
 * A uniform scale (scalePartTowardsRoot) shortens a horn but also thins it in
 * proportion, and at the scale factors needed to tame the goat's horns the
 * result reads as a flattened stub rather than a horn. What is wanted instead
 * is the same horn drawn on a shorter curve: each cross-section keeps its
 * radius, but the sections sit closer together.
 *
 * Sections are recovered topologically, not by grouping equal positions. The
 * modules emit unindexed triangles with every corner duplicated, so a
 * position-based grouping collapses to single points. Welding by position and
 * walking the edge graph from the root does recover them: the part is a swept
 * tube, so the shortest-path distance from the root ring is the same for every
 * vertex of a section and differs by one between neighbours.
 *
 * Each section then translates rigidly towards the root by `shorten` times its
 * own distance from the root, so the curve keeps its shape and every section
 * keeps its cross-section exactly.
 *
 * `shorten` is a fraction of the arc to remove: 0.4 leaves the horn 60% as long.
 */
export function shortenArc(geometry, index, shorten, opts = {}) {
  const slice = opts.slice ?? 0.08;
  const pos = geometry.attributes.position;
  if (!index.length) throw new Error('shortenArc: empty selection');

  const sides = [[], []];
  for (const i of index) sides[pos.getX(i) < 0 ? 0 : 1].push(i);

  let moved = 0;
  const report = [];
  for (const side of sides) {
    if (!side.length) continue;

    // Weld: one node per distinct position, remembering every source index.
    const nodeOf = new Map();
    const nodes = [];
    for (const i of side) {
      const k = [pos.getX(i), pos.getY(i), pos.getZ(i)].map((v) => v.toFixed(5)).join(',');
      let n = nodeOf.get(k);
      if (n === undefined) {
        n = nodes.length;
        nodeOf.set(k, n);
        nodes.push({ p: [pos.getX(i), pos.getY(i), pos.getZ(i)], src: [] });
      }
      nodes[n].src.push(i);
    }

    // Edge graph over the welded nodes.
    const adj = nodes.map(() => new Set());
    for (let t = 0; t + 2 < side.length; t += 3) {
      const tri = [side[t], side[t + 1], side[t + 2]].map((i) => nodeOf.get(
        [pos.getX(i), pos.getY(i), pos.getZ(i)].map((v) => v.toFixed(5)).join(',')));
      for (let a = 0; a < 3; a++) {
        const u = tri[a];
        const v = tri[(a + 1) % 3];
        if (u !== v) {
          adj[u].add(v);
          adj[v].add(u);
        }
      }
    }

    let lo = Infinity;
    let hi = -Infinity;
    for (const n of nodes) {
      lo = Math.min(lo, n.p[1]);
      hi = Math.max(hi, n.p[1]);
    }
    const band = lo + (hi - lo) * slice;
    const rootNodes = nodes.filter((n) => n.p[1] <= band);
    if (!rootNodes.length) throw new Error('shortenArc: no root ring found');

    const root = [0, 0, 0];
    for (const n of rootNodes) for (let k = 0; k < 3; k++) root[k] += n.p[k] / rootNodes.length;

    // Breadth-first distance from the root ring = section index along the tube.
    const level = new Array(nodes.length).fill(-1);
    let frontier = rootNodes.map((n) => nodes.indexOf(n));
    for (const n of frontier) level[n] = 0;
    let depth = 0;
    while (frontier.length) {
      const next = [];
      for (const u of frontier) {
        for (const v of adj[u]) if (level[v] === -1) { level[v] = depth + 1; next.push(v); }
      }
      frontier = next;
      depth++;
    }
    if (level.some((l) => l === -1)) throw new Error('shortenArc: part is not a connected tube');

    const sections = new Map();
    for (let n = 0; n < nodes.length; n++) {
      if (!sections.has(level[n])) sections.set(level[n], []);
      sections.get(level[n]).push(n);
    }

    const dist = (n) => Math.hypot(n.p[0] - root[0], n.p[1] - root[1], n.p[2] - root[2]);
    let arc = 0;
    for (const n of nodes) arc = Math.max(arc, dist(n));
    if (arc <= 0) throw new Error('shortenArc: degenerate part');

    const sizes = [];
    for (const [lv, list] of [...sections.entries()].sort((a, b) => a[0] - b[0])) {
      sizes.push(list.length);
      if (lv === 0) continue;
      const c = [0, 0, 0];
      for (const n of list) for (let k = 0; k < 3; k++) c[k] += nodes[n].p[k] / list.length;
      const f = shorten * (Math.hypot(c[0] - root[0], c[1] - root[1], c[2] - root[2]) / arc);
      const d = [(c[0] - root[0]) * f, (c[1] - root[1]) * f, (c[2] - root[2]) * f];
      for (const n of list) {
        for (const i of nodes[n].src) {
          pos.setXYZ(i, pos.getX(i) - d[0], pos.getY(i) - d[1], pos.getZ(i) - d[2]);
          moved++;
        }
      }
    }
    report.push({ root, arc, sections: sections.size, sizes });
  }
  pos.needsUpdate = true;
  return { report, moved, total: index.length };
}

/** Largest per-part scale, used to assert the reshape actually did something. */
export function partExtent(geometry, index) {
  const pos = geometry.attributes.position;
  const min = [Infinity, Infinity, Infinity];
  const max = [-Infinity, -Infinity, -Infinity];
  for (const i of index) {
    const p = [pos.getX(i), pos.getY(i), pos.getZ(i)];
    for (let k = 0; k < 3; k++) {
      min[k] = Math.min(min[k], p[k]);
      max[k] = Math.max(max[k], p[k]);
    }
  }
  return { min, max };
}
