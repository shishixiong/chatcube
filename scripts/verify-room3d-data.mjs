import assert from 'node:assert/strict'
import fs from 'node:fs'
import path from 'node:path'
import vm from 'node:vm'

const root = process.cwd()
const read = (p) => fs.readFileSync(path.join(root, p), 'utf8')
const load = (file, key) => {
  const sandbox = { window: {} }
  vm.runInNewContext(read(file), sandbox, { filename: file })
  return sandbox.window[key]
}

const data = load('entry/src/main/resources/rawfile/room3d/assets/room-data.js', 'WordRoomData')
const layout = load('entry/src/main/resources/rawfile/room3d/assets/room-layout.js', 'WordRoomLayout')

assert.ok(data && layout, 'room-data.js / room-layout.js must export globals')
assert.equal(data.words.length, 55, '55 words')
assert.deepEqual([...data.roomOrder], ['kitchen', 'dining', 'living', 'stairs', 'master', 'bath', 'study'])
assert.equal(new Set(data.words.map((w) => w.id)).size, 55, 'unique word ids')
assert.equal(Object.keys(data.rooms).length, 7, '7 rooms')
assert.equal(Object.keys(data.views).length, 10, 'overview + floor1 + floor2 + 7 room views')

const roomOf = (id) => {
  const word = data.words.find((w) => w.id === id)
  assert.ok(word, `unknown word id ${id}`)
  return word.room
}

for (const w of data.words) {
  assert.ok(w.part && w.word && w.phonetic && w.zh && w.kidDefinition && w.example, w.id)
  assert.ok(data.rooms[w.room], w.id)
  const placed = w.id === 'stairs' ? [layout.stair] : layout.items.filter((it) => it.wordId === w.id)
  assert.ok(placed.length >= 1, `no placement for ${w.id}`)
}

for (const it of layout.items) {
  assert.ok(layout.PART_SIZE[it.part], it.part)
  assert.ok(it.x >= -6.05 && it.x <= 6.05 && it.z >= -5.05 && it.z <= 5.05, `${it.wordId} outside house`)
  assert.ok(data.rooms[roomOf(it.wordId)], it.wordId)
  assert.ok(typeof it.ry === 'number', `${it.wordId} needs ry`)
}

assert.equal(layout.PLAN.living.x0, -6.0)
assert.equal(layout.PLAN.master.x0, 2.0)
assert.ok(layout.walls.length >= 10, 'at least 10 wall runs')
assert.ok(layout.stair.part.endsWith('straight-stair-flight-236ae7'))
assert.ok(layout.items.length >= 55, 'multi-placement words push item count past 55')
assert.ok(data.views.overview && data.views.kitchen && data.views.study, 'views present')
assert.equal(layout.FLOOR_Y[1], 0, 'floor 1 base')
assert.equal(layout.FLOOR_Y[2], 2.6, 'floor 2 base')
assert.deepEqual([...data.floors.map(f => f.id)], [1, 2], 'data.floors')
assert.equal(data.rooms.master.floor, 2)
assert.equal(data.rooms.bath.floor, 2)
assert.equal(data.rooms.study.floor, 1)

const byWord = Object.fromEntries(data.words.map(w => [w.id, w]))
const wordFloor = (id) => (byWord[id].room === 'master' || byWord[id].room === 'bath') ? 2 : 1
for (const it of layout.items) {
  const floor = it.floor || 1
  assert.ok(floor === 1 || floor === 2, `${it.wordId} floor`)
  if (floor === 2) assert.ok(layout.resolveY(it) >= 2.6, `${it.wordId} must resolve above the 2F slab`)
}
for (const w of data.words) {
  const list = layout.items.filter((it) => it.wordId === w.id)
  if (w.id === 'stairs') continue
  const floor = wordFloor(w.id)
  assert.equal(list[0].floor || 1, floor, `${w.id} first anchor must be on its room floor`)
  assert.ok(list.some((it) => (it.floor || 1) === floor), `${w.id} needs a placement on floor ${floor}`)
}
const dining = layout.items.filter(it => it.wordId === 'dining_table')
assert.equal(dining.length, 1)
assert.ok(dining[0].x >= 2 && dining[0].x <= 6 && dining[0].z >= -5 && dining[0].z <= -1, 'dining table moves to the east wing')
const island = layout.items.find(it => it.wordId === 'kitchen_island')
assert.ok(Math.abs(island.x) < 1.5 && island.z > -3.5 && island.z < -1.5, 'island moves to the old dining area')

// PART_SIZE must be exactly the generated per-part measurement.
const bounds = load('entry/src/main/resources/rawfile/room3d/assets/part-bounds.js', 'WordRoomPartBounds')
for (const part of Object.keys(layout.PART_SIZE)) {
  assert.ok(bounds[part], `part-bounds missing ${part}`)
  for (const key of ['w', 'h', 'd', 'at']) {
    if (bounds[part][key] === undefined) continue
    assert.equal(layout.PART_SIZE[part][key], bounds[part][key], `${part}.${key} drifted from part-bounds`)
  }
}

