// Generates the three pasture animals (cow, farm-goat, sheep) as rounded,
// skinned meshes. Replaces the boxy kit variants with a rounder silhouette
// and keeps the kit's 26-bone skeleton so the scene can animate them.
//
// Usage:
//   node tools/cozy-farm-assets/make_animals.mjs
//
// Output overwrites raw/kit/<part>.glb (same contract as the old
// make_animal_variants.mjs): strip_glb.py then strips NORMAL/animations and
// welds, and pack.py ships them.
//
// Design notes
// - Torso rings use a true ellipse (sq = 2) with ~10 stations along the back,
//   so the body reads round instead of a rounded square (the kit's torsoSq is
//   2.15-2.8 with 10-12 stations but skewed profiles).
// - Limbs are swept tubes with 8-sided rings that taper towards the hoof, plus
//   a rounded shoulder/haunch ellipsoid to merge them into the body.
// - Every vertex is skinned to the kit's bone names (Hips..Head, 4 leg chains,
//   tail, ears, jaw), with smooth blending across joints so animation looks
//   organic. Bone world positions are laid out per species.
// - Bounding box is kept within a few cm of the previous variant so existing
//   placements (which were authored against the kit's default size) still sit
//   correctly on the ground.

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  TAU, clamp, lerp, smooth, add, sub, mul, dot, cross, len, norm, lerp3,
  hexToLinear, wBlend, blendAlong, frameFromDir, ellipseRing, zRing,
  AnimalBuilder, writeAnimalGlb
} from './animal-kit.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const OUT = path.join(here, 'raw/kit');

const BONE_NAMES = [
  'Hips', 'Spine', 'Chest', 'Neck', 'Head', 'Jaw', 'LeftEar', 'RightEar',
  'Tail', 'TailTip', 'LeftFrontUpLeg', 'LeftFrontElbow', 'LeftFrontLeg',
  'LeftFrontFoot', 'RightFrontUpLeg', 'RightFrontElbow', 'RightFrontLeg',
  'RightFrontFoot', 'LeftHindUpLeg', 'LeftHindLeg', 'LeftHindHock',
  'LeftHindFoot', 'RightHindUpLeg', 'RightHindLeg', 'RightHindHock',
  'RightHindFoot'
];

// ---------------------------------------------------------------------------
// Cow
// ---------------------------------------------------------------------------

// Bone layout (metres). Model origin: ground between the hooves, +z forward.
const COW_BONES = [
  ['Hips', null, [0, 0.93, -0.72]],
  ['Spine', 'Hips', [0, 0.90, -0.16]],
  ['Chest', 'Spine', [0, 0.94, 0.27]],
  ['Neck', 'Chest', [0, 1.10, 0.40]],
  ['Head', 'Neck', [0, 1.32, 0.72]],
  ['Jaw', 'Head', [0, 0.98, 0.84]],
  ['LeftEar', 'Head', [0.20, 1.32, 0.74]],
  ['RightEar', 'Head', [-0.20, 1.32, 0.74]],
  ['Tail', 'Hips', [0, 1.17, -1.02]],
  ['TailTip', 'Tail', [0, 0.58, -1.16]],
  ['LeftFrontUpLeg', 'Chest', [0.25, 0.93, 0.27]],
  ['LeftFrontElbow', 'LeftFrontUpLeg', [0.25, 0.56, 0.275]],
  ['LeftFrontLeg', 'LeftFrontElbow', [0.255, 0.30, 0.245]],
  ['LeftFrontFoot', 'LeftFrontLeg', [0.255, 0.115, 0.275]],
  ['RightFrontUpLeg', 'Chest', [-0.25, 0.93, 0.27]],
  ['RightFrontElbow', 'RightFrontUpLeg', [-0.25, 0.56, 0.275]],
  ['RightFrontLeg', 'RightFrontElbow', [-0.255, 0.30, 0.245]],
  ['RightFrontFoot', 'RightFrontLeg', [-0.255, 0.115, 0.275]],
  ['LeftHindUpLeg', 'Hips', [0.26, 0.93, -0.72]],
  ['LeftHindLeg', 'LeftHindUpLeg', [0.265, 0.49, -0.725]],
  ['LeftHindHock', 'LeftHindLeg', [0.27, 0.27, -0.79]],
  ['LeftHindFoot', 'LeftHindHock', [0.27, 0.11, -0.76]],
  ['RightHindUpLeg', 'Hips', [-0.26, 0.93, -0.72]],
  ['RightHindLeg', 'RightHindUpLeg', [-0.265, 0.49, -0.725]],
  ['RightHindHock', 'RightHindLeg', [-0.27, 0.27, -0.79]],
  ['RightHindFoot', 'RightHindHock', [-0.27, 0.11, -0.76]],
];

const COW_PAL = {
  coat: '#FBF3E1', patch: '#9A5B38', muzzle: '#E6ADA0', horn: '#EADFC2',
  hoof: '#35271C', eye: '#1B1712', inner: '#7A4A2C', nostril: '#6B4A3A',
  udder: '#E8B6A8'
};

