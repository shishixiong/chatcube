/**
 * 复现并验证「门锁了怎么开」这条链路。
 *
 * 场景：d2-a，先故意把直轨放进 (4,3)（截图里的样子）→ 按开始 → 撞门
 *   A. 气泡应显示「门还锁着」
 *   B. 提示区应告诉他去哪儿找开关 / 换掉哪一格
 *   C. 点已填格应能把零件拿回来
 *   D. 换成开关后应能通关
 */
import { writeFileSync } from 'fs'
const PORT = Number(process.env.CDP_PORT || 9366)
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
    setTimeout(() => { if (pend.has(i)) { pend.delete(i); rej(new Error('timeout ' + m)) } }, 10000)
  })
}
async function ev(e) {
  const r = await send('Runtime.evaluate', { expression: e, returnByValue: true, awaitPromise: true })
  if (r.exceptionDetails) throw new Error(JSON.stringify(r.exceptionDetails.exception))
  return r.result.value
}
async function mouse(t, x, y) {
  await send('Input.dispatchMouseEvent', { type: t, x, y, button: 'left', buttons: t === 'mouseReleased' ? 0 : 1, clickCount: 1, pointerType: 'mouse' })
}
async function drag(a, b) {
  await mouse('mousePressed', a.x, a.y)
  for (let i = 1; i <= 6; i++) { await mouse('mouseMoved', a.x + (b.x - a.x) * i / 6, a.y + (b.y - a.y) * i / 6); await sleep(14) }
  await mouse('mouseReleased', b.x, b.y); await sleep(160)
}
async function click(p) { await mouse('mousePressed', p.x, p.y); await sleep(30); await mouse('mouseReleased', p.x, p.y); await sleep(200) }
async function shot(n) { const r = await send('Page.captureScreenshot', { format: 'png' }); writeFileSync(n, Buffer.from(r.data, 'base64')); console.log('  ->', n) }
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
await send('Page.navigate', { url: `${BASE}?level=d2-a&cb=${Date.now()}` })
await sleep(1600)

console.log('=== d2-a：球(3,0)↓ 篮(1,3) 门(3,3) ===')
const tray = await ev(`[...document.querySelectorAll('.piece')].map((p,i)=>({i, s:p.dataset.shape}))`)
console.log('盘:', tray.map(x => x.s).join(' | '))

const idxSwitch = tray.find((x) => x.s.startsWith('switch')).i
const idxCurve = tray.find((x) => x.s.startsWith('curve')).i
const idxTrack = tray.find((x) => x.s.startsWith('track')).i
console.log('开关下标', idxSwitch, '拐弯', idxCurve, '直轨', idxTrack)

console.log('\n--- 复现截图里的错法：(5,2)放拐弯，(4,3)放直轨 ---')
await drag(await pieceC(idxCurve), await gapC(5, 2))
await drag(await pieceC(idxTrack), await gapC(4, 3))
await shot('/tmp/lock1-wrong.png')
console.log('  缺口剩', await ev(`document.querySelectorAll('[data-gap]').length`))

await click(await rect('#runBtn'))
await sleep(2100)  // 等 finishRun 的 1.8s 定时器跑完，showGateHint 才会挂上标记
await shot('/tmp/lock2-gate.png')
const s1 = await ev(`({ bubble: document.getElementById('bubble').textContent,
  bubbleOn: document.getElementById('bubble').classList.contains('on'),
  hint: document.getElementById('hint').textContent.trim(),
  gateHints: document.querySelectorAll('[data-gate-hint]').length })`)
console.log('  A. 气泡:', s1.bubbleOn ? '「' + s1.bubble + '」' : '(无)')
console.log('  B. 提示:', s1.hint)
console.log('  撞门时标出的错格数:', s1.gateHints)

await sleep(1600)

console.log('\n--- C. 点已填格 (4,3) 把直轨拿回来 ---')
// 撞门后 showGateHint 会重绘棋盘，等它稳定再点
await sleep(500)
const cell43 = await ev(`(()=>{const n=document.querySelector('[data-filled="4,3"]');if(!n)return null;const b=n.getBoundingClientRect();return{x:b.left+b.width/2,y:b.top+b.height/2}})()`)
console.log('  可点?', !!cell43)
if (cell43) {
  await click(cell43)
  await shot('/tmp/lock3-takeback.png')
  const s2 = await ev(`({ gaps: document.querySelectorAll('[data-gap]').length,
    hint: document.getElementById('hint').textContent.trim(),
    freePieces: document.querySelectorAll('.piece:not(.used)').length })`)
  console.log('  拿回后：缺口', s2.gaps, '| 可用零件', s2.freePieces)
  console.log('  提示:', s2.hint)
}

console.log('\n--- D. 换成红色开关，通关 ---')
const gap43 = await gapC(4, 3)
if (!gap43) { console.log('  ✗ (4,3) 不是空缺口，拿回失败'); process.exit(1) }
await drag(await pieceC(idxSwitch), gap43)
await shot('/tmp/lock4-switch.png')
const filled4 = await ev(`document.querySelectorAll('[data-gap]').length`)
console.log('  缺口剩', filled4)
await click(await rect('#runBtn'))
await sleep(3600)
await shot('/tmp/lock5-win.png')
const w = await ev(`({ on: document.getElementById('overlay').classList.contains('on'),
  stars: document.getElementById('ovStars').textContent, title: document.getElementById('ovTitle').textContent })`)
console.log('  通关:', w.on, '|', w.stars, '|', w.title)
console.log('  JS 异常:', errs.length ? errs.slice(0, 3).join('\n') : '0')
process.exit(0)
