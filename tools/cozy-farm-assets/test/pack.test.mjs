// Asserts the packed base64 models, manifest and credits.
// Usage: node tools/cozy-farm-assets/test/pack.test.mjs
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

const manifestFile = path.join(assets, 'models-manifest.js');
if (!fs.existsSync(manifestFile)) fail('models-manifest.js missing');

const sandbox = { window: {} };
vm.createContext(sandbox);
vm.runInContext(fs.readFileSync(manifestFile, 'utf8'), sandbox);
const manifest = sandbox.window.CozyFarmModelManifest;
if (!Array.isArray(manifest) || manifest.length !== 60) {
  fail(`expected 60 manifest entries, got ${Array.isArray(manifest) ? manifest.length : 'none'}`);
}

const ids = new Set();
let b64Total = 0;
let triTotal = 0;
let lodCount = 0;
// Weighted by placement count: that is what the scene actually draws.
let sceneFull = 0;
let sceneLod = 0;
const placements = {};
{
  const sandbox2 = { window: {} };
  vm.createContext(sandbox2);
  vm.runInContext(fs.readFileSync(path.join(assets, 'cozy-layout.js'), 'utf8'), sandbox2);
  for (const p of sandbox2.window.COZY_FARM_LAYOUT) {
    placements[p.p] = (placements[p.p] || 0) + 1;
  }
}
for (const entry of manifest) {
  if (ids.has(entry.id)) fail(`duplicate manifest id ${entry.id}`);
  ids.add(entry.id);
  const file = path.join(root, 'entry/src/main/resources/rawfile/cozyfarm3d', entry.file);
  if (!fs.existsSync(file)) fail(`missing model file ${entry.file}`);
  const src = fs.readFileSync(file, 'utf8');
  if (!src.includes('window.COZY_FARM_MODELS[')) fail(`${entry.file} has no COZY_FARM_MODELS entry`);
  b64Total += src.length;
  // The old pipeline left the seven animals unindexed, so pack.py counted their
  // triangles as zero. Welding indexes everything, so every entry must be > 0.
  if (!Number.isInteger(entry.triangles) || entry.triangles <= 0) {
    fail(`${entry.id} has ${entry.triangles} triangles in the manifest`);
  }
  triTotal += entry.triangles;
  const count = placements[entry.id] || 0;

  if (entry.lod) {
    const lodFile = path.join(root, 'entry/src/main/resources/rawfile/cozyfarm3d', entry.lod.file);
    if (!fs.existsSync(lodFile)) fail(`missing LOD file ${entry.lod.file}`);
    const lodSrc = fs.readFileSync(lodFile, 'utf8');
    if (!lodSrc.includes('window.COZY_FARM_MODELS_LOD[')) {
      fail(`${entry.lod.file} has no COZY_FARM_MODELS_LOD entry`);
    }
    b64Total += lodSrc.length;
    if (!Number.isInteger(entry.lod.triangles) || entry.lod.triangles <= 0) {
      fail(`${entry.id} LOD has ${entry.lod.triangles} triangles`);
    }
    if (entry.lod.triangles >= entry.triangles) {
      fail(`${entry.id} LOD is not smaller: ${entry.lod.triangles} vs ${entry.triangles}`);
    }
    lodCount += 1;
    sceneFull += entry.triangles * count;
    sceneLod += entry.lod.triangles * count;
  }
}
if (lodCount !== 5) fail(`expected 5 parts with a LOD, got ${lodCount}`);
// Per tile the saving varies a lot (the plank walkway keeps its stripes and
// only drops to 57%), so the bound that matters is the placement-weighted
// total across the 284 tile placements.
if (sceneLod > sceneFull * 0.3) {
  fail(`tile LODs draw ${sceneLod} of ${sceneFull} triangles, expected under 30%`);
}
// Welded + de-skinned output plus the tile LODs is ~2.3MB. The bound is a guard
// against silently shipping the unstripped kit again (which was 8.45MB).
if (b64Total < 1.5e6 || b64Total > 3.5e6) {
  fail(`packed model JS total ${b64Total} outside 1.5-3.5MB`);
}

const creditsFile = path.join(root, 'entry/src/main/resources/rawfile/cozyfarm3d/credits.txt');
if (!fs.existsSync(creditsFile)) fail('credits.txt missing');
const credits = fs.readFileSync(creditsFile, 'utf8');
for (const needle of ['CC BY 4.0', 'scene.glb', 'LAYOUT.json data is not used', 'cozy-farm-cc979f']) {
  if (!credits.includes(needle)) fail(`credits.txt lacks "${needle}"`);
}
if (credits.split('\n').length < 60) fail('credits.txt must list every asset');

console.log(`PACK TEST OK 60 models, ${(b64Total / 1e6).toFixed(2)} MB packed, `
  + `${triTotal} triangles, ${lodCount} LODs drawing ${sceneLod} of ${sceneFull} `
  + `tile triangles (${(sceneLod / sceneFull * 100).toFixed(0)}%)`);
