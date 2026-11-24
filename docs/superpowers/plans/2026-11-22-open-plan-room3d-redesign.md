# room_english Open Plan 重构 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 把 `room_english` 的 3D 场景重做成 polyfork Open Plan 官方平面图的单层全屋（CC BY 单件模型 + 自建外壳），55 个家具/设施单词可点、可读、可上课。

**Architecture:** 55 个 Open Plan 单件 GLB 走 CC BY 4.0，构建期压成 base64 JS；墙体/地板/门窗由我们按官方平面图程序化生成；家具按官方平面图手写落点，运行时用 three.js 实例化、拾取、高亮。原生 `RoomEnglishCard` 继续做词汇卡与引导课程，Web 只做场景与展示。

**Tech Stack:** HarmonyOS ArkTS + ArkWeb（`resource://rawfile/room3d/index.html`）、three.js r128 本地内置、GLTFLoader、Python 资产管线、Node 回归脚本、headless Chrome（swiftshader）。

**Spec:** `docs/superpowers/specs/2026-11-22-open-plan-room3d-redesign.md`

## Global Constraints

- 只使用 **CC BY 4.0 单件部件 GLB**（55 个）；禁止读取/分发 `scene.glb`、`LAYOUT.json`、`PARTS.json`、`*.mjs`。
- 场景是**单层**：厨房 / 餐厅 / 客厅 / 楼梯与过道 / 主卧 / 浴室 / 书房；无二楼、无天花板。
- 可点单词 **55 个**（见表 Task 1）；建筑构件（墙/地板/天花板/踢脚线/檐口）不可点。
- `focus` 合法值：`all / kitchen / dining / living / stairs / master / bath / study`。
- `room_english` 仍是**讲解型、不授星**；点物即读走原生 TTS，语速 0.8，先中文后英文。
- Web 侧**不再有** lesson 状态机；`RoomEnglishCard` 是唯一状态机。
- 场景数据/词表/校验/schema/文档必须一致；任何一处不一致 `scripts/verify-room3d-data.mjs` 必须失败。
- 颜色按 KIT.md：**不要 ACES**（`NoToneMapping` + sRGB 输出），hemisphere + 暖主光 + 冷补光 + 轻 rim。

## Review Focus

- **TTS 桥不可用/抛错**：点物仍要打开单词卡并展示音标/中文，不能整页崩；`bridgeCall` 失败静默降级（Task 4）。
- **模型文件缺失/加载失败**：单个部件丢失时页面要显示可读的错误卡片并支持重试，不能白屏（Task 4）。
- **非法 `focus` / `words`**：原生预校验返回 `should_retry`，Web 不收到坏 id；空数组/重复 id 被安全归一（Task 5）。
- **重叠拾取**（台灯在边几上、盘子在餐桌上）：点击命中最近的可见词条，不能选到被压住的父件（Task 4）。
- **小屏 8 个分区标签**：横向滚动/换行后仍可点，当前选中态可见（Task 4）。

---

### Task 1: 55 件 CC BY 资产管线 + 词表源

**Files:**
- Create: `tools/open-plan-assets/word-parts.json`
- Create: `tools/open-plan-assets/fetch_parts.py`
- Create: `tools/open-plan-assets/strip_glb.py`
- Create: `tools/open-plan-assets/measure_bounds.py`
- Create: `tools/open-plan-assets/pack.py`
- Create: `tools/open-plan-assets/README.md`
- Create: `scripts/verify-room3d-assets.mjs`
- Create: `entry/src/main/resources/rawfile/room3d/assets/models/*.js`（55 个，生成）
- Create: `entry/src/main/resources/rawfile/room3d/assets/models-manifest.js`（生成）
- Create: `entry/src/main/resources/rawfile/room3d/assets/part-bounds.js`（生成）

**Interfaces:**
- Produces: `window.OPEN_PLAN_MODELS = { '<part-id>': '<base64 glb>' }`（经 `models-manifest.js` 按需 `loadScript`）
- Produces: `window.OPEN_PLAN_MANIFEST = [{ id, file, triangles }]`
- Produces: `window.WordRoomPartBounds = { '<part-id>': { w, h, d, at? } }`
- Produces: `word-parts.json` 的 55 条 `{ part, id, word, phonetic, zh, kidDefinition, example, room }`

- [ ] **Step 1: 写 `word-parts.json`**

55 条，`part` 用 API 的带后缀 id，`room` 用下表。英文/音标/中文/解释/例句从 `tools/open-plan-assets/recovered-2floor/assets/room-data.js` 对应条目复制；下表没列出的字段按同格式补齐。

