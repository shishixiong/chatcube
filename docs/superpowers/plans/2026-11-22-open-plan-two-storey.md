# room_english 二层改造 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在现有单层 Open Plan 全屋上加一个东翼二层（主卧 + 浴室）和官方 3 块楼板平台，让楼梯真正通向二楼，单词总数仍为 55。

**Architecture:** 继续用 55 个 CC BY 单件模型 + 自建外壳。给 `room-layout.js` 的每个落点加 `floor`，`resolveY` 按楼层加 2.6m；`room-shell.js` 生成 1F/2F 两组墙体/楼板/楼梯平台，`room-scene.js` 把家具分到两层并支持 `setFloors`；Web 顶部加「全屋 / 一层 / 二层」楼层开关。

**Tech Stack:** HarmonyOS ArkTS + ArkWeb、three.js r128、现有 Python 资产管线、Node 回归脚本、headless Chrome（swiftshader）。

**Spec:** `docs/superpowers/specs/2026-11-22-open-plan-two-storey-design.md`

## Global Constraints

- 单词仍是 **55 个**，id 不变；`ROOM_OBJECT_IDS` / 8 个 focus 值不变。
- 主卧 9 词 + 浴室 7 词搬到 **二层**；书房 4 词留一层；餐厅 4 词搬到一层东翼；厨房/客厅词不变。
- 二层楼板 **y=2.6**，厚 0.18；1F 净高 2.6（东翼吊顶 2.42）。
- 二层只盖东翼 x2..6, z-5..3 + 走廊/官方平台 x-1..2, z-1..2；楼梯井开口 x-1..2, z2..4；书房屋顶 x2..6, z3..5（单层）。
- 西侧客厅/厨房/北侧原餐厅保持挑空（无 2F 楼板）。
- 官方 3 块 1m 橡木楼板 + 5 段栏杆必须落在平台上（y2.6/2.65）。
- 性能预算：两层 **≤120 draw calls**（单层基线 72）。
- 仍是 CC BY 4.0 单件模型；不使用/分发 `scene.glb`、`LAYOUT.json`、`PARTS.json`、`.mjs`。
- 讲解型、不授星；原生 TTS 语速 0.8。

## Review Focus

- **楼层切换与单词可见性**：切到一层时二层家具和二层墙必须隐藏；切到二层时一层不可见；全屋时两层都可见（Task 3）。
- **楼梯平台衔接**：楼梯顶、官方 3 块楼板、栏杆、二层走廊必须对齐，不能悬空/穿模（Task 2）。
- **娃娃屋剖切**：2F 近侧墙 + 楼板不能把 1F 东翼完全挡住；overview 必须能看到两层（Task 3）。
- **主卧/浴室 focus**：原生 `focus:'master'/'bath'` 必须自动切到二层并对准 y≈3.5（Task 3/4）。
- **二层落点**：`onTop` 台灯/镜子/毛巾架在二层要用 2.6m 基准，不能回到一层地面（Task 1）。

---

### Task 1: 楼层数据 + 家具搬迁

**Files:**
- Modify: `entry/src/main/resources/rawfile/room3d/assets/room-layout.js`
- Modify: `entry/src/main/resources/rawfile/room3d/assets/room-data.js`
- Modify: `scripts/verify-room3d-data.mjs`

**Interfaces:**
- Produces: `WordRoomLayout.FLOOR_Y = { 1: 0, 2: 2.6 }`、`resolveY(item)` 按 `item.floor` 加基准
- Produces: `items[i].floor: 1|2`（默认 1）
- Produces: `WordRoomData.rooms[id].floor: 1|2`（master/bath = 2）
- Produces: `WordRoomData.floors = [{ id:1,label:'一层' },{ id:2,label:'二层' }]`
- Produces: `views.overview / floor1 / floor2 / master / bath` 的 2F 坐标

- [ ] **Step 1: 扩展 `verify-room3d-data.mjs`（先失败）**

