# 机器人编程启蒙（robot_coder）设计

日期：2026-12-24
定位：`default`（小星老师）+ `kids_games`（小星游戏老师）可调用的互动小游戏，面向 5-8 岁。
状态：设计稿（待评审）

## 1. 为什么做

小星游戏老师已有华容道、迷宫、数独、记忆翻牌、贪吃蛇、打地鼠、连锁反应工厂、泡泡龙，
但**没有图形化编程启蒙**这一品类。孩子的逻辑训练都停留在「走一步看一步」的谜题上，
缺少「先排出完整计划 → 运行 → 看哪一步错了 → 修改重跑」的**程序思维**闭环。

同品类的成熟产品都把「指令序列 + 循环」做成了低龄主打：

- Learnaroos「Robot Steps」（instruction sequence）
- Sabrina's Game Room「Robot Coder / Loop Coder」（拖箭头指令让机器人走到目标 / 用循环收齐宝石）
- Kahoot! Coding by DragonBox（sequences & loops，不用打字）
- Samio「Code Quest」（拖拽彩色指令块引导机器人过格子迷宫）

本设计做的是**儿童图形化编程迷宫**：孩子不写代码，用「前进 / 左转 / 右转 / 重复 N 次」
积木拼出程序，让机器人收集宝石走到星星。纯 ArkTS 实现，零外部素材，可离线玩。

## 2. 经典机制与本设计的取舍

| 经典机制（Lightbot / Code.org / 同类 App） | 本设计 | 原因 |
|---|---|---|
| 网格棋盘 + 机器人 + 目标点 | 保留 | 品类核心，孩子一眼看懂 |
| 前进 / 左转 / 右转 | 保留 | 指令集最小，不需要识字 |
| 循环块 `重复 N 次` | 保留，但**不允许嵌套** | 顺序 + 简单循环已覆盖 6-8 岁核心概念；嵌套对 UI 和心智都过重 |
| 条件判断 / 变量 / 函数 / 自由写代码 | 不做 | 超出 5-8 岁目标年龄 |
| 计时 / 步数限制 / 生命值 | 不做 | 小龄孩子不应被时间追着跑；失败只提示不惩罚 |
| 一次失败就重置程序 | 不做：程序保留，只把机器人送回起点 | 调试的核心是「改哪一步」，不是重新拼一遍 |
| 拖动指令到程序区 | 改成**点按追加**（点击命令 → 追加到当前目标；点 ✕ 删除） | 触屏拖拽对 5 岁误差大；点按和项目内其它卡片手势一致 |
| 每走一步自动计步 | 棋盘逐指令动画 + 当前执行的指令高亮 | 孩子要看见「指令」和「动作」的对应关系 |
| 每关一个固定图 | 4 档难度 × 8 关 = 32 个内置关卡，带主题皮肤 | 内置关卡可离线验证可解性与最优解，避免 LLM 生成死题 |
| 需要金币/内购解锁 | 无；按存档自动从第一个未通关关卡开始 | 与现有游戏一致 |
| 程序任意长 | 每关有 `maxTokens` 指令预算（图标显示 `指令 3/8`） | 「用更少的指令」是循环思维的直接反馈 |
| 目标 = 到达终点 | 有宝石的关卡必须**收集全部宝石并到达终点** | 给程序增加「中间目标」，也方便 AI 讲「先做什么再做什么」 |

## 3. 核心玩法与规则

### 3.1 棋盘

- 坐标系：`row` 0 在顶部、`col` 0 在左侧；方向 `N/E/S/W`（`N` = 向上）。
- 格子类型：空地、障碍（墙 `🧱`）、宝石 `💎`（可多个）、终点 `⭐`、起点（机器人初始位置 + 初始朝向）。
- 网格尺寸：难度 1 为 3×3~3×4，难度 2 为 4×4~4×5，难度 3 为 4×5~5×5，难度 4 为 5×5~6×6。
- 场地固定居中绘制，最大 6×6；每格边长随容器自适应，最小约 44vp（触屏可读）。

### 3.2 指令

| 指令 | 行为 | 说明 |
|---|---|---|
| 前进 `forward` | 朝当前方向走 1 格 | 前方越界或墙 → 运行失败 |
| 左转 `left` | 逆时针转 90° | 不移动 |
| 右转 `right` | 顺时针转 90° | 不移动 |
| 重复 `repeat` | `重复 N 次 { 指令列表 }` | N = 2~`maxRepeat`（默认 5），循环体最多 `loopBodyMax`（4）条**简单指令**；**v1 禁止嵌套**（循环体里不能放循环） |

