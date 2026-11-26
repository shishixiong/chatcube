/**
 * 关卡编译器 + 生成器（构建期工具，不进 App）
 * node author.mjs
 *
 * 为什么需要它：24 道题 = 约 240 个格子，手算每格该是 track 还是 curve，
 * 错一格整题就废。上次手推 3 题就漏了篮子，这次让机器推导 + 用求解器淘汰。
 *
 * 调试：DBG=1 node author.mjs 可看到每道候选被淘汰的原因。
 *
 * 流程：
 *   1. 随机游走生成候选路径（不自交、不贴边重复、篮子离起点够远）
 *   2. 在路径上布置 switch / gate / fan
 *   3. 从路径推导每格形状（entry 边 + exit 边 → track / curve）
 *   4. 用求解器验证：唯一解、每缺口必需、零件盘充足
 *   5. 只留通过验证的，按难度分档、按「内部难度分」排序后每档取 6 条
 *   6. 输出 levels.js
 */

import { writeFileSync } from 'fs'

// ── 基础几何 ──────────────────────────────────────────────
const DELTA = { E: [1, 0], S: [0, 1], W: [-1, 0], N: [0, -1] }
const OPP = { E: 'W', W: 'E', N: 'S', S: 'N' }
const ALL_DIRS = ['E', 'S', 'W', 'N']

class Rng {
  constructor(seed) { this.s = seed % 2147483647; if (this.s <= 0) this.s += 2147483646 }
  next() { this.s = (this.s * 16807) % 2147483647; return (this.s - 1) / 2147483646 }
  int(n) { return Math.floor(this.next() * n) }
  pick(arr) { return arr[this.int(arr.length)] }
  shuffle(arr) {
    const a = arr.slice()
    for (let i = a.length - 1; i > 0; i--) {
      const j = this.int(i + 1)
      const t = a[i]; a[i] = a[j]; a[j] = t
    }
    return a
  }
}

const key = (c, r) => c + ',' + r
const dirOf = (a, b) => {
  for (const d of ALL_DIRS) {
    if (a.c + DELTA[d][0] === b.c && a.r + DELTA[d][1] === b.r) return d
  }
  throw new Error('not adjacent')
}

/** entry 边 + exit 边 → 形状 */
function shapeFor(entry, exit) {
  if (entry === exit) return null // U 形回头，非法
  if (entry === OPP[exit]) {
    const horiz = entry === 'E' || entry === 'W'
    return { kind: 'track', opens: horiz ? ['W', 'E'] : ['N', 'S'] }
  }
  return { kind: 'curve', opens: [entry, exit] }
}

function sigOf(p) {
  if (p.kind === 'curve') return 'curve:' + p.opens.slice().sort().join('')
  if (p.kind === 'track') return 'track:' + p.opens.slice().sort().join('')
  if (p.kind === 'fan') return 'fan:' + p.out
  if (p.kind === 'switch') return 'switch:' + (p.color || '')
  return p.kind
}

// ── 递推（与 logic.js 同源，独立实现一遍用于交叉校验）──────
function runChain(level, filledMap) {
  const board = new Map()
  board.set(key(level.basket.c, level.basket.r), { kind: 'basket', c: level.basket.c, r: level.basket.r })
  for (const f of level.fixed) board.set(key(f.c, f.r), f)
  if (filledMap) {
    for (const [k, cell] of filledMap) {
      if (!cell) continue
      const [c, r] = k.split(',').map(Number)
      board.set(k, Object.assign({}, cell, { c, r }))
    }
  }
  const openGates = new Set()
  let state = { c: level.ball.c, r: level.ball.r, dir: level.ball.dir }
  const limit = 4 * level.cols * level.rows
  for (let i = 0; i < limit; i++) {
    const dv = DELTA[state.dir]
    const nc = state.c + dv[0]
    const nr = state.r + dv[1]
    if (nc < 0 || nc >= level.cols || nr < 0 || nr >= level.rows) return 'out'
    const cell = board.get(key(nc, nr))
    if (!cell) return 'gap'
    if (cell.kind === 'basket') return 'win'
    const entry = OPP[state.dir]
    if (cell.kind === 'fan') { state = { c: nc, r: nr, dir: cell.out }; continue }
    if (cell.kind === 'switch') { openGates.add(cell.color); state = { c: nc, r: nr, dir: state.dir }; continue }
    if (cell.kind === 'gate') {
      if (!openGates.has(cell.color)) return 'gate'
      state = { c: nc, r: nr, dir: state.dir }
      continue
    }
    const opens = cell.opens || []
    if (opens.indexOf(entry) < 0) return 'wall'
    const exit = opens[0] === entry ? opens[1] : opens[0]
    state = { c: nc, r: nr, dir: exit }
  }
  return 'loop'
}

