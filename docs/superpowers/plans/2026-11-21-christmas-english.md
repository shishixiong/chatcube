# 圣诞村 3D 英语探索（christmas_english）实施计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 新增讲解型工具 `christmas_english`——一个离线可用的 3D 圣诞村，33 个可点单词（polyfork Christmas Village kit 的真实 GLB），点实体弹单词卡并用原生 TTS 先中文后英文朗读，近义词组可在卡内切换。

**Architecture:** Web 场景（`rawfile/christmas3d/`，three r128 + 项目自带 GLTFLoader）负责 3D、点击、单词卡、词汇表、收集护照；原生 ArkTS 负责工具注册、参数预校验、全屏 sheet、TTS 桥、开场词选择与完成回执。模型以 base64 JS 随包分发，构建期把 120fps 动画重采样到 15fps 以控制包体。

**Tech Stack:** ArkTS / ArkUI（@ComponentV2）、ArkWeb、three.js r128（全局 `THREE`）、`THREE.GLTFLoader`（r128 examples/js）、Python 3（下载/重采样/打包）、Node 24（GLB 与数据一致性验证）。

**Spec:** `docs/superpowers/specs/2026-11-21-christmas-english-design.md`

## Global Constraints

- 工具 id 固定 `christmas_english`；`skill_key` 固定 `'english_vocab'`。
- `focus` 只允许：`overview` / `plaza_zone` / `tree_lot_zone` / `snow_play_zone` / `lights_zone`；缺省 `overview`，`all` 归一化为 `overview`。
- `words` 最多 8 个，必须是 `CHRISTMAS_WORD_IDS` 成员；重复值去重、空串忽略。
- 讲解型工具，**不写任何星星事件**，不新增 `StarActivityType`。
- 词表固定 33 个 id，顺序必须与 `christmas-data.js`、`models-manifest.js`、`CHRISTMAS_WORD_IDS` 三方一致。
- 3D：three r128；低多边形平面着色只能用 `MeshPhongMaterial({ flatShading: true, shininess: 0, specular: 0 })`。
- 页面必须离线：所有资源在 `rawfile/christmas3d/` 内，禁止运行时联网；禁止 XHR 读本地文件。
- 模型只使用 polyfork **`preview_glb`**（CC BY 4.0）；不得包含 `.mjs` / HD 版本；署名必须出现在 App 内 credits 与 `docs/christmas-3d-credits.md`。
- 地形 GLB 根节点已自带 `translation = [-384, -14, -128]`；**原样加载，不得再次平移**。
- 动画重采样：按时间 15fps，保留原 clip 时长；源帧率 ≤15fps 的 clip 不降采样；Run 丢弃；重建 BIN。
- base64 包体 ≤ 16MB；不接受回退 24MB 原始包体。
- TTS 语速固定 `0.8`，先中文后英文；Web 侧只通过 `ChristmasNativeBridge` 调用。
- ArkTS 严格模式：不用解构；对象字面量需显式类型；`ForEach` 回调内不写 `const x: Foo = {...}`；`Record<string, V>` 字面量键必须加引号。
- 构建命令：`DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk /Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw assembleHap --mode module -p product=default -p buildMode=debug`。

## Review Focus

1. **模型缺失/损坏**：任一 `models/<id>.js` 缺失或 base64 损坏时，页面不能永久停在加载页——必须显示「3D 圣诞村没能打开」+ 词汇表入口，且词汇表/发音仍可用。
2. **低端 WebView**：WebGL 创建失败或显存不足时，`ChristmasApp` 必须上报 `onError`，原生切错误面板，不白屏、不卡死。
3. **坏参数**：`words` 含未知 id、超过 8 个、`focus` 越界时，handler 必须返回 `should_retry: true`，不得进入 pending。
4. **移动目标点不中**：Raycaster 必须命中 GLB 内部子 mesh（`userData.wordId` 沿父链上传）；移动中的驯鹿/人物也要能点中。
5. **sheet 下拉收起**：`onRegisterDismissPayload` 必须在 `aboutToAppear` 就注册；下拉收起要回传本次已点开的词，不能丢成 `cancelled: true`。
6. **开场词**：`SceneWordPicker` 读台账/偏好失败时必须退化为纯随机，不能阻塞场景打开。

---

### Task 1: 素材清单与下载

**Files:**
- Create: `tools/christmas-assets/word-models.json`
- Create: `tools/christmas-assets/gen_manifest.py`
- Create: `tools/christmas-assets/download.py`
- Create (generated): `tools/christmas-assets/manifest.json`
- Create (generated): `tools/christmas-assets/raw/<asset-id>-preview.glb`

**Interfaces:**
- Produces: `manifest.json` = 34 条 `{ assetId, wordId, title, previewUrl, triangles }`（33 条 `wordId` 非空 + 地形 `wordId: ""`）。
- Produces: `raw/*-preview.glb`，文件名 `<assetId>-preview.glb`。

- [ ] **Step 1: 写 `word-models.json`**

