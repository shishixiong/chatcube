/**
 * RobotCoderProgram 单元测试
 *
 * 覆盖追加/删除/循环次数调整、token 预算与循环体上限边界、只读入参不变性。
 */

import { describe, it, expect } from '@ohos/hypium'
import {
  RobotCoderLevel,
  RobotProgram,
  RobotRepeatNode,
  RobotToken,
  tokenCount
} from '../../../../main/ets/utils/RobotCoderEngine'
import {
  RobotProgramEditResult,
  RobotProgramTarget,
  RobotProgramTargetKind,
  appendLoop,
  appendSimpleOp,
  clearProgram,
  createLoopTarget,
  createMainTarget,
  removeLoop,
  removeLoopBodyOp,
  removeMainToken,
  setLoopRepeatCount
} from '../../../../main/ets/utils/RobotCoderProgram'

function makeLevel(loopEnabled: boolean = true, maxTokens: number = 6, maxRepeat: number = 5, loopBodyMax: number = 4): RobotCoderLevel {
  const program: RobotProgram = []
  return {
    id: 'test',
    difficulty: 3,
    index: 1,
    rows: 4,
    cols: 5,
    start: { row: 2, col: 0 },
    facing: 'E',
    goal: { row: 2, col: 4 },
    walls: [],
    gems: [],
    loopEnabled: loopEnabled,
    maxTokens: maxTokens,
    maxRepeat: maxRepeat,
    loopBodyMax: loopBodyMax,
    optimalTokens: 2,
    referenceProgram: program
  }
}