指令预算 `tokenCount` 规则：

- 一条简单指令 = 1 token；
- 一个 `repeat` 块 = 1 token（块头）+ 循环体内每条简单指令各 1 token；
- 例：`重复 5 次 { 前进 }` = 2 tokens；`重复 4 次 { 前进 前进 右转 }` = 4 tokens。

`maxTokens` 是整份程序（主序列 + 所有循环体）的 token 总上限。达到上限后指令面板按钮置灰，
并提示「指令用完啦，可以删掉一条再试试」。

### 3.3 程序结构

```ts
export type RobotDirection = 'N' | 'E' | 'S' | 'W'
export type RobotSimpleOp = 'forward' | 'left' | 'right'

/** 循环块：body 只允许简单指令，v1 禁止嵌套 */
export interface RobotRepeatNode {
  type: 'repeat'
  count: number          // 2..maxRepeat
  body: RobotSimpleOp[]  // 0..loopBodyMax
}

export type RobotToken =
  | { type: 'forward' }
  | { type: 'left' }
  | { type: 'right' }
  | RobotRepeatNode

export type RobotProgram = RobotToken[]
```

### 3.4 运行与判定

1. 点「▶ 运行」：`runs += 1`（无论成功、失败、半途停下，每按一次运行算一次）。
2. 程序展开成原始操作序列（`repeat` 展开 N 次），上限保护 200 个操作。
3. 从起点朝初始方向执行；逐操作记录 trace 帧（见 §3.5）。
4. **成功判定是即时的**：某一步前进后机器人到达终点且所有宝石已收集（没有宝石的关卡只看终点），
   运行立刻停止，`reason = 'goal'`，**后续多余指令不再执行**（避免「已经到星星了怎么还撞墙」）。
   成功后自动进入关卡通过面板（§6.4）；本关计入 session。
5. 失败 / 结束条件：
   - `hit_wall` / `out_of_bounds`：前进时撞墙或越界。机器人停在碰撞帧 400ms，
     提示「撞到墙啦 🧱 检查一下程序吧」；
   - `incomplete`：程序全部执行完，既没撞墙也没成功（停在半路，或停在终点但宝石还没集齐）。
     提示按终态区分：停在终点但宝石未集齐 →「还有宝石没收集到哦」；否则 →
     「机器人停下来了，还没走到星星那里」；
   - `max_ops`：超过 200 个操作（极端防御，正常关卡不会触发）。
   失败 / 结束后机器人**回到起点，程序保留不删**，不扣星，孩子可以修改后再按运行。

### 3.5 执行 trace

```ts
export interface RobotRunFrame {
  opIndex: number        // 第几个原始操作
  tokenIndex: number     // 对应顶层 token（循环体内的操作归到所在 repeat token）
  bodyTokenIndex: number // 循环体内第几条简单指令；不在循环内 = -1
  row: number
  col: number
  dir: RobotDirection
  gemsCollected: number
  event: 'move' | 'turn_left' | 'turn_right' | 'collect' | 'hit_wall' | 'out_of_bounds' | 'goal'
}

export interface RobotRunResult {
  success: boolean
  reason: 'goal' | 'hit_wall' | 'out_of_bounds' | 'incomplete' | 'max_ops'
  frames: RobotRunFrame[]
  gemsCollected: number
  gemsTotal: number
  opsExecuted: number
  finalRow: number
  finalCol: number
  finalDir: RobotDirection
}
```

**帧粒度约定**：每个原始操作产生且只产生 1 帧（`frames.length === opsExecuted`）。

- 转向帧 `event = 'turn_left' | 'turn_right'`；
- 前进帧默认 `'move'`；这一步踩到未收集的宝石时**同一帧**升级为 `'collect'`（不额外加帧）；
- 这一步同时达成通关条件时**同一帧**升级为 `'goal'`（不额外追加终态帧，`opsExecuted = opIndex + 1`）；
- 撞墙 / 越界时该帧为 `'hit_wall' | 'out_of_bounds'`，机器人坐标仍为撞击前的位置，`dir` 不变。