在现有断言后追加：
```js
assert.deepEqual(layout.FLOOR_Y, { 1: 0, 2: 2.6 })
const byId = Object.fromEntries(data.words.map(w => [w.id, w]))
const floorOf = (id) => byId[id].room === 'master' || byId[id].room === 'bath' ? 2 : 1
for (const it of layout.items) {
  assert.equal(it.floor, floorOf(it.wordId), `${it.wordId} floor`)
  if (it.floor === 2) assert.ok(layout.resolveY(it) >= 2.6, `${it.wordId} must resolve above the 2F slab`)
}
assert.equal(data.rooms.master.floor, 2)
assert.equal(data.rooms.bath.floor, 2)
assert.equal(data.rooms.study.floor, 1)
assert.deepEqual([...data.floors.map(f => f.id)], [1, 2])
const dining = layout.items.filter(it => it.wordId === 'dining_table')
assert.equal(dining.length, 1)
assert.ok(dining[0].x >= 2 && dining[0].x <= 6 && dining[0].z >= -5 && dining[0].z <= -1, 'dining table moves to the east wing')
const island = layout.items.find(it => it.wordId === 'kitchen_island')
assert.ok(Math.abs(island.x) < 1.5 && island.z > -3.5 && island.z < -1.5, 'island moves to the old dining area')
```
`resolveY` 的 2F 断言要求台灯 `onTop` 也 ≥2.6；这会先失败。

- [ ] **Step 2: 运行，确认失败**

Run: `node scripts/verify-room3d-data.mjs`
Expected: FAIL（`FLOOR_Y` 未定义 / 落点没有 floor）。

- [ ] **Step 3: 改 `room-layout.js` 的楼层语义**

- 顶部加 `var FLOOR_Y = { 1: 0, 2: 2.6 };`
- `resolveY(item)`：`var base = FLOOR_Y[item.floor || 1];`。显式 `item.y` **保持绝对值**（栏杆 2.65、吊灯 1.95、水槽 0.64 都已经写的是世界高度）；`lift` = `base + lift`；`onTop` = `base + (baseMeta.at||0)+(baseMeta.h||0)`；`at` = `base + meta.at`；其余 = `base`。
- 每个 item 加 `floor: 1`；2F 的 16 个词改成 `floor: 2`（保持 x/z/ry，见 Step 4）。
- `PART_SIZE/HOUSE/PLAN/walls` 不变；`stair` 不变。

- [ ] **Step 4: 搬家具（精确坐标）**

**2F（floor:2，x/z/ry 沿用当前值，只加 floor）**：
- `bed-6e10e8` (4.5,-3.79) / `bedside-table-3f2b80` (3.27,-4.71)、(5.73,-4.71) / `table-lamp-e25998` 两盏 `onTop:'bedside-table-3f2b80'`
- `wardrobe-f3b2f2` (2.38,-3.55) / `chest-of-drawers-cbe3e7` (2.33,-2.5) / `dressing-mirror-7c0871` (2.59,-4.42) / `area-rug-5c56e2` (4.5,-2.4) / `laundry-basket-16ed8e` (3.15,-2.2)
- `bath-fad968` (5.06,0.42) / `shower-enclosure-a50c16` (2.55,2.45) / `toilet-2edbd9` (2.4,1.65) / `vanity-basin-unit-3becd9` (3.6,0.3) / `mirror-cabinet-3cb9fd` (3.6,0.12) / `towel-rail-81254f` (5.4,0.13)
- `column-radiator-18af7e` 新增一处 (5.9,1.5), floor 2（原西墙 3 处留 1F）
- `interior-door-leaf-a02f28` 新增两处 (2,-0.5)、(2,1.5), ry 1.571, floor 2（主卧/浴室门）

