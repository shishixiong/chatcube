# 暖阳农场 3D 英语探索（cozy_farm_english）Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 新增 `cozy_farm_english` 讲解型工具——把 polyfork Cozy Farm kit 的官方 617 位布局、60 个低模部件做成离线 3D 农场英语探索卡（55 个可点单词），给小星老师与小星英语老师使用。

**Architecture:** 构建期管线（Python + node）从 kit zip 取 GLB 与 `scene.glb`，剥离动画/法线后 base64 打包进 `rawfile/cozyfarm3d/`；ArkWeb 页面用 three r128 解析 GLB、按布局实例化、射线拾取实体；ArkTS 侧新增 `CozyFarmEnglishCard`（镜像 `AirportEnglishCard`）+ 参数预校验 + 工具注册/接线。

**Tech Stack:** Python 3（zipfile/struct）、node 18 + three@0.128.0（仅构建期校验）、three.js r128（运行时，rawfile 内置）、ArkTS / ArkUI（API 23）、ArkWeb、@ohos/hypium。

**Spec:** `docs/superpowers/specs/2026-11-20-cozy-farm-english-design.md`

## Global Constraints

- three.js 固定 **r128**；材质用 `MeshPhongMaterial({ vertexColors: true, flatShading: true, shininess: 0, specular: 0 })`（r128 Lambert 不支持 flatShading）。
- 模型/布局/代码全部离线，不使用 `resource://` 的 XHR；GLB 走 base64 `<script>` + `GLTFLoader.parse`。
- **只从 `scene.glb` 推导布局**；不读、不转、不内嵌 `LAYOUT.json`，不调用 `/api/kits/{id}/layout`。
- polyfork key 只从环境变量 `POLYFORK_API_KEY` 读取；**任何文件都不得包含 key 值**。
- 场景 = 官方 617 个 placement（允许 `placement-fixes.json` 登记微调，≤20 条），60 个部件，5 个分区：`overview / farmhouse_zone / barn_zone / field_zone / garden_zone`。
- 55 个可点单词 = 60 部件 − 5 种地面砖（`stone-path-tile` / `tilled-soil-tile` / `dirt-ground-tile` / `plank-walkway-tile` / `grass-ground-tile`）。
- 工具参数：`skill_key` 固定 `english_vocab`；`words` ≤8、去重、必须命中 55 词白名单；`focus` 5 枚举。
- 讲解型**不授星**；TTS 语速 0.8，先中文后英文。
- base64 模型总量目标 ≤10MB（实测预期 ~9.5MB）。
- ArkTS 严格模式：`Record<string, V>` 字面量键必须加引号；`ForEach` 回调体不能声明 `const`；不能用解构。

## Review Focus

1. **跨工具单词**：孩子/老师传了阳光农场有、暖阳农场没有的词（如 `horse`、`rooster`）→ 必须返回 `validation_failed` + 合法 id 提示，绝不能静默忽略。
2. **点到非单词实体**：地面砖、`island`、装饰节点 → 射线拾取必须返回 null，不弹空的单词卡。
3. **模型加载失败**：某个 `models/<part>.js` 缺失/解析失败 → 页面必须走 `onError` 显示重试面板，不能白屏或半场景。
4. **动画剥离后的蒙皮模型**：动物以绑定姿势渲染，不能被 InstancedMesh 路径吞掉（点击仍然要命中）。
5. **中途关闭 sheet**：孩子点开词后直接下拉关闭 → 回执必须带已点开的词（`completed = explored_count > 0`），不能让老师收不到结果。

---

### Task 1: 资产管线——取 kit、剥 GLB、校验

**Files:**
- Create: `tools/cozy-farm-assets/README.md`
- Create: `tools/cozy-farm-assets/fetch_kit.py`
- Create: `tools/cozy-farm-assets/strip_glb.py`
- Create: `tools/cozy-farm-assets/verify_glb.mjs`
- Create: `tools/cozy-farm-assets/package.json`
- Create: `tools/cozy-farm-assets/.gitignore`（内容 `raw/`、`node_modules/`）
- Create: `tools/cozy-farm-assets/word-parts.json`

**Interfaces:**
- Produces: `tools/cozy-farm-assets/raw/kit/`（60 个 `<part>.glb`、`scene.glb`、`kit.json`、`parts-api.json`）、`raw/stripped/<part>.glb`。
- Produces: `word-parts.json` 条目形态 `{ "wordId": "beehive", "part": "beehive", "category": "places", "zone": "garden_zone", "word": "beehive", "phonetic": "/ˈbiːhaɪv/", "zh": "蜂箱", "kidDefinition": "蜜蜂住的小木箱", "example": "Bees live in the beehive." }`，共 60 条（5 个地面砖条目 `wordId: ""`）。

- [ ] **Step 1: 写 `word-parts.json`（60 条）**

