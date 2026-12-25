/**
 * RobotCoderSession 单元测试
 */

import { describe, it, expect } from '@ohos/hypium'
import {
  RobotCoderResultPayload,
  RobotCoderSessionState,
  buildRobotCoderPayload,
  createRobotCoderSession,
  parseRobotLevelIndex,
  recordRobotLevelCleared,
  recordRobotLevelStarted
} from '../../../../main/ets/utils/RobotCoderSession'

export default function RobotCoderSessionTest() {
  describe('RobotCoderSession', () => {
    it('empty session payload has zeroed fields and tier first next level', 0, () => {
      const state: RobotCoderSessionState = createRobotCoderSession(2, 'farm')
      const p: RobotCoderResultPayload = buildRobotCoderPayload(state, false)
      expect(p.completed).assertFalse()
      expect(p.difficulty).assertEqual(2)
      expect(p.theme).assertEqual('farm')
      expect(p.levels_played).assertEqual(0)
      expect(p.levels_cleared).assertEqual(0)
      expect(p.stars_total).assertEqual(0)
      expect(p.best_stars).assertEqual(0)
      expect(p.last_level_id).assertEqual('')
      expect(p.last_level_stars).assertEqual(0)
      expect(p.last_runs).assertEqual(0)
      expect(p.last_tokens_used).assertEqual(0)
      expect(p.last_optimal_tokens).assertEqual(0)
      expect(p.next_level_id).assertEqual('rc_2_1')
      expect(p.suggest_next_difficulty).assertEqual(2)
    })

    it('recordRobotLevelStarted dedupes played ids', 0, () => {
      let state: RobotCoderSessionState = createRobotCoderSession(1, 'space')
      state = recordRobotLevelStarted(state, 'rc_1_1')
      state = recordRobotLevelStarted(state, 'rc_1_1')
      state = recordRobotLevelStarted(state, 'rc_1_2')
      const p: RobotCoderResultPayload = buildRobotCoderPayload(state, false)
      expect(p.levels_played).assertEqual(2)
    })

    it('clearing two levels sums stars and points to next uncleared level', 0, () => {
      let state: RobotCoderSessionState = createRobotCoderSession(1, 'space')
      state = recordRobotLevelStarted(state, 'rc_1_1')
      state = recordRobotLevelStarted(state, 'rc_1_2')
      state = recordRobotLevelCleared(state, 'rc_1_1', 2, 1, 2, 2)
      state = recordRobotLevelCleared(state, 'rc_1_2', 1, 3, 6, 5)
      const p: RobotCoderResultPayload = buildRobotCoderPayload(state, false)
      expect(p.completed).assertTrue()
      expect(p.levels_played).assertEqual(2)
      expect(p.levels_cleared).assertEqual(2)
      expect(p.stars_total).assertEqual(3)
      expect(p.best_stars).assertEqual(2)
      expect(p.last_level_id).assertEqual('rc_1_2')
      expect(p.last_level_stars).assertEqual(1)
      expect(p.last_runs).assertEqual(3)
      expect(p.last_tokens_used).assertEqual(6)
      expect(p.last_optimal_tokens).assertEqual(5)
      expect(p.next_level_id).assertEqual('rc_1_3')
      expect(p.suggest_next_difficulty).assertEqual(1)
    })

    it('replaying the same level keeps the best stars and does not double count', 0, () => {
      let state: RobotCoderSessionState = createRobotCoderSession(1, 'space')
      state = recordRobotLevelCleared(state, 'rc_1_3', 2, 2, 4, 3)
      state = recordRobotLevelCleared(state, 'rc_1_3', 3, 1, 3, 3)
      let p: RobotCoderResultPayload = buildRobotCoderPayload(state, false)
      expect(p.levels_cleared).assertEqual(1)
      expect(p.stars_total).assertEqual(3)
      expect(p.last_level_stars).assertEqual(3)

      let other: RobotCoderSessionState = createRobotCoderSession(1, 'space')
      other = recordRobotLevelCleared(other, 'rc_1_3', 3, 1, 3, 3)
      other = recordRobotLevelCleared(other, 'rc_1_3', 1, 4, 6, 3)
      p = buildRobotCoderPayload(other, false)
      expect(p.levels_cleared).assertEqual(1)
      expect(p.stars_total).assertEqual(3)
      expect(p.last_level_stars).assertEqual(3)
      expect(p.last_runs).assertEqual(4)
    })

    it('clearing all 8 levels yields empty next_level_id', 0, () => {
      let state: RobotCoderSessionState = createRobotCoderSession(1, 'space')
      for (let i = 1; i <= 8; i++) {
        const id: string = 'rc_1_' + i.toString()
        state = recordRobotLevelStarted(state, id)
        state = recordRobotLevelCleared(state, id, 1, 1, 2, 2)
      }
      const p: RobotCoderResultPayload = buildRobotCoderPayload(state, true)
      expect(p.levels_cleared).assertEqual(8)
      expect(p.stars_total).assertEqual(8)
      expect(p.next_level_id).assertEqual('')
      expect(p.suggest_next_difficulty).assertEqual(2)
    })

    it('suggest_next_difficulty caps at 4 and uses allTierComplete', 0, () => {
      const s4: RobotCoderSessionState = createRobotCoderSession(4, 'space')
      expect(buildRobotCoderPayload(s4, true).suggest_next_difficulty).assertEqual(4)
      const s2: RobotCoderSessionState = createRobotCoderSession(2, 'space')
      expect(buildRobotCoderPayload(s2, true).suggest_next_difficulty).assertEqual(3)
      expect(buildRobotCoderPayload(s2, false).suggest_next_difficulty).assertEqual(2)
    })

    it('parseRobotLevelIndex parses tier index or returns 0', 0, () => {
      expect(parseRobotLevelIndex('rc_3_2')).assertEqual(2)
      expect(parseRobotLevelIndex('rc_4_8')).assertEqual(8)
      expect(parseRobotLevelIndex('bad')).assertEqual(0)
      expect(parseRobotLevelIndex('')).assertEqual(0)
    })
  })
}
