/**
 * RobotCoderProgram - 程序编辑纯函数（无 ArkUI / @ohos 依赖，可单测）
 *
 * 所有编辑函数都返回新程序，不修改入参。
 * 错误码：''（成功）/ invalid_target / invalid_loop_index / loop_disabled /
 * loop_body_full / budget_exhausted / invalid_count / invalid_token_index。
 */

import {
  RobotCoderLevel,
  RobotProgram,
  RobotRepeatNode,
  RobotSimpleOp,
  RobotSimpleToken,
  RobotToken,
  tokenCount
} from './RobotCoderEngine'

export type RobotProgramTargetKind = 'main' | 'loop'

export interface RobotProgramTarget {
  kind: RobotProgramTargetKind
  loopIndex: number
}

export interface RobotProgramEditResult {
  ok: boolean
  program: RobotProgram
  error: string
}

export function createMainTarget(): RobotProgramTarget {
  const target: RobotProgramTarget = { kind: 'main', loopIndex: -1 }
  return target
}

export function createLoopTarget(loopIndex: number): RobotProgramTarget {
  const target: RobotProgramTarget = { kind: 'loop', loopIndex: loopIndex }
  return target
}

function fail(program: RobotProgram, error: string): RobotProgramEditResult {
  const result: RobotProgramEditResult = { ok: false, program: program, error: error }
  return result
}

function succeed(program: RobotProgram): RobotProgramEditResult {
  const result: RobotProgramEditResult = { ok: true, program: program, error: '' }
  return result
}

function cloneToken(token: RobotToken): RobotToken {
  if (token.type === 'repeat') {
    const node: RobotRepeatNode = token as RobotRepeatNode
    const body: RobotSimpleOp[] = []
    for (let i = 0; i < node.body.length; i++) {
      body.push(node.body[i])
    }
    const copy: RobotRepeatNode = { type: 'repeat', count: node.count, body: body }
    return copy
  }
  const simple: RobotSimpleToken = token as RobotSimpleToken
  const copy: RobotSimpleToken = { type: simple.type }
  return copy
}

function cloneProgram(program: RobotProgram): RobotProgram {
  const copy: RobotProgram = []
  for (let i = 0; i < program.length; i++) {
    copy.push(cloneToken(program[i]))
  }
  return copy
}

function isRepeatAt(program: RobotProgram, index: number): boolean {
  if (index < 0 || index >= program.length) {
    return false
  }
  return program[index].type === 'repeat'
}

export function appendSimpleOp(
  program: RobotProgram,
  target: RobotProgramTarget,
  op: RobotSimpleOp,
  level: RobotCoderLevel
): RobotProgramEditResult {
  if (target.kind !== 'main' && target.kind !== 'loop') {
    return fail(program, 'invalid_target')
  }
  if (tokenCount(program) + 1 > level.maxTokens) {
    return fail(program, 'budget_exhausted')
  }
  const next: RobotProgram = cloneProgram(program)
  if (target.kind === 'main') {
    const token: RobotSimpleToken = { type: op }
    next.push(token)
    return succeed(next)
  }
  if (!isRepeatAt(program, target.loopIndex)) {
    return fail(program, 'invalid_loop_index')
  }
  const node: RobotRepeatNode = next[target.loopIndex] as RobotRepeatNode
  if (node.body.length >= level.loopBodyMax) {
    return fail(program, 'loop_body_full')
  }
  node.body.push(op)
  return succeed(next)
}

/** 只在主序列末尾追加一个空循环块（占 1 token）。 */
export function appendLoop(
  program: RobotProgram,
  count: number,
  level: RobotCoderLevel
): RobotProgramEditResult {
  if (!level.loopEnabled) {
    return fail(program, 'loop_disabled')
  }
  if (count < 2 || count > level.maxRepeat) {
    return fail(program, 'invalid_count')
  }
  if (tokenCount(program) + 1 > level.maxTokens) {
    return fail(program, 'budget_exhausted')
  }
  const next: RobotProgram = cloneProgram(program)
  const body: RobotSimpleOp[] = []
  const node: RobotRepeatNode = { type: 'repeat', count: count, body: body }
  next.push(node)
  return succeed(next)
}

export function removeMainToken(program: RobotProgram, index: number): RobotProgramEditResult {
  if (index < 0 || index >= program.length) {
    return fail(program, 'invalid_token_index')
  }
  const next: RobotProgram = []
  for (let i = 0; i < program.length; i++) {
    if (i === index) {
      continue
    }
    next.push(cloneToken(program[i]))
  }
  return succeed(next)
}

export function removeLoopBodyOp(
  program: RobotProgram,
  loopIndex: number,
  bodyIndex: number
): RobotProgramEditResult {
  if (!isRepeatAt(program, loopIndex)) {
    return fail(program, 'invalid_loop_index')
  }
  const node: RobotRepeatNode = program[loopIndex] as RobotRepeatNode
  if (bodyIndex < 0 || bodyIndex >= node.body.length) {
    return fail(program, 'invalid_token_index')
  }
  const next: RobotProgram = cloneProgram(program)
  const nextNode: RobotRepeatNode = next[loopIndex] as RobotRepeatNode
  const body: RobotSimpleOp[] = []
  for (let i = 0; i < nextNode.body.length; i++) {
    if (i === bodyIndex) {
      continue
    }
    body.push(nextNode.body[i])
  }
  nextNode.body = body
  return succeed(next)
}

export function removeLoop(program: RobotProgram, loopIndex: number): RobotProgramEditResult {
  if (!isRepeatAt(program, loopIndex)) {
    return fail(program, 'invalid_loop_index')
  }
  const next: RobotProgram = []
  for (let i = 0; i < program.length; i++) {
    if (i === loopIndex) {
      continue
    }
    next.push(cloneToken(program[i]))
  }
  return succeed(next)
}

export function setLoopRepeatCount(
  program: RobotProgram,
  loopIndex: number,
  count: number,
  level: RobotCoderLevel
): RobotProgramEditResult {
  if (!isRepeatAt(program, loopIndex)) {
    return fail(program, 'invalid_loop_index')
  }
  if (count < 2 || count > level.maxRepeat) {
    return fail(program, 'invalid_count')
  }
  const next: RobotProgram = cloneProgram(program)
  const node: RobotRepeatNode = next[loopIndex] as RobotRepeatNode
  node.count = count
  return succeed(next)
}

export function clearProgram(): RobotProgram {
  const program: RobotProgram = []
  return program
}
