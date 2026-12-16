// Pins the instancing plan and the wobble maths that replaced the per-clone
// animation. The bug this guards against: the old loop assigned rotation.x
// outright, wiping the rx = -180 that several placements use to mirror a model.
//
// Usage: node tools/cozy-farm-assets/test/scene-model.test.mjs
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '../../..');
const assets = path.join(root, 'entry/src/main/resources/rawfile/cozyfarm3d/assets');

function fail(msg) {
  console.error('FAIL ' + msg);
  process.exit(1);
}
function load(file, name) {
  const p = path.join(assets, file);
  if (!fs.existsSync(p)) fail(`${file} missing`);
  const sandbox = { window: {}, module: undefined };
  vm.createContext(sandbox);
  vm.runInContext(fs.readFileSync(p, 'utf8'), sandbox);
  return sandbox.window[name];
}

const model = load('cozy-model.js', 'CozyFarmModel');
const layout = load('cozy-layout.js', 'COZY_FARM_LAYOUT');
const data = load('cozy-data.js', 'CozyFarmData');

const plan = model.buildInstancingPlan(layout);
const total = plan.instanced.reduce((n, g) => n + g.placements.length, 0)
  + plan.cloned.reduce((n, g) => n + g.placements.length, 0);
if (total !== 617) fail(`plan covers ${total} placements, expected 617`);

// Only declared CLONED_PARTS may be cloned. The three pasture animals keep a
// skeleton now and are cloned so their bones can be driven per placement; the
// windpump has a sub-node fan. Everything else is instanced.
const cloned = new Set(plan.cloned.map((g) => g.part));
for (const part of cloned) {
  if (!model.CLONED_PARTS.includes(part)) fail(`cloned part ${part} is not declared cloned`);
}
const expectCloned = ['windpump-tower', 'cow', 'farm-goat', 'sheep'];
if (cloned.size !== expectCloned.length) {
  fail(`expected ${expectCloned.join(',')} cloned, got ${[...cloned].join(',')}`);
}
for (const part of expectCloned) if (!cloned.has(part)) fail(`${part} should be cloned`);

// The remaining formerly-skinned parts lost their skeletons and must still be
// instanced (no per-placement objects).
const stillInstanced = ['farm-pig', 'chicken', 'farm-duck', 'farm-dog', 'farmer'];
const instancedParts = new Set(plan.instanced.map((g) => g.part));
for (const part of stillInstanced) {
  if (!instancedParts.has(part)) fail(`${part} should be instanced`);
  if (cloned.has(part)) fail(`${part} appears in both buckets`);
}
for (const p of instancedParts) if (cloned.has(p)) fail(`part ${p} appears in both buckets`);

// Wobbling parts must still be instanced, since they animate via matrices.
for (const part of Object.keys(model.WOBBLE_PARTS)) {
  if (!instancedParts.has(part)) fail(`wobble part ${part} must be instanced`);
  const group = plan.instanced.find((g) => g.part === part);
  if (!group || group.placements.length === 0) fail(`wobble part ${part} has no placements`);
}

// Every wobble placement keeps its own rx/rz available for mirroring.
const mirrored = {};
for (const part of Object.keys(model.WOBBLE_PARTS)) {
  const group = plan.instanced.find((g) => g.part === part);
  const n = group.placements.filter((p) => Math.abs(p.rx || 0) > 1 || Math.abs(p.rz || 0) > 1).length;
  mirrored[part] = n;
  if (n === 0) fail(`${part} has no mirrored placements; the wobble regression is untested`);
}

if (model.wordIdForPart(data, 'beehive') !== 'beehive') fail('beehive word lookup failed');
if (model.wordIdForPart(data, 'stone-path-tile') !== null) fail('ground tiles must not map to a word');
if (model.wordIdForPart(data, 'not-a-part') !== null) fail('unknown part must map to null');

const barn = model.resolveView(data, 'barn_zone');
if (barn !== data.views.barn_zone) fail('barn_zone view not resolved');
if (model.resolveView(data, 'nope') !== data.views.overview) fail('unknown view must fall back to overview');

for (const o of data.objects) {
  if (model.wordIdForPart(data, o.part) !== o.id) fail(`part ${o.part} does not map back to ${o.id}`);
}

const c1 = model.centerOfPlacement([1, 0, 0], { x: 13.2, y: 0, z: -6.6, ry: 90 });
if (Math.abs(c1.x - 13.2) > 1e-6 || Math.abs(c1.y) > 1e-6 || Math.abs(c1.z + 7.6) > 1e-6) {
  fail('centerOfPlacement must rotate the local centre by the placement ry: ' + JSON.stringify(c1));
}
const c2 = model.centerOfPlacement([0, 1, 0], { x: 0, y: 0, z: 0, s: 2 });
if (Math.abs(c2.y - 2) > 1e-6) fail('centerOfPlacement must apply placement scale');

