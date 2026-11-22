# 圣诞村 3D 英语探索（christmas_english）设计

**日期：** 2026-11-21
**状态：** 待评审
**范围：** 新增 `christmas_english` 讲解型工具——给小星英语老师（`kids_english`）与小星老师（`default`）用的 3D 圣诞村英语探索卡；3D 模型直接复用 polyfork.dev 的 Christmas Village kit（CC BY 4.0）
**前置文档：** `.claude/rules/teaching-architecture.md`、`docs/superpowers/specs/2026-11-20-airport-english-design.md`

---

## 1. 意图与理由

孩子学 Christmas / Santa / reindeer / present / snowman / sled 这类节日词汇时，图片和文字都太薄。`room_english` / `city_english` / `farm_english` / `airport_english` 已经证明：一个可环视、可点击、有声音的 3D 小世界，能把「点一下 → 听到中文意思 → 再听到英文单词」变成孩子愿意反复玩的探索。圣诞村是同一范式里最有季节吸引力的场景：下雪的村庄、发光的驯鹿、礼物、姜饼屋、圣诞老人，天然让孩子想点。

本工具完全镜像 `airport_english` 的实现：同一套 Web 场景 + 原生 TTS 桥 + 全屏 sheet + 讲解型回执。不做新交互模型，只换场景、模型与词表，并额外加**近义词组**（`sled` / `toboggan` / `sleigh` 等同类词在单词卡上可一键切换）。

**成功的样子：** 孩子说「我想去圣诞村」，小星英语老师调 `christmas_english`，全屏展开一个能转、能点、能听发音的雪村；一次课点开 3–8 个词，回执带回本次词表，老师接着用 `english_quiz` 复测并授星。

---

## 2. 目标 / 非目标

### 目标

- 新增工具 `christmas_english`，讲解型、**不授星**（与 room/city/farm/airport 一致）。
- 一个可自由环视的雪村场景，5 个镜头分区：`overview` / `plaza_zone` / `tree_lot_zone` / `snow_play_zone` / `lights_zone`。
- 33 个可点击单词（kit 的 34 个资产减去地形），每词一张单词卡：英文、音标、中文、儿童解释、例句、原生 TTS（先中文后英文，语速 0.8）。
- 6 组近义词组，单词卡内可切换同组词。
- 英文标签开关、按类别分组的词汇表、收集护照（33 格）、跨会话累计收集、「我学会了」完成回执。
- 全离线：模型、three.js、GLTFLoader 与业务代码全部打进 `rawfile/christmas3d/`。
- 3D 模型忠实使用 polyfork Christmas Village kit 的 `preview_glb` 网格；保留人物 Idle/Walk 动画与场景内移动动效。

### 非目标

- 不做剧情任务链、不做送礼物玩法。
- 不做昼夜/天气切换（圣诞村恒为雪天白昼）。
- 不授星、不做答题判定（星星由后续 `english_quiz` 给）。
- 不做内嵌视频、不做语音识别。
- 不使用 polyfork 的 `.mjs` 源码模块与 HD 版本。

### 反向目标（即使技术上成立也算失败）

- 联网才能打开，或断网白屏。
- 孩子点一个实体却听不到发音 / 打不开单词卡。
- 首屏加载超过 ~10 秒且没有任何进度提示。
- 包体增长超过 ~16MB（base64 后）。
- 署名缺失（CC BY 4.0 要求）。

---

## 3. 约束（已实测）