按 spec §6 的 55 词 + 5 个地面砖。地面砖条目 `wordId: ""`、`zone: "overview"`、其余文本字段留空。5 个地面砖：`stone-path-tile`、`tilled-soil-tile`、`dirt-ground-tile`、`plank-walkway-tile`、`grass-ground-tile`。

- [ ] **Step 2: 写 `fetch_kit.py` 并验证缺 key 时失败**

`fetch_kit.py` 行为：读 `POLYFORK_API_KEY`，缺失则 `SystemExit('POLYFORK_API_KEY is required ...')`；`GET https://polyfork.dev/dl/kit-cozy-farm-cc979f.zip`（`Authorization: Bearer <key>`，5 次重试，超时 180s）写入 `raw/kit.zip`；校验 zip 内 `.glb` 数 == 60 且含 `scene.glb` / `kit.json`；解压到 `raw/kit/`；再匿名 `GET https://polyfork.dev/api/assets?kit=cozy-farm-cc979f&per_page=100` 写 `raw/kit/parts-api.json`；打印 `KIT OK 60 parts`。

Run: `python3 tools/cozy-farm-assets/fetch_kit.py`
Expected: 非零退出并提示缺 `POLYFORK_API_KEY`

Run: `POLYFORK_API_KEY=<provided-by-owner> python3 tools/cozy-farm-assets/fetch_kit.py`
Expected: `KIT OK 60 parts`；`ls tools/cozy-farm-assets/raw/kit/*.glb | wc -l` 输出 `61`

- [ ] **Step 3: 写 `strip_glb.py` 并验证**

算法（签名与测试都不能替你决定）：
1. 解析 GLB：12 字节头 + JSON chunk + BIN chunk。
2. 从 `animations` 收集其 sampler `input`/`output` 引用的 accessor 索引；从每个 `meshes[].primitives[].attributes` 删除 `NORMAL`；删除 `animations` 键。
3. 重建 `accessors` / `bufferViews`：保留仍被引用（mesh attributes / indices / `skins[].inverseBindMatrices`）的 accessor，按原顺序重排，重写 `bufferView` 偏移，把保留的 bufferView 数据按 4 字节对齐拼接成新 BIN。
4. 重写 GLB 头长度与 JSON chunk 填充（空格对齐 4 字节）。断言：每个输出文件解析后 `animations` 不存在，无 `NORMAL` attribute，`skins` 仍在。

Run: `python3 tools/cozy-farm-assets/strip_glb.py`
Expected: 每个文件打印 `name  before → after KB`；末行 `STRIP OK total 6.0–7.5 MB`

- [ ] **Step 4: 写 `verify_glb.mjs` + `package.json`，跑通**

`package.json` 依赖 `three@0.128.0`；安装：`npm --prefix tools/cozy-farm-assets install three@0.128.0`。`verify_glb.mjs` 对 `raw/stripped/*.glb` 逐个 `new GLTFLoader().parse()`，断言 mesh 数 ≥1、三角形数 >0、`gltf.animations.length === 0`；任一项失败退出 1；全部通过打印 `VERIFY OK 60 models`。

Run: `node tools/cozy-farm-assets/verify_glb.mjs`
Expected: `VERIFY OK 60 models`

- [ ] **Step 5: 写 README（不含 key 值）**

README 写明：用途、`POLYFORK_API_KEY` 环境变量、四条命令顺序、授权说明（CC BY 4.0、布局来自 whole-kit scene、不内嵌 LAYOUT.json）、`raw/` 不入库。

- [ ] **Step 6: 提交**

```bash
git add tools/cozy-farm-assets
git commit -m "feat(cozy-farm): asset pipeline (fetch/strip/verify)"
```

---

### Task 2: 从 scene.glb 推导官方布局

**Files:**
- Create: `tools/cozy-farm-assets/build_layout.py`
- Create: `tools/cozy-farm-assets/placement-fixes.json`（内容 `[]`）
- Create: `tools/cozy-farm-assets/test/layout.test.mjs`
- Output: `entry/src/main/resources/rawfile/cozyfarm3d/assets/cozy-layout.js`

**Interfaces:**
- Produces: `window.COZY_FARM_LAYOUT = [{ p: string, x: number, y: number, z: number, ry?: number, rx?: number, rz?: number, s?: number }, ...]`，617 条。
- Produces: `placedCount` / `distinctParts` 打印，供 Task 5 断言。

- [ ] **Step 1: 写 node 断言测试（先失败）**

`test/layout.test.mjs` 用 `vm` 加载生成的 `cozy-layout.js`，断言：`length === 617`；`new Set(p).size === 60`；每条 `p` 都在 `word-parts.json` 的 part 集合里；bbox `x ∈ [-30, 26]`、`z ∈ [-22, 17]`；文件里不含字符串 `LAYOUT`。

Run: `node tools/cozy-farm-assets/test/layout.test.mjs`
Expected: FAIL（文件不存在）

