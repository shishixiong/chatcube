/**
 * RobotCoderProgress 单元测试
 */

import { describe, it, expect } from '@ohos/hypium'
import {
  RobotCoderProgressData,
  createEmptyRobotCoderProgress,
  firstUnclearedRobotLevelId,
  isRobotDifficultyComplete,
  nextRobotLevelIdInTier,
  parseRobotCoderProgress,
  recordRobotLevelStars,
  robotLevelBestStars,
  serializeRobotCoderProgress
} from '../../../../main/ets/utils/RobotCoderProgress'

export default function RobotCoderProgressTest() {
  describe('RobotCoderProgress', () => {
    it('parseRobotCoderProgress handles empty and malformed input', 0, () => {
      expect(Object.keys(parseRobotCoderProgress('').bestStars).length).assertEqual(0)
      expect(Object.keys(parseRobotCoderProgress('{bad').bestStars).length).assertEqual(0)
      expect(Object.keys(parseRobotCoderProgress('{"version":1}').bestStars).length).assertEqual(0)
    })

    it('parseRobotCoderProgress filters invalid values and clamps to 0..3', 0, () => {
      const raw: string = '{"version":1,"bestStars":{"rc_1_1":"x","rc_1_2":9,"rc_1_3":2}}'
      const data: RobotCoderProgressData = parseRobotCoderProgress(raw)
      expect(robotLevelBestStars(data, 'rc_1_1')).assertEqual(0)
      expect(robotLevelBestStars(data, 'rc_1_2')).assertEqual(3)
      expect(robotLevelBestStars(data, 'rc_1_3')).assertEqual(2)
      expect(Object.keys(data.bestStars).length).assertEqual(2)
    })

    it('serialize then parse round-trips', 0, () => {
      const data: RobotCoderProgressData = createEmptyRobotCoderProgress()
      recordRobotLevelStars(data, 'rc_2_3', 2)
      const again: RobotCoderProgressData = parseRobotCoderProgress(serializeRobotCoderProgress(data))
      expect(robotLevelBestStars(again, 'rc_2_3')).assertEqual(2)
    })

    it('recordRobotLevelStars keeps the maximum', 0, () => {
      const data: RobotCoderProgressData = createEmptyRobotCoderProgress()
      recordRobotLevelStars(data, 'rc_1_1', 2)
      expect(robotLevelBestStars(data, 'rc_1_1')).assertEqual(2)
      recordRobotLevelStars(data, 'rc_1_1', 3)
      expect(robotLevelBestStars(data, 'rc_1_1')).assertEqual(3)
      recordRobotLevelStars(data, 'rc_1_1', 1)
      expect(robotLevelBestStars(data, 'rc_1_1')).assertEqual(3)
    })

    it('firstUnclearedRobotLevelId returns first uncleared or tier first', 0, () => {
      const data: RobotCoderProgressData = createEmptyRobotCoderProgress()
      expect(firstUnclearedRobotLevelId(1, data)).assertEqual('rc_1_1')
      recordRobotLevelStars(data, 'rc_1_1', 2)
      expect(firstUnclearedRobotLevelId(1, data)).assertEqual('rc_1_2')
      expect(firstUnclearedRobotLevelId(0, data)).assertEqual('')
      expect(firstUnclearedRobotLevelId(5, data)).assertEqual('')
      for (let i = 2; i <= 8; i++) {
        recordRobotLevelStars(data, 'rc_1_' + i.toString(), 1)
      }
      expect(firstUnclearedRobotLevelId(1, data)).assertEqual('rc_1_1')
    })

    it('isRobotDifficultyComplete needs all 8 levels cleared', 0, () => {
      const data: RobotCoderProgressData = createEmptyRobotCoderProgress()
      for (let i = 1; i <= 7; i++) {
        recordRobotLevelStars(data, 'rc_2_' + i.toString(), 1)
      }
      expect(isRobotDifficultyComplete(2, data)).assertFalse()
      recordRobotLevelStars(data, 'rc_2_8', 1)
      expect(isRobotDifficultyComplete(2, data)).assertTrue()
    })

    it('nextRobotLevelIdInTier skips cleared levels and wraps', 0, () => {
      expect(nextRobotLevelIdInTier(1, 2, ['rc_1_1', 'rc_1_2'])).assertEqual('rc_1_3')
      expect(nextRobotLevelIdInTier(1, 2, ['rc_1_3'])).assertEqual('rc_1_4')
      expect(nextRobotLevelIdInTier(1, 8, [])).assertEqual('rc_1_1')
      const all: string[] = []
      for (let i = 1; i <= 8; i++) {
        all.push('rc_1_' + i.toString())
      }
      expect(nextRobotLevelIdInTier(1, 8, all)).assertEqual('')
      expect(nextRobotLevelIdInTier(1, 6, ['rc_1_7', 'rc_1_8', 'rc_1_1'])).assertEqual('rc_1_2')
    })
  })
}