/** 穷举所有填法，返回解的个数 + 是否每个缺口都必需 */
function inspect(level) {
  const cands = []
  const seen = new Set()
  for (const t of level.tray) {
    const s = sigOf(t)
    if (!seen.has(s)) { seen.add(s); cands.push(t) }
  }
  const n = level.gaps.length
  const pick = new Array(n).fill(0)
  const solutions = []
  const rec = (idx) => {
    if (idx === n) {
      const m = new Map()
      for (let i = 0; i < n; i++) m.set(key(level.gaps[i].c, level.gaps[i].r), cands[pick[i]])
      if (runChain(level, m) === 'win') solutions.push(pick.slice())
      return
    }
    for (let ci = 0; ci < cands.length; ci++) { pick[idx] = ci; rec(idx + 1) }
  }
  rec(0)

  if (solutions.length !== 1) return { ok: false, why: solutions.length + ' solutions' }

  const sol = solutions[0]
  // 零件份数是否够
  const need = new Map()
  sol.forEach((ci) => { const s = sigOf(cands[ci]); need.set(s, (need.get(s) || 0) + 1) })
  const have = new Map()
  level.tray.forEach((t) => { const s = sigOf(t); have.set(s, (have.get(s) || 0) + 1) })
  for (const [s, k] of need) if ((have.get(s) || 0) < k) return { ok: false, why: 'tray short of ' + s }

  // 每个缺口都必须填
  const base = new Map()
  sol.forEach((ci, i) => base.set(key(level.gaps[i].c, level.gaps[i].r), cands[ci]))
  for (let i = 0; i < n; i++) {
    const t = new Map(base)
    t.delete(key(level.gaps[i].c, level.gaps[i].r))
    if (runChain(level, t) === 'win') return { ok: false, why: 'dead gap at ' + key(level.gaps[i].c, level.gaps[i].r) }
  }

  return { ok: true, answers: sol.map((ci, i) => ({ gap: level.gaps[i], cell: cands[ci] })) }
}