33 条，顺序固定（与 spec §6 一致）：`gingerbread_house`、`candy_cane_arch`、`hot_cocoa_stand`、`north_pole_sign`、`treat_table`、`wrapping_table`、`snow_fort`、`santa`、`mrs_claus`、`elf_toymaker`、`elf_with_presents`、`caroler`、`kid`、`parent`、`reindeer`、`light_reindeer`、`present`、`present_pile`、`sack_of_toys`、`sleigh`、`toboggan`、`sled`、`snowman`、`snow_shovel`、`christmas_tree`、`potted_tree`、`tree_rack`、`tree_bundle`、`lamp_post`、`string_lights`、`mailbox`、`ornament_ball`、`candy_cane_markers`。每条：

```json
{ "wordId": "gingerbread_house", "assets": ["gingerbread-house-8b9049"], "scale": 8.0 }
```

`scale` 初值取 spec §5.4；`pack.py` 会把它写进 `models-manifest.js`，场景按此乘数摆放。

- [ ] **Step 2: 写 `gen_manifest.py`**

仿 `tools/airport-assets/gen_manifest.py`：`KIT_ID = 'christmas-village-fbc27a'`，`API = 'https://polyfork.dev/api/assets?kit=<KIT_ID>&per_page=100'`，读 `word-models.json`，额外把 `christmas-village-terrain-662c58` 以 `wordId: ''` 追加到清单末尾。每条输出 `{ assetId, wordId, title, previewUrl, triangles, scale }`（地形 `scale: 1`）。输出前断言：33 条非空 wordId、34 条总数、asset id 无重复。

- [ ] **Step 3: 写 `download.py`**

仿机场脚本，但**串行**下载：每文件 6 次重试、间隔 `2*(i+1)` 秒、成功后 `sleep(0.4)`；文件已完整（GLB magic/version/length 校验）则跳过。`User-Agent: chatcube-christmas-assets/1.0`。

- [ ] **Step 4: 运行并验证**

Run: `python3 tools/christmas-assets/gen_manifest.py`
Expected: `MANIFEST OK 34 assets, 33 words (33 with models)`

Run: `python3 tools/christmas-assets/download.py`
Expected: `DOWNLOAD OK 34/34`

- [ ] **Step 5: Commit**

```bash
git add tools/christmas-assets/word-models.json tools/christmas-assets/gen_manifest.py tools/christmas-assets/download.py tools/christmas-assets/manifest.json
git commit -m "feat(christmas): add asset manifest and download pipeline"
```

---

### Task 2: 动画重采样与 GLB 验证

**Files:**
- Create: `tools/christmas-assets/optimize_anim.py`
- Create: `tools/christmas-assets/verify_glb.mjs`
- Create: `tools/christmas-assets/package.json`（复制 airport 的，`three` devDependency `0.128.0`）
- Create (generated): `tools/christmas-assets/optimized/<asset-id>.glb`

**Interfaces:**
- Consumes: `raw/<asset-id>-preview.glb`
- Produces: `optimized/<asset-id>.glb`，34 个，动画名为 `Idle`/`Walk`/`tick`（无 `Run`），时长与原始一致。

- [ ] **Step 1: 写 `verify_glb.mjs`（先写验证）**

用 `three@0.128.0` 的 `GLTFLoader.parse` 逐个解析 `optimized/`。对每个文件断言：
- 是合法 GLB；
- 动画名集合 ⊆ `{Idle, Walk, tick}`；
- 每个保留动画的 `AnimationClip.duration` 与 `raw/` 同名 clip 相差 ≤ 0.02s；
- `skinned mesh` 数量与顶点总数与 `raw/` 一致。

输出 `OK <id> clips=... duration=...`，最后 `ALL OK 34 files, 0 failed`，失败退出码 1。

- [ ] **Step 2: 运行验证，确认失败**

Run: `node tools/christmas-assets/verify_glb.mjs`
Expected: FAIL（`optimized/` 不存在）

- [ ] **Step 3: 写 `optimize_anim.py`**

规则（spec §9.1）：
- 只处理 `interpolation === 'LINEAR'` 的采样器；
- 目标 15fps：采样时刻 `0, 1/15, 2/15, …`，末帧强制取原末时间；`VEC3` 线性插值、`VEC4` slerp；
- 源帧率 ≤15fps 的 clip 原样保留；`Run` 丢弃；保留 `Idle`/`Walk`/`tick`；
- 重建整个 BIN：收集仍被引用的 bufferView（mesh/skin/保留动画），按 4 字节对齐重排，更新 accessor.bufferView/byteOffset；
- 写 `optimized/<asset-id>.glb`。

- [ ] **Step 4: 运行重采样与验证**

Run: `python3 tools/christmas-assets/optimize_anim.py`
Expected: `OPTIMIZE OK 34 files, raw ~17.9MB -> ~10.4MB`

Run: `node tools/christmas-assets/verify_glb.mjs`
Expected: `ALL OK 34 files, 0 failed`

- [ ] **Step 5: Commit**

```bash
git add tools/christmas-assets/optimize_anim.py tools/christmas-assets/verify_glb.mjs tools/christmas-assets/package.json tools/christmas-assets/package-lock.json
git commit -m "feat(christmas): resample kit animations and verify GLBs"
```

