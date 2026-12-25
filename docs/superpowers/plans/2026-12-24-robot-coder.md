# 机器人编程启蒙（robot_coder）Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 新增 AI 可调用的儿童图形化编程迷宫小游戏 `robot_coder`：孩子用「前进 / 左转 / 右转 / 重复 N 次」积木拼出程序，让机器人收集宝石走到星星；4 档难度 × 8 关内置关卡、全屏卡片、星星与逐关进度。

**Architecture:** 纯逻辑全部放 `utils/RobotCoder*.ets`（引擎、程序编辑、关卡库、主题、校验、进度、session 汇总），用 hypium 单测覆盖；`RobotCoderCard` 只做渲染、动画与 TTS；后端按项目 10 步触点接入 `BuiltinTools` / `ToolExecutionService` / `StarEventModels` / `StarRewardService` / `AssistantModels` / `MessageBubble` / `ChatPage`，整体镜像 `bubble_shooter` 的 session 模型与全屏 sheet。

**Tech Stack:** ArkTS / ArkUI (@ComponentV2) / @ohos/hypium / PreferencesService / TTSService。零第三方依赖、零音频素材。

**Spec:** `docs/superpowers/specs/2026-12-24-robot-coder-design.md`

## Global Constraints

- 目标平台 HarmonyOS 6 (API 23)；ArkTS 严格模式：对象字面量须显式类型（`10605038`/`10605040`）、禁止解构（`10605074`）、`@Builder` 体内不写 `const`、ForEach 回调内不写 `const x: T = {...}`、`Record<string, T>` 字面量 key 须加引号。
- `utils/RobotCoder*.ets` 纯逻辑文件**不得 import `@ohos/*` 或 ArkUI**，只允许相对 import 其它 `utils/` 文件——保证可以放进 `.superpowers/harness` 在 Node 下跑单测。
- `config/BuiltinTools.ets` 的 `rawSchemaJson` 模板字符串里**不得出现裸 ASCII `"`**（描述里的引号一律用「」），改完必须跑 `JSON.parse` gauntlet。
- `sys.symbol.*` 只能用白名单：`dot_grid_2x2`、`arrow_clockwise`、`checkmark_circle`、`xmark_circle`、`lightbulb` 等；本次统一用 `$r('sys.symbol.dot_grid_2x2')`（与 `bubble_shooter` 一致）。
- 工具 ID 固定 `robot_coder`；显示名「机器人编程」；星星活动类型 `robot_coder`；emoji `🤖`。
- 指令集：`forward` / `left` / `right` / `repeat`（v1 不允许嵌套、循环体只允许简单指令、循环体最多 4 条、repeat 次数 2..`maxRepeat` ≤ 5）。
- 难度 1..4，每档 8 关共 32 关，关卡 id 格式 `rc_<difficulty>_<index>`（如 `rc_3_2`）；每关 `optimalTokens <= 6` 且 `maxTokens <= 8`。
- 星级公式唯一来源 `computeRobotCoderStars(completed, runs, tokensUsed, optimalTokens)`：`!completed → 0`；`runs <= 1 && tokensUsed <= optimalTokens → 3`；`runs <= 2 → 2`；否则 `1`。
- 成功即时判定：踏上终点且宝石全收集即停，多余指令不执行；`incomplete` = 程序跑完没撞墙也没成功；撞墙/越界/`incomplete`/`max_ops` 都回起点、保留程序、不扣星、`runs` 已在按运行时 +1。
- session 去重：同一关同会话多次通关不重复计星（每关本会话最高星计入 `stars_total`），`levels_played` / `levels_cleared` 按不同关卡去重；本会话 8 关全通时 `next_level_id = ''` 且隐藏「下一关」。
- 构建验证命令：
  `DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk /Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw assembleHap --mode module -p product=default -p buildMode=debug`
- `hvigorw test` CLI 不可用；纯逻辑单测用 `.superpowers/harness/run-test.sh <测试文件> <依赖源码...>` 在 Node 下验证，同时把测试登记进 `entry/src/ohosTest/ets/test/List.test.ets` 供 DevEco Studio 运行。
- 新文件必须被实际 import 才会被编译（未引用文件不会被 hvigor 编译）；Card 与接线在同一轮构建里验证。
- 提交信息用仓库现有风格（`feat: ...` / `feat(robot-coder): ...`）。

## Review Focus

1. **尾随多余指令**：例如 4 格路径写 `前进×5`，第 4 步踏上终点且宝石集齐后必须立即成功返回，第 5 步不执行、不撞墙。
2. **停在终点但宝石未集齐**：必须 `success=false, reason='incomplete'`（不算通关、0 星），提示「还有宝石没收集到哦」。
3. **同会话重复通关同一关**：`levels_cleared` / `stars_total` 不重复计分，取该关本会话最高星；`levels_played` 去重；8 关全通后 `next_level_id=''`、`suggest_next_difficulty` 在档完成时升档。
4. **预算与循环边界**：token 数正好等于 `maxTokens` 可追加、再 +1 被拒；循环次数 2 与 `maxRepeat` 合法、1 与 `maxRepeat+1` 被拒；循环体空 / 循环体满（4 条）/ `loopEnabled=false` 时追加循环被拒。
5. **进度存档异常**：空串 / 非法 JSON / 缺字段 → 回退空进度、自动选档内第 1 关、`bestStars=0`，游戏可正常开始不崩。

---

### Task 1: RobotCoderEngine 纯逻辑 + 单测

**Files:**
- Create: `entry/src/main/ets/utils/RobotCoderEngine.ets`
- Test: `entry/src/ohosTest/ets/test/utils/RobotCoderEngine.test.ets`

**Interfaces:**
- Consumes: 无（纯逻辑根模块）
- Produces（`utils/RobotCoderEngine.ets`）：
  - `type RobotDirection = 'N' | 'E' | 'S' | 'W'`
  - `type RobotSimpleOp = 'forward' | 'left' | 'right'`
  - `interface RobotRepeatNode { type: 'repeat'; count: number; body: RobotSimpleOp[] }`
  - `interface RobotSimpleToken { type: RobotSimpleOp }`
  - `type RobotToken = RobotSimpleToken | RobotRepeatNode`
  - `type RobotProgram = RobotToken[]`
  - `interface RobotCell { row: number; col: number }`
  - `interface RobotCoderLevel { id: string; difficulty: number; index: number; rows: number; cols: number; start: RobotCell; facing: RobotDirection; goal: RobotCell; walls: RobotCell[]; gems: RobotCell[]; loopEnabled: boolean; maxTokens: number; maxRepeat: number; loopBodyMax: number; optimalTokens: number; referenceProgram: RobotProgram }`
  - `type RobotFrameEvent = 'move' | 'turn_left' | 'turn_right' | 'collect' | 'hit_wall' | 'out_of_bounds' | 'goal'`
  - `type RobotRunReason = 'goal' | 'hit_wall' | 'out_of_bounds' | 'incomplete' | 'max_ops'`
  - `interface RobotRunFrame { opIndex: number; tokenIndex: number; bodyTokenIndex: number; row: number; col: number; dir: RobotDirection; gemsCollected: number; event: RobotFrameEvent }`
  - `interface RobotRunResult { success: boolean; reason: RobotRunReason; frames: RobotRunFrame[]; gemsCollected: number; gemsTotal: number; opsExecuted: number; finalRow: number; finalCol: number; finalDir: RobotDirection }`
  - `const ROBOT_MAX_OPS: number = 200`
  - `function expandProgram(program: RobotProgram): RobotSimpleOp[]`
  - `function tokenCount(program: RobotProgram): number`
  - `function runProgram(level: RobotCoderLevel, program: RobotProgram): RobotRunResult`
  - `function computeRobotCoderStars(completed: boolean, runs: number, tokensUsed: number, optimalTokens: number): number`

- [ ] **Step 1: 写失败测试 `RobotCoderEngine.test.ets`**

夹具约定：`makeLevel(goalRow, goalCol, walls = [], gems = [], facing = 'E', startRow = 2, startCol = 0)`（默认 3×3、start (2,0)、无墙无宝石、`maxTokens:6, maxRepeat:5, loopBodyMax:4, optimalTokens:2`，全部显式类型标注）。测试用例（`describe('RobotCoderEngine', () => { it(...) })` + `expect(...)`）：