1. **ArkWeb 不能 XHR 读本地资源。** 与机场相同：GLB 必须 base64 放进 JS，用 `<script src>` 加载，再 `THREE.GLTFLoader.parse(arrayBuffer)`。
2. **three 固定 r128。** 项目内 `farm3d/city3d/room3d/airport3d` 都用 r128 全局 `THREE`；低多边形平面着色用 `MeshPhongMaterial({ flatShading: true, shininess: 0, specular: 0 })`。
3. **polyfork kit 现状：** `christmas-village-fbc27a`，34 个已发布资产（kit 仍在补充，计划 61 个），每件 CC BY 4.0，`preview_glb` 与正式版同几何/同动画、仅去掉 `NORMAL`。
4. **地形是程序生成的地面。** `GET /api/terrain/christmas-village-fbc27a` 给出：世界范围 128×128m、`origin_offset {x:-384,y:-14,z:-128}`、`datum=13.38`、`water_level=-14`、3 块已验证的平地（最大 18m 在 `(-1,-1)`，另两块 8m 在 `(4,-24)` 与 `(-20,-30)`）。地形 GLB 的根节点**已经**自带该平移，加载后即世界坐标，不得再次平移。
5. **CDN 限流。** 4 并发会失败；必须**串行 + 重试**下载（实测单请求 200 OK）。
6. **动画极密。** 人物 Idle 是 9.93s / 1193 帧（≈120fps），单个人物 1.7MB，其中 Idle 占 ~0.9MB。必须构建期重采样，否则 base64 后 ~24MB。
7. **资产尺度不一致。** 人物/驯鹿 1–2m 真实尺度；姜饼屋 0.36m、拐杖糖路标 0.6m 是摆件尺度；热可可摊 7.2m、拐杖糖拱门 8m 是建筑尺度。每个词条需要单独的 `scale` 乘数把摆件放大到可读的村庄尺度。
8. **地形高度不平。** 不能像机场那样统一 `y=0.05`；每件摆放物必须按地面高度落地。运行时用 `THREE.Raycaster` 一次性向下打地形求 `groundAt(x,z)`。

---

## 4. 方案对比

### A. 原样打包全部 GLB（否决）

34 个资产（33 词 + 地形）直接 base64，共 17.9MB 原始 / ~24MB base64。

- 优点：构建管线最短，动画 100% 保真。
- 否决理由：机场已占 16MB，再 +24MB 会让 HAP 逼近 110MB；且 120fps 的 Idle 对移动端渲染毫无意义。

### B. 原样 GLB + 构建期动画重采样（**已选**）

下载后进 `optimize_anim.py`：
- 只处理 `LINEAR` 采样器（本 kit 全部是 LINEAR），**按时间重采样**到目标帧率，不做「每 N 帧」抽帧；
- 目标帧率：Idle 15fps、Walk 15fps、`tick` 15fps；源帧率已 ≤ 目标帧率时保持原样（不升采样）；Run 整段丢弃；
- 重采样必须保持 **clip 时长不变**（首末时间戳 = 原始首末时间戳），VEC3 用线性插值、VEC4 用 slerp；
- 重写 accessor / bufferView：同一角色的全部动画 accessor 共享同一 bufferView，因此要**重建整个 BIN**（按保留的 accessor 重新排布），不能只改 accessor 元数据；
- 保留 mesh、skin、inverseBindMatrices、顶点/索引原样；
- 其余管线与机场一致（base64 JS + manifest + credits）。

- 优点：人物仍有呼吸/行走动画，包体预计 raw ~10.4MB / base64 ~14MB，落在 16MB 预算内；构建脚本可重跑。
- 代价：需要写 GLB 重打包器（~150 行 Python），并用 `verify_glb.mjs` 验证时长、蒙皮与顶点数不变。

### C. 自建雪地 + 程序化村庄（否决）

用平面雪地 + 自建盒子房子，完全不用 kit。

- 优点：包体最小（<1MB）。
- 否决理由：与用户「直接 copy polyfork christmas-village」的要求冲突；kit 的地形、木屋、人物是这个场景的核心吸引力。

> **决策：** 用户已指定复用 polyfork kit、照机场交互；包体策略选 B。每个摆件的具体坐标/scale 留给实施者在真机调参。

---

## 5. 场景设计

### 5.1 地面与坐标

- 加载 `christmas-village-terrain-662c58` **原样**：其根节点已自带 `translation = [-384, -14, -128]`，场景不要再叠加平移，也不要重置该节点变换。
- 世界坐标（已含节点变换）：x `-48..44`，z `-50..51`，y `-4.5..8.1`；水面 y=-14，边缘为岛。
- 运行时把地形 mesh 加入 `raycaster` 目标，`groundAt(x,z)` 从 `y=40` 向下打射线取最近交点；未命中时回退 `0` 并打一条 console warning（只在已验证平地上摆主体，不依赖回退落地）。
- 所有静态摆放物在 `buildWorld()` 时一次性落地；移动单位按所在路径的 `groundAt()` 逐帧取高度（或固定 y，路径选平地）。

### 5.2 五个镜头分区