export default function RobotCoderProgramTest() {
  describe('RobotCoderProgram', () => {
    it('appendSimpleOp appends to main program', 0, () => {
      const level: RobotCoderLevel = makeLevel()
      let program: RobotProgram = clearProgram()
      const r1: RobotProgramEditResult = appendSimpleOp(program, createMainTarget(), 'forward', level)
      expect(r1.ok).assertTrue()
      program = r1.program
      const r2: RobotProgramEditResult = appendSimpleOp(program, createMainTarget(), 'left', level)
      expect(r2.ok).assertTrue()
      expect(tokenCount(r2.program)).assertEqual(2)
      expect(r2.program[0].type).assertEqual('forward')
      expect(r2.program[1].type).assertEqual('left')
    })

    it('appendLoop adds empty loop consuming one token', 0, () => {
      const level: RobotCoderLevel = makeLevel()
      const r: RobotProgramEditResult = appendLoop([], 3, level)
      expect(r.ok).assertTrue()
      expect(tokenCount(r.program)).assertEqual(1)
      const node: RobotRepeatNode = r.program[0] as RobotRepeatNode
      expect(node.type).assertEqual('repeat')
      expect(node.count).assertEqual(3)
      expect(node.body.length).assertEqual(0)
    })

    it('appendSimpleOp can target a loop body', 0, () => {
      const level: RobotCoderLevel = makeLevel()
      const withLoop: RobotProgramEditResult = appendLoop([], 3, level)
      const target: RobotProgramTarget = createLoopTarget(0)
      const r: RobotProgramEditResult = appendSimpleOp(withLoop.program, target, 'forward', level)
      expect(r.ok).assertTrue()
      expect(tokenCount(r.program)).assertEqual(2)
      const node: RobotRepeatNode = r.program[0] as RobotRepeatNode
      expect(node.body.length).assertEqual(1)
      expect(node.body[0]).assertEqual('forward')
    })

    it('appendSimpleOp rejects loop when loopEnabled is false', 0, () => {
      const level: RobotCoderLevel = makeLevel(false)
      const r: RobotProgramEditResult = appendLoop([], 2, level)
      expect(r.ok).assertFalse()
      expect(r.error).assertEqual('loop_disabled')
      expect(r.program.length).assertEqual(0)
    })

    it('appendLoop validates repeat count bounds and budget', 0, () => {
      const level: RobotCoderLevel = makeLevel(true, 6, 5, 4)
      expect(appendLoop([], 1, level).error).assertEqual('invalid_count')
      expect(appendLoop([], 6, level).error).assertEqual('invalid_count')
      expect(appendLoop([], 2, level).ok).assertTrue()
      expect(appendLoop([], 5, level).ok).assertTrue()
    })

    it('appendSimpleOp enforces exact maxTokens boundary', 0, () => {
      const level: RobotCoderLevel = makeLevel(true, 6, 5, 4)
      let program: RobotProgram = []
      for (let i = 0; i < 6; i++) {
        const r: RobotProgramEditResult = appendSimpleOp(program, createMainTarget(), 'forward', level)
        expect(r.ok).assertTrue()
        program = r.program
      }
      expect(tokenCount(program)).assertEqual(6)
      const extra: RobotProgramEditResult = appendSimpleOp(program, createMainTarget(), 'forward', level)
      expect(extra.ok).assertFalse()
      expect(extra.error).assertEqual('budget_exhausted')
      expect(tokenCount(extra.program)).assertEqual(6)
      expect(extra.program.length).assertEqual(6)
    })

    it('appendSimpleOp rejects loop body over loopBodyMax', 0, () => {
      const level: RobotCoderLevel = makeLevel(true, 6, 5, 4)
      const withLoop: RobotProgramEditResult = appendLoop([], 3, level)
      let program: RobotProgram = withLoop.program
      const target: RobotProgramTarget = createLoopTarget(0)
      for (let i = 0; i < 4; i++) {
        const r: RobotProgramEditResult = appendSimpleOp(program, target, 'forward', level)
        expect(r.ok).assertTrue()
        program = r.program
      }
      const fifth: RobotProgramEditResult = appendSimpleOp(program, target, 'forward', level)
      expect(fifth.ok).assertFalse()
      expect(fifth.error).assertEqual('loop_body_full')
      const node: RobotRepeatNode = program[0] as RobotRepeatNode
      expect(node.body.length).assertEqual(4)
    })

    it('appendSimpleOp rejects invalid targets', 0, () => {
      const level: RobotCoderLevel = makeLevel()
      const badKind: RobotProgramTargetKind = 'bogus' as RobotProgramTargetKind
      const badTarget: RobotProgramTarget = { kind: badKind, loopIndex: -1 }
      const r1: RobotProgramEditResult = appendSimpleOp([], badTarget, 'forward', level)
      expect(r1.ok).assertFalse()
      expect(r1.error).assertEqual('invalid_target')
      const r2: RobotProgramEditResult = appendSimpleOp([], createLoopTarget(3), 'forward', level)
      expect(r2.ok).assertFalse()
      expect(r2.error).assertEqual('invalid_loop_index')
    })

    it('setLoopRepeatCount accepts bounds and rejects out-of-range', 0, () => {
      const level: RobotCoderLevel = makeLevel(true, 6, 5, 4)
      const withLoop: RobotProgramEditResult = appendLoop([], 3, level)
      const okMin: RobotProgramEditResult = setLoopRepeatCount(withLoop.program, 0, 2, level)
      expect(okMin.ok).assertTrue()
      const nodeMin: RobotRepeatNode = okMin.program[0] as RobotRepeatNode
      expect(nodeMin.count).assertEqual(2)
      const okMax: RobotProgramEditResult = setLoopRepeatCount(withLoop.program, 0, 5, level)
      expect(okMax.ok).assertTrue()
      expect((okMax.program[0] as RobotRepeatNode).count).assertEqual(5)
      const low: RobotProgramEditResult = setLoopRepeatCount(withLoop.program, 0, 1, level)
      expect(low.ok).assertFalse()
      expect(low.error).assertEqual('invalid_count')
      const high: RobotProgramEditResult = setLoopRepeatCount(withLoop.program, 0, 6, level)
      expect(high.ok).assertFalse()
      expect(high.error).assertEqual('invalid_count')
    })

    it('removeMainToken and removeLoopBodyOp remove tokens', 0, () => {
      const main: RobotProgram = [
        { type: 'forward' },
        { type: 'left' },
        { type: 'right' }
      ]
      const r1: RobotProgramEditResult = removeMainToken(main, 1)
      expect(r1.ok).assertTrue()
      expect(r1.program.length).assertEqual(2)
      expect(r1.program[0].type).assertEqual('forward')
      expect(r1.program[1].type).assertEqual('right')
      const bad: RobotProgramEditResult = removeMainToken(main, 5)
      expect(bad.ok).assertFalse()
      expect(bad.error).assertEqual('invalid_token_index')

      const loop: RobotProgram = [
        { type: 'repeat', count: 3, body: ['forward', 'left'] }
      ]
      const r2: RobotProgramEditResult = removeLoopBodyOp(loop, 0, 0)
      expect(r2.ok).assertTrue()
      const node: RobotRepeatNode = r2.program[0] as RobotRepeatNode
      expect(node.body.length).assertEqual(1)
      expect(node.body[0]).assertEqual('left')
      const badBody: RobotProgramEditResult = removeLoopBodyOp(loop, 0, 9)
      expect(badBody.ok).assertFalse()
      expect(badBody.error).assertEqual('invalid_token_index')
    })

    it('removeLoop removes the whole repeat block', 0, () => {
      const loop: RobotProgram = [
        { type: 'forward' },
        { type: 'repeat', count: 2, body: ['forward'] }
      ]
      const r: RobotProgramEditResult = removeLoop(loop, 1)
      expect(r.ok).assertTrue()
      expect(r.program.length).assertEqual(1)
      expect(r.program[0].type).assertEqual('forward')
      const bad: RobotProgramEditResult = removeLoop(loop, 0)
      expect(bad.ok).assertFalse()
      expect(bad.error).assertEqual('invalid_loop_index')
    })

    it('clearProgram returns empty and edits never mutate input', 0, () => {
      expect(clearProgram().length).assertEqual(0)
      const level: RobotCoderLevel = makeLevel(true, 6, 5, 4)
      const original: RobotProgram = [
        { type: 'repeat', count: 2, body: ['forward'] }
      ]
      const before: string = JSON.stringify(original)
      appendSimpleOp(original, createLoopTarget(0), 'left', level)
      appendLoop(original, 3, level)
      removeMainToken(original, 0)
      removeLoopBodyOp(original, 0, 0)
      removeLoop(original, 0)
      setLoopRepeatCount(original, 0, 4, level)
      expect(JSON.stringify(original)).assertEqual(before)
      const originalTokens: RobotToken = original[0]
      expect(originalTokens.type).assertEqual('repeat')
      expect(tokenCount(original)).assertEqual(2)
    })
  })
}
