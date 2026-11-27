# 3D 工地英语探索（construction_site_english）设计

**日期：** 2026-11-26
**状态：** 已实现（分支 `feature/construction-english`，基于 `sensenlearning`@08eca99）
**范围：** 新增 `construction_site_english` 讲解型工具——给小星英语老师（`kids_english`）与小星老师（`default`）用的 3D 建筑工地英语探索卡；3D 模型取自 polyfork.dev 的 Construction Site kit
**前置文档：** `.claude/rules/teaching-architecture.md`、`docs/superpowers/specs/2026-11-20-airport-english-design.md`

---

## 1. 意图与理由

孩子学 excavator / crane / truck / cone / mud 这类"工地"词汇时，图片太薄。机场（`airport_english`）已经证明：一个可环视、可点击、有声音的 3D 小世界，能把"点一下 → 听到中文意思 → 再听到英文单词"变成孩子愿意反复玩的探索。

工地是同一类场景里对 5–7 岁孩子吸引力最强的一个：挖掘机、塔吊、搅拌车天然吸引孩子。本工具**原样复用机场的交互范式**（点实体 → 单词卡 → 原生 TTS → 收集护照 → 我学会了），场景、模型、词表全部换成工地；模型不自制，直接取 polyfork Construction Site kit 的 CC BY 4.0 部件。

**成功的样子：** 孩子说"我想看挖掘机"，小星英语老师调 `construction_site_english`，全屏展开一个能转、能点、能听发音的工地；一次课点开 3–8 个词，回执带回本次词表，老师接着用 `english_quiz` 复测并授星。

---

## 2. 目标 / 非目标

### 目标

- 新增工具 `construction_site_english`，讲解型、**不授星**（与 `airport_english` 等一致）。
- 一个可自由环视的工地场景，5 个镜头分区：`overview` / `crane_zone` / `dig_zone` / `truck_zone` / `cabin_zone`。
- 50 个可点击实体，每实体一张单词卡：英文、音标、中文、儿童解释、例句、原生 TTS（先中文后英文，语速 0.8）。
- 场景是"活的"：挖掘机挖土、塔吊回转、搅拌筒转动、车辆沿运输路行驶。
- 英文标签、词汇表、收集护照、跨会话累计收集、按熟悉度轮换的开场词、「我学会了」完成回执。
- 全离线：模型与代码全部打进 `rawfile/construction3d/`。

### 非目标

- 不做昼夜/天气切换；不做施工流程剧情/任务链。
- 不做授星、不做答题判定（星星由后续 `english_quiz` 给）。
- 不做内嵌视频、不做语音识别。
- 不使用 polyfork 的 `.mjs` 源码模块、HD 版本与官方组合布局（授权见 §3）。

### 反向目标（即使技术上成立也算失败）

- 联网才能打开，或断网白屏。
- 孩子点一个实体却听不到发音 / 打不开单词卡。
- 人物以 T 字姿势出现，或枢轴动画把模型撕开。
- 署名缺失（CC BY 4.0 要求）。

---

## 3. 约束（已实测）

1. **ArkWeb 不能 XHR 读本地资源。** 与机场相同：GLB 以 base64 字符串放进 JS 文件，用 `<script src>` 加载，再 `GLTFLoader.parse(arrayBuffer)`。
2. **three 版本固定 r128（全局 `THREE`）。** 实测 r128 的 `GLTFLoader` 能解析这个 kit 的三类 GLB：纯静态（交通锥）、带命名枢轴（挖掘机 23 个网格）、蒙皮人物（10 个 skinned mesh + 31 关节）。
3. **使用 `preview_glb`。** 与正式版同几何 / 同三角形 / 同枢轴 / 同蒙皮，只去掉 `NORMAL`；统一 `MeshPhongMaterial({ flatShading: true })`。
4. **授权（逐文件核实）。** 每个 GLB 的 `asset.copyright` 内嵌一行 `… by Polyfork (https://polyfork.dev/asset/<id>), CC BY 4.0`；资产 API 的 `license` 字段写明网格文件 CC BY 4.0（需署名）或 Polyfork 许可二选一，`.mjs` 与 HD 仅 Polyfork 许可。kit 的官方组合只在整包 zip / `/api/kits/<id>/layout` 里，两者匿名访问均为 **401**，且仓库先例（`tools/open-plan-assets/README.md`）认定 `LAYOUT.json` 不在 CC BY 范围内。
5. **CDN 限速。** 每连接约 1–3 KB/s，且服务器忽略 `Range`；吞吐只能靠并发拉不同文件（`CONSTRUCTION_FETCH_WORKERS=24`）。
6. **枢轴即命名节点。** `rigged_parts` 给出名字、轴和行程范围（度 / 米）；0 是出厂姿态，不一定是收起姿态。实测：
   - 自卸卡车出厂时车斗翘起，`dump-body.rotation.x = +50°` 才放平（斗里带一车土）；
   - 高空作业车、剪叉升降车出厂即升起的工作姿态，保持不动；
   - 挖掘机：`boom` 负值抬起、`dipper` 正值收拢、`bucket` 正值收斗。
