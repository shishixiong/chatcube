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
for (const entry of manifest) {
  if (ids.has(entry.id)) fail(`duplicate manifest id ${entry.id}`);
  ids.add(entry.id);
  const file = path.join(root, 'entry/src/main/resources/rawfile/cozyfarm3d', entry.file);
  if (!fs.existsSync(file)) fail(`missing model file ${entry.file}`);
  const src = fs.readFileSync(file, 'utf8');
  if (!src.includes('window.COZY_FARM_MODELS[')) fail(`${entry.file} has no COZY_FARM_MODELS entry`);
  b64Total += src.length;
}
if (b64Total < 7.5e6 || b64Total > 10.5e6) {
  fail(`packed model JS total ${b64Total} outside 7.5-10.5MB`);
}

const creditsFile = path.join(root, 'entry/src/main/resources/rawfile/cozyfarm3d/credits.txt');
if (!fs.existsSync(creditsFile)) fail('credits.txt missing');
const credits = fs.readFileSync(creditsFile, 'utf8');
for (const needle of ['CC BY 4.0', 'scene.glb', 'LAYOUT.json data is not used', 'cozy-farm-cc979f']) {
  if (!credits.includes(needle)) fail(`credits.txt lacks "${needle}"`);
}
if (credits.split('\n').length < 60) fail('credits.txt must list every asset');

console.log(`PACK TEST OK 60 models, ${(b64Total / 1e6).toFixed(2)} MB packed`);