| focus | 镜头 | 覆盖的词 |
|---|---|---|
| `overview` | 东南高空斜俯视全岛 | 全部 |
| `plaza_zone` | 小镇中心（18m 平地 `(-1,-1)`） | 姜饼屋、拐杖糖拱门、热可可摊、点心桌、包装台、圣诞老人、圣诞婆婆、精灵、唱颂歌的人、礼物、玩具袋、雪橇、驯鹿、拐杖糖路标、北极路牌 |
| `tree_lot_zone` | 东北木屋/树市（`(4,-24)` 附近） | 圣诞树、桶装树、树架、捆好的树、抱树的家长 |
| `snow_play_zone` | 南侧雪坡（雪堡/雪人/雪橇） | 雪堡、雪人、木雪橇、雪橇床、雪铲、穿羽绒服的孩子 |
| `lights_zone` | 沿河灯光小径 | 花环路灯、灯串、信箱、巨型装饰球、发光驯鹿灯 |

> 分区只决定镜头，不限制点击：任何区域都能点任意词。`focus` 越界由预校验拒绝。

### 5.3 场景动效

- **人物**：Idle 循环；`caroler` 沿广场一条 8m 短线 Walk 往返；`kid` 在雪堡附近 Walk；`parent` 在树市 Walk；`santa` / `mrs_claus` / 两个 `elf` 原地 Idle。
- **驯鹿拉雪橇**：`reindeer` + `santa-s-sleigh` 组成一个整体，沿广场外圈慢速循环（`Walk` 动画），转弯时朝向镜像。
- **静态微动**：`snowman` / `garland-lamp-post` / `candy-cane-arch` / `hot-cocoa-stand` / `cut-fir-in-a-bucket` / `sack-of-toys` 播放 `tick` 动画（15fps）。
- **下雪**：CSS 覆盖层（20–30 个白点，`transform` 平移动画，`pointer-events: none`），不增加 WebGL 开销。
- **选中光圈**：沿用机场的 `RingGeometry`，跟随移动中的驯鹿/人物。
- **装饰性重复资产**：允许额外摆放**不可点击**的静态模型（额外的冷杉、拐杖糖路标、礼物、路灯）把村庄填满；它们不挂 `wordId`、不进 `wordRoots`、不计入收集。重复件只从**无蒙皮**的静态资产里取，`clone(true)` 即安全；若后续要重复播放动画的人物，必须引入 `SkeletonUtils.clone` 并在设计里单独说明。33 个可点词各只有一个「词根」实例。

### 5.4 尺度与落地

每个词条带 `scale` 与可选的 `yOffset`。建议初值：

| 资产类型 | scale | 说明 |
|---|---|---|
| 人物 / 驯鹿 / 雪橇 | 1.0 | 已是真实尺度 |
| 姜饼屋 | 8.0 | 0.36m → 2.9m |
| 拐杖糖路标 / 信箱 / 装饰球 / 雪铲 | 1.4–1.6 | 桌面摆件放大 |
| 礼物 / 礼物堆 / 玩具袋 / 雪人 | 1.2–1.6 | 可读但不抢主体 |
| 树类 / 树架 / 木屋 / 摊位 / 拱门 | 1.0 | 已是建筑/道具尺度 |

实机调参时允许只改 `christmas-data.js` 里的 `scale`，不改逻辑。

---

## 6. 词表（33 个）

分类：places 7 / people 7 / animals 2 / gifts 5 / snow_play 3 / trees 4 / decorations 5。地形不占词。

