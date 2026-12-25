/**
 * RobotCoderStarEvent 单元测试
 *
 * 锁定 StarEventModels 的 robot_coder 10 处漂移点（至少 meta/bucket/activityTypes，
 * 需在 DevEco Studio 的 ohosTest 环境运行；Node harness 无法加载 $r/Resource）。
 */

import { describe, it, expect } from '@ohos/hypium'
import {
  STAR_ACTIVITY_TYPES,
  createEmptyTodayStarSummary,
  getActivityMeta,
  getBucketFromSummary
} from '../../../../main/ets/models/StarEventModels'

export default function RobotCoderStarEventTest() {
  describe('RobotCoderStarEvent', () => {
    it('robot_coder has activity meta and is in activity types', 0, () => {
      expect(STAR_ACTIVITY_TYPES.includes('robot_coder')).assertTrue()
      const meta = getActivityMeta('robot_coder')
      expect(meta.longLabel).assertEqual('机器人编程')
      expect(meta.shortLabel).assertEqual('机器人')
      expect(meta.emoji).assertEqual('🤖')
      expect(meta.unit).assertEqual('局')
    })

    it('robot_coder summary bucket is distinct from puzzle fallback', 0, () => {
      const summary = createEmptyTodayStarSummary()
      const bucket = getBucketFromSummary(summary, 'robot_coder')
      bucket.count = 2
      bucket.stars = 5
      const again = getBucketFromSummary(summary, 'robot_coder')
      expect(again.count).assertEqual(2)
      expect(again.stars).assertEqual(5)
      const puzzle = getBucketFromSummary(summary, 'number_puzzle')
      expect(puzzle.count).assertEqual(0)
    })
  })
}
