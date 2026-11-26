/**
 * 交叉验证：ArkTS 的 ChainFactoryLogic 与 JS 原型 logic.js 结果必须逐题一致。
 *
 * ArkTS 不能直接跑 Node，所以这里做的是「同一份数据 + 同一套算法」的双实现对拍：
 *   1. 从 ChainFactoryLevels.ets 里抽出 24 题数据（正则解析，不执行 ArkTS）
 *   2. 用 JS 原型的 runChain 跑一遍（已通过 verify.mjs）
 *   3. 用「重新实现的 ArkTS 版算法」跑一遍（转写自 ChainFactoryLogic.ets）
 *   4. 逐题比对 结果类型 / 停点 / 路径长度 / 开门颜色
 *
 * 注意：第 3 步的转写必须是**逐行照抄 ChainFactoryLogic.ets 的控制流**，
 * 否则这个测试只是自己和自己比对，没有价值。
 *
 * node docs/chain-factory-prototype/verify-arkts.mjs
 */

import { readFileSync } from 'fs'
import { LEVELS } from './levels.js'
import { runChain as jsRunChain, solveAll } from './logic.js'

const ETS_PATH = new URL('../../entry/src/main/ets/utils/ChainFactoryLevels.ets', import.meta.url)
const ETS_LOGIC_PATH = new URL('../../entry/src/main/ets/utils/ChainFactoryLogic.ets', import.meta.url)

const etsSrc = readFileSync(ETS_PATH, 'utf8')
const logicSrc = readFileSync(ETS_LOGIC_PATH, 'utf8')

// ── 1. 从 .ets 里解析 24 题 ────────────────────────────
function parseEtsLevels(src) {
  const body = src.slice(src.indexOf('export const CHAIN_FACTORY_LEVELS'))
  const entries = []
  // 以 "    id: 'd" 切块
  const chunks = body.split(/\n\s{4}id: '/).slice(1)
  for (const raw of chunks) {
    const chunk = "id: '" + raw
    const level = {}
    level.id = /id: '([^']+)'/.exec(chunk)[1]
    level.difficulty = Number(/difficulty: (\d+)/.exec(chunk)[1])
    level.cols = Number(/cols: (\d+)/.exec(chunk)[1])
    level.rows = Number(/rows: (\d+)/.exec(chunk)[1])
    level.ball = {
      c: Number(/ballC: (\d+)/.exec(chunk)[1]),
      r: Number(/ballR: (\d+)/.exec(chunk)[1]),
      dir: /ballDir: '([^']+)'/.exec(chunk)[1]
    }
    level.basket = {
      c: Number(/basketC: (\d+)/.exec(chunk)[1]),
      r: Number(/basketR: (\d+)/.exec(chunk)[1])
    }
    level.trials = Number(/trials: (-?\d+)/.exec(chunk)[1])

    const arr = (name) => {
      const m = new RegExp(name + ': \\[([\\s\\S]*?)\\n    \\]').exec(chunk)
      return m ? m[1] : ''
    }
    const parseCells = (text) => {
      const out = []
      const re = /\{ kind: '([^']+)'(?:, c: (\d+), r: (\d+))?(?:, opens: \[([^\]]*)\])?(?:, outDir: '([^']+)')?(?:, color: '([^']+)')? \}/g
      let m
      while ((m = re.exec(text)) !== null) {
        const cell = { kind: m[1] }
        if (m[2] !== undefined) { cell.c = Number(m[2]); cell.r = Number(m[3]) }
        if (m[4] !== undefined) {
          cell.opens = m[4].split(',').map((s) => s.trim().replace(/'/g, '')).filter(Boolean)
        }
        if (m[5] !== undefined) cell.outDir = m[5]
        if (m[6] !== undefined) cell.color = m[6]
        out.push(cell)
      }
      return out
    }
    level.fixed = parseCells(arr('fixed'))
    level.tray = parseCells(arr('tray'))
    const gapText = arr('gaps')
    level.gaps = []
    const gre = /\{ c: (\d+), r: (\d+) \}/g
    let gm
    while ((gm = gre.exec(gapText)) !== null) {
      level.gaps.push({ c: Number(gm[1]), r: Number(gm[2]) })
    }
    entries.push(level)
  }
  return entries
}

// ── 2. 转写 ArkTS 版算法（逐行对应 ChainFactoryLogic.ets）──────
function oppositeDir(dir) {
  if (dir === 'N') return 'S'
  if (dir === 'S') return 'N'
  if (dir === 'E') return 'W'
  return 'E'
}
function dirVecOf(dir) {
  if (dir === 'N') return { dc: 0, dr: -1 }
  if (dir === 'E') return { dc: 1, dr: 0 }
  if (dir === 'S') return { dc: 0, dr: 1 }
  return { dc: -1, dr: 0 }
}
const cellKey = (c, r) => c + ',' + r

