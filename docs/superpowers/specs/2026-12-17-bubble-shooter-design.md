# 泡泡龙（bubble_shooter）儿童化设计

日期：2026-12-17
定位：`kids_games`（小星游戏老师）专属的泡泡射击小游戏，面向 5-9 岁。

## 1. 为什么做

小星游戏老师已有华容道、迷宫、数独、记忆翻牌、贪吃蛇、连锁反应工厂等，
缺少一个「看着爽、上手快、瞄准有反馈」的轻量小游戏。泡泡龙（Bubble Shooter）是
经典品类，规则只有一条主线：把三个同色泡泡连起来消掉。

给 5-9 岁时，直接照搬成人版会有三个问题：

1. 成人版靠「每 N 发盘面下降一行」制造压力，孩子容易因为一次没瞄好而崩盘；
2. 手机触屏上「松手即发射」会把瞄准时的抖动变成浪费子弹；
3. 随机色库会出现「场上根本没有这个颜色」的死局，孩子只会觉得游戏坏了。

本设计保留「射击、三连、悬空掉落、危险线」这套核心，删掉计时与盘面强制下降，
加入预览、提示、换泡泡和更优待的色彩供给。

## 2. 经典机制与本设计的取舍

| 经典泡泡龙 | 本设计 | 原因 |
|---|---|---|
| 蜂窝盘面、向同色 3 个消除 | 保留 | 品类核心，孩子一看就懂 |
| 消除后悬空泡泡掉落 | 保留 | 最爽的正反馈，也是「先打支撑点」的策略点 |
| 左右墙反弹、顶部粘住 | 保留 | 瞄准预判需要它才成立 |
| 每 N 发盘面整体下降一行 | 不采用 | 小龄孩子需要稳定的盘面；改用「泡泡弹用完」和「红色危险线」两条明确的结束条件 |
| 计时/限时 | 不采用 | 5 岁孩子不应被时间追着跑 |
| 随机下一颗颜色 | 从场上还剩 ≥2 个的颜色里抽 | 避免拿到死颜色 |
| 松手发射 | 拖动瞄准，按「发射」按钮 | 防止误触；也允许先看虚线再决定 |
| 只有瞄准线 | 虚线全轨迹 + 落点幽灵 + 小提示 | 5 岁需要看见「会发生什么」 |
| 无提示 | 「小提示」73 个方向里选当枪最优 | 不会瞄准的孩子也能继续玩 |
| 无换色 | 「换泡泡」交换当前/下一颗 | 降低随机挫败 |
| 只有清盘目标 | 清盘 / 救龙蛋 / 限发数 / 星星泡泡 4 种目标轮换 | 每一关有新鲜感和不同策略 |
| 无特殊泡泡 | 云朵 0；森林炸弹；海洋炸弹+彩虹；星空再加冰块 | 逐步引入，不一次压垮 5 岁孩子 |
| 无收集 | 每关一张贴纸、共 60 张；首次通关解锁 | 给「想再玩一次」一个长期理由 |
| 纯玩法 | 可选学习模式：颜色/形状/数字/字母 + 语音朗读 | 5-9 岁边玩边认，贴合小星老师 |

「小提示」的评分直接复用真实发射的 `applyBubbleShot`：能消就优先消得多的，
不能消就优先接到同色泡泡上；越过危险线的方向重罚。

## 3. 盘面与几何

- 7 列蜂窝格：偶数行 7 格，奇数行 6 格，奇数行整体右移半个泡泡。
- 7 列比 8 列大一圈，手指目标更大；一屏内的信息密度也更低。
- 泡泡半径由画布宽度与「初始行数 + 底部泡泡龙 + 危险线」共同决定，
  手机约 25vp，平板最大 36vp。
- 顶部 `top=0`，第 0 行圆心在 `y=radius`。
- 底部泡泡龙的头中心在 `shooterY + 1.9r`，头半径 `1.85r`，
  留白恰好是 `shooterY = H - 3.8r - 4`。
