/**
 * BubbleShooterStickers / BubbleShooterWorlds 单元测试
 */

import { describe, it, expect } from '@ohos/hypium'
import {
  BUBBLE_STICKERS,
  BubbleStickerSpec,
  bubbleStickerCount,
  bubbleStickerForLevelIndex
} from '../../../../main/ets/utils/BubbleShooterStickers'
import { BUBBLE_SHOOTER_LEVELS } from '../../../../main/ets/utils/BubbleShooterLevels'
import {
  BUBBLE_WORLDS,
  bubbleWorldForDifficulty,
  bubbleWorldIdForDifficulty
} from '../../../../main/ets/utils/BubbleShooterWorlds'

export default function BubbleShooterStickersTest() {
  describe('BubbleShooterStickersTest', () => {
    it('has_60_stickers_with_level_ids', 0, () => {
      expect(bubbleStickerCount()).assertEqual(60)
      expect(BUBBLE_STICKERS.length).assertEqual(60)
      for (let i = 0; i < BUBBLE_STICKERS.length; i++) {
        const sticker: BubbleStickerSpec = BUBBLE_STICKERS[i]
        expect(sticker.levelId).assertEqual(BUBBLE_SHOOTER_LEVELS[i].id)
        expect(sticker.emoji.length > 0).assertTrue()
        expect(sticker.name.length > 0).assertTrue()
      }
    })

    it('worlds_have_15_stickers_each', 0, () => {
      expect(BUBBLE_WORLDS.length).assertEqual(4)
      for (let world = 1; world <= 4; world++) {
        let count: number = 0
        for (let i = 0; i < BUBBLE_STICKERS.length; i++) {
          if (BUBBLE_STICKERS[i].worldId === world) {
            count++
          }
        }
        expect(count).assertEqual(15)
      }
    })

    it('difficulty_maps_to_world', 0, () => {
      expect(bubbleWorldIdForDifficulty(1)).assertEqual(1)
      expect(bubbleWorldIdForDifficulty(5)).assertEqual(1)
      expect(bubbleWorldIdForDifficulty(6)).assertEqual(2)
      expect(bubbleWorldIdForDifficulty(10)).assertEqual(2)
      expect(bubbleWorldIdForDifficulty(11)).assertEqual(3)
      expect(bubbleWorldIdForDifficulty(15)).assertEqual(3)
      expect(bubbleWorldIdForDifficulty(16)).assertEqual(4)
      expect(bubbleWorldIdForDifficulty(20)).assertEqual(4)
      expect(bubbleWorldForDifficulty(1).name).assertEqual('云朵世界')
      expect(bubbleWorldForDifficulty(20).name).assertEqual('星空世界')
    })

    it('sticker_for_index_is_clamped', 0, () => {
      expect(bubbleStickerForLevelIndex(0).name).assertEqual('云朵')
      expect(bubbleStickerForLevelIndex(59).name).assertEqual('泡泡龙')
      expect(bubbleStickerForLevelIndex(-1).index).assertEqual(0)
      expect(bubbleStickerForLevelIndex(99).index).assertEqual(0)
    })
  })
}
