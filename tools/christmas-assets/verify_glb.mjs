// Verify every optimized Christmas Village GLB parses with three r128 GLTFLoader.
// Compares clip durations, skinned mesh counts and vertex counts against raw/.
// Usage: node tools/christmas-assets/verify_glb.mjs
import * as THREE from 'three';
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const rawDir = path.join(here, 'raw');
const optDir = path.join(here, 'optimized');
const ALLOWED = new Set(['Idle', 'Walk', 'tick']);
const DURATION_TOLERANCE = 0.02;

function parse(file) {
  return new Promise((resolve, reject) => {
    const buf = fs.readFileSync(file);
    const ab = buf.buffer.slice(buf.byteOffset, buf.byteOffset + buf.byteLength);
    new GLTFLoader().parse(
      ab,
      '',
      (gltf) => {
        let meshes = 0;
        let skinned = 0;
        let vertices = 0;
        gltf.scene.traverse((o) => {
          if (!o.isMesh) return;
          meshes += 1;
          if (o.isSkinnedMesh) skinned += 1;
          const g = o.geometry;
          if (g && g.attributes && g.attributes.position) {
            vertices += g.attributes.position.count;
          }
        });
        const clips = {};
        for (const clip of gltf.animations) {
          clips[clip.name] = clip.duration;
        }
        resolve({ meshes, skinned, vertices, clips });
      },
      (e) => reject(new Error(e && e.message ? e.message : String(e)))
    );
  });
}

function glbMagicOk(file) {
  const data = fs.readFileSync(file);
  if (data.length < 12) return false;
  const magic = data.readUInt32LE(0);
  const version = data.readUInt32LE(4);
  const total = data.readUInt32LE(8);
  return magic === 0x46546c67 && version === 2 && total === data.length;
}

const rawFiles = fs.existsSync(rawDir)
  ? fs.readdirSync(rawDir).filter((f) => f.endsWith('-preview.glb')).sort()
  : [];

if (rawFiles.length === 0) {
  console.error('FAIL no *-preview.glb files in ' + rawDir);
  process.exit(1);
}
if (!fs.existsSync(optDir)) {
  console.error('FAIL optimized/ does not exist; run optimize_anim.py first');
  process.exit(1);
}

let failed = 0;
const failures = [];

for (const rawFile of rawFiles) {
  const assetId = rawFile.replace('-preview.glb', '');
  const rawPath = path.join(rawDir, rawFile);
  const optPath = path.join(optDir, assetId + '.glb');
  if (!fs.existsSync(optPath)) {
    failed += 1;
    failures.push(assetId + ': optimized file missing');
    continue;
  }
  if (!glbMagicOk(optPath)) {
    failed += 1;
    failures.push(assetId + ': invalid GLB header');
    continue;
  }
  try {
    const raw = await parse(rawPath);
    const opt = await parse(optPath);
    if (raw.skinned !== opt.skinned) {
      failed += 1;
      failures.push(assetId + `: skinned ${opt.skinned} != raw ${raw.skinned}`);
      continue;
    }
    if (raw.vertices !== opt.vertices) {
      failed += 1;
      failures.push(assetId + `: vertices ${opt.vertices} != raw ${raw.vertices}`);
      continue;
    }
    const clipNames = Object.keys(opt.clips);
    const badClip = clipNames.find((name) => !ALLOWED.has(name));
    if (badClip) {
      failed += 1;
      failures.push(assetId + ': unexpected clip ' + badClip);
      continue;
    }
    let durationOk = true;
    for (const name of clipNames) {
      if (raw.clips[name] === undefined) {
        failed += 1;
        failures.push(assetId + ': clip ' + name + ' missing from raw');
        durationOk = false;
        break;
      }
      if (Math.abs(raw.clips[name] - opt.clips[name]) > DURATION_TOLERANCE) {
        failed += 1;
        failures.push(assetId + ': ' + name + ' duration ' + opt.clips[name].toFixed(3) +
          ' vs raw ' + raw.clips[name].toFixed(3));
        durationOk = false;
        break;
      }
    }
    if (!durationOk) continue;
    console.log('OK ' + assetId + ' clips=' + (clipNames.join('/') || '-') +
      ' skinned=' + opt.skinned + ' verts=' + opt.vertices);
  } catch (e) {
    failed += 1;
    failures.push(assetId + ': ' + (e && e.message ? e.message : String(e)));
  }
}

for (const f of failures) console.error('FAIL ' + f);
console.log('ALL ' + (failed === 0 ? 'OK' : 'FAILED') + ' ' + rawFiles.length + ' files, ' + failed + ' failed');
process.exit(failed === 0 ? 0 : 1);
