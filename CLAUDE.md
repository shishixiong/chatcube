# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## 项目

**Cube Chat**（仓库 `chatcube`）：纯 ArkTS 原生 AI 聊天客户端（非 WebView），运行在 HarmonyOS 6 (API 23) stage 模型上。支持 15+ AI 服务商、MCP 工具接入、桌面小组件、后台任务；同时承担"小星老师/小鹿老师"幼儿教学助手场景（数学题、英文题、分类、华容道、学写字、连一连等互动卡片 + 星星奖励系统）。

## Build & Run

- 使用 DevEco Studio 5.0+ 打开项目，同步后运行
- 构建前需将 `build-profile.json5.example` 复制为 `build-profile.json5` 并填入签名配置
- 调试/发布构建模式在 `build-profile.json5` 的 `buildModeSet` 中管理
- 编译：

```bash
DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk \
  /Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw assembleHap \
  --mode module -p product=default -p buildMode=debug
```

- 清理：`hvigorw clean --mode module -p product=default`
- 产物：`entry/build/default/outputs/default/entry-default-signed.hap`

## Tests

`entry/src/ohosTest/` 是鸿蒙侧测试工程，使用 `@ohos/hypium` + `@ohos/hamock`（见 `entry/oh-package.json5` devDependencies）。运行：在 DevEco Studio 中右键测试文件 → Run，或通过 `hvigorw test` 在模块模式下执行。

当前测试覆盖较薄（`Ability.test.ets` / `List.test.ets` 是脚手架示例），新增业务逻辑时**优先在 `utils/` 抽出纯函数并补 hypium 单元测试**——组件层 ArkUI 测试成本高且项目内尚无基建。

## Linting

`code-linter.json5` 已开启 `@performance/recommended` + `@typescript-eslint/recommended` 规则集，并加严了一组 `@security/no-unsafe-*` 加密学规则（AES/hash/MAC/DH/DSA/ECDSA/RSA/3DES）。运行 lint：

```bash
/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw lint --mode module -p product=default
```

## Architecture

MVVM 分层（`entry/src/main/ets/`）：

```
├── pages/          # 页面（NavDestination），通过 router_map.json 注册
├── components/     # 可复用 UI 组件，按功能域分子目录（chat/, index/, provider/, settings/ 等）
│   └── kids/       # 儿童模式主屏组件（KidsHomeView / KidsSessionCard / ParentalGateSheet）
├── viewmodels/     # ViewModel 层，业务逻辑和状态管理
├── services/       # 服务层单例；通过 ServiceRegistry.ets 静态门面统一访问
│   ├── registry/   # 模型/服务商能力注册子命名空间（ProviderProfileRegistry, ModelAbilityRegistry, ModelProfileRegistry）
│   ├── search/     # 搜索引擎注册（SearchEngineRegistry）
│   └── tts/        # TTS 引擎抽象与实现（ITtsEngine, SystemTtsEngine, MiMoTtsEngine）
├── state/          # 全局响应式状态对象（@ObservedV2 + @Trace），AppStorageV2.connect() 绑定
├── models/         # 数据模型/类型定义
├── config/         # 应用配置常量（AppStorage 键名、预设服务商、内置工具注册等）
├── utils/          # 工具函数（与 components/ 1:N 平行调用）
├── ui/             # 通用 UI 原语（与 components/ 区别：ui/ 不绑定业务）
├── entryability/   # 入口 Ability（主 + backup + form 三种）
├── widget/         # 桌面小组件页面
└── viewmodels/     # 业务 ViewModel（含 migrations/ 子目录做 Settings 版本迁移）
```

### 核心入口

- **EntryAbility** (`entryability/EntryAbility.ets`): 应用入口，launchType 为 singleton。`onCreate` 中按顺序初始化所有服务（偏好设置 → 数据库 → 附件存储 → 设置 → 默认模型 → 助手 → 主题），`onWindowStageCreate` 中加载 `pages/Index`
- **Index** (`pages/Index.ets`): 首页（会话列表 + 底部 HdsTabs：对话/生图/设置 + 推荐提示词 + 智感握姿适配），使用 NavPathStack 管理导航
- **ChatPage** (`pages/ChatPage.ets`): 对话页面 NavDestination；其逻辑按流程拆分到 `pages/chat/` 下的辅助模块（ChatSendFlow, ChatStopFlow, ChatInlineEditFlow, ChatScrollUiFlow, ChatToolIdHelper 等）
- 所有页面通过 `router_map.json` 注册，`main_pages.json` 只声明 Index 为首页
- **桌面小组件**：单独 `entryformability/`，由 `widget/` 下的页面承载

