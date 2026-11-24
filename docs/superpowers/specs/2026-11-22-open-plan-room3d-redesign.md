# room_english 3D 全屋重构：Open Plan 布局（CC BY 单件 + 自建外壳）

**日期：** 2026-11-22
**状态：** 设计稿 v2（v1 假设官方 `scene.glb` 可分发，已被授权核查推翻）
**范围：** `room_english` 工具的 Web 3D 场景（`rawfile/room3d/`）与配套词表/校验/工具 schema；不含原生卡片壳与 TTS 桥的接口变更
**前置：** `.claude/rules/teaching-architecture.md` §4、CLAUDE.md「工具调用与互动卡片」

---

## 1. 背景与意图

当前仓库里的 `room3d` 还是旧的 76 件手搭四居室（客餐厅/儿童房/主卧/阳台）。用户否定了这套设计，要求：

> 重做 3D room，直接使用 polyfork 的 **Open Plan**，使用他们的布局，内容从 Open Plan 提取单词。

polyfork 的 Open Plan 是官方整屋构图（281 个落点 / 61 个部件，单层），也就是用户贴的那张等距渲染图。目标是让 WebView 里的场景和这张图**同构**：同样的房间关系、同样的家具、同样的行走动线。

今天早些时候的一版两楼层实现只保留在 `entry/build/.../room3d`（已备份到 `tools/open-plan-assets/recovered-2floor/`）。它的渲染器、单词卡、词汇表、引导课程（带逛 + 听词找物）都可以复用，**要换掉的是布局、场景几何和词表来源**。

## 2. 授权核查（决定方案）

| 素材 | 实际许可 | 能否打进 App |
|---|---|---|
| 61 个单件部件 GLB（`fridge-freezer.glb` 等） | `CC-BY-4.0 OR LicenseRef-Polyfork`，**选 CC BY** | ✅ 可修改/打包/商用，需署名并说明修改 |
| `scene.glb`（官方整屋构图，9.9MB） | 文件内 `asset.copyright` 明确写 **“Polyfork licence, not CC BY”** | ❌ 不走 CC BY；本次不使用、不分发 |
| `LAYOUT.json` / `PARTS.json` / `*.mjs` | “Everything else” 仅 Polyfork licence | ❌ 本次不使用、不分发 |
| 官方渲染图 / 平面图 | 作为视觉参考 | ✅ 只做参考，不复制文件 |

**结论：** 用 CC BY 的单件模型，加上我们自己按官方平面图复刻的墙体、门窗和家具落点。这样房间关系与用户给的图一致，并且法律边界干净；代价是门窗（官方 `.mjs` 参数化变体）要用我们自己的几何近似。

`recovered-2floor/credits.txt` 的两层版本已经是这个写法（“Room composition is our own; polyfork LAYOUT.json is not used or redistributed”），本次沿用并对齐。

## 3. 目标 / 非目标

**目标**

1. 房间关系与官方平面图一致：厨房、餐厅、客厅、楼梯与过道、主卧、浴室、书房；家具种类、数量和相对位置对齐。
2. 可点单词从 Open Plan 部件提取：家具 + 设施共 **55 个词**（排除墙、地板、天花板、踢脚线、檐口这 6 类建筑构件）。
3. 建筑外壳（墙、地面、门窗、楼梯）由我们自己程序化生成，视觉上接近官方图的米白墙 + 木地板 + 大窗。
4. 复用现有 `room_english` 教学链路：点物即读（原生 TTS，先中文后英文）、单词卡、词汇表、已收集点阵、`lesson` 引导课程、`我学会了` 回执（不授星）。
5. 原生侧 `focus` / `words` 枚举、预校验、工具 schema、文档与测试全部同步到新的 55 词 / 7 分区。

**非目标**

- 不给官方 `scene.glb` 做 1:1 烘焙；不读取/分发 `LAYOUT.json` 或 `.mjs`。
- 不做第一人称「走进去」。本次保证俯瞰探索 + 课程链路；原 v1 的 walk 相机不迁移。
- 不做昼夜/天气/会动的角色。
- 不改星星奖励：`room_english` 仍是讲解型，不授星。
- 不追求逐件颜色与官方 colorway 完全一致；用统一光照 + 必要的少量重着色达到“像同一套房子”的观感。

