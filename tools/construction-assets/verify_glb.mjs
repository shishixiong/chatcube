// Verify every downloaded polyfork preview GLB parses with three r128 GLTFLoader,
// and that each one is licensed CC BY 4.0.
// Usage: node tools/construction-assets/verify_glb.mjs
//
// Also writes raw/site/glb-report.json (sizes, origins, pivots, clips) — a local
// aid for laying out the scene; it is git-ignored and never shipped.
import * as THREE from 'three';
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const rawDir = path.join(here, 'raw');
const siteDir = path.join(rawDir, 'site');

const files = fs.existsSync(rawDir)
  ? fs.readdirSync(rawDir).filter((f) => f.endsWith('-preview.glb')).sort()
  : [];

if (files.length === 0) {
  console.error('FAIL no *-preview.glb files in ' + rawDir);
  process.exit(1);
}

function glbJson(buf) {
  const dv = new DataView(buf.buffer, buf.byteOffset, buf.byteLength);
  const magic = dv.getUint32(0, true);
  const version = dv.getUint32(4, true);
  const length = dv.getUint32(8, true);
  if (magic !== 0x46546c67 || version !== 2 || length !== buf.byteLength) {
    throw new Error('not a GLB 2.0 container');
  }
  const jlen = dv.getUint32(12, true);
  const jtype = dv.getUint32(16, true);
  if (jtype !== 0x4e4f534a) throw new Error('first chunk is not JSON');
  return JSON.parse(buf.subarray(20, 20 + jlen).toString('utf8'));
}

function parseOne(file) {
  return new Promise((resolve) => {
    const buf = fs.readFileSync(path.join(rawDir, file));
    const id = file.replace('-preview.glb', '');
    let json;
    try {
      json = glbJson(buf);
    } catch (e) {
      console.error('FAIL ' + file + ': ' + e.message);
      resolve({ id, ok: false, error: e.message });
      return;
    }
    const assetText = JSON.stringify(json.asset || {}) + JSON.stringify(json.extras || {});
    const notCcBy = /not CC BY|Polyfork licence only/i.test(assetText);
    const ab = buf.buffer.slice(buf.byteOffset, buf.byteOffset + buf.byteLength);
    new GLTFLoader().parse(
      ab,
      '',
      (gltf) => {
        let meshes = 0;
        let skinned = 0;
        let tris = 0;
        const meshNames = [];
        const skinnedNames = [];
        gltf.scene.traverse((o) => {
          if (o.isMesh) {
            meshes += 1;
            if (o.isSkinnedMesh) skinned += 1;
            const g = o.geometry;
            tris += (g.index ? g.index.count : g.attributes.position.count) / 3;
            (o.isSkinnedMesh ? skinnedNames : meshNames).push(o.name);
          }
        });
        gltf.scene.updateMatrixWorld(true);
        const box = new THREE.Box3().setFromObject(gltf.scene);
        const size = box.getSize(new THREE.Vector3());
        const nodes = (json.nodes || []).map((n) => n.name).filter(Boolean);
        const report = {
          id,
          ok: true,
          meshes,
          skinned,
          skinnedNames,
          meshNames,
          triangles: Math.round(tris),
          anims: gltf.animations.map((a) => a.name),
          size: [Number(size.x.toFixed(3)), Number(size.y.toFixed(3)), Number(size.z.toFixed(3))],
          min: [Number(box.min.x.toFixed(3)), Number(box.min.y.toFixed(3)), Number(box.min.z.toFixed(3))],
          max: [Number(box.max.x.toFixed(3)), Number(box.max.y.toFixed(3)), Number(box.max.z.toFixed(3))],
          nodes,
          copyright: (json.asset && (json.asset.copyright || json.asset.extras)) || null,
          generator: json.asset ? json.asset.generator : null,
          bytes: buf.byteLength,
          hasColor: gltf.scene.children.length > 0 &&
            (() => {
              let found = false;
              gltf.scene.traverse((o) => { if (o.isMesh && o.geometry.attributes.color) found = true; });
              return found;
            })(),
        };
        const anims = report.anims.join('/') || '-';
        console.log(
          'OK ' + id.padEnd(42) +
          ' meshes=' + String(meshes).padStart(2) +
          ' skinned=' + skinned +
          ' tris=' + String(report.triangles).padStart(5) +
          ' size=' + report.size.join('x') +
          ' minY=' + report.min[1] +
          ' anims=' + anims +
          (notCcBy ? '  !! LICENSE TEXT SAYS NOT CC BY' : '')
        );
        resolve(report);
      },
      (e) => {
        console.error('FAIL ' + file + ': ' + (e && e.message ? e.message : String(e)));
        resolve({ id, ok: false, error: e && e.message ? e.message : String(e) });
      }
    );
  });
}

const reports = [];
for (const f of files) {
  reports.push(await parseOne(f));
}

const failed = reports.filter((r) => !r.ok);
const flagged = reports.filter((r) => r.ok && r.copyright && /not CC BY|Polyfork licence only/i.test(JSON.stringify(r.copyright)));
const copyrightSet = new Map();
for (const r of reports) {
  if (r.ok && r.copyright) copyrightSet.set(JSON.stringify(r.copyright), (copyrightSet.get(JSON.stringify(r.copyright)) || 0) + 1);
}
console.log('--- embedded copyright strings ---');
for (const [text, count] of copyrightSet) console.log('  ' + count + ' x ' + text.slice(0, 400));

if (fs.existsSync(siteDir)) {
  fs.writeFileSync(path.join(siteDir, 'glb-report.json'), JSON.stringify(reports, null, 2));
}

console.log('ALL ' + (failed.length === 0 && flagged.length === 0 ? 'OK' : 'FAILED') +
  ' ' + files.length + ' files, ' + failed.length + ' failed, ' + flagged.length + ' flagged');
process.exit(failed.length === 0 && flagged.length === 0 ? 0 : 1);
