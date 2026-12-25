/**
 * RobotCoderLevels - 32 个内置关卡（4 档难度 × 8 关）
 *
 * 关卡约束与最优性由 RobotCoderLevels.test.ets 离线穷举验证：
 * - 参考解可通关且 token 数 === optimalTokens <= 6；
 * - 不存在 token 更少的解；
 * - 难度 4 每关必须用循环（只用简单指令且 token <= maxTokens 无解）。
 */

import {
  RobotCell,
  RobotCoderLevel,
  RobotDirection,
  RobotProgram,
  RobotRepeatNode,
  RobotSimpleOp,
  RobotSimpleToken,
  RobotToken
} from './RobotCoderEngine'

export const ROBOT_CODER_LEVELS_PER_TIER: number = 8

function cell(row: number, col: number): RobotCell {
  const c: RobotCell = { row: row, col: col }
  return c
}

function simple(op: RobotSimpleOp): RobotSimpleToken {
  const token: RobotSimpleToken = { type: op }
  return token
}

function rep(count: number, body: RobotSimpleOp[]): RobotRepeatNode {
  const node: RobotRepeatNode = { type: 'repeat', count: count, body: body }
  return node
}

function program(tokens: RobotToken[]): RobotProgram {
  return tokens
}

function makeLevel(
  id: string,
  difficulty: number,
  index: number,
  rows: number,
  cols: number,
  start: RobotCell,
  facing: RobotDirection,
  goal: RobotCell,
  walls: RobotCell[],
  gems: RobotCell[],
  loopEnabled: boolean,
  maxTokens: number,
  maxRepeat: number,
  loopBodyMax: number,
  optimalTokens: number,
  referenceProgram: RobotProgram
): RobotCoderLevel {
  const level: RobotCoderLevel = {
    id: id,
    difficulty: difficulty,
    index: index,
    rows: rows,
    cols: cols,
    start: start,
    facing: facing,
    goal: goal,
    walls: walls,
    gems: gems,
    loopEnabled: loopEnabled,
    maxTokens: maxTokens,
    maxRepeat: maxRepeat,
    loopBodyMax: loopBodyMax,
    optimalTokens: optimalTokens,
    referenceProgram: referenceProgram
  }
  return level
}

