// Cozy Farm 3D scene: polyfork GLBs + the official 617-placement layout.
// Usage: window.CozyFarmScene.create({...})
(function (global) {
  'use strict';

  var T = global.THREE;
  var doc = global.document;
  var MODEL = global.CozyFarmModel;
  var loader = new T.GLTFLoader();

  var ANIMATED_PARTS = { 'windpump-tower': true };

  function noop() {}

  function base64ToArrayBuffer(b64) {
    var bin = global.atob(b64);
    var len = bin.length;
    var bytes = new Uint8Array(len);
    for (var i = 0; i < len; i++) bytes[i] = bin.charCodeAt(i);
    return bytes.buffer;
  }

  function loadScript(src) {
    return new Promise(function (resolve, reject) {
      var s = doc.createElement('script');
      s.src = src;
      s.async = true;
      s.onload = function () { resolve(); };
      s.onerror = function () { reject(new Error('script ' + src)); };
      doc.head.appendChild(s);
    });
  }

  // One shared material per variant. Creating one per mesh would cost a
  // program switch and uniform upload per draw call for no visual gain.
  //
  // Must stay Phong: the stripped GLBs carry no NORMAL attribute, so lighting
  // has to come from flatShading, which r128 derives per fragment. MeshLambert
  // in r128 computes lighting per vertex and has no FLAT_SHADED path, so it
  // would render unlit here.
  var materials = {};
  function createMaterial(skinned) {
    var key = skinned ? 'skinned' : 'static';
    if (!materials[key]) {
      var mat = new T.MeshPhongMaterial({
        vertexColors: true,
        flatShading: true,
        shininess: 0,
        specular: 0x000000,
        side: T.FrontSide
      });
      if (skinned) mat.skinning = true;
      materials[key] = mat;
    }
    return materials[key];
  }

  function disposeMaterials() {
    for (var key in materials) {
      if (Object.prototype.hasOwnProperty.call(materials, key)) materials[key].dispose();
    }
    materials = {};
  }

  // The kit's GLBs store COLOR_0 in linear space, as glTF requires. three r128
  // has no ColorManagement: the renderer writes shader output straight to the
  // framebuffer with no sRGB encode, and a material colour is passed through
  // untouched. So a linear vertex colour reaches the screen as if it were
  // already sRGB, which darkens and oversaturates everything: the cow's
  // chestnut patches (#754325) rendered as near-black #2D0E05, and the sheep's
  // dark brown face (#3C2D23) as pure black #0A0603.
  //
  // Encoding here rather than setting renderer.outputEncoding keeps the rest of
  // the scene's colours (background, ground, lights) exactly as they are, so
  // only the models change. A 256-entry lookup keeps the per-vertex cost to one
  // table read, and the table is built from the exact sRGB transfer function.
  var SRGB_LUT = (function () {
    var lut = new Float32Array(256);
    for (var i = 0; i < 256; i++) {
      var lin = i / 255;
      lut[i] = lin <= 0.0031308
        ? lin * 12.92
        : 1.055 * Math.pow(lin, 1 / 2.4) - 0.055;
    }
    return lut;
  })();

  function linearToSrgb(v) {
    var i = Math.round(v * 255);
    if (i < 0) return SRGB_LUT[0];
    if (i > 255) return SRGB_LUT[255];
    return SRGB_LUT[i];
  }

  /** Collapse a model's static sub-meshes into one geometry (world space). */
  function mergeStatic(root) {
    root.updateMatrixWorld(true);
    var meshes = [];
    root.traverse(function (n) { if (n.isMesh && !n.isSkinnedMesh) meshes.push(n); });
    if (meshes.length === 0) return null;

    var totalV = 0;
    var totalI = 0;
    var i;
    for (i = 0; i < meshes.length; i++) {
      var g0 = meshes[i].geometry;
      if (!g0 || !g0.attributes.position) return null;
      totalV += g0.attributes.position.count;
      totalI += g0.index ? g0.index.count : g0.attributes.position.count;
    }

    var P = new Float32Array(totalV * 3);
    var C = new Float32Array(totalV * 3);
    var I = new Uint32Array(totalI);
    var vOff = 0;
    var iOff = 0;
    var v = new T.Vector3();
    for (i = 0; i < meshes.length; i++) {
      var mesh = meshes[i];
      var geo = mesh.geometry;
      var pos = geo.attributes.position;
      var col = geo.attributes.color;
      var m = mesh.matrixWorld;
      for (var k = 0; k < pos.count; k++) {
        v.set(pos.getX(k), pos.getY(k), pos.getZ(k)).applyMatrix4(m);
        P[(vOff + k) * 3] = v.x;
        P[(vOff + k) * 3 + 1] = v.y;
        P[(vOff + k) * 3 + 2] = v.z;
        C[(vOff + k) * 3] = col ? linearToSrgb(col.getX(k)) : 1;
        C[(vOff + k) * 3 + 1] = col ? linearToSrgb(col.getY(k)) : 1;
        C[(vOff + k) * 3 + 2] = col ? linearToSrgb(col.getZ(k)) : 1;
      }
      if (geo.index) {
        for (var j = 0; j < geo.index.count; j++) I[iOff + j] = geo.index.getX(j) + vOff;
        iOff += geo.index.count;
      } else {
        for (var q = 0; q < pos.count; q++) I[iOff + q] = q + vOff;
        iOff += pos.count;
      }
      vOff += pos.count;
    }

    var out = new T.BufferGeometry();
    out.setAttribute('position', new T.BufferAttribute(P, 3));
    out.setAttribute('color', new T.BufferAttribute(C, 3));
    out.setIndex(new T.BufferAttribute(I, 1));
    out.computeBoundingSphere();
    out.computeBoundingBox();
    return out;
  }

  function create(opts) {
    var canvas = opts.canvas;
    var data = opts.data;
    var layout = opts.layout;
    var manifest = opts.manifest;
    var onProgress = opts.onProgress || noop;
    var onReady = opts.onReady || noop;
    var onError = opts.onError || noop;
    var onPick = opts.onPick || noop;

    var renderer = new T.WebGLRenderer({ canvas: canvas, antialias: true, alpha: false });
    renderer.setPixelRatio(Math.min(global.devicePixelRatio || 1, 2));

    var scene = new T.Scene();
    scene.background = new T.Color('#f7f0dd');
    var camera = new T.PerspectiveCamera(42, 1, 0.4, 600);

    scene.add(new T.HemisphereLight(0xffffff, 0x6b7a4a, 0.95));
    var sun = new T.DirectionalLight(0xfff2d0, 0.85);
    sun.position.set(40, 60, 25);
    scene.add(sun);
    var fill = new T.DirectionalLight(0xcfe0ff, 0.25);
    fill.position.set(-30, 20, -30);
    scene.add(fill);

    var ground = new T.Mesh(
      new T.PlaneGeometry(150, 130),
      new T.MeshLambertMaterial({ color: 0x95aa5d }));
    ground.rotation.x = -Math.PI / 2;
    ground.position.set(0, -0.06, -2);
    scene.add(ground);

    var pickables = [];          // { object, part }
    var partObjects = {};        // part -> array of Object3D
    var wordCenters = {};        // wordId -> THREEE.Vector3[] (world centres of every placement)
    var animated = [];           // { kind, object }
    var lodSets = [];             // { part, placements, matrices, full, lod, levels }
    var labelEls = {};
    var labelsOn = false;

    var view = { target: new T.Vector3(0, 2, -2), radius: 55, theta: 0.85, phi: 0.95 };
    var goal = { target: view.target.clone(), radius: view.radius, theta: view.theta, phi: view.phi };
    var clock = new T.Clock();
    var raf = 0;
    var disposed = false;

    for (var wi = 0; wi < data.objects.length; wi++) {
      var w = data.objects[wi];
      var el = doc.createElement('div');
      el.className = 'cozy-label';
      el.textContent = w.word;
      el.addEventListener('click', (function (id) {
        return function (ev) { ev.stopPropagation(); select(id); };
      })(w.id));
      if (opts.labelLayer) opts.labelLayer.appendChild(el);
      labelEls[w.id] = el;
    }

    function resize() {
      var w = canvas.clientWidth || 1;
      var h = canvas.clientHeight || 1;
      renderer.setSize(w, h, false);
      camera.aspect = w / h;
      camera.updateProjectionMatrix();
    }

    function applyCamera() {
      var sp = Math.sin(view.phi);
      camera.position.set(
        view.target.x + view.radius * sp * Math.cos(view.theta),
        view.target.y + view.radius * Math.cos(view.phi),
        view.target.z + view.radius * sp * Math.sin(view.theta));
      camera.lookAt(view.target);
    }

    function registerPart(part, object, centers) {
      if (!partObjects[part]) partObjects[part] = [];
      partObjects[part].push(object);
      var wordId = MODEL.wordIdForPart(data, part);
      if (!wordId) return;
      if (centers) {
        if (!wordCenters[wordId]) wordCenters[wordId] = [];
        for (var i = 0; i < centers.length; i++) wordCenters[wordId].push(centers[i]);
        return;
      }
      // Cloned parts are real objects: their world box is accurate.
      var box = new T.Box3().setFromObject(object);
      if (!wordCenters[wordId]) wordCenters[wordId] = [];
      wordCenters[wordId].push(box.isEmpty()
        ? object.position.clone()
        : box.getCenter(new T.Vector3()));
    }

    // Reused by addInstanced and by the per-frame wobble update.
    var tmpM = new T.Matrix4();
    var tmpQ = new T.Quaternion();
    var tmpPos = new T.Vector3();
    var tmpScl = new T.Vector3();
    var tmpE = new T.Euler();

    function placementMatrix(p, out, extraRx, extraRz) {
      tmpE.set(((p.rx || 0) + (extraRx || 0)) * Math.PI / 180,
        (p.ry || 0) * Math.PI / 180,
        ((p.rz || 0) + (extraRz || 0)) * Math.PI / 180, 'XYZ');
      tmpQ.setFromEuler(tmpE);
      tmpPos.set(p.x, p.y, p.z);
      var s = p.s || 1;
      tmpScl.set(s, s, s);
      return out.compose(tmpPos, tmpQ, tmpScl);
    }

    function addInstanced(part, placements, sourceScene, lodScene) {
      var geo = mergeStatic(sourceScene);
      if (!geo) throw new Error('merge failed for ' + part);
      var mesh = new T.InstancedMesh(geo, createMaterial(false), placements.length);
      for (var i = 0; i < placements.length; i++) {
        mesh.setMatrixAt(i, placementMatrix(placements[i], tmpM));
      }
      mesh.instanceMatrix.needsUpdate = true;
      mesh.userData.part = part;
      scene.add(mesh);
      pickables.push({ object: mesh, part: part, instanced: true });
      var local = geo.boundingBox
        ? geo.boundingBox.getCenter(new T.Vector3())
        : new T.Vector3();
      var centers = [];
      for (var c = 0; c < placements.length; c++) {
        centers.push(MODEL.centerOfPlacement([local.x, local.y, local.z], placements[c]));
      }
      registerPart(part, mesh, centers);

      if (lodScene) {
        // A second InstancedMesh draws the far placements. Both meshes share
        // the part's placement list; updateLods() re-splits them each frame by
        // writing each placement's matrix into whichever mesh should draw it
        // and shrinking the other mesh's count. InstancedMesh raycasts honour
        // count, so picking keeps working on both.
        var lodGeo = mergeStatic(lodScene);
        if (!lodGeo) throw new Error('merge failed for ' + part + ' LOD');
        var lodMesh = new T.InstancedMesh(lodGeo, createMaterial(false), placements.length);
        lodMesh.userData.part = part;
        lodMesh.count = 0;
        scene.add(lodMesh);
        pickables.push({ object: lodMesh, part: part, instanced: true });
        // Precompute each placement's matrix once; updateLods() only copies it.
        var matrices = new Float32Array(placements.length * 16);
        for (var m = 0; m < placements.length; m++) {
          placementMatrix(placements[m], tmpM).toArray(matrices, m * 16);
        }
        lodSets.push({
          part: part,
          placements: placements,
          matrices: matrices,
          full: mesh,
          lod: lodMesh,
          levels: new Uint8Array(placements.length)
        });
      }

      var wobble = MODEL.WOBBLE_PARTS[part];
      if (wobble) {
        animated.push({ kind: wobble, mesh: mesh, placements: placements, phase: 0 });
      }
    }

    // Re-split every LOD part between its full and low-poly meshes.
    //
    // This runs each frame, but only touches instance buffers when some
    // placement actually changed level: the camera eases towards its goal, so
    // most frames are a no-op and the common case is one comparison per tile.
    function updateLods() {
      for (var s = 0; s < lodSets.length; s++) {
        var set = lodSets[s];
        var list = set.placements;
        var levels = set.levels;
        var changed = false;
        for (var i = 0; i < list.length; i++) {
          var want = MODEL.lodForPlacement(camera.position, list[i], levels[i] === 1) ? 1 : 0;
          if (want !== levels[i]) { levels[i] = want; changed = true; }
        }
        if (!changed) continue;

        var fullArr = set.full.instanceMatrix.array;
        var lodArr = set.lod.instanceMatrix.array;
        var src = set.matrices;
        var nFull = 0;
        var nLod = 0;
        for (var k = 0; k < list.length; k++) {
          var off = k * 16;
          var dst = levels[k] === 1 ? lodArr : fullArr;
          var at = (levels[k] === 1 ? nLod : nFull) * 16;
          for (var e = 0; e < 16; e++) dst[at + e] = src[off + e];
          if (levels[k] === 1) nLod += 1; else nFull += 1;
        }
        set.full.count = nFull;
        set.lod.count = nLod;
        set.full.instanceMatrix.needsUpdate = true;
        set.lod.instanceMatrix.needsUpdate = true;
      }
    }

    function addClones(part, placements, done) {
      var b64 = global.COZY_FARM_MODELS && global.COZY_FARM_MODELS[part];
      if (!b64) throw new Error('missing model ' + part);
      var pending = placements.length;
      function one() {
        pending -= 1;
        if (pending === 0) done();
      }
      for (var i = 0; i < placements.length; i++) {
        (function (p, idx) {
          loader.parse(base64ToArrayBuffer(b64), '', function (gltf) {
            var root = gltf.scene;
            root.position.set(p.x, p.y, p.z);
            root.rotation.set((p.rx || 0) * Math.PI / 180, (p.ry || 0) * Math.PI / 180,
              (p.rz || 0) * Math.PI / 180, 'XYZ');
            var s = p.s || 1;
            root.scale.set(s, s, s);
            root.userData.part = part;
            root.traverse(function (n) {
              if (n.isMesh) {
                n.material = createMaterial(n.isSkinnedMesh);
                n.userData.part = part;
                pickables.push({ object: n, part: part, instanced: false });
              }
            });
            scene.add(root);
            registerPart(part, root);
            if (part === 'windpump-tower') {
              var wheel = null;
              root.traverse(function (n) {
                if (n.name === 'fan-wheel' || n.name === 'wheel') wheel = n;
              });
              if (wheel) animated.push({ kind: 'windpump', object: wheel });
            }
            one();
          }, function (err) {
            onError(part + ': ' + (err && err.message ? err.message : String(err)));
            one();
          });
        })(placements[i], i);
      }
    }

    function buildWorld(parsed, parsedLod) {
      var plan = MODEL.buildInstancingPlan(layout);
      var instanced = [];
      var cloned = [];
      var i;
      for (i = 0; i < plan.instanced.length; i++) {
        if (ANIMATED_PARTS[plan.instanced[i].part]) cloned.push(plan.instanced[i]);
        else instanced.push(plan.instanced[i]);
      }
      for (i = 0; i < plan.cloned.length; i++) cloned.push(plan.cloned[i]);

      var cloneGroups = cloned.length;
      function afterClones() {
        cloneGroups -= 1;
        if (cloneGroups > 0) return;
        setView('overview');
        onReady();
      }

      try {
        for (i = 0; i < instanced.length; i++) {
          var part = instanced[i].part;
          addInstanced(part, instanced[i].placements, parsed[part], parsedLod[part]);
        }
        if (cloned.length === 0) {
          setView('overview');
          onReady();
          return;
        }
        for (i = 0; i < cloned.length; i++) {
          addClones(cloned[i].part, cloned[i].placements, afterClones);
        }
      } catch (err) {
        onError(err && err.message ? err.message : String(err));
      }
    }

    function loadModels() {
      // Each manifest entry is one full model; entries that carry a `lod`
      // contribute a second job for the low-poly mesh of the same part.
      var queue = [];
      for (var e = 0; e < manifest.length; e++) {
        queue.push({ part: manifest[e].id, file: manifest[e].file, lod: false });
        if (manifest[e].lod) {
          queue.push({ part: manifest[e].id, file: manifest[e].lod.file, lod: true });
        }
      }
      var active = 0;
      var done = 0;
      var parsed = {};
      var parsedLod = {};
      var failed = [];
      var total = queue.length;

      function finish(job, scene, err) {
        active -= 1;
        done += 1;
        if (err) failed.push(job.part + (job.lod ? ' (LOD)' : '') + ': ' + err);
        else if (job.lod) parsedLod[job.part] = scene;
        else parsed[job.part] = scene;
        onProgress(done, total);
        if (done >= total) {
          if (failed.length > 0) {
            onError(failed.join('; '));
          } else {
            buildWorld(parsed, parsedLod);
          }
        } else {
          pump();
        }
      }

      function parseOne(job) {
        var store = job.lod ? global.COZY_FARM_MODELS_LOD : global.COZY_FARM_MODELS;
        try {
          loader.parse(
            base64ToArrayBuffer(store[job.part]),
            '',
            function (gltf) { finish(job, gltf.scene, null); },
            function (err) { finish(job, null, err && err.message ? err.message : String(err)); });
        } catch (e) {
          finish(job, null, e.message);
        }
      }

      function pump() {
        while (active < 6 && queue.length > 0) {
          (function (job) {
            active += 1;
            loadScript(job.file).then(function () {
              var store = job.lod ? global.COZY_FARM_MODELS_LOD : global.COZY_FARM_MODELS;
              if (!store || !store[job.part]) {
                finish(job, null, 'missing base64 data');
                return;
              }
              parseOne(job);
            }, function () {
              finish(job, null, 'script load failed');
            });
          })(queue.shift());
        }
      }

      pump();
    }

    // ---------------- interaction ----------------

    var pointer = { down: false, x: 0, y: 0, moved: 0, id: -1 };
    var raycaster = new T.Raycaster();

    function canvasPoint(ev) {
      var rect = canvas.getBoundingClientRect();
      return {
        x: ((ev.clientX - rect.left) / rect.width) * 2 - 1,
        y: -((ev.clientY - rect.top) / rect.height) * 2 + 1
      };
    }

    function pickAt(clientX, clientY) {
      var rect = canvas.getBoundingClientRect();
      var ndc = {
        x: ((clientX - rect.left) / rect.width) * 2 - 1,
        y: -((clientY - rect.top) / rect.height) * 2 + 1
      };
      raycaster.setFromCamera(ndc, camera);
      var objects = [];
      for (var i = 0; i < pickables.length; i++) objects.push(pickables[i].object);
      var hits = raycaster.intersectObjects(objects, true);
      if (hits.length === 0) return null;
      var hit = hits[0];
      var part = null;
      var node = hit.object;
      while (node && !part) {
        if (node.userData && node.userData.part) part = node.userData.part;
        node = node.parent;
      }
      if (!part) {
        for (var k = 0; k < pickables.length; k++) {
          if (pickables[k].object === hit.object) { part = pickables[k].part; break; }
        }
      }
      return part;
    }

    function onPointerDown(ev) {
      pointer.down = true;
      pointer.x = ev.clientX;
      pointer.y = ev.clientY;
      pointer.moved = 0;
      pointer.id = ev.pointerId;
      if (canvas.setPointerCapture) {
        try { canvas.setPointerCapture(ev.pointerId); } catch (e) { /* ignore */ }
      }
    }

    function onPointerMove(ev) {
      if (!pointer.down) return;
      var dx = ev.clientX - pointer.x;
      var dy = ev.clientY - pointer.y;
      pointer.moved += Math.abs(dx) + Math.abs(dy);
      pointer.x = ev.clientX;
      pointer.y = ev.clientY;
      goal.theta += dx * 0.005;
      goal.phi = Math.max(0.25, Math.min(1.42, goal.phi - dy * 0.004));
    }

    function onPointerUp(ev) {
      if (!pointer.down) return;
      pointer.down = false;
      if (pointer.moved > 10) return;
      var part = pickAt(ev.clientX, ev.clientY);
      if (!part) return;
      var wordId = MODEL.wordIdForPart(data, part);
      onPick(wordId, part);
    }

    function onWheel(ev) {
      ev.preventDefault();
      goal.radius = Math.max(6, Math.min(120, goal.radius * (1 + ev.deltaY * 0.0012)));
    }

    var pinch = null;
    function onTouchStart(ev) {
      if (ev.touches.length === 2) {
        pinch = Math.hypot(
          ev.touches[0].clientX - ev.touches[1].clientX,
          ev.touches[0].clientY - ev.touches[1].clientY);
      }
    }
    function onTouchMove(ev) {
      if (ev.touches.length === 2 && pinch) {
        var d = Math.hypot(
          ev.touches[0].clientX - ev.touches[1].clientX,
          ev.touches[0].clientY - ev.touches[1].clientY);
        if (d > 0) goal.radius = Math.max(6, Math.min(120, goal.radius * (pinch / d)));
        pinch = d;
        ev.preventDefault();
      }
    }
    function onTouchEnd() { pinch = null; }

    // ---------------- control API ----------------

    function setView(key) {
      var next = MODEL.resolveView(data, key);
      goal.target.set(next.target[0], next.target[1], next.target[2]);
      goal.radius = next.radius;
      goal.theta = next.theta;
      goal.phi = next.phi;
    }

    function focusOnWord(wordId) {
      var point = MODEL.nearestPoint(wordCenters[wordId], camera.position);
      if (!point) return;
      goal.target.set(point.x, point.y, point.z);
      goal.radius = 9;
    }

    function select(wordId) {
      var word = MODEL.wordForId(data, wordId);
      if (!word) return;
      focusOnWord(wordId);
      onPick(wordId, word.part);
    }

    function setLabels(on) {
      labelsOn = !!on;
      for (var id in labelEls) {
        if (Object.prototype.hasOwnProperty.call(labelEls, id)) {
          labelEls[id].style.display = labelsOn ? 'block' : 'none';
        }
      }
    }

    // ---------------- loop ----------------

    function updateLabels() {
      if (!labelsOn) return;
      var rect = canvas.getBoundingClientRect();
      var v = new T.Vector3();
      for (var id in labelEls) {
        if (!Object.prototype.hasOwnProperty.call(labelEls, id)) continue;
        var point = MODEL.nearestPoint(wordCenters[id], camera.position);
        if (!point) { labelEls[id].style.display = 'none'; continue; }
        v.copy(point).project(camera);
        if (v.z > 1) { labelEls[id].style.display = 'none'; continue; }
        labelEls[id].style.display = 'block';
        labelEls[id].style.transform = 'translate(-50%,-50%) translate(' +
          ((v.x + 1) / 2 * rect.width) + 'px,' + ((1 - v.y) / 2 * rect.height) + 'px)';
      }
    }

    function tick() {
      if (disposed) return;
      raf = global.requestAnimationFrame(tick);
      var dt = Math.min(clock.getDelta(), 0.05);
      var t = clock.elapsedTime;

      view.target.lerp(goal.target, 0.12);
      view.radius += (goal.radius - view.radius) * 0.12;
      view.theta += (goal.theta - view.theta) * 0.12;
      view.phi += (goal.phi - view.phi) * 0.12;
      applyCamera();
      updateLods();

      for (var i = 0; i < animated.length; i++) {
        var a = animated[i];
        if (a.kind === 'windpump') {
          a.object.rotation.z += dt * 0.6;
        } else if (a.kind === 'peck' || a.kind === 'sway') {
          // Wobble is applied on top of the placement's own rotation, never
          // instead of it: several placements use rx/rz = -180 to mirror the
          // model, and assigning rotation.x directly would flip them upright.
          var list = a.placements;
          var amp = a.kind === 'peck' ? 3.4 : 2.3;
          var speed = a.kind === 'peck' ? 2 : 1.5;
          for (var k = 0; k < list.length; k++) {
            var p = list[k];
            var wave = Math.sin(t * speed + k * 1.7) * amp;
            if (a.kind === 'peck') {
              a.mesh.setMatrixAt(k, placementMatrix(p, tmpM, wave, 0));
            } else {
              a.mesh.setMatrixAt(k, placementMatrix(p, tmpM, 0, wave));
            }
          }
          a.mesh.instanceMatrix.needsUpdate = true;
        }
      }

      updateLabels();
      renderer.render(scene, camera);
    }

    function dispose() {
      disposed = true;
      if (raf) global.cancelAnimationFrame(raf);
      canvas.removeEventListener('pointerdown', onPointerDown);
      canvas.removeEventListener('pointermove', onPointerMove);
      canvas.removeEventListener('pointerup', onPointerUp);
      canvas.removeEventListener('pointercancel', onPointerUp);
      canvas.removeEventListener('wheel', onWheel);
      canvas.removeEventListener('touchstart', onTouchStart);
      canvas.removeEventListener('touchmove', onTouchMove);
      canvas.removeEventListener('touchend', onTouchEnd);
      disposeMaterials();
      if (renderer.dispose) renderer.dispose();
    }

    canvas.addEventListener('pointerdown', onPointerDown);
    canvas.addEventListener('pointermove', onPointerMove);
    canvas.addEventListener('pointerup', onPointerUp);
    canvas.addEventListener('pointercancel', onPointerUp);
    canvas.addEventListener('wheel', onWheel, { passive: false });
    canvas.addEventListener('touchstart', onTouchStart, { passive: true });
    canvas.addEventListener('touchmove', onTouchMove, { passive: false });
    canvas.addEventListener('touchend', onTouchEnd, { passive: true });

    resize();
    applyCamera();
    tick();
    loadModels();

    // Read-only scene statistics: how the LOD parts are currently split and
    // how many triangles that leaves in the frame. The host uses it for
    // diagnostics, and the asset tests use it to confirm the LOD is engaged.
    function stats() {
      var lodFull = 0;
      var lodLow = 0;
      var tris = 0;
      for (var s = 0; s < lodSets.length; s++) {
        var set = lodSets[s];
        lodFull += set.full.count;
        lodLow += set.lod.count;
        tris += set.full.count * (set.full.geometry.index
          ? set.full.geometry.index.count / 3 : 0);
        tris += set.lod.count * (set.lod.geometry.index
          ? set.lod.geometry.index.count / 3 : 0);
      }
      var total = 0;
      for (var i = 0; i < pickables.length; i++) {
        var obj = pickables[i].object;
        var geo = obj.geometry;
        if (!geo || !geo.index) continue;
        var per = geo.index.count / 3;
        total += obj.isInstancedMesh ? per * obj.count : per;
      }
      return {
        lodFull: lodFull,
        lodLow: lodLow,
        lodTriangles: tris,
        triangles: total,
        drawCalls: pickables.length
      };
    }

    return {
      setView: setView,
      select: select,
      focusOnWord: focusOnWord,
      setLabels: setLabels,
      resize: resize,
      stats: stats,
      dispose: dispose
    };
  }

  global.CozyFarmScene = { create: create };
})(typeof window !== 'undefined' ? window : globalThis);
