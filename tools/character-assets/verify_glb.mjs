// 用 App 里实际使用的 three r128 + GLTFLoader 加载 character.glb，验证：
//   节点/动作/自定义属性齐全、默认只显示默认款式、每个部件都能从正面被点中、
//   换款式/换动作/说话之后仍然能点中。
// 用法：node tools/character-assets/verify_glb.mjs
//       CHAR_GLB=别的.glb CHAR_MESHOPT=meshopt_decoder.js node tools/character-assets/verify_glb.mjs
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const require = createRequire(import.meta.url);
const vendor = path.join(here, '../../entry/src/main/resources/rawfile/airport3d/assets/vendor');

const THREE = require(path.join(vendor, 'three.min.js'));
globalThis.THREE = THREE;
globalThis.self = globalThis;
globalThis.window = globalThis;
vm.runInThisContext(fs.readFileSync(path.join(vendor, 'GLTFLoader.js'), 'utf8'), { filename: 'GLTFLoader.js' });
const { createCharacter } = require(path.join(here, 'character-viewer.js'));

const manifest = JSON.parse(fs.readFileSync(path.join(here, 'out/character.json'), 'utf8'));
const buf = fs.readFileSync(process.env.CHAR_GLB || path.join(here, 'out/character.glb'));
// 可选：CHAR_GLB 指定另一个 GLB；CHAR_MESHOPT 指定 three r128 的 meshopt_decoder.js（测压缩版时用）
const loader = new THREE.GLTFLoader();
if (process.env.CHAR_MESHOPT) {
  vm.runInThisContext(fs.readFileSync(process.env.CHAR_MESHOPT, 'utf8'), { filename: 'meshopt_decoder.js' });
  loader.setMeshoptDecoder(globalThis.MeshoptDecoder || THREE.MeshoptDecoder);  // r128 的解码器挂在 self 上
}
const gltf = await new Promise((ok, no) =>
  loader.parse(buf.buffer.slice(buf.byteOffset, buf.byteOffset + buf.byteLength), '', ok, no));

let failed = 0;
function check(ok, msg) {
  console.log((ok ? '  ok   ' : '  FAIL ') + msg);
  if (!ok) failed += 1;
}

// ------------------------------------------------------------------ 结构
console.log(`[结构] three r${THREE.REVISION}，GLB ${(buf.length / 1024).toFixed(0)} KB`);
const names = new Set();
let meshes = 0, tris = 0;
gltf.scene.traverse((o) => {
  if (o.name) names.add(o.name);
  if (o.isMesh) { meshes += 1; tris += (o.geometry.index ? o.geometry.index.count : o.geometry.attributes.position.count) / 3; }
});
check(meshes > 0 && tris > 5000, `网格 ${meshes} 个，三角形 ${Math.round(tris)}`);
const missing = [];
for (const p of Object.values(manifest.parts)) for (const nodes of Object.values(p.variants)) for (const n of nodes) if (!names.has(n)) missing.push(n);
for (const s of manifest.slots) if (!names.has(s.name)) missing.push(s.name);
check(missing.length === 0, `清单里的 ${Object.values(manifest.parts).reduce((a, p) => a + Object.values(p.variants).flat().length, 0)} 个节点 + ${manifest.slots.length} 个挂点都存在 ${missing.join(',')}`);
check(manifest.bones.every((b) => names.has(b)), `骨骼 ${manifest.bones.length} 根齐全`);
const anims = gltf.animations.map((a) => a.name).sort();
check(JSON.stringify(anims) === JSON.stringify(manifest.actions.map((a) => a.name).sort()), `动作片段 ${anims.join('/')}`);
for (const a of manifest.actions) {
  const clip = gltf.animations.find((c) => c.name === a.name);
  check(Math.abs(clip.duration - a.duration) < 0.02, `动作 ${a.name} 时长 ${clip.duration.toFixed(3)}s（清单 ${a.duration}s）`);
}
const eye = gltf.scene.getObjectByName('var_eyes_round_L');
check(eye && eye.userData.part_id === 'eye' && eye.userData.variant === 'round' && eye.userData.side === 'L', '节点自定义属性（extras → userData）已带 part_id/variant/side');

const ch = createCharacter(THREE, gltf, manifest, { autoBlink: false });
const scene = ch.root;
scene.updateMatrixWorld(true);

// ------------------------------------------------------------------ 默认可见性
console.log('[默认款式]');
for (const [setName, set] of Object.entries(manifest.variant_sets)) {
  const p = manifest.parts[set.part];
  const wrong = [];
  for (const [vname, nodes] of Object.entries(p.variants)) {
    for (const n of nodes) {
      const vis = ch.isVisible(scene.getObjectByName(n));
      if (vis !== (vname === set.default)) wrong.push(n);
    }
  }
  check(wrong.length === 0, `${setName}: 默认 ${set.default}，其余隐藏 ${wrong.join(',')}`);
}