```ts
it('tokenCount counts simple tokens and repeat block plus body', 0, () => {
  const program: RobotProgram = [
    { type: 'forward' },
    { type: 'repeat', count: 5, body: ['forward'] }
  ]
  expect(tokenCount(program)).assertEqual(3)   // 1 + (1 block + 1 body)
})

it('expandProgram flattens repeat into primitive ops', 0, () => {
  const program: RobotProgram = [
    { type: 'repeat', count: 2, body: ['forward', 'right'] }
  ]
  const ops: RobotSimpleOp[] = expandProgram(program)
  expect(ops.length).assertEqual(4)
  expect(ops[0]).assertEqual('forward')
  expect(ops[1]).assertEqual('right')
})

it('runProgram reaches goal straight line with success', 0, () => {
  const level: RobotCoderLevel = makeLevel(2, 2)
  const result: RobotRunResult = runProgram(level, [{ type: 'forward' }, { type: 'forward' }])
  expect(result.success).assertTrue()
  expect(result.reason).assertEqual('goal')
  expect(result.opsExecuted).assertEqual(2)
  expect(result.frames.length).assertEqual(2)
  expect(result.frames[1].event).assertEqual('goal')
})

it('runProgram stops immediately at goal and ignores trailing ops', 0, () => {
  const level: RobotCoderLevel = makeLevel(2, 2)
  const program: RobotProgram = []
  for (let i = 0; i < 5; i++) { program.push({ type: 'forward' }) }
  const result: RobotRunResult = runProgram(level, program)
  expect(result.success).assertTrue()
  expect(result.opsExecuted).assertEqual(2)
  expect(result.frames.length).assertEqual(2)
})

it('runProgram collects gem in same frame and requires all gems', 0, () => {
  const level: RobotCoderLevel = makeLevel(2, 2, [], [{ row: 2, col: 1 }])
  const viaGem: RobotRunResult = runProgram(level, [{ type: 'forward' }, { type: 'forward' }])
  expect(viaGem.success).assertTrue()
  expect(viaGem.gemsCollected).assertEqual(1)
  expect(viaGem.frames[0].event).assertEqual('collect')
  expect(viaGem.frames[1].event).assertEqual('goal')
})

it('runProgram ending on goal with missing gem is incomplete', 0, () => {
  // start(2,0) 朝 E，goal(2,2)；宝石在 (0,2) 拿不到，直走两格到终点时宝石仍未集齐
  const level: RobotCoderLevel = makeLevel(2, 2, [], [{ row: 0, col: 2 }])
  const result: RobotRunResult = runProgram(level, [{ type: 'forward' }, { type: 'forward' }])
  expect(result.success).assertFalse()
  expect(result.reason).assertEqual('incomplete')
  expect(result.gemsCollected).assertEqual(0)
})

it('runProgram stopping short is incomplete', 0, () => {
  const level: RobotCoderLevel = makeLevel(2, 2)
  const result: RobotRunResult = runProgram(level, [{ type: 'forward' }])
  expect(result.success).assertFalse()
  expect(result.reason).assertEqual('incomplete')
  expect(result.opsExecuted).assertEqual(1)
})

it('runProgram hits wall keeps pre-collision position', 0, () => {
  // start(2,0) 朝 E，goal(0,2)，墙在 (2,2)：先走到 (2,1)，再前进撞墙
  const level: RobotCoderLevel = makeLevel(0, 2, [{ row: 2, col: 2 }])
  const program: RobotProgram = [{ type: 'forward' }, { type: 'forward' }]
  const result: RobotRunResult = runProgram(level, program)
  expect(result.success).assertFalse()
  expect(result.reason).assertEqual('hit_wall')
  expect(result.finalRow).assertEqual(2)
  expect(result.finalCol).assertEqual(1)
  expect(result.frames[1].event).assertEqual('hit_wall')
})

it('runProgram out_of_bounds when facing off grid', 0, () => {
  // start(2,0) 朝 S（南），前进一格出界
  const level: RobotCoderLevel = makeLevel(0, 2, [], [], 'S')
  const result: RobotRunResult = runProgram(level, [{ type: 'forward' }])
  expect(result.success).assertFalse()
  expect(result.reason).assertEqual('out_of_bounds')
  expect(result.finalRow).assertEqual(2)
  expect(result.finalCol).assertEqual(0)
})

it('runProgram maps loop ops to tokenIndex and bodyTokenIndex', 0, () => {
  const level: RobotCoderLevel = makeLevel(2, 2)
  const program: RobotProgram = [
    { type: 'repeat', count: 2, body: ['forward'] }
  ]
  const result: RobotRunResult = runProgram(level, program)
  expect(result.success).assertTrue()
  expect(result.frames[0].tokenIndex).assertEqual(0)
  expect(result.frames[0].bodyTokenIndex).assertEqual(0)
  expect(result.frames[1].tokenIndex).assertEqual(0)
  expect(result.frames[1].bodyTokenIndex).assertEqual(0)
})

it('runProgram turns without moving and updates dir', 0, () => {
  const level: RobotCoderLevel = makeLevel(2, 2)
  const result: RobotRunResult = runProgram(level, [{ type: 'right' }])
  expect(result.reason).assertEqual('incomplete')
  expect(result.finalDir).assertEqual('S')
  expect(result.finalRow).assertEqual(2)
  expect(result.finalCol).assertEqual(0)
  expect(result.frames[0].event).assertEqual('turn_right')
})

it('runProgram caps ops at 200 for huge repeats', 0, () => {
  const level: RobotCoderLevel = makeLevel(2, 2)
  const program: RobotProgram = [{ type: 'repeat', count: 5, body: ['left'] }] // 5 ops < 200
  const ok: RobotRunResult = runProgram(level, program)
  expect(ok.success).assertFalse()
  expect(ok.reason).assertEqual('incomplete')
  // 10 个循环块 × count 5 × body 4 = 200 ops，再加 1 条 left = 201 ops（第 2 个 left 后仍有剩余 → max_ops）
  const big: RobotProgram = []
  for (let i = 0; i < 10; i++) {
    big.push({ type: 'repeat', count: 5, body: ['left', 'left', 'left', 'right'] })
  }
  big.push({ type: 'left' })
  const capped: RobotRunResult = runProgram(level, big)
  expect(capped.reason).assertEqual('max_ops')
  expect(capped.opsExecuted).assertEqual(200)
})

it('computeRobotCoderStars follows the spec table', 0, () => {
  expect(computeRobotCoderStars(false, 1, 2, 2)).assertEqual(0)
  expect(computeRobotCoderStars(true, 1, 2, 2)).assertEqual(3)
  expect(computeRobotCoderStars(true, 1, 3, 2)).assertEqual(2)
  expect(computeRobotCoderStars(true, 2, 2, 2)).assertEqual(2)
  expect(computeRobotCoderStars(true, 3, 2, 2)).assertEqual(1)
})
```

（`makeLevel` 是测试内夹具，不是引擎导出。`goal` 不得等于 `start`。）

- [ ] **Step 2: 运行测试确认失败**

Run: `.superpowers/harness/run-test.sh entry/src/ohosTest/ets/test/utils/RobotCoderEngine.test.ets entry/src/main/ets/utils/RobotCoderEngine.ets`
Expected: 编译报错（`RobotCoderEngine` 尚未实现）或 FAIL。

- [ ] **Step 3: 实现 `RobotCoderEngine.ets`**

要点（实现者自行写体）：
- 方向向量：`N=(-1,0), E=(0,1), S=(1,0), W=(0,-1)`；`left` 按 `N→W→S→E→N`，`right` 按 `N→E→S→W→N`。
- `expandProgram`：逐 token 展开，`repeat` 展开 `count` 次 `body`；直接展开可能无限大之前先由 `runProgram` 的 200 操作上限截断（不要提前分配巨大数组——`runProgram` 可迭代 token 而非先完整展开；或对 `expandProgram` 内部做上限后返回，测试只覆盖小量）。
- `runProgram` 遍历 token（含循环体），每个原始操作生成 1 帧，`frames.length === opsExecuted`；先执行再判定：`forward` 计算目标格 → 越界 `out_of_bounds`；撞墙 `hit_wall`（位置、方向保持）；可进入则移动并检查宝石（未收集 → 收集并把该帧 event 改成 `'collect'`），再检查是否 `row===goal.row && col===goal.col && gemsCollected===gemsTotal` → 该帧 event 改 `'goal'`，立即返回 `success=true, reason='goal', opsExecuted=opIndex+1`。操作数到 200 还有后续操作 → `reason='max_ops'`。
- 程序完整跑完未成功 → `reason='incomplete'`，`finalRow/finalCol/finalDir` 为执行末态。
- `extraRemaining` 不足：若恰好第 200 个操作执行完并成功，返回 `goal` 而不是 `max_ops`（先判成功再判上限）。
- `computeRobotCoderStars` 按 Global Constraints 公式。

- [ ] **Step 4: 运行测试确认通过**

Run: `.superpowers/harness/run-test.sh entry/src/ohosTest/ets/test/utils/RobotCoderEngine.test.ets entry/src/main/ets/utils/RobotCoderEngine.ets`
Expected: `RESULT N passed, 0 failed`。

- [ ] **Step 5: 登记测试并提交**

在 `entry/src/ohosTest/ets/test/List.test.ets` 顶部加 `import robotCoderEngineTest from './utils/RobotCoderEngine.test';`，`export default function` 末尾加 `robotCoderEngineTest();`。

```bash
git add entry/src/main/ets/utils/RobotCoderEngine.ets \
  entry/src/ohosTest/ets/test/utils/RobotCoderEngine.test.ets \
  entry/src/ohosTest/ets/test/List.test.ets
git commit -m "feat(robot-coder): add programming maze engine with tests"
```

---

### Task 2: RobotCoderProgram 程序编辑纯函数 + 单测

**Files:**
- Create: `entry/src/main/ets/utils/RobotCoderProgram.ets`
- Test: `entry/src/ohosTest/ets/test/utils/RobotCoderProgram.test.ets`

**Interfaces:**
- Consumes: `RobotCoderLevel`、`RobotProgram`、`RobotSimpleOp`、`RobotToken`、`tokenCount`（`utils/RobotCoderEngine.ets`）
- Produces（`utils/RobotCoderProgram.ets`）：
  - `type RobotProgramTargetKind = 'main' | 'loop'`
  - `interface RobotProgramTarget { kind: RobotProgramTargetKind; loopIndex: number }`（main 时 `loopIndex = -1`）
  - `function createMainTarget(): RobotProgramTarget`
  - `function createLoopTarget(loopIndex: number): RobotProgramTarget`
  - `interface RobotProgramEditResult { ok: boolean; program: RobotProgram; error: string }`
  - 错误码字符串：`''`（成功）、`'invalid_target'`、`'invalid_loop_index'`、`'loop_disabled'`、`'loop_body_full'`、`'budget_exhausted'`、`'invalid_count'`、`'invalid_token_index'`
  - `function appendSimpleOp(program: RobotProgram, target: RobotProgramTarget, op: RobotSimpleOp, level: RobotCoderLevel): RobotProgramEditResult`
  - `function appendLoop(program: RobotProgram, count: number, level: RobotCoderLevel): RobotProgramEditResult`（只在主序列末尾追加，初始 body 为空）
  - `function removeMainToken(program: RobotProgram, index: number): RobotProgramEditResult`
  - `function removeLoopBodyOp(program: RobotProgram, loopIndex: number, bodyIndex: number): RobotProgramEditResult`
  - `function removeLoop(program: RobotProgram, loopIndex: number): RobotProgramEditResult`
  - `function setLoopRepeatCount(program: RobotProgram, loopIndex: number, count: number, level: RobotCoderLevel): RobotProgramEditResult`
  - `function clearProgram(): RobotProgram`

- [ ] **Step 1: 写失败测试 `RobotCoderProgram.test.ets`**

覆盖：append 到 main / append 到 loop body；预算边界（正好 `maxTokens` 成功、再 +1 返回 `'budget_exhausted'` 且原 program 不再增长）；`loopEnabled=false` 调 `appendLoop` 返回 `'loop_disabled'`；`appendLoop` 消耗 1 token；循环体 4 条后第 5 条返回 `'loop_body_full'`；`setLoopRepeatCount` 2 和 `maxRepeat` 成功、1 和 `maxRepeat+1` 返回 `'invalid_count'`；删除主 token / 循环体 token / 整个循环；`clearProgram()` 返回 `[]`；所有函数**不修改入参**（对比调用前后 `tokenCount` 和 JSON 序列化长度/内容）。至少 10 个 `it`（`describe('RobotCoderProgram', ...)`）。