- [ ] **Step 2: 写 `build_layout.py`**

读 `raw/kit/scene.glb` JSON chunk；取 `scenes[0].nodes[0]`（名 `kit-composition`）；遍历其**直接子节点**，`name` 命中 `kit.json.classes` 的 60 个 part 时产出一条；从节点 `matrix`（column-major 4×4）分解平移、旋转（Y 轴主旋转 + 必要的 X/Z）、缩放，`ry/rx/rz` 转成**度**并保留 1 位小数；`s` 仅在 ≠1 时输出。叠加 `placement-fixes.json`（`{index, dx, dy, dz, dry, ds}`，最多 20 条），越界/超限直接 fail。输出 `cozy-layout.js`：

```js
window.COZY_FARM_LAYOUT = [{"p":"stone-path-tile","x":-25,"y":0,"z":-4,"ry":0}, ...];
```

断言：617 条、60 个 distinct part、无 `_terrain`、无 `LAYOUT.json` 读取。

- [ ] **Step 3: 跑测试与脚本**

Run: `python3 tools/cozy-farm-assets/build_layout.py && node tools/cozy-farm-assets/test/layout.test.mjs`
Expected: `LAYOUT OK 617 placements / 60 parts` + 测试 PASS

- [ ] **Step 4: 提交**

```bash
git add tools/cozy-farm-assets entry/src/main/resources/rawfile/cozyfarm3d/assets/cozy-layout.js
git commit -m "feat(cozy-farm): derive 617-placement layout from scene.glb"
```

---

### Task 3: 打包模型（base64 + manifest + credits）

**Files:**
- Create: `tools/cozy-farm-assets/pack.py`
- Create: `tools/cozy-farm-assets/test/pack.test.mjs`
- Output: `entry/src/main/resources/rawfile/cozyfarm3d/assets/models/<part>.js`
- Output: `entry/src/main/resources/rawfile/cozyfarm3d/assets/models-manifest.js`
- Output: `entry/src/main/resources/rawfile/cozyfarm3d/credits.txt`

**Interfaces:**
- Produces: `window.COZY_FARM_MODELS[part] = '<base64>'`（每个文件一个 part）。
- Produces: `window.CozyFarmModelManifest = [{ id: string, file: string, triangles: number }, ...]`，60 条。
- Produces: `credits.txt`，首三行与 spec §9 完全一致。

- [ ] **Step 1: 写 `pack.test.mjs`（先失败）**

用 `vm` 加载 `models-manifest.js`，断言 60 条、id 唯一、`file` 全部存在；读取每个模型文件断言含 `window.COZY_FARM_MODELS[`；统计 base64 总长断言 `9.0e6 ≤ total ≤ 10.5e6`；`credits.txt` 断言含 `CC BY 4.0`、`scene.glb`、`LAYOUT.json is not used` 且行数 ≥ 60。

Run: `node tools/cozy-farm-assets/test/pack.test.mjs`
Expected: FAIL

- [ ] **Step 2: 写 `pack.py`**

读 `raw/stripped/*.glb` + `raw/kit/parts-api.json`（asset 页 URL）；缺失任一 part 模型直接失败（不替代）。写 `models/<part>.js`、`models-manifest.js`、`credits.txt`（逐 asset 一行 `Title by Polyfork (url), CC BY 4.0`）。每个 GLB 的三角形数从 JSON chunk 计算。

- [ ] **Step 3: 运行并验证**

Run: `python3 tools/cozy-farm-assets/pack.py && node tools/cozy-farm-assets/test/pack.test.mjs`
Expected: `PACK OK 60 models` + 测试 PASS

- [ ] **Step 4: 提交**

```bash
git add tools/cozy-farm-assets entry/src/main/resources/rawfile/cozyfarm3d
git commit -m "feat(cozy-farm): pack 60 models to base64 + credits"
```

---

### Task 4: 单词数据（55 词）

**Files:**
- Create: `tools/cozy-farm-assets/build_data.py`（`word-parts.json` 是唯一词源，避免手写两份漂移）
- Output: `entry/src/main/resources/rawfile/cozyfarm3d/assets/cozy-data.js`
- Create: `tools/cozy-farm-assets/test/data.test.mjs`

**Interfaces:**
- Produces: `window.CozyFarmData = { objects: WordEntry[], categories: Category[], zones: Zone[], views: Record<string, View> }`
  - `WordEntry = { id, part, word, phonetic, zh, kidDefinition, example, category, zone }`
  - `Category = { id, label, color, icon }`，id ∈ `places|animals|crops|machines|nature|people`
  - `Zone = { id, label, en, icon, hint }`（5 个）
  - `View = { target: [x, y, z], radius: number, theta: number, phi: number, focus: string[] }`
- Produces: `objectCount = 55`。

- [ ] **Step 1: 写 `data.test.mjs`（先失败）**

