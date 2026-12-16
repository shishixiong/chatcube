// Cozy Farm animal behaviour: a small, pure state machine + pose evaluator
// for the three pasture animals (cow, farm-goat, sheep).
//
// The scene owns the three.js objects; this file owns decisions and numbers:
//   createHerd(layout, opts)  -> build agents + navigation grids per pasture
//   update(herd, dt, ctx)     -> move agents, switch states by species habits
//   poseOf(agent, t)          -> bone rotations + root bob for the frame
//
// Why a pure module: the behaviours need to be testable without WebGL, and
// the bone math is sign-sensitive (which way a leg swings, which way the neck
// pitches), so it is pinned by node tests rather than eyeballed in the browser.
//
// Habits modelled from real farm animal behaviour:
//   cow    slow grazer: long head-down sweeps with chewing, occasional slow
//          walk, tail swish, long looks at the surroundings, drinks at trough
//   goat   active browser: short grazing, head-up browsing (nibbling leaves /
//          trough), fast bouncy walks, little hops, flicks its ears a lot
//   sheep  flock grazer: grazes with head low, walks together as a flock
//          (target biased to the flock centre), startles and looks up quickly
//
// Context triggers (the "different situations"):
//   - selectedPart (the word the child tapped): the nearest agent of that
//     species stops, turns its head towards the camera and stays alert a moment
//   - camera close (< 9 m): animals are more alert (look/startle bias)
//   - water trough / feed (hay, feed sack) inside the pasture: they walk over
//     to drink / eat
(function (global) {
  'use strict';

  var TWO_PI = Math.PI * 2;
  var CELL = 0.25;
  var MARGIN = 0.42;

  // Species profiles. Times in seconds, speeds in m/s, angles in radians.
  var SPECIES = {
    'cow': {
      walkSpeed: 0.40, gaitRate: 2.4, stride: 0.15,
      graze: [5.5, 11], walk: [3.5, 6.5], look: [2.6, 4.6], idle: [2.5, 5],
      weights: { graze: 46, walk: 24, look: 18, idle: 12 },
      alertWeights: { graze: 26, walk: 18, look: 44, idle: 12 },
      grazeNeck: 0.95, grazeHead: 0.36,
      drinkChance: 0.35, feedChance: 0.3,
      flock: 0,
      tailRate: 1.3, earRate: 0.9
    },
    'farm-goat': {
      walkSpeed: 0.62, gaitRate: 3.4, stride: 0.10,
      graze: [2.4, 5], walk: [1.8, 3.4], look: [1.4, 2.6], idle: [1.2, 2.2],
      browse: [2.2, 4.2], hop: [0.62, 0.62],
      weights: { graze: 24, browse: 30, walk: 26, look: 6, idle: 6, hop: 12 },
      alertWeights: { graze: 14, browse: 22, walk: 18, look: 32, idle: 6, hop: 12 },
      grazeNeck: 0.82, grazeHead: 0.32,
      browseNeck: -0.5, browseHead: -0.22,
      drinkChance: 0.3, feedChance: 0.35,
      flock: 0,
      tailRate: 2.6, earRate: 2.2
    },
    'sheep': {
      walkSpeed: 0.46, gaitRate: 2.8, stride: 0.11,
      graze: [4, 8], walk: [1.6, 3.6], look: [1.0, 2.2], idle: [1.5, 3],
      weights: { graze: 48, walk: 26, look: 16, idle: 10 },
      alertWeights: { graze: 22, walk: 18, look: 48, idle: 12 },
      grazeNeck: 0.86, grazeHead: 0.30,
      drinkChance: 0.25, feedChance: 0.25,
      flock: 3.4,
      tailRate: 3.2, earRate: 1.8
    }
  };

  var ANIMAL_PARTS = ['cow', 'farm-goat', 'sheep'];

  function rngFrom(seed) {
    var a = (seed >>> 0) || 1;
    return function () {
      a = (a + 0x6d2b79f5) >>> 0;
      var t = a;
      t = Math.imul(t ^ (t >>> 15), t | 1);
      t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  }

  function clamp(v, a, b) { return Math.max(a, Math.min(b, v)); }
  function lerp(a, b, t) { return a + (b - a) * t; }
  function smooth(t) { var u = clamp(t, 0, 1); return u * u * (3 - 2 * u); }
  function angleDelta(from, to) {
    var d = to - from;
    while (d > Math.PI) d -= TWO_PI;
    while (d < -Math.PI) d += TWO_PI;
    return d;
  }

  // ---------------- navigation grid ----------------

  function makeGrid(box, obstacles) {
    var cols = Math.max(1, Math.round((box.x1 - box.x0) / CELL));
    var rows = Math.max(1, Math.round((box.z1 - box.z0) / CELL));
    var free = new Uint8Array(cols * rows);
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        var x = box.x0 + (c + 0.5) * CELL;
        var z = box.z0 + (r + 0.5) * CELL;
        var ok = true;
        for (var i = 0; i < obstacles.length; i++) {
          var o = obstacles[i];
          if (x > o.x0 - MARGIN && x < o.x1 + MARGIN && z > o.z0 - MARGIN && z < o.z1 + MARGIN) {
            ok = false;
            break;
          }
        }
        free[r * cols + c] = ok ? 1 : 0;
      }
    }
    return { x0: box.x0, z0: box.z0, cols: cols, rows: rows, free: free };
  }

  function cellOf(grid, x, z) {
    var c = clamp(Math.floor((x - grid.x0) / CELL), 0, grid.cols - 1);
    var r = clamp(Math.floor((z - grid.z0) / CELL), 0, grid.rows - 1);
    return r * grid.cols + c;
  }

  function cellCenter(grid, idx) {
    var c = idx % grid.cols;
    var r = Math.floor(idx / grid.cols);
    return { x: grid.x0 + (c + 0.5) * CELL, z: grid.z0 + (r + 0.5) * CELL };
  }

  function nearestFree(grid, x, z) {
    var start = cellOf(grid, x, z);
    if (grid.free[start]) return start;
    var sc = start % grid.cols, sr = Math.floor(start / grid.cols);
    for (var rad = 1; rad < 40; rad++) {
      var best = -1;
      var bestD = Infinity;
      for (var dr = -rad; dr <= rad; dr++) {
        for (var dc = -rad; dc <= rad; dc++) {
          if (Math.abs(dr) !== rad && Math.abs(dc) !== rad) continue;
          var r = sr + dr, c = sc + dc;
          if (r < 0 || c < 0 || r >= grid.rows || c >= grid.cols) continue;
          var idx = r * grid.cols + c;
          if (!grid.free[idx]) continue;
          var d = dr * dr + dc * dc;
          if (d < bestD) { bestD = d; best = idx; }
        }
      }
      if (best >= 0) return best;
    }
    return -1;
  }

  // BFS shortest path over free cells; returns world waypoints or null.
  function findPath(grid, fromX, fromZ, toX, toZ) {
    var a = nearestFree(grid, fromX, fromZ);
    var b = nearestFree(grid, toX, toZ);
    if (a < 0 || b < 0) return null;
    if (a === b) return [{ x: toX, z: toZ }];
    var prev = new Int32Array(grid.cols * grid.rows).fill(-1);
    var queue = new Int32Array(grid.cols * grid.rows);
    var qh = 0, qt = 0;
    queue[qt++] = a;
    prev[a] = a;
    var cols = grid.cols;
    var dirs = [1, -1, cols, -cols];
    while (qh < qt) {
      var cur = queue[qh++];
      if (cur === b) break;
      for (var k = 0; k < 4; k++) {
        var n = cur + dirs[k];
        if (n < 0 || n >= grid.free.length) continue;
        if (k < 2 && Math.floor(n / cols) !== Math.floor(cur / cols)) continue;
        if (prev[n] !== -1 || !grid.free[n]) continue;
        prev[n] = cur;
        queue[qt++] = n;
      }
    }
    if (prev[b] === -1) return null;
    var cells = [];
    for (var c = b; ; c = prev[c]) {
      cells.push(c);
      if (c === a) break;
    }
    cells.reverse();
    var out = [];
    for (var i = 1; i < cells.length; i++) {
      var p = cellCenter(grid, cells[i]);
      out.push({ x: p.x, z: p.z });
    }
    if (out.length) {
      // snap the final waypoint to the requested spot when it is close enough
      var last = out[out.length - 1];
      if (Math.hypot(last.x - toX, last.z - toZ) < 0.6) {
        last.x = toX; last.z = toZ;
      }
    }
    return out;
  }

  // ---------------- herd ----------------

  var PASTURE_COUNT = 0;

  /**
   * opts:
   *   pastures: [{ x0, x1, z0, z1 }]  walkable boxes (already inset from fences)
   *   obstacles: [{ x0, x1, z0, z1, kind }] world-space AABBs inside pastures
   *   seed: number
   */
  function createHerd(layout, opts) {
    opts = opts || {};
    var pastures = opts.pastures || [];
    var obstacles = opts.obstacles || [];
    var rng = rngFrom(opts.seed || 1234567);
    var grids = [];
    var spots = [];
    for (var p = 0; p < pastures.length; p++) {
      var box = pastures[p];
      var inside = [];
      var trough = null;
      var feed = [];
      for (var i = 0; i < obstacles.length; i++) {
        var o = obstacles[i];
        var cx = (o.x0 + o.x1) / 2, cz = (o.z0 + o.z1) / 2;
        if (cx < box.x0 - 1 || cx > box.x1 + 1 || cz < box.z0 - 1 || cz > box.z1 + 1) continue;
        inside.push(o);
        if (o.kind === 'water-trough') trough = { x: cx, z: cz, box: o };
        if (o.kind === 'hay-bale' || o.kind === 'feed-sack') feed.push({ x: cx, z: cz, box: o });
      }
      var grid = makeGrid(box, inside);
      grids.push(grid);
      var spot = { trough: null, feed: [] };
      if (trough) {
        // stand on the nearest free cell just outside the trough
        spot.trough = approachSpot(grid, box, trough.x, trough.z, MARGIN + 0.55);
      }
      for (var f = 0; f < feed.length; f++) {
        var s = approachSpot(grid, box, feed[f].x, feed[f].z, MARGIN + 0.5);
        if (s) spot.feed.push(s);
      }
      spots.push(spot);
    }

    function pastureOf(x, z) {
      for (var k = 0; k < pastures.length; k++) {
        var b = pastures[k];
        if (x >= b.x0 - 0.8 && x <= b.x1 + 0.8 && z >= b.z0 - 0.8 && z <= b.z1 + 0.8) return k;
      }
      return -1;
    }

    var agents = [];
    for (var li = 0; li < layout.length; li++) {
      var pl = layout[li];
      if (ANIMAL_PARTS.indexOf(pl.p) < 0) continue;
      var pi = pastureOf(pl.x, pl.z);
      if (pi < 0) continue; // animal outside any pasture: leave static
      var mirrored = Math.abs(pl.rx || 0) > 90 && Math.abs(pl.rz || 0) > 90;
      var yaw = ((pl.ry || 0) * Math.PI / 180) + (mirrored ? Math.PI : 0);
      var sp = SPECIES[pl.p];
      var gridFor = grids[pi];
      var start = nearestFree(gridFor, pl.x, pl.z);
      var startPos = start >= 0 ? cellCenter(gridFor, start) : { x: pl.x, z: pl.z };
      agents.push({
        index: agents.length,
        part: pl.p,
        species: sp,
        pasture: pi,
        homeX: startPos.x, homeZ: startPos.z,
        x: startPos.x, z: startPos.z,
        yaw: yaw,
        baseY: pl.y || 0,
        scale: pl.s || 1,
        state: 'graze',
        stateAge: 0,
        duration: randRange(rng, sp.graze),
        target: null,
        path: null,
        pathIndex: 0,
        phase: rng() * TWO_PI,
        seedPhase: rng() * TWO_PI,
        seedFlick: rng() * TWO_PI,
        moving: false,
        speed: 0,
        reactSeq: -1,
        pendingMotivation: null,
        bobY: 0
      });
    }
    var herd = {
      agents: agents,
      grids: grids,
      spots: spots,
      rng: rng,
      selectionSeq: 0,
      lastSelected: null,
      time: 0
    };
    // start each agent with a settled graze/look state
    for (var a = 0; a < agents.length; a++) chooseState(herd, agents[a], null);
    return herd;
  }

  function approachSpot(grid, box, cx, cz, dist) {
    var best = null;
    var bestScore = Infinity;
    for (var r = 0; r < grid.rows; r++) {
      for (var c = 0; c < grid.cols; c++) {
        var idx = r * grid.cols + c;
        if (!grid.free[idx]) continue;
        var p = cellCenter(grid, idx);
        var d = Math.hypot(p.x - cx, p.z - cz);
        if (d < dist) continue;
        var score = Math.abs(d - dist) + 0.01 * Math.hypot(p.x - box.x0 - (box.x1 - box.x0) / 2, p.z - box.z0 - (box.z1 - box.z0) / 2);
        if (score < bestScore) { bestScore = score; best = p; }
      }
    }
    return best;
  }

  function randRange(rng, pair) {
    return pair[0] + (pair[1] - pair[0]) * rng();
  }

  function pickWeighted(rng, weights) {
    var total = 0, k;
    for (k in weights) total += weights[k];
    var r = rng() * total;
    for (k in weights) {
      r -= weights[k];
      if (r <= 0) return k;
    }
    return 'graze';
  }

  function sampleTarget(herd, agent, minDist, maxDist) {
    var grid = herd.grids[agent.pasture];
    for (var tryN = 0; tryN < 16; tryN++) {
      var r = Math.floor(herd.rng() * grid.rows);
      var c = Math.floor(herd.rng() * grid.cols);
      var idx = r * grid.cols + c;
      if (!grid.free[idx]) continue;
      var p = cellCenter(grid, idx);
      var d = Math.hypot(p.x - agent.x, p.z - agent.z);
      if (d < minDist || d > maxDist) continue;
      var path = findPath(grid, agent.x, agent.z, p.x, p.z);
      if (path && path.length) return { path: path, target: p };
    }
    return null;
  }

  // Sheep flocking: aim near the centre of the same-pasture sheep, offset a
  // little so they don't pile up, and fall back to a normal wander.
  function flockTarget(herd, agent, maxDist) {
    var cx = 0, cz = 0, n = 0;
    for (var i = 0; i < herd.agents.length; i++) {
      var o = herd.agents[i];
      if (o === agent || o.part !== agent.part || o.pasture !== agent.pasture) continue;
      cx += o.x; cz += o.z; n++;
    }
    if (!n) return null;
    cx /= n; cz /= n;
    var grid = herd.grids[agent.pasture];
    for (var tryN = 0; tryN < 10; tryN++) {
      var ang = herd.rng() * TWO_PI;
      var rad = 1.0 + herd.rng() * 1.8;
      var tx = cx + Math.cos(ang) * rad;
      var tz = cz + Math.sin(ang) * rad;
      var idx = cellOf(grid, tx, tz);
      if (!grid.free[idx]) continue;
      var p = cellCenter(grid, idx);
      if (Math.hypot(p.x - agent.x, p.z - agent.z) > maxDist) continue;
      if (Math.hypot(p.x - agent.x, p.z - agent.z) < 0.6) continue;
      var path = findPath(grid, agent.x, agent.z, p.x, p.z);
      if (path && path.length) return { path: path, target: p };
    }
    return null;
  }

  function startWalk(herd, agent, target, path) {
    agent.path = path;
    agent.pathIndex = 0;
    agent.target = target;
    agent.moving = true;
  }

  function nearestAgent(herd, part, camera) {
    var best = null, bestD = Infinity;
    for (var i = 0; i < herd.agents.length; i++) {
      var a = herd.agents[i];
      if (part && a.part !== part) continue;
      var d = Math.hypot(a.x - camera.x, a.z - camera.z);
      if (d < bestD) { bestD = d; best = a; }
    }
    return best;
  }

  // Choose the next state for an agent. Context influences the weights:
  // alert mode when the camera is close, motivation from the previous state
  // (walking towards the trough/feed). Returns nothing; mutates agent.
  function chooseState(herd, agent, ctx) {
    var sp = agent.species;
    agent.pendingHopDir = null;
    var rng = herd.rng;
    // use pendingMotivation if a walk just finished there
    var motivate = agent.pendingMotivation;
    agent.pendingMotivation = null;
    if (motivate === 'drink' || motivate === 'eat') {
      agent.state = motivate;
      agent.stateAge = 0;
      agent.duration = motivate === 'drink' ? randRange(rng, [3, 5]) : randRange(rng, [4, 6]);
      agent.moving = false;
      return;
    }
    var close = false;
    if (ctx && ctx.camera) {
      close = Math.hypot(agent.x - ctx.camera.x, agent.z - ctx.camera.z) < 9;
    }
    var weights = close ? sp.alertWeights : sp.weights;
    var state = pickWeighted(rng, weights);
    if (state === 'hop' && sp.hop == null) state = 'walk';

    if (state === 'walk' || state === 'hop') {
      var spot = herd.spots[agent.pasture];
      var trySpecial = rng();
      if (trySpecial < sp.drinkChance && spot && spot.trough) {
        var pathT = findPath(herd.grids[agent.pasture], agent.x, agent.z, spot.trough.x, spot.trough.z);
        if (pathT && pathT.length) {
          agent.state = 'walk';
          agent.pendingMotivation = 'drink';
          agent.stateAge = 0;
          agent.duration = randRange(rng, [6, 10]);
          startWalk(herd, agent, spot.trough, pathT);
          return;
        }
      }
      trySpecial = rng();
      if (trySpecial < sp.feedChance && spot && spot.feed.length) {
        var f = spot.feed[Math.floor(rng() * spot.feed.length)];
        var pathF = findPath(herd.grids[agent.pasture], agent.x, agent.z, f.x, f.z);
        if (pathF && pathF.length) {
          agent.state = 'walk';
          agent.pendingMotivation = 'eat';
          agent.stateAge = 0;
          agent.duration = randRange(rng, [6, 10]);
          startWalk(herd, agent, f, pathF);
          return;
        }
      }
      var found = sp.flock > 0 ? flockTarget(herd, agent, sp.flock) : null;
      if (!found) found = sampleTarget(herd, agent, 1.0, 3.2);
      if (found) {
        agent.state = state;
        agent.stateAge = 0;
        agent.duration = state === 'hop' ? sp.hop[0] : randRange(rng, sp.walk);
        if (state === 'hop') {
          // hop is in place with a small forward nudge
          agent.moving = false;
          agent.yaw += (rng() - 0.5) * 0.8;
        } else {
          startWalk(herd, agent, found.target, found.path);
        }
        return;
      }
      state = 'graze';
    }
    agent.state = state;
    agent.stateAge = 0;
    agent.moving = false;
    agent.path = null;
    if (state === 'graze') agent.duration = randRange(rng, sp.graze);
    else if (state === 'browse') agent.duration = randRange(rng, sp.browse || sp.graze);
    else if (state === 'look') agent.duration = randRange(rng, sp.look);
    else agent.duration = randRange(rng, sp.idle);
  }

  /**
   * Advance the herd. ctx = { camera: {x,y,z}, selectedPart: string|null }.
   */
  function update(herd, dt, ctx) {
    if (dt <= 0) return;
    dt = Math.min(dt, 0.1);
    herd.time += dt;
    ctx = ctx || {};

    // A new selection triggers a reaction in the nearest agent of that part.
    if (ctx.selectedPart && ctx.selectedPart !== herd.lastSelected) {
      herd.selectionSeq += 1;
      var target = nearestAgent(herd, ctx.selectedPart, ctx.camera || { x: 0, z: 0 });
      if (target && target.reactSeq !== herd.selectionSeq) {
        target.reactSeq = herd.selectionSeq;
        target.state = 'react';
        target.stateAge = 0;
        target.duration = 2.6;
        target.moving = false;
        target.path = null;
        target.pendingMotivation = null;
      }
    }
    herd.lastSelected = ctx.selectedPart || null;

    for (var i = 0; i < herd.agents.length; i++) {
      var a = herd.agents[i];
      a.stateAge += dt;

      if (a.state === 'react') {
        // face the camera while reacting
        if (ctx.camera) {
          var wantYaw = Math.atan2(ctx.camera.x - a.x, ctx.camera.z - a.z);
          var dy = angleDelta(a.yaw, wantYaw);
          a.yaw += clamp(dy, -2.5 * dt, 2.5 * dt);
        }
        if (a.stateAge >= a.duration) chooseState(herd, a, ctx);
        continue;
      }

      if (a.state === 'hop' && a.pendingHopDir == null) {
        // pick a short hop direction once, only onto free cells; the hop is a
        // little forward bounce in the facing direction
        var hg = herd.grids[a.pasture];
        for (var attempt = 0; attempt < 6; attempt++) {
          var yaw = a.yaw + (attempt ? (herd.rng() - 0.5) * 1.6 : 0);
          var tx = a.x + Math.sin(yaw) * 0.42;
          var tz = a.z + Math.cos(yaw) * 0.42;
          if (hg.free[cellOf(hg, tx, tz)]) { a.pendingHopDir = yaw; break; }
        }
        if (a.pendingHopDir == null) { a.state = 'idle'; a.stateAge = 0; a.duration = 1.2; continue; }
      }
      if (a.state === 'hop') {
        var hd = (0.42 / a.duration) * dt;
        a.x += Math.sin(a.pendingHopDir) * hd;
        a.z += Math.cos(a.pendingHopDir) * hd;
        // hold the hop pose; no nav move this frame
      } else if (a.moving && a.path && a.pathIndex < a.path.length) {
        var wp = a.path[a.pathIndex];
        var dx = wp.x - a.x, dz = wp.z - a.z;
        var dist = Math.hypot(dx, dz);
        var speed = a.species.walkSpeed * (a.state === 'walk' ? 1 : 0.85);
        if (dist < 0.06) {
          a.pathIndex++;
          if (a.pathIndex >= a.path.length) {
            a.moving = false;
            a.path = null;
            chooseState(herd, a, ctx);
            a.stateAge = 0;
            continue;
          }
        } else {
          var step = Math.min(dist, speed * dt);
          a.x += (dx / dist) * step;
          a.z += (dz / dist) * step;
          var desired = Math.atan2(dx, dz);
          var delta = angleDelta(a.yaw, desired);
          a.yaw += clamp(delta, -3.2 * dt, 3.2 * dt);
          a.phase += dt * a.species.gaitRate * a.species.stride / 0.12;
          a.speed = speed;
        }
      } else {
        a.speed = 0;
      }

      if (a.stateAge >= a.duration) chooseState(herd, a, ctx);
    }

    // Keep agents apart: simple pairwise push after movement.
    for (var p = 0; p < herd.agents.length; p++) {
      var A = herd.agents[p];
      for (var q = p + 1; q < herd.agents.length; q++) {
        var B = herd.agents[q];
        if (A.pasture !== B.pasture) continue;
        var ddx = B.x - A.x, ddz = B.z - A.z;
        var dd = Math.hypot(ddx, ddz);
        var minD = 0.85;
        if (dd > 1e-4 && dd < minD) {
          var push = (minD - dd) * 0.5;
          // only apply a push when it keeps both animals on free cells,
          // otherwise a crowded animal could be shoved into an obstacle
          var ax = A.x - (ddx / dd) * push, az = A.z - (ddz / dd) * push;
          var bx = B.x + (ddx / dd) * push, bz = B.z + (ddz / dd) * push;
          var ga = herd.grids[A.pasture], gb = herd.grids[B.pasture];
          if (ga.free[cellOf(ga, ax, az)]) { A.x = ax; A.z = az; }
          if (gb.free[cellOf(gb, bx, bz)]) { B.x = bx; B.z = bz; }
        }
      }
    }
  }

  // ---------------- pose ----------------

  /**
   * Bone rotations (radians, XYZ Euler on each bone, relative to bind pose)
   * and a vertical root offset for the current state. All bones default to 0
   * so the pose is sparse: only the bones being animated appear in the map.
   */
  function poseOf(agent, t) {
    var sp = agent.species;
    var bones = {};
    var ph = agent.seedPhase;
    var age = agent.stateAge;

    function set(name, x, y, z) { bones[name] = [x || 0, y || 0, z || 0]; }

    // Always-on layers: tail swish, ear flicks, breathing
    var tailRate = sp.tailRate;
    set('Tail', 0.10 * Math.sin(t * 0.8 + ph), 0, 0.22 * Math.sin(t * tailRate + ph));
    set('TailTip', 0.12 * Math.sin(t * tailRate * 1.3 + ph * 1.7), 0, 0);
    var earRate = sp.earRate;
    var earL = 0.06 * Math.sin(t * earRate + ph * 2.1) + 0.05 * Math.sin(t * earRate * 0.37 + ph);
    var earR = 0.06 * Math.sin(t * earRate * 0.9 + ph * 1.3) + 0.05 * Math.sin(t * earRate * 0.41 + ph * 1.9);
    set('LeftEar', 0, 0, 0.08 + earL);
    set('RightEar', 0, 0, -0.08 - earR);
    set('Spine', 0.012 * Math.sin(t * 1.25 + ph), 0, 0);
    var bobY = 0;

    var state = agent.state;
    var blend = smooth(age / 0.45);

    if (state === 'walk' || state === 'hop') {
      if (state === 'hop') {
        // little bouncy hop: legs fold, root rises and falls once
        var prog = clamp(age / Math.max(0.001, agent.duration), 0, 1);
        var lift = Math.sin(prog * Math.PI);
        bobY = 0.09 * lift;
        var fold = 0.55 * lift;
        set('LeftFrontUpLeg', -0.3 * lift, 0, 0);
        set('RightFrontUpLeg', -0.3 * lift, 0, 0);
        set('LeftFrontLeg', 0.55 * lift, 0, 0);
        set('RightFrontLeg', 0.55 * lift, 0, 0);
        set('LeftHindUpLeg', 0.28 * lift, 0, 0);
        set('RightHindUpLeg', 0.28 * lift, 0, 0);
        set('LeftHindLeg', -0.45 * lift, 0, 0);
        set('RightHindLeg', -0.45 * lift, 0, 0);
        set('Neck', -0.12 * lift, 0, 0);
      } else {
        var stride = sp.stride;
        var s = Math.sin(agent.phase);
        var s2 = Math.sin(agent.phase + 0.5);
        // diagonal gait: LF + RH together, RF + LH anti-phase
        set('LeftFrontUpLeg', -stride * 2.6 * s, 0, 0);
        set('LeftFrontLeg', stride * 1.3 * Math.max(0, s), 0, 0);
        set('RightFrontUpLeg', stride * 2.6 * s, 0, 0);
        set('RightFrontLeg', stride * 1.3 * Math.max(0, -s), 0, 0);
        set('LeftHindUpLeg', stride * 2.6 * s, 0, 0);
        set('LeftHindLeg', -stride * 1.4 * Math.max(0, -s), 0, 0);
        set('LeftHindHock', -stride * 0.6 * s2, 0, 0);
        set('RightHindUpLeg', -stride * 2.6 * s, 0, 0);
        set('RightHindLeg', -stride * 1.4 * Math.max(0, s), 0, 0);
        set('RightHindHock', stride * 0.6 * s2, 0, 0);
        bobY = 0.012 * Math.abs(Math.sin(agent.phase)) * (stride / 0.12);
        // head carriage while walking: gentle nod
        set('Neck', 0.16 + 0.05 * Math.sin(agent.phase * 2 + ph), 0, 0);
        set('Head', -0.06 + 0.03 * Math.sin(agent.phase * 2 + ph), 0, 0);
      }
    } else if (state === 'graze') {
      // head down, slow side sweep, chewing
      var sweep = 0.22 * Math.sin(t * 0.55 + ph);
      set('Neck', sp.grazeNeck + 0.02 * Math.sin(t * 0.9 + ph), sweep * 0.5, 0);
      set('Head', sp.grazeHead + 0.03 * Math.sin(t * 1.1 + ph), sweep, 0);
      set('Jaw', 0.06 + 0.07 * Math.sin(t * 3.6 + ph), 0, 0);
    } else if (state === 'browse') {
      // head up, nibbling: neck extended, jaw working, slight side-to-side
      var s2b = 0.18 * Math.sin(t * 0.8 + ph);
      set('Neck', sp.browseNeck + 0.04 * Math.sin(t * 1.4 + ph), s2b * 0.4, 0);
      set('Head', sp.browseHead + 0.05 * Math.sin(t * 2.2 + ph), s2b, 0);
      set('Jaw', 0.05 + 0.1 * Math.sin(t * 4.4 + ph), 0, 0);
    } else if (state === 'drink') {
      var lap = 0.05 + 0.06 * Math.sin(t * 5.0 + ph);
      set('Neck', 1.02 + 0.05 * Math.sin(t * 1.0 + ph), 0, 0);
      set('Head', 0.34, 0, 0);
      set('Jaw', lap, 0, 0);
    } else if (state === 'eat') {
      set('Neck', sp.grazeNeck * 0.9 + 0.04 * Math.sin(t * 2.4 + ph), 0, 0);
      set('Head', sp.grazeHead + 0.04 * Math.sin(t * 2.8 + ph), 0, 0);
      set('Jaw', 0.06 + 0.09 * Math.sin(t * 4.2 + ph), 0, 0);
    } else if (state === 'look') {
      // head up, scanning around
      var scan = 0.4 * Math.sin(t * 0.9 + ph);
      set('Neck', -0.18 - 0.04 * Math.sin(t * 1.2 + ph), scan * 0.35, 0);
      set('Head', -0.2, scan, 0);
      set('Jaw', 0.03 * Math.sin(t * 2.2 + ph), 0, 0);
    } else if (state === 'react') {
      // alert: head up, turn towards the camera direction stored on agent
      var turn = agent.reactYaw || 0;
      set('Neck', -0.24 + 0.04 * Math.sin(t * 2.0 + ph), clamp(turn, -0.7, 0.7) * 0.35, 0);
      set('Head', -0.28, clamp(turn, -0.9, 0.9) * 0.8, 0);
      set('Jaw', 0.02 * Math.sin(t * 1.5 + ph), 0, 0);
      // ears perk up
      set('LeftEar', 0, 0, 0.38);
      set('RightEar', 0, 0, -0.38);
      // a tiny weight shift
      set('Hips', 0, 0, 0.03 * Math.sin(t * 1.8));
      bobY = 0;
    } else {
      // idle: standing, chewing cud, slow breathing, head mid-height
      set('Neck', 0.02 + 0.03 * Math.sin(t * 1.1 + ph), 0.12 * Math.sin(t * 0.4 + ph), 0);
      set('Head', -0.05 + 0.03 * Math.sin(t * 1.3 + ph), 0.15 * Math.sin(t * 0.45 + ph), 0);
      set('Jaw', 0.05 + 0.08 * Math.sin(t * 3.2 + ph), 0, 0);
    }
    return { bobY: bobY * agent.scale, bones: bones };
  }

  var api = {
    SPECIES: SPECIES,
    ANIMAL_PARTS: ANIMAL_PARTS,
    createHerd: createHerd,
    update: update,
    poseOf: poseOf,
    // exposed for tests
    _grid: makeGrid,
    _findPath: findPath
  };

  if (typeof module !== 'undefined' && module.exports) {
    module.exports = api;
  } else {
    global.CozyFarmAnimals = api;
  }
})(typeof window !== 'undefined' ? window : globalThis);
