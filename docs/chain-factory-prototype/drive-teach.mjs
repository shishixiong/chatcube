/**
 * 教学态专项验证（用 ?trials=1 快速耗尽）+ 难度4 布局。
 */
import { writeFileSync } from 'fs'
const PORT = Number(process.env.CDP_PORT || 9336)
function sleep(ms) { return new Promise((r) => setTimeout(r, ms)) }
let id = 0
const pend = new Map()
let ws
async function send(m, p = {}) { const i = ++id; return new Promise((res) => { pend.set(i, res); ws.send(JSON.stringify({ id: i, method: m, params: p })) }) }
async function ev(e) { const r = await send('Runtime.evaluate', { expression: e, returnByValue: true, awaitPromise: true }); if (r.exceptionDetails) throw new Error(JSON.stringify(r.exceptionDetails.exception)); return r.result.value }
async function mouse(type, x, y) { await send('Input.dispatchMouseEvent', { type, x, y, button: 'left', buttons: type === 'mouseReleased' ? 0 : 1, clickCount: 1, pointerType: 'mouse' }) }
async function drag(a, b) { await mouse('mousePressed', a.x, a.y); for (let i = 1; i <= 6; i++) { await mouse('mouseMoved', a.x + (b.x - a.x) * i / 6, a.y + (b.y - a.y) * i / 6); await sleep(16) } await mouse('mouseReleased', b.x, b.y); await sleep(150) }
async function click(p) { await mouse('mousePressed', p.x, p.y); await sleep(30); await mouse('mouseReleased', p.x, p.y); await sleep(200) }
async function shot(n) { const r = await send('Page.captureScreenshot', { format: 'png' }); writeFileSync(n, Buffer.from(r.data, 'base64')); console.log('  ->', n) }
const rect = (sel) => ev(`(()=>{const n=document.querySelector('${sel}');if(!n)return null;const b=n.getBoundingClientRect();return {x:b.left+b.width/2,y:b.top+b.height/2}})()`)
const gapC = (c, r) => ev(`(()=>{const n=document.querySelector('[data-gap="${c},${r}"]');if(!n)return null;const b=n.getBoundingClientRect();return {x:b.left+b.width/2,y:b.top+b.height/2}})()`)
const pieceC = (i) => ev(`(()=>{const b=document.querySelectorAll('.piece')[${i}].getBoundingClientRect();return{x:b.left+b.width/2,y:b.top+b.height/2}})()`)

const t = (await (await fetch(`http://127.0.0.1:${PORT}/json/list`)).json()).find((x) => x.type === 'page')
ws = new WebSocket(t.webSocketDebuggerUrl)
const logs = []
await new Promise((r) => { ws.onopen = r })
ws.onmessage = (e) => { const m = JSON.parse(e.data); if (m.id && pend.has(m.id)) { pend.get(m.id)(m.result); pend.delete(m.id) } else if (m.method === 'Runtime.exceptionThrown') logs.push('EXC ' + (m.params.exceptionDetails.exception?.description || '')) }
await send('Runtime.enable')

console.log('== 教学态（trials=1）：1 次错 → 进教学态 → 填对能跑通 ==')
await send('Page.navigate', { url: 'http://127.0.0.1:8912/index.html?trials=1&level=d2-a' })
await sleep(1600)
console.log('  试跑点数', await ev(`document.querySelectorAll('.dot').length`))

// 故意错：WS 到 (3,1)，SE 到 (3,3)
await drag(await pieceC(0), await gapC(3, 1))
await drag(await pieceC(2), await gapC(3, 3))
await click(await rect('#runBtn'))
await sleep(2600)
let st = await ev(`({ teach: document.getElementById('hint').textContent,
  spent: document.querySelectorAll('.dot.spent').length,
  runLabel: document.getElementById('runBtn').textContent })`)
console.log('  教学态？', st.teach.includes('我帮你指一指'), '| 提示:', st.teach.trim())
console.log('  已用', st.spent, '| 按钮:', st.runLabel)
await shot('/tmp/t1-teach.png')

console.log('\n== 教学态下换成正确零件 → 应能通关 ==')
await ev(`document.getElementById('resetBtn').click(); true`)
await sleep(350)
await drag(await pieceC(0), await gapC(3, 1))
await drag(await pieceC(1), await gapC(3, 3))
await shot('/tmp/t2-teach-filled.png')
const lbl = await ev(`document.getElementById('runBtn').textContent`)
console.log('  填好后按钮:', lbl)
await click(await rect('#runBtn'))
await sleep(3200)
await shot('/tmp/t3-teach-win.png')
const w = await ev(`({on:document.getElementById('overlay').classList.contains('on'),
  stars:document.getElementById('ovStars').textContent,title:document.getElementById('ovTitle').textContent,
  desc:document.getElementById('ovDesc').textContent})`)
console.log('  结算:', w.on, '| 星:', w.stars, '|', w.title)
console.log(' ', w.desc)

console.log('\n== 难度4 布局 ==')
await send('Page.navigate', { url: 'http://127.0.0.1:8912/index.html?level=d4-a' })
await sleep(1600)
const d4 = await ev(`({badge:document.getElementById('badge').textContent,
  gaps:document.querySelectorAll('[data-gap]').length,
  pieces:document.querySelectorAll('.piece').length,
  dots:document.querySelectorAll('.dot').length})`)
console.log('  ', d4.badge, '| 缺口', d4.gaps, '| 零件', d4.pieces, '| 试跑', d4.dots)
await shot('/tmp/t4-d4.png')

console.log('\n--- 异常 ---')
console.log(logs.length ? logs.slice(0, 5).join('\n') : '  (无)')
process.exit(0)
