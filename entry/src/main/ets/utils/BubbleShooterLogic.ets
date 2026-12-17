/**
 * BubbleShooterLogic - 泡泡龙的纯逻辑层（不依赖 ArkUI，可单测/可在 Node 里跑）
 *
 * 规则：
 * - 棋盘是 7 列的蜂窝格：偶数行 7 格，奇数行 6 格，奇数行整体右移半个泡泡。
 * - 子弹从底部发射，左右墙可反弹，顶部天花板可粘。
 * - 子弹碰到泡泡后，吸附到它旁边最近的空格。
 * - 吸附后，与它相连的同色泡泡 >= 3 个就消除；消除后，不再与顶部相连的泡泡
 *   全部掉落（悬空奖励）。
 * - 泡泡可能向下生长；落在最下面一行时，如果越过危险线就判负。
 * - 星星：每通过一关 1 颗；放弃/没通关 0 颗（难度不影响单关星数）。
 *
 * 这里的「确定性」是刻意设计的：同一盘面 + 同一角度永远得到同一落点、同一组消除。
 * 小提示、瞄准虚线和真实发射都走同一套 simulate/apply，孩子看到的就是会发生的事。
 */

export const BUBBLE_COLUMNS: number = 7
export const BUBBLE_MAX_ANGLE: number = 1.25
/** 底部泡泡龙/危险线预留的高度（单位：半径） */
const SHOOTER_HEIGHT_FACTOR: number = 6.2
const SHOOTER_DANGER_GAP_FACTOR: number = 2.4
const BUBBLE_MAX_RADIUS: number = 36
const BUBBLE_MIN_RADIUS: number = 14
/** 小提示采样角度数（从 -MAX_ANGLE 到 +MAX_ANGLE 等距） */
export const BUBBLE_HINT_SAMPLES: number = 72
/** 子弹每步移动 radius/6，足够密，不会穿过泡泡 */
const SHOT_STEP_DIVISOR: number = 6
const SHOT_MAX_STEPS: number = 5000

/**
 * mulberry32 伪随机。与离线关卡验证脚本使用同一算法，
 * 换算法会导致关卡种子产出完全不同的盘面（seed 白选了）。
 */
export class BubbleRng {
  private state: number

  constructor(seed: number) {
    this.state = seed | 0
  }

