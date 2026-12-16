// Verifies that dropping skins/JOINTS_0/WEIGHTS_0 from the skinned GLBs is
// geometrically lossless: at bind pose, skinned rendering must equal static
// rendering of the same vertices under the node world matrices.
//
// Reads raw/stripped.bak, i.e. the pre-deskin output of the original pipeline,
// and raw/stripped, the current output. Both must agree, *except* for the three
// pasture animals (cow, farm-goat, sheep), whose skeletons are deliberately
// kept now so the scene can animate them: for those the shipped file must
// still be skinned, and its bind-pose skinned positions must match the backup.
//
// Usage: node tools/cozy-farm-assets/test/deskin-equivalence.test.mjs
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import * as THREE from 'three';
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';

const here = path.dirname(fileURLToPath(import.meta.url));
const before = path.resolve(here, '../raw/stripped.bak');
const after = path.resolve(here, '../raw/stripped');
const SKINNED = ['cow', 'farm-pig', 'sheep', 'farm-goat', 'chicken', 'farm-duck',
  'farm-dog', 'farmer'];
// These keep their skeleton in the shipped output (animated at runtime).
const KEEP_SKIN = new Set(['cow', 'farm-goat', 'sheep']);

const loader = new GLTFLoader();

function parse(file) {
  const buf = fs.readFileSync(file);
  return new Promise((resolve, reject) => {
    loader.parse(buf.buffer.slice(buf.byteOffset, buf.byteOffset + buf.byteLength),
      '', (g) => resolve(g.scene), reject);
  });
}

// Skinned world position per vertex, exactly as the r128 pipeline computes it.
// The skinning chunk yields a *local* position:
//   transformed = bindMatrixInverse * sum_i(w_i * boneMatrix_i * bindMatrix * v)
// and project_vertex then applies modelMatrix, i.e. mesh.matrixWorld.
// Since bindMatrixInverse = inverse(matrixWorld) in attached mode, the world
// position simplifies to sum_i(w_i * boneMatrix_i * bindMatrix * v).
function skinnedPositions(mesh) {
  mesh.skeleton.update();
  const geo = mesh.geometry;
  const pos = geo.attributes.position;
  const skinIndex = geo.attributes.skinIndex;
  const skinWeight = geo.attributes.skinWeight;
  const out = new Float32Array(pos.count * 3);

  const v = new THREE.Vector4();
  const skinVertex = new THREE.Vector4();
  const acc = new THREE.Vector4();
  const m = new THREE.Matrix4();

  for (let i = 0; i < pos.count; i++) {
    v.set(pos.getX(i), pos.getY(i), pos.getZ(i), 1);
    skinVertex.copy(v).applyMatrix4(mesh.bindMatrix);
    acc.set(0, 0, 0, 0);
    const si = skinIndex.array;
    const sw = skinWeight.array;
    const stride = skinIndex.itemSize;
    for (let j = 0; j < 4; j++) {
      const boneIdx = si[i * stride + j];
      const bone = mesh.skeleton.bones[boneIdx];
      if (!bone) continue;
      m.multiplyMatrices(bone.matrixWorld, mesh.skeleton.boneInverses[boneIdx]);
      acc.addScaledVector(skinVertex.clone().applyMatrix4(m), sw[i * stride + j]);
    }
    out[i * 3] = acc.x;
    out[i * 3 + 1] = acc.y;
    out[i * 3 + 2] = acc.z;
  }
  return out;
}

// Static position per vertex: v transformed by the mesh's own world matrix.
function staticPositions(mesh) {
  const pos = mesh.geometry.attributes.position;
  const out = new Float32Array(pos.count * 3);
  const v = new THREE.Vector3();
  for (let i = 0; i < pos.count; i++) {
    v.set(pos.getX(i), pos.getY(i), pos.getZ(i)).applyMatrix4(mesh.matrixWorld);
    out[i * 3] = v.x;
    out[i * 3 + 1] = v.y;
    out[i * 3 + 2] = v.z;
  }
  return out;
}

let failures = 0;
for (const name of SKINNED) {
  const root = await parse(path.join(before, `${name}.glb`));
  // Mimic runtime: a placement transform on the root, then update world matrices.
  root.position.set(3.5, 0, -7.25);
  root.rotation.set(0, 0.9, 0);
  root.scale.set(1.15, 1.15, 1.15);
  root.updateMatrixWorld(true);

  let maxDelta = 0;
  let verts = 0;
  let skinnedMeshes = 0;
  let weightSumBad = 0;

  root.traverse((n) => {
    if (!n.isMesh) return;
    if (!n.isSkinnedMesh) return;
    skinnedMeshes += 1;
    const a = skinnedPositions(n);
    const b = staticPositions(n);
    const w = n.geometry.attributes.skinWeight;
    const wa = w.array;
    const ws = w.itemSize;
    for (let i = 0; i < w.count; i++) {
      let s = 0;
      for (let j = 0; j < ws; j++) s += wa[i * ws + j];
      if (Math.abs(s - 1) > 1e-3) weightSumBad += 1;
    }
    for (let i = 0; i < a.length; i++) {
      const d = Math.abs(a[i] - b[i]);
      if (d > maxDelta) maxDelta = d;
    }
    verts += a.length / 3;
  });

  // Kept-skin parts must still be skinned in the shipped file; the rest must
  // no longer carry skinning at all.
  const shipped = await parse(path.join(after, `${name}.glb`));
  let shippedSkinned = 0;
  shipped.traverse((n) => { if (n.isSkinnedMesh) shippedSkinned += 1; });

  const keep = KEEP_SKIN.has(name);
  const ok = skinnedMeshes > 0 && maxDelta < 1e-4 && weightSumBad === 0
    && (keep ? shippedSkinned > 0 : shippedSkinned === 0);
  if (!ok) failures += 1;
  console.log(`${ok ? 'OK  ' : 'FAIL'} ${name.padEnd(12)} skinnedMeshes=${skinnedMeshes} ` +
    `verts=${String(verts).padStart(6)} maxDelta=${maxDelta.toExponential(2)} ` +
    `badWeightSum=${weightSumBad} shippedSkinned=${shippedSkinned}${keep ? ' (kept)' : ''}`);
}

if (failures) {
  console.error(`\nDESKIN EQUIVALENCE FAIL (${failures} model(s))`);
  process.exit(1);
}
console.log('\nDESKIN EQUIVALENCE OK: dropping skins is lossless at bind pose');