function buildCow() {
  const B = new AnimalBuilder(BONE_NAMES);
  const P = COW_PAL;
  const bones = COW_BONES.map(([name, parent, world]) => ({ name, parent, world }));
  const wAt = (name) => ({ [name]: 1 });

  // --- torso: stations along z, each an ellipse (ryT up, ryB down) ---
  // z, cy, rx, ryT, ryB
  // Dense stations + angular segments: the brown patches are painted per face
  // by centroid, so a coarse mesh turns every blob into a rectangular block.
  const torso = [
    [-1.08, 0.93, 0.16, 0.20, 0.19],
    [-1.04, 0.94, 0.26, 0.30, 0.27],
    [-0.99, 0.94, 0.32, 0.35, 0.32],
    [-0.93, 0.93, 0.36, 0.39, 0.35],
    [-0.86, 0.92, 0.385, 0.41, 0.375],
    [-0.78, 0.92, 0.40, 0.42, 0.39],
    [-0.70, 0.91, 0.41, 0.43, 0.41],
    [-0.62, 0.91, 0.418, 0.44, 0.43],
    [-0.54, 0.90, 0.422, 0.45, 0.45],
    [-0.46, 0.90, 0.424, 0.455, 0.46],
    [-0.38, 0.89, 0.424, 0.46, 0.47],
    [-0.30, 0.89, 0.424, 0.455, 0.478],
    [-0.22, 0.88, 0.422, 0.45, 0.48],
    [-0.14, 0.88, 0.418, 0.447, 0.478],
    [-0.06, 0.88, 0.412, 0.442, 0.472],
    [0.02, 0.885, 0.404, 0.435, 0.465],
    [0.10, 0.89, 0.394, 0.425, 0.455],
    [0.18, 0.895, 0.384, 0.418, 0.448],
    [0.25, 0.90, 0.372, 0.41, 0.44],
    [0.32, 0.91, 0.358, 0.41, 0.432],
    [0.38, 0.92, 0.34, 0.41, 0.42],
    [0.44, 0.93, 0.32, 0.40, 0.405],
    [0.48, 0.94, 0.30, 0.39, 0.39],
    [0.53, 0.95, 0.27, 0.37, 0.365],
    [0.56, 0.96, 0.25, 0.35, 0.34],
  ];
  const nTorso = 20;
  const spineStops = [['Hips', -0.95], ['Spine', -0.25], ['Chest', 0.22]];
  const torsoW = (z) => blendAlong(z, spineStops);
  const torsoRings = torso.map(([z, cy, rx, ryT, ryB]) => ({
    pts: zRing(z, cy, rx, ryT, ryB, nTorso, { start: Math.PI / nTorso }),
    w: torsoW(z)
  }));
  // Torso base colour: cream coat with a warmer belly band.
  const torsoPointColor = (p) => (p[1] < 0.55 ? '#F2E4C8' : P.coat);

  // Brown patches are circular decals conforming to the flank. Per-face or
  // per-vertex painting on a coarse torso grid turns a spot into rectangles;
  // sampling the torso surface analytically around a circle gives a true
  // round outline that hugs the body. The rim dips slightly into the coat so
  // the boundary is the disc's own silhouette, not a stair-step.
  const torsoAt = (z) => {
    if (z <= torso[0][0]) return { cy: torso[0][1], rx: torso[0][2], ryT: torso[0][3], ryB: torso[0][4] };
    for (let i = 0; i < torso.length - 1; i++) {
      const a = torso[i], b = torso[i + 1];
      if (z <= b[0]) {
        const f = (z - a[0]) / (b[0] - a[0]);
        return { cy: lerp(a[1], b[1], f), rx: lerp(a[2], b[2], f), ryT: lerp(a[3], b[3], f), ryB: lerp(a[4], b[4], f) };
      }
    }
    const l = torso[torso.length - 1];
    return { cy: l[1], rx: l[2], ryT: l[3], ryB: l[4] };
  };
  const surfaceX = (y, z) => {
    const q = torsoAt(z);
    const dy = y - q.cy;
    const ry = dy > 0 ? q.ryT : q.ryB;
    const k = clamp(1 - (dy / ry) * (dy / ry), 0, 1);
    return q.rx * Math.sqrt(k);
  };
  const spots = [
    { y: 1.02, z: -0.62, r: 0.20, ph: 0.4 },
    { y: 1.05, z: 0.08, r: 0.21, ph: 2.0 },
    { y: 0.76, z: -0.28, r: 0.15, ph: 4.1 },
    { y: 1.06, z: -1.00, r: 0.15, ph: 1.3 },
  ];
  const N_SPOT = 12;
  const R_SPOT = 3;
  for (const spot of spots) {
    const w = torsoW(spot.z);
    for (const sx of [1, -1]) {
      const rings = [];
      for (let ri = 0; ri <= R_SPOT; ri++) {
        const f = ri / R_SPOT;
        const pts = [];
        const lift = f >= 1 ? -0.012 : 0.014;
        for (let k = 0; k < N_SPOT; k++) {
          const a = (k / N_SPOT) * TAU;
          const wobble = 1 + 0.16 * Math.sin(3 * a + spot.ph) + 0.08 * Math.sin(5 * a + spot.ph * 2);
          const dz = Math.cos(a) * spot.r * f * wobble * 0.92;
          const dy = Math.sin(a) * spot.r * f * wobble;
          const yy = spot.y + dy;
          const zz = spot.z + dz;
          const x = Math.max(0.001, surfaceX(yy, zz) + lift);
          pts.push([sx * x, yy, zz]);
        }
        rings.push({ pts, w });
      }
      // rings go outward from the centre; cap the centre fan
      const cap = { color: P.patch, weight: w };
      B.loft(rings, { color: () => P.patch, capStart: cap });
    }
  }
  B.loft(torsoRings, {
    colorPoint: torsoPointColor,
    capStart: { color: P.coat, weight: torsoW(torso[0][0]) },
    capEnd: { color: P.patch, weight: torsoW(torso[torso.length - 1][0]) }
  });

  // --- neck: short swept tube from chest to head ---
  const neckPts = [[0, 1.00, 0.50], [0, 1.10, 0.56], [0, 1.20, 0.645], [0, 1.29, 0.71]];
  const neckFrames = strokeFramesSimple(neckPts, [0, 1, 0]);
  const neckRings = neckPts.map((c, i) => ({
    pts: ellipseRing(c, neckFrames[i].u, neckFrames[i].v, [0.215, 0.20, 0.175, 0.15][i], [0.23, 0.21, 0.18, 0.155][i], 10),
    w: blendAlong(i / (neckPts.length - 1), [['Chest', 0.0], ['Neck', 0.45], ['Head', 0.95]])
  }));
  B.loft(neckRings, {
    color: (c, i) => (i < 2 ? P.coat : P.patch),
    capStart: { color: P.coat, weight: wAt('Chest') },
    capEnd: { color: P.patch, weight: wAt('Head') }
  });

  // --- head: rounded skull + short broad muzzle ---
  const headW = wAt('Head');
  // Skull: big round cranium, brown on top with a white blaze handled by the
  // face ellipsoid in front.
  B.ellipsoid([0, 1.32, 0.80], 0.20, 0.20, 0.21, 12, 7, P.patch, headW);
  // Face front (white blaze / forehead) slightly forward of the skull.
  B.ellipsoid([0, 1.30, 0.93], 0.12, 0.15, 0.10, 10, 6, P.coat, headW);
  // Muzzle: short, broad, pink.
  const muzzPts = [[0, 1.20, 0.94], [0, 1.16, 1.01], [0, 1.125, 1.075], [0, 1.11, 1.12]];
  const muzzFrames = strokeFramesSimple(muzzPts, [0, 1, 0]);
  const muzzRings = muzzPts.map((c, i) => ({
    pts: ellipseRing(c, muzzFrames[i].u, muzzFrames[i].v, [0.14, 0.132, 0.12, 0.105][i], [0.115, 0.108, 0.10, 0.088][i], 12),
    w: blendAlong(i / 3, [['Head', 0.0], ['Jaw', 1.0]])
  }));
  B.loft(muzzRings, {
    color: (c, i) => (i >= 1 ? P.muzzle : P.coat),
    capStart: { color: P.coat, weight: headW },
    capEnd: { color: P.muzzle, weight: wAt('Jaw') }
  });
  // dark nostrils on the muzzle front
  for (const sx of [1, -1]) {
    B.ellipsoid([sx * 0.048, 1.115, 1.125], 0.026, 0.017, 0.018, 6, 4, P.nostril, wAt('Jaw'));
  }
  // mouth line: thin dark band under the muzzle front
  // eyes: dark spheres on the upper sides of the skull
  for (const sx of [1, -1]) {
    B.ellipsoid([sx * 0.175, 1.36, 0.885], 0.028, 0.03, 0.028, 6, 4, P.eye, headW);
  }
  // ears: broad leaf lobes sticking out and slightly up
  for (const sx of [1, -1]) {
    const root = [sx * 0.17, 1.35, 0.76];
    const tip = [sx * 0.40, 1.38, 0.73];
    const midp = lerp3(root, tip, 0.55);
    midp[1] += 0.025;
    const pts = [root, midp, tip];
    const fr = strokeFramesSimple(pts, [0, 0, 1]);
    const rings = pts.map((c, i) => ({
      pts: ellipseRing(c, fr[i].u, fr[i].v, [0.03, 0.075, 0.007][i], [0.016, 0.03, 0.006][i], 8),
      w: blendAlong(i / 2, [['Head', 0.0], [sx > 0 ? 'LeftEar' : 'RightEar', 1.0]])
    }));
    B.loft(rings, {
      color: () => P.patch,
      capStart: { color: P.patch, weight: headW },
      capEnd: { color: P.inner, weight: wAt(sx > 0 ? 'LeftEar' : 'RightEar') }
    });
  }
  // horns: short rounded stubs curving up and outward
  for (const sx of [1, -1]) {
    const pts = [[sx * 0.105, 1.46, 0.78], [sx * 0.14, 1.545, 0.775], [sx * 0.19, 1.60, 0.74]];
    const fr = strokeFramesSimple(pts, [0, 0, 1]);
    const rings = pts.map((c, i) => ({
      pts: ellipseRing(c, fr[i].u, fr[i].v, [0.042, 0.032, 0.006][i], [0.04, 0.03, 0.006][i], 8),
      w: headW
    }));
    B.loft(rings, { color: () => P.horn, capStart: { color: P.horn, weight: headW }, capEnd: { color: P.horn, weight: headW } });
  }

  // --- legs ---
  const legDefs = [
    // name prefix, axis points [hip, elbow/knee, fet, hoof], radii at each
    { fam: 'LeftFront', hip: [0.25, 0.93, 0.27], mid: [0.25, 0.56, 0.275], knee: [0.255, 0.30, 0.245], fet: [0.255, 0.115, 0.275], hoof: [0.255, 0.0, 0.285], front: true },
    { fam: 'RightFront', hip: [-0.25, 0.93, 0.27], mid: [-0.25, 0.56, 0.275], knee: [-0.255, 0.30, 0.245], fet: [-0.255, 0.115, 0.275], hoof: [-0.255, 0.0, 0.285], front: true },
    { fam: 'LeftHind', hip: [0.26, 0.93, -0.72], mid: [0.265, 0.49, -0.725], hock: [0.27, 0.27, -0.79], fet: [0.27, 0.11, -0.76], hoof: [0.27, 0.0, -0.725], front: false },
    { fam: 'RightHind', hip: [-0.26, 0.93, -0.72], mid: [-0.265, 0.49, -0.725], hock: [-0.27, 0.27, -0.79], fet: [-0.27, 0.11, -0.76], hoof: [-0.27, 0.0, -0.725], front: false },
  ];
  for (const leg of legDefs) {
    const s = leg.fam.startsWith('Left') ? 1 : -1;
    // shoulder / haunch blend mass
    B.ellipsoid(leg.hip, 0.12, 0.17, 0.15, 8, 5, P.coat, (p) => blendAlong(p[1], [[leg.fam + 'UpLeg', 0.0], ['Chest', 0.9]]));
    let pts;
    let rad;
    let stops;
    if (leg.front) {
      pts = [add(leg.hip, [0, 0.02, 0]), leg.mid, leg.knee, leg.fet, leg.hoof];
      rad = [[0.095, 0.105], [0.075, 0.085], [0.06, 0.066], [0.052, 0.058], [0.065, 0.075]];
      stops = [[leg.fam + 'UpLeg', 0.0], [leg.fam + 'Elbow', 0.35], [leg.fam + 'Leg', 0.72], [leg.fam + 'Foot', 0.94]];
    } else {
      pts = [add(leg.hip, [0, 0.02, 0]), leg.mid, leg.hock, leg.fet, leg.hoof];
      rad = [[0.115, 0.125], [0.085, 0.09], [0.058, 0.064], [0.05, 0.056], [0.062, 0.072]];
      stops = [[leg.fam + 'UpLeg', 0.0], [leg.fam + 'Leg', 0.38], [leg.fam + 'Hock', 0.72], [leg.fam + 'Foot', 0.94]];
    }
    const totalLen = pts.reduce((acc, p, i) => (i ? acc + len(sub(p, pts[i - 1])) : 0), 0);
    const cum = [0];
    for (let i = 1; i < pts.length; i++) cum.push(cum[i - 1] + len(sub(pts[i], pts[i - 1])));
    const fr = strokeFramesSimple(pts, [0, 0, 1]);
    const rings = pts.map((c, i) => ({
      pts: ellipseRing(c, fr[i].u, fr[i].v, rad[i][0], rad[i][1], 8),
      w: blendAlong(cum[i] / totalLen, stops)
    }));
    const legColor = (c, i) => (i >= 3 ? P.coat : P.coat);
    B.loft(rings, {
      color: legColor,
      capStart: { color: P.coat, weight: rings[0].w },
      capEnd: { color: P.hoof, weight: wAt(leg.fam + 'Foot') }
    });
    // hoof: slightly wider dark block at the bottom
    B.ellipsoid([leg.hoof[0], 0.035, leg.hoof[2]], 0.068, 0.04, 0.078, 8, 4, P.hoof, wAt(leg.fam + 'Foot'));
  }

  // --- udder ---
  B.ellipsoid([0, 0.50, -0.50], 0.15, 0.12, 0.17, 8, 5, P.udder, wAt('Hips'));
  for (const dx of [0.055, -0.055]) for (const dz of [0.07, -0.07]) {
    B.ellipsoid([dx, 0.385, -0.50 + dz], 0.024, 0.045, 0.024, 6, 4, P.udder, wAt('Hips'));
  }

  // --- tail ---
  const tailPts = [[0, 1.17, -1.00], [0, 1.06, -1.07], [0, 0.88, -1.11], [0, 0.68, -1.135], [0, 0.52, -1.15], [0, 0.42, -1.155]];
  const tailFr = strokeFramesSimple(tailPts, [1, 0, 0]);
  const tailRings = tailPts.map((c, i) => ({
    pts: ellipseRing(c, tailFr[i].u, tailFr[i].v, [0.032, 0.026, 0.02, 0.017, 0.022, 0.03][i], [0.032, 0.026, 0.02, 0.017, 0.02, 0.026][i], 6),
    w: blendAlong(i / 5, [['Tail', 0.0], ['TailTip', 0.55]])
  }));
  B.loft(tailRings, {
    color: (c, i) => (i >= 4 ? P.patch : P.coat),
    capStart: { color: P.coat, weight: wAt('Tail') },
    capEnd: { color: P.patch, weight: wAt('TailTip') }
  });

  return { builder: B, bones };
}