断言：`objects.length === 55`；id/word 唯一；每条 `part` 在 60 个部件内且**不含 5 个地面砖**；`category` 在 6 类内；`zone` 在 5 区内；`phonetic` 以 `/` 开头结尾；`example` 非空且 ≤60 字符；`kidDefinition` ≤20 个字符；`views` 5 个键；每个 `views[k].focus` 里的 id 都属于 `objects`。

Run: `node tools/cozy-farm-assets/test/data.test.mjs`
Expected: FAIL

- [ ] **Step 2: 写 `build_data.py` 并生成 `cozy-data.js`**

从 `word-parts.json` 中 `wordId != ""` 的 55 条生成 `objects`；`categories` / `zones` / `views` 是脚本里的常量表（值见下）。分区归属按 spec §5.2（`fence/gate/signpost/farmer/动物` 用 `overview`）。`views` 相机参数：

| key | target | radius | theta | phi |
|---|---|---|---|---|
| overview | [0, 2, -2] | 55 | 0.85 | 0.95 |
| farmhouse_zone | [-17, 2, -8] | 18 | 0.70 | 0.95 |
| barn_zone | [14, 2, -11] | 18 | 0.75 | 0.92 |
| field_zone | [-3, 1, 2] | 22 | 0.85 | 0.95 |
| garden_zone | [18, 2, 8] | 18 | 0.70 | 0.98 |

- [ ] **Step 3: 生成并跑测试**

Run: `python3 tools/cozy-farm-assets/build_data.py && node tools/cozy-farm-assets/test/data.test.mjs`
Expected: PASS `DATA OK 55 words / 5 zones`

- [ ] **Step 4: 提交**

```bash
git add tools/cozy-farm-assets/build_data.py tools/cozy-farm-assets/test/data.test.mjs entry/src/main/resources/rawfile/cozyfarm3d/assets/cozy-data.js
git commit -m "feat(cozy-farm): 55-word catalog + 5 zone views"
```

---

### Task 5: 3D 场景渲染层

**Files:**
- Create: `entry/src/main/resources/rawfile/cozyfarm3d/assets/cozy-model.js`（纯函数）
- Create: `entry/src/main/resources/rawfile/cozyfarm3d/assets/cozy-scene.js`
- Create: `entry/src/main/resources/rawfile/cozyfarm3d/vendor/three.min.js`（从 `airport3d/assets/vendor/` 复制）
- Create: `entry/src/main/resources/rawfile/cozyfarm3d/vendor/GLTFLoader.js`（从 `airport3d/assets/vendor/` 复制）
- Create: `tools/cozy-farm-assets/test/scene-model.test.mjs`

**Interfaces:**
- Produces: `window.CozyFarmModel.buildInstancingPlan(layout, skinnedParts)` → `{ instanced: [{ part, placements }], cloned: [{ part, placements }] }`；skinnedParts 默认 8 个：`cow, pig, sheep, goat, chicken, duck, farm-dog, farmer`。
- Produces: `window.CozyFarmModel.wordIdForPart(data, part)` → `string | null`。
- Produces: `window.CozyFarmModel.resolveView(data, key)` → `View`（未知 key 回 `overview`）。
- Produces: `window.CozyFarmScene.create(opts)` where `opts = { canvas, data, layout, manifest, onProgress(done,total), onReady(), onError(reason), onPick(wordId, partKey) }` → `{ setView(key), select(wordId), setLabels(on), focusOnWord(wordId), dispose() }`。

- [ ] **Step 1: 写 `scene-model.test.mjs`（先失败）**

用 `vm` 加载 `cozy-model.js` + 真实 `cozy-layout.js` + `cozy-data.js`，断言：`buildInstancingPlan` 的 instanced+cloned placement 总数 === 617；`cloned` 只含 8 个 skinned part；每个 word 都有唯一 part；`wordIdForPart` 对地面砖返回 `null`；`resolveView('barn_zone')` 返回该 zone 的 View。

Run: `node tools/cozy-farm-assets/test/scene-model.test.mjs`
Expected: FAIL

- [ ] **Step 2: 实现 `cozy-model.js`**

带 `if (typeof module !== 'undefined') module.exports = {...}` 守卫，浏览器里挂 `window.CozyFarmModel`。

- [ ] **Step 3: 跑纯函数测试**

Run: `node tools/cozy-farm-assets/test/scene-model.test.mjs`
Expected: PASS

- [ ] **Step 4: 实现 `cozy-scene.js`**

