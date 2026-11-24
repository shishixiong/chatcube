import assert from 'node:assert/strict'
import fs from 'node:fs'
import path from 'node:path'
import vm from 'node:vm'

const root = process.cwd()
const read = (p) => fs.readFileSync(path.join(root, p), 'utf8')
const exists = (p) => fs.existsSync(path.join(root, p))

const parts = JSON.parse(read('tools/open-plan-assets/word-parts.json'))
assert.equal(parts.length, 55, 'word-parts.json must list 55 words')
assert.equal(new Set(parts.map((p) => p.id)).size, 55, 'word ids must be unique')
assert.equal(new Set(parts.map((p) => p.part)).size, 55, 'part ids must be unique')
for (const p of parts) {
  assert.ok(p.part && p.id && p.word && p.phonetic && p.zh && p.kidDefinition && p.example, p.id)
  assert.ok(['kitchen', 'dining', 'living', 'stairs', 'master', 'bath', 'study'].includes(p.room), p.id)
}

const roomCounts = {}
for (const p of parts) roomCounts[p.room] = (roomCounts[p.room] || 0) + 1
assert.deepEqual(
  Object.fromEntries(Object.entries(roomCounts).sort()),
  { bath: 7, dining: 4, kitchen: 13, living: 14, master: 9, stairs: 4, study: 4 }
)

const manifestSandbox = { window: {} }
vm.runInNewContext(
  read('entry/src/main/resources/rawfile/room3d/assets/models-manifest.js'),
  manifestSandbox,
  { filename: 'models-manifest.js' }
)
const manifest = manifestSandbox.window.OPEN_PLAN_MANIFEST
assert.equal(manifest.length, 55, 'manifest must list 55 models')

const boundsSandbox = { window: {} }
vm.runInNewContext(
  read('entry/src/main/resources/rawfile/room3d/assets/part-bounds.js'),
  boundsSandbox,
  { filename: 'part-bounds.js' }
)
const bounds = boundsSandbox.window.WordRoomPartBounds

for (const p of parts) {
  const rel = `entry/src/main/resources/rawfile/room3d/assets/models/${p.part}.js`
  assert.ok(exists(rel), `missing model file ${rel}`)
  const src = read(rel)
  assert.ok(src.includes(`OPEN_PLAN_MODELS`), `${p.part}: model file has no OPEN_PLAN_MODELS`)
  assert.ok(src.length > 1000, `${p.part}: model file suspiciously small`)
  const entry = manifest.find((m) => m.id === p.part)
  assert.ok(entry, `${p.part}: missing from manifest`)
  assert.equal(entry.file, `assets/models/${p.part}.js`, p.part)
  assert.ok(entry.triangles > 0, `${p.part}: zero triangles`)
  assert.ok(bounds[p.part], `${p.part}: missing from part-bounds`)
  assert.ok(bounds[p.part].w > 0 && bounds[p.part].h > 0 && bounds[p.part].d > 0, p.part)
}

console.log('room3d assets OK: 55 models / 55 words')