| part | id | room |
|---|---|---|
| alcove-bookcase-83894d | bookcase | living |
| area-rug-5c56e2 | carpet | master |
| bar-stool-0de3c8 | stool | kitchen |
| base-cabinet-run-71d050 | cupboard | kitchen |
| bath-fad968 | bathtub | bath |
| bed-6e10e8 | bed | master |
| bedside-table-3f2b80 | nightstand | master |
| chest-of-drawers-cbe3e7 | drawers | master |
| coffee-table-acc698 | coffee_table | living |
| column-radiator-18af7e | radiator | bath |
| crockery-set-43bd4b | plates | dining |
| curtain-panel-ee2ed9 | curtain | living |
| cushion-121479 | cushion | living |
| desk-monitor-32cfce | computer | study |
| dining-chair-530532 | dining_chair | dining |
| dining-table-7af83a | dining_table | dining |
| dishwasher-977d65 | dishwasher | kitchen |
| dressing-mirror-7c0871 | mirror | master |
| extractor-hood-04a9b8 | hood | kitchen |
| filing-cabinet-f8a251 | cabinet | study |
| floor-houseplant-8fad17 | plant | living |
| arc-floor-lamp-fa0b5f | floor_lamp | living |
| framed-wall-art-d2c8a2 | picture | stairs |
| fridge-freezer-fb9b5a | fridge | kitchen |
| interior-door-leaf-a02f28 | door | master |
| kitchen-bin-ac6752 | bin | kitchen |
| hob-01fe88 | hob | kitchen |
| kitchen-island-47f4c8 | kitchen_island | kitchen |
| kitchen-sink-7ea438 | sink | kitchen |
| landing-balustrade-run-d4c498 | railing | stairs |
| laundry-basket-16ed8e | laundry_basket | master |
| sofa-9c0e7e | sofa | living |
| lounge-armchair-5a72ca | armchair | living |
| low-media-unit-645e61 | tv_stand | living |
| mirror-cabinet-3cb9fd | mirror_cabinet | bath |
| office-chair-7c9874 | chair | study |
| office-desk-021eb3 | desk | study |
| open-kitchen-shelf-f751de | shelf | kitchen |
| built-in-oven-housing-d292c6 | oven | kitchen |
| ceiling-pendant-d21307 | pendant_light | stairs |
| shower-enclosure-a50c16 | shower | bath |
| side-table-2ea5c0 | side_table | living |
| sideboard-dd343b | sideboard | dining |
| straight-stair-flight-236ae7 | stairs | stairs |
| woven-storage-basket-983d80 | basket | living |
| table-lamp-e25998 | table_lamp | master |
| flat-screen-television-97b1f3 | tv | living |
| throw-blanket-f1ab26 | blanket | living |
| toilet-2edbd9 | toilet | bath |
| towel-rail-81254f | towel_rail | bath |
| vanity-basin-unit-3becd9 | washbasin | bath |
| wall-cabinet-run-cc0425 | wall_cabinet | kitchen |
| wardrobe-f3b2f2 | wardrobe | master |
| worktop-run-643552 | counter | kitchen |
| wool-rug-ab2bd1 | rug | living |

- [ ] **Step 2: 写 `scripts/verify-room3d-assets.mjs`（先失败）**

脚本断言：
```js
// 55 词、55 个唯一 part、55 个 model 文件、manifest/bounds 与 word-parts 一一对应
assert.equal(parts.length, 55)
assert.equal(new Set(parts.map(p => p.id)).size, 55)
assert.equal(manifest.length, 55)
for (const p of parts) {
  assert.ok(fs.existsSync(`entry/src/main/resources/rawfile/room3d/assets/models/${p.part}.js`))
  assert.ok(bounds[p.part] && bounds[p.part].h > 0)
  assert.ok(manifest.some(m => m.id === p.part))
}
assert.deepEqual(roomCounts, { kitchen: 13, dining: 4, living: 14, stairs: 4, master: 9, bath: 7, study: 4 })
```
`roomCounts` 从 `word-parts.json` 统计。

- [ ] **Step 3: 运行，确认失败**

Run: `node scripts/verify-room3d-assets.mjs`
Expected: FAIL（`ENOENT` models 或 bounds 未定义）。

- [ ] **Step 4: 实现 `fetch_parts.py`**

从 `word-parts.json` 的 55 个 part 出发，对每个 `https://polyfork.dev/cdn/{part}.glb` 下载到 `tools/open-plan-assets/raw/glb/{part}.glb`（无 key、`User-Agent: chatcube-open-plan-assets/1.0`、gzip 处理、重试 5 次）。已存在且大小 > 0 的文件跳过。结束后断言 55 个文件。

- [ ] **Step 5: 实现 `strip_glb.py` + `measure_bounds.py`**

`strip_glb.py`：只去掉 `animations`（**保留 `NORMAL`**，否则运行时只能补 (0,1,0) 法线，平直着色会坏掉）；保留 `POSITION/COLOR_0` 和索引，输出 `raw/stripped/{part}.glb`。
`measure_bounds.py`：用 three@0.128（`tools/cozy-farm-assets/node_modules` 可复用）加载每个 stripped GLB，合并节点矩阵后算世界包围盒，输出 `entry/src/main/resources/rawfile/room3d/assets/part-bounds.js`：`window.WordRoomPartBounds = { '<part>': { w, h, d, at? } }`。`at` = 部件最低点离地高度（挂墙件/台面等），普通落地件省略。生成后与 `tools/open-plan-assets/recovered-2floor/assets/part-bounds.js` 对照：55 个 part 的 `w/h/d` 差值 > 0.05m 直接报错（防止量错）。

