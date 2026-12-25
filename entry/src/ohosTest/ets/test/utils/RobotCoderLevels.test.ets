/**
 * RobotCoderLevels 单元测试
 *
 * 验证 32 关结构、难度约束、参考解可通关、参考解与 optimalTokens 一致，
 * 并用穷举确认不存在更短程序（optimalTokens - 1 预算内无解）；
 * 难度 4 每关确认不存在只用简单指令且 token ≤ maxTokens 的解（必须用循环）。
 */

import { describe, it, expect } from '@ohos/hypium'
import {
  RobotCoderLevel,
  RobotProgram,
  RobotRepeatNode,
  RobotSimpleOp,
  RobotToken,
  runProgram,
  tokenCount
} from '../../../../main/ets/utils/RobotCoderEngine'
import { validateRobotCoderLevel } from '../../../../main/ets/utils/RobotCoderValidation'
import {
  ROBOT_CODER_LEVELS,
  ROBOT_CODER_LEVELS_PER_TIER,
  findRobotLevelById,
  levelsOfRobotDifficulty
} from '../../../../main/ets/utils/RobotCoderLevels'

interface SearchItem {
  token: RobotToken
  cost: number
}

function generateBodies(length: number, prefix: RobotSimpleOp[], out: RobotSimpleOp[][]): void {
  if (prefix.length === length) {
    const body: RobotSimpleOp[] = []
    for (let i = 0; i < prefix.length; i++) {
      body.push(prefix[i])
    }
    out.push(body)
    return
  }
  const ops: RobotSimpleOp[] = ['forward', 'left', 'right']
  for (let i = 0; i < ops.length; i++) {
    prefix.push(ops[i])
    generateBodies(length, prefix, out)
    prefix.pop()
  }
}

function buildItems(level: RobotCoderLevel, simpleOnly: boolean): SearchItem[] {
  const items: SearchItem[] = []
  const ops: RobotSimpleOp[] = ['forward', 'left', 'right']
  for (let i = 0; i < ops.length; i++) {
    const token: RobotToken = { type: ops[i] }
    const item: SearchItem = { token: token, cost: 1 }
    items.push(item)
  }
  if (simpleOnly || !level.loopEnabled) {
    return items
  }
  for (let bodyLen = 1; bodyLen <= level.loopBodyMax; bodyLen++) {
    const bodies: RobotSimpleOp[][] = []
    generateBodies(bodyLen, [], bodies)
    for (let bi = 0; bi < bodies.length; bi++) {
      for (let count = 2; count <= level.maxRepeat; count++) {
        const node: RobotRepeatNode = { type: 'repeat', count: count, body: bodies[bi] }
        const item: SearchItem = { token: node, cost: 1 + bodyLen }
        items.push(item)
      }
    }
  }
  return items
}

function searchPrograms(
  level: RobotCoderLevel,
  items: SearchItem[],
  budget: number,
  program: RobotProgram,
  cost: number
): boolean {
  for (let i = 0; i < items.length; i++) {
    const item: SearchItem = items[i]
    if (cost + item.cost > budget) {
      continue
    }
    program.push(item.token)
    if (runProgram(level, program).success) {
      program.pop()
      return true
    }
    if (searchPrograms(level, items, budget, program, cost + item.cost)) {
      program.pop()
      return true
    }
    program.pop()
  }
  return false
}

function existsSolutionWithin(level: RobotCoderLevel, budget: number, simpleOnly: boolean): boolean {
  if (budget <= 0) {
    return false
  }
  const items: SearchItem[] = buildItems(level, simpleOnly)
  const program: RobotProgram = []
  return searchPrograms(level, items, budget, program, 0)
}

function hasRepeat(program: RobotProgram): boolean {
  for (let i = 0; i < program.length; i++) {
    if (program[i].type === 'repeat') {
      return true
    }
  }
  return false
}

