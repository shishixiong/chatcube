// Static verification for the Christmas Village web scene.
// Grows with the scene: core (Task 5), layout (Task 6), UI (Task 7).
// Usage: node scripts/verify-christmas3d-scene.mjs
import fs from 'node:fs';
import vm from 'node:vm';

const base = 'entry/src/main/resources/rawfile/christmas3d/';
const assets = base + 'assets/';

function read(file) {
  if (!fs.existsSync(file)) {
    console.error('FAIL missing ' + file);
    process.exit(1);
  }
  return fs.readFileSync(file, 'utf8');
}

const dataJs = read(assets + 'christmas-data.js');
const scene = read(assets + 'christmas-scene.js');
const app = read(assets + 'christmas-app.js');
const html = read(base + 'index.html');
const css = read(assets + 'christmas.css');

const sandbox = { window: {} };
vm.createContext(sandbox);
vm.runInContext(dataJs, sandbox, { filename: assets + 'christmas-data.js' });
const data = sandbox.window.ChristmasData;
const errors = [];

if (!data || !Array.isArray(data.objects)) {
  errors.push('window.ChristmasData.objects missing');
} else if (data.objects.length !== 33) {
  errors.push('word catalog length ' + data.objects.length + ' != 33');
}

for (const token of ['groundAt', 'Raycaster', 'tagWord', 'userData.wordId']) {
  if (scene.indexOf(token) < 0) errors.push('scene missing ' + token);
}
if (scene.indexOf('christmas-village-terrain-662c58') < 0 &&
    dataJs.indexOf('christmas-village-terrain-662c58') < 0) {
  errors.push('terrain asset id missing');
}
for (const token of ['stageCanvas', 'zoneTabs', 'labelLayer', 'failCard', 'selftestResult',
  'cardWord', 'cardPhon', 'cardZh', 'cardDef', 'cardExampleText', 'cardGroup',
  'vocabList', 'passportGrid', 'snowLayer']) {
  if (html.indexOf(token) < 0) errors.push('index.html missing ' + token);
}
for (const bad of ['XMLHttpRequest', 'fetch(']) {
  if (scene.indexOf(bad) >= 0) errors.push('scene must not use ' + bad);
  if (app.indexOf(bad) >= 0) errors.push('app must not use ' + bad);
}
for (const token of ['selectGroupMember', 'bridgeCall', 'speak', 'onSelect', 'onProgress']) {
  if (app.indexOf(token) < 0) errors.push('app missing ' + token);
}
if (app.indexOf('showFail') < 0 || app.indexOf("bridgeCall('onError'") < 0) {
  errors.push('app fail path must report onError');
}
if (scene.indexOf('failtest') < 0) errors.push('scene missing ?failtest=1 injection');
const GROUP_KEYS = ['sleds', 'reindeer', 'elves', 'trees', 'candy_cane', 'gifts'];
for (const key of GROUP_KEYS) {
  if (dataJs.indexOf(key + ':') < 0) errors.push('data missing group ' + key);
}
if (app.indexOf('DATA.groups') < 0 || app.indexOf('group-chip') < 0) {
  errors.push('app must render synonym group chips');
}
if (app.indexOf('机场') >= 0) errors.push('app still shows airport copy');

// Task 6: layout, zones and ambient motion.
const ZONES = ['overview', 'plaza_zone', 'tree_lot_zone', 'snow_play_zone', 'lights_zone'];
const viewsMatch = /var VIEWS = \{([\s\S]*?)\n  \};/.exec(scene);
if (!viewsMatch) {
  errors.push('VIEWS object missing');
} else {
  for (const zone of ZONES) {
    if (viewsMatch[1].indexOf(zone + ':') < 0) errors.push('VIEWS missing ' + zone);
  }
  // Each concrete zone camera must actually look at that zone's words.
  if (data && Array.isArray(data.objects)) {
    const positions = {};
    const placeRe = /placeWord\('[^']+',\s*'([^']+)',\s*(-?[\d.]+),\s*(-?[\d.]+)/g;
    let pm;
    while ((pm = placeRe.exec(scene)) !== null) {
      positions[pm[1]] = [parseFloat(pm[2]), parseFloat(pm[3])];
    }
    const sums = {};
    const counts = {};
    for (const o of data.objects) {
      if (!positions[o.id]) { errors.push('no placeWord coordinates for ' + o.id); continue; }
      if (!sums[o.zone]) { sums[o.zone] = [0, 0]; counts[o.zone] = 0; }
      sums[o.zone][0] += positions[o.id][0];
      sums[o.zone][1] += positions[o.id][1];
      counts[o.zone] += 1;
    }
    for (const zone of ['plaza_zone', 'tree_lot_zone', 'snow_play_zone', 'lights_zone']) {
      const re = new RegExp(zone + ':\\s*\\{ target: \\[(-?[\\d.]+),\\s*(-?[\\d.]+),\\s*(-?[\\d.]+)\\]');
      const mm = re.exec(viewsMatch[1]);
      if (!mm) { errors.push('VIEWS missing target for ' + zone); continue; }
      if (!counts[zone]) { errors.push('no words in zone ' + zone); continue; }
      const cx = sums[zone][0] / counts[zone];
      const cz = sums[zone][1] / counts[zone];
      const tx = parseFloat(mm[1]);
      const tz = parseFloat(mm[3]);
      const dx = tx - cx;
      const dz = tz - cz;
      if (Math.sqrt(dx * dx + dz * dz) > 15) {
        errors.push('VIEWS ' + zone + ' target (' + tx + ',' + tz + ') is >15m from its word centroid (' +
          cx.toFixed(1) + ',' + cz.toFixed(1) + ')');
      }
    }
  }
}
if (data && Array.isArray(data.objects)) {
  for (const o of data.objects) {
    if (scene.indexOf("'" + o.id + "'") < 0 &&
        scene.indexOf('"' + o.id + '"') < 0) {
      errors.push('scene never places ' + o.id);
    }
  }
}
const movingPushes = (scene.match(/moving\.push\(/g) || []).length;
if (movingPushes < 3) errors.push('moving.push count ' + movingPushes + ' < 3');
if (html.indexOf('snowLayer') < 0) errors.push('index.html missing snowLayer');
if (css.indexOf('.snowflake') < 0 || css.indexOf('christmas-snowfall') < 0) {
  errors.push('christmas.css missing snowflake styles');
}

if (errors.length > 0) {
  for (const e of errors) console.error('FAIL ' + e);
  process.exit(1);
}
console.log('CHRISTMAS SCENE OK ' + data.objects.length + ' words, 5 zones, UI complete');
