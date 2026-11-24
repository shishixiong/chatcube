import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import fs from 'node:fs'
import path from 'node:path'

const chrome = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
assert.ok(fs.existsSync(chrome), 'Google Chrome is required for the headless shell test')
const page = path.resolve('tools/open-plan-assets/test/shell-test.html')
const shot = '/tmp/room3d-shell.png'
const common = [
  '--headless=new',
  '--no-sandbox',
  '--use-gl=angle',
  '--use-angle=swiftshader',
  '--enable-unsafe-swiftshader',
  '--hide-scrollbars',
  '--window-size=1280,860',
  '--virtual-time-budget=20000',
  `--user-data-dir=/tmp/room3d-chrome-${process.pid}`
]
const out = execFileSync(chrome, [...common, '--dump-dom', `file://${page}`], {
  encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], maxBuffer: 64 * 1024 * 1024
})
execFileSync(chrome, [...common, '--run-all-compositor-stages-before-draw', `--screenshot=${shot}`, `file://${page}`], {
  encoding: 'utf8', stdio: ['ignore', 'ignore', 'ignore']
})

const tag = out.match(/<div id="selftest"([^>]*)>/)
assert.ok(tag, 'shell-test.html did not render #selftest (page boot failed)')
const attrs = {}
for (const m of tag[1].matchAll(/data-([a-z0-9]+)="([^"]*)"/g)) attrs[m[1]] = m[2]
assert.equal(attrs.ok, '1', `shell self-test failed: ${JSON.stringify(attrs)}`)
assert.ok(Number(attrs.walls) >= 10, `expected >=10 walls, got ${attrs.walls}`)
assert.ok(Number(attrs.windows) >= 8, `expected >=8 windows, got ${attrs.windows}`)
assert.ok(Number(attrs.doors) >= 5, `expected >=5 doors (3 ground + 2 upper), got ${attrs.doors}`)
assert.equal(attrs.floors, '2', `expected 2 floor groups, got ${attrs.floors}`)
assert.ok(Number(attrs.walls2) >= 5, `expected >=5 2F wall runs (incl. master/bath partition), got ${attrs.walls2}`)
assert.ok(Number(attrs.windows2) >= 3, `expected >=3 2F windows, got ${attrs.windows2}`)
assert.ok(Number(attrs.slabs) >= 1, `expected a 2F floor slab, got ${attrs.slabs}`)
assert.ok(fs.existsSync(shot), 'screenshot was not written')

console.log(`room3d shell OK: ${attrs.walls}+${attrs.walls2} walls / ${attrs.windows}+${attrs.windows2} windows / ${attrs.doors} doors / ${attrs.slabs} slabs / ${attrs.draws} draws`)