卡片按 `frames` 顺序播放动画：移动 260ms（`collect` 帧在移动中叠加宝石消失 + 闪光）、转向 180ms、
撞墙抖动 220ms；当前执行的指令 token 高亮（循环体内时高亮循环块 + 体内那条指令）。
运行期间禁用指令编辑与「运行」按钮，避免连点。

### 3.6 星级

`utils/RobotCoderEngine.ets` 的 `computeRobotCoderStars` 是唯一公式，卡片结算与
`StarRewardService.computeStars('robot_coder', payload)` 共用（后者直接读 session 汇总的 `stars_total`）：

```ts
export function computeRobotCoderStars(
  completed: boolean,
  runs: number,          // 本关按了几次「运行」（含失败）
  tokensUsed: number,    // 成功那次运行时程序占用的 token 数
  optimalTokens: number  // 本关参考最优解 token 数
): number {
  if (!completed) return 0
  if (runs <= 1 && tokensUsed <= optimalTokens) return 3
  if (runs <= 2) return 2
  return 1
}
```

| 情况 | 星星 |
|---|---|
| 第一次运行就成功，且程序 token 数 ≤ 最优解 | 3 |
| 运行 ≤ 2 次成功，或第一次运行成功但没用最短程序 | 2 |
| 运行 ≥ 3 次仍通关 | 1 |
| 未通关 / 放弃 / 关闭 | 0 |

例：难度 3 某关最优解是 `重复 5 次 { 前进 }`（2 tokens）：
- 孩子写 `重复 5 次 { 前进 }`，一次运行成功 → 3★
- 孩子写 `前进×5`（5 tokens），一次运行成功 → 2★（不是最优）
- 孩子先撞墙一次，改对后成功 → 2★
- 改了三次才过 → 1★

## 4. 关卡库与难度

**v1 使用内置关卡库**（`utils/RobotCoderLevels.ets`），共 **4 档难度 × 8 关 = 32 关**。
AI 不生成棋盘，只选择难度和主题；每次卡片启动由存档决定具体关卡（见 §5）。

### 4.1 难度分档

| 难度 | 年龄建议 | 棋盘 | 墙 | 宝石 | 循环 | 指令预算 | 关卡重点 |
|---|---|---|---|---|---|---|---|
| 1 小小机器人 | 5 岁 | 3×3~3×4 | 0~1 | 0~1 | 关 | 6 | 直走 → 单次转弯 → 连续转弯；认识「走一步」「转个弯」 |
| 2 绕过障碍 | 5-6 岁 | 4×4~4×5 | 1~3 | 0~2 | 关 | 8 | 绕开墙、先拿宝石再到终点、路径顺序（先左后右） |
| 3 学会重复 | 6-7 岁 | 4×5~5×5 | 1~3 | 0~3 | **开** | 8 | 直线重复（`重复 5 次 {前进}`）→ 带转弯的循环（方形绕圈）→ 两段循环 |
| 4 小小工程师 | 7-8 岁 | 5×5~6×6 | 2~4 | 1~4 | **开** | 8 | 预算收紧，**必须用循环**才能完成；多宝石顺序、循环 + 转弯组合 |

难度 3 第一关必须是「无墙、直路 + 宝石」的纯直线重复教学关；难度 4 每关 `optimalTokens` 必须严格
小于「不用循环展开后的简单指令数」，保证循环是必要的。

### 4.2 关卡数据模型

```ts
export interface RobotCoderLevel {
  id: string                 // 'rc_1_1' .. 'rc_4_8'
  difficulty: number         // 1..4
  index: number              // 档内 1..8
  rows: number
  cols: number
  start: { row: number; col: number }
  facing: RobotDirection
  goal: { row: number; col: number }
  walls: Array<{ row: number; col: number }>
  gems: Array<{ row: number; col: number }>
  loopEnabled: boolean
  maxTokens: number
  maxRepeat: number          // 2..5；loopEnabled=false 时忽略
  loopBodyMax: number        // 4；loopEnabled=false 时忽略
  optimalTokens: number
  referenceProgram: RobotProgram  // 参考解，必须能通关且 token 数 === optimalTokens
}
```

关卡结构约束（离线校验 + 单元测试逐关跑）：

1. `start` / `goal` 在棋盘内且不重合；都不在 `walls` 里；
2. `walls` / `gems` 无重复、都在棋盘内；`gems` 不与 `start` 或 `goal` 重合；
3. `referenceProgram` 经 `runProgram` 执行 `success === true`；
4. `tokenCount(referenceProgram) === optimalTokens && optimalTokens <= maxTokens && optimalTokens <= 6`
   （上限 6 让「穷举更短程序」的离线校验保持快速）；
