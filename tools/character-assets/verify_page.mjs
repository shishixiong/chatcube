// 在 Node 里给 character3d 页面做冒烟测试：真实加载 three r128 + GLTFLoader + 打包好的 GLB，
// 用假的 DOM 和假的 WebGLRenderer 跑 character-scene.js / character-app.js，
// 验证：页面能就绪、老师指定的词会自动逐个演示、点身体部位能选中、动作/表情切换正确、桥接调用齐全。
// 用法：node tools/character-assets/verify_page.mjs
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const require = createRequire(import.meta.url);
const pageDir = path.resolve(here, '../../entry/src/main/resources/rawfile/character3d');
const vendor = path.join(pageDir, 'assets/vendor');

const THREE = require(path.join(vendor, 'three.min.js'));
globalThis.THREE = THREE;
globalThis.self = globalThis;
globalThis.window = globalThis;
vm.runInThisContext(fs.readFileSync(path.join(vendor, 'GLTFLoader.js'), 'utf8'), { filename: 'GLTFLoader.js' });

// ---------------------------------------------------------------- 假的 DOM / 渲染器 / 时钟
const W = 600, H = 500;
const elements = new Map();
const created = [];
function makeEl(tag, id) {
  const el = {
    tagName: tag, id: id || '', className: '', hidden: false, textContent: '', src: '', clientWidth: W, clientHeight: H,
    style: {}, attrs: {}, children: [], handlers: {},
    classList: {
      toggle(cls, on) { this['on_' + cls] = !!on; },
      add(cls) { this['on_' + cls] = true; },
      remove(cls) { this['on_' + cls] = false; },
    },
    setAttribute(k, v) { this.attrs[k] = String(v); },
    getAttribute(k) { return this.attrs[k]; },
    appendChild(child) {
      this.children.push(child);
      created.push(child);
      if (this === head && child.src) {   // 动态 <script>：真的去执行页面里的那个文件
        try { vm.runInThisContext(fs.readFileSync(path.join(pageDir, child.src), 'utf8'), { filename: child.src }); }
        catch (e) { if (child.onerror) setTimeout(() => child.onerror(), 0); return child; }
        if (child.onload) setTimeout(() => child.onload(), 0);
      }
      return child;
    },
    addEventListener(type, fn) { (this.handlers[type] = this.handlers[type] || []).push(fn); },
    dispatch(type, event) { (this.handlers[type] || []).forEach((fn) => fn(event)); },
    querySelector() { return null; },
    querySelectorAll(sel) { const cls = sel.replace('.', ''); return created.filter((e) => (e.className || '').split(' ').includes(cls)); },
    scrollIntoView() {},
    getBoundingClientRect() { return { left: 0, top: 0, width: W, height: H }; },
    setPointerCapture() {},
  };
  return el;
}
const head = makeEl('head');
const body = makeEl('body');
const doc = {
  readyState: 'complete', head, body,
  getElementById(id) { if (!elements.has(id)) elements.set(id, makeEl('div', id)); return elements.get(id); },
  createElement(tag) { return makeEl(tag); },
  querySelectorAll(sel) { return body.querySelectorAll(sel); },
  addEventListener() {},
};
globalThis.document = doc;
globalThis.addEventListener = () => {};
globalThis.location = { reload() {} };
const store = new Map();
globalThis.localStorage = { getItem: (k) => (store.has(k) ? store.get(k) : null), setItem: (k, v) => store.set(k, String(v)) };

const renderInfo = { calls: 0, triangles: 0 };
THREE.WebGLRenderer = function () {
  return {
    outputEncoding: 0,
    info: { render: renderInfo },
    setPixelRatio() {}, setSize() {},
    render(scene, camera) { scene.updateMatrixWorld(); camera.updateMatrixWorld(); camera.updateProjectionMatrix(); renderInfo.calls += 1; },
  };
};
THREE.Clock = function () { this.getDelta = () => 1 / 30; };
let rafCb = null;
globalThis.requestAnimationFrame = (fn) => { rafCb = fn; return 1; };
const frame = (n = 1) => { for (let i = 0; i < n; i++) rafCb(); };
const seconds = (s) => frame(Math.round(s * 30));