// ── 路径生成 ─────────────────────────────────────────────
function genPath(rng, cols, rows, len, opts) {
  const allowSingleLine = !!(opts && opts.allowSingleLine)
  for (let attempt = 0; attempt < 600; attempt++) {
    const start = { c: rng.int(cols), r: rng.int(rows) }
    const used = new Set([key(start.c, start.r)])
    const path = [start]

    const grow = () => {
      if (path.length === len) return true
      const cur = path[path.length - 1]
      const prev = path.length > 1 ? path[path.length - 2] : null
      const dirs = rng.shuffle(ALL_DIRS)
      for (const d of dirs) {
        const nc = cur.c + DELTA[d][0]
        const nr = cur.r + DELTA[d][1]
        if (nc < 0 || nc >= cols || nr < 0 || nr >= rows) continue
        if (used.has(key(nc, nr))) continue
        if (prev && prev.c === nc && prev.r === nr) continue
        path.push({ c: nc, r: nr })
        used.add(key(nc, nr))
        if (grow()) return true
        path.pop()
        used.delete(key(nc, nr))
      }
      return false
    }

    if (!grow()) continue
    const end = path[path.length - 1]
    const md = Math.abs(end.c - start.c) + Math.abs(end.r - start.r)
    if (md < 4) continue
    const cs = new Set(path.map((p) => p.c))
    const rs = new Set(path.map((p) => p.r))
    // 入门题要允许纯直线（单行/单列），否则「球走到篮子」这条最基本的课绪教不出来
    if (!allowSingleLine && (cs.size < 2 || rs.size < 2)) continue

    // 紧凑度：路径的包围盒越接近「格子数」，棋盘越饱满。
    // 稀疏的蛇形会让棋盘留大片空白，看起来像没画完（原型实测过）。
    const bboxC = Math.max(...path.map((p) => p.c)) - Math.min(...path.map((p) => p.c)) + 1
    const bboxR = Math.max(...path.map((p) => p.r)) - Math.min(...path.map((p) => p.r)) + 1
    const density = path.length / (bboxC * bboxR)
    // 密度门槛由 opts.checkDensity 控制（难度 1 不查）。
    // 之前用 path.length > 6 当条件，结果难度 1 的 7 格路径被误伤，整档生成 0 条。
    if (opts && opts.checkDensity && density < 0.5) continue

    let turns = 0
    for (let i = 1; i < path.length - 1; i++) {
      const d1 = dirOf(path[i - 1], path[i])
      const d2 = dirOf(path[i], path[i + 1])
      if (d1 !== d2) turns++
    }
    return { path, turns, density }
  }
  return null
}

// ── 单题构建 ─────────────────────────────────────────────
const TIER = {
  1: { cols: 6, rows: 3, fixed: 4, gaps: 1, traySize: 2, trials: -1, count: 12 },
  2: { cols: 6, rows: 4, fixed: 6, gaps: 2, traySize: 3, trials: 5, count: 12 },
  3: { cols: 7, rows: 4, fixed: 7, gaps: 3, traySize: 5, trials: 3, count: 6 },
  4: { cols: 7, rows: 5, fixed: 8, gaps: 4, traySize: 7, trials: 2, count: 6 }
}

function buildLevel(rng, difficulty, idx) {
  return buildLevelOpt(rng, difficulty, idx, difficulty === 1 && idx === 0)
}