5. `loopEnabled === false` 时 `referenceProgram` 不含 `repeat`；
6. 离线穷举器确认不存在 token 更少的解（难度 1-2 用 BFS/穷举简单指令序列，难度 3-4 额外枚举
   1 层循环结构，token 上限 ≤ 8，搜索空间可控）；
7. 难度 4 每关都满足「无循环解需要超过 `maxTokens` 条简单指令」或「最优解含循环」。

### 4.3 主题（纯视觉）

`theme` 只影响背景/配色/emoji 与开场 TTS 文案，不影响规则和关卡数值：

| theme | 称呼 | 墙 | 宝石 | 终点 | 背景 |
|---|---|---|---|---|---|
| `space`（默认） | 太空站 | 🧱 | 💎 | ⭐ | 深蓝星空 |
| `farm` | 阳光农场 | 🌳 | 🥕 | 🌻 | 草绿 |
| `kitchen` | 小厨房 | 🧱 | 🍓 | 🍰 | 暖白 |

机器人图标统一用 🤖，方向用叠加的小三角/箭头表示（避免 emoji 朝向歧义）。
主题具体配色在实现时按 `KidsBrandTokens` 的柔和色系取 3 套浅色 + 深色适配。

## 5. 进度与存档

- Preferences 键：`robot_coder_progress_v1`（常量放 `PreferencesService`，沿用
  `NUMBER_PUZZLE_BEST_TIME_PREFIX` 的命名习惯）。
- 存储格式：JSON 字符串 `{ "rc_1_1": 3, "rc_1_2": 2 }`，key = 关卡 id，value = 历史最佳星数（1~3）。
- `services/RobotCoderProgressService.ets` 负责 load / save（解析失败静默回退空对象，写回串行化）。
- 每次通关后更新 `best = max(旧值, 本关星数)` 并异步保存。
- 自动选关：工具参数给 `difficulty = d` 时，取该档内第一个**未通关**（无存档或最佳星数为 0）的关卡；
  若 8 关都已通关，从该档第 1 关重新开始。
- 「下一关」：取当前关 `index + 1`（8 → 1 循环）中本会话还没通关的第一个关卡；本会话 8 关全部
  通关后不再显示「下一关」，改为提示「这一档全部通关啦！」，只保留「玩够了」。
- **会话内去重**：同一关卡在同一 session 内重复通关只计一次——首次通关计入 `levels_cleared` 与
  `stars_total`；重复通关仍更新个人最佳星存档并展示结算面板，但不再加分（防止无限刷星）。
  同一关在本会话内多次通关时取最高星计入 `stars_total`。
- 一档 8 关全部至少通关一次后，会话结算的 `suggest_next_difficulty = min(4, d + 1)`，否则保持 `d`。

## 6. 界面与交互

### 6.1 入口与全屏 sheet

- 与 `bubble_shooter` / `maze` / `whack_a_mole` 一致：AI 调 `robot_coder` → 气泡出现
  「🤖 机器人编程」待答入口横幅 → 点击后 `ChatPage` 用 `bindContentCover` / `bindSheet`
  打开**全屏 sheet**（棋盘和指令区需要整屏空间，不内联渲染）。
- 打开时 `RobotCoderCard` 按 `toolCall.arguments` + 存档初始化首关。
- 关闭 sheet 或点「玩够了」时只提交一次 `onAnswer`（`submitted` 守卫），之后隐藏横幅并显示结果摘要。

### 6.2 界面布局（竖屏）

```
┌──────────────────────────────────────┐
│ 🤖 机器人编程    太空站 · 难度 2 · 第 3/8 关  [不玩了] │
│  ⭐⭐⭐ 最佳   ·   指令 3/8              │
├──────────────────────────────────────┤
│                                      │
│        ┌───┬───┬───┬───┐             │
│        │🤖▶│   │💎 │   │             │  ← 棋盘（方格居中）
│        ├───┼───┼───┼───┤             │
│        │🧱 │   │🧱 │   │             │
│        ├───┼───┼───┼───┤             │
│        │   │   │   │⭐ │             │
│        └───┴───┴───┴───┘             │
│                                      │
├──────────────────────────────────────┤
│ 程序： [ ⬆前进 ✕ ] [ 🔁重复 [−]3[+]│  │
│        [ ⬆前进 ✕ ] [ ↱右转 ✕ ]  [✕] ] │  ← 指令槽（可横向滚动）
├──────────────────────────────────────┤
│ [⬆ 前进] [↰ 左转] [↱ 右转] [🔁 重复]    │  ← 指令面板
│       [ ▶ 运行 ]   [ ↺ 清空 ]           │
└──────────────────────────────────────┘
```

