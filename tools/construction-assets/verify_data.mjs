// Cross-check the construction_site_english data against every place that mirrors it.
// Usage: node tools/construction-assets/verify_data.mjs
//
// These lists drift silently (the schema description, the native id list, the web catalog
// and the packed models are edited separately), and nothing else fails at build time:
//   web catalog      rawfile/construction3d/assets/construction-data.js
//   native catalog   CONSTRUCTION_SITE_WORD_IDS / CONSTRUCTION_SITE_FOCUS_VALUES
//   schema           config/BuiltinTools.ets → construction_site_english rawSchemaJson
//   card constants   components/construction/ConstructionSiteEnglishCard.ets
//   packed models    rawfile/construction3d/assets/models-manifest.js (+ one .js per model)
//   word ↔ model     tools/construction-assets/word-models.json
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '../..');
const ets = path.join(root, 'entry/src/main/ets');
const web = path.join(root, 'entry/src/main/resources/rawfile/construction3d');
const TOOL = 'construction_site_english';
const errors = [];
const fail = (msg) => errors.push(msg);

function read(rel) {
  const file = path.join(root, rel);
  if (!fs.existsSync(file)) fail('missing ' + rel);
  return fs.existsSync(file) ? fs.readFileSync(file, 'utf8') : '';
}

// ---- web catalog + packed manifest ----
const sandbox = { window: {} };
vm.createContext(sandbox);
for (const rel of [
  'entry/src/main/resources/rawfile/construction3d/assets/construction-data.js',
  'entry/src/main/resources/rawfile/construction3d/assets/models-manifest.js'
]) {
  const text = read(rel);
  if (text) vm.runInContext(text, sandbox, { filename: rel });
}
const data = sandbox.window.ConstructionData;
const manifest = sandbox.window.ConstructionModelManifest;
if (!data || !Array.isArray(data.objects)) {
  console.error('FAIL window.ConstructionData.objects missing');
  process.exit(1);
}
if (!Array.isArray(manifest)) {
  console.error('FAIL window.ConstructionModelManifest missing');
  process.exit(1);
}

const CATEGORIES = ['machines', 'site', 'people', 'tools', 'ground'];
const ZONES = ['overview', 'crane_zone', 'dig_zone', 'truck_zone', 'cabin_zone'];
const seen = new Set();
for (const o of data.objects) {
  const tag = o && o.id ? o.id : JSON.stringify(o).slice(0, 40);
  for (const key of ['id', 'word', 'phonetic', 'zh', 'kidDefinition', 'example']) {
    if (typeof o[key] !== 'string' || o[key].trim() === '') fail(tag + ': empty ' + key);
  }
  if (seen.has(o.id)) fail(tag + ': duplicate id');
  seen.add(o.id);
  if (!CATEGORIES.includes(o.category)) fail(tag + ': bad category ' + o.category);
  if (!ZONES.includes(o.zone)) fail(tag + ': bad zone ' + o.zone);
  if (o.id !== o.word.trim().toLowerCase().replace(/\s+/g, '_')) fail(tag + ': id is not the word with underscores');
  if (data.byId[o.id] !== o) fail(tag + ': byId mismatch');
}
for (const zone of ZONES.slice(1)) {
  if (!data.objects.some((o) => o.zone === zone)) fail('no word lives in zone ' + zone);
}

// ---- native catalog ----
const validation = read('entry/src/main/ets/utils/ConstructionSiteEnglishValidation.ets');
const wordsBlock = /CONSTRUCTION_SITE_WORD_IDS: string\[\] = \[([\s\S]*?)\]/.exec(validation);
const focusBlock = /CONSTRUCTION_SITE_FOCUS_VALUES: string\[\] = \[([\s\S]*?)\]/.exec(validation);
if (!wordsBlock || !focusBlock) {
  console.error('FAIL CONSTRUCTION_SITE_WORD_IDS / CONSTRUCTION_SITE_FOCUS_VALUES not found');
  process.exit(1);
}
const nativeIds = [...wordsBlock[1].matchAll(/'([a-z_]+)'/g)].map((m) => m[1]);
const nativeZones = [...focusBlock[1].matchAll(/'([a-z_]+)'/g)].map((m) => m[1]);
if (JSON.stringify(nativeIds) !== JSON.stringify(data.objects.map((o) => o.id))) {
  fail('native CONSTRUCTION_SITE_WORD_IDS differs from the web catalog (count or order)');
}
if (JSON.stringify(nativeZones) !== JSON.stringify(ZONES)) fail('native CONSTRUCTION_SITE_FOCUS_VALUES differs from ' + ZONES.join(' '));

// ---- card constants ----
const card = read('entry/src/main/ets/components/construction/ConstructionSiteEnglishCard.ets');
const total = /CONSTRUCTION_SITE_WORD_TOTAL: number = (\d+)/.exec(card);
if (!total) fail('CONSTRUCTION_SITE_WORD_TOTAL not found in the card');
else if (Number(total[1]) !== data.objects.length) fail(`card CONSTRUCTION_SITE_WORD_TOTAL ${total[1]} != catalog ${data.objects.length}`);