---

### Task 3: 参数预校验 + 单测

**Files:**
- Create: `entry/src/main/ets/utils/ChristmasEnglishValidation.ets`
- Create: `entry/src/ohosTest/ets/test/utils/ChristmasEnglishValidation.test.ets`
- Modify: `entry/src/ohosTest/ets/test/List.test.ets`

**Interfaces:**
- Produces:
```ts
export interface ChristmasEnglishValidationResult {
  ok: boolean
  error: string
  focus: string
  words: string[]
}
export const CHRISTMAS_WORD_IDS: string[]
export function resolveChristmasEnglishView(focus: string): string
export function validateChristmasEnglishArgs(args: string): ChristmasEnglishValidationResult
```

- [ ] **Step 1: 写失败测试**

仿 `AirportEnglishValidation.test.ets`，断言：
- `{"skill_key":"english_vocab"}` → ok，focus `overview`，words 空；
- `focus:"all"` → ok，focus `overview`；
- `focus:"north_pole_zone"` → 失败且 error 含合法枚举；
- `words:["santa","santa","reindeer"]` → 去重为 2；
- 9 个词 → 失败；
- `words:["unicorn"]` → 失败且 error 含 `unicorn`；
- `CHRISTMAS_WORD_IDS.length === 33` 且唯一；
- `resolveChristmasEnglishView('lights_zone') === 'lights_zone'`、`resolveChristmasEnglishView('') === 'overview'`。

- [ ] **Step 2: 运行测试确认失败**

Run: `.superpowers/harness/run-test.sh entry/src/ohosTest/ets/test/utils/ChristmasEnglishValidation.test.ets entry/src/main/ets/utils/ChristmasEnglishValidation.ets`
Expected: FAIL（模块不存在）

- [ ] **Step 3: 实现 `ChristmasEnglishValidation.ets`**

照抄 `AirportEnglishValidation.ets` 结构，替换：
- `CHRISTMAS_WORD_IDS`（33 个，顺序见 Task 1 Step 1）；
- `FOCUS_MODES = ['overview','plaza_zone','tree_lot_zone','snow_play_zone','lights_zone']`；
- `resolveChristmasEnglishView`：命中 4 个具体分区返回自身，其余 `overview`；
- 错误文案前缀 `christmas_english`。

- [ ] **Step 4: 注册测试并运行**

在 `List.test.ets` 加 import 与调用。Run:
`.superpowers/harness/run-test.sh entry/src/ohosTest/ets/test/utils/ChristmasEnglishValidation.test.ets entry/src/main/ets/utils/ChristmasEnglishValidation.ets`
Expected: `RESULT N passed, 0 failed`（N ≥ 9，0 failed）。

- [ ] **Step 5: Commit**

```bash
git add entry/src/main/ets/utils/ChristmasEnglishValidation.ets entry/src/ohosTest/ets/test/utils/ChristmasEnglishValidation.test.ets entry/src/ohosTest/ets/test/List.test.ets
git commit -m "feat(christmas): add christmas_english argument validation"
```

---

### Task 4: 词表数据 + 打包 + 三方一致性验证

**Files:**
- Create: `entry/src/main/resources/rawfile/christmas3d/assets/christmas-data.js`
- Create: `tools/christmas-assets/pack.py`
- Create: `tools/christmas-assets/verify_data.mjs`
- Create: `tools/christmas-assets/README.md`
- Create (generated): `rawfile/christmas3d/assets/models/*.js`、`models-manifest.js`、`credits.txt`

**Interfaces:**
- Produces: `window.ChristmasData = { objects, byId, groups }`
- Produces: `window.ChristmasModelManifest: Array<{ id, file, wordId, triangles }>`
- Produces: `window.CHRISTMAS_MODELS[assetId] = base64`

- [ ] **Step 1: 写 `christmas-data.js`**

33 条，字段 `{ id, word, phonetic, zh, kidDefinition, example, category, zone, group }`；分类与分区取 spec §6；`groups` 6 组（`sleds` / `reindeer` / `elves` / `trees` / `candy_cane` / `gifts`，label 用 spec §6.1 的中文副标题）。`kidDefinition` 一句 ≤14 字，`example` ≤6 词。

- [ ] **Step 2: 写 `verify_data.mjs` 并运行（应失败）**

断言：
- `objects.length === 33`、id 唯一、顺序与 `CHRISTMAS_WORD_IDS` 完全一致；
- `category` ∈ 7 类，`zone` ∈ 5 分区；
- 每条都有非空 `word/phonetic/zh/kidDefinition/example`；
- `group` 若存在，组成员都存在于 `byId` 且每组 ≥2；
- manifest 中 `wordId !== ''` 的 33 条与 objects 顺序一致；地形条目存在且 `wordId === ''`。

Run: `node tools/christmas-assets/verify_data.mjs`
Expected: FAIL（`models-manifest.js` 不存在）

- [ ] **Step 3: 写 `pack.py` 并打包**