export const ROBOT_CODER_LEVELS: RobotCoderLevel[] = [
  // ================= 难度 1：小小机器人（3×3~3×4，无循环，maxTokens=6） =================
  makeLevel(
    'rc_1_1', 1, 1, 3, 3,
    cell(2, 0), 'E', cell(2, 2), [], [],
    false, 6, 5, 4, 2,
    program([simple('forward'), simple('forward')])
  ),
  makeLevel(
    'rc_1_2', 1, 2, 3, 3,
    cell(2, 0), 'N', cell(0, 2), [], [],
    false, 6, 5, 4, 5,
    program([simple('forward'), simple('forward'), simple('right'), simple('forward'), simple('forward')])
  ),
  makeLevel(
    'rc_1_3', 1, 3, 3, 3,
    cell(2, 0), 'E', cell(0, 2), [], [],
    false, 6, 5, 4, 5,
    program([simple('forward'), simple('forward'), simple('left'), simple('forward'), simple('forward')])
  ),
  makeLevel(
    'rc_1_4', 1, 4, 3, 3,
    cell(0, 0), 'E', cell(1, 2), [cell(0, 1)], [],
    false, 6, 5, 4, 5,
    program([simple('right'), simple('forward'), simple('left'), simple('forward'), simple('forward')])
  ),
  makeLevel(
    'rc_1_5', 1, 5, 3, 4,
    cell(2, 0), 'E', cell(0, 1), [cell(2, 1)], [],
    false, 6, 5, 4, 5,
    program([simple('left'), simple('forward'), simple('forward'), simple('right'), simple('forward')])
  ),
  makeLevel(
    'rc_1_6', 1, 6, 3, 3,
    cell(2, 0), 'E', cell(1, 2), [], [cell(2, 1)],
    false, 6, 5, 4, 4,
    program([simple('forward'), simple('forward'), simple('left'), simple('forward')])
  ),
  makeLevel(
    'rc_1_7', 1, 7, 3, 4,
    cell(2, 0), 'E', cell(0, 2), [cell(2, 1)], [],
    false, 6, 5, 4, 6,
    program([
      simple('left'), simple('forward'), simple('forward'),
      simple('right'), simple('forward'), simple('forward')
    ])
  ),
  makeLevel(
    'rc_1_8', 1, 8, 3, 3,
    cell(0, 0), 'S', cell(2, 1), [], [cell(1, 0)],
    false, 6, 5, 4, 4,
    program([simple('forward'), simple('forward'), simple('left'), simple('forward')])
  ),

  // ================= 难度 2：绕过障碍（4×4~4×5，无循环，maxTokens=8） =================
  makeLevel(
    'rc_2_1', 2, 1, 4, 4,
    cell(0, 0), 'E', cell(2, 2), [cell(0, 1), cell(1, 1), cell(3, 3)], [],
    false, 8, 5, 4, 6,
    program([
      simple('right'), simple('forward'), simple('forward'),
      simple('left'), simple('forward'), simple('forward')
    ])
  ),
  makeLevel(
    'rc_2_2', 2, 2, 4, 4,
    cell(3, 0), 'E', cell(1, 2), [cell(0, 3), cell(2, 3), cell(3, 3)], [cell(3, 1)],
    false, 8, 5, 4, 5,
    program([simple('forward'), simple('forward'), simple('left'), simple('forward'), simple('forward')])
  ),
  makeLevel(
    'rc_2_3', 2, 3, 4, 4,
    cell(3, 0), 'E', cell(1, 2), [cell(0, 3), cell(2, 2), cell(3, 2)], [cell(3, 1), cell(1, 1)],
    false, 8, 5, 4, 6,
    program([
      simple('forward'), simple('left'), simple('forward'),
      simple('forward'), simple('right'), simple('forward')
    ])
  ),
  makeLevel(
    'rc_2_4', 2, 4, 4, 4,
    cell(2, 0), 'E', cell(0, 2), [cell(1, 2), cell(2, 2), cell(3, 1)], [cell(2, 1), cell(0, 1)],
    false, 8, 5, 4, 6,
    program([
      simple('forward'), simple('left'), simple('forward'),
      simple('forward'), simple('right'), simple('forward')
    ])
  ),
  makeLevel(
    'rc_2_5', 2, 5, 4, 5,
    cell(3, 0), 'E', cell(3, 4), [cell(0, 4), cell(1, 4), cell(2, 4)], [],
    false, 8, 5, 4, 4,
    program([simple('forward'), simple('forward'), simple('forward'), simple('forward')])
  ),
  makeLevel(
    'rc_2_6', 2, 6, 4, 5,
    cell(0, 0), 'S', cell(2, 2), [cell(0, 1), cell(1, 1), cell(3, 3)], [],
    false, 8, 5, 4, 5,
    program([simple('forward'), simple('forward'), simple('left'), simple('forward'), simple('forward')])
  ),
  makeLevel(
    'rc_2_7', 2, 7, 4, 5,
    cell(0, 2), 'S', cell(2, 0), [cell(0, 1), cell(1, 1), cell(3, 4)], [cell(2, 2)],
    false, 8, 5, 4, 5,
    program([simple('forward'), simple('forward'), simple('right'), simple('forward'), simple('forward')])
  ),
  makeLevel(
    'rc_2_8', 2, 8, 4, 5,
    cell(3, 0), 'E', cell(0, 2), [cell(1, 1), cell(2, 4), cell(3, 4)], [cell(3, 2), cell(1, 2)],
    false, 8, 5, 4, 6,
    program([
      simple('forward'), simple('forward'), simple('left'),
      simple('forward'), simple('forward'), simple('forward')
    ])
  ),

  // ================= 难度 3：学会重复（4×5~5×5，会计数循环，maxTokens=8） =================
  makeLevel(
    'rc_3_1', 3, 1, 4, 5,
    cell(2, 0), 'E', cell(2, 4), [], [cell(2, 2)],
    true, 8, 5, 4, 2,
    program([rep(4, ['forward'])])
  ),
  makeLevel(
    'rc_3_2', 3, 2, 5, 5,
    cell(0, 0), 'E', cell(3, 3), [cell(0, 4), cell(4, 0), cell(4, 4)], [cell(1, 1), cell(2, 2)],
    true, 8, 5, 4, 5,
    program([rep(3, ['forward', 'right', 'forward', 'left'])])
  ),
  makeLevel(
    'rc_3_3', 3, 3, 5, 5,
    cell(0, 0), 'E', cell(3, 3), [cell(1, 1), cell(4, 0), cell(4, 4)], [cell(0, 2), cell(2, 3)],
    true, 8, 5, 4, 5,
    program([rep(3, ['forward']), simple('right'), rep(3, ['forward'])])
  ),
  makeLevel(
    'rc_3_4', 3, 4, 5, 5,
    cell(0, 0), 'E', cell(4, 4), [cell(0, 4), cell(4, 0), cell(4, 1)], [cell(1, 1), cell(2, 2), cell(3, 3)],
    true, 8, 5, 4, 5,
    program([rep(4, ['forward', 'right', 'forward', 'left'])])
  ),
  makeLevel(
    'rc_3_5', 3, 5, 4, 5,
    cell(1, 4), 'W', cell(1, 0), [cell(0, 2), cell(2, 2), cell(3, 2)], [cell(1, 2)],
    true, 8, 5, 4, 2,
    program([rep(4, ['forward'])])
  ),
  makeLevel(
    'rc_3_6', 3, 6, 5, 5,
    cell(0, 0), 'E', cell(2, 2), [cell(0, 2), cell(2, 0), cell(4, 4)], [cell(1, 1)],
    true, 8, 5, 4, 5,
    program([rep(2, ['forward', 'right', 'forward', 'left'])])
  ),
  makeLevel(
    'rc_3_7', 3, 7, 4, 5,
    cell(0, 0), 'E', cell(3, 2), [cell(1, 0), cell(2, 4), cell(3, 4)], [cell(0, 1), cell(2, 2)],
    true, 8, 5, 4, 5,
    program([rep(2, ['forward']), simple('right'), rep(3, ['forward'])])
  ),
  makeLevel(
    'rc_3_8', 3, 8, 5, 5,
    cell(0, 0), 'E', cell(4, 4), [cell(1, 3), cell(2, 2), cell(3, 1)], [cell(0, 2)],
    true, 8, 5, 4, 5,
    program([rep(4, ['forward']), simple('right'), rep(4, ['forward'])])
  ),

  // ================= 难度 4：小小工程师（5×5~6×6，必须用循环，maxTokens=8） =================
  makeLevel(
    'rc_4_1', 4, 1, 5, 5,
    cell(0, 0), 'E', cell(4, 4), [cell(3, 0), cell(3, 1), cell(3, 2)], [cell(0, 2), cell(2, 4)],
    true, 8, 5, 4, 5,
    program([rep(4, ['forward']), simple('right'), rep(4, ['forward'])])
  ),
  makeLevel(
    'rc_4_2', 4, 2, 5, 5,
    cell(4, 0), 'E', cell(0, 4), [cell(0, 0), cell(1, 0), cell(2, 0)], [cell(4, 2), cell(2, 4)],
    true, 8, 5, 4, 5,
    program([rep(4, ['forward']), simple('left'), rep(4, ['forward'])])
  ),
  makeLevel(
    'rc_4_3', 4, 3, 6, 6,
    cell(0, 0), 'E', cell(5, 5), [cell(1, 4), cell(2, 2), cell(3, 3), cell(4, 0)], [cell(0, 3), cell(4, 5)],
    true, 8, 5, 4, 5,
    program([rep(5, ['forward']), simple('right'), rep(5, ['forward'])])
  ),
  makeLevel(
    'rc_4_4', 4, 4, 6, 6,
    cell(0, 0), 'S', cell(5, 5), [cell(1, 1), cell(2, 2), cell(3, 3), cell(4, 4)], [cell(3, 0), cell(5, 2)],
    true, 8, 5, 4, 5,
    program([rep(5, ['forward']), simple('left'), rep(5, ['forward'])])
  ),
  makeLevel(
    'rc_4_5', 4, 5, 5, 5,
    cell(0, 0), 'E', cell(4, 4), [cell(0, 4), cell(1, 0), cell(4, 0), cell(4, 1)], [cell(1, 1), cell(2, 2), cell(3, 3)],
    true, 8, 5, 4, 5,
    program([rep(4, ['forward', 'right', 'forward', 'left'])])
  ),
  makeLevel(
    'rc_4_6', 4, 6, 6, 5,
    cell(0, 0), 'E', cell(5, 4), [cell(1, 0), cell(2, 1), cell(3, 2), cell(4, 3)], [cell(0, 2), cell(3, 4)],
    true, 8, 5, 4, 5,
    program([rep(4, ['forward']), simple('right'), rep(5, ['forward'])])
  ),
  makeLevel(
    'rc_4_7', 4, 7, 5, 6,
    cell(4, 0), 'E', cell(0, 5), [cell(0, 0), cell(1, 1), cell(2, 2), cell(3, 3)], [cell(4, 2), cell(2, 5)],
    true, 8, 5, 4, 5,
    program([rep(5, ['forward']), simple('left'), rep(4, ['forward'])])
  ),
  makeLevel(
    'rc_4_8', 4, 8, 6, 6,
    cell(0, 0), 'E', cell(5, 5), [cell(0, 5), cell(1, 4), cell(4, 1), cell(5, 0)], [cell(1, 1), cell(2, 2), cell(3, 3), cell(4, 4)],
    true, 8, 5, 4, 5,
    program([rep(5, ['forward', 'right', 'forward', 'left'])])
  )
]

export function levelsOfRobotDifficulty(difficulty: number): RobotCoderLevel[] {
  const result: RobotCoderLevel[] = []
  for (let i = 0; i < ROBOT_CODER_LEVELS.length; i++) {
    if (ROBOT_CODER_LEVELS[i].difficulty === difficulty) {
      result.push(ROBOT_CODER_LEVELS[i])
    }
  }
  return result
}

export function findRobotLevelById(levelId: string): RobotCoderLevel | null {
  for (let i = 0; i < ROBOT_CODER_LEVELS.length; i++) {
    if (ROBOT_CODER_LEVELS[i].id === levelId) {
      return ROBOT_CODER_LEVELS[i]
    }
  }
  return null
}
