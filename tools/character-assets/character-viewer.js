/*
 * character-viewer.js —— 小星老师 3D 角色的运行时小助手（three.js r128，经典脚本）。
 *
 * 页面里先加载 three.min.js + GLTFLoader.js，再加载本文件，然后：
 *   const gltf = await new Promise((ok, no) => new THREE.GLTFLoader().parse(buf, '', ok, no));
 *   const ch = CharacterKit.createCharacter(THREE, gltf, manifest);
 *   scene.add(ch.root);
 *   ch.play('idle');  ch.setVariant('hat', 'cap');
 *   ch.setExpression('happy');   // 整套表情（眼睛 + 眉毛 + 嘴巴）；setVariant 只换单个款式
 *   // 每帧：ch.update(dt)
 *   // 点击：const hit = ch.pickAt(ndc, camera, canvas.width, canvas.height)  // → { part, label, exact }
 *
 * 约定（由 tools/character-assets/blender/build_character.py 生成）：
 *   part_*  固定部件节点          var_<集合>_<款式>[_L|_R]  可替换款式节点
 *   slot_*  预留挂点              CharacterRig            骨架根
 * GLB 里所有款式都在，默认只显示清单里的 default 款式，其余由本文件隐藏。
 */
(function (root, factory) {
  var api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  else root.CharacterKit = api;
})(typeof self !== 'undefined' ? self : this, function () {
  'use strict';

  function isVisible(o) {
    for (var n = o; n; n = n.parent) if (!n.visible) return false;
    return true;
  }

  /**
   * @param {object} THREE     three.js 命名空间
   * @param {object} gltf      GLTFLoader 解析结果
   * @param {object} manifest  character.json
   * @param {object} [opts]    { autoBlink: true }
   */
  function createCharacter(THREE, gltf, manifest, opts) {
    opts = opts || {};
    var scene = gltf.scene;
    var byName = {};
    scene.traverse(function (o) { if (o.name && !byName[o.name]) byName[o.name] = o; });

    // 节点名 → { part, variant }；以及节点名 → 包围球（静止姿态、节点局部坐标）
    var nodeInfo = {}, boundsByNode = {};
    Object.keys(manifest.parts).forEach(function (pid) {
      var p = manifest.parts[pid];
      Object.keys(p.variants).forEach(function (vname) {
        p.variants[vname].forEach(function (n) {
          nodeInfo[n] = { part: pid, variant: vname };
          boundsByNode[n] = (p.bounds || {})[n];
        });
      });
    });

    function nodeOf(name) {
      var n = byName[name];
      if (!n) throw new Error('character: 清单里的节点不存在: ' + name);
      return n;
    }

    // ---------------------------------------------------------------- 款式
    var state = {};
    Object.keys(manifest.parts).forEach(function (pid) { state[pid] = manifest.parts[pid].default; });

    function setVariant(setName, variantName) {
      var set = manifest.variant_sets[setName];
      if (!set) throw new Error('character: 未知款式集合: ' + setName);
      if (variantName != null && set.variants.indexOf(variantName) < 0) {
        throw new Error('character: 集合 ' + setName + ' 没有款式 ' + variantName);
      }
      var variants = manifest.parts[set.part].variants;
      Object.keys(variants).forEach(function (vname) {
        var on = vname === variantName;
        variants[vname].forEach(function (n) { nodeOf(n).visible = on; });
      });
      state[set.part] = variantName == null ? null : variantName;
      return state[set.part];
    }

    Object.keys(manifest.variant_sets).forEach(function (s) {
      setVariant(s, manifest.variant_sets[s].default);
    });

    // ---------------------------------------------------------------- 表情
    /** 整套表情：同时换眼睛、眉毛、嘴巴。清单里的 expressions，例如 happy / sad / surprised。 */
    function setExpression(name) {
      var e = manifest.expressions && manifest.expressions[name];
      if (!e) throw new Error('character: 未知表情: ' + name);
      if (manifest.variant_sets.eyes) setVariant('eyes', e.eyes);
      if (manifest.variant_sets.brows) setVariant('brows', e.brows);
      if (manifest.variant_sets.mouth) setVariant('mouth', e.mouth);
      return e;
    }
    if (manifest.expressions && manifest.default_expression) setExpression(manifest.default_expression);

    // ---------------------------------------------------------------- 动作
    var mixer = new THREE.AnimationMixer(scene);
    var clips = {};
    gltf.animations.forEach(function (c) { clips[c.name] = c; });
    var actionMeta = {};
    manifest.actions.forEach(function (a) { actionMeta[a.name] = a; });
    var current = null;

    /** 播放动作。loop 缺省时按清单：idle/stand/walk/run/wave 循环，jump/sit/sit_chair/lie 播完停住。
     *  reverse: true 时倒放回第一帧（播完停在第一帧）；reverseFrom 指定从第几秒开始倒放。 */
    function play(name, o) {
      o = o || {};
      var clip = clips[name];
      if (!clip) throw new Error('character: 未知动作: ' + name);
      var loop = o.loop === undefined ? !!(actionMeta[name] && actionMeta[name].loop) : !!o.loop;
      var next = mixer.clipAction(clip);
      next.reset();
      next.setLoop(loop ? THREE.LoopRepeat : THREE.LoopOnce, Infinity);
      next.clampWhenFinished = true;
      next.timeScale = o.timeScale || 1;
      if (o.reverse) { next.time = o.reverseFrom != null ? o.reverseFrom : clip.duration; next.timeScale = -1; }   // 倒放回第一帧
      if (current && current !== next) {
        if (o.fade === 0) current.stop();
        else next.crossFadeFrom(current, o.fade == null ? 0.2 : o.fade, false);
      }
      next.play();
      current = next;
      return next;
    }

    // ---------------------------------------------------------------- 拾取
    /** 射线拾取：返回第一个可见的部件 { part, variant, node, point, distance, label }，没有则 null。 */
    function pick(raycaster) {
      var hits = raycaster.intersectObject(scene, true);
      for (var i = 0; i < hits.length; i++) {
        if (!isVisible(hits[i].object)) continue;
        for (var n = hits[i].object; n; n = n.parent) {
          var info = nodeInfo[n.name];
          if (info) {
            return { part: info.part, variant: info.variant, node: n.name, point: hits[i].point,
                     distance: hits[i].distance, label: manifest.parts[info.part].label };
          }
        }
      }
      return null;
    }

    /** 当前显示的部件节点（给 nearestPart / 高亮用）。 */
    function visibleNodes() {
      var out = [];
      Object.keys(state).forEach(function (pid) {
        var v = state[pid];
        if (v == null) return;
        manifest.parts[pid].variants[v].forEach(function (n) { out.push(n); });
      });
      return out;
    }

    /**
     * 手指友好拾取：没点中网格时，在 maxPx 像素内找“包围球离点击点最近”的部件。
     * 评分 = 到包围球表面的像素距离 + 0.15×包围球像素半径，
     * 这样点在鼻子旁边时不会因为“头”的包围球很大而把鼻子吃掉。
     * ndc 为归一化设备坐标（-1~1），w/h 为画布像素尺寸。
     */
    function nearestPart(ndc, camera, maxPx, w, h) {
      var tapX = (ndc.x + 1) / 2 * w, tapY = (1 - ndc.y) / 2 * h;
      var focal = (h / 2) / Math.tan(THREE.MathUtils.degToRad(camera.fov) / 2);
      var best = null, bestScore = Infinity;
      var v = new THREE.Vector3(), c = new THREE.Vector3(), cam = new THREE.Vector3().setFromMatrixPosition(camera.matrixWorld);
      visibleNodes().forEach(function (name) {
        var node = byName[name], b = boundsByNode[name];
        if (!node || !b) return;
        node.updateWorldMatrix(true, false);
        c.set(b.center[0], b.center[1], b.center[2]);
        var dist = cam.distanceTo(node.localToWorld(c.clone()));
        v.copy(c).applyMatrix4(node.matrixWorld).project(camera);
        if (v.z < -1 || v.z > 1) return;
        var rPx = b.radius / Math.max(dist, 1e-6) * focal;
        var d = Math.max(0, Math.hypot((v.x + 1) / 2 * w - tapX, (1 - v.y) / 2 * h - tapY) - rPx);
        if (d > maxPx) return;
        var score = d + 0.15 * rPx;
        if (score < bestScore) {
          bestScore = score;
          best = { part: nodeInfo[name].part, variant: nodeInfo[name].variant, node: name,
                   label: manifest.parts[nodeInfo[name].part].label, distance: d, exact: false };
        }
      });
      return best;
    }

    /**
     * 点击入口：先精确拾取网格；再在 maxPx 内找更小的近邻部件，
     * 小部件（鼻子/嘴巴/眼睛…）优先于包住它的大部件（头/身体）。返回结果带 exact 标记。
     */
    function pickAt(ndc, camera, w, h, maxPx) {
      if (maxPx == null) maxPx = 12;   // 调大更“偏向小部件”，调小更忠实于点到的网格
      var raycaster = new THREE.Raycaster();
      raycaster.setFromCamera(ndc, camera);
      var hit = pick(raycaster);
      if (hit) hit.exact = true;
      var near = nearestPart(ndc, camera, maxPx, w, h);
      if (near && (!hit || boundsByNode[near.node].radius < boundsByNode[hit.node].radius * 0.5)) return near;
      return hit;
    }

    // ---------------------------------------------------------------- 高亮
    var highlighted = [];
    function eachMesh(node, fn) {
      if (node.isMesh) fn(node);
      (node.children || []).forEach(function (c) { eachMesh(c, fn); });
    }

    /** 让某个部件发光（颜色十六进制，缺省暖黄）；传 null 取消。 */
    function highlight(partId, color) {
      highlighted.forEach(function (m) {
        m.material.emissive.setHex(0x000000);
        m.material.emissiveIntensity = 1;
      });
      highlighted = [];
      if (partId == null || state[partId] == null) return;
      var hex = color == null ? 0xffd23f : color;
      manifest.parts[partId].variants[state[partId]].forEach(function (name) {
        eachMesh(nodeOf(name), function (m) {
          // 材质在部件之间是共享的，先克隆一份再改自发光，免得把别的部件也点亮
          if (!m.userData.ownMaterial) { m.material = m.material.clone(); m.userData.ownMaterial = true; }
          if (!m.material.emissive) return;
          m.material.emissive.setHex(hex);
          m.material.emissiveIntensity = 0.55;
          highlighted.push(m);
        });
      });
    }

    // ---------------------------------------------------------------- 小表情
    var talkLeft = 0, talkClock = 0, mouthBefore = null;
    var blinkIn = 2.5, blinkLeft = 0, eyesBefore = null;
    var talkMouth = (manifest.tips && manifest.tips.talk_mouth) || 'open';
    var blinkStyle = (manifest.tips && manifest.tips.blink) || 'closed';

    /** 说话：duration 秒内嘴巴在“当前表情的嘴型”和 talk_mouth 之间快速切换，结束后恢复。 */
    function talk(duration) {
      if (!manifest.variant_sets.mouth) return;
      if (talkLeft <= 0) mouthBefore = state.mouth;
      talkLeft = Math.max(talkLeft, duration || 1);
      talkClock = 0;
    }

    function update(dt) {
      mixer.update(dt);
      if (talkLeft > 0 && manifest.variant_sets.mouth) {
        talkLeft -= dt;
        talkClock += dt;
        var flap = mouthBefore === talkMouth ? 'smile' : talkMouth;  // 本来就是张口型时改成闭嘴型
        if (talkLeft <= 0) setVariant('mouth', mouthBefore);
        else setVariant('mouth', (Math.floor(talkClock / 0.14) % 2) ? flap : mouthBefore);
      }
      if (opts.autoBlink !== false && manifest.variant_sets.eyes) {
        if (blinkLeft > 0) {
          blinkLeft -= dt;
          if (blinkLeft <= 0) setVariant('eyes', eyesBefore);
        } else {
          blinkIn -= dt;
          if (blinkIn <= 0) {
            blinkIn = 2.5 + Math.random() * 2.5;
            if (state.eye === 'round') {
              eyesBefore = state.eye;
              setVariant('eyes', blinkStyle);
              blinkLeft = 0.12;
            }
          }
        }
      }
    }

    return {
      root: scene,
      manifest: manifest,
      state: state,            // 部件 id → 当前款式（null 表示没戴）
      setVariant: setVariant,
      setExpression: setExpression,
      getVariant: function (setName) { return state[manifest.variant_sets[setName].part]; },
      play: play,
      update: update,
      pick: pick,
      pickAt: pickAt,
      nearestPart: nearestPart,
      highlight: highlight,
      talk: talk,
      mixer: mixer,
      clips: clips,
      isVisible: isVisible,
    };
  }

  return { createCharacter: createCharacter };
});
