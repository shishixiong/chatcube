// Pure helpers for the cozy farm scene (no three.js); testable under node.
// Usage in browser: window.CozyFarmModel.*
(function (global) {
  'use strict';

  // Parts whose own nodes must stay addressable per placement, because the
  // scene animates a sub-node (the windpump's fan wheel). Everything else is
  // instanced. The kit ships animals and the farmer with skins, but their
  // animation tracks were stripped, so they render as static meshes and are
  // instanced like any other part.
  var CLONED_PARTS = ['windpump-tower'];

  // Parts rocked as a whole by the render loop. Instanced parts animate by
  // rewriting their instance matrices, so they stay in the instanced bucket.
  var WOBBLE_PARTS = { 'chicken': 'peck', 'farm-duck': 'peck', 'lantern': 'sway' };

  // Ground tiles carry a resampled low-poly level of detail (see
  // tools/cozy-farm-assets/make_tile_lod.py). They are 284 of the scene's
  // placements and roughly a third of its triangles, almost all of it in
  // bevels and slab walls that cannot be seen from above.
  //
  // A placement switches to the LOD once it is further than `switchOut` from
  // the camera and back to the full model once it is closer than `switchIn`.
  // The gap between the two is hysteresis: without it a tile sitting near the
  // threshold would flicker between levels while the camera eases, and each
  // swap is a visible pop.
  //
  // Mutable on purpose. The host can widen the band for a slow device, and the
  // asset tests flip it to prove the LOD does not change what is drawn.
  var LOD_PARTS = {
    'stone-path-tile': true,
    'tilled-soil-tile': true,
    'dirt-ground-tile': true,
    'plank-walkway-tile': true,
    'grass-ground-tile': true
  };
  var LOD_CONFIG = { switchOut: 34, switchIn: 27 };


  function centerOfPlacement(center, p) {
    var x = center[0] * (p.s || 1);
    var y = center[1] * (p.s || 1);
    var z = center[2] * (p.s || 1);
    var a = Math.cos((p.rx || 0) * Math.PI / 180);
    var b = Math.sin((p.rx || 0) * Math.PI / 180);
    var c = Math.cos((p.ry || 0) * Math.PI / 180);
    var d = Math.sin((p.ry || 0) * Math.PI / 180);
    var e = Math.cos((p.rz || 0) * Math.PI / 180);
    var f = Math.sin((p.rz || 0) * Math.PI / 180);
    // three.js Euler 'XYZ' rotation matrix (column-major te[n]).
    var m00 = c * e, m01 = -c * f, m02 = d;
    var m10 = a * f + b * e * d, m11 = a * e - b * f * d, m12 = -b * c;
    var m20 = b * f - a * e * d, m21 = b * e + a * f * d, m22 = a * c;
    return {
      x: m00 * x + m01 * y + m02 * z + p.x,
      y: m10 * x + m11 * y + m12 * z + p.y,
      z: m20 * x + m21 * y + m22 * z + p.z
    };
  }

  function nearestPoint(points, camera) {
    if (!points || points.length === 0) return null;
    var best = points[0];
    var bestD = Infinity;
    for (var i = 0; i < points.length; i++) {
      var p = points[i];
      var dx = p.x - camera.x, dy = p.y - camera.y, dz = p.z - camera.z;
      var dist = dx * dx + dy * dy + dz * dz;
      if (dist < bestD) { bestD = dist; best = p; }
    }
    return best;
  }

  function buildInstancingPlan(layout, clonedParts) {
    var clonedSet = {};
    var list = clonedParts || CLONED_PARTS;
    for (var i = 0; i < list.length; i++) clonedSet[list[i]] = true;

    var instanced = {};
    var cloned = {};
    var order = [];
    var key;
    for (var j = 0; j < layout.length; j++) {
      var p = layout[j];
      var bucket = clonedSet[p.p] ? cloned : instanced;
      if (!bucket[p.p]) {
        bucket[p.p] = { part: p.p, placements: [] };
        if (bucket === instanced) order.push(p.p);
      }
      bucket[p.p].placements.push(p);
    }
    var instancedList = [];
    for (var k = 0; k < order.length; k++) instancedList.push(instanced[order[k]]);
    var clonedList = [];
    for (key in cloned) {
      if (Object.prototype.hasOwnProperty.call(cloned, key)) clonedList.push(cloned[key]);
    }
    return { instanced: instancedList, cloned: clonedList };
  }

  // Decide whether one placement should draw its LOD this frame.
  //
  // `wasLod` is the level it drew last frame, which is what makes the two
  // thresholds a hysteresis band rather than a single flip point.
  function lodForPlacement(camera, p, wasLod) {
    var dx = p.x - camera.x;
    var dy = (p.y || 0) - camera.y;
    var dz = p.z - camera.z;
    var dist = Math.sqrt(dx * dx + dy * dy + dz * dz);
    return wasLod ? dist > LOD_CONFIG.switchIn : dist > LOD_CONFIG.switchOut;
  }

  function wordIdForPart(data, part) {
    if (!data || !data.objects) return null;
    for (var i = 0; i < data.objects.length; i++) {
      if (data.objects[i].part === part) return data.objects[i].id;
    }
    return null;
  }

  function wordForId(data, id) {
    if (!data || !data.objects) return null;
    for (var i = 0; i < data.objects.length; i++) {
      if (data.objects[i].id === id) return data.objects[i];
    }
    return null;
  }

  function resolveView(data, key) {
    if (data && data.views && data.views[key]) return data.views[key];
    return data.views.overview;
  }

  var api = {
    CLONED_PARTS: CLONED_PARTS,
    WOBBLE_PARTS: WOBBLE_PARTS,
    LOD_PARTS: LOD_PARTS,
    LOD_CONFIG: LOD_CONFIG,
    lodForPlacement: lodForPlacement,
    buildInstancingPlan: buildInstancingPlan,
    wordIdForPart: wordIdForPart,
    centerOfPlacement: centerOfPlacement,
    nearestPoint: nearestPoint,
    wordForId: wordForId,
    resolveView: resolveView
  };

  if (typeof module !== 'undefined' && module.exports) {
    module.exports = api;
  } else {
    global.CozyFarmModel = api;
  }
})(typeof window !== 'undefined' ? window : globalThis);
