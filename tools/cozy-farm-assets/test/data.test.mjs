// Asserts the generated 55-word catalog and its 5 zones.
// Usage: node tools/cozy-farm-assets/test/data.test.mjs
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '../../..');
const file = path.join(root, 'entry/src/main/resources/rawfile/cozyfarm3d/assets/cozy-data.js');

function fail(msg) {
  console.error('FAIL ' + msg);
  process.exit(1);
}
if (!fs.existsSync(file)) fail('cozy-data.js missing');

const sandbox = { window: {} };
vm.createContext(sandbox);
vm.runInContext(fs.readFileSync(file, 'utf8'), sandbox);
const data = sandbox.window.CozyFarmData;
if (!data) fail('window.CozyFarmData missing');

const objects = data.objects || [];
if (objects.length !== 55) fail(`expected 55 words, got ${objects.length}`);

const spec = JSON.parse(fs.readFileSync(path.join(here, '../word-parts.json'), 'utf8'));
const allParts = new Set(spec.map((x) => x.part));
const tiles = new Set(['stone-path-tile', 'tilled-soil-tile', 'dirt-ground-tile',
  'plank-walkway-tile', 'grass-ground-tile']);
const categories = new Set(['places', 'animals', 'crops', 'machines', 'nature', 'people']);
const zoneIds = new Set(['overview', 'farmhouse_zone', 'barn_zone', 'field_zone', 'garden_zone']);

const ids = new Set();
const words = new Set();
for (const o of objects) {
  if (ids.has(o.id)) fail(`duplicate word id ${o.id}`);
  if (words.has(o.word)) fail(`duplicate word ${o.word}`);
  ids.add(o.id); words.add(o.word);
  if (!allParts.has(o.part)) fail(`${o.id}: unknown part ${o.part}`);
  if (tiles.has(o.part)) fail(`${o.id}: ground tile cannot be a word`);
  if (!categories.has(o.category)) fail(`${o.id}: bad category ${o.category}`);
  if (!zoneIds.has(o.zone)) fail(`${o.id}: bad zone ${o.zone}`);
  if (!o.phonetic.startsWith('/') || !o.phonetic.endsWith('/')) fail(`${o.id}: bad phonetic`);
  if (!o.example || o.example.length > 60) fail(`${o.id}: bad example`);
  if (!o.kidDefinition || o.kidDefinition.length > 20) fail(`${o.id}: bad kidDefinition`);
}

for (const c of ['places', 'animals', 'crops', 'machines', 'nature', 'people']) {
  if (!(data.categories || []).some((x) => x.id === c)) fail(`missing category ${c}`);
}
if (!data.zones || data.zones.length !== 5) fail('expected 5 zones');

const views = data.views || {};
const viewKeys = ['overview', 'farmhouse_zone', 'barn_zone', 'field_zone', 'garden_zone'];
for (const key of viewKeys) {
  const view = views[key];
  if (!view) fail(`missing view ${key}`);
  if (!Array.isArray(view.target) || view.target.length !== 3) fail(`${key}: bad target`);
  if (!(view.radius > 0)) fail(`${key}: bad radius`);
  for (const id of view.focus || []) {
    if (!ids.has(id)) fail(`${key}: focus id ${id} is not a word`);
  }
}

console.log(`DATA TEST OK ${objects.length} words / ${data.zones.length} zones`);
