# 暖阳农场 3D 英语探索（cozy_farm_english）设计

**日期：** 2026-11-20
**状态：** 已实施（2026-11-20）
**范围：** 新增 `cozy_farm_english` 讲解型工具——给小星英语老师（`kids_english`）与小星老师（`default`）的第二个 3D 农场英语探索卡；场景与模型直接取自 polyfork.dev 的 Cozy Farm kit（官方 617 个摆放位的成品布局）
**前置文档：** `docs/superpowers/specs/2026-11-20-airport-english-design.md`、`docs/superpowers/specs/2026-11-06-farm-english-3d-design.md`、`.claude/rules/teaching-architecture.md`

---

## 1. 意图与理由

`farm_english`（阳光农场）是纯程序化建模的农场，动物/作物/农机全是代码拼出来的低多边形几何体。它的优点是轻、可动、有昼夜；缺点是"玩具感"，细节靠手写。

polyfork.dev 的 **Cozy Farm** kit 是一套免费（CC BY 4.0）、统一色板、真实米制、1m 网格的低多边形农场资产：60 个部件 + 官方拼好的 617 个摆放位（农舍、红谷仓、筒仓、风车泵、鸡舍、畜棚、温室、路边摊、大片耕地、果园、蜂箱、晾衣绳……）。它比手写农场更像"一个真的农场"，正好补上阳光农场的质感缺口。

**成功的样子：** 孩子说"再去一个农场看看"，小星英语老师调 `cozy_farm_english`，全屏展开一个官方布局的暖色农场；孩子点草垛、蜂箱、稻草人、奶桶，听发音、看解释；一次课 3–8 个词，回执带回词表，老师接着用 `english_quiz` 复测授星。

**与阳光农场的关系：** 并存，不是替换。阳光农场强调昼夜/下雨/动物走动，词表偏"农场生活"；暖阳农场是官方场景，词表覆盖 Cozy Farm kit 独有物件（蜂箱、稻草人、风车泵、奶桶、晾衣绳、堆肥堆、菜篮、园艺台……），两边只保留少量核心动物词。

---

## 2. 目标 / 非目标

### 目标

- 新增工具 `cozy_farm_english`，讲解型、**不授星**（与 `room_english` / `city_english` / `farm_english` / `airport_english` 一致）。
- 3D 场景**忠实复刻 polyfork 官方 617 个摆放位**（位置 / 绕 Y 旋转 / 倾斜 / 缩放），不自创布局。
- 5 个镜头分区：`overview` / `farmhouse_zone` / `barn_zone` / `field_zone` / `garden_zone`。
- **55 个可点击单词**（60 个部件去掉 5 种地面砖），每词一张单词卡：英文、音标、中文、儿童解释、例句、原生 TTS（先中文后英文，语速 0.8）。
- 轻量环境动画：风车泵叶轮转、鸡/鸭轻微啄食点头、灯笼轻微摇摆；不做昼夜、不做下雨、不做动物走动。
- 英文标签开关、词汇表、收集计数（跨会话累计）、「我学会了」完成回执。
- 全离线：模型、布局、代码全部打进 `rawfile/cozyfarm3d/`。

### 非目标

- 不做昼夜/天气（阳光农场有；本工具 v1 不做）。
- 不做动物沿路走动 / 回家动画（`farm-agents.js` 那套不复刻）。
- 不做授星、不做答题判定（星星由后续 `english_quiz` 给）。
- 不使用 polyfork 的 `.mjs` 源码模块、HD 版本或 `scene.glb` 整场景（授权/体积不允许）。
- 不改动阳光农场 `farm_english` 的任何行为。

### 反向目标（技术上成立也算失败）

- 断网白屏，或首屏没有任何加载进度提示。
- 点实体打不开单词卡 / 听不到发音。
- 包体增长超过 ~10MB。
- 场景与官方布局明显不一致（家具漂浮、穿模、比例错）。
- 署名缺失（CC BY 4.0 要求）。

---

## 3. 约束（已实测）

