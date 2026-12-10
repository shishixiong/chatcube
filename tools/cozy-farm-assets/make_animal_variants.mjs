#!/usr/bin/env node
/**
 * Regenerate the three pasture animals from the kit's parametric modules with
 * tuned shape knobs and palettes, writing them back over raw/kit/<part>.glb.
 *
 * Usage:
 *   node tools/cozy-farm-assets/make_animal_variants.mjs
 *
 * Why this exists: the kit ships cow / goat / sheep at their default knob
 * values, which read poorly in the scene. The goat's horns are long enough to
 * pass for a wild ibex, the sheep's head is too small to read at the overview
 * camera distance, the cow's horns are oversized for a dairy cow, and all three
 * are dimmer and greyer than the rest of the scene. The modules expose the
 * proportions as knobs and the zone colours as a palette, so the fix is to
 * re-bake the parts rather than to remodel them.
 *
 * The modules are the kit's licensed source, not CC BY, so they are never
 * committed: this script reads them from raw/kit/ (git-ignored) and only the
 * baked GLB is shipped. It needs a modern three for the modules' own imports
 * (`three/addons/...`), which is why it does not use the repo's r128.
 *
 *   npm --prefix /tmp/cozy-gen install three@0.180.0
 *   COZY_GEN_MODULES=tools/cozy-farm-assets/raw/kit \
 *   COZY_GEN_THREE=/tmp/cozy-gen/node_modules/three \
 *   node tools/cozy-farm-assets/make_animal_variants.mjs
 *
 * Constraints this script holds, because breaking either one is a regression
 * the eye catches immediately:
 *
 *   1. The overall bounding box must not shrink. Every knob here is a local
 *      feature (horns, ears, beard, head, tail, crest). The knobs that scale
 *      the whole animal (length, width, withers, legs, build) are left alone:
 *      the placements come from the kit's scene and were authored against the
 *      default size, so a smaller animal would leave it floating or clipped.
 *      The script asserts the box is unchanged to within a few centimetres.
 *   2. No part may render pure black. That is what caught the `udder` trap: in
 *      cow.mjs `udder` is both a shape knob and a palette key, and createAsset()
 *      copies any provided option over the palette, so passing `udder: 0.8` sets
 *      the udder's *colour* to the number 0.8 and renders it black. The
 *      assertion below fails if that ever happens again.
 *   3. Palette overrides must not collide. The reshape pass selects a part by
 *      its vertex colour, so two zones sharing a colour would be reshaped
 *      together. Overriding a colour to another zone's value is caught here
 *      rather than by a mysteriously mangled goat.
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { effectivePalette, hexToLinear, vertsOfPart, shortenArc } from './reshape.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const MODULES = process.env.COZY_GEN_MODULES || path.join(here, 'raw/kit');
const THREE_DIR = process.env.COZY_GEN_THREE || '/tmp/cozy-gen/node_modules/three';
const OUT = path.join(here, 'raw/kit');
const ORIG = path.join(here, 'raw/kit-orig');

// part -> { module, knobs, reshape }.
//
// `knobs` are the modules' own parametric options. `reshape` is a post-bake
// pass for the one thing the knobs cannot reach: the goat's horn clamp floor
// (0.75) still leaves horns long enough to read as a wild ibex, so the horn is
// shortened along its own arc afterwards. See reshape.mjs for why that is done
// on the baked mesh rather than by reaching past the clamp.
//
// `palette` inside knobs recolours named zones. Every override must stay
// distinct from the other zone colours, because the reshape pass selects a part
// by its vertex colour: two zones sharing a colour would be selected together
// and the wrong part would move. The script asserts that below.
//
// Keep every knob a local feature; see constraint 1.
const VARIANTS = {
  'cow': {
    module: 'cow.mjs',
    // head stays at 1.1: at 1.12 the cow's eye facets cross a degeneracy
    // threshold and the module re-triangulates them, adding 8 triangles. That
    // is harmless visually but breaks the "knobs reshape, never rebuild" rule
    // the tests pin, and 1.1 is visually indistinguishable here.
    knobs: {
      horns: 0.8, ears: 1.2, head: 1.1,
      palette: {
        coat: '#F7F0DF', patch: '#8A5A3A', muzzle: '#E0A99A',
        horn: '#E6DCC0', udder: '#E3B0A2', inner: '#7A4A2C',
      },
    },
  },
  'farm-goat': {
    module: 'farm-goat.mjs',
    knobs: {
      horns: 0.75, ears: 1.2, head: 1.1,
      palette: {
        coat: '#F3E7CC', stocking: '#8A6846', horn: '#5A4230',
        beard: '#7A5A3E', hoof: '#33261C',
      },
    },
    reshape: [{ part: 'horn', shorten: 0.42 }],
  },
  'sheep': {
    module: 'sheep.mjs',
    knobs: {
      head: 1.1, ears: 1.2, tail: 1.15, crest: 0.8,
      palette: {
        coat: '#FBF6EA', face: '#4A382C', hoof: '#33281F', inner: '#8A6E5C',
      },
    },
  },
};

// Two knobs are unusable. In these modules a name can be both a shape knob and
// a palette key, and createAsset() ends with
//
//   for (const key of Object.keys(palette)) if (o[key] !== undefined) colors[key] = o[key];
//
// which copies the option straight into the palette. Passing `udder: 0.8` or
// `beard: 1.3` therefore sets that part's *colour* to the number, and hexOf()
// passes a number through untouched, so the udder and the beard render black.
// `palette` cannot rescue it either: that loop runs last and overwrites it.
//
// The script re-derives this set from each module instead of trusting a
// hand-written list, so a future kit revision cannot quietly reintroduce one.
function paletteCollisions(modulePath) {
  const src = fs.readFileSync(modulePath, 'utf8');
  const pal = /^var palette = \{(.*?)\};/m.exec(src);
  const cfg = /^var CFG = \{(.*?)\};/m.exec(src);
  if (!pal || !cfg) fail(`cannot read palette/CFG from ${modulePath}`);
  const keys = (s) => new Set([...s.matchAll(/(\w+)\s*:/g)].map((m) => m[1]));
  const shared = [...keys(pal[1])].filter((k) => keys(cfg[1]).has(k));
  return new Set(shared);
}

function fail(msg) {
  console.error('FAIL ' + msg);
  process.exit(1);
}

// GLTFExporter's binary path wants FileReader, which node does not have.
if (typeof globalThis.FileReader === 'undefined') {
  globalThis.FileReader = class {
    readAsArrayBuffer(blob) {
      blob.arrayBuffer().then((b) => { this.result = b; this.onloadend && this.onloadend(); });
    }
    readAsDataURL(blob) {
      blob.arrayBuffer().then((b) => {
        this.result = 'data:application/octet-stream;base64,' + Buffer.from(b).toString('base64');
        this.onloadend && this.onloadend();
      });
    }
  };
}

const threeUrl = pathToFileURL(path.join(THREE_DIR, 'build/three.module.js')).href;
const THREE = await import(threeUrl);
const { GLTFExporter } = await import(
  pathToFileURL(path.join(THREE_DIR, 'examples/jsm/exporters/GLTFExporter.js')).href);

// The modules import the bare specifiers "three" and "three/addons/...", so
// they must resolve from a directory whose node_modules holds this three.
const moduleDir = path.dirname(THREE_DIR.endsWith('three') ? THREE_DIR : path.join(THREE_DIR, 'three'));
const resolveFrom = path.join(moduleDir, 'noop.mjs');
void resolveFrom;

function readGlb(file) {
  const d = fs.readFileSync(file);
  const jlen = d.readUInt32LE(12);
  const doc = JSON.parse(d.slice(20, 20 + jlen).toString('utf8'));
  const off = 20 + jlen;
  const blen = d.readUInt32LE(off);
  return { doc, bin: d.slice(off + 8, off + 8 + blen) };
}

function accessorRows(doc, bin, index) {
  const a = doc.accessors[index];
  const bv = doc.bufferViews[a.bufferView];
  const base = (bv.byteOffset || 0) + (a.byteOffset || 0);
  const n = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4 }[a.type];
  const fmt = { 5126: 'f', 5123: 'H', 5121: 'B' }[a.componentType];
  const size = { f: 4, H: 2, B: 1 }[fmt];
  const stride = bv.byteStride || size * n;
  const rows = [];
  for (let k = 0; k < a.count; k++) {
    const vals = [];
    for (let c = 0; c < n; c++) {
      const o = base + k * stride + c * size;
      vals.push(fmt === 'f' ? bin.readFloatLE(o) : fmt === 'H' ? bin.readUInt16LE(o) : bin.readUInt8(o));
    }
    rows.push(vals);
  }
  return rows;
}

/** Bounding box and the set of distinct vertex colours, for the assertions. */
function profile(file) {
  const { doc, bin } = readGlb(file);
  const min = [Infinity, Infinity, Infinity];
  const max = [-Infinity, -Infinity, -Infinity];
  const colors = new Set();
  let tris = 0;
  for (const mesh of doc.meshes) {
    for (const prim of mesh.primitives) {
      for (const row of accessorRows(doc, bin, prim.attributes.POSITION)) {
        for (let i = 0; i < 3; i++) {
          min[i] = Math.min(min[i], row[i]);
          max[i] = Math.max(max[i], row[i]);
        }
      }
      for (const row of accessorRows(doc, bin, prim.attributes.COLOR_0)) {
        colors.add(row.map((v) => v.toFixed(3)).join(','));
      }
      // The kit's own GLBs are unindexed; the exporter's are indexed.
      if (prim.indices !== undefined) {
        tris += doc.accessors[prim.indices].count / 3;
      } else {
        tris += doc.accessors[prim.attributes.POSITION].count / 3;
      }
    }
  }
  return { min, max, colors, tris };
}