**1F 搬迁**：
- `dining-table-7af83a` → (4.0,-3.0, ry 0)
- 4 × `dining-chair-530532` → (3.2,-3.7)、(4.8,-3.7)、(3.2,-2.3)、(4.8,-2.3)
- `sideboard-dd343b` 餐厅那一处 → (4.0,-4.7)；楼梯那一处 → (5.5,0.5)（家庭厅）
- `crockery-set-43bd4b`：岛台 (0,-2.6, onTop kitchen-island)、餐桌 (4,-3, onTop dining-table)、餐边柜 (4,-4.7, onTop sideboard)
- `kitchen-island-47f4c8` → (0,-2.6)；`bar-stool-0de3c8` ×2 → (-0.6,-1.7)、(0.6,-1.7)
- `wool-rug-ab2bd1` 新增 (4.0,1.5) floor1（家庭厅）
- `floor-houseplant-8fad17` 新增 (2.5,2.5) floor1（家庭厅）
- `ceiling-pendant-d21307` 两处 → (0.5,2.5)、(1.5,2.5)，y 1.95（避开平台楼板；`y` 保持绝对）
- `landing-balustrade-run-d4c498` 5 处保持 `y:2.65` 绝对值、`floor:2`（平台栏杆）

- [ ] **Step 5: 改 `room-data.js`**

- `rooms.master.floor=2`、`rooms.bath.floor=2`，其余 `floor:1`。
- `floors = [{id:1,label:'一层',en:'Ground floor'},{id:2,label:'二层',en:'Upper floor'}]`。
- `views`：
```js
overview: { target:[0,2.8,0], radius:26, theta:0.72, phi:0.86, label:'全屋' },
floor1:   { target:[0,0.9,0], radius:18, theta:0.72, phi:0.86, label:'一层' },
floor2:   { target:[4.0,3.5,0], radius:16, theta:0.55, phi:0.86, label:'二层' },
master:   { target:[4.1,3.5,-2.8], radius:9.5, theta:0.60, phi:0.88, label:'主卧' },
bath:     { target:[4.1,3.5,1.5], radius:9.5, theta:0.75, phi:0.88, label:'浴室' },
kitchen/dining/living/stairs/study 目标 y 0.9–1.2（沿用）
```
- `stats` 加 `floors: 2`。

- [ ] **Step 6: 运行数据回归**

Run: `node scripts/verify-room3d-data.mjs`
Expected: `room3d data OK: 55 words / 7 rooms / 2 floors / N placements`。

- [ ] **Step 7: Commit**

```bash
git add entry/src/main/resources/rawfile/room3d/assets/room-layout.js entry/src/main/resources/rawfile/room3d/assets/room-data.js scripts/verify-room3d-data.mjs
git commit -m "feat(room3d): two-storey layout data + east-wing furniture move"
```

---

### Task 2: 二层外壳（楼板/墙/窗/平台/书房屋顶）

**Files:**
- Modify: `entry/src/main/resources/rawfile/room3d/assets/room-shell.js`
- Modify: `tools/open-plan-assets/test/shell-test.html`
- Modify: `scripts/verify-room3d-shell.mjs`

**Interfaces:**
- Produces: `WordRoomShell.build(T, layout) -> { root, floor1, floor2, dims, stats, setFloors(f1,f2), updateForCamera(camera,target) }`
- Produces: `stats = { walls, windows, doors, floors:2, walls2, windows2, slabs }`

- [ ] **Step 1: 扩展 `verify-room3d-shell.mjs`（先失败）**

断言：
```js
assert.equal(attrs.floors, '2', 'shell must expose two floor groups')
assert.ok(Number(attrs.walls2) >= 4, `expected >=4 2F wall runs, got ${attrs.walls2}`)
assert.ok(Number(attrs.windows2) >= 3, `expected >=3 2F windows, got ${attrs.windows2}`)
assert.ok(Number(attrs.slabs) >= 1, 'expected a 2F floor slab')
```
`shell-test.html` 的 `#selftest` 写入 `data-floors/data-walls2/data-windows2/data-slabs`。

- [ ] **Step 2: 运行，确认失败**

Run: `node scripts/verify-room3d-shell.mjs`
Expected: FAIL（没有 `data-floors`）。