| id | 英文 | 音标 | 中文 | 分类 | 分区 | 资产 |
|---|---|---|---|---|---|---|
| gingerbread_house | gingerbread house | /ˈdʒɪndʒərbred haʊs/ | 姜饼屋 | places | plaza_zone | gingerbread-house-8b9049 |
| candy_cane_arch | candy cane arch | /ˈkændi keɪn ɑːrtʃ/ | 拐杖糖拱门 | places | plaza_zone | candy-cane-arch-c17ce3 |
| hot_cocoa_stand | hot cocoa stand | /hɑːt ˈkoʊkoʊ stænd/ | 热可可摊 | places | plaza_zone | hot-cocoa-stand-884f36 |
| north_pole_sign | North Pole sign | /nɔːrθ poʊl saɪn/ | 北极路牌 | places | plaza_zone | north-pole-sign-post-a91f4d |
| treat_table | treat table | /triːt ˈteɪbl/ | 点心桌 | places | plaza_zone | north-pole-treat-table-91a6e4 |
| wrapping_table | wrapping table | /ˈræpɪŋ ˈteɪbl/ | 包装台 | places | plaza_zone | elf-wrapping-table-96c704 |
| snow_fort | snow fort | /snoʊ fɔːrt/ | 雪堡 | places | snow_play_zone | kids-snow-fort-c31153 |
| santa | Santa | /ˈsæntə/ | 圣诞老人 | people | plaza_zone | santa-0e0332 |
| mrs_claus | Mrs Claus | /ˈmɪsɪz klɔːz/ | 圣诞婆婆 | people | plaza_zone | mrs-claus-e8be40 |
| elf_toymaker | elf toymaker | /elf ˈtɔɪmeɪkər/ | 精灵玩具匠 | people | plaza_zone | elf-toymaker-6f2ad7 |
| elf_with_presents | elf | /elf/ | 抱礼物的精灵 | people | plaza_zone | elf-carrying-presents-d2dda9 |
| caroler | caroler | /ˈkærələr/ | 唱颂歌的人 | people | plaza_zone | caroler-e0234a |
| kid | kid | /kɪd/ | 穿羽绒服的孩子 | people | snow_play_zone | kid-in-a-puffy-c6164a |
| parent | parent | /ˈperənt/ | 抱圣诞树的家长 | people | tree_lot_zone | parent-carrying-a-cut-b77909 |
| reindeer | reindeer | /ˈreɪndɪr/ | 驯鹿 | animals | plaza_zone | reindeer-20ef93 |
| light_reindeer | light-up reindeer | /laɪt ʌp ˈreɪndɪr/ | 发光驯鹿灯 | animals | lights_zone | light-up-wireframe-reindeer-8627df |
| present | present | /ˈpreznt/ | 大礼物盒 | gifts | plaza_zone | big-wrapped-present-57b639 |
| present_pile | present pile | /ˈpreznt paɪl/ | 礼物堆 | gifts | plaza_zone | wrapped-present-pile-b2ddd9 |
| sack_of_toys | sack of toys | /sæk əv tɔɪz/ | 玩具袋 | gifts | plaza_zone | sack-of-toys-c53e9e |
| sleigh | sleigh | /sleɪ/ | 圣诞雪橇 | gifts | plaza_zone | santa-s-sleigh-f1a047 |
| toboggan | toboggan | /təˈbɑːɡən/ | 双人雪橇 | gifts | snow_play_zone | two-seat-toboggan-09392b |
| sled | sled | /sled/ | 木雪橇 | snow_play | snow_play_zone | wooden-runner-sled-30bcc1 |
| snowman | snowman | /ˈsnoʊmæn/ | 雪人 | snow_play | snow_play_zone | snowman-18c02d |
| snow_shovel | snow shovel | /snoʊ ˈʃʌvl/ | 雪铲 | snow_play | snow_play_zone | snow-shovel-4196ff |
| christmas_tree | Christmas tree | /ˈkrɪsməs triː/ | 圣诞树 | trees | tree_lot_zone | front-yard-fir-tree-0a278d |
| potted_tree | potted tree | /ˈpɑːtɪd triː/ | 桶装圣诞树 | trees | tree_lot_zone | cut-fir-in-a-21d18a |
| tree_rack | tree rack | /triː ræk/ | 树架 | trees | tree_lot_zone | a-frame-cut-tree-7bb743 |
| tree_bundle | tree bundle | /triː ˈbʌndl/ | 捆好的圣诞树 | trees | tree_lot_zone | netted-tree-bundle-1bd759 |
| lamp_post | lamp post | /læmp poʊst/ | 花环路灯 | decorations | lights_zone | garland-lamp-post-af02f0 |
| string_lights | string lights | /strɪŋ laɪts/ | 灯串 | decorations | lights_zone | roofline-string-light-run-fa1160 |
| mailbox | letters to Santa mailbox | /ˈletərz tə ˈsæntə ˈmeɪlbɑːks/ | 给圣诞老人的信箱 | decorations | lights_zone | letters-to-santa-mailbox-f223e5 |
| ornament_ball | ornament ball | /ˈɔːrnəmənt bɔːl/ | 巨型装饰球 | decorations | lights_zone | giant-lawn-ornament-ball-a92ef6 |
| candy_cane_markers | candy cane markers | /ˈkændi keɪn ˈmɑːrkərz/ | 拐杖糖路标 | decorations | plaza_zone | candy-cane-path-markers-2310e4 |