// ---------------------------------------------------------------- 原生桥（记录调用）
const calls = { speak: [], stop: 0, ready: 0, error: [], select: [], progress: [] };
globalThis.CharacterNativeBridge = {
  speak(en, zh) { calls.speak.push([en, zh]); return 'true'; },
  stopSpeak() { calls.stop += 1; return 'true'; },
  onReady() { calls.ready += 1; return 'true'; },
  onError(reason) { calls.error.push(reason); return 'true'; },
  onSelect(id, word) { calls.select.push([id, word]); return 'true'; },
  onProgress(json) { calls.progress.push(JSON.parse(json)); return 'true'; },
};

let failed = 0;
function check(ok, msg) {
  console.log((ok ? '  ok   ' : '  FAIL ') + msg);
  if (!ok) failed += 1;
}

// ---------------------------------------------------------------- 加载页面脚本
for (const f of ['assets/character-data.js', 'assets/character-viewer.js', 'assets/character-scene.js', 'assets/character-app.js']) {
  vm.runInThisContext(fs.readFileSync(path.join(pageDir, f), 'utf8'), { filename: f });
}
const App = globalThis.CharacterApp;
const Scene = globalThis.CharacterScene;
const settle = () => new Promise((r) => setTimeout(r, 30));
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));   // 自动演示用的是真实定时器

await settle();
console.log('[启动]');
if (calls.error.length) console.log('  启动失败原因: ' + JSON.stringify(calls.error) + ' / ' + elements.get('failReason').textContent);
check(calls.ready === 1 && calls.error.length === 0, `页面就绪（onReady ${calls.ready} 次，onError ${calls.error.length} 次）`);
check(elements.get('loadScreen').classList.on_done === true, '加载遮罩已收起');
check(renderInfo.calls > 0, `渲染循环在跑（${renderInfo.calls} 帧）`);
const data = globalThis.CHARACTER_DATA;
check(data.body.length === 16 && data.action.length === 7 && data.expression.length === 8,
  `单词表：身体 ${data.body.length} / 动作 ${data.action.length} / 表情 ${data.expression.length}`);

// ---------------------------------------------------------------- 老师指定的词自动演示
console.log('[自动演示]');
App.setHostMode(true);
check(body.classList.on_host === true, 'setHostMode(true) 切到宿主模式');
App.start('body', ['nose', 'eye', 'hand']);
frame();
check(calls.select.length === 1 && calls.select[0][0] === 'nose', `第一个词 nose（onSelect ${JSON.stringify(calls.select)}）`);
check(calls.speak.length === 1 && calls.speak[0][0] === 'nose' && calls.speak[0][1] === '鼻子', `朗读 nose / 鼻子（${JSON.stringify(calls.speak)}）`);
check(elements.get('cardWord').textContent === 'nose' && elements.get('cardZh').textContent === '鼻子', '单词卡显示 nose 鼻子');
await sleep(3900); frame();
check(calls.select.length === 2 && calls.select[1][0] === 'eye', '约 4 秒后自动演示下一个词 eye');
await sleep(3900); frame();
check(calls.select.length === 3 && calls.select[2][0] === 'hand', '再 4 秒演示 hand');
await sleep(3900); frame();
check(calls.select.length === 3, '演示完停在最后一个词，交给孩子');
check(calls.progress.length >= 1 && calls.progress[calls.progress.length - 1].includes('nose'), 'onProgress 上报已学单词');

// ---------------------------------------------------------------- 点选身体部位
console.log('[点选]');
const before = calls.select.length;
const nose = Scene.projectPart('nose');
check(nose && nose.x > 0 && nose.x < W && nose.y > 0 && nose.y < H, `鼻子的屏幕坐标 (${nose ? nose.x.toFixed(0) : '-'}, ${nose ? nose.y.toFixed(0) : '-'})`);
const canvas = elements.get('stageCanvas');
const tap = (x, y) => {
  canvas.dispatch('pointerdown', { clientX: x, clientY: y, pointerId: 1 });
  canvas.dispatch('pointerup', { clientX: x, clientY: y, pointerId: 1 });
};
tap(nose.x, nose.y + 6);
check(calls.select.length === before + 1 && calls.select[calls.select.length - 1][0] === 'nose', '点鼻子 → 选中 nose');
const ear = Scene.projectPart('ear');
tap(ear.x, ear.y + 4);
check(calls.select[calls.select.length - 1][0] === 'ear', '点耳朵 → 选中 ear');
tap(8, H - 8);
check(calls.select.length === before + 2 && elements.get('sceneToast').textContent.includes('没有单词'), '点空白处 → 不选词，提示「这里没有单词」');
const hatBefore = calls.select.length;
tap(...Object.values(Scene.projectPart('foot')).slice(0, 2));
check(calls.select[calls.select.length - 1][0] === 'foot', '点脚 → 选中 foot');
check(calls.select.length === hatBefore + 1, '每次点击只选一个词');

