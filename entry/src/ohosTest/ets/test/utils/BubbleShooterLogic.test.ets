/**
 * BubbleShooterLogic 单元测试
 *
 * 覆盖固定种子盘面、蜂窝格行长度、消除/悬空掉落、几何、小提示与星级公式。
 * 关卡的完整「小提示通关」由离线脚本验证；这里只验证不耗时的纯函数边界。
 */

import { describe, it, expect } from '@ohos/hypium'
import {
  BubbleGeometry,
  BubbleHint,
  BubblePoint,
  BubbleResolveResult,
  bubbleNeighborCells,
  bubbleRowLength,
  buildBubbleBoard,
  computeBubbleGeometry,
  computeBubbleShooterStars,
  countBubbles,
  findBestBubbleShot,
  findBubbleBounceIndices,
  pickBubbleColor,
  resolveBubbleMatches,
  BubbleRng
} from '../../../../main/ets/utils/BubbleShooterLogic'
import {
  BubbleLevelSpec,
  BUBBLE_SHOOTER_LEVELS,
  levelsOfBubbleDifficulty
} from '../../../../main/ets/utils/BubbleShooterLevels'

function maxSameColorGroup(board: number[][]): number {
  const seen: Set<string> = new Set<string>()
  let maxGroup: number = 0
  for (let row = 0; row < board.length; row++) {
    for (let col = 0; col < board[row].length; col++) {
      if (board[row][col] < 0) {
        continue
      }
      const key: string = row.toString() + ',' + col.toString()
      if (seen.has(key)) {
        continue
      }
      const color: number = board[row][col]
      const queue: number[][] = []
      queue.push([row, col])
      seen.add(key)
      let head: number = 0
      let size: number = 0
      while (head < queue.length) {
        const cur: number[] = queue[head]
        head++
        size++
        const neighbors = bubbleNeighborCells(cur[0], cur[1])
        for (let i = 0; i < neighbors.length; i++) {
          const nr: number = neighbors[i].row
          const nc: number = neighbors[i].col
          if (nr < 0 || nr >= board.length || nc < 0 || nc >= board[nr].length) {
            continue
          }
          if (board[nr][nc] !== color) {
            continue
          }
          const nk: string = nr.toString() + ',' + nc.toString()
          if (seen.has(nk)) {
            continue
          }
          seen.add(nk)
          queue.push([nr, nc])
        }
      }
      if (size > maxGroup) {
        maxGroup = size
      }
    }
  }
  return maxGroup
}