- [ ] **Step 6: 实现 `pack.py`**

把 stripped GLB base64 写入 `assets/models/{part}.js`（`window.OPEN_PLAN_MODELS['<part>'] = '...'`），并生成 `models-manifest.js`：`window.OPEN_PLAN_MANIFEST = [{ id, file: 'assets/models/<part>.js', triangles }]`。triangles 从 GLB accessor 统计。

- [ ] **Step 7: 跑管线并验证**

Run:
```bash
python3 tools/open-plan-assets/fetch_parts.py
python3 tools/open-plan-assets/strip_glb.py
python3 tools/open-plan-assets/measure_bounds.py
python3 tools/open-plan-assets/pack.py
node scripts/verify-room3d-assets.mjs
```
Expected: `room3d assets OK: 55 models / 55 words`；`du -sh entry/src/main/resources/rawfile/room3d/assets/models` 在 2.5–4.5MB。

- [ ] **Step 8: 写 `README.md`**：管线命令、CC BY 署名规则、明确不使用 `scene.glb`/`LAYOUT.json`/`.mjs`。

- [ ] **Step 9: Commit**

```bash
git add tools/open-plan-assets/word-parts.json tools/open-plan-assets/*.py tools/open-plan-assets/README.md \
  entry/src/main/resources/rawfile/room3d/assets/models entry/src/main/resources/rawfile/room3d/assets/models-manifest.js \
  entry/src/main/resources/rawfile/room3d/assets/part-bounds.js scripts/verify-room3d-assets.mjs
git commit -m "feat(room3d): Open Plan CC BY part pipeline + 55-word source"
```

---

### Task 2: 房间/词表/布局纯数据

**Files:**
- Create: `entry/src/main/resources/rawfile/room3d/assets/room-data.js`
- Create: `entry/src/main/resources/rawfile/room3d/assets/room-layout.js`
- Create: `scripts/verify-room3d-data.mjs`（先失败）
- Delete: 旧 `assets/scene-data.js`、`assets/room-models.js`、`assets/walk-camera.js`、`assets/wall-culling.js`

**Interfaces:**
- Produces: `window.WordRoomData = { words, rooms, roomOrder, views, camera, palette, storageKey, stats }`
  - `words[i] = { id, part, word, phonetic, zh, kidDefinition, example, room }`
  - `rooms[id] = { id, label, en, color }`（7 间）
  - `views[id] = { target: [x,y,z], radius, theta, phi, label }`（`overview` + 7 间）
- Produces: `window.WordRoomLayout = { PART_SIZE, HOUSE, PLAN, walls, items, stair, resolveY }`
  - `HOUSE = { x0:-6.0, x1:6.0, z0:-5.0, z1:5.0, wallH:2.6, wallT:0.10 }`
  - `PLAN = { kitchen:{x0,x1,z0,z1}, dining, living, stairs, master, bath, study }`
  - `walls[i] = { x0, z0, x1, z1, holes: [{ from, to, sill, top, kind:'door'|'window' }] }`
  - `items[i] = { part, wordId, x, z, ry, lift?, onTop? }`
  - `stair = { part, x, z, ry, scale }`
- Consumes: `word-parts.json` 的 55 条（构建期复制进 `room-data.js`）。

- [ ] **Step 1: 写 `scripts/verify-room3d-data.mjs`（先失败）**

用 `vm` 加载 `room-data.js` 与 `room-layout.js`，断言：
```js
assert.equal(data.words.length, 55)
assert.deepEqual([...data.roomOrder], ['kitchen','dining','living','stairs','master','bath','study'])
assert.equal(new Set(data.words.map(w => w.id)).size, 55)
for (const w of data.words) {
  assert.ok(w.part && w.word && w.phonetic && w.zh && w.kidDefinition && w.example)
  assert.ok(data.rooms[w.room], w.id)
  const placed = w.id === 'stairs' ? [layout.stair] : layout.items.filter(it => it.wordId === w.id)
  assert.ok(placed.length >= 1, `no placement for ${w.id}`)
}
for (const it of layout.items) {
  assert.ok(layout.PART_SIZE[it.part], it.part)
  assert.ok(it.x >= -5.9 && it.x <= 5.9 && it.z >= -4.9 && it.z <= 4.9, `${it.wordId} outside house`)
  assert.ok(data.rooms[roomOf(it.wordId)], it.wordId)
}
assert.equal(layout.PLAN.living.x0, -6.0)
assert.equal(layout.PLAN.master.x0, 2.0)
assert.ok(layout.walls.length >= 10)
assert.ok(layout.stair.part.endsWith('straight-stair-flight-236ae7'))
assert.ok(layout.items.length >= 55)   // 多落点词多于 55 条
```
`roomOf = (id) => data.words.find(w => w.id === id).room`。
本脚本在 Task 2 只校验 Web 数据；原生 `.ets` / `BuiltinTools.ets` 的交叉检查在 Task 5 追加。