每个词条另有 `kidDefinition`（一句儿童解释）与 `example`（≤6 词例句），实施时按机场格式写入 `christmas-data.js`。

### 6.1 近义词组

| group | 成员 | 卡片副标题 |
|---|---|---|
| `sleds` | sled / toboggan / sleigh | 雪橇家族 |
| `reindeer` | reindeer / light_reindeer | 驯鹿和它的灯 |
| `elves` | elf_toymaker / elf_with_presents | 小精灵 |
| `trees` | christmas_tree / potted_tree / tree_bundle / tree_rack | 圣诞树家族 |
| `candy_cane` | candy_cane_arch / candy_cane_markers | 拐杖糖 |
| `gifts` | present / present_pile / sack_of_toys | 礼物 |

- 单词卡底部（例句下方）显示同组 chips；点 chip = `select(siblingId)`，镜头飞过去、TTS 重读、计入本次探索。
- 分组只在 UI 层生效；`words` 预校验只认 33 个词 id，不要求同组。
- 没有组内成员时整行不渲染。

---

## 7. 工具契约

```json
{
  "focus": "overview | plaza_zone | tree_lot_zone | snow_play_zone | lights_zone",
  "words": ["santa", "reindeer", "present"],
  "skill_key": "english_vocab"
}
```

- `skill_key` 必填且只能是 `english_vocab`。
- `focus` 缺省 `overview`。
- `words` 最多 8 个，必须是 `CHRISTMAS_WORD_IDS` 成员；去重、忽略空串。
- 打开顺序沿用项目最新的 **`utils/SceneWordPicker.ets`**（与 farm/cozy 一致），不再固定 `words[0]`：
  - `words.length >= 2` → 候选池 = 这些词，按台账熟悉度分层随机（未出现/到期复习 → 薄弱 → 中等 → 已掌握），同级随机，避开上次打开的圣诞村词；
  - `words.length == 1` → 保持该词（尊重老师）；
  - `words` 为空 + 具体 `focus` → 只切镜头，不自动开词；
  - `words` 为空 + `overview` → 候选池 = 全部 33 个词，随机挑一个开场。
- 台账读取：`ServiceRegistry.learningLedger().listWords('en', 'vocab', 500)`；上次词：`PreferenceKeys.SCENE_OPENING_WORD_CHRISTMAS_ENGLISH`；任一步失败退化为纯随机，不阻塞场景。
- 选中的开场词走网页 `app.select(id)`（镜头跟随 + 单词卡 + 朗读）；分区镜头仍由 `focus` 决定。
- 坏参数 → `{ error: 'validation_failed', should_retry: true }`，不进入 pending。

### 7.1 回执

```json
{
  "completed": true,
  "explored_count": 4,
  "words": ["santa", "reindeer", "present", "sleigh"],
  "focus": "overview",
  "skill_key": "english_vocab",
  "cancelled": false
}
```

- `focus` 原样返回请求参数里的值（缺省 `overview`），即使实际镜头飞到了开场词所在分区——与 airport 一致；台账/回执消费方只用 `words`。
- `words` 只统计本次 sheet 会话点开的词（历史累计只用于 Header 的「收集 N/33」）。
- 下拉收起 = 本次结束：`completed = explored_count > 0`，`cancelled = false`。
- 一个词都没点：`completed=false`、`explored_count=0`。
- **不写任何星星事件**，不新增 `StarActivityType`。

---

## 8. 原生集成

### 8.1 新增文件

| 路径 | 作用 |
|---|---|
| `utils/ChristmasEnglishValidation.ets` | 预校验 + `resolveChristmasEnglishView` |
| `utils/SceneWordPicker.ets` | **复用**（farm/cozy 已有），不新建 |
| `services/PreferencesService.ets` | 新增 `SCENE_OPENING_WORD_CHRISTMAS_ENGLISH` |
| `entry/src/ohosTest/ets/test/utils/ChristmasEnglishValidation.test.ets` | hypium 单测 |
| `components/christmas/ChristmasEnglishCard.ets` | Web 容器 + 原生标题栏 + TTS 桥 + 回执 |
| `resources/rawfile/christmas3d/` | 场景、数据、模型、样式；`assets/vendor/` 直接复用 `airport3d/assets/vendor/` 的 three r128 与 GLTFLoader |

