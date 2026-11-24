# bookcase 玩一玩 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 点 bookcase 词卡上的「🧸 玩一玩」打开一个独立程序化书柜 playground：开门/关门、装满/清空书、加/减层（2–6）、换 3 个色板，每个动作配英文+中文短句并走原生 TTS。

**Architecture:** 纯 Web 覆盖层，不新增原生组件。`model-play.js` 用 three.js 程序化搭一个按 kit 比例的书柜，独立 renderer/camera/controls；`room-app.js` 在词卡显示按钮并管理开关；TTS 走现有 `RoomNativeBridge.speak(en, zh)`。

**Tech Stack:** three.js r128（已内置）、ArkWeb WebView、现有 `RoomEnglishCard` TTS 桥。

**Spec:** `docs/superpowers/specs/2026-11-23-bookcase-model-play-design.md`

## Global Constraints

- 只做 bookcase（`alcove-bookcase-83894d`），其他词不显示「玩一玩」。
- 层数默认 5，上下界 2–6；到边界按钮禁用。
- 每个动作一句英文 + 一句中文，先中文后英文朗读。
- 房间场景/楼层/55 词/真实 GLB 书柜不动。
- 不使用 polyfork `.mjs` / PARTS.json。

## Review Focus

- **层数边界**：+ 到 6 禁用、− 到 2 禁用；快速连点不能越界（Task 1）。
- **TTS 桥不可用**：headless 无桥时按钮仍要改状态/句子，不崩（Task 1/2）。
- **关闭生命周期**：点 ✕、切房间、切楼层、关词卡都要销毁 renderer，不能留下后台 RAF（Task 2）。
- **词卡按钮显隐**：bookcase 显示，sofa 等隐藏（Task 2）。
- **句子同步**：按钮状态和底部英文/中文句子必须一致（Task 1）。

---

### Task 1: 程序化书柜 + 覆盖层 + 控件

**Files:**
- Create: `entry/src/main/resources/rawfile/room3d/assets/model-play.js`
- Create: `entry/src/main/resources/rawfile/room3d/assets/model-play.css`
- Modify: `entry/src/main/resources/rawfile/room3d/index.html`
- Create: `scripts/verify-room-model-play.mjs`（先失败）

**Interfaces:**
- Produces: `window.ModelPlay = { has(part), open(word), close(), state() }`
  - `word = { part, word, zh }`
  - `state() -> { shelves, doorOpen, booksOn, palette, sentenceEn, sentenceZh }`
- DOM ids: `modelPlay`, `modelPlayCanvas`, `modelPlayTitle`, `modelPlayClose`, `modelPlaySentenceEn`, `modelPlaySentenceZh`, `modelPlayShelves`, `playDoor`, `playBooks`, `playShelfAdd`, `playShelfRemove`, `playPalette`.

- [ ] **Step 1: 写 `scripts/verify-room-model-play.mjs`（先失败）**

headless Chrome 打开 `index.html?nofirst=1&play=bookcase&playtest=1`，页面自动开覆盖层并跑脚本：
```js
// 期望 #playSelftest:
// data-ok=1 data-shelves=5 data-door=0 data-books=1 data-palette=0
// 点 door -> 1 -> 0；点 books -> 0 -> 1；
// 点 add ×2 -> 6 / add disabled；点 remove ×4 -> 2 / remove disabled；
// 点 palette ×3 -> 回到 0；sentenceEn/Zh 随最后一次动作变化。
```
断言上述 attrs；截图 `/tmp/room3d-play.png`。

- [ ] **Step 2: 运行，确认失败**

Run: `node scripts/verify-room-model-play.mjs`
Expected: FAIL（`#playSelftest` 不存在）。

- [ ] **Step 3: 写 `index.html` 覆盖层 DOM + 引用**