要点（签名与测试没定的部分）：
- 动态 `<script>` 加载 `models/<part>.js`，并发 6；`GLTFLoader.parse(base64ToArrayBuffer(...))`。
- 材质：每个 mesh 换 `MeshPhongMaterial({ vertexColors: true, flatShading: true, shininess: 0, specular: 0 })`；蒙皮 mesh 设 `material.skinning = true`。
- 静态部件：合并子 mesh 为单几何 → `InstancedMesh(geo, mat, n)`，逐 placement 设矩阵。
- 克隆部件：`root.clone(true)`（蒙皮需 `THREE.SkeletonUtils.clone` 等价实现；r128 无该模块，改为对每个 placement `loader.parse` 一次缓存 `Geometry` 后重新创建 SkinnedMesh + Skeleton，或直接每个 placement 保留独立 `parse` 结果）。
- 环境动画：`windpump-tower` 节点 `fan-wheel` 绕 Z 转 0.6 rad/s；`chicken`/`farm-duck` 整组 `rotation.x = sin(t*2+phase)*0.06`；`lantern` 整组 `rotation.z = sin(t*1.5+phase)*0.04`。
- 拾取：`Raycaster` 从屏幕坐标发射；InstancedMesh 用 `intersection.instanceId`；克隆体用 `object.userData.part`。命中非单词 part → `onPick(null, part)`。
- 镜头：`setView` / `focusOnWord` 用 `theta/phi/radius/target` 球坐标插值（500ms ease-out），`select(id)` = `focusOnWord` + 卡片回调。
- 标签：DOM 层，55 个词各取离镜头最近的 placement 投影。
- 任何模型加载/解析失败 → `onError('...')`，不要吞。

- [ ] **Step 5: 语法与冒烟校验**

Run: `node --check entry/src/main/resources/rawfile/cozyfarm3d/assets/cozy-scene.js`
Expected: 无输出（语法通过）

- [ ] **Step 6: 提交**

```bash
git add entry/src/main/resources/rawfile/cozyfarm3d/assets/cozy-model.js entry/src/main/resources/rawfile/cozyfarm3d/assets/cozy-scene.js entry/src/main/resources/rawfile/cozyfarm3d/vendor tools/cozy-farm-assets/test/scene-model.test.mjs
git commit -m "feat(cozy-farm): three.js scene renderer over official layout"
```

---

### Task 6: Web 页面外壳、单词卡、词汇表、已收集与回执

**Files:**
- Create: `entry/src/main/resources/rawfile/cozyfarm3d/index.html`
- Create: `entry/src/main/resources/rawfile/cozyfarm3d/assets/cozy.css`
- Create: `entry/src/main/resources/rawfile/cozyfarm3d/assets/cozy-panel.css`
- Create: `entry/src/main/resources/rawfile/cozyfarm3d/assets/cozy-host.css`
- Create: `entry/src/main/resources/rawfile/cozyfarm3d/assets/cozy-app.js`
- Create: `tools/cozy-farm-assets/test/app-contract.test.mjs`

**Interfaces:**
- Consumes: `CozyFarmScene.create` / `CozyFarmData` / `COZY_FARM_LAYOUT` / `CozyFarmModelManifest` / `COZY_FARM_MODELS`。
- Produces: `window.CozyFarmApp = { setHostMode(on), setView(key), select(wordId), setLabels(on), openVocab(), discoveredIds(), sessionIds() }`。
- Produces: 桥接调用 `window.CozyFarmNativeBridge.{speak(text, zh), stopSpeak(), onReady(), onError(reason), onSelect(id, word), onProgress(idsJson)}`（全部返回真值判断）。
- Produces: `localStorage['cozyfarm.discovered.v1']` = `string[]`。

- [ ] **Step 1: 写 `app-contract.test.mjs`（先失败）**

用 `vm` + 假 `window`/`document`/`localStorage` 加载 `cozy-app.js` 的纯函数部分（把 `serializeDiscovered` / `parseDiscovered` 抽成可导出函数），断言：`, ` 分隔 JSON 合法；去重；非法 JSON 返回 `[]`；`CozyFarmApp` 五个方法名存在；页面 HTML 含 `cozy-app.js`、`cozy-scene.js`、`cozy-data.js`、`cozy-layout.js`、`models-manifest.js`。

Run: `node tools/cozy-farm-assets/test/app-contract.test.mjs`
Expected: FAIL

- [ ] **Step 2: 写 `index.html` 与样式**

结构照 `farm3d/index.html` 的骨架（顶栏 → 舞台 → 分区 tabs → 词汇表抽屉 → 单词卡 → 加载屏），品牌文案「暖阳农场 Cozy Farm」，meta `#FFF8E7`。不引入 farm 的 night/rain 按钮。页脚加 CC BY 署名行（照 `airport3d/index.html:149-150`）：

```html
<p class="credits">3D 模型来自 <a href="https://polyfork.dev/kit/cozy-farm-cc979f">Polyfork Cozy Farm Kit</a>，CC BY 4.0；布局取自其整场场景，变体参数未复现。</p>
```

- [ ] **Step 3: 实现 `cozy-app.js`**

