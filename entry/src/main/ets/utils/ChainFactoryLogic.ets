/**
 * ChainFactoryLogic - 连锁反应工厂的纯逻辑层
 *
 * 与 docs/chain-factory-prototype/logic.js 一一对应，已通过 24 题交叉验证。
 * 全部纯函数，无 UI 依赖，可单测（镜像 MusicEarLogic 先例）。
 *
 * 【核心设计】球不是刚体，是沿格子中心按四方向前进的状态机。
 * 不引入物理引擎，是因为 5-8 岁建立因果模型需要「同一摆法永远同一结果」，
 * 真物理的微小随机会让预测失效。这条是设计约束，不是工程妥协。
 */

import {
  ChainCellSpec,
  ChainLevel,
  ChainPathPoint,
  ChainPlacedCell,
  ChainResultKind,
  ChainRunOutcome,
  ChainPoint
} from './ChainFactoryLevels'

// 供卡片侧直接从本模块 import，避免卡片同时引两个模块
export { ChainCellSpec, ChainLevel, ChainPathPoint, ChainPlacedCell, ChainResultKind, ChainRunOutcome, ChainPoint }

/** 四方向代号，与格子 opens 的「边缘」含义共用 */
export type ChainDir = 'N' | 'E' | 'S' | 'W'

export const CHAIN_DIRS: ChainDir[] = ['N', 'E', 'S', 'W']

/** 方向 → 行列增量（col 向右，row 向下） */
export interface ChainVec {
  dc: number
  dr: number
}

export function dirVecOf(dir: ChainDir): ChainVec {
  if (dir === 'N') {
    return { dc: 0, dr: -1 }
  }
  if (dir === 'E') {
    return { dc: 1, dr: 0 }
  }
  if (dir === 'S') {
    return { dc: 0, dr: 1 }
  }
  return { dc: -1, dr: 0 }
}

/** 反方向：球朝 d 走，是从格子的 opposite(d) 边缘进来的 */
export function oppositeDir(dir: ChainDir): ChainDir {
  if (dir === 'N') {
    return 'S'
  }
  if (dir === 'S') {
    return 'N'
  }
  if (dir === 'E') {
    return 'W'
  }
  return 'E'
}

export function cellKey(c: number, r: number): string {
  return c + ',' + r
}

export function chainInBounds(level: ChainLevel, c: number, r: number): boolean {
  return c >= 0 && c < level.cols && r >= 0 && r < level.rows
}

/** 球的行进状态 */
export interface ChainBallState {
  c: number
  r: number
  dir: ChainDir
}

/** 棋盘：key = "c,r"，value = 该格零件（玩家填的件已补上坐标） */
export type ChainBoard = Map<string, ChainCellSpec>

/**
 * 形状签名：用于判断两件零件是否「同形状可互换」。
 * opens 必须排序 —— ['W','S'] 和 ['S','W'] 是同一种拐弯，
 * 用原始顺序会生成两个不同签名（原型阶段踩过）。
 */
export function chainSignatureOf(cell: ChainCellSpec): string {
  if (cell.kind === 'curve' || cell.kind === 'track' || cell.kind === 'gate') {
    const opens: string[] = (cell.opens ?? []).slice()
    opens.sort()
    return cell.kind + ':' + opens.join('')
  }
  if (cell.kind === 'switch') {
    return 'switch:' + (cell.color ?? 'red')
  }
  if (cell.kind === 'fan') {
    return 'fan:' + (cell.outDir ?? 'E')
  }
  return cell.kind
}