// ---- tool schema ----
const builtin = read('entry/src/main/ets/config/BuiltinTools.ets');
const schemaMatch = /function createConstructionSiteEnglishToolDefinition[\s\S]*?const rawSchemaJson: string = `([\s\S]*?)`/.exec(builtin);
if (!schemaMatch) fail('construction_site_english rawSchemaJson not found');
else {
  let schema;
  try { schema = JSON.parse(schemaMatch[1]); } catch (e) { fail('construction_site_english schema is not valid JSON: ' + e.message); }
  if (schema) {
    const enumZones = schema.properties.focus.enum;
    if (JSON.stringify(enumZones) !== JSON.stringify(nativeZones)) fail('schema focus enum differs from CONSTRUCTION_SITE_FOCUS_VALUES');
    const listed = schema.properties.words.description
      .split('合法 id：')[1].replace(/[^a-z_]+/g, ' ').trim().split(/\s+/).filter(Boolean);
    if (JSON.stringify(listed) !== JSON.stringify(nativeIds)) fail('schema word id list differs from CONSTRUCTION_SITE_WORD_IDS');
    if (schema.required.join(',') !== 'skill_key') fail('schema required should be exactly skill_key');
  }
}
for (const needle of [
  'CONSTRUCTION_SITE_ENGLISH_TOOL_ID,',
  'createConstructionSiteEnglishToolConfig()',
  'createConstructionSiteEnglishToolDefinition()',
  'new ConstructionSiteEnglishExecutor()'
]) {
  if (!builtin.includes(needle)) fail('BuiltinTools.ets lacks ' + needle);
}
const idsList = /export function getBuiltinToolIds\(\)[\s\S]*?return \[([^\]]*)\]/.exec(builtin);
if (!idsList || !idsList[1].includes('CONSTRUCTION_SITE_ENGLISH_TOOL_ID')) {
  fail('getBuiltinToolIds() does not list CONSTRUCTION_SITE_ENGLISH_TOOL_ID');
}

// ---- word ↔ model mapping ↔ packed models ----
const spec = JSON.parse(read('tools/construction-assets/word-models.json'));
const mappedWords = spec.map((e) => e.wordId).filter(Boolean);
if (JSON.stringify(mappedWords) !== JSON.stringify(data.objects.map((o) => o.id))) {
  fail('word-models.json word order differs from the web catalog');
}
const primaryWords = new Set(manifest.filter((m) => m.wordId).map((m) => m.wordId));
for (const id of seen) {
  if (!primaryWords.has(id)) fail('word has no packed primary model: ' + id);
}
for (const id of primaryWords) {
  if (!seen.has(id)) fail('packed model carries a wordId that is not in the catalog: ' + id);
}
const specAssets = spec.flatMap((e) => e.assets);
for (const m of manifest) {
  if (!specAssets.includes(m.id)) fail('packed model is not listed in word-models.json: ' + m.id);
  const file = path.join(web, m.file);
  if (!fs.existsSync(file)) fail('packed model file missing: ' + m.file);
  else if (!/^[a-z0-9-]+\.js$/.test(path.basename(m.file))) fail('unexpected model file name: ' + m.file);
}
for (const id of specAssets) {
  if (!manifest.some((m) => m.id === id)) fail('word-models.json asset not packed: ' + id);
}

// ---- credits + page wiring ----
const credits = read('entry/src/main/resources/rawfile/construction3d/credits.txt');
for (const m of manifest) {
  if (!credits.includes(`https://polyfork.dev/asset/${m.id}), CC BY 4.0`)) fail('credits.txt lacks the CC BY 4.0 line for ' + m.id);
}
if (/not CC BY/i.test(credits)) fail('credits.txt mentions a non-CC-BY asset');
const html = read('entry/src/main/resources/rawfile/construction3d/index.html');
for (const src of [
  './assets/vendor/three.min.js', './assets/vendor/GLTFLoader.js', './assets/construction-data.js',
  './assets/models-manifest.js', './assets/construction-scene.js', './assets/construction-app.js'
]) {
  if (!html.includes(`src="${src}"`)) fail('index.html does not load ' + src);
  if (!fs.existsSync(path.join(web, src.replace('./assets/', 'assets/')))) fail('index.html references a missing file: ' + src);
}
for (const [file, needles] of [
  ['assets/construction-scene.js', ['global.ConstructionScene', 'global.CONSTRUCTION_MODELS', 'global.ConstructionModelManifest', 'global.ConstructionData']],
  ['assets/construction-app.js', ['global.ConstructionApp', 'global.ConstructionNativeBridge', 'global.ConstructionData', 'global.ConstructionScene']]
]) {
  const text = read('entry/src/main/resources/rawfile/construction3d/' + file);
  for (const needle of needles) if (!text.includes(needle)) fail(file + ' lacks ' + needle);
}
const scene = read('entry/src/main/resources/rawfile/construction3d/assets/construction-scene.js');
const app = read('entry/src/main/resources/rawfile/construction3d/assets/construction-app.js');
for (const id of nativeIds) {
  // every catalog word must be placed as a word target somewhere in the scene code
  const used = new RegExp(`['"]${id}['"]`).test(scene);
  if (!used) fail('scene never places the word target ' + id);
}
for (const name of ['select', 'setView', 'openVocab', 'setLabels', 'setHostMode']) {
  if (!new RegExp(name + ':').test(app)) fail('ConstructionApp lacks ' + name);
}

if (errors.length > 0) {
  console.error('DATA FAIL\n' + errors.join('\n'));
  process.exit(1);
}
console.log('DATA OK ' + data.objects.length + ' words (' + CATEGORIES.map((c) => c + ' ' + data.objects.filter((o) => o.category === c).length).join(', ') + '), ' +
  manifest.length + ' packed models, ' + specAssets.length + ' mapped assets');