- 危险线在 `shooterY - 2.4r`；超出这条线判负。
- 新泡泡可以向下生长：吸附时允许在当前最后一行下面新长一行。
- 初始盘面在某个 seed 下固定；60 关都经过离线验证：
  1. 没有现成的三连（否则孩子会问「为什么它们不消」）；
  2. 用「小提示」策略能在泡泡弹预算内达到本关目标（清盘 / 限发数清盘 /
     救龙蛋 / 收星星泡泡；目标类关卡允许提前完成、盘面还剩泡泡）；
  3. 3-4 色的低 8 档额外保证每种颜色至少有一个可打的同色对。
- 特殊泡泡会改变盘面：冰块要打两发，炸弹清邻居，彩虹清同色；4 个 clear/limited
  关卡为了发数预算不加特殊泡泡（`bs_9_1 / bs_15_1 / bs_17_3 / bs_20_2`）。

## 4. 关卡表

固定种子：同 seed = 同盘面 + 同颜色队列。重试仍从同一关重来，方便复盘。
共 **20 个难度、每档 3 关、60 关**：

| 难度 | 初始行 | 颜色 | 泡泡弹 |
|---|---|---|---|
| 1 | 2 | 3 | 18 |
| 2 | 2 | 3 | 17 |
| 3 | 3 | 3 | 20 |
| 4 | 3 | 3 | 19 |
| 5 | 3 | 4 | 22 |
| 6 | 3 | 4 | 21 |
| 7 | 4 | 4 | 24 |
| 8 | 4 | 4 | 23 |
| 9 | 4 | 5 | 27 |
| 10 | 4 | 5 | 26 |
| 11 | 5 | 5 | 30 |
| 12 | 5 | 5 | 29 |
| 13 | 5 | 6 | 34 |
| 14 | 5 | 6 | 33 |
| 15 | 5 | 7 | 38 |
| 16 | 5 | 7 | 37 |
| 17 | 6 | 7 | 44 |
| 18 | 6 | 7 | 43 |
| 19 | 5 | 8 | 44 |
| 20 | 5 | 8 | 43 |

每档 3 个种子都在关卡表里，均由离线脚本按本关目标用「小提示」策略验证可通关。

**4 个世界**（每 5 档）：1-5 云朵世界、6-10 森林世界、11-15 海洋世界、16-20 星空世界。
世界 2 起逐步出现特殊泡泡：炸弹（被消掉时炸周围 6 格）→ 彩虹（被消掉时清同色）→
冰块（第一次同色匹配只碎冰，下一次才消掉）。背景、副标题和贴纸本按世界分组。

**目标轮换**：`clear` 清盘 / `rescue` 救龙蛋 / `limited` 限发数清盘 / `stars` 收星星泡泡，
按关卡循环，每种各 15 关。龙蛋优先放在最下面两行、避开特殊泡泡；被消掉或掉落都算救出。
星星泡泡同理。每关有一张贴纸（`BubbleShooterStickers`），首次通关即解锁。

**进度规则**：每关记录通关次数；一档的 3 关都至少通关一次，这档就算完成。
自动开始难度 = 第一个还没完成的难度（全完成后停在 20）。卡片启动时读存档，
从该难度第一个还没通关的关卡开始。工具参数 `difficulty` 正常省略或传 0；
只有家长/老师明确要求时才传 1-20 手动指定。贴纸不额外存储：该关通关次数 > 0 即视为已解锁。

## 5. 星星

统一规则，不再按难度给多星，也不再按剩余泡泡弹扣星：

- 每通过一关：1 颗星
- 放弃 / 没通关：0 颗
- 一次 session 内通过几关就是几颗（`rounds_won`）

`utils/BubbleShooterLogic.computeBubbleShooterStars(completed, roundsWon)` 是唯一公式，
卡片结算和 `StarRewardService.computeStars('bubble_shooter', payload)` 共用它。

## 6. 交互与界面

### 全屏 sheet（`ChatPage.BubbleShooterSheetBuilder`）