function buildLevelOpt(rng, difficulty, idx, wantStraight) {
  const t = TIER[difficulty]
  const len = t.fixed + t.gaps + 2
  // wantStraight 由调用方传入：idx 会随失败次数变化，不能用 idx===0 判断，
  // 否则一旦首题失败、idx 变大，就永远进不了「直线题」分支（曾经卡死去重循环）。
  const gen = genPath(rng, t.cols, t.rows, len, {
    allowSingleLine: wantStraight,
    checkDensity: difficulty >= 2 && !wantStraight
  })
  if (!gen) { if (process.env.DBG) console.log('  [no path] straight=' + wantStraight); return null }
  const { path, turns } = gen
  if (wantStraight && turns > 0) return null

  const mids = path.slice(1, path.length - 1) // 中间格
  const letters = 'abcdefghijklmnopqrstuvwxyz'
  const suffix = idx < 26 ? letters[idx] : letters[Math.floor(idx / 26) - 1] + letters[idx % 26]
  const level = {
    id: 'd' + difficulty + '-' + suffix,
    difficulty,
    ageLabel: { 1: '5 岁', 2: '5-6 岁', 3: '6-7 岁', 4: '7-8 岁' }[difficulty],
    cols: t.cols,
    rows: t.rows,
    ball: { c: path[0].c, r: path[0].r, dir: dirOf(path[0], path[1]) },
    basket: { c: path[path.length - 1].c, r: path[path.length - 1].r },
    fixed: [],
    gaps: [],
    tray: [],
    trials: t.trials,
    intro: '',
    teach: ''
  }

  // 每格默认形状
  const shapes = []
  for (let i = 0; i < mids.length; i++) {
    const prev = path[i]
    const cur = mids[i]
    const next = path[i + 2]
    const entry = OPP[dirOf(prev, cur)]
    const exit = dirOf(cur, next)
    const s = shapeFor(entry, exit)
    if (!s) return null
    shapes.push({ c: cur.c, r: cur.r, entry, exit, shape: s })
  }

  // 选缺口：优先拐弯格（curve），避免相邻缺口
  const indexes = shapes.map((_, i) => i)
  const turnIdx = indexes.filter((i) => shapes[i].shape.kind === 'curve')
  const straIdx = indexes.filter((i) => shapes[i].shape.kind === 'track')
  let gapIdx = []

  // 风扇：难度 3+ 且存在拐弯格时，把某个拐弯格换成风扇（留在盘上，不是缺口）
  let fanAt = -1
  if (difficulty >= 3 && turnIdx.length >= 2) {
    fanAt = turnIdx[rng.int(turnIdx.length)]
  }

  if (difficulty >= 2) {
    const gapPool = rng.shuffle(indexes.filter((i) => i !== fanAt))
    for (const i of gapPool) {
      if (gapIdx.length >= t.gaps) break
      if (gapIdx.some((j) => Math.abs(j - i) === 1)) continue // 不挨着
      gapIdx.push(i)
    }
    // 凑不够就放宽相邻限制
    if (gapIdx.length < t.gaps) {
      for (const i of gapPool) {
        if (gapIdx.length >= t.gaps) break
        if (gapIdx.indexOf(i) >= 0) continue
        gapIdx.push(i)
      }
    }
    if (gapIdx.length !== t.gaps) return null
    gapIdx.sort((a, b) => a - b)
  }

  // 难度 1 的缺口有硬性形状要求（第 1 题要直轨，其余要拐弯），
  // 所以不能用「随机抽 1 个再检查」——那样命中率太低（6×3 棋盘上常常没有拐弯格）。
  // 正确做法：从符合形状要求的格子里直接选。
  if (difficulty === 1) {
    const want = idx === 0 ? 'track' : 'curve'
    const eligible = indexes.filter(
      (i) => i !== fanAt && shapes[i].shape.kind === want
    )
    if (eligible.length === 0) return null
    gapIdx = [eligible[rng.int(eligible.length)]]
  }

  // 布置 switch / gate（难度 2+）
  //
  // 【关键设计】开关必须构成真决策，不能是「唯一可能拼上去的那块」。
  // 做法：把开关放到路径上（不是缺口），另在「开关所在格」开一个缺口 ——
  // 这样孩子面对两个形状完全相同的件：开关 和 直轨。
  //   装直轨 → 球照样过，但门不开 → 撞门失败（第一次失败会教他）
  //   装开关 → 门开 → 通过
  // 两者都能装上，形状一样，孩子必须在「先开门的顺序」上推理，这才是 P2 的活证据。
  // 盘里因此必须有「同形状直轨」作为诱饵，不能省。
  let gateAt = -1
  let switchAt = -1
  if (difficulty >= 2) {
    const straightNotGap = indexes.filter(
      (i) => shapes[i].shape.kind === 'track' && !gapIdx.includes(i) && i !== fanAt
    )
    const back = straightNotGap.filter((i) => i > mids.length * 0.4)
    if (back.length === 0) return null
    gateAt = back[rng.int(back.length)]

    const before = indexes.filter(
      (i) => i < gateAt && i !== fanAt && shapes[i].shape.kind === 'track' && !gapIdx.includes(i)
    )
    if (before.length === 0) return null
    switchAt = before[rng.int(before.length)]

    // 开关格必须是缺口（否则孩子不用碰它）
    if (gapIdx.length < t.gaps) {
      gapIdx.push(switchAt)
    } else {
      const drop = gapIdx.find((i) => shapes[i].shape.kind === 'curve')
      if (drop === undefined) return null
      gapIdx[gapIdx.indexOf(drop)] = switchAt
    }
    gapIdx = Array.from(new Set(gapIdx)).sort((a, b) => a - b)
    if (gapIdx.length !== t.gaps) return null
  }

  // 落盘
  for (let i = 0; i < shapes.length; i++) {
    const s = shapes[i]
    if (gapIdx.includes(i)) { level.gaps.push({ c: s.c, r: s.r }); continue }
    if (i === fanAt) {
      if (s.exit === OPP[s.entry]) return null
      level.fixed.push({ kind: 'fan', c: s.c, r: s.r, out: s.exit })
      continue
    }
    if (i === gateAt) {
      // gate 必须直通
      if (s.shape.kind !== 'track') return null
      level.fixed.push({ kind: 'gate', c: s.c, r: s.r, color: 'red', opens: s.shape.opens })
      continue
    }
    if (i === switchAt) {
      if (s.shape.kind !== 'track') return null
      level.fixed.push({ kind: 'switch', c: s.c, r: s.r, color: 'red', opens: s.shape.opens })
      continue
    }
    level.fixed.push({ kind: s.shape.kind, c: s.c, r: s.r, opens: s.shape.opens })
  }
  // 缺口顺序必须与 path 顺序一致，求解器不关心顺序，但 UI 编号会——按 c,r 排
  level.gaps.sort((a, b) => (a.r - b.r) || (a.c - b.c))

  if (level.fixed.length !== t.fixed) { if (process.env.DBG) console.log('  [fixed count]', level.fixed.length, '!==', t.fixed); return null }

  // 缺口正确答案
  const answers = gapIdx.map((i) => {
    const s = shapes[i]
    if (i === switchAt) return { kind: 'switch', color: 'red', opens: s.shape.opens }
    return { kind: s.shape.kind, opens: s.shape.opens }
  })

  // 零件盘 = 答案 + 干扰件
  level.tray = answers.map((a) => Object.assign({}, a))

  // 干扰件必须与正解形状**不同**，否则孩子拿哪个都能通关，干扰件等于白放。
  // 候选池只放合法形状：curve 的两个开口必须相邻（相对的两开口 = 直轨，不是拐弯）。
  const answerSigs = new Set(answers.map(sigOf))
  // 干扰件候选池：所有合法形状（拐弯 4 种 × 2 个轨道方向 × 开关 2 方向），
  // 数量必须 >= 难度 4 所需的 3 个干扰件，且互不重复。
  const distractorPool = [
    { kind: 'curve', opens: ['W', 'N'] },
    { kind: 'curve', opens: ['W', 'S'] },
    { kind: 'curve', opens: ['E', 'N'] },
    { kind: 'curve', opens: ['E', 'S'] },
    { kind: 'track', opens: ['W', 'E'] },
    { kind: 'track', opens: ['N', 'S'] }
  ]
  // 蓝开关诱饵必须与红开关**同形状**才能互换（形状不同孩子根本装不上，诱饵失效）。
  // 所以这里不写死方向，而是从正解的红开关复制 opens，在选件阶段动态生成。
  if (difficulty >= 2) {
    const redSw = answers.find((a) => a.kind === 'switch')
    if (redSw) {
      distractorPool.push({ kind: 'switch', color: 'blue', opens: redSw.opens.slice() })
    }
  }
  const shuffled = rng.shuffle(distractorPool)
  const usedSigs = new Set(answers.map((a) => sigOf(a)))

  // 【强制】若正解里有开关，盘里必须有一个「与开关同形状的直轨」当诱饵。
  // 否则孩子只能把开关拼上去 —— 那不是决策，是唯一解，违反设计规则。
  const switchAnswer = answers.find((a) => a.kind === 'switch')
  if (switchAnswer) {
    const decoyTrack = { kind: 'track', opens: switchAnswer.opens.slice() }
    const decoySig = sigOf(decoyTrack)
    if (!usedSigs.has(decoySig)) {
      level.tray.push(decoyTrack)
      usedSigs.add(decoySig)
    } else {
      // 正解本身已有同形状轨道（罕见），说明两形状都被正解占用，此题作废
      return null
    }
  }

  for (const cand of shuffled) {
    if (level.tray.length >= t.traySize) break
    const cs = sigOf(cand)
    if (usedSigs.has(cs)) continue
    usedSigs.add(cs)
    level.tray.push(Object.assign({}, cand))
  }
  // 不再放宽约束补件：凑不齐就让这题作废，交给调用方重生成。
  // 放宽会造出「盘里两个一模一样」的废件，孩子看不出来但干扰失效。
  if (level.tray.length !== t.traySize) { if (process.env.DBG) console.log('  [tray size]', level.tray.length, '!==', t.traySize); return null }

  // 文案
  const hasGate = gateAt >= 0
  const hasFan = fanAt >= 0
  level.intro = hasFan
    ? '这里有风扇，它不听球的，只按自己的箭头吹。'
    : hasGate
      ? '把球送到篮子，路上有一扇锁着的门。'
      : difficulty === 1
        ? '把球送到篮子。'
        : '把缺口补齐，让球滚进篮子。'
  level.teach = hasFan
    ? '风扇格子不看球从哪来，只按箭头方向吹。'
    : hasGate
      ? '门是锁着的 —— 得有人先按开关，它才开。'
      : '看清楚球从哪边进来，再决定往哪拐。'

  const verdict = inspect(level)
  if (!verdict.ok) {
    if (process.env.DBG) console.log('  [inspect fail]', difficulty, idx, verdict.why, 'gaps', level.gaps.length, 'fixed', level.fixed.length, 'tray', level.tray.length)
    return null
  }

  // 按内容裁掉多余的行列：棋盘比内容大时，右侧/下方会出现整片空白格，
  // 看起来像没画完（原型阶段实际出现过）。裁到刚好包住所有元素。
  const allCells = level.fixed
    .map((f) => ({ c: f.c, r: f.r }))
    .concat(level.gaps.map((g) => ({ c: g.c, r: g.r })))
    .concat([{ c: level.ball.c, r: level.ball.r }, { c: level.basket.c, r: level.basket.r }])
  const maxC = Math.max(...allCells.map((p) => p.c))
  const maxR = Math.max(...allCells.map((p) => p.r))
  // 宽高都按内容裁到刚好，只保留 1 格余量给气泡/描边。
  // 下限 5 列 2 行：再小会让每格尺寸撑得过大，看起来像独立的方形按钮而不是棋盘。
  level.cols = Math.min(level.cols, Math.max(5, maxC + 1))
  level.rows = Math.min(level.rows, Math.max(2, maxR + 1))

  level.__score = turns * 2 + (hasFan ? 3 : 0) + (hasGate ? 2 : 0) +
    answers.filter((a) => a.kind === 'curve').length * 2
  return level
}

