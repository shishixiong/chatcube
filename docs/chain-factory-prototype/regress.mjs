/**
 * 最终回归：三关全部用真实鼠标拖拽通关（用各关的正确解）。
 * 每关报告：是否通关、拿几颗星、JS 报错数。
 */
import { writeFileSync } from 'fs'
const PORT = Number(process.env.CDP_PORT || 9336)
const BASE = 'http://127.0.0.1:8912/index.html'
function sleep(ms) { return new Promise((r) => setTimeout(r, ms)) }
let id = 0
const pend = new Map()
let ws
async function send(m, p = {}) {
  const i = ++id
  return new Promise((res, rej) => {
    pend.set(i, res)
    ws.send(JSON.stringify({ id: i, method: m, params: p }))
    setTimeout(() => { if (pend.has(i)) { pend.delete(i); rej(new Error('CDP timeout: ' + m)) } }, 8000)
  })
}
async function ev(e) { const r = await send('Runtime.evaluate', { expression: e, returnByValue: true, awaitPromise: true }); if (r.exceptionDetails) throw new Error(JSON.stringify(r.exceptionDetails.exception)); return r.result.value }
async function mouse(type, x, y) { await send('Input.dispatchMouseEvent', { type, x, y, button: 'left', buttons: type === 'mouseReleased' ? 0 : 1, clickCount: 1, pointerType: 'mouse' }) }
async function drag(a, b) { await mouse('mousePressed', a.x, a.y); for (let i = 1; i <= 7; i++) { await mouse('mouseMoved', a.x + (b.x - a.x) * i / 7, a.y + (b.y - a.y) * i / 7); await sleep(14) } await mouse('mouseReleased', b.x, b.y); await sleep(160) }
async function click(p) { await mouse('mousePressed', p.x, p.y); await sleep(30); await mouse('mouseReleased', p.x, p.y); await sleep(200) }
async function shot(n) { const r = await send('Page.captureScreenshot', { format: 'png' }); writeFileSync(n, Buffer.from(r.data, 'base64')) }
const rect = (s) => ev(`(()=>{const n=document.querySelector('${s}');if(!n)return null;const b=n.getBoundingClientRect();return{x:b.left+b.width/2,y:b.top+b.height/2}})()`)
const gapC = (c, r) => ev(`(()=>{const n=document.querySelector('[data-gap="${c},${r}"]');if(!n)return null;const b=n.getBoundingClientRect();return{x:b.left+b.width/2,y:b.top+b.height/2}})()`)
const pieceC = (i) => ev(`(()=>{const n=document.querySelectorAll('.piece')[${i}];if(!n)return null;const b=n.getBoundingClientRect();return{x:b.left+b.width/2,y:b.top+b.height/2}})()`)

/** 读零件形状：优先用页面写好的 data-shape，稳定无歧义 */
async function shapeOf(i) {
  return ev(`(()=>{const p=document.querySelectorAll('.piece')[${i}];
    return p ? (p.dataset.shape || null) : null;})()`)
}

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

const CASES = [
  { id: 'd2-a', name: '难度2', solution: [['3,1', 'WS'], ['3,3', 'NE']] },
  { id: 'd3-a', name: '难度3', solution: [['3,1', 'WS'], ['3,4', 'NE'], ['6,4', 'WN']] },
  { id: 'd4-a', name: '难度4', solution: [['2,2', 'WN'], ['3,1', 'WS'], ['3,4', 'NE'], ['6,4', 'WN']] }
]

let allOk = true

for (const cs of CASES) {
  await send('Page.navigate', { url: `${BASE}?level=${cs.id}` })
  await sleep(1500)

  const n = await ev(`document.querySelectorAll('.piece').length`)
  const shapes = []
  for (let i = 0; i < n; i++) shapes.push(await shapeOf(i))
  const pool = shapes.map((s, i) => ({ s, i, used: false }))

  console.log(`\n=== ${cs.name} (${cs.id}) 零件盘 ${n} 件: ${shapes.join(' ')} ===`)

  for (const [coord, shape] of cs.solution) {
    const slot = pool.find((p) => !p.used && p.s === shape)
    if (!slot) { console.log(`  ✗ 找不到形状 ${shape} 的可用零件`); allOk = false; break }
    slot.used = true
    const [c, r] = coord.split(',').map(Number)
    const from = await pieceC(slot.i)
    const to = await gapC(c, r)
    await drag(from, to)
    const left = await ev(`document.querySelectorAll('[data-gap]').length`)
    console.log(`  填 ${coord} ← ${shape}  (剩缺口 ${left})`)
  }

  const gapsLeft = await ev(`document.querySelectorAll('[data-gap]').length`)
  const label = await ev(`document.getElementById('runBtn').textContent`)
  await shot(`/tmp/final-${cs.id}-filled.png`)

  await click(await rect('#runBtn'))
  await sleep(3400)
  await shot(`/tmp/final-${cs.id}-win.png`)

  const res = await ev(`({on:document.getElementById('overlay').classList.contains('on'),
    stars:document.getElementById('ovStars').textContent,
    title:document.getElementById('ovTitle').textContent,
    ballX:Number(document.getElementById('ballDot').getAttribute('cx'))})`)

  const ok = res.on && res.stars.length > 0
  console.log(`  缺口剩 ${gapsLeft} | 按钮「${label}」| 通关=${res.on} | ${res.stars} | ${res.title}`)
  if (!ok) allOk = false
}

console.log(`\n${'='.repeat(46)}`)
console.log(allOk ? '三关全部可通关 PASS' : '存在 FAIL')
console.log('JS 异常数:', errs.length)
if (errs.length) console.log(errs.slice(0, 3).join('\n'))
process.exit(allOk ? 0 : 1)
