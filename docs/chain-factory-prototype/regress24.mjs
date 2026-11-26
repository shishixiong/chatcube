/**
 * 24 题全量实跑：每题用求解器算出的正解，真实鼠标拖拽 → 点开始 → 必须通关。
 * 这是题库能不能用的唯一证据；逻辑层 PASS 不等于能玩。
 */
import { writeFileSync } from 'fs'

const PORT = Number(process.env.CDP_PORT || 9371)
const BASE = process.env.BASE_URL || 'http://127.0.0.1:8932/index.html'
function sleep(ms) { return new Promise((r) => setTimeout(r, ms)) }
let id = 0
const pend = new Map()
let ws
async function send(m, p = {}) {
  const i = ++id
  return new Promise((res, rej) => {
    pend.set(i, res)
    ws.send(JSON.stringify({ id: i, method: m, params: p }))
    setTimeout(() => { if (pend.has(i)) { pend.delete(i); rej(new Error('CDP timeout: ' + m)) } }, 10000)
  })
}
async function ev(e) {
  const r = await send('Runtime.evaluate', { expression: e, returnByValue: true, awaitPromise: true })
  if (r.exceptionDetails) throw new Error(JSON.stringify(r.exceptionDetails.exception))
  return r.result.value
}
async function mouse(type, x, y) {
  await send('Input.dispatchMouseEvent', { type, x, y, button: 'left', buttons: type === 'mouseReleased' ? 0 : 1, clickCount: 1, pointerType: 'mouse' })
}
async function drag(a, b) {
  await mouse('mousePressed', a.x, a.y)
  for (let i = 1; i <= 6; i++) {
    await mouse('mouseMoved', a.x + (b.x - a.x) * i / 6, a.y + (b.y - a.y) * i / 6)
    await sleep(12)
  }
  await mouse('mouseReleased', b.x, b.y)
  // 页面上每次落子都会 renderAll 重绘，140ms 偶尔不够，会导致下一格拖拽起点错位
  await sleep(220)
}
async function click(p) { await mouse('mousePressed', p.x, p.y); await sleep(25); await mouse('mouseReleased', p.x, p.y); await sleep(180) }
const rect = (s) => ev(`(()=>{const n=document.querySelector('${s}');if(!n)return null;const b=n.getBoundingClientRect();return{x:b.left+b.width/2,y:b.top+b.height/2}})()`)
const gapC = (c, r) => ev(`(()=>{const n=document.querySelector('[data-gap="${c},${r}"]');if(!n)return null;const b=n.getBoundingClientRect();return{x:b.left+b.width/2,y:b.top+b.height/2}})()`)
const pieceC = (i) => ev(`(()=>{const n=document.querySelectorAll('.piece')[${i}];if(!n)return null;const b=n.getBoundingClientRect();return{x:b.left+b.width/2,y:b.top+b.height/2}})()`)

const t = (await (await fetch(`http://127.0.0.1:${PORT}/json/list`)).json()).find((x) => x.type === 'page')
ws = new WebSocket(t.webSocketDebuggerUrl)
const errs = []
await new Promise((r) => { ws.onopen = r })
ws.onmessage = (e) => {
  const m = JSON.parse(e.data)
  if (m.id && pend.has(m.id)) { pend.get(m.id)(m.result); pend.delete(m.id) }
  else if (m.method === 'Runtime.exceptionThrown') errs.push(m.params.exceptionDetails.exception?.description || '')
}
await send('Runtime.enable')

// 必须先在真实页面上下文里，动态 import 的相对路径才能解析
await send('Page.navigate', { url: BASE })
await sleep(1500)

// 用页面内求解器算每题正解（页面已 import logic.js）
async function solutionFor(levelId) {
  return ev(`(async () => {
    const L = await import(location.href.replace(/[^/]*$/, '') + 'logic.js')
    const { findLevel } = await import(location.href.replace(/[^/]*$/, '') + 'levels.js')
    const lv = findLevel('${levelId}')
    const r = L.solveAll(lv)
    if (!r.solutions.length) return null
    const ci = r.solutions[0]
    return ci.map((k, i) => {
      const p = r.candidates[k]
      const g = lv.gaps[i]
      const norm = (arr) => arr.slice().sort().join('')
      return {
        c: g.c, r: g.r,
        sig: (p.kind === 'curve' || p.kind === 'track')
          ? p.kind + ':' + norm(p.opens)
          : p.kind === 'switch'
            ? 'switch:' + p.color
            : p.kind + ':' + p.out
      }
    })
  })()`)
}