export default function BubbleShooterLogicTest() {
  describe('BubbleShooterLogicTest', () => {
    it('row_length_alternates_7_and_6', 0, () => {
      expect(bubbleRowLength(0)).assertEqual(7)
      expect(bubbleRowLength(1)).assertEqual(6)
      expect(bubbleRowLength(2)).assertEqual(7)
    })

    it('fixed_seed_board_is_deterministic', 0, () => {
      const board: number[][] = buildBubbleBoard(54, 2, 3)
      expect(board.length).assertEqual(2)
      expect(board[0].length).assertEqual(7)
      expect(board[1].length).assertEqual(6)
      expect(board[0].join('')).assertEqual('0101021')
      expect(board[1].join('')).assertEqual('221021')
      const again: number[][] = buildBubbleBoard(54, 2, 3)
      expect(again[0].join('')).assertEqual(board[0].join(''))
      expect(again[1].join('')).assertEqual(board[1].join(''))
    })

    it('all_level_initial_boards_have_no_ready_triple', 0, () => {
      for (let i = 0; i < BUBBLE_SHOOTER_LEVELS.length; i++) {
        const level: BubbleLevelSpec = BUBBLE_SHOOTER_LEVELS[i]
        const board: number[][] = buildBubbleBoard(level.boardSeed, level.rows, level.colors)
        expect(board.length).assertEqual(level.rows)
        expect(maxSameColorGroup(board) <= 2).assertTrue()
      }
    })

    it('three_same_color_pop_and_disconnected_bubble_falls', 0, () => {
      // (0,0)(0,1)(1,0) 是三连；下方 (2,0) 只靠 (1,0) 支撑，消除后必须掉落
      const board: number[][] = [
        [0, 0, -1, -1, -1, -1, -1],
        [0, -1, -1, -1, -1, -1],
        [1, -1, -1, -1, -1, -1, -1]
      ]
      const result: BubbleResolveResult = resolveBubbleMatches(board, 0, 0, 0)
      expect(result.poppedCells.length).assertEqual(3)
      expect(result.floatingCells.length).assertEqual(1)
      expect(countBubbles(board)).assertEqual(0)
      expect(board.length).assertEqual(0)
    })

    it('two_same_color_do_not_pop', 0, () => {
      const board: number[][] = [
        [0, 0, -1, -1, -1, -1, -1]
      ]
      const result: BubbleResolveResult = resolveBubbleMatches(board, 0, 0, 0)
      expect(result.poppedCells.length).assertEqual(0)
      expect(result.floatingCells.length).assertEqual(0)
      expect(board[0][0]).assertEqual(0)
    })

    it('geometry_fits_initial_rows_and_shooter', 0, () => {
      const geo: BubbleGeometry = computeBubbleGeometry(360, 640, 5)
      expect(geo.radius > 10).assertTrue()
      expect(geo.rowHeight > geo.radius).assertTrue()
      expect(geo.maxSafeRow >= 4).assertTrue()
      expect(geo.shooterY > geo.dangerY).assertTrue()
    })

    it('bounce_indices_detect_left_and_right_walls', 0, () => {
      const geo: BubbleGeometry = {
        radius: 10, rowHeight: 17.32, left: 0, right: 100, top: 0,
        width: 100, height: 200, shooterX: 50, shooterY: 150,
        dangerY: 120, maxSafeRow: 2
      }
      const path: BubblePoint[] = [
        { x: 50, y: 150 },
        { x: 30, y: 130 },
        { x: 10, y: 110 },
        { x: 30, y: 90 },
        { x: 60, y: 60 },
        { x: 90, y: 30 },
        { x: 70, y: 10 }
      ]
      const indices: number[] = findBubbleBounceIndices(path, geo)
      expect(indices.length).assertEqual(2)
      expect(indices[0]).assertEqual(2)
      expect(indices[1]).assertEqual(5)
    })

    it('hint_finder_returns_a_valid_shot', 0, () => {
      const level: BubbleLevelSpec = BUBBLE_SHOOTER_LEVELS[0]
      const board: number[][] = buildBubbleBoard(level.boardSeed, level.rows, level.colors)
      const geo: BubbleGeometry = computeBubbleGeometry(360, 640, level.rows)
      const rng: BubbleRng = new BubbleRng(level.queueSeed)
      const color: number = pickBubbleColor(board, level.colors, rng)
      const hint: BubbleHint = findBestBubbleShot(board, color, geo)
      expect(hint.found).assertTrue()
      expect(hint.snapRow >= 0).assertTrue()
    })

    it('star_formula_is_one_per_passed_level', 0, () => {
      expect(computeBubbleShooterStars(true, 1)).assertEqual(1)
      expect(computeBubbleShooterStars(true, 3)).assertEqual(3)
      expect(computeBubbleShooterStars(true, 0)).assertEqual(0)
      expect(computeBubbleShooterStars(false, 2)).assertEqual(0)
      expect(computeBubbleShooterStars(false, 0)).assertEqual(0)
    })

    it('has_20_difficulties_with_3_levels_each', 0, () => {
      expect(BUBBLE_SHOOTER_LEVELS.length).assertEqual(60)
      for (let difficulty = 1; difficulty <= 20; difficulty++) {
        expect(levelsOfBubbleDifficulty(difficulty).length).assertEqual(3)
      }
    })
  })
}