const nearest = model.nearestPoint([{ x: 0, y: 0, z: 0 }, { x: 10, y: 0, z: 0 }], { x: 9, y: 0, z: 0 });
if (!nearest || nearest.x !== 10) fail('nearestPoint must pick the closest centre');

// ---- tile LOD ----

// Every declared LOD part must be an instanced ground tile with placements,
// otherwise the LOD pair is built for nothing.
const lodParts = Object.keys(model.LOD_PARTS);
if (lodParts.length !== 5) fail(`expected 5 LOD parts, got ${lodParts.length}`);
for (const part of lodParts) {
  const group = plan.instanced.find((g) => g.part === part);
  if (!group) fail(`LOD part ${part} is not instanced`);
  if (group.placements.length === 0) fail(`LOD part ${part} has no placements`);
  if (cloned.has(part)) fail(`LOD part ${part} must not be cloned`);
  if (model.WOBBLE_PARTS[part]) fail(`LOD part ${part} must not also wobble`);
}
const lodPlacements = lodParts.reduce(
  (n, p) => n + plan.instanced.find((g) => g.part === p).placements.length, 0);

// The two thresholds must form a real band: a single flip point would make a
// tile sitting on it flicker between levels while the camera eases.
if (!(model.LOD_CONFIG.switchIn < model.LOD_CONFIG.switchOut)) {
  fail(`switchIn ${model.LOD_CONFIG.switchIn} must be below switchOut ${model.LOD_CONFIG.switchOut}`);
}

// Sweep a tile past both thresholds and assert the level only flips inside the
// band, and that a tile already on the LOD stays there until it comes back in.
const at = (dist) => ({ x: 0, y: 0, z: 0 });
const cam = (d) => ({ x: 0, y: 0, z: d });
if (model.lodForPlacement(cam(10), at(0), false) !== false) {
  fail('a tile 10 m away must draw the full model');
}
if (model.lodForPlacement(cam(model.LOD_CONFIG.switchOut + 1), at(0), false) !== true) {
  fail('a tile beyond switchOut must switch to the LOD');
}
// Inside the band the answer depends on the previous level: that is the
// hysteresis, and both branches must disagree or the band is dead.
const inBand = (model.LOD_CONFIG.switchIn + model.LOD_CONFIG.switchOut) / 2;
if (model.lodForPlacement(cam(inBand), at(0), false) !== false) {
  fail('inside the band a full-model tile must stay on the full model');
}
if (model.lodForPlacement(cam(inBand), at(0), true) !== true) {
  fail('inside the band an LOD tile must stay on the LOD');
}
if (model.lodForPlacement(cam(model.LOD_CONFIG.switchIn - 1), at(0), true) !== false) {
  fail('a tile closer than switchIn must return to the full model');
}

// Distance must be measured in 3D: the camera sits above the ground, so a tile
// directly below it is further than its horizontal offset suggests.
if (model.lodForPlacement({ x: 0, y: 40, z: 0 }, at(0), false) !== true) {
  fail('a tile 40 m below the camera must switch to the LOD');
}

// The config is mutable so the host can retune it; flipping it must take
// effect on the next call rather than being baked in at module load.
model.LOD_CONFIG.switchOut = 1e9;
model.LOD_CONFIG.switchIn = 1e9;
if (model.lodForPlacement(cam(500), at(0), false) !== false) {
  fail('raising switchOut must keep every tile on the full model');
}
model.LOD_CONFIG.switchOut = 0;
model.LOD_CONFIG.switchIn = 0;
if (model.lodForPlacement(cam(0.5), at(0), false) !== true) {
  fail('lowering switchOut must put every tile on the LOD');
}

// ---- pasture boxes ----
const pastures = model.PASTURES;
if (!Array.isArray(pastures) || pastures.length !== 2) fail('expected 2 pasture boxes');
let inPasture = 0;
for (const g of plan.cloned) {
  if (!['cow', 'farm-goat', 'sheep'].includes(g.part)) continue;
  for (const p of g.placements) {
    const idx = model.pastureIndexOf(pastures, p.x, p.z);
    if (idx >= 0) inPasture += 1;
  }
}
if (inPasture !== 9) fail(`expected 9 pasture animals inside the roam boxes, got ${inPasture}`);
for (const b of pastures) {
  if (!(b.x0 < b.x1 && b.z0 < b.z1)) fail('pasture box has inverted bounds');
}
if (model.pastureIndexOf(pastures, 0, 0) !== -1) fail('the farm centre must not be inside a pasture');

console.log(`SCENE MODEL OK ${plan.instanced.length} instanced / ${plan.cloned.length} cloned `
  + `/ 617 placements / mirrored wobble placements ${JSON.stringify(mirrored)} `
  + `/ ${lodParts.length} LOD parts over ${lodPlacements} placements`);
