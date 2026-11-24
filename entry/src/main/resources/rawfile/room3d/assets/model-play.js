// 小词屋 · 单词「玩一玩」独立模型台
// 配置驱动：bookcase 程序化；bathtub / bed 用真实 GLB + 各自的动作。
(function (global) {
  'use strict';

  var T = global.THREE;
  var doc = global.document;

  var SENT = {
    bookBase: { en: 'This is a bookcase.', zh: '这是一个书架。' },
    bathBase: { en: 'This is a bathtub.', zh: '这是一个浴缸。' },
    bedBase: { en: 'This is a bed.', zh: '这是一张床。' },
    doorOpen: { en: 'Open the door.', zh: '打开柜门。' },
    doorClose: { en: 'Close the door.', zh: '关上柜门。' },
    fill: { en: 'Fill the shelves with books.', zh: '把书放上书架。' },
    empty: { en: 'Take the books off the shelves.', zh: '把书从书架上拿下来。' },
    add: { en: 'Add a shelf.', zh: '加一层书架。' },
    remove: { en: 'Remove a shelf.', zh: '减少一层书架。' },
    color: { en: 'Change the color.', zh: '换一个颜色。' },
    tapOn: { en: 'Turn on the tap.', zh: '打开水龙头。' },
    tapOff: { en: 'Turn off the tap.', zh: '关上水龙头。' },
    bubblesOn: { en: 'Add bubbles.', zh: '加点泡泡。' },
    bubblesOff: { en: 'Pop the bubbles.', zh: '把泡泡收起来。' },
    towelOff: { en: 'Take the towel.', zh: '拿毛巾。' },
    towelOn: { en: 'Hang the towel.', zh: '把毛巾挂回去。' },
    waterColor: { en: 'Change the water color.', zh: '换一个水的颜色。' },
    make: { en: 'Make the bed.', zh: '把床铺好。' },
    mess: { en: 'Mess up the bed.', zh: '把床弄乱。' },
    blanketUp: { en: 'Pull up the blanket.', zh: '盖好被子。' },
    blanketDown: { en: 'Fold the blanket.', zh: '掀开被子。' },
    pillowsUp: { en: 'Fluff the pillows.', zh: '拍松枕头。' },
    pillowsDown: { en: 'Squash the pillows.', zh: '压扁枕头。' },
    blanketColor: { en: 'Change the blanket color.', zh: '换一个被子的颜色。' }
  };

  var BOOK_PALETTES = [
    { wood: 0xD9BE93, side: 0xC9A87A, books: [0xC65A3E, 0x3E7C86, 0x7E9179, 0xD9A02B, 0x7A4A5E, 0x5B8551] },
    { wood: 0xC08A5A, side: 0xA97448, books: [0x8C3B2E, 0x2F5F66, 0x6A7A5C, 0xB77A20, 0x6B3B4D, 0x4A6B42] },
    { wood: 0xA9BCA6, side: 0x8FA48D, books: [0x9C4A38, 0x376E76, 0x6E8468, 0xC08A2A, 0x6E4658, 0x527A4C] }
  ];
  var BATH_PALETTES = [
    { water: 0x6FC3D9 }, { water: 0x7BBE9A }, { water: 0xE2A3C4 }
  ];
  var BED_PALETTES = [
    { duvet: 0xF2E8D8 }, { duvet: 0xA9C7E8 }, { duvet: 0xB8D6B0 }
  ];

  var MIN_SHELVES = 2;
  var MAX_SHELVES = 6;
  var SHELF_W = 1.0;
  var SHELF_H = 2.2;
  var SHELF_D = 0.4;

  var state = {
    open: false, ready: false, word: null, config: null,
    doorOpen: false, booksOn: true, shelves: 5,
    tapOn: false, bubblesOn: false, towelOn: true,
    made: true, blanketUp: true, pillowsUp: true,
    palette: 0
  };

  var els = {};
  var controlEls = {};
  var pendingReady = null;
  var session = 0;
  var renderer = null;
  var scene = null;
  var camera = null;
  var raf = 0;
  var inputBound = false;

  // bookcase
  var bookcase = null, shelvesGroup = null, booksGroup = null, doorL = null, doorR = null;
  var woodMat = null, sideMat = null, knobMat = null;
  var doorTarget = 0, doorCurrent = 0;
  // bath
  var bathRoot = null, waterMesh = null, bubblesGroup = null, bathHandleL = null, bathHandleR = null, towelNode = null;
  var bathHandleLBase = 0, bathHandleRBase = 0, waterMat = null, waterTargetY = 0.32;
  // bed
  var bedRoot = null, duvetNode = null, pillowsNode = null, duvetMeshes = [];
  var duvetBase = null, pillowsBase = null;

  var view = { theta: 0.72, phi: 1.06, radius: 3.9, targetY: 1.1 };
  var goal = { theta: 0.72, phi: 1.06, radius: 3.9 };
  var drag = { down: false, id: -1, x: 0, y: 0 };
  var pinch = null;
  var lastFocus = null;

  function CONFIG_OF(part) {
    return {
      'alcove-bookcase-83894d': BOOKCASE_CONFIG,
      'bath-fad968': BATH_CONFIG,
      'bed-6e10e8': BED_CONFIG
    }[part];
  }

  function query(name) {
    try {
      var m = global.location.search.match(new RegExp('[?&]' + name + '=([^&]+)'));
      return m ? decodeURIComponent(m[1]) : '';
    } catch (e) { return ''; }
  }

  function emit(name) {
    try {
      var ev = doc.createEvent('Event');
      ev.initEvent(name, true, true);
      doc.dispatchEvent(ev);
    } catch (e) { /* optional */ }
  }

  function cache() {
    els.overlay = doc.getElementById('modelPlay');
    els.canvas = doc.getElementById('modelPlayCanvas');
    els.title = doc.getElementById('modelPlayTitle');
    els.close = doc.getElementById('modelPlayClose');
    els.sentenceEn = doc.getElementById('modelPlaySentenceEn');
    els.sentenceZh = doc.getElementById('modelPlaySentenceZh');
    els.controls = doc.getElementById('modelPlayControls');
    els.selftest = doc.getElementById('playSelftest');
  }

  function speak(en, zh) {
    try {
      if (global.RoomNativeBridge && typeof global.RoomNativeBridge.speak === 'function') {
        global.RoomNativeBridge.speak(en, zh);
      }
    } catch (e) { /* optional */ }
  }

  function stopSpeak() {
    try {
      if (global.RoomNativeBridge && typeof global.RoomNativeBridge.stopSpeak === 'function') {
        global.RoomNativeBridge.stopSpeak();
      }
    } catch (e) { /* optional */ }
  }

  function setSentence(key) {
    var s = SENT[key] || SENT.bookBase;
    if (els.sentenceEn) els.sentenceEn.textContent = s.en;
    if (els.sentenceZh) els.sentenceZh.textContent = s.zh;
    speak(s.en, s.zh);
  }

  function has(part) {
    return !!CONFIG_OF(part);
  }

  function b64ToBuffer(b64) {
    var bin = global.atob(b64);
    var n = bin.length;
    var bytes = new Uint8Array(n);
    for (var i = 0; i < n; i++) bytes[i] = bin.charCodeAt(i);
    return bytes.buffer;
  }

  function loadScript(src, cb) {
    var s = doc.createElement('script');
    s.src = src;
    s.async = true;
    s.onload = function () { cb(); };
    s.onerror = function () { cb(); };
    doc.head.appendChild(s);
  }

  function loadModel(part, cb) {
    var manifest = global.OPEN_PLAN_MANIFEST || [];
    var entry = null;
    for (var i = 0; i < manifest.length; i++) {
      if (manifest[i].id === part) { entry = manifest[i]; break; }
    }
    if (!entry) { cb(null); return; }
    loadScript(entry.file, function () {
      var raw = global.OPEN_PLAN_MODELS && global.OPEN_PLAN_MODELS[part];
      if (!raw) { cb(null); return; }
      try {
        new T.GLTFLoader().parse(b64ToBuffer(raw), '', function (gltf) {
          try { delete global.OPEN_PLAN_MODELS[part]; } catch (e) {}
          cb(gltf.scene);
        }, function () { cb(null); });
      } catch (e) { cb(null); }
    });
  }

  // ---------- bookcase ----------
  function boxMesh(w, h, d, mat, x, y, z, parent) {
    var m = new T.Mesh(new T.BoxGeometry(w, h, d), mat);
    m.position.set(x, y, z);
    parent.add(m);
    return m;
  }

  function buildBookcase() {
    var root = new T.Group();
    var p = BOOK_PALETTES[state.palette];
    woodMat = new T.MeshPhongMaterial({ color: p.wood, shininess: 8 });
    sideMat = new T.MeshPhongMaterial({ color: p.side, shininess: 8 });
    knobMat = new T.MeshPhongMaterial({ color: 0xD9A02B, shininess: 40 });

    boxMesh(0.04, SHELF_H, SHELF_D, sideMat, -0.48, SHELF_H / 2, 0, root);
    boxMesh(0.04, SHELF_H, SHELF_D, sideMat, 0.48, SHELF_H / 2, 0, root);
    boxMesh(SHELF_W, 0.04, SHELF_D, woodMat, 0, SHELF_H - 0.02, 0, root);
    boxMesh(SHELF_W, 0.04, SHELF_D, woodMat, 0, 0.02, 0, root);
    boxMesh(0.92, SHELF_H - 0.08, 0.02, sideMat, 0, SHELF_H / 2, -0.19, root);
    boxMesh(0.92, 0.03, SHELF_D - 0.04, woodMat, 0, 0.6, 0, root);

    shelvesGroup = new T.Group();
    booksGroup = new T.Group();
    root.add(shelvesGroup);
    root.add(booksGroup);
    rebuildShelves();

    doorL = new T.Group();
    doorL.position.set(-0.45, 0.31, 0.19);
    var panelL = new T.Mesh(new T.BoxGeometry(0.44, 0.48, 0.03), woodMat);
    panelL.position.set(0.22, 0, 0);
    doorL.add(panelL);
    var knobL = new T.Mesh(new T.BoxGeometry(0.035, 0.07, 0.035), knobMat);
    knobL.position.set(0.39, 0, 0.035);
    doorL.add(knobL);
    root.add(doorL);

    doorR = new T.Group();
    doorR.position.set(0.45, 0.31, 0.19);
    var panelR = new T.Mesh(new T.BoxGeometry(0.44, 0.48, 0.03), woodMat);
    panelR.position.set(-0.22, 0, 0);
    doorR.add(panelR);
    var knobR = new T.Mesh(new T.BoxGeometry(0.035, 0.07, 0.035), knobMat);
    knobR.position.set(-0.39, 0, 0.035);
    doorR.add(knobR);
    root.add(doorR);
    return root;
  }

  function clearGroup(g) {
    while (g.children.length) {
      var c = g.children[0];
      g.remove(c);
      if (c.geometry) c.geometry.dispose();
      if (c.material && c.material !== woodMat && c.material !== sideMat && c.material !== knobMat) {
        c.material.dispose();
      }
    }
  }

  function rebuildShelves() {
    if (!shelvesGroup || !booksGroup) return;
    clearGroup(shelvesGroup);
    clearGroup(booksGroup);
    var n = state.shelves;
    var top = SHELF_H - 0.08;
    var bottom = 0.6;
    var gap = (top - bottom) / n;
    var p = BOOK_PALETTES[state.palette];
    for (var i = 0; i < n; i++) {
      var y = bottom + gap * i;
      var shelf = new T.Mesh(new T.BoxGeometry(0.92, 0.03, SHELF_D - 0.04), woodMat);
      shelf.position.set(0, y, 0);
      shelvesGroup.add(shelf);
      if (state.booksOn) addBooksForShelf(y + 0.015, gap, p.books);
    }
  }

  function addBooksForShelf(baseY, gap, colors) {
    var x = -0.42;
    var maxH = Math.min(0.27, gap - 0.07);
    var count = 4 + Math.floor(Math.random() * 4);
    for (var i = 0; i < count && x < 0.4; i++) {
      var w = 0.05 + Math.random() * 0.045;
      var h = Math.max(0.14, maxH * (0.65 + Math.random() * 0.35));
      var d = 0.2 + Math.random() * 0.06;
      var mat = new T.MeshPhongMaterial({ color: colors[i % colors.length], shininess: 4 });
      var b = new T.Mesh(new T.BoxGeometry(w, h, d), mat);
      b.position.set(x + w / 2, baseY + h / 2, 0.02 + Math.random() * 0.02);
      b.rotation.y = (Math.random() - 0.5) * 0.08;
      booksGroup.add(b);
      x += w + 0.008 + Math.random() * 0.012;
    }
  }

  function applyBookPalette() {
    var p = BOOK_PALETTES[state.palette];
    if (woodMat) woodMat.color.setHex(p.wood);
    if (sideMat) sideMat.color.setHex(p.side);
    if (booksGroup) {
      booksGroup.children.forEach(function (b, i) {
        if (b.material) b.material.color.setHex(p.books[i % p.books.length]);
      });
    }
  }

  function applyBookDoor() {
    doorTarget = state.doorOpen ? 1.15 : 0;
  }

  function applyBooks() {
    if (booksGroup) booksGroup.visible = state.booksOn;
    if (state.booksOn && booksGroup && booksGroup.children.length === 0) rebuildShelves();
  }

  function changeShelves(delta) {
    var next = state.shelves + delta;
    if (next < MIN_SHELVES || next > MAX_SHELVES) return false;
    state.shelves = next;
    rebuildShelves();
    return true;
  }

  // ---------- bath ----------
  function buildBath(done) {
    var my = session;
    loadModel('bath-fad968', function (root) {
      if (my !== session || !state.open) return;
      if (!root) { done(); return; }
      bathRoot = root;
      bathHandleL = root.getObjectByName('handle-l');
      bathHandleR = root.getObjectByName('handle-r');
      towelNode = root.getObjectByName('towel');
      if (bathHandleL) bathHandleLBase = bathHandleL.rotation.z;
      if (bathHandleR) bathHandleRBase = bathHandleR.rotation.z;

      waterMat = new T.MeshPhongMaterial({
        color: BATH_PALETTES[state.palette].water, transparent: true, opacity: 0.55,
        shininess: 100, specular: 0xffffff, depthWrite: false
      });
      waterMesh = new T.Mesh(new T.BoxGeometry(1.35, 0.02, 0.5), waterMat);
      waterMesh.position.set(0, 0.32, 0);
      root.add(waterMesh);
      waterTargetY = state.tapOn ? 0.48 : 0.32;

      bubblesGroup = new T.Group();
      var bubbleMat = new T.MeshPhongMaterial({ color: 0xF7FBFF, transparent: true, opacity: 0.85, shininess: 80 });
      for (var i = 0; i < 20; i++) {
        var b = new T.Mesh(new T.SphereGeometry(0.025 + Math.random() * 0.025, 8, 6), bubbleMat);
        b.position.set(-0.6 + Math.random() * 1.2, 0.5 + Math.random() * 0.04, -0.2 + Math.random() * 0.4);
        bubblesGroup.add(b);
      }
      bubblesGroup.visible = state.bubblesOn;
      root.add(bubblesGroup);

      scene.add(root);
      applyBath();
      done();
    });
  }

  function applyBath() {
    if (towelNode) towelNode.visible = state.towelOn;
    if (bubblesGroup) bubblesGroup.visible = state.bubblesOn;
    if (waterMat) waterMat.color.setHex(BATH_PALETTES[state.palette].water);
    waterTargetY = state.tapOn ? 0.48 : 0.32;
  }

  // ---------- bed ----------
  function buildBed(done) {
    var my = session;
    loadModel('bed-6e10e8', function (root) {
      if (my !== session || !state.open) return;
      if (!root) { done(); return; }
      bedRoot = root;
      duvetNode = root.getObjectByName('duvet');
      pillowsNode = root.getObjectByName('pillows');
      duvetMeshes = [];
      if (duvetNode) {
        duvetBase = { p: duvetNode.position.clone(), r: duvetNode.rotation.clone(), s: duvetNode.scale.clone() };
        duvetNode.traverse(function (m) {
          if (m.isMesh && m.material) {
            m.material = m.material.clone();
            duvetMeshes.push(m);
          }
        });
      }
      if (pillowsNode) {
        pillowsBase = { p: pillowsNode.position.clone(), r: pillowsNode.rotation.clone(), s: pillowsNode.scale.clone() };
      }
      scene.add(root);
      applyBed();
      applyBedColor();
      done();
    });
  }

  function applyBed() {
    if (duvetNode && duvetBase) {
      duvetNode.position.copy(duvetBase.p);
      duvetNode.rotation.copy(duvetBase.r);
      duvetNode.scale.copy(duvetBase.s);
      if (!state.blanketUp) {
        duvetNode.position.z += 0.28;
        duvetNode.scale.z *= 0.82;
      }
      if (!state.made) {
        duvetNode.rotation.y += 0.06;
        duvetNode.position.x += 0.05;
      }
    }
    if (pillowsNode && pillowsBase) {
      pillowsNode.position.copy(pillowsBase.p);
      pillowsNode.rotation.copy(pillowsBase.r);
      pillowsNode.scale.copy(pillowsBase.s);
      if (!state.pillowsUp) {
        pillowsNode.rotation.x -= 0.28;
        pillowsNode.position.y -= 0.04;
      }
      if (!state.made) pillowsNode.rotation.z += 0.06;
    }
  }

  function applyBedColor() {
    var p = BED_PALETTES[state.palette];
    duvetMeshes.forEach(function (m) {
      if (m.material) m.material.color.setHex(p.duvet);
    });
  }

  // ---------- controls ----------
  function countText() {
    var kind = state.config ? state.config.kind : 'bookcase';
    if (!state.ready) return '加载中…';
    if (kind === 'bookcase') {
      var suffix = state.shelves >= MAX_SHELVES ? ' · 最多' : (state.shelves <= MIN_SHELVES ? ' · 最少' : '');
      return state.shelves + ' 层' + suffix;
    }
    if (kind === 'bath') {
      return (state.tapOn ? '水 60%' : '水 0%') + (state.bubblesOn ? ' · 泡泡' : '');
    }
    return state.made ? '床铺好了' : '床乱了';
  }

  function renderControls() {
    if (!els.controls || !state.config) return;
    els.controls.innerHTML = '';
    controlEls = {};
    state.config.controls.forEach(function (c) {
      var b = doc.createElement('button');
      b.className = 'mp-btn';
      b.type = 'button';
      b.setAttribute('data-control', c.id);
      b.addEventListener('click', function () { actControl(c.id); });
      els.controls.appendChild(b);
      controlEls[c.id] = b;
    });
    var count = doc.createElement('span');
    count.className = 'mp-count';
    count.id = 'modelPlayCount';
    els.controls.appendChild(count);
    els.count = count;
  }

  function updateUI() {
    if (!state.config) return;
    state.config.controls.forEach(function (c) {
      var b = controlEls[c.id];
      if (!b) return;
      b.textContent = (c.icon ? c.icon + ' ' : '') + c.label(state);
      b.disabled = !state.ready || (c.enabled ? !c.enabled(state) : false);
    });
    if (els.count) els.count.textContent = countText();
  }

  function actControl(id) {
    if (!state.ready || !state.config) return;
    var c = null;
    for (var i = 0; i < state.config.controls.length; i++) {
      if (state.config.controls[i].id === id) { c = state.config.controls[i]; break; }
    }
    if (!c) return;
    if (c.enabled && !c.enabled(state)) return;
    var key = c.act(state);
    if (key) setSentence(key);
    updateUI();
  }

  // ---------- renderer ----------
  function ensureRenderer() {
    if (renderer) return;
    var canvas = els.canvas;
    renderer = new T.WebGLRenderer({ canvas: canvas, antialias: true, alpha: false });
    renderer.setPixelRatio(Math.min(global.devicePixelRatio || 1, 2));
    renderer.setSize(canvas.clientWidth || 1, canvas.clientHeight || 1, false);
    if (T.sRGBEncoding !== undefined) renderer.outputEncoding = T.sRGBEncoding;
    renderer.toneMapping = T.NoToneMapping;

    scene = new T.Scene();
    scene.background = new T.Color(0xF4EFE6);
    camera = new T.PerspectiveCamera(38, 1, 0.05, 60);
    scene.add(new T.HemisphereLight(0xfff8ea, 0x9a9180, 0.75));
    var key = new T.DirectionalLight(0xfff2dc, 0.95);
    key.position.set(-4, 7, 6);
    scene.add(key);
    var fill = new T.DirectionalLight(0xd2e2ff, 0.35);
    fill.position.set(5, 3, 4);
    scene.add(fill);

    var cam = state.config.camera;
    view.targetY = cam.y;
    view.theta = cam.theta; view.phi = cam.phi; view.radius = cam.r;
    goal.theta = view.theta; goal.phi = view.phi; goal.radius = view.radius;

    var kind = state.config.kind;
    bindInput();
    if (kind === 'bookcase') {
      bookcase = buildBookcase();
      scene.add(bookcase);
      tick();
      afterReady();
    } else if (kind === 'bath') {
      tick();
      buildBath(afterReady);
    } else {
      tick();
      buildBed(afterReady);
    }
  }

  function afterReady() {
    state.ready = true;
    applyQueryState();
    updateUI();
    var cb = pendingReady;
    pendingReady = null;
    if (cb) cb();
  }

  function applyQueryState() {
    if (state.config.kind === 'bookcase') {
      if (query('shelves')) {
        state.shelves = Math.max(MIN_SHELVES, Math.min(MAX_SHELVES, parseInt(query('shelves'), 10) || 5));
        rebuildShelves();
      }
      if (query('door') === '1') { state.doorOpen = true; applyBookDoor(); }
      if (query('books') === '0') { state.booksOn = false; applyBooks(); }
    } else if (state.config.kind === 'bath') {
      if (query('tap') === '1') { state.tapOn = true; applyBath(); }
      if (query('bubbles') === '1') { state.bubblesOn = true; applyBath(); }
      if (query('towel') === '0') { state.towelOn = false; applyBath(); }
    } else {
      if (query('made') === '0') { state.made = false; applyBed(); }
      if (query('blanket') === '0') { state.blanketUp = false; applyBed(); }
      if (query('pillows') === '0') { state.pillowsUp = false; applyBed(); }
    }
    if (query('palette')) {
      state.palette = (parseInt(query('palette'), 10) || 0) % 3;
      if (state.config.kind === 'bookcase') applyBookPalette();
      else if (state.config.kind === 'bath') applyBath();
      else applyBedColor();
    }
  }

  function applyCamera() {
    var t = new T.Vector3(0, view.targetY, 0);
    var sp = Math.sin(view.phi);
    camera.position.set(
      t.x + view.radius * sp * Math.cos(view.theta),
      t.y + view.radius * Math.cos(view.phi),
      t.z + view.radius * sp * Math.sin(view.theta)
    );
    camera.lookAt(t);
  }

  function tick() {
    if (!renderer || !state.open) return;
    raf = global.requestAnimationFrame(tick);
    view.theta += (goal.theta - view.theta) * 0.18;
    view.phi += (goal.phi - view.phi) * 0.18;
    view.radius += (goal.radius - view.radius) * 0.18;
    doorCurrent += (doorTarget - doorCurrent) * 0.18;
    if (doorL) doorL.rotation.y = -doorCurrent;
    if (doorR) doorR.rotation.y = doorCurrent;
    if (waterMesh) waterMesh.position.y += (waterTargetY - waterMesh.position.y) * 0.12;
    if (bathHandleL) bathHandleL.rotation.z += ((bathHandleLBase + (state.tapOn ? 0.6 : 0)) - bathHandleL.rotation.z) * 0.18;
    if (bathHandleR) bathHandleR.rotation.z += ((bathHandleRBase - (state.tapOn ? 0.6 : 0)) - bathHandleR.rotation.z) * 0.18;
    applyCamera();
    renderer.render(scene, camera);
  }

  function bindInput() {
    if (inputBound) return;
    inputBound = true;
    var canvas = els.canvas;
    function down(ev) {
      drag.down = true; drag.id = ev.pointerId; drag.x = ev.clientX; drag.y = ev.clientY;
      if (canvas.setPointerCapture) { try { canvas.setPointerCapture(ev.pointerId); } catch (e) {} }
    }
    function move(ev) {
      if (!drag.down || drag.id !== ev.pointerId) return;
      var dx = ev.clientX - drag.x, dy = ev.clientY - drag.y;
      drag.x = ev.clientX; drag.y = ev.clientY;
      goal.theta += dx * 0.008;
      goal.phi = Math.max(0.35, Math.min(1.35, goal.phi - dy * 0.006));
    }
    function up() { drag.down = false; }
    function wheel(ev) {
      ev.preventDefault();
      goal.radius = Math.max(1.6, Math.min(8, goal.radius * (1 + ev.deltaY * 0.0012)));
    }
    function touchStart(ev) {
      if (ev.touches.length === 2) {
        pinch = Math.hypot(ev.touches[0].clientX - ev.touches[1].clientX, ev.touches[0].clientY - ev.touches[1].clientY);
        drag.down = false;
      }
    }
    function touchMove(ev) {
      if (ev.touches.length === 2 && pinch) {
        var d = Math.hypot(ev.touches[0].clientX - ev.touches[1].clientX, ev.touches[0].clientY - ev.touches[1].clientY);
        if (d > 0) goal.radius = Math.max(1.6, Math.min(8, goal.radius * (pinch / d)));
        pinch = d;
        ev.preventDefault();
      }
    }
    function touchEnd() { pinch = null; }
    function resize() {
      if (!renderer || !els.canvas) return;
      var w = els.canvas.clientWidth || 1, h = els.canvas.clientHeight || 1;
      renderer.setSize(w, h, false);
      camera.aspect = w / h;
      camera.updateProjectionMatrix();
    }
    canvas.addEventListener('pointerdown', down);
    canvas.addEventListener('pointermove', move);
    canvas.addEventListener('pointerup', up);
    canvas.addEventListener('pointercancel', up);
    canvas.addEventListener('wheel', wheel, { passive: false });
    canvas.addEventListener('touchstart', touchStart, { passive: true });
    canvas.addEventListener('touchmove', touchMove, { passive: false });
    canvas.addEventListener('touchend', touchEnd, { passive: true });
    global.addEventListener('resize', resize);
    canvas.__mpResize = resize;
  }

  // ---------- open / close ----------
  function open(word, onReady) {
    cache();
    if (!els.overlay || !word) return false;
    var config = CONFIG_OF(word.part);
    if (!config) return false;
    if (state.open) close();
    session += 1;
    state.word = word;
    state.config = config;
    state.open = true;
    state.ready = false;
    state.palette = 0;
    if (config.kind === 'bookcase') {
      state.doorOpen = false; state.booksOn = true; state.shelves = 5;
      doorTarget = 0; doorCurrent = 0;
    } else if (config.kind === 'bath') {
      state.tapOn = false; state.bubblesOn = false; state.towelOn = true;
      waterTargetY = 0.32;
    } else {
      state.made = true; state.blanketUp = true; state.pillowsUp = true;
    }
    pendingReady = onReady || null;
    lastFocus = doc.activeElement;
    els.overlay.hidden = false;
    if (els.title) els.title.textContent = config.title;
    renderControls();
    updateUI();
    setSentence(config.base);
    ensureRenderer();
    if (els.canvas.__mpResize) els.canvas.__mpResize();
    emit('modelplayopen');
    if (els.close) { try { els.close.focus(); } catch (e) {} }
    if (state.ready) {
      var cb = pendingReady; pendingReady = null;
      if (cb) cb();
    }
    return true;
  }

  function close() {
    if (!state.open) return;
    session += 1;
    state.open = false;
    state.ready = false;
    if (raf) { global.cancelAnimationFrame(raf); raf = 0; }
    if (renderer) { renderer.dispose(); renderer = null; }
    if (scene) {
      scene.traverse(function (o) {
        if (o.geometry) o.geometry.dispose();
        if (o.material && o.material.dispose) o.material.dispose();
      });
      scene = null;
    }
    camera = null;
    bookcase = null; shelvesGroup = null; booksGroup = null; doorL = null; doorR = null;
    woodMat = null; sideMat = null; knobMat = null;
    bathRoot = null; waterMesh = null; bubblesGroup = null; bathHandleL = null; bathHandleR = null; towelNode = null; waterMat = null;
    bedRoot = null; duvetNode = null; pillowsNode = null; duvetMeshes = []; duvetBase = null; pillowsBase = null;
    controlEls = {};
    if (els.controls) els.controls.innerHTML = '';
    if (els.overlay) els.overlay.hidden = true;
    stopSpeak();
    emit('modelplayclose');
    if (lastFocus && lastFocus.focus) { try { lastFocus.focus(); } catch (e) {} }
    lastFocus = null;
    pendingReady = null;
  }

  function stateSnapshot() {
    return {
      kind: state.config ? state.config.kind : '',
      shelves: state.shelves,
      doorOpen: state.doorOpen,
      booksOn: state.booksOn,
      tapOn: state.tapOn,
      bubblesOn: state.bubblesOn,
      towelOn: state.towelOn,
      made: state.made,
      blanketUp: state.blanketUp,
      pillowsUp: state.pillowsUp,
      palette: state.palette,
      sentenceEn: els.sentenceEn ? els.sentenceEn.textContent : '',
      sentenceZh: els.sentenceZh ? els.sentenceZh.textContent : ''
    };
  }

  // ---------- selftest ----------
  function writeSelftest(attrs) {
    if (!els.selftest) return;
    Object.keys(attrs).forEach(function (k) { els.selftest.setAttribute('data-' + k, String(attrs[k])); });
    els.selftest.hidden = false;
  }

  function runPlaytest(kind) {
    if (!state.ready) return;
    var start = state.shelves, maxS = start, minS = start;
    if (kind === 'bookcase') {
      controlEls.door.click(); controlEls.door.click();
      controlEls.books.click(); controlEls.books.click();
      controlEls.shelfAdd.click(); maxS = state.shelves;
      controlEls.shelfAdd.click(); maxS = Math.max(maxS, state.shelves);
      controlEls.shelfAdd.click();
      for (var i = 0; i < 4; i++) { controlEls.shelfRemove.click(); minS = Math.min(minS, state.shelves); }
      controlEls.shelfRemove.click();
    } else if (kind === 'bath') {
      controlEls.tap.click(); controlEls.tap.click();
      controlEls.bubbles.click(); controlEls.bubbles.click();
      controlEls.towel.click(); controlEls.towel.click();
    } else {
      controlEls.make.click(); controlEls.make.click();
      controlEls.blanket.click(); controlEls.blanket.click();
      controlEls.pillows.click(); controlEls.pillows.click();
    }
    controlEls.palette.click(); controlEls.palette.click(); controlEls.palette.click();
    var s = stateSnapshot();
    var pass = kind === 'bookcase'
      ? (!s.doorOpen && s.booksOn && s.shelves === MIN_SHELVES && maxS === MAX_SHELVES && s.palette === 0)
      : kind === 'bath'
        ? (!s.tapOn && !s.bubblesOn && s.towelOn && s.palette === 0)
        : (s.made && s.blanketUp && s.pillowsUp && s.palette === 0);
    writeSelftest({
      ok: pass ? '1' : '0', kind: kind, start: start,
      maxshelves: maxS, minshelves: minS, shelves: s.shelves,
      door: s.doorOpen ? '1' : '0', books: s.booksOn ? '1' : '0',
      tap: s.tapOn ? '1' : '0', bubbles: s.bubblesOn ? '1' : '0', towel: s.towelOn ? '1' : '0',
      made: s.made ? '1' : '0', blanket: s.blanketUp ? '1' : '0', pillows: s.pillowsUp ? '1' : '0',
      palette: s.palette,
      adddisabled: controlEls.shelfAdd ? (controlEls.shelfAdd.disabled ? 'true' : 'false') : '',
      removedisabled: controlEls.shelfRemove ? (controlEls.shelfRemove.disabled ? 'true' : 'false') : '',
      sentenceen: s.sentenceEn, sentencezh: s.sentenceZh
    });
  }

  // ---------- configs ----------
  var BOOKCASE_CONFIG = {
    kind: 'bookcase', word: 'bookcase', zh: '书架', title: '书架 · bookcase', base: 'bookBase',
    camera: { y: 1.1, r: 3.9, theta: 0.72, phi: 1.06 },
    controls: [
      { id: 'door', icon: '🚪', label: function (s) { return s.doorOpen ? '关门' : '开门'; },
        act: function (s) { s.doorOpen = !s.doorOpen; applyBookDoor(); return s.doorOpen ? 'doorOpen' : 'doorClose'; } },
      { id: 'books', icon: '📚', label: function (s) { return s.booksOn ? '清空' : '装满书'; },
        act: function (s) { s.booksOn = !s.booksOn; applyBooks(); return s.booksOn ? 'fill' : 'empty'; } },
      { id: 'shelfAdd', icon: '➕', label: function () { return '加一层'; }, enabled: function (s) { return s.shelves < MAX_SHELVES; },
        act: function () { return changeShelves(1) ? 'add' : null; } },
      { id: 'shelfRemove', icon: '➖', label: function () { return '减一层'; }, enabled: function (s) { return s.shelves > MIN_SHELVES; },
        act: function () { return changeShelves(-1) ? 'remove' : null; } },
      { id: 'palette', icon: '🎨', label: function () { return '换颜色'; },
        act: function (s) { s.palette = (s.palette + 1) % BOOK_PALETTES.length; applyBookPalette(); return 'color'; } }
    ]
  };

  var BATH_CONFIG = {
    kind: 'bath', word: 'bathtub', zh: '浴缸', title: '浴缸 · bathtub', base: 'bathBase',
    camera: { y: 0.45, r: 3.4, theta: 0.9, phi: 1.0 },
    controls: [
      { id: 'tap', icon: '🚰', label: function (s) { return s.tapOn ? '关水龙头' : '开水龙头'; },
        act: function (s) { s.tapOn = !s.tapOn; applyBath(); return s.tapOn ? 'tapOn' : 'tapOff'; } },
      { id: 'bubbles', icon: '🫧', label: function (s) { return s.bubblesOn ? '收泡泡' : '加泡泡'; },
        act: function (s) { s.bubblesOn = !s.bubblesOn; applyBath(); return s.bubblesOn ? 'bubblesOn' : 'bubblesOff'; } },
      { id: 'towel', icon: '🧺', label: function (s) { return s.towelOn ? '拿毛巾' : '挂毛巾'; },
        act: function (s) { s.towelOn = !s.towelOn; applyBath(); return s.towelOn ? 'towelOn' : 'towelOff'; } },
      { id: 'palette', icon: '🎨', label: function () { return '换水色'; },
        act: function (s) { s.palette = (s.palette + 1) % BATH_PALETTES.length; applyBath(); return 'waterColor'; } }
    ]
  };

  var BED_CONFIG = {
    kind: 'bed', word: 'bed', zh: '床', title: '床 · bed', base: 'bedBase',
    camera: { y: 0.65, r: 4.6, theta: 0.9, phi: 1.05 },
    controls: [
      { id: 'make', icon: '🛏️', label: function (s) { return s.made ? '弄乱' : '铺床'; },
        act: function (s) { s.made = !s.made; applyBed(); return s.made ? 'make' : 'mess'; } },
      { id: 'blanket', icon: '🧺', label: function (s) { return s.blanketUp ? '掀开被子' : '盖好被子'; },
        act: function (s) { s.blanketUp = !s.blanketUp; applyBed(); return s.blanketUp ? 'blanketUp' : 'blanketDown'; } },
      { id: 'pillows', icon: '🛌', label: function (s) { return s.pillowsUp ? '压扁枕头' : '拍松枕头'; },
        act: function (s) { s.pillowsUp = !s.pillowsUp; applyBed(); return s.pillowsUp ? 'pillowsUp' : 'pillowsDown'; } },
      { id: 'palette', icon: '🎨', label: function () { return '换被子颜色'; },
        act: function (s) { s.palette = (s.palette + 1) % BED_PALETTES.length; applyBedColor(); return 'blanketColor'; } }
    ]
  };

  var QUERY_WORDS = { bookcase: 'alcove-bookcase-83894d', bathtub: 'bath-fad968', bed: 'bed-6e10e8' };

  function onKey(ev) {
    if (!state.open) return;
    if (ev.key === 'Escape') {
      ev.preventDefault();
      ev.stopImmediatePropagation();
      close();
    } else if (ev.key === 'ArrowLeft' || ev.key === 'ArrowRight') {
      ev.preventDefault();
      ev.stopImmediatePropagation();
    }
  }

  function boot() {
    cache();
    doc.addEventListener('keydown', onKey, true);
    if (els.close) els.close.addEventListener('click', function () { close(); });
    var part = QUERY_WORDS[query('play')];
    if (part) {
      var config = CONFIG_OF(part);
      setTimeout(function () {
        open({ part: part, word: config.word, zh: config.zh }, function () {
          if (query('playtest') === '1') setTimeout(function () { runPlaytest(config.kind); }, 250);
          if (query('lifecycle') === '1') {
            setTimeout(function () {
              close();
              setTimeout(function () {
                open({ part: part, word: config.word, zh: config.zh }, function () {
                  if (els.selftest) {
                    writeSelftest({
                      ok: '1', lifecycle: 'ok',
                      renderer: renderer ? '1' : '0',
                      overlay: els.overlay && !els.overlay.hidden ? '1' : '0',
                      frames: renderer && renderer.info ? renderer.info.render.frame : 0
                    });
                  }
                });
              }, 400);
            }, 400);
          }
        });
      }, 600);
    }
  }

  global.ModelPlay = { has: has, open: open, close: close, state: stateSnapshot };
  if (doc.readyState === 'loading') doc.addEventListener('DOMContentLoaded', boot);
  else boot();
})(typeof window !== 'undefined' ? window : globalThis);