- [ ] **Step 2: 运行测试确认失败**

Run: `.superpowers/harness/run-test.sh entry/src/ohosTest/ets/test/utils/RobotCoderProgram.test.ets entry/src/main/ets/utils/RobotCoderProgram.ets entry/src/main/ets/utils/RobotCoderEngine.ets`
Expected: FAIL / 编译失败。

- [ ] **Step 3: 实现 `RobotCoderProgram.ets`**

要点：
- 所有编辑都是复制后修改（clone token 数组 / repeat node 时新建 `body` 数组）。
- `appendSimpleOp`：目标 `main` → push `{ type: op }`；目标 `loop` → 校验 `0 <= loopIndex < program.length` 且该 token 是 repeat，否则错误；校验 body 长度 `< level.loopBodyMax`；校验 `tokenCount(program) + 1 <= level.maxTokens`；追加 `op` 到 body。
- `appendLoop`：`level.loopEnabled` 必须为 true；`count` 必须在 `[2, level.maxRepeat]`；`tokenCount(program) + 1 <= level.maxTokens`；push `{ type: 'repeat', count, body: [] }`。
- `setLoopRepeatCount`：校验 index 是 repeat 且 count 在 `[2, level.maxRepeat]`（不 clamp，越界返回 `invalid_count`）。
- 失败时返回 `{ ok: false, program, error }`，`program` 为原引用即可（不修改）。

- [ ] **Step 4: 运行测试确认通过**

Run 同 Step 2 → Expected `RESULT N passed, 0 failed`。

- [ ] **Step 5: 登记并提交**

`List.test.ets` 加 import + 调用。

```bash
git add entry/src/main/ets/utils/RobotCoderProgram.ets \
  entry/src/ohosTest/ets/test/utils/RobotCoderProgram.test.ets \
  entry/src/ohosTest/ets/test/List.test.ets
git commit -m "feat(robot-coder): add program editing helpers with budget rules"
```

---

### Task 3: Themes + Validation + 单测

**Files:**
- Create: `entry/src/main/ets/utils/RobotCoderThemes.ets`
- Create: `entry/src/main/ets/utils/RobotCoderValidation.ets`
- Test: `entry/src/ohosTest/ets/test/utils/RobotCoderValidation.test.ets`

**Interfaces:**
- Consumes: `RobotCoderLevel`、`RobotProgram` 等类型（`RobotCoderEngine.ets`）
- Produces（`RobotCoderThemes.ets`）：
  - `type RobotCoderThemeId = 'space' | 'farm' | 'kitchen'`
  - `interface RobotCoderThemeSpec { id: RobotCoderThemeId; label: string; wallEmoji: string; gemEmoji: string; goalEmoji: string; robotEmoji: string; goalLineWithGems: string; goalLineNoGems: string; backgroundLight: string; backgroundDark: string; cellLight: string; cellDark: string; accent: string }`
  - `const ROBOT_CODER_THEMES: RobotCoderThemeSpec[]`
  - `const ROBOT_CODER_ROBOT_EMOJI: string = '🤖'`
  - `function resolveRobotCoderTheme(raw: string): RobotCoderThemeSpec`
  - `function isRobotCoderThemeId(raw: string): boolean`
- Produces（`RobotCoderValidation.ets`）：
  - `interface RobotCoderArgsValidation { ok: boolean; difficulty: number; theme: RobotCoderThemeId; error: string }`
  - `function validateRobotCoderArgs(rawArgs: string): RobotCoderArgsValidation`
  - `interface RobotCoderLevelValidation { ok: boolean; error: string }`
  - `function validateRobotCoderLevel(level: RobotCoderLevel): RobotCoderLevelValidation`

主题值（照 Spec §4.3）：
- `space`：label「太空站」、wall `🧱`、gem `💎`、goal `⭐`、backgroundLight `#EAF1FF`、backgroundDark `#101A33`、cellLight `#FFFFFF`、cellDark `#1E2A4A`、accent `#4E8FE0`
- `farm`：label「阳光农场」、wall `🌳`、gem `🥕`、goal `🌻`、backgroundLight `#F0FAE8`、backgroundDark `#142417`、cellLight `#FFFFFF`、cellDark `#1F3524`、accent `#35A98A`
- `kitchen`：label「小厨房」、wall `🧱`、gem `🍓`、goal `🍰`、backgroundLight `#FFF7EC`、backgroundDark `#2A1F18`、cellLight `#FFFFFF`、cellDark `#3A2C22`、accent `#F59E0B`
- `goalLineWithGems`：「帮机器人收集宝石，走到星星那里」；`goalLineNoGems`：「帮机器人走到星星那里」（三套主题共用同一文案即可；theme label 用于副标题）。

`validateRobotCoderArgs` 规则：
- JSON.parse 失败 / 非对象 → `{ ok: false, difficulty: 1, theme: 'space', error: 'invalid_args_json' }`；
- `difficulty` 缺失/非数字/小数/越界 → 取整后 clamp 到 `1..4`（缺失=1）；
- `theme` 缺失或不在三主题白名单 → `'space'`；
- 成功返回 `ok: true, error: ''`。

`validateRobotCoderLevel` 规则（Spec §4.2 的 1-5 条 + 预算/循环字段边界）：
- `rows/cols` 在 `[3, 6]`；`start/goal` 在棋盘内且不重合；`walls/gems` 在棋盘内且互不重复；`gems` 不与 start/goal 重合；start/goal 不在 walls 里；
- `loopEnabled === false` 时 `referenceProgram` 不含 repeat；
- `referenceProgram` 经 `runProgram` 必须 `success === true`；
- `tokenCount(referenceProgram) === optimalTokens && optimalTokens <= maxTokens && optimalTokens <= 6 && maxTokens <= 8`；
- `loopEnabled === true` 时 `maxRepeat` 在 `[2, 5]`、`loopBodyMax` 在 `[1, 4]`；
- 错误信息用简短英文/中文固定串均可，只要 `ok=false` 且 `error !== ''`。

- [ ] **Step 1: 写失败测试 `RobotCoderValidation.test.ets`**

覆盖：
- args：`''` 与 `'{bad'` → `ok=false`；`'{}'` → `difficulty=1, theme='space', ok=true`；`{"difficulty":9}` → clamp 4；`{"difficulty":0}` → 1；`{"difficulty":2.7}` → 2（或 floor 2，测试写死实现前先决定为 floor→clamp，计划定为 `Math.floor` 后 clamp）；`{"difficulty":"3"}`（字符串）→ 1；`{"difficulty":2,"theme":"ocean"}` → space；`{"difficulty":3,"theme":"farm"}` → farm；
- theme：`resolveRobotCoderTheme('unknown')` 返回 space 且三主题 emoji/文案符合上表；`isRobotCoderThemeId` 对三值与非法值；
- level：用夹具作出合法关卡（`validateRobotCoderLevel().ok === true`）；分别破坏 start==goal、goal 压墙、宝石重复、reference 失败（少一步）、reference 含 repeat 但 `loopEnabled=false`、`optimalTokens` 与 reference token 数不符、`maxRepeat=6`、`optimalTokens=7` → 每项 `ok=false`。

- [ ] **Step 2: 运行测试确认失败**

Run: `.superpowers/harness/run-test.sh entry/src/ohosTest/ets/test/utils/RobotCoderValidation.test.ets entry/src/main/ets/utils/RobotCoderValidation.ets entry/src/main/ets/utils/RobotCoderThemes.ets entry/src/main/ets/utils/RobotCoderEngine.ets`
Expected: FAIL / 编译失败。

- [ ] **Step 3: 实现两个文件**（按上面 Interfaces 与规则）。

- [ ] **Step 4: 运行测试确认通过**（同 Step 2 → `0 failed`）。

- [ ] **Step 5: 登记并提交**

`List.test.ets` 加 import + 调用。

```bash
git add entry/src/main/ets/utils/RobotCoderThemes.ets \
  entry/src/main/ets/utils/RobotCoderValidation.ets \
  entry/src/ohosTest/ets/test/utils/RobotCoderValidation.test.ets \
  entry/src/ohosTest/ets/test/List.test.ets
git commit -m "feat(robot-coder): add theme specs and arg/level validation"
```

---

### Task 4: 32 关关卡库 + 最优解穷举测试

**Files:**
- Create: `entry/src/main/ets/utils/RobotCoderLevels.ets`
- Test: `entry/src/ohosTest/ets/test/utils/RobotCoderLevels.test.ets`

**Interfaces:**
- Consumes: `RobotCoderLevel`、`RobotProgram`、`RobotRepeatNode`、`RobotSimpleOp`（`RobotCoderEngine.ets`）；`validateRobotCoderLevel`（`RobotCoderValidation.ets`）
- Produces（`utils/RobotCoderLevels.ets`）：
  - `const ROBOT_CODER_LEVELS: RobotCoderLevel[]`（32 项，顺序按 difficulty 1→4、index 1→8）
  - `const ROBOT_CODER_LEVELS_PER_TIER: number = 8`
  - `function levelsOfRobotDifficulty(difficulty: number): RobotCoderLevel[]`（非法 difficulty 返回空数组）
  - `function findRobotLevelById(levelId: string): RobotCoderLevel | null`

关卡表要求（Spec §4.1/§4.2）：
- 难度 1：3×3~3×4，墙 0~1，宝石 0~1，`loopEnabled=false`，`maxTokens=6`；第 1 关必须是最简单直线（示例：`rc_1_1` 3×3，start (2,0) 朝 E，goal (2,2)，无墙无宝石，reference `[forward, forward]`，`optimalTokens=2`）；8 关依次覆盖直走、单次转弯、连续转弯、U 形返回、绕单墙、1 颗宝石。
- 难度 2：4×4~4×5，墙 1~3，宝石 0~2，`loopEnabled=false`，`maxTokens=8`；覆盖绕墙、先宝石后终点、先右后左顺序、双宝石。
- 难度 3：4×5~5×5，墙 1~3，宝石 0~3，`loopEnabled=true`，`maxTokens=8`，`maxRepeat=5`，`loopBodyMax=4`；**第 1 关（`rc_3_1`）必须是直线重复教学关**（示例：4×5，start (2,0) 朝 E，goal (2,4)，宝石 (2,2)，无墙，reference `[repeat 4 { forward }]`，`optimalTokens=2`）；随后出现带转弯的循环（方形绕圈）和两段循环。
- 难度 4：5×5~6×6，墙 2~4，宝石 1~4，`loopEnabled=true`，`maxTokens=8`，`maxRepeat=5`，`loopBodyMax=4`；每关**必须用循环**：不存在只用简单指令且 token 数 ≤ `maxTokens` 的解。
- 所有关卡 `optimalTokens <= 6`；`referenceProgram` 的 token 数必须严格等于 `optimalTokens`；同档 8 个 id 不得重复。