const exporter = new GLTFExporter();
let changed = 0;

/** Highest y among the given vertices, for the reshape height budget. */
function topOfPart(geometry, index) {
  const pos = geometry.attributes.position;
  let top = -Infinity;
  for (const i of index) top = Math.max(top, pos.getY(i));
  return top;
}

for (const [part, spec] of Object.entries(VARIANTS)) {
  const modulePath = path.join(MODULES, spec.module);
  if (!fs.existsSync(modulePath)) fail(`missing module ${modulePath}`);

  const banned = paletteCollisions(modulePath);
  for (const key of Object.keys(spec.knobs)) {
    if (key === 'palette') continue;
    if (banned.has(key)) {
      fail(`${part}: knob "${key}" is also a palette key in ${spec.module}, so passing it `
        + 'would repaint that part with a number; drop it from the variant');
    }
  }

  const mod = await import(pathToFileURL(modulePath).href);

  // Constraint 3: an override must not land on another zone's colour, or the
  // reshape pass would select two parts at once. Compared in linear space,
  // which is what the vertex colours actually store.
  const palette = effectivePalette(mod.palette, spec.knobs);
  const seen = new Map();
  for (const [zone, hex] of Object.entries(palette)) {
    const lin = hexToLinear(hex).map((v) => v.toFixed(4)).join(',');
    if (seen.has(lin)) {
      fail(`${part}: zones "${seen.get(lin)}" and "${zone}" both resolve to ${hex}; `
        + 'the reshape pass selects parts by vertex colour and would move both');
    }
    seen.set(lin, zone);
  }

  const asset = mod.createAsset(spec.knobs);

  // How much height the reshape pass is allowed to remove. Horns are the
  // tallest point on the goat, so shortening them legitimately lowers the box
  // without the body getting any smaller; the allowance has to come from the
  // reshape that was actually applied rather than being a guessed constant.
  let reshapeHeightBudget = 0;
  for (const op of spec.reshape || []) {
    let hit = 0;
    asset.traverse((n) => {
      if (!n.isSkinnedMesh) return;
      const idx = vertsOfPart(n.geometry, palette, op.part);
      const beforeTop = topOfPart(n.geometry, idx);
      const r = shortenArc(n.geometry, idx, op.shorten);
      const afterTop = topOfPart(n.geometry, idx);
      reshapeHeightBudget += Math.max(0, beforeTop - afterTop);
      hit += r.moved;
      console.log(`  reshape ${part}.${op.part} shorten ${op.shorten}: `
        + `${r.report.length} sides, ${r.report[0].sections} sections, ${r.moved} verts, `
        + `top ${beforeTop.toFixed(3)} -> ${afterTop.toFixed(3)}`);
    });
    if (!hit) fail(`${part}: reshape of "${op.part}" moved nothing; check the palette key`);
  }

  const buf = await exporter.parseAsync(asset, { binary: true, animations: [] });
  const tmp = path.join(OUT, `${part}.variant.glb`);
  fs.writeFileSync(tmp, Buffer.from(buf));

  // The original GLB is the reference for both constraints. On a first run the
  // kit's own GLB is the reference; afterwards the backup in raw/kit-orig is,
  // so re-running the script stays idempotent.
  const origFile = path.join(ORIG, `${part}.glb`);
  if (!fs.existsSync(origFile)) {
    fs.mkdirSync(ORIG, { recursive: true });
    fs.copyFileSync(path.join(OUT, `${part}.glb`), origFile);
  }
  const before = profile(origFile);
  const after = profile(tmp);

  // Constraint 1: the footprint must not shrink, and the height may only drop
  // by what the knobs and the reshape pass account for. Horizontal extent is
  // what the placements were authored against, so that is checked tightly.
  for (let i = 0; i < 3; i++) {
    const was = before.max[i] - before.min[i];
    const now = after.max[i] - after.min[i];
    const allowed = i === 1 ? 0.12 + reshapeHeightBudget : 0.06;
    if (now < was - allowed) {
      fail(`${part}: axis ${i} shrank from ${was.toFixed(3)} to ${now.toFixed(3)}; `
        + 'a whole-body knob must have been touched');
    }
  }

  // Constraint 2: the palette must survive as the same *set of zones*, and no
  // zone may be black. The colours themselves are meant to change now, so this
  // checks the count and the black failure mode rather than exact values.
  if (after.colors.size !== before.colors.size) {
    fail(`${part}: zone count changed ${before.colors.size} -> ${after.colors.size}; `
      + 'a knob must have been written into the palette');
  }
  if (after.colors.has('0.000,0.000,0.000')) {
    fail(`${part}: contains pure black vertices; a knob was written into the palette`);
  }

  fs.renameSync(tmp, path.join(OUT, `${part}.glb`));
  changed++;
  const size = (f) => (f.max.map((v, i) => (v - f.min[i]).toFixed(2)).join(' x '));
  console.log(`OK ${part} tris ${before.tris} -> ${after.tris}  size ${size(before)} -> ${size(after)}`);
}

console.log(`VARIANTS OK ${changed} parts`);
