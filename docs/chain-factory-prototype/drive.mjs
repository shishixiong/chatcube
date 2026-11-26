/**
 * 用 CDP 驱动真实鼠标事件，走通核心循环并截图。
 * node drive.mjs
 *
 * 验证的是「真实输入」：mousePressed → mouseMoved → mouseReleased 拖零件，
 * 再点「开始」，而不是直接调内部函数。
 */

import { writeFileSync } from 'fs'

const PORT = Number(process.env.CDP_PORT || 9336)
const URL = 'http://127.0.0.1:8912/index.html'

function sleep(ms) { return new Promise((r) => setTimeout(r, ms)) }

async function getTarget() {
  const list = await (await fetch(`http://127.0.0.1:${PORT}/json/list`)).json()
  return list.find((t) => t.type === 'page')
}

let msgId = 0
const pending = new Map()
let ws

function send(method, params = {}) {
  const id = ++msgId
  return new Promise((resolve, reject) => {
    pending.set(id, { resolve, reject })
    ws.send(JSON.stringify({ id, method, params }))
  })
}

async function evaluate(expr) {
  const r = await send('Runtime.evaluate', {
    expression: expr, returnByValue: true, awaitPromise: true
  })
  if (r.exceptionDetails) {
    throw new Error('EVAL ERROR: ' + JSON.stringify(r.exceptionDetails.exception))
  }
  return r.result.value
}

async function mouse(type, x, y) {
  await send('Input.dispatchMouseEvent', {
    type, x, y, button: 'left',
    buttons: type === 'mouseReleased' ? 0 : 1,
    clickCount: 1,
    pointerType: 'mouse'
  })
}

async function drag(fromX, fromY, toX, toY) {
  await mouse('mousePressed', fromX, fromY)
  const steps = 6
  for (let i = 1; i <= steps; i++) {
    await mouse('mouseMoved', fromX + (toX - fromX) * i / steps, fromY + (toY - fromY) * i / steps)
    await sleep(16)
  }
  await mouse('mouseReleased', toX, toY)
  await sleep(120)
}

async function click(x, y) {
  await mouse('mousePressed', x, y)
  await sleep(30)
  await mouse('mouseReleased', x, y)
  await sleep(150)
}

async function shot(name) {
  const r = await send('Page.captureScreenshot', { format: 'png' })
  writeFileSync(name, Buffer.from(r.data, 'base64'))
  console.log('  shot ->', name)
}

/** 取元素中心点（屏幕坐标） */
async function centerOf(selector) {
  return evaluate(`(() => {
    const n = document.querySelector('${selector}');
    if (!n) return null;
    const r = n.getBoundingClientRect();
    return { x: r.left + r.width/2, y: r.top + r.height/2 };
  })()`)
}

async function gapCenter(c, r) {
  return evaluate(`(() => {
    const n = document.querySelector('[data-gap="${c},${r}"]');
    if (!n) return null;
    const b = n.getBoundingClientRect();
    return { x: b.left + b.width/2, y: b.top + b.height/2 };
  })()`)
}

async function pieceCenter(idx) {
  return evaluate(`(() => {
    const n = document.querySelectorAll('.piece')[${idx}];
    if (!n) return null;
    const b = n.getBoundingClientRect();
    return { x: b.left + b.width/2, y: b.top + b.height/2 };
  })()`)
}

const target = await getTarget()
if (!target) { console.error('找不到页面'); process.exit(1) }

ws = new WebSocket(target.webSocketDebuggerUrl)
const logs = []

await new Promise((res) => { ws.onopen = res })
ws.onmessage = (ev) => {
  const m = JSON.parse(ev.data)
  if (m.id && pending.has(m.id)) {
    pending.get(m.id).resolve(m.result)
    pending.delete(m.id)
  } else if (m.method === 'Runtime.consoleAPICalled') {
    logs.push(m.params.args.map((a) => a.value).join(' '))
  } else if (m.method === 'Runtime.exceptionThrown') {
    logs.push('EXCEPTION: ' + JSON.stringify(m.params.exceptionDetails.exception?.description || ''))
  }
}

await send('Runtime.enable')
await send('Page.enable')
await send('Log.enable')
await send('Page.navigate', { url: URL })
await sleep(1600)

console.log('== 1. 首屏 ==')
await evaluate(`window.__errors = []; window.onerror = (m) => window.__errors.push(String(m)); true`)
await shot('/tmp/p1-start.png')

const state0 = await evaluate(`({
  gaps: document.querySelectorAll('[data-gap]').length,
  pieces: document.querySelectorAll('.piece').length,
  runLabel: document.getElementById('runBtn').textContent
})`)
console.log('  缺口', state0.gaps, '零件', state0.pieces, '按钮', state0.runLabel)

