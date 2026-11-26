/**
 * ChainFactoryLevels - 连锁反应工厂的 24 题题库（强类型数据）
 *
 * 数据源：docs/chain-factory-prototype/levels.js，由 author.mjs 生成并经 verify.mjs 独立校验。
 * 每题都满足：唯一解 / 每个缺口都必需 / 零件盘份数充足 / 开关构成真决策。
 * **不要手改本文件**：改题目请改 author.mjs 后重跑生成器，再同步到这里。
 *
 * 坐标系：c 向右、r 向下，0-based。cell.opens 指「边缘」不是「行进方向」——
 * 球朝 E 前进时是从格子的 W 边缘进来的，这个转换在 ChainFactoryLogic 的 oppositeDir 里做。
 */

/** 格子类型 */
export type ChainCellKind = 'track' | 'curve' | 'switch' | 'gate' | 'fan' | 'basket'

/** 跑链结果 */
export type ChainResultKind = 'running' | 'win' | 'wall' | 'gate' | 'gap' | 'out' | 'loop'

/** 一个格子 */
export interface ChainCellSpec {
  kind: ChainCellKind
  /** 落盘坐标；零件盘里的件不落盘，所以这两项可空 */
  c?: number
  r?: number
  /** track / curve / gate 的两个开口边缘，如 ['W', 'E'] */
  opens?: string[]
  /** fan 的强制出向 */
  outDir?: string
  /** switch / gate 的配对色 */
  color?: string
}

/** 已落在棋盘上的格子：坐标必填（fixed 用这个类型，编译器就能挡住漏坐标） */
export interface ChainPlacedCell extends ChainCellSpec {
  c: number
  r: number
}

/** 坐标点 */
export interface ChainPoint {
  c: number
  r: number
}

/** 一关 */
export interface ChainLevel {
  id: string
  difficulty: number
  ageLabel: string
  cols: number
  rows: number
  ballC: number
  ballR: number
  ballDir: string
  basketC: number
  basketR: number
  /** 预置件：坐标必填 */
  fixed: ChainPlacedCell[]
  gaps: ChainPoint[]
  /** 零件盘：不落盘，无坐标 */
  tray: ChainCellSpec[]
  /** -1 = 不限次数 */
  trials: number
  intro: string
  teach: string
}

/** 跑链结果 */
export interface ChainRunOutcome {
  result: ChainResultKind
  reason: string
  path: ChainPathPoint[]
  stopC: number
  stopR: number
  openGateColors: string[]
}

/** 路径点（预演线 / 回放） */
export interface ChainPathPoint {
  c: number
  r: number
  dir: string
}