- [ ] **Step 1: 写失败测试 `RobotCoderLevels.test.ets`**

测试内容：
1. 结构：`ROBOT_CODER_LEVELS.length === 32`，每档 `levelsOfRobotDifficulty(d).length === 8`、index 为 1..8、id 为 `rc_${d}_${i}`；`findRobotLevelById('rc_3_2')` 命中、非法 id 返回 `null`；
2. 逐关 `validateRobotCoderLevel(level).ok === true`；各难度行/列/墙/宝石数量/loopEnabled/maxTokens 落在上面范围；
3. 逐关 `runProgram(level, level.referenceProgram).success === true`；
4. 难度 3 第一关 reference 含 repeat 且 `optimalTokens === 2`；难度 1 第一关 reference 不含 repeat；
5. 最优性穷举：实现测试内递归生成器 `enumeratePrograms(level, budget, apply)`，生成所有「总 token 数 ≤ budget」的程序：
   - 简单 token（3 种，cost 1）；
   - `repeat` 块（仅 `level.loopEnabled` 时）：count ∈ `[2, level.maxRepeat]`，body 为 1..`level.loopBodyMax` 条简单指令（cost = 1 + body.length）；
   - 对每关跑 `budget = level.optimalTokens - 1`，断言**没有任何程序** `runProgram(...).success === true`；
6. 难度 4「必须用循环」：枚举仅简单指令（token ≤ `level.maxTokens`）的所有程序，断言无一成功。

（由于 `optimalTokens <= 6`，第 5 项每关枚举量 ≤ 约 6400 个程序，Node 与真机都可接受。）

- [ ] **Step 2: 运行测试确认失败**

Run: `.superpowers/harness/run-test.sh entry/src/ohosTest/ets/test/utils/RobotCoderLevels.test.ets entry/src/main/ets/utils/RobotCoderLevels.ets entry/src/main/ets/utils/RobotCoderValidation.ets entry/src/main/ets/utils/RobotCoderEngine.ets`
Expected: FAIL / 编译失败。

- [ ] **Step 3: 编写 32 关数据**

把每个关卡写成 `RobotCoderLevel` 显式标注对象；repeat token 用 `RobotRepeatNode` 显式类型（ArkTS 不允许未标注的联合字面量）。`walls` / `gems` 用 `RobotCell[]`。逐档先写 reference 程序，再摆墙/宝石/起点朝向，并运行测试中的穷举检查调整到 `optimalTokens <= 6`。

- [ ] **Step 4: 运行测试确认通过**

Run 同 Step 2 → `RESULT N passed, 0 failed`（若穷举发现更短解，按失败提示的关卡调整 reference/optimalTokens 或关卡布局，再跑）。

- [ ] **Step 5: 登记并提交**

`List.test.ets` 加 import + 调用。

```bash
git add entry/src/main/ets/utils/RobotCoderLevels.ets \
  entry/src/ohosTest/ets/test/utils/RobotCoderLevels.test.ets \
  entry/src/ohosTest/ets/test/List.test.ets
git commit -m "feat(robot-coder): add 32 built-in levels with optimality tests"
```

---

### Task 5: Progress 纯函数 + Service + Preferences 键

**Files:**
- Create: `entry/src/main/ets/utils/RobotCoderProgress.ets`
- Create: `entry/src/main/ets/services/RobotCoderProgressService.ets`
- Modify: `entry/src/main/ets/services/PreferencesService.ets`（`BUBBLE_SHOOTER_PROGRESS_JSON` 附近加常量）
- Test: `entry/src/ohosTest/ets/test/utils/RobotCoderProgress.test.ets`

**Interfaces:**
- Consumes: `levelsOfRobotDifficulty`、`ROBOT_CODER_LEVELS_PER_TIER`（`RobotCoderLevels.ets`）；`getPreferencesService`、`PreferenceKeys`（`PreferencesService.ets`）
- Produces（`utils/RobotCoderProgress.ets`）：
  - `interface RobotCoderProgressData { version: number; bestStars: Record<string, number> }`
  - `function createEmptyRobotCoderProgress(): RobotCoderProgressData`
  - `function parseRobotCoderProgress(raw: string): RobotCoderProgressData`
  - `function serializeRobotCoderProgress(data: RobotCoderProgressData): string`
  - `function robotLevelBestStars(data: RobotCoderProgressData, levelId: string): number`（0..3；非法值回 0）
  - `function recordRobotLevelStars(data: RobotCoderProgressData, levelId: string, stars: number): void`（取 `max(旧值, clamp(floor(stars),0,3))`）
  - `function firstUnclearedRobotLevelId(difficulty: number, data: RobotCoderProgressData): string`（档内第一个 bestStars===0 的关卡 id；全通关返回该档第 1 关 id）
  - `function isRobotDifficultyComplete(difficulty: number, data: RobotCoderProgressData): boolean`
  - `function nextRobotLevelIdInTier(difficulty: number, currentIndex: number, clearedInSession: string[]): string`（从 `currentIndex+1` 起循环找 8 关内第一个不在 `clearedInSession` 的 id；若 8 个都在则返回 `''`）
- Produces（`services/RobotCoderProgressService.ets`，镜像 `BubbleShooterProgressService`）：
  - `class RobotCoderProgressService` 单例 `getInstance()`
  - `async ensureLoaded(): Promise<void>`
  - `getBestStars(levelId: string): number`
  - `recordStars(levelId: string, stars: number): void`（未 loaded 时忽略；更新后串行保存）
  - `getFirstUnclearedLevelId(difficulty: number): string`
  - `isDifficultyComplete(difficulty: number): boolean`
  - `nextLevelIdInTier(difficulty: number, currentIndex: number, clearedInSession: string[]): string`
  - `export function getRobotCoderProgressService(): RobotCoderProgressService`
- Modify `PreferencesService.ets`：`static readonly ROBOT_CODER_PROGRESS_JSON: string = 'robot_coder_progress_json'`。

- [ ] **Step 1: 写失败测试 `RobotCoderProgress.test.ets`**

覆盖（对纯函数）：
- `parseRobotCoderProgress('')`、`('{bad')`、`('{"version":1}')`、`('{"version":1,"bestStars":{"rc_1_1":"x","rc_1_2":9,"rc_1_3":2}}')` → 空进度 / 过滤非法 / 只保留 1..3 的值（9 → clamp 3 或丢弃——计划定为 clamp 到 0..3 后 `>0` 才保留，`rc_1_2` 存 3，`rc_1_1` 丢弃，`rc_1_3` 存 2）；
- `recordRobotLevelStars` 取 max（先 2 后 3 → 3；先 3 后 1 → 3）；
- `firstUnclearedRobotLevelId(1, empty)` → `'rc_1_1'`；通关 rc_1_1 后 → `'rc_1_2'`；8 关全通关 → `'rc_1_1'`；非法难度 → `''`；
- `isRobotDifficultyComplete`：7 关通关 false，第 8 关后 true；
- `nextRobotLevelIdInTier(1, 2, ['rc_1_1','rc_1_2'])` → `'rc_1_3'`；`nextRobotLevelIdInTier(1, 8, ['rc_1_1'..'rc_1_8'])` → `''`；`nextRobotLevelIdInTier(1, 2, ['rc_1_3'])` → `'rc_1_4'`；wrap：`nextRobotLevelIdInTier(1, 8, [])` → `'rc_1_1'`。

- [ ] **Step 2: 运行测试确认失败**

Run: `.superpowers/harness/run-test.sh entry/src/ohosTest/ets/test/utils/RobotCoderProgress.test.ets entry/src/main/ets/utils/RobotCoderProgress.ets entry/src/main/ets/utils/RobotCoderLevels.ets entry/src/main/ets/utils/RobotCoderValidation.ets entry/src/main/ets/utils/RobotCoderEngine.ets`
Expected: FAIL / 编译失败。

- [ ] **Step 3: 实现 Progress 纯函数 + Service + Preferences 常量**（按上面 signatures 与 BubbleShooter 模式；Service 的 load 读 `PreferenceKeys.ROBOT_CODER_PROGRESS_JSON`，catch 回退空进度并置 `loaded=true`；save 用 `Promise` 链串行，失败吞掉）。

- [ ] **Step 4: 运行测试确认通过**（同 Step 2 → `0 failed`）。

- [ ] **Step 5: 登记并提交**

`List.test.ets` 加 import + 调用。（Service 还没被 import，不会被编译；将在 Task 9 卡片 import 后一起编译验证，Task 10 构建。）

```bash
git add entry/src/main/ets/utils/RobotCoderProgress.ets \
  entry/src/main/ets/services/RobotCoderProgressService.ets \
  entry/src/main/ets/services/PreferencesService.ets \
  entry/src/ohosTest/ets/test/utils/RobotCoderProgress.test.ets \
  entry/src/ohosTest/ets/test/List.test.ets
git commit -m "feat(robot-coder): add level progress persistence"
```

---

### Task 6: Session 汇总纯函数 + 单测

**Files:**
- Create: `entry/src/main/ets/utils/RobotCoderSession.ets`
- Test: `entry/src/ohosTest/ets/test/utils/RobotCoderSession.test.ets`