7. **人物没有动画片段。** 预览 GLB 带皮肤和骨骼但没有 clip，加载后是绑定位的 T 字姿势。场景代码 `relaxArms()` 把两条上臂绕身体前后轴下转 68°，得到垂手的 A 字站姿。
8. **`tick` 动画。** 少数静态件（钢筋、脚手架料堆、开沟机）带一条单轨道旋转 clip；轨道按节点 uuid 命名，克隆体会换 uuid，所以构建期改写成按节点名找。
9. **地面砖与沟槽。** kit 地面砖是 4m 模块、底面在 y=0、可行走顶面 0.06–0.11m；`open-trench-bay` 是一块 4×4 的土块，顶面 y=0、沟底 y=−1.7。地面必须为沟槽格开洞，否则洞口被地面盖住。

---

## 4. 方案对比

### A. 自有布局 + CC BY 单件模型（**已选**）

62 个部件逐个从 `/cdn/<id>-preview.glb` 下载，按 kit 公开的 4m 网格与尺度约定自己排布工地。

- 优点：授权干净（只用 CC BY 的网格）；不需要账号；与机场管线同一套做法。
- 缺点：布局要自己设计、自己调。

### B. kit 官方组合（否决）

整包 zip 里的 `scene.glb` + `LAYOUT.json`（252 个摆放位）。

- 优点：省掉布局工作，和官网效果图一致。
- 缺点：需要免费账号的 API key；`LAYOUT.json` 不在 CC BY 范围内，仓库先例明确不分发。

### C. 运行时直连 polyfork CDN（否决）

不打包，但必须联网；CDN 实测 1–3 KB/s，断网白屏。

---

## 5. 场景设计

### 5.1 俯视布局（x 向东，z 向南；单位米，4m 网格）

```
 z=-40  ━━━━━━━━━━━ 北侧围挡（支撑朝场内）━━━━━━━━━━━
          汽车吊          核心筒+三层钢架楼+脚手架   塔吊(30m塔身+转顶)
          (crane)         (steel_frame/floor/         │        泥地   挖掘机  土堆×3
 z=-34    伸缩臂叉装机     scaffolding)                          ┌──────┬──────────┐
          预制板/管料      ┌──── 混凝土垫层 ────┐               │ 泥地 │ 挖掘机 │ 土堆×3 │
                          │   环形运输路(碎石)  │  高空作业车   └──────┴──────────┘
 z= -6    混凝土泵车       └────────────────────┘  信号员/安装工   小挖掘机  翻斗车  推土机
          钢筋×3                                  搅拌车  货车   ━━━ 沟槽×3 钢板×2 ━━ 开沟机
 z=  0    ━ 铁丝网围栏 ━━━━━━━━━━━━━━━━━━━━━━━ 环形路南段 ━━━━━━━━      土建工人
          板房区（活动板房/移动厕所/工具柜/发电机/    ↑ 运输支路(碎石) ↑
 z= 14    水泥搅拌机/托盘×3/垃圾斗/负责人/测量员）   自卸卡车(停)     装载机
                                                      ↑            ↑
 z= 24                                             挖掘装载机   压路机
 z= 36    带顶通道×4   照明灯塔  告示牌   箭头牌  ━━ 洗轮池 ━━  红绿灯   ━ 东南段围挡
 z= 40  ───────────────────────── 大门 ──────────────────────────────
 z= 42  ················ 马路（破路面砖 + 沥青底）·······················
```

- **运输路**是绕楼垫层一圈的碎石环路 + 一条从大门进来的支路。两辆装饰车（搅拌车、自卸卡车）沿环路按弧长匀速行驶，转弯用切角 + Chaikin 圆角收在路面 4m 宽度内；另一辆小翻斗车在挖土区的小环上跑。
- **词目标是停着的那辆**，行驶的车是不可点的装饰——保证点词时镜头跟过去，东西不会被开走。