- [ ] **Step 3: 改 `room-shell.js` 的楼层分组**

- `build()` 创建 `floor1`/`floor2` 两个 Group，1F 现有地板/墙挂 `floor1`。
- 2F 楼板：x2..6,z-5..3 + x-1..2,z-1..2（走廊/平台），厚 0.18，顶 y2.6；楼梯井 x-1..2,z2..4 留空；用 `boxMesh` 拼 3–4 块。
- 平台：在 x-0.5..1.5,z1.05..1.95 铺 3 块 1m 橡木面（y2.6），下面有楼板；栏杆仍由 Task 1 的 item 摆放。
- 书房屋顶：x2..6,z3..5 一块 0.12 厚平屋顶，顶 y2.6。
- 2F 墙体（高 2.6，从 y2.6 到 y5.2）：
  - 北墙 `(2,-5)→(6,-5)`：窗 `from 0..1`、`from 2..4`（主卧）。
  - 东墙 `(6,-5)→(6,3)`：窗 `from 1..3`（主卧）、`from 6..7`（浴室）。
  - 南墙 `(2,3)→(6,3)`：无洞（落在书屋屋顶上）。
  - 西墙 `(2,-5)→(2,3)`：门洞 `from 4.5..5.5`（主卧）、`from 6.5..7.5`（浴室）；其余实体。
- 1F 东翼吊顶：2F 楼板底面自然形成，不另加。
- `setFloors(f1,f2)` 切换两组；`updateForCamera` 记录带 `floor`，只对当前可见楼层剔除；1F/2F 外侧面按各自相机隐藏。
- `stats` 填 `floors/walls2/windows2/slabs`。

- [ ] **Step 4: 更新 `shell-test.html`**

加 `data-floors="2"`、`data-walls2`、`data-windows2`、`data-slabs`；相机放到 (14,12,16) 看两层。

- [ ] **Step 5: 运行，确认通过**

Run: `node scripts/verify-room3d-shell.mjs`
Expected: PASS；`/tmp/room3d-shell.png` 能看到二层楼板、东翼二层墙、官方平台、书屋屋顶。

- [ ] **Step 6: Commit**

```bash
git add entry/src/main/resources/rawfile/room3d/assets/room-shell.js tools/open-plan-assets/test/shell-test.html scripts/verify-room3d-shell.mjs
git commit -m "feat(room3d): east-wing second-floor shell + official landing"
```

---

### Task 3: 场景/应用层楼层切换

**Files:**
- Modify: `entry/src/main/resources/rawfile/room3d/assets/room-scene.js`
- Modify: `entry/src/main/resources/rawfile/room3d/assets/room-app.js`
- Modify: `entry/src/main/resources/rawfile/room3d/index.html`
- Modify: `scripts/verify-room3d-scene.mjs`

**Interfaces:**
- Produces: `scene.setFloors(f1,f2)`、`scene.applyView(id)`、`scene.stats().floors`
- Produces: `WordRoomApp.setFloor('all'|'1'|'2')`、`setRoom(id)` 自动选楼层
- `WordRoomScene.create` 接收 `layout.FLOOR_Y` / `items.floor`

- [ ] **Step 1: 扩展 `verify-room3d-scene.mjs`（先失败）**

断言 `#selftest` 增加：
```html
data-floors="2" data-floor="2"
```
- 主跑 `?selftest=1&nofirst=1&view=master&pick=bed`：`data-floor=2`、`sceneEyebrow=主卧`、`wordEnglish=bed`、`draws<=120`。
- 第二跑 `?selftest=1&nofirst=1&view=kitchen`：`data-floor=1`、`sceneEyebrow=厨房`。
- 第三跑 `?selftest=1&nofirst=1&view=overview`：`data-floor=all`、`draws<=120`。
- 缺失模型测试保留。
- 截图 `/tmp/room3d-overview.png`（全屋）、`/tmp/room3d-floor1.png`（一层）、`/tmp/room3d-floor2.png`（二层）、`/tmp/room3d-master.png`（主卧）。

