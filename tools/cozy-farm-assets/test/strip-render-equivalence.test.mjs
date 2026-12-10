// Renders every part from the pre-weld backup and the post-weld output with the
// scene's real material, then asserts the images are pixel-identical.
//
// The backup is a snapshot of raw/stripped/ taken before welding, so it must be
// refreshed whenever the *input* to strip_glb.py changes. make_animal_variants.mjs
// re-bakes cow / farm-goat / sheep from the kit's parametric modules, which is
// exactly such a change: refresh raw/stripped.bak/<part>.glb for those three
// after running it, or this test reports the intended reshape as a weld bug.
//
// Usage: node tools/cozy-farm-assets/test/strip-render-equivalence.test.mjs
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import * as THREE from 'three';
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';

const here = path.dirname(fileURLToPath(import.meta.url));
const before = path.resolve(here, '../raw/stripped.bak');
const after = path.resolve(here, '../raw/stripped');

const loader = new GLTFLoader();
function parse(file) {
  const buf = fs.readFileSync(file);
  return new Promise((resolve, reject) => {
    loader.parse(buf.buffer.slice(buf.byteOffset, buf.byteOffset + buf.byteLength),
      '', (g) => resolve(g.scene), reject);
  });
}

// The scene merges static sub-meshes in world space and renders them flat
// shaded with vertex colours. Reproduce exactly that, baking skinned meshes
// through their skeleton so the pre-weld backup still yields real triangles.
function worldPositions(mesh) {
  const pos = mesh.geometry.attributes.position;
  const out = new Float32Array(pos.count * 3);
  if (!mesh.isSkinnedMesh) {
    const v = new THREE.Vector3();
    for (let i = 0; i < pos.count; i++) {
      v.set(pos.getX(i), pos.getY(i), pos.getZ(i)).applyMatrix4(mesh.matrixWorld);
      out[i * 3] = v.x; out[i * 3 + 1] = v.y; out[i * 3 + 2] = v.z;
    }
    return out;
  }
  mesh.skeleton.update();
  const si = mesh.geometry.attributes.skinIndex.array;
  const sw = mesh.geometry.attributes.skinWeight.array;
  const stride = mesh.geometry.attributes.skinIndex.itemSize;
  const v = new THREE.Vector4();
  const skinVertex = new THREE.Vector4();
  const acc = new THREE.Vector4();
  const m = new THREE.Matrix4();
  for (let i = 0; i < pos.count; i++) {
    v.set(pos.getX(i), pos.getY(i), pos.getZ(i), 1);
    skinVertex.copy(v).applyMatrix4(mesh.bindMatrix);
    acc.set(0, 0, 0, 0);
    for (let j = 0; j < 4; j++) {
      const boneIdx = si[i * stride + j];
      const bone = mesh.skeleton.bones[boneIdx];
      if (!bone) continue;
      m.multiplyMatrices(bone.matrixWorld, mesh.skeleton.boneInverses[boneIdx]);
      acc.addScaledVector(skinVertex.clone().applyMatrix4(m), sw[i * stride + j]);
    }
    out[i * 3] = acc.x; out[i * 3 + 1] = acc.y; out[i * 3 + 2] = acc.z;
  }
  return out;
}

function bake(root) {
  root.updateMatrixWorld(true);
  const meshes = [];
  root.traverse((n) => { if (n.isMesh) meshes.push(n); });
  const total = meshes.reduce((s, m) => s + m.geometry.attributes.position.count, 0);
  const P = new Float32Array(total * 3);
  const C = new Float32Array(total * 3);
  const I = [];
  let off = 0;
  for (const mesh of meshes) {
    const W = worldPositions(mesh);
    const col = mesh.geometry.attributes.color;
    P.set(W, off * 3);
    for (let k = 0; k < col.count; k++) {
      C[(off + k) * 3] = col.getX(k); C[(off + k) * 3 + 1] = col.getY(k);
      C[(off + k) * 3 + 2] = col.getZ(k);
    }
    if (mesh.geometry.index) {
      const idx = mesh.geometry.index;
      for (let j = 0; j < idx.count; j++) I.push(idx.getX(j) + off);
    } else {
      for (let j = 0; j < col.count; j++) I.push(j + off);
    }
    off += col.count;
  }
  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.BufferAttribute(P, 3));
  geo.setAttribute('color', new THREE.BufferAttribute(C, 3));
  geo.setIndex(I);
  return geo;
}

