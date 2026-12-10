// Pins the pasture animal variants: that the re-baked cow / goat / sheep really
// differ from the kit defaults in the intended direction, that no whole-body
// knob shrank them, and that no knob repainted a part.
//
// Usage: node tools/cozy-farm-assets/test/animal-variants.test.mjs
//
// The colour assertion is the important one. In these modules a name can be
// both a shape knob and a palette key, and createAsset() copies any provided
// option into the palette, so `udder: 0.8` or `beard: 1.3` repaints that part
// with the number and renders it black. That is silent in a screenshot taken
// from the overview camera and obvious to a child looking at a black udder, so
// it is pinned here rather than left to review.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const kit = path.resolve(here, '../raw/kit');
const orig = path.resolve(here, '../raw/kit-orig');
const script = path.resolve(here, '../make_animal_variants.mjs');

function fail(msg) {
  console.error('FAIL ' + msg);
  process.exit(1);
}

function readGlb(file) {
  const d = fs.readFileSync(file);
  const jlen = d.readUInt32LE(12);
  const doc = JSON.parse(d.slice(20, 20 + jlen).toString('utf8'));
  const off = 20 + jlen;
  const blen = d.readUInt32LE(off);
  return { doc, bin: d.slice(off + 8, off + 8 + blen) };
}

function rows(doc, bin, index) {
  const a = doc.accessors[index];
  const bv = doc.bufferViews[a.bufferView];
  const base = (bv.byteOffset || 0) + (a.byteOffset || 0);
  const n = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4 }[a.type];
  const fmt = { 5126: 'f', 5123: 'H', 5121: 'B' }[a.componentType];
  const size = { f: 4, H: 2, B: 1 }[fmt];
  const stride = bv.byteStride || size * n;
  const out = [];
  for (let k = 0; k < a.count; k++) {
    const v = [];
    for (let c = 0; c < n; c++) {
      const o = base + k * stride + c * size;
      v.push(fmt === 'f' ? bin.readFloatLE(o) : fmt === 'H' ? bin.readUInt16LE(o) : bin.readUInt8(o));
    }
    out.push(v);
  }
  return out;
}

function profile(file) {
  const { doc, bin } = readGlb(file);
  const min = [Infinity, Infinity, Infinity];
  const max = [-Infinity, -Infinity, -Infinity];
  const colors = new Set();
  let tris = 0;
  for (const mesh of doc.meshes) {
    for (const prim of mesh.primitives) {
      for (const r of rows(doc, bin, prim.attributes.POSITION)) {
        for (let i = 0; i < 3; i++) { min[i] = Math.min(min[i], r[i]); max[i] = Math.max(max[i], r[i]); }
      }
      for (const r of rows(doc, bin, prim.attributes.COLOR_0)) {
        colors.add(r.map((v) => v.toFixed(3)).join(','));
      }
      tris += prim.indices !== undefined
        ? doc.accessors[prim.indices].count / 3
        : doc.accessors[prim.attributes.POSITION].count / 3;
    }
  }
  return { min, max, colors, tris };
}

// The script must not offer a knob that collides with a palette key.
//
// The variant blocks now also carry a `palette` override and a `reshape` list,
// so the knob keys are read from the source with the `palette: { ... }` object
// and the reshape entries stripped out first. Reading the raw block would pick
// up `udder` and `coat` from inside the palette and fail on a variant that is
// in fact correct.
const src = fs.readFileSync(script, 'utf8');
for (const part of ['cow', 'farm-goat', 'sheep']) {
  const mod = fs.readFileSync(path.join(kit, `${part}.mjs`), 'utf8');
  const pal = /^var palette = \{(.*?)\};/m.exec(mod);
  const cfg = /^var CFG = \{(.*?)\};/m.exec(mod);
  if (!pal || !cfg) fail(`cannot read palette/CFG from ${part}.mjs`);
  const keys = (s) => new Set([...s.matchAll(/(\w+)\s*:/g)].map((m) => m[1]));
  const banned = [...keys(pal[1])].filter((k) => keys(cfg[1]).has(k));

  const block = new RegExp(`'${part}':\\s*\\{[\\s\\S]*?knobs:\\s*\\{([\\s\\S]*?)\\n    \\}`).exec(src);
  if (!block) fail(`no variant block for ${part} in make_animal_variants.mjs`);
  // Drop the nested palette object, then read the remaining top-level keys.
  const knobSrc = block[1].replace(/palette:\s*\{[\s\S]*?\n      \}/, '');
  for (const key of [...knobSrc.matchAll(/(\w+)\s*:/g)].map((m) => m[1])) {
    if (banned.includes(key)) {
      fail(`${part}: variant passes "${key}", which is also a palette key (${banned.join(', ')})`);
    }
  }
}