function etsBuildBoard(level, filled) {
  const board = new Map()
  board.set(cellKey(level.basket.c, level.basket.r), {
    kind: 'basket', c: level.basket.c, r: level.basket.r, opens: []
  })
  for (const f of level.fixed) board.set(cellKey(f.c, f.r), f)
  if (filled) {
    for (const k of filled.keys()) {
      const cell = filled.get(k)
      if (!cell) continue
      const parts = k.split(',')
      board.set(k, {
        kind: cell.kind,
        c: Number(parts[0]),
        r: Number(parts[1]),
        opens: cell.opens,
        outDir: cell.outDir,
        color: cell.color
      })
    }
  }
  return board
}

function etsStep(level, board, state, openGates) {
  const vec = dirVecOf(state.dir)
  const nc = state.c + vec.dc
  const nr = state.r + vec.dr
  if (nc < 0 || nc >= level.cols || nr < 0 || nr >= level.rows) {
    return { kind: 'out', cell: { c: state.c, r: state.r } }
  }
  const cell = board.get(cellKey(nc, nr))
  if (!cell) return { kind: 'gap', cell: { c: nc, r: nr } }
  const entry = oppositeDir(state.dir)
  if (cell.kind === 'basket') return { kind: 'win', cell: { c: nc, r: nr } }
  if (cell.kind === 'fan') {
    return { kind: 'running', state: { c: nc, r: nr, dir: cell.outDir ?? 'E' }, cell: { c: nc, r: nr } }
  }
  if (cell.kind === 'switch') {
    return { kind: 'running', state: { c: nc, r: nr, dir: state.dir }, cell: { c: nc, r: nr } }
  }
  if (cell.kind === 'gate') {
    if (!openGates.has(cell.color ?? 'red')) {
      return { kind: 'gate', reason: 'gate', cell: { c: nc, r: nr } }
    }
    return { kind: 'running', state: { c: nc, r: nr, dir: state.dir }, cell: { c: nc, r: nr } }
  }
  const opens = cell.opens ?? []
  if (opens.indexOf(entry) < 0) {
    return { kind: 'wall', reason: 'shape', cell: { c: nc, r: nr } }
  }
  const exitEdge = opens[0] === entry ? opens[1] : opens[0]
  return { kind: 'running', state: { c: nc, r: nr, dir: exitEdge }, cell: { c: nc, r: nr } }
}

function etsRunChain(level, filled) {
  const board = etsBuildBoard(level, filled)
  const openGates = new Set()
  const path = [{ c: level.ball.c, r: level.ball.r, dir: level.ball.dir }]
  let state = { c: level.ball.c, r: level.ball.r, dir: level.ball.dir }
  const turnLimit = 4 * level.cols * level.rows
  for (let i = 0; i < turnLimit; i++) {
    const res = etsStep(level, board, state, openGates)
    if (res.kind !== 'running') {
      const stop = res.cell ?? { c: state.c, r: state.r }
      return {
        result: res.kind, reason: res.reason ?? '', path,
        stopC: stop.c, stopR: stop.r,
        openGateColors: Array.from(openGates.values())
      }
    }
    const passed = res.cell ? board.get(cellKey(res.cell.c, res.cell.r)) : undefined
    if (passed && passed.kind === 'switch') openGates.add(passed.color ?? 'red')
    state = res.state
    path.push({ c: state.c, r: state.r, dir: state.dir })
  }
  return {
    result: 'loop', reason: 'loop', path,
    stopC: state.c, stopR: state.r,
    openGateColors: Array.from(openGates.values())
  }
}

// ── 3. 对拍 ─────────────────────────────────────────────
const etsLevels = parseEtsLevels(etsSrc)
let fails = 0

console.log('═'.repeat(70))
console.log('ArkTS ↔ JS 双实现对拍（全部题）')
console.log('═'.repeat(70))

if (etsLevels.length !== LEVELS.length) {
  console.log(`✗ 从 .ets 只解析出 ${etsLevels.length} 题，应为 ${LEVELS.length}`)
  fails++
}
if (LEVELS.length === 0) {
  console.log(`✗ levels.js 为空`)
  fails++
}