const ids = await ev(`(async () => {
  const { LEVELS } = await import(location.href.replace(/[^/]*$/, '') + 'levels.js')
  return LEVELS.map(l => ({ id: l.id, d: l.difficulty }))
})()`)

let pass = 0
const failures = []

for (const item of ids) {
  await send('Page.navigate', { url: `${BASE}?level=${item.id}` })
  await sleep(1200)

  const sol = await solutionFor(item.id)
  if (!sol) { failures.push(item.id + ' 无解'); continue }

  // 读取零件盘形状（用 data-shape）。注意：盘里可能有两件同形状（两个缺口都要同一种拐弯），
  // 所以必须按下标消耗，不能按形状找「第一个」。
  const tray = await ev(`[...document.querySelectorAll('.piece')].map(p => p.dataset.shape)`)
  const used = new Set()

  let ok = true
  for (const g of sol) {
    let idx = -1
    for (let i = 0; i < tray.length; i++) {
      if (used.has(i)) continue
      if (tray[i] === g.sig) { idx = i; used.add(i); break }
    }
    if (idx < 0) {
      const remaining = tray.map((s, i) => used.has(i) ? null : s).filter(Boolean)
      console.log(`  ${item.id} ✗ 找不到 ${g.sig}（剩余: ${remaining.join(',')}）`)
      ok = false
      break
    }
    const to = await gapC(g.c, g.r)
    if (!to) { console.log(`  ${item.id} ✗ 找不到缺口 (${g.c},${g.r})`); ok = false; break }

    // 落子可能因为重绘时机没生效（尤其窄屏格子小、重绘慢）。
    // 用「缺口是否真的减少了」来判断，没减少就重试一次 —— 这是测试脚本的鲁棒性，
    // 不是产品 bug：真机上孩子看到预览才松手，不会出现这种原子性竞态。
    const before = await ev(`document.querySelectorAll('[data-gap]').length`)
    await drag(await pieceC(idx), to)
    let after = await ev(`document.querySelectorAll('[data-gap]').length`)
    if (after >= before && idx >= 0) {
      await sleep(180)
      const to2 = await gapC(g.c, g.r)
      if (to2) {
        await drag(await pieceC(idx), to2)
        after = await ev(`document.querySelectorAll('[data-gap]').length`)
      }
    }
    if (after >= before) {
      console.log(`  ${item.id} ✗ 拖 (${g.c},${g.r}) 未生效（缺口 ${before}→${after}）`)
      ok = false
      break
    }
  }
  if (!ok) { failures.push(item.id); continue }

  const left = await ev(`document.querySelectorAll('[data-gap]').length`)
  if (left !== 0) { console.log(`  ${item.id} ✗ 还有 ${left} 个缺口未填`); failures.push(item.id); continue }

  await click(await rect('#runBtn'))

  // 轮询等结算层出现，而不是固定睡 3.6 秒：
  // 窄屏下每帧重绘更慢，固定等待会偶发地在动画还没跑完时就去读结果（实测出现过）。
  // 轮询同时能区分「真的失败了」和「还没跑完」。
  let res = { on: false, stars: '', title: '' }
  for (let wait = 0; wait < 60; wait++) {
    await sleep(150)
    res = await ev(`({ on: document.getElementById('overlay').classList.contains('on'),
      stars: document.getElementById('ovStars').textContent,
      title: document.getElementById('ovTitle').textContent })`)
    if (res.on && res.stars.length > 0) break
  }

  if (res.on && res.stars.length > 0) {
    pass++
    console.log(`  ${item.id} ✓ 难度${item.d} ${res.stars} ${res.title}`)
  } else {
    console.log(`  ${item.id} ✗ 未通关`)
    failures.push(item.id)
    const r2 = await send('Page.captureScreenshot', { format: 'png' })
    writeFileSync(`/tmp/fail-${item.id}.png`, Buffer.from(r2.data, 'base64'))
  }
}

console.log(`\n${'═'.repeat(50)}`)
console.log(`可通关 ${pass}/${ids.length}`)
if (failures.length) console.log('失败:', failures.join(' '))
console.log('JS 异常:', errs.length)
if (errs.length) console.log(errs.slice(0, 5).join('\n'))
process.exit(pass === ids.length ? 0 : 1)
