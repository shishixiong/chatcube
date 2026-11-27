// Print the named pivot nodes of a raw preview GLB with their rest transform and world position.
// Usage: node tools/construction-assets/inspect_rig.mjs <asset-id> [<asset-id> ...]
// Read-only helper used while tuning the in-scene pivot animations.
import * as THREE from 'three';
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const rawDir = path.join(here, 'raw');
const deg = (r) => (r * 180 / Math.PI).toFixed(1).padStart(7);

for (const id of process.argv.slice(2)) {
  if (!/^[a-z0-9]+(?:-[a-z0-9]+)*$/.test(id)) throw new Error('bad id ' + id);
  const file = path.join(rawDir, `${id}-preview.glb`);
  if (!fs.existsSync(file)) { console.log('MISSING ' + id); continue; }
  const buf = fs.readFileSync(file);
  const ab = buf.buffer.slice(buf.byteOffset, buf.byteOffset + buf.byteLength);
  const gltf = await new Promise((res, rej) => new GLTFLoader().parse(ab, '', res, rej));
  const root = gltf.scene;
  root.updateMatrixWorld(true);
  const box = new THREE.Box3().setFromObject(root);
  console.log(`=== ${id}  bbox x[${box.min.x.toFixed(2)},${box.max.x.toFixed(2)}] y[${box.min.y.toFixed(2)},${box.max.y.toFixed(2)}] z[${box.min.z.toFixed(2)},${box.max.z.toFixed(2)}]`);
  root.traverse((n) => {
    if (!n.name) return;
    const p = n.getWorldPosition(new THREE.Vector3());
    const e = n.rotation;
    const parentName = n.parent && n.parent.name ? n.parent.name : '-';
    console.log(`  ${n.name.padEnd(16)} parent=${parentName.padEnd(14)} localPos=${n.position.x.toFixed(2)},${n.position.y.toFixed(2)},${n.position.z.toFixed(2)}  rotDeg(x${deg(e.x)} y${deg(e.y)} z${deg(e.z)})  world=(${p.x.toFixed(2)}, ${p.y.toFixed(2)}, ${p.z.toFixed(2)})  mesh=${n.isMesh ? 1 : 0}`);
  });
  // POSE=node.axis.deg1[,deg2...]  → rotate that pivot to each angle and report the resulting bbox
  if (process.env.POSE) {
    const [name, axis, list] = process.env.POSE.split('.');
    const node = root.getObjectByName(name);
    if (!node) console.log('  POSE: no node ' + name);
    else for (const d of list.split(',')) {
      node.rotation[axis] = Number(d) * Math.PI / 180;
      root.updateMatrixWorld(true);
      const b = new THREE.Box3().setFromObject(node);
      console.log(`  POSE ${name}.${axis}=${d.padStart(4)}  node bbox x[${b.min.x.toFixed(2)},${b.max.x.toFixed(2)}] y[${b.min.y.toFixed(2)},${b.max.y.toFixed(2)}] z[${b.min.z.toFixed(2)},${b.max.z.toFixed(2)}]`);
    }
  }
}
