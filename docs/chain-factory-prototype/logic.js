/**
 * 连锁反应工厂 —— 纯逻辑
 *
 * 与 ArkTS 侧 utils/ChainFactoryLogic.ets 一一对应。
 * 全部纯函数，无 DOM、无随机、无浮点 —— 同一摆法必得同一结果。
 */

export const DIRS = ['N', 'E', 'S', 'W']

export const DIR_VEC = {
  N: { dc: 0, dr: -1 },
  E: { dc: 1, dr: 0 },
  S: { dc: 0, dr: 1 },
  W: { dc: -1, dr: 0 }
}

/** 反方向：球朝 d 走，是从格子的 opposite(d) 边缘进来的 */
export function opposite(d) {
  return { N: 'S', S: 'N', E: 'W', W: 'E' }[d]
}

export function inBounds(level, c, r) {
  return c >= 0 && c < level.cols && r >= 0 && r < level.rows
}

export function keyOf(c, r) {
  return c + ',' + r
}

/** 把 level + 玩家填的零件合成一张完整棋盘 */
export function buildBoard(level, filled) {
  const board = new Map()
  // 篮子不是「零件」，是关卡属性 —— 必须单独落子，否则球到终点会被当成空格
  board.set(keyOf(level.basket.c, level.basket.r), {
    kind: 'basket',
    c: level.basket.c,
    r: level.basket.r
  })
  for (let i = 0; i < level.fixed.length; i++) {
    const cell = level.fixed[i]
    board.set(keyOf(cell.c, cell.r), cell)
  }
  if (filled) {
    for (const [k, cell] of filled) {
      if (!cell) continue
      // 零件盘里的对象只有形状（kind/opens），没有坐标 —— 落盘时必须补上 c/r，
      // 否则撞到这个格子时 stopAt 没有坐标，气泡和红叉会算成 NaN 跑到左上角。
      const parts = k.split(',')
      board.set(k, Object.assign({}, cell, { c: Number(parts[0]), r: Number(parts[1]) }))
    }
  }
  return board
}

/**
 * 推进一格。
 * 返回 { kind, state?, cell? }
 *   kind: 'running' | 'win' | 'wall' | 'gap' | 'out' | 'loop'
 */
export function step(level, board, state) {
  const vec = DIR_VEC[state.dir]
  const nc = state.c + vec.dc
  const nr = state.r + vec.dr

  if (!inBounds(level, nc, nr)) {
    return { kind: 'out', cell: { c: state.c, r: state.r } }
  }

  const cell = board.get(keyOf(nc, nr))
  if (!cell) {
    return { kind: 'gap', cell: { c: nc, r: nr } }
  }

  const entry = opposite(state.dir)

  if (cell.kind === 'basket') {
    return { kind: 'win', cell }
  }

  if (cell.kind === 'fan') {
    return { kind: 'running', state: { c: nc, r: nr, dir: cell.out }, cell }
  }

  if (cell.kind === 'switch') {
    return { kind: 'running', state: { c: nc, r: nr, dir: state.dir }, cell }
  }

  if (cell.kind === 'gate') {
    if (!board.__openGates || !board.__openGates.has(cell.color)) {
      return { kind: 'wall', reason: 'gate', cell }
    }
    return { kind: 'running', state: { c: nc, r: nr, dir: state.dir }, cell }
  }

  // track / curve：几何决定一切
  const opens = cell.opens || []
  if (opens.indexOf(entry) < 0) {
    return { kind: 'wall', reason: 'shape', cell }
  }
  const exit = opens[0] === entry ? opens[1] : opens[0]
  return { kind: 'running', state: { c: nc, r: nr, dir: exit }, cell }
}

/**
 * 跑完整条链。
 * 返回 { result, path, stopAt, openGates }
 *   path: 球走过的格子序列（含起点），用于预演线和回放
 */
export function runChain(level, filled) {
  const board = buildBoard(level, filled)
  board.__openGates = new Set()

  const path = [{ c: level.ball.c, r: level.ball.r, dir: level.ball.dir }]
  let state = { c: level.ball.c, r: level.ball.r, dir: level.ball.dir }
  const turnLimit = 4 * level.cols * level.rows

  for (let i = 0; i < turnLimit; i++) {
    const res = step(level, board, state)
    if (res.kind !== 'running') {
      return { result: res.kind, reason: res.reason, path, stopAt: res.cell, openGates: board.__openGates }
    }
    // 球经过 switch 时开门
    if (res.cell && res.cell.kind === 'switch') {
      board.__openGates.add(res.cell.color)
    }
    state = res.state
    path.push({ c: state.c, r: state.r, dir: state.dir })
  }
  return { result: 'loop', path, stopAt: state, openGates: board.__openGates }
}

/**
 * 预演线：从起点沿已确定路径画，遇到第一个未填缺口就停。
 * 返回 { path, stopAt } —— stopAt 为 null 表示一路通到篮或撞墙。
 */
export function previewPath(level, filled) {
  const r = runChain(level, filled)
  return { path: r.path, stopAt: r.result === 'gap' ? r.stopAt : null, result: r.result }
}

/**
 * 求解器：暴力枚举缺口的所有填法，找出正解集合。
 * 用于验证「题目唯一解 / 可解 / 每个零件都用得上」。
 * 只在构建期验证用，不进 ArkTS。
 */
export function solveAll(level) {
  const cands = []
  const seen = new Set()
  for (let i = 0; i < level.tray.length; i++) {
    const t = level.tray[i]
    const sig = t.kind + ':' + (t.opens ? t.opens.slice().sort().join('') : t.out)
    if (!seen.has(sig)) {
      seen.add(sig)
      cands.push(t)
    }
  }

  const solutions = []
  const n = level.gaps.length
  const pick = new Array(n).fill(-1)

  const rec = (idx) => {
    if (idx === n) {
      const filled = new Map()
      for (let i = 0; i < n; i++) {
        const g = level.gaps[i]
        filled.set(keyOf(g.c, g.r), cands[pick[i]])
      }
      const r = runChain(level, filled)
      if (r.result === 'win') {
        solutions.push(pick.slice())
      }
      return
    }
    for (let ci = 0; ci < cands.length; ci++) {
      // 已用的零件不能重复用（tray 里每种零件的份数另行校验）
      pick[idx] = ci
      rec(idx + 1)
    }
  }
  rec(0)

  return { candidates: cands, solutions }
}
