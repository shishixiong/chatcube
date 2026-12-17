/**
 * BubbleShooterGoals - 泡泡龙的关卡目标（纯函数）
 *
 * 目标类型：
 * - clear: 清掉全部泡泡（经典）
 * - limited: 限发数清盘（N 发内清掉全部；N 就是本关泡泡弹预算）
 * - rescue: 救出全部龙蛋（龙蛋是带蛋标记的普通色泡泡，被消掉或掉落都算救出）
 * - stars: 收集全部星星泡泡（星星是带星标记的普通色泡泡）
 *
 * 龙蛋/星星不改匹配规则，只作为“目标泡泡”被消掉/掉落时计数，所以既有 60 关的
 * 清盘解法仍然有效；目标泡泡优先落在最下面两行，孩子更容易看见和打到。
 */

import { BubblePosition, BubbleRng } from './BubbleShooterLogic'

export const BUBBLE_GOAL_CLEAR: string = 'clear'
export const BUBBLE_GOAL_LIMITED: string = 'limited'
export const BUBBLE_GOAL_RESCUE: string = 'rescue'
export const BUBBLE_GOAL_STARS: string = 'stars'

export function bubbleGoalNeedsTargets(goal: string): boolean {
  return goal === BUBBLE_GOAL_RESCUE || goal === BUBBLE_GOAL_STARS
}

export function bubbleGoalDisplayName(goal: string): string {
  if (goal === BUBBLE_GOAL_RESCUE) {
    return '救出龙蛋'
  }
  if (goal === BUBBLE_GOAL_STARS) {
    return '收集星星泡泡'
  }
  if (goal === BUBBLE_GOAL_LIMITED) {
    return '限发数清盘'
  }
  return '清掉全部泡泡'
}

export function bubbleGoalHint(goal: string, goalCount: number, shots: number): string {
  if (goal === BUBBLE_GOAL_RESCUE) {
    return '目标：救出 ' + goalCount.toString() + ' 个龙蛋'
  }
  if (goal === BUBBLE_GOAL_STARS) {
    return '目标：收集 ' + goalCount.toString() + ' 颗星星泡泡'
  }
  if (goal === BUBBLE_GOAL_LIMITED) {
    return '目标：' + shots.toString() + ' 发内清盘'
  }
  return '目标：清掉全部泡泡'
}

export function bubbleGoalWinText(goal: string): string {
  if (goal === BUBBLE_GOAL_RESCUE) {
    return '龙蛋都救出来啦！'
  }
  if (goal === BUBBLE_GOAL_STARS) {
    return '星星泡泡都收集啦！'
  }
  return '泡泡都消掉啦！'
}

/** 顶栏徽章：目标类显示剩余目标，其他显示剩余泡泡 */
export function bubbleGoalHeadBadge(goal: string, goalRemaining: number, goalTotal: number,
  bubblesRemaining: number): string {
  if (goal === BUBBLE_GOAL_RESCUE) {
    return '龙蛋 ' + Math.max(0, goalRemaining).toString() + '/' + goalTotal.toString()
  }
  if (goal === BUBBLE_GOAL_STARS) {
    return '星星 ' + Math.max(0, goalRemaining).toString() + '/' + goalTotal.toString()
  }
  return '泡泡 ' + bubblesRemaining.toString()
}

function cellKey(row: number, col: number): string {
  return row.toString() + ',' + col.toString()
}

/**
 * 从初始盘面挑目标泡泡。优先从最下面两行里随机挑；不够时才向更上面补。
 * excluded 用关卡的特殊泡泡（炸弹/彩虹/冰块）坐标，避免一个泡泡同时是两种特殊含义。
 */
export function pickBubbleGoalTargets(board: number[][], seed: number, count: number,
  excluded: Set<string>): Set<string> {
  const result: Set<string> = new Set<string>()
  if (count <= 0 || board.length === 0) {
    return result
  }
  let lastRow: number = -1
  for (let row = 0; row < board.length; row++) {
    for (let col = 0; col < board[row].length; col++) {
      if (board[row][col] >= 0) {
        lastRow = row
        break
      }
    }
  }
  if (lastRow < 0) {
    return result
  }
  const bottomRowMin: number = Math.max(0, lastRow - 1)
  const preferred: BubblePosition[] = []
  const fallback: BubblePosition[] = []
  for (let row = 0; row < board.length; row++) {
    for (let col = 0; col < board[row].length; col++) {
      if (board[row][col] < 0) {
        continue
      }
      const key: string = cellKey(row, col)
      if (excluded.has(key)) {
        continue
      }
      const pos: BubblePosition = { row: row, col: col }
      if (row >= bottomRowMin) {
        preferred.push(pos)
      } else {
        fallback.push(pos)
      }
    }
  }
  let candidates: BubblePosition[] = preferred
  if (candidates.length < count) {
    candidates = preferred.concat(fallback)
  }
  const rng: BubbleRng = new BubbleRng(seed + 701)
  for (let i = candidates.length - 1; i > 0; i--) {
    const j: number = Math.floor(rng.next() * (i + 1))
    const tmp: BubblePosition = candidates[i]
    candidates[i] = candidates[j]
    candidates[j] = tmp
  }
  const take: number = Math.min(count, candidates.length)
  for (let i = 0; i < take; i++) {
    result.add(cellKey(candidates[i].row, candidates[i].col))
  }
  return result
}
