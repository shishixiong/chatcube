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
    it('missing_difficulty_defaults_to_1', 0, () => {
      const result: BubbleShooterArgsValidation = validateBubbleShooterArgs('{}')
      expect(result.ok).assertTrue()
      expect(result.difficulty).assertEqual(1)
    })

    it('difficulty_clamps_to_1_4', 0, () => {
      expect(validateBubbleShooterArgs('{"difficulty": 0}').difficulty).assertEqual(1)
      expect(validateBubbleShooterArgs('{"difficulty": 9}').difficulty).assertEqual(4)
      expect(validateBubbleShooterArgs('{"difficulty": 3}').difficulty).assertEqual(3)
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

    it('labels_cover_all_difficulties', 0, () => {
      expect(bubbleShooterDifficultyLabel(1)).assertEqual('入门 · 5 岁')
      expect(bubbleShooterDifficultyLabel(2)).assertEqual('简单 · 5-6 岁')
      expect(bubbleShooterDifficultyLabel(3)).assertEqual('进阶 · 7-8 岁')
      expect(bubbleShooterDifficultyLabel(4)).assertEqual('挑战 · 8-9 岁')
      expect(bubbleShooterDifficultyName(1)).assertEqual('小小泡泡')
      expect(bubbleShooterDifficultyName(2)).assertEqual('泡泡新星')
      expect(bubbleShooterDifficultyName(3)).assertEqual('泡泡高手')
      expect(bubbleShooterDifficultyName(4)).assertEqual('泡泡大师')
    })
  })
}