### 5.2 五个镜头分区

| focus | 镜头 | 覆盖的词 |
|---|---|---|
| `overview` | 东南高空斜俯视全工地 | 全部 |
| `crane_zone` | 塔吊与在建高楼 | tower_crane、crane、cherry_picker、scissor_lift、scaffolding、steel_frame、floor、banksman、steel_erector、rebar、concrete |
| `dig_zone` | 东侧挖土区 | excavator、mini_excavator、bulldozer、dumper、trencher、trench、steel_plate、soil_pile、groundworker、mud |
| `truck_zone` | 运输路与大门 | wheel_loader、backhoe_loader、dump_truck、mixer_truck、concrete_pump、lorry、telehandler、road_roller、wheel_wash、traffic_cone、traffic_light、barrier、arrow_sign、gravel、road |
| `cabin_zone` | 西南侧临建区 | site_cabin、tunnel、portable_toilet、hoarding、fence、light_tower、site_manager、surveyor、sign、toolbox、generator、cement_mixer、pallet、skip |

### 5.3 词表（50 个）

分类：machines 17 / site 11 / people 5 / tools 13 / ground 4。英文单词与模型一一对应，**不找替身**。

| id | 英文 | 中文 | 类别 | 模型（polyfork asset） |
|---|---|---|---|---|
| excavator | excavator | 挖掘机 | machines | tracked-excavator |
| mini_excavator | mini excavator | 小型挖掘机 | machines | mini-excavator |
| bulldozer | bulldozer | 推土机 | machines | crawler-bulldozer |
| wheel_loader | wheel loader | 轮式装载机 | machines | wheeled-loader |
| backhoe_loader | backhoe loader | 挖掘装载机 | machines | backhoe-loader |
| dump_truck | dump truck | 自卸卡车 | machines | articulated-dump-truck |
| dumper | dumper | 翻斗车 | machines | rigid-site-dumper |
| mixer_truck | mixer truck | 搅拌车 | machines | concrete-mixer-truck |
| concrete_pump | concrete pump | 混凝土泵车 | machines | concrete-pump |
| lorry | lorry | 平板货车 | machines | flatbed-delivery-lorry |
| telehandler | telehandler | 伸缩臂叉装机 | machines | telehandler |
| road_roller | road roller | 压路机 | machines | tandem-road-roller |
| trencher | trencher | 开沟机 | machines | chain-trencher |
| crane | crane | 吊车 | machines | mobile-crane |
| tower_crane | tower crane | 塔吊 | machines | tower-crane-top + tower-crane-mast ×2 |
| cherry_picker | cherry picker | 高空作业车 | machines | cherry-picker |
| scissor_lift | scissor lift | 剪叉式升降车 | machines | scissor-lift-platform |
| site_cabin | site cabin | 工地板房 | site | site-cabin |
| scaffolding | scaffolding | 脚手架 | site | scaffold-bay ×15 |
| steel_frame | steel frame | 钢架 | site | steel-frame-bay ×18 |
| floor | floor | 楼板 | site | metal-deck-floor-plate ×14 |
| trench | trench | 沟槽 | site | open-trench-bay ×3 |
| tunnel | tunnel | 带顶通道 | site | pedestrian-walkway-tunnel ×4 |
| portable_toilet | portable toilet | 移动厕所 | site | portable-toilet |
| hoarding | hoarding | 工地围挡 | site | site-hoarding-run ×52 |
| fence | fence | 铁丝网围栏 | site | mesh-site-fence-run ×4 |
| wheel_wash | wheel wash | 洗轮池 | site | wheel-wash |
| light_tower | light tower | 照明灯塔 | site | site-lighting-tower |
| banksman | banksman | 吊装信号员 | people | crane-banksman |
| groundworker | groundworker | 土建工人 | people | groundworker |
| site_manager | site manager | 工地负责人 | people | site-manager |
| steel_erector | steel erector | 钢结构安装工 | people | steel-erector |
| surveyor | surveyor | 测量员 | people | surveyor |
| traffic_cone | traffic cone | 锥形路标 | tools | site-traffic-cone |
| traffic_light | traffic light | 红绿灯 | tools | temporary-traffic-light |
| barrier | barrier | 路障 | tools | crash-barrier-run |
| sign | sign | 告示牌 | tools | site-safety-sign-board |
| arrow_sign | arrow sign | 箭头指示牌 | tools | arrow-board |
| toolbox | toolbox | 工具柜 | tools | site-tool-vault |
| generator | generator | 发电机 | tools | site-generator |
| cement_mixer | cement mixer | 水泥搅拌机 | tools | cement-mixer-on-a-stand |
| pallet | pallet | 托盘 | tools | material-pallet |
| skip | skip | 垃圾斗 | tools | builder-s-skip |
| rebar | rebar | 钢筋 | tools | rebar-assembly |
| steel_plate | steel plate | 钢板 | tools | trench-plate |
| soil_pile | soil pile | 土堆 | tools | spoil-heap |
| mud | mud | 泥地 | ground | mud-and-rut-tile ×16 |
| concrete | concrete | 混凝土 | ground | fresh-concrete-slab-tile ×36 |
| gravel | gravel | 碎石 | ground | compacted-hardcore-tile ×42 |
| road | road | 马路 | ground | broken-out-road-tile ×24 |