/** 把 level 的固定件 + 玩家填的零件合成一张棋盘 */
export function buildChainBoard(level: ChainLevel, filled: Map<string, ChainCellSpec> | null): ChainBoard {
  const board: ChainBoard = new Map<string, ChainCellSpec>()
  // 篮子不是「零件」而是关卡属性，必须单独落子
  const basketCell: ChainCellSpec = {
    kind: 'basket',
    c: level.basketC,
    r: level.basketR,
    opens: []
  }
  board.set(cellKey(level.basketC, level.basketR), basketCell)
  for (let i = 0; i < level.fixed.length; i++) {
    const f: ChainPlacedCell = level.fixed[i]
    board.set(cellKey(f.c, f.r), f)
  }
  if (filled) {
    const keys: string[] = Array.from(filled.keys())
    for (let i = 0; i < keys.length; i++) {
      const k: string = keys[i]
      const cell: ChainCellSpec | undefined = filled.get(k)
      if (!cell) {
        continue
      }
      // 玩家放的零件只有形状没有坐标，落盘时必须补上 c/r，
      // 否则撞到该格时 stopAt 无坐标，气泡和标记会算出 NaN（原型阶段踩过）
      const parts: string[] = k.split(',')
      const withPos: ChainCellSpec = {
        kind: cell.kind,
        c: Number(parts[0]),
        r: Number(parts[1]),
        opens: cell.opens,
        outDir: cell.outDir,
        color: cell.color
      }
      board.set(k, withPos)
    }
  }
  return board
}

/** 推进一格的结果 */
export interface ChainStepResult {
  kind: ChainResultKind
  state?: ChainBallState
  cell?: ChainPoint
  /** 撞墙细分原因：gate = 门还锁着；shape = 形状不匹配 */
  reason?: string
}

/**
 * 推进一格。
 * 注意开关/门的状态由调用方维护的 openGates 决定，本函数不改棋盘。
 */
export function chainStep(
  level: ChainLevel,
  board: ChainBoard,
  state: ChainBallState,
  openGates: Set<string>
): ChainStepResult {
  const vec: ChainVec = dirVecOf(state.dir)
  const nc: number = state.c + vec.dc
  const nr: number = state.r + vec.dr

  if (!chainInBounds(level, nc, nr)) {
    return { kind: 'out', cell: { c: state.c, r: state.r } }
  }

  const cell: ChainCellSpec | undefined = board.get(cellKey(nc, nr))
  if (!cell) {
    return { kind: 'gap', cell: { c: nc, r: nr } }
  }

  const entry: ChainDir = oppositeDir(state.dir)

  if (cell.kind === 'basket') {
    return { kind: 'win', cell: { c: nc, r: nr } }
  }

  if (cell.kind === 'fan') {
    const outDir: ChainDir = (cell.outDir ?? 'E') as ChainDir
    return { kind: 'running', state: { c: nc, r: nr, dir: outDir }, cell: { c: nc, r: nr } }
  }

  if (cell.kind === 'switch') {
    return { kind: 'running', state: { c: nc, r: nr, dir: state.dir }, cell: { c: nc, r: nr } }
  }

  if (cell.kind === 'gate') {
    const color: string = cell.color ?? 'red'
    if (!openGates.has(color)) {
      return { kind: 'gate', reason: 'gate', cell: { c: nc, r: nr } }
    }
    return { kind: 'running', state: { c: nc, r: nr, dir: state.dir }, cell: { c: nc, r: nr } }
  }

  // track / curve：几何决定一切
  const opens: string[] = cell.opens ?? []
  if (opens.indexOf(entry) < 0) {
    return { kind: 'wall', reason: 'shape', cell: { c: nc, r: nr } }
  }
  const exitEdge: string = opens[0] === entry ? opens[1] : opens[0]
  return {
    kind: 'running',
    state: { c: nc, r: nr, dir: exitEdge as ChainDir },
    cell: { c: nc, r: nr }
  }
}

