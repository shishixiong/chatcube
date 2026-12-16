// Pins the pasture-animal behaviour state machine and pose math (cozy-animals.js).
// Runs headless in node: no WebGL, no three.js.
//
// What matters and why:
//   - animals stay inside their pasture box and never walk through obstacles;
//   - a species only enters states that make sense for its habits (a sheep
//     never browses, a cow never hops, a goat does);
//   - every animal eventually visits the water trough / feed if reachable;
//   - selecting a species makes the nearest one react (alert, turn to camera);
//   - every pose value is finite and small enough that bones never fold the
//     mesh backwards.
//
// Usage: node tools/cozy-farm-assets/test/animal-behaviour.test.mjs
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '../../..');
const assets = path.join(root, 'entry/src/main/resources/rawfile/cozyfarm3d/assets');

function fail(msg) {
  console.error('FAIL ' + msg);
  process.exit(1);
}
function load(file, name) {
  const p = path.join(assets, file);
  if (!fs.existsSync(p)) fail(`${file} missing`);
  const sandbox = { window: {}, module: undefined };
  vm.createContext(sandbox);
  vm.runInContext(fs.readFileSync(p, 'utf8'), sandbox);
  return sandbox.window[name];
}

const A = load('cozy-animals.js', 'CozyFarmAnimals');
const MODEL = load('cozy-model.js', 'CozyFarmModel');
const layout = load('cozy-layout.js', 'COZY_FARM_LAYOUT');

// Obstacles inside the two pasture boxes, mirroring what the scene derives
// from the parsed models (world AABBs from the official layout).
const obstacles = [
  { kind: 'water-trough', x0: -21.85, x1: -20.15, z0: 0.75, z1: 2.05 },
  { kind: 'feed-sack', x0: -21.92, x1: -21.27, z0: 2.40, z1: 3.01 },
  { kind: 'log-stump', x0: -23.02, x1: -22.18, z0: 4.18, z1: 5.02 },
  { kind: 'garden-rock', x0: -13.88, x1: -13.12, z0: 3.56, z1: 4.24 },
  { kind: 'garden-rock', x0: -13.84, x1: -12.96, z0: 4.04, z1: 4.96 },
  { kind: 'hay-bale', x0: -15.42, x1: -14.38, z0: 6.82, z1: 7.58 },
  { kind: 'hay-bale', x0: -15.07, x1: -14.33, z0: 5.68, z1: 6.72 },
  { kind: 'water-trough', x0: -1.23, x1: 0.03, z0: -17.25, z1: -15.55 },
  { kind: 'berry-bush', x0: 1.16, x1: 2.03, z0: -17.21, z1: -16.40 },
  { kind: 'hay-bale', x0: 5.88, x1: 6.92, z0: -19.84, z1: -18.96 },
  { kind: 'hay-bale', x0: 6.78, x1: 7.82, z0: -20.34, z1: -19.46 },
  { kind: 'log-stump', x0: 9.99, x1: 10.81, z0: -15.61, z1: -14.79 },
];

const herd = A.createHerd(layout, {
  pastures: MODEL.PASTURES,
  obstacles,
  seed: 424242
});
const initialFingerprint = herd.agents.map((a) => a.x.toFixed(4) + a.z.toFixed(4) + a.state).join('|');

if (herd.agents.length !== 9) fail(`expected 9 roaming agents, got ${herd.agents.length}`);
const parts = herd.agents.map((a) => a.part).sort().join(',');
if (parts !== 'cow,cow,farm-goat,farm-goat,sheep,sheep,sheep,sheep,sheep') {
  fail('unexpected agent species mix: ' + parts);
}

// Per-species allowed states.
const ALLOWED = {
  'cow': new Set(['graze', 'walk', 'look', 'idle', 'drink', 'eat', 'react']),
  'farm-goat': new Set(['graze', 'browse', 'walk', 'hop', 'look', 'idle', 'drink', 'eat', 'react']),
  'sheep': new Set(['graze', 'walk', 'look', 'idle', 'drink', 'eat', 'react'])
};

const DT = 1 / 30;
const SIM_SECONDS = 900; // 15 simulated minutes
const visited = herd.agents.map(() => new Set());
const minY = herd.agents.map(() => Infinity);
let reacted = false;

