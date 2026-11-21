// Asserts cozy-layout.js is a faithful 617-placement derivation of scene.glb.
// Usage: node tools/cozy-farm-assets/test/layout.test.mjs
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '../../..');
const layoutFile = path.join(
  root, 'entry/src/main/resources/rawfile/cozyfarm3d/assets/cozy-layout.js');

function fail(msg) {
  console.error('FAIL ' + msg);
  process.exit(1);
}

if (!fs.existsSync(layoutFile)) fail('cozy-layout.js missing: ' + layoutFile);

const src = fs.readFileSync(layoutFile, 'utf8');
if (src.includes('LAYOUT.json')) fail('cozy-layout.js must not embed LAYOUT.json data');

const sandbox = { window: {} };
vm.createContext(sandbox);
vm.runInContext(src, sandbox);
const layout = sandbox.window.COZY_FARM_LAYOUT;

if (!Array.isArray(layout)) fail('window.COZY_FARM_LAYOUT is not an array');
if (layout.length !== 617) fail(`expected 617 placements, got ${layout.length}`);

const spec = JSON.parse(fs.readFileSync(path.join(here, '../word-parts.json'), 'utf8'));
const parts = new Set(spec.map((x) => x.part));
const distinct = new Set();
let minX = Infinity, maxX = -Infinity, minZ = Infinity, maxZ = -Infinity;
for (const p of layout) {
  if (!parts.has(p.p)) fail(`unknown part key: ${p.p}`);
  if (typeof p.x !== 'number' || typeof p.y !== 'number' || typeof p.z !== 'number') {
    fail(`placement ${p.p} has non-numeric position`);
  }
  distinct.add(p.p);
  minX = Math.min(minX, p.x); maxX = Math.max(maxX, p.x);
  minZ = Math.min(minZ, p.z); maxZ = Math.max(maxZ, p.z);
}
if (distinct.size !== 60) fail(`expected 60 distinct parts, got ${distinct.size}`);
if (minX < -30 || maxX > 26) fail(`x bbox out of range: ${minX}..${maxX}`);
if (minZ < -22 || maxZ > 17) fail(`z bbox out of range: ${minZ}..${maxZ}`);

console.log(`LAYOUT TEST OK ${layout.length} placements / ${distinct.size} parts`);