**Interfaces:**
- Consumes: `nextRobotLevelIdInTier`（`RobotCoderProgress.ets`）；`ROBOT_CODER_LEVELS_PER_TIER`（`RobotCoderLevels.ets`）
- Produces（`utils/RobotCoderSession.ets`）：
  - `interface RobotCoderLevelRecord { levelId: string; stars: number; runs: number; tokensUsed: number; optimalTokens: number }`
  - `interface RobotCoderSessionState { difficulty: number; theme: string; playedIds: string[]; cleared: RobotCoderLevelRecord[]; last: RobotCoderLevelRecord | null }`
  - `interface RobotCoderResultPayload { completed: boolean; difficulty: number; theme: string; levels_played: number; levels_cleared: number; stars_total: number; best_stars: number; last_level_id: string; last_level_stars: number; last_runs: number; last_tokens_used: number; last_optimal_tokens: number; next_level_id: string; suggest_next_difficulty: number }`
  - `function createRobotCoderSession(difficulty: number, theme: string): RobotCoderSessionState`
  - `function recordRobotLevelStarted(state: RobotCoderSessionState, levelId: string): RobotCoderSessionState`（`playedIds` 去重追加；不改其它字段）
  - `function recordRobotLevelCleared(state: RobotCoderSessionState, levelId: string, stars: number, runs: number, tokensUsed: number, optimalTokens: number): RobotCoderSessionState`（`cleared` 按 levelId 去重，已存在则只取 `max(旧stars, 新stars)` 更新该条 record 的 stars（其余 last 字段更新为新记录），不存在则追加；`last` 更新为本条 record；不修改入参）
  - `function parseRobotLevelIndex(levelId: string): number`（`rc_3_2` → 2；非法 → 0）
  - `function buildRobotCoderPayload(state: RobotCoderSessionState, allTierComplete: boolean): RobotCoderResultPayload`
    - `completed = cleared.length > 0`
    - `levels_played = playedIds.length`，`levels_cleared = cleared.length`
    - `stars_total = sum(cleared[i].stars)`，`best_stars = max(cleared[i].stars)`（空则 0）
    - `last_*` 取 `state.last`（null → 0 / `''`）
    - `next_level_id = last === null ? 'rc_' + difficulty + '_1' : nextRobotLevelIdInTier(difficulty, parseRobotLevelIndex(last.levelId), cleared 的 levelId 列表)`
    - `suggest_next_difficulty = allTierComplete ? Math.min(4, difficulty + 1) : difficulty`

- [ ] **Step 1: 写失败测试 `RobotCoderSession.test.ets`**

覆盖：
- 空会话 payload：`completed=false`、`levels_played=0`、`stars_total=0`、`last_level_id=''`、`next_level_id='rc_2_1'`、`suggest_next_difficulty=2`；
- `recordRobotLevelStarted` 同一 levelId 两次只计 1；
- 通关两关：`levels_cleared=2`、`stars_total` 求和、`best_stars` 取最大、`next_level_id` 跳到下一个未清关卡；
- 同关重复通关：先 2 星后 3 星 → `levels_cleared=1`、`stars_total=3`；先 3 星后 1 星 → 仍 3；
- 8 关全通后 `next_level_id === ''`；
- `allTierComplete=true` 且 difficulty=4 → `suggest_next_difficulty=4`；difficulty=2 → 3；
- `parseRobotLevelIndex('rc_3_2') === 2`、`('bad') === 0`。

- [ ] **Step 2: 运行测试确认失败**

Run: `.superpowers/harness/run-test.sh entry/src/ohosTest/ets/test/utils/RobotCoderSession.test.ets entry/src/main/ets/utils/RobotCoderSession.ets entry/src/main/ets/utils/RobotCoderProgress.ets entry/src/main/ets/utils/RobotCoderLevels.ets entry/src/main/ets/utils/RobotCoderValidation.ets entry/src/main/ets/utils/RobotCoderEngine.ets`
Expected: FAIL / 编译失败。

- [ ] **Step 3: 实现 `RobotCoderSession.ets`**（ArkTS 注意：`cleared` 用循环查找而非 `find` 箭头返回对象字面量；更新时复制对象并显式标注类型）。

- [ ] **Step 4: 运行测试确认通过**（同 Step 2 → `0 failed`）。

- [ ] **Step 5: 登记并提交**

`List.test.ets` 加 import + 调用。

```bash
git add entry/src/main/ets/utils/RobotCoderSession.ets \
  entry/src/ohosTest/ets/test/utils/RobotCoderSession.test.ets \
  entry/src/ohosTest/ets/test/List.test.ets
git commit -m "feat(robot-coder): add session accounting with dedupe"
```

---

### Task 7: 工具后端接入（Identity / BuiltinTools / ToolExecutionService / StarEventModels / StarRewardService）

**Files:**
- Modify: `entry/src/main/ets/utils/SearchToolIdentityUtils.ets`
- Modify: `entry/src/main/ets/config/BuiltinTools.ets`
- Modify: `entry/src/main/ets/services/ToolExecutionService.ets`
- Modify: `entry/src/main/ets/models/StarEventModels.ets`
- Modify: `entry/src/main/ets/services/StarRewardService.ets`

**Interfaces:**
- Consumes: `validateRobotCoderArgs` / `RobotCoderArgsValidation`（`RobotCoderValidation.ets`）
- Produces:
  - `SearchToolIdentityUtils`：`export const ROBOT_CODER_TOOL_ID: string = 'robot_coder'`、`export function isRobotCoderFunctionName(functionName: string): boolean`
  - `BuiltinTools.ets`：`interface RobotCoderArgs { difficulty?: number; theme?: string }`、`class RobotCoderExecutor implements ToolExecutor`（`execute(_args)` 校验后返回 `{ difficulty, theme, answered: false, hint: '机器人编程已准备好，请小朋友拼出指令让机器人走到星星吧。' }`）、`createRobotCoderToolDefinition()`、`createRobotCoderToolConfig()`、注册块（`registry.isToolRegistered(ROBOT_CODER_TOOL_ID)` 分支）、`getBuiltinToolIds()` 末尾追加 `ROBOT_CODER_TOOL_ID`
  - `ToolExecutionService.ets`：`private async handleRobotCoder(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult>`（镜像 `handleBubbleShooter`：校验失败 → `approvalState='denied'` 返回 `{ error: 'validation_failed', message, should_retry: true }`；成功则 `toolCall.arguments = JSON.stringify({ difficulty, theme })`、`approvalState='pending'`、挂 `pendingAnswers`、resolve、`recordStarEvent('robot_coder', ...)`）
  - `StarEventModels.ets`：`StarActivityType` 加 `'robot_coder'` + 其余 9 处；`META_ROBOT_CODER`
  - `StarRewardService.ets`：`computeStars` 增加 `robot_coder` 分支

- [ ] **Step 1: 修改 `SearchToolIdentityUtils.ets`**

在 `BUBBLE_SHOOTER_TOOL_ID` 附近加 `export const ROBOT_CODER_TOOL_ID: string = 'robot_coder'`；在 `isBubbleShooterFunctionName` 附近加 `export function isRobotCoderFunctionName(functionName: string): boolean { return normalizeToolFunctionName(functionName) === ROBOT_CODER_TOOL_ID }`。

- [ ] **Step 2: 修改 `BuiltinTools.ets`**

- 顶部 import 块加 `ROBOT_CODER_TOOL_ID`（与 `BUBBLE_SHOOTER_TOOL_ID` 同组）。
- 在 bubble_shooter 定义块之后加 robot_coder 块（参考 `createChainFactoryToolDefinition` / `createBubbleShooterExecutor` 的写法）：

```ts
interface RobotCoderArgs {
  difficulty?: number
  theme?: string
}

class RobotCoderExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    try {
      const validation: RobotCoderArgsValidation = validateRobotCoderArgs(_args)
      if (!validation.ok) {
        return JSON.stringify({
          difficulty: 1,
          theme: 'space',
          answered: false,
          error: validation.error,
          hint: '机器人编程参数无效，请重新调用。'
        })
      }
      return JSON.stringify({
        difficulty: validation.difficulty,
        theme: validation.theme,
        answered: false,
        hint: '机器人编程已准备好，请小朋友拼出指令让机器人走到星星吧。'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`robot_coder error: ${JSON.stringify(error)}`))
    }
  }
}
```

（需要 import `RobotCoderArgsValidation` / `validateRobotCoderArgs`；若 `ErrorOutput` 在文件内已定义可直接用，否则参照 `WhackAMoleExecutor` 的 catch 写法。）

- `createRobotCoderToolDefinition()` 的 `rawSchemaJson`（描述里的引号全部用「」或中文标点，**不得有裸 ASCII `"` 出现在值内部**）：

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

ToolFunction 的英文 description 参照 `createChainFactoryToolDefinition` 写清：present a grid programming puzzle where the child assembles arrow commands (forward / left / right / repeat N) to guide a robot to collect gems and reach the star; difficulties 1-4 mapping; do NOT tell the child the solution, let them debug; after completion read result (levels_cleared, stars_total, last_runs) and update child_profile logic_thinking/spatial_reasoning.

- `createRobotCoderToolConfig()`：`new ToolConfig(ROBOT_CODER_TOOL_ID, '机器人编程', '拼出指令让机器人收集宝石走到星星，练顺序和循环思维。', null, true, false, ToolSourceType.BUILTIN, 'builtin', ROBOT_CODER_TOOL_ID, '内置工具', ToolPermissionLevel.READ)`（参照 `createChainFactoryToolConfig`）。
- `registerBuiltinTools` 中 bubble_shooter 注册块之后加 `if (!registry.isToolRegistered(ROBOT_CODER_TOOL_ID)) { ... new RobotCoderExecutor() ... }`。
- `getBuiltinToolIds()` 数组末尾 `BUBBLE_SHOOTER_TOOL_ID` 后追加 `, ROBOT_CODER_TOOL_ID`。

- [ ] **Step 3: JSON.parse gauntlet**

Run:
```bash
node -e "const s=require('fs').readFileSync('entry/src/main/ets/config/BuiltinTools.ets','utf-8');const m=s.match(/const rawSchemaJson: string = \`([\s\S]*?)\`/);JSON.parse(m[1])"
```
（对 robot_coder 段同样验证：用 `grep -n "robot_coder" entry/src/main/ets/config/BuiltinTools.ets` 确认 schema 落地后，更稳妥的是把 robot_coder 的 rawSchemaJson 单独抽出来 `node -e` JSON.parse；预期退出码 0。）

- [ ] **Step 4: 修改 `ToolExecutionService.ets`**

