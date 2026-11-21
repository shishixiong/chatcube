// Verify every stripped polyfork GLB parses with three r128 and has no animation.
// Usage: node tools/cozy-farm-assets/verify_glb.mjs
import * as THREE from 'three';
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const rawDir = path.join(here, 'raw', 'stripped');

const files = fs.existsSync(rawDir)
  ? fs.readdirSync(rawDir).filter((f) => f.endsWith('.glb')).sort()
  : [];

if (files.length !== 60) {
  console.error(`FAIL expected 60 stripped GLBs, found ${files.length} in ${rawDir}`);
  process.exit(1);
}

let failed = 0;
let pending = files.length;

function parseOne(file) {
  return new Promise((resolve) => {
    const buf = fs.readFileSync(path.join(rawDir, file));
    const ab = buf.buffer.slice(buf.byteOffset, buf.byteOffset + buf.byteLength);
    new GLTFLoader().parse(
      ab,
      '',
      (gltf) => {
        let meshes = 0;
        let triangles = 0;
        gltf.scene.traverse((o) => {
          if (o.isMesh) {
            meshes += 1;
            const g = o.geometry;
            const count = g.index ? g.index.count : g.attributes.position.count;
            triangles += Math.round(count / 3);
          }
        });
        const problems = [];
        if (meshes < 1) problems.push('no meshes');
        if (triangles < 1) problems.push('no triangles');
        if (gltf.animations.length !== 0) problems.push(`${gltf.animations.length} animations`);
        if (problems.length) {
          failed += 1;
          console.error(`FAIL ${file}: ${problems.join(', ')}`);
        }
        resolve();
      },
      (err) => {
        failed += 1;
        console.error(`FAIL ${file}: ${err && err.message ? err.message : String(err)}`);
        resolve();
      }
    );
  });
}

await Promise.all(files.map(parseOne));

if (failed > 0) {
  console.error(`VERIFY FAILED ${failed}/${files.length}`);
  process.exit(1);
}
console.log(`VERIFY OK ${files.length} models`);