读 `optimized/*.glb` → `christmas3d/assets/models/<asset-id>.js`（`window.CHRISTMAS_MODELS[...] = '<base64>'`），生成 `models-manifest.js` 与 `credits.txt`（spec §9.2）。缺失任一资产时退出码 1。同时把 `airport3d/assets/vendor/` 复制到 `christmas3d/assets/vendor/`。

Run: `python3 tools/christmas-assets/pack.py`
Expected: `PACK OK 34 assets, 33 words, base64 1x.xMB`（必须 ≤16.0MB）

- [ ] **Step 4: 运行一致性验证**

Run: `node tools/christmas-assets/verify_data.mjs`
Expected: `DATA OK 33 words, 34 assets`

- [ ] **Step 5: Commit**

```bash
git add entry/src/main/resources/rawfile/christmas3d/assets/christmas-data.js entry/src/main/resources/rawfile/christmas3d/assets/models entry/src/main/resources/rawfile/christmas3d/assets/models-manifest.js entry/src/main/resources/rawfile/christmas3d/credits.txt entry/src/main/resources/rawfile/christmas3d/assets/vendor tools/christmas-assets/pack.py tools/christmas-assets/verify_data.mjs tools/christmas-assets/README.md
git commit -m "feat(christmas): add word catalog, packed models and data verifier"
```

---

### Task 5: Web 场景核心（加载 / 地形 / 拾取 / 相机）

**Files:**
- Create: `entry/src/main/resources/rawfile/christmas3d/assets/christmas-scene.js`
- Create: `entry/src/main/resources/rawfile/christmas3d/assets/christmas.css`
- Create: `entry/src/main/resources/rawfile/christmas3d/assets/christmas-host.css`
- Create: `scripts/verify-christmas3d-scene.mjs`

**Interfaces:**
- Produces:
```js
window.ChristmasScene = {
  init(), loadAll(onProgress, onReady, onError), buildWorld(), start(),
  pick(clientX, clientY), focusWord(id), focusWordInstant(id),
  setView(focus), setViewInstant(focus), setLabels(on),
  getWordRoot(id), camera(), stats(), groundAt(x, z)
}
```
- 状态：`models{}`（assetId→root）、`wordRoots{}`（wordId→Object3D）、`scene`、`camera`。

- [ ] **Step 1: 写 `verify-christmas3d-scene.mjs`（先写验证）**

Node 静态 + vm 检查：
- 场景文件里存在 `groundAt`、`Raycaster`、`tagWord`、`userData.wordId`；
- `christmas-data.js` 的 33 个 id 都以字面量字符串出现在场景或数据文件中；
- 地形资产 id `christmas-village-terrain-662c58` 出现；
- 不含 `XHR` / `fetch(` / 网络 URL。

（`VIEWS` / 布局 / UI 检查分别在 Task 6、Task 7 扩展。）

Run: `node scripts/verify-christmas3d-scene.mjs`
Expected: FAIL（文件不存在）

- [ ] **Step 2: 实现场景核心**

复制 `airport-scene.js` 的骨架并替换：
- `MANIFEST = window.ChristmasModelManifest`、`DATA = window.ChristmasData`、`MODELS = window.CHRISTMAS_MODELS`；
- `createMaterial` / `mergeStaticMeshes` / `tagWord` / `prepare` / `loadAll` 原样沿用；
- `init()`：天空色 `0xdfeefc`，雾 `0xeaf3fb`，`devicePixelRatio` 上限 2；
- `groundAt(x,z)`：对地形 root 做 `Raycaster` 从 `y=40` 向下，未命中返回 0 并 `console.warn`；
- `buildWorld()`：先加地形（原样，不额外平移），再调用 `buildLayout()`（Task 6 实现；本任务先放空函数）；
- `pick()`：命中子 mesh，沿父链找 `userData.wordId`；
- `focusWord` / `setView` / `tweenCamera` / `applyOrbit` / `stats` 沿用机场实现；
- 选中光圈 `RingGeometry` 沿用。

- [ ] **Step 3: 写 `index.html` 骨架与 CSS**

`index.html` 结构照 `airport3d/index.html`（topbar / stageCanvas / zoneTabs / labelLayer / bubbleLayer / loadScreen / failCard / panel / selftestResult），文案与 id 换成 Christmas；脚本顺序：`vendor/three.min.js`、`vendor/GLTFLoader.js`、`christmas-data.js`、`models-manifest.js`、`christmas-scene.js`、`christmas-app.js`（Task 7）。CSS 先复制 airport 三件套改配色（雪白 `#F7FAFD`、松绿 `#2F6B4F`、圣诞红 `#C0392B`）。

- [ ] **Step 4: 运行验证**

Run: `node scripts/verify-christmas3d-scene.mjs`
Expected: `CHRISTMAS SCENE CORE OK`（布局与 UI 检查在后续任务启用）

- [ ] **Step 5: Commit**

```bash
git add entry/src/main/resources/rawfile/christmas3d/assets/christmas-scene.js entry/src/main/resources/rawfile/christmas3d/assets/christmas.css entry/src/main/resources/rawfile/christmas3d/assets/christmas-host.css entry/src/main/resources/rawfile/christmas3d/index.html scripts/verify-christmas3d-scene.mjs
git commit -m "feat(christmas): add 3D scene core with terrain, picking and camera"
```

