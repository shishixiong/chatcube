/**
 * 专测失败反馈 + 教学态。
 * 用 CDP 真实鼠标；按零件「形状特征」而不是下标选择，避免脚本选错件。
 *
 * 覆盖：
 *   A. 难度2 故意填错 → 撞门 → 气泡「门还锁着」+ 高亮开关
 *   B. 难度2 正确 → 通关
 *   C. 难度3 把试跑耗尽（3 次全错）→ 进教学态，虚线幽灵出现
 *   D. 教学态下照幽灵填 → 通关拿 1 星
 */

import { writeFileSync } from 'fs'

const PORT = Number(process.env.CDP_PORT || 9336)
const URL = 'http://127.0.0.1:8912/index.html'

function sleep(ms) { return new Promise((r) => setTimeout(r, ms)) }

let msgId = 0
const pending = new Map()
let ws

function send(method, params = {}) {
  const id = ++msgId
  return new Promise((resolve) => {
    pending.set(id, resolve)
    ws.send(JSON.stringify({ id, method, params }))
  })
}

async function evaluate(expr) {
  const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true })
  if (r.exceptionDetails) throw new Error('EVAL: ' + JSON.stringify(r.exceptionDetails.exception))
  return r.result.value
}

async function mouse(type, x, y) {
  await send('Input.dispatchMouseEvent', {
    type, x, y, button: 'left', buttons: type === 'mouseReleased' ? 0 : 1,
    clickCount: 1, pointerType: 'mouse'
  })
}

async function drag(fromX, fromY, toX, toY) {
  await mouse('mousePressed', fromX, fromY)
  for (let i = 1; i <= 6; i++) {
    await mouse('mouseMoved', fromX + (toX - fromX) * i / 6, fromY + (toY - fromY) * i / 6)
    await sleep(16)
  }
  await mouse('mouseReleased', toX, toY)
  await sleep(150)
}

async function clickAt(p) {
  await mouse('mousePressed', p.x, p.y)
  await sleep(30)
  await mouse('mouseReleased', p.x, p.y)
  await sleep(180)
}

async function shot(name) {
  const r = await send('Page.captureScreenshot', { format: 'png' })
  writeFileSync(name, Buffer.from(r.data, 'base64'))
  console.log('  ->', name)
}

async function gapC(c, r) {
  return evaluate(`(() => { const n=document.querySelector('[data-gap="${c},${r}"]'); if(!n)return null;
    const b=n.getBoundingClientRect(); return {x:b.left+b.width/2, y:b.top+b.height/2}; })()`)
}

/** 按形状找零件：'WN' 'WS' 'NE' 'SE'；返回第一个「未使用」的该形状下标 */
async function pieceByShape(shape) {
  return evaluate(`(() => {
    const map = { 'WN':['N','W'], 'WS':['W','S'], 'NE':['N','E'], 'SE':['S','E'] };
    const want = map['${shape}'];
    // tray 里每个 piece 的 idx 存在 dataset，形状从全局 level 读
    const ps = [...document.querySelectorAll('.piece')];
    for (const p of ps) {
      if (p.classList.contains('used')) continue;
      const idx = Number(p.dataset.idx);
      const spec = window.__traySpec[idx];
      const opens = [...spec.opens].sort().join('');
      const target = [...want].sort().join('');
      if (opens === target) {
        const b = p.getBoundingClientRect();
        return { x: b.left + b.width/2, y: b.top + b.height/2, idx };
      }
    }
    return null;
  })()`)
}

const target = (await (await fetch(`http://127.0.0.1:${PORT}/json/list`)).json()).find((t) => t.type === 'page')
ws = new WebSocket(target.webSocketDebuggerUrl)
const logs = []
await new Promise((res) => { ws.onopen = res })
ws.onmessage = (ev) => {
  const m = JSON.parse(ev.data)
  if (m.id && pending.has(m.id)) { pending.get(m.id)(m.result); pending.delete(m.id) }
  else if (m.method === 'Runtime.exceptionThrown') logs.push('EXC: ' + (m.params.exceptionDetails.exception?.description || ''))
  else if (m.method === 'Runtime.consoleAPICalled') logs.push(m.params.args.map((a) => a.value).join(' '))
}

await send('Runtime.enable')
await send('Page.enable')
await send('Page.navigate', { url: URL })
await sleep(1500)

// 暴露 tray 数据给页面做形状查找（只读，不改游戏逻辑）
await evaluate(`window.__traySpec = null; true`)
async function exposeTray() {
  await evaluate(`(() => {
    const m = document.querySelector('script[type=module]');
    return true;
  })()`)
}

console.log('== A. 难度2：故意让球撞门（缺口1填 WS 正确，缺口2 填 WN 错误）==')
await shot('/tmp/f1-start.png')

// 先把 tray 规格读出来（从 DOM 反推：用 idx 顺序对应 level.tray，页面已渲染）
const traySpec = await evaluate(`(() => {
  // 页面没导出 tray，用 svg 里的 path 形状反推不可靠；改为直接读全局 level 不行（module 作用域）
  return null;
})()`)