// ---------------------------------------------------------------------------
// Goat
// ---------------------------------------------------------------------------

const GOAT_BONES = [
  ['Hips', null, [0, 0.80, -0.42]],
  ['Spine', 'Hips', [0, 0.81, -0.17]],
  ['Chest', 'Spine', [0, 0.82, 0.12]],
  ['Neck', 'Chest', [0, 0.93, 0.20]],
  ['Head', 'Neck', [0, 1.24, 0.33]],
  ['Jaw', 'Head', [0, 1.06, 0.45]],
  ['LeftEar', 'Head', [0.11, 1.26, 0.32]],
  ['RightEar', 'Head', [-0.11, 1.26, 0.32]],
  ['Tail', 'Hips', [0, 0.89, -0.55]],
  ['TailTip', 'Tail', [0, 0.95, -0.63]],
  ['LeftFrontUpLeg', 'Chest', [0.13, 0.80, 0.13]],
  ['LeftFrontElbow', 'LeftFrontUpLeg', [0.13, 0.54, 0.14]],
  ['LeftFrontLeg', 'LeftFrontElbow', [0.13, 0.30, 0.12]],
  ['LeftFrontFoot', 'LeftFrontLeg', [0.13, 0.08, 0.13]],
  ['RightFrontUpLeg', 'Chest', [-0.13, 0.80, 0.13]],
  ['RightFrontElbow', 'RightFrontUpLeg', [-0.13, 0.54, 0.14]],
  ['RightFrontLeg', 'RightFrontElbow', [-0.13, 0.30, 0.12]],
  ['RightFrontFoot', 'RightFrontLeg', [-0.13, 0.08, 0.13]],
  ['LeftHindUpLeg', 'Hips', [0.13, 0.80, -0.43]],
  ['LeftHindLeg', 'LeftHindUpLeg', [0.135, 0.47, -0.39]],
  ['LeftHindHock', 'LeftHindLeg', [0.132, 0.30, -0.50]],
  ['LeftHindFoot', 'LeftHindHock', [0.132, 0.079, -0.47]],
  ['RightHindUpLeg', 'Hips', [-0.13, 0.80, -0.43]],
  ['RightHindLeg', 'RightHindUpLeg', [-0.135, 0.47, -0.39]],
  ['RightHindHock', 'RightHindLeg', [-0.132, 0.30, -0.50]],
  ['RightHindFoot', 'RightHindHock', [-0.132, 0.079, -0.47]],
];