## 4. 数据事实（已实测）

官方 kit `open-plan-b2ebd3` 的 zip 已拉到 `tools/open-plan-assets/raw/kit/`（git-ignored，仅作参考/量尺）：

- 61 个部件（zip 里是短名，如 `fridge-freezer.glb`；API 里带 id 后缀，如 `fridge-freezer-fb9b5a`）。
- 91,764 三角面 / 275,292 顶点（整屋 281 落点合计；我们只取家具部分，约 60k 三角面）。
- 1m 网格，地面顶面 y=0.05；墙高 2.6m，门洞 2.1m。
- 官方平面图的房间与家具位置已量出（见 `docs/superpowers/specs/` 引用的平面图；实现时手写进 `room-layout.js`）。

分区（按墙体与家具聚类）：

| 分区 | 范围 (x / z) | 代表部件 |
|---|---|---|
| kitchen | -6.2..-1.9 / -5.2..-1.1 | 岛台、橱柜、台面、水槽、灶台、抽油烟机、烤箱塔、冰箱、洗碗机、高脚凳、垃圾桶、置物架 |
| dining | -2.0..2.2 / -5.2..-1.0 | 餐桌、4 把餐椅、餐边柜、盘子 |
| living | -6.2..-1.2 / -1.0..5.2 | 沙发、单人沙发 ×2、茶几、电视、电视柜、书架、落地灯、边几、地毯、靠垫、窗帘、绿植 |
| stairs / hall | -1.2..2.1 / -1.0..5.2 | 楼梯、栏杆、门 ×2、吊灯、收纳筐、挂画 |
| master | 2.1..6.2 / -5.2..0.1 | 床、床头柜 ×2、衣柜、五斗柜、梳妆镜、台灯、地毯 |
| bath | 2.1..6.2 / 0.1..3.1 | 浴缸、淋浴间、马桶、洗手台、镜柜、毛巾架、暖气片 |
| study | 2.1..6.2 / 3.1..5.2 | 书桌、办公椅、电脑显示器、文件柜、书架 |

## 5. 方案选择

| 方案 | 做法 | 取舍 |
|---|---|---|
| A. 官方 `scene.glb` 运行时加载 | 9.9MB GLB 打进包 | **授权不允许**（Polyfork licence，非 CC BY），且启动慢 |
| B. 官方 `scene.glb` 构建期烘焙 | 按词合并官方几何 | 同上，授权不允许 |
| C. CC BY 单件 GLB + 自建外壳 + 手写布局 | 55 个 CC BY 家具/设施部件（61 个部件里排除 6 类建筑构件）+ 我们自己的墙/地板/门窗 + 按官方平面图手写落点 | 法律干净；房间关系与图一致；门窗/colorway 是近似。可复用 recovered-2floor 的渲染/课程代码。**选 C** |

## 6. 构建管线

新增/整理脚本（`tools/open-plan-assets/`，`raw/` 全部 git-ignored）：

1. `fetch_parts.py`：从 `word-parts.json` 的 55 个 part 出发，走 `https://polyfork.dev/cdn/{id}.glb` 下载（**无需 key**）到 `raw/glb/`。不再依赖 kit zip / API key；`fetch_kit.py` 保留作人工量尺用，并修正 `EXPECTED_GLB = 61`。
2. `strip_glb.py`（参考 cozy-farm）：去动画、去法线（运行时按需重建或保留法线的精简量化），输出 `raw/stripped/`。
3. `pack.py`：base64 打包到 `entry/src/main/resources/rawfile/room3d/assets/models/*.js` + `models-manifest.js`（沿用 recovered-2floor 的格式与解码器）。
4. `word-parts.json`：**唯一手写词表**，55 条 `{part, id, word, phonetic, zh, kidDefinition, example, room}`；英文/音标/释义/例句复用 `recovered-2floor/assets/room-data.js` 的 61 条里能对上的内容。
5. `room-layout.js`（手写）：墙体线段/门洞/窗洞/楼梯/55 个词条的落点（`x,z,ry,lift,onTop`）。坐标按官方平面图 1m 网格量出；外壳与家具分离。
6. `credits.txt` 重写：
   - “3D models: Polyfork Open Plan Kit … CC BY 4.0”
   - 55 行逐件署名（沿用 `raw/kit/CREDITS.txt`）
   - “Room composition (single-storey wall/floor layout and furniture placement) is our own, derived from the kit's public plan and renders; polyfork's `scene.glb`, `LAYOUT.json`, `PARTS.json` and `.mjs` modules are not used or redistributed.”