- 顶部：标题「机器人编程」+ 副标题「主题 · 难度 N · 第 K/8 关」+ 当前关最佳星 / 指令预算；
  右上角「不玩了」是唯一放弃出口（点击需一次确认「真的不玩了吗？」）。
- 棋盘：每格圆角卡片；起点/机器人用 🤖 + 方向箭头；墙、宝石、终点按主题 emoji；
  已收集的宝石格变空；机器人在格间平滑移动；撞墙时格子抖一下 + 机器人轻微回弹。
- 程序区：横向滚动；简单 token 显示「图标 + 文字 + ✕」；循环块显示标题
  `🔁重复 [−] N [+]`（N 范围 2~`maxRepeat`）、循环体 token 行、右上角 ✕（删整块）、
  底部「＋」提示「点这里往循环里加指令」。循环体为空时禁止运行并提示「循环里还没有指令哦」。
- 指令面板：`前进 / 左转 / 右转` 三个大按钮（≥ 56vp 高），`重复` 按钮仅 `loopEnabled` 时出现。
- 底部：「▶ 运行」「↺ 清空」两个按钮。运行中按钮禁用并变成「运行中…」。

### 6.3 程序编辑交互（循环块）

- **当前目标容器**：默认是主程序末尾。点某循环块的循环体区域 / 「＋」 → 该循环块成为当前目标
  （高亮边框 + 顶部提示「正在填：重复 N 次」）；再点主程序空白区或按「返回主程序」取消。
- 新建 `重复` 块时自动成为当前目标，方便孩子马上往循环里加指令。
- 点指令面板的简单指令 → 追加到当前目标末尾；当前目标已满（达到 `maxTokens` 或循环体达到 `loopBodyMax`）
  时按钮置灰并给一次性文字提示。
- 删除：点 token 上的 ✕；删除块时连同循环体一起删除。
- 循环体非空且主程序/循环体里有无限重复可能的程序不做静态拦截，交给运行时 200 操作上限保护。
- 运行失败后程序**原样保留**，机器人回起点，可继续编辑；「清空」会把主程序和所有循环体清空。

### 6.4 结果与反馈

- **失败 / 未完成**（`hit_wall` / `out_of_bounds` / `incomplete`）：机器人停在碰撞位置 400ms
  （`incomplete` 不停留）后回到起点；顶部条按 §3.4 给对应提示（撞墙「看看是哪一步走错了？」/
  「还有宝石没收集到哦」/「机器人停下来了，还没走到星星那里」）；不弹窗、不扣星；
  TTS（可选，受全局朗读开关控制）读同义短句。
- **通关**：撒星星动画（复用项目内已有星星粒子/缩放动画风格），弹出轻量结算面板：
  - 本关星星（1~3 颗按 §3.6 公式）+ 文案（3★「一次就对，还是最短程序！」/ 2★「通关啦，试试一次做对或更短的指令」/ 1★「通关啦，多练几次会更快」）
  - 指令对比：「你用了 4 条指令，最少只要 2 条哦」
  - 按钮「下一关」「玩够了」；本会话 8 关全通后「下一关」隐藏，提示「这一档全部通关啦！」
- **会话结束**（玩够了 / 关闭 sheet / 不玩了确认）：若本会话至少通过一关 → 提交 `completed: true` +
  `stars_total`；一关未过 → `completed: false, stars_total: 0`。
- TTS：进入关卡读目标（「帮机器人收集宝石，走到星星那里」／无宝石关「帮机器人走到星星那里」），
  通关读夸奖；失败不自动读长句（避免打断），由孩子自己看提示。
- 不依赖任何音频素材（v1 不接 SoundPool/BGM）；如后续要加音效再按 `BubbleShooterAudioService` 模式扩展。

## 7. 结果载荷与星星