1. **ArkWeb 不能 XHR 读本地资源**：`resource://rawfile` 的 XHR 被 CORS 拒绝，`GLTFLoader.load('...glb')` 不可用。沿用 airport 的做法：GLB → base64 → `<script>` 注入 → `GLTFLoader.parse(arrayBuffer)`。
2. **three 固定 r128**：与 farm3d / city3d / room3d / airport3d 一致；`GLTFLoader` 已验证能解析 polyfork 导出的 GLB（含蒙皮）。
3. **r128 `MeshLambertMaterial` 不支持 `flatShading`**：统一用 `MeshPhongMaterial({ vertexColors: true, flatShading: true, shininess: 0, specular: 0 })`。
4. **kit 整包可下载**：`GET https://polyfork.dev/dl/kit-cozy-farm-cc979f.zip` 带免费账号 Bearer key 返回 200，55.8MB，含 60 个部件 GLB（合计 15.7MB）+ `scene.glb`（36.3MB 成品整场）+ `LAYOUT.json` + `kit.json` + `LICENSE.txt` / `CREDITS.txt`。整包只用于**构建期取数**，`scene.glb` 不直接进包。
5. **布局来源 = `scene.glb`（不是 `LAYOUT.json`）**：`scene.glb` 根节点 `kit-composition` 下有 **617 个直接子节点，名称与 60 个部件 key 一一对应**（外加 1 个 `island`），变换在节点 `matrix` 里（column-major，可分解出 x/y/z + 旋转 + 缩放）。构建期从它推导 `cozy-layout.js`——`scene.glb` 明确属于 CC BY 4.0 的"whole-kit scenes included"，而 `LAYOUT.json` 属于"text and data published beside the models"，不在 CC BY 覆盖范围。**因此不读、不转、不内嵌 `LAYOUT.json`**。单位米、Y-up、右手系；`kit.json.terrain=false`，地面用 kit 色 `#95aa5d` 自铺。
6. **GLB 里的 `params` 无法复现**：`params`（seed / season / colorway）是程序化生成参数；我们用的是烘焙好的 GLB，因此所有部件呈现 GLB 默认变体。位置/旋转/缩放仍 100% 还原。**这需要在文档与 credits 里写明"变体未复现"**。
7. **动物 GLB 体积被动画支配**：chicken 1.16MB / cow 1.45MB / sheep 1.51MB 等，单个网格只有 ~2.5k 三角形，绝大部分是 Idle/Walk/Run 动画关键帧。实测 60 个部件 GLB 合计 14.92MB，其中动画 5.88MB、NORMAL 2.10MB；剥离后 **6.94MB 原始 / ~9.5MB base64**。
8. **授权**：GLB 为 CC BY 4.0（可自托管、需署名、需说明改动），**"baked variants and whole-kit scenes included"**——所以从 `scene.glb` 推导布局是允许的；但 "the text and data published beside the models" 不在 CC BY 内，**`LAYOUT.json` 及 `/api/kits/{id}/layout` 的返回不能内嵌进产品**。`.mjs` 源码与 HD 版不在 CC BY 范围内，不得自托管。
9. **polyfork CDN 慢且抖**：单文件偶发超时；脚本必须可重跑、带重试。kit zip 是单文件，优先整包下载一次。

---

## 4. 方案对比

### 4.1 布局来源

| 方案 | 说明 | 取舍 |
|------|------|------|
| **A. 官方 617 位布局（已选）** | 构建期从 zip 里的 `scene.glb` 解析 `kit-composition` 的 617 个子节点变换，转成 `cozy-layout.js` 内嵌 | 场景就是官方原样，最好看、最省事、可复现；布局数据只含部件 key + 变换，不含 polyfork 的 LAYOUT 文本/数据 |
| B. 自己按 1m 网格摆 | 像 airport 一样手摆 60 类部件 | 工作量大，观感大概率不如官方；没有理由做 |
| C. 直接用 `scene.glb` | 36MB 成品整场 | 超预算 2 倍以上，且整场是一个不可拆的 mesh，点击无法定位实体 |

### 4.2 资产处理方式

| 方案 | 说明 | 取舍 |
|------|------|------|
| A. 原样 GLB | 60 个 GLB 全留动画 | 体积 ~16MB 原始 / 21MB base64，超预算 |
| **B. 剥离动画 + 法线（已选）** | 构建期重写 GLB：丢掉 `animations` 与 `NORMAL`，保留几何/顶点色/蒙皮绑定姿势；法线由 `flatShading` 的 shader 导数提供 | **实测**剥离后 6.94MB 原始 / ~9.5MB base64（属性只剩 POSITION 2.1 + COLOR_0 2.1 + JOINTS 0.56 + WEIGHTS 1.11 + 索引），落在 ~10MB 预算内；动物保持绑定姿势静止 |
| C. 用 preview GLB（CDN 单文件） | airport 的做法 | 仍然带动画时省得有限；且要 60 次慢下载 |