要点：启动序列（加载 manifest → `CozyFarmScene.create` → `onReady` → `bridge.onReady()`）；点实体 → 打开单词卡 → `bridge.speak(word, zh)` → 首次点开写 discovered + `bridge.onProgress(JSON.stringify(ids))` + `bridge.onSelect(id, word)`；词汇表按 6 类分组；`我学会了` 不在 Web 里——回执按钮在 ArkTS 头部（与 airport 一致）。加载失败走错误面板 + 重试按钮；支持 `?failtest=1` 注入首个模型加载失败（照 airport），用于验证 Review Focus 3。

- [ ] **Step 4: 跑契约测试 + 语法检查**

Run: `node tools/cozy-farm-assets/test/app-contract.test.mjs && node --check entry/src/main/resources/rawfile/cozyfarm3d/assets/cozy-app.js`
Expected: PASS

- [ ] **Step 5: 提交**

```bash
git add entry/src/main/resources/rawfile/cozyfarm3d tools/cozy-farm-assets/test/app-contract.test.mjs
git commit -m "feat(cozy-farm): web shell, word cards, vocab, discovery bridge"
```

---

### Task 7: ArkTS 参数预校验 + hypium 用例

**Files:**
- Create: `entry/src/main/ets/utils/CozyFarmEnglishValidation.ets`
- Create: `entry/src/ohosTest/ets/test/utils/CozyFarmEnglishValidation.test.ets`

**Interfaces:**
- Produces: `COZY_FARM_WORD_IDS: string[]`（55）、`COZY_FARM_FOCUS_IDS: string[]`（5）。
- Produces: `CozyFarmEnglishValidationResult = { ok: boolean, error: string, focus: string, words: string[] }`。
- Produces: `validateCozyFarmEnglishArgs(args: string): CozyFarmEnglishValidationResult`。
- Produces: `resolveCozyFarmEnglishView(focus: string): string`。

- [ ] **Step 1: 写测试（先失败）**

用例照 `AirportEnglishValidation.test.ets`，并额外覆盖 Review Focus 1/2：
- 最小合法参数；`focus:'all'` → `overview`；非法 focus；
- 去重；>8 词拒绝；未知 id（**用阳光农场独有的 `horse`**）拒绝且错误文本包含 `horse`；
- 非对象 JSON（`null`/`[]`/`123`）拒绝；`skill_key` trim 后通过、换成 `math_counting` 拒绝；
- 55 个 id 唯一；
- `resolveCozyFarmEnglishView` 5 个 key + 未知/空串回 `overview`。

Run: `.superpowers/harness/run-test.sh entry/src/ohosTest/ets/test/utils/CozyFarmEnglishValidation.test.ets entry/src/main/ets/utils/CozyFarmEnglishValidation.ets`
Expected: FAIL（模块不存在）

- [ ] **Step 2: 实现 `CozyFarmEnglishValidation.ets`**

照抄 airport 结构，替换：55 个 id、5 个 focus、错误文案 `cozy_farm_english ...`、`COZY_FARM_FOCUS_IDS` 导出。ArkTS 严格模式：`Record<string, Object>` 访问用 `parsed['focus']`。

- [ ] **Step 3: 跑测试**

Run: 同 Step 1 命令
Expected: 全部 PASS

- [ ] **Step 4: 提交**

```bash
git add entry/src/main/ets/utils/CozyFarmEnglishValidation.ets entry/src/ohosTest/ets/test/utils/CozyFarmEnglishValidation.test.ets
git commit -m "feat(cozy-farm): argument validation + hypium tests"
```

---

### Task 8: `CozyFarmEnglishCard`（ArkTS 卡片）

**Files:**
- Create: `entry/src/main/ets/components/cozyfarm/CozyFarmEnglishCard.ets`

**Interfaces:**
- Consumes: `validateCozyFarmEnglishArgs` / `resolveCozyFarmEnglishView` / `COZY_FARM_WORD_IDS`。
- Produces: `export interface CozyFarmEnglishAnswerPayload { completed: boolean; explored_count: number; words: string[]; focus: string; skill_key: string; cancelled: boolean }`（字段名与 airport 一致）。
- Produces: `export struct CozyFarmEnglishCard`，`@Param toolCall/isAnswered/answeredPayload/largeSize`，`@Event onAnswer/onRequestClose/onRegisterDismissPayload`。

- [ ] **Step 1: 复制并改 airport 卡片**

以 `components/airport/AirportEnglishCard.ets` 为底：页面 URL `resource://rawfile/cozyfarm3d/index.html`；`javaScriptProxy` 名 `CozyFarmNativeBridge`；标题「3D 暖阳农场英语探索」；头部副标题 `本次 N 个 · 农场收集 X / 55`；去掉任何 airport 专属文案。TTS 保持「先中文 0.8 后英文 0.8」。

- [ ] **Step 2: 按 Review Focus 5 处理 dismiss**

`buildDismissJson()` 必须返回 `completed: exploredCount > 0` 且带 `sessionIds`（照 airport 的实现，不改语义）。

- [ ] **Step 3: 编译校验（探针 import）**

