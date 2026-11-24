// 小词屋 2.0 —— 3D 场景内核
// 加载 polyfork Open Plan 部件 → 合并几何 → 按布局实例化 → 相机 / 拾取 / 标签 / 高亮
// 用法：window.WordRoomScene.create({...})
(function (global) {
  'use strict';

  var doc = global.document;
  var noop = function () {};

  function b64ToBuffer(b64) {
    var bin = global.atob(b64);
    var n = bin.length;
    var bytes = new Uint8Array(n);
    for (var i = 0; i < n; i++) bytes[i] = bin.charCodeAt(i);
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

  /**
   * 家具材质。kit 的顶点色本身偏米白，若直接乘光照会和墙面糊在一起，
   * 这里把顶点色整体向饱和方向推一点，并给一点自发光托底，让家具读得出来。
   */
  function partMaterial(T) {
    return new T.MeshPhongMaterial({
      vertexColors: true,
      shininess: 14,
      specular: new T.Color(0x3a352e),
      emissive: new T.Color(0x1a1712),
      emissiveIntensity: 0.10,
      side: T.FrontSide
    });
  }

  /** 淋浴间的玻璃：同一个 model 的框和玻璃靠顶点色区分不了，整体半透明更像玻璃房。 */
  function showerMaterial(T) {
    return new T.MeshPhongMaterial({
      vertexColors: true, transparent: true, opacity: 0.55,
      shininess: 80, specular: 0xffffff, depthWrite: false
    });
  }

  /** 把一棵 GLTF 场景的静态网格合并成一个几何（世界坐标，带法线与顶点色）。 */
  function mergeStatic(T, root) {
    root.updateMatrixWorld(true);
    var meshes = [];
    root.traverse(function (n) { if (n.isMesh && !n.isSkinnedMesh) meshes.push(n); });
    if (!meshes.length) return null;

    var totalV = 0, totalI = 0, i;
    for (i = 0; i < meshes.length; i++) {
      var g0 = meshes[i].geometry;
      if (!g0 || !g0.attributes.position) return null;
      totalV += g0.attributes.position.count;
      totalI += g0.index ? g0.index.count : g0.attributes.position.count;
    }

    var P = new Float32Array(totalV * 3);
    var N = new Float32Array(totalV * 3);
    var C = new Float32Array(totalV * 3);
    var I = new Uint32Array(totalI);
    var vOff = 0, iOff = 0;
    var v = new T.Vector3();
    var nm = new T.Matrix3();

    for (i = 0; i < meshes.length; i++) {
      var mesh = meshes[i];
      var geo = mesh.geometry;
      var pos = geo.attributes.position;
      var nor = geo.attributes.normal;
      var col = geo.attributes.color;
      var m = mesh.matrixWorld;
      nm.getNormalMatrix(m);
      var ne = nm.elements;
      for (var k = 0; k < pos.count; k++) {
        v.set(pos.getX(k), pos.getY(k), pos.getZ(k)).applyMatrix4(m);
        P[(vOff + k) * 3] = v.x;
        P[(vOff + k) * 3 + 1] = v.y;
        P[(vOff + k) * 3 + 2] = v.z;
        if (nor) {
          var nx = nor.getX(k), ny = nor.getY(k), nz = nor.getZ(k);
          var tx = ne[0] * nx + ne[3] * ny + ne[6] * nz;
          var ty = ne[1] * nx + ne[4] * ny + ne[7] * nz;
          var tz = ne[2] * nx + ne[5] * ny + ne[8] * nz;
          var len = Math.sqrt(tx * tx + ty * ty + tz * tz) || 1;
          N[(vOff + k) * 3] = tx / len;
          N[(vOff + k) * 3 + 1] = ty / len;
          N[(vOff + k) * 3 + 2] = tz / len;
        } else {
          N[(vOff + k) * 3 + 1] = 1;
        }
        if (col) {
          C[(vOff + k) * 3] = col.getX(k);
          C[(vOff + k) * 3 + 1] = col.getY(k);
          C[(vOff + k) * 3 + 2] = col.getZ(k);
        } else {
          C[(vOff + k) * 3] = C[(vOff + k) * 3 + 1] = C[(vOff + k) * 3 + 2] = 1;
        }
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

    // 官方顶点色就是最终色：不做整体提饱和/压亮（spec §7）。

    var out = new T.BufferGeometry();
    out.setAttribute('position', new T.BufferAttribute(P, 3));
    out.setAttribute('normal', new T.BufferAttribute(N, 3));
    out.setAttribute('color', new T.BufferAttribute(C, 3));
    out.setIndex(new T.BufferAttribute(I, 1));
    out.computeBoundingBox();
    out.computeBoundingSphere();
    return out;
  }

  /** 软接触阴影贴图（径向渐变），给每件家具脚下压一块，比实时阴影便宜也更柔和。 */
  function blobTexture(T) {
    if (!doc || !doc.createElement) return null;
    var s = 128;
    var cv = doc.createElement('canvas');
    cv.width = cv.height = s;
    var ctx = cv.getContext('2d');
    if (!ctx) return null;
    var g = ctx.createRadialGradient(s / 2, s / 2, 0, s / 2, s / 2, s / 2);
    g.addColorStop(0, 'rgba(70,56,40,0.40)');
    g.addColorStop(0.42, 'rgba(70,56,40,0.17)');
    g.addColorStop(1, 'rgba(70,56,40,0)');
    ctx.fillStyle = g;
    ctx.fillRect(0, 0, s, s);
    var tex = new T.CanvasTexture(cv);
    tex.needsUpdate = true;
    return tex;
  }

  function create(opts) {
    var T = global.THREE;
    var canvas = opts.canvas;
    var data = opts.data;
    var layout = opts.layout;
    var manifest = opts.manifest;
    var onProgress = opts.onProgress || noop;
    var onReady = opts.onReady || noop;
    var onError = opts.onError || noop;
    var onPick = opts.onPick || noop;
    var onTapEmpty = opts.onTapEmpty || noop;

    // ---------- 渲染器 ----------
    var renderer = new T.WebGLRenderer({
      canvas: canvas, antialias: true, alpha: false, powerPreference: 'high-performance'
    });
    renderer.setPixelRatio(Math.min(global.devicePixelRatio || 1, 2));
    if (T.sRGBEncoding !== undefined) renderer.outputEncoding = T.sRGBEncoding;
    // KIT.md: these colours are authored for no tone mapping under a
    // hemisphere, a warm key and a cool rim. ACES turns them muddy.
    renderer.toneMapping = T.NoToneMapping;
    renderer.shadowMap.enabled = false;

    var scene = new T.Scene();
    scene.background = new T.Color('#E7DFCF');
    // 室内场景不需要雾，雾只会把家具有明暗的地方糊平

    var camera = new T.PerspectiveCamera(36, 1, 0.05, 300);

    // ---------- 光照 ----------
    scene.add(new T.HemisphereLight(0xfff8ea, 0x9a9180, 0.38));
    // 主光是唯一投影灯：从西南上方打进来，让家具在地板/墙上留下清楚的影子。
    var key = new T.DirectionalLight(0xfff2dc, 0.78);
    key.position.set(-13, 19, 13);
    key.castShadow = false;
    key.shadow.mapSize.set(2048, 2048);
    key.shadow.camera.left = -12;
    key.shadow.camera.right = 12;
    key.shadow.camera.top = 12;
    key.shadow.camera.bottom = -12;
    key.shadow.camera.near = 1;
    key.shadow.camera.far = 60;
    key.shadow.bias = -0.0012;
    key.shadow.normalBias = 0.02;
    scene.add(key);
    scene.add(key.target);
    var fill = new T.DirectionalLight(0xd2e2ff, 0.16);
    fill.position.set(9, 6, 17);
    scene.add(fill);
    var rim = new T.DirectionalLight(0xffffff, 0.08);
    rim.position.set(2, 5, -15);
    scene.add(rim);
    var fill2 = new T.DirectionalLight(0xfff4e6, 0.10);
    fill2.position.set(12, 7, 6);
    scene.add(fill2);
    scene.add(new T.AmbientLight(0xfff4e4, 0.03));

    // ---------- 状态 ----------
    var view = { target: new T.Vector3(0, 2.3, 0), radius: 21, theta: 0.72, phi: 1.06 };
    var goal = { target: view.target.clone(), radius: 21, theta: 0.72, phi: 1.06 };
    var cfg = data.camera || { minRadius: 4, maxRadius: 40, minPhi: 0.2, maxPhi: 1.4 };
    var clock = new T.Clock();
    var raf = 0;
    var disposed = false;

    var pickables = [];
    var itemAnchors = {};
    var placementsByWord = {};
    var parsedGeo = {};
    var loadFailed = [];
    var labelEls = {};
    var labelsOn = false;
    var wordIndex = {};
    var extraGroups = [];

    // ---------- 建筑外壳 ----------
    var shell = global.WordRoomShell.build(T, layout);
    window.__shellRoot = shell;
    scene.add(shell.root);
    var itemFloor1 = new T.Group();
    var itemFloor2 = new T.Group();
    shell.floor1.add(itemFloor1);
    shell.floor2.add(itemFloor2);
    var floorGroups = { 1: itemFloor1, 2: itemFloor2 };
    // 2F slab occluder: clicks aimed at the opaque 2F floor must not pass through to 1F furniture.
    var occluderMat = new T.MeshBasicMaterial({ color: 0x000000, colorWrite: false, depthWrite: false });
    function makeOccluder(x0, x1, z0, z1) {
      var m = new T.Mesh(new T.BoxGeometry(x1 - x0, 0.02, z1 - z0), occluderMat);
      m.position.set((x0 + x1) / 2, 2.6, (z0 + z1) / 2);
      itemFloor2.add(m);
      pickables.push({ object: m, kind: 'occluder', entries: [{ wordId: '', floor: 2 }] });
    }
    makeOccluder(2, 6, -5, 3);
    makeOccluder(-1, 2, -1, 2);

    // ---------- 软阴影 ----------
    var blobTex = blobTexture(T);
    var blobMat = blobTex ? new T.MeshBasicMaterial({
      map: blobTex, transparent: true, depthWrite: false, opacity: 0.95
    }) : null;
    var blobGeo = new T.PlaneGeometry(1, 1);
    var blobSpecs = [];
    function addBlob(x, y, z, radius, floor) {
      if (!blobMat) return;
      blobSpecs.push({ x: x, y: y, z: z, r: Math.max(0.2, radius), floor: floor || 1 });
    }
    function buildBlobs() {
      if (!blobMat || !blobSpecs.length) return;
      [1, 2].forEach(function (floor) {
        var list = blobSpecs.filter(function (b) { return b.floor === floor; });
        if (!list.length) return;
        var inst = new T.InstancedMesh(blobGeo, blobMat, list.length);
        var mtx = new T.Matrix4();
        var quat = new T.Quaternion().setFromEuler(new T.Euler(-Math.PI / 2, 0, 0));
        var pos = new T.Vector3();
        var scl = new T.Vector3();
        for (var i = 0; i < list.length; i++) {
          var b = list[i];
          pos.set(b.x, b.y + 0.006, b.z);
          scl.set(b.r * 2.2, b.r * 2.2, 1);
          mtx.compose(pos, quat, scl);
          inst.setMatrixAt(i, mtx);
        }
        inst.instanceMatrix.needsUpdate = true;
        inst.frustumCulled = false;
        inst.renderOrder = 1;
        floorGroups[floor].add(inst);
      });
    }

    // ---------- 模型 ----------
    var grouped = (function () {
      var map = {}, order = [];
      layout.items.forEach(function (it) {
        var key = it.part + '|' + (it.floor || 1);
        if (!map[key]) { map[key] = []; order.push(key); }
        map[key].push(it);
      });
      return { map: map, order: order };
    })();

    function placePart(part, geo, entries) {
      var box = geo.boundingBox;
      var baseY = box ? box.min.y : 0;
      var host = floorGroups[entries[0].floor || 1] || scene;

      if (entries.length === 1) {
        var e = entries[0];
        var s = e.s || 1;
        var sy = e.sy === undefined ? s : e.sy;
        var mesh = new T.Mesh(geo, e.wordId === 'shower' ? showerMaterial(T) : partMaterial(T));
        mesh.position.set(e.x, layout.resolveY(e) - baseY * sy, e.z);
        mesh.rotation.y = e.ry || 0;
        mesh.scale.set(s, sy, s);
        mesh.castShadow = true;
        mesh.receiveShadow = true;
        host.add(mesh);
        pickables.push({ object: mesh, kind: 'mesh', entries: entries });
        return;
      }

      var inst = new T.InstancedMesh(geo, entries[0].wordId === 'shower' ? showerMaterial(T) : partMaterial(T), entries.length);
      var mtx = new T.Matrix4(), quat = new T.Quaternion(), pos = new T.Vector3();
      var scl = new T.Vector3(), eul = new T.Euler();
      for (var i = 0; i < entries.length; i++) {
        var it = entries[i];
        var si = it.s || 1;
        var syi = it.sy === undefined ? si : it.sy;
        eul.set(0, it.ry || 0, 0, 'XYZ');
        quat.setFromEuler(eul);
        pos.set(it.x, layout.resolveY(it) - baseY * syi, it.z);
        scl.set(si, syi, si);
        mtx.compose(pos, quat, scl);
        inst.setMatrixAt(i, mtx);
      }
      inst.instanceMatrix.needsUpdate = true;
      inst.frustumCulled = false;
      inst.castShadow = true;
      inst.receiveShadow = true;
      host.add(inst);
      pickables.push({ object: inst, kind: 'instanced', entries: entries });
    }

    function loadModels() {
      var queue = manifest.slice();
      var active = 0, done = 0, total = queue.length;

      function finish(part, geo, err) {
        active -= 1;
        done += 1;
        if (err) loadFailed.push(part + ': ' + err);
        else parsedGeo[part] = geo;
        onProgress(done, total);
        if (done >= total) {
          if (Object.keys(parsedGeo).length === 0) onError(loadFailed.join('; '));
          else build();
        } else {
          pump();
        }
      }

      function parseOne(entry) {
        var raw = global.OPEN_PLAN_MODELS && global.OPEN_PLAN_MODELS[entry.id];
        if (!raw) { finish(entry.id, null, 'missing base64'); return; }
        try {
          new T.GLTFLoader().parse(b64ToBuffer(raw), '', function (gltf) {
            var geo = mergeStatic(T, gltf.scene);
            // 解析完就丢掉 base64，别让 ~4MB 字符串在页面生命周期里常驻。
            try { delete global.OPEN_PLAN_MODELS[entry.id]; } catch (e) {}
            finish(entry.id, geo, geo ? null : 'merge failed');
          }, function (err) {
            finish(entry.id, null, err && err.message ? err.message : 'parse error');
          });
        } catch (e) {
          finish(entry.id, null, e.message);
        }
      }

      function pump() {
        while (active < 5 && queue.length) {
          (function (entry) {
            active += 1;
            if (global.OPEN_PLAN_MODELS && global.OPEN_PLAN_MODELS[entry.id]) parseOne(entry);
            else loadScript(entry.file).then(function () { parseOne(entry); },
              function () { finish(entry.id, null, 'script load failed'); });
          })(queue.shift());
        }
      }

      if (!total) { build(); return; }
      pump();
    }

    // ---------- 组装 ----------
    function build() {
      var missing = [];
      for (var i = 0; i < grouped.order.length; i++) {
        var key = grouped.order[i];
        var part = key.split('|')[0];
        var geo = parsedGeo[part];
        if (!geo) { if (missing.indexOf(part) < 0) missing.push(part); continue; }
        var entries = grouped.map[key];
        for (var k = 0; k < entries.length; k++) {
          var e = entries[k];
          if (!placementsByWord[e.wordId]) placementsByWord[e.wordId] = [];
          placementsByWord[e.wordId].push(e);
        }
        placePart(part, geo, entries);
      }

      buildStair();
      buildAnchorsAndBlobs();
      buildBlobs();

      buildLabels();
      applyView('overview');
      tick();
      onReady(missing);
    }

    function wordSize(part) {
      var table = (layout && layout.PART_SIZE) || {};
      return table[part] || { w: 0.6, h: 0.6, d: 0.6 };
    }

    function buildAnchorsAndBlobs() {
      var seen = {};
      for (var w in placementsByWord) {
        if (!Object.prototype.hasOwnProperty.call(placementsByWord, w)) continue;
        var list = placementsByWord[w];
        var anchors = [];
        for (var i = 0; i < list.length; i++) {
          var it = list[i];
          var size = wordSize(it.part);
          anchors.push({ x: it.x, y: layout.resolveY(it) + (size.h || 1) + 0.14, z: it.z, floor: it.floor || 1 });
          var key = it.part + '|' + it.x.toFixed(2) + '|' + it.z.toFixed(2);
          if (!seen[key]) {
            seen[key] = 1;
            var fl = it.floor || 1;
            addBlob(it.x, (layout.FLOOR_Y[fl] || 0) + (fl === 2 ? 0.012 : 0), it.z, Math.max(size.w || 0.5, size.d || 0.5) * 0.46, fl);
          }
        }
        itemAnchors[w] = anchors;
      }
    }

    function buildStair() {
      var stair = layout.stair;
      var geo = parsedGeo[stair.part];
      if (!geo) return;
      var box = geo.boundingBox;
      var mesh = new T.Mesh(geo, partMaterial(T));
      mesh.position.set(stair.x, -box.min.y * stair.scale, stair.z);
      mesh.rotation.y = stair.ry;
      mesh.scale.set(1, stair.scale, 1);
      mesh.castShadow = true;
      mesh.receiveShadow = true;
      itemFloor1.add(mesh);
      pickables.push({
        object: mesh, kind: 'mesh',
        entries: [{ wordId: 'stairs', part: stair.part, x: stair.x, y: 0, z: stair.z, floor: 1 }]
      });
      placementsByWord['stairs'] = [{ wordId: 'stairs', part: stair.part, x: stair.x, y: 0, z: stair.z }];
      addBlob(stair.x, 0, stair.z, 1.35, 1);
    }

    // ---------- 拾取 ----------
    var raycaster = new T.Raycaster();
    var pointer = { down: false, id: -1, x: 0, y: 0, moved: 0 };

    function pickAt(cx, cy) {
      var rect = canvas.getBoundingClientRect();
      var ndc = {
        x: ((cx - rect.left) / rect.width) * 2 - 1,
        y: -((cy - rect.top) / rect.height) * 2 + 1
      };
      raycaster.setFromCamera(ndc, camera);
      var show1 = shell.floor1.visible;
      var show2 = shell.floor2.visible;
      var objs = [];
      for (var i = 0; i < pickables.length; i++) {
        var p0 = pickables[i];
        if (!p0.object.visible) continue;
        var fl = (p0.entries[0] && p0.entries[0].floor) || 1;
        if (fl === 2 ? !show2 : !show1) continue;
        objs.push(p0.object);
      }
      var hits = raycaster.intersectObjects(objs, false);
      if (!hits.length) return null;
      var hit = hits[0];
      for (var k = 0; k < pickables.length; k++) {
        var p = pickables[k];
        if (p.object !== hit.object) continue;
        if (p.kind === 'occluder') return null;
        if (p.kind === 'instanced') {
          if (hit.instanceId === undefined || hit.instanceId === null) return null;
          return p.entries[hit.instanceId] || null;
        }
        return p.entries[0] || null;
      }
      return null;
    }

    // ---------- 高亮环 ----------
    var ringGroup = new T.Group();
    scene.add(ringGroup);
    var ringMat = new T.MeshBasicMaterial({ color: 0xDE8A46, transparent: true, opacity: 0.9, side: T.DoubleSide, depthWrite: false });
    var haloMat = new T.MeshBasicMaterial({ color: 0xDE8A46, transparent: true, opacity: 0.14, side: T.DoubleSide, depthWrite: false });
    var ring = new T.Mesh(new T.RingGeometry(0.62, 0.74, 48), ringMat);
    ring.rotation.x = -Math.PI / 2;
    ringGroup.add(ring);
    var halo = new T.Mesh(new T.RingGeometry(0.74, 1.0, 48), haloMat);
    halo.rotation.x = -Math.PI / 2;
    ringGroup.add(halo);
    ringGroup.visible = false;
    var ringBase = 1;

    function placeRing(wordId) {
      var anchors = itemAnchors[wordId];
      if (!anchors || !anchors.length) { ringGroup.visible = false; return false; }
      var best = null, bd = Infinity;
      for (var i = 0; i < anchors.length; i++) {
        var a = anchors[i];
        if (a.floor === 2 ? !shell.floor2.visible : !shell.floor1.visible) continue;
        var dx = a.x - camera.position.x, dy = a.y - camera.position.y, dz = a.z - camera.position.z;
        var dd = dx * dx + dy * dy + dz * dz;
        if (dd < bd) { bd = dd; best = a; }
      }
      if (!best) { ringGroup.visible = false; return false; }
      var size = wordSize((placementsByWord[wordId] || [{}])[0].part);
      ringBase = Math.max(0.85, Math.max(size.w || 0.6, size.d || 0.6) * 0.52);
      var floorY = best.y - (size.h || 0.6) - 0.13;
      ringGroup.position.set(best.x, floorY + 0.014, best.z);
      ringGroup.scale.set(ringBase, 1, ringBase);
      ringGroup.visible = true;
      return true;
    }

    // ---------- 相机 ----------
    function applyCamera() {
      var sp = Math.sin(view.phi);
      camera.position.set(
        view.target.x + view.radius * sp * Math.cos(view.theta),
        view.target.y + view.radius * Math.cos(view.phi),
        view.target.z + view.radius * sp * Math.sin(view.theta)
      );
      camera.lookAt(view.target);
    }

    function clampGoal() {
      goal.radius = Math.max(cfg.minRadius, Math.min(cfg.maxRadius, goal.radius));
      goal.phi = Math.max(cfg.minPhi, Math.min(cfg.maxPhi, goal.phi));
    }

    function setFloors(f1, f2) {
      shell.setFloors(f1, f2);
    }

    function applyView(name, instant) {
      var v = (data.views && data.views[name]) || (data.views && data.views.overview);
      if (!v) return;
      if (name === 'floor1') setFloors(true, false);
      else if (name === 'floor2') setFloors(false, true);
      else if (name === 'overview') setFloors(true, true);
      else if (data.rooms && data.rooms[name]) {
        var fl = data.rooms[name].floor || 1;
        setFloors(fl === 1, fl === 2);
      }
      goal.target.set(v.target[0], v.target[1], v.target[2]);
      goal.radius = v.radius;
      goal.theta = v.theta;
      goal.phi = v.phi;
      clampGoal();
      if (instant) {
        view.target.copy(goal.target);
        view.radius = goal.radius;
        view.theta = goal.theta;
        view.phi = goal.phi;
        applyCamera();
      }
    }

    function focusWord(wordId, radius) {
      var anchors = itemAnchors[wordId];
      if (!anchors || !anchors.length) return false;
      var best = null, bd = Infinity;
      for (var i = 0; i < anchors.length; i++) {
        var a = anchors[i];
        if (a.floor === 2 ? !shell.floor2.visible : !shell.floor1.visible) continue;
        var dx = a.x - camera.position.x, dy = a.y - camera.position.y, dz = a.z - camera.position.z;
        var dd = dx * dx + dy * dy + dz * dz;
        if (dd < bd) { bd = dd; best = a; }
      }
      if (!best) return false;
      goal.target.set(best.x, Math.max(best.y - 0.75, 0.4), best.z);
      goal.radius = radius || 4.4;
      clampGoal();
      return true;
    }

    // ---------- 输入 ----------
    function onDown(ev) {
      pointer.down = true;
      pointer.id = ev.pointerId;
      pointer.x = ev.clientX;
      pointer.y = ev.clientY;
      pointer.moved = 0;
      if (canvas.setPointerCapture) { try { canvas.setPointerCapture(ev.pointerId); } catch (e) {} }
    }
    function onMove(ev) {
      if (!pointer.down || pointer.id !== ev.pointerId) return;
      var dx = ev.clientX - pointer.x;
      var dy = ev.clientY - pointer.y;
      pointer.moved += Math.abs(dx) + Math.abs(dy);
      pointer.x = ev.clientX;
      pointer.y = ev.clientY;
      // 水平：手指/鼠标往右拖，房子跟着往右转（之前用相机反向绕行的写法，孩子会觉得"反着来"）。
      goal.theta += dx * 0.006;
      // 垂直：往下拖 = 把近侧压下去 = 从更上面看，所以 phi 减小（相机抬高）。
      goal.phi = Math.max(cfg.minPhi, Math.min(cfg.maxPhi, goal.phi - dy * 0.005));
    }
    function onUp(ev) {
      if (!pointer.down) return;
      pointer.down = false;
      if (pointer.moved > 12) return;
      var hit = pickAt(ev.clientX, ev.clientY);
      if (hit) onPick(hit.wordId, hit);
      else onTapEmpty();
    }
    function onWheel(ev) {
      ev.preventDefault();
      goal.radius = Math.max(cfg.minRadius, Math.min(cfg.maxRadius, goal.radius * (1 + ev.deltaY * 0.0011)));
    }
    var pinch = null;
    function onTouchStart(ev) {
      if (ev.touches.length === 2) {
        pinch = Math.hypot(ev.touches[0].clientX - ev.touches[1].clientX, ev.touches[0].clientY - ev.touches[1].clientY);
        pointer.moved = 999;
      }
    }
    function onTouchMove(ev) {
      if (ev.touches.length === 2 && pinch) {
        var d = Math.hypot(ev.touches[0].clientX - ev.touches[1].clientX, ev.touches[0].clientY - ev.touches[1].clientY);
        if (d > 0) goal.radius = Math.max(cfg.minRadius, Math.min(cfg.maxRadius, goal.radius * (pinch / d)));
        pinch = d;
        ev.preventDefault();
      }
    }
    function onTouchEnd() { pinch = null; }

    // ---------- 标签 ----------
    function buildLabels() {
      if (!opts.labelLayer) return;
      data.words.forEach(function (w) {
        if (!itemAnchors[w.id] && !placementsByWord[w.id]) return;
        var el = doc.createElement('button');
        el.type = 'button';
        el.className = 'label-chip';
        el.innerHTML = '<b></b><i></i>';
        el.querySelector('b').textContent = w.word;
        el.querySelector('i').textContent = w.zh;
        el.addEventListener('click', function (ev) {
          ev.stopPropagation();
          onPick(w.id, { wordId: w.id });
        });
        opts.labelLayer.appendChild(el);
        labelEls[w.id] = el;
      });
    }

    function setLabels(on) {
      labelsOn = !!on;
      for (var w in labelEls) {
        if (Object.prototype.hasOwnProperty.call(labelEls, w)) labelEls[w].classList.toggle('is-on', labelsOn);
      }
    }

    var projV = new T.Vector3();
    var labelCand = [];

    /**
     * 标签按「当前视野 + 由近到远」排序，只显示前 N 个：
     * 全屋视角一次显示 14 个（够读，不乱），单间房视角显示 12 个。
     * 重叠太多时（同一个投影点附近已有标签）直接跳过，避免叠字。
     */
    function updateLabels() {
      if (!labelsOn || !opts.labelLayer) return;
      var rect = canvas.getBoundingClientRect();
      var cp = camera.position;
      var wide = goal.radius > 11;
      var limit = wide ? 14 : 12;
      var maxDist = goal.radius * 1.75 + 5;

      labelCand.length = 0;
      for (var w in labelEls) {
        if (!Object.prototype.hasOwnProperty.call(labelEls, w)) continue;
        var anchors = itemAnchors[w];
        var el = labelEls[w];
        if (!anchors || !anchors.length) { el.style.display = 'none'; continue; }

        var best = null, bd = Infinity;
        for (var i = 0; i < anchors.length; i++) {
          var a = anchors[i];
          if (a.floor === 2 ? !shell.floor2.visible : !shell.floor1.visible) continue;
          var dx = a.x - cp.x, dy = a.y - cp.y, dz = a.z - cp.z;
          var dd = dx * dx + dy * dy + dz * dz;
          if (dd < bd) { bd = dd; best = a; }
        }
        if (bd > maxDist * maxDist) { el.style.display = 'none'; continue; }

        projV.set(best.x, best.y, best.z).project(camera);
        if (projV.z > 1 || projV.x < -1.05 || projV.x > 1.05 || projV.y < -1.05 || projV.y > 1.05) {
          el.style.display = 'none';
          continue;
        }
        labelCand.push({
          el: el,
          dist: bd,
          px: (projV.x + 1) / 2 * rect.width,
          py: (1 - projV.y) / 2 * rect.height
        });
      }

      labelCand.sort(function (a, b) { return a.dist - b.dist; });

      var shown = 0;
      var placed = [];
      for (var k = 0; k < labelCand.length && shown < limit; k++) {
        var c = labelCand[k];
        // 与已放标签的屏幕距离小于 46px 就当重叠，跳过
        var clash = false;
        for (var q = 0; q < placed.length; q++) {
          if (Math.abs(placed[q].px - c.px) < 52 && Math.abs(placed[q].py - c.py) < 26) { clash = true; break; }
        }
        if (clash) { c.el.style.display = 'none'; continue; }
        placed.push(c);
        c.el.style.display = 'flex';
        c.el.style.transform = 'translate(-50%,-100%) translate(' +
          c.px.toFixed(1) + 'px,' + c.py.toFixed(1) + 'px)';
        c.el.style.opacity = '1';
        shown++;
      }
      for (; k < labelCand.length; k++) labelCand[k].el.style.display = 'none';
    }

    // ---------- 主循环 ----------
    function tick() {
      if (disposed) return;
      raf = global.requestAnimationFrame(tick);
      clock.getDelta();
      var t = clock.elapsedTime;

      view.target.lerp(goal.target, 0.14);
      view.radius += (goal.radius - view.radius) * 0.14;
      view.theta += (goal.theta - view.theta) * 0.14;
      view.phi += (goal.phi - view.phi) * 0.14;
      applyCamera();

      if (ringGroup.visible) {
        var pulse = 0.5 + Math.sin(t * 3.0) * 0.5;
        ringMat.opacity = 0.60 + pulse * 0.34;
        haloMat.opacity = 0.09 + pulse * 0.11;
        var s = ringBase * (1 + pulse * 0.03);
        ringGroup.scale.set(s, 1, s);
      }

      shell.updateForCamera(camera, view.target);
      window.__cam3d = camera; window.__goal = goal;
      updateLabels();
      renderer.render(scene, camera);
    }

    function resize() {
      var w = canvas.clientWidth || (canvas.parentElement && canvas.parentElement.clientWidth) || 1;
      var h = canvas.clientHeight || (canvas.parentElement && canvas.parentElement.clientHeight) || 1;
      renderer.setSize(w, h, false);
      camera.aspect = w / h;
      camera.updateProjectionMatrix();
    }

    // ---------- 启动 ----------
    data.words.forEach(function (w) { wordIndex[w.id] = w; });

    canvas.addEventListener('pointerdown', onDown);
    canvas.addEventListener('pointermove', onMove);
    canvas.addEventListener('pointerup', onUp);
    canvas.addEventListener('pointercancel', onUp);
    canvas.addEventListener('wheel', onWheel, { passive: false });
    canvas.addEventListener('touchstart', onTouchStart, { passive: true });
    canvas.addEventListener('touchmove', onTouchMove, { passive: false });
    canvas.addEventListener('touchend', onTouchEnd, { passive: true });

    resize();
    applyCamera();
    tick();
    loadModels();

    return {
      resize: resize,
      applyView: applyView,
      setFloors: setFloors,
      renderNow: function () { renderer.render(scene, camera); },
      pause: function () { if (raf) { global.cancelAnimationFrame(raf); raf = 0; } },
      resume: function () { if (!disposed && !raf) tick(); },
      focusWord: focusWord,
      setLabels: setLabels,
      marked: function (wordId) { return placeRing(wordId); },
      unmark: function () { ringGroup.visible = false; },
      placementsByWord: placementsByWord,
      itemAnchors: itemAnchors,
      buildLabelsAfterLoad: buildLabels,
      onLoaded: function (fn) { extraGroups.push(fn); },
      pickWord: function (wordId) {
        var anchors = placementsByWord[wordId];
        if (!anchors || !anchors.length) return '';
        var a = anchors[0];
        var size = wordSize(a.part);
        var v = new T.Vector3(a.x, layout.resolveY(a) + (size.h || 0.5) / 2, a.z).project(camera);
        var rect = canvas.getBoundingClientRect();
        var hit = pickAt(rect.left + (v.x + 1) / 2 * rect.width, rect.top + (1 - v.y) / 2 * rect.height);
        return hit ? hit.wordId : '';
      },
      stats: function () {
        return {
          draws: renderer.info.render.calls,
          triangles: renderer.info.render.triangles,
          words: data.words.length,
          floors: 2,
          visibleFloors: (shell.floor1.visible ? 1 : 0) + (shell.floor2.visible ? 1 : 0),
          pickables: pickables.length,
          failed: loadFailed.length
        };
      },
      dispose: function () {
        disposed = true;
        if (raf) global.cancelAnimationFrame(raf);
        canvas.removeEventListener('pointerdown', onDown);
        canvas.removeEventListener('pointermove', onMove);
        canvas.removeEventListener('pointerup', onUp);
        canvas.removeEventListener('pointercancel', onUp);
        canvas.removeEventListener('wheel', onWheel);
        canvas.removeEventListener('touchstart', onTouchStart);
        canvas.removeEventListener('touchmove', onTouchMove);
        canvas.removeEventListener('touchend', onTouchEnd);
        if (renderer.dispose) renderer.dispose();
      }
    };
  }

  global.WordRoomScene = { create: create };
})(typeof window !== 'undefined' ? window : globalThis);