- [ ] **Step 2: 运行，确认失败**

Run: `node scripts/verify-room3d-scene.mjs`
Expected: FAIL（没有楼层字段 / 主卧还在 1F）。

- [ ] **Step 3: 改 `room-scene.js`**

- 创建 `floorGroups = {1:new T.Group(),2:new T.Group()}`，加到 scene；`floor1Group.add(shell.floor1)`、`floor2Group.add(shell.floor2)`。
- `placePart` 把 mesh/instanced 加到 `floorGroups[entries[0].floor||1]`。
- `buildStair()` 放 1F；2F 平台楼板/栏杆在 shell。
- `setFloors(f1,f2)` 切换 group + `shell.setFloors`；`updateForCamera(camera, target, floor)` 只剔除当前可见楼层。
- `pickables` 的 entry 带 `floor`；`pickAt` 跳过不可见楼层（`pickables[i].object.visible` 已够，但 InstancedMesh 的父 group 隐藏时 raycaster 仍可能命中？用 `object.parent.visible` 检查）。
- `stats()` 加 `floors: 2`、`floor: current`。
- `applyView(id)`：`overview` 两层可见；`floor1/floor2` 只显示一层；房间视图按 `DATA.rooms[id].floor` 选层。
- `focusWord` 目标用 2F 的 anchor y（≥2.6）。

- [ ] **Step 4: 改 `room-app.js` 楼层开关**

- `state.floor = 'all'|'1'|'2'`；`setFloor(f)` 调 `scene.setFloors(f!=='2', f!=='1')` + `scene.applyView(f==='all'?'overview':('floor'+f))`。
- `setRoom(roomId)`：`overview` → floor all；房间 → `DATA.rooms[roomId].floor`；调 `setFloor`。
- 顶部加 `#floorTabs`（全屋/一层/二层），样式复用 `room.css` 里已有的 `.floor-switch/.floor-btn`；`syncFloorButtons`。
- `wordsInRoom` 按 `state.floor` 过滤（一层/二层）。
- `WordRoomApp.setFloor` + `setRoom` 自动切层；selftest 写 `data-floors=2`、`data-floor=state.floor`。
- 楼层按钮不影响课程/回执。

- [ ] **Step 5: 改 `index.html`**

在 `#roomTabs` 前加：
```html
<div class="floor-switch" id="floorTabs" role="group" aria-label="楼层">
  <button class="floor-btn is-active" data-floor="all">全屋</button>
  <button class="floor-btn" data-floor="1">一层</button>
  <button class="floor-btn" data-floor="2">二层</button>
</div>
```
标题/统计文案：「12m × 10m · 两层 · 55 个单词」。

- [ ] **Step 6: 运行自检 + 截图**

Run: `node scripts/verify-room3d-scene.mjs`
Expected: PASS；四张截图里，全屋能看到两层，二层能看到主卧/浴室，一层能看到厨房/客厅/餐厅/书房。

- [ ] **Step 7: 手工回归**

`?view=master` → 主卧；`?view=kitchen` → 厨房；`?pick=bed` → 单词卡 bed；切「二层」→ 只显示 2F；切「一层」→ 只显示 1F；全屋 → 两层。

- [ ] **Step 8: Commit**

```bash
git add entry/src/main/resources/rawfile/room3d scripts/verify-room3d-scene.mjs
git commit -m "feat(room3d): two-storey floor switch + 2F cameras"
```

---

### Task 4: 原生楼层文案 + 数据交叉校验

**Files:**
- Modify: `entry/src/main/ets/config/BuiltinTools.ets`（room_english 描述补楼层）
- Modify: `entry/src/main/ets/models/AssistantModels.ets`（英语老师提示词补「主卧/浴室在二层」）
- Modify: `entry/src/main/ets/components/room/RoomEnglishCard.ets`（无接口改动；确认 `focusRoom` 仍返回 master/bath）
- Modify: `scripts/verify-room3d-data.mjs`（原生交叉检查）

