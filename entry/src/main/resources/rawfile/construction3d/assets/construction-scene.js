(function (global) {
  'use strict';

  // 3D 工地 Construction Site — three.js scene.
  // 结构镜像机场（airport-scene.js）：同一套加载 / 轨道相机 / 标签 / 拾取 / 聚焦 API，
  // world 部分换成 polyfork Construction Site kit 的工地布局。
  //
  // 与机场的两点差异：
  //  1. 合并按「刚性部件」而不是整模型：polyfork 的车辆带命名枢轴（挖机的 boom / dipper /
  //     bucket、塔吊的 turntable / trolley / hook…），整模型合并会把这些枢轴焊死。
  //     这里把同一个枢轴下的子网格合并成一个 mesh，枢轴照常可转。
  //  2. 重复摆放的静态件（地面砖、钢架、脚手架、围挡）烘成一个 mesh，按词整块可点。

  var T = global.THREE;
  var doc = global.document;
  var MANIFEST = global.ConstructionModelManifest || [];
  var DATA = global.ConstructionData || { objects: [], byId: {} };

  var canvas = null;
  var renderer = null;
  var scene = null;
  var camera = null;
  var clock = null;
  var loader = null;

  var models = {};        // assetId -> prototype root（不进场景，addModel / place 时才用）
  var clipsByAsset = {};  // assetId -> AnimationClip[]
  var wordRoots = {};     // wordId -> THREE.Object3D
  var wordById = DATA.byId || {};
  var ready = false;
  var mixers = [];
  var tickers = [];       // function (t, dt)
  var rafId = 0;

  var world = null;       // 立体物（先拾取）
  var ground = null;      // 地面层（后拾取）

  var raycaster = new T.Raycaster();
  var pointer = new T.Vector2();
  var tmpVec = new T.Vector3();

  var camTween = null;
  var selectedId = null;
  var selectionRing = null;
  var orbit = { target: new T.Vector3(0, 6, -4), radius: 170, theta: 0.75, phi: 0.85 };
  var pointers = {};
  var pinchDist = 0;
  var labelsOn = false;
  var labelEls = {};
  var labelLayer = null;

  // ---------------- asset ids ----------------
  var A = {
    excavator: 'tracked-excavator-8ebd3c',
    miniExcavator: 'mini-excavator-cbe1ae',
    bulldozer: 'crawler-bulldozer-b851fb',
    wheelLoader: 'wheeled-loader-29dc45',
    skidSteer: 'skid-steer-loader-268f4d',
    backhoe: 'backhoe-loader-66dccb',
    dumpTruck: 'articulated-dump-truck-ee50f3',
    dumper: 'rigid-site-dumper-224eb0',
    mixerTruck: 'concrete-mixer-truck-4a8d94',
    concretePump: 'concrete-pump-c073ef',
    lorry: 'flatbed-delivery-lorry-571458',
    telehandler: 'telehandler-88c668',
    roadRoller: 'tandem-road-roller-f7d8f3',
    trencher: 'chain-trencher-215857',
    mobileCrane: 'mobile-crane-671d3f',
    cherryPicker: 'cherry-picker-38c4af',
    scissorLift: 'scissor-lift-platform-3eae3f',
    craneTop: 'tower-crane-top-d8d9c9',
    craneMast: 'tower-crane-mast-1784a3',
    siteCabin: 'site-cabin-e9ee10',
    scaffold: 'scaffold-bay-4e051b',
    steelFrame: 'steel-frame-bay-91d3b6',
    core: 'concrete-core-section-39af7c',
    floorPlate: 'metal-deck-floor-plate-6cdd1c',
    formwork: 'formwork-wall-panel-run-52e9f5',
    trench: 'open-trench-bay-45eddb',
    walkway: 'pedestrian-walkway-tunnel-0b194e',
    gantry: 'loading-gantry-34460f',
    hoarding: 'site-hoarding-run-0273b4',
    meshFence: 'mesh-site-fence-run-a798a0',
    smokingShelter: 'smoking-shelter-7e149f',
    banksman: 'crane-banksman-3994e0',
    groundworker: 'groundworker-083f5c',
    siteManager: 'site-manager-d60b95',
    steelErector: 'steel-erector-124bef',
    surveyor: 'surveyor-82e5c7',
    cone: 'site-traffic-cone-d3ce94',
    trafficLight: 'temporary-traffic-light-04c866',
    barrier: 'crash-barrier-run-b47d1d',
    sign: 'site-safety-sign-board-5408d5',
    arrowBoard: 'arrow-board-2eea6b',
    toolVault: 'site-tool-vault-200e38',
    generator: 'site-generator-298792',
    cementMixer: 'cement-mixer-on-a-8fb979',
    pallet: 'material-pallet-6af263',
    skip: 'builder-s-skip-191d35',
    rebar: 'rebar-assembly-889031',
    trenchPlate: 'trench-plate-30c3a3',
    spoilHeap: 'spoil-heap-9aaa11',
    airCompressor: 'towed-air-compressor-11f9ea',
    compactor: 'compactor-plate-e76b28',
    waterBowser: 'water-bowser-f6768c',
    dumpyBag: 'builder-s-dumpy-bag-89fd1b',
    precast: 'precast-concrete-stack-8945ac',
    scaffoldStack: 'scaffold-material-stack-836dd2',
    portableToilet: 'portable-toilet-a3f1a2',
    lightTower: 'site-lighting-tower-674c45',
    wheelWash: 'wheel-wash-d1ca0f',
    tileMud: 'mud-and-rut-tile-858785',
    tileConcrete: 'fresh-concrete-slab-tile-66b6a8',
    tileGravel: 'compacted-hardcore-tile-a7a8ee',
    tileRoad: 'broken-out-road-tile-c9e990'
  };

  // ---------------- colors (kit palette) ----------------
  var COLOR = {
    sky: 0xc6e3f0,
    fog: 0xdcebf2,
    grass: 0x7aa84e,
    dirt: 0x8f6b47,
    asphalt: 0x585e63,
    kerb: 0xc9c7bb,
    safety: 0xe3a31b
  };

  // ---------------- views ----------------
  var VIEWS = {
    overview: { target: [7, 6, -6], position: [92, 70, 104] },
    crane_zone: { target: [-2, 10, -24], position: [58, 44, 46] },
    dig_zone: { target: [32, 2, -20], position: [78, 40, 30] },
    truck_zone: { target: [0, 2, 14], position: [62, 44, 82] },
    cabin_zone: { target: [-26, 2, 18], position: [26, 46, 80] }
  };

  // 聚焦 overrides：整块合并的大目标（地面砖）用指定点，塔吊用更高的取景。
  var FOCUS_OVERRIDE = {
    tower_crane: { target: [21, 27, -36], dist: 118, height: 44 },
    hoarding: { target: [-48, 1.2, -20], dist: 34, height: 18 },
    scaffolding: { target: [0, 4.6, -15.2], dist: 34, height: 18 },
    steel_frame: { target: [0, 4.6, -20], dist: 40, height: 22 },
    floor: { target: [0, 6.3, -20], dist: 38, height: 22 },
    tunnel: { target: [-34, 1.8, 38], dist: 30, height: 16 },
    road: { target: [0, 0, 42], dist: 44, height: 22 },
    gravel: { target: [0, 0, 16], dist: 52, height: 26 },
    concrete: { target: [0, 0, -12], dist: 52, height: 26 },
    mud: { target: [26, 0, -23], dist: 46, height: 23 }
  };

  function $(id) { return doc.getElementById(id); }
  function rad(deg) { return deg * Math.PI / 180; }
  function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)); }

  // ---------------- loading ----------------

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
    mesh.castShadow = false;
    mesh.receiveShadow = false;
  }

  /** 动画片段作用的节点 uuid（这些节点要保留独立，不能并进父级枢轴）。 */
  function animatedNodeIds(animations) {
    var out = {};
    var list = animations || [];
    for (var i = 0; i < list.length; i++) {
      var tracks = list[i].tracks || [];
      for (var j = 0; j < tracks.length; j++) {
        var name = tracks[j].name || '';
        var dot = name.indexOf('.');
        if (dot === 36) out[name.slice(0, dot)] = true;
      }
    }
    return out;
  }

  function rigidOwnerOf(mesh, root, animated) {
    var node = mesh;
    while (node && node !== root) {
      if (animated[node.uuid]) return node;
      if (node.name) return node;      // 命名组 = 枢轴 / 可拆件，各自保持刚性
      node = node.parent;
    }
    return root;
  }

  /** 把一组网格按 owner 的局部空间烘成一个网格。返回合并后的 Mesh 或 null。 */
  function bakeInto(owner, meshes, mat) {
    var totalV = 0;
    var totalI = 0;
    var i, k, j;
    for (i = 0; i < meshes.length; i++) {
      var g0 = meshes[i].geometry;
      if (!g0 || !g0.attributes.position || !g0.attributes.color) return null;
      totalV += g0.attributes.position.count;
      totalI += g0.index ? g0.index.count : g0.attributes.position.count;
    }
    var inv = new T.Matrix4().copy(owner.matrixWorld).invert();
    var P = new Float32Array(totalV * 3);
    var C = new Float32Array(totalV * 3);
    var I = new Uint32Array(totalI);
    var vOff = 0;
    var iOff = 0;
    var rel = new T.Matrix4();
    var v = new T.Vector3();
    for (i = 0; i < meshes.length; i++) {
      var geo = meshes[i].geometry;
      var pos = geo.attributes.position;
      var col = geo.attributes.color;
      rel.multiplyMatrices(inv, meshes[i].matrixWorld);
      for (k = 0; k < pos.count; k++) {
        v.set(pos.getX(k), pos.getY(k), pos.getZ(k)).applyMatrix4(rel);
        P[(vOff + k) * 3] = v.x;
        P[(vOff + k) * 3 + 1] = v.y;
        P[(vOff + k) * 3 + 2] = v.z;
        C[(vOff + k) * 3] = col.getX(k);
        C[(vOff + k) * 3 + 1] = col.getY(k);
        C[(vOff + k) * 3 + 2] = col.getZ(k);
      }
      if (geo.index) {
        var idx = geo.index;
        for (j = 0; j < idx.count; j++) I[iOff + j] = idx.getX(j) + vOff;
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
    var single = new T.Mesh(merged, mat);
    single.userData.merged = true;
    return single;
  }

  /**
   * 刚性合并：每个 owner（命名枢轴 / 动画节点 / 根）名下的静态子网格合成一个 mesh。
   * 蒙皮网格不动。任何一组缺顶点色就整组跳过（保持原样）。
   */
  function mergeRigid(root, animations) {
    root.updateMatrixWorld(true);
    var animated = animatedNodeIds(animations);
    var meshes = [];
    root.traverse(function (n) { if (n.isMesh && !n.isSkinnedMesh) meshes.push(n); });
    if (meshes.length < 2) return;

    var owners = [];
    var groups = [];
    for (var i = 0; i < meshes.length; i++) {
      var owner = rigidOwnerOf(meshes[i], root, animated);
      var at = owners.indexOf(owner);
      if (at < 0) { owners.push(owner); groups.push([]); at = owners.length - 1; }
      groups[at].push(meshes[i]);
    }
    for (var g = 0; g < groups.length; g++) {
      var list = groups[g];
      if (list.length < 2) continue;
      var merged = bakeInto(owners[g], list, list[0].material);
      if (!merged) continue;
      for (var m = 0; m < list.length; m++) {
        var parent = list[m].parent;
        if (parent) parent.remove(list[m]);
      }
      owners[g].add(merged);
    }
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
    var hasSkin = false;
    root.traverse(function (node) { if (node.isSkinnedMesh) hasSkin = true; });
    var mat = createMaterial(false);
    var skinMat = hasSkin ? createMaterial(true) : null;
    root.traverse(function (node) {
      if (!node.isMesh) return;
      patchMaterial(node, node.isSkinnedMesh ? skinMat : mat);
    });
    if (!hasSkin) mergeRigid(root, gltf.animations);
    if (gltf.animations && gltf.animations.length > 0) {
      clipsByAsset[entry.id] = namedClips(root, gltf.animations);
    }
    models[entry.id] = root;
    return root;
  }

  /** glTF 动画轨道按节点 uuid 命名，克隆体会换 uuid。给目标节点起名并改写成按名字找，
   *  这样原型和克隆都能播（如堆料上摇晃的标签牌）。 */
  function namedClips(root, animations) {
    var out = [];
    var serial = 0;
    for (var i = 0; i < animations.length; i++) {
      var clip = animations[i];
      var tracks = [];
      for (var j = 0; j < clip.tracks.length; j++) {
        var track = clip.tracks[j];
        var dot = track.name.indexOf('.');
        if (dot < 0) continue;
        var node = root.getObjectByProperty('uuid', track.name.slice(0, dot));
        if (!node) continue;
        if (!node.name) node.name = 'anim' + (serial++);
        var copy = track.clone();
        copy.name = node.name + track.name.slice(dot);
        tracks.push(copy);
      }
      if (tracks.length > 0) {
        out.push(new T.AnimationClip(clip.name, clip.duration, tracks, clip.blendMode));
      }
    }
    return out;
  }

  /** 给一个实例挂上它自带的动画片段（如标签牌的 tick）。 */
  function bindClips(obj, assetId) {
    var clips = clipsByAsset[assetId];
    if (!clips || clips.length === 0) return;
    var mixer = new T.AnimationMixer(obj);
    mixer.clipAction(clips[0]).play();
    mixers.push({ mixer: mixer });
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
          console.error('ConstructionScene load failures: ' + failed.join('; '));
          onError(failed.join('; '));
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
          base64ToArrayBuffer(global.CONSTRUCTION_MODELS[entry.id]),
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
            if (!global.CONSTRUCTION_MODELS || !global.CONSTRUCTION_MODELS[entry.id]) {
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

  function range(a, b, step) {
    var out = [];
    for (var v = a; v <= b + 1e-6; v += step) out.push(Math.round(v * 1000) / 1000);
    return out;
  }

  /** 轴对齐网格上的格子中心（x 列 × z 行）。 */
  function cells(xs, zs) {
    var out = [];
    for (var i = 0; i < xs.length; i++) {
      for (var j = 0; j < zs.length; j++) out.push([xs[i], zs[j]]);
    }
    return out;
  }

  function flatPlane(w, d, x, z, y, color) {
    var geo = new T.PlaneGeometry(w, d);
    var mat = new T.MeshLambertMaterial({ color: color });
    var mesh = new T.Mesh(geo, mat);
    mesh.rotation.x = -Math.PI / 2;
    mesh.position.set(x, y, z);
    ground.add(mesh);
    return mesh;
  }

  /** 水平地面：矩形外轮廓 + 若干矩形洞（洞用 [x0,x1,z0,z1] 描述）。 */
  function holedGround(outer, holes, y, color) {
    var shape = new T.Shape();
    shape.moveTo(outer[0], -outer[2]);
    shape.lineTo(outer[0], -outer[3]);
    shape.lineTo(outer[1], -outer[3]);
    shape.lineTo(outer[1], -outer[2]);
    shape.lineTo(outer[0], -outer[2]);
    for (var i = 0; i < holes.length; i++) {
      var h = new T.Path();
      h.moveTo(holes[i][0], -holes[i][2]);
      h.lineTo(holes[i][1], -holes[i][2]);
      h.lineTo(holes[i][1], -holes[i][3]);
      h.lineTo(holes[i][0], -holes[i][3]);
      h.lineTo(holes[i][0], -holes[i][2]);
      shape.holes.push(h);
    }
    var geo = new T.ShapeGeometry(shape);
    var mat = new T.MeshLambertMaterial({ color: color });
    var mesh = new T.Mesh(geo, mat);
    mesh.rotation.x = -Math.PI / 2;
    mesh.position.y = y;
    ground.add(mesh);
    return mesh;
  }

  /** 工地泥土地面：带若干 4m 方洞（沟槽要往下挖，地面不能盖住洞口）。 */
  function siteGround(x0, x1, z0, z1, holes, color) {
    var shape = new T.Shape();
    // ShapeGeometry 的正面是 +Z；绕序逆时针，旋转 -90° 后法线朝上。
    shape.moveTo(x0, -z0);
    shape.lineTo(x0, -z1);
    shape.lineTo(x1, -z1);
    shape.lineTo(x1, -z0);
    shape.lineTo(x0, -z0);
    for (var i = 0; i < holes.length; i++) {
      var cx = holes[i][0];
      var cz = holes[i][1];
      var h = new T.Path();
      h.moveTo(cx - 2, -(cz - 2));
      h.lineTo(cx + 2, -(cz - 2));
      h.lineTo(cx + 2, -(cz + 2));
      h.lineTo(cx - 2, -(cz + 2));
      h.lineTo(cx - 2, -(cz - 2));
      shape.holes.push(h);
    }
    var geo = new T.ShapeGeometry(shape);
    var mat = new T.MeshLambertMaterial({ color: color });
    var mesh = new T.Mesh(geo, mat);
    mesh.rotation.x = -Math.PI / 2;
    ground.add(mesh);
    return mesh;
  }

  function box(w, h, d, x, y, z, color, opacity) {
    var geo = new T.BoxGeometry(w, h, d);
    var mat = new T.MeshLambertMaterial({ color: color, transparent: !!opacity, opacity: opacity || 1 });
    var mesh = new T.Mesh(geo, mat);
    mesh.position.set(x, y, z);
    world.add(mesh);
    return mesh;
  }

  /** One merged mesh of flat quads: each quad = [x, z, w, d]. */
  function quadMesh(quads, y, color) {
    var verts = new Float32Array(quads.length * 4 * 3);
    var idx = new Uint32Array(quads.length * 6);
    var vo = 0;
    var io = 0;
    for (var i = 0; i < quads.length; i++) {
      var q = quads[i];
      var x0 = q[0] - q[2] / 2;
      var x1 = q[0] + q[2] / 2;
      var z0 = q[1] - q[3] / 2;
      var z1 = q[1] + q[3] / 2;
      verts[vo * 3] = x0; verts[vo * 3 + 1] = y; verts[vo * 3 + 2] = z0;
      verts[vo * 3 + 3] = x1; verts[vo * 3 + 4] = y; verts[vo * 3 + 5] = z0;
      verts[vo * 3 + 6] = x1; verts[vo * 3 + 7] = y; verts[vo * 3 + 8] = z1;
      verts[vo * 3 + 9] = x0; verts[vo * 3 + 10] = y; verts[vo * 3 + 11] = z1;
      idx[io] = vo; idx[io + 1] = vo + 2; idx[io + 2] = vo + 1;
      idx[io + 3] = vo; idx[io + 4] = vo + 3; idx[io + 5] = vo + 2;
      vo += 4;
      io += 6;
    }
    var geo = new T.BufferGeometry();
    geo.setAttribute('position', new T.BufferAttribute(verts, 3));
    geo.setIndex(new T.BufferAttribute(idx, 1));
    var mat = new T.MeshBasicMaterial({ color: color });
    var mesh = new T.Mesh(geo, mat);
    ground.add(mesh);
    return mesh;
  }

  /** 把一个原型按多组摆放烘成一个静态 mesh（地面砖 / 钢架 / 脚手架 / 围挡…）。
   *  placements: [[x, y, z, rotYDeg], ...] */
  function mergePlacements(assetId, placements, wordId, host) {
    var proto = models[assetId];
    if (!proto) return null;
    var meshes = [];
    proto.traverse(function (n) { if (n.isMesh) meshes.push(n); });
    if (meshes.length === 0) return null;

    var totalV = 0;
    var totalI = 0;
    var i, k, j;
    for (i = 0; i < meshes.length; i++) {
      var g0 = meshes[i].geometry;
      if (!g0.attributes.color) return null;
      totalV += g0.attributes.position.count;
      totalI += g0.index ? g0.index.count : g0.attributes.position.count;
    }
    totalV *= placements.length;
    totalI *= placements.length;

    var P = new Float32Array(totalV * 3);
    var C = new Float32Array(totalV * 3);
    var I = new Uint32Array(totalI);
    var vOff = 0;
    var iOff = 0;
    var v = new T.Vector3();
    var m = new T.Matrix4();
    var rot = new T.Matrix4();
    var rel = new T.Matrix4();
    var rootInv = new T.Matrix4();
    proto.updateMatrixWorld(true);
    rootInv.copy(proto.matrixWorld).invert();
    for (var p = 0; p < placements.length; p++) {
      var pl = placements[p];
      rot.makeRotationY(rad(pl[3] || 0));
      rot.setPosition(pl[0], pl[1] || 0, pl[2]);
      for (i = 0; i < meshes.length; i++) {
        var geo = meshes[i].geometry;
        var pos = geo.attributes.position;
        var col = geo.attributes.color;
        rel.multiplyMatrices(rootInv, meshes[i].matrixWorld);
        m.multiplyMatrices(rot, rel);
        for (k = 0; k < pos.count; k++) {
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
          for (j = 0; j < idx.count; j++) I[iOff + j] = idx.getX(j) + vOff;
          iOff += idx.count;
        } else {
          for (var q = 0; q < pos.count; q++) I[iOff + q] = q + vOff;
          iOff += pos.count;
        }
        vOff += pos.count;
      }
    }
    var merged = new T.BufferGeometry();
    merged.setAttribute('position', new T.BufferAttribute(P, 3));
    merged.setAttribute('color', new T.BufferAttribute(C, 3));
    merged.setIndex(new T.BufferAttribute(I, 1));
    merged.computeBoundingSphere();
    var single = new T.Mesh(merged, createMaterial(false));
    single.userData.merged = true;
    (host || world).add(single);
    tagWord(single, wordId);
    return single;
  }

  function cellPlacements(list, y, rotY) {
    var out = [];
    for (var i = 0; i < list.length; i++) out.push([list[i][0], y || 0, list[i][1], rotY || 0]);
    return out;
  }

  /** 原型本体进场景（蒙皮人物 / 带动画的词目标用这个；每个资产只能用一次）。 */
  function addModel(assetId, x, y, z, rotY, scale, wordId) {
    var root = models[assetId];
    if (!root) { console.warn('ConstructionScene: missing model ' + assetId); return null; }
    root.position.set(x, y, z);
    root.rotation.y = rad(rotY || 0);
    if (scale) root.scale.setScalar(scale);
    if (wordId) tagWord(root, wordId);
    var skinned = false;
    root.traverse(function (node) { if (node.isSkinnedMesh) skinned = true; });
    if (skinned) relaxArms(root);
    world.add(root);
    bindClips(root, assetId);
    return root;
  }

  /** 静态克隆（不能用于蒙皮人物）。 */
  function place(assetId, x, y, z, rotY, scale, wordId) {
    var root = models[assetId];
    if (!root) { console.warn('ConstructionScene: missing model ' + assetId); return null; }
    var obj = root.clone(true);
    obj.position.set(x, y, z);
    obj.rotation.y = rad(rotY || 0);
    if (scale) obj.scale.setScalar(scale);
    if (wordId) tagWord(obj, wordId);
    world.add(obj);
    bindClips(obj, assetId);
    return obj;
  }

  function pivot(obj, name) {
    var node = obj.getObjectByName(name);
    return node || null;
  }

  // ---------------- motion ----------------

  /** 矩形环路 → 每个角先切出一段 cut 米的短边 → Chaikin 圆角 → 按弧长取点。
   *  先切短边是为了让圆角只收进 cut 米以内（直接 Chaikin 会切掉长边的 1/4，车就开出路面了）。 */
  function roundedLoop(corners, cut, iterations) {
    var pts = [];
    for (var i = 0; i < corners.length; i++) {
      var prev = corners[(i + corners.length - 1) % corners.length];
      var cur = corners[i];
      var next = corners[(i + 1) % corners.length];
      pts.push(cutPoint(cur, prev, cut));
      pts.push(cutPoint(cur, next, cut));
    }
    return makeLoop(pts, iterations);
  }

  function cutPoint(from, to, cut) {
    var dx = to[0] - from[0];
    var dz = to[1] - from[1];
    var len = Math.sqrt(dx * dx + dz * dz) || 1;
    var c = Math.min(cut, len * 0.4);
    return [from[0] + dx / len * c, from[1] + dz / len * c];
  }

  /** 闭合折线 → Chaikin 圆角 → 按弧长取点。 */
  function makeLoop(points, iterations) {
    var pts = points.slice();
    for (var it = 0; it < (iterations || 2); it++) {
      var next = [];
      for (var i = 0; i < pts.length; i++) {
        var a = pts[i];
        var b = pts[(i + 1) % pts.length];
        next.push([a[0] * 0.75 + b[0] * 0.25, a[1] * 0.75 + b[1] * 0.25]);
        next.push([a[0] * 0.25 + b[0] * 0.75, a[1] * 0.25 + b[1] * 0.75]);
      }
      pts = next;
    }
    var seg = [];
    var length = 0;
    for (var k = 0; k < pts.length; k++) {
      var p0 = pts[k];
      var p1 = pts[(k + 1) % pts.length];
      var len = Math.sqrt((p1[0] - p0[0]) * (p1[0] - p0[0]) + (p1[1] - p0[1]) * (p1[1] - p0[1]));
      seg.push({ x: p0[0], z: p0[1], dx: (p1[0] - p0[0]) / len, dz: (p1[1] - p0[1]) / len, len: len, at: length });
      length += len;
    }
    return {
      length: length,
      at: function (s, out) {
        s = ((s % length) + length) % length;
        for (var i = 0; i < seg.length; i++) {
          if (s >= seg[i].at && s <= seg[i].at + seg[i].len) {
            var d = s - seg[i].at;
            out.set(seg[i].x + seg[i].dx * d, 0, seg[i].z + seg[i].dz * d);
            return out;
          }
        }
        out.set(seg[0].x, 0, seg[0].z);
        return out;
      }
    };
  }

  /** 沿环路匀速行驶的装饰车（不是词目标）。 */
  function driveLoop(obj, loop, s0, speed, wheels) {
    if (!obj) return;
    markDynamic(obj);
    var s = s0;
    var here = new T.Vector3();
    var ahead = new T.Vector3();
    var nodes = [];
    for (var w = 0; w < (wheels || []).length; w++) {
      var node = obj.getObjectByName(wheels[w]);
      if (node) nodes.push(node);
    }
    tickers.push(function (t, dt) {
      s += dt * speed;
      loop.at(s, here);
      loop.at(s + 2, ahead);
      obj.position.set(here.x, 0, here.z);
      obj.rotation.y = Math.atan2(ahead.x - here.x, ahead.z - here.z);
      var spin = dt * speed * 2.2;
      for (var i = 0; i < nodes.length; i++) nodes[i].rotation.x += spin;
    });
  }

  function animate(fn) { tickers.push(fn); }

  /** 标成"会动"：这些对象保留内部结构（枢轴要转）。其余静态件摆好姿态后整体合并。 */
  function markDynamic(obj) {
    if (obj) obj.userData.dynamic = true;
    return obj;
  }

  /** 把一个静态对象的全部非蒙皮网格烘成它自身坐标系下的一个网格。
   *  蒙皮网格（人物）跳过；缺顶点色的组跳过。 */
  function collapseStatic(obj) {
    if (!obj || obj.userData.dynamic) return obj;
    var skinned = false;
    var meshes = [];
    obj.traverse(function (node) {
      if (node.isSkinnedMesh) skinned = true;
      if (node.isMesh && !node.isSkinnedMesh) meshes.push(node);
    });
    if (skinned || meshes.length < 2) return obj;
    var single = bakeInto(obj, meshes, meshes[0].material);
    if (!single) return obj;
    for (var i = 0; i < meshes.length; i++) {
      if (meshes[i].parent) meshes[i].parent.remove(meshes[i]);
    }
    obj.add(single);
    return obj;
  }

  /** 世界搭完后：除了标记为会动的，全部合并。 */
  function collapseWorld() {
    var kids = world.children.slice();
    for (var i = 0; i < kids.length; i++) collapseStatic(kids[i]);
  }

  /** 自卸卡车出厂姿态车斗是翘起的：dump-body 绕 x 转 +50° 放平（连带斗里的土）。 */
  function layDumpBed(obj) {
    var body = obj ? pivot(obj, 'dump-body') : null;
    if (body) body.rotation.x = rad(50);
    return obj;
  }

  /**
   * 这个 kit 的人物预览 GLB 带骨骼但不带动画片段，绑定位是 T 字姿势。
   * 把两条上臂绕「身体前后轴」往下转，得到自然垂放的 A 字站姿（肘以下跟着动）。
   */
  function relaxArms(root) {
    root.updateMatrixWorld(true);
    // 身体前方在人物自身坐标系里是 +Z；先换算到世界，再换算到上臂父节点的局部空间，
    // 这样人物被摆成任何朝向都能正确放下手臂。
    var rootQ = new T.Quaternion();
    root.getWorldQuaternion(rootQ);
    var forward = new T.Vector3(0, 0, 1).applyQuaternion(rootQ);
    var names = ['LeftArm', 'RightArm'];
    for (var i = 0; i < names.length; i++) {
      var bone = root.getObjectByName(names[i]);
      var fore = root.getObjectByName(i === 0 ? 'LeftForeArm' : 'RightForeArm');
      if (!bone || !fore) continue;
      var a = bone.getWorldPosition(new T.Vector3());
      var b = fore.getWorldPosition(new T.Vector3());
      var dir = b.sub(a).normalize();
      var parentQ = new T.Quaternion();
      bone.parent.getWorldQuaternion(parentQ);
      var axis = forward.clone().applyQuaternion(parentQ.invert()).normalize();
      var turn = dir.x >= 0 ? -68 : 68;
      bone.quaternion.premultiply(new T.Quaternion().setFromAxisAngle(axis, rad(turn)));
    }
    root.updateMatrixWorld(true);
  }

  // ---------------- world ----------------

  // 塔吊转顶的朝向：让 32m 吊臂指向西南侧的在建楼（实测模型后确定，见 README 的 kit notes）。
  var TOP_YAW = 135;
  var TRENCH_CELL = { x: [26, 30, 34], z: -10, alongX: true };
  var LOOP = null;

  function buildGround() {
    var pits = [];
    for (var i = 0; i < TRENCH_CELL.x.length; i++) {
      pits.push([TRENCH_CELL.x[i] - 2, TRENCH_CELL.x[i] + 2,
        TRENCH_CELL.z - 2, TRENCH_CELL.z + 2]);
    }
    // 草地挖掉工地矩形与沟槽坑，否则草地会从沟底透出来
    holedGround([-150, 150, -136, 144], [[-52, 52, -44, 40]].concat(pits), -0.03, COLOR.grass);
    var holes = [];
    for (var h = 0; h < TRENCH_CELL.x.length; h++) holes.push([TRENCH_CELL.x[h], TRENCH_CELL.z]);
    siteGround(-52, 52, -44, 40, holes, COLOR.dirt);
    for (var f = 0; f < TRENCH_CELL.x.length; f++) {
      flatPlane(4, 4, TRENCH_CELL.x[f], TRENCH_CELL.z, -1.66, 0x5a4530);
    }
    // 门口的公共马路：沥青底 + kit 的破路面砖铺靠近工地的一车道
    flatPlane(110, 12, 0, 46, -0.01, COLOR.asphalt);
    flatPlane(110, 1.2, 0, 39.8, 0.02, COLOR.kerb);
    mergePlacements(A.tileRoad, cellPlacements(cells(range(-46, 46, 4), [42]), 0), 'road', ground);
    // 运输路（碎石）+ 楼板垫层（混凝土）+ 挖土区（泥地）
    var gravelCells = [];
    gravelCells = gravelCells.concat(cells([-14, 14], range(-30, -10, 4)));
    gravelCells = gravelCells.concat(cells(range(-10, 10, 4), [-34, -6]));
    gravelCells = gravelCells.concat(cells([-14, 14], [-34, -6]));
    gravelCells = gravelCells.concat(cells([-2, 2], range(-2, 30, 4)));
    mergePlacements(A.tileGravel, cellPlacements(gravelCells, 0), 'gravel', ground);
    mergePlacements(A.tileConcrete, cellPlacements(cells(range(-10, 10, 4), range(-30, -10, 4)), 0),
      'concrete', ground);
    mergePlacements(A.tileMud, cellPlacements(cells(range(24, 36, 4), range(-34, -22, 4)), 0), 'mud', ground);
  }

  function buildBoundary() {
    var hoard = [];
    hoard = hoard.concat(cells(range(-46, 46, 4), [-40]).map(function (c) { return [c[0], 0, c[1], 180]; }));
    hoard = hoard.concat(cells([-48], range(-38, -2, 4)).map(function (c) { return [c[0], 0, c[1], -90]; }));
    hoard = hoard.concat(cells([48], range(-38, -2, 4)).map(function (c) { return [c[0], 0, c[1], 90]; }));
    hoard = hoard.concat(cells(range(16, 46, 4), [40]).map(function (c) { return [c[0], 0, c[1], 0]; }));
    mergePlacements(A.hoarding, hoard, 'hoarding');
    mergePlacements(A.meshFence, cellPlacements(cells(range(-26, -14, 4), [0]), 0), 'fence');
    mergePlacements(A.walkway, cellPlacements(cells(range(-40, -28, 4), [38]), 0), 'tunnel');
    mergePlacements(A.gantry, cellPlacements(cells([20, 24], [37]), 0), null);
  }

  function buildBuilding() {
    var frames = [];
    var floors = [];
    var x, z, lvl;
    for (lvl = 0; lvl < 3; lvl++) {
      for (x = -4; x <= 4; x += 4) {
        for (z = -22; z <= -18; z += 4) frames.push([x, lvl * 3, z, 0]);
      }
    }
    for (lvl = 1; lvl <= 2; lvl++) {
      for (x = -4; x <= 4; x += 4) {
        for (z = -22; z <= -18; z += 4) floors.push([x, lvl * 3, z, 0]);
      }
    }
    floors.push([-4, 9, -18, 0]);
    floors.push([-4, 9, -22, 0]);
    mergePlacements(A.steelFrame, frames, 'steel_frame');
    mergePlacements(A.floorPlate, floors, 'floor');
    // 脚手架：南立面 3 跨 + 东立面 2 跨，各 3 层
    var scaf = [];
    for (lvl = 0; lvl < 3; lvl++) {
      for (x = -4; x <= 4; x += 4) scaf.push([x, lvl * 3.1, -15.2, 0]);
      for (z = -22; z <= -18; z += 4) scaf.push([6.8, lvl * 3.1, z, 90]);
    }
    mergePlacements(A.scaffold, scaf, 'scaffolding');
    // 混凝土核心筒：楼北侧两片墙，各叠两段
    mergePlacements(A.core, [[-2, 0, -28, 0], [-2, 6.64, -28, 0], [2, 0, -28, 0], [2, 6.64, -28, 0]], null);
    // 顶层模板（在建）
    mergePlacements(A.formwork, [[0, 9, -20, 0]], null);
  }

  function buildTowerCrane() {
    var mastPl = [[20, 0, -36, 0], [20, 15, -36, 0]];
    var masts = mergePlacements(A.craneMast, mastPl, null);
    var top = markDynamic(addModel(A.craneTop, 20, 30, -36, TOP_YAW, 1, null));
    // 塔吊整体是一个词：塔身与转顶都算 tower_crane
    if (top) {
      wordRoots['tower_crane'] = top;
      tagWord(top, 'tower_crane');
      if (masts) tagWord(masts, 'tower_crane');
    }
    var turn = top ? pivot(top, 'turntable') : null;
    var trolley = top ? pivot(top, 'trolley') : null;
    var hook = top ? pivot(top, 'hook') : null;
    if (turn) {
      animate(function (t) {
        turn.rotation.y = rad(28 * Math.sin(t * 0.16));
        if (trolley) trolley.position.x = 3 + 6 * Math.sin(t * 0.11 + 1.3);
        if (hook) hook.position.y = -14 - 7 * (0.5 + 0.5 * Math.sin(t * 0.21));
      });
    }
  }

  function buildCraneZone() {
    buildBuilding();
    buildTowerCrane();

    var crane = addModel(A.mobileCrane, -36, 0, -34, 90, 1, 'crane');
    if (crane) {
      var lift = pivot(crane, 'lift');
      var ext = pivot(crane, 'extend');
      if (lift) lift.rotation.x = rad(-34);
      if (ext) ext.position.z = 2.4;
    }
    // 高空作业车 / 剪叉升降车出厂就是升起的工作姿态，保持不动。
    addModel(A.cherryPicker, 18, 0, -20, -90, 1, 'cherry_picker');
    addModel(A.scissorLift, -20, 0, -18, 90, 1, 'scissor_lift');
    addModel(A.banksman, 10, 0, -12, 150, 1, 'banksman');
    addModel(A.steelErector, 9.5, 0, -18, -90, 1, 'steel_erector');
    addModel(A.rebar, -24, 0, -8, 20, 1, 'rebar');
    place(A.rebar, -24, 0, -5, -15, 1, 'rebar');
    place(A.rebar, -21, 0, -6, 40, 1, 'rebar');
    addModel(A.concretePump, -26, 0, -14, 180, 1, 'concrete_pump');
    addModel(A.telehandler, -28, 0, -24, 90, 1, 'telehandler');
    place(A.precast, -34, 0, -20, 0, 1, null);
    place(A.scaffoldStack, -34, 0, -26, 0, 1, null);
  }

  function buildDigZone() {
    var ex = markDynamic(addModel(A.excavator, 28, 0, -30, 40, 1, 'excavator'));
    if (ex) {
      var turn = pivot(ex, 'turntable');
      var boom = pivot(ex, 'boom');
      var dipper = pivot(ex, 'dipper');
      var bucket = pivot(ex, 'bucket');
      animate(function (t) {
        if (turn) turn.rotation.y = rad(30 * Math.sin(t * 0.35));
        if (boom) boom.rotation.x = rad(-7 + 11 * Math.cos(t * 0.7));
        if (dipper) dipper.rotation.x = rad(8 + 27 * Math.sin(t * 0.7));
        if (bucket) bucket.rotation.x = rad(-15 + 25 * Math.sin(t * 0.7 + 1.4));
      });
    }
    addModel(A.miniExcavator, 24, 0, -16, 90, 1, 'mini_excavator');
    addModel(A.bulldozer, 42, 0, -14, -110, 1, 'bulldozer');
    addModel(A.dumper, 33, 0, -15, -90, 1, 'dumper');
    addModel(A.trencher, 21, 0, -10, -90, 1, 'trencher');
    addModel(A.groundworker, 28, 0, -6.5, 180, 1, 'groundworker');
    addModel(A.spoilHeap, 41, 0, -34, 15, 1, 'soil_pile');
    place(A.spoilHeap, 44, 0, -28, 70, 1, 'soil_pile');
    place(A.spoilHeap, 40, 0, -22, 130, 1, 'soil_pile');
    mergePlacements(A.trench, cellPlacements(cells(TRENCH_CELL.x, [TRENCH_CELL.z]), 0,
      TRENCH_CELL.alongX ? 0 : 90), 'trench', ground);
    // 东边两跨沟上盖钢板，西边一跨敞开——沟和钢板都看得见
    addModel(A.trenchPlate, 34, 0, -10, 0, 1, 'steel_plate');
    place(A.trenchPlate, 30, 0, -10, 0, 1, 'steel_plate');

    // 装饰：小翻斗车在挖土区和土堆之间来回跑
    var digLoop = roundedLoop([[32, -28], [37, -28], [37, -21], [32, -21]], 1.4, 2);
    driveLoop(place(A.dumper, 0, 0, 0, 0, 1, null), digLoop, 0, 2.2, ['wheel-fl', 'wheel-fr', 'wheel-rl', 'wheel-rr']);
  }

  function buildTruckZone() {
    layDumpBed(addModel(A.dumpTruck, -2, 0, 14, 180, 1, 'dump_truck'));
    addModel(A.mixerTruck, -9, 0, 2, 90, 1, 'mixer_truck');
    var mixer = markDynamic(wordRoots['mixer_truck']);
    if (mixer) {
      var drum = pivot(mixer, 'drum');
      if (drum) animate(function (t, dt) { drum.rotation.z += dt * 1.1; });
    }
    addModel(A.lorry, 8, 0, 2, -90, 1, 'lorry');
    addModel(A.wheelLoader, 9, 0, 22, -90, 1, 'wheel_loader');
    addModel(A.backhoe, -8, 0, 24, 90, 1, 'backhoe_loader');
    addModel(A.roadRoller, 2, 0, 29, 0, 1, 'road_roller');
    place(A.skidSteer, -22, 0, 4, -135, 1, null);
    addModel(A.wheelWash, 0, 0, 36, 0, 1, 'wheel_wash');
    addModel(A.trafficLight, 8, 0, 37, 0, 1, 'traffic_light');
    addModel(A.arrowBoard, -8, 0, 37, 0, 1, 'arrow_sign');
    addModel(A.barrier, -14, 0, 37, 0, 1, 'barrier');
    place(A.barrier, -18, 0, 37, 0, 1, 'barrier');
    place(A.barrier, -22, 0, 37, 0, 1, 'barrier');
    addModel(A.cone, -4, 0, 39, 0, 1, 'traffic_cone');
    var coneAt = [[5, 8], [-5, 16], [5, 16], [-5, 24], [5, 24], [-5, 33], [5, 33]];
    for (var i = 0; i < coneAt.length; i++) {
      place(A.cone, coneAt[i][0], 0, coneAt[i][1], 0, 1, 'traffic_cone');
    }

    // 装饰：两辆车沿环形运输路行驶（词目标是停着的那辆）
    LOOP = roundedLoop([[-14, -6], [-14, -34], [14, -34], [14, -6]], 5, 2);
    driveLoop(place(A.mixerTruck, 0, 0, 0, 0, 1, null), LOOP, LOOP.length * 0.15, 3.4,
      ['wheel-fl', 'wheel-fr', 'wheel-rl', 'wheel-rr']);
    var decoTruck = layDumpBed(place(A.dumpTruck, 0, 0, 0, 0, 1, null));
    driveLoop(decoTruck, LOOP, LOOP.length * 0.65, 3.0,
      ['wheel-fl', 'wheel-fr', 'wheel-rl', 'wheel-rr']);
  }

  function buildCabinZone() {
    addModel(A.siteCabin, -34, 0, 16, 90, 1, 'site_cabin');
    addModel(A.portableToilet, -44, 0, 8, 0, 1, 'portable_toilet');
    place(A.portableToilet, -44, 0, 10.5, 0, 1, 'portable_toilet');
    addModel(A.toolVault, -24, 0, 12, 0, 1, 'toolbox');
    addModel(A.generator, -28, 0, 6, 90, 1, 'generator');
    var mixer = markDynamic(addModel(A.cementMixer, -20, 0, 8, 0, 1, 'cement_mixer'));
    if (mixer) {
      var dm = pivot(mixer, 'drum');
      if (dm) animate(function (t, dt) { dm.rotation.y += dt * 1.6; });
    }
    addModel(A.pallet, -16, 0, 14, 10, 1, 'pallet');
    place(A.pallet, -16, 0, 16.4, -8, 1, 'pallet');
    place(A.pallet, -18.4, 0, 15.2, 95, 1, 'pallet');
    addModel(A.skip, -30, 0, 26, 0, 1, 'skip');
    addModel(A.lightTower, -26, 0, 34, 90, 1, 'light_tower');
    addModel(A.sign, 11, 0, 37, 0, 1, 'sign');
    addModel(A.siteManager, -29, 0, 12, 140, 1, 'site_manager');
    addModel(A.surveyor, -12, 0, 6, -120, 1, 'surveyor');
    // 装饰件
    place(A.smokingShelter, -44, 0, 28, 0, 1, null);
    place(A.airCompressor, -40, 0, 14, 90, 1, null);
    place(A.compactor, -26, 0, 20, 40, 1, null);
    place(A.waterBowser, -40, 0, 20, 90, 1, null);
    place(A.dumpyBag, -20, 0, 27, 20, 1, null);
    place(A.dumpyBag, -20, 0, 29.4, -35, 1, null);
  }

  function buildWorld() {
    world = new T.Group();
    ground = new T.Group();
    scene.add(ground);
    scene.add(world);

    buildGround();
    buildBoundary();
    buildCraneZone();
    buildDigZone();
    buildTruckZone();
    buildCabinZone();

    collapseWorld();
    buildSelectionRing();
    buildLabels();
  }

  function buildSelectionRing() {
    var geo = new T.RingGeometry(2.2, 3.0, 40);
    var mat = new T.MeshBasicMaterial({ color: COLOR.safety, transparent: true, opacity: 0.9, side: T.DoubleSide, depthWrite: false });
    selectionRing = new T.Mesh(geo, mat);
    selectionRing.rotation.x = -Math.PI / 2;
    selectionRing.visible = false;
    selectionRing.renderOrder = 5;
    scene.add(selectionRing);
  }

  function buildLabels() {
    labelLayer = $('labelLayer');
    if (!labelLayer) return;
    for (var i = 0; i < DATA.objects.length; i++) {
      var o = DATA.objects[i];
      var el = doc.createElement('div');
      el.className = 'construction-label';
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

  var labelTmp = new T.Vector3();
  function updateLabels() {
    if (!labelsOn || !labelLayer) return;
    var rect = canvas.getBoundingClientRect();
    for (var i = 0; i < DATA.objects.length; i++) {
      var o = DATA.objects[i];
      var el = labelEls[o.id];
      if (!el) continue;
      var anchor = labelAnchor(o.id);
      if (!anchor) { el.hidden = true; continue; }
      labelTmp.set(anchor[0], anchor[1], anchor[2]).project(camera);
      if (labelTmp.z > 1 || labelTmp.z < -1) { el.hidden = true; continue; }
      var x = (labelTmp.x * 0.5 + 0.5) * rect.width;
      var y = (-labelTmp.y * 0.5 + 0.5) * rect.height;
      if (x < -40 || x > rect.width + 40 || y < -20 || y > rect.height + 20) { el.hidden = true; continue; }
      el.hidden = false;
      el.style.transform = 'translate(' + x + 'px,' + y + 'px) translate(-50%,-100%)';
    }
  }

  // ---------------- focus ----------------

  // 自检探测点：包围盒中心落在空处 / 别的物体里的目标，给出确定在它表面上的世界坐标。
  var PROBE_OVERRIDE = {
    hoarding: [[-48, 1.2, -20], [-48, 1.2, -36], [0, 1.2, -40], [48, 1.2, -20], [30, 1.2, 40]],
    tunnel: [[-34, 3.6, 38], [-38, 2.0, 36.6], [-30, 2.0, 39.4]],
    scaffolding: [[-4, 1.95, -15.2], [4, 1.95, -15.2], [6.8, 5.05, -20], [0, 5.05, -15.2]],
    steel_frame: [[-6, 1.5, -24], [6, 1.5, -24], [-6, 4.5, -16], [6, 7.5, -16]],
    floor: [[0, 3.3, -20], [0, 6.3, -20], [-4, 9.3, -20]],
    tower_crane: [[20, 12, -36], [20, 24, -36]]
  };

  function focusOverride(wordId) {
    var o = FOCUS_OVERRIDE[wordId];
    return o ? o : null;
  }

  /** 词目标的包围盒世界坐标（无场景根时返回 null）。 */
  function wordBox(wordId) {
    var root = wordRoots[wordId];
    if (!root) return null;
    root.updateMatrixWorld(true);
    return new T.Box3().setFromObject(root);
  }

  /** 标签锚点：物体顶上方；大地块 / 塔吊用 override。 */
  function labelAnchor(wordId) {
    var o = focusOverride(wordId);
    var box = wordBox(wordId);
    if (!box) return o ? [o.target[0], o.target[1] + 6, o.target[2]] : null;
    var top = box.max.y;
    if (o && wordId !== 'tower_crane') top = o.target[1] + 5;
    var base = o ? o.target : [0, 0, 0];
    var x = o && wordId !== 'tower_crane' ? o.target[0] : (box.min.x + box.max.x) / 2;
    var z = o && wordId !== 'tower_crane' ? o.target[2] : (box.min.z + box.max.z) / 2;
    return [x, Math.min(top + 1.5, 46), z];
  }

  /** 自检用：某个词在物体表面的若干世界坐标探测点。 */
  function wordProbePoints(wordId) {
    var o = focusOverride(wordId);
    var box = wordBox(wordId);
    var out = [];
    if (PROBE_OVERRIDE[wordId]) return PROBE_OVERRIDE[wordId].slice();
    if (o && wordId !== 'tower_crane') {
      out.push([o.target[0], 0.35, o.target[2]]);
      return out;
    }
    if (!box) return out;
    var size = box.getSize(new T.Vector3());
    var cx = (box.min.x + box.max.x) / 2;
    var cz = (box.min.z + box.max.z) / 2;
    var ys = [box.min.y + size.y * 0.5, box.min.y + size.y * 0.3, box.min.y + size.y * 0.72];
    var xs = [0, 0.26, -0.26];
    var zs = [0, 0.26, -0.26];
    for (var i = 0; i < ys.length; i++) {
      for (var j = 0; j < xs.length; j++) {
        out.push([cx + size.x * xs[j], ys[i], cz + size.z * zs[(j + i) % 3]]);
      }
    }
    return out;
  }

  function focusParams(wordId) {
    var o = focusOverride(wordId);
    var box = wordBox(wordId);
    if (o && box) {
      var d = o.dist;
      var h = o.height;
      var ty = o.target[1];
      if (camera.aspect < 1) { d *= 1.4; h *= 1.1; ty -= d * 0.28; }
      if (camera.aspect < 1) {
        return { target: [o.target[0], ty, o.target[2]],
          pos: [o.target[0] + d * 0.72, o.target[1] + h, o.target[2] + d * 0.72], center: o.target };
      }
      return { target: o.target, pos: [o.target[0] + d * 0.72, o.target[1] + h, o.target[2] + d * 0.72], center: o.target };
    }
    if (!box) return null;
    var center = box.getCenter(new T.Vector3());
    var size = box.getSize(new T.Vector3());
    var radius = Math.max(size.x, size.z, size.y * 0.6) * 0.5;
    var dist = Math.min(120, Math.max(15, radius * 2.1 + 5));
    var height = Math.max(8, Math.min(60, radius * 1.1 + 6));
    var targetY = center.y + size.y * 0.15;
    if (camera.aspect < 1) {
      // 竖屏时底部学习面板展开会盖住下半屏：把取景目标压低，让目标物体落在可见的上半区。
      dist *= 1.4;
      height *= 1.1;
      targetY -= dist * 0.34;
    }
    return {
      target: [center.x, targetY, center.z],
      pos: [center.x + dist * 0.75, center.y + height, center.z + dist * 0.75],
      center: [center.x, 0, center.z]
    };
  }

  function focusWord(wordId) {
    var f = focusParams(wordId);
    if (!f) return;
    selectedId = wordId;
    tweenCamera(f.pos, f.target);
    if (selectionRing) {
      selectionRing.visible = true;
      selectionRing.position.set(f.center[0], 0.09, f.center[2]);
    }
  }

  function setView(focus) {
    var v = VIEWS[focus] || VIEWS.overview;
    var t = new T.Vector3(v.target[0], v.target[1], v.target[2]);
    var p = new T.Vector3(v.position[0], v.position[1], v.position[2]);
    var off = p.sub(t);
    if (camera.aspect < 1) off.multiplyScalar(1.55);
    tweenCamera([t.x + off.x, t.y + off.y, t.z + off.z], v.target);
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
    orbit.phi = Math.acos(clamp(d.y / r, -1, 1));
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
          orbit.radius = clamp(orbit.radius * (pinchDist / d), 14, 420);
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
      orbit.radius = clamp(orbit.radius * Math.exp(e.deltaY * 0.0012), 14, 420);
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
    renderer = new T.WebGLRenderer({ canvas: canvas, antialias: true, alpha: false });
    renderer.setPixelRatio(Math.min(global.devicePixelRatio || 1, 2));
    renderer.setSize(canvas.clientWidth || 1, canvas.clientHeight || 1, false);
    renderer.outputEncoding = T.sRGBEncoding;
    scene = new T.Scene();
    scene.background = new T.Color(COLOR.sky);
    scene.fog = new T.Fog(COLOR.fog, 230, 640);
    camera = new T.PerspectiveCamera(45, 1, 0.5, 2500);
    camera.position.set(92, 70, 104);
    camera.userData.target = new T.Vector3(7, 6, -6);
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
    var hemi = new T.HemisphereLight(0xffffff, 0x8a7f6a, 0.82);
    hemi.position.set(0, 200, 0);
    scene.add(hemi);
    var sun = new T.DirectionalLight(0xfff2dd, 0.62);
    sun.position.set(-120, 160, 90);
    scene.add(sun);
    var fill = new T.DirectionalLight(0xbfd8ea, 0.26);
    fill.position.set(140, 80, -120);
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
    var t = clock.elapsedTime;
    for (var i = 0; i < mixers.length; i++) mixers[i].mixer.update(dt);
    for (var j = 0; j < tickers.length; j++) tickers[j](t, dt);
    updateCamera(dt);
    renderer.render(scene, camera);
  }

  function start() {
    if (rafId === 0) loop();
  }

  function setViewInstant(focus) {
    var v = VIEWS[focus] || VIEWS.overview;
    var t = new T.Vector3(v.target[0], v.target[1], v.target[2]);
    var p = new T.Vector3(v.position[0], v.position[1], v.position[2]);
    var off = p.sub(t);
    if (camera.aspect < 1) off.multiplyScalar(1.55);
    applyCameraNow([t.x + off.x, t.y + off.y, t.z + off.z], v.target);
  }

  function focusWordInstant(wordId) {
    var f = focusParams(wordId);
    if (!f) return;
    applyCameraNow(f.pos, f.target);
    if (selectionRing) {
      selectionRing.visible = true;
      selectionRing.position.set(f.center[0], 0.09, f.center[2]);
    }
  }

  function setCameraInstant(pos, target) {
    applyCameraNow(pos, target);
  }

  function getWordRoot(wordId) { return wordRoots[wordId] || null; }

  /** 两段拾取：先打立体物，没打到任何东西才打地面层（地面三角形多，放后面）。 */
  function pick(clientX, clientY) {
    if (!canvas) return null;
    var rect = canvas.getBoundingClientRect();
    pointer.x = ((clientX - rect.left) / rect.width) * 2 - 1;
    pointer.y = -((clientY - rect.top) / rect.height) * 2 + 1;
    raycaster.setFromCamera(pointer, camera);
    var solid = firstWord(raycaster.intersectObject(world, true));
    if (solid !== undefined) return solid;
    return firstWord(raycaster.intersectObject(ground, true));
  }

  /** 返回第一个带词的命中；打到了东西但都没词 → null（被装饰物挡住，不算点到地面）。 */
  function firstWord(hits) {
    var blocked = false;
    for (var i = 0; i < hits.length; i++) {
      var node = hits[i].object;
      while (node) {
        if (node.userData && node.userData.wordId) return node.userData.wordId;
        node = node.parent;
      }
      blocked = true;
    }
    return blocked ? null : undefined;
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
      drawCalls: renderer ? renderer.info.render.calls : 0,
      words: Object.keys(wordRoots).length
    };
  }

  global.ConstructionScene = {
    init: init,
    start: start,
    loadAll: loadAll,
    buildWorld: buildWorld,
    setView: setView,
    focusWord: focusWord,
    setLabels: setLabels,
    setViewInstant: setViewInstant,
    focusWordInstant: focusWordInstant,
    setCameraInstant: setCameraInstant,
    addModel: addModel,
    place: place,
    getWordRoot: getWordRoot,
    wordProbePoints: wordProbePoints,
    pick: pick,
    stats: stats,
    scene: function () { return scene; },
    camera: function () { return camera; },
    wordById: function () { return wordById; }
  };
})(typeof window !== 'undefined' ? window : globalThis);
