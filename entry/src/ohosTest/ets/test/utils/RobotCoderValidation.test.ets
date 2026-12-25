/**
 * RobotCoderValidation / RobotCoderThemes 单元测试
 */

import { describe, it, expect } from '@ohos/hypium'
import {
  RobotCoderLevel,
  RobotProgram,
  RobotRepeatNode,
  RobotSimpleToken
} from '../../../../main/ets/utils/RobotCoderEngine'
import {
  RobotCoderArgsValidation,
  RobotCoderLevelValidation,
  validateRobotCoderArgs,
  validateRobotCoderLevel
} from '../../../../main/ets/utils/RobotCoderValidation'
import {
  ROBOT_CODER_ROBOT_EMOJI,
  RobotCoderThemeSpec,
  isRobotCoderThemeId,
  resolveRobotCoderTheme
} from '../../../../main/ets/utils/RobotCoderThemes'

function validLevel(): RobotCoderLevel {
  const repeat: RobotRepeatNode = { type: 'repeat', count: 4, body: ['forward'] }
  const reference: RobotProgram = [repeat]
  return {
    id: 'rc_3_1',
    difficulty: 3,
    index: 1,
    rows: 4,
    cols: 5,
    start: { row: 2, col: 0 },
    facing: 'E',
    goal: { row: 2, col: 4 },
    walls: [],
    gems: [],
    loopEnabled: true,
    maxTokens: 8,
    maxRepeat: 5,
    loopBodyMax: 4,
    optimalTokens: 2,
    referenceProgram: reference
  }
}

function cloneLevel(level: RobotCoderLevel): RobotCoderLevel {
  return JSON.parse(JSON.stringify(level)) as RobotCoderLevel
}