```json
{
  "completed": true,
  "difficulty": 3,
  "theme": "space",
  "levels_played": 2,
  "levels_cleared": 2,
  "stars_total": 5,
  "best_stars": 3,
  "last_level_id": "rc_3_2",
  "last_level_stars": 2,
  "last_runs": 2,
  "last_tokens_used": 4,
  "last_optimal_tokens": 3,
  "next_level_id": "rc_3_3",
  "suggest_next_difficulty": 3
}
```

- `levels_played`：本会话开始过的**不同关卡**数（同一关重复进入只计 1；开始进入即计 1）。
- `levels_cleared`：本会话通关的**不同关卡**数（同一关重复通关只计 1）；`completed = levels_cleared > 0`。
- `stars_total`：本会话每个已通关关卡**本会话最高星**之和（每关 0~3，重复通关不加分；
  与 `bubble_shooter.rounds_won` 同模式）。
- `best_stars`：本会话单关最高星数。
- `last_*`：最后一次成功通关时的数据；一关未过时为 0 / `''`。
- `next_level_id` / `suggest_next_difficulty`：给 AI 决定下一次调用的建议参数；
  本会话 8 关全通时 `next_level_id = ''`。

`StarRewardService.computeStars`：

```ts
if (activityType === 'robot_coder') {
  const completed = payload['completed']
  if (completed !== true) return 0
  const total = (payload['stars_total'] as number) ?? 0
  return Math.max(0, Math.floor(total))
}
```

`StarEventModels.ets` 新增 `'robot_coder'`（10 处漂移点）：

- `StarActivityType` 联合 + 其余 9 处；
- `META_ROBOT_CODER`：emoji `🤖`、shortLabel「机器人」、longLabel「机器人编程」、
  grantedHint 参考其它游戏句式；
- `activityTypes` 数组追加。
- `KidsSubjectCatalog.ets`：`games.activityTypes` 追加 `'robot_coder'`，`games.startPrompt` 可补充
  「机器人编程」（今日 N 局计数走 `KidsSubjectUtils.countTodayBySubject`，无需额外改）。

## 8. 工具定义与预校验

### 8.1 工具 schema

`config/BuiltinTools.ets`：

```json
{
  "type": "object",
  "properties": {
    "difficulty": {
      "type": "integer",
      "enum": [1, 2, 3, 4],
      "description": "难度:1 = 5 岁(3×3~3×4, 只有前进/转弯, 指令 6 条以内),2 = 5-6 岁(4×4~4×5, 绕墙 + 宝石, 8 条以内),3 = 6-7 岁(4×5~5×5, 开放「重复 N 次」循环),4 = 7-8 岁(5×5~6×6, 预算收紧, 必须用循环)。按 child_profile 的 logic_thinking level 选择, 初次从 1 开始。"
    },
    "theme": {
      "type": "string",
      "enum": ["space", "farm", "kitchen"],
      "description": "视觉主题:space 太空站(默认) / farm 阳光农场 / kitchen 小厨房, 只影响外观不影响题型。"
    }
  },
  "required": ["difficulty"]
}
```

（描述字段里不得出现裸 ASCII 双引号，用「」；提交前跑 JSON.parse gauntlet。）

执行器 `RobotCoderExecutor` 直接调用 `validateRobotCoderArgs` 返回 `answered: false` 提示，真正交互由
`ToolExecutionService.handleRobotCoder` 拦截（镜像 `handleBubbleShooter` / `handleMaze`）。

### 8.2 预校验

`utils/RobotCoderValidation.ets`：

```ts
export interface RobotCoderArgsValidation {
  ok: boolean
  difficulty: number     // 1..4
  theme: 'space' | 'farm' | 'kitchen'
  error: string
}

export function validateRobotCoderArgs(rawArgs: string): RobotCoderArgsValidation
```

- `difficulty` 缺失 / 非整数 / 越界 → 钳制到 1..4（缺失按 1），不返回 `should_retry`
  （与 `bubble_shooter` 的 difficulty clamp 一致，避免为了保证参数格式拒掉整轮）。
- `theme` 缺失按 `space`；非法值按 `space`。
- 卡片 `aboutToAppear` 侧再做一遍防御性解析（与其它卡片一致）。
- 关卡合法性校验 `validateRobotCoderLevel(level): { ok, error }` 供离线测试与未来 v2 自定义关卡使用；
  当前内置关卡全部由单元测试保证满足 §4.2 约束。

## 9. 工具链、助手与触点

按 `.claude/skills/adding-mini-game-tool/SKILL.md` 的 10 步配方：