// ── 生成 + 挑选 ──────────────────────────────────────────
const rng = new Rng(20261124)
const perTier = { 1: [], 2: [], 3: [], 4: [] }

for (let d = 1; d <= 4; d++) {
  const seenSig = new Set()
  let tries = 0
  let straightDone = d !== 1   // 难度 2+ 不要求直线题，直接视为已完成
  let straightTries = 0
  while (perTier[d].length < 80 && tries < 12000) {
    tries++
    // 难度 1 的第 1 题固定要纯直线；但直线题本身可能构造不出来（棋盘/缺口约束冲突），
    // 所以给它 60 次机会，失败就降级为普通拐弯题 —— 否则会死锁在「永远试直线」。
    let wantStraight = false
    if (d === 1 && !straightDone) {
      straightTries++
      wantStraight = true
      if (straightTries > 60) { straightDone = true; wantStraight = false }
    }
    const lv = buildLevelOpt(rng, d, perTier[d].length, wantStraight)
    if (wantStraight && lv) straightDone = true
    if (!lv) continue
    // 去重：用「所有格子形状序列 + 缺口位置」当指纹，避免同一题换个 id
    const fp = lv.fixed.map((f) => f.c + f.r + sigOf(f)).sort().join('|') + '#' +
      lv.gaps.map((g) => g.c + ',' + g.r).join('|')
    if (seenSig.has(fp)) continue
    seenSig.add(fp)
    perTier[d].push(lv)
  }
  console.log(`难度 ${d}: 生成 ${perTier[d].length} 条可用候选（尝试 ${tries} 次）`)
}