---

### Task 6: 世界布局、五大分区与动效

**Files:**
- Modify: `entry/src/main/resources/rawfile/christmas3d/assets/christmas-scene.js`
- Modify: `scripts/verify-christmas3d-scene.mjs`

**Interfaces:**
- Consumes: Task 5 的 `groundAt` / `addModel` / `place` / `setClip`
- Produces: `buildWorld()` 后 `wordRoots` 覆盖全部 33 个词；`VIEWS` 5 个分区。

- [ ] **Step 1: 扩展验证脚本**

断言 `VIEWS` 的 5 个 key；断言场景里出现每一条 `DATA.objects[i].id`（通过正则提取 `wordId` / `placeWord(...)` 字面量）；断言 `moving.push` 至少 3 处；断言雪点/`snow` 样式存在。

- [ ] **Step 2: 实现 `buildLayout()`**

按 spec §5.2 / §5.4：
- 主体摆在已验证平地：广场 `(-1,-1) y=0`；树市 `(4,-24) y=2` 或 `(-20,-30) y=0`；雪地/灯光沿平地外圈。
- 每个词调用 `placeWord(assetId, wordId, x, z, rotY)`，`scale` 取自 `models-manifest.js` 的 `entry.scale`（缺省 1）——内部 `y = groundAt(x,z)`。
- `scale` 初值按 spec §5.4 表格。
- 额外装饰：用无蒙皮静态资产 `clone(true)` 摆 10–20 件，不挂 `wordId`。
- `VIEWS` 5 个分区，target/position 先给合理初值，真机再调。

- [ ] **Step 3: 实现动效**

- 人物 Idle；`caroler` / `kid` / `parent` Walk 往返；
- `reindeer` + `sleigh` 沿广场外圈慢速循环，转弯镜像朝向；
- `snowman` / `lamp_post` / `candy-cane-arch` / `hot-cocoa-stand` / `cut-fir-in-a` / `sack-of-toys` 播放 `tick`；
- 选中光圈跟随移动目标；CSS 雪点覆盖层。

- [ ] **Step 4: 运行验证**

Run: `node scripts/verify-christmas3d-scene.mjs`
Expected: `CHRISTMAS SCENE OK 33 words, 5 zones`

- [ ] **Step 5: Commit**

```bash
git add entry/src/main/resources/rawfile/christmas3d/assets/christmas-scene.js scripts/verify-christmas3d-scene.mjs
git commit -m "feat(christmas): lay out the village, zones and ambient motion"
```

---

### Task 7: Web UI（单词卡 / 近义词组 / 词汇表 / 护照 / 桥 / 自检）

**Files:**
- Create: `entry/src/main/resources/rawfile/christmas3d/assets/christmas-app.js`
- Create: `entry/src/main/resources/rawfile/christmas3d/assets/christmas-panel.css`
- Modify: `entry/src/main/resources/rawfile/christmas3d/index.html`
- Modify: `scripts/verify-christmas3d-scene.mjs`

**Interfaces:**
- Produces: `window.ChristmasApp = { boot, select, setView, openVocab, setLabels, setHostMode, stats, selectGroupMember }`
- Bridge 方法：`speak(text, zh)`、`stopSpeak()`、`onReady()`、`onError(reason)`、`onSelect(id, word)`、`onProgress(idsJson)`。

- [ ] **Step 1: 扩展验证脚本**

断言：`index.html` 含 `cardWord`/`cardPhon`/`cardZh`/`cardDef`/`cardExampleText`/`cardGroup`/`zoneTabs`/`vocabList`/`passportGrid`/`selftestResult`；`christmas-app.js` 含 `selectGroupMember`、`bridgeCall`、`speak`、`onSelect`；`christmas-data.js` 的 6 个 group 都出现在 app 逻辑中；`showFail` 路径调用 `bridgeCall('onError', ...)`；支持 `?failtest=1` 注入首个模型解析失败。

- [ ] **Step 2: 实现 `christmas-app.js`**

镜像 `airport-app.js`，替换：
- `STORAGE_KEY = 'christmas.discovered.v1'`；
- 分区标签：全村庄 / 圣诞广场 / 圣诞树集市 / 雪地乐园 / 灯光小径；
- 类别标签：地点 / 人物 / 动物 / 礼物 / 雪地玩乐 / 圣诞树 / 装饰；
- `renderWordCard(o)`：额外渲染 `cardGroup` chips（`o.group` 对应的组成员，当前词高亮）；
- `selectGroupMember(id)`：调用 `select(id)`；
- `select()` / `markDiscovered()` / `stepWord()` / `openVocab()` / `togglePanel()` 沿用；
- `selftest`：遍历 33 个词，`select` 后断言 `cardWord` 文本、`getWordRoot` 存在；移动目标断言 raycast；输出 `SELFTEST PASS` 到 `#selftestResult` 与 `document.title`；
- `boot()` 的 `?view=` / `?demo=` / `?layout=` / `?stats=` 保留。