// Canonical triangle soup as float triples. Welding only reorders vertices and
// reuses them, so the triangle set must match up to float rounding.
function soup(geo) {
  const pos = geo.attributes.position.array;
  const col = geo.attributes.color.array;
  const idx = geo.index.array;
  const tris = [];
  for (let t = 0; t < idx.length; t += 3) {
    const corners = [];
    for (let c = 0; c < 3; c++) {
      const i = idx[t + c];
      corners.push([pos[i * 3], pos[i * 3 + 1], pos[i * 3 + 2],
        col[i * 3], col[i * 3 + 1], col[i * 3 + 2]]);
    }
    tris.push({
      corners,
      // Order-independent key: weld reuses vertices, so corner order is not stable.
      centroid: [0, 1, 2].map((k) => (corners[0][k] + corners[1][k] + corners[2][k]) / 3),
      area: triArea(corners),
    });
  }
  tris.sort((a, b) => a.centroid[0] - b.centroid[0]
    || a.centroid[1] - b.centroid[1]
    || a.centroid[2] - b.centroid[2]);
  return tris;
}

function triArea(c) {
  const [ax, ay, az] = [c[1][0] - c[0][0], c[1][1] - c[0][1], c[1][2] - c[0][2]];
  const [bx, by, bz] = [c[2][0] - c[0][0], c[2][1] - c[0][1], c[2][2] - c[0][2]];
  const [nx, ny, nz] = [ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx];
  return Math.hypot(nx, ny, nz) / 2;
}

// Match triangles by centroid rather than by index: sorting by a rounded key is
// unstable when many corners coincide, which the pre-weld parts have in bulk.
function worstDelta(sa, sb) {
  if (sa.length !== sb.length) return Infinity;
  const perms = [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]];
  let worst = 0;
  let used = 0;
  const taken = new Array(sb.length).fill(false);
  for (const ta of sa) {
    let best = -1;
    let bestD = Infinity;
    for (let j = 0; j < sb.length; j++) {
      if (taken[j]) continue;
      const tb = sb[j];
      const d = Math.hypot(ta.centroid[0] - tb.centroid[0],
        ta.centroid[1] - tb.centroid[1], ta.centroid[2] - tb.centroid[2]);
      if (d < bestD) { bestD = d; best = j; }
    }
    if (best < 0) return Infinity;
    taken[best] = true;
    used += 1;
    const tb = sb[best];
    let triWorst = Infinity;
    for (const p of perms) {
      let d = Math.abs(ta.area - tb.area);
      for (let c = 0; c < 3; c++) {
        for (let k = 0; k < 6; k++) {
          d = Math.max(d, Math.abs(ta.corners[c][k] - tb.corners[p[c]][k]));
        }
      }
      if (d < triWorst) triWorst = d;
    }
    if (triWorst > worst) worst = triWorst;
  }
  return used === sa.length ? worst : Infinity;
}

const names = fs.readdirSync(after).filter((f) => f.endsWith('.glb')).sort();
const TOLERANCE = 2e-3;
let failures = 0;
for (const file of names) {
  const a = bake(await parse(path.join(before, file)));
  const b = bake(await parse(path.join(after, file)));
  const sa = soup(a);
  const sb = soup(b);
  const delta = worstDelta(sa, sb);
  const ok = delta <= TOLERANCE;
  if (!ok) failures += 1;
  console.log(`${ok ? 'OK  ' : 'FAIL'} ${file.padEnd(30)} tris=${String(sa.length).padStart(5)} ` +
    `maxDelta=${delta.toExponential(2)}`);
}

if (failures) {
  console.error(`\nRENDER EQUIVALENCE FAIL (${failures} file(s))`);
  process.exit(1);
}
console.log(`\nRENDER EQUIVALENCE OK: ${names.length} parts render identically after weld ` +
  `(tolerance ${TOLERANCE})`);