- [ ] **Step 2: 运行，确认失败**

Run: `node scripts/verify-room3d-data.mjs`
Expected: FAIL（`WordRoomData` 未定义 / 旧文件仍是 76 词）。

- [ ] **Step 3: 写 `room-data.js`**

从 `word-parts.json` 生成 55 词；`rooms` 七间（颜色取 kit palette：kitchen `#7BA05B`、dining `#C9803F`、living `#D98E5A`、stairs `#8E8A7E`、master `#7D9BB8`、bath `#6FA8AE`、study `#8A7A62`）。`views`：
```js
overview: { target:[0,1.2,0], radius:18.5, theta:0.72, phi:0.86, label:'全屋' },
kitchen:  { target:[-3.8,0.9,-3.0], radius:7.5, theta:0.72, phi:0.86, label:'厨房' },
dining:   { target:[-0.3,0.9,-2.6], radius:6.5, theta:0.72, phi:0.86, label:'餐厅' },
living:   { target:[-3.6,0.9,2.2], radius:8.0, theta:1.05, phi:0.86, label:'客厅' },
stairs:   { target:[0.5,1.1,2.6], radius:7.0, theta:0.72, phi:0.86, label:'楼梯' },
master:   { target:[4.1,0.9,-2.8], radius:8.0, theta:0.55, phi:0.86, label:'主卧' },
bath:     { target:[4.1,0.9,1.5], radius:7.0, theta:0.55, phi:0.86, label:'浴室' },
study:    { target:[4.4,0.9,4.1], radius:6.0, theta:0.55, phi:0.86, label:'书房' }
```
`camera = { minRadius:4, maxRadius:32, minPhi:0.35, maxPhi:1.30 }`；`storageKey = 'wordroom.openplan.v1'`；`stats = { wordCount:55, partCount:55 }`。

- [ ] **Step 4: 写 `room-layout.js` 的 `PART_SIZE/HOUSE/PLAN/walls/stair`**

`PART_SIZE` 从 `part-bounds.js` 复制（55 条）。房屋：`HOUSE = { x0:-6.0, x1:6.0, z0:-5.0, z1:5.0, wallH:2.6, wallT:0.10 }`。`PLAN`：
```js
kitchen: { x0:-6.0, x1:-2.0, z0:-5.0, z1:-1.0 },
dining:  { x0:-2.0, x1:2.0,  z0:-5.0, z1:-1.0 },
living:  { x0:-6.0, x1:-1.0, z0:-1.0, z1:5.0 },
stairs:  { x0:-1.0, x1:2.0,  z0:-1.0, z1:5.0 },
master:  { x0:2.0,  x1:6.0,  z0:-5.0, z1:0.0 },
bath:    { x0:2.0,  x1:6.0,  z0:0.0,  z1:3.0 },
study:   { x0:2.0,  x1:6.0,  z0:3.0,  z1:5.0 }
```
`walls`（`from/to` 沿墙起点算米数）：
- 北墙 `(-6,-5)→(6,-5)`：`{from:3.5,to:4.5,kind:'window'}`（厨房，x -2.5..-1.5）、`{from:5,to:6,kind:'window'}`（餐厅，x -1..0）、`{from:8,to:9,kind:'window'}`（主卧，x 2..3）、`{from:10,to:12,kind:'window'}`（主卧大窗，x 4..6）。
- 西墙 `(-6,-5)→(-6,5)`：窗 `{from:1,to:2,kind:'window'}`、`{from:7.5,to:8.5,kind:'window'}`。
- 东墙 `(6,-5)→(6,5)`：窗 `{from:5.5,to:6.5,kind:'window'}`、`{from:8.5,to:9.5,kind:'window'}`。
- 内墙 x=2 `(2,-5)→(2,1.5)`：门洞 `{from:3.5,to:4.4,kind:'door'}`、`{from:5.5,to:6.4,kind:'door'}`。
- 内墙 z=0 `(2,0)→(6,0)`：无洞（主卧/浴室分隔）。
- 内墙 z=3 `(2,3)→(6,3)`：门洞 `{from:0.3,to:1.2,kind:'door'}`（书房入口）。
- 内墙 x=-1 `(-1,1)→(-1,5)`：无洞（客厅/楼梯分隔）。
- 厨房矮墙 z=-1 `(-4.5,-1)→(-2,-1)`：无洞。
窗台 `sill:0.9`，窗顶 `top:2.2`；门洞 `top:2.1`。

- [ ] **Step 5: 写 `room-layout.js` 的 `items`（55 词）**