const final = []
for (let d = 1; d <= 4; d++) {
  const target = TIER[d].count
  // 按内部难度分排序，取 target 条；优先保留形状多样的
  const sorted = perTier[d].slice().sort((a, b) => a.__score - b.__score)

  // 难度 1 的「方向桶」：球的行进方向 × 篮子相对方位。
  // 目标是每个桶最多取 2 题 —— 否则会出现 6 题里 4 题都是「球朝右、篮在右上」，
  // 孩子感受到的是同一道题（实测就踩过这个坑）。桶满了就跳过，等下一档补。
  const useOrientation = d === 1
  const bucketCount = new Map()
  const ORIENT_CAP = 2

  const chosen = []
  for (const lv of sorted) {
    if (chosen.length >= target) break
    // 尽量别与已选的缺口形状组合完全相同
    const combo = lv.gaps.map((g) => g.c + ',' + g.r).join('|')
    if (chosen.some((c) => c.__combo === combo)) continue
    if (useOrientation) {
      const isStraight = lv.fixed.filter((f) => f.kind === 'curve').length === 0
      const dc = lv.basket.c - lv.ball.c
      const dr = lv.basket.r - lv.ball.r
      const relC = dc > 0 ? 'R' : dc < 0 ? 'L' : 'M'
      const relR = dr > 0 ? 'D' : dr < 0 ? 'U' : 'M'
      // 直线题单独一个桶，且只允许 1 题（它是入门第一课的锚）
      const bucket = isStraight ? 'STRAIGHT' : (lv.ball.dir + relC + relR)
      const cap = isStraight ? 1 : ORIENT_CAP
      const cur = bucketCount.get(bucket) || 0
      if (cur >= cap) continue
      bucketCount.set(bucket, cur + 1)
      lv.__bucket = bucket
    }
    lv.__combo = combo
    chosen.push(lv)
  }
  // 桶约束可能导致凑不满，放宽一次（仍保持方向桶尽量均衡）
  if (chosen.length < target) {
    for (const lv of sorted) {
      if (chosen.length >= target) break
      if (chosen.some((c) => c.id === lv.id)) continue
      const combo = lv.gaps.map((g) => g.c + ',' + g.r).join('|')
      if (chosen.some((c) => c.__combo === combo)) continue
      lv.__combo = combo
      chosen.push(lv)
    }
  }
  console.log(`难度 ${d}: 目标 ${target} 题，实际选出 ${chosen.length} 题` +
    (useOrientation ? `（方向桶 ${bucketCount.size} 个）` : ''))
  for (const lv of chosen) { delete lv.__combo; delete lv.__score; delete lv.__bucket; final.push(lv) }
}