export default function RobotCoderValidationTest() {
  describe('RobotCoderValidation', () => {
    it('validateRobotCoderArgs rejects empty or malformed json', 0, () => {
      const a: RobotCoderArgsValidation = validateRobotCoderArgs('')
      expect(a.ok).assertFalse()
      expect(a.difficulty).assertEqual(1)
      expect(a.theme).assertEqual('space')
      expect(a.error.length > 0).assertTrue()
      const b: RobotCoderArgsValidation = validateRobotCoderArgs('{bad')
      expect(b.ok).assertFalse()
      expect(b.error).assertEqual('invalid_args_json')
    })

    it('validateRobotCoderArgs defaults missing fields', 0, () => {
      const v: RobotCoderArgsValidation = validateRobotCoderArgs('{}')
      expect(v.ok).assertTrue()
      expect(v.difficulty).assertEqual(1)
      expect(v.theme).assertEqual('space')
      expect(v.error).assertEqual('')
    })

    it('validateRobotCoderArgs clamps difficulty and validates theme', 0, () => {
      expect(validateRobotCoderArgs('{"difficulty":9}').difficulty).assertEqual(4)
      expect(validateRobotCoderArgs('{"difficulty":0}').difficulty).assertEqual(1)
      expect(validateRobotCoderArgs('{"difficulty":2.7}').difficulty).assertEqual(2)
      expect(validateRobotCoderArgs('{"difficulty":"3"}').difficulty).assertEqual(1)
      expect(validateRobotCoderArgs('{"difficulty":2,"theme":"ocean"}').theme).assertEqual('space')
      const farm: RobotCoderArgsValidation = validateRobotCoderArgs('{"difficulty":3,"theme":"farm"}')
      expect(farm.ok).assertTrue()
      expect(farm.theme).assertEqual('farm')
      expect(farm.difficulty).assertEqual(3)
    })

    it('resolveRobotCoderTheme returns spec values and falls back to space', 0, () => {
      expect(ROBOT_CODER_ROBOT_EMOJI).assertEqual('🤖')
      const space: RobotCoderThemeSpec = resolveRobotCoderTheme('space')
      expect(space.label).assertEqual('太空站')
      expect(space.wallEmoji).assertEqual('🧱')
      expect(space.gemEmoji).assertEqual('💎')
      expect(space.goalEmoji).assertEqual('⭐')
      const farm: RobotCoderThemeSpec = resolveRobotCoderTheme('farm')
      expect(farm.label).assertEqual('阳光农场')
      expect(farm.wallEmoji).assertEqual('🌳')
      expect(farm.gemEmoji).assertEqual('🥕')
      expect(farm.goalEmoji).assertEqual('🌻')
      const kitchen: RobotCoderThemeSpec = resolveRobotCoderTheme('kitchen')
      expect(kitchen.label).assertEqual('小厨房')
      expect(kitchen.gemEmoji).assertEqual('🍓')
      expect(kitchen.goalEmoji).assertEqual('🍰')
      const unknown: RobotCoderThemeSpec = resolveRobotCoderTheme('unknown')
      expect(unknown.id).assertEqual('space')
      expect(unknown.goalLineWithGems).assertEqual('帮机器人收集宝石，走到星星那里')
      expect(unknown.goalLineNoGems).assertEqual('帮机器人走到星星那里')
      expect(isRobotCoderThemeId('space')).assertTrue()
      expect(isRobotCoderThemeId('farm')).assertTrue()
      expect(isRobotCoderThemeId('kitchen')).assertTrue()
      expect(isRobotCoderThemeId('ocean')).assertFalse()
    })

    it('validateRobotCoderLevel accepts a valid level', 0, () => {
      const v: RobotCoderLevelValidation = validateRobotCoderLevel(validLevel())
      expect(v.ok).assertTrue()
      expect(v.error).assertEqual('')
    })

    it('validateRobotCoderLevel rejects start equal to goal', 0, () => {
      const level: RobotCoderLevel = cloneLevel(validLevel())
      level.goal = { row: 2, col: 0 }
      const v: RobotCoderLevelValidation = validateRobotCoderLevel(level)
      expect(v.ok).assertFalse()
      expect(v.error.length > 0).assertTrue()
    })

    it('validateRobotCoderLevel rejects goal on wall', 0, () => {
      const level: RobotCoderLevel = cloneLevel(validLevel())
      level.walls = [{ row: 2, col: 4 }]
      const v: RobotCoderLevelValidation = validateRobotCoderLevel(level)
      expect(v.ok).assertFalse()
    })

    it('validateRobotCoderLevel rejects duplicate gems', 0, () => {
      const level: RobotCoderLevel = cloneLevel(validLevel())
      level.gems = [{ row: 1, col: 1 }, { row: 1, col: 1 }]
      level.referenceProgram = [
        { type: 'repeat', count: 4, body: ['forward'] } as RobotRepeatNode
      ]
      const v: RobotCoderLevelValidation = validateRobotCoderLevel(level)
      expect(v.ok).assertFalse()
    })

    it('validateRobotCoderLevel rejects failing reference program', 0, () => {
      const level: RobotCoderLevel = cloneLevel(validLevel())
      const short: RobotSimpleToken = { type: 'forward' }
      level.referenceProgram = [short]
      level.optimalTokens = 1
      const v: RobotCoderLevelValidation = validateRobotCoderLevel(level)
      expect(v.ok).assertFalse()
    })

    it('validateRobotCoderLevel rejects repeat when loop disabled', 0, () => {
      const level: RobotCoderLevel = cloneLevel(validLevel())
      level.loopEnabled = false
      const v: RobotCoderLevelValidation = validateRobotCoderLevel(level)
      expect(v.ok).assertFalse()
    })

    it('validateRobotCoderLevel rejects optimalTokens mismatch', 0, () => {
      const level: RobotCoderLevel = cloneLevel(validLevel())
      level.optimalTokens = 3
      const v: RobotCoderLevelValidation = validateRobotCoderLevel(level)
      expect(v.ok).assertFalse()
    })

    it('validateRobotCoderLevel rejects out-of-range loop and budget fields', 0, () => {
      const badRepeat: RobotCoderLevel = cloneLevel(validLevel())
      badRepeat.maxRepeat = 6
      expect(validateRobotCoderLevel(badRepeat).ok).assertFalse()
      const badOptimal: RobotCoderLevel = cloneLevel(validLevel())
      badOptimal.optimalTokens = 7
      expect(validateRobotCoderLevel(badOptimal).ok).assertFalse()
    })
  })
}
