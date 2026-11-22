// Verify christmas-data.js against models-manifest.js and CHRISTMAS_WORD_IDS.
// Usage: node tools/christmas-assets/verify_data.mjs
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '../..');

const dataFile = path.join(root, 'entry/src/main/resources/rawfile/christmas3d/assets/christmas-data.js');
const manifestFile = path.join(root, 'entry/src/main/resources/rawfile/christmas3d/assets/models-manifest.js');

const sandbox = { window: {} };
vm.createContext(sandbox);
for (const file of [dataFile, manifestFile]) {
  if (!fs.existsSync(file)) {
    console.error('FAIL missing ' + path.relative(root, file));
    process.exit(1);
  }
  vm.runInContext(fs.readFileSync(file, 'utf8'), sandbox, { filename: file });
}

const data = sandbox.window.ChristmasData;
const manifest = sandbox.window.ChristmasModelManifest;
if (!data || !Array.isArray(data.objects)) {
  console.error('FAIL window.ChristmasData.objects missing');
  process.exit(1);
}
if (!Array.isArray(manifest)) {
  console.error('FAIL window.ChristmasModelManifest missing');
  process.exit(1);
}

const etsFile = path.join(root, 'entry/src/main/ets/utils/ChristmasEnglishValidation.ets');
const ets = fs.readFileSync(etsFile, 'utf8');
const arrMatch = /CHRISTMAS_WORD_IDS: string\[\] = \[([\s\S]*?)\]/.exec(ets);
if (!arrMatch) {
  console.error('FAIL CHRISTMAS_WORD_IDS not found in ' + etsFile);
  process.exit(1);
}
const nativeIds = [...arrMatch[1].matchAll(/'([a-z_]+)'/g)].map((m) => m[1]);

const CATEGORIES = ['places', 'people', 'animals', 'gifts', 'snow_play', 'trees', 'decorations'];
const ZONES = ['overview', 'plaza_zone', 'tree_lot_zone', 'snow_play_zone', 'lights_zone'];
const errors = [];
const seen = new Set();

if (data.objects.length !== 33) errors.push('objects.length ' + data.objects.length + ' != 33');
if (nativeIds.length !== 33) errors.push('native ids ' + nativeIds.length + ' != 33');

for (let i = 0; i < data.objects.length; i++) {
  const o = data.objects[i];
  if (!o || typeof o.id !== 'string') {
    errors.push('object at ' + i + ' has no id');
    continue;
  }
  if (seen.has(o.id)) errors.push('duplicate id ' + o.id);
  seen.add(o.id);
  if (i < nativeIds.length && nativeIds[i] !== o.id) {
    errors.push('id order mismatch at ' + i + ': ' + nativeIds[i] + ' vs ' + o.id);
  }
  if (CATEGORIES.indexOf(o.category) < 0) errors.push(o.id + ': bad category ' + o.category);
  if (ZONES.indexOf(o.zone) < 0) errors.push(o.id + ': bad zone ' + o.zone);
  for (const field of ['word', 'phonetic', 'zh', 'kidDefinition', 'example']) {
    if (typeof o[field] !== 'string' || o[field].trim() === '') {
      errors.push(o.id + ': empty ' + field);
    }
  }
  if (o.group !== undefined) {
    if (!data.groups || !data.groups[o.group]) {
      errors.push(o.id + ': unknown group ' + o.group);
    } else if (data.groups[o.group].ids.indexOf(o.id) < 0) {
      errors.push(o.id + ': group ' + o.group + ' does not list it');
    }
  }
}

if (data.groups) {
  for (const key of Object.keys(data.groups)) {
    const g = data.groups[key];
    if (!g || typeof g.label !== 'string' || g.label.trim() === '') {
      errors.push('group ' + key + ': missing label');
    }
    if (!Array.isArray(g.ids) || g.ids.length < 2) {
      errors.push('group ' + key + ': needs at least 2 members');
      continue;
    }
    for (const id of g.ids) {
      if (!data.byId[id]) errors.push('group ' + key + ': unknown member ' + id);
    }
  }
}

const manifestWords = manifest.filter((m) => m.wordId !== '');
if (manifestWords.length !== 33) errors.push('manifest words ' + manifestWords.length + ' != 33');
for (let i = 0; i < Math.min(manifestWords.length, data.objects.length); i++) {
  if (manifestWords[i].wordId !== data.objects[i].id) {
    errors.push('manifest order mismatch at ' + i + ': ' + manifestWords[i].wordId + ' vs ' + data.objects[i].id);
  }
}
const terrain = manifest.find((m) => m.id === 'christmas-village-terrain-662c58');
if (!terrain) errors.push('terrain asset missing from manifest');
else if (terrain.wordId !== '') errors.push('terrain must have an empty wordId');

if (manifest.length !== 34) errors.push('manifest length ' + manifest.length + ' != 34');

if (errors.length > 0) {
  for (const e of errors) console.error('FAIL ' + e);
  process.exit(1);
}
console.log('DATA OK 33 words, 34 assets');
