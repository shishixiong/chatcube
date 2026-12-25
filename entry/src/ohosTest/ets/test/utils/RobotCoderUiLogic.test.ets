/**
 * RobotCoderUiLogic 单元测试（卡片纯展示/交互文案逻辑）
 */

import { describe, it, expect } from '@ohos/hypium'
import {
  formatRobotCoderHeadBadge,
  robotArrowForDirection,
  robotCellKey,
  robotCellOffsetX,
  robotCellOffsetY,
  robotClearedHintText,
  robotCoderQuitDialogCopy,
  robotEditErrorText,
  robotFailureText
} from '../../../../main/ets/utils/RobotCoderUiLogic'

export default function RobotCoderUiLogicTest() {
  describe('RobotCoderUiLogic', () => {
    it('quit dialog asks for confirmation with exact copy', 0, () => {
      const copy = robotCoderQuitDialogCopy()
      expect(copy.title).assertEqual('真的不玩了吗？')
      expect(copy.message).assertEqual('确定要结束机器人编程吗？已经获得的星星会保留哦')
      expect(copy.keepLabel).assertEqual('继续玩')
      expect(copy.quitLabel).assertEqual('退出')
    })

    it('head badge shows best stars only when > 0', 0, () => {
      expect(formatRobotCoderHeadBadge(0, 3, 8)).assertEqual('指令 3/8')
      expect(formatRobotCoderHeadBadge(2, 3, 8)).assertEqual('最佳 ⭐2 · 指令 3/8')
    })

    it('robot arrows map directions', 0, () => {
      expect(robotArrowForDirection('N')).assertEqual('↑')
      expect(robotArrowForDirection('E')).assertEqual('→')
      expect(robotArrowForDirection('S')).assertEqual('↓')
      expect(robotArrowForDirection('W')).assertEqual('←')
    })

    it('cell key depends only on position and cell content', 0, () => {
      expect(robotCellKey(1, 2, '💎')).assertEqual('rcell_1_2_💎')
      expect(robotCellKey(1, 2, '')).assertEqual('rcell_1_2_')
      expect(robotCellKey(0, 0, '🤖')).assertEqual('rcell_0_0_🤖')
    })

    it('cell offsets use size + gap', 0, () => {
      expect(robotCellOffsetX(0, 46, 6)).assertEqual(0)
      expect(robotCellOffsetX(2, 46, 6)).assertEqual(104)
      expect(robotCellOffsetY(3, 46, 6)).assertEqual(156)
    })

    it('failure text matches reason and theme wall emoji', 0, () => {
      expect(robotFailureText('hit_wall', '🌳', false)).assertEqual('撞到墙啦 🌳 看看是哪一步走错了？')
      expect(robotFailureText('out_of_bounds', '🧱', false)).assertEqual('撞到墙啦 🧱 看看是哪一步走错了？')
      expect(robotFailureText('incomplete', '🧱', true)).assertEqual('还有宝石没收集到哦')
      expect(robotFailureText('incomplete', '🧱', false)).assertEqual('机器人停下来了，还没走到星星那里')
      expect(robotFailureText('max_ops', '🧱', false)).assertEqual('程序太长了，试试用循环吧')
    })

    it('edit error text uses maxRepeat', 0, () => {
      expect(robotEditErrorText('budget_exhausted', 5)).assertEqual('指令用完啦，可以删掉一条再试试')
      expect(robotEditErrorText('loop_body_full', 5)).assertEqual('循环里最多 4 条指令哦')
      expect(robotEditErrorText('loop_disabled', 5)).assertEqual('这一关还不用循环哦')
      expect(robotEditErrorText('invalid_count', 4)).assertEqual('重复次数要在 2 到 4 之间哦')
      expect(robotEditErrorText('unknown', 5)).assertEqual('这个操作现在不行哦')
    })

    it('cleared hint respects shortest program and single-run condition', 0, () => {
      expect(robotClearedHintText(1, 2, 2)).assertEqual('一次就找到最短程序！')
      expect(robotClearedHintText(2, 2, 2)).assertEqual('用了最短的 2 条指令！下次争取一次就跑对')
      expect(robotClearedHintText(1, 4, 2)).assertEqual('你用了 4 条指令，最少只要 2 条哦')
    })
  })
}