// 重编 id 并重排：按难度分档、档内由易到难，id 连续 d1-a..d1-f
const letterFor = (i) => i < 26 ? String.fromCharCode(97 + i) : 'z' + String.fromCharCode(97 + i - 26)
const ordered = []
for (let d = 1; d <= 4; d++) {
  const inTier = final.filter((lv) => lv.difficulty === d)
  inTier.sort((a, b) => {
    const ca = a.fixed.filter((f) => f.kind === 'curve').length
    const cb = b.fixed.filter((f) => f.kind === 'curve').length
    if (ca !== cb) return ca - cb
    return a.id < b.id ? -1 : 1
  })
  inTier.forEach((lv, i) => { lv.id = 'd' + d + '-' + letterFor(i); ordered.push(lv) })
}
final.length = 0
final.push(...ordered)

console.log('\n最终 24 题：')
for (const lv of final) {
  const gapShapes = lv.gaps.map((g) => {
    const f = lv.fixed.find((x) => x.c === g.c && x.r === g.r)
    return '?'
  }).join(',')
  console.log(`  ${lv.id} ${lv.cols}×${lv.rows} 固定${lv.fixed.length} 缺口${lv.gaps.length} 盘${lv.tray.length}`)
}

// ── 输出 levels.js ───────────────────────────────────────
function cellLit(c) {
  const parts = [`kind: '${c.kind}'`, `c: ${c.c}`, `r: ${c.r}`]
  if (c.opens) parts.push(`opens: [${c.opens.map((o) => `'${o}'`).join(', ')}]`)
  if (c.out) parts.push(`out: '${c.out}'`)
  if (c.color) parts.push(`color: '${c.color}'`)
  return '{ ' + parts.join(', ') + ' }'
}
function pieceLit(p) {
  const parts = [`kind: '${p.kind}'`]
  if (p.opens) parts.push(`opens: [${p.opens.map((o) => `'${o}'`).join(', ')}]`)
  if (p.out) parts.push(`out: '${p.out}'`)
  if (p.color) parts.push(`color: '${p.color}'`)
  return '{ ' + parts.join(', ') + ' }'
}

