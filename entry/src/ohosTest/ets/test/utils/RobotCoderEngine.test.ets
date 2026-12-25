/**
 * RobotCoderEngine 单元测试
 *
 * 覆盖 tokenCount、expandProgram、runProgram 的成功/失败/未完成/trace 帧粒度/循环映射/200 操作上限
 * 与星级公式 computeRobotCoderStars。
 */

import { describe, it, expect } from '@ohos/hypium'
import {
  RobotCell,
  RobotCoderLevel,
  RobotDirection,
  RobotProgram,
  RobotRunResult,
  RobotSimpleOp,
  computeRobotCoderStars,
  expandProgram,
  runProgram,
  tokenCount
} from '../../../../main/ets/utils/RobotCoderEngine'

function makeLevel(
  goalRow: number,
  goalCol: number,
  walls: RobotCell[] = [],
  gems: RobotCell[] = [],
  facing: RobotDirection = 'E',
  startRow: number = 2,
  startCol: number = 0
): RobotCoderLevel {
  const start: RobotCell = { row: startRow, col: startCol }
  const goal: RobotCell = { row: goalRow, col: goalCol }
  const reference: RobotProgram = []
  return {
    id: 'test',
    difficulty: 1,
    index: 1,
    rows: 3,
    cols: 3,
    start: start,
    facing: facing,
    goal: goal,
    walls: walls,
    gems: gems,
    loopEnabled: true,
    maxTokens: 6,
    maxRepeat: 5,
    loopBodyMax: 4,
    optimalTokens: 2,
    referenceProgram: reference
  }
}

export default function RobotCoderEngineTest() {
  describe('RobotCoderEngine', () => {
    it('tokenCount counts simple tokens and repeat block plus body', 0, () => {
      const program: RobotProgram = [
        { type: 'forward' },
        { type: 'repeat', count: 5, body: ['forward'] }
      ]
      expect(tokenCount(program)).assertEqual(3)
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
      for (let i = 0; i < 5; i++) {
        program.push({ type: 'forward' })
      }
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
      const program: RobotProgram = [{ type: 'repeat', count: 5, body: ['left'] }]
      const ok: RobotRunResult = runProgram(level, program)
      expect(ok.success).assertFalse()
      expect(ok.reason).assertEqual('incomplete')
      const big: RobotProgram = []
      for (let i = 0; i < 10; i++) {
        big.push({ type: 'repeat', count: 5, body: ['left', 'left', 'left', 'right'] })
      }
      big.push({ type: 'left' })
      const capped: RobotRunResult = runProgram(level, big)
      expect(capped.reason).assertEqual('max_ops')
      expect(capped.opsExecuted).assertEqual(200)
    })

    it('runProgram stops mid-repeat at goal even if next op would hit wall', 0, () => {
      const level: RobotCoderLevel = makeLevel(2, 1, [{ row: 2, col: 2 }])
      const program: RobotProgram = [{ type: 'repeat', count: 3, body: ['forward'] }]
      const result: RobotRunResult = runProgram(level, program)
      expect(result.success).assertTrue()
      expect(result.reason).assertEqual('goal')
      expect(result.opsExecuted).assertEqual(1)
      expect(result.frames.length).assertEqual(1)
      expect(result.frames[0].event).assertEqual('goal')
      expect(result.finalRow).assertEqual(2)
      expect(result.finalCol).assertEqual(1)
    })

    it('computeRobotCoderStars follows the spec table', 0, () => {
      expect(computeRobotCoderStars(false, 1, 2, 2)).assertEqual(0)
      expect(computeRobotCoderStars(true, 1, 2, 2)).assertEqual(3)
      expect(computeRobotCoderStars(true, 1, 3, 2)).assertEqual(2)
      expect(computeRobotCoderStars(true, 2, 2, 2)).assertEqual(2)
      expect(computeRobotCoderStars(true, 3, 2, 2)).assertEqual(1)
    })
  })
}
