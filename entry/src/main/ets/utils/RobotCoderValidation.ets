/**
 * RobotCoderValidation - tool 参数预校验 + 关卡结构校验（纯函数，可单测）
 */

import {
  RobotCell,
  RobotCoderLevel,
  RobotProgram,
  RobotRepeatNode,
  RobotRunResult,
  RobotToken,
  runProgram,
  tokenCount
} from './RobotCoderEngine'
import {
  RobotCoderThemeId,
  isRobotCoderThemeId,
  resolveRobotCoderTheme
} from './RobotCoderThemes'

export interface RobotCoderArgsValidation {
  ok: boolean
  difficulty: number
  theme: RobotCoderThemeId
  error: string
}

export interface RobotCoderLevelValidation {
  ok: boolean
  error: string
}

function clampDifficulty(value: number): number {
  const floored: number = Math.floor(value)
  if (floored < 1) {
    return 1
  }
  if (floored > 4) {
    return 4
  }
  return floored
}

export function validateRobotCoderArgs(rawArgs: string): RobotCoderArgsValidation {
  if (rawArgs === undefined || rawArgs === null || rawArgs.trim() === '') {
    const bad: RobotCoderArgsValidation = {
      ok: false,
      difficulty: 1,
      theme: 'space',
      error: 'invalid_args_json'
    }
    return bad
  }
  let parsed: Record<string, Object>
  try {
    const value: Object = JSON.parse(rawArgs) as Object
    if (value === null || value === undefined || typeof value !== 'object') {
      const bad: RobotCoderArgsValidation = {
        ok: false,
        difficulty: 1,
        theme: 'space',
        error: 'invalid_args_json'
      }
      return bad
    }
    parsed = value as Record<string, Object>
  } catch (_error) {
    const bad: RobotCoderArgsValidation = {
      ok: false,
      difficulty: 1,
      theme: 'space',
      error: 'invalid_args_json'
    }
    return bad
  }

  let difficulty: number = 1
  const rawDifficulty: Object | undefined = parsed['difficulty']
  if (typeof rawDifficulty === 'number') {
    difficulty = clampDifficulty(rawDifficulty as number)
  }

  let theme: RobotCoderThemeId = 'space'
  const rawTheme: Object | undefined = parsed['theme']
  if (typeof rawTheme === 'string' && isRobotCoderThemeId(rawTheme as string)) {
    theme = resolveRobotCoderTheme(rawTheme as string).id
  }

  const result: RobotCoderArgsValidation = {
    ok: true,
    difficulty: difficulty,
    theme: theme,
    error: ''
  }
  return result
}

function cellInBounds(level: RobotCoderLevel, cell: RobotCell): boolean {
  return cell.row >= 0 && cell.row < level.rows && cell.col >= 0 && cell.col < level.cols
}

function sameCell(a: RobotCell, b: RobotCell): boolean {
  return a.row === b.row && a.col === b.col
}

function hasDuplicateCells(cells: RobotCell[]): boolean {
  for (let i = 0; i < cells.length; i++) {
    for (let j = i + 1; j < cells.length; j++) {
      if (sameCell(cells[i], cells[j])) {
        return true
      }
    }
  }
  return false
}

function containsCell(cells: RobotCell[], target: RobotCell): boolean {
  for (let i = 0; i < cells.length; i++) {
    if (sameCell(cells[i], target)) {
      return true
    }
  }
  return false
}

function failLevel(error: string): RobotCoderLevelValidation {
  const result: RobotCoderLevelValidation = { ok: false, error: error }
  return result
}

export function validateRobotCoderLevel(level: RobotCoderLevel): RobotCoderLevelValidation {
  if (level.rows < 3 || level.rows > 6 || level.cols < 3 || level.cols > 6) {
    return failLevel('invalid_grid_size')
  }
  if (!cellInBounds(level, level.start) || !cellInBounds(level, level.goal)) {
    return failLevel('cell_out_of_bounds')
  }
  if (sameCell(level.start, level.goal)) {
    return failLevel('start_equals_goal')
  }
  for (let i = 0; i < level.walls.length; i++) {
    if (!cellInBounds(level, level.walls[i])) {
      return failLevel('wall_out_of_bounds')
    }
  }
  if (hasDuplicateCells(level.walls)) {
    return failLevel('duplicate_wall')
  }
  if (containsCell(level.walls, level.start) || containsCell(level.walls, level.goal)) {
    return failLevel('start_or_goal_on_wall')
  }
  for (let i = 0; i < level.gems.length; i++) {
    if (!cellInBounds(level, level.gems[i])) {
      return failLevel('gem_out_of_bounds')
    }
  }
  if (hasDuplicateCells(level.gems)) {
    return failLevel('duplicate_gem')
  }
  for (let i = 0; i < level.gems.length; i++) {
    if (sameCell(level.gems[i], level.start) || sameCell(level.gems[i], level.goal)) {
      return failLevel('gem_on_start_or_goal')
    }
  }
  if (level.maxTokens > 8 || level.maxTokens < 1) {
    return failLevel('invalid_max_tokens')
  }
  if (level.optimalTokens < 1 || level.optimalTokens > 6 || level.optimalTokens > level.maxTokens) {
    return failLevel('invalid_optimal_tokens')
  }
  if (level.loopEnabled) {
    if (level.maxRepeat < 2 || level.maxRepeat > 5) {
      return failLevel('invalid_max_repeat')
    }
    if (level.loopBodyMax < 1 || level.loopBodyMax > 4) {
      return failLevel('invalid_loop_body_max')
    }
  }

  const reference: RobotProgram = level.referenceProgram
  if (reference === undefined || reference === null) {
    return failLevel('missing_reference')
  }
  for (let i = 0; i < reference.length; i++) {
    const token: RobotToken = reference[i]
    if (token.type === 'repeat') {
      if (!level.loopEnabled) {
        return failLevel('repeat_not_allowed')
      }
      const node: RobotRepeatNode = token as RobotRepeatNode
      if (node.count < 2 || node.count > level.maxRepeat) {
        return failLevel('reference_repeat_count_invalid')
      }
      if (node.body.length > level.loopBodyMax) {
        return failLevel('reference_loop_body_too_long')
      }
    }
  }
  if (tokenCount(reference) !== level.optimalTokens) {
    return failLevel('optimal_tokens_mismatch')
  }
  const run: RobotRunResult = runProgram(level, reference)
  if (!run.success) {
    return failLevel('reference_not_solved')
  }

  const ok: RobotCoderLevelValidation = { ok: true, error: '' }
  return ok
}
