/**
 * BubbleShooterGoals 单元测试
 */

import { describe, it, expect } from '@ohos/hypium'
import {
  BUBBLE_GOAL_CLEAR,
  BUBBLE_GOAL_LIMITED,
  BUBBLE_GOAL_RESCUE,
  BUBBLE_GOAL_STARS,
  bubbleGoalHeadBadge,
  bubbleGoalHint,
  bubbleGoalNeedsTargets,
  bubbleGoalWinText,
  pickBubbleGoalTargets
} from '../../../../main/ets/utils/BubbleShooterGoals'
import { buildBubbleBoard } from '../../../../main/ets/utils/BubbleShooterLogic'
import { BubbleLevelSpec, BUBBLE_SHOOTER_LEVELS } from '../../../../main/ets/utils/BubbleShooterLevels'

export default function BubbleShooterGoalsTest() {
  describe('BubbleShooterGoalsTest', () => {
    it('goal_texts', 0, () => {
      expect(bubbleGoalNeedsTargets(BUBBLE_GOAL_RESCUE)).assertTrue()
      expect(bubbleGoalNeedsTargets(BUBBLE_GOAL_STARS)).assertTrue()
      expect(bubbleGoalNeedsTargets(BUBBLE_GOAL_CLEAR)).assertFalse()
      expect(bubbleGoalNeedsTargets(BUBBLE_GOAL_LIMITED)).assertFalse()
      expect(bubbleGoalHint(BUBBLE_GOAL_CLEAR, 0, 18)).assertEqual('目标：清掉全部泡泡')
      expect(bubbleGoalHint(BUBBLE_GOAL_LIMITED, 0, 18)).assertEqual('目标：18 发内清盘')
      expect(bubbleGoalHint(BUBBLE_GOAL_RESCUE, 2, 18)).assertEqual('目标：救出 2 个龙蛋')
      expect(bubbleGoalHint(BUBBLE_GOAL_STARS, 3, 18)).assertEqual('目标：收集 3 颗星星泡泡')
      expect(bubbleGoalWinText(BUBBLE_GOAL_RESCUE)).assertEqual('龙蛋都救出来啦！')
      expect(bubbleGoalWinText(BUBBLE_GOAL_STARS)).assertEqual('星星泡泡都收集啦！')
    })

    it('head_badge_uses_goal_progress', 0, () => {
      expect(bubbleGoalHeadBadge(BUBBLE_GOAL_CLEAR, 0, 0, 13)).assertEqual('泡泡 13')
      expect(bubbleGoalHeadBadge(BUBBLE_GOAL_RESCUE, 1, 2, 13)).assertEqual('龙蛋 1/2')
      expect(bubbleGoalHeadBadge(BUBBLE_GOAL_STARS, 0, 3, 13)).assertEqual('星星 0/3')
    })

    it('targets_are_deterministic_and_reachable', 0, () => {
      const board: number[][] = buildBubbleBoard(99, 2, 3)
      const first: Set<string> = pickBubbleGoalTargets(board, 99, 2, new Set<string>())
      const second: Set<string> = pickBubbleGoalTargets(board, 99, 2, new Set<string>())
      expect(first.size).assertEqual(2)
      expect(Array.from(first).join('|')).assertEqual(Array.from(second).join('|'))
      const values: string[] = Array.from(first)
      for (let i = 0; i < values.length; i++) {
        const parts: string[] = values[i].split(',')
        expect(parseInt(parts[0]) >= 0).assertTrue()
        expect(parseInt(parts[0]) <= 1).assertTrue()
      }
    })

    it('targets_avoid_excluded_cells', 0, () => {
      const board: number[][] = buildBubbleBoard(54, 2, 3)
      const excluded: Set<string> = new Set<string>()
      excluded.add('0,0')
      excluded.add('0,1')
      const targets: Set<string> = pickBubbleGoalTargets(board, 54, 2, excluded)
      expect(targets.has('0,0')).assertFalse()
      expect(targets.has('0,1')).assertFalse()
      expect(targets.size).assertEqual(2)
    })

    it('all_60_levels_have_balanced_goals', 0, () => {
      let clearCount: number = 0
      let rescueCount: number = 0
      let limitedCount: number = 0
      let starsCount: number = 0
      for (let i = 0; i < BUBBLE_SHOOTER_LEVELS.length; i++) {
        const level: BubbleLevelSpec = BUBBLE_SHOOTER_LEVELS[i]
        if (level.goal === BUBBLE_GOAL_CLEAR) {
          clearCount++
        } else if (level.goal === BUBBLE_GOAL_RESCUE) {
          rescueCount++
        } else if (level.goal === BUBBLE_GOAL_LIMITED) {
          limitedCount++
        } else if (level.goal === BUBBLE_GOAL_STARS) {
          starsCount++
        }
        if (bubbleGoalNeedsTargets(level.goal)) {
          expect(level.goalCount > 0).assertTrue()
        } else {
          expect(level.goalCount).assertEqual(0)
        }
      }
      expect(clearCount).assertEqual(15)
      expect(rescueCount).assertEqual(15)
      expect(limitedCount).assertEqual(15)
      expect(starsCount).assertEqual(15)
    })

    it('zero_count_returns_empty', 0, () => {
      const board: number[][] = buildBubbleBoard(54, 2, 3)
      expect(pickBubbleGoalTargets(board, 54, 0, new Set<string>()).size).assertEqual(0)
    })
  })
}
