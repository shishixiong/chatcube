/**
 * BubbleShooterLearn 单元测试
 */

import { describe, it, expect } from '@ohos/hypium'
import {
  BUBBLE_LEARN_MODES,
  bubbleColorFullName,
  bubbleColorShortName,
  bubbleLearnDisplayText,
  bubbleLearnLetterForColor,
  bubbleLearnModeLabel,
  bubbleLearnNumberForColor,
  bubbleLearnSpeakText,
  bubbleShapeName,
  isBubbleLearnMode,
  nextBubbleLearnMode,
  normalizeBubbleLearnMode
} from '../../../../main/ets/utils/BubbleShooterLearn'

export default function BubbleShooterLearnTest() {
  describe('BubbleShooterLearnTest', () => {
    it('modes_and_labels', 0, () => {
      expect(BUBBLE_LEARN_MODES.length).assertEqual(5)
      expect(isBubbleLearnMode('numbers')).assertTrue()
      expect(isBubbleLearnMode('bad')).assertFalse()
      expect(normalizeBubbleLearnMode(undefined)).assertEqual('off')
      expect(normalizeBubbleLearnMode('bad')).assertEqual('off')
      expect(bubbleLearnModeLabel('colors')).assertEqual('颜色')
      expect(bubbleLearnModeLabel('shapes')).assertEqual('形状')
      expect(bubbleLearnModeLabel('numbers')).assertEqual('数字')
      expect(bubbleLearnModeLabel('letters')).assertEqual('字母')
      expect(bubbleLearnModeLabel('off')).assertEqual('关')
    })

    it('cycle_order', 0, () => {
      expect(nextBubbleLearnMode('off')).assertEqual('colors')
      expect(nextBubbleLearnMode('colors')).assertEqual('shapes')
      expect(nextBubbleLearnMode('shapes')).assertEqual('numbers')
      expect(nextBubbleLearnMode('numbers')).assertEqual('letters')
      expect(nextBubbleLearnMode('letters')).assertEqual('off')
    })

    it('color_and_shape_names', 0, () => {
      expect(bubbleColorShortName(0)).assertEqual('红')
      expect(bubbleColorFullName(0)).assertEqual('红色')
      expect(bubbleColorShortName(7)).assertEqual('青')
      expect(bubbleShapeName(0)).assertEqual('爱心')
      expect(bubbleShapeName(7)).assertEqual('六边形')
      expect(bubbleColorShortName(99)).assertEqual('')
    })

    it('numbers_cover_1_to_20_and_repeat_per_level', 0, () => {
      expect(bubbleLearnNumberForColor(0, 1, 0)).assertEqual(1)
      expect(bubbleLearnNumberForColor(7, 1, 0)).assertEqual(8)
      expect(bubbleLearnNumberForColor(0, 20, 2)).assertEqual(20)
      // 同一关同一色稳定；8 色互不相同
      const seen: Set<number> = new Set<number>()
      for (let color = 0; color < 8; color++) {
        const n: number = bubbleLearnNumberForColor(color, 9, 1)
        expect(n >= 1 && n <= 20).assertTrue()
        expect(seen.has(n)).assertFalse()
        seen.add(n)
        expect(bubbleLearnNumberForColor(color, 9, 1)).assertEqual(n)
      }
    })

    it('letters_repeat_per_level_and_cover_a_to_z', 0, () => {
      expect(bubbleLearnLetterForColor(0, 1, 0)).assertEqual('A')
      expect(bubbleLearnLetterForColor(7, 1, 0)).assertEqual('H')
      const seen: Set<string> = new Set<string>()
      for (let color = 0; color < 8; color++) {
        const letter: string = bubbleLearnLetterForColor(color, 12, 2)
        expect(letter.length).assertEqual(1)
        expect(seen.has(letter)).assertFalse()
        seen.add(letter)
      }
      expect(bubbleLearnLetterForColor(0, 20, 2)).assertEqual('H')
    })

    it('display_and_speak_text_per_mode', 0, () => {
      expect(bubbleLearnDisplayText('off', 0, 1, 0)).assertEqual('')
      expect(bubbleLearnDisplayText('shapes', 0, 1, 0)).assertEqual('')
      expect(bubbleLearnDisplayText('colors', 0, 1, 0)).assertEqual('红')
      expect(bubbleLearnDisplayText('numbers', 0, 1, 0)).assertEqual('1')
      expect(bubbleLearnDisplayText('letters', 0, 1, 0)).assertEqual('A')
      expect(bubbleLearnSpeakText('off', 0, 1, 0)).assertEqual('')
      expect(bubbleLearnSpeakText('shapes', 0, 1, 0)).assertEqual('爱心')
      expect(bubbleLearnSpeakText('colors', 0, 1, 0)).assertEqual('红色')
      expect(bubbleLearnSpeakText('numbers', 0, 1, 0)).assertEqual('数字 1')
      expect(bubbleLearnSpeakText('letters', 0, 1, 0)).assertEqual('字母 A')
    })
  })
}