在 `<body>` 末尾加：
```html
<div id="modelPlay" hidden>
  <canvas id="modelPlayCanvas"></canvas>
  <header class="mp-head">
    <div><p class="mp-eyebrow">玩一玩</p><h2 id="modelPlayTitle">书架 · bookcase</h2></div>
    <button id="modelPlayClose" class="icon-btn" aria-label="关闭模型台">✕</button>
  </header>
  <div class="mp-controls">
    <button id="playDoor" class="mp-btn">🚪 开门</button>
    <button id="playBooks" class="mp-btn">📚 清空</button>
    <button id="playShelfAdd" class="mp-btn">➕ 加一层</button>
    <button id="playShelfRemove" class="mp-btn">➖ 减一层</button>
    <button id="playPalette" class="mp-btn">🎨 换颜色</button>
    <span id="modelPlayShelves" class="mp-count">5 层</span>
  </div>
  <div class="mp-sentence"><b id="modelPlaySentenceEn"></b><span id="modelPlaySentenceZh"></span></div>
  <p class="mp-hint">拖动旋转 · 双指缩放</p>
</div>
<div id="playSelftest" hidden></div>
```
加 `<link rel="stylesheet" href="./assets/model-play.css">` 和 `<script src="./assets/model-play.js"></script>`（在 room-app 之后）。

- [ ] **Step 4: 实现 `model-play.js`**

- `PLAY = { 'alcove-bookcase-83894d': { word:'bookcase', zh:'书架' } }`；`has(part)`。
- `open(word)`：显示覆盖层、创建 renderer/camera/scene、程序化书柜、绑定控件、启动 RAF；`close()` 销毁 renderer/RAF。
- 程序化书柜：宽 1.0 / 高 2.2 / 深 0.4；侧板/顶底/背板/底板柜双门；上部 `shelves` 块隔板（2–6），每层 4–7 本彩色书；门铰链在 x±0.45，绕 Y 缓动 ±1.2rad。
- 控件：
  - door：toggle `doorOpen`；句子 Open/Close the door.
  - books：toggle `booksOn`；Fill/Take the books off.
  - add/remove：`shelves` 2–6，重建隔板/书；到边界 `disabled`；句子 Add/Remove a shelf.
  - palette：0→1→2→0；换木色/书色；句子 Change the color.
- 每次动作：更新句子 DOM、`speak(en, zh)`（try/catch `RoomNativeBridge.speak`）、更新计数/禁用态。
- 轨道：pointer drag → theta/phi，wheel/pinch → radius；reset on open.
- 自检：`?playtest=1` 时在 open 后跑一遍控件序列，写 `#playSelftest` attrs。

- [ ] **Step 5: 写 `model-play.css`**

覆盖层 `position:fixed; inset:0; z-index:300; background:#F7F3EC;`；canvas 100%；顶部标题/关闭；底部控件 2 行 3 列（小屏 wrap）；句子气泡；禁用态 `opacity:.4`；`mp-hint` 底部。

- [ ] **Step 6: 运行，确认通过**

Run: `node scripts/verify-room-model-play.mjs`
Expected: PASS；`/tmp/room3d-play.png` 能看到独立书柜、5 层、按钮和句子。

- [ ] **Step 7: Commit**

```bash
git add entry/src/main/resources/rawfile/room3d/index.html entry/src/main/resources/rawfile/room3d/assets/model-play.js entry/src/main/resources/rawfile/room3d/assets/model-play.css scripts/verify-room-model-play.mjs
git commit -m "feat(room3d): bookcase model playground"
```

---

### Task 2: 词卡「玩一玩」按钮 + 生命周期

**Files:**
- Modify: `entry/src/main/resources/rawfile/room3d/index.html`
- Modify: `entry/src/main/resources/rawfile/room3d/assets/room-app.js`
- Modify: `scripts/verify-room3d-scene.mjs`

**Interfaces:**
- Produces: `#playModelButton` in the word card; `ModelPlay.has(part)` gates it.
- `room-app` closes `ModelPlay` on closeWord / setRoom / setFloor.

- [ ] **Step 1: 扩展 `verify-room3d-scene.mjs`（先失败）**

- `?selftest=1&nofirst=1&pick=bookcase`：`#playModelButton` 不是 hidden，文本含「玩一玩」。
- `?selftest=1&nofirst=1&pick=sofa`：`#playModelButton` hidden。
- 断言 `#playModelButton` 存在。