- [ ] **Step 1: 扩展 `verify-room3d-data.mjs`（先失败）**

```js
assert.match(roomBlock, /主卧\/浴室在二层|主卧和浴室在二层/)
assert.match(assistantSource, /主卧\/浴室在二层|主卧和浴室在二层/)
```
- [ ] **Step 2: 运行，确认失败**

Run: `node scripts/verify-room3d-data.mjs`
Expected: FAIL（文案没有楼层）。

- [ ] **Step 3: 改文案**

- `BuiltinTools` 的 `room_english` func 描述：在末尾加 “The master bedroom and bathroom are on the second floor; the other rooms are on the ground floor. Pass focus master/bath to open the upper floor.”
- `AssistantModels` 的英语教学策略 room_english 那段：加 “主卧/浴室在二层，focus 传 master/bath 会自动切到二层；其余房间在一层。”
- 不动 `ROOM_OBJECT_IDS`/focus enum/55 词。

- [ ] **Step 4: 运行数据回归**

Run: `node scripts/verify-room3d-data.mjs`
Expected: PASS。

- [ ] **Step 5: Commit**

```bash
git add entry/src/main/ets/config/BuiltinTools.ets entry/src/main/ets/models/AssistantModels.ets scripts/verify-room3d-data.mjs
git commit -m "feat(room_english): document the two-storey focus mapping"
```

---

### Task 5: 文档/署名/最终构建

**Files:**
- Modify: `docs/superpowers/specs/2026-11-22-open-plan-two-storey-design.md`（状态改 approved）
- Modify: `CLAUDE.md` / `.claude/rules/teaching-architecture.md`（room_english 行补「东翼二层」）
- Modify: `CHANGELOG.md`
- Modify: `entry/src/main/resources/rawfile/room3d/credits.txt`（布局自有声明补二层）

- [ ] **Step 1: 文档**

- CLAUDE.md room_english 行：「东翼二层（主卧/浴室）+ 官方 3 块楼板平台，一层厨房/餐厅/客厅/楼梯/书房」。
- teaching-architecture 同上。
- CHANGELOG 新增 `### room_english: 东翼二层`。
- credits 的 Room composition 句加 “two-storey east wing (master bedroom + bathroom) and the official stair landing”。

- [ ] **Step 2: 最终回归**

Run:
```bash
node scripts/verify-room3d-assets.mjs
node scripts/verify-room3d-data.mjs
node scripts/verify-room3d-shell.mjs
node scripts/verify-room3d-scene.mjs
.superpowers/harness/run-test.sh entry/src/ohosTest/ets/test/utils/RoomEnglishValidation.test.ets entry/src/main/ets/utils/RoomEnglishValidation.ets
DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk /Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw assembleHap --mode module -p product=default -p buildMode=debug
```
Expected: 四个 node 脚本 PASS；hypium 30/30；HAP BUILD SUCCESSFUL。

- [ ] **Step 3: Commit**

```bash
git add CLAUDE.md .claude/rules/teaching-architecture.md CHANGELOG.md docs/superpowers/specs/2026-11-22-open-plan-two-storey-design.md entry/src/main/resources/rawfile/room3d/credits.txt
git commit -m "docs(room3d): two-storey layout notes + credits"
```

---

## Self-Review Notes

- **Spec coverage:** §2 program → Task 1；§3 shell/cameras → Task 2/3；§4 native → Task 4；§5 acceptance → Task 5；§6 risks → Task 2/3 tests/screenshots.
- **Interface consistency:** `floor` field, `FLOOR_Y`, `resolveY`, `setFloors`, `setFloor`, `stats.floors` used consistently in Tasks 1–4.
- **Review Focus tests:** floor visibility → Task 3 Step 1/3; stair landing → Task 2 Step 3/5; cutaway → Task 3 Step 6; master/bath focus → Task 3 Step 1/4 + Task 4; onTop 2F → Task 1 Step 1.
