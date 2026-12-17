/**
 * BubbleShooterProgress 单元测试
 *
 * 覆盖存档解析、逐关计数、三关完成难度、自动下一难度、第一个未通关 level。
 */

import { describe, it, expect } from '@ohos/hypium'
import {
  BubbleShooterProgressData,
  completedBubbleDifficultyCount,
  createEmptyBubbleProgress,
  firstIncompleteBubbleDifficulty,
  firstUnclearedBubbleLevelIndex,
  incrementBubbleLevelClear,
  isBubbleDifficultyComplete,
  parseBubbleProgress
} from '../../../../main/ets/utils/BubbleShooterProgress'
import {
  BubbleLevelSpec,
  levelsOfBubbleDifficulty
} from '../../../../main/ets/utils/BubbleShooterLevels'

export default function BubbleShooterProgressTest() {
  describe('BubbleShooterProgressTest', () => {
    it('parse_empty_or_bad_json_returns_empty', 0, () => {
      expect(Object.keys(parseBubbleProgress('').clears).length).assertEqual(0)
      expect(Object.keys(parseBubbleProgress('not-json').clears).length).assertEqual(0)
      expect(Object.keys(parseBubbleProgress('{"version":1}').clears).length).assertEqual(0)
    })

    it('parse_keeps_positive_counts_and_drops_bad_values', 0, () => {
      const data: BubbleShooterProgressData = parseBubbleProgress(
        '{"version":1,"clears":{"bs_1_1":2,"bs_1_2":-1,"bad":"x"}}'
      )
      expect(data.clears['bs_1_1']).assertEqual(2)
      expect(data.clears['bs_1_2'] === undefined).assertTrue()
      expect(data.clears['bad'] === undefined).assertTrue()
    })

    it('increment_records_each_pass', 0, () => {
      const data: BubbleShooterProgressData = createEmptyBubbleProgress()
      incrementBubbleLevelClear(data, 'bs_1_1')
      incrementBubbleLevelClear(data, 'bs_1_1')
      incrementBubbleLevelClear(data, 'bs_1_2')
      expect(data.clears['bs_1_1']).assertEqual(2)
      expect(data.clears['bs_1_2']).assertEqual(1)
    })

    it('difficulty_completes_when_all_three_levels_passed', 0, () => {
      const data: BubbleShooterProgressData = createEmptyBubbleProgress()
      expect(isBubbleDifficultyComplete(data, 1)).assertFalse()
      const levels: BubbleLevelSpec[] = levelsOfBubbleDifficulty(1)
      for (let i = 0; i < levels.length; i++) {
        incrementBubbleLevelClear(data, levels[i].id)
      }
      expect(isBubbleDifficultyComplete(data, 1)).assertTrue()
      expect(isBubbleDifficultyComplete(data, 2)).assertFalse()
      expect(completedBubbleDifficultyCount(data)).assertEqual(1)
    })

    it('auto_starts_at_first_incomplete_difficulty', 0, () => {
      const data: BubbleShooterProgressData = createEmptyBubbleProgress()
      expect(firstIncompleteBubbleDifficulty(data)).assertEqual(1)
      const levels1: BubbleLevelSpec[] = levelsOfBubbleDifficulty(1)
      for (let i = 0; i < levels1.length; i++) {
        incrementBubbleLevelClear(data, levels1[i].id)
      }
      expect(firstIncompleteBubbleDifficulty(data)).assertEqual(2)
    })

    it('all_difficulties_complete_stays_at_max', 0, () => {
      const data: BubbleShooterProgressData = createEmptyBubbleProgress()
      for (let difficulty = 1; difficulty <= 20; difficulty++) {
        const levels: BubbleLevelSpec[] = levelsOfBubbleDifficulty(difficulty)
        for (let i = 0; i < levels.length; i++) {
          incrementBubbleLevelClear(data, levels[i].id)
        }
      }
      expect(completedBubbleDifficultyCount(data)).assertEqual(20)
      expect(firstIncompleteBubbleDifficulty(data)).assertEqual(20)
    })

    it('first_uncleared_level_index_advances', 0, () => {
      const data: BubbleShooterProgressData = createEmptyBubbleProgress()
      const levels: BubbleLevelSpec[] = levelsOfBubbleDifficulty(1)
      expect(firstUnclearedBubbleLevelIndex(data, 1)).assertEqual(0)
      incrementBubbleLevelClear(data, levels[0].id)
      expect(firstUnclearedBubbleLevelIndex(data, 1)).assertEqual(1)
      incrementBubbleLevelClear(data, levels[1].id)
      expect(firstUnclearedBubbleLevelIndex(data, 1)).assertEqual(2)
      incrementBubbleLevelClear(data, levels[2].id)
      // 全通关（或重玩）时回到第 0 关
      expect(firstUnclearedBubbleLevelIndex(data, 1)).assertEqual(0)
    })
  })
}
