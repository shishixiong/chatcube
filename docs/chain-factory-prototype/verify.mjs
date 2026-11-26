/**
 * 题库独立校验器（构建期）
 * node verify.mjs
 *
 * 关键：本文件的递推实现是**独立重写**的，不 import author.mjs / logic.js 的递推，
 * 只 import 生成好的 levels.js。否则生成器和校验器同源出错，校验等于没做。
 *
 * 每题校验 7 项：
 *   1. 可解
 *   2. 唯一解（按形状去重）
 *   3. 每个缺口都必需（去掉任一缺口仍能通关 = 废缺口）
 *   4. 零件盘份数 >= 解所需份数
 *   5. 没有「盘里零件过多导致同形状可互换」的伪唯一（即解的每种形状份数唯一）
 *   6. 几何合法：所有格子不越界、不重叠；球起点不是缺口/固定件；篮子唯一
 *   7. 球从起点到篮子可达步数 < 上限（防死循环题）
 */

import { LEVELS } from './levels.js'

const D = { E: [1, 0], S: [0, 1], W: [-1, 0], N: [0, -1] }
const OPP = { E: 'W', W: 'E', N: 'S', S: 'N' }
const K = (c, r) => c + ',' + r

function sig(p) {
  if (p.kind === 'curve' || p.kind === 'track' || p.kind === 'gate') {
    return p.kind + ':' + p.opens.slice().sort().join('')
  }
  if (p.kind === 'switch') return 'switch:' + (p.color || '')
  if (p.kind === 'fan') return 'fan:' + p.out
  return p.kind
}

/** 跑链，返回 {result, steps} */
function run(lv, filled) {
  const board = new Map()
  board.set(K(lv.basket.c, lv.basket.r), { kind: 'basket', c: lv.basket.c, r: lv.basket.r })
  for (const f of lv.fixed) board.set(K(f.c, f.r), f)
  if (filled) {
    for (const [k, cell] of filled) {
      if (!cell) continue
      const [c, r] = k.split(',').map(Number)
      board.set(k, { ...cell, c, r })
    }
  }
  const gates = new Set()
  let st = { c: lv.ball.c, r: lv.ball.r, dir: lv.ball.dir }
  const limit = 6 * lv.cols * lv.rows
  for (let step = 0; step < limit; step++) {
    const [dc, dr] = D[st.dir]
    const c = st.c + dc
    const r = st.r + dr
    if (c < 0 || c >= lv.cols || r < 0 || r >= lv.rows) return { result: 'out', steps: step }
    const cell = board.get(K(c, r))
    if (!cell) return { result: 'gap', steps: step }
    if (cell.kind === 'basket') return { result: 'win', steps: step }
    const entry = OPP[st.dir]
    if (cell.kind === 'fan') {
      st = { c, r, dir: cell.out }
      continue
    }
    if (cell.kind === 'switch') {
      gates.add(cell.color)
      st = { c, r, dir: st.dir }
      continue
    }
    if (cell.kind === 'gate') {
      if (!gates.has(cell.color)) return { result: 'gate', steps: step }
      st = { c, r, dir: st.dir }
      continue
    }
    const opens = cell.opens || []
    if (!opens.includes(entry)) return { result: 'wall', steps: step }
    const exit = opens[0] === entry ? opens[1] : opens[0]
    st = { c, r, dir: exit }
  }
  return { result: 'loop', steps: limit }
}

let fails = 0
const rows = []