| 文件 | 改动 |
|---|---|
| `utils/RobotCoderEngine.ets`（新增） | 类型、`expandProgram`、`runProgram`、`tokenCount`、`computeRobotCoderStars`、`createInitialRobotState` |
| `utils/RobotCoderLevels.ets`（新增） | 4 档 × 8 关关卡表 + `getRobotCoderLevelsByDifficulty` / `findLevelById` |
| `utils/RobotCoderThemes.ets`（新增） | 3 个主题的 emoji / 配色 / 开场文案 |
| `utils/RobotCoderValidation.ets`（新增） | 参数校验 + 关卡结构校验 |
| `services/RobotCoderProgressService.ets`（新增） | 存档读写 + 自动选关纯函数（可复用 `utils` 纯函数） |
| `utils/SearchToolIdentityUtils.ets` | `ROBOT_CODER_TOOL_ID = 'robot_coder'` + `isRobotCoderFunctionName()` |
| `config/BuiltinTools.ets` | import、`RobotCoderArgs`、`RobotCoderExecutor`、`createRobotCoderToolDefinition`（rawSchemaJson）、`createRobotCoderToolConfig`、`registerBuiltinTools` 注册、`getBuiltinToolIds()` 追加 |
| `services/ToolExecutionService.ets` | import、`handleRobotCoder`（镜像 `handleBubbleShooter`：校验 → pending → resolve → `recordStarEvent('robot_coder', ...)`）、分发分支放在 `resolveToolId` 兜底之前 |
| `models/StarEventModels.ets` | `'robot_coder'` 10 处漂移点 |
| `services/StarRewardService.ets` | `computeStars` 的 `robot_coder` 分支 |
| `models/AssistantModels.ets` | import + `ROBOT_CODER_TOOL_ID` 加入 `DEFAULT_ASSISTANT_LOCKED_TOOL_IDS` 与 `KIDS_GAMES_LOCKED_TOOL_IDS`；小星老师 + 小星游戏老师系统提示词新增「机器人编程」段（何时调用、难度选择、不直接给答案、完成后更新 `logic_thinking` / `spatial_reasoning`） |
| `components/RobotCoderCard.ets`（新增） | 全屏卡片：棋盘、程序编辑、循环块、运行动画、结算、TTS、存档 |
| `components/MessageBubble.ets` | 待答入口横幅 + 时间线结果摘要（`isRobotCoderFunctionName` 7 处：import / 点击可达 / 2 条默认展开链 / 渲染守卫 / 点击分发 / 时间线内容分发） |
| `components/chat/ChatMessageListSection.ets` | 透传 `onOpenRobotCoderSheet` |
| `pages/ChatPage.ets` | sheet 状态、`bindContentCover`/`bindSheet` + `RobotCoderSheetBuilder`、`onAnswer` 回调（镜像 `BubbleShooter`） |
| `components/kids/KidsSubjectCatalog.ets` | `games.activityTypes` 追加 `'robot_coder'`；`startPrompt` 补充「机器人编程」 |
| `services/PreferencesService.ets` | `ROBOT_CODER_PROGRESS_KEY` 常量 |

系统提示词要点（小星老师 / 小星游戏老师共用语义，按各自风格裁剪）：
- 只在孩子想玩小游戏、逻辑挑战、编程启蒙时调用；不要主动打断学习流程；
- 按 `child_profile` 的 `logic_thinking`（结合 `spatial_reasoning`）选择 `difficulty`，初次从 1 开始；
- 难度 1-2 不出现循环，难度 3-4 才让孩子接触「重复 N 次」；
- 不要把正确程序直接告诉孩子，失败后引导观察（「机器人撞到墙了，它当时朝哪边呀？」）；
- 拿到回执后，根据 `levels_cleared` / `stars_total` / `last_runs` 用 `child_profile(action:"update")`
  更新 `logic_thinking` 与 `spatial_reasoning`，说明是否需要练习循环思维；
- 若 `suggest_next_difficulty > difficulty`，下次可以升一档。

## 10. 非目标（v1 不做）

- 条件判断（如果…就…）、变量、函数、嵌套循环、自由代码输入；
- 计时、步数排行榜、失败次数惩罚、体力/关卡解锁货币；
- AI 即时生成自定义棋盘（留作 v2：必须带 `reference_solution`，并经 `runProgram` + BFS
  可解性校验才允许渲染，坏题返回 `{ error: 'validation_failed', should_retry: true }`）；