- `CardShell` 统一头部：标题「泡泡龙」、副标题「云朵世界 · 难度 X/20 · 第 Y/3 关」、
  右侧徽章（目标类是「龙蛋 1/2」「星星 1/3」，其余是「泡泡 13」）和「泡泡弹 16」。
  启动时先显示「正在准备泡泡…」读进度。
- 中部 Canvas 画全部游戏：按世界换天空色、蜂窝泡泡（颜色 + 形状/学习文字双编码）、
  危险线、瞄准虚线、落点幽灵、泡泡龙、当前/下一颗泡泡；目标泡泡画金圈+蛋/星，
  炸弹/彩虹/冰块画对应角标。
- 底部操作条：说明文字 + 右侧「学:关/颜色/形状/数字/字母」学习按钮、
  「♪ 开/关」音乐开关 + 三个 44vp 大按钮「换泡泡 / 小提示 / 发射」。
- 结算面板：本局 1 颗星、目标完成情况、本次通过几关/获得几颗星、本局用的泡泡弹、
  新贴纸、贴纸本入口（已收集 X/60）、「下一关 / 再试一次」「玩够了」；
  当前难度三关全过时提示下一次从哪档开始。

### 操作

1. 手指在盘面上按住拖动 → 只改瞄准角，不发射。
2. 虚线从泡泡龙延伸到反弹路径，终点画半透明幽灵泡泡。
3. 按「发射」 → 播放飞行、吸附、消除/掉落动画。
4. 飞行/爆散/掉落期间按钮禁用，避免连点。
5. 一局结束不立刻提交，累计进 session；
   「玩够了 / 不玩了」或关闭 sheet 时只提交一次。

### 形状与颜色

- 8 种：红心 / 黄星 / 蓝水滴 / 绿四叶草 / 紫菱形 / 橙三角 / 粉花朵 / 青六边形。
  颜色之外再给一个形状，色觉不同的孩子也能玩。
- 泡泡颜色、形状、描边和高光都在 Canvas 内自绘，无第三方资源。
- 泡泡龙会跟着瞄准方向转头看。

### 目标与贴纸

- 目标泡泡：初始盘面从下两行选 2-3 个龙蛋或 3 个星星泡泡，金圈标记；被消掉或掉落计数。
- 目标实现：龙蛋/星星全部清掉即过关，允许盘面还剩泡泡；限发数清盘和清盘一样要用完前清掉。
- 贴纸：60 关 60 张，分 4 个世界各 15 张；首次通关解锁，贴纸本按世界展示。
- 贴纸解锁只看该关 `clear count > 0`，与进度同源，不新增存储。

### 学习模式

- 关闭/颜色/形状/数字/字母 5 档；用卡片上的「学习」按钮循环切换，也可由工具 `learn_mode` 指定。
- 颜色模式泡泡显示「红/黄/蓝…」，破泡读「红色」；形状模式保留形状图标，破泡读「爱心」等。
- 数字和字母按关卡轮换映射：每关同色同号/同字母（仍可按颜色配对），数字覆盖 1-20、
  字母覆盖 A-Z。破泡时通过现有 `TTSService` 朗读；关闭学习或静音总开关时不读。

## 6.1 音频

### 背景音乐

- 8 小节、100 BPM、C 大调，19.2 秒循环；钟琴感的音乐盒主旋律 + 慢起慢收的暖垫和弦 + 轻低音
- 原创纯合成，不依赖任何第三方音频素材；尾巴在循环缓冲里绕回开头，边界落差约 0.001，可无缝循环
- 默认开启，卡片上有「♪ 开/关」按钮；BGM 循环播放，卡片销毁/关闭时停止释放

### 反馈音