for (const lv of LEVELS) {
  const problems = []

  // 6. 几何合法性
  const occupied = new Map()
  for (const f of lv.fixed) {
    const k = K(f.c, f.r)
    if (occupied.has(k)) problems.push('格子重叠 ' + k)
    occupied.set(k, f)
    if (f.c < 0 || f.c >= lv.cols || f.r < 0 || f.r >= lv.rows) problems.push('越界 ' + k)
  }
  for (const g of lv.gaps) {
    const k = K(g.c, g.r)
    if (occupied.has(k)) problems.push('缺口与固定件重叠 ' + k)
    occupied.set(k, { gap: true })
    if (g.c < 0 || g.c >= lv.cols || g.r < 0 || g.r >= lv.rows) problems.push('缺口越界 ' + k)
  }
  const bk = K(lv.basket.c, lv.basket.r)
  if (occupied.has(bk)) problems.push('篮子与其他元素重叠 ' + bk)
  if (K(lv.ball.c, lv.ball.r) === bk) problems.push('球起点即篮子')

  // 1. 可解 + 2. 唯一解
  const cands = []
  const seen = new Set()
  for (const t of lv.tray) {
    const s = sig(t)
    if (!seen.has(s)) { seen.add(s); cands.push(t) }
  }
  const n = lv.gaps.length
  const pick = new Array(n).fill(0)
  const sols = []
  const rec = (i) => {
    if (i === n) {
      const m = new Map()
      for (let j = 0; j < n; j++) m.set(K(lv.gaps[j].c, lv.gaps[j].r), cands[pick[j]])
      if (run(lv, m).result === 'win') sols.push(pick.slice())
      return
    }
    for (let ci = 0; ci < cands.length; ci++) { pick[i] = ci; rec(i + 1) }
  }
  rec(0)

  if (sols.length === 0) problems.push('不可解')
  if (sols.length > 1) problems.push(sols.length + ' 个解（应唯一）')

  let winSteps = -1
  if (sols.length >= 1) {
    const sol = sols[0]

    // 4. 零件份数
    const need = new Map()
    sol.forEach((ci) => { const s = sig(cands[ci]); need.set(s, (need.get(s) || 0) + 1) })
    const have = new Map()
    lv.tray.forEach((t) => { const s = sig(t); have.set(s, (have.get(s) || 0) + 1) })
    for (const [s, k] of need) {
      if ((have.get(s) || 0) < k) problems.push('零件不足 ' + s + ' 需' + k + ' 有' + (have.get(s) || 0))
    }

    // 5. 干扰件必须是真干扰：盘里存在的、与「正解用到的形状」不同的件
    const answerSigSet = new Set()
    const answerNeed = new Map()
    sol.forEach((ci) => {
      const s = sig(cands[ci])
      answerSigSet.add(s)
      answerNeed.set(s, (answerNeed.get(s) || 0) + 1)
    })
    const traySigs = lv.tray.map(sig)
    const realDistractors = traySigs.filter((s) => !answerSigSet.has(s))
    if (realDistractors.length === 0 && lv.tray.length > lv.gaps.length) {
      problems.push('盘里没有真干扰件（多出的件都与正解同形状）')
    }
    // 盘内重复只在「正解形状超出所需份数」时才是废件：
    // 两个缺口都要同一种拐弯，盘里放两份是必须的，不算重复。
    // 干扰件（正解里没有的形状）各放一份即可，本来 need=0，不能按此规则判。
    const trayCount = new Map()
    traySigs.forEach((s) => trayCount.set(s, (trayCount.get(s) || 0) + 1))
    for (const [s, need] of answerNeed) {
      const cnt = trayCount.get(s) || 0
      if (cnt > need) problems.push('正解形状多余 ' + s + '×' + (cnt - need))
    }
    // 干扰件之间不得重复（两个一样的干扰件是废件）
    const distractorSigs = traySigs.filter((s) => !answerSigSet.has(s))
    const dCount = new Map()
    distractorSigs.forEach((s) => dCount.set(s, (dCount.get(s) || 0) + 1))
    for (const [s, cnt] of dCount) {
      if (cnt > 1) problems.push('干扰件重复 ' + s + '×' + cnt)
    }

    // 6. 盘里不允许出现无效形状：curve 的两个开口必须相邻（相对 = 其实是直轨）
    for (const p of lv.tray) {
      if (p.kind === 'curve') {
        const [a, b] = p.opens
        if (a === OPP[b]) problems.push('盘内有无效拐弯 ' + p.opens.join(''))
      }
    }

    // 7. 【设计规则】开关必须构成真决策：
    //    正解里有开关时，盘里必须存在「同形状直轨」，且把开关换成直轨后【不通关】
    //    （球会撞门）。这两条一起才证明：孩子装了直轨也能过这一段，但门不开。
    const switchIdx = sol.findIndex((ci) => cands[ci].kind === 'switch')
    if (switchIdx >= 0) {
      const swOpens = cands[sol[switchIdx]].opens.slice().sort().join('')
      const decoy = lv.tray.find(
        (p) => p.kind === 'track' && p.opens && p.opens.slice().sort().join('') === swOpens
      )
      if (!decoy) {
        problems.push('缺诱饵：盘里没有与开关同形状的直轨（开关成了唯一选择，不构成决策）')
      } else {
        const alt = new Map()
        sol.forEach((ci, j) => alt.set(K(lv.gaps[j].c, lv.gaps[j].r), cands[ci]))
        alt.set(K(lv.gaps[switchIdx].c, lv.gaps[switchIdx].r), decoy)
        const r2 = run(lv, alt)
        if (r2.result === 'win') problems.push('开关形同虚设：换成直轨也能通关')
      }

      // 8. 蓝色诱饵开关必须与红色正解开关同形状，否则孩子根本装不进去，诱饵失效
      const blueSwitches = lv.tray.filter((p) => p.kind === 'switch' && p.color === 'blue')
      for (const b of blueSwitches) {
        if (b.opens.slice().sort().join('') !== swOpens) {
          problems.push('蓝诱饵开关 [ ' + b.opens.join('') + ' ] 与红开关 [ ' + swOpens + ' ] 不同形状，无法互换')
        }
      }
    }

    // 3. 每个缺口都必需 + 7. 步数
    const base = new Map()
    sol.forEach((ci, j) => base.set(K(lv.gaps[j].c, lv.gaps[j].r), cands[ci]))
    const res = run(lv, base)
    winSteps = res.steps
    if (res.result !== 'win') problems.push('正解跑不通：' + res.result)
    if (winSteps > 200) problems.push('通关步数过多 ' + winSteps)

    for (let j = 0; j < n; j++) {
      const t = new Map(base)
      t.delete(K(lv.gaps[j].c, lv.gaps[j].r))
      if (run(lv, t).result === 'win') problems.push('废缺口 ' + K(lv.gaps[j].c, lv.gaps[j].r))
    }

    // 额外：解里每个缺口的形状在 tray 里的份数若 > 需求份数，说明有冗余同形件，
    // 孩子可能拿错份数——不算错误，但记录。
  }

  const ok = problems.length === 0
  if (!ok) fails++
  rows.push({ id: lv.id, d: lv.difficulty, ok, steps: winSteps, sols: sols.length, problems })
}