在 `pages/ChatPage.ets` 暂时 `import { CozyFarmEnglishCard } from '../components/cozyfarm/CozyFarmEnglishCard'`（Task 11 会正式使用），跑 build，通过后继续。

Run:
```bash
DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk \
  /Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw assembleHap \
  --mode module -p product=default -p buildMode=debug
```
Expected: BUILD SUCCESSFUL

- [ ] **Step 4: 提交**

```bash
git add entry/src/main/ets/components/cozyfarm/CozyFarmEnglishCard.ets
git commit -m "feat(cozy-farm): ArkTS web-container card"
```

---

### Task 9: 工具注册与执行路径

**Files:**
- Modify: `entry/src/main/ets/utils/SearchToolIdentityUtils.ets`（airport 常量/adapter 附近）
- Modify: `entry/src/main/ets/config/BuiltinTools.ets:4383-4485` 之后追加
- Modify: `entry/src/main/ets/services/ToolExecutionService.ets`（import + `handleAirportEnglish` 之后 + 分发 + `taughtOnly`）
- Modify: `entry/src/main/ets/utils/ToolIconMapping.ets:56`

**Interfaces:**
- Produces: `COZY_FARM_ENGLISH_TOOL_ID = 'cozy_farm_english'`、`isCozyFarmEnglishFunctionName`。
- Produces: `CozyFarmEnglishExecutor`、`createCozyFarmEnglishToolDefinition()`、`createCozyFarmEnglishToolConfig()`。
- Produces: `handleCozyFarmEnglish(toolCall, context): Promise<ToolResult>`。

- [ ] **Step 1: 身份工具**

在 `SearchToolIdentityUtils.ets` 加常量、`isCozyFarmEnglishFunctionName`，并加入 `isTeachingInteractionTool`（或同名汇总函数，见 airport 那一行）列表。

- [ ] **Step 2: BuiltinTools 注册**

结构照 `airport_english` 块；schema：
- `focus` enum `overview|farmhouse_zone|barn_zone|field_zone|garden_zone`
- `words` 描述列出 55 个 id（按 6 类分组）
- `skill_key` enum `english_vocab`