| 事件 | 音效 |
|---|---|
| 按下「发射」 | `sfx_fire.wav` 短促上滑 |
| 子弹撞左右墙 | `sfx_bounce.wav` 轻弹一下；一枪可响多次，跟飞行轨迹同步 |
| 同色三连爆破 | `sfx_pop.wav` 明亮的钟琴 pop |
| 悬空泡泡掉落 | `sfx_drop.wav` 下行滑音，爆破后 170ms 响起 |
| 接到盘面但没有消除 | `sfx_stick.wav` 轻「嗒」 |
| 换泡泡 | `sfx_swap.wav` 两音上行 |
| 小提示 | `sfx_hint.wav` 双铃声 |
| 通关 / 失败 | `sfx_win.wav` / `sfx_lose.wav` |

### 播放

`services/BubbleShooterAudioService.ets`：使用系统 SoundPool（低延迟、可并发），从
rawfile 用 `getRawFdSync` + `SoundPool.load(fd, offset, length)` 加载 10 个 WAV。
`STREAM_USAGE_MUSIC` 按系统 SoundPool 文档走混音模式，尽量不打断老师语音；BGM 音量 0.30，
反馈音 0.42-0.72。所有初始化/播放失败静默降级，不影响游戏。每张卡片一个实例，
`aboutToDisappear` 里 `release()`，避免 BGM 残留。卡片监听 `app_background` 停 BGM，
回到前台后在下一次瞄准/换泡泡/提示/发射或切关时自动续播。

## 7. 结果载荷

```json
{
  "completed": true,
  "difficulty": 5,
  "level_id": "bs_5_2",
  "shots_total": 22,
  "shots_left": 8,
  "misfires": 2,
  "best_stars": 3,
  "star": 3,
  "rounds_played": 4,
  "rounds_won": 3,
  "session_popped": 63,
  "bubbles_left": 0,
  "next_difficulty": 5,
  "learn_mode": "colors",
  "goal": "rescue",
  "goal_met": true,
  "sticker_unlocked": true,
  "sticker": "🎀 蝴蝶结"
}
```

- `completed`：本次 session 至少通过一关。
- `star`：本次通过关数（每关 1 颗）。`best_stars` 保留同值以兼容旧读取。
- `rounds_won` / `rounds_played`：通过 / 玩过的局数。
- `next_difficulty`：按当前存档，下一次自动从哪一档开始。
- `shots_*` / `misfires`：最佳一局的数据；`level_id` 是最好一局的关卡。
- `learn_mode`：当前学习模式；`goal` / `goal_met`：当前关卡目标和本局是否达成。
- `sticker_unlocked` / `sticker`：本局是否首次解锁贴纸、贴纸名称。

## 8. 代码落点

| 文件 | 作用 |
|---|---|
| `utils/BubbleShooterLogic.ets` | 纯逻辑：RNG、蜂窝邻居、射击模拟、吸附、消除、悬空、小提示、星星、撞墙点 |
| `utils/BubbleShooterProgress.ets` | 逐关进度纯函数：解析、计数、三关完成、下一难度、首个未通关关、贴纸数 |
| `utils/BubbleShooterGoals.ets` | 目标文案、目标泡泡选取（避开特殊泡泡） |
| `utils/BubbleShooterSetup.ets` | 关卡运行时：盘面 + 特殊泡泡 + 目标泡泡 |
| `utils/BubbleShooterStickers.ets` | 60 张贴纸与关卡/世界映射 |
| `utils/BubbleShooterWorlds.ets` | 4 个世界的名称、背景色、难度范围 |
| `utils/BubbleShooterLearn.ets` | 学习模式的颜色/形状/数字/字母映射与标签 |
| `services/BubbleShooterProgressService.ets` | PreferencesService 读写 + 串行保存 |
| `utils/BubbleShooterLevels.ets` | 20 档 × 3 关、共 60 关固定 seed 表（目标、特殊泡泡、贴纸、特殊选位种子） |
| `utils/BubbleShooterValidation.ets` | difficulty 0-20（0=自动）/ 1-20 手动 clamp + learn_mode 校验 + 标签 |
| `components/BubbleShooterCard.ets` | 全屏卡片：Canvas、拖动瞄准、动画、进度、目标、贴纸本、学习模式、TTS、结算 |
| `services/BubbleShooterAudioService.ets` | SoundPool：循环 BGM + 反馈音 + 音乐开关 + 释放 |
| `resources/rawfile/bubble/*.wav` | 原创合成音频（BGM + 9 个反馈音） |
| `tools/bubble-audio/generate.mjs` | 音频素材生成器（可复现） |
| `components/MessageBubble.ets` | 待答入口横幅 + 时间线结果摘要 |
| `components/chat/ChatMessageListSection.ets` | 透传 `onOpenBubbleShooterSheet` |
| `pages/ChatPage.ets` | sheet 状态、builder、onAnswer |
| `config/BuiltinTools.ets` | 工具注册、schema、执行器 |
| `services/ToolExecutionService.ets` | `handleBubbleShooter` 挂起/唤醒、recordStarEvent |
| `models/StarEventModels.ets` | `bubble_shooter` 的 10 处漂移点 |
| `services/StarRewardService.ets` | 星级计算 |
| `models/AssistantModels.ets` | kids_games 白名单、系统提示词 |
| `components/kids/KidsSubjectCatalog.ets` | 小游戏今日计数与起始提示 |

