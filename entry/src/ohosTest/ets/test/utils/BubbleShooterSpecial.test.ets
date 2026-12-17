/**
 * BubbleShooterSpecial / Setup 单元测试
 *
 * 覆盖冰块两发、炸弹炸邻居、彩虹清同色，以及关卡运行时特殊泡泡/目标泡泡不重叠。
 */

import { describe, it, expect } from '@ohos/hypium'
import {
  BubbleResolveResult,
  BubbleSpecialState,
  createBubbleSpecialState,
  resolveBubbleMatches
} from '../../../../main/ets/utils/BubbleShooterLogic'
import {
  BubbleLevelRuntime,
  buildBubbleLevelRuntime
} from '../../../../main/ets/utils/BubbleShooterSetup'
import { BubbleLevelSpec, BUBBLE_SHOOTER_LEVELS } from '../../../../main/ets/utils/BubbleShooterLevels'

function emptyBoard(rows: number): number[][] {
  const board: number[][] = []
  for (let r = 0; r < rows; r++) {
    const len: number = r % 2 === 0 ? 7 : 6
    const row: number[] = []
    for (let c = 0; c < len; c++) {
      row.push(-1)
    }
    board.push(row)
  }
  return board
}

export default function BubbleShooterSpecialTest() {
  describe('BubbleShooterSpecialTest', () => {
    it('ice_breaks_first_then_remains', 0, () => {
      const board: number[][] = emptyBoard(2)
      board[0][0] = 0
      board[0][1] = 0
      board[0][2] = 0
      const specials: BubbleSpecialState = createBubbleSpecialState()
      specials.ice.add('0,1')
      const result: BubbleResolveResult = resolveBubbleMatches(board, 0, 0, 0, specials)
      expect(result.poppedCells.length).assertEqual(2)
      expect(result.iceBrokenCells.length).assertEqual(1)
      expect(board[0][1]).assertEqual(0)
      expect(specials.ice.has('0,1')).assertFalse()
    })

    it('bomb_removes_neighbors', 0, () => {
      const board: number[][] = emptyBoard(2)
      board[0][0] = 0
      board[0][1] = 0
      board[0][2] = 0
      board[1][0] = 1
      board[1][1] = 1
      const specials: BubbleSpecialState = createBubbleSpecialState()
      specials.bomb.add('0,1')
      const result: BubbleResolveResult = resolveBubbleMatches(board, 0, 0, 0, specials)
      expect(result.bombTriggeredCells.length).assertEqual(1)
      expect(result.poppedCells.length).assertEqual(5)
      let hitNeighbor: boolean = false
      for (let i = 0; i < result.poppedCells.length; i++) {
        if (result.poppedCells[i].row === 1 && result.poppedCells[i].col === 0) {
          hitNeighbor = true
        }
      }
      expect(hitNeighbor).assertTrue()
    })

    it('rainbow_clears_same_color_everywhere', 0, () => {
      const board: number[][] = emptyBoard(2)
      board[0][0] = 0
      board[0][1] = 0
      board[0][2] = 0
      // 用 1 色把右侧连到顶，0 色单独挂在下面；彩虹应清掉这个远处的 0
      board[0][5] = 1
      board[0][6] = 1
      board[1][5] = 0
      const specials: BubbleSpecialState = createBubbleSpecialState()
      specials.rainbow.add('0,1')
      const result: BubbleResolveResult = resolveBubbleMatches(board, 0, 0, 0, specials)
      expect(result.rainbowTriggeredCells.length).assertEqual(1)
      expect(result.poppedCells.length).assertEqual(4)
      let hitDistant: boolean = false
      for (let i = 0; i < result.poppedCells.length; i++) {
        if (result.poppedCells[i].row === 1 && result.poppedCells[i].col === 5) {
          hitDistant = true
        }
      }
      expect(hitDistant).assertTrue()
      expect(board[0][5]).assertEqual(1)
    })

    it('runtime_places_specials_and_targets_without_overlap', 0, () => {
      const level: BubbleLevelSpec = BUBBLE_SHOOTER_LEVELS[49] // bs_17_2，含冰/炸弹/彩虹
      const runtime: BubbleLevelRuntime = buildBubbleLevelRuntime(level)
      const specials: BubbleSpecialState = runtime.specials
      expect(specials.ice.size).assertEqual(level.iceCount)
      expect(specials.bomb.size).assertEqual(level.bombCount)
      expect(specials.rainbow.size).assertEqual(level.rainbowCount)
      const allSpecialKeys: Set<string> = new Set<string>()
      specials.ice.forEach((key: string) => {
        allSpecialKeys.add(key)
      })
      specials.bomb.forEach((key: string) => {
        allSpecialKeys.add(key)
      })
      specials.rainbow.forEach((key: string) => {
        allSpecialKeys.add(key)
      })
      expect(runtime.targets.size).assertEqual(level.goalCount)
      runtime.targets.forEach((key: string) => {
        expect(allSpecialKeys.has(key)).assertFalse()
      })
    })

    it('runtime_is_deterministic', 0, () => {
      const level: BubbleLevelSpec = BUBBLE_SHOOTER_LEVELS[49]
      const first: BubbleLevelRuntime = buildBubbleLevelRuntime(level)
      const second: BubbleLevelRuntime = buildBubbleLevelRuntime(level)
      expect(Array.from(first.specials.ice).join('|')).assertEqual(Array.from(second.specials.ice).join('|'))
      expect(Array.from(first.targets).join('|')).assertEqual(Array.from(second.targets).join('|'))
    })
  })
}
