/**
 * RobotCoderEngine - 机器人编程启蒙的纯逻辑引擎（无 ArkUI / @ohos 依赖，可单测）
 *
 * 棋盘、指令、程序展开、token 计数、运行与 trace、星级公式。
 * 运行语义（详见 docs/superpowers/specs/2026-12-24-robot-coder-design.md §3.4）：
 * - 成功即时判定：踏上终点且宝石全收集即停，多余指令不执行；
 * - 撞墙 / 越界 / 程序跑完未成功（incomplete）/ 超过 200 操作（max_ops）；
 * - 每个原始操作恰好产生 1 帧（frames.length === opsExecuted）。
 */

export type RobotDirection = 'N' | 'E' | 'S' | 'W'
export type RobotSimpleOp = 'forward' | 'left' | 'right'

export interface RobotRepeatNode {
  type: 'repeat'
  count: number
  body: RobotSimpleOp[]
}

export interface RobotSimpleToken {
  type: RobotSimpleOp
}

export type RobotToken = RobotSimpleToken | RobotRepeatNode
export type RobotProgram = RobotToken[]

export interface RobotCell {
  row: number
  col: number
}

export interface RobotCoderLevel {
  id: string
  difficulty: number
  index: number
  rows: number
  cols: number
  start: RobotCell
  facing: RobotDirection
  goal: RobotCell
  walls: RobotCell[]
  gems: RobotCell[]
  loopEnabled: boolean
  maxTokens: number
  maxRepeat: number
  loopBodyMax: number
  optimalTokens: number
  referenceProgram: RobotProgram
}

export type RobotFrameEvent =
  | 'move'
  | 'turn_left'
  | 'turn_right'
  | 'collect'
  | 'hit_wall'
  | 'out_of_bounds'
  | 'goal'

export type RobotRunReason = 'goal' | 'hit_wall' | 'out_of_bounds' | 'incomplete' | 'max_ops'

export interface RobotRunFrame {
  opIndex: number
  tokenIndex: number
  bodyTokenIndex: number
  row: number
  col: number
  dir: RobotDirection
  gemsCollected: number
  event: RobotFrameEvent
}

export interface RobotRunResult {
  success: boolean
  reason: RobotRunReason
  frames: RobotRunFrame[]
  gemsCollected: number
  gemsTotal: number
  opsExecuted: number
  finalRow: number
  finalCol: number
  finalDir: RobotDirection
}

export const ROBOT_MAX_OPS: number = 200

/** 一条简单指令 = 1 token；循环块 = 1（块头）+ 循环体内每条简单指令各 1 token。 */
export function tokenCount(program: RobotProgram): number {
  let count: number = 0
  for (let i = 0; i < program.length; i++) {
    const token: RobotToken = program[i]
    if (token.type === 'repeat') {
      const node: RobotRepeatNode = token as RobotRepeatNode
      count += 1 + node.body.length
    } else {
      count += 1
    }
  }
  return count
}

/** 展开循环为原始操作序列（不截断；runProgram 自行限制 200 操作上限）。 */
export function expandProgram(program: RobotProgram): RobotSimpleOp[] {
  const ops: RobotSimpleOp[] = []
  for (let i = 0; i < program.length; i++) {
    const token: RobotToken = program[i]
    if (token.type === 'repeat') {
      const node: RobotRepeatNode = token as RobotRepeatNode
      for (let c = 0; c < node.count; c++) {
        for (let b = 0; b < node.body.length; b++) {
          ops.push(node.body[b])
        }
      }
    } else {
      const simple: RobotSimpleToken = token as RobotSimpleToken
      ops.push(simple.type)
    }
  }
  return ops
}

function isWallAt(level: RobotCoderLevel, row: number, col: number): boolean {
  for (let i = 0; i < level.walls.length; i++) {
    if (level.walls[i].row === row && level.walls[i].col === col) {
      return true
    }
  }
  return false
}

function turnDirection(dir: RobotDirection, turnRight: boolean): RobotDirection {
  if (turnRight) {
    if (dir === 'N') {
      return 'E'
    }
    if (dir === 'E') {
      return 'S'
    }
    if (dir === 'S') {
      return 'W'
    }
    return 'N'
  }
  if (dir === 'N') {
    return 'W'
  }
  if (dir === 'W') {
    return 'S'
  }
  if (dir === 'S') {
    return 'E'
  }
  return 'N'
}

function forwardStep(dir: RobotDirection): RobotCell {
  if (dir === 'N') {
    return { row: -1, col: 0 }
  }
  if (dir === 'E') {
    return { row: 0, col: 1 }
  }
  if (dir === 'S') {
    return { row: 1, col: 0 }
  }
  return { row: 0, col: -1 }
}