export const CHAIN_FACTORY_LEVELS: ChainLevel[] = [
  // ── 难度 1 · 5 岁 · 6×3 ──
  {
    id: 'd1-a',
    difficulty: 1,
    ageLabel: '5 岁',
    cols: 6,
    rows: 3,
    ballC: 0,
    ballR: 2,
    ballDir: 'E',
    basketC: 5,
    basketR: 1,
    fixed: [
      { kind: 'track', c: 1, r: 2, opens: ['W', 'E'] },
      { kind: 'track', c: 2, r: 2, opens: ['W', 'E'] },
      { kind: 'track', c: 3, r: 2, opens: ['W', 'E'] },
      { kind: 'track', c: 4, r: 2, opens: ['W', 'E'] }
    ],
    gaps: [
      { c: 5, r: 2 }
    ],
    tray: [
      { kind: 'curve', opens: ['W', 'N'] },
      { kind: 'curve', opens: ['E', 'S'] }
    ],
    trials: -1,
    intro: '把球送到篮子。',
    teach: '看清楚球从哪边进来，再决定往哪拐。'
  },
  {
    id: 'd1-b',
    difficulty: 1,
    ageLabel: '5 岁',
    cols: 5,
    rows: 3,
    ballC: 3,
    ballR: 2,
    ballDir: 'W',
    basketC: 1,
    basketR: 0,
    fixed: [
      { kind: 'track', c: 2, r: 2, opens: ['W', 'E'] },
      { kind: 'track', c: 1, r: 2, opens: ['W', 'E'] },
      { kind: 'track', c: 0, r: 1, opens: ['N', 'S'] },
      { kind: 'curve', c: 0, r: 0, opens: ['S', 'E'] }
    ],
    gaps: [
      { c: 0, r: 2 }
    ],
    tray: [
      { kind: 'curve', opens: ['E', 'N'] },
      { kind: 'track', opens: ['W', 'E'] }
    ],
    trials: -1,
    intro: '把球送到篮子。',
    teach: '看清楚球从哪边进来，再决定往哪拐。'
  },
  {
    id: 'd1-c',
    difficulty: 1,
    ageLabel: '5 岁',
    cols: 6,
    rows: 3,
    ballC: 2,
    ballR: 2,
    ballDir: 'N',
    basketC: 5,
    basketR: 1,
    fixed: [
      { kind: 'track', c: 2, r: 1, opens: ['N', 'S'] },
      { kind: 'track', c: 3, r: 0, opens: ['W', 'E'] },
      { kind: 'track', c: 4, r: 0, opens: ['W', 'E'] },
      { kind: 'curve', c: 5, r: 0, opens: ['W', 'S'] }
    ],
    gaps: [
      { c: 2, r: 0 }
    ],
    tray: [
      { kind: 'curve', opens: ['S', 'E'] },
      { kind: 'curve', opens: ['W', 'S'] }
    ],
    trials: -1,
    intro: '把球送到篮子。',
    teach: '看清楚球从哪边进来，再决定往哪拐。'
  },
  {
    id: 'd1-d',
    difficulty: 1,
    ageLabel: '5 岁',
    cols: 5,
    rows: 3,
    ballC: 0,
    ballR: 0,
    ballDir: 'S',
    basketC: 3,
    basketR: 1,
    fixed: [
      { kind: 'track', c: 0, r: 1, opens: ['N', 'S'] },
      { kind: 'curve', c: 0, r: 2, opens: ['N', 'E'] },
      { kind: 'track', c: 1, r: 2, opens: ['W', 'E'] },
      { kind: 'track', c: 2, r: 2, opens: ['W', 'E'] }
    ],
    gaps: [
      { c: 3, r: 2 }
    ],
    tray: [
      { kind: 'curve', opens: ['W', 'N'] },
      { kind: 'track', opens: ['N', 'S'] }
    ],
    trials: -1,
    intro: '把球送到篮子。',
    teach: '看清楚球从哪边进来，再决定往哪拐。'
  },
  {
    id: 'd1-e',
    difficulty: 1,
    ageLabel: '5 岁',
    cols: 5,
    rows: 3,
    ballC: 0,
    ballR: 2,
    ballDir: 'E',
    basketC: 3,
    basketR: 1,
    fixed: [
      { kind: 'track', c: 1, r: 2, opens: ['W', 'E'] },
      { kind: 'track', c: 2, r: 2, opens: ['W', 'E'] },
      { kind: 'track', c: 3, r: 2, opens: ['W', 'E'] },
      { kind: 'curve', c: 4, r: 1, opens: ['S', 'W'] }
    ],
    gaps: [
      { c: 4, r: 2 }
    ],
    tray: [
      { kind: 'curve', opens: ['W', 'N'] },
      { kind: 'curve', opens: ['W', 'S'] }
    ],
    trials: -1,
    intro: '把球送到篮子。',
    teach: '看清楚球从哪边进来，再决定往哪拐。'
  },
  {
    id: 'd1-f',
    difficulty: 1,
    ageLabel: '5 岁',
    cols: 5,
    rows: 3,
    ballC: 0,
    ballR: 2,
    ballDir: 'N',
    basketC: 3,
    basketR: 1,
    fixed: [
      { kind: 'track', c: 0, r: 1, opens: ['N', 'S'] },
      { kind: 'track', c: 1, r: 0, opens: ['W', 'E'] },
      { kind: 'track', c: 2, r: 0, opens: ['W', 'E'] },
      { kind: 'curve', c: 3, r: 0, opens: ['W', 'S'] }
    ],
    gaps: [
      { c: 0, r: 0 }
    ],
    tray: [
      { kind: 'curve', opens: ['S', 'E'] },
      { kind: 'track', opens: ['N', 'S'] }
    ],
    trials: -1,
    intro: '把球送到篮子。',
    teach: '看清楚球从哪边进来，再决定往哪拐。'
  },
  {
    id: 'd1-g',
    difficulty: 1,
    ageLabel: '5 岁',
    cols: 6,
    rows: 3,
    ballC: 2,
    ballR: 2,
    ballDir: 'E',
    basketC: 4,
    basketR: 0,
    fixed: [
      { kind: 'track', c: 3, r: 2, opens: ['W', 'E'] },
      { kind: 'track', c: 4, r: 2, opens: ['W', 'E'] },
      { kind: 'curve', c: 5, r: 2, opens: ['W', 'N'] },
      { kind: 'track', c: 5, r: 1, opens: ['N', 'S'] }
    ],
    gaps: [
      { c: 5, r: 0 }
    ],
    tray: [
      { kind: 'curve', opens: ['S', 'W'] },
      { kind: 'curve', opens: ['W', 'N'] }
    ],
    trials: -1,
    intro: '把球送到篮子。',
    teach: '看清楚球从哪边进来，再决定往哪拐。'
  },
  {
    id: 'd1-h',
    difficulty: 1,
    ageLabel: '5 岁',
    cols: 6,
    rows: 2,
    ballC: 0,
    ballR: 0,
    ballDir: 'E',
    basketC: 5,
    basketR: 1,
    fixed: [
      { kind: 'track', c: 1, r: 0, opens: ['W', 'E'] },
      { kind: 'track', c: 2, r: 0, opens: ['W', 'E'] },
      { kind: 'curve', c: 3, r: 0, opens: ['W', 'S'] },
      { kind: 'track', c: 4, r: 1, opens: ['W', 'E'] }
    ],
    gaps: [
      { c: 3, r: 1 }
    ],
    tray: [
      { kind: 'curve', opens: ['N', 'E'] },
      { kind: 'curve', opens: ['E', 'S'] }
    ],
    trials: -1,
    intro: '把球送到篮子。',
    teach: '看清楚球从哪边进来，再决定往哪拐。'
  },
  {
    id: 'd1-i',
    difficulty: 1,
    ageLabel: '5 岁',
    cols: 6,
    rows: 3,
    ballC: 2,
    ballR: 0,
    ballDir: 'S',
    basketC: 5,
    basketR: 1,
    fixed: [
      { kind: 'track', c: 2, r: 1, opens: ['N', 'S'] },
      { kind: 'track', c: 3, r: 2, opens: ['W', 'E'] },
      { kind: 'track', c: 4, r: 2, opens: ['W', 'E'] },
      { kind: 'curve', c: 5, r: 2, opens: ['W', 'N'] }
    ],
    gaps: [
      { c: 2, r: 2 }
    ],
    tray: [
      { kind: 'curve', opens: ['N', 'E'] },
      { kind: 'curve', opens: ['E', 'S'] }
    ],
    trials: -1,
    intro: '把球送到篮子。',
    teach: '看清楚球从哪边进来，再决定往哪拐。'
  },
  {
    id: 'd1-j',
    difficulty: 1,
    ageLabel: '5 岁',
    cols: 5,
    rows: 3,
    ballC: 0,
    ballR: 0,
    ballDir: 'E',
    basketC: 4,
    basketR: 2,
    fixed: [
      { kind: 'track', c: 1, r: 1, opens: ['N', 'S'] },
      { kind: 'curve', c: 1, r: 2, opens: ['N', 'E'] },
      { kind: 'track', c: 2, r: 2, opens: ['W', 'E'] },
      { kind: 'track', c: 3, r: 2, opens: ['W', 'E'] }
    ],
    gaps: [
      { c: 1, r: 0 }
    ],
    tray: [
      { kind: 'curve', opens: ['W', 'S'] },
      { kind: 'curve', opens: ['E', 'N'] }
    ],
    trials: -1,
    intro: '把球送到篮子。',
    teach: '看清楚球从哪边进来，再决定往哪拐。'
  },
  {
    id: 'd1-k',
    difficulty: 1,
    ageLabel: '5 岁',
    cols: 6,
    rows: 3,
    ballC: 5,
    ballR: 0,
    ballDir: 'W',
    basketC: 1,
    basketR: 2,
    fixed: [
      { kind: 'curve', c: 4, r: 0, opens: ['E', 'S'] },
      { kind: 'curve', c: 4, r: 1, opens: ['N', 'W'] },
      { kind: 'track', c: 3, r: 1, opens: ['W', 'E'] },
      { kind: 'track', c: 2, r: 1, opens: ['W', 'E'] }
    ],
    gaps: [
      { c: 1, r: 1 }
    ],
    tray: [
      { kind: 'curve', opens: ['E', 'S'] },
      { kind: 'track', opens: ['W', 'E'] }
    ],
    trials: -1,
    intro: '把球送到篮子。',
    teach: '看清楚球从哪边进来，再决定往哪拐。'
  },
  {
    id: 'd1-l',
    difficulty: 1,
    ageLabel: '5 岁',
    cols: 5,
    rows: 3,
    ballC: 0,
    ballR: 2,
    ballDir: 'N',
    basketC: 4,
    basketR: 2,
    fixed: [
      { kind: 'track', c: 1, r: 1, opens: ['W', 'E'] },
      { kind: 'curve', c: 2, r: 1, opens: ['W', 'S'] },
      { kind: 'curve', c: 2, r: 2, opens: ['N', 'E'] },
      { kind: 'track', c: 3, r: 2, opens: ['W', 'E'] }
    ],
    gaps: [
      { c: 0, r: 1 }
    ],
    tray: [
      { kind: 'curve', opens: ['S', 'E'] },
      { kind: 'track', opens: ['W', 'E'] }
    ],
    trials: -1,
    intro: '把球送到篮子。',
    teach: '看清楚球从哪边进来，再决定往哪拐。'
  },

  // ── 难度 2 · 5-6 岁 · 5×4 ──
  {
    id: 'd2-a',
    difficulty: 2,
    ageLabel: '5-6 岁',
    cols: 5,
    rows: 4,
    ballC: 0,
    ballR: 2,
    ballDir: 'N',
    basketC: 4,
    basketR: 3,
    fixed: [
      { kind: 'curve', c: 0, r: 0, opens: ['S', 'E'] },
      { kind: 'track', c: 1, r: 0, opens: ['W', 'E'] },
      { kind: 'curve', c: 2, r: 0, opens: ['W', 'S'] },
      { kind: 'gate', c: 2, r: 1, opens: ['N', 'S'], color: 'red' },
      { kind: 'track', c: 2, r: 2, opens: ['N', 'S'] },
      { kind: 'track', c: 3, r: 3, opens: ['W', 'E'] }
    ],
    gaps: [
      { c: 0, r: 1 },
      { c: 2, r: 3 }
    ],
    tray: [
      { kind: 'switch', opens: ['N', 'S'], color: 'red' },
      { kind: 'curve', opens: ['N', 'E'] },
      { kind: 'track', opens: ['N', 'S'] }
    ],
    trials: 5,
    intro: '把球送到篮子，路上有一扇锁着的门。',
    teach: '门是锁着的 —— 得有人先按开关，它才开。'
  },
  {
    id: 'd2-b',
    difficulty: 2,
    ageLabel: '5-6 岁',
    cols: 5,
    rows: 4,
    ballC: 1,
    ballR: 0,
    ballDir: 'W',
    basketC: 4,
    basketR: 2,
    fixed: [
      { kind: 'curve', c: 0, r: 0, opens: ['E', 'S'] },
      { kind: 'track', c: 0, r: 1, opens: ['N', 'S'] },
      { kind: 'track', c: 0, r: 2, opens: ['N', 'S'] },
      { kind: 'curve', c: 0, r: 3, opens: ['N', 'E'] },
      { kind: 'track', c: 2, r: 3, opens: ['W', 'E'] },
      { kind: 'gate', c: 3, r: 3, opens: ['W', 'E'], color: 'red' }
    ],
    gaps: [
      { c: 1, r: 3 },
      { c: 4, r: 3 }
    ],
    tray: [
      { kind: 'switch', opens: ['W', 'E'], color: 'red' },
      { kind: 'curve', opens: ['W', 'N'] },
      { kind: 'track', opens: ['W', 'E'] }
    ],
    trials: 5,
    intro: '把球送到篮子，路上有一扇锁着的门。',
    teach: '门是锁着的 —— 得有人先按开关，它才开。'
  },
  {
    id: 'd2-c',
    difficulty: 2,
    ageLabel: '5-6 岁',
    cols: 6,
    rows: 4,
    ballC: 3,
    ballR: 0,
    ballDir: 'S',
    basketC: 1,
    basketR: 3,
    fixed: [
      { kind: 'track', c: 3, r: 1, opens: ['N', 'S'] },
      { kind: 'curve', c: 3, r: 2, opens: ['N', 'E'] },
      { kind: 'track', c: 4, r: 2, opens: ['W', 'E'] },
      { kind: 'curve', c: 5, r: 3, opens: ['N', 'W'] },
      { kind: 'gate', c: 3, r: 3, opens: ['W', 'E'], color: 'red' },
      { kind: 'track', c: 2, r: 3, opens: ['W', 'E'] }
    ],
    gaps: [
      { c: 5, r: 2 },
      { c: 4, r: 3 }
    ],
    tray: [
      { kind: 'curve', opens: ['W', 'S'] },
      { kind: 'switch', opens: ['W', 'E'], color: 'red' },
      { kind: 'track', opens: ['W', 'E'] }
    ],
    trials: 5,
    intro: '把球送到篮子，路上有一扇锁着的门。',
    teach: '门是锁着的 —— 得有人先按开关，它才开。'
  },
  {
    id: 'd2-d',
    difficulty: 2,
    ageLabel: '5-6 岁',
    cols: 6,
    rows: 4,
    ballC: 1,
    ballR: 2,
    ballDir: 'S',
    basketC: 4,
    basketR: 0,
    fixed: [
      { kind: 'curve', c: 1, r: 3, opens: ['N', 'E'] },
      { kind: 'track', c: 3, r: 3, opens: ['W', 'E'] },
      { kind: 'track', c: 4, r: 3, opens: ['W', 'E'] },
      { kind: 'track', c: 5, r: 2, opens: ['N', 'S'] },
      { kind: 'gate', c: 5, r: 1, opens: ['N', 'S'], color: 'red' },
      { kind: 'curve', c: 5, r: 0, opens: ['S', 'W'] }
    ],
    gaps: [
      { c: 2, r: 3 },
      { c: 5, r: 3 }
    ],
    tray: [
      { kind: 'switch', opens: ['W', 'E'], color: 'red' },
      { kind: 'curve', opens: ['W', 'N'] },
      { kind: 'track', opens: ['W', 'E'] }
    ],
    trials: 5,
    intro: '把球送到篮子，路上有一扇锁着的门。',
    teach: '门是锁着的 —— 得有人先按开关，它才开。'
  },
  {
    id: 'd2-e',
    difficulty: 2,
    ageLabel: '5-6 岁',
    cols: 5,
    rows: 4,
    ballC: 0,
    ballR: 2,
    ballDir: 'N',
    basketC: 4,
    basketR: 3,
    fixed: [
      { kind: 'curve', c: 0, r: 0, opens: ['S', 'E'] },
      { kind: 'curve', c: 1, r: 0, opens: ['W', 'S'] },
      { kind: 'track', c: 1, r: 1, opens: ['N', 'S'] },
      { kind: 'track', c: 1, r: 2, opens: ['N', 'S'] },
      { kind: 'gate', c: 2, r: 3, opens: ['W', 'E'], color: 'red' },
      { kind: 'track', c: 3, r: 3, opens: ['W', 'E'] }
    ],
    gaps: [
      { c: 0, r: 1 },
      { c: 1, r: 3 }
    ],
    tray: [
      { kind: 'switch', opens: ['N', 'S'], color: 'red' },
      { kind: 'curve', opens: ['N', 'E'] },
      { kind: 'track', opens: ['N', 'S'] }
    ],
    trials: 5,
    intro: '把球送到篮子，路上有一扇锁着的门。',
    teach: '门是锁着的 —— 得有人先按开关，它才开。'
  },
  {
    id: 'd2-f',
    difficulty: 2,
    ageLabel: '5-6 岁',
    cols: 5,
    rows: 3,
    ballC: 4,
    ballR: 0,
    ballDir: 'S',
    basketC: 1,
    basketR: 2,
    fixed: [
      { kind: 'track', c: 4, r: 1, opens: ['N', 'S'] },
      { kind: 'curve', c: 4, r: 2, opens: ['N', 'W'] },
      { kind: 'curve', c: 3, r: 2, opens: ['E', 'N'] },
      { kind: 'curve', c: 3, r: 0, opens: ['S', 'W'] },
      { kind: 'gate', c: 2, r: 0, opens: ['W', 'E'], color: 'red' },
      { kind: 'track', c: 1, r: 1, opens: ['N', 'S'] }
    ],
    gaps: [
      { c: 1, r: 0 },
      { c: 3, r: 1 }
    ],
    tray: [
      { kind: 'switch', opens: ['N', 'S'], color: 'red' },
      { kind: 'curve', opens: ['E', 'S'] },
      { kind: 'track', opens: ['N', 'S'] }
    ],
    trials: 5,
    intro: '把球送到篮子，路上有一扇锁着的门。',
    teach: '门是锁着的 —— 得有人先按开关，它才开。'
  },
  {
    id: 'd2-g',
    difficulty: 2,
    ageLabel: '5-6 岁',
    cols: 6,
    rows: 4,
    ballC: 4,
    ballR: 2,
    ballDir: 'E',
    basketC: 1,
    basketR: 0,
    fixed: [
      { kind: 'curve', c: 5, r: 2, opens: ['W', 'S'] },
      { kind: 'curve', c: 5, r: 3, opens: ['N', 'W'] },
      { kind: 'gate', c: 3, r: 2, opens: ['N', 'S'], color: 'red' },
      { kind: 'track', c: 3, r: 1, opens: ['N', 'S'] },
      { kind: 'curve', c: 3, r: 0, opens: ['S', 'W'] },
      { kind: 'track', c: 2, r: 0, opens: ['W', 'E'] }
    ],
    gaps: [
      { c: 3, r: 3 },
      { c: 4, r: 3 }
    ],
    tray: [
      { kind: 'switch', opens: ['W', 'E'], color: 'red' },
      { kind: 'curve', opens: ['E', 'N'] },
      { kind: 'track', opens: ['W', 'E'] }
    ],
    trials: 5,
    intro: '把球送到篮子，路上有一扇锁着的门。',
    teach: '门是锁着的 —— 得有人先按开关，它才开。'
  },
  {
    id: 'd2-h',
    difficulty: 2,
    ageLabel: '5-6 岁',
    cols: 5,
    rows: 4,
    ballC: 0,
    ballR: 1,
    ballDir: 'E',
    basketC: 3,
    basketR: 3,
    fixed: [
      { kind: 'track', c: 1, r: 1, opens: ['W', 'E'] },
      { kind: 'curve', c: 2, r: 1, opens: ['W', 'S'] },
      { kind: 'curve', c: 2, r: 2, opens: ['N', 'W'] },
      { kind: 'curve', c: 0, r: 3, opens: ['N', 'E'] },
      { kind: 'gate', c: 1, r: 3, opens: ['W', 'E'], color: 'red' },
      { kind: 'track', c: 2, r: 3, opens: ['W', 'E'] }
    ],
    gaps: [
      { c: 0, r: 2 },
      { c: 1, r: 2 }
    ],
    tray: [
      { kind: 'switch', opens: ['W', 'E'], color: 'red' },
      { kind: 'curve', opens: ['E', 'S'] },
      { kind: 'track', opens: ['W', 'E'] }
    ],
    trials: 5,
    intro: '把球送到篮子，路上有一扇锁着的门。',
    teach: '门是锁着的 —— 得有人先按开关，它才开。'
  },
  {
    id: 'd2-i',
    difficulty: 2,
    ageLabel: '5-6 岁',
    cols: 6,
    rows: 3,
    ballC: 5,
    ballR: 2,
    ballDir: 'N',
    basketC: 0,
    basketR: 0,
    fixed: [
      { kind: 'curve', c: 5, r: 1, opens: ['S', 'W'] },
      { kind: 'curve', c: 4, r: 1, opens: ['E', 'S'] },
      { kind: 'curve', c: 4, r: 2, opens: ['N', 'W'] },
      { kind: 'gate', c: 2, r: 2, opens: ['W', 'E'], color: 'red' },
      { kind: 'track', c: 1, r: 2, opens: ['W', 'E'] },
      { kind: 'track', c: 0, r: 1, opens: ['N', 'S'] }
    ],
    gaps: [
      { c: 0, r: 2 },
      { c: 3, r: 2 }
    ],
    tray: [
      { kind: 'switch', opens: ['W', 'E'], color: 'red' },
      { kind: 'curve', opens: ['E', 'N'] },
      { kind: 'track', opens: ['W', 'E'] }
    ],
    trials: 5,
    intro: '把球送到篮子，路上有一扇锁着的门。',
    teach: '门是锁着的 —— 得有人先按开关，它才开。'
  },
  {
    id: 'd2-j',
    difficulty: 2,
    ageLabel: '5-6 岁',
    cols: 6,
    rows: 4,
    ballC: 5,
    ballR: 3,
    ballDir: 'W',
    basketC: 0,
    basketR: 3,
    fixed: [
      { kind: 'track', c: 4, r: 3, opens: ['W', 'E'] },
      { kind: 'curve', c: 3, r: 3, opens: ['E', 'N'] },
      { kind: 'curve', c: 3, r: 1, opens: ['S', 'W'] },
      { kind: 'curve', c: 2, r: 1, opens: ['E', 'S'] },
      { kind: 'track', c: 2, r: 2, opens: ['N', 'S'] },
      { kind: 'gate', c: 1, r: 3, opens: ['W', 'E'], color: 'red' }
    ],
    gaps: [
      { c: 3, r: 2 },
      { c: 2, r: 3 }
    ],
    tray: [
      { kind: 'switch', opens: ['N', 'S'], color: 'red' },
      { kind: 'curve', opens: ['N', 'W'] },
      { kind: 'track', opens: ['N', 'S'] }
    ],
    trials: 5,
    intro: '把球送到篮子，路上有一扇锁着的门。',
    teach: '门是锁着的 —— 得有人先按开关，它才开。'
  },
  {
    id: 'd2-k',
    difficulty: 2,
    ageLabel: '5-6 岁',
    cols: 6,
    rows: 4,
    ballC: 5,
    ballR: 1,
    ballDir: 'W',
    basketC: 0,
    basketR: 3,
    fixed: [
      { kind: 'curve', c: 4, r: 1, opens: ['E', 'S'] },
      { kind: 'curve', c: 4, r: 2, opens: ['N', 'E'] },
      { kind: 'curve', c: 5, r: 2, opens: ['W', 'S'] },
      { kind: 'track', c: 4, r: 3, opens: ['W', 'E'] },
      { kind: 'gate', c: 2, r: 3, opens: ['W', 'E'], color: 'red' },
      { kind: 'track', c: 1, r: 3, opens: ['W', 'E'] }
    ],
    gaps: [
      { c: 3, r: 3 },
      { c: 5, r: 3 }
    ],
    tray: [
      { kind: 'curve', opens: ['N', 'W'] },
      { kind: 'switch', opens: ['W', 'E'], color: 'red' },
      { kind: 'track', opens: ['W', 'E'] }
    ],
    trials: 5,
    intro: '把球送到篮子，路上有一扇锁着的门。',
    teach: '门是锁着的 —— 得有人先按开关，它才开。'
  },
  {
    id: 'd2-l',
    difficulty: 2,
    ageLabel: '5-6 岁',
    cols: 6,
    rows: 3,
    ballC: 1,
    ballR: 1,
    ballDir: 'W',
    basketC: 5,
    basketR: 2,
    fixed: [
      { kind: 'curve', c: 0, r: 1, opens: ['E', 'N'] },
      { kind: 'curve', c: 0, r: 0, opens: ['S', 'E'] },
      { kind: 'track', c: 1, r: 0, opens: ['W', 'E'] },
      { kind: 'curve', c: 2, r: 0, opens: ['W', 'S'] },
      { kind: 'track', c: 3, r: 2, opens: ['W', 'E'] },
      { kind: 'gate', c: 4, r: 2, opens: ['W', 'E'], color: 'red' }
    ],
    gaps: [
      { c: 2, r: 1 },
      { c: 2, r: 2 }
    ],
    tray: [
      { kind: 'switch', opens: ['N', 'S'], color: 'red' },
      { kind: 'curve', opens: ['N', 'E'] },
      { kind: 'track', opens: ['N', 'S'] }
    ],
    trials: 5,
    intro: '把球送到篮子，路上有一扇锁着的门。',
    teach: '门是锁着的 —— 得有人先按开关，它才开。'
  },

  // ── 难度 3 · 6-7 岁 · 7×3 ──
  {
    id: 'd3-a',
    difficulty: 3,
    ageLabel: '6-7 岁',
    cols: 7,
    rows: 3,
    ballC: 1,
    ballR: 2,
    ballDir: 'N',
    basketC: 4,
    basketR: 0,
    fixed: [
      { kind: 'curve', c: 1, r: 1, opens: ['S', 'E'] },
      { kind: 'track', c: 2, r: 1, opens: ['W', 'E'] },
      { kind: 'track', c: 3, r: 1, opens: ['W', 'E'] },
      { kind: 'curve', c: 4, r: 1, opens: ['W', 'S'] },
      { kind: 'track', c: 5, r: 2, opens: ['W', 'E'] },
      { kind: 'fan', c: 6, r: 2, outDir: 'N' },
      { kind: 'gate', c: 5, r: 0, opens: ['W', 'E'], color: 'red' }
    ],
    gaps: [
      { c: 6, r: 0 },
      { c: 6, r: 1 },
      { c: 4, r: 2 }
    ],
    tray: [
      { kind: 'curve', opens: ['N', 'E'] },
      { kind: 'switch', opens: ['N', 'S'], color: 'red' },
      { kind: 'curve', opens: ['S', 'W'] },
      { kind: 'track', opens: ['N', 'S'] },
      { kind: 'curve', opens: ['E', 'S'] }
    ],
    trials: 3,
    intro: '这里有风扇，它不听球的，只按自己的箭头吹。',
    teach: '风扇格子不看球从哪来，只按箭头方向吹。'
  },
  {
    id: 'd3-b',
    difficulty: 3,
    ageLabel: '6-7 岁',
    cols: 6,
    rows: 4,
    ballC: 5,
    ballR: 0,
    ballDir: 'S',
    basketC: 1,
    basketR: 3,
    fixed: [
      { kind: 'track', c: 5, r: 1, opens: ['N', 'S'] },
      { kind: 'track', c: 5, r: 2, opens: ['N', 'S'] },
      { kind: 'curve', c: 5, r: 3, opens: ['N', 'W'] },
      { kind: 'curve', c: 3, r: 2, opens: ['S', 'W'] },
      { kind: 'gate', c: 2, r: 2, opens: ['W', 'E'], color: 'red' },
      { kind: 'track', c: 1, r: 2, opens: ['W', 'E'] },
      { kind: 'fan', c: 0, r: 3, outDir: 'E' }
    ],
    gaps: [
      { c: 0, r: 2 },
      { c: 3, r: 3 },
      { c: 4, r: 3 }
    ],
    tray: [
      { kind: 'switch', opens: ['W', 'E'], color: 'red' },
      { kind: 'curve', opens: ['E', 'N'] },
      { kind: 'curve', opens: ['E', 'S'] },
      { kind: 'track', opens: ['W', 'E'] },
      { kind: 'switch', opens: ['W', 'E'], color: 'blue' }
    ],
    trials: 3,
    intro: '这里有风扇，它不听球的，只按自己的箭头吹。',
    teach: '风扇格子不看球从哪来，只按箭头方向吹。'
  },
  {
    id: 'd3-c',
    difficulty: 3,
    ageLabel: '6-7 岁',
    cols: 5,
    rows: 4,
    ballC: 0,
    ballR: 0,
    ballDir: 'E',
    basketC: 3,
    basketR: 2,
    fixed: [
      { kind: 'track', c: 1, r: 0, opens: ['W', 'E'] },
      { kind: 'fan', c: 2, r: 0, outDir: 'S' },
      { kind: 'curve', c: 2, r: 2, opens: ['N', 'W'] },
      { kind: 'track', c: 1, r: 2, opens: ['W', 'E'] },
      { kind: 'curve', c: 0, r: 2, opens: ['E', 'S'] },
      { kind: 'gate', c: 1, r: 3, opens: ['W', 'E'], color: 'red' },
      { kind: 'track', c: 2, r: 3, opens: ['W', 'E'] }
    ],
    gaps: [
      { c: 2, r: 1 },
      { c: 0, r: 3 },
      { c: 3, r: 3 }
    ],
    tray: [
      { kind: 'switch', opens: ['N', 'S'], color: 'red' },
      { kind: 'curve', opens: ['N', 'E'] },
      { kind: 'curve', opens: ['W', 'N'] },
      { kind: 'track', opens: ['N', 'S'] },
      { kind: 'track', opens: ['W', 'E'] }
    ],
    trials: 3,
    intro: '这里有风扇，它不听球的，只按自己的箭头吹。',
    teach: '风扇格子不看球从哪来，只按箭头方向吹。'
  },
  {
    id: 'd3-d',
    difficulty: 3,
    ageLabel: '6-7 岁',
    cols: 5,
    rows: 4,
    ballC: 0,
    ballR: 0,
    ballDir: 'E',
    basketC: 2,
    basketR: 3,
    fixed: [
      { kind: 'track', c: 1, r: 0, opens: ['W', 'E'] },
      { kind: 'curve', c: 3, r: 0, opens: ['W', 'S'] },
      { kind: 'curve', c: 3, r: 1, opens: ['N', 'W'] },
      { kind: 'track', c: 2, r: 1, opens: ['W', 'E'] },
      { kind: 'curve', c: 1, r: 1, opens: ['E', 'S'] },
      { kind: 'fan', c: 0, r: 2, outDir: 'S' },
      { kind: 'gate', c: 1, r: 3, opens: ['W', 'E'], color: 'red' }
    ],
    gaps: [
      { c: 2, r: 0 },
      { c: 1, r: 2 },
      { c: 0, r: 3 }
    ],
    tray: [
      { kind: 'switch', opens: ['W', 'E'], color: 'red' },
      { kind: 'curve', opens: ['N', 'W'] },
      { kind: 'curve', opens: ['N', 'E'] },
      { kind: 'track', opens: ['W', 'E'] },
      { kind: 'switch', opens: ['W', 'E'], color: 'blue' }
    ],
    trials: 3,
    intro: '这里有风扇，它不听球的，只按自己的箭头吹。',
    teach: '风扇格子不看球从哪来，只按箭头方向吹。'
  },
  {
    id: 'd3-e',
    difficulty: 3,
    ageLabel: '6-7 岁',
    cols: 7,
    rows: 4,
    ballC: 5,
    ballR: 3,
    ballDir: 'E',
    basketC: 1,
    basketR: 0,
    fixed: [
      { kind: 'curve', c: 6, r: 3, opens: ['W', 'N'] },
      { kind: 'curve', c: 6, r: 2, opens: ['S', 'W'] },
      { kind: 'curve', c: 4, r: 3, opens: ['N', 'W'] },
      { kind: 'fan', c: 3, r: 3, outDir: 'N' },
      { kind: 'track', c: 3, r: 2, opens: ['N', 'S'] },
      { kind: 'gate', c: 3, r: 1, opens: ['N', 'S'], color: 'red' },
      { kind: 'track', c: 2, r: 0, opens: ['W', 'E'] }
    ],
    gaps: [
      { c: 3, r: 0 },
      { c: 4, r: 2 },
      { c: 5, r: 2 }
    ],
    tray: [
      { kind: 'switch', opens: ['W', 'E'], color: 'red' },
      { kind: 'curve', opens: ['E', 'S'] },
      { kind: 'curve', opens: ['S', 'W'] },
      { kind: 'track', opens: ['W', 'E'] },
      { kind: 'track', opens: ['N', 'S'] }
    ],
    trials: 3,
    intro: '这里有风扇，它不听球的，只按自己的箭头吹。',
    teach: '风扇格子不看球从哪来，只按箭头方向吹。'
  },
  {
    id: 'd3-f',
    difficulty: 3,
    ageLabel: '6-7 岁',
    cols: 7,
    rows: 4,
    ballC: 5,
    ballR: 2,
    ballDir: 'E',
    basketC: 1,
    basketR: 1,
    fixed: [
      { kind: 'curve', c: 6, r: 2, opens: ['W', 'N'] },
      { kind: 'fan', c: 6, r: 1, outDir: 'W' },
      { kind: 'curve', c: 4, r: 1, opens: ['E', 'S'] },
      { kind: 'track', c: 4, r: 2, opens: ['N', 'S'] },
      { kind: 'track', c: 3, r: 3, opens: ['W', 'E'] },
      { kind: 'gate', c: 2, r: 2, opens: ['N', 'S'], color: 'red' },
      { kind: 'curve', c: 2, r: 1, opens: ['S', 'W'] }
    ],
    gaps: [
      { c: 5, r: 1 },
      { c: 2, r: 3 },
      { c: 4, r: 3 }
    ],
    tray: [
      { kind: 'switch', opens: ['W', 'E'], color: 'red' },
      { kind: 'curve', opens: ['N', 'W'] },
      { kind: 'curve', opens: ['E', 'N'] },
      { kind: 'track', opens: ['W', 'E'] },
      { kind: 'switch', opens: ['W', 'E'], color: 'blue' }
    ],
    trials: 3,
    intro: '这里有风扇，它不听球的，只按自己的箭头吹。',
    teach: '风扇格子不看球从哪来，只按箭头方向吹。'
  },

  // ── 难度 4 · 7-8 岁 · 7×5 ──
  {
    id: 'd4-a',
    difficulty: 4,
    ageLabel: '7-8 岁',
    cols: 7,
    rows: 5,
    ballC: 5,
    ballR: 3,
    ballDir: 'S',
    basketC: 2,
    basketR: 1,
    fixed: [
      { kind: 'curve', c: 5, r: 4, opens: ['N', 'W'] },
      { kind: 'curve', c: 4, r: 4, opens: ['E', 'N'] },
      { kind: 'track', c: 4, r: 2, opens: ['N', 'S'] },
      { kind: 'track', c: 5, r: 1, opens: ['W', 'E'] },
      { kind: 'fan', c: 6, r: 0, outDir: 'W' },
      { kind: 'track', c: 5, r: 0, opens: ['W', 'E'] },
      { kind: 'track', c: 4, r: 0, opens: ['W', 'E'] },
      { kind: 'gate', c: 3, r: 0, opens: ['W', 'E'], color: 'red' }
    ],
    gaps: [
      { c: 2, r: 0 },
      { c: 4, r: 1 },
      { c: 6, r: 1 },
      { c: 4, r: 3 }
    ],
    tray: [
      { kind: 'switch', opens: ['N', 'S'], color: 'red' },
      { kind: 'curve', opens: ['S', 'E'] },
      { kind: 'curve', opens: ['W', 'N'] },
      { kind: 'curve', opens: ['E', 'S'] },
      { kind: 'track', opens: ['N', 'S'] },
      { kind: 'curve', opens: ['W', 'S'] },
      { kind: 'switch', opens: ['N', 'S'], color: 'blue' }
    ],
    trials: 2,
    intro: '这里有风扇，它不听球的，只按自己的箭头吹。',
    teach: '风扇格子不看球从哪来，只按箭头方向吹。'
  },
  {
    id: 'd4-b',
    difficulty: 4,
    ageLabel: '7-8 岁',
    cols: 7,
    rows: 3,
    ballC: 4,
    ballR: 0,
    ballDir: 'E',
    basketC: 0,
    basketR: 1,
    fixed: [
      { kind: 'track', c: 5, r: 0, opens: ['W', 'E'] },
      { kind: 'curve', c: 6, r: 0, opens: ['W', 'S'] },
      { kind: 'curve', c: 6, r: 1, opens: ['N', 'W'] },
      { kind: 'track', c: 4, r: 1, opens: ['W', 'E'] },
      { kind: 'curve', c: 3, r: 0, opens: ['S', 'W'] },
      { kind: 'track', c: 2, r: 1, opens: ['N', 'S'] },
      { kind: 'gate', c: 1, r: 2, opens: ['W', 'E'], color: 'red' },
      { kind: 'fan', c: 0, r: 2, outDir: 'N' }
    ],
    gaps: [
      { c: 2, r: 0 },
      { c: 3, r: 1 },
      { c: 5, r: 1 },
      { c: 2, r: 2 }
    ],
    tray: [
      { kind: 'switch', opens: ['W', 'E'], color: 'red' },
      { kind: 'curve', opens: ['E', 'N'] },
      { kind: 'curve', opens: ['E', 'S'] },
      { kind: 'curve', opens: ['N', 'W'] },
      { kind: 'track', opens: ['W', 'E'] },
      { kind: 'track', opens: ['N', 'S'] },
      { kind: 'curve', opens: ['W', 'S'] }
    ],
    trials: 2,
    intro: '这里有风扇，它不听球的，只按自己的箭头吹。',
    teach: '风扇格子不看球从哪来，只按箭头方向吹。'
  },
  {
    id: 'd4-c',
    difficulty: 4,
    ageLabel: '7-8 岁',
    cols: 7,
    rows: 5,
    ballC: 5,
    ballR: 1,
    ballDir: 'E',
    basketC: 0,
    basketR: 3,
    fixed: [
      { kind: 'curve', c: 6, r: 1, opens: ['W', 'S'] },
      { kind: 'track', c: 6, r: 2, opens: ['N', 'S'] },
      { kind: 'curve', c: 6, r: 4, opens: ['N', 'W'] },
      { kind: 'track', c: 5, r: 4, opens: ['W', 'E'] },
      { kind: 'fan', c: 4, r: 3, outDir: 'W' },
      { kind: 'track', c: 3, r: 3, opens: ['W', 'E'] },
      { kind: 'curve', c: 2, r: 4, opens: ['N', 'W'] },
      { kind: 'gate', c: 1, r: 4, opens: ['W', 'E'], color: 'red' }
    ],
    gaps: [
      { c: 2, r: 3 },
      { c: 6, r: 3 },
      { c: 0, r: 4 },
      { c: 4, r: 4 }
    ],
    tray: [
      { kind: 'switch', opens: ['N', 'S'], color: 'red' },
      { kind: 'curve', opens: ['E', 'N'] },
      { kind: 'curve', opens: ['E', 'S'] },
      { kind: 'curve', opens: ['E', 'N'] },
      { kind: 'track', opens: ['N', 'S'] },
      { kind: 'curve', opens: ['W', 'S'] },
      { kind: 'track', opens: ['W', 'E'] }
    ],
    trials: 2,
    intro: '这里有风扇，它不听球的，只按自己的箭头吹。',
    teach: '风扇格子不看球从哪来，只按箭头方向吹。'
  },
  {
    id: 'd4-d',
    difficulty: 4,
    ageLabel: '7-8 岁',
    cols: 7,
    rows: 5,
    ballC: 5,
    ballR: 3,
    ballDir: 'E',
    basketC: 0,
    basketR: 1,
    fixed: [
      { kind: 'curve', c: 6, r: 3, opens: ['W', 'S'] },
      { kind: 'fan', c: 6, r: 4, outDir: 'W' },
      { kind: 'track', c: 5, r: 4, opens: ['W', 'E'] },
      { kind: 'curve', c: 4, r: 4, opens: ['E', 'N'] },
      { kind: 'curve', c: 2, r: 3, opens: ['E', 'S'] },
      { kind: 'gate', c: 1, r: 4, opens: ['W', 'E'], color: 'red' },
      { kind: 'track', c: 0, r: 3, opens: ['N', 'S'] },
      { kind: 'track', c: 0, r: 2, opens: ['N', 'S'] }
    ],
    gaps: [
      { c: 3, r: 3 },
      { c: 4, r: 3 },
      { c: 0, r: 4 },
      { c: 2, r: 4 }
    ],
    tray: [
      { kind: 'curve', opens: ['S', 'W'] },
      { kind: 'switch', opens: ['W', 'E'], color: 'red' },
      { kind: 'curve', opens: ['N', 'W'] },
      { kind: 'curve', opens: ['E', 'N'] },
      { kind: 'track', opens: ['W', 'E'] },
      { kind: 'switch', opens: ['W', 'E'], color: 'blue' },
      { kind: 'track', opens: ['N', 'S'] }
    ],
    trials: 2,
    intro: '这里有风扇，它不听球的，只按自己的箭头吹。',
    teach: '风扇格子不看球从哪来，只按箭头方向吹。'
  },
  {
    id: 'd4-e',
    difficulty: 4,
    ageLabel: '7-8 岁',
    cols: 5,
    rows: 4,
    ballC: 4,
    ballR: 3,
    ballDir: 'W',
    basketC: 0,
    basketR: 0,
    fixed: [
      { kind: 'curve', c: 3, r: 3, opens: ['E', 'N'] },
      { kind: 'fan', c: 3, r: 1, outDir: 'W' },
      { kind: 'track', c: 2, r: 1, opens: ['W', 'E'] },
      { kind: 'curve', c: 1, r: 2, opens: ['N', 'E'] },
      { kind: 'curve', c: 2, r: 3, opens: ['N', 'W'] },
      { kind: 'track', c: 1, r: 3, opens: ['W', 'E'] },
      { kind: 'track', c: 0, r: 2, opens: ['N', 'S'] },
      { kind: 'gate', c: 0, r: 1, opens: ['N', 'S'], color: 'red' }
    ],
    gaps: [
      { c: 1, r: 1 },
      { c: 2, r: 2 },
      { c: 3, r: 2 },
      { c: 0, r: 3 }
    ],
    tray: [
      { kind: 'switch', opens: ['N', 'S'], color: 'red' },
      { kind: 'curve', opens: ['E', 'S'] },
      { kind: 'curve', opens: ['W', 'S'] },
      { kind: 'curve', opens: ['E', 'N'] },
      { kind: 'track', opens: ['N', 'S'] },
      { kind: 'track', opens: ['W', 'E'] },
      { kind: 'switch', opens: ['N', 'S'], color: 'blue' }
    ],
    trials: 2,
    intro: '这里有风扇，它不听球的，只按自己的箭头吹。',
    teach: '风扇格子不看球从哪来，只按箭头方向吹。'
  },
  {
    id: 'd4-f',
    difficulty: 4,
    ageLabel: '7-8 岁',
    cols: 7,
    rows: 5,
    ballC: 5,
    ballR: 1,
    ballDir: 'E',
    basketC: 1,
    basketR: 2,
    fixed: [
      { kind: 'fan', c: 6, r: 1, outDir: 'S' },
      { kind: 'track', c: 6, r: 2, opens: ['N', 'S'] },
      { kind: 'curve', c: 6, r: 4, opens: ['N', 'W'] },
      { kind: 'track', c: 5, r: 4, opens: ['W', 'E'] },
      { kind: 'curve', c: 4, r: 4, opens: ['E', 'N'] },
      { kind: 'track', c: 3, r: 3, opens: ['W', 'E'] },
      { kind: 'curve', c: 2, r: 4, opens: ['N', 'W'] },
      { kind: 'gate', c: 1, r: 3, opens: ['N', 'S'], color: 'red' }
    ],
    gaps: [
      { c: 2, r: 3 },
      { c: 4, r: 3 },
      { c: 6, r: 3 },
      { c: 1, r: 4 }
    ],
    tray: [
      { kind: 'switch', opens: ['N', 'S'], color: 'red' },
      { kind: 'curve', opens: ['S', 'W'] },
      { kind: 'curve', opens: ['E', 'S'] },
      { kind: 'curve', opens: ['E', 'N'] },
      { kind: 'track', opens: ['N', 'S'] },
      { kind: 'curve', opens: ['W', 'N'] },
      { kind: 'track', opens: ['W', 'E'] }
    ],
    trials: 2,
    intro: '这里有风扇，它不听球的，只按自己的箭头吹。',
    teach: '风扇格子不看球从哪来，只按箭头方向吹。'
  },
]

/** 按 id 找关 */
export function findChainLevel(id: string): ChainLevel | null {
  for (let i = 0; i < CHAIN_FACTORY_LEVELS.length; i++) {
    if (CHAIN_FACTORY_LEVELS[i].id === id) {
      return CHAIN_FACTORY_LEVELS[i]
    }
  }
  return null
}

/** 取某难度的全部关卡 */
export function levelsOfDifficulty(difficulty: number): ChainLevel[] {
  const out: ChainLevel[] = []
  for (let i = 0; i < CHAIN_FACTORY_LEVELS.length; i++) {
    if (CHAIN_FACTORY_LEVELS[i].difficulty === difficulty) {
      out.push(CHAIN_FACTORY_LEVELS[i])
    }
  }
  return out
}