### 状态管理

- 模型类和状态对象使用 `@ObservedV2` + `@Trace` 实现响应式
- 全局状态通过 `AppStorageV2.connect()` 连接 `AppUiState`（UI 瞬态 + 主题）和 `AppSettingsState`（服务商/助手/默认模型配置）
- 标量值通过 `AppStorage.setOrCreate()` 写入，键名集中在 `config/AppStorageKeys.ets`
- `AppSettingsStore` 负责将配置写入 SQLite 后同步到内存状态（写库 → 替换数组 → 递增版本号触发 @Trace）

### 服务层（ServiceRegistry 门面）

- **AIApiService**: AI API 网关，支持 OpenAI（Chat Completions/Responses）、Anthropic（Messages）、Google（Gemini）三种格式的流式/非流式调用
- **HttpService**: 底层 HTTP 客户端，支持重试、取消、二进制数据
- **AITaskService** + **ChatTaskOrchestratorService**: 后台 AI 任务编排，带通知集成（`ChatNotificationService`）
- **DatabaseService**: 基于 relamStore (SQLite) 的持久化
- **PreferencesService**: 基于 preferences KV 存储的键值对持久化
- **ToolExecutionService** + **ToolRegistry** + **config/BuiltinTools.ets**: 函数调用执行引擎 + 工具注册中心
- **WebSearchService** + **services/search/**: 联网搜索（Bing local / Tavily / Exa）+ 搜索引擎注册
- **McpService**: 远端 streamable MCP Server 接入
- **ImageGenerationService** + **GeneratedMediaRepository**: 图像生成主链路（OpenAI Responses 生图、参考图、比例、历史图库）
- **DocumentParseService** / **AttachmentContentService** / **AttachmentStorageService**: 文档附件（OFD/PDF/Word/Excel）解析与存储
- **WebDAVService** / **WebDAVSyncService** / **ImportExportService**: 数据备份与跨设备同步
- **LessonPlanningService** / **ChildProfileService** / **StarRewardService**: 教学规划、孩子画像、星星奖励
- **AssistantService** / **AssistantAvatarCache**: 助手管理与头像
- **ImagePromptTemplateService**: 提示词模板库

### 核心数据模型

- `models/ChatModels.ets`: `ChatSession`（含 messages[]、draftText/Attachments）、`ChatMessage`（含 parts[] 支持交错内容）、`ModelProvider`（apiStyle 决定 OpenAI/Anthropic/Google 格式）、`ModelInfo`（含 ModelCapabilities：tools/reasoning/web_search/vision/streaming）
- `models/MessageParts.ets`: 消息 part 类型定义（文本/工具调用/深度思考/联网查询/图片/HTML/Mermaid/LaTeX 等）
- `models/StarEventModels.ets`: **星星奖励系统的活动类型联合**——加新游戏/题型时必须更新 10 处位置（详见 `.claude/skills/adding-mini-game-tool/SKILL.md`）
- `models/AssistantModels.ets`: 助手模型；`models/ThemeColors.ets`: 10 种主题色板

### 导航

使用 HarmonyOS NavDestination 导航（非旧版 router.pushUrl）。Index 通过 NavPathStack 推入目标页面，页面名称在 `router_map.json` 中映射到构建函数。

### 工具调用与互动卡片

`ToolRegistry` + `BuiltinTools.ets` 注册所有 AI 可调用的工具。工具执行走 `ToolExecutionService` → 视情况进入 `handleNumberPuzzle` / `handleCategorization` / `handleHandwriting` 等专门路径 → 渲染对应 `components/*Card.ets` → 用户在卡片内交互 → `onAnswer(toolCallId, resultJson)` 回写。

主要互动卡片组件：

| 组件 | 工具名 | 用途 |
|------|--------|------|
| `MathQuizCard` | `math_quiz` | 数学题选择/验证（5 题型；+− 链式算术题带「草稿纸」sheet：手写 Canvas + 分步竖式纸（进/借位标记格 + 链式接力 + 本地「检查」自检，不回传不判星）；两次机会流：首错行内提示、次错揭示答案，payload 含 attempts/current_streak） |
| `EnglishQuizCard` | `english_quiz` | 英文题（含 phonics） |
| `VerticalMathCard` | `vertical_math` | 竖式计算演示 |
| `CategorizationCard` | `categorization` | 分类小管家 |
| `NumberPuzzleCard` | `number_puzzle` | 数字华容道（2–5×5 随机打乱；旧名 `huarongdao` 已规范化） |
| `HandwritingCard` | `handwriting_practice` | 学写字（笔画+米字格+轨迹评分） |
| `MazeCard` | `maze` | 走迷宫 |
| `SudokuCard` | `sudoku` | 数独（5 难度） |
| `PictureVocabCard` | `picture_vocab` | 看图识词（en/zh） |
| `ListeningQuizCard` | `listening_quiz` | 英语听力辨音（TTS 朗读） |
| `PinyinQuizCard` | `pinyin_quiz` | 拼音认读（看字选拼音，内置字表） |
| `MatchingPairsCard` | `matching_pairs` | 连一连观察配对 |
| `MemoryMatchCard` | `memory_match` | 记忆翻牌（宝石配对，kids_games 专属） |
| `MusicEarCard` | `music_ear` | 音符小耳朵（听音辨高低 / 复述 / 猜歌，原生 PCM 合音，kids_games 专属） |
| `AskUserCard` | `ask_user` | AI 反问收集偏好 |
| `map/MapCard` | `map_card` | 中国地图小课堂（讲解型：34 省可点 + 资料卡 + focus 高亮；点上海原地翻到 16 区地图，区级只讲不考；待答态横幅 → 全屏 sheet） |
| `map/MapQuizCard` | `map_quiz` | 中国地图出题（3 mode：choice/locate/write；待答态横幅 → 全屏 sheet） |
| `map/MapPuzzleCard` | `map_puzzle` | 中国地图拼图（3-8 省拖拽/点选拼回地图，棋盘按本局省份自动聚焦；拼对朗读省名/简称/省会，长按 600ms 提示；按错误次数授 1-3 星；待答态横幅 → 全屏 sheet） |
| `room/RoomEnglishCard` | `room_english` | Open Plan 两层全屋 3D 英语探索（讲解型：Web 容器加载 `rawfile/room3d/` 的 three.js 场景；一层厨房 13 / 餐厅 4 / 客厅 14 / 楼梯 4 / 书房 4，东翼二层主卧 9 / 浴室 7 + 官方 3 块楼板平台，共 55 件可点家具；CC BY 4.0 单件模型 + 自建墙体/门窗外壳，官方 `scene.glb`/`LAYOUT.json`/`.mjs` 不使用不分发；默认全屋，楼层开关「全屋/一层/二层」+ 8 标签切换分区，360° 环绕 + 近侧墙自动隐藏；`RoomNativeBridge` 接原生 TTS；词卡「玩一玩」→ bookcase 程序化书柜 / bathtub 水龙头/泡泡/毛巾 / bed 铺床/被子/枕头 + 中英短句；讲解型不授星） |
| `city/CityEnglishCard` | `city_english` | 小词城 3D 英语探索（讲解型：Web 容器加载 `rawfile/city3d/` 的 three.js 场景，120m × 90m 低多边形城市——主街 + 商业街/学校/公园/医院四街区 + 河流/广场，50 个可点单词（地点 12 / 交通 10 / 街道 9 / 人物 8 / 自然 8 / 动物 3），公交车/汽车/自行车/行人循环 + 路口红绿灯；「全城 / 商业街 / 学校 / 公园 / 医院」5 分区镜头；`CityNativeBridge` 接原生 TTS（先中文后英文），讲解型不授星） |
| `farm/FarmEnglishCard` | `farm_english` | 阳光农场 3D 英语探索（讲解型：Web 容器加载 `rawfile/farm3d/` 的 three.js 场景，140m × 110m 低多边形农场——环形土路串起农舍区、田地区、牧场区、果园池塘，50+ 个可点对象（地点 11 / 动物 15 / 农作物 10 / 农机 8 / 自然 5 / 人物 3；含 3 只可点的小鸡和 1 个羊圈，单词表可增长），拖拉机/农民/小朋友/小狗沿路移动 + 风车转动 + 池塘波纹；动物/人物另有轻量智能体层 `assets/farm-agents.js`——定时轮播 / 昼夜切换 / 点击动物 / 分区镜头四种时机触发吃草、蹦跳、游水、打滚、打鸣、睡觉等小片段，配中英双语气泡（点击朗读，`assets/farm-bubbles.css`）；「全农场 / 农舍区 / 田地区 / 牧场区 / 果园池塘」5 分区镜头；`FarmNativeBridge` 接原生 TTS（先中文后英文）；2026-11-12 起支持 `time_of_day`（`day`/`night`）与 `weather`（`sunny`/`rainy`）参数——老师按 `get_time_info` 与孩子对话传入，缺省按设备时间/晴天；鸡舍升级为前檐雨棚 + 窗/门/舍内夜灯 + 鸡归舍 / 屋檐躲雨 / 清晨打鸣，雨天其它动物就地低头避雨；2026-11-13 起夜晚/下雨时农夫、小孩、小狗、奶奶、小猫会走回农舍门口（第一个大人到门口先开门，全部进屋后关门），天亮/雨停先开门再一个一个出来；田地区收割机巡逻（带尘土）、牧场蝴蝶与低头吃草、果园荷叶/蜻蜓/鸭宝宝，选中光圈跟随所有移动动物；2026-11-13 起牧场有羊圈，夜晚/下雨绵羊和山羊进圈、晴天出圈；马会走回马厩院子；`FarmApp.stats()` 可读 draw call/三角形/网格数；静态合批把场景从约 1419 个 mesh 降到约 818（`farm-models.js` 的 `STATIC_MERGE` 可关闭定位问题）；讲解型不授星） |
| `airport/AirportEnglishCard` | `airport_english` | 3D 机场英语探索（讲解型：Web 容器加载 `rawfile/airport3d/`，three.js r128 + GLTFLoader，polyfork Airport kit 的 50 个可点实体——地点 14 / 飞机 6 / 车辆 12 / 人物 5 / 设施 13，「全机场 / 航站楼 / 停机坪 / 跑道 / 机库维修」5 分区镜头；点实体即读（先中文后英文），单词卡 / 词汇表 / 收集护照；模型以 base64 离线内嵌，CC BY 4.0 署名；讲解型不授星） |
| `cozyfarm/CozyFarmEnglishCard` | `cozy_farm_english` | 3D 暖阳农场英语探索（讲解型：Web 容器加载 `rawfile/cozyfarm3d/`，three.js r128 + GLTFLoader，polyfork Cozy Farm kit 官方 617 位布局、60 个低模部件、55 个可点单词（地点 16 / 动物 7 / 作物 8 / 工具 12 / 自然 11 / 人物 1），「全农场 / 农舍 / 谷仓 / 田地 / 菜园」5 分区镜头；点实体即读（先中文后英文），单词卡 / 词汇表 / 已收集；模型剥离动画后 base64 离线内嵌，布局取自 `scene.glb`，CC BY 4.0 署名；讲解型不授星） |
| `construction/ConstructionSiteEnglishCard` | `construction_site_english` | 3D 工地英语探索（讲解型，不授星）：Web 容器加载 `rawfile/construction3d/`，three.js r128 + GLTFLoader，polyfork Construction Site kit 的 62 个 CC BY 4.0 部件按自有 4m 网格布局（不使用 kit 的官方布局 / `.mjs` / HD）——塔吊、在建三层钢架楼 + 脚手架、挖掘区（泥地 / 土堆 / 沟槽）、环形运输路、临建区；50 个可点单词（机械 17 / 工地 11 / 人物 5 / 工具材料 13 / 地面 4），「全工地 / 塔吊高楼 / 挖土区 / 卡车运输 / 工地临建」5 分区镜头；点实体即读（先中文后英文）；挖掘机臂 / 塔吊回转 / 搅拌筒 / 环路行驶为枢轴代码动画（合并按刚性部件而不是整模型，否则枢轴被焊死），人物带骨骼但无动画片段、代码摆成垂手站姿；重复件（地面砖 / 钢架 / 脚手架 / 围挡）烘成单网格按词整块可点；`tools/construction-assets/` 管线，`verify_data.mjs` 交叉校验五处词表 |
| `character/CharacterEnglishCard` | `character_english` | 3D 人物英语（讲解型，不授星）：Web 容器加载 `rawfile/character3d/`，three.js r128 + GLTFLoader；程序化生成的 Q 版小朋友（`tools/character-assets/` 的 Blender 管线），31 个单词分 3 类——身体 16（head / hair / eye / eyebrow / ear / nose / mouth / cheek / arm / hand / leg / foot / shirt / shorts / hat / glasses，身体部位可直接点中）、动作 7（stand / walk / run / jump / sit / lie / wave）、表情 9（smile / happy / surprised / sad / angry / sleepy / wink / love / cry）；老师传 `mode` + `words` 后卡片先逐个演示并朗读（原生 TTS 先中文后英文），再交给孩子自己点；可换 6 种发型、戴帽子眼镜；模型 base64 内嵌；讲解型不授星 |
| `cartoon/CartoonCard` | `play_cartoon` | 本地动画片播放（季/集索引 + 顺序播放；`Index` 根级 `bindContentCover` 全屏横屏 `AVPlayer` + 进度条；单次 20 分钟 / 每日 60 分钟硬闸，只在集间拦、不切断正在播的一集，不授星） |
| `numberblocks/NumberBlocksCard` | `number_blocks` | 认数字 Numberblocks（讲解型，不授星）：Web 容器加载 `rawfile/numberblocks/` 的纯 CSS 3D 场景（零依赖），1–20 共 20 个方块小人排成 5×4 缩略长廊让孩子自选，点开进舞台——拖拽无限横转 / 纵向 ±60°、呼吸 + 眨眼 + 抛球/滑板/触手等道具动画、快扫切相邻数字、底部 1–20 数字条、▶ 自动巡游按 `numbers` 顺序逐个朗读（原生 TTS 先中文后英文）；`numbers` 只标记「今天的重点」，长廊恒为 20 格；「已看」= 舞台出现过一次，本次会话内有效 |

出题类工具（math_quiz / english_quiz / picture_vocab / listening_quiz / pinyin_quiz / matching_pairs / categorization / map_card / map_quiz / map_puzzle）参数在渲染前经 `utils/*Validation.ets` 预校验，坏题以 `should_retry` 回传 LLM 自行修正。

完整设计文档见 `docs/superpowers/specs/`。

## 关键文档

| 路径 | 用途 |
|------|------|
| `README.md` / `README_EN.md` | 用户向文档（功能、版本、构建） |
| `CHANGELOG.md` | 版本变更历史 |
| `teacher.md` | "小鹿老师"助手系统提示词示例（教学风格、工具调用、出题格式） |
| `docs/superpowers/specs/` | 工具/功能的详细设计 spec（v1 数字华容道、学写字、分类小管家、教学提示词 等） |
| `docs/superpowers/plans/` | 实施 plan（与 spec 一一对应） |
| `.claude/rules/` | 项目级规则文档（如 `number-puzzle-card.md` 描述该组件的完整设计） |
| `.claude/skills/adding-mini-game-tool/SKILL.md` | **新增互动小游戏工具的 10 步配方 + 4-grep 校验**——加新工具前必读 |

## 外部依赖

`entry/oh-package.json5`:
- `@lyb/media-preview` ^1.3.5: 媒体预览
- `@luvi/lv-markdown-in` ^3.4.2: Markdown 渲染

## 已知踩坑（详见 MEMORY.md）

- **JSON-in-template-literal 陷阱**：`rawSchemaJson` 模板字符串中嵌入 JSON schema 时，描述字段里的 ASCII `"` 会在运行时炸 `JSON.parse`——用 `「」` 中文方头括号或全宽引号代替。改完后用 `node -e ...` 提取并 `JSON.parse` 验证，不能只看编译通过。
- **ArkTS 严格模式**：`arr.map(p => ({...}))` 内联对象字面量需显式标注返回类型（`10605038`）；ForEach 回调体内**不能**写 `const x: Foo = {...}` 声明（`10905209`）——抽成返回已构造对象的方法；不允许 `const [a, b] = ...` 解构（`10605074`）。
- **`sys.symbol.*` 命名空间 ≠ iOS SF Symbols**：`stop_fill` / `doc_on_clipboard` 等不存在，可用 `pause_fill` / `doc` 等。
- **`Row.alignItems` 用 `VerticalAlign`、`Column.alignItems` 用 `HorizontalAlign`**——互相翻转时易错。
- **`@Trace` 字段必须在子 Builder 的形参里**才能被识别为响应式依赖；直接读 `this.xxx` 在 `@Builder` 内部有效，**但传字符串快照会断响应式**。
- **rawfile 里的本地网页**用 `resource://rawfile/<dir>/index.html` 加载（`mermaid/`、`document-parser/`、`room3d/`、`city3d/`、`farm3d/` 都是），页面内 `./assets/x.js` 这类相对路径由 ArkWeb 同源解析，无需 `fileAccess`。ArkWeb 没有 `speechSynthesis`，发音要走 `javaScriptProxy` 注入的桥接对象转原生 `TTSService`。