const GOAT_PAL = {
  coat: '#F6EBCF', stocking: '#8C6947', horn: '#5E4530', beard: '#7C5B3E',
  hoof: '#2E2117', eye: '#1E1810', inner: '#B08574', nose: '#6B4A34',
  mouth: '#3A2A1C', udder: '#D7B09A'
};

function buildGoat() {
  const B = new AnimalBuilder(BONE_NAMES);
  const P = GOAT_PAL;
  const bones = GOAT_BONES.map(([name, parent, world]) => ({ name, parent, world }));
  const wAt = (name) => ({ [name]: 1 });

  // Torso: leaner than the cow, slightly arched back, round belly.
  const torso = [
    [-0.68, 0.83, 0.10, 0.10, 0.11],
    [-0.64, 0.84, 0.155, 0.16, 0.16],
    [-0.55, 0.84, 0.19, 0.20, 0.19],
    [-0.42, 0.83, 0.215, 0.23, 0.22],
    [-0.28, 0.82, 0.225, 0.245, 0.24],
    [-0.12, 0.81, 0.23, 0.25, 0.26],
    [0.04, 0.81, 0.23, 0.245, 0.26],
    [0.18, 0.82, 0.225, 0.24, 0.25],
    [0.30, 0.84, 0.21, 0.23, 0.235],
    [0.41, 0.87, 0.18, 0.21, 0.20],
    [0.48, 0.90, 0.14, 0.18, 0.17],
  ];
  const nTorso = 12;
  const spineStops = [['Hips', -0.52], ['Spine', -0.16], ['Chest', 0.14]];
  const torsoW = (z) => blendAlong(z, spineStops);
  const torsoRings = torso.map(([z, cy, rx, ryT, ryB]) => ({
    pts: zRing(z, cy, rx, ryT, ryB, nTorso, { start: Math.PI / nTorso }),
    w: torsoW(z)
  }));
  const torsoColor = (c) => (c[1] < 0.60 ? '#EFE0BE' : P.coat);
  B.loft(torsoRings, {
    color: torsoColor,
    capStart: { color: P.coat, weight: torsoW(torso[0][0]) },
    capEnd: { color: P.coat, weight: torsoW(torso[torso.length - 1][0]) }
  });

  // Neck: goes up and forward to the head.
  const neckPts = [[0, 0.93, 0.37], [0, 1.01, 0.365], [0, 1.08, 0.345], [0, 1.15, 0.33]];
  const neckFr = strokeFramesSimple(neckPts, [0, 0, 1]);
  const neckRings = neckPts.map((c, i) => ({
    pts: ellipseRing(c, neckFr[i].u, neckFr[i].v, [0.17, 0.145, 0.125, 0.11][i], [0.19, 0.16, 0.135, 0.12][i], 10),
    w: blendAlong(i / 3, [['Chest', 0.0], ['Neck', 0.5], ['Head', 0.95]])
  }));
  B.loft(neckRings, {
    color: () => P.coat,
    capStart: { color: P.coat, weight: wAt('Chest') },
    capEnd: { color: P.coat, weight: wAt('Head') }
  });

  // Head: round skull + short tapering muzzle pointing forward/down.
  const headW = wAt('Head');
  B.ellipsoid([0, 1.24, 0.41], 0.165, 0.17, 0.17, 12, 7, P.coat, headW);
  const muzzPts = [[0, 1.20, 0.50], [0, 1.16, 0.585], [0, 1.125, 0.655]];
  const muzzFr = strokeFramesSimple(muzzPts, [0, 1, 0]);
  const muzzRings = muzzPts.map((c, i) => ({
    pts: ellipseRing(c, muzzFr[i].u, muzzFr[i].v, [0.118, 0.094, 0.068][i], [0.10, 0.082, 0.056][i], 10),
    w: blendAlong(i / 2, [['Head', 0.0], ['Jaw', 1.0]])
  }));
  B.loft(muzzRings, {
    color: () => P.coat,
    capStart: { color: P.coat, weight: headW },
    capEnd: { color: P.nose, weight: wAt('Jaw') }
  });
  // nostrils + eyes
  for (const sx of [1, -1]) {
    B.ellipsoid([sx * 0.032, 1.12, 0.655], 0.016, 0.012, 0.012, 6, 4, P.nose, wAt('Jaw'));
    B.ellipsoid([sx * 0.14, 1.29, 0.49], 0.027, 0.029, 0.027, 6, 4, P.eye, headW);
  }
  // ears: broad, drooping out and down
  for (const sx of [1, -1]) {
    const root = [sx * 0.13, 1.24, 0.375];
    const tip = [sx * 0.36, 1.09, 0.315];
    const midp = lerp3(root, tip, 0.5);
    midp[1] += 0.04;
    const pts = [root, midp, tip];
    const fr = strokeFramesSimple(pts, [0, 0, 1]);
    const rings = pts.map((c, i) => ({
      pts: ellipseRing(c, fr[i].u, fr[i].v, [0.03, 0.08, 0.008][i], [0.015, 0.03, 0.006][i], 8),
      w: blendAlong(i / 2, [['Head', 0.0], [sx > 0 ? 'LeftEar' : 'RightEar', 1.0]])
    }));
    B.loft(rings, {
      color: () => P.coat,
      capStart: { color: P.coat, weight: headW },
      capEnd: { color: P.inner, weight: wAt(sx > 0 ? 'LeftEar' : 'RightEar') }
    });
  }
  // horns: short backward-arching goat horns
  for (const sx of [1, -1]) {
    const pts = [
      [sx * 0.06, 1.37, 0.41],
      [sx * 0.07, 1.45, 0.40],
      [sx * 0.085, 1.50, 0.345],
      [sx * 0.095, 1.50, 0.28],
    ];
    const fr = strokeFramesSimple(pts, [1, 0, 0]);
    const r = [0.048, 0.038, 0.026, 0.004];
    const rings = pts.map((c, i) => ({
      pts: ellipseRing(c, fr[i].u, fr[i].v, r[i], r[i], 8),
      w: headW
    }));
    B.loft(rings, { color: () => P.horn, capStart: { color: P.horn, weight: headW }, capEnd: { color: P.horn, weight: headW } });
  }
  // beard: short tapered chin tuft
  {
    const pts = [[0, 1.075, 0.62], [0, 1.01, 0.635], [0, 0.95, 0.645], [0, 0.90, 0.65]];
    const fr = strokeFramesSimple(pts, [0, 0, 1]);
    const r = [0.036, 0.032, 0.024, 0.005];
    const rings = pts.map((c, i) => ({
      pts: ellipseRing(c, fr[i].u, fr[i].v, r[i], r[i] * 1.35, 6),
      w: blendAlong(i / 3, [['Head', 0.0], ['Jaw', 1.0]])
    }));
    B.loft(rings, { color: () => P.beard, capStart: { color: P.beard, weight: headW }, capEnd: { color: P.beard, weight: wAt('Jaw') } });
  }

  // Legs: slender, with darker stockings below the knee.
  const legDefs = [
    { fam: 'LeftFront', hip: [0.13, 0.80, 0.13], elbow: [0.13, 0.54, 0.14], knee: [0.13, 0.30, 0.12], fet: [0.13, 0.08, 0.13], hoof: [0.13, 0.0, 0.14], front: true },
    { fam: 'RightFront', hip: [-0.13, 0.80, 0.13], elbow: [-0.13, 0.54, 0.14], knee: [-0.13, 0.30, 0.12], fet: [-0.13, 0.08, 0.13], hoof: [-0.13, 0.0, 0.14], front: true },
    { fam: 'LeftHind', hip: [0.13, 0.80, -0.43], thigh: [0.135, 0.60, -0.43], hock: [0.132, 0.30, -0.50], fet: [0.132, 0.079, -0.47], hoof: [0.132, 0.0, -0.44], front: false },
    { fam: 'RightHind', hip: [-0.13, 0.80, -0.43], thigh: [-0.135, 0.60, -0.43], hock: [-0.132, 0.30, -0.50], fet: [-0.132, 0.079, -0.47], hoof: [-0.132, 0.0, -0.44], front: false },
  ];
  for (const leg of legDefs) {
    B.ellipsoid(leg.hip, 0.085, 0.13, 0.11, 8, 5, P.coat, (p) => blendAlong(p[1], [[leg.fam + 'UpLeg', 0.0], ['Chest', 0.9]]));
    let pts;
    let rad;
    let stops;
    if (leg.front) {
      pts = [add(leg.hip, [0, 0.02, 0]), leg.elbow, leg.knee, leg.fet, leg.hoof];
      rad = [[0.064, 0.072], [0.05, 0.058], [0.04, 0.045], [0.034, 0.038], [0.045, 0.052]];
      stops = [[leg.fam + 'UpLeg', 0.0], [leg.fam + 'Elbow', 0.32], [leg.fam + 'Leg', 0.66], [leg.fam + 'Foot', 0.92]];
    } else {
      pts = [add(leg.hip, [0, 0.02, 0]), leg.thigh, leg.hock, leg.fet, leg.hoof];
      rad = [[0.074, 0.082], [0.056, 0.06], [0.038, 0.042], [0.032, 0.036], [0.042, 0.048]];
      stops = [[leg.fam + 'UpLeg', 0.0], [leg.fam + 'Leg', 0.36], [leg.fam + 'Hock', 0.68], [leg.fam + 'Foot', 0.92]];
    }
    const cum = [0];
    for (let i = 1; i < pts.length; i++) cum.push(cum[i - 1] + len(sub(pts[i], pts[i - 1])));
    const totalLen = cum[cum.length - 1];
    const fr = strokeFramesSimple(pts, [0, 0, 1]);
    const rings = pts.map((c, i) => ({
      pts: ellipseRing(c, fr[i].u, fr[i].v, rad[i][0], rad[i][1], 8),
      w: blendAlong(cum[i] / totalLen, stops)
    }));
    const legColor = (c, i, ) => (i >= 2 ? P.stocking : P.coat);
    B.loft(rings, {
      color: legColor,
      capStart: { color: P.coat, weight: rings[0].w },
      capEnd: { color: P.hoof, weight: wAt(leg.fam + 'Foot') }
    });
    B.ellipsoid([leg.hoof[0], 0.025, leg.hoof[2]], 0.045, 0.03, 0.052, 8, 4, P.hoof, wAt(leg.fam + 'Foot'));
  }

  // udder (small)
  B.ellipsoid([0, 0.555, -0.48], 0.06, 0.045, 0.075, 8, 5, P.udder, wAt('Hips'));

  // tail: short, raised
  const tailPts = [[0, 0.90, -0.56], [0, 0.94, -0.62], [0, 1.00, -0.68], [0, 1.05, -0.70]];
  const tailFr = strokeFramesSimple(tailPts, [1, 0, 0]);
  const tailRings = tailPts.map((c, i) => ({
    pts: ellipseRing(c, tailFr[i].u, tailFr[i].v, [0.036, 0.032, 0.026, 0.006][i], [0.036, 0.03, 0.024, 0.005][i], 6),
    w: blendAlong(i / 3, [['Tail', 0.0], ['TailTip', 0.6]])
  }));
  B.loft(tailRings, {
    color: () => P.coat,
    capStart: { color: P.coat, weight: wAt('Tail') },
    capEnd: { color: P.coat, weight: wAt('TailTip') }
  });

  return { builder: B, bones };
}