## 7. 运行时（`rawfile/room3d/`）

保留/改写：

| 文件 | 动作 |
|---|---|
| `index.html` | 改标题、顶栏（8 个分区标签：全屋 / 厨房 / 餐厅 / 客厅 / 楼梯 / 主卧 / 浴室 / 书房）、引导文案、统计数字（55 词） |
| `assets/room.css`、`room-panel.css`、`room-dialogs.css`、`room-host.css` | 复用 recovered-2floor，标签数量/文案微调 |
| `assets/room-data.js` | 重写：55 词 + 7 分区 + 全屋/分区镜头 + 调色板 |
| `assets/room-shell.js` | 改写 recovered-2floor 的外壳：单层 12m × 10m，官方平面图的墙段/门洞/窗洞（`wallRun` + `glazing` 已有），楼梯 + 平台栏杆，无二楼楼板/天花板 |
| `assets/room-layout.js` | 重写为官方平面图的单层落点（55 词 + 外壳尺寸） |
| `assets/room-scene.js` | 复用 recovered-2floor：部件加载/合并/实例化/拾取/标签/高亮/阴影；删掉楼层与二楼逻辑；灯光改为 KIT.md 推荐配方 |
| `assets/room-app.js` | 复用：分区标签/词汇表/点阵/单词卡；**删除 Web 侧 lesson 状态机**（见 §9） |
| `assets/part-bounds.js`、`models-manifest.js`、`assets/models/` | 由新管线生成 |
| `assets/vendor/GLTFLoader.js` | 保留（解析 CC BY 部件 GLB） |

渲染要点：

- 部件按 part 分组，落点用 `InstancedMesh`（同 part 多实例）或单 `Mesh`；每个实例 `userData.wordId`，拾取时映射到词条。多落点词条一起高亮。
- 外壳按朝向分组（北/西/内隔墙），每帧隐藏「面向相机」的外墙，保证看到室内；南/东保持敞开（娃娃屋）。
- 光照按 KIT.md：**不开 ACES**（`NoToneMapping` + sRGB 输出）+ Hemisphere + 暖主光 + 冷补光 + 轻 rim；主光投影 PCFSoft。**不整体提饱和/压亮**——官方顶点色就是最终色；如果某件家具和墙糊在一起，优先靠阴影和材质微调（`syncless`/`shininess`），少动顶点色。
- 透明玻璃：`transparent + depthWrite:false`，不投影。

## 8. 单词与教学数据

- `word-parts.json` 是唯一词表源：55 个词（部件 → 单词一一对应；`area-rug`→`carpet`、`wool-rug`→`rug` 等按英文习惯命名）。
- 房间归属按 `word-parts.json` 手写（多落点词如台灯/挂画/收纳筐按主落点归房），不按坐标自动猜。
- 点物即读：Web → `RoomNativeBridge.speak(zh/en)` → 原生 TTS（先中文后英文，语速 0.8）。
- 课程：**原生 `RoomEnglishCard` 是唯一状态机**（tour / task / summary / answered）。Web 只暴露 `select / setRoom / prepareFind / setAutoSpeak / getDiscovered / ids`；删除 recovered-2floor 里不可达的 `startLesson`/`onLessonDone`/lesson-bar。
- `我学会了` 回执带 `completed / explored_count / words / focus / lesson`。
- 词汇表 + 已收集点阵（本会话内有效）保留。