### 8.2 触点清单（与 airport 平行）

1. `utils/SearchToolIdentityUtils.ets`：`CHRISTMAS_ENGLISH_TOOL_ID = 'christmas_english'`、`isChristmasEnglishFunctionName`、加入聚合白名单。
2. `config/BuiltinTools.ets`：schema / executor / registration；`focus` enum + `words` 描述列 33 个 id。
3. `services/ToolExecutionService.ets`：`handleChristmasEnglish` 特殊路径 + dispatch 分支 + `taughtOnly` 加入 `'christmas_english'`。
4. `utils/LedgerExtractUtils.ets`：`christmas_english` 走 `words[]` 曝光；加入讲解型不推进掌握度的白名单。
5. `utils/ToolIconMapping.ets`：图标关键词（`gift`）。
6. `models/AssistantModels.ets`：
   - import 常量；
   - `DEFAULT_ASSISTANT_LOCKED_TOOL_IDS` 追加；
   - `KIDS_ENGLISH_LOCKED_TOOL_IDS` 追加；
   - 默认助手提示词新增「## 圣诞村 3D 英语探索」段；
   - `kids_english` 提示词新增「②-6 圣诞村词汇」段。
7. `components/MessageBubble.ets`：import 谓词、`readChristmasEnglishWords`、`@Event onOpenChristmasEnglishSheet`、待答横幅、`shouldRenderChristmasEnglishInteractionCard`、步骤内容/摘要、`part` 分发（7 处）。
8. `components/chat/ChatMessageListSection.ets`：事件透传。
9. `pages/ChatPage.ets`：`showChristmasEnglishSheet` / toolCall / answered / dismissPayload 状态、打开回调、`bindSheet`、`ChristmasEnglishSheetBuilder`。
10. `services/PreferencesService.ets`：新增 `SCENE_OPENING_WORD_CHRISTMAS_ENGLISH`（与 farm/cozy 并列）。
11. 文档：`.claude/rules/teaching-architecture.md` 工具表、`docs/christmas-3d-credits.md`。

### 8.3 卡片行为

与 `AirportEnglishCard` 相同：
- `aboutToAppear` 解析参数、注册 dismiss provider、绑定桥回调、`isAnswered` 时读回执。
- 页面 ready → `setHostMode(true)` + `SceneWordPicker` 选出的开场词 `select(id)`，或（无候选时）`setView(focus)`。
- TTS：先中文后英文；点击实体自动朗读；`speak` / `stopSpeak` 由原生桥处理。
- 20s 看门狗；失败显示错误面板 + 词汇表兜底。
- Header：「标签」「词汇表」「我学会了」。
- 完成页 SummaryView：本次点开的单词 chips。

---

## 9. 素材流水线

目录 `tools/christmas-assets/`：

| 文件 | 作用 |
|---|---|
| `word-models.json` | 33 个词 → polyfork asset id + scale |
| `gen_manifest.py` | 调 `api/assets?kit=christmas-village-fbc27a` 生成 `manifest.json` |
| `download.py` | **串行**下载 `preview_glb`，每文件 6 次重试 + 0.4s 间隔 |
| `optimize_anim.py` | 重采样动画：Idle/Walk 15fps、丢 Run、保留 tick；重写 GLB |
| `pack.py` | 优化后 GLB → base64 JS + `models-manifest.js` + `credits.txt` |
| `verify_glb.mjs` | 校验 GLB 头、时长、蒙皮/顶点数与动画存在性 |
| `verify_data.mjs` | 校验 `word-models.json` ↔ `christmas-data.js` ↔ `models-manifest.js` 三方一致 |
| `README.md` | 重跑步骤与授权说明 |

### 9.1 动画重采样规则