- import 区加 `validateRobotCoderArgs, RobotCoderArgsValidation`（与 bubble shooter 同一行区域）；从 `SearchToolIdentityUtils` 加 `isRobotCoderFunctionName, ROBOT_CODER_TOOL_ID`。
- 在 `handleBubbleShooter` 之后复制一份 `handleRobotCoder`，差异：
  - `toolCall.toolId = ROBOT_CODER_TOOL_ID`、`displayName = '机器人编程'`；
  - 校验：`validateRobotCoderArgs(toolCall.arguments)`，失败逻辑同 bubble shooter；
  - `toolCall.arguments = JSON.stringify({ difficulty: validation.difficulty, theme: validation.theme })`；
  - `snapshot.toolId = ROBOT_CODER_TOOL_ID`；
  - 取消/失败/完成分支文案把「泡泡龙」换成「机器人编程」；
  - 最后 `this.recordStarEvent('robot_coder', toolCall, context, answerJson)`。
- 分发：在 `if (isBubbleShooterFunctionName(normalizedFunctionName))` 之后（必须在 `resolveToolId` 兜底之前）加：

```ts
// 机器人编程启蒙, 由 RobotCoderCard 收集本次 session 的通关结果。
if (isRobotCoderFunctionName(normalizedFunctionName)) {
  return await this.handleRobotCoder(toolCall, context)
}
```

- [ ] **Step 5: 修改 `StarEventModels.ets`（10 处漂移点）**

1. `StarActivityType` 末尾加 `| 'robot_coder'`；
2. `TodayStarSummaryByType` 加 `robot_coder: StarTypeBucket`；
3. `createEmptyTodayStarSummary()` 加 `robot_coder: createEmptyBucket()`；
4. `StarActivityMetaMap` 加 `robot_coder: StarActivityMeta`；
5. 新增常量：

```ts
const META_ROBOT_CODER: StarActivityMeta = {
  emoji: '🤖',
  shortLabel: '机器人',
  longLabel: '机器人编程',
  grantedHint: '机器人走到星星啦',
  unit: '局'
}
```

6. `metaRecord` 加 `robot_coder: META_ROBOT_CODER`；
7. `activityTypes` 数组末尾追加 `'robot_coder'`；
8. `getBucketFromSummary` 在末尾 fallback 前加 `if (type === 'robot_coder') { return byType.robot_coder }`；
9. `getActivityMeta` 在 fallback 前加 `if (type === 'robot_coder') { return META_ROBOT_CODER }`；
10. `getActivitySymbol` 在 fallback 前加 `if (type === 'robot_coder') { return $r('sys.symbol.dot_grid_2x2') }`。

跑 4-grep 对账：
```bash
grep -n "META_ROBOT_CODER" entry/src/main/ets/models/StarEventModels.ets      # 2 行（声明 + metaRecord）
grep -n "byType.robot_coder" entry/src/main/ets/models/StarEventModels.ets    # 3 行（接口 / 空汇总 / 取桶）
grep -n "return META_ROBOT_CODER" entry/src/main/ets/models/StarEventModels.ets # 1 行
grep -n "return byType.robot_coder" entry/src/main/ets/models/StarEventModels.ets # 1 行
```

- [ ] **Step 6: 修改 `StarRewardService.ets`**

在 `bubble_shooter` 分支之后加：

```ts
if (activityType === 'robot_coder') {
  // 机器人编程：本会话每关按「一次成功且最优 / ≤2 次运行 / 其余」给 1-3 星，
  // 卡片用 computeRobotCoderStars 逐关计算并汇总到 stars_total。
  if (payload['completed'] !== true) {
    return 0
  }
  const total = (payload['stars_total'] as number) ?? 0
  return Math.max(0, Math.floor(total))
}
```

- [ ] **Step 7: 验证并提交**

Run（确认工具 ID 与分发落地；未引用的 Card 让构建在 Task 10 统一验证）：
```bash
grep -c "ROBOT_CODER_TOOL_ID" entry/src/main/ets/config/BuiltinTools.ets   # ≥ 5
grep -c "handleRobotCoder\|isRobotCoderFunctionName" entry/src/main/ets/services/ToolExecutionService.ets  # ≥ 3
```

```bash
git add entry/src/main/ets/utils/SearchToolIdentityUtils.ets \
  entry/src/main/ets/config/BuiltinTools.ets \
  entry/src/main/ets/services/ToolExecutionService.ets \
  entry/src/main/ets/models/StarEventModels.ets \
  entry/src/main/ets/services/StarRewardService.ets
git commit -m "feat(robot-coder): register robot_coder tool and star event"
```

---

### Task 8: 助手接入（AssistantModels + KidsSubjectCatalog）

**Files:**
- Modify: `entry/src/main/ets/models/AssistantModels.ets`
- Modify: `entry/src/main/ets/components/kids/KidsSubjectCatalog.ets`

**Interfaces:**
- Consumes: `ROBOT_CODER_TOOL_ID`（`utils/SearchToolIdentityUtils.ets`）
- Produces: 无新导出类型；`DEFAULT_ASSISTANT_LOCKED_TOOL_IDS` 与 `KIDS_GAMES_LOCKED_TOOL_IDS` 追加 `ROBOT_CODER_TOOL_ID`；两处系统提示词新增 `robot_coder` 段；`games.activityTypes` 追加 `'robot_coder'`。

- [ ] **Step 1: 修改 `AssistantModels.ets`**

- 顶部 import 加 `ROBOT_CODER_TOOL_ID`。
- `DEFAULT_ASSISTANT_LOCKED_TOOL_IDS` 末尾 `BUBBLE_SHOOTER_TOOL_ID` 后加 `, ROBOT_CODER_TOOL_ID`。
- `KIDS_GAMES_LOCKED_TOOL_IDS` 末尾 `BUBBLE_SHOOTER_TOOL_ID` 后加 `, ROBOT_CODER_TOOL_ID`。
- 小星老师系统提示词与 `KIDS_GAMES_SYSTEM_PROMPT` 的「游戏教学策略」段各加一行（用单引号字符串，别用裸 ASCII 双引号）：

```
'- robot_coder 机器人编程:拼箭头指令(前进/左转/右转/重复 N 次)让机器人收集宝石走到星星;难度 1-2 没有循环,difficulty 3-4 才出现「重复 N 次」。按 child_profile 的 logic_thinking(参考 spatial_reasoning)选 difficulty,初次从 1 开始。不要直接把正确程序告诉孩子;失败时引导他观察「机器人撞到墙了,它当时朝哪边呀?」。完成后读回执里的 levels_cleared / stars_total / last_runs,更新 logic_thinking / spatial_reasoning,并说明是否要练循环思维;若 suggest_next_difficulty 更大,下次可以升一档。',
```

若两处提示词的授星规则段有逐游戏列举（如「bubble_shooter 泡泡龙…」），同样补一句 `robot_coder 机器人编程:每通过一关按表现给 1-3 星(第一次运行成功且指令最短 3 星,≤2 次运行成功 2 星,其余通关 1 星),放弃 0 星,系统自动记星。`
（注意：小星老师与游戏老师的提示词中「N 个游戏轮换着玩」的数字若有写死数量，同步 +1，或改为不含数量的表述——查看两处提醒。）

- [ ] **Step 2: 修改 `KidsSubjectCatalog.ets`**

- `games.activityTypes` 数组末尾追加 `'robot_coder'`。
- `games.startPrompt` 末尾「泡泡龙都可以」改为「泡泡龙、机器人编程都可以」。

- [ ] **Step 3: 检查并提交**

Run:
```bash
grep -c "ROBOT_CODER_TOOL_ID" entry/src/main/ets/models/AssistantModels.ets   # ≥ 3（import + 2 个锁定列表）
grep -n "robot_coder" entry/src/main/ets/models/AssistantModels.ets entry/src/main/ets/components/kids/KidsSubjectCatalog.ets
```
Expected: 小星老师 + 游戏老师提示词各有 `robot_coder` 段，目录 activityTypes 含 `robot_coder`。

```bash
git add entry/src/main/ets/models/AssistantModels.ets \
  entry/src/main/ets/components/kids/KidsSubjectCatalog.ets
git commit -m "feat(robot-coder): wire assistant prompts and subject catalog"
```

---

### Task 9: RobotCoderCard 全屏卡片

**Files:**
- Create: `entry/src/main/ets/components/RobotCoderCard.ets`

**Interfaces:**
- Consumes: `runProgram` / `computeRobotCoderStars` / `RobotCoderLevel` / `RobotRunFrame` / `RobotRunResult` / `RobotProgram` / `RobotToken` / `RobotSimpleOp`（`RobotCoderEngine.ets`）；`appendSimpleOp` / `appendLoop` / `removeMainToken` / `removeLoopBodyOp` / `removeLoop` / `setLoopRepeatCount` / `clearProgram` / `createMainTarget` / `createLoopTarget` / `RobotProgramTarget` / `RobotProgramTargetKind` / `RobotProgramEditResult`（`RobotCoderProgram.ets`）；`levelsOfRobotDifficulty` / `findRobotLevelById`（`RobotCoderLevels.ets`）；`resolveRobotCoderTheme` / `RobotCoderThemeSpec`（`RobotCoderThemes.ets`）；`validateRobotCoderArgs` / `RobotCoderArgsValidation`（`RobotCoderValidation.ets`）；`recordRobotLevelStarted` / `recordRobotLevelCleared` / `buildRobotCoderPayload` / `createRobotCoderSession` / `RobotCoderSessionState` / `RobotCoderResultPayload`（`RobotCoderSession.ets`）；`getRobotCoderProgressService` / `RobotCoderProgressService`（`services/RobotCoderProgressService.ets`）；`ToolCall`；`CardShell` / `CardShellConfig` / `CardShellState`（参照 BubbleShooterCard）；`ServiceRegistry`（TTS）。
- Produces:
  - `export interface RobotCoderResult`（字段与 `RobotCoderResultPayload` 一致，可直接 `export type` 别名或重声明 14 字段）
  - `@ComponentV2 export struct RobotCoderCard`：
    - `@Param toolCall: ToolCall = new ToolCall()`
    - `@Param isAnswered: boolean = false`
    - `@Param answeredPayload: string = ''`
    - `@Param largeSize: boolean = false`
    - `@Event onAnswer: (toolCallId: string, answerJson: string) => void = () => {}`
    - `@Event onRequestClose: () => void = () => {}`

- [ ] **Step 1: 实现卡片骨架与状态**