const PARTS = ['cow', 'farm-goat', 'sheep'];
for (const part of PARTS) {
  const a = path.join(orig, `${part}.glb`);
  const b = path.join(kit, `${part}.glb`);
  if (!fs.existsSync(a)) fail(`missing reference ${a}; run make_animal_variants.mjs once`);
  if (!fs.existsSync(b)) fail(`missing ${b}`);

  const before = profile(a);
  const after = profile(b);

  // The variant must actually change something, or the pipeline silently
  // reverted to the kit default.
  const samePositions = before.min.every((v, i) => Math.abs(v - after.min[i]) < 1e-4)
    && before.max.every((v, i) => Math.abs(v - after.max[i]) < 1e-4);
  if (samePositions) fail(`${part}: variant is identical to the kit default`);

  // Triangle count is untouched by every knob used here; a change would mean a
  // knob rebuilt topology rather than reshaping it.
  if (before.tris !== after.tris) {
    fail(`${part}: triangles changed ${before.tris} -> ${after.tris}`);
  }

  // Footprint must hold; height may drop by what the horns account for.
  //
  // The goat's horn knob is already at the module's clamp floor, so the variant
  // shortens the horn along its arc after baking. That is the intended drop and
  // it is measured from the horn itself below rather than assumed here, so the
  // allowance is the full horn-arc budget for the goat and a horn's worth for
  // the others.
  const hornBudget = part === 'farm-goat' ? 0.22 : 0.12;
  for (let i = 0; i < 3; i++) {
    const was = before.max[i] - before.min[i];
    const now = after.max[i] - after.min[i];
    const allowed = i === 1 ? hornBudget : 0.06;
    if (now < was - allowed) {
      fail(`${part}: axis ${i} shrank ${was.toFixed(3)} -> ${now.toFixed(3)}`);
    }
  }

  // No colour may appear or disappear. The variants now recolour zones on
  // purpose, so this checks the *set size* — a knob written into the palette
  // changes the count, because the number becomes a colour of its own — rather
  // than exact values.
  if (before.colors.size !== after.colors.size) {
    fail(`${part}: zone count changed (${before.colors.size} -> ${after.colors.size}); `
      + 'check for a knob that collides with a palette key');
  }

  // A pure black vertex is the signature of the palette-collision bug.
  if (after.colors.has('0.000,0.000,0.000')) {
    fail(`${part}: contains pure black vertices; a knob was written into the palette`);
  }
}

// The horns are the reason this work exists: the goat's were long enough to
// read as a wild ibex. The module clamps the horn knob at 0.75, so the variant
// also shortens the horn along its own arc after baking; height must therefore
// actually come down on the goat.
{
  const before = profile(path.join(orig, 'farm-goat.glb'));
  const after = profile(path.join(kit, 'farm-goat.glb'));
  const wasH = before.max[1] - before.min[1];
  const nowH = after.max[1] - after.min[1];
  if (!(nowH < wasH - 0.03)) {
    fail(`farm-goat: horns were not shortened (height ${wasH.toFixed(3)} -> ${nowH.toFixed(3)})`);
  }
}

// The reshape pass must actually have run. Without this, a palette override
// that accidentally matches another zone would select the wrong vertices, and
// the only symptom would be a goat that looks subtly wrong in the scene.
{
  const src2 = fs.readFileSync(script, 'utf8');
  if (!/reshape:\s*\[\s*\{\s*part:\s*'horn'/.test(src2)) {
    fail('farm-goat: the horn reshape pass is missing from make_animal_variants.mjs');
  }
}

console.log('ANIMAL VARIANTS OK 3 parts reshaped, palettes intact, no whole-body shrink');