export default function RobotCoderLevelsTest() {
  describe('RobotCoderLevels', () => {
    it('ships 32 levels across 4 tiers of 8', 0, () => {
      expect(ROBOT_CODER_LEVELS.length).assertEqual(32)
      expect(ROBOT_CODER_LEVELS_PER_TIER).assertEqual(8)
      for (let d = 1; d <= 4; d++) {
        const tiers: RobotCoderLevel[] = levelsOfRobotDifficulty(d)
        expect(tiers.length).assertEqual(8)
        for (let i = 0; i < tiers.length; i++) {
          expect(tiers[i].difficulty).assertEqual(d)
          expect(tiers[i].index).assertEqual(i + 1)
          expect(tiers[i].id).assertEqual('rc_' + d.toString() + '_' + (i + 1).toString())
        }
      }
      expect(levelsOfRobotDifficulty(0).length).assertEqual(0)
      expect(levelsOfRobotDifficulty(5).length).assertEqual(0)
      const found: RobotCoderLevel | null = findRobotLevelById('rc_3_2')
      expect(found === null).assertFalse()
      expect((found as RobotCoderLevel).id).assertEqual('rc_3_2')
      expect(findRobotLevelById('rc_9_9') === null).assertTrue()
    })

    it('every level passes structural validation and tier ranges', 0, () => {
      for (let i = 0; i < ROBOT_CODER_LEVELS.length; i++) {
        const level: RobotCoderLevel = ROBOT_CODER_LEVELS[i]
        const validation = validateRobotCoderLevel(level)
        expect(validation.ok).assertTrue()
        const d: number = level.difficulty
        if (d === 1) {
          expect(level.rows).assertEqual(3)
          expect(level.cols === 3 || level.cols === 4).assertTrue()
          expect(level.walls.length >= 0 && level.walls.length <= 1).assertTrue()
          expect(level.gems.length <= 1).assertTrue()
          expect(level.loopEnabled).assertFalse()
          expect(level.maxTokens).assertEqual(6)
        } else if (d === 2) {
          expect(level.rows).assertEqual(4)
          expect(level.cols === 4 || level.cols === 5).assertTrue()
          expect(level.walls.length >= 1 && level.walls.length <= 3).assertTrue()
          expect(level.gems.length <= 2).assertTrue()
          expect(level.loopEnabled).assertFalse()
          expect(level.maxTokens).assertEqual(8)
        } else if (d === 3) {
          expect(level.rows >= 4 && level.rows <= 5).assertTrue()
          expect(level.cols >= 4 && level.cols <= 5).assertTrue()
          if (level.id === 'rc_3_1') {
            expect(level.walls.length).assertEqual(0)
          } else {
            expect(level.walls.length >= 1 && level.walls.length <= 3).assertTrue()
          }
          expect(level.gems.length <= 3).assertTrue()
          expect(level.loopEnabled).assertTrue()
          expect(level.maxTokens).assertEqual(8)
          expect(level.maxRepeat).assertEqual(5)
          expect(level.loopBodyMax).assertEqual(4)
        } else {
          expect(level.rows >= 5 && level.rows <= 6).assertTrue()
          expect(level.cols >= 5 && level.cols <= 6).assertTrue()
          expect(level.walls.length >= 2 && level.walls.length <= 4).assertTrue()
          expect(level.gems.length >= 1 && level.gems.length <= 4).assertTrue()
          expect(level.loopEnabled).assertTrue()
          expect(level.maxTokens).assertEqual(8)
        }
        expect(level.optimalTokens <= 6).assertTrue()
      }
    })

    it('every reference program succeeds and matches optimalTokens', 0, () => {
      for (let i = 0; i < ROBOT_CODER_LEVELS.length; i++) {
        const level: RobotCoderLevel = ROBOT_CODER_LEVELS[i]
        expect(tokenCount(level.referenceProgram)).assertEqual(level.optimalTokens)
        expect(runProgram(level, level.referenceProgram).success).assertTrue()
      }
    })

    it('rc_3_1 teaches straight repeat and rc_1_1 is plain straight walk', 0, () => {
      const rc31: RobotCoderLevel = findRobotLevelById('rc_3_1') as RobotCoderLevel
      expect(hasRepeat(rc31.referenceProgram)).assertTrue()
      expect(rc31.optimalTokens).assertEqual(2)
      const rc11: RobotCoderLevel = findRobotLevelById('rc_1_1') as RobotCoderLevel
      expect(hasRepeat(rc11.referenceProgram)).assertFalse()
      expect(rc11.optimalTokens).assertEqual(2)
    })

    it('no program shorter than optimalTokens solves any level', 0, () => {
      for (let i = 0; i < ROBOT_CODER_LEVELS.length; i++) {
        const level: RobotCoderLevel = ROBOT_CODER_LEVELS[i]
        const found: boolean = existsSolutionWithin(level, level.optimalTokens - 1, false)
        expect(found).assertFalse()
      }
    })

    it('tier 4 levels cannot be solved with simple commands within maxTokens', 0, () => {
      for (let i = 0; i < ROBOT_CODER_LEVELS.length; i++) {
        const level: RobotCoderLevel = ROBOT_CODER_LEVELS[i]
        if (level.difficulty !== 4) {
          continue
        }
        const found: boolean = existsSolutionWithin(level, level.maxTokens, true)
        expect(found).assertFalse()
      }
    })
  })
}
