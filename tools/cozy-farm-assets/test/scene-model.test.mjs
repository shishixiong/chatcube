// Pure-function tests for cozy-model.js against the real layout/data.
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

const skinned = new Set(['cow', 'farm-pig', 'sheep', 'farm-goat', 'chicken', 'farm-duck', 'farm-dog', 'farmer']);
for (const g of plan.cloned) if (!skinned.has(g.part)) fail(`cloned non-skinned part ${g.part}`);
for (const g of plan.instanced) if (skinned.has(g.part)) fail(`instanced skinned part ${g.part}`);
const instancedParts = new Set(plan.instanced.map((g) => g.part));
const clonedParts = new Set(plan.cloned.map((g) => g.part));
for (const p of instancedParts) if (clonedParts.has(p)) fail(`part ${p} appears in both buckets`);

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

console.log(`SCENE MODEL OK ${plan.instanced.length} instanced parts / `
  + `${plan.cloned.length} cloned parts / 617 placements`);
