/*
 * character-scene.js —— 3D 人物场景（three.js r128，经典脚本，ES5 写法）
 *
 * 职责：渲染器 / 相机 / 灯光 / 地面 / 拖动旋转与双指缩放 / 点选 / 镜头过渡 / 渲染循环。
 * 模型、款式切换、动作、表情、点选都交给 character-viewer.js（CharacterKit），
 * 这里只负责把「单词」翻译成镜头和演示。数据来自 character-data.js。
 *
 * 对外接口：window.CharacterScene = { init, load, start, showBody, playAction, showExpression,
 *   resetView, pick, projectPart, talk, setOnFrame, stats }
 */
(function (global) {
  'use strict';

  var T = global.THREE;
  var doc = global.document;
  var MANIFEST = global.CHARACTER_MANIFEST || null;

  var canvas = null;
  var renderer = null;
  var scene = null;
  var camera = null;
  var clock = null;
  var loader = null;
  var ch = null;            // CharacterKit 实例
  var shadow = null;
  var hipsNode = null;
  var rafId = 0;
  var onFrame = null;

  var orbit = { target: new T.Vector3(0, 0.76, 0), radius: 3.5, theta: 0, phi: 1.45 };
  var pointers = {};
  var pinchDist = 0;
  var camTween = null;
  var ndc = new T.Vector2();
  var tmp = new T.Vector3();

  // 头部的词把镜头拉近到脸，其余部位看全身
  var HEAD_PARTS = { head: 1, hair: 1, eye: 1, eyebrow: 1, ear: 1, nose: 1, mouth: 1, cheek: 1 };
  var VIEWS = {
    full: { target: [0, 0.76, 0], radius: 3.5, phi: 1.45 },
    face: { target: [0, 1.07, 0], radius: 1.8, phi: 1.5 },
    wide: { target: [0, 0.88, 0], radius: 4.2, phi: 1.45 },   // 跳起来要留出头顶空间
    lie: { target: [0, 0.22, -0.55], radius: 3.7, phi: 1.0 }   // 躺下后身体沿 -Z 伸展，俯视着看
  };

  var action = null;        // { name, loop, act, timer, replay, next, wait }
  // 坐/躺片段里「过渡到坐下」结束的时刻（秒）：换动作时从这里开始倒放，0.7 秒左右就能站起来
  var STAND_UP_FROM = { sit: 0.7, lie: 0.82 };

  function $(id) {
    return doc.getElementById(id);
  }

  function clamp(v, lo, hi) {
    return Math.max(lo, Math.min(hi, v));
  }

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

  // ------------------------------------------------------------------ 初始化
  function init() {
    canvas = $('stageCanvas');
    renderer = new T.WebGLRenderer({ canvas: canvas, antialias: true, alpha: false });
    renderer.setPixelRatio(Math.min(global.devicePixelRatio || 1, 2));
    renderer.setSize(canvas.clientWidth || 1, canvas.clientHeight || 1, false);
    renderer.outputEncoding = T.sRGBEncoding;
    scene = new T.Scene();
    scene.background = new T.Color(0xdcecf7);
    camera = new T.PerspectiveCamera(30, 1, 0.1, 60);
    clock = new T.Clock();
    loader = new T.GLTFLoader();
    createLights();
    buildGround();
    global.addEventListener('resize', resize);
    resize();
    applyOrbit();
    wireOrbit();
  }

  function createLights() {
    // r128 的光照强度在着色器里会除以 π，所以这里的数值比「直觉」大 π 倍
    var hemi = new T.HemisphereLight(0xffffff, 0xc4d2e0, 1.7);
    hemi.position.set(0, 5, 0);
    scene.add(hemi);
    var key = new T.DirectionalLight(0xfff6ea, 2.0);
    key.position.set(-1.6, 2.6, 2.8);
    scene.add(key);
    var fill = new T.DirectionalLight(0xe6f0ff, 0.6);
    fill.position.set(2.4, 1.4, 1.2);
    scene.add(fill);
  }

  function buildGround() {
    var ground = new T.Mesh(
      new T.CircleGeometry(1.6, 48),
      new T.MeshBasicMaterial({ color: 0xcfe2ee })
    );
    ground.rotation.x = -Math.PI / 2;
    scene.add(ground);
    shadow = new T.Mesh(
      new T.CircleGeometry(0.34, 32),
      new T.MeshBasicMaterial({ color: 0x7f97ab, transparent: true, opacity: 0.32, depthWrite: false })
    );
    shadow.rotation.x = -Math.PI / 2;
    shadow.position.y = 0.003;
    scene.add(shadow);
  }

  function resize() {
    if (!renderer || !canvas) return;
    var w = canvas.clientWidth || 1;
    var h = canvas.clientHeight || 1;
    renderer.setSize(w, h, false);
    camera.aspect = w / h;
    camera.updateProjectionMatrix();
  }

  // ------------------------------------------------------------------ 加载
  function load(onProgress, onReady, onError) {
    onProgress(0, 1);
    loadScript('assets/models/character-glb.js').then(function () {
      var b64 = global.CHARACTER_GLB_B64;
      if (!b64) { onError('missing base64 data'); return; }
      var buffer = base64ToArrayBuffer(b64);
      try { delete global.CHARACTER_GLB_B64; } catch (e) { /* 解析完就丢掉 1.5MB 的字符串 */ }
      try {
        loader.parse(buffer, '', function (gltf) {
          try {
            prepare(gltf);
          } catch (e) {
            onError('prepare: ' + (e && e.message ? e.message : e));
            return;
          }
          onProgress(1, 1);
          onReady();
        }, function (err) {
          onError(err && err.message ? err.message : String(err));
        });
      } catch (e) {
        onError(e.message);
      }
    }, function () {
      onError('script load failed');
    });
  }

  function prepare(gltf) {
    if (!global.CharacterKit || !MANIFEST) throw new Error('character-viewer.js or character-data.js missing');
    ch = global.CharacterKit.createCharacter(T, gltf, MANIFEST, { autoBlink: true });
    scene.add(ch.root);
    hipsNode = ch.root.getObjectByName('hips');
    ch.play('idle');
  }

  // ------------------------------------------------------------------ 镜头
  function applyOrbit() {
    var sp = Math.sin(orbit.phi);
    camera.position.set(
      orbit.target.x + orbit.radius * sp * Math.sin(orbit.theta),
      orbit.target.y + orbit.radius * Math.cos(orbit.phi),
      orbit.target.z + orbit.radius * sp * Math.cos(orbit.theta)
    );
    camera.lookAt(orbit.target);
  }

  function focus(view) {
    var k = camera.aspect < 1 ? 1.3 : 1.0;   // 竖屏时拉远一点
    var toTheta = orbit.theta;
    while (toTheta > Math.PI) toTheta -= Math.PI * 2;
    while (toTheta < -Math.PI) toTheta += Math.PI * 2;
    camTween = {
      t: 0,
      fromTarget: orbit.target.clone(),
      toTarget: new T.Vector3(view.target[0], view.target[1], view.target[2]),
      fromRadius: orbit.radius,
      toRadius: view.radius * k,
      fromPhi: orbit.phi,
      toPhi: view.phi,
      fromTheta: toTheta,
      toTheta: 0
    };
  }

  function updateCamera(dt) {
    if (!camTween) return;
    camTween.t = Math.min(1, camTween.t + dt / 0.6);
    var e = camTween.t < 0.5
      ? 2 * camTween.t * camTween.t
      : 1 - Math.pow(-2 * camTween.t + 2, 2) / 2;
    orbit.target.lerpVectors(camTween.fromTarget, camTween.toTarget, e);
    orbit.radius = camTween.fromRadius + (camTween.toRadius - camTween.fromRadius) * e;
    orbit.phi = camTween.fromPhi + (camTween.toPhi - camTween.fromPhi) * e;
    orbit.theta = camTween.fromTheta + (camTween.toTheta - camTween.fromTheta) * e;
    applyOrbit();
    if (camTween.t >= 1) camTween = null;
  }

  function resetView() {
    focus(VIEWS.full);
  }

  // ------------------------------------------------------------------ 拖动 / 缩放
  function pointerCount() {
    var n = 0;
    for (var k in pointers) if (pointers[k]) n += 1;
    return n;
  }

  function pinchDistance() {
    var ids = [];
    for (var k in pointers) if (pointers[k]) ids.push(pointers[k]);
    if (ids.length < 2) return 0;
    var dx = ids[0].x - ids[1].x;
    var dy = ids[0].y - ids[1].y;
    return Math.sqrt(dx * dx + dy * dy);
  }

  function wireOrbit() {
    if (!canvas) return;
    canvas.addEventListener('pointerdown', function (e) {
      if (canvas.setPointerCapture) {
        try { canvas.setPointerCapture(e.pointerId); } catch (_e) { /* ignore */ }
      }
      pointers[e.pointerId] = { x: e.clientX, y: e.clientY };
      camTween = null;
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
        orbit.theta -= dx * 0.007;
        orbit.phi = clamp(orbit.phi - dy * 0.005, 0.55, 1.62);
        applyOrbit();
      } else if (count === 2) {
        var d = pinchDistance();
        if (pinchDist > 0 && d > 0) {
          orbit.radius = clamp(orbit.radius * (pinchDist / d), 1.4, 6.5);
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
      orbit.radius = clamp(orbit.radius * Math.exp(e.deltaY * 0.0012), 1.4, 6.5);
      applyOrbit();
    }, { passive: false });
  }

  // ------------------------------------------------------------------ 演示
  function wear(setName) {
    if (!ch || !MANIFEST.variant_sets.hat || !MANIFEST.variant_sets.glasses) return;
    ch.setVariant('hat', setName === 'hat' ? MANIFEST.variant_sets.hat.variants[0] : null);
    ch.setVariant('glasses', setName === 'glasses' ? MANIFEST.variant_sets.glasses.variants[0] : null);
  }

  function clearHighlight() {
    if (ch) ch.highlight(null);
  }

  function stopAction() {
    if (!ch || !action) return;
    action = null;
    ch.play('stand', { fade: 0.3 });
  }

  /** 身体部位：戴上帽子/眼镜（如果是这两个词）、点亮该部位、镜头拉近。 */
  function showBody(word) {
    if (!ch) return;
    stopAction();
    ch.setExpression(MANIFEST.default_expression || 'smile');
    wear(word.wear || null);
    ch.highlight(word.id);
    focus(HEAD_PARTS[word.id] ? VIEWS.face : VIEWS.full);
  }

  function startAction(name) {
    var meta = null;
    for (var i = 0; i < MANIFEST.actions.length; i++) {
      if (MANIFEST.actions[i].name === name) meta = MANIFEST.actions[i];
    }
    var act = ch.play(name, { fade: 0.25 });
    action = { name: name, loop: meta ? meta.loop : true, act: act, timer: 0, replay: name === 'jump', next: null, wait: 0 };
  }

  /** 动作：循环动作直接播；跳起来落地后停一秒再跳；坐着/躺着先倒放站起来再做新动作。 */
  function playAction(word) {
    if (!ch) return;
    clearHighlight();
    wear(null);
    ch.setExpression(MANIFEST.default_expression || 'smile');
    focus(word.action === 'lie' ? VIEWS.lie : (word.action === 'jump' ? VIEWS.wide : VIEWS.full));
    var prev = action;
    var held = prev && !prev.loop && prev.act && prev.act.paused && (prev.name === 'sit' || prev.name === 'lie');
    if (held && prev.name !== word.action) {
      var from = STAND_UP_FROM[prev.name] || 0.7;
      ch.play(prev.name, { reverse: true, reverseFrom: from, fade: 0 });
      action = { name: prev.name, loop: false, act: null, timer: 0, replay: false, next: word.action, wait: from + 0.05 };
      return;
    }
    startAction(word.action);
  }

  function updateAction(dt) {
    if (!action || action.loop) return;
    if (action.next) {
      action.timer += dt;
      if (action.timer >= action.wait) startAction(action.next);
      return;
    }
    if (action.act && action.act.paused) {
      action.timer += dt;
      if (action.replay && action.timer >= 1.0) startAction(action.name);
    }
  }

  /** 表情：换一套眼睛 / 眉毛 / 嘴巴，镜头拉近到脸。 */
  function showExpression(word) {
    if (!ch) return;
    stopAction();
    clearHighlight();
    wear(null);
    ch.setExpression(word.expression);
    focus(VIEWS.face);
  }

  function talk(seconds) {
    if (ch) ch.talk(seconds);
  }

  // ------------------------------------------------------------------ 点选 / 定位
  /** 手指点选：返回点中的身体部位 id（没点中返回 null）。 */
  function pick(clientX, clientY) {
    if (!ch || !canvas) return null;
    var rect = canvas.getBoundingClientRect();
    ndc.set(((clientX - rect.left) / rect.width) * 2 - 1, -((clientY - rect.top) / rect.height) * 2 + 1);
    var hit = ch.pickAt(ndc, camera, rect.width, rect.height, 14);
    return hit ? hit.part : null;
  }

  /** 某个身体部位当前在画布上的位置（给指示标签用）。 */
  function projectPart(partId) {
    if (!ch || !MANIFEST.parts[partId] || !canvas) return null;
    var variant = ch.state[partId];
    if (variant === null || variant === undefined) return null;
    var nodes = MANIFEST.parts[partId].variants[variant];
    if (!nodes || !nodes.length) return null;
    var node = ch.root.getObjectByName(nodes[0]);
    var b = MANIFEST.parts[partId].bounds[nodes[0]];
    if (!node || !b) return null;
    tmp.set(b.center[0], b.center[1], b.center[2]);
    node.localToWorld(tmp);
    var y = tmp.y + b.radius;
    tmp.project(camera);
    if (tmp.z > 1 || tmp.z < -1) return null;
    var rect = canvas.getBoundingClientRect();
    return { x: (tmp.x * 0.5 + 0.5) * rect.width, y: (-tmp.y * 0.5 + 0.5) * rect.height };
  }

  // ------------------------------------------------------------------ 渲染循环
  function updateShadow() {
    if (!shadow || !hipsNode) return;
    hipsNode.getWorldPosition(tmp);
    var lift = Math.max(0, tmp.y - 0.41);
    var s = clamp(1 - lift * 1.4, 0.45, 1);
    shadow.position.set(tmp.x, 0.003, tmp.z);
    shadow.scale.set(s, s, 1);
  }

  function loop() {
    rafId = global.requestAnimationFrame(loop);
    var dt = Math.min(clock.getDelta(), 0.1);
    if (!(dt > 0)) dt = 0.016;
    if (ch) {
      ch.update(dt);
      updateAction(dt);
      updateShadow();
    }
    updateCamera(dt);
    if (onFrame) onFrame();
    renderer.render(scene, camera);
  }

  function start() {
    if (rafId === 0) loop();
  }

  function stats() {
    if (!renderer) return null;
    return { drawCalls: renderer.info.render.calls, triangles: renderer.info.render.triangles };
  }

  global.CharacterScene = {
    init: init,
    load: load,
    start: start,
    showBody: showBody,
    playAction: playAction,
    showExpression: showExpression,
    resetView: resetView,
    pick: pick,
    projectPart: projectPart,
    talk: talk,
    setOnFrame: function (fn) { onFrame = fn; },
    root: function () { return ch ? ch.root : null; },
    stats: stats
  };
})(typeof window !== 'undefined' ? window : globalThis);
