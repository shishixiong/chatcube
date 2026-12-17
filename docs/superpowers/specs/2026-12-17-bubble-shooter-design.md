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
- 初始盘面在某个 seed 下固定，所有关卡都经过离线验证：
  1. 没有现成的三连（否则孩子会问「为什么它们不消」）；
  2. 每种颜色至少有一个同色对；
  3. 小提示策略能在泡泡弹用完前清盘。

## 4. 关卡表

固定种子，同 seed = 同盘面 + 同颜色队列。重试仍从同一关重来，方便复盘。

| 难度 | 年龄 | 初始行 | 颜色 | 泡泡弹 | 关卡 seed |
|---|---|---|---|---|---|
| 1 | 5 岁 | 2 | 3 | 16 | 54 / 99 / 130 |
| 2 | 5-6 岁 | 3 | 3 | 20 | 12695 / 14372 / 18802 |
| 3 | 7-8 岁 | 4 | 4 | 28 | 1468 / 3565 / 6358 |
| 4 | 8-9 岁 | 5 | 4 | 34 | 14999 / 39626 / 56188 |

每档 3 关，循环。当前不在「下一关」里自动升难度，难度一直由老师按
`child_profile.observation / spatial_reasoning` 选择。

## 5. 星星

`utils/BubbleShooterLogic.computeBubbleShooterStars`：

- 未通关：0
- 通关：难度基础星（1 / 2 / 3 / 5）
- 通关时剩余泡泡弹不足 20%：再减 1，最低 1

卡片与 `StarRewardService.computeStars('bubble_shooter', payload)` 共用这一纯函数。
「泡泡弹剩余不足」看的是本次 session 中**最佳一局**的 `shots_left / shots_total`。

## 6. 交互与界面

### 全屏 sheet（`ChatPage.BubbleShooterSheetBuilder`）

- `CardShell` 统一头部：标题「泡泡龙」、副标题「小小泡泡 · 第 N 关」、
  右侧徽章「泡泡 13」「泡泡弹 16」。
- 中部 Canvas 画全部游戏：天空、云、蜂窝泡泡（颜色 + 形状双编码）、
  危险线、瞄准虚线、落点幽灵、泡泡龙、当前/下一颗泡泡。
- 底部操作条：说明文字 + 右侧「♪ 开/关」音乐开关 + 三个 44vp 大按钮「换泡泡 / 小提示 / 发射」。
- 结算面板：星星、本局用了多少发、本次玩了几局赢了几局、本次最佳星数、
  「下一关 / 再试一次」和「玩够了」。

### 操作

1. 手指在盘面上按住拖动 → 只改瞄准角，不发射。
2. 虚线从泡泡龙延伸到反弹路径，终点画半透明幽灵泡泡。
3. 按「发射」 → 播放飞行、吸附、消除/掉落动画。
4. 飞行/爆散/掉落期间按钮禁用，避免连点。
5. 一局结束不立刻提交，累计进 session；
   「玩够了 / 不玩了」或关闭 sheet 时只提交一次。

### 形状与颜色

- 红心 / 黄星 / 蓝水滴 / 绿四叶草 / 紫菱形。
  颜色之外再给一个形状，色觉不同的孩子也能玩。
- 泡泡颜色、形状、描边和高光都在 Canvas 内自绘，无第三方资源。
- 泡泡龙会跟着瞄准方向转头看。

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
  "difficulty": 2,
  "level_id": "bs_2_2",
  "shots_total": 20,
  "shots_left": 8,
  "misfires": 2,
  "best_stars": 2,
  "star": 2,
  "rounds_played": 3,
  "rounds_won": 2,
  "session_popped": 39,
  "bubbles_left": 0
}
```

- `completed`：本次 session 至少赢过一局。
- `shots_*` / `misfires`：最佳一局的数据。
- `star` / `best_stars`：本次 session 最佳星数（服务端会再用 `computeBubbleShooterStars` 算一遍，防漂移）。
- `rounds_*` / `session_popped`：给老师做过程性评价。

## 8. 代码落点

| 文件 | 作用 |
|---|---|
| `utils/BubbleShooterLogic.ets` | 纯逻辑：RNG、蜂窝邻居、射击模拟、吸附、消除、悬空、小提示、星星 |
| `utils/BubbleShooterLevels.ets` | 12 关固定 seed 表 |
| `utils/BubbleShooterValidation.ets` | difficulty 1-4 clamp + 档位标签 |
| `components/BubbleShooterCard.ets` | 全屏卡片：Canvas、拖动瞄准、动画、session、结算 |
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
  - 12 关初始盘面无三连、每色有对、小提示策略通关；
  - 单元测试覆盖固定盘面、行长度、三消 + 悬空、几何、小提示存在性、星级。
- 音频素材：`node tools/bubble-audio/generate.mjs` 生成 10 个 WAV，已确认 HAP 内含 `resources/rawfile/bubble/`；本环境无法试听，听感需要在真机/耳机里确认。
- 未做：最佳星数持久化、真机安装/听感验证（本次环境没有连接设备/签名）。

## 10. 参考

- 常见六边形泡泡龙玩法：3 个同色相连消除、悬空掉落、碰到危险区结束、盘面周期性下移。
  例如 [就是玩消除（好游快爆）](https://m.3839.com/c/199312.htm)。
- 面向 4-8 岁孩子的低压力泡泡射击做法：大泡泡、无压力、虚线落点、
  拖拽瞄准；本设计进一步把「松手发射」改成独立「发射」按钮。
  例如 [Bubble Buddies](https://apps.apple.com/af/app/bubble-buddies-bubble-shooter/id6821714050)。
- 落点幽灵与换泡泡的通用交互参考见 [Coreburst](https://github.com/christianpasinrey/coreburst)。