- 只处理 `LINEAR` 采样器（本 kit 全部是 LINEAR）。
- **按时间均匀重采样**：目标 15fps（采样时刻 0, 1/15, 2/15, …，末帧强制取原末帧时间），不是「每 N 帧抽一帧」。
- 源帧率 ≤ 15fps 的 clip 原样保留（如 `front-yard-fir-tree` 的 4.9fps `tick` 不降采样）。
- 源帧率与目标帧率换算：人物 Idle ≈120fps → 15fps；Walk ≈121fps → 15fps；`tick` 24fps → 15fps。
- Run 整段丢弃（场景内不用）。
- **时长不变**：首个采样时间 = 0，末个采样时间 = 原始 clip 末时间；VEC3 线性插值、VEC4 slerp。
- 输入时间戳与输出同步生成；保留 `skins` / `inverseBindMatrices` / 顶点 / 索引不变。
- **重建整个 BIN**：同一角色的动画 accessor 共享 bufferView，按「保留的 accessor」重新排布所有 bufferView，不能只改 accessor 元数据。
- 失败兜底（按顺序）：
  1. 15fps 重采样失败 → 降到 10fps 并关闭 `tick`；
  2. 仍失败 → 只保留 Idle（10fps），丢弃 Walk / tick；
  3. 仍超 16MB → 由用户确认后删 2–3 个非核心词。
  **不接受**直接回退原始 24MB 包体。

### 9.2 授权

`credits.txt` 与 `docs/christmas-3d-credits.md` 必须列出：
- `3D models: Polyfork Christmas Village Kit (https://polyfork.dev/kit/christmas-village-fbc27a)`
- `License: CC BY 4.0`
- `Changes: bundled offline as base64, animations resampled to 15 fps, repacked as JS data files, rendered with flat shading.`
- 每个资产的 `Title by Polyfork (https://polyfork.dev/asset/<id>), CC BY 4.0`。

---

## 10. 风险与缓解

| 风险 | 缓解 |
|---|---|
| CDN 限流导致下载失败 | 串行 + 重试；脚本可重跑、已完整文件跳过 |
| 动画重采样破坏蒙皮/时长 | `verify_glb.mjs` 校验时长与蒙皮；失败按 §9.1 顺序降级（15fps → 10fps → 只留 Idle → 用户确认删词），不回退 24MB 原始包体 |
| 地形 raycast 落地不准 | 只用已验证平地做主体布局；`groundAt` 未命中回退 `0` 并打 warning |
| 33 个模型 + 25k 地形导致低端机卡顿 | 静态 mesh 合批；`devicePixelRatio` 上限 2；首屏加载进度条 |
| WebGL 创建失败 | `onError` 上报原生 → 错误面板 + 词汇表 |
| 移动目标点不中 | `userData.wordId` 沿父链上传；Raycaster 命中子 mesh |
| 包体超预算 | 重采样；若仍超 16MB，先砍 `Run`/`tick`，再考虑减 2–3 个非核心词 |
| ArkTS 严格模式 | 不用解构、对象字面量显式类型、ForEach 回调不写 `const x: Foo = {...}` |

---

## 11. 验收标准

- [ ] `hvigorw assembleHap` 干净通过。
- [ ] `ChristmasEnglishValidation` hypium 用例通过（合法/越界 focus/未知 id/超 8 个/去重）。
- [ ] `verify_data.mjs` 三方一致：33 个词 id 在 data / manifest / validation 中一致。
- [ ] `verify_glb.mjs` 全部 33 个模型通过；动画时长与原始一致（±1 帧）。
- [ ] 页面自检（`?selftest=1`）通过：33 个词都能点开、单词卡显示正确、移动目标可点。
- [ ] 真机：断网可打开；点任意实体有中文 + 英文发音；「我学会了」回执词表正确。
- [ ] 开场词：连续打开多次（无 words / words≥2）开场词会变化且避开上一次；只传 1 个 word 时保持该词；无 words + 具体 focus 时只切分区。
- [ ] 孩子下拉收起 sheet 时回执不丢词。
- [ ] `english_quiz` 复测链路在提示词里写清楚，且 `christmas_english` 不产生星星。
- [ ] CC BY 4.0 署名出现在 `credits.txt`、`docs/christmas-3d-credits.md` 与场景内「关于」入口（如已有）。
- [ ] base64 包体 ≤ 16MB。

---

## 12. 留给实施者的决定

- 每个词的具体摆放坐标、朝向与 `scale`（以真机观感为准）。
- 镜头 `VIEWS` 的 target / position 具体数值。
- 雪点数量与下落速度。
- 是否给 `snowman` / `lamp_post` 的 `tick` 动画启用（若开销明显则关闭）。
- 词卡 `kidDefinition` / `example` 的具体措辞（按机场语气：短、具体、≤6 词例句）。
