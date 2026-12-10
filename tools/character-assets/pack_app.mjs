// 把模型产物打包进 App 的 rawfile/character3d：
//   assets/character-data.js      单词表（身体 / 动作 / 表情）+ character.json 清单
//   assets/models/character-glb.js  base64 内嵌的 GLB（页面里直接解码，不走网络）
//   assets/character-viewer.js    运行时助手（从 tools/character-assets 复制）
//   assets/vendor/                three.min.js + GLTFLoader.js（从 airport3d 复制，保证同版本）
// 用法：node tools/character-assets/pack_app.mjs [--glb out/character.glb] [--app <rawfile/character3d>]
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const argv = process.argv.slice(2);
const opt = (name, dflt) => (argv.includes(name) ? argv[argv.indexOf(name) + 1] : dflt);
const glbPath = path.resolve(here, opt('--glb', 'out/character.glb'));
const appDir = path.resolve(here, opt('--app', '../../entry/src/main/resources/rawfile/character3d'));
const vendorSrc = path.resolve(here, '../../entry/src/main/resources/rawfile/airport3d/assets/vendor');

const manifest = JSON.parse(fs.readFileSync(path.join(here, 'out/character.json'), 'utf8'));

// ---------------------------------------------------------------- 单词表
// 身体：顺序固定，先教五官再教四肢；hat / glasses 会让角色戴上它们
const BODY_ORDER = ['head', 'hair', 'eye', 'eyebrow', 'ear', 'nose', 'mouth', 'cheek', 'arm', 'hand', 'leg', 'foot',
  'torso', 'pelvis', 'hat', 'glasses'];
const body = BODY_ORDER.filter((id) => manifest.parts[id]).map((id) => ({
  id, en: manifest.parts[id].label.en, zh: manifest.parts[id].label.zh,
  ...(manifest.variant_sets.hat && manifest.variant_sets.hat.part === id ? { wear: 'hat' } : {}),
  ...(manifest.variant_sets.glasses && manifest.variant_sets.glasses.part === id ? { wear: 'glasses' } : {}),
}));

// 动作：单词 → 模型里的动作片段
const ACTIONS = [
  { id: 'stand', en: 'stand', zh: '站', action: 'stand', loop: true },
  { id: 'walk', en: 'walk', zh: '走', action: 'walk', loop: true },
  { id: 'run', en: 'run', zh: '跑', action: 'run', loop: true },
  { id: 'jump', en: 'jump', zh: '跳', action: 'jump', loop: false },
  { id: 'sit', en: 'sit', zh: '坐', action: 'sit', loop: false },
  { id: 'lie', en: 'lie', zh: '躺', action: 'lie', loop: false },
  { id: 'wave', en: 'wave', zh: '挥手', action: 'wave', loop: true },
].filter((a) => manifest.actions.some((m) => m.name === a.action));

// 表情：单词 → 模型里的表情预设
const EXPRESSIONS = [
  { id: 'laugh', en: 'laugh', zh: '笑', expression: 'happy' },
  { id: 'smile', en: 'smile', zh: '微笑', expression: 'smile' },
  { id: 'cry', en: 'cry', zh: '哭', expression: 'cry' },
  { id: 'angry', en: 'angry', zh: '生气', expression: 'angry' },
  { id: 'surprised', en: 'surprised', zh: '惊讶', expression: 'surprised' },
  { id: 'sleepy', en: 'sleepy', zh: '犯困', expression: 'sleepy' },
  { id: 'wink', en: 'wink', zh: '眨眼', expression: 'wink' },
  { id: 'love', en: 'love', zh: '喜欢', expression: 'love' },
].filter((e) => manifest.expressions[e.expression]);

const data = { body, action: ACTIONS, expression: EXPRESSIONS };
const wordIndex = {};
for (const [mode, list] of Object.entries(data)) for (const w of list) wordIndex[w.en] = { mode, id: w.id };

// ---------------------------------------------------------------- 写文件
const assets = path.join(appDir, 'assets');
for (const d of [assets, path.join(assets, 'models'), path.join(assets, 'vendor')]) fs.mkdirSync(d, { recursive: true });

const banner = '// 由 tools/character-assets/pack_app.mjs 生成，请勿手改\n';
fs.writeFileSync(path.join(assets, 'character-data.js'),
  banner + 'window.CHARACTER_DATA = ' + JSON.stringify(data) + ';\n' +
  'window.CHARACTER_MANIFEST = ' + JSON.stringify(manifest) + ';\n');

const glb = fs.readFileSync(glbPath);
fs.writeFileSync(path.join(assets, 'models', 'character-glb.js'),
  banner + 'window.CHARACTER_GLB_B64 = "' + glb.toString('base64') + '";\n');

fs.copyFileSync(path.join(here, 'character-viewer.js'), path.join(assets, 'character-viewer.js'));
for (const f of ['three.min.js', 'GLTFLoader.js']) {
  const src = path.join(vendorSrc, f);
  if (fs.existsSync(src)) fs.copyFileSync(src, path.join(assets, 'vendor', f));
  else console.warn('缺少 vendor 文件（请从 three r128 补一份）：' + src);
}

const kb = (n) => (n / 1024).toFixed(0) + ' KB';
console.log(`单词：身体 ${body.length} / 动作 ${ACTIONS.length} / 表情 ${EXPRESSIONS.length}`);
console.log(`character-data.js ${kb(fs.statSync(path.join(assets, 'character-data.js')).size)}，` +
  `character-glb.js ${kb(fs.statSync(path.join(assets, 'models', 'character-glb.js')).size)}（GLB ${kb(glb.length)}）`);
console.log('输出目录：' + appDir);
