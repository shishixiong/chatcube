/**
 * BubbleShooterValidation 单元测试
 */

import { describe, it, expect } from '@ohos/hypium'
import {
  BubbleShooterArgsValidation,
  bubbleShooterDifficultyLabel,
  bubbleShooterDifficultyName,
  validateBubbleShooterArgs
} from '../../../../main/ets/utils/BubbleShooterValidation'

export default function BubbleShooterValidationTest() {
  describe('BubbleShooterValidationTest', () => {
    it('missing_difficulty_defaults_to_auto', 0, () => {
      const result: BubbleShooterArgsValidation = validateBubbleShooterArgs('{}')
      expect(result.ok).assertTrue()
      expect(result.difficulty).assertEqual(0)
      expect(result.learnMode).assertEqual('off')
    })

    it('difficulty_clamps_to_0_20', 0, () => {
      expect(validateBubbleShooterArgs('{"difficulty": -2}').difficulty).assertEqual(0)
      expect(validateBubbleShooterArgs('{"difficulty": 99}').difficulty).assertEqual(20)
      expect(validateBubbleShooterArgs('{"difficulty": 0}').difficulty).assertEqual(0)
      expect(validateBubbleShooterArgs('{"difficulty": 20}').difficulty).assertEqual(20)
      expect(validateBubbleShooterArgs('{"difficulty": 7}').difficulty).assertEqual(7)
    })

    it('invalid_type_is_rejected', 0, () => {
      const result: BubbleShooterArgsValidation = validateBubbleShooterArgs('{"difficulty": "2"}')
      expect(result.ok).assertFalse()
      expect(result.error).assertEqual('difficulty 必须是整数')
    })

    it('invalid_json_is_rejected', 0, () => {
      const result: BubbleShooterArgsValidation = validateBubbleShooterArgs('not-json')
      expect(result.ok).assertFalse()
      expect(result.error).assertEqual('参数不是合法 JSON')
    })

    it('learn_mode_defaults_and_validates', 0, () => {
      expect(validateBubbleShooterArgs('{"learn_mode": "colors"}').learnMode).assertEqual('colors')
      expect(validateBubbleShooterArgs('{"learn_mode": "numbers"}').learnMode).assertEqual('numbers')
      const bad: BubbleShooterArgsValidation = validateBubbleShooterArgs('{"learn_mode": "bad"}')
      expect(bad.ok).assertFalse()
      expect(bad.learnMode).assertEqual('off')
      const wrongType: BubbleShooterArgsValidation = validateBubbleShooterArgs('{"learn_mode": 3}')
      expect(wrongType.ok).assertFalse()
    })

    it('labels_cover_auto_and_20_tiers', 0, () => {
      expect(bubbleShooterDifficultyLabel(0)).assertEqual('按进度继续')
      expect(bubbleShooterDifficultyLabel(1)).assertEqual('难度 1')
      expect(bubbleShooterDifficultyLabel(20)).assertEqual('难度 20')
      expect(bubbleShooterDifficultyName(0)).assertEqual('自动进度')
      expect(bubbleShooterDifficultyName(1)).assertEqual('难度 1')
      expect(bubbleShooterDifficultyName(20)).assertEqual('难度 20')
    })
  })
}