按官方平面图落点（坐标见 Task 2 表；1m 网格、`ry` 以弧度）。关键：
```js
{ part:'sofa-9c0e7e', wordId:'sofa', x:-3.6, z:3.5, ry:Math.PI }
{ part:'low-media-unit-645e61', wordId:'tv_stand', x:-3.9, z:-0.7, ry:0 }
{ part:'flat-screen-television-97b1f3', wordId:'tv', x:-3.9, z:-0.7, onTop:'low-media-unit-645e61' }
{ part:'dining-table-7af83a', wordId:'dining_table', x:-0.1, z:-2.8, ry:0 }
{ part:'kitchen-island-47f4c8', wordId:'kitchen_island', x:-3.3, z:-2.6, ry:0 }
{ part:'bed-6e10e8', wordId:'bed', x:4.5, z:-3.8, ry:0 }
{ part:'bath-fad968', wordId:'bathtub', x:5.1, z:0.4, ry:Math.PI/2 }
{ part:'office-desk-021eb3', wordId:'desk', x:4.0, z:3.4, ry:0 }
```
多落点词（台灯 6、挂画 4、收纳筐 5、地毯、盘子、边柜、书架、绿植、靠垫、单人沙发、餐椅、床头柜、吊灯、栏杆、门）每个落点一行，`wordId` 相同；主落点用于房间归属。
`stair = { part:'straight-stair-flight-236ae7', x:-0.5, z:3.5, ry:0, scale:2.6/3.62 }`。
`resolveY(item)` 与 recovered-2floor 相同，但去掉 `floor 2` 分支（全部 y=0 起）。

- [ ] **Step 6: 运行数据回归**

Run: `node scripts/verify-room3d-data.mjs`
Expected: `room3d data OK: 55 words / 7 rooms / N placements`（N ≥ 55，脚本最后打印）。

- [ ] **Step 7: Commit**

```bash
git add entry/src/main/resources/rawfile/room3d/assets/room-data.js \
  entry/src/main/resources/rawfile/room3d/assets/room-layout.js scripts/verify-room3d-data.mjs
git rm entry/src/main/resources/rawfile/room3d/assets/scene-data.js \
  entry/src/main/resources/rawfile/room3d/assets/room-models.js \
  entry/src/main/resources/rawfile/room3d/assets/walk-camera.js \
  entry/src/main/resources/rawfile/room3d/assets/wall-culling.js
git commit -m "feat(room3d): single-storey Open Plan data + 55-word layout"
```

---

### Task 3: 程序化外壳（墙/地板/门窗）

**Files:**
- Create: `entry/src/main/resources/rawfile/room3d/assets/room-shell.js`
- Create: `tools/open-plan-assets/test/shell-test.html`
- Create: `scripts/verify-room3d-shell.mjs`（先失败）

**Interfaces:**
- Consumes: `window.WordRoomLayout.{HOUSE, PLAN, walls}`、`window.WordRoomPartBounds`
- Produces: `window.WordRoomShell.build(THREE, layout) -> { root, groups: { floor, north, west, east, inner }, dims, stats: { walls, windows, doors } }`
  - `groups.floor` 永远可见；`north/west/east/inner` 按相机方位剔除（`updateForCamera(camera)`）

- [ ] **Step 1: 写 `scripts/verify-room3d-shell.mjs`（先失败）**

脚本用 headless Chrome 打开 `tools/open-plan-assets/test/shell-test.html`，要求页面写出：
```html
<div id="selftest" data-ok="1" data-walls="10" data-windows="8" data-doors="3"></div>
```
断言 `data-ok=1`、`data-walls>=10`、`data-windows>=8`、`data-doors>=3`；同时截图到 `/tmp/room3d-shell.png`。Chrome 参数：
```bash
--headless=new --no-sandbox --use-gl=angle --use-angle=swiftshader \
--enable-unsafe-swiftshader --window-size=1280,860 --virtual-time-budget=20000
```

- [ ] **Step 2: 运行，确认失败**

Run: `node scripts/verify-room3d-shell.mjs`
Expected: FAIL（`shell-test.html` 不存在或 `#selftest` 缺失）。

- [ ] **Step 3: 实现 `room-shell.js`**

从 recovered-2floor 的 `room-shell.js` 复制结构，改成单层：
- 地基 plinth + 地板 slab（`floor` group），地板顶面 y=0.05。
- 用 `layout.walls` 循环调用 `wallRun(x0,z0,x1,z1,0,2.6,holes,mat)`；`holes` 的 `kind:'window'` 生成上下墙段 + `glazing()`；`kind:'door'` 只留洞。
- 墙按朝向挂到 `groups.north/west/east/inner`；`updateForCamera(camera)` 隐藏「法线朝相机」的外墙组（北/西/东），inner 永远显示。
- 不回传 `pickables`；楼梯/栏杆由 Task 4 按 `layout.stair` / `layout.items` 当普通词条摆放。
- 不含二楼楼板/天花板；南墙不建（娃娃屋）。

- [ ] **Step 4: 写 `shell-test.html` 自检页**

只做本次测试用：加载 `assets/vendor/three.min.js`、`part-bounds.js`、`room-layout.js`、`room-shell.js`，建一个 `WebGLRenderer`（同参数）把 shell 放进场景，然后在 `requestAnimationFrame` 两帧后写 `#selftest` 的四个 `data-*`，并 `hidden=false`。路径用相对 `../../../entry/src/main/resources/rawfile/room3d/...`。