// ---------------------------------------------------------------------------
// Sheep
// ---------------------------------------------------------------------------

const SHEEP_BONES = [
  ['Hips', null, [0, 0.64, -0.40]],
  ['Spine', 'Hips', [0, 0.70, -0.10]],
  ['Chest', 'Spine', [0, 0.64, 0.18]],
  ['Neck', 'Chest', [0, 0.66, 0.32]],
  ['Head', 'Neck', [0, 0.68, 0.50]],
  ['Jaw', 'Head', [0, 0.55, 0.58]],
  ['LeftEar', 'Head', [0.12, 0.61, 0.57]],
  ['RightEar', 'Head', [-0.12, 0.61, 0.57]],
  ['Tail', 'Hips', [0, 0.80, -0.66]],
  ['TailTip', 'Tail', [0, 0.73, -0.72]],
  ['LeftFrontUpLeg', 'Chest', [0.16, 0.62, 0.18]],
  ['LeftFrontElbow', 'LeftFrontUpLeg', [0.16, 0.41, 0.20]],
  ['LeftFrontLeg', 'LeftFrontElbow', [0.16, 0.24, 0.19]],
  ['LeftFrontFoot', 'LeftFrontLeg', [0.162, 0.06, 0.21]],
  ['RightFrontUpLeg', 'Chest', [-0.16, 0.62, 0.18]],
  ['RightFrontElbow', 'RightFrontUpLeg', [-0.16, 0.41, 0.20]],
  ['RightFrontLeg', 'RightFrontElbow', [-0.16, 0.24, 0.19]],
  ['RightFrontFoot', 'RightFrontLeg', [-0.162, 0.06, 0.21]],
  ['LeftHindUpLeg', 'Hips', [0.158, 0.62, -0.42]],
  ['LeftHindLeg', 'LeftHindUpLeg', [0.16, 0.42, -0.42]],
  ['LeftHindHock', 'LeftHindLeg', [0.158, 0.22, -0.47]],
  ['LeftHindFoot', 'LeftHindHock', [0.158, 0.058, -0.45]],
  ['RightHindUpLeg', 'Hips', [-0.158, 0.62, -0.42]],
  ['RightHindLeg', 'RightHindUpLeg', [-0.16, 0.42, -0.42]],
  ['RightHindHock', 'RightHindLeg', [-0.158, 0.22, -0.47]],
  ['RightHindFoot', 'RightHindHock', [-0.158, 0.058, -0.45]],
];