> 模型 id 必须带 hash 后缀（如 `tracked-excavator-8ebd3c`），完整 id 见 `tools/construction-assets/word-models.json`。
>
> 只做装饰、不可点的部件：滑移装载机、混凝土核心筒、模板、吸烟亭、空压机、平板夯、水罐拖车、吨袋、预制板、脚手架料堆、装卸龙门架。其中**吸烟亭**是刻意的——不给 5–7 岁孩子教 smoking。
>
> **缺模型时不找替身。** 某个主模型下载或解析失败时：① 重试；② 仍失败则删掉这个词（同步 `CONSTRUCTION_SITE_WORD_IDS`、`construction-data.js`、`word-models.json`、schema 描述），`pack.py` 与 `verify_data.mjs` 在三者不一致时退出码 1。

---

## 6. 架构与文件

### 6.1 Web 场景（`entry/src/main/resources/rawfile/construction3d/`）

```
construction3d/
├── index.html                   # 顶栏 / 画布 / 分区标签 / 单词卡 / 词汇表 / 加载页（沿用机场外壳）
├── credits.txt                  # 62 个 GLB 的 CC BY 4.0 credit 行 + 改动说明（生成）
└── assets/
    ├── construction.css         # 页面与舞台样式（工地调色板：天空 / 泥土 / 工程黄 / 安全橙）
    ├── construction-panel.css   # 单词卡 / 词汇表 / 收集护照
    ├── construction-host.css    # 宿主模式（隐藏网页顶栏）
    ├── construction-data.js     # 50 词词表
    ├── construction-scene.js    # 场景搭建：地面、合并、布局、枢轴动画、环路行驶、拾取、镜头
    ├── construction-app.js      # UI 状态机、词汇表、标签、桥接调用、页面内自检
    ├── models-manifest.js       # 生成文件：模型 id → 文件路径 + 三角形数
    ├── models/<asset-id>.js     # 生成文件：window.CONSTRUCTION_MODELS['<id>'] = '<base64 glb>'
    └── vendor/                  # three.min.js r128 + GLTFLoader.js（与机场同一份）
```

`construction-scene.js` 相对 `airport-scene.js` 的四点差异：

1. **按刚性部件合并。** 机场把整个静态模型并成一个网格；这里的车辆带命名枢轴，整模型合并会把枢轴焊死。改为"同一个枢轴名下的子网格并成一个"，枢轴照常可转。动画轨道作用的节点也各留一份。
2. **重复摆放烘成单网格。** `mergePlacements(assetId, [[x,y,z,rotY],…], wordId)` 把地面砖、钢架、脚手架、围挡等烘成一个 mesh，整块按词可点。
3. **两段拾取。** 先打立体物，没打到任何东西才打地面层——地面三角形多，放后面；点在装饰物上返回"没有单词"而不是穿透到地面。
4. **地面开洞。** 工地泥土地面是 `ShapeGeometry`，为沟槽格挖洞。

### 6.2 原生侧（`entry/src/main/ets/`）