镜像 `BubbleShooterCard.ets` 的骨架：
- `aboutToAppear`：`validateRobotCoderArgs(this.toolCall.arguments)` → 得 `requestedDifficulty`、`themeSpec`；`loading = true`；`progress.ensureLoaded().catch(忽略)` → 若未 disposed：`levelId = progress.getFirstUnclearedLevelId(difficulty)`，`loadLevel(levelId)`；初始化 `session = createRobotCoderSession(difficulty, themeSpec.id)`；`loading = false`。
- `@Local`：`loading`、`difficulty`、`themeId`、`levelId`、`level: RobotCoderLevel | null`、`program: RobotProgram`、`targetKind: RobotProgramTargetKind`、`targetLoopIndex: number`、`runs: number`、`phase: string`（`'playing' | 'running' | 'level_cleared'`）、`robotRow`、`robotCol`、`robotDir`、`gemsCollected`、`activeTokenIndex`、`activeBodyTokenIndex`、`bannerText`、`lastStars`、`lastRuns`、`lastTokensUsed`、`lastOptimalTokens`、`sessionStars`、`levelClearedPanel`、`submitted`（private，非 `@Local`）、`frameTimerId`（private）、`disposed`（private）。
- 棋盘按 `level.rows × level.cols` 用 `ForEach` 渲染（key 用 `row + '_' + col + '_' + 渲染态签名` 或内部用 `@ObservedV2` 小模型；若用 ForEach + 闭包计算单元格显示，确保状态变化能触发刷新——参考 `MazeCard`/`MemoryMatchCard` 的网格渲染方式）。每格显示：墙/宝石/终点（按主题 emoji）、机器人（🤖 + 方向箭头 `↑→↓←`）、已收集宝石留空、当前机器人格高亮。
- 程序区：主序列 pill + 循环块卡片（标题 `🔁重复 [−] N [+]`、循环体 token 行 + 「＋ 点这里往循环里加指令」选择区、右上角 ✕ 删整块）；token 显示图标+文字（前进 `⬆ 前进`、左转 `↰ 左转`、右转 `↱ 右转`）+ ✕ 删除。
- 指令面板：`⬆ 前进`、`↰ 左转`、`↱ 右转` 三个大按钮（`> 56vp` 高），`loopEnabled` 时多一个 `🔁 重复`；底部 `▶ 运行` + `↺ 清空`。
- 点击面板按钮 → 调对应 `appendSimpleOp(program, currentTarget(), op, level)` / `appendLoop(program, 3, level)`；`ok===true` 时更新 `program`，新增循环块后把目标切到该循环（`targetKind='loop', targetLoopIndex=最后下标`）；失败按 `error` 显示一次性提示文案（`budget_exhausted`「指令用完啦，可以删掉一条再试试」/ `loop_body_full`「循环里最多 4 条指令哦」/ `loop_disabled`「这一关还不用循环哦」/ `invalid_count` 等）。点主序列空白 / 循环块的 ✕ 删除后目标回到 `main`。
- 点 token 的 ✕ → 调 `removeMainToken` / `removeLoopBodyOp`；点循环块 ✕ → `removeLoop`；「清空」→ `program = clearProgram()`、目标回 main、机器人回起点、`gemsCollected=0`、`bannerText=''`（不清 `runs`）。

- [ ] **Step 2: 实现运行流程（Review Focus 1 & 2）**

- 点 `▶ 运行`（仅 `phase==='playing'` 且 program 展开操作数 > 0 且循环体不空）：
  - 若存在空的循环块（`body.length === 0`），提示「循环里还没有指令哦」并 return，不计 runs；
  - `runs += 1`；`result = runProgram(level, program)`；`phase='running'`；开始逐帧回放：
    - 每帧开始时：对 `move`/`collect`/`goal` 设置 `robotRow/robotCol`（目标帧坐标）并 `gemsCollected = frame.gemsCollected`；`turn_left`/`turn_right` 更新 `robotDir = frame.dir`；`hit_wall`/`out_of_bounds` 设置 `robotRow/robotCol` 为撞击前位置、抖动（可用一个 `@Local shakeTrigger` 或 `banner`）；同时设置 `activeTokenIndex = frame.tokenIndex`、`activeBodyTokenIndex = frame.bodyTokenIndex`。
    - 用 `setTimeout` 链推进，时长：move/collect/goal 260ms、turn 180ms、撞墙 220ms（撞墙后再等 400ms 再复位机器人）。
  - 回放结束（或 `result.success` 已在最后帧）：
    - 成功：`const stars = computeRobotCoderStars(true, this.runs, tokenCount(program), level.optimalTokens)`；`progress.recordStars(level.id, stars)`；`session = recordRobotLevelCleared(session, level.id, stars, runs, tokenCount(program), level.optimalTokens)`；更新 `sessionStars`、`lastStars/lastRuns/lastTokensUsed/lastOptimalTokens`；`phase='level_cleared'`；TTS 读夸奖（见下）；显示结算面板（星数、指令对比、按钮「下一关」「玩够了」；`nextLevelId` 由 `nextRobotLevelIdInTier(difficulty, level.index, clearedIds)` 决定，为 `''` 时隐藏「下一关」并显示「这一档全部通关啦！」）。
    - 失败 / 未完成：机器人复位到 `level.start` / `level.facing`，`gemsCollected=0`，`activeTokenIndex=-1`，`phase='playing'`；`bannerText` 按 `result.reason`：
      - `hit_wall` / `out_of_bounds` →「撞到墙啦 🧱 看看是哪一步走错了？」
      - `incomplete` 且终态在 goal 但宝石未齐 →「还有宝石没收集到哦」
      - `incomplete` 其他 →「机器人停下来了，还没走到星星那里」
      - `max_ops` →「程序太长了，试试用循环吧」
      程序保留不动。
- 回放期间点任何编辑按钮/运行无效（按钮 `.enabled(false)` 或处理函数首行判断 `phase !== 'playing'` return）。
- `aboutToDisappear`：`disposed=true`，清 `frameTimerId`（`clearTimeout`），TTS `stop()`（若使用），`submitOnce()`。

- [ ] **Step 3: 实现「下一关 / 玩够了 / 提交」（Review Focus 3）**

- 「下一关」：`nextId = progress.nextLevelIdInTier(difficulty, parseRobotLevelIndex(level.id), clearedIds)`（或直接用 session 计算的结果）；非空则 `loadLevel(nextId)`（重置 `program=[]`、目标 main、`runs=0`、`phase='playing'`、`levelClearedPanel=false`、`bannerText=''`、机器人回起点、`recordRobotLevelStarted`；TTS 读开场目标）。空则不应显示按钮。
- 「玩够了」/ 卡片头部「不玩了」：确认（「不玩了」弹 AlertDialog 确认，或简单二次点击）→ `submitOnce()` + `onRequestClose()`。
- `loadLevel` 里调用 `this.session = recordRobotLevelStarted(this.session, level.id)` 并重置 `runs = 0`；进入关卡时 TTS 读 `themeSpec.goalLineWithGems`（有宝石）或 `goalLineNoGems`。
- `submitOnce()`：

```ts
private submitOnce(): void {
  if (this.submitted) {
    return
  }
  this.submitted = true
  const allComplete: boolean = this.progress.isDifficultyComplete(this.difficulty)
  const payload: RobotCoderResultPayload = buildRobotCoderPayload(this.session, allComplete)
  this.onAnswer(this.toolCall.id, JSON.stringify(payload))
}
```

- 关闭 sheet（下拉 / 右上角关闭）也走 `aboutToDisappear → submitOnce()`，保证只提交一次。
- TTS：从 `ServiceRegistry` 取 TTS 服务；若项目要求先 `setListener` 再 `speak`，按项目现有调用方式（参考 `FarmEnglishCard` / `BubbleShooterCard` 的 TTS 调用），所有调用包 try/catch，失败静默。

- [ ] **Step 4: 卡片 UI 布局与构建**

- 使用 `CardShell`（参考 `BubbleShooterCard.shellConfig()`）或等价 Header：`title: '机器人编程'`、`subtitle: loading ? '正在准备关卡…' : themeSpec.label + ' · 难度 ' + difficulty + ' · 第 ' + level.index + '/8 关'`、徽章显示 `指令 n/max`、`onClose` 调「玩够了」流程。
- 颜色用 `AppUiState` 的 `themeBackground`（sheet 由 ChatPage 传入）、`isDarkMode`，主题背景/单元格色用 `RobotCoderThemeSpec`。全部颜色与 emoji 不依赖外部资源。
- 注意 ArkTS 严格模式；`@Builder` 的形参不要传字符串快照导致响应式断裂（在读 `@Local` 的 builder 内直接读 `this.xxx`）。
- 本任务不单独构建（Card 尚未被 import，hvigor 不会编译未引用文件）；在 Task 10 接线后统一构建验证。

- [ ] **Step 5: 提交**

```bash
git add entry/src/main/ets/components/RobotCoderCard.ets
git commit -m "feat(robot-coder): add full-screen robot programming card"
```

---

### Task 10: MessageBubble / ChatMessageListSection / ChatPage 接线 + 整体验证

**Files:**
- Modify: `entry/src/main/ets/components/MessageBubble.ets`（7 处，镜像 bubble_shooter）
- Modify: `entry/src/main/ets/components/chat/ChatMessageListSection.ets`
- Modify: `entry/src/main/ets/pages/ChatPage.ets`

**Interfaces:**
- Consumes: `isRobotCoderFunctionName`（`SearchToolIdentityUtils.ets`）、`RobotCoderCard`（`components/RobotCoderCard.ets`）
- Produces: `@Event onOpenRobotCoderSheet: (toolCall: ToolCall) => void`（`MessageBubble` 与 `ChatMessageListSection`）、ChatPage `@Local showRobotCoderSheet` / `robotCoderToolCall` / `RobotCoderSheetBuilder()`。

- [ ] **Step 1: 修改 `MessageBubble.ets`（7 处）**