- [ ] **Step 5: 运行，确认通过**

Run: `node scripts/verify-room3d-shell.mjs`
Expected: PASS；`/tmp/room3d-shell.png` 能看到单层地板、三面外墙 + 内隔墙、窗洞与玻璃、门洞，无二楼。

- [ ] **Step 6: Commit**

```bash
git add entry/src/main/resources/rawfile/room3d/assets/room-shell.js \
  tools/open-plan-assets/test/shell-test.html scripts/verify-room3d-shell.mjs
git commit -m "feat(room3d): procedural single-storey shell with windows and doors"
```

---

### Task 4: 场景运行时 + 应用层（单层、8 标签、单词卡）

**Files:**
- Create: `entry/src/main/resources/rawfile/room3d/assets/room-scene.js`（改写 recovered-2floor）
- Create: `entry/src/main/resources/rawfile/room3d/assets/room-app.js`（改写 recovered-2floor）
- Create: `entry/src/main/resources/rawfile/room3d/assets/room.css`、`room-panel.css`、`room-dialogs.css`、`room-host.css`（从 recovered-2floor 复制后微调）
- Modify: `entry/src/main/resources/rawfile/room3d/index.html`
- Create: `entry/src/main/resources/rawfile/room3d/assets/vendor/GLTFLoader.js`（从 recovered-2floor 复制）
- Create: `scripts/verify-room3d-scene.mjs`（先失败）

**Interfaces:**
- Produces: `window.WordRoomScene.create({ canvas, data, layout, manifest, onReady, onError, onPick, onTapEmpty }) -> scene`
  - `scene.applyView(id)`、`scene.focusWord(id, radius)`、`scene.marked(id)`、`scene.unmark()`、`scene.setLabels(bool)`、`scene.stats() -> { draws, triangles, words }`
- Produces: `window.WordRoomApp.{ select, setRoom, setLabels, setAutoSpeak, prepareFind, getDiscovered, ids }`
- Consumes: `window.RoomNativeBridge.speak(en, zh)`、`.stopSpeak()`、`.onProgress(json)`

- [ ] **Step 1: 写 `scripts/verify-room3d-scene.mjs`（先失败）**

headless Chrome 打开 `entry/src/main/resources/rawfile/room3d/index.html?selftest=1`，断言：
```html
<div id="selftest" data-ok="1" data-words="55" data-draws="<=80" data-views="8" data-tabs="8"></div>
```
`data-ok=1`、`data-words=55`、`data-draws <= 80`、`data-views=8`、`data-tabs=8`；截图到 `/tmp/room3d-overview.png`。Chrome 参数同 Task 3，`--virtual-time-budget=25000`。

- [ ] **Step 2: 运行，确认失败**

Run: `node scripts/verify-room3d-scene.mjs`
Expected: FAIL（旧页面没有 `#selftest` / 仍是 76 词）。

- [ ] **Step 3: 改写 `room-scene.js`**

保留 recovered-2floor 的 `mergeStatic/partMaterial/loadModels/build/pickAt/ring/applyView/marked/labels`；删除 `floorGroups`、二楼、`buildFloorTiles/buildStair/buildDoors/registerShellWords` 中的楼层分支。改动点：
- `WordRoomShell.build(T, layout)` 替代无参调用。
- 家具按 `layout.items` 的 `part` 分组；单实例 `Mesh`，多实例 `InstancedMesh`；`pickables` 的 `entries[i] = { wordId, part, x, z }`。
- `layout.stair` 单独摆一个 `Mesh`（`wordId:'stairs'`，`pickables` 登记）；楼梯模型按 `layout.stair.scale` 缩放。
- `pickAt` 按命中距离取最近；`InstancedMesh` 用 `instanceId` 映射。
- 灯光按 KIT.md：`renderer.toneMapping = THREE.NoToneMapping`、`outputEncoding = sRGBEncoding`、hemisphere `0xfff8ea/0x7d7466 0.55`、key `0xfff2dc 1.05`、fill `0xd2e2ff 0.25`、rim `0xffffff 0.12`、ambient `0xfff4e4 0.05`；只 key 投影。
- `scene.stats()` 返回 `renderer.info.render.calls / triangles` 与词条数。

- [ ] **Step 4: 改写 `room-app.js`**

从 recovered-2floor 复制后：
- 删除 `floor`/`floor1`/`floor2`/`lesson` 状态机、`floorTabs`、`lessonBar`、`startLesson`、`onLessonDone`、`setLessonMode`。
- `CATEGORIES` 改为 7 间；`setRoom` 只接受 `overview` + 7 间；`views` 从 `DATA.views` 取。
- `WordRoomApp` 只保留 `select/setRoom/setLabels/setAutoSpeak/prepareFind/getDiscovered/ids`。
- 单词卡保留（英文/音标/中文/解释/例句/听发音）；点物即读 `speak(word, zh)`（先中文后英文由原生桥决定，Web 只传两个字段）。
- `?selftest=1` 时写 `#selftest` 的 `data-ok/data-words/data-draws/data-views/data-tabs`。

