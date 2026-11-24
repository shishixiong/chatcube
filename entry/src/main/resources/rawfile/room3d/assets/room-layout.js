// 小词屋 · Open Plan 单层布局：墙体/门窗/55 个词的落点（纯数据，node 可加载）
// 布局按 polyfork Open Plan kit 的公开平面图与渲染图复刻；polyfork 的 LAYOUT.json /
// scene.glb 不被构建读取、也不随包分发。尺寸来自 assets/part-bounds.js。
(function (global) {
  'use strict';

  var PART_SIZE = {
    'alcove-bookcase-83894d': { w: 1, h: 2.2, d: 0.67 },
    'arc-floor-lamp-fa0b5f': { w: 0.48, h: 1.7, d: 0.48 },
    'area-rug-5c56e2': { w: 2, h: 0.12, d: 1.5 },
    'bar-stool-0de3c8': { w: 0.43, h: 0.78, d: 0.43 },
    'base-cabinet-run-71d050': { w: 1, h: 0.85, d: 0.6 },
    'bath-fad968': { w: 1.75, h: 0.67, d: 0.75 },
    'bed-6e10e8': { w: 1.5, h: 1.05, d: 2.25 },
    'bedside-table-3f2b80': { w: 0.5, h: 0.55, d: 0.45 },
    'built-in-oven-housing-d292c6': { w: 0.6, h: 2.1, d: 0.6 },
    'ceiling-pendant-d21307': { w: 0.27, h: 0.6, d: 0.27, at: 2 },
    'chest-of-drawers-cbe3e7': { w: 1, h: 0.85, d: 0.6 },
    'coffee-table-acc698': { w: 1.2, h: 0.4, d: 0.6 },
    'column-radiator-18af7e': { w: 0.63, h: 0.68, d: 0.09, at: 0.15 },
    'crockery-set-43bd4b': { w: 0.75, h: 0.22, d: 0.24, at: 1.66 },
    'curtain-panel-ee2ed9': { w: 1, h: 2.38, d: 0.23 },
    'cushion-121479': { w: 0.45, h: 0.42, d: 0.2 },
    'desk-monitor-32cfce': { w: 0.6, h: 0.43, d: 0.17, at: 0.75 },
    'dining-chair-530532': { w: 0.45, h: 0.86, d: 0.45 },
    'dining-table-7af83a': { w: 1.8, h: 0.75, d: 0.9 },
    'dishwasher-977d65': { w: 0.6, h: 0.9, d: 0.6 },
    'dressing-mirror-7c0871': { w: 0.75, h: 1.6, d: 0.5 },
    'extractor-hood-04a9b8': { w: 0.8, h: 1, d: 0.55, at: 1.6 },
    'filing-cabinet-f8a251': { w: 0.45, h: 0.7, d: 0.62 },
    'flat-screen-television-97b1f3': { w: 1.1, h: 0.82, d: 0.25 },
    'floor-houseplant-8fad17': { w: 0.82, h: 1.5, d: 0.75 },
    'framed-wall-art-d2c8a2': { w: 0.51, h: 0.7, d: 0.06, at: 1.2 },
    'fridge-freezer-fb9b5a': { w: 0.6, h: 1.9, d: 0.65 },
    'hob-01fe88': { w: 0.6, h: 0.11, d: 0.52, at: 0.85 },
    'interior-door-leaf-a02f28': { w: 0.9, h: 2.1, d: 0.14 },
    'kitchen-bin-ac6752': { w: 0.35, h: 0.57, d: 0.4 },
    'kitchen-island-47f4c8': { w: 2, h: 0.9, d: 1 },
    'kitchen-sink-7ea438': { w: 1, h: 0.56, d: 0.5, at: 0.85 },
    'landing-balustrade-run-d4c498': { w: 1, h: 1, d: 0.11 },
    'laundry-basket-16ed8e': { w: 0.31, h: 0.44, d: 0.32 },
    'lounge-armchair-5a72ca': { w: 0.75, h: 0.79, d: 0.75 },
    'low-media-unit-645e61': { w: 2, h: 0.45, d: 0.5 },
    'mirror-cabinet-3cb9fd': { w: 0.8, h: 0.7, d: 0.15, at: 1.4 },
    'office-chair-7c9874': { w: 0.65, h: 0.87, d: 0.62 },
    'office-desk-021eb3': { w: 1.4, h: 0.75, d: 0.7 },
    'open-kitchen-shelf-f751de': { w: 1, h: 0.36, d: 0.31, at: 1.3 },
    'shower-enclosure-a50c16': { w: 1, h: 2, d: 1 },
    'side-table-2ea5c0': { w: 0.49, h: 0.51, d: 0.49 },
    'sideboard-dd343b': { w: 1.5, h: 0.85, d: 0.5 },
    'sofa-9c0e7e': { w: 2, h: 0.96, d: 1 },
    'straight-stair-flight-236ae7': { w: 1, h: 3.62, d: 3 },
    'table-lamp-e25998': { w: 0.25, h: 0.45, d: 0.25 },
    'throw-blanket-f1ab26': { w: 0.46, h: 0.25, d: 0.41 },
    'toilet-2edbd9': { w: 0.4, h: 0.8, d: 0.7 },
    'towel-rail-81254f': { w: 0.6, h: 0.44, d: 0.17, at: 0.8 },
    'vanity-basin-unit-3becd9': { w: 1, h: 1.03, d: 0.5 },
    'wall-cabinet-run-cc0425': { w: 1, h: 0.7, d: 0.35, at: 1.5 },
    'wardrobe-f3b2f2': { w: 1, h: 2.1, d: 0.6 },
    'wool-rug-ab2bd1': { w: 2, h: 0.02, d: 3.16 },
    'worktop-run-643552': { w: 1, h: 0.15, d: 0.62, at: 0.85 },
    'woven-storage-basket-983d80': { w: 0.4, h: 0.35, d: 0.41 },
  };

  var FLOOR_Y = { 1: 0, 2: 2.6 };

  var HOUSE = { x0: -6.0, x1: 6.0, z0: -5.0, z1: 5.0, wallH: 2.6, wallT: 0.10, floorY: 0 };

  var PLAN = {
    kitchen: { x0: -6.0, x1: -2.0, z0: -5.0, z1: -1.0 },
    dining:  { x0: -2.0, x1: 2.0,  z0: -5.0, z1: -1.0 },
    living:  { x0: -6.0, x1: -1.0, z0: -1.0, z1: 5.0 },
    stairs:  { x0: -1.0, x1: 2.0,  z0: -1.0, z1: 5.0 },
    master:  { x0: 2.0,  x1: 6.0,  z0: -5.0, z1: 0.0 },
    bath:    { x0: 2.0,  x1: 6.0,  z0: 0.0,  z1: 3.0 },
    study:   { x0: 2.0,  x1: 6.0,  z0: 3.0,  z1: 5.0 }
  };

  // 每段墙从 (x0,z0) 到 (x1,z1)；holes 的 from/to 是从起点算的米数。
  var walls = [
    { name: 'north-west', x0: -6, z0: -5, x1: 0, z1: -5, holes: [{ from: 3.5, to: 4.5, kind: 'window', sill: 0.9, top: 2.2 }, { from: 5, to: 6, kind: 'window', sill: 0.9, top: 2.2 }] },
    { name: 'north-east', x0: 0, z0: -5, x1: 6, z1: -5, holes: [{ from: 2, to: 3, kind: 'window', sill: 0.9, top: 2.2 }, { from: 4, to: 6, kind: 'window', sill: 0.9, top: 2.2 }] },
    { name: 'west', x0: -6, z0: -5, x1: -6, z1: 5, holes: [{ from: 1, to: 2, kind: 'window', sill: 0.9, top: 2.2 }, { from: 7.5, to: 8.5, kind: 'window', sill: 0.9, top: 2.2 }] },
    { name: 'east-north', x0: 6, z0: -5, x1: 6, z1: 0, holes: [{ from: 2.5, to: 3.5, kind: 'window', sill: 0.9, top: 2.2 }] },
    { name: 'east-south', x0: 6, z0: 0, x1: 6, z1: 5, holes: [{ from: 0.5, to: 1.5, kind: 'window', sill: 0.9, top: 2.2 }, { from: 3.5, to: 4.5, kind: 'window', sill: 0.9, top: 2.2 }] },
    { name: 'bedroom-partition', x0: 2, z0: -5, x1: 2, z1: 1.5, holes: [{ from: 3.5, to: 4.4, kind: 'door', sill: 0, top: 2.1 }, { from: 5.5, to: 6.4, kind: 'door', sill: 0, top: 2.1 }] },
    { name: 'bedroom-bath-partition', x0: 2, z0: 0, x1: 6, z1: 0, holes: [] },
    { name: 'bath-study-partition', x0: 2, z0: 3, x1: 6, z1: 3, holes: [{ from: 0.3, to: 1.2, kind: 'door', sill: 0, top: 2.1 }] },
    { name: 'living-stair-partition', x0: -1, z0: 1, x1: -1, z1: 5, holes: [] },
    { name: 'kitchen-low-wall', x0: -4.5, z0: -1, x1: -2, z1: -1, holes: [] },
  ];

  // 55 个词的落点。y 语义：onTop 叠在另一件之上，lift 是相对地面的固定高度，
  // 显式 y 用于台面内嵌/吊灯/栏杆；其余按 PART_SIZE.at 或地面（y=0）。
  var items = [
    // 二层优先落点：这些词跨楼层，放在数组前面，select/focus 会先看二层。
    { part: 'column-radiator-18af7e', wordId: 'radiator', floor: 2, x: 5.9, z: 1.5, ry: 1.571 },
    { part: 'interior-door-leaf-a02f28', wordId: 'door', floor: 2, x: 2, z: -0.5, ry: 1.571 },
    { part: 'interior-door-leaf-a02f28', wordId: 'door', floor: 2, x: 2, z: 1.5, ry: 1.571 },
    { part: 'table-lamp-e25998', wordId: 'table_lamp', floor: 2, x: 3.27, z: -4.71, ry: 0.3, onTop: 'bedside-table-3f2b80' },
    { part: 'table-lamp-e25998', wordId: 'table_lamp', floor: 2, x: 5.73, z: -4.71, ry: -0.4, onTop: 'bedside-table-3f2b80' },
    { part: 'area-rug-5c56e2', wordId: 'carpet', floor: 2, x: 4.5, z: -2.4, ry: 0.0 },
    // 一层楼梯扶手（让 railing 在楼梯视图里可点；二层平台另有 4 段）
    { part: 'landing-balustrade-run-d4c498', wordId: 'railing', floor: 1, x: -1.05, z: 3.5, ry: 1.571, y: 0.05 },
    // 一层家庭厅软装（复用已有词条，不加词）
    { part: 'wool-rug-ab2bd1', wordId: 'rug', floor: 1, x: 4.0, z: 1.5, ry: 0.0 },
    { part: 'floor-houseplant-8fad17', wordId: 'plant', floor: 1, x: 2.5, z: 2.5, ry: 0.0 },
    { part: 'interior-door-leaf-a02f28', wordId: 'door', floor: 1, x: 2, z: -1.5, ry: 1.571 },
    { part: 'interior-door-leaf-a02f28', wordId: 'door', floor: 1, x: 2, z: 0.5, ry: 1.571 },
    { part: 'base-cabinet-run-71d050', wordId: 'cupboard', floor: 1, x: -5.45, z: -4.65, ry: 0.0 },
    { part: 'base-cabinet-run-71d050', wordId: 'cupboard', floor: 1, x: -4.45, z: -4.65, ry: 0.0 },
    { part: 'base-cabinet-run-71d050', wordId: 'cupboard', floor: 1, x: -3.45, z: -4.65, ry: 0.0 },
    { part: 'base-cabinet-run-71d050', wordId: 'cupboard', floor: 1, x: -2.45, z: -4.65, ry: 0.0 },
    { part: 'worktop-run-643552', wordId: 'counter', floor: 1, x: -5.45, z: -4.65, ry: 0.0 },
    { part: 'worktop-run-643552', wordId: 'counter', floor: 1, x: -4.45, z: -4.65, ry: 0.0 },
    { part: 'worktop-run-643552', wordId: 'counter', floor: 1, x: -3.45, z: -4.65, ry: 0.0 },
    { part: 'hob-01fe88', wordId: 'hob', floor: 1, x: -4.45, z: -4.67, ry: 0.0 },
    { part: 'extractor-hood-04a9b8', wordId: 'hood', floor: 1, x: -4.45, z: -4.67, ry: 0.0 },
    { part: 'kitchen-sink-7ea438', wordId: 'sink', floor: 1, x: -2.45, z: -4.65, ry: 0.0, y: 0.64 },
    { part: 'dishwasher-977d65', wordId: 'dishwasher', floor: 1, x: -1.65, z: -4.65, ry: 0.0 },
    { part: 'wall-cabinet-run-cc0425', wordId: 'wall_cabinet', floor: 1, x: -5.45, z: -4.78, ry: 0.0 },
    { part: 'wall-cabinet-run-cc0425', wordId: 'wall_cabinet', floor: 1, x: -3.45, z: -4.78, ry: 0.0 },
    { part: 'kitchen-bin-ac6752', wordId: 'bin', floor: 1, x: -1.15, z: -4.77, ry: 0.0 },
    { part: 'fridge-freezer-fb9b5a', wordId: 'fridge', floor: 1, x: -5.62, z: -4, ry: 1.571 },
    { part: 'built-in-oven-housing-d292c6', wordId: 'oven', floor: 1, x: -5.65, z: -3.4, ry: 1.571 },
    { part: 'column-radiator-18af7e', wordId: 'radiator', floor: 1, x: -5.91, z: -2.5, ry: 1.571 },
    { part: 'open-kitchen-shelf-f751de', wordId: 'shelf', floor: 1, x: -5.95, z: -1.55, ry: 1.571 },
    { part: 'kitchen-island-47f4c8', wordId: 'kitchen_island', floor: 1, x: 0.0, z: -2.6, ry: 3.142 },
    { part: 'bar-stool-0de3c8', wordId: 'stool', floor: 1, x: -0.6, z: -1.7, ry: 3.082 },
    { part: 'bar-stool-0de3c8', wordId: 'stool', floor: 1, x: 0.6, z: -1.7, ry: 3.262 },
    { part: 'crockery-set-43bd4b', wordId: 'plates', floor: 1, x: 0.0, z: -2.6, ry: 0.099, onTop: 'kitchen-island-47f4c8' },
    { part: 'area-rug-5c56e2', wordId: 'carpet', floor: 1, x: -0.15, z: -2.8, ry: 0.0 },
    { part: 'dining-table-7af83a', wordId: 'dining_table', floor: 1, x: 4.0, z: -3.0, ry: 0.0 },
    { part: 'dining-chair-530532', wordId: 'dining_chair', floor: 1, x: 3.2, z: -3.7, ry: 0.04 },
    { part: 'dining-chair-530532', wordId: 'dining_chair', floor: 1, x: 4.8, z: -3.7, ry: -0.03 },
    { part: 'dining-chair-530532', wordId: 'dining_chair', floor: 1, x: 3.2, z: -2.3, ry: 3.192 },
    { part: 'dining-chair-530532', wordId: 'dining_chair', floor: 1, x: 4.8, z: -2.3, ry: 3.101 },
    { part: 'crockery-set-43bd4b', wordId: 'plates', floor: 1, x: 4.0, z: -3.0, ry: 0.0, onTop: 'dining-table-7af83a' },
    { part: 'sideboard-dd343b', wordId: 'sideboard', floor: 1, x: 4.0, z: -4.7, ry: 0.0 },
    { part: 'table-lamp-e25998', wordId: 'table_lamp', floor: 1, x: 3.55, z: -4.68, ry: 0.3, onTop: 'sideboard-dd343b' },
    { part: 'crockery-set-43bd4b', wordId: 'plates', floor: 1, x: 4.0, z: -4.7, ry: 0.0, onTop: 'sideboard-dd343b' },
    { part: 'floor-houseplant-8fad17', wordId: 'plant', floor: 1, x: 1.5, z: -4.5, ry: 0.0 },
    { part: 'alcove-bookcase-83894d', wordId: 'bookcase', floor: 1, x: -5.42, z: -0.77, ry: 0.0 },
    { part: 'low-media-unit-645e61', wordId: 'tv_stand', floor: 1, x: -3.85, z: -0.67, ry: 0.0 },
    { part: 'flat-screen-television-97b1f3', wordId: 'tv', floor: 1, x: -3.85, z: -0.67, ry: 0.0, onTop: 'low-media-unit-645e61' },
    { part: 'wool-rug-ab2bd1', wordId: 'rug', floor: 1, x: -3.7, z: 2.1, ry: 1.571 },
    { part: 'coffee-table-acc698', wordId: 'coffee_table', floor: 1, x: -3.7, z: 1.9, ry: 0.0 },
    { part: 'sofa-9c0e7e', wordId: 'sofa', floor: 1, x: -3.65, z: 3.55, ry: 3.142 },
    { part: 'cushion-121479', wordId: 'cushion', floor: 1, x: -4.55, z: 3.8, ry: 2.991, lift: 0.44 },
    { part: 'cushion-121479', wordId: 'cushion', floor: 1, x: -2.75, z: 3.8, ry: 3.342, lift: 0.44 },
    { part: 'throw-blanket-f1ab26', wordId: 'blanket', floor: 1, x: -3.6, z: 3.45, ry: 2.941, lift: 0.44 },
    { part: 'sideboard-dd343b', wordId: 'sideboard', floor: 1, x: -3.65, z: 4.36, ry: 0.0 },
    { part: 'table-lamp-e25998', wordId: 'table_lamp', floor: 1, x: -4.15, z: 4.38, ry: 0.6, onTop: 'sideboard-dd343b' },
    { part: 'lounge-armchair-5a72ca', wordId: 'armchair', floor: 1, x: -5.53, z: 1.9, ry: 1.571 },
    { part: 'cushion-121479', wordId: 'cushion', floor: 1, x: -5.45, z: 1.9, ry: 1.571, lift: 0.4 },
    { part: 'lounge-armchair-5a72ca', wordId: 'armchair', floor: 1, x: -2.05, z: 1.95, ry: -1.45 },
    { part: 'side-table-2ea5c0', wordId: 'side_table', floor: 1, x: -5.34, z: 3.55, ry: 0.4 },
    { part: 'table-lamp-e25998', wordId: 'table_lamp', floor: 1, x: -5.34, z: 3.55, ry: 1.1, onTop: 'side-table-2ea5c0' },
    { part: 'arc-floor-lamp-fa0b5f', wordId: 'floor_lamp', floor: 1, x: -2.28, z: 3.6, ry: 3.142 },
    { part: 'floor-houseplant-8fad17', wordId: 'plant', floor: 1, x: -1.5, z: 4.35, ry: 0.0 },
    { part: 'woven-storage-basket-983d80', wordId: 'basket', floor: 1, x: -5.64, z: 1.25, ry: 0.499 },
    { part: 'curtain-panel-ee2ed9', wordId: 'curtain', floor: 1, x: -5.79, z: 3.45, ry: 1.571 },
    { part: 'column-radiator-18af7e', wordId: 'radiator', floor: 1, x: -5.87, z: 0.5, ry: 1.571 },
    { part: 'column-radiator-18af7e', wordId: 'radiator', floor: 1, x: -5.87, z: 4.55, ry: 1.571 },
    { part: 'landing-balustrade-run-d4c498', wordId: 'railing', floor: 2, x: -0.5, z: 1.05, ry: 0.0, y: 2.65 },
    { part: 'landing-balustrade-run-d4c498', wordId: 'railing', floor: 2, x: 0.5, z: 1.05, ry: 0.0, y: 2.65 },
    { part: 'landing-balustrade-run-d4c498', wordId: 'railing', floor: 2, x: 0.5, z: 1.95, ry: 3.142, y: 2.65 },
    { part: 'landing-balustrade-run-d4c498', wordId: 'railing', floor: 2, x: 1.5, z: 1.95, ry: 3.142, y: 2.65 },
    { part: 'ceiling-pendant-d21307', wordId: 'pendant_light', floor: 1, x: 0.5, z: 2.5, ry: 0.0, y: 1.95 },
    { part: 'ceiling-pendant-d21307', wordId: 'pendant_light', floor: 1, x: 1.5, z: 2.5, ry: 0.0, y: 1.95 },
    { part: 'sideboard-dd343b', wordId: 'sideboard', floor: 1, x: 5.5, z: 0.5, ry: 1.571 },
    { part: 'framed-wall-art-d2c8a2', wordId: 'picture', floor: 1, x: -0.92, z: 1.5, ry: 1.571 },
    { part: 'woven-storage-basket-983d80', wordId: 'basket', floor: 1, x: -0.65, z: 1.75, ry: 0.201, lift: 0.85 },
    { part: 'wool-rug-ab2bd1', wordId: 'rug', floor: 1, x: 1, z: 3.35, ry: 0.0 },
    { part: 'woven-storage-basket-983d80', wordId: 'basket', floor: 1, x: 0.33, z: 4.7, ry: 0.351 },
    { part: 'bed-6e10e8', wordId: 'bed', floor: 2, x: 4.5, z: -3.79, ry: 0.0 },
    { part: 'bedside-table-3f2b80', wordId: 'nightstand', floor: 2, x: 3.27, z: -4.71, ry: 0.0 },
    { part: 'bedside-table-3f2b80', wordId: 'nightstand', floor: 2, x: 5.73, z: -4.71, ry: 0.0 },
    { part: 'framed-wall-art-d2c8a2', wordId: 'picture', floor: 2, x: 4.5, z: -4.92, ry: 0.0 },
    { part: 'wardrobe-f3b2f2', wordId: 'wardrobe', floor: 2, x: 2.38, z: -3.55, ry: 1.571 },
    { part: 'chest-of-drawers-cbe3e7', wordId: 'drawers', floor: 2, x: 2.33, z: -2.5, ry: 1.571 },
    { part: 'woven-storage-basket-983d80', wordId: 'basket', floor: 2, x: 3.88, z: -2.4, ry: 0.3 },
    { part: 'laundry-basket-16ed8e', wordId: 'laundry_basket', floor: 2, x: 3.15, z: -2.2, ry: 0.6 },
    { part: 'dressing-mirror-7c0871', wordId: 'mirror', floor: 2, x: 2.59, z: -4.42, ry: 0.698 },
    { part: 'vanity-basin-unit-3becd9', wordId: 'washbasin', floor: 2, x: 3.6, z: 0.3, ry: 0.0 },
    { part: 'mirror-cabinet-3cb9fd', wordId: 'mirror_cabinet', floor: 2, x: 3.6, z: 0.12, ry: 0.0 },
    { part: 'bath-fad968', wordId: 'bathtub', floor: 2, x: 5.06, z: 0.42, ry: 0.0 },
    { part: 'towel-rail-81254f', wordId: 'towel_rail', floor: 2, x: 5.4, z: 0.13, ry: 0.0 },
    { part: 'toilet-2edbd9', wordId: 'toilet', floor: 2, x: 2.4, z: 1.65, ry: 1.571 },
    { part: 'shower-enclosure-a50c16', wordId: 'shower', floor: 2, x: 2.55, z: 2.45, ry: 1.571 },
    { part: 'framed-wall-art-d2c8a2', wordId: 'picture', floor: 2, x: 2.5, z: 0.08, ry: 0.0 },
    { part: 'woven-storage-basket-983d80', wordId: 'basket', floor: 2, x: 5.55, z: 2.5, ry: 0.4 },
    { part: 'alcove-bookcase-83894d', wordId: 'bookcase', floor: 1, x: 2.55, z: 3.23, ry: 0.0 },
    { part: 'office-desk-021eb3', wordId: 'desk', floor: 1, x: 4, z: 3.44, ry: 0.0 },
    { part: 'desk-monitor-32cfce', wordId: 'computer', floor: 1, x: 3.9, z: 3.33, ry: 0.0, onTop: 'office-desk-021eb3' },
    { part: 'table-lamp-e25998', wordId: 'table_lamp', floor: 1, x: 4.53, z: 3.31, ry: 0.499, onTop: 'office-desk-021eb3' },
    { part: 'filing-cabinet-f8a251', wordId: 'cabinet', floor: 1, x: 5.05, z: 3.33, ry: 0.0 },
    { part: 'area-rug-5c56e2', wordId: 'carpet', floor: 1, x: 4, z: 4.15, ry: 0.0 },
    { part: 'office-chair-7c9874', wordId: 'chair', floor: 1, x: 4, z: 4.2, ry: 2.892 },
    { part: 'framed-wall-art-d2c8a2', wordId: 'picture', floor: 1, x: 5.05, z: 3.07, ry: 0.0 },
  ];

  var stair = { part: 'straight-stair-flight-236ae7', x: -0.45, z: 3.50, ry: 0, scale: 0.72 };

  function resolveY(item) {
    var floor = FLOOR_Y[item.floor || 1] || 0;
    if (item.lift !== undefined) return floor + item.lift;
    // 显式 y 是世界高度（栏杆 2.65 / 吊灯 1.95 / 水槽 0.64），不叠楼层。
    if (item.y !== undefined) return item.y;
    if (item.onTop) {
      var base = PART_SIZE[item.onTop];
      if (!base) return floor;
      return floor + (base.at || 0) + (base.h || 0);
    }
    var meta = PART_SIZE[item.part] || {};
    return meta.at !== undefined ? floor + meta.at : floor;
  }

  var api = { PART_SIZE: PART_SIZE, FLOOR_Y: FLOOR_Y, HOUSE: HOUSE, PLAN: PLAN, walls: walls, items: items, stair: stair, resolveY: resolveY };

  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else global.WordRoomLayout = api;
})(typeof window !== 'undefined' ? window : globalThis);