> **骨骼定为"保留 skin、删动画"**（不做绑定姿势烘焙）：skin 本身只占 ~0.03MB，动物以绑定姿势渲染；`verify_glb.mjs` 断言 `animations === []` 且每个蒙皮网格仍能解析。只有实测出现骨骼炸开时才升级为"构建期烘成静态网格"，届时动物可并入 InstancedMesh（省 ~25 个 draw call）。

### 4.3 渲染组织

- **纯静态部件**：按 airport 的 `mergeStaticMeshes` 合并成单一几何，再用 **`THREE.InstancedMesh`** 按 placement 铺开。
- **带 skin 的部件**（cow / pig / sheep / goat / chicken / duck / dog / farmer）**不能进 InstancedMesh**：按 placement 克隆（共 25 个：chicken 8、sheep 5、duck 4、cow/goat/pig/dog 各 2），保持绑定姿势。
- 需要环境动画的部件（`windpump-tower` 的 `fan-wheel` 叶轮、`chicken` / `farm-duck` 整组、`lantern`）保留独立克隆体。
- 全场 draw call 预估：静态 ~55 个 InstancedMesh + 25 个动物克隆 + 3 类动画件 ≈ 85，与 farm3d 同量级。
- 点击命中：`Raycaster` 对 InstancedMesh 取 `instanceId` → 查 `part → wordId` 映射；克隆体用普通 Mesh 命中。

---

## 5. 场景设计

### 5.1 官方布局（实测坐标，单位米）

```
        x ≈ -30 … 25,  z ≈ -21 … 17
   ┌──────────────────────────────────────────────┐
   │ 工具棚/柴堆/堆肥      畜棚      红谷仓 · 筒仓 │  z ≈ -17 … -7
   │ 农舍 · 晾衣绳 · 蜂箱            风车泵        │
   │ 菜园/苗圃      耕地（tilled soil 72 格）      │
   │ 石板路 · 木栈道 · 栅栏 · 大门                  │
   │                稻草人        温室 · 路边摊    │  z ≈ 6 … 13
   └──────────────────────────────────────────────┘
```

- 地面：kit 色 `#95aa5d` 的大平面（y = -0.05），其上按布局铺 5 种地面砖（石路 127 / 耕地 72 / 土 42 / 木栈道 28 / 草 9）。
- 边界栅栏 41 段 + 5 个大门；装饰性 `garden-rock` 28 个、`log-stump` 8 个照布局摆放。
- 光照：半球光 + 平行光（柔和暖色），不投阴影（与 airport 一致，避免移动端阴影开销）；用顶点色 + 一点点环境光差制造层次。

### 5.2 五个镜头分区

| focus | 目标点 (x, z) | 半径 | 覆盖的词 |
|---|---|---|---|
| `overview` | (0, 0) | ~55 | 全部 |
| `farmhouse_zone` | (-17, -8) | ~18 | farmhouse、clothes_line、potting_bench、hand_pump、tool_shed、beehive、well、lantern |
| `barn_zone` | (14, -11) | ~18 | barn、silo、windpump、chicken_coop、stable、tractor、trailer、hay、milk_churn、water_trough、feed_sack、crate |
| `field_zone` | (-3, 2) | ~22 | wheat、corn、turnip、strawberry、tomato、pumpkin、scarecrow、hoe、basket、watering_can、seedling、compost |
| `garden_zone` | (18, 8) | ~18 | greenhouse、farm_stand、flower、sunflower、apple_tree、plum_tree、berry_bush、mushroom、stump、rock、firewood |

> `fence` / `gate` / `signpost` / 动物 / `farmer` 归 `overview`（农场各处都有）。

### 5.3 环境动画（轻量）

| 对象 | 动画 | 实现 |
|---|---|---|
| 风车泵 | 叶轮匀速转 | 节点 `fan-wheel` `rotation.z += 0.6 * dt` |
| 鸡 / 鸭 | 轻微啄食点头 | 整组 `rotation.x` 正弦 ±0.06，错相位 |
| 灯笼 | 微摆 | `rotation.z` 正弦 ±0.04 |
| 其它 | 静止 | — |