const SHEEP_PAL = {
  coat: '#FCF7EC', face: '#4B382C', hoof: '#352A21', eye: '#15110D',
  inner: '#A88B76', ear: '#5A4434'
};

function buildSheep() {
  const B = new AnimalBuilder(BONE_NAMES);
  const P = SHEEP_PAL;
  const bones = SHEEP_BONES.map(([name, parent, world]) => ({ name, parent, world }));
  const wAt = (name) => ({ [name]: 1 });

  // Fluffy body: plump ellipsoid with soft lumps (wool tufts), slightly longer
  // than tall, belly reaching down near the legs.
  const woolWools = (p) => blendAlong(p[2], [['Hips', -0.42], ['Spine', -0.10], ['Chest', 0.18]]);
  {
    const lumps = [];
    // deterministic pseudo-random tufts distributed over the ellipsoid; small
    // amplitude so the wool reads as soft bumps rather than spikes
    let seed = 7;
    const rand = () => { seed = (seed * 16807) % 2147483647; return seed / 2147483647; };
    for (let i = 0; i < 36; i++) {
      const lon = rand() * TAU;
      const lat = (rand() - 0.5) * Math.PI * 0.8;
      lumps.push({ lon, lat, r: 0.22 + rand() * 0.16 });
    }
    const center = [0, 0.64, -0.06];
    const rx = 0.34, ry = 0.30, rz = 0.56;
    const deform = (p, j, k, lat, lon) => {
      let bump = 0;
      for (const L of lumps) {
        const dl = Math.acos(clamp(Math.sin(lat) * Math.sin(L.lat) + Math.cos(lat) * Math.cos(L.lat) * Math.cos(lon - L.lon), -1, 1));
        if (dl < L.r) {
          const x = 1 - dl / L.r;
          bump += x * x * (3 - 2 * x) * 0.034;
        }
      }
      const n = norm(sub(p, center));
      let q = add(p, mul(n, bump));
      // round the bottom a little so it doesn't intersect legs badly
      if (q[1] < 0.40) q[1] = 0.40 + (q[1] - 0.40) * 0.82;
      return q;
    };
    B.ellipsoid(center, rx, ry, rz, 16, 10, P.coat, woolWools, { deform });
  }

  // woolly neck ruff + head
  const neckPts = [[0, 0.66, 0.42], [0, 0.68, 0.48], [0, 0.69, 0.54]];
  const neckFr = strokeFramesSimple(neckPts, [0, 0, 1]);
  const neckRings = neckPts.map((c, i) => ({
    pts: ellipseRing(c, neckFr[i].u, neckFr[i].v, [0.17, 0.15, 0.13][i], [0.17, 0.15, 0.13][i], 10),
    w: blendAlong(i / 2, [['Chest', 0.0], ['Neck', 0.5], ['Head', 0.7]])
  }));
  B.loft(neckRings, {
    color: () => P.coat,
    capStart: { color: P.coat, weight: wAt('Chest') },
    capEnd: { color: P.coat, weight: wAt('Head') }
  });
  // skull: small dark face
  const headW = wAt('Head');
  B.ellipsoid([0, 0.68, 0.56], 0.105, 0.12, 0.125, 10, 6, P.face, headW);
  // wool tuft on top of the head
  B.ellipsoid([0, 0.79, 0.54], 0.10, 0.07, 0.10, 10, 5, P.coat, headW);
  // muzzle
  const muzzPts = [[0, 0.65, 0.64], [0, 0.62, 0.71], [0, 0.60, 0.77]];
  const muzzFr = strokeFramesSimple(muzzPts, [0, 1, 0]);
  const muzzRings = muzzPts.map((c, i) => ({
    pts: ellipseRing(c, muzzFr[i].u, muzzFr[i].v, [0.075, 0.058, 0.045][i], [0.07, 0.052, 0.04][i], 10),
    w: blendAlong(i / 2, [['Head', 0.0], ['Jaw', 1.0]])
  }));
  B.loft(muzzRings, {
    color: () => P.face,
    capStart: { color: P.face, weight: headW },
    capEnd: { color: '#3A2B21', weight: wAt('Jaw') }
  });
  for (const sx of [1, -1]) {
    B.ellipsoid([sx * 0.095, 0.72, 0.60], 0.02, 0.022, 0.02, 6, 4, P.eye, headW);
  }
  // ears: floppy, sticking out and down
  for (const sx of [1, -1]) {
    const root = [sx * 0.09, 0.67, 0.59];
    const tip = [sx * 0.33, 0.55, 0.51];
    const midp = lerp3(root, tip, 0.5);
    midp[1] += 0.035;
    const pts = [root, midp, tip];
    const fr = strokeFramesSimple(pts, [0, 0, 1]);
    const rings = pts.map((c, i) => ({
      pts: ellipseRing(c, fr[i].u, fr[i].v, [0.03, 0.075, 0.008][i], [0.014, 0.028, 0.006][i], 8),
      w: blendAlong(i / 2, [['Head', 0.0], [sx > 0 ? 'LeftEar' : 'RightEar', 1.0]])
    }));
    B.loft(rings, {
      color: () => P.ear,
      capStart: { color: P.ear, weight: headW },
      capEnd: { color: P.inner, weight: wAt(sx > 0 ? 'LeftEar' : 'RightEar') }
    });
  }

  // legs: sturdy dark legs emerging from the wool
  const legDefs = [
    { fam: 'LeftFront', hip: [0.16, 0.60, 0.18], elbow: [0.16, 0.41, 0.20], knee: [0.16, 0.24, 0.19], fet: [0.162, 0.06, 0.21], hoof: [0.162, 0.0, 0.22], front: true },
    { fam: 'RightFront', hip: [-0.16, 0.60, 0.18], elbow: [-0.16, 0.41, 0.20], knee: [-0.16, 0.24, 0.19], fet: [-0.162, 0.06, 0.21], hoof: [-0.162, 0.0, 0.22], front: true },
    { fam: 'LeftHind', hip: [0.158, 0.60, -0.42], thigh: [0.16, 0.45, -0.43], hock: [0.158, 0.22, -0.47], fet: [0.158, 0.058, -0.45], hoof: [0.158, 0.0, -0.42], front: false },
    { fam: 'RightHind', hip: [-0.158, 0.60, -0.42], thigh: [-0.16, 0.45, -0.43], hock: [-0.158, 0.22, -0.47], fet: [-0.158, 0.058, -0.45], hoof: [-0.158, 0.0, -0.42], front: false },
  ];
  for (const leg of legDefs) {
    let pts;
    let rad;
    let stops;
    if (leg.front) {
      pts = [[leg.hip[0], 0.70, leg.hip[2]], leg.hip, leg.elbow, leg.knee, leg.fet, leg.hoof];
      rad = [[0.105, 0.115], [0.095, 0.105], [0.058, 0.064], [0.045, 0.05], [0.038, 0.042], [0.048, 0.055]];
      stops = [[leg.fam + 'UpLeg', 0.0], [leg.fam + 'Elbow', 0.36], [leg.fam + 'Leg', 0.68], [leg.fam + 'Foot', 0.93]];
    } else {
      pts = [[leg.hip[0], 0.70, leg.hip[2]], leg.hip, leg.thigh, leg.hock, leg.fet, leg.hoof];
      rad = [[0.11, 0.12], [0.10, 0.11], [0.066, 0.07], [0.042, 0.046], [0.036, 0.04], [0.046, 0.052]];
      stops = [[leg.fam + 'UpLeg', 0.0], [leg.fam + 'Leg', 0.38], [leg.fam + 'Hock', 0.70], [leg.fam + 'Foot', 0.93]];
    }
    const cum = [0];
    for (let i = 1; i < pts.length; i++) cum.push(cum[i - 1] + len(sub(pts[i], pts[i - 1])));
    const totalLen = cum[cum.length - 1];
    const fr = strokeFramesSimple(pts, [0, 0, 1]);
    const rings = pts.map((c, i) => ({
      pts: ellipseRing(c, fr[i].u, fr[i].v, rad[i][0], rad[i][1], 8),
      w: blendAlong(cum[i] / totalLen, stops)
    }));
    // upper leg near the body is wool, lower leg dark face colour
    const legColor = (c, i) => (i >= 2 ? P.face : P.coat);
    B.loft(rings, {
      color: legColor,
      capStart: { color: P.coat, weight: rings[0].w },
      capEnd: { color: P.hoof, weight: wAt(leg.fam + 'Foot') }
    });
    B.ellipsoid([leg.hoof[0], 0.025, leg.hoof[2]], 0.05, 0.028, 0.055, 8, 4, P.hoof, wAt(leg.fam + 'Foot'));
  }

  // short woolly tail
  const tailPts = [[0, 0.84, -0.60], [0, 0.81, -0.66], [0, 0.76, -0.70], [0, 0.72, -0.715]];
  const tailFr = strokeFramesSimple(tailPts, [1, 0, 0]);
  const tailRings = tailPts.map((c, i) => ({
    pts: ellipseRing(c, tailFr[i].u, tailFr[i].v, [0.055, 0.065, 0.055, 0.018][i], [0.055, 0.06, 0.05, 0.014][i], 8),
    w: blendAlong(i / 3, [['Tail', 0.0], ['TailTip', 0.6]])
  }));
  B.loft(tailRings, {
    color: () => P.coat,
    capStart: { color: P.coat, weight: wAt('Tail') },
    capEnd: { color: P.coat, weight: wAt('TailTip') }
  });

  return { builder: B, bones };
}

