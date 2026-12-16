// Contract test for cozy-app.js + index.html wiring.
// Usage: node tools/cozy-farm-assets/test/app-contract.test.mjs
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '../../..');
const base = path.join(root, 'entry/src/main/resources/rawfile/cozyfarm3d');

function fail(msg) {
  console.error('FAIL ' + msg);
  process.exit(1);
}

const appFile = path.join(base, 'assets/cozy-app.js');
if (!fs.existsSync(appFile)) fail('cozy-app.js missing');

const store = {};
const bridgeCalls = [];
const sandbox = {
  window: null,
  document: {
    readyState: 'complete',
    getElementById: () => null,
    addEventListener: () => {},
    createElement: () => ({ style: {}, addEventListener: () => {}, appendChild: () => {} }),
    head: { appendChild: () => {} },
    body: { classList: { toggle: () => {} }, appendChild: () => {} }
  },
  localStorage: {
    getItem: (k) => (k in store ? store[k] : null),
    setItem: (k, v) => { store[k] = String(v); }
  },
  CozyFarmNativeBridge: {
    speak: () => 'true',
    stopSpeak: () => 'true',
    onReady: () => { bridgeCalls.push('ready'); return 'true'; },
    onProgress: (ids) => { bridgeCalls.push('progress:' + ids); return 'true'; },
    onError: () => 'true',
    onSelect: () => 'true'
  },
  requestAnimationFrame: () => 0,
  cancelAnimationFrame: () => {},
  atob: (s) => Buffer.from(s, 'base64').toString('binary'),
  console
};
sandbox.window = sandbox;
sandbox.globalThis = sandbox;
vm.createContext(sandbox);
vm.runInContext(fs.readFileSync(appFile, 'utf8'), sandbox);

const app = sandbox.window.CozyFarmApp;
if (!app) fail('window.CozyFarmApp missing');
for (const name of ['setHostMode', 'setView', 'select', 'setLabels', 'openVocab', 'discoveredIds']) {
  if (typeof app[name] !== 'function') fail(`CozyFarmApp.${name} missing`);
}

if (typeof app.serializeDiscovered !== 'function') fail('serializeDiscovered missing');
if (typeof app.parseDiscovered !== 'function') fail('parseDiscovered missing');

if (typeof app.notifyNativeReady !== 'function') fail('notifyNativeReady missing');

app.notifyNativeReady();
if (bridgeCalls.length !== 2 || !bridgeCalls[0].startsWith('progress:') ||
  bridgeCalls[1] !== 'ready') {
  fail('notifyNativeReady must report history progress before ready: ' + JSON.stringify(bridgeCalls));
}

const appSrc = fs.readFileSync(appFile, 'utf8');
if (!/if \(wordId\) \{\s*select\(wordId\);/.test(appSrc)) {
  fail('onPick must route a tapped word through select() so the camera focuses it');
}

const ids = app.parseDiscovered('["cow","cow","beehive"]');
if (ids.length !== 2 || ids[0] !== 'cow' || ids[1] !== 'beehive') {
  fail('parseDiscovered must dedupe: ' + JSON.stringify(ids));
}
if (app.parseDiscovered('not json').length !== 0) fail('parseDiscovered must tolerate bad JSON');
if (app.parseDiscovered('{"a":1}').length !== 0) fail('parseDiscovered must reject non-arrays');

const html = fs.readFileSync(path.join(base, 'index.html'), 'utf8');
for (const script of ['vendor/three.min.js', 'vendor/GLTFLoader.js', 'assets/models-manifest.js',
  'assets/cozy-layout.js', 'assets/cozy-data.js', 'assets/cozy-model.js',
  'assets/cozy-animals.js', 'assets/cozy-scene.js', 'assets/cozy-app.js']) {
  if (!html.includes(script)) fail(`index.html does not load ${script}`);
}
// cozy-animals.js must load before cozy-scene.js (the scene calls into it).
if (html.indexOf('assets/cozy-animals.js') > html.indexOf('assets/cozy-scene.js')) {
  fail('cozy-animals.js must be loaded before cozy-scene.js');
}
if (!/animalStats/.test(appSrc)) fail('CozyFarmApp must expose animalStats for diagnostics');
if (!html.includes('polyfork.dev/kit/cozy-farm-cc979f')) fail('index.html lacks the CC BY credit link');

console.log('APP CONTRACT OK');
