// 小词屋 · Open Plan 单层建筑外壳（墙 / 地板 / 窗 / 门洞）
// 只依赖 THREE。用法：window.WordRoomShell.build(THREE, WordRoomLayout)
// 墙按方位分组；updateForCamera 隐藏「挡在相机与目标之间」的墙（娃娃屋剖切）。
(function (global) {
  'use strict';

  var C = {
    wall: 0xE7DECD,
    wallInner: 0xF1EADD,
    floorOak: 0xC9A97A,
    floorTile: 0xDDD7CB,
    slab: 0xB8AFA0,
    plinth: 0x8A7F70,
    frame: 0xF8F4EC,
    glass: 0xC5DFE6
  };

  function canvasTex(T, kind, baseColor) {
    var doc = global.document;
    if (!doc || !doc.createElement) return null;
    var S = 512;
    var cv = doc.createElement('canvas');
    cv.width = cv.height = S;
    var ctx = cv.getContext('2d');
    if (!ctx) return null;
    if (kind === 'oak') {
      ctx.fillStyle = '#B4915F';
      ctx.fillRect(0, 0, S, S);
      var pw = S / 5;
      for (var i = 0; i < 5; i++) {
        ctx.fillStyle = ['#BFA075', '#B6976B', '#C6A87E', '#B08F5D', '#BB9C71'][i];
        ctx.fillRect(i * pw, 0, pw - 1.5, S);
        ctx.fillStyle = 'rgba(110,86,58,.30)';
        ctx.fillRect(i * pw + pw - 1.8, 0, 1.8, S);
        for (var g = 0; g < 8; g++) {
          var gx = i * pw + 6 + Math.random() * (pw - 14);
          ctx.strokeStyle = 'rgba(132,102,68,' + (0.05 + Math.random() * 0.10).toFixed(3) + ')';
          ctx.lineWidth = 1 + Math.random() * 1.4;
          ctx.beginPath();
          ctx.moveTo(gx, 0);
          ctx.bezierCurveTo(gx + 5, S * 0.35, gx - 5, S * 0.7, gx + 2, S);
          ctx.stroke();
        }
        var seam = (i % 2 ? 0.38 : 0.72) * S;
        ctx.fillStyle = 'rgba(110,86,58,.24)';
        ctx.fillRect(i * pw, seam, pw - 2, 1.6);
      }
    } else if (kind === 'tile') {
      ctx.fillStyle = '#DFD9CE';
      ctx.fillRect(0, 0, S, S);
      var n = 2, cell = S / n;
      for (var r = 0; r < n; r++) {
        for (var c = 0; c < n; c++) {
          var v = 228 + Math.round(Math.random() * 10);
          ctx.fillStyle = 'rgb(' + v + ',' + (v - 5) + ',' + (v - 13) + ')';
          ctx.fillRect(c * cell + 2.5, r * cell + 2.5, cell - 5, cell - 5);
        }
      }
      ctx.strokeStyle = 'rgba(146,138,124,.5)';
      ctx.lineWidth = 3.5;
      for (var k = 0; k <= n; k++) {
        ctx.beginPath(); ctx.moveTo(k * cell, 0); ctx.lineTo(k * cell, S); ctx.stroke();
        ctx.beginPath(); ctx.moveTo(0, k * cell); ctx.lineTo(S, k * cell); ctx.stroke();
      }
    } else {
      ctx.fillStyle = baseColor || '#E4DAC8';
      ctx.fillRect(0, 0, S, S);
      for (var p = 0; p < 2000; p++) {
        var a = Math.random() * 0.05;
        ctx.fillStyle = (Math.random() > 0.5 ? 'rgba(255,255,252,' : 'rgba(146,134,114,') + a.toFixed(3) + ')';
        ctx.fillRect(Math.random() * S, Math.random() * S, 2 + Math.random() * 3, 2 + Math.random() * 3);
      }
    }
    var tex = new T.CanvasTexture(cv);
    tex.wrapS = tex.wrapT = T.RepeatWrapping;
    tex.anisotropy = 4;
    if (T.sRGBEncoding !== undefined) tex.encoding = T.sRGBEncoding;
    return tex;
  }

  function matWithTex(T, tex, repeat, color) {
    var t = tex ? tex.clone() : null;
    if (t) { t.needsUpdate = true; t.repeat.set(repeat[0], repeat[1]); }
    return new T.MeshPhongMaterial({
      color: t ? 0xffffff : color, map: t, shininess: 5, specular: 0x0b0b0b
    });
  }

  function boxMesh(T, w, h, d, mat) {
    var m = new T.Mesh(new T.BoxGeometry(w, h, d), mat);
    m.castShadow = true;
    m.receiveShadow = true;
    return m;
  }

  function build(T, layout) {
    var house = layout.HOUSE;
    var plan = layout.PLAN;
    var wallH = house.wallH;
    var wallT = house.wallT;

    var root = new T.Group();
    root.name = 'shell';
    var floor1 = new T.Group();
    var floor2 = new T.Group();
    root.add(floor1);
    root.add(floor2);
    var groups = {
      floor: new T.Group(), north: new T.Group(), west: new T.Group(),
      east: new T.Group(), inner: new T.Group()
    };
    floor1.add(groups.floor);
    floor1.add(groups.north);
    floor1.add(groups.west);
    floor1.add(groups.east);
    floor1.add(groups.inner);

    var stats = { walls: 0, windows: 0, doors: 0 };
    var records = [];

    // ---------- 地板 ----------
    var texOak = canvasTex(T, 'oak');
    var texTile = canvasTex(T, 'tile');
    var texWall = canvasTex(T, 'plaster', '#F1E8D8');
    var texWallInner = canvasTex(T, 'plaster', '#F8F1E4');
    var matOak = matWithTex(T, texOak, [3, 3], C.floorOak);
    var matTile = matWithTex(T, texTile, [3, 3], C.floorTile);
    var matWall = matWithTex(T, texWall, [2, 1], C.wall);
    var matWallInner = matWithTex(T, texWallInner, [2, 1], C.wallInner);
    matWall.emissive = new T.Color(0x4a4238);
    matWall.emissiveIntensity = 0.20;
    matWallInner.emissive = new T.Color(0x4a4238);
    matWallInner.emissiveIntensity = 0.20;
    var matSlab = new T.MeshPhongMaterial({ color: C.slab, shininess: 2 });
    var matPlinth = new T.MeshPhongMaterial({ color: C.plinth, shininess: 0 });

    var houseW = house.x1 - house.x0;
    var houseD = house.z1 - house.z0;
    var cx = (house.x0 + house.x1) / 2;
    var cz = (house.z0 + house.z1) / 2;

    var plinth = boxMesh(T, houseW + 0.4, 0.24, houseD + 0.4, matPlinth);
    plinth.position.set(cx, -0.24, cz);
    groups.floor.add(plinth);

    var slab = boxMesh(T, houseW, 0.18, houseD, matSlab);
    slab.position.set(cx, -0.19, cz);
    groups.floor.add(slab);

    function finish(x0, x1, z0, z1, mat) {
      var m = boxMesh(T, x1 - x0, 0.02, z1 - z0, mat);
      m.position.set((x0 + x1) / 2, -0.01, (z0 + z1) / 2);
      groups.floor.add(m);
    }
    finish(plan.kitchen.x0, plan.kitchen.x1, plan.kitchen.z0, plan.kitchen.z1, matTile);
    finish(plan.dining.x0, plan.dining.x1, plan.dining.z0, plan.dining.z1, matTile);
    finish(plan.bath.x0, plan.bath.x1, plan.bath.z0, plan.bath.z1, matTile);
    finish(plan.master.x0, plan.master.x1, plan.master.z0, plan.master.z1, matOak);
    finish(plan.living.x0, plan.living.x1, plan.living.z0, plan.living.z1, matOak);
    finish(plan.stairs.x0, plan.stairs.x1, plan.stairs.z0, plan.stairs.z1, matOak);
    finish(plan.study.x0, plan.study.x1, plan.study.z0, plan.study.z1, matOak);

    // ---------- 墙体工具 ----------
    var glassMat = new T.MeshPhongMaterial({
      color: C.glass, transparent: true, opacity: 0.28, shininess: 90,
      specular: 0xffffff, depthWrite: false
    });
    var frameMat = new T.MeshPhongMaterial({ color: C.frame, shininess: 10 });

    /** 把一段墙里的所有小 Mesh 按材质合并，段内 3 个 draw 而不是几十个。 */
    function mergeRun(T, g) {
      g.updateMatrixWorld(true);
      var inv = new T.Matrix4().copy(g.matrixWorld).invert();
      var byMat = {};
      g.traverse(function (m) {
        if (!m.isMesh) return;
        var key = m.material.uuid;
        if (!byMat[key]) byMat[key] = { mat: m.material, list: [] };
        byMat[key].list.push(m);
      });
      var merged = [];
      Object.keys(byMat).forEach(function (key) {
        var list = byMat[key].list;
        var geos = list.map(function (m) {
          var local = new T.Matrix4().multiplyMatrices(inv, m.matrixWorld);
          var cg = m.geometry.clone();
          cg.applyMatrix4(local);
          return cg;
        });
        var totalPos = 0, totalIdx = 0, hasUv = true;
        geos.forEach(function (cg) {
          totalPos += cg.attributes.position.count;
          totalIdx += cg.index ? cg.index.count : cg.attributes.position.count;
          if (!cg.attributes.uv) hasUv = false;
        });
        var P = new Float32Array(totalPos * 3);
        var N = new Float32Array(totalPos * 3);
        var U = hasUv ? new Float32Array(totalPos * 2) : null;
        var I = new Uint32Array(totalIdx);
        var vOff = 0, iOff = 0;
        geos.forEach(function (cg) {
          var pa = cg.attributes.position, na = cg.attributes.normal, ua = cg.attributes.uv;
          for (var i = 0; i < pa.count; i++) {
            P[(vOff + i) * 3] = pa.getX(i);
            P[(vOff + i) * 3 + 1] = pa.getY(i);
            P[(vOff + i) * 3 + 2] = pa.getZ(i);
            if (na) {
              N[(vOff + i) * 3] = na.getX(i);
              N[(vOff + i) * 3 + 1] = na.getY(i);
              N[(vOff + i) * 3 + 2] = na.getZ(i);
            }
            if (U && ua) {
              U[(vOff + i) * 2] = ua.getX(i);
              U[(vOff + i) * 2 + 1] = ua.getY(i);
            }
          }
          if (cg.index) {
            for (var j = 0; j < cg.index.count; j++) I[iOff + j] = cg.index.getX(j) + vOff;
            iOff += cg.index.count;
          } else {
            for (var q = 0; q < pa.count; q++) I[iOff + q] = q + vOff;
            iOff += pa.count;
          }
          vOff += pa.count;
        });
        var geo = new T.BufferGeometry();
        geo.setAttribute('position', new T.BufferAttribute(P, 3));
        geo.setAttribute('normal', new T.BufferAttribute(N, 3));
        if (U) geo.setAttribute('uv', new T.BufferAttribute(U, 2));
        geo.setIndex(new T.BufferAttribute(I, 1));
        geo.computeBoundingBox();
        geo.computeBoundingSphere();
        var mesh = new T.Mesh(geo, byMat[key].mat);
        mesh.receiveShadow = true;
        merged.push(mesh);
      });
      g.clear();
      merged.forEach(function (m) { g.add(m); });
    }

    function glazing(len, yFrom, yTo) {
      var g = new T.Group();
      var h = yTo - yFrom;
      var glass = new T.Mesh(
        new T.BoxGeometry(0.02, h - 0.06, len - 0.06),
        glassMat
      );
      glass.position.set(0, yFrom + h / 2, 0);
      g.add(glass);
      function bar(w, hh, l, y, z) {
        var m = new T.Mesh(new T.BoxGeometry(w, hh, l), frameMat);
        m.position.set(0, y, z);
        g.add(m);
      }
      bar(0.10, 0.06, len, yFrom + 0.03, 0);
      bar(0.10, 0.06, len, yTo - 0.03, 0);
      var panes = Math.max(1, Math.round(len / 1.05));
      for (var i = 0; i <= panes; i++) {
        bar(0.08, h, 0.05, yFrom + h / 2, -len / 2 + (len * i) / panes);
      }
      return g;
    }

    function wallRun(def, mat, yBase, yTop, floorNo) {
      var dx = def.x1 - def.x0;
      var dz = def.z1 - def.z0;
      var len = Math.sqrt(dx * dx + dz * dz);
      var ang = Math.atan2(dx, dz);
      var g = new T.Group();

      function seg(from, to, yA, yB) {
        if (to - from <= 0.004 || yB - yA <= 0.004) return;
        var m = new T.Mesh(new T.BoxGeometry(wallT, yB - yA, to - from), mat);
        m.position.set(0, (yA + yB) / 2, (from + to) / 2);
        m.castShadow = true;
        m.receiveShadow = true;
        g.add(m);
      }

      var holes = (def.holes || []).slice().sort(function (a, b) { return a.from - b.from; });
      var cur = 0;
      holes.forEach(function (hole) {
        if (hole.from > cur) seg(cur, hole.from, yBase, yTop);
        var sill = hole.sill === undefined ? yBase : hole.sill;
        var top = hole.top === undefined ? yTop : hole.top;
        if (sill > yBase) seg(hole.from, hole.to, yBase, sill);
        if (top < yTop) seg(hole.from, hole.to, top, yTop);
        if (hole.kind === 'window') {
          var mid = (hole.from + hole.to) / 2;
          var glass = glazing(hole.to - hole.from, sill, top);
          glass.position.set(0, 0, mid);
          g.add(glass);
          stats.windows += 1;
        } else {
          stats.doors += 1;
        }
        cur = Math.max(cur, hole.to);
      });
      if (cur < len) seg(cur, len, yBase, yTop);

      g.position.set(def.x0, 0, def.z0);
      g.rotation.y = ang;
      stats.walls += 1;

      var nx = dz / (len || 1);
      var nz = -dx / (len || 1);
      records.push({
        group: g,
        side: def.name,
        floor: floorNo || 1,
        noCull: !!def.noCull,
        midX: (def.x0 + def.x1) / 2,
        midZ: (def.z0 + def.z1) / 2,
        nx: nx,
        nz: nz
      });
      return g;
    }

    (layout.walls || []).forEach(function (def) {
      var target = groups.inner;
      if (def.name && def.name.indexOf('north') === 0) target = groups.north;
      else if (def.name === 'west') target = groups.west;
      else if (def.name && def.name.indexOf('east') === 0) target = groups.east;
      var mat = target === groups.inner ? matWallInner : matWall;
      var run = wallRun(def, mat, 0, wallH, 1);
      mergeRun(T, run);
      target.add(run);
    });

    // ---------- 二层外壳 ----------
    var groups2 = { north: new T.Group(), west: new T.Group(), east: new T.Group(), inner: new T.Group() };
    floor2.add(groups2.north);
    floor2.add(groups2.west);
    floor2.add(groups2.east);
    floor2.add(groups2.inner);

    function slabBox(x0, x1, z0, z1, top, thick, mat) {
      var m = boxMesh(T, x1 - x0, thick, z1 - z0, mat);
      m.position.set((x0 + x1) / 2, top - thick / 2, (z0 + z1) / 2);
      floor2.add(m);
      return m;
    }
    slabBox(2, 6, -5, 3, 2.6, 0.18, matSlab);   // 东翼二层楼板
    slabBox(-1, 2, -1, 2, 2.6, 0.18, matSlab);  // 走廊 + 官方平台
    slabBox(2, 6, 3, 5, 2.6, 0.12, matSlab);    // 书房屋顶（单层）
    stats.slabs = 3;

    function finish2(x0, x1, z0, z1, mat) {
      var m = boxMesh(T, x1 - x0, 0.02, z1 - z0, mat);
      m.position.set((x0 + x1) / 2, 2.60, (z0 + z1) / 2);
      floor2.add(m);
    }
    finish2(2, 6, -5, 0, matOak);    // 主卧
    finish2(2, 6, 0, 3, matTile);    // 浴室
    finish2(-1, 2, -1, 2, matOak);   // 走廊

    function win2(a, b) { return { from: a, to: b, kind: 'window', sill: 3.5, top: 4.8 }; }
    function door2(a, b) { return { from: a, to: b, kind: 'door', sill: 2.6, top: 4.7 }; }
    var walls2 = [
      { name: 'north2', x0: 2, z0: -5, x1: 6, z1: -5, holes: [win2(0, 1), win2(2, 4)] },
      { name: 'east2', x0: 6, z0: -5, x1: 6, z1: 3, holes: [win2(1, 3), win2(6, 7)] },
      { name: 'south2', x0: 2, z0: 3, x1: 6, z1: 3, holes: [] },
      { name: 'west2', x0: 2, z0: -5, x1: 2, z1: 3, holes: [door2(4, 5), door2(6, 7)] },
      { name: 'master-bath2', x0: 2, z0: 0, x1: 6, z1: 0, holes: [], noCull: true }
    ];
    walls2.forEach(function (def) {
      var target = groups2.inner;
      if (def.name.indexOf('north') === 0) target = groups2.north;
      else if (def.name.indexOf('east') === 0) target = groups2.east;
      var mat = target === groups2.inner ? matWallInner : matWall;
      var run = wallRun(def, mat, 2.6, 5.2, 2);
      mergeRun(T, run);
      target.add(run);
    });
    stats.floors = 2;
    stats.walls2 = walls2.length;
    stats.windows2 = walls2.reduce(function (n, w) { return n + (w.holes || []).filter(function (h) { return h.kind === 'window'; }).length; }, 0);

    // 北/西/东整侧合并（同侧同法线，一起剔除）；inner 保留每段独立。
    ['north', 'west', 'east'].forEach(function (side) {
      var grp = groups[side];
      if (!grp.children.length) return;
      var first = null;
      for (var i = 0; i < records.length; i++) {
        if (records[i].side === side && records[i].floor === 1) { first = records[i]; break; }
      }
      mergeRun(T, grp);
      records = records.filter(function (r) { return !(r.side === side && r.floor === 1); });
      if (first) {
        var box = new T.Box3().setFromObject(grp);
        var c = box.getCenter(new T.Vector3());
        records.push({
          group: grp, side: side, floor: 1,
          midX: c.x, midZ: c.z, nx: first.nx, nz: first.nz
        });
      }
    });
    mergeRun(T, groups.floor);

    // ---------- 近侧墙剔除 ----------
    // 墙平面把相机和目标分到两侧时，这面墙挡在中间 → 隐藏。
    function updateForCamera(camera, target) {
      var tx = target ? target.x : 0;
      var tz = target ? target.z : 0;
      records.forEach(function (r) {
        if (r.noCull) { r.group.visible = true; return; }
        if (r.floor === 2 && !floor2.visible) return;
        if (r.floor !== 2 && !floor1.visible) return;
        var sc = (camera.position.x - r.midX) * r.nx + (camera.position.z - r.midZ) * r.nz;
        var st = (tx - r.midX) * r.nx + (tz - r.midZ) * r.nz;
        var occluding = sc * st < 0 && Math.abs(sc) > 0.2 && Math.abs(st) > 0.2;
        r.group.visible = !occluding;
      });
    }

    function setFloors(f1, f2) {
      floor1.visible = !!f1;
      floor2.visible = !!f2;
    }

    return {
      root: root, groups: groups, floor1: floor1, floor2: floor2, dims: house,
      stats: stats, setFloors: setFloors, updateForCamera: updateForCamera
    };
  }

  global.WordRoomShell = { build: build, COLORS: C };
})(typeof window !== 'undefined' ? window : globalThis);