- [ ] **Step 2: 运行，确认失败**

Run: `node scripts/verify-room3d-scene.mjs`
Expected: FAIL（没有 `#playModelButton`）。

- [ ] **Step 3: 加词卡按钮**

在 `index.html` 的 `pronounceButton` 后加：
```html
<button class="btn play-model-btn" type="button" id="playModelButton" hidden>
  🧸 玩一玩 · Play
</button>
```
`room-app.js` DOM_IDS 加 `playModelButton`；`renderWordCard` 里 `DOM.playModelButton.hidden = !(global.ModelPlay && global.ModelPlay.has(w.part))`；`bindUI` 点击 → `global.ModelPlay.open(wordOf(state.selectedId))`；`closeWord`/`setRoom`/`setFloor` 里 `if (global.ModelPlay) global.ModelPlay.close()`。

- [ ] **Step 4: 运行，确认通过**

Run: `node scripts/verify-room3d-scene.mjs`
Expected: PASS。

- [ ] **Step 5: 手工/截图**

`?pick=bookcase` 点「玩一玩」→ 覆盖层打开；✕ 关闭后词卡还在；切楼层/关词卡不留下后台 RAF（截图 + 控制台无 error）。

- [ ] **Step 6: Commit**

```bash
git add entry/src/main/resources/rawfile/room3d/index.html entry/src/main/resources/rawfile/room3d/assets/room-app.js scripts/verify-room3d-scene.mjs
git commit -m "feat(room3d): open the bookcase playground from the word card"
```

---

### Task 3: 文档 + 最终回归

**Files:**
- Modify: `CHANGELOG.md`
- Modify: `CLAUDE.md`（room_english 行补一句「bookcase 玩一玩」）
- Modify: `docs/superpowers/specs/2026-11-23-bookcase-model-play-design.md`（状态已确认）

- [ ] **Step 1: 文档**

CHANGELOG 加 `### room_english: bookcase 玩一玩`；CLAUDE.md room_english 行加「词卡「玩一玩」→ 程序化书柜 playground（开门/书/2–6 层/3 色板 + 中英短句）」。

- [ ] **Step 2: 最终回归**

Run:
```bash
node scripts/verify-room3d-assets.mjs
node scripts/verify-room3d-data.mjs
node scripts/verify-room3d-shell.mjs
node scripts/verify-room3d-scene.mjs
node scripts/verify-room-model-play.mjs
DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk /Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw assembleHap --mode module -p product=default -p buildMode=debug
```
Expected: 五个 node 脚本 PASS；HAP BUILD SUCCESSFUL。

- [ ] **Step 3: Commit**

```bash
git add CHANGELOG.md CLAUDE.md docs/superpowers/specs/2026-11-23-bookcase-model-play-design.md
git commit -m "docs(room3d): bookcase playground notes"
```

---

## Self-Review Notes

- Spec coverage: §3 controls/flow → Task 1/2；§4 procedural model → Task 1；§5 files → Task 1/2；§6 acceptance → Task 3.
- Interfaces: `ModelPlay.has/open/close/state`, `#playModelButton`, `#playSelftest` used consistently.
- Review Focus tests: bounds → Task 1 selftest; TTS absent → headless (no bridge); lifecycle → Task 2 Step 3/5; button visibility → Task 2 Step 1; sentence sync → Task 1 selftest.

---

## Extension 2026-11-23 · bathtub / bed

- `model-play.js` 改为配置驱动：`CONFIG` per part, `controls[]` with `label/act/enabled`, generated buttons.
- `bath-fad968`: real GLB (`handle-l/handle-r/towel`) + procedural water plane/bubbles; controls tap/bubbles/towel/water palette.
- `bed-6e10e8`: real GLB (`duvet/pillows`); controls make/blanket/pillows/duvet palette.
- Tests: `verify-room-model-play.mjs` adds bathtub and bed sequences + screenshots; `verify-room3d-scene.mjs` asserts the word-card button for bathtub/bed.