- 自由沙盒/关卡编辑器、联机/亲子对战、音效与 BGM；
- 新画像维度（复用 `logic_thinking` / `spatial_reasoning`）。

## 11. 备选方案与取舍

| 方案 | 说明 | 取舍 |
|---|---|---|
| **A. 内置关卡库 + AI 选难度（选用）** | 32 关人工/脚本校验，AI 只传 `difficulty` / `theme` | 可解性与最优解可离线证明；难度曲线可控；AI 成本最低。代价是关卡数量固定 |
| B. AI 每次生成棋盘 + 校验器验证 | LLM 出网格/墙/宝石/参考解，`RobotCoderValidation` 跑解校验 | 更个性化，但 LLM 几何题容易无解/过简单、token 消耗高、校验要处理自定义关卡的所有边界；v2 再做 |
| C. 纯沙盒无关卡 | 给孩子自由摆指令玩 | 没有教学梯度、没有星星出口，不符合现有游戏卡片模型；不采用 |

## 12. 验证

- `hvigorw assembleHap`（默认 target）编译通过；`ohosTest` 目标编译通过。
- 所有工具 schema 的 `rawSchemaJson` 通过 `JSON.parse` 批量校验。
- `StarEventModels` 4-grep 对账（`META_ROBOT_CODER` 2 处、`byType.robot_coder` 3 处、
  `return META_ROBOT_CODER` 1 处、`return byType.robot_coder` 1 处）。
- `MessageBubble` 的 `isRobotCoderFunctionName` 恰好 7 处（import / 点击可达 / 2 条默认展开链 /
  渲染守卫 / 点击分发 / 时间线内容分发）。
- 纯逻辑测试（`entry/src/ohosTest/ets/test/utils/`，并可用项目 ESM shim 跑 Node 验证）：
  - `expandProgram`：无循环 / 循环 2~5 次 / 空循环体 / 非嵌套约束；
  - `tokenCount`：简单指令、单循环、循环 + 转向；
  - `runProgram`：直走、转弯、拾取宝石、到终点但宝石未集齐（`incomplete`）、停在半路
    （`incomplete`）、到终点且集齐宝石后**立即停止**（多余尾随指令不执行）、撞墙、越界、
    帧粒度（`frames.length === opsExecuted`，`collect` / `goal` 不额外加帧）、
    trace 中 `tokenIndex` / `bodyTokenIndex` 映射、200 操作上限；
  - `computeRobotCoderStars`：0/1/2/3 星各分支；
  - `validateRobotCoderArgs`：缺失 / 越界 / 非法 theme 的钳制；
  - 32 关逐关验证 §4.2 的 6 条约束，并用离线穷举器确认 `optimalTokens` 最优；
  - 进度：坏 JSON 回退空、最佳星取 max、自动选关（第一个未通关 → 全通则第 1 关）、
    8 关全通后 `suggest_next_difficulty` 升档；
  - session 汇总：同关重复通关不重复计星、`levels_played` / `levels_cleared` 去重、
    每关取本会话最高星、8 关全通后无「下一关」。
- 真机：dev 构建安装，小星老师 / 小星游戏老师各调用一次，验证卡片打开、运行、失败保留程序、
  通关提交、星星数正确、今日星星明细里的名称不是 fallthrough 的「数字华容道」、工具中心可见。

## 13. 参考

- Learnaroos: Learning Games — Robot Steps（指令序列引导机器人，5-10 岁）
  https://apps.apple.com/us/app/learnaroos-learning-games/id6762824727
- Sabrina's Game Room — Robot Coder（箭头指令序列）/ Loop Coder（循环 + 收集宝石，6+）
  https://github.com/sabatiiq/games
- Kahoot! Coding by DragonBox（7-11 岁，sequences & loops，无需打字）
  https://kahoot.com/home/kahoot-kids/
- Samio: Kids Learning Games — Code Quest（拖拽指令块引导机器人过迷宫）
  https://apps.apple.com/hk/app/samio-kids-learning-games/id6755229443
- 项目内范式：`docs/superpowers/specs/2026-12-17-bubble-shooter-design.md`（session 模型 + 全屏 sheet
  + `RobotCoderProgressService` 同构的进度服务）、`.claude/skills/adding-mini-game-tool/SKILL.md`（10 步触点）