全部不依赖 GLB 动画轨道，因此可以安全剥离动画数据。

---

## 6. 单词表（55 词）

字段与 `farm-data.js` 一致：`id / word / phonetic / zh / kidDefinition / example / category / zone`。
单词与部件一一对应（60 部件 − 5 地面砖）。分类沿用：`places / animals / crops / machines / nature / people`。

| category | 数量 | 词（id） |
|---|---|---|
| places | 16 | farmhouse, barn, chicken_coop, stable, tool_shed, greenhouse, silo, windpump, well, farm_stand, fence, gate, signpost, beehive, clothes_line, lantern |
| animals | 7 | cow, pig, sheep, goat, chicken, duck, dog |
| crops | 8 | wheat, corn, turnip, strawberry, tomato, pumpkin, hay, seedling |
| machines | 12 | tractor, trailer, wheelbarrow, watering_can, hoe, milk_churn, crate, feed_sack, water_trough, hand_pump, potting_bench, basket |
| nature | 11 | apple_tree, plum_tree, berry_bush, sunflower, flower, mushroom, rock, stump, firewood, compost, scarecrow |
| people | 1 | farmer |

- 每词写儿童向中文解释 + 一句 5–8 词的英文例句（与 `farm-data.js` 同风格）。
- 中文名示例：farmhouse 农舍、barn 红谷仓、chicken_coop 鸡舍、stable 畜棚、tool_shed 工具棚、greenhouse 温室、silo 粮仓塔、windpump 风车泵、well 水井、farm_stand 路边摊、beehive 蜂箱、clothes_line 晾衣绳、milk_churn 奶桶、feed_sack 饲料袋、water_trough 水槽、hand_pump 压水泵、potting_bench 园艺台、basket 菜篮、seedling 幼苗、scarecrow 稻草人、compost 堆肥堆、firewood 柴堆、stump 树桩、rock 石头、hay 干草捆、plum_tree 李子树、berry_bush 浆果丛。

---

## 7. 交互

1. **点实体**：镜头平滑靠近（保持当前视线方向），打开单词卡；卡片含 `word / phonetic / zh / kidDefinition / example`，两个按钮「🔊 英文」「🔊 中文」走原生 TTS（先中文后英文自动连读一次），点卡片外关闭。
2. **英文标签**：开关后场上显示 55 个词的英文小标签（跟随 3D 投影），同一个词只显示一次（取最靠近镜头的 placement）。
3. **词汇表**：按 6 个分类分组，点词自动飞镜头 + 打开卡片。
4. **已收集**：`cozyfarm.discovered.v1` 存 localStorage（与 farm 同款），跨会话累计；顶部显示「已收集 N/55」；onReady 时上报历史 id 给原生。
5. **分区标签**：5 个 tab 切镜头；`words` 参数命中时自动切到该词所在分区。
6. **我学会了**：底部按钮，回执 `{completed:true, explored_count, words:[本次点开的 id]}`；探索 0 个词时按钮禁用。
7. **加载**：复用 farm 的加载屏（进度 N/60），失败显示重试。

---

## 8. 工具契约

### 8.1 参数（`config/BuiltinTools.ets`）

```jsonc
{
  "skill_key": "english_vocab",            // 必填，固定值
  "focus": "overview|farmhouse_zone|barn_zone|field_zone|garden_zone",  // 可选
  "words": ["beehive","scarecrow","milk_churn"]                        // 可选，≤8，去重，白名单 id
}
```

工具描述里必须写清与 `farm_english` 的分工：**阳光农场 = 昼夜/天气/动物走动；暖阳农场 = 官方 Cozy Farm 布局与独有物件**；并且 `⚠️ 严禁` 负例（参数里不要塞 `time_of_day` / `weather`，本工具不接受）。

### 8.2 预校验（`utils/CozyFarmEnglishValidation.ets`）

纯函数，返回 `{ok, error?, view}`：

- `skill_key` 必须是 `english_vocab`；
- `focus` 必须是 5 个分区之一（缺省 `overview`）；
- `words` 必须是字符串数组、≤8、去重、全部命中 55 词 id 白名单；
- 失败返回 `validation_failed` + `should_retry: true` 给 LLM 自行修正（与 farm/airport 同范式）。

### 8.3 回执（`ToolExecutionService.handleCozyFarmEnglish`）