// Every onTop base must exist and the item must sit near one of its placements.
const itemsByPart = {}
for (const it of layout.items) {
  ;(itemsByPart[it.part] ||= []).push(it)
}
for (const it of layout.items) {
  if (!it.onTop) continue
  assert.ok(itemsByPart[it.onTop], `${it.wordId}: onTop base ${it.onTop} has no placement`)
  const base = itemsByPart[it.onTop][0]
  const bw = (layout.PART_SIZE[it.onTop].w || 0) / 2
  const iw = (layout.PART_SIZE[it.part].w || 0) / 2
  const bd = (layout.PART_SIZE[it.onTop].d || 0) / 2
  const id = (layout.PART_SIZE[it.part].d || 0) / 2
  const sameFloor = itemsByPart[it.onTop].filter((b) => (b.floor || 1) === (it.floor || 1))
  const near = sameFloor.some((b) =>
    Math.abs(it.x - b.x) <= bw + iw + 0.35 && Math.abs(it.z - b.z) <= bd + id + 0.35)
  assert.ok(near, `${it.wordId} at (${it.x},${it.z}) is not on ${it.onTop} (nearest base ${base.x},${base.z})`)
}

// Footprints must stay inside the house shell (0.6m tolerance for wall-mounted pieces).
for (const it of layout.items) {
  const size = layout.PART_SIZE[it.part]
  const hw = (size.w || 0) / 2
  const hd = (size.d || 0) / 2
  assert.ok(it.x - hw >= layout.HOUSE.x0 - 0.6 && it.x + hw <= layout.HOUSE.x1 + 0.6,
    `${it.wordId} footprint crosses the west/east wall`)
  assert.ok(it.z - hd >= layout.HOUSE.z0 - 0.6 && it.z + hd <= layout.HOUSE.z1 + 0.6,
    `${it.wordId} footprint crosses the north/south wall`)
}

const appSource = read('entry/src/main/resources/rawfile/room3d/assets/room-app.js')
for (const room of data.roomOrder) {
  assert.ok(appSource.includes(`${room}: { label:`), `room-app CATEGORIES is missing ${room}`)
}
assert.ok(!appSource.includes('kids: { label:'), 'room-app CATEGORIES still has the removed kids room')

const assistantSource = read('entry/src/main/ets/models/AssistantModels.ets')
assert.match(assistantSource, /focus 指定 kitchen \/ dining \/ living \/ stairs \/ master \/ bath \/ study/)
assert.ok(!/focus 指定 living \/ dining \/ kitchen \/ child/.test(assistantSource), 'English prompt still advertises child/balcony')

const sceneSource = read('entry/src/main/resources/rawfile/room3d/assets/room-scene.js')
assert.ok(!sceneSource.includes('* 1.22'), 'global vertex-colour saturation must stay removed')

const kitSource = read('tools/open-plan-assets/fetch_kit.py')
assert.match(kitSource, /EXPECTED_GLB = 61/)
assert.ok(!kitSource.includes('CC BY 4.0 and is the source of'), 'fetch_kit must not claim scene.glb is CC BY')

const cardSource = read('entry/src/main/ets/components/room/RoomEnglishCard.ets')
assert.match(cardSource, /ROOM_OBJECT_TOTAL: number = 55/, 'card total must be 55')

// Native cross-check: the .ets id set and the tool schema must match the web data.
const webIds = data.words.map((w) => w.id)
const ets = read('entry/src/main/ets/utils/RoomEnglishValidation.ets')
const idBlock = ets.slice(ets.indexOf('export const ROOM_OBJECT_IDS'), ets.indexOf('\n]', ets.indexOf('export const ROOM_OBJECT_IDS')))
const nativeIds = [...idBlock.matchAll(/'([a-z_]+)'/g)].map((m) => m[1])
assert.deepEqual([...nativeIds].sort(), [...webIds].sort(), 'native ROOM_OBJECT_IDS must match room-data.js')

const tools = read('entry/src/main/ets/config/BuiltinTools.ets')
const roomBlock = tools.slice(tools.indexOf('// ===== room_english 工具 ====='), tools.indexOf('// ===== city_english 工具 ====='))
assert.match(roomBlock, /master bedroom and bathroom are on the second floor/i, 'tool description must mention the 2F rooms')
assert.match(assistantSource, /主卧\/浴室在二层/, 'English prompt must mention the 2F rooms')
const schema = JSON.parse(roomBlock.match(/rawSchemaJson: string = `([\s\S]*?)`/)[1])
assert.deepEqual(
  schema.properties.focus.enum,
  ['kitchen', 'dining', 'living', 'stairs', 'master', 'bath', 'study', 'all'],
  'room_english focus enum'
)
const wordsDescription = schema.properties.words.description
for (const id of webIds) assert.ok(wordsDescription.includes(id), `schema words description is missing ${id}`)
assert.match(wordsDescription, /55 个/)

console.log(`room3d data OK: ${data.words.length} words / ${Object.keys(data.rooms).length} rooms / ${layout.items.length} placements`)
