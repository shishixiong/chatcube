/**
 * BubbleShooterSetup - 从关卡表构造运行时盘面
 *
 * 顺序：固定种子盘面 → 特殊泡泡（冰/炸弹/彩虹）→ 目标泡泡（避开特殊泡泡）。
 * 卡片和离线验证脚本共用，保证两边看到的是同一张盘面。
 */

import {
  BubbleLevelSpec
} from './BubbleShooterLevels'
import {
  BubbleRng,
  BubbleSpecialState,
  buildBubbleBoard,
  createBubbleSpecialState
} from './BubbleShooterLogic'
import {
  bubbleGoalNeedsTargets,
  pickBubbleGoalTargets
} from './BubbleShooterGoals'

export interface BubbleLevelRuntime {
  board: number[][]
  specials: BubbleSpecialState
  targets: Set<string>
}

function specialKeySet(specials: BubbleSpecialState): Set<string> {
  const out: Set<string> = new Set<string>()
  specials.ice.forEach((key: string) => {
    out.add(key)
  })
  specials.bomb.forEach((key: string) => {
    out.add(key)
  })
  specials.rainbow.forEach((key: string) => {
    out.add(key)
  })
  return out
}

/** 从初始盘面随机（固定种子）放特殊泡泡；不覆盖已有标记 */
export function pickBubbleSpecials(board: number[][], seed: number, iceCount: number,
  bombCount: number, rainbowCount: number): BubbleSpecialState {
  const specials: BubbleSpecialState = createBubbleSpecialState()
  if (iceCount + bombCount + rainbowCount <= 0) {
    return specials
  }
  const cells: string[] = []
  for (let row = 0; row < board.length; row++) {
    for (let col = 0; col < board[row].length; col++) {
      if (board[row][col] >= 0) {
        cells.push(row.toString() + ',' + col.toString())
      }
    }
  }
  const rng: BubbleRng = new BubbleRng(seed)
  for (let i = cells.length - 1; i > 0; i--) {
    const j: number = Math.floor(rng.next() * (i + 1))
    const tmp: string = cells[i]
    cells[i] = cells[j]
    cells[j] = tmp
  }
  let cursor: number = 0
  for (let i = 0; i < iceCount && cursor < cells.length; i++) {
    specials.ice.add(cells[cursor])
    cursor++
  }
  for (let i = 0; i < bombCount && cursor < cells.length; i++) {
    specials.bomb.add(cells[cursor])
    cursor++
  }
  for (let i = 0; i < rainbowCount && cursor < cells.length; i++) {
    specials.rainbow.add(cells[cursor])
    cursor++
  }
  return specials
}

export function buildBubbleLevelRuntime(level: BubbleLevelSpec): BubbleLevelRuntime {
  const board: number[][] = buildBubbleBoard(level.boardSeed, level.rows, level.colors)
  const specials: BubbleSpecialState = pickBubbleSpecials(
    board,
    level.specialSeed !== 0 ? level.specialSeed : level.boardSeed + 911,
    level.iceCount,
    level.bombCount,
    level.rainbowCount
  )
  let targets: Set<string> = new Set<string>()
  if (bubbleGoalNeedsTargets(level.goal)) {
    targets = pickBubbleGoalTargets(board, level.boardSeed, level.goalCount, specialKeySet(specials))
  }
  return { board: board, specials: specials, targets: targets }
}