| 文件 | 改动 |
|---|---|
| `utils/ConstructionSiteEnglishValidation.ets`（新建） | `CONSTRUCTION_SITE_WORD_IDS`、`CONSTRUCTION_SITE_FOCUS_VALUES`；`validateConstructionSiteEnglishArgs`；`resolveConstructionSiteEnglishView` |
| `components/construction/ConstructionSiteEnglishCard.ets`（新建） | 镜像 `CozyFarmEnglishCard`（= 机场卡片 + 开场词轮换）：Web 容器、`ConstructionNativeBridge`、Header、SummaryView、看门狗、`onRegisterDismissPayload` |
| `utils/SearchToolIdentityUtils.ets` | `CONSTRUCTION_SITE_ENGLISH_TOOL_ID` + `isConstructionSiteEnglishFunctionName` + 归入互动工具判断 |
| `config/BuiltinTools.ets` | `ConstructionSiteEnglishArgs` / executor / schema / config / 注册 / `getBuiltinToolIds()` |
| `services/ToolExecutionService.ets` | `handleConstructionSiteEnglish`（校验 → pending → Promise）+ 分发（排在 `resolveToolId` 兜底之前）+ 台账"只记曝光"名单 |
| `models/AssistantModels.ets` | `DEFAULT_ASSISTANT_LOCKED_TOOL_IDS` 与 `KIDS_ENGLISH_LOCKED_TOOL_IDS` 各加一项；两份提示词各加一段 |
| `utils/ToolIconMapping.ets` | 图标 `wrench_and_screwdriver`（仓库里已验证可渲染的符号） |
| `utils/LedgerExtractUtils.ets` | 曝光词提取 + 讲解型"回执不推进掌握度"白名单 |
| `services/PreferencesService.ets` | `SCENE_OPENING_WORD_CONSTRUCTION_SITE_ENGLISH` |
| `components/MessageBubble.ets` | 待答态横幅、已答回执渲染、步骤内容（11 处） |
| `components/chat/ChatMessageListSection.ets` | sheet 入口事件透传 |
| `pages/ChatPage.ets` | `showConstructionSiteEnglishSheet`、`bindSheet`、`ConstructionSiteEnglishSheetBuilder` |
| `entry/src/ohosTest/.../ConstructionSiteEnglishValidation.test.ets` | 纯函数单测（14 例），已注册进 `List.test.ets` |

**不新增 `StarActivityType`**：讲解型工具不授星，`StarEventModels` / `StarRewardService` 不动。

### 6.3 素材流水线（`tools/construction-assets/`，提交仓库）

`fetch_meta.py` → `gen_manifest.py` → `download.py` → `verify_glb.mjs` → `pack.py` → `verify_data.mjs`，见该目录的 README。`verify_data.mjs` 把五处镜像词表（Web 词表 / 原生 id 表 / schema 描述 / 卡片常量 / 已打包模型）交叉校验，任何一处漂移即退出码 1。

---

## 7. 数据与交互契约

### 7.1 工具参数

```json
{
  "skill_key": "english_vocab",
  "focus": "overview | crane_zone | dig_zone | truck_zone | cabin_zone",
  "words": ["excavator", "tower_crane", "traffic_cone"]
}
```

- `skill_key` 固定 `english_vocab`；`focus` 缺省 `overview`（别名 `all`）；`words` 可选、≤ 8 个、必须是 `CONSTRUCTION_SITE_WORD_IDS` 成员。
- 校验失败返回 `{error: 'validation_failed', should_retry: true}`。

### 7.2 打开顺序

| 参数 | 卡片打开后 |
|---|---|
| 有 `words` | 在候选里选开场词（见下），镜头跟随该词；`words[0]` 属于哪个分区就切到哪个分区，**忽略 `focus`** |
| 只有 `focus` | 只切到该分区镜头，不自动打开任何单词卡 |
| 都没有 | 从整个场景词表里挑一个开场词 |

开场词走 `utils/SceneWordPicker`（与 farm / cozy_farm / christmas 相同）：AI 给 ≥2 个词时只在这几个词里换，只给 1 个时尊重老师；没给词且 `focus` 是具体分区时不选词，保留分区镜头。

### 7.3 回执（`approvalReason`，随 ToolResult 回给 AI）

```json
{
  "completed": true,
  "explored_count": 5,
  "words": ["excavator", "tower_crane", "traffic_cone", "crane", "mud"],
  "focus": "dig_zone",
  "skill_key": "english_vocab",
  "cancelled": false
}
```

回执矩阵与机场一致：「我学会了」（≥1 词）与下拉收起（≥1 词）都是 `completed: true`；下拉收起（0 词）是 `completed: false`；外部 stop 走 handler 的 `{cancelled: true}`。**不写星星事件。**