```ts
interface CozyFarmEnglishAnswerPayload {
  completed: boolean
  cancelled: boolean
  explored_count: number
  words: string[]        // 本次会话实际点开过的词 id
  skill_key: 'english_vocab'
}
```

讲解型：`computeStars` 不新增活动类型（不授星），`ToolExecutionService` 里 `taughtOnly` 集合加入 `cozy_farm_english`；`LedgerExtractUtils` 按 `words[]` 下划线转空格入账（照抄 airport 分支）。

---

## 9. 资产管线（`tools/cozy-farm-assets/`）

```
tools/cozy-farm-assets/
  fetch_kit.py      # POLYFORK_API_KEY 下载 kit zip → raw/kit/{*.glb, scene.glb, kit.json, LICENSE.txt}
                    # 重跑安全；zip 缺失/损坏时报错退出，不静默回退
  strip_glb.py      # 重写 GLB：删 animations / NORMAL，保留几何、顶点色、skin；输出 raw/stripped/
  verify_glb.mjs    # node + three r128 逐个 parse，断言 mesh 数/三角形数/animations 为空
  build_layout.py   # raw/kit/scene.glb 的 kit-composition 617 子节点 → cozy-layout.js
  pack.py           # stripped GLB → base64 JS + models-manifest.js + credits.txt
  word-parts.json   # 唯一手维护文件：wordId ↔ part key ↔ 分类/分区（55 条）
  placement-fixes.json  # 可选：官方布局确有穿模时的逐条微调（见 §11）
  raw/              # git-ignored
```

- **Key 不落盘**：脚本只从环境变量 `POLYFORK_API_KEY` 读取。key 由项目所有者线下提供、只在本机一次性构建时使用；仓库、README、CI 配置里都不出现 key 值。缺 key 时 `fetch_kit.py` 直接 fail 并提示用法。
- build 顺序：`fetch_kit.py` → `strip_glb.py` → `verify_glb.mjs` → `build_layout.py` → `pack.py`。
- `build_layout.py` **只读 `scene.glb`**，不读 `LAYOUT.json` 也不调 `/layout` API（授权边界见 §3.8）。输出只是一组 `{part, x, y, z, ry, rx, rz, s}`，不含 polyfork 的文本/数据。
- `strip_glb.py` 逐部件记录剥离前后字节数并汇总；断言总和落在 6–8MB。
- `pack.py` 在某个词的模型缺失时**拒绝构建**（与 airport 同策略），并生成 `credits.txt`：

```
3D models: Polyfork Cozy Farm Kit (https://polyfork.dev/kit/cozy-farm-cc979f)
License: CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/)
Source: the kit's whole-kit scene (scene.glb); placements read from its node
transforms. polyfork's LAYOUT.json data is not used or redistributed.
Changes: bundled offline as base64, repacked as JS data files, animations and
normals removed, rendered with flat shading, authored variation knobs (season /
colorway / seed) not reproduced.
<每个部件的 asset 页 URL 一行>
```

---

## 10. ArkTS 组件与触点

### 10.1 新文件

| 文件 | 角色 |
|---|---|
| `components/cozyfarm/CozyFarmEnglishCard.ets` | Web 容器卡片（镜像 `AirportEnglishCard`，去掉昼夜/天气，保留 word 卡、词汇表、TTS、回执、`largeSize`） |
| `utils/CozyFarmEnglishValidation.ets` | 参数预校验 + `resolveCozyFarmView` |
| `entry/src/ohosTest/ets/test/utils/CozyFarmEnglishValidation.test.ets` | hypium 用例（≥15 条） |
| `resources/rawfile/cozyfarm3d/` | `index.html` + `assets/`（`cozy-app.js` / `cozy-scene.js` / `cozy-data.js` / `cozy-layout.js` / `models/` / `models-manifest.js` / css / `vendor/`） |

### 10.2 修改文件（11 处触点）