- [ ] **Step 3: 补 `christmas-panel.css` 与 HTML 单词卡分组行**

在 `wordCard` 例句下方加 `<div class="card-group" id="cardGroup" hidden></div>`。

- [ ] **Step 4: 运行验证**

Run: `node scripts/verify-christmas3d-scene.mjs`
Expected: `CHRISTMAS SCENE OK 33 words, 5 zones, UI complete`

- [ ] **Step 5: Commit**

```bash
git add entry/src/main/resources/rawfile/christmas3d/assets/christmas-app.js entry/src/main/resources/rawfile/christmas3d/assets/christmas-panel.css entry/src/main/resources/rawfile/christmas3d/index.html scripts/verify-christmas3d-scene.mjs
git commit -m "feat(christmas): add word cards, synonym groups and collection UI"
```

---

### Task 8: 原生卡片 + ChatPage 全屏 sheet

**Files:**
- Create: `entry/src/main/ets/components/christmas/ChristmasEnglishCard.ets`
- Modify: `entry/src/main/ets/pages/ChatPage.ets`
- Modify: `entry/src/main/ets/services/PreferencesService.ets`

**Interfaces:**
- Consumes: `validateChristmasEnglishArgs` / `resolveChristmasEnglishView` / `CHRISTMAS_WORD_IDS`、`pickSceneWord` / `buildFamiliarityMap` / `resolveSceneOpeningCandidates`
- Produces:
```ts
export interface ChristmasEnglishAnswerPayload {
  completed: boolean
  explored_count: number
  words: string[]
  focus: string
  skill_key: string
  cancelled: boolean
}
export interface ChristmasEnglishArgsView { valid: boolean; focus: string; words: string[] }
export function parseChristmasEnglishArgs(raw: string): ChristmasEnglishArgsView
@ComponentV2 export struct ChristmasEnglishCard { /* 与 AirportEnglishCard 同名 @Param/@Event */ }
```
- Produces: `PreferenceKeys.SCENE_OPENING_WORD_CHRISTMAS_ENGLISH = 'scene_opening_word_christmas_english'`

- [ ] **Step 1: 复制并改造卡片**

以 `AirportEnglishCard.ets` 为模板：
- 常量：`CHRISTMAS_ENGLISH_PAGE_URL = 'resource://rawfile/christmas3d/index.html'`、`CHRISTMAS_WORD_TOTAL = 33`、`CHRISTMAS_WORD_TTS_SPEED = 0.8`、看门狗 20000ms；
- 桥类 `ChristmasNativeBridge`（方法同 airport）；
- `aboutToAppear` 注册 dismiss provider、绑定桥回调；
- `applyFocusWords()` 改为 `async applyOpeningWord()`：`resolveSceneOpeningCandidates(argsView.words, CHRISTMAS_WORD_IDS, argsView.focus, resolveChristmasEnglishView(argsView.focus) === 'overview')` → 读台账/prefs → `pickSceneWord` → 写回 pref → 执行 `app.setHostMode(true); if(chosen) app.select(chosen); else app.setView(view)`；
- Header 文案「3D 圣诞村英语探索」，副标题「本次 N 个 · 圣诞村收集 N/33」；
- 失败文案「3D 圣诞村没有打开」；
- 保留 20s 看门狗、`handleSceneError`、错误面板 + 词汇表兜底；`onRegisterDismissPayload` 在 `aboutToAppear` 注册。

- [ ] **Step 2: ChatPage 接入**

照 airport 的 4 处：import、`@Local showChristmasEnglishSheet` / `christmasEnglishToolCall` / `christmasEnglishAnswered`、`private christmasEnglishDismissPayload`、`onOpenChristmasEnglishSheet` 回调、`bindSheet`、`ChristmasEnglishSheetBuilder()`。

- [ ] **Step 3: Preferences 加 key**

在 `PreferencesService` 的 `PreferenceKeys` 里加 `SCENE_OPENING_WORD_CHRISTMAS_ENGLISH`。

- [ ] **Step 4: 编译验证 + 静态验收**

Run: 构建命令
Expected: `BUILD SUCCESSFUL`

Run: `grep -n "onRegisterDismissPayload\|buildDismissJson\|applyOpeningWord\|catch" entry/src/main/ets/components/christmas/ChristmasEnglishCard.ets`
Expected: dismiss provider、回执构造、`applyOpeningWord` 的两个 `catch`（台账/偏好）都存在。

- [ ] **Step 5: Commit**

```bash
git add entry/src/main/ets/components/christmas/ChristmasEnglishCard.ets entry/src/main/ets/pages/ChatPage.ets entry/src/main/ets/services/PreferencesService.ets
git commit -m "feat(christmas): add native card with TTS bridge and full-screen sheet"
```

---

### Task 9: 消息气泡与列表事件透传

**Files:**
- Modify: `entry/src/main/ets/components/MessageBubble.ets`
- Modify: `entry/src/main/ets/components/chat/ChatMessageListSection.ets`