/** 运行程序：逐原始操作生成 trace 帧，成功即时返回。 */
export function runProgram(level: RobotCoderLevel, program: RobotProgram): RobotRunResult {
  const frames: RobotRunFrame[] = []
  const gemsTotal: number = level.gems.length
  const gemTaken: boolean[] = []
  for (let i = 0; i < gemsTotal; i++) {
    gemTaken.push(false)
  }

  let row: number = level.start.row
  let col: number = level.start.col
  let dir: RobotDirection = level.facing
  let gemsCollected: number = 0
  let opIndex: number = 0
  let success: boolean = false
  let stopped: boolean = false
  let stopReason: RobotRunReason = 'incomplete'

  const executeOp = (op: RobotSimpleOp, tokenIndex: number, bodyTokenIndex: number): void => {
    let event: RobotFrameEvent
    if (op === 'left') {
      dir = turnDirection(dir, false)
      event = 'turn_left'
    } else if (op === 'right') {
      dir = turnDirection(dir, true)
      event = 'turn_right'
    } else {
      const delta: RobotCell = forwardStep(dir)
      const nextRow: number = row + delta.row
      const nextCol: number = col + delta.col
      if (nextRow < 0 || nextRow >= level.rows || nextCol < 0 || nextCol >= level.cols) {
        event = 'out_of_bounds'
        frames.push({
          opIndex: opIndex,
          tokenIndex: tokenIndex,
          bodyTokenIndex: bodyTokenIndex,
          row: row,
          col: col,
          dir: dir,
          gemsCollected: gemsCollected,
          event: event
        })
        opIndex += 1
        stopReason = 'out_of_bounds'
        stopped = true
        return
      }
      if (isWallAt(level, nextRow, nextCol)) {
        event = 'hit_wall'
        frames.push({
          opIndex: opIndex,
          tokenIndex: tokenIndex,
          bodyTokenIndex: bodyTokenIndex,
          row: row,
          col: col,
          dir: dir,
          gemsCollected: gemsCollected,
          event: event
        })
        opIndex += 1
        stopReason = 'hit_wall'
        stopped = true
        return
      }
      row = nextRow
      col = nextCol
      let collectedNow: boolean = false
      for (let gi = 0; gi < gemsTotal; gi++) {
        if (!gemTaken[gi] && level.gems[gi].row === row && level.gems[gi].col === col) {
          gemTaken[gi] = true
          gemsCollected += 1
          collectedNow = true
        }
      }
      event = collectedNow ? 'collect' : 'move'
      if (row === level.goal.row && col === level.goal.col && gemsCollected === gemsTotal) {
        event = 'goal'
        success = true
        stopReason = 'goal'
      }
    }
    frames.push({
      opIndex: opIndex,
      tokenIndex: tokenIndex,
      bodyTokenIndex: bodyTokenIndex,
      row: row,
      col: col,
      dir: dir,
      gemsCollected: gemsCollected,
      event: event
    })
    opIndex += 1
    if (success) {
      stopped = true
    }
  }

  for (let ti = 0; ti < program.length && !stopped; ti++) {
    const token: RobotToken = program[ti]
    if (token.type === 'repeat') {
      const node: RobotRepeatNode = token as RobotRepeatNode
      for (let c = 0; c < node.count && !stopped; c++) {
        for (let b = 0; b < node.body.length && !stopped; b++) {
          if (opIndex >= ROBOT_MAX_OPS) {
            stopReason = 'max_ops'
            stopped = true
            break
          }
          executeOp(node.body[b], ti, b)
        }
      }
    } else {
      if (opIndex >= ROBOT_MAX_OPS) {
        stopReason = 'max_ops'
        stopped = true
        break
      }
      const simple: RobotSimpleToken = token as RobotSimpleToken
      executeOp(simple.type, ti, -1)
    }
  }

  return {
    success: success,
    reason: success ? 'goal' : stopReason,
    frames: frames,
    gemsCollected: gemsCollected,
    gemsTotal: gemsTotal,
    opsExecuted: opIndex,
    finalRow: row,
    finalCol: col,
    finalDir: dir
  }
}

/** 星级公式：见 spec §3.6。 */
export function computeRobotCoderStars(
  completed: boolean,
  runs: number,
  tokensUsed: number,
  optimalTokens: number
): number {
  if (!completed) {
    return 0
  }
  if (runs <= 1 && tokensUsed <= optimalTokens) {
    return 3
  }
  if (runs <= 2) {
    return 2
  }
  return 1
}