| 文件 | 改动 |
|---|---|
| `utils/SearchToolIdentityUtils.ets` | `COZY_FARM_ENGLISH_TOOL_ID` + `isCozyFarmEnglishFunctionName` + 汇总判定 |
| `config/BuiltinTools.ets` | schema + executor + 注册（紧跟 `airport_english`） |
| `services/ToolExecutionService.ets` | `handleCozyFarmEnglish` 特殊路径 + `taughtOnly` 集合 |
| `utils/ToolIconMapping.ets` | 工具图标映射 |
| `models/AssistantModels.ets` | default 锁定列表 + `kids_english` 锁定列表 + 两段提示词 |
| `components/MessageBubble.ets` | 7 处挂载（内联/横幅/步骤/已完成词条） |
| `pages/ChatPage.ets` | 全屏 sheet 状态（toolCall / answered / dismiss payload） |
| `components/chat/ChatMessageListSection.ets` | 消息列表放行 |
| `utils/LedgerExtractUtils.ets` | `cozy_farm_english` 入账 |
| `CLAUDE.md` + `.claude/rules/teaching-architecture.md` | 工具表/锁定数/触点说明 |
| `docs/superpowers/specs/…` / plan | 本文件 + 实施 plan |

---

## 11. 测试

- **纯函数**：`CozyFarmEnglishValidation` 的 focus/words/skill_key/去重/超限/空串/非 JSON 分支；`resolveCozyFarmView` 映射；hypium 跑。
- **布局纯函数**（把 `cozy-layout.js` 的生成逻辑与分区判定抽到 Python/JS 构建脚本 + node 断言）：617 条 placement 全部命中 60 个 part；55 个词全部有模型；5 个分区目标点落在布局 bbox 内。
- **布局基线 + 补丁**：`build_layout.py` 断言**原始** 617 条与 `scene.glb` 完全一致；若 `placement-fixes.json` 存在，按 `{index, dx?, dy?, dz?, dry?, ds?}` 叠加，并断言补丁条目 ≤20、索引合法。验收以"原始 617 条 + 已登记补丁"为准，不允许未登记的漂移。
- **GLB 校验**：`verify_glb.mjs` 断言每个部件 mesh 数 ≥1、三角形数 >0、`animations` 为空；蒙皮部件仍带 `skins`。
- **CLI 构建**：`hvigorw assembleHap` clean 通过；新 `.ets` 文件需要被真实 import（否则不参与编译）。
- **手动**：真机/模拟器打开卡片，点 3 个实体听发音、切 5 个分区、开词汇表、提交回执。

---

## 12. 风险与缓解

| 风险 | 影响 | 缓解 |
|---|---|---|
| 剥离动画后骨骼模型姿势异常 | 动物炸开 | 先跑 `verify_glb.mjs` + 场景截图；退路是把绑定姿势烘成静态网格 |
| InstancedMesh 顶点色/材质在 r128 上的行为差异 | 全场变白或黑 | 先做 1 个部件的 spike；不成立则退回「按部件合并 + 多次 draw」 |
| base64 总量超 10MB | 包体膨胀 | 剥离法线/动画；必要时再把 5 种地面砖换成程序化平面 |
| `params` 变体未复现，场景与官网图片不完全一致 | 观感差异 | 文档 + credits 明示；不影响教学 |
| 两个农场工具让 LLM 选择困难 | 调错工具 | 工具描述写死分工与负例；提示词各写一句"什么时候用哪一个" |
| 官方布局某些部件互相穿插（GLB 默认变体尺寸略不同） | 局部穿模 | 目视检查 5 个分区；只在必要时用 `placement-fixes.json` 登记微调（x/z/旋转/缩放都允许，不只 y），上限 20 条 |

---

## 13. 验收清单

- [ ] `cozy_farm_english` 在 default 与 kids_english 都锁定可用，自定义助手不可用
- [ ] 场景为官方 617 位布局，5 个分区镜头正确
- [ ] 55 个实体全部可点，单词卡字段完整，TTS 先中后英
- [ ] 词汇表 / 英文标签 / 已收集计数 / 「我学会了」回执工作
- [ ] 坏参数返回 `should_retry`，不渲染坏卡
- [ ] credits.txt 完整、App 内可见署名
- [ ] 断网可用；包体增长 ≤10MB
- [ ] hypium 校验用例全绿；clean `assembleHap` 通过
- [ ] CLAUDE.md / teaching-architecture.md 工具表已更新

---

## 14. 交给实施者的决定

- 具体相机目标点/半径按实测微调（本文件的数值是起点）。
- 环境动画幅度（点头角度、叶轮转速）按观感调。
- 标签层用 DOM 投影还是 canvas sprite，按性能选（farm 用 DOM）。
- 是否给 5 种地面砖做程序化替代，取决于最终包体。