// 数据一致性：逐题比对字段（坐标必须逐格比，只比长度会漏掉「坐标全丢」这种灾难）
for (let i = 0; i < Math.min(etsLevels.length, LEVELS.length); i++) {
  const a = etsLevels[i]
  const b = LEVELS[i]
  const diffs = []
  if (a.id !== b.id) diffs.push(`id ${a.id}≠${b.id}`)
  if (a.cols !== b.cols || a.rows !== b.rows) diffs.push('棋盘尺寸')
  if (a.ball.c !== b.ball.c || a.ball.r !== b.ball.r || a.ball.dir !== b.ball.dir) diffs.push('球起点')
  if (a.basket.c !== b.basket.c || a.basket.r !== b.basket.r) diffs.push('篮子')
  if (a.fixed.length !== b.fixed.length) diffs.push(`fixed ${a.fixed.length}≠${b.fixed.length}`)
  if (a.tray.length !== b.tray.length) diffs.push(`tray ${b.tray.length}≠${a.tray.length}`)
  if (a.gaps.length !== b.gaps.length) diffs.push(`gaps ${a.gaps.length}≠${b.gaps.length}`)
  if (a.trials !== b.trials) diffs.push(`trials ${a.trials}≠${b.trials}`)

  // 逐格比 fixed：坐标 + 形状都要一致
  const sigOf = (cell) => {
    const opens = (cell.opens || []).slice().sort().join('')
    return `${cell.kind}|${cell.c},${cell.r}|${opens}|${cell.outDir || cell.out || ''}|${cell.color || ''}`
  }
  for (let k = 0; k < Math.min(a.fixed.length, b.fixed.length); k++) {
    if (sigOf(a.fixed[k]) !== sigOf(b.fixed[k])) {
      diffs.push(`fixed[${k}] ${sigOf(a.fixed[k])} ≠ ${sigOf(b.fixed[k])}`)
      break
    }
  }
  // 逐格比 gaps
  for (let k = 0; k < Math.min(a.gaps.length, b.gaps.length); k++) {
    if (a.gaps[k].c !== b.gaps[k].c || a.gaps[k].r !== b.gaps[k].r) {
      diffs.push(`gap[${k}] (${a.gaps[k].c},${a.gaps[k].r}) ≠ (${b.gaps[k].c},${b.gaps[k].r})`)
      break
    }
  }
  // 逐件比 tray（形状即可，tray 不带坐标）
  for (let k = 0; k < Math.min(a.tray.length, b.tray.length); k++) {
    const sa = (a.tray[k].opens || []).slice().sort().join('')
    const sb = (b.tray[k].opens || []).slice().sort().join('')
    if (a.tray[k].kind !== b.tray[k].kind || sa !== sb || (a.tray[k].color || '') !== (b.tray[k].color || '')) {
      diffs.push(`tray[${k}] 形状不一致`)
      break
    }
  }

  if (diffs.length) {
    console.log(`✗ ${a.id} 数据不一致: ${diffs.join(', ')}`)
    fails++
  }
}
console.log(`数据逐格比对：${fails === 0 ? '✓ ' + LEVELS.length + ' 题全一致（含每格坐标）' : '✗ 见上'}`)

// 行为一致性：每题用正解跑，比对结果
console.log('\n逐题跑链对拍：')
console.log('id'.padEnd(8), 'JS结果'.padEnd(8), 'ETS结果'.padEnd(9), '路径长度', '开门', '判定')
console.log('─'.repeat(70))

for (let i = 0; i < LEVELS.length; i++) {
  const js = LEVELS[i]
  const ets = etsLevels[i]
  if (!ets) continue

  // 用 JS 求解器拿正解，再分别喂给两套实现
  const solved = solveAll(js)
  if (!solved.solutions.length) {
    console.log(js.id.padEnd(8), '无解'.padEnd(8), '—'.padEnd(9), '—', '—', '✗')
    fails++
    continue
  }
  const sol = solved.solutions[0].map((ci) => solved.candidates[ci])
  const filledJs = new Map()
  const filledEts = new Map()
  js.gaps.forEach((g, k) => {
    filledJs.set(cellKey(g.c, g.r), sol[k])
    filledEts.set(cellKey(g.c, g.r), sol[k])
  })

  const rJs = jsRunChain(js, filledJs)
  const rEts = etsRunChain(ets, filledEts)

  const same =
    rJs.result === rEts.result &&
    rJs.path.length === rEts.path.length &&
    rJs.stopAt.c === rEts.stopC &&
    rJs.stopAt.r === rEts.stopR
  const gateJs = [...rJs.openGates].sort().join(',')
  const gateEts = [...rEts.openGateColors].sort().join(',')
  const gateSame = gateJs === gateEts

  if (!same || !gateSame) fails++

  console.log(
    js.id.padEnd(8),
    rJs.result.padEnd(8),
    rEts.result.padEnd(9),
    `${rJs.path.length}/${rEts.path.length}`.padEnd(8),
    (gateSame ? gateEts : `${gateJs}≠${gateEts}`).padEnd(5),
    same && gateSame ? '✓' : '✗'
  )
}

// 4. 检查逻辑文件里没有明显的 ArkTS 禁用写法
console.log('\n逻辑层静态检查：')
const checks = [
  ['无解构赋值（ArkTS 禁用）', !/const\s*\[[^\]]+\]\s*=/.test(logicSrc)],
  ['无 对象展开（ArkTS 禁用）', !/\.\.\.\w/.test(logicSrc)],
  ['无 any 类型', !/:\s*any\b/.test(logicSrc)],
  ['导出 runChain', /export function runChain/.test(logicSrc)],
  ['导出 findSwitchSlot', /export function findSwitchSlot/.test(logicSrc)],
  ['导出 computeChainFactoryStars', /export function computeChainFactoryStars/.test(logicSrc)]
]
for (const [name, ok] of checks) {
  console.log(`  ${ok ? '✓' : '✗'} ${name}`)
  if (!ok) fails++
}

console.log('\n' + '═'.repeat(70))
console.log(fails === 0 ? '双实现对拍全部 PASS' : `存在 ${fails} 处失败`)
process.exit(fails === 0 ? 0 : 1)
