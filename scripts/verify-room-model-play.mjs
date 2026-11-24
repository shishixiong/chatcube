import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import fs from 'node:fs'
import path from 'node:path'

const chrome = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
assert.ok(fs.existsSync(chrome), 'Google Chrome is required for the playground test')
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
  `--user-data-dir=/tmp/room3d-play-${process.pid}`
]
const url = `file://${page}?nofirst=1&play=bookcase&playtest=1`
const out = execFileSync(chrome, [...common, '--dump-dom', url], {
  encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], maxBuffer: 64 * 1024 * 1024
})
execFileSync(chrome, [...common, '--run-all-compositor-stages-before-draw', '--screenshot=/tmp/room3d-play.png', `file://${page}?nofirst=1&play=bookcase`], {
  encoding: 'utf8', stdio: ['ignore', 'ignore', 'ignore']
})

const tag = out.match(/<div id="playSelftest"([^>]*)>/)
assert.ok(tag, 'playground selftest did not render (page boot failed)')
const attrs = {}
for (const m of tag[1].matchAll(/data-([a-z0-9]+)="([^"]*)"/g)) attrs[m[1]] = m[2]
assert.equal(attrs.ok, '1', `playground failed: ${JSON.stringify(attrs)}`)
assert.equal(attrs.start, '5', `expected 5 shelves at start, got ${attrs.start}`)
assert.equal(attrs.maxshelves, '6', `expected add to reach 6, got ${attrs.maxshelves}`)
assert.equal(attrs.minshelves, '2', `expected remove to reach 2, got ${attrs.minshelves}`)
assert.equal(attrs.shelves, '2', `expected final shelves 2, got ${attrs.shelves}`)
assert.equal(attrs.door, '0', `door should end closed, got ${attrs.door}`)
assert.equal(attrs.books, '1', `books should end filled, got ${attrs.books}`)
assert.equal(attrs.palette, '0', `palette should cycle back to 0, got ${attrs.palette}`)
assert.equal(attrs.adddisabled, 'false', `add should be enabled at 2, got ${attrs.adddisabled}`)
assert.equal(attrs.removedisabled, 'true', `remove should be disabled at 2, got ${attrs.removedisabled}`)
assert.equal(attrs.sentenceen, 'Change the color.', `unexpected sentenceEn ${attrs.sentenceen}`)
assert.equal(attrs.sentencezh, '换一个颜色。', `unexpected sentenceZh ${attrs.sentencezh}`)

// Close → reopen must rebuild a working renderer and keep the overlay open.
const lifeUrl = `file://${page}?nofirst=1&play=bookcase&lifecycle=1`
const lifeOut = execFileSync(chrome, [...common, '--dump-dom', lifeUrl], {
  encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], maxBuffer: 64 * 1024 * 1024
})
const lifeTag = lifeOut.match(/<div id="playSelftest"([^>]*)>/)
assert.ok(lifeTag, 'lifecycle selftest did not render')
const life = {}
for (const m of lifeTag[1].matchAll(/data-([a-z0-9]+)="([^"]*)"/g)) life[m[1]] = m[2]
assert.equal(life.lifecycle, 'ok', 'close→reopen lifecycle failed')
assert.equal(life.renderer, '1', 'reopen must have a renderer')
assert.equal(life.overlay, '1', 'reopen must show the overlay')
assert.ok(Number(life.frames) > 0, `reopen must render frames, got ${life.frames}`)

function runPlay(play) {
  const url = `file://${page}?nofirst=1&play=${play}&playtest=1`
  const out = execFileSync(chrome, [...common, '--dump-dom', url], {
    encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], maxBuffer: 64 * 1024 * 1024
  })
  const tag = out.match(/<div id="playSelftest"([^>]*)>/)
  assert.ok(tag, `${play} selftest did not render`)
  const a = {}
  for (const m of tag[1].matchAll(/data-([a-z0-9]+)="([^"]*)"/g)) a[m[1]] = m[2]
  assert.equal(a.ok, '1', `${play} selftest failed: ${JSON.stringify(a)}`)
  return a
}

const bath = runPlay('bathtub')
assert.equal(bath.kind, 'bath')
assert.equal(bath.tap, '0')
assert.equal(bath.bubbles, '0')
assert.equal(bath.towel, '1')
assert.equal(bath.palette, '0')
assert.equal(bath.sentenceen, 'Change the water color.')
assert.equal(bath.sentencezh, '换一个水的颜色。')

const bed = runPlay('bed')
assert.equal(bed.kind, 'bed')
assert.equal(bed.made, '1')
assert.equal(bed.blanket, '1')
assert.equal(bed.pillows, '1')
assert.equal(bed.palette, '0')
assert.equal(bed.sentenceen, 'Change the blanket color.')
assert.equal(bed.sentencezh, '换一个被子的颜色。')

for (const [name, query] of [
  ['bath', 'nofirst=1&play=bathtub&tap=1&bubbles=1&palette=1'],
  ['bed', 'nofirst=1&play=bed&made=0&blanket=0&palette=1']
]) {
  execFileSync(chrome, [...common, '--run-all-compositor-stages-before-draw', `--screenshot=/tmp/room3d-play-${name}.png`, `file://${page}?${query}`], {
    encoding: 'utf8', stdio: ['ignore', 'ignore', 'ignore']
  })
}

console.log('room3d play OK: bookcase 5→6→2 + door/books/palette / bathtub tap/bubbles/towel/water color / bed make/blanket/pillows/duvet color / close→reopen')
