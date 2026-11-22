(function (global) {
  'use strict';

  var T = global.THREE;
  var doc = global.document;
  var MANIFEST = global.ChristmasModelManifest || [];
  var DATA = global.ChristmasData || { objects: [], byId: {}, groups: {} };
  var TERRAIN_ASSET_ID = 'christmas-village-terrain-662c58';

  var canvas = null;
  var renderer = null;
  var scene = null;
  var camera = null;
  var clock = null;
  var loader = null;

  var models = {};        // assetId -> THREE.Group
  var wordRoots = {};     // wordId -> THREE.Object3D (primary instance)
  var wordById = DATA.byId || {};
  var manifestById = {};
  for (var mi = 0; mi < MANIFEST.length; mi++) {
    manifestById[MANIFEST[mi].id] = MANIFEST[mi];
  }
  var terrainRoot = null;
  var ready = false;
  var mixers = [];
  var mixerByAsset = {};
  var clipsByAsset = {};
  var moving = [];
  var rafId = 0;
  var mode = { failReason: '' };

  var raycaster = new T.Raycaster();
  var pointer = new T.Vector2();
  var tmpVec = new T.Vector3();

  var camTween = null;
  var selectedId = null;
  var selectionRing = null;
  var selectionRingY = 0.06;
  var fatalReported = false;
  var orbit = { target: new T.Vector3(0, 0, 0), radius: 140, theta: 0.8, phi: 0.9 };
  var pointers = {};
  var pinchDist = 0;
  var labelsOn = false;
  var labelEls = {};
  var labelLayer = null;

  // 五个镜头分区。具体数值在 Task 6 按真机观感调整。
  var VIEWS = {
    overview: { target: [0, 0, 0], position: [95, 62, 98] },
    plaza_zone: { target: [-1, 0, -1], position: [12, 20, 18] },
    tree_lot_zone: { target: [4, 2, -24], position: [20, 16, -8] },
    snow_play_zone: { target: [-20, 0, -29], position: [-5, 13, -14] },
    lights_zone: { target: [20, 0, 10], position: [34, 14, 30] }
  };

  function $(id) { return doc.getElementById(id); }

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

  function patchMaterial(mesh, mat) {
    mesh.material = mat;
    mesh.frustumCulled = true;
    mesh.castShadow = false;
    mesh.receiveShadow = false;
  }

  /** Collapse a static model's sub-meshes into one draw call. */
  function mergeStaticMeshes(root, mat) {
    root.updateMatrixWorld(true);
    var meshes = [];
    root.traverse(function (n) { if (n.isMesh && !n.isSkinnedMesh) meshes.push(n); });
    if (meshes.length < 2) return;

    var totalV = 0;
    var totalI = 0;
    var i;
    for (i = 0; i < meshes.length; i++) {
      var g0 = meshes[i].geometry;
      if (!g0 || !g0.attributes.position || !g0.attributes.color) return;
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
        C[(vOff + k) * 3] = col.getX(k);
        C[(vOff + k) * 3 + 1] = col.getY(k);
        C[(vOff + k) * 3 + 2] = col.getZ(k);
      }
      if (geo.index) {
        var idx = geo.index;
        for (var j = 0; j < idx.count; j++) I[iOff + j] = idx.getX(j) + vOff;
        iOff += idx.count;
      } else {
        for (var q = 0; q < pos.count; q++) I[iOff + q] = q + vOff;
        iOff += pos.count;
      }
      vOff += pos.count;
    }

    var merged = new T.BufferGeometry();
    merged.setAttribute('position', new T.BufferAttribute(P, 3));
    merged.setAttribute('color', new T.BufferAttribute(C, 3));
    merged.setIndex(new T.BufferAttribute(I, 1));
    merged.computeBoundingSphere();

    for (i = 0; i < meshes.length; i++) {
      var parent = meshes[i].parent;
      if (parent) parent.remove(meshes[i]);
    }
    var single = new T.Mesh(merged, mat);
    single.userData.merged = true;
    root.add(single);
  }

  function tagWord(root, wordId) {
    if (!wordId) return;
    root.userData.wordId = wordId;
    root.traverse(function (node) {
      node.userData.wordId = wordId;
    });
    if (!wordRoots[wordId]) wordRoots[wordId] = root;
  }

  function prepare(gltf, entry) {
    var root = gltf.scene;
    root.name = entry.id;
    root.updateMatrixWorld(true);
    var hasSkin = false;
    root.traverse(function (node) { if (node.isSkinnedMesh) hasSkin = true; });
    var mat = createMaterial(hasSkin);
    root.traverse(function (node) {
      if (node.isMesh) patchMaterial(node, mat);
    });
    if (!hasSkin && (!gltf.animations || gltf.animations.length === 0)) {
      mergeStaticMeshes(root, mat);
    }
    if (entry.wordId) tagWord(root, entry.wordId);
    if (gltf.animations && gltf.animations.length > 0) {
      var mixer = new T.AnimationMixer(root);
      var clip = T.AnimationClip.findByName(gltf.animations, 'Idle') || gltf.animations[0];
      if (clip) mixer.clipAction(clip).play();
      mixers.push({ mixer: mixer, root: root });
      mixerByAsset[entry.id] = mixer;
      clipsByAsset[entry.id] = gltf.animations;
      root.userData.hasAnim = true;
    }
    models[entry.id] = root;
    return root;
  }

  function loadAll(onProgress, onReady, onError) {
    var total = MANIFEST.length;
    var done = 0;
    var failed = [];
    var queue = MANIFEST.slice();
    var active = 0;
    var CONCURRENCY = 6;

    if (total === 0) { onError('manifest-empty'); return; }

    function finish(e, err) {
      done += 1;
      onProgress(done, total);
      if (err) failed.push(e.id + ': ' + err);
      if (done >= total) {
        ready = true;
        if (failed.length > 0) {
          mode.failReason = failed.join('; ');
          console.error('ChristmasScene load failures: ' + mode.failReason);
          onError(mode.failReason);
        } else {
          onReady();
        }
      } else {
        pump();
      }
    }

    var FAILTEST = /[?&]failtest=1/.test(global.location.search);

    function parseOne(entry, cb) {
      if (FAILTEST && entry.id === MANIFEST[0].id) {
        cb('failtest: injected parse failure');
        return;
      }
      try {
        loader.parse(
          base64ToArrayBuffer(global.CHRISTMAS_MODELS[entry.id]),
          '',
          function (gltf) { prepare(gltf, entry); cb(null); },
          function (err) { cb(err && err.message ? err.message : String(err)); }
        );
      } catch (e) {
        cb(e.message);
      }
    }

    function pump() {
      while (active < CONCURRENCY && queue.length > 0) {
        (function (entry) {
          active += 1;
          loadScript(entry.file).then(function () {
            active -= 1;
            if (!global.CHRISTMAS_MODELS || !global.CHRISTMAS_MODELS[entry.id]) {
              finish(entry, 'missing base64 data');
              return;
            }
            parseOne(entry, function (err) { finish(entry, err); });
          }, function () {
            active -= 1;
            finish(entry, 'script load failed');
          });
        })(queue.shift());
      }
    }

    pump();
  }

  // ---------------- world helpers ----------------

  function addModel(assetId, x, y, z, rotY, scale, wordId) {
    var root = models[assetId];
    if (!root) return null;
    root.position.set(x, y, z);
    root.rotation.y = rotY || 0;
    if (scale) root.scale.setScalar(scale);
    if (wordId) tagWord(root, wordId);
    scene.add(root);
    return root;
  }

  function place(assetId, x, y, z, rotY, scale, wordId) {
    var root = models[assetId];
    if (!root) return null;
    var obj = root.clone(true);
    obj.position.set(x, y, z);
    obj.rotation.y = rotY || 0;
    if (scale) obj.scale.setScalar(scale);
    if (wordId) {
      tagWord(obj, wordId);
    } else {
      // clone(true) deep-copies userData, so a decoration would inherit the
      // source word's tag and stay clickable. Strip it from the whole subtree.
      obj.traverse(function (node) {
        if (node.userData) delete node.userData.wordId;
      });
    }
    scene.add(obj);
    return obj;
  }

  function setClip(assetId, name) {
    var mixer = mixerByAsset[assetId];
    var clips = clipsByAsset[assetId];
    if (!mixer || !clips) return;
    mixer.stopAllAction();
    var clip = T.AnimationClip.findByName(clips, name);
    if (clip) mixer.clipAction(clip).play();
  }

  /** Terrain height at world (x, z). The terrain GLB already carries its own
   *  [-384, -14, -128] root translation, so no extra offset is applied. */
  function groundAt(x, z) {
    if (!terrainRoot) return 0;
    scene.updateMatrixWorld(true);
    raycaster.set(new T.Vector3(x, 60, z), new T.Vector3(0, -1, 0));
    var hits = raycaster.intersectObject(terrainRoot, true);
    if (hits.length > 0) return hits[0].point.y;
    console.warn('ChristmasScene groundAt miss', x, z);
    return 0;
  }

  // ---------------- world ----------------

  function buildWorld() {
    scene.updateMatrixWorld(true);
    var terrain = models[TERRAIN_ASSET_ID];
    if (terrain) {
      // 原样添加：根节点已自带世界平移。
      scene.add(terrain);
      terrainRoot = terrain;
      scene.updateMatrixWorld(true);
    } else {
      console.warn('ChristmasScene terrain model missing');
    }
    buildLayout();
    buildSelectionRing();
    buildLabels();
  }

  /** Task 6 fills this with the village layout and ambient motion. */
  function buildLayout() {
    placeVillage();
    buildSnow();
    buildMotions();
  }

  /** Place one word at world (x, z); y and scale come from the terrain + manifest. */
  function placeWord(assetId, wordId, x, z, rotY) {
    var entry = manifestById[assetId];
    var scale = entry && entry.scale ? entry.scale : 1;
    var y = groundAt(x, z);
    return addModel(assetId, x, y, z, rotY || 0, scale, wordId);
  }

  /** Non-clickable decoration clone. Static assets only. */
  function decorate(assetId, x, z, rotY, scale) {
    return place(assetId, x, groundAt(x, z), z, rotY || 0, scale || 1, null);
  }

  function placeVillage() {
    // ---- plaza (18m flat area centred at -1,-1) ----
    placeWord('gingerbread-house-8b9049', 'gingerbread_house', -7, -7, 0.4);
    placeWord('candy-cane-arch-c17ce3', 'candy_cane_arch', 7, -7, -Math.PI / 4);
    placeWord('hot-cocoa-stand-884f36', 'hot_cocoa_stand', -10, 9, Math.PI / 2);
    placeWord('north-pole-sign-post-a91f4d', 'north_pole_sign', -10, 2, Math.PI / 6);
    placeWord('north-pole-treat-table-91a6e4', 'treat_table', 4, 8.5, -0.2);
    placeWord('elf-wrapping-table-96c704', 'wrapping_table', 10, -6, 0.5);

    placeWord('santa-0e0332', 'santa', 0, -1, 0);
    placeWord('mrs-claus-e8be40', 'mrs_claus', -2, -1, 0.3);
    placeWord('elf-toymaker-6f2ad7', 'elf_toymaker', 2, -1, -0.4);
    placeWord('elf-carrying-presents-d2dda9', 'elf_with_presents', 3, 0.5, -0.8);
    placeWord('caroler-e0234a', 'caroler', -1, -3, Math.PI / 2);
    setClip('caroler-e0234a', 'Walk');

    placeWord('big-wrapped-present-57b639', 'present', 0, 4, 0.2);
    placeWord('wrapped-present-pile-b2ddd9', 'present_pile', 1.6, 3.8, -0.3);
    placeWord('sack-of-toys-c53e9e', 'sack_of_toys', -2.5, 3.0, 0.6);
    placeWord('candy-cane-path-markers-2310e4', 'candy_cane_markers', 8.5, 1.5, 0.2);

    placeWord('reindeer-20ef93', 'reindeer', 6.2, 0, Math.PI / 2);
    placeWord('santa-s-sleigh-f1a047', 'sleigh', 5.4, 0.6, Math.PI / 2);
    setClip('reindeer-20ef93', 'Walk');

    // ---- tree lot (flat area at 4,-24) ----
    placeWord('a-frame-cut-tree-7bb743', 'tree_rack', 4, -24, 0);
    placeWord('front-yard-fir-tree-0a278d', 'christmas_tree', 4, -27.2, 0.2);
    placeWord('cut-fir-in-a-21d18a', 'potted_tree', 7.2, -24, -0.3);
    placeWord('netted-tree-bundle-1bd759', 'tree_bundle', 1.1, -24, 0.4);
    placeWord('parent-carrying-a-cut-b77909', 'parent', 4, -21, Math.PI);
    setClip('parent-carrying-a-cut-b77909', 'Walk');

    // ---- snow playground (north-west flat at -20,-30) ----
    placeWord('kids-snow-fort-c31153', 'snow_fort', -20, -30, 0.3);
    placeWord('snowman-18c02d', 'snowman', -22, -27, 0.2);
    placeWord('wooden-runner-sled-30bcc1', 'sled', -18, -28, -0.8);
    placeWord('two-seat-toboggan-09392b', 'toboggan', -17, -31, -0.4);
    placeWord('snow-shovel-4196ff', 'snow_shovel', -24, -34, 0.9);
    placeWord('kid-in-a-puffy-c6164a', 'kid', -19, -26, Math.PI / 2);
    setClip('kid-in-a-puffy-c6164a', 'Walk');

    // ---- lights path (east edge) ----
    placeWord('light-up-wireframe-reindeer-8627df', 'light_reindeer', 13, -6, 0.7);
    placeWord('garland-lamp-post-af02f0', 'lamp_post', 11, 6, 0);
    placeWord('roofline-string-light-run-fa1160', 'string_lights', 13, 2, Math.PI / 2);
    placeWord('letters-to-santa-mailbox-f223e5', 'mailbox', 10, 10, 0.2);
    placeWord('giant-lawn-ornament-ball-a92ef6', 'ornament_ball', 15, -2, 0);

    // ---- non-clickable decoration: fill the plaza edges ----
    var i;
    for (i = 0; i < 8; i++) {
      // Skip the two trees that would grow through the gingerbread house / arch.
      if (i === 5 || i === 7) continue;
      var a = (i / 8) * Math.PI * 2;
      decorate('front-yard-fir-tree-0a278d', Math.cos(a) * 10.5, Math.sin(a) * 10.5 - 1, a, 0.9);
    }
    decorate('garland-lamp-post-af02f0', 9, -3, 0, 1);
    decorate('garland-lamp-post-af02f0', -8, -4, 0, 1);
    decorate('candy-cane-path-markers-2310e4', 9, 4, 0.3, 1.2);
    decorate('candy-cane-path-markers-2310e4', -9, 4, -0.3, 1.2);
  }

  function buildSnow() {
    var layer = $('snowLayer');
    if (!layer) return;
    for (var i = 0; i < 26; i++) {
      var flake = doc.createElement('span');
      flake.className = 'snowflake';
      flake.style.left = (Math.random() * 100).toFixed(1) + '%';
      flake.style.width = flake.style.height = (3 + Math.random() * 4).toFixed(0) + 'px';
      flake.style.opacity = (0.4 + Math.random() * 0.5).toFixed(2);
      flake.style.animationDuration = (5 + Math.random() * 6).toFixed(1) + 's';
      flake.style.animationDelay = (-Math.random() * 10).toFixed(1) + 's';
      layer.appendChild(flake);
    }
  }

  /** Yaw that makes a +Z-facing model look along (dx, dz). */
  function facingYaw(dx, dz) {
    return Math.atan2(dx, dz);
  }

  function buildMotions() {
    // Reindeer + sleigh circle the plaza.
    var reindeer = wordRoots['reindeer'];
    var sleigh = wordRoots['sleigh'];
    if (reindeer && sleigh) {
      var angle = 0;
      var radius = 6.4;
      // The ring lies on the flat plaza; sample its height once instead of
      // raycasting the 25k-triangle terrain twice per frame.
      var loopY = groundAt(0, 0);
      moving.push(function (dt) {
        angle += dt * 0.22;
        var x = Math.cos(angle) * radius;
        var z = Math.sin(angle) * radius;
        reindeer.position.set(x, loopY, z);
        reindeer.rotation.y = facingYaw(-Math.sin(angle), Math.cos(angle));
        var bx = Math.cos(angle - 0.62) * radius;
        var bz = Math.sin(angle - 0.62) * radius;
        sleigh.position.set(bx, loopY, bz);
        sleigh.rotation.y = facingYaw(-Math.sin(angle - 0.62), Math.cos(angle - 0.62));
      });
    }

    // Caroler walks back and forth across the plaza.
    var caroler = wordRoots['caroler'];
    if (caroler) {
      var cDir = 1;
      moving.push(function (dt) {
        caroler.position.x += dt * 0.8 * cDir;
        caroler.rotation.y = facingYaw(cDir, 0);
        if (caroler.position.x > 1) cDir = -1;
        if (caroler.position.x < -1) cDir = 1;
      });
    }

    // Kid plays near the snow fort.
    var kid = wordRoots['kid'];
    if (kid) {
      var kDir = 1;
      moving.push(function (dt) {
        kid.position.z += dt * 0.7 * kDir;
        kid.rotation.y = facingYaw(0, kDir);
        if (kid.position.z > -24) kDir = -1;
        if (kid.position.z < -29) kDir = 1;
      });
    }

    // Parent carries the tree around the tree lot.
    var parent = wordRoots['parent'];
    if (parent) {
      var pDir = 1;
      moving.push(function (dt) {
        parent.position.x += dt * 0.6 * pDir;
        parent.rotation.y = facingYaw(pDir, 0);
        if (parent.position.x > 6.5) pDir = -1;
        if (parent.position.x < 1.5) pDir = 1;
      });
    }
  }

  function buildSelectionRing() {
    var geo = new T.RingGeometry(1.6, 2.3, 40);
    var mat = new T.MeshBasicMaterial({ color: 0xc0392b, transparent: true, opacity: 0.85, side: T.DoubleSide, depthWrite: false });
    selectionRing = new T.Mesh(geo, mat);
    selectionRing.rotation.x = -Math.PI / 2;
    selectionRing.visible = false;
    scene.add(selectionRing);
  }

  function buildLabels() {
    labelLayer = $('labelLayer');
    if (!labelLayer) return;
    for (var i = 0; i < DATA.objects.length; i++) {
      var o = DATA.objects[i];
      var el = doc.createElement('div');
      el.className = 'christmas-label';
      el.textContent = o.word;
      el.hidden = true;
      labelLayer.appendChild(el);
      labelEls[o.id] = el;
    }
  }

  function setLabels(on) {
    labelsOn = !!on;
    if (labelLayer) labelLayer.hidden = !labelsOn;
    if (!labelsOn) {
      for (var id in labelEls) if (labelEls[id]) labelEls[id].hidden = true;
    }
  }

  function updateLabels() {
    if (!labelsOn || !labelLayer) return;
    var rect = canvas.getBoundingClientRect();
    for (var i = 0; i < DATA.objects.length; i++) {
      var o = DATA.objects[i];
      var root = wordRoots[o.id];
      var el = labelEls[o.id];
      if (!root || !el) continue;
      root.getWorldPosition(tmpVec);
      tmpVec.y += 2.4;
      tmpVec.project(camera);
      if (tmpVec.z > 1 || tmpVec.z < -1) { el.hidden = true; continue; }
      var x = (tmpVec.x * 0.5 + 0.5) * rect.width;
      var y = (-tmpVec.y * 0.5 + 0.5) * rect.height;
      if (x < -40 || x > rect.width + 40 || y < -20 || y > rect.height + 20) { el.hidden = true; continue; }
      el.hidden = false;
      el.style.transform = 'translate(' + x + 'px,' + y + 'px) translate(-50%,-100%)';
    }
  }

  // ---------------- camera ----------------

  function setView(focus) {
    var v = VIEWS[focus] || VIEWS.overview;
    var t = new T.Vector3(v.target[0], v.target[1], v.target[2]);
    var p = new T.Vector3(v.position[0], v.position[1], v.position[2]);
    var off = p.sub(t);
    if (camera.aspect < 1) off.multiplyScalar(1.7);
    tweenCamera([t.x + off.x, t.y + off.y, t.z + off.z], v.target);
  }

  function focusParams(root) {
    var bbox = new T.Box3().setFromObject(root);
    var center = bbox.getCenter(new T.Vector3());
    var size = bbox.getSize(new T.Vector3());
    var radius = Math.max(size.x, size.z) * 0.5;
    var dist = Math.min(90, Math.max(5, radius * 2.2));
    var height = Math.max(3, Math.min(40, radius * 1.4));
    var targetY = center.y + size.y * 0.2;
    if (camera.aspect < 1) {
      dist *= 1.45;
      height *= 1.15;
      targetY -= dist * 0.18;
    }
    return {
      target: [center.x, targetY, center.z],
      pos: [center.x + dist * 0.75, center.y + height, center.z + dist * 0.75],
      center: center
    };
  }

  function focusWord(wordId) {
    var root = wordRoots[wordId];
    if (!root) return;
    selectedId = wordId;
    var f = focusParams(root);
    tweenCamera(f.pos, f.target);
    if (selectionRing) {
      selectionRing.visible = true;
      selectionRingY = groundAt(f.center.x, f.center.z) + 0.06;
      selectionRing.position.set(f.center.x, selectionRingY, f.center.z);
    }
  }

  function applyCameraNow(pos, target) {
    camTween = null;
    camera.position.set(pos[0], pos[1], pos[2]);
    camera.userData.target = new T.Vector3(target[0], target[1], target[2]);
    camera.lookAt(camera.userData.target);
    syncOrbitFromCamera();
    if (renderer && scene) renderer.render(scene, camera);
  }

  function syncOrbitFromCamera() {
    var t = camera.userData.target || new T.Vector3(0, 0, 0);
    var d = camera.position.clone().sub(t);
    var r = d.length();
    if (r < 0.001) return;
    orbit.target.copy(t);
    orbit.radius = r;
    orbit.phi = Math.acos(Math.max(-1, Math.min(1, d.y / r)));
    orbit.theta = Math.atan2(d.x, d.z);
  }

  function applyOrbit() {
    var sp = Math.sin(orbit.phi);
    var cp = Math.cos(orbit.phi);
    camera.position.set(
      orbit.target.x + orbit.radius * sp * Math.sin(orbit.theta),
      orbit.target.y + orbit.radius * cp,
      orbit.target.z + orbit.radius * sp * Math.cos(orbit.theta)
    );
    camera.lookAt(orbit.target);
    camera.userData.target = orbit.target.clone();
  }

  function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)); }

  function pointerCount() {
    var n = 0;
    for (var k in pointers) if (pointers[k]) n += 1;
    return n;
  }

  function wireOrbit() {
    if (!canvas) return;
    canvas.addEventListener('pointerdown', function (e) {
      if (canvas.setPointerCapture) {
        try { canvas.setPointerCapture(e.pointerId); } catch (_e) { /* ignore */ }
      }
      pointers[e.pointerId] = { x: e.clientX, y: e.clientY };
      camTween = null;
      syncOrbitFromCamera();
      if (pointerCount() === 2) pinchDist = pinchDistance();
    });
    canvas.addEventListener('pointermove', function (e) {
      var p = pointers[e.pointerId];
      if (!p) return;
      var dx = e.clientX - p.x;
      var dy = e.clientY - p.y;
      p.x = e.clientX;
      p.y = e.clientY;
      var count = pointerCount();
      if (count === 1) {
        orbit.theta -= dx * 0.006;
        orbit.phi = clamp(orbit.phi - dy * 0.005, 0.12, 1.5);
        applyOrbit();
      } else if (count === 2) {
        var d = pinchDistance();
        if (pinchDist > 0 && d > 0) {
          orbit.radius = clamp(orbit.radius * (pinchDist / d), 8, 420);
          applyOrbit();
        }
        pinchDist = d;
      }
    });
    function release(e) {
      delete pointers[e.pointerId];
      if (pointerCount() < 2) pinchDist = 0;
    }
    canvas.addEventListener('pointerup', release);
    canvas.addEventListener('pointercancel', release);
    canvas.addEventListener('wheel', function (e) {
      e.preventDefault();
      camTween = null;
      syncOrbitFromCamera();
      orbit.radius = clamp(orbit.radius * Math.exp(e.deltaY * 0.0012), 8, 420);
      applyOrbit();
    }, { passive: false });
  }

  function pinchDistance() {
    var ids = [];
    for (var k in pointers) if (pointers[k]) ids.push(pointers[k]);
    if (ids.length < 2) return 0;
    var dx = ids[0].x - ids[1].x;
    var dy = ids[0].y - ids[1].y;
    return Math.sqrt(dx * dx + dy * dy);
  }

  function setViewInstant(focus) {
    var v = VIEWS[focus] || VIEWS.overview;
    var t = new T.Vector3(v.target[0], v.target[1], v.target[2]);
    var p = new T.Vector3(v.position[0], v.position[1], v.position[2]);
    var off = p.sub(t);
    if (camera.aspect < 1) off.multiplyScalar(1.7);
    applyCameraNow([t.x + off.x, t.y + off.y, t.z + off.z], v.target);
  }

  function focusWordInstant(wordId) {
    var root = wordRoots[wordId];
    if (!root) return;
    var f = focusParams(root);
    applyCameraNow(f.pos, f.target);
    if (selectionRing) {
      selectionRing.visible = true;
      selectionRingY = groundAt(f.center.x, f.center.z) + 0.06;
      selectionRing.position.set(f.center.x, selectionRingY, f.center.z);
    }
  }

  function tweenCamera(pos, target) {
    camTween = {
      t: 0,
      fromPos: camera.position.clone(),
      fromTarget: currentTarget(),
      toPos: new T.Vector3(pos[0], pos[1], pos[2]),
      toTarget: new T.Vector3(target[0], target[1], target[2])
    };
  }

  function currentTarget() {
    return camera.userData.target ? camera.userData.target.clone() : new T.Vector3(0, 0, 0);
  }

  function updateCamera(dt) {
    if (!camTween) return;
    camTween.t = Math.min(1, camTween.t + dt / 0.7);
    var e = camTween.t < 0.5
      ? 2 * camTween.t * camTween.t
      : 1 - Math.pow(-2 * camTween.t + 2, 2) / 2;
    camera.position.lerpVectors(camTween.fromPos, camTween.toPos, e);
    var tgt = new T.Vector3().lerpVectors(camTween.fromTarget, camTween.toTarget, e);
    camera.lookAt(tgt);
    camera.userData.target = tgt;
    if (camTween.t >= 1) {
      camTween = null;
      syncOrbitFromCamera();
    }
  }

  // ---------------- lifecycle ----------------

  function init() {
    canvas = $('stageCanvas');
    canvas.addEventListener('webglcontextlost', function (e) {
      e.preventDefault();
      reportFatal('webgl-context-lost');
    }, false);
    renderer = new T.WebGLRenderer({ canvas: canvas, antialias: true, alpha: false });
    renderer.setPixelRatio(Math.min(global.devicePixelRatio || 1, 2));
    renderer.setSize(canvas.clientWidth || 1, canvas.clientHeight || 1, false);
    renderer.outputEncoding = T.sRGBEncoding;
    scene = new T.Scene();
    scene.background = new T.Color(0xdfeefc);
    scene.fog = new T.Fog(0xeaf3fb, 160, 520);
    camera = new T.PerspectiveCamera(45, 1, 0.2, 2000);
    camera.position.set(95, 62, 98);
    camera.userData.target = new T.Vector3(0, 0, 0);
    camera.lookAt(camera.userData.target);
    clock = new T.Clock();
    loader = new T.GLTFLoader();
    createLights();
    global.addEventListener('resize', resize);
    resize();
    wireOrbit();
    syncOrbitFromCamera();
  }

  function createLights() {
    var hemi = new T.HemisphereLight(0xffffff, 0x9aa7b5, 1.0);
    hemi.position.set(0, 200, 0);
    scene.add(hemi);
    var sun = new T.DirectionalLight(0xfff4e6, 0.8);
    sun.position.set(-90, 130, 70);
    scene.add(sun);
    var fill = new T.DirectionalLight(0xcfe4f2, 0.35);
    fill.position.set(110, 70, -90);
    scene.add(fill);
  }

  function resize() {
    if (!renderer || !canvas) return;
    var w = canvas.clientWidth || 1;
    var h = canvas.clientHeight || 1;
    renderer.setSize(w, h, false);
    camera.aspect = w / h;
    camera.updateProjectionMatrix();
  }

  function loop() {
    rafId = global.requestAnimationFrame(loop);
    var dt = Math.min(clock.getDelta(), 0.1);
    if (!(dt > 0)) dt = 0.016;
    for (var i = 0; i < mixers.length; i++) mixers[i].mixer.update(dt);
    for (var j = 0; j < moving.length; j++) moving[j](dt);
    updateCamera(dt);
    if (selectedId && selectionRing && wordRoots[selectedId]) {
      wordRoots[selectedId].getWorldPosition(tmpVec);
      selectionRing.position.x = tmpVec.x;
      selectionRing.position.z = tmpVec.z;
    }
    updateLabels();
    try {
      renderer.render(scene, camera);
    } catch (e) {
      reportFatal('render: ' + (e && e.message ? e.message : e));
    }
  }

  function reportFatal(reason) {
    if (fatalReported) return;
    fatalReported = true;
    console.error('ChristmasScene fatal: ' + reason);
    if (global.ChristmasApp && global.ChristmasApp.reportFatal) {
      global.ChristmasApp.reportFatal(reason);
    }
  }

  function start() {
    if (rafId === 0) loop();
  }

  function getWordRoot(wordId) { return wordRoots[wordId] || null; }

  function pick(clientX, clientY) {
    if (!canvas) return null;
    var rect = canvas.getBoundingClientRect();
    pointer.x = ((clientX - rect.left) / rect.width) * 2 - 1;
    pointer.y = -((clientY - rect.top) / rect.height) * 2 + 1;
    raycaster.setFromCamera(pointer, camera);
    var hits = raycaster.intersectObjects(scene.children, true);
    for (var i = 0; i < hits.length; i++) {
      var node = hits[i].object;
      while (node) {
        if (node.userData && node.userData.wordId) return node.userData.wordId;
        node = node.parent;
      }
    }
    return null;
  }

  function stats() {
    var meshes = 0;
    var tris = 0;
    scene.traverse(function (o) {
      if (o.isMesh) {
        meshes += 1;
        var g = o.geometry;
        tris += (g.index ? g.index.count : g.attributes.position.count) / 3;
      }
    });
    return {
      meshes: meshes,
      triangles: Math.round(tris),
      drawCalls: renderer ? renderer.info.render.calls : 0
    };
  }

  global.ChristmasScene = {
    init: init,
    start: start,
    loadAll: loadAll,
    buildWorld: buildWorld,
    setView: setView,
    focusWord: focusWord,
    setLabels: setLabels,
    setViewInstant: setViewInstant,
    focusWordInstant: focusWordInstant,
    addModel: addModel,
    place: place,
    setClip: setClip,
    groundAt: groundAt,
    facingYaw: facingYaw,
    getWordRoot: getWordRoot,
    selectionRingY: function () { return selectionRing ? selectionRing.position.y : -1; },
    pick: pick,
    stats: stats,
    scene: function () { return scene; },
    camera: function () { return camera; },
    wordById: function () { return wordById; }
  };
})(typeof window !== 'undefined' ? window : globalThis);
