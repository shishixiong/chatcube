// Pure helpers for the cozy farm scene (no three.js); testable under node.
// Usage in browser: window.CozyFarmModel.*
(function (global) {
  'use strict';

  var SKINNED_PARTS = ['cow', 'farm-pig', 'sheep', 'farm-goat', 'chicken', 'farm-duck', 'farm-dog', 'farmer'];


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

  function buildInstancingPlan(layout, skinnedParts) {
    var skinnedSet = {};
    var list = skinnedParts || SKINNED_PARTS;
    for (var i = 0; i < list.length; i++) skinnedSet[list[i]] = true;

    var instanced = {};
    var cloned = {};
    var order = [];
    var key;
    for (var j = 0; j < layout.length; j++) {
      var p = layout[j];
      var bucket = skinnedSet[p.p] ? cloned : instanced;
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
    SKINNED_PARTS: SKINNED_PARTS,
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