**Interfaces:**
- Consumes: `isChristmasEnglishFunctionName`、`ChristmasEnglishCard`
- Produces: `@Event onOpenChristmasEnglishSheet: (toolCall: ToolCall) => void`

- [ ] **Step 1: 按 airport 的 7 处镜像改动**

用 `grep -n "AirportEnglish" entry/src/main/ets/components/MessageBubble.ets` 找到全部位置，逐个镜像：
- import 谓词；
- `readChristmasEnglishWords(payload)`（复用 `readRoomEnglishWords`）；
- 待答横幅：图标 `sys.symbol.gift`，标题「3D 圣诞村英语探索」，副标题「点击走进圣诞村」；
- `shouldRenderChristmasEnglishInteractionCard`；
- `part` 分发、步骤内容、步骤摘要；
- 事件 `@Event onOpenChristmasEnglishSheet`。

- [ ] **Step 2: ListSection 透传**

在 `ChatMessageListSection.ets` 加 `@Event onOpenChristmasEnglishSheet` 并在 `MessageBubble` 实例处透传。

- [ ] **Step 3: 编译验证**

Run: 构建命令
Expected: `BUILD SUCCESSFUL`

- [ ] **Step 4: 静态验收**

Run: `grep -n "christmas_english\|ChristmasEnglish" entry/src/main/ets/components/MessageBubble.ets entry/src/main/ets/components/chat/ChatMessageListSection.ets`
Expected: 7 类触点均有命中（import / read / event / banner / predicate / step / dispatch）。

- [ ] **Step 5: Commit**

```bash
git add entry/src/main/ets/components/MessageBubble.ets entry/src/main/ets/components/chat/ChatMessageListSection.ets
git commit -m "feat(christmas): wire christmas_english into chat bubbles and list events"
```

---

### Task 10: 工具注册、执行路径、台账与图标

**Files:**
- Modify: `entry/src/main/ets/utils/SearchToolIdentityUtils.ets`
- Modify: `entry/src/main/ets/config/BuiltinTools.ets`
- Modify: `entry/src/main/ets/services/ToolExecutionService.ets`
- Modify: `entry/src/main/ets/utils/LedgerExtractUtils.ets`
- Modify: `entry/src/main/ets/utils/ToolIconMapping.ets`

**Interfaces:**
- Produces: `CHRISTMAS_ENGLISH_TOOL_ID = 'christmas_english'`、`isChristmasEnglishFunctionName(name)`。

- [ ] **Step 1: 身份常量与谓词**

在 `SearchToolIdentityUtils.ets` 加常量、谓词，并把谓词加入 `isInteractiveQuizFunctionName` 聚合（与 airport 并列）。

- [ ] **Step 2: BuiltinTools 注册**

照 airport：`ChristmasEnglishArgs`、`ChristmasEnglishExecutor`、`createChristmasEnglishToolDefinition()`（`focus` enum + `words` 描述列 33 个 id）、`createChristmasEnglishToolConfig()`，并在 `registerBuiltinTools` 里 `registry.registerTool(...)`。

工具描述用英文，明确：`Use this INSTEAD of describing Christmas village vocabulary in plain text... Pass words (max 8) ... focus (overview, plaza_zone, tree_lot_zone, snow_play_zone or lights_zone) ... christmas_english itself awards no stars.`

- [ ] **Step 3: ToolExecutionService**

复制 `handleAirportEnglish` 为 `handleChristmasEnglish`（toolId/文案/预校验替换），加 dispatch 分支（在 `resolveToolId` 兜底之前），并把 `'christmas_english'` 加入 `taughtOnly` 列表。

- [ ] **Step 4: 台账与图标**

- `LedgerExtractUtils.ets`：新增 `christmasEnglishItems(parsed)`（复制 airport 版本，modeTag `christmas_english`），在 `toolId === 'christmas_english'` 分支调用；在「讲解型不推进掌握度」白名单加 `christmas_english`。
- `ToolIconMapping.ets`：加 `CHRISTMAS_KEYWORDS = ['christmas_english']` 并返回 `gift` 图标（与现有映射风格一致）。

- [ ] **Step 5: 编译验证**

Run: 构建命令
Expected: `BUILD SUCCESSFUL`

- [ ] **Step 6: Commit**

```bash
git add entry/src/main/ets/utils/SearchToolIdentityUtils.ets entry/src/main/ets/config/BuiltinTools.ets entry/src/main/ets/services/ToolExecutionService.ets entry/src/main/ets/utils/LedgerExtractUtils.ets entry/src/main/ets/utils/ToolIconMapping.ets
git commit -m "feat(christmas): register christmas_english tool and execution path"
```

---

### Task 11: 助手提示词与锁定工具

**Files:**
- Modify: `entry/src/main/ets/models/AssistantModels.ets`

**Interfaces:**
- Consumes: `CHRISTMAS_ENGLISH_TOOL_ID`
- Produces: `DEFAULT_ASSISTANT_LOCKED_TOOL_IDS` / `KIDS_ENGLISH_LOCKED_TOOL_IDS` 含 `christmas_english`。

- [ ] **Step 1: import + 锁定列表**