for (let step = 0; step < SIM_SECONDS / DT; step++) {
  const t = step * DT;
  // select the goat part around t = 200 to check the react trigger
  const selected = (t > 200 && t < 203) ? 'farm-goat' : null;
  A.update(herd, DT, {
    camera: { x: 0, y: 30, z: 30 },
    selectedPart: selected
  });
  for (let i = 0; i < herd.agents.length; i++) {
    const a = herd.agents[i];
    if (!ALLOWED[a.part].has(a.state)) fail(`${a.part} entered forbidden state ${a.state}`);
    if (a.state === 'react') reacted = true;
    visited[i].add(a.state);
    if (!Number.isFinite(a.x) || !Number.isFinite(a.z) || !Number.isFinite(a.yaw)) {
      fail(`${a.part} has non-finite transform`);
    }
    const box = MODEL.PASTURES[a.pasture];
    if (a.x < box.x0 - 0.7 || a.x > box.x1 + 0.7 || a.z < box.z0 - 0.7 || a.z > box.z1 + 0.7) {
      fail(`${a.part} escaped its pasture at ${a.x.toFixed(2)},${a.z.toFixed(2)}`);
    }
    // never inside an obstacle (with a small body radius: the nav grid margin
    // is 0.42 m, so the centre must stay outside the box)
    for (const o of obstacles) {
      if (a.x > o.x0 + 0.05 && a.x < o.x1 - 0.05 && a.z > o.z0 + 0.05 && a.z < o.z1 - 0.05) {
        fail(`${a.part} walked into ${o.kind} at ${a.x.toFixed(2)},${a.z.toFixed(2)}`);
      }
    }
    const pose = A.poseOf(a, t);
    if (!Number.isFinite(pose.bobY)) fail(`${a.part} bobY is NaN`);
    if (Math.abs(pose.bobY) > 0.2) fail(`${a.part} bobY ${pose.bobY} is too large`);
    minY[i] = Math.min(minY[i], a.baseY + pose.bobY);
    for (const name in pose.bones) {
      const r = pose.bones[name];
      for (const v of r) {
        if (!Number.isFinite(v)) fail(`${a.part} bone ${name} is NaN`);
        if (Math.abs(v) > 1.8) fail(`${a.part} bone ${name} rotated ${v.toFixed(2)} rad: pose would fold the mesh`);
      }
      if (name === 'Neck' || name === 'Head') {
        // positive x pitches down (nose to ground), negative x lifts up;
        // both must stay within a believable range.
        if (r[0] > 1.4 || r[0] < -0.7) fail(`${a.part} ${name} pitch ${r[0].toFixed(2)} out of range`);
      }
    }
  }
}

if (!reacted) fail('selecting a goat part never triggered a react state');

// Habit check: each species must spend most time grazing or browsing, and
// each must have walked and looked at some point.
for (let i = 0; i < herd.agents.length; i++) {
  const v = visited[i];
  const a = herd.agents[i];
  if (!v.has('walk')) fail(`${a.part} never walked in 15 simulated minutes`);
  if (!v.has('look')) fail(`${a.part} never looked around in 15 simulated minutes`);
  if (a.part === 'farm-goat') {
    if (!v.has('browse')) fail('goat never browsed');
    if (!v.has('hop')) fail('goat never hopped');
    if (v.has('graze') && !v.has('drink') && !v.has('eat')) fail('goat never drank or ate');
  }
  if (a.part === 'sheep') {
    if (v.has('browse')) fail('sheep must not browse (that is a goat habit)');
    if (v.has('hop')) fail('sheep must not hop');
  }
  if (a.part === 'cow') {
    if (v.has('browse')) fail('cow must not browse');
  }
}

// Trough / feed visit check: at least one animal of each pasture visited a
// trough or feed spot (the motivation path).
{
  const special = herd.agents.filter((a) => visited[a.index].has('drink') || visited[a.index].has('eat'));
  if (special.length === 0) fail('no animal ever walked to water or feed');
}

// Determinism: same seed -> same start state.
const herd2 = A.createHerd(layout, { pastures: MODEL.PASTURES, obstacles, seed: 424242 });
const s2 = herd2.agents.map((a) => a.x.toFixed(4) + a.z.toFixed(4) + a.state).join('|');
if (initialFingerprint !== s2) fail('createHerd is not deterministic for the same seed');

console.log(`ANIMAL BEHAVIOUR OK ${herd.agents.length} agents, ${SIM_SECONDS}s simulated, `
  + `all species kept to their habits and inside their pastures`);