1. 顶部 import（L61）在 `isBubbleShooterFunctionName` 后加 `, isRobotCoderFunctionName`；
2. 待答入口横幅：在 bubble_shooter 的 `ForEach` 横幅块之后新增 `if (this.message.hasToolCalls()) { ForEach(..., if (this.shouldRenderRobotCoderInteractionCard(toolCall, index)) { Row() { 32×32 圆形徽章 SymbolGlyph($r('sys.symbol.dot_grid_2x2')) + Column{ Text('机器人编程 · ' + this.getRobotCoderDifficultyText(toolCall)) 13vp Medium; Text('点一下，拼指令带机器人找星星') 11vp tertiary } + '>' } ... .onClick(() => { this.onOpenRobotCoderSheet(toolCall) }) }, key) }`（完全镜像 bubble_shooter 横幅样式与间距）；
3. `isToolStepClickable` 链（~L3829）加 `|| isRobotCoderFunctionName(part.toolName)`；
4. 第一条默认展开链（~L3839）加 `|| isRobotCoderFunctionName(part.toolName)`；
5. `isSuccessfulToolStep` 链（~L3687 附近）加 `if (isRobotCoderFunctionName(part.toolName)) { return this.isSuccessfulToolStep(part) }`；
6. `handleToolStepClick`（~L4606）加 `if (isRobotCoderFunctionName(part.toolName)) { this.toggleToolStep(part); return }`；
7. 步骤内容分发（~L5176）加 `} else if (isRobotCoderFunctionName(step.toolName)) { this.RobotCoderStepContent(step) }`。

新增成员与私有方法：
- `@Event onOpenRobotCoderSheet: (toolCall: ToolCall) => void = (_toolCall: ToolCall): void => {}`（放在 `onOpenBubbleShooterSheet` 同区域）；
- `private shouldRenderRobotCoderInteractionCard(toolCall: ToolCall, index: number): boolean`（镜像 `shouldRenderBubbleShooterInteractionCard`，把函数名换成 `isRobotCoderFunctionName`）；
- `private getRobotCoderDifficultyText(toolCall: ToolCall): string`：解析 arguments 的 difficulty → 1「小小机器人 · 5 岁」、2「绕过障碍 · 5-6 岁」、3「学会重复 · 6-7 岁」、4「小小工程师 · 7-8 岁」；
- `@Builder RobotCoderStepContent(step: MessagePart)`：镜像 `BubbleShooterStepContent`，标题「机器人编程」，正文 `this.describeRobotCoderResult(step)`；
- `private describeRobotCoderResult(step: MessagePart): string`：用 `resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason)` 取回执（**不要直接 JSON.parse(toolResult)**，见项目已知坑），解析 `completed / levels_cleared / levels_played / stars_total / last_level_id / suggest_next_difficulty`：
  - 未完成：「这次玩了 N 关，还没通关。下次再来！」
  - 完成：「通过 N 关（共玩 M 关），获得 S 颗星。」+ 若 `suggest_next_difficulty > difficulty` 加「下次可以试试难度 X。」；解析失败返回「这次的机器人编程结果没能读出来。」。

- [ ] **Step 2: 修改 `ChatMessageListSection.ets`**

- 与 `onOpenBubbleShooterSheet` 同位置加 `@Event onOpenRobotCoderSheet: (toolCall: ToolCall) => void = (_toolCall: ToolCall): void => {}`；
- 在 BubbleShooter 透传处之后加 `onOpenRobotCoderSheet: (toolCall: ToolCall): void => { this.onOpenRobotCoderSheet(toolCall) },`。

- [ ] **Step 3: 修改 `ChatPage.ets`**

镜像 bubble_shooter 的 4 处：
- import `RobotCoderCard`（L166 附近）；
- `@Local showRobotCoderSheet: boolean = false` + `@Local robotCoderToolCall: ToolCall = new ToolCall()`；
- `ChatMessageListSection({...})` 回调处加：

```ts
onOpenRobotCoderSheet: (toolCall: ToolCall): void => {
  this.robotCoderToolCall = toolCall
  this.showRobotCoderSheet = true
},
```

- `bindSheet` 块（L3523 bubble_shooter 块之后）加：

```ts
// 机器人编程: 卡片自己在 aboutToDisappear 里唯一提交, 这里只复位 UI
Column()
  .width(0)
  .height(0)
  .bindSheet($$this.showRobotCoderSheet, this.RobotCoderSheetBuilder(), {
    height: SheetSize.LARGE,
    dragBar: true,
    showClose: true,
    blurStyle: BlurStyle.Thick,
    backgroundColor: this.themeBackground,
    preferType: SheetType.BOTTOM,
    onDisappear: () => {
      this.showRobotCoderSheet = false
    }
  })
```

- `@Builder RobotCoderSheetBuilder()`（镜像 `BubbleShooterSheetBuilder`）：

```ts
@Builder
RobotCoderSheetBuilder() {
  RobotCoderCard({
    toolCall: this.robotCoderToolCall,
    isAnswered: false,
    answeredPayload: '',
    largeSize: true,
    onAnswer: (toolCallId: string, answerJson: string): void => {
      this.handleAskUserAnswer(toolCallId, answerJson)
    },
    onRequestClose: (): void => {
      this.showRobotCoderSheet = false
    }
  })
}
```

- [ ] **Step 4: 精确 grep 检查（7 处 MessageBubble）**

Run:
```bash
grep -n "isRobotCoderFunctionName" entry/src/main/ets/components/MessageBubble.ets
```
Expected: 恰好 7 处：import、`isSuccessfulToolStep` 链、`isToolStepClickable` 链、默认展开链、`shouldRenderRobotCoderInteractionCard` 守卫、`handleToolStepClick`、步骤内容分发。多/少都需核对。

- [ ] **Step 5: 构建**

Run:
```bash
DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk \
  /Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw assembleHap \
  --mode module -p product=default -p buildMode=debug
```
Expected: BUILD SUCCESSFUL；`entry/build/default/outputs/default/entry-default-signed.hap` 生成。
（若出现「未引用文件不编译」的盲区：确认 RobotCoderCard 已被 ChatPage import、RobotCoderProgressService 已被 Card import、所有 RobotCoder* utils 都被上述两者或彼此 import。）

- [ ] **Step 6: 提交**

```bash
git add entry/src/main/ets/components/MessageBubble.ets \
  entry/src/main/ets/components/chat/ChatMessageListSection.ets \
  entry/src/main/ets/pages/ChatPage.ets
git commit -m "feat(robot-coder): wire card entry banner and full-screen sheet"
```

---

### Task 11: 总体验证（静态 gauntlet + 全量单测 + 真机清单）

**Files:** 无新增/修改（只跑验证；若发现遗漏则回到对应 Task 修复并提交）。

- [ ] **Step 1: 运行全部 RobotCoder 纯逻辑测试（Node harness）**

```bash
.superpowers/harness/run-test.sh entry/src/ohosTest/ets/test/utils/RobotCoderEngine.test.ets entry/src/main/ets/utils/RobotCoderEngine.ets
.superpowers/harness/run-test.sh entry/src/ohosTest/ets/test/utils/RobotCoderProgram.test.ets entry/src/main/ets/utils/RobotCoderProgram.ets entry/src/main/ets/utils/RobotCoderEngine.ets
.superpowers/harness/run-test.sh entry/src/ohosTest/ets/test/utils/RobotCoderValidation.test.ets entry/src/main/ets/utils/RobotCoderValidation.ets entry/src/main/ets/utils/RobotCoderThemes.ets entry/src/main/ets/utils/RobotCoderEngine.ets
.superpowers/harness/run-test.sh entry/src/ohosTest/ets/test/utils/RobotCoderLevels.test.ets entry/src/main/ets/utils/RobotCoderLevels.ets entry/src/main/ets/utils/RobotCoderValidation.ets entry/src/main/ets/utils/RobotCoderEngine.ets
.superpowers/harness/run-test.sh entry/src/ohosTest/ets/test/utils/RobotCoderProgress.test.ets entry/src/main/ets/utils/RobotCoderProgress.ets entry/src/main/ets/utils/RobotCoderLevels.ets entry/src/main/ets/utils/RobotCoderValidation.ets entry/src/main/ets/utils/RobotCoderEngine.ets
.superpowers/harness/run-test.sh entry/src/ohosTest/ets/test/utils/RobotCoderSession.test.ets entry/src/main/ets/utils/RobotCoderSession.ets entry/src/main/ets/utils/RobotCoderProgress.ets entry/src/main/ets/utils/RobotCoderLevels.ets entry/src/main/ets/utils/RobotCoderValidation.ets entry/src/main/ets/utils/RobotCoderEngine.ets
```
Expected: 每行 `RESULT ... failed` 的 failed 为 0。

- [ ] **Step 2: 静态 gauntlet**

```bash
# 全部 rawSchemaJson 可 JSON.parse（沿用项目既有脚本）
node -e "const s=require('fs').readFileSync('entry/src/main/ets/config/BuiltinTools.ets','utf-8');const re=/const rawSchemaJson: string = \`([\s\S]*?)\`/g;let m,n=0;while((m=re.exec(s))!==null){JSON.parse(m[1]);n++}console.log('schemas ok:',n)"
# 4-grep
grep -n "META_ROBOT_CODER" entry/src/main/ets/models/StarEventModels.ets
grep -n "byType.robot_coder" entry/src/main/ets/models/StarEventModels.ets
grep -n "return META_ROBOT_CODER" entry/src/main/ets/models/StarEventModels.ets
grep -n "return byType.robot_coder" entry/src/main/ets/models/StarEventModels.ets
grep -n "isRobotCoderFunctionName" entry/src/main/ets/components/MessageBubble.ets
```
Expected: 2 处 / 3 处 / 1 处 / 1 处；MessageBubble 恰好 7 处。

- [ ] **Step 3: 最终构建**

Run 构建命令 → BUILD SUCCESSFUL；并尝试 `hvigorw assembleHap -p module=entry@ohosTest`（若该 target 在本地可用）确认测试目标也能编译。

- [ ] **Step 4: 真机清单（交给人工，写入提交说明/PR）**

本环境无签名/连接设备时不要声称已完成真机验证，在交付说明里明确列为待办：
- dev 构建安装，小星老师 / 小星游戏老师各调用一次 `robot_coder`；
- 验证入口横幅 → 全屏 sheet → 前进/转弯/循环编辑 → 撞墙保留程序回起点 → 一次最优通关给 3 星 → 尾随多余指令不执行 → 宝石未集齐停在终点提示 incomplete；
- 验证星星数累加、今日星星明细显示「机器人编程」（不是 fallthrough 的「数字华容道」）、工具中心可见；
- 同一会话连玩同关不重复计星；8 关全通后无「下一关」；关闭 sheet 只提交一次。

- [ ] **Step 5: 无代码改动则无需提交；若有修复，按对应 Task 提交。**