在 import 块加 `CHRISTMAS_ENGLISH_TOOL_ID`；把它追加到 `DEFAULT_ASSISTANT_LOCKED_TOOL_IDS` 与 `KIDS_ENGLISH_LOCKED_TOOL_IDS`。

- [ ] **Step 2: 默认助手提示词**

在机场段之后新增：

```
## 圣诞村 3D 英语探索
孩子学圣诞节日词汇(santa、reindeer、present、snowman、sled、gingerbread_house…)时,先开 christmas_english 走进 3D 圣诞村:用 words 传 3-8 个目标词;可用 focus 指定 overview / plaza_zone / tree_lot_zone / snow_play_zone / lights_zone 打开对应区域。卡片会按孩子的学习记录挑一个开场词,孩子在雪村里点实体听发音、看解释;单词卡底部有近义词组(sled / toboggan / sleigh 等),可以顺手对比。回执带 explored_count 与本次实际点开的 words;讲解完立刻用 english_quiz(mode:「read_aloud」)复测 2-3 个目标词并授星(圣诞村词不要用 picture_word,本地没有对应图片)——christmas_english 本身不授星。一次课不要点开超过 8 个词,聚焦比刷量重要。
```

- [ ] **Step 3: kids_english 提示词**

在「②-5 暖阳农场词汇」后新增「②-6 圣诞村词汇」，内容同上但用第二人称、加 `focus` 枚举与 `read_aloud` 复测。

- [ ] **Step 4: 编译 + 静态验收**

Run: 构建命令
Expected: `BUILD SUCCESSFUL`

Run: `grep -n "CHRISTMAS_ENGLISH_TOOL_ID\|christmas_english" entry/src/main/ets/models/AssistantModels.ets`
Expected: import / default lock / kids lock / 两段提示词都有命中。

- [ ] **Step 5: Commit**

```bash
git add entry/src/main/ets/models/AssistantModels.ets
git commit -m "feat(christmas): teach kids_english and default about christmas_english"
```

---

### Task 12: 文档、署名与端到端验证

**Files:**
- Create: `docs/christmas-3d-credits.md`
- Modify: `.claude/rules/teaching-architecture.md`
- Modify: `CHANGELOG.md`（顶部加一条本次变更）

**Interfaces:**
- Consumes: `credits.txt`（Task 4 生成）

- [ ] **Step 1: 写 `docs/christmas-3d-credits.md`**

列出 kit 链接、CC BY 4.0、改动说明（base64、动画 15fps、平面着色），以及 `credits.txt` 的全部资产行。

- [ ] **Step 2: 更新教学架构文档**

在工具表加一行 `christmas_english`；在 §2.1 `kids_english` 锁定子集加 `christmas_english`；在 §4 讲解型段落补一句「3D 圣诞村 33 词 + 6 组近义词组，不授星」。

- [ ] **Step 3: 全量验证**

Run: `node tools/christmas-assets/verify_glb.mjs` → `ALL OK 34 files, 0 failed`
Run: `node tools/christmas-assets/verify_data.mjs` → `DATA OK 33 words, 34 assets`
Run: `node scripts/verify-christmas3d-scene.mjs` → `CHRISTMAS SCENE OK 33 words, 5 zones, UI complete`
Run: 构建命令 → `BUILD SUCCESSFUL`
Run: `du -sh entry/src/main/resources/rawfile/christmas3d` → ≤ 16MB（base64 JS + 代码）

- [ ] **Step 4: 真机验收（按 spec §11）**

逐项勾：断网打开、33 词可点、中文+英文发音、近义词组切换、我学会了回执、下拉收起不丢词、开场词变化、不产生星星；`?failtest=1` 时出现错误面板且词汇表仍可打开。

- [ ] **Step 5: Commit**

```bash
git add docs/christmas-3d-credits.md .claude/rules/teaching-architecture.md CHANGELOG.md
git commit -m "docs(christmas): credit polyfork kit and document christmas_english"
```

---

## Self-Review Notes

- **Spec coverage:** 意图/目标/非目标 → Tasks 1–12；地形与分区 → Tasks 5–6；词表/近义词组 → Tasks 3–4、7；工具契约/回执 → Tasks 3、8、10；原生集成 → Tasks 8–11；素材流水线/包体 → Tasks 1–2、4；授权 → Tasks 4、12；验收 → Task 12。
- **Type consistency:** `CHRISTMAS_WORD_IDS`、`ChristmasEnglishValidationResult`、`ChristmasEnglishAnswerPayload`、`ChristmasEnglishArgsView`、`PreferenceKeys.SCENE_OPENING_WORD_CHRISTMAS_ENGLISH` 在各任务间同名。
- **Review Focus tests:** 坏参数 → Task 3 单测；模型缺失/WebGL 失败 → Task 8 看门狗与错误面板；移动目标 → Task 7 selftest；下拉收起 → Task 8 dismiss provider；开场词失败降级 → Task 8 `applyOpeningWord` catch。
- **Proportion:** 计划只固定接口、断言与关键值；场景坐标/镜头/文案留给实施者按真机调。
