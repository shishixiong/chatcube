// Pins the three r128 constraints the scene renderer must respect.
// Usage: node tools/cozy-farm-assets/test/scene-api.test.mjs
import fs from 'node:fs';
import path from 'node:path';
import * as THREE from 'three';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '../../..');
const sceneFile = path.join(root,
  'entry/src/main/resources/rawfile/cozyfarm3d/assets/cozy-scene.js');

function fail(msg) {
  console.error('FAIL ' + msg);
  process.exit(1);
}

if (THREE.REVISION !== '128') fail(`expected three r128, got ${THREE.REVISION}`);

const geo = new THREE.BufferGeometry();
geo.setAttribute('position',
  new THREE.BufferAttribute(new Float32Array([0, 0, 0, 1, 0, 0, 0, 1, 0]), 3));
const instanced = new THREE.InstancedMesh(geo, new THREE.MeshBasicMaterial(), 2);
if (typeof instanced.computeBoundingSphere !== 'undefined') {
  fail('r128 InstancedMesh unexpectedly has computeBoundingSphere; review the constraint');
}

const box = new THREE.Box3().setFromObject(instanced);
if (box.min.x !== 0 || box.max.x !== 1) {
  fail('r128 Box3.setFromObject now honours instances; review the placement-center workaround');
}

const src = fs.readFileSync(sceneFile, 'utf8');
if (/mesh\.computeBoundingSphere\s*\(/.test(src)) {
  fail('cozy-scene.js calls mesh.computeBoundingSphere(), which does not exist in r128');
}

console.log('SCENE API OK (r128 constraints respected)');