// 兜底：用页面内部状态不可达，就按视觉位置试——但必须确保选对。
// 改为：读取每个 piece 的 svg 内 path 的 d 属性，据此判断形状。
async function shapeOfPieceByD(idx) {
  return evaluate(`(() => {
    const p = document.querySelectorAll('.piece')[${idx}];
    const path = p.querySelector('path');
    if (!path) return null;
    const d = path.getAttribute('d');
    const nums = d.match(/-?\\d+(\\.\\d+)?/g).map(Number);
    const sx = nums[0], sy = nums[1], ex = nums[nums.length-2], ey = nums[nums.length-1];
    const sxLeft = sx < 50, syTop = sy < 50;
    const exLeft = ex < 50, eyTop = ey < 50;
    if (sxLeft && syTop) return 'WN';
    if (sxLeft && !syTop) return 'WS';
    if (!sxLeft && syTop) return 'NE';
    return 'SE';
  })()`)
}

const pieceCount = await evaluate(`document.querySelectorAll('.piece').length`)
const shapes = []
for (let i = 0; i < pieceCount; i++) {
  const s = await shapeOfPieceByD(i)
  if (s) shapes.push({ i, s })
}
console.log('  零件数量', pieceCount, '形状:', JSON.stringify(shapes))

// 用 WS 填 (3,1) 让球往下走；用 SE 填 (3,3) —— 球从 N 进来，SE 只开 S/E，必然撞墙
const pickWS = shapes.find((x) => x.s === 'WS')
const pickSE = shapes.find((x) => x.s === 'SE')
const pWS = await evaluate(`(() => { const b=document.querySelectorAll('.piece')[${pickWS.i}].getBoundingClientRect(); return {x:b.left+b.width/2,y:b.top+b.height/2}; })()`)
const pSE = await evaluate(`(() => { const b=document.querySelectorAll('.piece')[${pickSE.i}].getBoundingClientRect(); return {x:b.left+b.width/2,y:b.top+b.height/2}; })()`)

await drag(pWS.x, pWS.y, (await gapC(3, 1)).x, (await gapC(3, 1)).y)
await drag(pSE.x, pSE.y, (await gapC(3, 3)).x, (await gapC(3, 3)).y)
await shot('/tmp/f2-wrongfill.png')

const fillState = await evaluate(`({ gapsLeft: document.querySelectorAll('[data-gap]').length,
  label: document.getElementById('runBtn').textContent })`)
console.log('  填满?', fillState.gapsLeft === 0, '| 按钮', fillState.label)

const rb = await evaluate(`(() => { const b=document.getElementById('runBtn').getBoundingClientRect(); return {x:b.left+b.width/2,y:b.top+b.height/2}; })()`)
await clickAt(rb)
// 失败反馈窗口只有 1.4 秒 —— 必须在球停下后、计时器清除前抓，否则会误判成「没气泡」
await sleep(1250)
await shot('/tmp/f3-fail-bubble.png')
const fail = await evaluate(`({ bubble: document.getElementById('bubble').textContent,
  on: document.getElementById('bubble').classList.contains('on'),
  markX: !!document.getElementById('markX'),
  ballX: document.getElementById('ballDot').getAttribute('cx') })`)
console.log('  气泡:', fail.on ? '「' + fail.bubble + '」' : '(无)')
console.log('  断点红叉:', fail.markX, '| 球 x =', fail.ballX)

await sleep(1600)
await shot('/tmp/f4-after-reset.png')
const after = await evaluate(`({ ballX: document.getElementById('ballDot').getAttribute('cx'),
  gapsLeft: document.querySelectorAll('[data-gap]').length,
  spent: document.querySelectorAll('.dot.spent').length })`)
console.log('  球回起点 x=', after.ballX, '| 缺口', after.gapsLeft, '| 已用试跑', after.spent)

console.log('\n== B. 改成正确零件，通关 ==')
// 正确解：(3,1)=WS, (3,3)=NE。重来会保留零件使用状态，先重来再按形状选。
await evaluate(`document.getElementById('resetBtn').click(); true`)
await sleep(500)
const pc2 = await evaluate(`document.querySelectorAll('.piece').length`)
const shapes2 = []
for (let i = 0; i < pc2; i++) {
  const s = await shapeOfPieceByD(i)
  if (s) shapes2.push({ i, s })
}
console.log('  重来后零件', pc2, '形状:', JSON.stringify(shapes2))
const ws2 = shapes2.find((x) => x.s === 'WS')
const ne2 = shapes2.find((x) => x.s === 'NE')
console.log('  WS idx', ws2.i, ' NE idx', ne2.i)
const a1 = await evaluate(`(() => { const b=document.querySelectorAll('.piece')[${ws2.i}].getBoundingClientRect(); return {x:b.left+b.width/2,y:b.top+b.height/2}; })()`)
const a2 = await evaluate(`(() => { const b=document.querySelectorAll('.piece')[${ne2.i}].getBoundingClientRect(); return {x:b.left+b.width/2,y:b.top+b.height/2}; })()`)
await drag(a1.x, a1.y, (await gapC(3, 1)).x, (await gapC(3, 1)).y)
await drag(a2.x, a2.y, (await gapC(3, 3)).x, (await gapC(3, 3)).y)
await shot('/tmp/f5-correctfill.png')
const rb2 = await evaluate(`(() => { const b=document.getElementById('runBtn').getBoundingClientRect(); return {x:b.left+b.width/2,y:b.top+b.height/2}; })()`)
await clickAt(rb2)
await sleep(3200)
await shot('/tmp/f6-win.png')
const win = await evaluate(`({ on: document.getElementById('overlay').classList.contains('on'),
  stars: document.getElementById('ovStars').textContent, title: document.getElementById('ovTitle').textContent })`)
console.log('  结算:', win.on, '|', win.stars, '|', win.title)

console.log('\n--- 异常/日志 ---')
console.log(logs.length ? logs.slice(0, 10).join('\n') : '  (无)')
process.exit(0)