- [ ] **Step 5: 改写 `index.html` + CSS**

- 8 个分区标签：全屋 / 厨房 / 餐厅 / 客厅 / 楼梯 / 主卧 / 浴室 / 书房（`data-room` = overview/kitchen/…）。
- 删除楼层标签、lesson-bar、走进去按钮；保留「显示英文标签」「词汇表」。
- 标题「小词屋 · 3D 全屋」、副标题「Open Plan · 55 个单词」；统计文案 55。
- CSS 保持 recovered-2floor 的米白/木色；标签区 `overflow-x:auto`。

- [ ] **Step 6: 运行自检 + 截图**

Run: `node scripts/verify-room3d-scene.mjs`
Expected: PASS；`/tmp/room3d-overview.png` 与用户给的官方图并排看，房间关系一致。

- [ ] **Step 7: 手工交互回归**

打开 `?nofirst=1`，依次点：沙发→单词卡出现并朗读；台灯→选中边几上的台灯而不是边几；切 8 个标签→镜头对位；词汇表→点词跳到房间并高亮。

- [ ] **Step 8: Commit**

```bash
git add entry/src/main/resources/rawfile/room3d scripts/verify-room3d-scene.mjs
git commit -m "feat(room3d): single-storey Open Plan scene runtime + 8-zone app"
```

---

### Task 5: 原生校验、卡片与工具 schema

**Files:**
- Modify: `entry/src/main/ets/utils/RoomEnglishValidation.ets`
- Modify: `entry/src/main/ets/components/room/RoomEnglishCard.ets`
- Modify: `entry/src/main/ets/config/BuiltinTools.ets:4083-4200`
- Modify: `entry/src/ohosTest/ets/test/utils/RoomEnglishValidation.test.ets`

**Interfaces:**
- Produces: `ROOM_OBJECT_IDS`（55 个，与 Task 2 完全一致）
- Produces: `FOCUS_MODES = ['all','kitchen','dining','living','stairs','master','bath','study']`
- Produces: `resolveRoomEnglishView(focus)`：合法分区返回自身，`all`/空/非法返回 `'overview'`
- Produces: `resolveRoomEnglishArea(focus)`：恒返回 `''`（保留导出，卡片调用不变）

- [ ] **Step 1: 更新 hypium 测试（先失败）**

`RoomEnglishValidation.test.ets`：
```ts
expect(ROOM_OBJECT_IDS.length).assertEqual(55)
expect(ROOM_OBJECT_IDS.indexOf('sofa') >= 0).assertTrue()
expect(ROOM_OBJECT_IDS.indexOf('washbasin') >= 0).assertTrue()
expect(ROOM_OBJECT_IDS.indexOf('balcony_plant') < 0).assertTrue()
expect(resolveRoomEnglishView('bath')).assertEqual('bath')
expect(resolveRoomEnglishView('child')).assertEqual('overview')
expect(resolveRoomEnglishArea('kitchen')).assertEqual('')
```
`words` 超过 8 / 非法 id / 非法 focus 的既有断言保留，把示例 id 换成新 id。

- [ ] **Step 2: 运行，确认失败**

在 DevEco Studio 中 Run `RoomEnglishValidation.test.ets`（`hvigorw test` 在本仓库不可用）。
Expected: FAIL（长度仍 76 / `child` 仍返回 `child`）。

- [ ] **Step 3: 改 `RoomEnglishValidation.ets`**

- `ROOM_OBJECT_IDS` 换 55 个（顺序按 kitchen/dining/living/stairs/master/bath/study 分组）。
- `FOCUS_MODES`/`FOCUS_HINT` 换 8 个值。
- `resolveRoomEnglishView`：`if (['kitchen','dining','living','stairs','master','bath','study'].indexOf(value) >= 0) return value; return 'overview'`。
- `resolveRoomEnglishArea`：`return ''`。
- 顶部注释改成单层 55 词。

- [ ] **Step 4: 改 `RoomEnglishCard.ets`**

`ROOM_OBJECT_TOTAL = 55`；`focusRoom()` 不变（调 `resolveRoomEnglishView`）；`applyFocusWords` 里 `areaCall` 永远空，保留兼容；文案「已收集 N / 55」。

- [ ] **Step 5: 改 `BuiltinTools.ets`**

