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

  function createMaterial(skinned) {
    var mat = new T.MeshPhongMaterial({
      vertexColors: true,
      flatShading: true,
      shininess: 0,
      specular: 0x000000,
      side: T.FrontSide
    });
    if (skinned) mat.skinning = true;
    return mat;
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
        C[(vOff + k) * 3] = col ? col.getX(k) : 1;
        C[(vOff + k) * 3 + 1] = col ? col.getY(k) : 1;
        C[(vOff + k) * 3 + 2] = col ? col.getZ(k) : 1;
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

    function addInstanced(part, placements, sourceScene) {
      var geo = mergeStatic(sourceScene);
      if (!geo) throw new Error('merge failed for ' + part);
      var mesh = new T.InstancedMesh(geo, createMaterial(false), placements.length);
      var m = new T.Matrix4();
      var q = new T.Quaternion();
      var pos = new T.Vector3();
      var scl = new T.Vector3();
      var e = new T.Euler();
      for (var i = 0; i < placements.length; i++) {
        var p = placements[i];
        e.set((p.rx || 0) * Math.PI / 180, (p.ry || 0) * Math.PI / 180, (p.rz || 0) * Math.PI / 180, 'XYZ');
        q.setFromEuler(e);
        pos.set(p.x, p.y, p.z);
        var s = p.s || 1;
        scl.set(s, s, s);
        m.compose(pos, q, scl);
        mesh.setMatrixAt(i, m);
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
                n.frustumCulled = false;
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
            } else if (part === 'chicken' || part === 'farm-duck') {
              animated.push({ kind: 'peck', object: root, phase: idx * 1.7 });
            } else if (part === 'lantern') {
              animated.push({ kind: 'sway', object: root, phase: idx * 1.3 });
            }
            one();
          }, function (err) {
            onError(part + ': ' + (err && err.message ? err.message : String(err)));
            one();
          });
        })(placements[i], i);
      }
    }

    function buildWorld(parsed) {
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
          addInstanced(instanced[i].part, instanced[i].placements, parsed[instanced[i].part]);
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
      var queue = manifest.slice();
      var active = 0;
      var done = 0;
      var parsed = {};
      var failed = [];
      var total = queue.length;

      function finish(part, scene, err) {
        active -= 1;
        done += 1;
        if (err) failed.push(part + ': ' + err);
        else parsed[part] = scene;
        onProgress(done, total);
        if (done >= total) {
          if (failed.length > 0) {
            onError(failed.join('; '));
          } else {
            buildWorld(parsed);
          }
        } else {
          pump();
        }
      }

      function parseOne(entry) {
        try {
          loader.parse(
            base64ToArrayBuffer(global.COZY_FARM_MODELS[entry.id]),
            '',
            function (gltf) { finish(entry.id, gltf.scene, null); },
            function (err) { finish(entry.id, null, err && err.message ? err.message : String(err)); });
        } catch (e) {
          finish(entry.id, null, e.message);
        }
      }

      function pump() {
        while (active < 6 && queue.length > 0) {
          (function (entry) {
            active += 1;
            loadScript(entry.file).then(function () {
              if (!global.COZY_FARM_MODELS || !global.COZY_FARM_MODELS[entry.id]) {
                finish(entry.id, null, 'missing base64 data');
                return;
              }
              parseOne(entry);
            }, function () {
              finish(entry.id, null, 'script load failed');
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

      for (var i = 0; i < animated.length; i++) {
        var a = animated[i];
        if (a.kind === 'windpump') a.object.rotation.z += dt * 0.6;
        else if (a.kind === 'peck') a.object.rotation.x = Math.sin(t * 2 + a.phase) * 0.06;
        else if (a.kind === 'sway') a.object.rotation.z = Math.sin(t * 1.5 + a.phase) * 0.04;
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

    return {
      setView: setView,
      select: select,
      focusOnWord: focusOnWord,
      setLabels: setLabels,
      resize: resize,
      dispose: dispose
    };
  }

  global.CozyFarmScene = { create: create };
})(typeof window !== 'undefined' ? window : globalThis);