### 7.4 桥

- 原生 → Web（`runJavaScript`）：`ConstructionApp.setHostMode / select / setView / openVocab / setLabels`。
- Web → 原生（`ConstructionNativeBridge`）：`speak(text, zh)` / `stopSpeak()` / `onReady()` / `onError(reason)` / `onSelect(id, word)` / `onProgress(idsJson)`，签名与机场完全相同。

---

## 8. 性能与体积（实测，headless Chromium + SwiftShader）

| 项 | 实测 | 预算 | 说明 |
|---|---|---|---|
| GLB 原始总量 | 10.2 MB | ≤ 12 MB | 62 个 `preview_glb` |
| base64 JS 总量 | 13.6 MB | ≤ 16 MB | `assets/models/*.js`，HAP 增大约 14 MB |
| 网格数 | 218 | — | 静态件先按枢轴合并，再按实例整体烘成 1 个网格 |
| 三角形 | 310,739 | ≤ 350k | 机场场景 170k / 圣诞村 82k 作参照 |
| draw call | 98–118（随视角视锥裁剪） | ≤ 200 | 机场 202；未合并前是 443，合并静态实例后降到这里 |
| 词目标 | 50/50 可点 | — | `?selftest=1` 逐词聚焦 + 射线拾取，横竖屏均 PASS |

静态合并的关键：每辆停着的工程车原本 8–23 个刚性网格，摆好姿态后整体烘成一个；挖机（臂动画）、
搅拌车（筒转动）、塔吊转顶、行驶中的两辆车和水泥搅拌机被标记为「会动」而保留内部结构。

---

## 9. 授权与署名

- 所有 GLB 均为 **CC BY 4.0**；署名位置：
  - `rawfile/construction3d/credits.txt`（逐条 credit + 改动说明，`pack.py` 生成）；
  - App 内词汇表底部「3D 模型来自 Polyfork Construction Site Kit，CC BY 4.0」+ 链接；
  - `docs/construction-3d-credits.md`（仓库文档，逐条列出）。
- 不包含 `.mjs`、HD 版本、polyfork 品牌 logo、kit 官方组合布局。
- 素材不重新分发为独立资产包（只作为 App 内嵌资源）。

---

## 10. 风险与缓解

| 风险 | 影响 | 缓解 |
|---|---|---|
| CDN 慢 / 卡住 | 模型下载失败 | 多文件并发 + 5 次重试 + 断点续跑（跳过已完成）；校验 GLB 头与长度 |
| 枢轴被合并焊死 | 动画失效或模型撕裂 | 按刚性部件合并；`?selftest=1` 截图回归 |
| 人物 T 字姿势 | 观感差 | `relaxArms()` 代码摆姿；截图确认 |
| 沟槽被地面盖住 | 沟槽不可见 / 不可点 | 地面 `ShapeGeometry` 开洞；自检探测点校验 `trench` 可点 |
| 五处词表漂移 | 点了空白 / 工具拒绝合法词 | `verify_data.mjs` 构建期交叉校验 |
| 环路车开出路面 | 观感差 | 先切角再圆角，圆角收在路面宽度内；截图确认 |

---

## 11. 验收清单

- [x] `kids_english` 与小星老师都能调用 `construction_site_english`；其它三个学科助手看不到该工具
- [x] 坏参数返回 `should_retry`，不渲染卡片（14 个单测）
- [x] 5 个分区镜头可切换；`words` 会自动选开场词并聚焦
- [x] 50 个词全部可点、可看单词卡（页面内自检逐词聚焦 + 射线拾取）
- [x] 英文标签、词汇表、收集护照、跨会话收集数正常
- [x] 断网可完整使用（全部资源在 `rawfile/`）
- [x] 素材署名在 App 内可见（词汇表底部）
- [x] 不产生任何星星事件（handler 无 `recordStarEvent`）
- [x] 单测：`validateConstructionSiteEnglishArgs` 全分支通过；词表 id 唯一且顺序与 Web 词表一致
- [ ] 真机安装与 AI 实调（见 §12）

---

## 12. 留给后续的决定

- 人物只有站姿：若要眨眼 / 挥手，需按面部骨骼（`Face_LidL/R`）和上臂骨骼写程序动画。
- 昼夜 / 天气：kit 自带夜景色区（`night` 字段）与泥地"积水"旋钮，可按 `farm_english` 的做法后续加。