- `focus.enum` = 8 个值；描述改成 7 间房。
- `words.description` 的合法 id 列表换成 55 个（分组写在描述里）。
- `lesson.steps[].id` 描述「76 个」→「55 个」。
- `func` 描述改成「单层 Open Plan 全屋、7 个分区、55 个可点单词」。
- `createRoomEnglishToolConfig` 描述 55 词。
- 改完用 `node -e` 提取 `rawSchemaJson` 并 `JSON.parse` 验证（防模板字符串里的引号陷阱）。
- 给 `scripts/verify-room3d-data.mjs` 追加原生交叉检查：
```js
const ets = read('entry/src/main/ets/utils/RoomEnglishValidation.ets')
const ids = [...ets.matchAll(/'([a-z_]+)'/g)].map(m => m[1])
const nativeIds = ids.filter(id => webIds.includes(id))
assert.deepEqual([...new Set(nativeIds)].sort(), [...webIds].sort())

const tools = read('entry/src/main/ets/config/BuiltinTools.ets')
const roomBlock = tools.slice(tools.indexOf('// ===== room_english 工具 ====='), tools.indexOf('// ===== city_english 工具 ====='))
const schema = JSON.parse(roomBlock.match(/rawSchemaJson: string = `([\s\S]*?)`/)[1])
assert.deepEqual(schema.properties.focus.enum, ['all','kitchen','dining','living','stairs','master','bath','study'])
assert.match(roomBlock, /55 个/)
```
`webIds` = `data.words.map(w => w.id)`。

- [ ] **Step 6: 运行测试与数据交叉检查**

Run:
```bash
node scripts/verify-room3d-data.mjs
```
Expected: PASS（脚本会核对 `.ets` 的 55 个 id 与 `BuiltinTools.ets` 的 focus enum）。
然后在 DevEco Studio Run `RoomEnglishValidation.test.ets` + `RoomEnglishLesson.test.ets`，全绿。

- [ ] **Step 7: Commit**

```bash
git add entry/src/main/ets/utils/RoomEnglishValidation.ets \
  entry/src/main/ets/components/room/RoomEnglishCard.ets \
  entry/src/main/ets/config/BuiltinTools.ets \
  entry/src/ohosTest/ets/test/utils/RoomEnglishValidation.test.ets
git commit -m "feat(room_english): 55-word single-storey schema and validation"
```

---

### Task 6: 署名、文档、CHANGELOG、整包构建

**Files:**
- Create: `entry/src/main/resources/rawfile/room3d/credits.txt`
- Modify: `CLAUDE.md`（room_english 表格行）
- Modify: `.claude/rules/teaching-architecture.md`（room_english 段落）
- Modify: `CHANGELOG.md`
- Modify: `entry/src/main/resources/rawfile/room3d/index.html`（版本/标题收口）

- [ ] **Step 1: 写 `credits.txt`**

```
3D models: Polyfork Open Plan Kit (https://polyfork.dev/kit/open-plan-b2ebd3), CC BY 4.0
Source: each part GLB downloaded from polyfork.dev/cdn and bundled offline as base64.
Changes: animation tracks removed; repacked as base64 JS; rendered flat-shaded; some parts recoloured.
Room composition (single-storey walls, windows, doors and furniture placement) is our own,
derived from the kit's public plan and renders. polyfork's scene.glb, LAYOUT.json,
PARTS.json and .mjs modules are not used or redistributed.
```
后接 55 行 `X by Polyfork (https://polyfork.dev/asset/<id>), CC BY 4.0`（从 `raw/kit/CREDITS.txt` 取对应行）。

- [ ] **Step 2: 更新文档**

- `CLAUDE.md` 的 `room_english` 行：改成「Open Plan 单层官方布局、7 分区、55 词、CC BY 单件 + 自建外壳」。
- `.claude/rules/teaching-architecture.md` 的 room_english 段落同样改。
- `CHANGELOG.md` 顶部加一条 `### room_english: Open Plan 3D 全屋重构`，列房间/词数/授权说明。

- [ ] **Step 3: 最终回归**

Run:
```bash
node scripts/verify-room3d-assets.mjs
node scripts/verify-room3d-data.mjs
node scripts/verify-room3d-scene.mjs
DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk \
  /Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw assembleHap \
  --mode module -p product=default -p buildMode=debug
```
Expected: 三个 node 脚本 PASS；`entry-default-signed.hap` 生成；截图与官方图并排无结构性偏差。

- [ ] **Step 4: Commit**

```bash
git add entry/src/main/resources/rawfile/room3d/credits.txt CLAUDE.md \
  .claude/rules/teaching-architecture.md CHANGELOG.md
git commit -m "docs(room3d): Open Plan credits + docs"
```

---

## Self-Review Notes

- **Spec coverage:** §2 授权 → Task 1/6；§3 目标 → Task 2/3/4/5；§4 数据 → Task 1/2；§6 管线 → Task 1；§7 运行时 → Task 3/4；§8 词表 → Task 1/2；§9 原生触点 → Task 5；§10 验收 → Task 6 Step 3；§11 风险 → 各任务的回归/截图。
- **接口一致性:** `WordRoomData/WordRoomLayout/WordRoomShell/WordRoomScene/WordRoomApp` 在 Task 2/3/4 的 Interfaces 中前后一致；原生 `ROOM_OBJECT_IDS` 与 Task 1 的 55 个 id 完全一致。
- **Review Focus 测试归属:** TTS 降级 → Task 4 Step 1/3/7；模型缺失 → Task 4 Step 1/3；非法 focus/words → Task 5 Step 1/6；重叠拾取 → Task 4 Step 1/7；小屏标签 → Task 4 Step 1/5/7。