// ---------------------------------------------------------------- 动作
console.log('[动作]');
const hips = () => new THREE.Vector3().setFromMatrixPosition(Scene.root().getObjectByName('hips').matrixWorld).y;
App.start('action', ['run']);
seconds(1);
const runY = hips();
check(calls.select[calls.select.length - 1][0] === 'run' && Math.abs(runY - 0.41) > 0.005, `run 在播（髋部高度 ${runY.toFixed(3)}）`);
App.select('sit');
seconds(2.6);
const sitY = hips();
check(sitY < 0.2, `sit 播完后坐下（髋部高度 ${sitY.toFixed(3)}）`);
App.select('jump');
seconds(0.8);
check(hips() > 0.35, `从坐姿切换时先倒放站起来（髋部高度 ${hips().toFixed(3)}）`);
let peak = 0;
for (let i = 0; i < 90; i++) { frame(); peak = Math.max(peak, hips()); }
check(peak > 0.55, `jump 跳起来（最高髋部 ${peak.toFixed(3)}）`);
App.select('lie');
seconds(2.6);
const headY = new THREE.Vector3().setFromMatrixPosition(Scene.root().getObjectByName('head').matrixWorld).y;
check(headY < 0.45, `lie 躺下（头骨高度 ${headY.toFixed(3)}）`);

// ---------------------------------------------------------------- 表情
console.log('[表情]');
const vis = (name) => Scene.root().getObjectByName(name).visible;
// 选词后有 1.4 秒的说话口型（嘴巴在「表情嘴型」和 open 之间切换），所以先推进 1.6 秒再检查
const afterSpeak = () => seconds(1.6);
App.start('expression', ['laugh', 'cry', 'angry']);
afterSpeak();
check(vis('var_eyes_happy_L') && vis('var_mouth_laugh') && !vis('var_mouth_smile'), 'laugh → 弯弯眼 + 露齿笑');
await sleep(3900); afterSpeak();
check(vis('var_eyes_cry_L') && vis('var_brows_sad_L') && vis('var_mouth_frown'), 'cry → 闭眼流泪 + 八字眉 + 撇嘴');
await sleep(3900); afterSpeak();
check(vis('var_eyes_angry_L') && vis('var_brows_angry_L') && vis('var_mouth_pout'), 'angry → 生气眼 + 倒八字眉');
App.select('wink');
afterSpeak();
check(vis('var_eyes_wink_L') && vis('var_eyes_wink_R') && !vis('var_eyes_round_L'), 'wink → 左眼睁开、右眼笑');
App.select('nose');
afterSpeak();
check(vis('var_mouth_smile') && (vis('var_eyes_round_L') || vis('var_eyes_closed_L')), '换到身体词时表情回到微笑（眼睛可能正好在眨眼）');

// ---------------------------------------------------------------- 容错
console.log('[容错]');
const n = calls.select.length;
App.start('body', ['dog', 'NOSE', 'eye', 'eye']);
check(calls.select.length === n + 1 && calls.select[calls.select.length - 1][0] === 'nose', '未知词忽略、大小写归一、重复词去重');
App.start('action', []);
check(calls.select[calls.select.length - 1][0] === 'stand', '不传词时打开该类第一个词（stand）');
check(calls.error.length === 0, '全程没有 onError');
check(Scene.stats().drawCalls >= 0, 'stats() 可用');

console.log(failed === 0 ? '\n全部通过' : `\n${failed} 项失败`);
process.exit(failed === 0 ? 0 : 1);