// ------------------------------------------------------------------ 逐节点点选
const ray = new THREE.Raycaster();
const boundsByNode = {};
for (const p of Object.values(manifest.parts)) Object.assign(boundsByNode, p.bounds);
const SAMPLES = [[0, 0, 0]];
for (const x of [-1, 0, 1]) for (const y of [-1, 0, 1]) for (const z of [-1, 0, 1]) {
  if (x || y || z) SAMPLES.push(new THREE.Vector3(x, y, z).normalize().toArray());
}

/** 朝目标的若干采样点发射线（先从正面，不行再从后/左/右/上），返回第一个命中的部件。 */
const SIDES = [[0, 0, 1], [0, 0, -1], [1, 0, 0], [-1, 0, 0], [0, 1, 0]];
function frontPick(node, radius) {
  const c = node.localToWorld(new THREE.Vector3(...boundsByNode[node.name].center));
  for (const d of SIDES) {
    const dir = new THREE.Vector3(...d);
    for (const s of SAMPLES) {
      const p = c.clone().add(new THREE.Vector3(s[0], s[1], s[2]).multiplyScalar(radius * 0.8));
      ray.set(p.clone().addScaledVector(dir, 4), dir.clone().negate());
      const hit = ch.pick(ray);
      if (hit && hit.node === node.name) return hit;
    }
  }
  return null;
}

console.log('[点选] 每个款式节点都能被点中（先正面，不行再换方向）');
for (const [setName, set] of Object.entries(manifest.variant_sets)) {
  for (const vname of set.variants) {
    ch.setVariant(setName, vname);
    scene.updateMatrixWorld(true);
    const nodes = manifest.parts[set.part].variants[vname];
    const missed = nodes.filter((n) => !frontPick(scene.getObjectByName(n), manifest.parts[set.part].bounds[n].radius));
    check(missed.length === 0, `${setName}/${vname}: ${nodes.length} 个节点 ${missed.join(',')}`);
  }
  ch.setVariant(setName, set.default);
}
// 固定部件：逐节点
const fixedMissed = [];
const variantParts = new Set(Object.values(manifest.variant_sets).map((s) => s.part));
for (const [pid, p] of Object.entries(manifest.parts)) {
  if (variantParts.has(pid)) continue;
  for (const n of p.variants.base) if (!frontPick(scene.getObjectByName(n), p.bounds[n].radius)) fixedMissed.push(n);
}
check(fixedMissed.length === 0, `固定部件全部可点 ${fixedMissed.join(',')}`);

// ------------------------------------------------------------------ 表情
console.log('[表情]');
const SETS_OF_EXPR = [['eyes', 'eye'], ['brows', 'eyebrow'], ['mouth', 'mouth']];
for (const [name, e] of Object.entries(manifest.expressions)) {
  ch.setExpression(name);
  scene.updateMatrixWorld(true);
  const wrong = [];
  for (const [setName, partId] of SETS_OF_EXPR) {
    for (const [vn, nodes] of Object.entries(manifest.parts[partId].variants)) {
      for (const n of nodes) if (ch.isVisible(scene.getObjectByName(n)) !== (vn === e[setName])) wrong.push(n);
    }
  }
  const eyeNodes = manifest.parts.eye.variants[e.eyes];
  const picked = eyeNodes.every((n) => frontPick(scene.getObjectByName(n), boundsByNode[n].radius));
  check(wrong.length === 0 && picked && ch.state.eye === e.eyes && ch.state.eyebrow === e.brows && ch.state.mouth === e.mouth,
    `${name.padEnd(10)} 眼睛 ${e.eyes.padEnd(6)} 眉毛 ${e.brows.padEnd(7)} 嘴巴 ${e.mouth.padEnd(5)} ${e.label.zh} ${wrong.join(',')}`);
}
ch.setExpression(manifest.default_expression);