  next(): number {
    this.state = (this.state + 0x6D2B79F5) | 0
    let t: number = this.state
    t = Math.imul(t ^ (t >>> 15), t | 1)
    t = t ^ (t + Math.imul(t ^ (t >>> 7), t | 61))
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

export interface BubblePosition {
  row: number
  col: number
}

/** 被消除/掉落的泡泡：带原颜色，用于播放爆散/掉落动画 */
export interface BubbleCellRef {
  row: number
  col: number
  color: number
}

/** 泡泡龙的板面特殊标记：冰块 / 炸弹 / 彩虹（都用行列 key 表示） */
export interface BubbleSpecialState {
  ice: Set<string>
  bomb: Set<string>
  rainbow: Set<string>
}

export function createBubbleSpecialState(): BubbleSpecialState {
  return { ice: new Set<string>(), bomb: new Set<string>(), rainbow: new Set<string>() }
}

export function cloneBubbleSpecialState(state: BubbleSpecialState | undefined): BubbleSpecialState {
  const out: BubbleSpecialState = createBubbleSpecialState()
  if (state === undefined) {
    return out
  }
  state.ice.forEach((key: string) => {
    out.ice.add(key)
  })
  state.bomb.forEach((key: string) => {
    out.bomb.add(key)
  })
  state.rainbow.forEach((key: string) => {
    out.rainbow.add(key)
  })
  return out
}

export interface BubbleGeometry {
  radius: number
  rowHeight: number
  left: number
  right: number
  top: number
  width: number
  height: number
  shooterX: number
  shooterY: number
  dangerY: number
  /** 最下面安全行 index；大于它的新落点会判负 */
  maxSafeRow: number
}

export interface BubblePoint {
  x: number
  y: number
}

export interface BubbleShotSimulation {
  valid: boolean
  path: BubblePoint[]
  snapRow: number
  snapCol: number
}

export interface BubbleShotResult {
  valid: boolean
  path: BubblePoint[]
  snapRow: number
  snapCol: number
  placedRow: number
  placedCol: number
  sameNeighbors: number
  poppedCells: BubbleCellRef[]
  floatingCells: BubbleCellRef[]
  poppedCount: number
  floatingCount: number
  overflow: boolean
  misfire: boolean
  bubblesLeft: number
  iceBrokenCells: BubbleCellRef[]
  bombTriggeredCells: BubbleCellRef[]
  rainbowTriggeredCells: BubbleCellRef[]
}

export interface BubbleResolveResult {
  poppedCells: BubbleCellRef[]
  floatingCells: BubbleCellRef[]
  iceBrokenCells: BubbleCellRef[]
  bombTriggeredCells: BubbleCellRef[]
  rainbowTriggeredCells: BubbleCellRef[]
}

export interface BubbleHint {
  found: boolean
  angle: number
  snapRow: number
  snapCol: number
  poppedCount: number
  floatingCount: number
  sameNeighbors: number
  iceBrokenCount: number
  score: number
}

/** 偶数行 7 格，奇数行 6 格（奇数行在坐标上右移半个泡泡） */
export function bubbleRowLength(row: number): number {
  return BUBBLE_COLUMNS - (row % 2 === 1 ? 1 : 0)
}

export function bubbleCellX(row: number, col: number, geo: BubbleGeometry): number {
  const offset: number = row % 2 === 1 ? 2 * geo.radius : geo.radius
  return geo.left + offset + 2 * geo.radius * col
}

export function bubbleCellY(row: number, geo: BubbleGeometry): number {
  return geo.top + geo.radius + row * geo.rowHeight
}

/** 计算棋盘几何。initialRows 只用来给初始盘面 + 底部大炮/危险线留出高度 */
export function computeBubbleGeometry(width: number, height: number, initialRows: number): BubbleGeometry {
  if (width <= 0 || height <= 0 || initialRows <= 0) {
    return {
      radius: 0,
      rowHeight: 0,
      left: 0,
      right: 0,
      top: 0,
      width: width > 0 ? width : 0,
      height: height > 0 ? height : 0,
      shooterX: width > 0 ? width / 2 : 0,
      shooterY: 0,
      dangerY: 0,
      maxSafeRow: 0
    }
  }
  const maxByWidth: number = Math.min(width / (2 * BUBBLE_COLUMNS), 40)
  const heightFactor: number = 2 + 1.732 * (initialRows - 1) + SHOOTER_HEIGHT_FACTOR
  const maxByHeight: number = (height - 4) / heightFactor
  let radius: number = Math.max(BUBBLE_MIN_RADIUS, Math.min(maxByWidth, maxByHeight, BUBBLE_MAX_RADIUS))
  if (!Number.isFinite(radius) || radius <= 0) {
    radius = BUBBLE_MIN_RADIUS
  }
  const boardWidth: number = 2 * radius * BUBBLE_COLUMNS
  const left: number = (width - boardWidth) / 2
  const rowHeight: number = Math.sqrt(3) * radius
  const shooterX: number = width / 2
  const shooterY: number = height - 3.8 * radius - 4
  const dangerY: number = shooterY - SHOOTER_DANGER_GAP_FACTOR * radius
  const maxSafeRow: number = Math.floor((dangerY - 2 * radius) / rowHeight)
  return {
    radius: radius,
    rowHeight: rowHeight,
    left: left,
    right: left + boardWidth,
    top: 0,
    width: width,
    height: height,
    shooterX: shooterX,
    shooterY: shooterY,
    dangerY: dangerY,
    maxSafeRow: maxSafeRow
  }
}

/** 按固定种子生成初始盘面（与关卡表的 seed 一一对应） */
export function buildBubbleBoard(seed: number, rows: number, colors: number): number[][] {
  const rng: BubbleRng = new BubbleRng(seed)
  const safeRows: number = Math.max(1, Math.floor(rows))
  const safeColors: number = Math.max(1, Math.floor(colors))
  const board: number[][] = []
  for (let row = 0; row < safeRows; row++) {
    const len: number = bubbleRowLength(row)
    const cells: number[] = []
    for (let col = 0; col < len; col++) {
      cells.push(Math.floor(rng.next() * safeColors))
    }
    board.push(cells)
  }
  return board
}

export function countBubbles(board: number[][]): number {
  let count: number = 0
  for (let row = 0; row < board.length; row++) {
    for (let col = 0; col < board[row].length; col++) {
      if (board[row][col] >= 0) {
        count++
      }
    }
  }
  return count
}

export function countBubbleColor(board: number[][], color: number): number {
  let count: number = 0
  for (let row = 0; row < board.length; row++) {
    for (let col = 0; col < board[row].length; col++) {
      if (board[row][col] === color) {
        count++
      }
    }
  }
  return count
}

export function hasBubbleColor(board: number[][], color: number): boolean {
  for (let row = 0; row < board.length; row++) {
    for (let col = 0; col < board[row].length; col++) {
      if (board[row][col] === color) {
        return true
      }
    }
  }
  return false
}

/**
 * 下一颗泡泡可选的颜色：优先只挑「还剩至少 2 个」的颜色（这样一发就能凑成 3 个），
 * 没有这样的颜色时才退回任意场上颜色。
 * 这是给 5-9 岁的适配：不让孩子拿到一个场上根本不存在的废颜色。
 */
export function bubbleColorCandidates(board: number[][], colorCount: number): number[] {
  const counts: number[] = []
  for (let i = 0; i < colorCount; i++) {
    counts.push(0)
  }
  for (let row = 0; row < board.length; row++) {
    for (let col = 0; col < board[row].length; col++) {
      const color: number = board[row][col]
      if (color >= 0 && color < colorCount) {
        counts[color]++
      }
    }
  }
  const pairs: number[] = []
  const any: number[] = []
  for (let color = 0; color < colorCount; color++) {
    if (counts[color] >= 2) {
      pairs.push(color)
    }
    if (counts[color] > 0) {
      any.push(color)
    }
  }
  return pairs.length > 0 ? pairs : any
}

export function pickBubbleColor(board: number[][], colorCount: number, rng: BubbleRng): number {
  const candidates: number[] = bubbleColorCandidates(board, colorCount)
  if (candidates.length === 0) {
    return Math.floor(rng.next() * Math.max(1, colorCount))
  }
  const index: number = Math.floor(rng.next() * candidates.length)
  return candidates[index]
}

export function cloneBubbleBoard(board: number[][]): number[][] {
  const copy: number[][] = []
  for (let row = 0; row < board.length; row++) {
    const cells: number[] = []
    for (let col = 0; col < board[row].length; col++) {
      cells.push(board[row][col])
    }
    copy.push(cells)
  }
  return copy
}

/** 6 个蜂窝邻居（顺序不影响结果，只影响 BFS 访问顺序） */
export function bubbleNeighborCells(row: number, col: number): BubblePosition[] {
  let offsets: number[]
  if (row % 2 === 1) {
    offsets = [0, -1, 0, 1, -1, 0, -1, 1, 1, 0, 1, 1]
  } else {
    offsets = [0, -1, 0, 1, -1, -1, -1, 0, 1, -1, 1, 0]
  }
  const out: BubblePosition[] = []
  for (let i = 0; i < 6; i++) {
    out.push({ row: row + offsets[i * 2], col: col + offsets[i * 2 + 1] })
  }
  return out
}

function boardCellOccupied(board: number[][], row: number, col: number): boolean {
  if (row < 0 || row >= board.length) {
    return false
  }
  if (col < 0 || col >= board[row].length) {
    return false
  }
  return board[row][col] >= 0
}

function ensureBubbleRowExists(board: number[][], row: number): void {
  while (board.length <= row) {
    const len: number = bubbleRowLength(board.length)
    const cells: number[] = []
    for (let i = 0; i < len; i++) {
      cells.push(-1)
    }
    board.push(cells)
  }
}

function trimTrailingEmptyRows(board: number[][]): void {
  while (board.length > 0) {
    const last: number[] = board[board.length - 1]
    let occupied: boolean = false
    for (let i = 0; i < last.length; i++) {
      if (last[i] >= 0) {
        occupied = true
        break
      }
    }
    if (occupied) {
      break
    }
    board.pop()
  }
}

function bubbleCellKey(row: number, col: number): string {
  return row.toString() + ',' + col.toString()
}

/** 标记一个格子进入消除集合；炸弹/彩虹炸到的冰块也直接移除，所以顺手删冰标记 */
function enqueueRemovedCell(board: number[][], removedSet: Set<string>,
  removedOrder: BubblePosition[], specials: BubbleSpecialState | undefined,
  row: number, col: number): void {
  if (row < 0 || row >= board.length || col < 0 || col >= board[row].length) {
    return
  }
  if (board[row][col] < 0) {
    return
  }
  const key: string = bubbleCellKey(row, col)
  if (removedSet.has(key)) {
    return
  }
  removedSet.add(key)
  removedOrder.push({ row: row, col: col })
  if (specials !== undefined) {
    specials.ice.delete(key)
  }
}

/** 从顶行连通；剩下的就是悬空泡泡，直接清掉并返回 */
function collectFloatingCells(board: number[][]): BubbleCellRef[] {
  const connected: Set<string> = new Set<string>()
  const queue: BubblePosition[] = []
  if (board.length > 0) {
    for (let c = 0; c < board[0].length; c++) {
      if (board[0][c] >= 0) {
        connected.add('0,' + c.toString())
        queue.push({ row: 0, col: c })
      }
    }
  }
  let head: number = 0
  while (head < queue.length) {
    const cur: BubblePosition = queue[head]
    head++
    const neighbors: BubblePosition[] = bubbleNeighborCells(cur.row, cur.col)
    for (let i = 0; i < neighbors.length; i++) {
      const nr: number = neighbors[i].row
      const nc: number = neighbors[i].col
      if (nr < 0 || nr >= board.length || nc < 0 || nc >= board[nr].length) {
        continue
      }
      if (board[nr][nc] < 0) {
        continue
      }
      const key: string = bubbleCellKey(nr, nc)
      if (connected.has(key)) {
        continue
      }
      connected.add(key)
      queue.push({ row: nr, col: nc })
    }
  }
  const floatingCells: BubbleCellRef[] = []
  for (let r = 0; r < board.length; r++) {
    for (let c = 0; c < board[r].length; c++) {
      if (board[r][c] < 0) {
        continue
      }
      const key: string = bubbleCellKey(r, c)
      if (connected.has(key)) {
        continue
      }
      floatingCells.push({ row: r, col: c, color: board[r][c] })
      board[r][c] = -1
    }
  }
  trimTrailingEmptyRows(board)
  return floatingCells
}

/**
 * 在 (row,col) 放下一颗 color 后，消掉相连的同色组（>=3），并清掉所有悬空泡泡。
 * 支持特殊的板面标记：
 * - 冰块：参与同色组时先碎冰（本发不消掉它），下一发再消；炸弹/彩虹可以连同冰块一起清掉。
 * - 炸弹：被消掉时炸掉周围 6 个邻居（可连锁炸弹/彩虹）。
 * - 彩虹：被消掉时清掉场上所有同色泡泡（可连锁）。
 * 所有传入的 specials 会被原地更新（碎冰、移除已消失标记）。
 */
export function resolveBubbleMatches(board: number[][], row: number, col: number,
  color: number, specials?: BubbleSpecialState): BubbleResolveResult {
  const group: BubblePosition[] = []
  const groupSeen: Set<string> = new Set<string>()
  const groupQueue: BubblePosition[] = []
  groupSeen.add(bubbleCellKey(row, col))
  groupQueue.push({ row: row, col: col })
  let head: number = 0
  while (head < groupQueue.length) {
    const cur: BubblePosition = groupQueue[head]
    head++
    group.push({ row: cur.row, col: cur.col })
    const neighbors: BubblePosition[] = bubbleNeighborCells(cur.row, cur.col)
    for (let i = 0; i < neighbors.length; i++) {
      const nr: number = neighbors[i].row
      const nc: number = neighbors[i].col
      if (nr < 0 || nr >= board.length || nc < 0 || nc >= board[nr].length) {
        continue
      }
      if (board[nr][nc] !== color) {
        continue
      }
      const key: string = bubbleCellKey(nr, nc)
      if (groupSeen.has(key)) {
        continue
      }
      groupSeen.add(key)
      groupQueue.push({ row: nr, col: nc })
    }
  }
  if (group.length < 3) {
    return {
      poppedCells: [],
      floatingCells: [],
      iceBrokenCells: [],
      bombTriggeredCells: [],
      rainbowTriggeredCells: []
    }
  }

  const iceBrokenCells: BubbleCellRef[] = []
  const bombTriggeredCells: BubbleCellRef[] = []
  const rainbowTriggeredCells: BubbleCellRef[] = []
  const removedSet: Set<string> = new Set<string>()
  const removedOrder: BubblePosition[] = []

  for (let i = 0; i < group.length; i++) {
    const gr: number = group[i].row
    const gc: number = group[i].col
    const key: string = bubbleCellKey(gr, gc)
    if (specials !== undefined && specials.ice.has(key)) {
      // 第一发只碎冰，泡泡保留
      iceBrokenCells.push({ row: gr, col: gc, color: board[gr][gc] })
      specials.ice.delete(key)
      continue
    }
    removedSet.add(key)
    removedOrder.push({ row: gr, col: gc })
  }

  // 处理炸弹/彩虹；removedOrder 只追加不重复，直接当队列用
  head = 0
  while (head < removedOrder.length) {
    const cur: BubblePosition = removedOrder[head]
    head++
    const key: string = bubbleCellKey(cur.row, cur.col)
    if (specials === undefined) {
      continue
    }
    if (specials.bomb.has(key)) {
      bombTriggeredCells.push({ row: cur.row, col: cur.col, color: board[cur.row][cur.col] })
      const neighbors: BubblePosition[] = bubbleNeighborCells(cur.row, cur.col)
      for (let i = 0; i < neighbors.length; i++) {
        enqueueRemovedCell(board, removedSet, removedOrder, specials,
          neighbors[i].row, neighbors[i].col)
      }
    }
    if (specials.rainbow.has(key)) {
      const waveColor: number = board[cur.row][cur.col]
      rainbowTriggeredCells.push({ row: cur.row, col: cur.col, color: waveColor })
      for (let r = 0; r < board.length; r++) {
        for (let c = 0; c < board[r].length; c++) {
          if (board[r][c] === waveColor) {
            enqueueRemovedCell(board, removedSet, removedOrder, specials, r, c)
          }
        }
      }
    }
  }

  const poppedCells: BubbleCellRef[] = []
  for (let i = 0; i < removedOrder.length; i++) {
    const pr: number = removedOrder[i].row
    const pc: number = removedOrder[i].col
    const colorNow: number = board[pr][pc]
    poppedCells.push({ row: pr, col: pc, color: colorNow })
    board[pr][pc] = -1
    if (specials !== undefined) {
      const key: string = bubbleCellKey(pr, pc)
      specials.ice.delete(key)
      specials.bomb.delete(key)
      specials.rainbow.delete(key)
    }
  }

  const floatingCells: BubbleCellRef[] = collectFloatingCells(board)
  if (specials !== undefined) {
    for (let i = 0; i < floatingCells.length; i++) {
      const key: string = bubbleCellKey(floatingCells[i].row, floatingCells[i].col)
      specials.ice.delete(key)
      specials.bomb.delete(key)
      specials.rainbow.delete(key)
    }
  }
  return {
    poppedCells: poppedCells,
    floatingCells: floatingCells,
    iceBrokenCells: iceBrokenCells,
    bombTriggeredCells: bombTriggeredCells,
    rainbowTriggeredCells: rainbowTriggeredCells
  }
}

/** 找到第一个碰撞的泡泡；阈值与离线验证脚本一致（2r - 0.6） */
function findHitBubble(board: number[][], x: number, y: number,
  geo: BubbleGeometry): BubblePosition | null {
  const threshold: number = 2 * geo.radius - 0.6
  let bestDistSq: number = threshold * threshold
  let bestRow: number = -1
  let bestCol: number = -1
  for (let row = 0; row < board.length; row++) {
    for (let col = 0; col < board[row].length; col++) {
      if (board[row][col] < 0) {
        continue
      }
      const cx: number = bubbleCellX(row, col, geo)
      const cy: number = bubbleCellY(row, geo)
      const dx: number = x - cx
      const dy: number = y - cy
      const distSq: number = dx * dx + dy * dy
      if (distSq < bestDistSq) {
        bestDistSq = distSq
        bestRow = row
        bestCol = col
      }
    }
  }
  if (bestRow < 0) {
    return null
  }
  return { row: bestRow, col: bestCol }
}

/**
 * 找到子弹该吸附到的空格。
 * - 撞天花板：第 0 行离落点最近的空格。
 * - 撞泡泡：该泡泡的 6 个邻居中，离落点最近的空格（允许在最后一行下面新长一行）。
 * - 兜底：所有「挨着已有泡泡的空格」里找最近的。
 */
function findSnapCell(board: number[][], hitRow: number, hitCol: number, hitTop: boolean,
  x: number, y: number, geo: BubbleGeometry): BubblePosition | null {
  const rows: number = board.length
  let bestRow: number = -1
  let bestCol: number = -1
  let bestDistSq: number = 1e30

  if (hitTop) {
    if (rows > 0) {
      for (let col = 0; col < bubbleRowLength(0); col++) {
        if (col < board[0].length && board[0][col] >= 0) {
          continue
        }
        const cx: number = bubbleCellX(0, col, geo)
        const cy: number = bubbleCellY(0, geo)
        const dx: number = x - cx
        const dy: number = y - cy
        const distSq: number = dx * dx + dy * dy
        if (distSq < bestDistSq) {
          bestDistSq = distSq
          bestRow = 0
          bestCol = col
        }
      }
    }
  } else if (hitRow >= 0 && hitCol >= 0) {
    const neighbors: BubblePosition[] = bubbleNeighborCells(hitRow, hitCol)
    for (let i = 0; i < neighbors.length; i++) {
      const nr: number = neighbors[i].row
      const nc: number = neighbors[i].col
      if (nr < 0 || nr > rows) {
        continue
      }
      if (nc < 0 || nc >= bubbleRowLength(nr)) {
        continue
      }
      if (nr < rows && board[nr][nc] >= 0) {
        continue
      }
      const cx: number = bubbleCellX(nr, nc, geo)
      const cy: number = bubbleCellY(nr, geo)
      const dx: number = x - cx
      const dy: number = y - cy
      const distSq: number = dx * dx + dy * dy
      if (distSq < bestDistSq) {
        bestDistSq = distSq
        bestRow = nr
        bestCol = nc
      }
    }
  }

  if (bestRow >= 0) {
    return { row: bestRow, col: bestCol }
  }

  // 兜底：找任意一个挨着已有泡泡的空格
  const maxRow: number = rows + 1
  for (let r = 0; r <= maxRow; r++) {
    const len: number = bubbleRowLength(r)
    for (let c = 0; c < len; c++) {
      if (r < rows && board[r][c] >= 0) {
        continue
      }
      let adjacent: boolean = r === 0
      if (!adjacent) {
        const neighbors: BubblePosition[] = bubbleNeighborCells(r, c)
        for (let i = 0; i < neighbors.length; i++) {
          if (boardCellOccupied(board, neighbors[i].row, neighbors[i].col)) {
            adjacent = true
            break
          }
        }
      }
      if (!adjacent) {
        continue
      }
      const cx: number = bubbleCellX(r, c, geo)
      const cy: number = bubbleCellY(r, geo)
      const dx: number = x - cx
      const dy: number = y - cy
      const distSq: number = dx * dx + dy * dy
      if (distSq < bestDistSq) {
        bestDistSq = distSq
        bestRow = r
        bestCol = c
      }
    }
  }
  if (bestRow < 0) {
    return null
  }
  return { row: bestRow, col: bestCol }
}

/** 只模拟轨迹与落点，不改变棋盘（用于瞄准虚线和预判落点） */
export function simulateBubbleShot(board: number[][], angle: number,
  geo: BubbleGeometry): BubbleShotSimulation {
  const path: BubblePoint[] = []
  if (geo.radius <= 0) {
    return { valid: false, path: path, snapRow: -1, snapCol: -1 }
  }
  const step: number = geo.radius / SHOT_STEP_DIVISOR
  let x: number = geo.shooterX
  let y: number = geo.shooterY
  let dx: number = Math.sin(angle)
  let dy: number = -Math.cos(angle)
  path.push({ x: x, y: y })
  let hitRow: number = -1
  let hitCol: number = -1
  let hitTop: boolean = false
  let stopped: boolean = false

  for (let i = 0; i < SHOT_MAX_STEPS; i++) {
    let nx: number = x + dx * step
    let ny: number = y + dy * step
    if (nx < geo.left + geo.radius) {
      nx = geo.left + geo.radius
      dx = -dx
    } else if (nx > geo.right - geo.radius) {
      nx = geo.right - geo.radius
      dx = -dx
    }
    if (ny <= geo.radius + geo.top) {
      ny = geo.radius + geo.top
      x = nx
      y = ny
      path.push({ x: x, y: y })
      hitTop = true
      stopped = true
      break
    }
    const hit: BubblePosition | null = findHitBubble(board, nx, ny, geo)
    if (hit !== null) {
      hitRow = hit.row
      hitCol = hit.col
      stopped = true
      break
    }
    x = nx
    y = ny
    path.push({ x: x, y: y })
  }

  if (!stopped) {
    return { valid: false, path: path, snapRow: -1, snapCol: -1 }
  }
  const snap: BubblePosition | null = findSnapCell(board, hitRow, hitCol, hitTop, x, y, geo)
  if (snap === null) {
    return { valid: false, path: path, snapRow: -1, snapCol: -1 }
  }
  return { valid: true, path: path, snapRow: snap.row, snapCol: snap.col }
}

function invalidShotResult(path: BubblePoint[], bubblesLeft: number): BubbleShotResult {
  return {
    valid: false,
    path: path,
    snapRow: -1,
    snapCol: -1,
    placedRow: -1,
    placedCol: -1,
    sameNeighbors: 0,
    poppedCells: [],
    floatingCells: [],
    poppedCount: 0,
    floatingCount: 0,
    overflow: false,
    misfire: false,
    bubblesLeft: bubblesLeft,
    iceBrokenCells: [],
    bombTriggeredCells: [],
    rainbowTriggeredCells: []
  }
}

/**
 * 真实发射：模拟轨迹 → 吸附 → 消除/掉落 → 修剪空行。
 * 直接修改传入的 board。
 */
export function applyBubbleShot(board: number[][], color: number, angle: number,
  geo: BubbleGeometry, specials?: BubbleSpecialState): BubbleShotResult {
  const sim: BubbleShotSimulation = simulateBubbleShot(board, angle, geo)
  if (!sim.valid) {
    return invalidShotResult(sim.path, countBubbles(board))
  }
  const row: number = sim.snapRow
  const col: number = sim.snapCol
  let sameNeighbors: number = 0
  const neighbors: BubblePosition[] = bubbleNeighborCells(row, col)
  for (let i = 0; i < neighbors.length; i++) {
    const nr: number = neighbors[i].row
    const nc: number = neighbors[i].col
    if (nr < 0 || nr >= board.length || nc < 0 || nc >= board[nr].length) {
      continue
    }
    if (board[nr][nc] === color) {
      sameNeighbors++
    }
  }
  ensureBubbleRowExists(board, row)
  board[row][col] = color
  const resolved: BubbleResolveResult = resolveBubbleMatches(board, row, col, color, specials)
  const poppedCount: number = resolved.poppedCells.length
  const floatingCount: number = resolved.floatingCells.length
  return {
    valid: true,
    path: sim.path,
    snapRow: row,
    snapCol: col,
    placedRow: row,
    placedCol: col,
    sameNeighbors: sameNeighbors,
    poppedCells: resolved.poppedCells,
    floatingCells: resolved.floatingCells,
    poppedCount: poppedCount,
    floatingCount: floatingCount,
    overflow: row > geo.maxSafeRow,
    misfire: poppedCount === 0,
    bubblesLeft: countBubbles(board),
    iceBrokenCells: resolved.iceBrokenCells,
    bombTriggeredCells: resolved.bombTriggeredCells,
    rainbowTriggeredCells: resolved.rainbowTriggeredCells
  }
}

/**
 * 从轨迹里找出「碰到左右墙」的索引，给撞墙音效用。
 * 只认方向折返的墙点；落点（吸附格中心）不在传入轨迹里，避免把贴墙泡泡误判成反弹。
 */
export function findBubbleBounceIndices(path: BubblePoint[], geo: BubbleGeometry): number[] {
  const out: number[] = []
  if (path.length < 3 || geo.radius <= 0) {
    return out
  }
  const leftWall: number = geo.left + geo.radius
  const rightWall: number = geo.right - geo.radius
  const eps: number = 0.05
  for (let i = 1; i < path.length - 1; i++) {
    const x: number = path[i].x
    const prevX: number = path[i - 1].x
    const nextX: number = path[i + 1].x
    if (Math.abs(x - leftWall) <= eps && prevX > x + eps && nextX > x + eps) {
      out.push(i)
    } else if (Math.abs(x - rightWall) <= eps && prevX < x - eps && nextX < x - eps) {
      out.push(i)
    }
  }
  return out
}

/** 小提示：在 73 个候选角度中，选出「当枪消得最多，否则最容易接出同色对」的方向 */
export function findBestBubbleShot(board: number[][], color: number, geo: BubbleGeometry,
  specials?: BubbleSpecialState): BubbleHint {
  let found: boolean = false
  let bestAngle: number = 0
  let bestScore: number = -1e18
  let bestRow: number = -1
  let bestCol: number = -1
  let bestPopped: number = 0
  let bestFloating: number = 0
  let bestSame: number = 0
  let bestIceBroken: number = 0
  for (let i = 0; i <= BUBBLE_HINT_SAMPLES; i++) {
    const angle: number = -BUBBLE_MAX_ANGLE + (2 * BUBBLE_MAX_ANGLE * i) / BUBBLE_HINT_SAMPLES
    const testBoard: number[][] = cloneBubbleBoard(board)
    const testSpecials: BubbleSpecialState | undefined = specials !== undefined ?
      cloneBubbleSpecialState(specials) : undefined
    const outcome: BubbleShotResult = applyBubbleShot(testBoard, color, angle, geo, testSpecials)
    if (!outcome.valid) {
      continue
    }
    let score: number = 0
    if (outcome.poppedCount > 0) {
      score = 10000 + outcome.poppedCount * 100 + outcome.floatingCount * 200
    } else {
      score = outcome.sameNeighbors * 10
    }
    // 冰块第一发只碎冰不消泡泡，给小提示一个可观的分数，避免它一直不碰冰
    score += outcome.iceBrokenCells.length * 500
    if (outcome.overflow) {
      score -= 100000
    }
    if (!found || score > bestScore) {
      found = true
      bestScore = score
      bestAngle = angle
      bestRow = outcome.snapRow
      bestCol = outcome.snapCol
      bestPopped = outcome.poppedCount
      bestFloating = outcome.floatingCount
      bestSame = outcome.sameNeighbors
      bestIceBroken = outcome.iceBrokenCells.length
    }
  }
  return {
    found: found,
    angle: bestAngle,
    snapRow: bestRow,
    snapCol: bestCol,
    poppedCount: bestPopped,
    floatingCount: bestFloating,
    sameNeighbors: bestSame,
    iceBrokenCount: bestIceBroken,
    score: bestScore
  }
}

/**
 * 星星：每通过一关 1 颗；放弃/没通关 0 颗。
 * 一次 session 里通关几关就记几颗（roundsWon）。服务端与卡片共用此规则。
 */
export function computeBubbleShooterStars(completed: boolean, roundsWon: number): number {
  if (!completed) {
    return 0
  }
  const passed: number = Math.max(0, Math.floor(roundsWon))
  return passed
}
