import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import fs from 'node:fs'
import path from 'node:path'

const chrome = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
assert.ok(fs.existsSync(chrome), 'Google Chrome is required for the headless scene test')
const page = path.resolve('entry/src/main/resources/rawfile/room3d/index.html')
const common = [
  '--headless=new',
  '--no-sandbox',
  '--use-gl=angle',
  '--use-angle=swiftshader',
  '--enable-unsafe-swiftshader',
  '--hide-scrollbars',
  '--window-size=1280,860',
  '--virtual-time-budget=30000',
  `--user-data-dir=/tmp/room3d-chrome-${process.pid}`
]

function run(query) {
  const out = execFileSync(chrome, [...common, '--dump-dom', `file://${page}?${query}`], {
    encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], maxBuffer: 64 * 1024 * 1024
  })
  const tag = out.match(/<div id="selftest"([^>]*)>/)
  assert.ok(tag, `#selftest missing for ${query}`)
  const attrs = {}
  for (const m of tag[1].matchAll(/data-([a-z0-9]+)="([^"]*)"/g)) attrs[m[1]] = m[2]
  const textOf = (id) => {
    const m = out.match(new RegExp(`<[^>]+id="${id}"[^>]*>([^<]*)<`))
    return m ? m[1].trim() : ''
  }
  return { attrs, textOf, out }
}

const master = run('selftest=1&nofirst=1&view=master&pick=bed')
assert.equal(master.attrs.ok, '1', `master selftest failed: ${JSON.stringify(master.attrs)}`)
assert.equal(master.attrs.words, '55', `expected 55 words, got ${master.attrs.words}`)
assert.equal(master.attrs.floors, '2', `expected 2 floors, got ${master.attrs.floors}`)
assert.equal(master.attrs.floor, '2', `master must open floor 2, got ${master.attrs.floor}`)
assert.ok(Number(master.attrs.draws) <= 120, `expected <=120 draws, got ${master.attrs.draws}`)
assert.equal(master.attrs.ids, '55', `expected ids=55, got ${master.attrs.ids}`)
assert.equal(master.attrs.missing, '0', `expected no missing models, got ${master.attrs.missing}`)
assert.equal(master.attrs.pick, 'bed', `raycast at the bed should hit bed, got ${master.attrs.pick}`)
assert.equal(master.textOf('sceneEyebrow'), '主卧')
assert.equal(master.textOf('wordEnglish'), 'bed')

const kitchen = run('selftest=1&nofirst=1&view=kitchen')
assert.equal(kitchen.attrs.floor, '1', `kitchen must open floor 1, got ${kitchen.attrs.floor}`)
assert.equal(kitchen.textOf('sceneEyebrow'), '厨房')

const floor1 = run('selftest=1&nofirst=1&view=floor1')
assert.equal(floor1.attrs.floor, '1', `view=floor1 must show floor 1, got ${floor1.attrs.floor}`)
assert.ok(Number(floor1.attrs.draws) <= 120, `expected <=120 floor1 draws, got ${floor1.attrs.draws}`)

const floor2 = run('selftest=1&nofirst=1&view=floor2')
assert.equal(floor2.attrs.floor, '2', `view=floor2 must show floor 2, got ${floor2.attrs.floor}`)
assert.ok(Number(floor2.attrs.draws) <= 120, `expected <=120 floor2 draws, got ${floor2.attrs.draws}`)

const dining = run('selftest=1&nofirst=1&view=dining')
assert.equal(dining.attrs.floor, '1', `dining must be on floor 1, got ${dining.attrs.floor}`)
assert.equal(dining.textOf('sceneEyebrow'), '餐厅')

function playButtonHidden(result) {
  const tag = result.out.match(/<button[^>]*id="playModelButton"[^>]*>/)
  assert.ok(tag, 'playModelButton missing from the word card')
  return /\bhidden\b/.test(tag[0])
}
const bookcasePick = run('selftest=1&nofirst=1&pick=bookcase')
assert.equal(playButtonHidden(bookcasePick), false, 'bookcase must show the play button')
const sofaPick = run('selftest=1&nofirst=1&pick=sofa')
assert.equal(playButtonHidden(sofaPick), true, 'sofa must not show the play button')
const bathtubPick = run('selftest=1&nofirst=1&pick=bathtub')
assert.equal(playButtonHidden(bathtubPick), false, 'bathtub must show the play button')
const bedPick = run('selftest=1&nofirst=1&pick=bed')
assert.equal(playButtonHidden(bedPick), false, 'bed must show the play button')

const overview = run('selftest=1&nofirst=1&view=overview')
assert.equal(overview.attrs.floor, 'all', `overview must show both floors, got ${overview.attrs.floor}`)
assert.ok(Number(overview.attrs.draws) <= 120, `expected <=120 overview draws, got ${overview.attrs.draws}`)

for (const [name, query] of [
  ['overview', 'nofirst=1'],
  ['floor1', 'nofirst=1&view=floor1'],
  ['floor2', 'nofirst=1&view=floor2'],
  ['master', 'nofirst=1&view=master'],
  ['dining', 'nofirst=1&view=dining']
]) {
  execFileSync(chrome, [...common, '--run-all-compositor-stages-before-draw', `--screenshot=/tmp/room3d-${name}.png`, `file://${page}?${query}`], {
    encoding: 'utf8', stdio: ['ignore', 'ignore', 'ignore']
  })
}

// A single missing model must degrade to "one missing chair", not a blank house.
const tmp = fs.mkdtempSync('/tmp/room3d-missing-')
fs.cpSync(path.resolve('entry/src/main/resources/rawfile/room3d'), tmp, { recursive: true })
fs.rmSync(path.join(tmp, 'assets/models/sofa-9c0e7e.js'))
const degraded = execFileSync(chrome, [...common, '--dump-dom', `file://${tmp}/index.html?selftest=1&nofirst=1`], {
  encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], maxBuffer: 64 * 1024 * 1024
})
const degradedTag = degraded.match(/<div id="selftest"([^>]*)>/)
assert.ok(degradedTag, 'page with one missing model did not boot')
const degradedAttrs = {}
for (const m of degradedTag[1].matchAll(/data-([a-z0-9]+)="([^"]*)"/g)) degradedAttrs[m[1]] = m[2]
assert.equal(degradedAttrs.ok, '1', 'one missing model must not blank the scene')
assert.ok(Number(degradedAttrs.missing) >= 1, `expected a missing-model count, got ${degradedAttrs.missing}`)
fs.rmSync(tmp, { recursive: true, force: true })

console.log(`room3d scene OK: 2 floors / ${master.attrs.words} words / ${overview.attrs.draws} overview draws / master on floor 2`)