工具描述英文：说明 60 部件/55 词/5 区/**与 farm_english 的分工**（阳光农场=昼夜天气动物走动；暖阳农场=Cozy Farm 官方布局与新物件），并包含 `⚠️ 严禁` 负例：不要传 `time_of_day` / `weather`（本工具不接受）。`displayName: '3D 暖阳农场英语探索'`，描述中文一句。注册到 `getBuiltinTools` 返回数组（紧跟 `new AirportEnglishExecutor()`）。

- [ ] **Step 3: ToolExecutionService**

复制 `handleAirportEnglish` 为 `handleCozyFarmEnglish`（改常量/文案/displayName），在分发处 `if (toolId === COZY_FARM_ENGLISH_TOOL_ID) return await this.handleCozyFarmEnglish(...)`，并把 `cozy_farm_english` 加进 `taughtOnly` 集合。

- [ ] **Step 4: 图标映射**

`ToolIconMapping.ets` 列表加 `'cozy_farm_english'`。

- [ ] **Step 5: 编译**

Run: 同 Task 8 的 build 命令
Expected: BUILD SUCCESSFUL

- [ ] **Step 6: 提交**

```bash
git add entry/src/main/ets/utils/SearchToolIdentityUtils.ets entry/src/main/ets/config/BuiltinTools.ets entry/src/main/ets/services/ToolExecutionService.ets entry/src/main/ets/utils/ToolIconMapping.ets
git commit -m "feat(cozy-farm): register cozy_farm_english tool + execution path"
```

---

### Task 10: 助手锁定与提示词

**Files:**
- Modify: `entry/src/main/ets/models/AssistantModels.ets:36, 79-80, 156, 191-194, 340-360`

**Interfaces:**
- Produces: `DEFAULT_ASSISTANT_LOCKED_TOOL_IDS` 含 `COZY_FARM_ENGLISH_TOOL_ID`。
- Produces: `KIDS_ENGLISH_LOCKED_TOOL_IDS` 含 `COZY_FARM_ENGLISH_TOOL_ID`。

- [ ] **Step 1: import 与锁定列表**

default 与 kids_english 两个列表都加；不加入其他学科助手。

- [ ] **Step 2: 小星老师提示词段**

在 `## 3D 机场英语探索` 之后加 `## 3D 暖阳农场英语探索` 段：适用词（beehive、scarecrow、windpump、milk_churn、clothes_line、compost、barn、greenhouse、farm_stand…），focus 5 值，words 3-8 个，回执后 `english_quiz(read_aloud)` 复测；**明确写"要昼夜/天气或动物走动时用 farm_english，要官方 Cozy Farm 布局与独有物件时用 cozy_farm_english"**；不授星。

- [ ] **Step 3: kids_english 提示词段**

在 `②-4 机场词汇` 之后加 `②-5 暖阳农场词汇`，同结构，一句分工说明。

- [ ] **Step 4: 编译 + 提交**

Run: Task 8 的 build 命令
Expected: BUILD SUCCESSFUL

```bash
git add entry/src/main/ets/models/AssistantModels.ets
git commit -m "feat(cozy-farm): lock tool into default + kids_english with prompts"
```

---

### Task 11: 聊天 UI 接线

**Files:**
- Modify: `entry/src/main/ets/components/MessageBubble.ets`（airport 的 7 处：import、`shouldRenderCozyFarmEnglishInteractionCard`、横幅、步骤 builder、步骤路由、`readCozyFarmEnglishWords`）
- Modify: `entry/src/main/ets/components/chat/ChatMessageListSection.ets:64, 527`
- Modify: `entry/src/main/ets/pages/ChatPage.ets`（airport 的 sheet 状态与 `bindContentCover` 分支）
- Modify: `entry/src/main/ets/utils/LedgerExtractUtils.ets:305-320, 550, 632`

**Interfaces:**
- Consumes: `CozyFarmEnglishCard`、`CozyFarmEnglishAnswerPayload`。
- Produces: `onOpenCozyFarmEnglishSheet(toolCall)` 事件链（MessageBubble → ChatMessageListSection → ChatPage）。

- [ ] **Step 1: MessageBubble**

按 airport 的 7 处逐块复制改名：`showCozyFarmEnglish` 横幅（图标用 `sys.symbol.leaf` 或已有符号）、`CozyFarmEnglishStepContent` / `Summary`、路由分支。

- [ ] **Step 2: ChatMessageListSection + ChatPage**

复制 airport 的 `@Event onOpenAirportEnglishSheet` 与 `@Local airportEnglish*` 三件套 + `bindContentCover` 分支，改名 `cozyFarmEnglish*`。

- [ ] **Step 3: Ledger**

加 `cozyFarmEnglishItems(parsed)`（照 `airportEnglishItems`），`toolId === 'cozy_farm_english'` 走它；把 `cozy_farm_english` 加进"讲解型不推进掌握度"的 toolId 列表。

- [ ] **Step 4: 编译**

Run: Task 8 的 build 命令
Expected: BUILD SUCCESSFUL

- [ ] **Step 5: 提交**

```bash
git add entry/src/main/ets/components/MessageBubble.ets entry/src/main/ets/components/chat/ChatMessageListSection.ets entry/src/main/ets/pages/ChatPage.ets entry/src/main/ets/utils/LedgerExtractUtils.ets
git commit -m "feat(cozy-farm): wire sheet, banner, step summary, ledger"
```

---

### Task 12: 文档与端到端验收

**Files:**
- Modify: `CLAUDE.md`（互动卡片表 + 预校验列表 + 触点说明）
- Modify: `.claude/rules/teaching-architecture.md`（§2.1 kids_english 锁定工具、§4 工具表、§10 触点）
- Modify: `docs/superpowers/specs/2026-11-20-cozy-farm-english-design.md`（状态改「已实施」）

- [ ] **Step 1: 文档更新**

按实际实现填工具表行：`cozy_farm_english` / `components/cozyfarm/CozyFarmEnglishCard` / 55 词 / 5 区 / 不授星 / 讲解型。

- [ ] **Step 2: 全量回归**

Run:
```bash
node tools/cozy-farm-assets/test/layout.test.mjs
node tools/cozy-farm-assets/test/pack.test.mjs
node tools/cozy-farm-assets/test/data.test.mjs
node tools/cozy-farm-assets/test/scene-model.test.mjs
node tools/cozy-farm-assets/test/app-contract.test.mjs
.superpowers/harness/run-test.sh entry/src/ohosTest/ets/test/utils/CozyFarmEnglishValidation.test.ets entry/src/main/ets/utils/CozyFarmEnglishValidation.ets
```
Expected: 全 PASS

- [ ] **Step 3: clean 构建**

Run: `hvigorw clean --mode module -p product=default` 然后 Task 8 的 assembleHap
Expected: BUILD SUCCESSFUL；产物 `entry/build/default/outputs/default/entry-default-signed.hap`

- [ ] **Step 4: 手动验收清单**

真机/模拟器逐项过 spec §13：打开卡片、点 3 个实体听发音、切 5 区、开词汇表、开标签、提交回执、断网重进。再逐条过 Review Focus：传 `horse` 应被拒并提示合法 id；点地面砖不弹卡；`?failtest=1` 显示错误面板可重试；点动物（蒙皮克隆）能开卡；点开 2 词后下拉关闭 sheet，老师收到带 2 个词的回执。

- [ ] **Step 5: 提交**

```bash
git add CLAUDE.md .claude/rules/teaching-architecture.md docs/superpowers/specs/2026-11-20-cozy-farm-english-design.md
git commit -m "docs: cozy_farm_english implementation notes"
```