const out = []
out.push('/**')
out.push(' * 连锁反应工厂 —— 24 题关卡数据')
out.push(' *')
out.push(' * 本文件由 author.mjs 生成，不要手改：改 author.mjs 的生成规则后重跑。')
out.push(' * 每题都经过求解器验证：唯一解 / 每个缺口都必需 / 零件盘份数充足。')
out.push(' *')
out.push(' * 坐标：col 向右、row 向下，0-based。opens 指「边缘」不是「行进方向」。')
out.push(' */')
out.push('')
out.push('export const LEVELS = [')

let lastDiff = 0
for (const lv of final) {
  if (lv.difficulty !== lastDiff) {
    if (lastDiff !== 0) out.push('')
    out.push(`  // ── 难度 ${lv.difficulty} · ${lv.ageLabel} · ${lv.cols}×${lv.rows} · 缺口 ${lv.gaps.length} · 预置 ${lv.fixed.length} · 试跑 ${lv.trials < 0 ? '不限' : lv.trials} ──`)
    lastDiff = lv.difficulty
  }
  out.push('  {')
  out.push(`    id: '${lv.id}',`)
  out.push(`    difficulty: ${lv.difficulty},`)
  out.push(`    ageLabel: '${lv.ageLabel}',`)
  out.push(`    cols: ${lv.cols},`)
  out.push(`    rows: ${lv.rows},`)
  out.push(`    ball: { c: ${lv.ball.c}, r: ${lv.ball.r}, dir: '${lv.ball.dir}' },`)
  out.push(`    basket: { c: ${lv.basket.c}, r: ${lv.basket.r} },`)
  out.push('    fixed: [')
  out.push(lv.fixed.map((f) => '      ' + cellLit(f)).join(',\n'))
  out.push('    ],')
  out.push('    gaps: [')
  out.push(lv.gaps.map((g) => `      { c: ${g.c}, r: ${g.r} }`).join(',\n'))
  out.push('    ],')
  out.push('    tray: [')
  out.push(lv.tray.map((p) => '      ' + pieceLit(p)).join(',\n'))
  out.push('    ],')
  out.push(`    trials: ${lv.trials},`)
  out.push(`    intro: '${lv.intro}',`)
  out.push(`    teach: '${lv.teach}'`)
  out.push('  }' + (lv.id === final[final.length - 1].id ? '' : ','))
}
out.push(']')
out.push('')
out.push('export function findLevel(id) {')
out.push('  for (let i = 0; i < LEVELS.length; i++) {')
out.push('    if (LEVELS[i].id === id) return LEVELS[i]')
out.push('  }')
out.push('  return null')
out.push('}')
out.push('')

writeFileSync('levels.js', out.join('\n'), 'utf8')
console.log('\n已写入 levels.js，共 ' + final.length + ' 题')