## 9. 原生触点同步（必须一起改）

| 文件 | 改动 |
|---|---|
| `utils/RoomEnglishValidation.ets` | `ROOM_OBJECT_IDS` 改为 55 个新 id；`FOCUS_MODES` = `all / kitchen / dining / living / stairs / master / bath / study`；`resolveRoomEnglishView` 直接返回分区名；注释与错误提示同步 |
| `components/room/RoomEnglishCard.ets` | `ROOM_OBJECT_TOTAL = 55`；标题/说明/分区映射；`focusRoom()` 不再有 `main/child/balcony` 特例 |
| `config/BuiltinTools.ets` | `room_english` schema 的 `focus` 枚举、`words` 描述、工具描述文本（场景说明 + 55 词 + 7 分区） |
| `models/AssistantModels.ets` 等提示词 | 只改提到「四间房/76 件/阳台」的措辞（如存在） |
| `CLAUDE.md`、`.claude/rules/teaching-architecture.md` | `room_english` 行重写为 Open Plan 布局 / 55 词 / 7 分区 |
| `CHANGELOG.md` | 新增一条 |
| `scripts/verify-room3d-data.mjs` | 重写为一致性回归：词表 ↔ layout ↔ part-bounds ↔ Validation ↔ BuiltinTools ↔ 卡片总数；几何断言（bbox 落在房内、房间覆盖、无重叠穿透、门洞在墙段空档） |
| `entry/src/ohosTest/.../RoomEnglishValidation.test.ets` | 更新 id/focus 断言 |

## 10. 验收

- [ ] 打开 `room_english` 后，房间关系与用户给的官方图一致：厨房/餐厅/客厅/楼梯/主卧/浴室/书房位置一致，家具种类与数量对齐。
- [ ] 首开加载 ≤ 2s（真机/VM 观感），draw call ≤ 80，三角面 ~60–90k。
- [ ] 8 个分区标签都能把镜头对准对应房间；全屋视角默认。
- [ ] 55 个词都能点开单词卡并朗读；多落点词高亮全部实例。
- [ ] 词汇表 / 已收集点阵 / 原生引导课程 / `我学会了` 回执全部工作；Web 侧没有第二套 lesson 状态机。
- [ ] `focus` / `words` 非法值仍返回 `should_retry`。
- [ ] `scripts/verify-room3d-data.mjs` 通过；`hvigorw assembleHap` 通过。
- [ ] 无头 Chrome 截图（swiftshader）与官方图并排比对；credits 明确列出 CC BY 与“布局是我们的”。

## 11. 风险与缓解

| 风险 | 缓解 |
|---|---|
| 官方 colorway / 门窗变体无法复制，观感比截图平 | 自建大窗 + 玻璃 + 窗框；必要时对少数部件做重着色（CC BY 允许，credits 说明修改） |
| 体积：55 个 GLB base64 约 3.0MB → 打包后 ~4.0MB | 与 airport3d（16MB）/christmas3d（14MB）同量级；沿用 recovered-2floor 的压缩 |
| 手写 55 个落点容易穿墙/重叠 | `verify-room3d-data.mjs` 做 bbox/重叠/门洞回归；无头截图人工比对 |
| 外壳与官方图的墙线不完全一致 | 以房间关系和家具动线为准；墙面纹理/颜色取 kit palette |
| 授权表述 | credits 明确：模型 CC BY 4.0（已修改），布局是我们的，未分发 `scene.glb`/`LAYOUT.json`/`.mjs` |

## 12. 留给实现的决定

- 具体相机的 `theta/phi/radius` 数值在构建后按实际画面微调。
- 外壳近侧墙剔除按整组还是单面墙，按真机观感定。
- 词条的 `kidDefinition` / `example` 可以在实现时润色，但词 id 与房间归属以 `word-parts.json` 为准。
- 是否对少数部件（冰箱/床品/沙发）做轻量重着色以贴近截图，按并排截图结果定。