## 9. 验证

- `hvigorw assembleHap`（默认 target）编译通过。
- `hvigorw assembleHap -p module=entry@ohosTest` 编译通过（测试目标）。
- 所有 38 个工具 schema 的 `rawSchemaJson` 通过 `JSON.parse` 批量校验。
- `StarEventModels` 4-grep 对账：
  - `META_BUBBLE_SHOOTER` 出现 2 处（声明 + metaRecord）；
  - `byType.bubble_shooter` 3 处（接口 / 空汇总 / 取桶）；
  - `return META_BUBBLE_SHOOTER` 1 处；
  - `return byType.bubble_shooter` 1 处。
- `MessageBubble` 的 `isBubbleShooterFunctionName` 7 处：
  import、点击可达、2 条默认展开链、渲染守卫、点击分发、时间线内容分发。
- 纯逻辑离线验证（Node + 与 ArkTS 同算法）：
  - 60 关初始盘面无三连；60 关按各自目标用「小提示」策略在泡泡弹预算内通过；
  - 特殊泡泡逻辑：冰块两发、炸弹炸邻居、彩虹清同色；4 个 clear/limited 关卡无特殊泡泡；
  - 单元测试覆盖固定盘面、行长度、三消 + 悬空、几何、小提示、撞墙点、星级、20 档结构、进度规则、
    学习模式映射、目标选取、60 张贴纸、4 个世界、特殊泡泡与运行时选位。
- 进度测试：解析坏存档、逐关计数、三关完成一档、自动下一档、全完成停在 20；贴纸数=已通关关卡数。
- 学习模式测试：5 档标签、循环顺序、颜色/形状名、数字 1-20 与字母 A-Z 的同色稳定、显示/朗读文案。
- 目标/贴纸测试：四类目标均衡 15 关、目标泡泡优先下两行且避开特殊泡泡、60 张贴纸/4 世界各 15 张。
- 音频素材：`node tools/bubble-audio/generate.mjs` 生成 10 个 WAV，已确认 HAP 内含 `resources/rawfile/bubble/`；本环境无法试听，听感需要在真机/耳机里确认。
- 未做：真机安装/听感验证、TTS 与 BGM 同时播放的听感（本次环境没有连接设备/签名）。

## 10. 参考

- 常见六边形泡泡龙玩法：3 个同色相连消除、悬空掉落、碰到危险区结束、盘面周期性下移。
  例如 [就是玩消除（好游快爆）](https://m.3839.com/c/199312.htm)。
- 面向 4-8 岁孩子的低压力泡泡射击做法：大泡泡、无压力、虚线落点、
  拖拽瞄准；本设计进一步把「松手发射」改成独立「发射」按钮。
  例如 [Bubble Buddies](https://apps.apple.com/af/app/bubble-buddies-bubble-shooter/id6821714050)。
- 落点幽灵与换泡泡的通用交互参考见 [Coreburst](https://github.com/christianpasinrey/coreburst)。