// ---------------------------------------------------------------------------
// Shared helpers
// ---------------------------------------------------------------------------

// Local frame walk used for limb / neck tubes: same as strokeFrames but
// without the import cycle (kept here so the geometry can choose its own up).
function strokeFramesSimple(pts, up) {
  const out = [];
  for (let i = 0; i < pts.length; i++) {
    let t;
    if (i === 0) t = sub(pts[1], pts[0]);
    else if (i === pts.length - 1) t = sub(pts[i], pts[i - 1]);
    else t = add(norm(sub(pts[i], pts[i - 1])), norm(sub(pts[i + 1], pts[i])));
    out.push(frameFromDir(t, up));
  }
  return out;
}

// ---------------------------------------------------------------------------
// Main
// ---------------------------------------------------------------------------

const SPECS = {
  'cow': { build: buildCow, name: 'animal-cow' },
  'farm-goat': { build: buildGoat, name: 'animal-goat' },
  'sheep': { build: buildSheep, name: 'animal-sheep' },
};

fs.mkdirSync(OUT, { recursive: true });
for (const [part, spec] of Object.entries(SPECS)) {
  const { builder, bones } = spec.build();
  const result = writeAnimalGlb(path.join(OUT, `${part}.glb`), {
    name: spec.name, builder, bones
  });
  // bounding box for the size assertion
  const P = builder.pos;
  const mn = [Infinity, Infinity, Infinity];
  const mx = [-Infinity, -Infinity, -Infinity];
  for (let i = 0; i < P.length; i += 3) {
    for (let c = 0; c < 3; c++) {
      mn[c] = Math.min(mn[c], P[i + c]);
      mx[c] = Math.max(mx[c], P[i + c]);
    }
  }
  const size = mx.map((v, i) => (v - mn[i]).toFixed(2)).join(' x ');
  console.log(`OK ${part.padEnd(10)} verts ${String(result.vertices).padStart(5)} tris ${String(result.triangles).padStart(5)} `
    + `size ${size} min y ${mn[1].toFixed(3)} bytes ${result.bytes}`);
}