// 输出
console.log('═'.repeat(72))
console.log('id'.padEnd(8), '难度', '解数', '步数', '判定')
console.log('─'.repeat(72))
for (const r of rows) {
  console.log(
    r.id.padEnd(8),
    String(r.d).padEnd(4),
    String(r.sols).padEnd(4),
    String(r.steps).padEnd(4),
    r.ok ? 'PASS' : 'FAIL  ' + r.problems.join('; ')
  )
}
console.log('═'.repeat(72))

// 分档统计
const byD = {}
for (const r of rows) {
  byD[r.d] = byD[r.d] || { n: 0, pass: 0, steps: [] }
  byD[r.d].n++
  if (r.ok) { byD[r.d].pass++; byD[r.d].steps.push(r.steps) }
}
console.log('\n分档：')
for (const d of [1, 2, 3, 4]) {
  const s = byD[d]
  if (!s) continue
  const avg = s.steps.length ? (s.steps.reduce((a, b) => a + b, 0) / s.steps.length).toFixed(1) : '-'
  console.log(`  难度 ${d}: ${s.pass}/${s.n} 通过，平均 ${avg} 步`)
}
console.log(`\n总计 ${rows.filter((r) => r.ok).length}/${rows.length} 通过`)

// ── 方向多样性检查（只查难度 1）─────────────────────────
// 难度 1 是孩子第一个接触的档，若 12 题里大半都是「球朝右、篮在右上」，
// 孩子感受到的是同一道题重复。这里把「方向桶」写进校验，
// 以后改生成器时若退化了会立刻暴露。
const ORIENT_CAP = 3   // 同桶最多 3 题（生成器目标 2，兜底放宽允许到 3）
const d1 = LEVELS.filter((l) => l.difficulty === 1)
if (d1.length > 0) {
  const bucket = new Map()
  for (const lv of d1) {
    const isStraight = lv.fixed.filter((f) => f.kind === 'curve').length === 0
    const dc = lv.basket.c - lv.ball.c
    const dr = lv.basket.r - lv.ball.r
    const relC = dc > 0 ? 'R' : dc < 0 ? 'L' : 'M'
    const relR = dr > 0 ? 'D' : dr < 0 ? 'U' : 'M'
    const key = isStraight ? 'STRAIGHT' : (lv.ball.dir + relC + relR)
    bucket.set(key, (bucket.get(key) || 0) + 1)
  }
  const worst = Math.max(...bucket.values())
  const straight = bucket.get('STRAIGHT') || 0
  console.log('\n难度 1 方向多样性：')
  console.log(`  方向桶数：${bucket.size}（越多越不雷同，建议 ≥ 5）`)
  console.log(`  同桶最多：${worst} 题（上限 ${ORIENT_CAP}）`)
  console.log(`  纯直线题：${straight} 题（应为 1，它是入门第一课的锚）`)
  if (worst > ORIENT_CAP) {
    console.log(`  ✗ 某方向重复过多（${worst} > ${ORIENT_CAP}）`)
  }
  if (straight !== 1) {
    console.log(`  ✗ 纯直线题数量异常（${straight}，应恰好 1）`)
  }
  if (bucket.size < 5) {
    console.log(`  ✗ 方向桶太少（${bucket.size} < 5）`)
  }
}

// 各档期望题数（与 author.mjs 的 TIER[].count 保持一致）
const EXPECT_COUNT = { 1: 12, 2: 12, 3: 6, 4: 6 }
const expectedTotal = Object.values(EXPECT_COUNT).reduce((a, b) => a + b, 0)
if (LEVELS.length !== expectedTotal) {
  console.log(`\n⚠ 题数 ${LEVELS.length}，应为 ${expectedTotal}`)
  fails++
}

process.exit(fails === 0 ? 0 : 1)
