/**
 * 连锁反应工厂 —— 24 题关卡数据
 *
 * 本文件由 author.mjs 生成，不要手改：改 author.mjs 的生成规则后重跑。
 * 每题都经过求解器验证：唯一解 / 每个缺口都必需 / 零件盘份数充足。
 *
 * 坐标：col 向右、row 向下，0-based。opens 指「边缘」不是「行进方向」。
 */

export const LEVELS = [
  // ── 难度 1 · 5 岁 · 6×3 · 缺口 1 · 预置 4 · 试跑 不限 ──
  {
    id: 'd1-a',
    difficulty: 1,
    ageLabel: '5 岁',
    cols: 6,
    rows: 3,
    ball: { c: 0, r: 2, dir: 'E' },
    basket: { c: 5, r: 1 },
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
    ball: { c: 3, r: 2, dir: 'W' },
    basket: { c: 1, r: 0 },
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
    ball: { c: 2, r: 2, dir: 'N' },
    basket: { c: 5, r: 1 },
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
    ball: { c: 0, r: 0, dir: 'S' },
    basket: { c: 3, r: 1 },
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
    ball: { c: 0, r: 2, dir: 'E' },
    basket: { c: 3, r: 1 },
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
    ball: { c: 0, r: 2, dir: 'N' },
    basket: { c: 3, r: 1 },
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
    ball: { c: 2, r: 2, dir: 'E' },
    basket: { c: 4, r: 0 },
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
    ball: { c: 0, r: 0, dir: 'E' },
    basket: { c: 5, r: 1 },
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
    ball: { c: 2, r: 0, dir: 'S' },
    basket: { c: 5, r: 1 },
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
    ball: { c: 0, r: 0, dir: 'E' },
    basket: { c: 4, r: 2 },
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
    ball: { c: 5, r: 0, dir: 'W' },
    basket: { c: 1, r: 2 },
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
    ball: { c: 0, r: 2, dir: 'N' },
    basket: { c: 4, r: 2 },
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

  // ── 难度 2 · 5-6 岁 · 5×4 · 缺口 2 · 预置 6 · 试跑 5 ──
  {
    id: 'd2-a',
    difficulty: 2,
    ageLabel: '5-6 岁',
    cols: 5,
    rows: 4,
    ball: { c: 0, r: 2, dir: 'N' },
    basket: { c: 4, r: 3 },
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
    ball: { c: 1, r: 0, dir: 'W' },
    basket: { c: 4, r: 2 },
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
    ball: { c: 3, r: 0, dir: 'S' },
    basket: { c: 1, r: 3 },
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
    ball: { c: 1, r: 2, dir: 'S' },
    basket: { c: 4, r: 0 },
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
    ball: { c: 0, r: 2, dir: 'N' },
    basket: { c: 4, r: 3 },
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
    ball: { c: 4, r: 0, dir: 'S' },
    basket: { c: 1, r: 2 },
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
    ball: { c: 4, r: 2, dir: 'E' },
    basket: { c: 1, r: 0 },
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
    ball: { c: 0, r: 1, dir: 'E' },
    basket: { c: 3, r: 3 },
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
    ball: { c: 5, r: 2, dir: 'N' },
    basket: { c: 0, r: 0 },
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
    ball: { c: 5, r: 3, dir: 'W' },
    basket: { c: 0, r: 3 },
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
    ball: { c: 5, r: 1, dir: 'W' },
    basket: { c: 0, r: 3 },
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
    ball: { c: 1, r: 1, dir: 'W' },
    basket: { c: 5, r: 2 },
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

  // ── 难度 3 · 6-7 岁 · 7×3 · 缺口 3 · 预置 7 · 试跑 3 ──
  {
    id: 'd3-a',
    difficulty: 3,
    ageLabel: '6-7 岁',
    cols: 7,
    rows: 3,
    ball: { c: 1, r: 2, dir: 'N' },
    basket: { c: 4, r: 0 },
    fixed: [
      { kind: 'curve', c: 1, r: 1, opens: ['S', 'E'] },
      { kind: 'track', c: 2, r: 1, opens: ['W', 'E'] },
      { kind: 'track', c: 3, r: 1, opens: ['W', 'E'] },
      { kind: 'curve', c: 4, r: 1, opens: ['W', 'S'] },
      { kind: 'track', c: 5, r: 2, opens: ['W', 'E'] },
      { kind: 'fan', c: 6, r: 2, out: 'N' },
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
    ball: { c: 5, r: 0, dir: 'S' },
    basket: { c: 1, r: 3 },
    fixed: [
      { kind: 'track', c: 5, r: 1, opens: ['N', 'S'] },
      { kind: 'track', c: 5, r: 2, opens: ['N', 'S'] },
      { kind: 'curve', c: 5, r: 3, opens: ['N', 'W'] },
      { kind: 'curve', c: 3, r: 2, opens: ['S', 'W'] },
      { kind: 'gate', c: 2, r: 2, opens: ['W', 'E'], color: 'red' },
      { kind: 'track', c: 1, r: 2, opens: ['W', 'E'] },
      { kind: 'fan', c: 0, r: 3, out: 'E' }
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
    ball: { c: 0, r: 0, dir: 'E' },
    basket: { c: 3, r: 2 },
    fixed: [
      { kind: 'track', c: 1, r: 0, opens: ['W', 'E'] },
      { kind: 'fan', c: 2, r: 0, out: 'S' },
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
    ball: { c: 0, r: 0, dir: 'E' },
    basket: { c: 2, r: 3 },
    fixed: [
      { kind: 'track', c: 1, r: 0, opens: ['W', 'E'] },
      { kind: 'curve', c: 3, r: 0, opens: ['W', 'S'] },
      { kind: 'curve', c: 3, r: 1, opens: ['N', 'W'] },
      { kind: 'track', c: 2, r: 1, opens: ['W', 'E'] },
      { kind: 'curve', c: 1, r: 1, opens: ['E', 'S'] },
      { kind: 'fan', c: 0, r: 2, out: 'S' },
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
    ball: { c: 5, r: 3, dir: 'E' },
    basket: { c: 1, r: 0 },
    fixed: [
      { kind: 'curve', c: 6, r: 3, opens: ['W', 'N'] },
      { kind: 'curve', c: 6, r: 2, opens: ['S', 'W'] },
      { kind: 'curve', c: 4, r: 3, opens: ['N', 'W'] },
      { kind: 'fan', c: 3, r: 3, out: 'N' },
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
    ball: { c: 5, r: 2, dir: 'E' },
    basket: { c: 1, r: 1 },
    fixed: [
      { kind: 'curve', c: 6, r: 2, opens: ['W', 'N'] },
      { kind: 'fan', c: 6, r: 1, out: 'W' },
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

  // ── 难度 4 · 7-8 岁 · 7×5 · 缺口 4 · 预置 8 · 试跑 2 ──
  {
    id: 'd4-a',
    difficulty: 4,
    ageLabel: '7-8 岁',
    cols: 7,
    rows: 5,
    ball: { c: 5, r: 3, dir: 'S' },
    basket: { c: 2, r: 1 },
    fixed: [
      { kind: 'curve', c: 5, r: 4, opens: ['N', 'W'] },
      { kind: 'curve', c: 4, r: 4, opens: ['E', 'N'] },
      { kind: 'track', c: 4, r: 2, opens: ['N', 'S'] },
      { kind: 'track', c: 5, r: 1, opens: ['W', 'E'] },
      { kind: 'fan', c: 6, r: 0, out: 'W' },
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
    ball: { c: 4, r: 0, dir: 'E' },
    basket: { c: 0, r: 1 },
    fixed: [
      { kind: 'track', c: 5, r: 0, opens: ['W', 'E'] },
      { kind: 'curve', c: 6, r: 0, opens: ['W', 'S'] },
      { kind: 'curve', c: 6, r: 1, opens: ['N', 'W'] },
      { kind: 'track', c: 4, r: 1, opens: ['W', 'E'] },
      { kind: 'curve', c: 3, r: 0, opens: ['S', 'W'] },
      { kind: 'track', c: 2, r: 1, opens: ['N', 'S'] },
      { kind: 'gate', c: 1, r: 2, opens: ['W', 'E'], color: 'red' },
      { kind: 'fan', c: 0, r: 2, out: 'N' }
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
    ball: { c: 5, r: 1, dir: 'E' },
    basket: { c: 0, r: 3 },
    fixed: [
      { kind: 'curve', c: 6, r: 1, opens: ['W', 'S'] },
      { kind: 'track', c: 6, r: 2, opens: ['N', 'S'] },
      { kind: 'curve', c: 6, r: 4, opens: ['N', 'W'] },
      { kind: 'track', c: 5, r: 4, opens: ['W', 'E'] },
      { kind: 'fan', c: 4, r: 3, out: 'W' },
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
    ball: { c: 5, r: 3, dir: 'E' },
    basket: { c: 0, r: 1 },
    fixed: [
      { kind: 'curve', c: 6, r: 3, opens: ['W', 'S'] },
      { kind: 'fan', c: 6, r: 4, out: 'W' },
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
    ball: { c: 4, r: 3, dir: 'W' },
    basket: { c: 0, r: 0 },
    fixed: [
      { kind: 'curve', c: 3, r: 3, opens: ['E', 'N'] },
      { kind: 'fan', c: 3, r: 1, out: 'W' },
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
    ball: { c: 5, r: 1, dir: 'E' },
    basket: { c: 1, r: 2 },
    fixed: [
      { kind: 'fan', c: 6, r: 1, out: 'S' },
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
  }
]

export function findLevel(id) {
  for (let i = 0; i < LEVELS.length; i++) {
    if (LEVELS[i].id === id) return LEVELS[i]
  }
  return null
}