/** 跑完整条链 */
export function runChain(
  level: ChainLevel,
  filled: Map<string, ChainCellSpec> | null
): ChainRunOutcome {
  const board: ChainBoard = buildChainBoard(level, filled)
  const openGates: Set<string> = new Set<string>()
  const path: ChainPathPoint[] = [{ c: level.ballC, r: level.ballR, dir: level.ballDir as ChainDir }]
  let state: ChainBallState = {
    c: level.ballC,
    r: level.ballR,
    dir: level.ballDir as ChainDir
  }
  const turnLimit: number = 4 * level.cols * level.rows

  for (let i = 0; i < turnLimit; i++) {
    const res: ChainStepResult = chainStep(level, board, state, openGates)
    if (res.kind !== 'running') {
      const stop: ChainPoint = res.cell ?? { c: state.c, r: state.r }
      return {
        result: res.kind,
        reason: res.reason ?? '',
        path: path,
        stopC: stop.c,
        stopR: stop.r,
        openGateColors: Array.from(openGates.values())
      }
    }
    // 球经过开关时开门
    const passed: ChainCellSpec | undefined = res.cell ? board.get(cellKey(res.cell.c, res.cell.r)) : undefined
    if (passed && passed.kind === 'switch') {
      openGates.add(passed.color ?? 'red')
    }
    state = res.state as ChainBallState
    path.push({ c: state.c, r: state.r, dir: state.dir })
  }

  return {
    result: 'loop',
    reason: 'loop',
    path: path,
    stopC: state.c,
    stopR: state.r,
    openGateColors: Array.from(openGates.values())
  }
}

/**
 * 预演线：从起点沿已确定路径，遇到第一个未填缺口就停。
 * 让「已经确定的部分」从孩子的脑内模拟里卸载，他只需想「还没确定的那一处」。
 */
export function previewPath(
  level: ChainLevel,
  filled: Map<string, ChainCellSpec> | null
): ChainRunOutcome {
  return runChain(level, filled)
}

/** 缺口坐标是否为空（未填） */
export function isEmptyGap(level: ChainLevel, filled: Map<string, ChainCellSpec>, c: number, r: number): boolean {
  for (let i = 0; i < level.gaps.length; i++) {
    if (level.gaps[i].c === c && level.gaps[i].r === r) {
      return !filled.has(cellKey(c, r))
    }
  }
  return false
}

export function isGapCell(level: ChainLevel, c: number, r: number): boolean {
  for (let i = 0; i < level.gaps.length; i++) {
    if (level.gaps[i].c === c && level.gaps[i].r === r) {
      return true
    }
  }
  return false
}

/** 未填缺口数 */
export function countMissingGaps(level: ChainLevel, filled: Map<string, ChainCellSpec>): number {
  let n: number = 0
  for (let i = 0; i < level.gaps.length; i++) {
    if (!filled.has(cellKey(level.gaps[i].c, level.gaps[i].r))) {
      n++
    }
  }
  return n
}

/**
 * 撞门后找「该换成开关的那一格」。
 * 逐格试：把盘里未使用的开关放到该格、其余不变，看能否通关。
 * 只在唯一命中时返回该格 key；多解或无解返回 ''（不做猜测，避免系统替孩子答题）。
 */
export function findSwitchSlot(
  level: ChainLevel,
  filled: Map<string, ChainCellSpec>,
  switchPiece: ChainCellSpec | null
): string {
  if (!switchPiece) {
    return ''
  }
  let hit: string = ''
  let hitCount: number = 0
  for (let i = 0; i < level.gaps.length; i++) {
    const g: ChainPoint = level.gaps[i]
    const k: string = cellKey(g.c, g.r)
    const cur: ChainCellSpec | undefined = filled.get(k)
    if (!cur || cur.kind === 'switch') {
      continue
    }
    const test: Map<string, ChainCellSpec> = new Map<string, ChainCellSpec>(filled)
    test.set(k, switchPiece)
    if (runChain(level, test).result === 'win') {
      hit = k
      hitCount++
    }
  }
  return hitCount === 1 ? hit : ''
}

/** 授星：难度定基数，失败次数扣减，最低 1 星 */
export function computeChainFactoryStars(difficulty: number, fails: number): number {
  let base: number = 1
  if (difficulty >= 4) {
    base = 5
  } else if (difficulty === 3) {
    base = 3
  } else if (difficulty === 2) {
    base = 2
  }
  const stars: number = base - fails
  return stars < 1 ? 1 : stars
}