console.log('== 2. 拖第 1 个零件到 (3,1) ==')
const p0 = await pieceCenter(0)
const g01 = await gapCenter(3, 1)
await drag(p0.x, p0.y, g01.x, g01.y)
await shot('/tmp/p2-gap1.png')
const afterOne = await evaluate(`({
  remaining: document.querySelectorAll('.piece:not(.used)').length,
  gapsLeft: document.querySelectorAll('[data-gap]').length,
  hint: document.getElementById('hint').textContent.trim()
})`)
console.log('  剩余零件', afterOne.remaining, '剩缺口', afterOne.gapsLeft)
console.log('  提示:', afterOne.hint)

console.log('== 3. 拖第 2 个零件到 (3,3) ==')
const p1 = await pieceCenter(1)
const g10 = await gapCenter(3, 3)
await drag(p1.x, p1.y, g10.x, g10.y)
await shot('/tmp/p3-filled.png')
const afterTwo = await evaluate(`({
  gapsLeft: document.querySelectorAll('[data-gap]').length,
  hint: document.getElementById('hint').textContent.trim(),
  runLabel: document.getElementById('runBtn').textContent
})`)
console.log('  剩缺口', afterTwo.gapsLeft, '按钮', afterTwo.runLabel)
console.log('  提示:', afterTwo.hint)

console.log('== 4. 点开始，跑完 ==')
const runBtn = await centerOf('#runBtn')
await click(runBtn.x, runBtn.y)
await sleep(700)
await shot('/tmp/p4-running.png')
await sleep(3200)
await shot('/tmp/p5-win.png')

const result = await evaluate(`({
  overlayOn: document.getElementById('overlay').classList.contains('on'),
  stars: document.getElementById('ovStars').textContent,
  title: document.getElementById('ovTitle').textContent,
  desc: document.getElementById('ovDesc').textContent,
  ballX: document.getElementById('ballDot').getAttribute('cx'),
  errors: (window.__errors || []).length
})`)
console.log('  结算层', result.overlayOn, '| 星', result.stars, '|', result.title)
console.log('  球最终 x =', result.ballX)
console.log('  JS 报错数', result.errors)

console.log('== 5. 点下一题（难度 3）==')
const nextBtn = await evaluate(`(() => {
  const bs = document.querySelectorAll('#ovRow button');
  const b = bs[1];
  const r = b.getBoundingClientRect();
  return { x: r.left + r.width/2, y: r.top + r.height/2, label: b.textContent };
})()`)
console.log('  按钮:', nextBtn.label)
await click(nextBtn.x, nextBtn.y)
await sleep(900)
await shot('/tmp/p6-d3.png')
const d3 = await evaluate(`({
  badge: document.getElementById('badge').textContent,
  gaps: document.querySelectorAll('[data-gap]').length,
  pieces: document.querySelectorAll('.piece').length
})`)
console.log('  ', d3.badge, '| 缺口', d3.gaps, '| 零件', d3.pieces)

console.log('== 6. 难度3：故意填错，验证失败反馈 ==')
// 难度 3 的缺口顺序：(3,1) (3,4) (6,4)；故意把第 3 个拐弯填成 WS（错）
const g31 = await gapCenter(3, 1)
const pA = await pieceCenter(0)
await drag(pA.x, pA.y, g31.x, g31.y)
const g34 = await gapCenter(3, 4)
const pB = await pieceCenter(2)
await drag(pB.x, pB.y, g34.x, g34.y)
const g64 = await gapCenter(6, 4)
const pC = await pieceCenter(0)
await drag(pC.x, pC.y, g64.x, g64.y)
await shot('/tmp/p7-d3-filled.png')

const d3fill = await evaluate(`({
  gapsLeft: document.querySelectorAll('[data-gap]').length,
  runLabel: document.getElementById('runBtn').textContent,
  trials: document.querySelectorAll('.dot').length,
  spent: document.querySelectorAll('.dot.spent').length
})`)
console.log('  剩缺口', d3fill.gapsLeft, '| 按钮', d3fill.runLabel, '| 试跑', d3fill.trials, '已用', d3fill.spent)

const runBtn2 = await centerOf('#runBtn')
await click(runBtn2.x, runBtn2.y)
await sleep(3500)
await shot('/tmp/p8-d3-fail.png')

const failState = await evaluate(`({
  bubble: document.getElementById('bubble').textContent,
  bubbleOn: document.getElementById('bubble').classList.contains('on'),
  spent: document.querySelectorAll('.dot.spent').length,
  errors: (window.__errors || []).length
})`)
console.log('  气泡:', failState.bubbleOn ? failState.bubble : '(无)')
console.log('  已用试跑', failState.spent, '| JS 报错', failState.errors)

console.log('\n--- console 输出 ---')
logs.slice(0, 20).forEach((l) => console.log(' ', l))
if (logs.length === 0) console.log('  (空)')

await send('Browser.close').catch(() => {})
process.exit(0)