// ------------------------------------------------------------------ 手指友好拾取
console.log('[手指拾取]');
const camera = new THREE.PerspectiveCamera(30, 1, 0.1, 50);
camera.position.set(0, 0.75, 4.2);
camera.lookAt(0, 0.72, 0);
camera.updateMatrixWorld(true);
camera.updateProjectionMatrix();
const W = 600;
function toPx(v) { const q = v.clone().project(camera); return [(q.x + 1) / 2 * W, (1 - q.y) / 2 * W]; }
function toNdc(px) { return new THREE.Vector3(px[0] / W * 2 - 1, 1 - px[1] / W * 2, 0); }
function centerPx(name) { return toPx(scene.getObjectByName(name).localToWorld(new THREE.Vector3(...boundsByNode[name].center))); }
function tapAt(px) { return ch.pickAt(toNdc(px), camera, W, W); }
const nosePx = centerPx('var_nose_button');
const t1 = tapAt([nosePx[0] + 14, nosePx[1]]);
check(t1 && t1.part === 'nose' && !t1.exact, `点在鼻尖旁 14px（射线其实打到头）→ ${t1 ? t1.part + (t1.exact ? '（精确）' : '（近邻）') : 'null'}`);
const t2 = tapAt(nosePx);
check(t2 && t2.part === 'nose' && t2.exact, `点在鼻尖正中 → ${t2 ? t2.part + (t2.exact ? '（精确）' : '（近邻）') : 'null'}`);
const headPx = centerPx('part_head');
const t3 = tapAt([headPx[0], headPx[1] - 18]);
check(t3 && t3.part === 'head' && t3.exact, `点在两眼之间的鼻梁（离眼睛 14px）→ ${t3 ? t3.part + (t3.exact ? '（精确）' : '（近邻）') : 'null'}`);
const eyePx = centerPx('var_eyes_round_L');
const t3b = tapAt([eyePx[0], eyePx[1] + 10]);
check(t3b && t3b.part === 'eye', `点在左眼偏下 10px → ${t3b ? t3b.part + (t3b.exact ? '（精确）' : '（近邻）') : 'null'}`);
const t4 = tapAt(centerPx('part_torso'));
check(t4 && t4.part === 'torso' && t4.exact, `点在胸口 → ${t4 ? t4.part : 'null'}`);
const t5 = tapAt([nosePx[0] + 200, nosePx[1]]);
check(t5 === null, `点在角色外 200px → ${t5 ? t5.part : 'null'}`);

// ------------------------------------------------------------------ 动作
console.log('[动作]');
const hips = scene.getObjectByName('hips');
const head = scene.getObjectByName('head');
function worldY(o) { o.updateWorldMatrix(true, false); return new THREE.Vector3().setFromMatrixPosition(o.matrixWorld).y; }
ch.play('walk');
for (let i = 0; i < 6; i++) ch.update(1 / 24);
scene.updateMatrixWorld(true);
const hipsWalk = worldY(hips);
check(Math.abs(hipsWalk - 0.41) > 0.005, `walk 播放 0.25s 后髋部高度 ${hipsWalk.toFixed(3)}（静止 0.410）`);
ch.play('jump', { fade: 0 });
const y0 = worldY(head);
for (let i = 0; i < 17; i++) ch.update(1 / 24);
scene.updateMatrixWorld(true);
const y1 = worldY(head);
check(y1 - y0 > 0.15, `jump 播放到最高点附近头升高 ${(y1 - y0).toFixed(3)} m`);
// 动作进行中点选眼睛：用眼睛当前的世界位置发射线
const eyeNode = scene.getObjectByName('var_eyes_round_L');
const eyeW = eyeNode.localToWorld(new THREE.Vector3(...boundsByNode.var_eyes_round_L.center));
ray.set(new THREE.Vector3(eyeW.x, eyeW.y, eyeW.z + 3), new THREE.Vector3(0, 0, -1));
const hitJump = ch.pick(ray);
check(hitJump && hitJump.part === 'eye', `jump 过程中点眼睛 → ${hitJump ? hitJump.part + '/' + hitJump.node : 'null'}`);
ch.play('lie', { fade: 0 });
for (let i = 0; i < 60; i++) ch.update(1 / 24);
scene.updateMatrixWorld(true);
check(worldY(head) < 0.45, `lie 播完后头骨高度 ${worldY(head).toFixed(3)}（躺下）`);

// ------------------------------------------------------------------ 小表情 / 高亮
console.log('[表情与高亮]');
ch.setVariant('eyes', 'round');
ch.talk(0.3);
const seen = new Set();
for (let i = 0; i < 6; i++) { ch.update(0.1); seen.add(ch.state.mouth); }
ch.update(0.1);
check(seen.has('open') && seen.has('smile') && ch.state.mouth === 'smile', `talk(0.3) 嘴巴经过 ${[...seen].join('→')}，结束后回到 ${ch.state.mouth}`);
ch.highlight('nose');
const noseMesh = scene.getObjectByName('var_nose_button');
const lit = [];
noseMesh.traverse((o) => { if (o.isMesh && o.material.emissive.getHex() !== 0) lit.push(o.name); });
const headLit = [];
scene.getObjectByName('part_head').traverse((o) => { if (o.isMesh && o.material.emissive.getHex() !== 0) headLit.push(o.name); });
check(lit.length > 0 && headLit.length === 0, `highlight('nose') 只点亮鼻子（${lit.length} 个网格），头部未受影响`);
ch.highlight(null);
function firstMesh(node) { let m = null; node.traverse((o) => { if (!m && o.isMesh) m = o; }); return m; }
check(firstMesh(scene.getObjectByName('var_nose_button')).material.emissive.getHex() === 0, 'highlight(null) 取消高亮');

console.log(failed === 0 ? '\n全部通过' : `\n${failed} 项失败`);
process.exit(failed === 0 ? 0 : 1);
