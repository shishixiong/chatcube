/*
 * 「我的这一年」成长动画 — 鹈鹕骑行长卷（纯 Canvas 2D，零依赖，完全离线）。
 *
 * 一只鹈鹕骑着单车沿路前进，依次骑过：开场 → 学习足迹 → 数字乐园 → 时钟小镇 →
 * 形状花园 →（出行）→（长高长大）→ 日落终点。每个阶段有独立场景插画、循环动态演示
 * 和数据徽标；点击画面跳到下一阶段；语音旁白经 YearbookNativeBridge 转原生 TTS。
 *
 * 数据来源：
 * - 真机：window.YearbookNativeBridge.getData() 返回 YearbookPayload JSON
 * - 桌面浏览器预览（无桥对象）：使用内置 demo 数据；?demo=empty 可预览空数据降级
 */
(function () {
  'use strict';

  var COLORS = {
    bg: '#FFF8EF',
    fg: '#24211C',
    muted: '#746E64',
    subtle: '#A39C90',
    border: '#E6DFD2',
    card: '#FFFDF8',
    cream: '#FFF8EF',
    ink: '#2B2622',
    star: '#FF9F43',
    starGold: '#F5B301',
    math: '#4E8FE0',
    english: '#35A98A',
    chinese: '#E2603C',
    games: '#8B72E0',
    other: '#746E64'
  };
  var FONT = "'PingFang SC','HarmonyOS Sans SC','HarmonyOS Sans',system-ui,-apple-system,sans-serif";
  var TAU = Math.PI * 2;
  var TRANSITION_SEC = 0.6;

  // ---------------- 基础工具 ----------------

  function clamp(v, a, b) { return v < a ? a : (v > b ? b : v); }
  function clamp01(x) { return clamp(x, 0, 1); }
  function lerp(a, b, t) { return a + (b - a) * t; }
  function mod(v, m) { return ((v % m) + m) % m; }
  function easeOutCubic(x) { var t = clamp01(x); return 1 - Math.pow(1 - t, 3); }
  function easeInCubic(x) { var t = clamp01(x); return t * t * t; }
  function easeInOutCubic(x) {
    var t = clamp01(x);
    return t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2;
  }
  function easeOutBack(x) {
    var t = clamp01(x);
    var c1 = 1.70158;
    var c3 = c1 + 1;
    return 1 + c3 * Math.pow(t - 1, 3) + c1 * Math.pow(t - 1, 2);
  }
  function round1(n) { return Math.round(n * 10) / 10; }
  function fmtDec(n) {
    var r = round1(n);
    return Math.abs(r - Math.round(r)) < 0.001 ? String(Math.round(r)) : r.toFixed(1);
  }
  function pad2(n) { return n < 10 ? '0' + n : String(n); }

  function hexToRgb(hex) {
    var h = hex.replace('#', '');
    if (h.length === 3) { h = h.charAt(0) + h.charAt(0) + h.charAt(1) + h.charAt(1) + h.charAt(2) + h.charAt(2); }
    return [parseInt(h.slice(0, 2), 16), parseInt(h.slice(2, 4), 16), parseInt(h.slice(4, 6), 16)];
  }
  function rgba(hex, a) {
    var rgb = hexToRgb(hex);
    return 'rgba(' + rgb[0] + ',' + rgb[1] + ',' + rgb[2] + ',' + a + ')';
  }

  function rr(c, x, y, w, h, r) {
    var rad = Math.min(r, Math.abs(w) / 2, Math.abs(h) / 2);
    c.beginPath();
    c.moveTo(x + rad, y);
    c.arcTo(x + w, y, x + w, y + h, rad);
    c.arcTo(x + w, y + h, x, y + h, rad);
    c.arcTo(x, y + h, x, y, rad);
    c.arcTo(x, y, x + w, y, rad);
    c.closePath();
  }

  function starPath(c, cx, cy, outer, inner, spikes, rot) {
    c.beginPath();
    for (var i = 0; i < spikes * 2; i++) {
      var r = i % 2 === 0 ? outer : inner;
      var a = rot + (Math.PI * i) / spikes - Math.PI / 2;
      var px = cx + Math.cos(a) * r;
      var py = cy + Math.sin(a) * r;
      if (i === 0) { c.moveTo(px, py); } else { c.lineTo(px, py); }
    }
    c.closePath();
  }

  // Catmull-Rom 平滑曲线
  function smoothPath(c, pts, closed, tension) {
    var k = tension === undefined ? 0.5 : tension;
    var n = pts.length;
    if (n < 2) { return; }
    c.beginPath();
    c.moveTo(pts[0][0], pts[0][1]);
    var i, p0, p1, p2, p3, c1x, c1y, c2x, c2y, end;
    var count = closed ? n : n - 1;
    for (i = 0; i < count; i++) {
      p1 = pts[i];
      p2 = pts[(i + 1) % n];
      p0 = closed ? pts[(i - 1 + n) % n] : pts[Math.max(0, i - 1)];
      p3 = closed ? pts[(i + 2) % n] : pts[Math.min(n - 1, i + 2)];
      c1x = p1[0] + (p2[0] - p0[0]) * k * 0.5;
      c1y = p1[1] + (p2[1] - p0[1]) * k * 0.5;
      c2x = p2[0] - (p3[0] - p1[0]) * k * 0.5;
      c2y = p2[1] - (p3[1] - p1[1]) * k * 0.5;
      c.bezierCurveTo(c1x, c1y, c2x, c2y, p2[0], p2[1]);
    }
    if (closed) { c.closePath(); }
  }

  function fillCircle(c, x, y, r, color) {
    c.fillStyle = color;
    c.beginPath();
    c.arc(x, y, Math.max(0, r), 0, TAU);
    c.fill();
  }

  function strokeLine(c, x1, y1, x2, y2, color, lw) {
    c.strokeStyle = color;
    c.lineWidth = lw;
    c.lineCap = 'round';
    c.beginPath();
    c.moveTo(x1, y1);
    c.lineTo(x2, y2);
    c.stroke();
  }

  // 确定性伪随机（背景元素）
  function makeRand(seed) {
    var s = seed >>> 0;
    return function () {
      s = (s * 1664525 + 1013904223) >>> 0;
      return s / 4294967296;
    };
  }

  // ---------------- 数学技能 & 数据 ----------------

  var LEVEL_LABELS = ['未开始', '入门', '初步', '中等', '良好', '精通'];
  var MATH_SKILL_DEFS = [
    { id: 'add', label: '加法' },
    { id: 'sub', label: '减法' },
    { id: 'clock', label: '认识时间' },
    { id: 'shape', label: '认识形状' }
  ];

  function clampLevel(v) {
    var n = Math.floor(typeof v === 'number' && isFinite(v) ? v : 0);
    if (n < 0) { n = 0; }
    if (n > 5) { n = 5; }
    return n;
  }
  function clampCount(v) {
    var n = Math.floor(typeof v === 'number' && isFinite(v) ? v : 0);
    return n < 0 ? 0 : n;
  }

  function makeMathSkill(id, label, level, levelLabel, trackLevel, trackLabel, correctAtLevel, needed, hasTrackDetail) {
    var lv = clampLevel(level);
    var need = clampCount(needed);
    if (need <= 0) { need = 10; }
    var corr = clampCount(correctAtLevel);
    if (corr > need) { corr = need; }
    return {
      id: id,
      label: label,
      level: lv,
      levelLabel: levelLabel || LEVEL_LABELS[lv],
      trackLevel: clampCount(trackLevel),
      trackLabel: typeof trackLabel === 'string' ? trackLabel.trim() : '',
      correctAtLevel: corr,
      needed: need,
      hasTrackDetail: !!hasTrackDetail
    };
  }

  function zeroMathSkills() {
    var out = [];
    for (var i = 0; i < MATH_SKILL_DEFS.length; i++) {
      out.push(makeMathSkill(MATH_SKILL_DEFS[i].id, MATH_SKILL_DEFS[i].label, 0, '', 0, '', 0, 10, false));
    }
    return out;
  }

  function anyMathSkill(skills) {
    for (var i = 0; i < skills.length; i++) {
      if (skills[i].level > 0 || skills[i].hasTrackDetail) { return true; }
    }
    return false;
  }

  function zeroSubjectProgress() {
    var out = [];
    var ids = ['math', 'english', 'chinese'];
    var labels = ['数学', '英语', '语文'];
    for (var i = 0; i < ids.length; i++) {
      out.push({
        id: ids[i], label: labels[i], activityCount: 0, firstHalfCount: 0, secondHalfCount: 0,
        delta: 0, masteredCount: 0, practicedCount: 0, itemCount: 0, skills: []
      });
    }
    return out;
  }

  function subjectHasData(prog) {
    if (!prog) { return false; }
    if (prog.activityCount > 0 || prog.masteredCount > 0 || prog.practicedCount > 0 || prog.itemCount > 0) {
      return true;
    }
    var skills = prog.skills || [];
    for (var i = 0; i < skills.length; i++) {
      if (skills[i].level > 0) { return true; }
    }
    return false;
  }

  function findSubjectProgress(payload, id) {
    var list = payload && payload.subjectProgress ? payload.subjectProgress : [];
    for (var i = 0; i < list.length; i++) {
      if (list[i].id === id) { return list[i]; }
    }
    return {
      id: id, label: id, activityCount: 0, firstHalfCount: 0, secondHalfCount: 0, delta: 0,
      masteredCount: 0, practicedCount: 0, itemCount: 0, skills: []
    };
  }

  function trendCopy(prog) {
    var hasSkill = false;
    var skills = prog.skills || [];
    for (var i = 0; i < skills.length; i++) {
      if (skills[i].level > 0) { hasSkill = true; }
    }
    if (prog.activityCount <= 0 && prog.masteredCount <= 0 && prog.practicedCount <= 0 &&
      prog.itemCount <= 0 && !hasSkill) {
      return '还没有这一科的练习记录，慢慢来';
    }
    if (prog.activityCount <= 0) {
      if (prog.masteredCount > 0) { return '已经掌握了 ' + prog.masteredCount + ' 个，真棒！'; }
      if (prog.practicedCount > 0) { return '已经练过 ' + prog.practicedCount + ' 个，继续加油！'; }
      if (prog.itemCount > 0) { return '接触过 ' + prog.itemCount + ' 个新内容'; }
      return '慢慢积累，已经开始了';
    }
    if (prog.delta > 0) {
      return '下半年比上半年多练了 ' + prog.delta + ' 次，进步看得见！';
    }
    if (prog.delta === 0) {
      return '上、下半年一样努力，一共练了 ' + prog.activityCount + ' 次';
    }
    return '上半年冲得猛，下半年也坚持了 ' + prog.secondHalfCount + ' 次';
  }

  function findMathSkill(payload, id) {
    var list = payload.mathSkills || [];
    for (var i = 0; i < list.length; i++) {
      if (list[i].id === id) { return list[i]; }
    }
    return makeMathSkill(id, id, 0, '', 0, '', 0, 10, false);
  }

  function emptyCategories() {
    return [
      { id: 'math', label: '数学', unit: '题', count: 0, stars: 0 },
      { id: 'english', label: '英语', unit: '题', count: 0, stars: 0 },
      { id: 'chinese', label: '语文', unit: '题', count: 0, stars: 0 },
      { id: 'games', label: '小游戏', unit: '局', count: 0, stars: 0 },
      { id: 'other', label: '其他', unit: '次', count: 0, stars: 0 }
    ];
  }

  function emptyMonthly(now) {
    var buckets = [];
    for (var i = 0; i < 12; i++) {
      var d = new Date(now.getFullYear(), now.getMonth() - 11 + i, 1);
      buckets.push({
        key: d.getFullYear() + '-' + pad2(d.getMonth() + 1),
        year: d.getFullYear(),
        label: (d.getMonth() + 1) + '月',
        count: 0,
        stars: 0
      });
    }
    return buckets;
  }

  function emptyExtras() {
    return {
      heightStartCm: 0, heightEndCm: 0,
      weightStartKg: 0, weightEndKg: 0,
      cities: [], subwayTrips: 0, busTrips: 0,
      subwayLines: []
    };
  }

  function buildEmptyPayload() {
    var now = new Date();
    var start = new Date(now.getFullYear(), now.getMonth() - 11, 1);
    return {
      childName: '',
      rangeLabel: start.getFullYear() + '.' + pad2(start.getMonth() + 1) + ' — ' +
        now.getFullYear() + '.' + pad2(now.getMonth() + 1),
      learning: {
        learningDays: 0,
        totalStars: 0,
        categories: emptyCategories(),
        monthly: emptyMonthly(now),
        masteredSkills: [],
        assessedSkillCount: 0
      },
      extras: emptyExtras(),
      hasTravel: false,
      hasGrowth: false,
      mathSkills: zeroMathSkills(),
      hasMath: false,
      subjectProgress: zeroSubjectProgress(),
      hasEnglish: false,
      hasChinese: false
    };
  }

  function buildDemoPayload() {
    var counts = [8, 10, 12, 9, 11, 13, 7, 0, 6, 10, 12, 14];
    var monthly = emptyMonthly(new Date(2026, 11, 21));
    for (var i = 0; i < 12; i++) {
      monthly[i].count = counts[i];
      monthly[i].stars = counts[i] * 3;
    }
    var categories = [
      { id: 'math', label: '数学', unit: '题', count: 96, stars: 96 },
      { id: 'english', label: '英语', unit: '题', count: 82, stars: 82 },
      { id: 'chinese', label: '语文', unit: '题', count: 45, stars: 45 },
      { id: 'games', label: '小游戏', unit: '局', count: 58, stars: 145 },
      { id: 'other', label: '其他', unit: '次', count: 23, stars: 88 }
    ];
    return {
      childName: '小明',
      rangeLabel: '2026.01 — 2026.12',
      learning: {
        learningDays: 123,
        totalStars: 456,
        categories: categories,
        monthly: monthly,
        masteredSkills: ['数数', '加法', '拼音认读'],
        assessedSkillCount: 14
      },
      extras: {
        heightStartCm: 108, heightEndCm: 114,
        weightStartKg: 18, weightEndKg: 20.5,
        cities: ['杭州', '宁波', '启东'],
        subwayTrips: 4, busTrips: 12,
        subwayLines: ['上海1号线', '上海2号线', '上海3号线', '上海4号线',
          '上海7号线', '上海8号线', '上海9号线', '上海17号线']
      },
      hasTravel: true,
      hasGrowth: true,
      mathSkills: [
        makeMathSkill('add', '加法', 4, '良好', 5, '100 以内进位/退位', 6, 10, true),
        makeMathSkill('sub', '减法', 3, '中等', 4, '100 以内不进位/不退位', 4, 10, true),
        makeMathSkill('clock', '认识时间', 2, '初步', 2, '半点', 2, 10, true),
        makeMathSkill('shape', '认识形状', 3, '中等', 2, '数边（3–4 边）', 7, 10, true)
      ],
      hasMath: true,
      subjectProgress: [
        { id: 'math', label: '数学', activityCount: 96, firstHalfCount: 38, secondHalfCount: 58, delta: 20,
          masteredCount: 0, practicedCount: 0, itemCount: 0,
          skills: [
            { key: 'math_addition', label: '加法', level: 4, levelLabel: '良好' },
            { key: 'math_subtraction', label: '减法', level: 3, levelLabel: '中等' },
            { key: 'math_multiply', label: '乘法', level: 2, levelLabel: '初步' },
            { key: 'math_shapes', label: '图形认知', level: 3, levelLabel: '中等' },
            { key: 'math_time', label: '时间认知', level: 2, levelLabel: '初步' }
          ] },
        { id: 'english', label: '英语', activityCount: 82, firstHalfCount: 30, secondHalfCount: 52, delta: 22,
          masteredCount: 34, practicedCount: 86, itemCount: 140,
          skills: [
            { key: 'english_alphabet', label: '英语字母', level: 4, levelLabel: '良好' },
            { key: 'english_vocab', label: '英语词汇', level: 3, levelLabel: '中等' },
            { key: 'english_sentence', label: '英语句子', level: 2, levelLabel: '初步' },
            { key: 'english_phonics', label: '自然拼读', level: 3, levelLabel: '中等' },
            { key: 'english_reading', label: '英语跟读', level: 2, levelLabel: '初步' }
          ] },
        { id: 'chinese', label: '语文', activityCount: 45, firstHalfCount: 20, secondHalfCount: 25, delta: 5,
          masteredCount: 28, practicedCount: 70, itemCount: 120,
          skills: [
            { key: 'pinyin', label: '拼音认读', level: 3, levelLabel: '中等' },
            { key: 'chinese_vocab', label: '识字组词', level: 3, levelLabel: '中等' },
            { key: 'chinese_reading', label: '阅读表达', level: 2, levelLabel: '初步' },
            { key: 'chinese_writing', label: '中文书写', level: 2, levelLabel: '初步' }
          ] }
      ],
      hasEnglish: true,
      hasChinese: true
    };
  }

  function nonNeg(v) {
    return (typeof v === 'number' && isFinite(v) && v >= 0) ? v : 0;
  }

  function normalizePayload(raw) {
    var out = buildEmptyPayload();
    if (!raw || typeof raw !== 'object') { return out; }
    if (typeof raw.childName === 'string') { out.childName = raw.childName; }
    if (typeof raw.rangeLabel === 'string' && raw.rangeLabel.length > 0) { out.rangeLabel = raw.rangeLabel; }

    var l = raw.learning && typeof raw.learning === 'object' ? raw.learning : {};
    out.learning.learningDays = Math.floor(nonNeg(l.learningDays));
    out.learning.totalStars = Math.floor(nonNeg(l.totalStars));
    out.learning.assessedSkillCount = Math.floor(nonNeg(l.assessedSkillCount));
    if (Array.isArray(l.masteredSkills)) {
      var mastered = [];
      for (var m = 0; m < l.masteredSkills.length; m++) {
        if (typeof l.masteredSkills[m] === 'string') { mastered.push(l.masteredSkills[m]); }
      }
      out.learning.masteredSkills = mastered;
    }
    if (Array.isArray(l.categories)) {
      var cats = emptyCategories();
      for (var c = 0; c < l.categories.length; c++) {
        var item = l.categories[c];
        if (!item || typeof item !== 'object') { continue; }
        for (var k = 0; k < cats.length; k++) {
          if (cats[k].id === item.id) {
            cats[k].count = Math.floor(nonNeg(item.count));
            cats[k].stars = Math.floor(nonNeg(item.stars));
          }
        }
      }
      out.learning.categories = cats;
    }
    if (Array.isArray(l.monthly) && l.monthly.length === 12) {
      var months = emptyMonthly(new Date());
      for (var b = 0; b < 12; b++) {
        var bucket = l.monthly[b];
        if (bucket && typeof bucket === 'object') {
          months[b].key = typeof bucket.key === 'string' ? bucket.key : months[b].key;
          months[b].year = typeof bucket.year === 'number' ? bucket.year : months[b].year;
          months[b].label = typeof bucket.label === 'string' ? bucket.label : months[b].label;
          months[b].count = Math.floor(nonNeg(bucket.count));
          months[b].stars = Math.floor(nonNeg(bucket.stars));
        }
      }
      out.learning.monthly = months;
    }

    var e = raw.extras && typeof raw.extras === 'object' ? raw.extras : {};
    var extras = out.extras;
    extras.heightStartCm = nonNeg(e.heightStartCm);
    extras.heightEndCm = nonNeg(e.heightEndCm);
    extras.weightStartKg = nonNeg(e.weightStartKg);
    extras.weightEndKg = nonNeg(e.weightEndKg);
    extras.subwayTrips = Math.floor(nonNeg(e.subwayTrips));
    extras.busTrips = Math.floor(nonNeg(e.busTrips));
    if (Array.isArray(e.cities)) {
      for (var i = 0; i < e.cities.length; i++) {
        var city = e.cities[i];
        if (typeof city === 'string') {
          var trimmed = city.trim();
          if (trimmed.length > 0 && extras.cities.indexOf(trimmed) < 0) { extras.cities.push(trimmed); }
        }
      }
    }
    if (Array.isArray(e.subwayLines)) {
      for (var sl = 0; sl < e.subwayLines.length; sl++) {
        var lineText = e.subwayLines[sl];
        if (typeof lineText === 'string') {
          var trimmedLine = lineText.trim();
          if (trimmedLine.length > 0 && extras.subwayLines.indexOf(trimmedLine) < 0) {
            extras.subwayLines.push(trimmedLine);
          }
        }
      }
    }

    var mathRaw = Array.isArray(raw.mathSkills) ? raw.mathSkills : [];
    var mathByKey = {};
    for (var ms = 0; ms < mathRaw.length; ms++) {
      var mItem = mathRaw[ms];
      if (mItem && typeof mItem === 'object' && typeof mItem.id === 'string') {
        mathByKey[mItem.id] = mItem;
      }
    }
    var mathSkills = [];
    for (var md = 0; md < MATH_SKILL_DEFS.length; md++) {
      var def = MATH_SKILL_DEFS[md];
      var m = mathByKey[def.id] || {};
      var lv = clampLevel(m.level);
      var need = clampCount(m.needed);
      if (need <= 0) { need = 10; }
      var hasDetail = !!m.hasTrackDetail;
      mathSkills.push(makeMathSkill(
        def.id, def.label, lv,
        typeof m.levelLabel === 'string' && m.levelLabel ? m.levelLabel : '',
        m.trackLevel, m.trackLabel, m.correctAtLevel, need, hasDetail
      ));
    }
    out.mathSkills = mathSkills;
    out.hasMath = anyMathSkill(mathSkills);

    var progRaw = Array.isArray(raw.subjectProgress) ? raw.subjectProgress : [];
    var progByKey = {};
    for (var pr = 0; pr < progRaw.length; pr++) {
      var pItem = progRaw[pr];
      if (pItem && typeof pItem === 'object' && typeof pItem.id === 'string') {
        progByKey[pItem.id] = pItem;
      }
    }
    var progIds = ['math', 'english', 'chinese'];
    var progLabels = ['数学', '英语', '语文'];
    var subjectProgress = [];
    for (var pi = 0; pi < progIds.length; pi++) {
      var pid = progIds[pi];
      var pr0 = progByKey[pid] || {};
      var skillsRaw = Array.isArray(pr0.skills) ? pr0.skills : [];
      var skillsOut = [];
      for (var sk = 0; sk < skillsRaw.length; sk++) {
        var sItem = skillsRaw[sk];
        if (!sItem || typeof sItem !== 'object') { continue; }
        var sLevel = clampLevel(sItem.level);
        skillsOut.push({
          key: typeof sItem.key === 'string' ? sItem.key : '',
          label: typeof sItem.label === 'string' ? sItem.label : '',
          level: sLevel,
          levelLabel: typeof sItem.levelLabel === 'string' && sItem.levelLabel ? sItem.levelLabel : LEVEL_LABELS[sLevel]
        });
      }
      var fh = Math.floor(nonNeg(pr0.firstHalfCount));
      var sh = Math.floor(nonNeg(pr0.secondHalfCount));
      subjectProgress.push({
        id: pid,
        label: typeof pr0.label === 'string' && pr0.label ? pr0.label : progLabels[pi],
        activityCount: Math.floor(nonNeg(pr0.activityCount)),
        firstHalfCount: fh,
        secondHalfCount: sh,
        delta: sh - fh,
        masteredCount: Math.floor(nonNeg(pr0.masteredCount)),
        practicedCount: Math.floor(nonNeg(pr0.practicedCount)),
        itemCount: Math.floor(nonNeg(pr0.itemCount)),
        skills: skillsOut
      });
    }
    out.subjectProgress = subjectProgress;
    out.hasEnglish = !!raw.hasEnglish || subjectHasData(findSubjectProgress(out, 'english'));
    out.hasChinese = !!raw.hasChinese || subjectHasData(findSubjectProgress(out, 'chinese'));
    out.hasTravel = !!raw.hasTravel;
    out.hasGrowth = !!raw.hasGrowth;
    return out;
  }

  function nativeBridge() {
    if (typeof window.YearbookNativeBridge !== 'undefined' && window.YearbookNativeBridge) {
      return window.YearbookNativeBridge;
    }
    return null;
  }

  function loadPayload() {
    // 仅桌面浏览器预览（完全没有桥对象）才用 demo 数据
    if (typeof window.YearbookNativeBridge === 'undefined') {
      var demoEmpty = typeof location !== 'undefined' && location.search &&
        location.search.indexOf('demo=empty') >= 0;
      return Promise.resolve(demoEmpty ? buildEmptyPayload() : buildDemoPayload());
    }
    return new Promise(function (resolve) {
      var tries = 0;
      function attempt() {
        var raw = '';
        try {
          raw = window.YearbookNativeBridge.getData();
        } catch (err) {
          raw = '';
        }
        if (typeof raw === 'string' && raw.length > 0) {
          try {
            resolve(normalizePayload(JSON.parse(raw)));
            return;
          } catch (err2) {
            // retry once, then empty
          }
        }
        tries++;
        if (tries === 1) {
          setTimeout(attempt, 200);
        } else {
          // 真机读取失败：按空 payload 播，绝不显示 demo 假数据
          resolve(buildEmptyPayload());
        }
      }
      attempt();
    });
  }

  // ---------------- 音频（语音旁白 + 静音） ----------------

  var MAX_SPEECH_WAIT_SEC = 12;
  var audio = {
    muted: false,
    // 当前是否正在朗读（native 的 speak() 返回本次朗读序号，读完经 __yearbookSpeechDone 回调）
    speaking: false,
    seq: '',
    speak: function (text) {
      if (this.muted || !text) {
        this.speaking = false;
        this.seq = '';
        return;
      }
      var b = nativeBridge();
      if (!b) {
        this.speaking = false;
        this.seq = '';
        return;
      }
      try { b.stopSpeak(); } catch (e1) { /* ignore */ }
      this.seq = '';
      this.speaking = false;
      try {
        var res = b.speak(text);
        if (typeof res === 'string' && res.length > 0 && res !== 'false' && res !== '0') {
          this.seq = res;
          this.speaking = true;
        }
      } catch (e2) {
        this.speaking = false;
      }
    },
    stopSpeak: function () {
      this.speaking = false;
      this.seq = '';
      var b = nativeBridge();
      if (!b) { return; }
      try { b.stopSpeak(); } catch (e) { /* ignore */ }
    },
    notifyDone: function (seq) {
      if (!this.speaking) { return; }
      if (seq !== undefined && seq !== null && String(seq) !== '' && this.seq !== '' &&
        String(seq) !== String(this.seq)) {
        return; // 旧朗读的迟到回调
      }
      this.speaking = false;
      this.seq = '';
    },
    toggleMute: function () {
      this.muted = !this.muted;
      var b = nativeBridge();
      if (b) {
        try { b.setMuted(this.muted ? '1' : '0'); } catch (e) { /* ignore */ }
      }
      if (this.muted) { this.stopSpeak(); }
    }
  };
  window.__yearbookAudio = audio;
  window.__yearbookSpeechDone = function (seq) {
    audio.notifyDone(seq);
  };

  // ---------------- 全局状态与布局 ----------------

  var canvas = null;
  var ctx = null;
  var state = {
    payload: null,
    stages: [],
    stageIndex: 0,
    stageElapsed: 0,
    speechWait: 0,
    rideDist: 0,
    lastTs: 0,
    paused: false,
    hidden: false,
    W: 0,
    H: 0,
    dpr: 1,
    running: false,
    hitClose: null,
    hitMute: null,
    hitReplay: null,
    debugW: 0,
    debugH: 0,
    photos: { before: null, after: null }
  };

  function getLayout(W, H) {
    var portrait = H >= W;
    var compact = H < 520;
    var riderH = Math.max(92, Math.min(H * (portrait ? 0.245 : 0.27), W * 0.52, 220));
    var gy = Math.round(H * (portrait ? 0.80 : 0.86));
    return {
      W: W,
      H: H,
      portrait: portrait,
      compact: compact,
      gy: gy,
      riderH: riderH,
      riderX: Math.round(W * (portrait ? 0.40 : 0.34)),
      titleY: compact ? 52 : Math.max(84, H * 0.095),
      speed: Math.max(130, Math.min(230, W * 0.5))
    };
  }

  // ---------------- 鹈鹕骑手 ----------------

  function drawWheel(c, cx, cy, r, ang) {
    c.save();
    c.translate(cx, cy);
    c.strokeStyle = '#2B2622';
    c.lineWidth = 9;
    c.beginPath();
    c.arc(0, 0, r, 0, TAU);
    c.stroke();
    c.strokeStyle = '#F1E3C8';
    c.lineWidth = 3;
    c.beginPath();
    c.arc(0, 0, r - 8.5, 0, TAU);
    c.stroke();
    c.strokeStyle = 'rgba(43,38,34,0.5)';
    c.lineWidth = 2;
    for (var i = 0; i < 8; i++) {
      var a = ang + (i * TAU) / 8;
      c.beginPath();
      c.moveTo(Math.cos(a) * 5, Math.sin(a) * 5);
      c.lineTo(Math.cos(a) * (r - 10), Math.sin(a) * (r - 10));
      c.stroke();
    }
    fillCircle(c, 0, 0, 6.5, '#2B2622');
    fillCircle(c, 0, 0, 3, '#FFD36B');
    c.restore();
  }

  function drawRiderLeg(c, hip, foot, color, crank) {
    var midX = (hip[0] + foot[0]) / 2;
    var midY = (hip[1] + foot[1]) / 2;
    var knee = [midX + 26, midY - 6 + Math.sin(crank * 2) * 2];
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 19;
    c.lineCap = 'round';
    c.lineJoin = 'round';
    c.beginPath();
    c.moveTo(hip[0], hip[1]);
    c.lineTo(knee[0], knee[1]);
    c.lineTo(foot[0], foot[1]);
    c.stroke();
    c.strokeStyle = color;
    c.lineWidth = 11;
    c.beginPath();
    c.moveTo(hip[0], hip[1]);
    c.lineTo(knee[0], knee[1]);
    c.lineTo(foot[0], foot[1]);
    c.stroke();
    // 脚掌
    c.save();
    c.translate(foot[0], foot[1]);
    c.fillStyle = color;
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 4;
    c.beginPath();
    c.moveTo(-6, 4);
    c.quadraticCurveTo(12, -8, 24, 2);
    c.quadraticCurveTo(14, 12, -4, 12);
    c.closePath();
    c.fill();
    c.stroke();
    c.restore();
  }

  function drawPelicanRider(c, t, dist, x, gy, s) {
    var wheelR = 56;
    var rw = [-82, -wheelR];
    var fw = [92, -wheelR];
    var bb = [-6, -58];
    var crankR = 24;
    var wheelAng = dist / (wheelR * s);
    var crank = wheelAng * 0.9 + 0.4;
    var bob = Math.sin(crank * 2 + 0.3) * 3.2 + Math.sin(crank) * 1.1;
    var nearPedal = [bb[0] + Math.cos(crank) * crankR, bb[1] + Math.sin(crank) * crankR];
    var farPedal = [bb[0] - Math.cos(crank) * crankR, bb[1] - Math.sin(crank) * crankR];

    c.save();
    c.translate(x, gy);
    c.scale(s, s);
    c.lineCap = 'round';
    c.lineJoin = 'round';

    // 车后尘土
    for (var d = 0; d < 4; d++) {
      var ph = mod(t * 1.5 + d * 0.25, 1);
      var dx = -rw[0] * 0 - 128 - ph * 66;
      var dy = -6 - ph * 26;
      c.globalAlpha = (1 - ph) * 0.32;
      fillCircle(c, dx, dy, 5 + ph * 9, '#D8C8AC');
    }
    c.globalAlpha = 1;

    // 远侧腿 + 远踏板（在车架后）
    drawRiderLeg(c, [-38, -182], farPedal, '#D97E2B', crank + Math.PI);
    strokeLine(c, bb[0], bb[1], farPedal[0], farPedal[1], COLORS.ink, 7);
    strokeLine(c, farPedal[0] - 9, farPedal[1], farPedal[0] + 9, farPedal[1], COLORS.ink, 7);

    // 车轮
    drawWheel(c, rw[0], rw[1], wheelR, wheelAng);
    drawWheel(c, fw[0], fw[1], wheelR, wheelAng + 0.4);

    // 车架（先粗墨线再上色）
    var frameLines = [
      [[-82, -56], [-40, -166]],
      [[-40, -166], [-6, -58]],
      [[-82, -56], [-6, -58]],
      [[-40, -166], [72, -190]],
      [[-6, -58], [80, -164]],
      [[72, -190], [80, -164]],
      [[80, -164], [92, -56]],
      [[72, -190], [86, -214]]
    ];
    for (var pass = 0; pass < 2; pass++) {
      c.strokeStyle = pass === 0 ? COLORS.ink : '#2E9A83';
      c.lineWidth = pass === 0 ? 12 : 6.6;
      for (var i = 0; i < frameLines.length; i++) {
        c.beginPath();
        c.moveTo(frameLines[i][0][0], frameLines[i][0][1]);
        c.lineTo(frameLines[i][1][0], frameLines[i][1][1]);
        c.stroke();
      }
    }
    // 车把
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 8;
    c.beginPath();
    c.moveTo(70, -216);
    c.quadraticCurveTo(90, -224, 114, -206);
    c.stroke();
    // 坐垫
    c.save();
    c.translate(-46, -172);
    c.rotate(-0.08);
    c.fillStyle = COLORS.ink;
    c.beginPath();
    c.ellipse(0, 0, 26, 8, 0, 0, TAU);
    c.fill();
    c.restore();

    // 近侧牙盘 + 曲柄 + 踏板
    fillCircle(c, bb[0], bb[1], 13, '#2B2622');
    fillCircle(c, bb[0], bb[1], 6, '#FFD36B');
    strokeLine(c, bb[0], bb[1], nearPedal[0], nearPedal[1], COLORS.ink, 8);
    strokeLine(c, nearPedal[0] - 10, nearPedal[1], nearPedal[0] + 10, nearPedal[1], COLORS.ink, 8);

    // ---- 鹈鹕本体（随踩踏起伏） ----
    c.save();
    c.translate(0, bob * 0.45);

    // 尾巴
    c.fillStyle = '#FFFDF8';
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 6;
    c.beginPath();
    c.moveTo(-72, -232);
    c.quadraticCurveTo(-118, -246, -132, -226);
    c.quadraticCurveTo(-106, -220, -86, -200);
    c.closePath();
    c.fill();
    c.stroke();
    c.beginPath();
    c.moveTo(-82, -212);
    c.quadraticCurveTo(-124, -212, -138, -190);
    c.quadraticCurveTo(-104, -190, -84, -180);
    c.closePath();
    c.fill();
    c.stroke();

    // 身体
    var bodyPts = [
      [-70, -252], [-102, -216], [-92, -170], [-42, -152],
      [22, -158], [58, -192], [42, -238], [2, -262]
    ];
    smoothPath(c, bodyPts, true, 0.55);
    c.fillStyle = '#FFFDF8';
    c.fill();
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 6.5;
    c.stroke();
    // 肚皮阴影
    c.save();
    c.globalAlpha = 0.55;
    c.fillStyle = '#F1E6D6';
    c.beginPath();
    c.ellipse(-18, -180, 46, 20, -0.18, 0, TAU);
    c.fill();
    c.restore();

    // 脖子（粗线套色）
    var neckPts = [[10, -248], [30, -278], [52, -294]];
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 36;
    c.beginPath();
    c.moveTo(neckPts[0][0], neckPts[0][1]);
    c.quadraticCurveTo(neckPts[1][0], neckPts[1][1], neckPts[2][0], neckPts[2][1]);
    c.stroke();
    c.strokeStyle = '#FFFDF8';
    c.lineWidth = 25;
    c.beginPath();
    c.moveTo(neckPts[0][0], neckPts[0][1]);
    c.quadraticCurveTo(neckPts[1][0], neckPts[1][1], neckPts[2][0], neckPts[2][1]);
    c.stroke();

    // 红围巾（飘在身后）
    var ph0 = crank * 2 + t * 3;
    var scarfPts = [
      [28, -274],
      [-4, -272 + Math.sin(ph0) * 7],
      [-46, -264 + Math.sin(ph0 + 0.9) * 12],
      [-94, -272 + Math.sin(ph0 + 1.8) * 15]
    ];
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 20;
    smoothPath(c, scarfPts, false, 0.6);
    c.stroke();
    c.strokeStyle = '#E2603C';
    c.lineWidth = 12;
    smoothPath(c, scarfPts, false, 0.6);
    c.stroke();
    c.save();
    c.translate(26, -272);
    c.fillStyle = '#E2603C';
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 5;
    c.beginPath();
    c.ellipse(0, 0, 16, 11, 0.15, 0, TAU);
    c.fill();
    c.stroke();
    c.restore();

    // 头
    fillCircle(c, 58, -300, 28, '#FFFDF8');
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 6;
    c.beginPath();
    c.arc(58, -300, 28, 0, TAU);
    c.stroke();

    // 喉囊（先画，在上喙下）
    c.save();
    var pouchGrad = c.createLinearGradient(80, -280, 170, -220);
    pouchGrad.addColorStop(0, '#FFD08A');
    pouchGrad.addColorStop(1, COLORS.star);
    c.fillStyle = pouchGrad;
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 6;
    c.beginPath();
    c.moveTo(78, -292);
    c.bezierCurveTo(88, -236, 146, -216, 190, -266);
    c.closePath();
    c.fill();
    c.stroke();
    c.restore();
    // 上喙
    c.save();
    var beakGrad = c.createLinearGradient(76, -310, 190, -272);
    beakGrad.addColorStop(0, '#FFC46B');
    beakGrad.addColorStop(1, '#FF8F3C');
    c.fillStyle = beakGrad;
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 6;
    c.beginPath();
    c.moveTo(78, -312);
    c.quadraticCurveTo(142, -304, 196, -272);
    c.quadraticCurveTo(140, -278, 78, -288);
    c.closePath();
    c.fill();
    c.stroke();
    // 喙中线
    c.strokeStyle = 'rgba(122,61,0,0.55)';
    c.lineWidth = 3;
    c.beginPath();
    c.moveTo(86, -298);
    c.quadraticCurveTo(140, -288, 182, -274);
    c.stroke();
    c.restore();

    // 眼睛
    fillCircle(c, 66, -306, 5.2, COLORS.ink);
    fillCircle(c, 67.5, -307.5, 1.7, '#FFFFFF');
    // 腮红
    c.globalAlpha = 0.35;
    fillCircle(c, 52, -288, 7, '#FF8A6B');
    c.globalAlpha = 1;

    // 近侧腿（在身体前）
    drawRiderLeg(c, [-34, -182], nearPedal, '#FF9F43', crank);

    // 翅膀/手臂握住车把
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 24;
    c.beginPath();
    c.moveTo(2, -244);
    c.quadraticCurveTo(40, -232, 82, -212);
    c.stroke();
    c.strokeStyle = '#FFFDF8';
    c.lineWidth = 16;
    c.beginPath();
    c.moveTo(2, -244);
    c.quadraticCurveTo(40, -232, 82, -212);
    c.stroke();
    // 翅尖羽毛
    c.fillStyle = '#FFFDF8';
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 5;
    c.beginPath();
    c.moveTo(14, -236);
    c.lineTo(-18, -220);
    c.lineTo(-2, -218);
    c.lineTo(-24, -200);
    c.lineTo(16, -212);
    c.closePath();
    c.fill();
    c.stroke();
    // 握把爪子
    fillCircle(c, 86, -210, 9, '#FF9F43');
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 5;
    c.beginPath();
    c.arc(86, -210, 9, 0, TAU);
    c.stroke();

    c.restore(); // bob
    c.restore();
  }

  // ---------------- 世界绘制通用件 ----------------

  function drawSky(c, W, H, top, bottom) {
    var g = c.createLinearGradient(0, 0, 0, H);
    g.addColorStop(0, top);
    g.addColorStop(1, bottom);
    c.fillStyle = g;
    c.fillRect(0, 0, W, H);
  }

  function drawSun(c, x, y, r, core, glow) {
    var g = c.createRadialGradient(x, y, r * 0.2, x, y, r * 2.6);
    g.addColorStop(0, glow);
    g.addColorStop(1, 'rgba(255,255,255,0)');
    c.fillStyle = g;
    c.beginPath();
    c.arc(x, y, r * 2.6, 0, TAU);
    c.fill();
    fillCircle(c, x, y, r, core);
  }

  function drawMoon(c, x, y, r) {
    var g = c.createRadialGradient(x, y, r * 0.2, x, y, r * 2.4);
    g.addColorStop(0, 'rgba(255,240,190,0.35)');
    g.addColorStop(1, 'rgba(255,240,190,0)');
    c.fillStyle = g;
    c.beginPath();
    c.arc(x, y, r * 2.4, 0, TAU);
    c.fill();
    fillCircle(c, x, y, r, '#FFF1C9');
    fillCircle(c, x + r * 0.42, y - r * 0.2, r * 0.86, 'rgba(31,33,72,1)');
  }

  function drawCloud(c, x, y, s, color, alpha) {
    c.save();
    c.globalAlpha = alpha === undefined ? 0.85 : alpha;
    c.fillStyle = color;
    c.beginPath();
    c.arc(x, y, 20 * s, 0, TAU);
    c.arc(x + 24 * s, y - 10 * s, 26 * s, 0, TAU);
    c.arc(x + 54 * s, y - 2 * s, 20 * s, 0, TAU);
    c.arc(x + 30 * s, y + 8 * s, 22 * s, 0, TAU);
    c.fill();
    c.restore();
  }

  function drawBirds(c, t, W, H, color) {
    c.save();
    c.strokeStyle = color;
    c.lineWidth = 2.2;
    c.lineCap = 'round';
    for (var i = 0; i < 3; i++) {
      var bx = mod(W * (0.2 + i * 0.22) + t * 14, W + 80) - 40;
      var by = H * (0.16 + i * 0.045) + Math.sin(t * 1.6 + i * 2) * 8;
      var w = 9 + i * 2;
      c.beginPath();
      c.moveTo(bx - w, by);
      c.quadraticCurveTo(bx - w * 0.4, by - 6, bx, by);
      c.quadraticCurveTo(bx + w * 0.4, by - 6, bx + w, by);
      c.stroke();
    }
    c.restore();
  }

  function drawStars(c, W, H, alpha, t) {
    c.save();
    for (var i = 0; i < 26; i++) {
      var rx = mod(i * 137.5, 1) * 1;
      var r1 = makeRand(i + 7);
      var x = r1() * W;
      var y = r1() * H * 0.55;
      var sz = 1 + r1() * 2;
      var tw = 0.5 + 0.5 * Math.sin(t * 1.7 + i * 1.3);
      c.globalAlpha = alpha * (0.35 + 0.65 * tw);
      fillCircle(c, x, y, sz, '#FFF6D8');
    }
    c.restore();
  }

  function drawHills(c, W, gy, amp, base, phase, color, freq, scrollFactor, scroll) {
    c.fillStyle = color;
    c.beginPath();
    c.moveTo(0, gy);
    for (var x = 0; x <= W + 10; x += 10) {
      var y = gy - base - amp * (0.6 + 0.4 * Math.sin((x + scroll * scrollFactor) * freq + phase));
      c.lineTo(x, y);
    }
    c.lineTo(W, gy);
    c.lineTo(0, gy);
    c.closePath();
    c.fill();
  }

  function drawRoad(c, W, H, gy, groundColor, edgeColor, dashColor, scroll) {
    c.fillStyle = groundColor;
    c.fillRect(0, gy, W, H - gy);
    c.fillStyle = edgeColor;
    c.fillRect(0, gy, W, 3);
    var laneY = gy + Math.min(26, (H - gy) * 0.45);
    var off = mod(scroll, 84);
    c.fillStyle = dashColor;
    for (var x = -84 - off; x < W + 84; x += 84) {
      rr(c, x, laneY, 36, 5, 2.5);
      c.fill();
    }
  }

  function drawBunting(c, x0, x1, y0, sag, count, t) {
    var flagColors = [COLORS.star, COLORS.english, COLORS.math, COLORS.chinese, COLORS.games];
    c.save();
    c.strokeStyle = 'rgba(43,38,34,0.55)';
    c.lineWidth = 2;
    c.beginPath();
    c.moveTo(x0, y0);
    c.quadraticCurveTo((x0 + x1) / 2, y0 + sag, x1, y0);
    c.stroke();
    for (var i = 0; i < count; i++) {
      var u = (i + 0.5) / count;
      var x = lerp(x0, x1, u);
      var sagY = y0 + sag * 2 * u * (1 - u);
      var sway = Math.sin(t * 2 + i) * 2;
      c.fillStyle = flagColors[i % flagColors.length];
      c.beginPath();
      c.moveTo(x - 8, sagY);
      c.lineTo(x + 8, sagY);
      c.lineTo(x + sway, sagY + 16);
      c.closePath();
      c.fill();
    }
    c.restore();
  }

  function drawSignpost(c, x, baseY, h, text, color, sub) {
    c.save();
    c.translate(x, baseY);
    // 杆
    c.fillStyle = '#B98A5A';
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 3;
    c.fillRect(-4, -h, 8, h);
    c.strokeRect(-4, -h, 8, h);
    // 牌
    c.font = '700 14px ' + FONT;
    var tw = c.measureText(text).width;
    var bw = Math.max(56, tw + 28);
    rr(c, -bw / 2, -h - 12, bw, 30, 8);
    c.fillStyle = color;
    c.fill();
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 3;
    c.stroke();
    c.fillStyle = '#FFFFFF';
    c.textAlign = 'center';
    c.textBaseline = 'middle';
    c.fillText(text, 0, -h + 4);
    if (sub) {
      c.font = '500 11px ' + FONT;
      c.fillStyle = COLORS.muted;
      c.textAlign = 'center';
      c.fillText(sub, 0, -h + 34);
    }
    c.restore();
  }

  function drawGrassTufts(c, W, gy, scroll, color) {
    c.save();
    c.strokeStyle = color;
    c.lineWidth = 2.4;
    c.lineCap = 'round';
    var off = mod(scroll, 120);
    for (var x = -120 - off; x < W + 120; x += 120) {
      var gx = x + ((x / 120) % 3) * 22;
      c.beginPath();
      c.moveTo(gx, gy + 2);
      c.quadraticCurveTo(gx - 4, gy - 8, gx - 6, gy - 12);
      c.moveTo(gx, gy + 2);
      c.quadraticCurveTo(gx + 2, gy - 9, gx + 4, gy - 14);
      c.moveTo(gx, gy + 2);
      c.quadraticCurveTo(gx + 6, gy - 7, gx + 10, gy - 9);
      c.stroke();
    }
    c.restore();
  }

  function drawStarShape(c, cx, cy, r, color, outline) {
    starPath(c, cx, cy, r, r * 0.46, 5, 0);
    c.fillStyle = color;
    c.fill();
    if (outline) {
      c.strokeStyle = outline;
      c.lineWidth = Math.max(1.5, r * 0.12);
      c.stroke();
    }
  }

  // ---------------- 通用叠加组件 ----------------

  function drawPanel(c, x, y, w, h, r, alpha) {
    c.save();
    c.globalAlpha = alpha === undefined ? 1 : alpha;
    c.fillStyle = 'rgba(43,38,34,0.10)';
    rr(c, x, y + 4, w, h, r);
    c.fill();
    c.fillStyle = 'rgba(255,253,248,0.94)';
    rr(c, x, y, w, h, r);
    c.fill();
    c.strokeStyle = 'rgba(43,38,34,0.15)';
    c.lineWidth = 1.5;
    c.stroke();
    c.restore();
  }

  function drawTitle(c, text, W, y, dark, compact, alpha) {
    c.save();
    c.globalAlpha = alpha === undefined ? 1 : alpha;
    c.textAlign = 'center';
    c.textBaseline = 'middle';
    c.font = '700 ' + (compact ? 21 : 27) + 'px ' + FONT;
    if (dark) {
      c.fillStyle = 'rgba(20,16,40,0.45)';
      c.fillText(text, W / 2, y + 2);
      c.fillStyle = '#FFF8EF';
    } else {
      c.fillStyle = COLORS.fg;
    }
    c.fillText(text, W / 2, y);
    c.restore();
  }

  var LEVEL_COLORS = ['#A39C90', COLORS.english, COLORS.english, COLORS.math, COLORS.star, COLORS.starGold];

  function drawSkillBadge(c, x, y, w, h, skill, t, appear) {
    if (appear <= 0) { return; }
    var scale = easeOutBack(appear);
    var cx = x + w / 2;
    var cy = y + h / 2;
    c.save();
    c.translate(cx, cy);
    c.scale(scale, scale);
    c.globalAlpha = clamp01(appear * 1.5);
    c.translate(-cx, -cy);
    drawPanel(c, x, y, w, h, 14);
    var compact = h < 68;
    var padX = compact ? 10 : 12;
    c.textAlign = 'left';
    c.textBaseline = 'middle';
    c.fillStyle = COLORS.fg;
    c.font = '700 ' + (compact ? 13 : 15) + 'px ' + FONT;
    c.fillText(skill.label, x + padX, y + (compact ? 15 : 19));
    // 等级 chip
    var chipText = skill.levelLabel;
    c.font = '600 ' + (compact ? 10 : 11) + 'px ' + FONT;
    var chipW = c.measureText(chipText).width + 14;
    var chipH = compact ? 17 : 19;
    var chipX = x + w - padX - chipW;
    var chipY = y + (compact ? 7 : 10);
    rr(c, chipX, chipY, chipW, chipH, chipH / 2);
    c.fillStyle = LEVEL_COLORS[skill.level] || '#A39C90';
    c.fill();
    c.fillStyle = '#FFFFFF';
    c.textAlign = 'center';
    c.font = '600 ' + (compact ? 9 : 10.5) + 'px ' + FONT;
    c.fillText(chipText, chipX + chipW / 2, chipY + chipH / 2 + 0.5);
    // 5 星
    var starY = y + (compact ? 34 : 40);
    var starGap = compact ? 12 : 14;
    for (var i = 0; i < 5; i++) {
      starPath(c, x + padX + 6 + i * starGap, starY, compact ? 5 : 5.8, compact ? 2.3 : 2.7, 5, 0);
      if (i < skill.level) {
        c.fillStyle = COLORS.starGold;
        c.fill();
      } else {
        c.strokeStyle = COLORS.border;
        c.lineWidth = 1.4;
        c.stroke();
      }
    }
    // 底部明细
    var lineY = y + h - (compact ? 15 : 18);
    c.textAlign = 'left';
    c.font = '500 ' + (compact ? 9.5 : 10.5) + 'px ' + FONT;
    if (skill.hasTrackDetail) {
      c.fillStyle = COLORS.muted;
      c.fillText(skill.trackLabel, x + padX, lineY, Math.max(40, w - padX * 2 - 40));
      c.textAlign = 'right';
      c.fillStyle = COLORS.math;
      c.font = '600 ' + (compact ? 9.5 : 10.5) + 'px ' + FONT;
      var gapLeft = skill.needed - skill.correctAtLevel;
      var rightText = gapLeft > 0
        ? (w >= 260 ? '还差' + gapLeft + '题升级' : '差' + gapLeft + '题')
        : (w >= 260 ? '本级完成啦' : '完成');
      c.fillText(rightText, x + w - padX, lineY);
      var barX = x + padX;
      var barY = y + h - (compact ? 7 : 8);
      var barW = w - padX * 2;
      rr(c, barX, barY, barW, 4.5, 2.25);
      c.fillStyle = '#ECE5D8';
      c.fill();
      var ratio = skill.needed > 0 ? clamp01(skill.correctAtLevel / skill.needed) : 0;
      if (ratio > 0) {
        rr(c, barX, barY, Math.max(5, barW * ratio), 4.5, 2.25);
        c.fillStyle = COLORS.math;
        c.fill();
      }
    } else {
      c.textAlign = 'center';
      c.fillStyle = COLORS.subtle;
      c.fillText(skill.level > 0 ? (skill.trackLabel || '继续加油') : '还没开始，等你来挑战', cx, lineY);
    }
    c.restore();
  }

  // ---------------- 阶段 1：开场 ----------------

  function drawStartBg(c, st, t, W, H, scroll, lay) {
    var gy = lay.gy;
    drawSky(c, W, H, '#BFE3FF', '#FFF6E6');
    drawSun(c, W * 0.8, H * 0.17, Math.min(W, H) * 0.065, '#FFE07A', 'rgba(255,224,122,0.5)');
    for (var i = 0; i < 4; i++) {
      var cx = mod(W * (0.12 + i * 0.27) - scroll * 0.05, W + 140) - 70;
      drawCloud(c, cx, H * (0.14 + (i % 2) * 0.06), 0.9 + (i % 2) * 0.35, '#FFFFFF', 0.85);
    }
    drawBirds(c, t, W, H, 'rgba(43,38,34,0.45)');
    drawHills(c, W, gy, 34, 84, 0.4, '#BFE8C8', 0.0055, 0.12, scroll);
    drawHills(c, W, gy, 46, 40, 2.1, '#94D5A2', 0.0085, 0.3, scroll);
    drawGrassTufts(c, W, gy, scroll, 'rgba(53,169,138,0.55)');
    drawRoad(c, W, H, gy, '#F4E3C4', '#E0C79E', 'rgba(255,255,255,0.9)', scroll);
  }

  function drawStartOverlay(c, st, t, W, H, lay, alpha) {
    var payload = state.payload;
    var name = (payload.childName || '').trim() || '小朋友';
    var cardW = Math.min(W - 40, 380);
    var cardH = lay.compact ? 96 : 142;
    var cardX = (W - cardW) / 2;
    var cardY = lay.compact ? 70 : Math.max(124, H * 0.2);
    var appear = easeOutBack(clamp01((st - 0.15) / 0.6));
    c.save();
    c.globalAlpha = (alpha === undefined ? 1 : alpha) * clamp01((st - 0.05) / 0.4);
    // 彩旗
    drawBunting(c, 4, W - 4, lay.compact ? 26 : Math.max(38, H * 0.06), 26, 9, t);
    if (appear > 0) {
      c.save();
      c.translate(W / 2, cardY + cardH / 2);
      c.scale(appear, appear);
      c.translate(-W / 2, -(cardY + cardH / 2));
      drawPanel(c, cardX, cardY, cardW, cardH, 22);
      c.textAlign = 'center';
      c.textBaseline = 'middle';
      c.fillStyle = COLORS.fg;
      c.font = '800 ' + Math.max(22, Math.min(40, cardW * 0.105)) + 'px ' + FONT;
      c.fillText(name + '的这一年', W / 2, cardY + cardH * 0.4, cardW - 28);
      c.fillStyle = COLORS.muted;
      c.font = '600 ' + Math.max(12, Math.min(15, cardW * 0.04)) + 'px ' + FONT;
      c.fillText(payload.rangeLabel, W / 2, cardY + cardH * 0.68, cardW - 28);
      c.restore();
    }
    // 底部提示
    var hintA = clamp01((st - 1.1) / 0.5);
    c.globalAlpha = hintA * (0.55 + 0.35 * Math.sin(t * 3.2));
    c.fillStyle = COLORS.fg;
    c.textAlign = 'center';
    c.textBaseline = 'middle';
    c.font = '600 13px ' + FONT;
    c.fillText('鹈鹕骑手出发啦 · 点一下继续', W / 2, H - 60);
    c.restore();
  }

  // ---------------- 阶段 2：学习足迹 ----------------

  function drawLearningBg(c, st, t, W, H, scroll, lay) {
    var gy = lay.gy;
    drawSky(c, W, H, '#FFE8C8', '#FFF8EF');
    drawSun(c, W * 0.18, H * 0.16, Math.min(W, H) * 0.055, '#FFE07A', 'rgba(255,224,122,0.45)');
    for (var i = 0; i < 3; i++) {
      var cx = mod(W * (0.25 + i * 0.3) - scroll * 0.06, W + 140) - 70;
      drawCloud(c, cx, H * (0.13 + (i % 2) * 0.07), 0.85 + (i % 2) * 0.3, '#FFFFFF', 0.8);
    }
    drawHills(c, W, gy, 30, 84, 1.2, '#FFDD9E', 0.0055, 0.14, scroll);
    drawHills(c, W, gy, 42, 42, 2.6, '#FFC46B', 0.0085, 0.3, scroll);
    // 星星气球
    for (var b = 0; b < 3; b++) {
      var bx = mod(W * (0.72 + b * 0.12) - scroll * 0.24, W + 120) - 60;
      var by = H * (0.2 + (b % 2) * 0.07) + Math.sin(t * 1.6 + b) * 8;
      c.save();
      c.globalAlpha = 0.9;
      c.strokeStyle = 'rgba(116,110,100,0.45)';
      c.lineWidth = 1.5;
      c.beginPath();
      c.moveTo(bx, by + 14);
      c.quadraticCurveTo(bx + 6, by + 34, bx - 2, by + 52);
      c.stroke();
      drawStarShape(c, bx, by, 15, b % 2 === 0 ? COLORS.star : COLORS.starGold, COLORS.ink);
      c.restore();
    }
    drawGrassTufts(c, W, gy, scroll, 'rgba(226,96,60,0.35)');
    drawRoad(c, W, H, gy, '#F3E3C6', '#E3CCA4', 'rgba(255,255,255,0.9)', scroll);
  }

  function drawLearningOverlay(c, st, t, W, H, lay, alpha) {
    var learning = state.payload.learning;
    var contentW = Math.min(W - 32, 430);
    var cx0 = (W - contentW) / 2;
    var top = lay.titleY;
    var a = alpha === undefined ? 1 : alpha;
    drawTitle(c, '这一年的足迹', W, top, false, lay.compact, a);

    // 两个数字胶囊
    var pillY = top + (lay.compact ? 20 : 30);
    var pillH = lay.compact ? 38 : 54;
    var gap = 10;
    var pillW = (contentW - gap) / 2;
    var roll = easeOutCubic(clamp01((st - 0.2) / 1.2));
    var items = [
      { value: Math.round(learning.learningDays * roll), unit: '天', label: '学习天数', color: COLORS.math },
      { value: Math.round(learning.totalStars * roll), unit: '颗', label: '得到的星星', color: COLORS.star }
    ];
    for (var i = 0; i < 2; i++) {
      var px = cx0 + i * (pillW + gap);
      c.save();
      c.globalAlpha = a;
      drawPanel(c, px, pillY, pillW, pillH, 14);
      c.textAlign = 'left';
      c.textBaseline = 'middle';
      var numSize = lay.compact ? 17 : 22;
      c.fillStyle = items[i].color;
      c.font = '800 ' + numSize + 'px ' + FONT;
      var numText = String(items[i].value);
      c.fillText(numText, px + 14, pillY + pillH * 0.42);
      var nw = c.measureText(numText).width;
      c.fillStyle = COLORS.muted;
      c.font = '600 ' + (lay.compact ? 10 : 11) + 'px ' + FONT;
      c.fillText(items[i].unit, px + 14 + nw + 3, pillY + pillH * 0.46);
      c.fillText(items[i].label, px + 14, pillY + pillH * (lay.compact ? 0.76 : 0.74));
      c.restore();
    }

    // 12 个月柱状图
    var chartY = pillY + pillH + 10;
    var chartH = lay.compact ? 70 : Math.min(150, H * 0.19);
    drawPanel(c, cx0, chartY, contentW, chartH, 14, a);
    var monthly = learning.monthly;
    var maxCount = 1;
    for (var m = 0; m < monthly.length; m++) {
      if (monthly[m].count > maxCount) { maxCount = monthly[m].count; }
    }
    var padX = 12;
    var innerW = contentW - padX * 2;
    var slot = innerW / 12;
    var barW = Math.min(18, slot * 0.55);
    var baseY = chartY + chartH - 16;
    var usableH = chartH - 26;
    c.save();
    c.globalAlpha = a;
    c.strokeStyle = COLORS.border;
    c.lineWidth = 1;
    c.beginPath();
    c.moveTo(cx0 + padX, baseY + 0.5);
    c.lineTo(cx0 + contentW - padX, baseY + 0.5);
    c.stroke();
    for (var j = 0; j < monthly.length; j++) {
      var grow = easeOutCubic(clamp01((st - (0.6 + j * 0.09)) / 0.5));
      var bh = Math.max(0, (monthly[j].count / maxCount) * usableH * grow);
      var bx = cx0 + padX + slot * j + (slot - barW) / 2;
      if (bh > 0.5) {
        var grad = c.createLinearGradient(0, baseY - bh, 0, baseY);
        grad.addColorStop(0, '#FFD08A');
        grad.addColorStop(1, COLORS.star);
        rr(c, bx, baseY - bh, barW, bh, Math.min(5, barW / 2));
        c.fillStyle = grad;
        c.fill();
      }
      var showLabel = contentW >= 300 || j % 2 === 0 || j === 11;
      if (showLabel) {
        c.textAlign = 'center';
        c.fillStyle = COLORS.muted;
        c.font = '500 ' + (lay.compact ? 8.5 : 10) + 'px ' + FONT;
        c.fillText(monthly[j].label.replace('月', ''), cx0 + padX + slot * j + slot / 2, baseY + 10);
      }
    }
    c.restore();
  }

  // ---------------- 阶段 3：数字乐园 ----------------

  function drawNumbersBg(c, st, t, W, H, scroll, lay) {
    var gy = lay.gy;
    drawSky(c, W, H, '#D6E6FF', '#FFF6EC');
    drawSun(c, W * 0.82, H * 0.14, Math.min(W, H) * 0.05, '#FFE07A', 'rgba(255,224,122,0.42)');
    // 漂浮大数字
    var digitColors = [COLORS.math, COLORS.english, COLORS.chinese, COLORS.games, COLORS.star];
    for (var i = 0; i < 9; i++) {
      var r = makeRand(i + 31);
      var x = mod(W * (0.08 + i * 0.115) - scroll * 0.2, W + 140) - 70;
      var y = H * (0.16 + r() * 0.28) + Math.sin(t * 1.2 + i) * 10;
      c.save();
      c.globalAlpha = 0.16;
      c.fillStyle = digitColors[i % digitColors.length];
      c.font = '800 ' + (36 + (i % 3) * 16) + 'px ' + FONT;
      c.textAlign = 'center';
      c.textBaseline = 'middle';
      c.fillText(String((i % 9) + 1), x, y);
      c.restore();
    }
    drawHills(c, W, gy, 28, 74, 0.8, '#C3D6FF', 0.006, 0.14, scroll);
    drawHills(c, W, gy, 40, 36, 2.3, '#A8C2F5', 0.009, 0.3, scroll);
    // 路边符号牌
    var syms = ['+', '−', '×', '÷'];
    for (var s = 0; s < 4; s++) {
      var sx = mod(W * (0.15 + s * 0.26) - scroll * 0.55, W + 160) - 80;
      var postH = 48;
      c.save();
      c.strokeStyle = '#B98A5A';
      c.lineWidth = 4;
      c.beginPath();
      c.moveTo(sx, gy);
      c.lineTo(sx, gy - postH);
      c.stroke();
      fillCircle(c, sx, gy - postH - 8, 16, s % 2 === 0 ? COLORS.math : COLORS.star);
      c.strokeStyle = COLORS.ink;
      c.lineWidth = 2.5;
      c.beginPath();
      c.arc(sx, gy - postH - 8, 16, 0, TAU);
      c.stroke();
      c.fillStyle = '#FFFFFF';
      c.font = '800 18px ' + FONT;
      c.textAlign = 'center';
      c.textBaseline = 'middle';
      c.fillText(syms[s], sx, gy - postH - 7);
      c.restore();
    }
    drawRoad(c, W, H, gy, '#EFE4D2', '#DCCDB0', 'rgba(255,255,255,0.92)', scroll);
  }

  // ---- Numberblocks 方块小人（参照 rawfile/numberblocks 的配色与方块造型，用 Canvas 2D 绘制）----

  var NB_PALETTE = {
    yellow: { base: '#f5d01e', light: '#ffe566', dark: '#c9a400' },
    green: { base: '#5cbf4a', light: '#86d873', dark: '#3d9530' },
    red: { base: '#e8262b', light: '#ff5252', dark: '#b5161c' },
    twelve: { base: '#d9202e', light: '#ff5a63', dark: '#a4141e' }
  };

  function lerpHex(a, b, t) {
    var A = hexToRgb(a);
    var B = hexToRgb(b);
    var u = clamp01(t);
    var r = Math.round(lerp(A[0], B[0], u));
    var g = Math.round(lerp(A[1], B[1], u));
    var bl = Math.round(lerp(A[2], B[2], u));
    return '#' + (r < 16 ? '0' : '') + r.toString(16) + (g < 16 ? '0' : '') + g.toString(16) +
      (bl < 16 ? '0' : '') + bl.toString(16);
  }

  function lerpPalette(pa, pb, t) {
    return {
      base: lerpHex(pa.base, pb.base, t),
      light: lerpHex(pa.light, pb.light, t),
      dark: lerpHex(pa.dark, pb.dark, t)
    };
  }

  function nbBlock(c, cx, cy, s, pal, alpha, scale) {
    if (alpha <= 0 || scale <= 0) { return; }
    c.save();
    c.globalAlpha *= alpha;
    c.translate(cx, cy);
    c.scale(scale, scale);
    var x = -s / 2;
    var y = -s / 2;
    rr(c, x, y, s, s, s * 0.16);
    var g = c.createLinearGradient(x, y, x + s, y + s);
    g.addColorStop(0, pal.light);
    g.addColorStop(0.55, pal.base);
    g.addColorStop(1, pal.dark);
    c.fillStyle = g;
    c.fill();
    c.strokeStyle = 'rgba(43,38,34,0.82)';
    c.lineWidth = Math.max(1.5, s * 0.06);
    c.stroke();
    // 高光
    c.globalAlpha *= 0.4;
    c.fillStyle = '#FFFFFF';
    rr(c, x + s * 0.15, y + s * 0.12, s * 0.32, s * 0.11, s * 0.055);
    c.fill();
    c.restore();
  }

  function nbFace(c, cx, cy, s, eyeDxFactor, mouthRFactor, alpha) {
    if (alpha <= 0) { return; }
    c.save();
    c.globalAlpha *= alpha;
    var eyeDx = s * eyeDxFactor;
    var eyeR = Math.max(1.8, s * 0.135);
    for (var i = -1; i <= 1; i += 2) {
      fillCircle(c, cx + i * eyeDx, cy - s * 0.05, eyeR, '#FFFFFF');
      c.strokeStyle = 'rgba(43,38,34,0.8)';
      c.lineWidth = Math.max(1, s * 0.035);
      c.beginPath();
      c.arc(cx + i * eyeDx, cy - s * 0.05, eyeR, 0, TAU);
      c.stroke();
      fillCircle(c, cx + i * eyeDx + s * 0.02, cy - s * 0.04, eyeR * 0.55, COLORS.ink);
      fillCircle(c, cx + i * eyeDx + s * 0.05, cy - s * 0.08, eyeR * 0.2, '#FFFFFF');
    }
    c.strokeStyle = COLORS.ink;
    c.lineWidth = Math.max(1.8, s * 0.07);
    c.lineCap = 'round';
    c.beginPath();
    c.arc(cx, cy + s * 0.1, s * mouthRFactor, 0.15 * Math.PI, 0.85 * Math.PI);
    c.stroke();
    c.restore();
  }

  function drawEquationDemo(c, x, y, w, h, st, t) {
    drawPanel(c, x, y, w, h, 20);
    var cycle = 3.1;
    var idx = Math.floor(st / cycle) % 4;
    var p = (st % cycle) / cycle;
    var pad = 14;
    var side = w > h * 1.5;
    var vx, vy, vw, vh, eqCx, eqCy;
    if (side) {
      vx = x + pad;
      vy = y + pad;
      vw = w * 0.48 - pad;
      vh = h - pad * 2;
      eqCx = x + w * 0.74;
      eqCy = y + h / 2;
    } else {
      vx = x + pad;
      vy = y + 8;
      vw = w - pad * 2;
      vh = h * 0.58;
      eqCx = x + w / 2;
      eqCy = y + h * 0.8;
    }
    var vcx = vx + vw / 2;
    var vcy = vy + vh / 2;

    c.save();
    rr(c, x + 1, y + 1, w - 2, h - 2, 19);
    c.clip();

    if (idx === 0) {
      // Numberblocks 3 + 4 = 7：3 号（黄竖排）+ 4 号（绿 2×2）滑入合并成 7
      var s0 = Math.max(10, Math.min(vw * 0.62 / 3, vh * 0.8 / 3, 28));
      var move0 = easeOutCubic(clamp01(p / 0.42));
      var x0 = vcx - 1.5 * s0;
      var y0 = vcy - 1.5 * s0;
      var offY = -vw * 0.3 * (1 - move0);
      var offG = vw * 0.29 * (1 - move0);
      for (var r0 = 0; r0 < 3; r0++) {
        nbBlock(c, x0 + 0.5 * s0 + offY, y0 + (0.5 + r0) * s0, s0, NB_PALETTE.yellow, 1, 1);
      }
      for (var cg0 = 0; cg0 < 2; cg0++) {
        for (var rg0 = 0; rg0 < 2; rg0++) {
          nbBlock(c, x0 + (1.5 + cg0) * s0 + offG, y0 + (1.5 + rg0) * s0, s0, NB_PALETTE.green, 1, 1);
        }
      }
      var apartA = clamp01(1 - move0 * 1.5);
      if (apartA > 0) {
        nbFace(c, x0 + 0.5 * s0 + offY, y0 + 0.5 * s0, s0, 0.27, 0.22, apartA);
        nbFace(c, x0 + 2 * s0 + offG, y0 + 2 * s0, s0, 0.52, 0.28, apartA);
      }
      var mergedA = clamp01((move0 - 0.86) / 0.14);
      nbFace(c, vcx - 0.3 * s0, vcy - 0.02 * s0, s0, 0.56, 0.3, mergedA);
    } else if (idx === 1) {
      // Numberblocks 7 − 3 = 4：7 号里 3 个黄块飞走，剩下绿色 4 号移到中间
      var s1 = Math.max(10, Math.min(vw * 0.62 / 3, vh * 0.8 / 3, 28));
      var x0s = vcx - 1.5 * s1;
      var y0s = vcy - 1.5 * s1;
      var fly = easeOutCubic(clamp01((p - 0.18) / 0.34));
      var recenter = easeInOutCubic(clamp01((p - 0.46) / 0.3));
      for (var r1 = 0; r1 < 3; r1++) {
        nbBlock(c, x0s + 0.5 * s1 - fly * vw * 0.12, y0s + (0.5 + r1) * s1 - fly * vh * 0.55,
          s1, NB_PALETTE.yellow, 1 - fly, 1 - fly * 0.3);
      }
      for (var cg1 = 0; cg1 < 2; cg1++) {
        for (var rg1 = 0; rg1 < 2; rg1++) {
          var bx1 = x0s + (1.5 + cg1) * s1;
          var by1 = y0s + (1.5 + rg1) * s1;
          var tx1 = vcx + (cg1 - 0.5) * s1;
          var ty1 = vcy + (rg1 - 0.5) * s1;
          nbBlock(c, lerp(bx1, tx1, recenter), lerp(by1, ty1, recenter), s1, NB_PALETTE.green, 1, 1);
        }
      }
      nbFace(c, vcx - 0.3 * s1, vcy - 0.02 * s1, s1, 0.56, 0.3, clamp01(1 - fly * 2.2));
      nbFace(c, vcx, vcy, s1, 0.52, 0.28, clamp01((recenter - 0.5) / 0.5));
    } else if (idx === 2) {
      // Numberblocks 3 × 4 = 12：一行一行搭出 12 号（4 宽 × 3 高，红色）
      var s2 = Math.max(9, Math.min(vw * 0.8 / 4, vh * 0.8 / 3, 28));
      var x02 = vcx - 2 * s2;
      var y02 = vcy - 1.5 * s2;
      for (var r2 = 0; r2 < 3; r2++) {
        for (var cc2 = 0; cc2 < 4; cc2++) {
          var order2 = (2 - r2) * 4 + cc2;
          var pop2 = easeOutBack(clamp01((p - 0.03 - order2 * 0.028) / 0.22));
          if (pop2 <= 0) { continue; }
          nbBlock(c, x02 + (0.5 + cc2) * s2, y02 + (0.5 + r2) * s2, s2, NB_PALETTE.twelve, 1, pop2);
        }
      }
      nbFace(c, vcx, vcy, s2, 0.66, 0.34, clamp01((p - 0.5) / 0.15));
    } else {
      // Numberblocks 12 ÷ 3 = 4：12 号拆成 3 个 4 号（每行 4 块聚成一个 2×2，红色渐变绿色）
      var s3 = Math.max(8, Math.min(vw * 0.84 / 7.4, vh * 0.8 / 3, 24));
      var move3 = easeInOutCubic(clamp01((p - 0.24) / 0.4));
      var startX3 = vcx - 2 * s3;
      var startY3 = vcy - 1.5 * s3;
      var pal3 = lerpPalette(NB_PALETTE.twelve, NB_PALETTE.green, move3);
      var gSpacing = 2 * s3 * 1.32;
      for (var r3 = 0; r3 < 3; r3++) {
        for (var cc3 = 0; cc3 < 4; cc3++) {
          var gcx3 = vcx + (r3 - 1) * gSpacing;
          var innerCol = cc3 % 2;
          var innerRow = Math.floor(cc3 / 2);
          var sx3 = startX3 + (0.5 + cc3) * s3;
          var sy3 = startY3 + (0.5 + r3) * s3;
          var tx3 = gcx3 + (innerCol - 0.5) * s3;
          var ty3 = vcy + (innerRow - 0.5) * s3;
          nbBlock(c, lerp(sx3, tx3, move3), lerp(sy3, ty3, move3), s3, pal3, 1, 1);
        }
      }
      nbFace(c, vcx, vcy, s3, 0.66, 0.34, clamp01(1 - move3 * 2.2));
      var faceIn3 = clamp01((move3 - 0.78) / 0.22);
      for (var fg = 0; fg < 3; fg++) {
        nbFace(c, vcx + (fg - 1) * gSpacing, vcy, s3, 0.52, 0.28, faceIn3);
      }
    }
    c.restore();

    var eqText = ['3 + 4 = 7', '7 − 3 = 4', '3 × 4 = 12', '12 ÷ 3 = 4'][idx];
    var eqA = clamp01((p - 0.42) / 0.18);
    if (eqA > 0) {
      c.save();
      c.globalAlpha = eqA;
      c.fillStyle = COLORS.fg;
      c.textAlign = 'center';
      c.textBaseline = 'middle';
      c.font = '800 ' + Math.max(16, Math.min(side ? 28 : 24, h * 0.26)) + 'px ' + FONT;
      c.fillText(eqText, eqCx, eqCy, side ? w * 0.48 : w - 40);
      c.restore();
    }
  }

  function drawNumbersOverlay(c, st, t, W, H, lay, alpha) {
    var payload = state.payload;
    var a = alpha === undefined ? 1 : alpha;
    drawTitle(c, '数学小达人', W, lay.titleY, false, lay.compact, a);
    var add = findMathSkill(payload, 'add');
    var sub = findMathSkill(payload, 'sub');
    var mathProg = findSubjectProgress(payload, 'math');
    var badgeOffset = lay.compact ? 18 : 28;
    if (!lay.compact) {
      c.save();
      c.globalAlpha = a;
      c.textAlign = 'center';
      c.textBaseline = 'middle';
      c.fillStyle = COLORS.muted;
      c.font = '600 11px ' + FONT;
      c.fillText(trendCopy(mathProg), W / 2, lay.titleY + 22, W - 32);
      c.restore();
      badgeOffset = 40;
    }
    var gap = 10;
    var badgeW = Math.min((W - 32 - gap) / 2, 225);
    var badgeH = lay.compact ? 58 : 82;
    var rowW = badgeW * 2 + gap;
    var badgeY = lay.titleY + badgeOffset;
    var badgeX = (W - rowW) / 2;
    drawSkillBadge(c, badgeX, badgeY, badgeW, badgeH, add, t, clamp01((st - 0.15) / 0.45));
    drawSkillBadge(c, badgeX + badgeW + gap, badgeY, badgeW, badgeH, sub, t, clamp01((st - 0.3) / 0.45));

    var panelTop = badgeY + badgeH + 10;
    var panelBottom = lay.gy - lay.riderH - 12;
    var panelH = Math.max(lay.compact ? 92 : 150, Math.min(lay.compact ? 130 : 210, panelBottom - panelTop));
    panelH = Math.min(panelH, Math.max(80, panelBottom - panelTop));
    var panelW = Math.min(W - 36, 400);
    var panelX = (W - panelW) / 2;
    var py = panelTop + Math.max(0, (panelBottom - panelTop - panelH) / 2);
    c.save();
    c.globalAlpha = a;
    c.translate(0, (1 - easeOutCubic(clamp01((st - 0.35) / 0.45))) * 14);
    drawEquationDemo(c, panelX, py, panelW, panelH, Math.max(0, st - 0.5), t);
    c.restore();
  }

  // ---------------- 阶段 4：时钟小镇 ----------------

  function drawBigClock(c, cx, cy, R, st, t) {
    var minutes = mod(st * 10, 60);
    var hour = 3 + minutes / 60;
    c.save();
    // 光晕
    var glow = c.createRadialGradient(cx, cy, R * 0.5, cx, cy, R * 1.9);
    glow.addColorStop(0, 'rgba(255,214,138,0.35)');
    glow.addColorStop(1, 'rgba(255,214,138,0)');
    c.fillStyle = glow;
    c.beginPath();
    c.arc(cx, cy, R * 1.9, 0, TAU);
    c.fill();
    // 表盘
    fillCircle(c, cx, cy, R, '#FFF6E2');
    c.strokeStyle = COLORS.ink;
    c.lineWidth = Math.max(3, R * 0.055);
    c.beginPath();
    c.arc(cx, cy, R, 0, TAU);
    c.stroke();
    fillCircle(c, cx, cy, R * 0.9, '#FFFDF8');
    // 刻度
    for (var i = 0; i < 12; i++) {
      var a = (TAU * i) / 12 - Math.PI / 2;
      var major = i % 3 === 0;
      var r0 = R * (major ? 0.76 : 0.82);
      var r1 = R * 0.9;
      c.strokeStyle = major ? COLORS.ink : COLORS.muted;
      c.lineWidth = major ? Math.max(2, R * 0.05) : Math.max(1.2, R * 0.028);
      c.beginPath();
      c.moveTo(cx + Math.cos(a) * r0, cy + Math.sin(a) * r0);
      c.lineTo(cx + Math.cos(a) * r1, cy + Math.sin(a) * r1);
      c.stroke();
    }
    // 指针
    var mAng = (minutes / 60) * TAU - Math.PI / 2;
    var hAng = ((hour % 12) / 12) * TAU - Math.PI / 2;
    c.lineCap = 'round';
    c.strokeStyle = COLORS.ink;
    c.lineWidth = Math.max(3, R * 0.1);
    c.beginPath();
    c.moveTo(cx, cy);
    c.lineTo(cx + Math.cos(hAng) * R * 0.44, cy + Math.sin(hAng) * R * 0.44);
    c.stroke();
    c.strokeStyle = COLORS.star;
    c.lineWidth = Math.max(2, R * 0.065);
    c.beginPath();
    c.moveTo(cx, cy);
    c.lineTo(cx + Math.cos(mAng) * R * 0.72, cy + Math.sin(mAng) * R * 0.72);
    c.stroke();
    fillCircle(c, cx, cy, Math.max(2.5, R * 0.075), COLORS.ink);
    c.restore();
    return '3:' + pad2(Math.floor(minutes));
  }

  function drawTinyHouses(c, W, gy, scroll, baseH) {
    var colors = ['#4A3F73', '#3F3768', '#55467D'];
    var span = 210;
    var start = -mod(scroll * 0.45, span);
    for (var x = start - span; x < W + span; x += span) {
      var idx = Math.round((x - start) / span);
      var seed = makeRand(idx * 97 + 13);
      var h = baseH * (0.55 + seed() * 0.45);
      var bw = 46 + seed() * 20;
      c.fillStyle = colors[mod(idx, colors.length)];
      c.fillRect(x, gy - h, bw, h);
      c.beginPath();
      c.moveTo(x - 6, gy - h);
      c.lineTo(x + bw / 2, gy - h - 26);
      c.lineTo(x + bw + 6, gy - h);
      c.closePath();
      c.fill();
      // 亮灯窗户
      c.fillStyle = 'rgba(255,214,138,0.9)';
      c.fillRect(x + bw * 0.25, gy - h + 16, 10, 12);
      if (h > baseH * 0.7) { c.fillRect(x + bw * 0.62, gy - h + 16, 10, 12); }
      c.fillStyle = 'rgba(255,214,138,0.55)';
      c.fillRect(x + bw * 0.42, gy - h * 0.45, 10, 14);
    }
  }

  function drawClockBg(c, st, t, W, H, scroll, lay) {
    var gy = lay.gy;
    drawSky(c, W, H, '#1E2048', '#6B4470');
    // 地平线暖光
    var warm = c.createLinearGradient(0, gy - 150, 0, gy);
    warm.addColorStop(0, 'rgba(243,154,91,0)');
    warm.addColorStop(1, 'rgba(243,154,91,0.55)');
    c.fillStyle = warm;
    c.fillRect(0, gy - 150, W, 150 + (H - gy));
    drawStars(c, W, H, 0.9, t);
    drawMoon(c, W * 0.82, H * 0.15, Math.min(W, H) * 0.055);
    drawHills(c, W, gy, 34, 76, 1.4, '#3B3260', 0.006, 0.14, scroll);
    drawHills(c, W, gy, 46, 34, 2.8, '#2E274D', 0.009, 0.3, scroll);
    drawTinyHouses(c, W, gy, scroll, Math.min(96, H * 0.14));
    drawRoad(c, W, H, gy, '#2B2540', '#463A63', 'rgba(255,208,138,0.75)', scroll);
  }

  function drawClockOverlay(c, st, t, W, H, lay, alpha) {
    var skill = findMathSkill(state.payload, 'clock');
    var a = alpha === undefined ? 1 : alpha;
    drawTitle(c, '时钟小镇', W, lay.titleY, true, lay.compact, a);
    var cy = lay.titleY + (lay.compact ? 54 : 106);
    var R = lay.compact ? 44 : Math.max(52, Math.min(W * 0.2, H * 0.12, 82));
    c.save();
    c.globalAlpha = a;
    var pop = easeOutBack(clamp01((st - 0.1) / 0.55));
    c.translate(W / 2, cy);
    c.scale(pop, pop);
    c.translate(-W / 2, -cy);
    var timeText = drawBigClock(c, W / 2, cy, R, st, t);
    // 数字时间
    c.textAlign = 'center';
    c.textBaseline = 'middle';
    c.fillStyle = '#FFF8EF';
    c.font = '700 ' + (lay.compact ? 14 : 18) + 'px ' + FONT;
    c.fillText(timeText, W / 2, cy + R + (lay.compact ? 14 : 20));
    c.restore();

    var badgeW = Math.min(W - 40, 320);
    var badgeH = lay.compact ? 56 : 72;
    var badgeY = cy + R + (lay.compact ? 26 : 34);
    c.save();
    c.globalAlpha = a;
    drawSkillBadge(c, (W - badgeW) / 2, badgeY, badgeW, badgeH, skill, t, clamp01((st - 0.4) / 0.45));
    c.restore();

    // 太阳月亮弧线提示（避开右上角关闭/静音按钮）
    c.save();
    c.globalAlpha = a * 0.75;
    var arcCx = 44;
    var arcCy = lay.compact ? 30 : 62;
    var arcR = lay.compact ? 20 : 26;
    c.strokeStyle = 'rgba(255,248,239,0.35)';
    c.lineWidth = 2;
    c.beginPath();
    c.arc(arcCx, arcCy, arcR, Math.PI, TAU);
    c.stroke();
    var dayPhase = mod(st * 0.12, 1);
    var ang = Math.PI + dayPhase * Math.PI;
    fillCircle(c, arcCx + Math.cos(ang) * arcR, arcCy + Math.sin(ang) * arcR, 4, '#FFD36B');
    c.restore();
  }

  // ---------------- 阶段 5：形状花园 ----------------

  function shapeSpecs() {
    return [
      { name: '圆形', type: 'circle', sides: 0, corners: 0, color: COLORS.math },
      { name: '三角形', type: 'triangle', sides: 3, corners: 3, color: COLORS.english },
      { name: '正方形', type: 'square', sides: 4, corners: 4, color: COLORS.chinese },
      { name: '长方形', type: 'rect', sides: 4, corners: 4, color: COLORS.star },
      { name: '五边形', type: 'pentagon', sides: 5, corners: 5, color: COLORS.games },
      { name: '六边形', type: 'hexagon', sides: 6, corners: 6, color: COLORS.math }
    ];
  }

  function drawShapePath(c, type, cx, cy, r) {
    c.beginPath();
    if (type === 'circle') {
      c.arc(cx, cy, r, 0, TAU);
      return;
    }
    if (type === 'rect') {
      c.rect(cx - r * 1.25, cy - r * 0.8, r * 2.5, r * 1.6);
      return;
    }
    var sides = type === 'triangle' ? 3 : (type === 'square' ? 4 : (type === 'pentagon' ? 5 : 6));
    for (var i = 0; i < sides; i++) {
      var a = -Math.PI / 2 + (TAU * i) / sides;
      var px = cx + Math.cos(a) * r;
      var py = cy + Math.sin(a) * r;
      if (i === 0) { c.moveTo(px, py); } else { c.lineTo(px, py); }
    }
    c.closePath();
  }

  function drawShapeWithFace(c, spec, cx, cy, r) {
    c.save();
    drawShapePath(c, spec.type, cx, cy, r);
    c.fillStyle = spec.color;
    c.fill();
    c.strokeStyle = COLORS.ink;
    c.lineWidth = Math.max(3, r * 0.07);
    c.lineJoin = 'round';
    c.stroke();
    // 眼睛
    var eyeR = Math.max(1.8, r * 0.085);
    fillCircle(c, cx - r * 0.28, cy - r * 0.08, eyeR, '#FFFFFF');
    fillCircle(c, cx + r * 0.28, cy - r * 0.08, eyeR, '#FFFFFF');
    fillCircle(c, cx - r * 0.26, cy - r * 0.06, eyeR * 0.55, COLORS.ink);
    fillCircle(c, cx + r * 0.30, cy - r * 0.06, eyeR * 0.55, COLORS.ink);
    // 微笑
    c.strokeStyle = COLORS.ink;
    c.lineWidth = Math.max(1.6, r * 0.055);
    c.lineCap = 'round';
    c.beginPath();
    c.arc(cx, cy + r * 0.12, r * 0.24, 0.15 * Math.PI, 0.85 * Math.PI);
    c.stroke();
    c.restore();
  }

  function drawShapeHouses(c, W, gy, scroll) {
    var span = 270;
    var start = -mod(scroll * 0.5, span);
    for (var x = start - span; x < W + span; x += span) {
      var idx = Math.round((x - start) / span);
      var variant = mod(idx, 3);
      var bx = x;
      if (variant === 0) {
        // 三角屋顶 + 方形房子
        c.fillStyle = '#FFE3C2';
        c.strokeStyle = COLORS.ink;
        c.lineWidth = 3;
        c.fillRect(bx, gy - 62, 74, 62);
        c.strokeRect(bx, gy - 62, 74, 62);
        c.beginPath();
        c.moveTo(bx - 8, gy - 62);
        c.lineTo(bx + 37, gy - 100);
        c.lineTo(bx + 82, gy - 62);
        c.closePath();
        c.fillStyle = COLORS.chinese;
        c.fill();
        c.stroke();
        c.fillStyle = '#FFD36B';
        c.fillRect(bx + 14, gy - 44, 18, 18);
        c.strokeRect(bx + 14, gy - 44, 18, 18);
        c.fillStyle = '#7C5A3C';
        c.fillRect(bx + 46, gy - 32, 16, 32);
      } else if (variant === 1) {
        // 圆形树冠
        c.fillStyle = '#9A6B43';
        c.fillRect(bx + 30, gy - 52, 12, 52);
        c.fillStyle = COLORS.english;
        c.strokeStyle = COLORS.ink;
        c.lineWidth = 3;
        c.beginPath();
        c.arc(bx + 36, gy - 72, 34, 0, TAU);
        c.fill();
        c.stroke();
        c.fillStyle = '#FFFDF8';
        c.beginPath();
        c.arc(bx + 24, gy - 82, 7, 0, TAU);
        c.fill();
      } else {
        // 五边形花 / 房子
        c.save();
        c.translate(bx + 36, gy - 46);
        drawShapePath(c, 'pentagon', 0, 0, 40);
        c.fillStyle = '#FFF1C9';
        c.fill();
        c.strokeStyle = COLORS.ink;
        c.lineWidth = 3;
        c.stroke();
        fillCircle(c, 0, 0, 10, COLORS.star);
        c.restore();
      }
    }
  }

  function drawShapesBg(c, st, t, W, H, scroll, lay) {
    var gy = lay.gy;
    drawSky(c, W, H, '#DFF7E7', '#FFFAEA');
    drawSun(c, W * 0.16, H * 0.15, Math.min(W, H) * 0.06, '#FFE07A', 'rgba(255,224,122,0.45)');
    // 太阳光芒
    c.save();
    c.strokeStyle = 'rgba(255,224,122,0.7)';
    c.lineWidth = 3;
    c.lineCap = 'round';
    for (var s = 0; s < 8; s++) {
      var a = (TAU * s) / 8 + t * 0.2;
      var sx = W * 0.16;
      var sy = H * 0.15;
      var sr = Math.min(W, H) * 0.06 + 8;
      c.beginPath();
      c.moveTo(sx + Math.cos(a) * sr, sy + Math.sin(a) * sr);
      c.lineTo(sx + Math.cos(a) * (sr + 10), sy + Math.sin(a) * (sr + 10));
      c.stroke();
    }
    c.restore();
    for (var i = 0; i < 3; i++) {
      var cx = mod(W * (0.3 + i * 0.28) - scroll * 0.06, W + 140) - 70;
      drawCloud(c, cx, H * (0.13 + (i % 2) * 0.06), 0.8 + (i % 2) * 0.3, '#FFFFFF', 0.85);
    }
    drawHills(c, W, gy, 30, 78, 0.6, '#B9EBC4', 0.0055, 0.14, scroll);
    drawHills(c, W, gy, 42, 36, 2.4, '#8DDBA4', 0.009, 0.3, scroll);
    drawShapeHouses(c, W, gy, scroll);
    drawGrassTufts(c, W, gy, scroll, 'rgba(53,169,138,0.5)');
    drawRoad(c, W, H, gy, '#F3E6C8', '#E2D0A8', 'rgba(255,255,255,0.9)', scroll);
  }

  function drawShapesOverlay(c, st, t, W, H, lay, alpha) {
    var skill = findMathSkill(state.payload, 'shape');
    var a = alpha === undefined ? 1 : alpha;
    drawTitle(c, '形状花园', W, lay.titleY, false, lay.compact, a);
    var specs = shapeSpecs();
    var period = 1.7;
    var idx = Math.floor(st / period) % specs.length;
    var local = (st % period) / period;
    var spec = specs[idx];
    var R = lay.compact ? 34 : Math.max(42, Math.min(W * 0.17, H * 0.085, 68));
    var cy = lay.titleY + (lay.compact ? 26 : 36) + R;
    var pop = easeOutBack(clamp01(local / 0.32));
    c.save();
    c.globalAlpha = a;
    c.save();
    c.translate(W / 2, cy);
    c.scale(pop, pop);
    drawShapeWithFace(c, spec, 0, 0, R);
    c.restore();

    // 说明文字
    var label;
    var levelForDetail = skill.trackLevel > 0 ? skill.trackLevel : skill.level;
    if (levelForDetail >= 4) {
      label = spec.name + ' · ' + spec.sides + ' 条边 · ' + spec.corners + ' 个角';
    } else if (levelForDetail >= 2) {
      label = spec.name + ' · ' + spec.sides + ' 条边';
    } else {
      label = spec.name;
    }
    c.textAlign = 'center';
    c.textBaseline = 'middle';
    c.fillStyle = COLORS.fg;
    c.font = '700 ' + (lay.compact ? 14 : 17) + 'px ' + FONT;
    c.fillText(label, W / 2, cy + R + (lay.compact ? 18 : 26));
    c.restore();

    var badgeW = Math.min(W - 40, 320);
    var badgeH = lay.compact ? 56 : 72;
    var badgeY = cy + R + (lay.compact ? 34 : 46);
    c.save();
    c.globalAlpha = a;
    drawSkillBadge(c, (W - badgeW) / 2, badgeY, badgeW, badgeH, skill, t, clamp01((st - 0.35) / 0.45));
    c.restore();
  }

  // ---------------- 阶段 6：出行 ----------------

  function drawCitySkyline(c, W, gy, scroll, baseH) {
    var span = 170;
    var start = -mod(scroll * 0.18, span);
    for (var x = start - span; x < W + span; x += span) {
      var idx = Math.round((x - start) / span);
      var r = makeRand(idx * 53 + 9);
      var h = baseH * (0.45 + r() * 0.55);
      var bw = 52 + r() * 34;
      c.fillStyle = 'rgba(167,201,232,0.75)';
      c.fillRect(x, gy - h, bw, h);
      c.fillStyle = 'rgba(255,255,255,0.5)';
      for (var wy = gy - h + 12; wy < gy - 10; wy += 18) {
        for (var wx = x + 8; wx < x + bw - 8; wx += 14) {
          c.fillRect(wx, wy, 6, 8);
        }
      }
    }
  }

  function drawTrain(c, x, y, carW, cars) {
    c.save();
    for (var i = 0; i < cars; i++) {
      var cx = x - i * (carW + 6);
      var isHead = i === 0;
      rr(c, cx, y - 38, carW, 38, isHead ? 12 : 6);
      c.fillStyle = isHead ? COLORS.math : '#5C9BE8';
      c.fill();
      c.strokeStyle = COLORS.ink;
      c.lineWidth = 2.5;
      c.stroke();
      // 车窗
      c.fillStyle = '#FFF8E7';
      for (var w = 0; w < 4; w++) {
        rr(c, cx + 8 + w * (carW - 16) / 4, y - 31, (carW - 16) / 4 - 4, 14, 3);
        c.fill();
      }
      c.fillStyle = '#FFD36B';
      rr(c, cx + 4, y - 9, carW - 8, 4, 2);
      c.fill();
    }
    c.restore();
  }

  function drawTravelBg(c, st, t, W, H, scroll, lay) {
    var gy = lay.gy;
    drawSky(c, W, H, '#C7E8FF', '#FFF3DC');
    drawSun(c, W * 0.8, H * 0.15, Math.min(W, H) * 0.055, '#FFE07A', 'rgba(255,224,122,0.45)');
    for (var i = 0; i < 3; i++) {
      var cx = mod(W * (0.2 + i * 0.28) - scroll * 0.05, W + 140) - 70;
      drawCloud(c, cx, H * (0.12 + (i % 2) * 0.06), 0.85 + (i % 2) * 0.3, '#FFFFFF', 0.85);
    }
    drawBirds(c, t, W, H, 'rgba(43,38,34,0.4)');
    // 天际线
    drawCitySkyline(c, W, gy, scroll, Math.min(120, H * 0.17));
    drawHills(c, W, gy, 26, 64, 1.1, '#BFE3C8', 0.0055, 0.16, scroll);
    drawHills(c, W, gy, 38, 30, 2.5, '#9BD4AC', 0.009, 0.3, scroll);

    // 高架轨道 + 驶过的小火车
    var trackY = gy - Math.max(90, lay.riderH * 0.92);
    c.save();
    c.strokeStyle = 'rgba(116,110,100,0.55)';
    c.lineWidth = 4;
    var pilOff = mod(scroll * 0.75, 190);
    for (var px2 = -190 - pilOff; px2 < W + 190; px2 += 190) {
      c.beginPath();
      c.moveTo(px2, trackY);
      c.lineTo(px2, gy);
      c.stroke();
    }
    c.beginPath();
    c.moveTo(0, trackY);
    c.lineTo(W, trackY);
    c.stroke();
    c.restore();
    var pass = mod(st * 0.13, 1);
    var trainX = W + 90 - pass * (W + 420);
    drawTrain(c, trainX, trackY, 86, 3);

    // 路边城市路牌
    var cities = state.payload.extras.cities;
    if (cities.length > 0) {
      var span = 250;
      var signStart = -mod(scroll * 0.88, span);
      for (var sx = signStart - span; sx < W + span; sx += span) {
        var idx = Math.round((sx - signStart) / span);
        var city = cities[mod(idx, cities.length)];
        drawSignpost(c, sx + 60, gy, 58, city, idx % 2 === 0 ? COLORS.chinese : COLORS.math, '');
      }
    }
    drawGrassTufts(c, W, gy, scroll, 'rgba(53,169,138,0.45)');
    drawRoad(c, W, H, gy, '#E3E6EA', '#C9CFD6', 'rgba(255,255,255,0.95)', scroll);
  }

  // ---------------- 城市明信片插画 ----------------

  function cityFeature(city) {
    var name = typeof city === 'string' ? city.trim() : '';
    if (name.indexOf('杭州') >= 0) {
      return { key: 'hangzhou', tag: '西湖 · 雷峰塔 · 三潭印月' };
    }
    if (name.indexOf('宁波') >= 0) {
      return { key: 'ningbo', tag: '天一阁 · 跨海大桥 · 港口' };
    }
    if (name.indexOf('启东') >= 0) {
      return { key: 'qidong', tag: '圆陀角日出 · 吕四渔港 · 风车' };
    }
    return { key: '', tag: '去过的新城市' };
  }

  function drawPagoda(c, cx, baseY, s, bodyColor, roofColor) {
    c.save();
    var tiers = 5;
    var floorH = s / 5.6;
    for (var i = 0; i < tiers; i++) {
      var by = baseY - i * floorH;
      var bw = s * (0.44 - i * 0.055);
      if (bw < s * 0.12) { bw = s * 0.12; }
      c.fillStyle = bodyColor;
      c.fillRect(cx - bw * 0.3, by - floorH * 0.6, bw * 0.6, floorH * 0.6);
      c.fillStyle = roofColor;
      c.beginPath();
      c.moveTo(cx - bw * 0.5, by - floorH * 0.56);
      c.quadraticCurveTo(cx - bw * 0.3, by - floorH * 0.78, cx, by - floorH * 0.86);
      c.quadraticCurveTo(cx + bw * 0.3, by - floorH * 0.78, cx + bw * 0.5, by - floorH * 0.56);
      c.quadraticCurveTo(cx, by - floorH * 0.68, cx - bw * 0.5, by - floorH * 0.56);
      c.closePath();
      c.fill();
    }
    var topY = baseY - tiers * floorH + floorH * 0.14;
    c.strokeStyle = roofColor;
    c.lineWidth = Math.max(1.6, s * 0.035);
    c.lineCap = 'round';
    c.beginPath();
    c.moveTo(cx, topY);
    c.lineTo(cx, topY - floorH * 0.7);
    c.stroke();
    fillCircle(c, cx, topY - floorH * 0.75, Math.max(1.6, s * 0.028), '#F5B301');
    c.restore();
  }

  function drawHangzhouScene(c, x, y, w, h, t) {
    var g = c.createLinearGradient(0, y, 0, y + h);
    g.addColorStop(0, '#CFE9FF');
    g.addColorStop(0.55, '#FFF6E8');
    g.addColorStop(1, '#BFE4EA');
    c.fillStyle = g;
    c.fillRect(x, y, w, h);
    drawSun(c, x + w * 0.84, y + h * 0.18, h * 0.07, '#FFE08A', 'rgba(255,224,138,0.5)');
    drawCloud(c, x + w * 0.16 + Math.sin(t * 0.3) * 6, y + h * 0.16, h * 0.0026, '#FFFFFF', 0.9);
    drawCloud(c, x + w * 0.5 + Math.sin(t * 0.25 + 1) * 6, y + h * 0.11, h * 0.0020, '#FFFFFF', 0.8);
    // 远山
    c.fillStyle = '#A9CFD6';
    c.beginPath();
    c.moveTo(x, y + h * 0.58);
    c.quadraticCurveTo(x + w * 0.2, y + h * 0.42, x + w * 0.42, y + h * 0.56);
    c.quadraticCurveTo(x + w * 0.68, y + h * 0.44, x + w, y + h * 0.58);
    c.lineTo(x + w, y + h * 0.66);
    c.lineTo(x, y + h * 0.66);
    c.closePath();
    c.fill();
    // 雷峰塔
    drawPagoda(c, x + w * 0.74, y + h * 0.55, h * 0.36, '#C98B5A', '#7A4B3A');
    // 湖面
    var lakeY = y + h * 0.62;
    var lg = c.createLinearGradient(0, lakeY, 0, y + h);
    lg.addColorStop(0, '#BFE8F0');
    lg.addColorStop(1, '#7FC6D8');
    c.fillStyle = lg;
    c.fillRect(x, lakeY, w, y + h - lakeY);
    // 塔倒影
    c.save();
    c.globalAlpha = 0.22;
    c.fillStyle = '#7A4B3A';
    for (var ri = 0; ri < 4; ri++) {
      rr(c, x + w * 0.71 + Math.sin(t * 1.6 + ri) * 3, lakeY + 6 + ri * 7, w * 0.06, 4, 2);
      c.fill();
    }
    c.restore();
    // 水波
    c.save();
    c.strokeStyle = 'rgba(255,255,255,0.65)';
    c.lineWidth = 1.6;
    for (var wi = 0; wi < 5; wi++) {
      var wy = lakeY + 8 + wi * (h * 0.075);
      c.beginPath();
      for (var px = x + 8; px < x + w - 8; px += 8) {
        var py = wy + Math.sin(px * 0.06 + t * 1.5 + wi * 1.3) * 2;
        if (px === x + 8) { c.moveTo(px, py); } else { c.lineTo(px, py); }
      }
      c.stroke();
    }
    c.restore();
    // 断桥
    var bridgeCx = x + w * 0.2;
    var bridgeY = lakeY + 2;
    c.fillStyle = '#E8D7BC';
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 2;
    c.beginPath();
    c.moveTo(bridgeCx - w * 0.14, bridgeY);
    c.quadraticCurveTo(bridgeCx, bridgeY - h * 0.075, bridgeCx + w * 0.14, bridgeY);
    c.lineTo(bridgeCx + w * 0.14, bridgeY + 4);
    c.lineTo(bridgeCx - w * 0.14, bridgeY + 4);
    c.closePath();
    c.fill();
    c.stroke();
    // 三潭印月
    for (var li = 0; li < 3; li++) {
      var lx = x + w * (0.42 + li * 0.09);
      var ly = lakeY + h * (0.13 + (li % 2) * 0.05) + Math.sin(t * 1.8 + li) * 1.5;
      c.fillStyle = '#D8C9AE';
      c.strokeStyle = 'rgba(43,38,34,0.55)';
      c.lineWidth = 1.5;
      c.beginPath();
      c.moveTo(lx - 4, ly);
      c.lineTo(lx - 3, ly - 9);
      c.lineTo(lx + 3, ly - 9);
      c.lineTo(lx + 4, ly);
      c.closePath();
      c.fill();
      c.stroke();
      fillCircle(c, lx, ly - 12, 3.5, '#F5E3B8');
    }
    // 小船
    var boatX = x + w * (0.56 + Math.sin(t * 0.45) * 0.05);
    var boatY = lakeY + h * 0.3 + Math.sin(t * 1.4) * 1.5;
    c.fillStyle = '#8B5E3C';
    c.beginPath();
    c.moveTo(boatX - 16, boatY);
    c.quadraticCurveTo(boatX, boatY + 8, boatX + 16, boatY);
    c.lineTo(boatX + 11, boatY - 4);
    c.lineTo(boatX - 11, boatY - 4);
    c.closePath();
    c.fill();
    c.fillStyle = '#F1D8A8';
    rr(c, boatX - 8, boatY - 12, 16, 9, 3);
    c.fill();
    // 荷叶
    var padColors = ['#4FA86A', '#3E9258'];
    for (var pi = 0; pi < 3; pi++) {
      var px2 = x + w * (0.7 + pi * 0.09);
      var py2 = y + h * (0.86 - (pi % 2) * 0.07);
      c.fillStyle = padColors[pi % 2];
      c.beginPath();
      c.ellipse(px2, py2, w * 0.058, h * 0.045, 0, 0, TAU);
      c.fill();
    }
    // 荷花
    var fx = x + w * 0.77;
    var fy = y + h * 0.76;
    c.fillStyle = '#F58BA5';
    for (var pet = 0; pet < 5; pet++) {
      var pa = -Math.PI / 2 + (pet - 2) * 0.45;
      c.beginPath();
      c.ellipse(fx + Math.cos(pa) * 6, fy + Math.sin(pa) * 6, 4, 8, pa + Math.PI / 2, 0, TAU);
      c.fill();
    }
    fillCircle(c, fx, fy, 3.5, '#FFD36B');
    // 柳枝
    c.save();
    c.strokeStyle = '#68B879';
    c.lineWidth = 2;
    for (var vb = 0; vb < 3; vb++) {
      c.beginPath();
      c.moveTo(x + w * (0.02 + vb * 0.05), y);
      c.bezierCurveTo(x + w * (0.06 + vb * 0.05) + Math.sin(t * 0.9 + vb) * 6, y + h * 0.1,
        x + w * (0.03 + vb * 0.05) + Math.sin(t * 1.1 + vb) * 8, y + h * 0.2,
        x + w * (0.08 + vb * 0.05) + Math.sin(t * 1.0 + vb) * 10, y + h * 0.3);
      c.stroke();
    }
    c.restore();
  }

  function drawNingboScene(c, x, y, w, h, t) {
    var g = c.createLinearGradient(0, y, 0, y + h);
    g.addColorStop(0, '#CBE8FF');
    g.addColorStop(0.6, '#FFF7E8');
    g.addColorStop(1, '#BFE6EE');
    c.fillStyle = g;
    c.fillRect(x, y, w, h);
    drawSun(c, x + w * 0.87, y + h * 0.16, h * 0.06, '#FFE08A', 'rgba(255,224,138,0.45)');
    drawCloud(c, x + w * 0.3 + Math.sin(t * 0.25) * 5, y + h * 0.13, h * 0.0024, '#FFFFFF', 0.85);
    // 港口吊机
    c.save();
    c.strokeStyle = '#8FA6B8';
    c.lineWidth = Math.max(1.5, h * 0.012);
    c.lineCap = 'round';
    var craneBase = y + h * 0.55;
    for (var ci = 0; ci < 3; ci++) {
      var cx0 = x + w * (0.73 + ci * 0.085);
      c.beginPath();
      c.moveTo(cx0, craneBase);
      c.lineTo(cx0, craneBase - h * 0.14);
      c.lineTo(cx0 + w * 0.055, craneBase - h * 0.14);
      c.moveTo(cx0, craneBase - h * 0.12);
      c.lineTo(cx0 + w * 0.03, craneBase - h * 0.17);
      c.stroke();
    }
    c.restore();
    // 跨海大桥
    var deckY = y + h * 0.52;
    c.strokeStyle = '#9AA7B5';
    c.lineWidth = Math.max(2, h * 0.016);
    c.beginPath();
    c.moveTo(x + w * 0.46, deckY);
    c.lineTo(x + w, deckY);
    c.stroke();
    var pylonX = x + w * 0.56;
    c.strokeStyle = '#6C7A89';
    c.lineWidth = Math.max(2, h * 0.02);
    c.beginPath();
    c.moveTo(pylonX - w * 0.02, deckY);
    c.lineTo(pylonX, deckY - h * 0.2);
    c.lineTo(pylonX + w * 0.02, deckY);
    c.stroke();
    c.strokeStyle = 'rgba(108,122,137,0.65)';
    c.lineWidth = Math.max(1, h * 0.007);
    for (var cab = 0; cab < 5; cab++) {
      var off = w * (0.03 + cab * 0.028);
      c.beginPath();
      c.moveTo(pylonX, deckY - h * (0.19 - cab * 0.012));
      c.lineTo(pylonX - off, deckY);
      c.moveTo(pylonX, deckY - h * (0.19 - cab * 0.012));
      c.lineTo(pylonX + off, deckY);
      c.stroke();
    }
    // 江面
    var riverY = y + h * 0.57;
    var rg = c.createLinearGradient(0, riverY, 0, y + h);
    rg.addColorStop(0, '#A8DCE8');
    rg.addColorStop(1, '#6FBED6');
    c.fillStyle = rg;
    c.fillRect(x, riverY, w, y + h - riverY);
    c.save();
    c.strokeStyle = 'rgba(255,255,255,0.6)';
    c.lineWidth = 1.5;
    for (var wi = 0; wi < 4; wi++) {
      var wy = riverY + 8 + wi * (h * 0.09);
      c.beginPath();
      for (var px = x + 8; px < x + w - 8; px += 8) {
        var py = wy + Math.sin(px * 0.07 + t * 1.3 + wi) * 2;
        if (px === x + 8) { c.moveTo(px, py); } else { c.lineTo(px, py); }
      }
      c.stroke();
    }
    c.restore();
    // 集装箱船
    var shipX = x + w * (0.68 + Math.sin(t * 0.35) * 0.04);
    var shipY = riverY + h * 0.18 + Math.sin(t * 1.2) * 2;
    c.fillStyle = '#3F4C5C';
    c.beginPath();
    c.moveTo(shipX - w * 0.09, shipY);
    c.lineTo(shipX + w * 0.09, shipY);
    c.lineTo(shipX + w * 0.07, shipY + h * 0.06);
    c.lineTo(shipX - w * 0.07, shipY + h * 0.06);
    c.closePath();
    c.fill();
    var boxColors = [COLORS.math, COLORS.star, COLORS.english, COLORS.chinese];
    for (var bx = 0; bx < 4; bx++) {
      for (var by = 0; by < 2; by++) {
        c.fillStyle = boxColors[(bx + by) % boxColors.length];
        c.fillRect(shipX - w * 0.075 + bx * w * 0.037, shipY - h * 0.055 + by * (h * 0.038), w * 0.032, h * 0.032);
      }
    }
    // 天一阁
    var hx = x + w * 0.08;
    var hw = w * 0.34;
    var baseY = y + h * 0.9;
    c.fillStyle = '#D9D2C2';
    c.fillRect(hx - 4, baseY - h * 0.05, hw + 8, h * 0.05);
    c.fillStyle = '#FFFDF8';
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 2;
    c.fillRect(hx, baseY - h * 0.36, hw, h * 0.31);
    c.strokeRect(hx, baseY - h * 0.36, hw, h * 0.31);
    var colColor = '#9B4A33';
    c.fillStyle = colColor;
    c.fillRect(hx + hw * 0.08, baseY - h * 0.34, hw * 0.06, h * 0.29);
    c.fillRect(hx + hw * 0.86, baseY - h * 0.34, hw * 0.06, h * 0.29);
    c.fillRect(hx + hw * 0.4, baseY - h * 0.26, hw * 0.2, h * 0.21);
    c.fillStyle = '#6E3A28';
    c.fillRect(hx + hw * 0.43, baseY - h * 0.23, hw * 0.14, h * 0.18);
    c.strokeStyle = '#7A4B3A';
    c.lineWidth = 1.5;
    c.strokeRect(hx + hw * 0.16, baseY - h * 0.28, hw * 0.18, h * 0.12);
    c.strokeRect(hx + hw * 0.66, baseY - h * 0.28, hw * 0.18, h * 0.12);
    var roof = function (rx, ry, rw, rh, color) {
      c.fillStyle = color;
      c.beginPath();
      c.moveTo(rx - rw * 0.08, ry);
      c.quadraticCurveTo(rx + rw * 0.15, ry - rh, rx + rw / 2, ry - rh);
      c.quadraticCurveTo(rx + rw * 0.85, ry - rh, rx + rw * 1.08, ry);
      c.lineTo(rx + rw * 0.95, ry + 4);
      c.lineTo(rx + rw * 0.05, ry + 4);
      c.closePath();
      c.fill();
    };
    roof(hx - hw * 0.06, baseY - h * 0.33, hw * 1.12, h * 0.1, '#4E5C6B');
    c.fillStyle = '#FFFDF8';
    c.fillRect(hx + hw * 0.16, baseY - h * 0.47, hw * 0.68, h * 0.1);
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 2;
    c.strokeRect(hx + hw * 0.16, baseY - h * 0.47, hw * 0.68, h * 0.1);
    c.fillStyle = '#7A4B3A';
    c.fillRect(hx + hw * 0.24, baseY - h * 0.45, hw * 0.08, h * 0.07);
    c.fillRect(hx + hw * 0.44, baseY - h * 0.45, hw * 0.08, h * 0.07);
    c.fillRect(hx + hw * 0.64, baseY - h * 0.45, hw * 0.08, h * 0.07);
    roof(hx + hw * 0.02, baseY - h * 0.45, hw * 0.96, h * 0.12, '#4E5C6B');
    // 树
    fillCircle(c, x + w * 0.03, baseY - h * 0.12, h * 0.1, '#5FB377');
    fillCircle(c, x + w * 0.07, baseY - h * 0.2, h * 0.09, '#4FA26A');
    // 汤圆小碗（右下角）
    var bowlX = x + w * 0.92;
    var bowlY = y + h * 0.94;
    c.fillStyle = '#FFFDF8';
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 1.5;
    c.beginPath();
    c.arc(bowlX, bowlY - 4, w * 0.045, 0, Math.PI);
    c.closePath();
    c.fill();
    c.stroke();
    fillCircle(c, bowlX - 4, bowlY - 5, 3, '#FFFFFF');
    fillCircle(c, bowlX + 3, bowlY - 6, 3, '#FFFFFF');
    fillCircle(c, bowlX, bowlY - 2.5, 2.8, '#FFFFFF');
  }

  function drawQidongScene(c, x, y, w, h, t) {
    var g = c.createLinearGradient(0, y, 0, y + h * 0.6);
    g.addColorStop(0, '#FFD7A0');
    g.addColorStop(1, '#FFEBC8');
    c.fillStyle = g;
    c.fillRect(x, y, w, h);
    var sunX = x + w * 0.55;
    var horY = y + h * 0.56;
    drawSun(c, sunX, horY, h * 0.11, '#FFD36B', 'rgba(255,211,107,0.55)');
    c.save();
    c.strokeStyle = 'rgba(255,220,130,0.75)';
    c.lineWidth = 2;
    c.lineCap = 'round';
    for (var i = 0; i < 8; i++) {
      var a = -Math.PI + 0.25 + (i / 7) * (Math.PI - 0.5) + Math.sin(t * 0.6 + i) * 0.04;
      var r0 = h * 0.13;
      var r1 = h * 0.19 + Math.sin(t * 1.4 + i) * 2;
      c.beginPath();
      c.moveTo(sunX + Math.cos(a) * r0, horY + Math.sin(a) * r0);
      c.lineTo(sunX + Math.cos(a) * r1, horY + Math.sin(a) * r1);
      c.stroke();
    }
    c.restore();
    // 海面
    var sg = c.createLinearGradient(0, horY, 0, y + h);
    sg.addColorStop(0, '#FFE0B0');
    sg.addColorStop(0.45, '#8FD0E0');
    sg.addColorStop(1, '#63B8D4');
    c.fillStyle = sg;
    c.fillRect(x, horY, w, y + h - horY);
    // 阳光倒影
    c.save();
    c.fillStyle = 'rgba(255,232,170,0.75)';
    for (var ri = 0; ri < 7; ri++) {
      var ry = horY + 6 + ri * 8;
      var rw = w * (0.07 + ri * 0.012) * (0.7 + 0.3 * Math.sin(t * 2 + ri));
      rr(c, sunX - rw / 2 + Math.sin(t * 1.6 + ri) * 6, ry, rw, 3.5, 1.75);
      c.fill();
    }
    c.restore();
    // 海浪
    c.save();
    c.strokeStyle = 'rgba(255,255,255,0.55)';
    c.lineWidth = 1.5;
    for (var wi = 0; wi < 3; wi++) {
      var wy = horY + 18 + wi * (h * 0.09);
      c.beginPath();
      for (var px = x + 8; px < x + w - 8; px += 8) {
        var py = wy + Math.sin(px * 0.06 + t * 1.8 + wi) * 2.5;
        if (px === x + 8) { c.moveTo(px, py); } else { c.lineTo(px, py); }
      }
      c.stroke();
    }
    c.restore();
    // 吕四渔港渔船
    for (var b = 0; b < 2; b++) {
      var bx = x + w * (0.32 + b * 0.28) + Math.sin(t * 0.4 + b * 2) * 6;
      var by = horY + h * (0.2 + b * 0.08) + Math.sin(t * 1.5 + b) * 2;
      c.fillStyle = '#7A4B3A';
      c.beginPath();
      c.moveTo(bx - 18, by);
      c.quadraticCurveTo(bx, by + 8, bx + 18, by);
      c.lineTo(bx + 13, by - 4);
      c.lineTo(bx - 13, by - 4);
      c.closePath();
      c.fill();
      c.strokeStyle = '#5A3A22';
      c.lineWidth = 2;
      c.beginPath();
      c.moveTo(bx, by - 4);
      c.lineTo(bx, by - 20);
      c.stroke();
      c.fillStyle = '#E2603C';
      c.beginPath();
      c.moveTo(bx, by - 20);
      c.lineTo(bx + 10 + Math.sin(t * 3 + b) * 2, by - 15);
      c.lineTo(bx, by - 11);
      c.closePath();
      c.fill();
    }
    // 风车
    for (var wti = 0; wti < 3; wti++) {
      var tx = x + w * (0.68 + wti * 0.1);
      var ty = horY - 2;
      c.strokeStyle = '#FFFFFF';
      c.lineWidth = Math.max(1.5, h * 0.014);
      c.beginPath();
      c.moveTo(tx, ty);
      c.lineTo(tx, ty - h * 0.16);
      c.stroke();
      c.save();
      c.translate(tx, ty - h * 0.16);
      c.rotate(t * 0.9 + wti * 1.3);
      for (var bl = 0; bl < 3; bl++) {
        c.rotate(TAU / 3);
        c.fillStyle = '#FFFFFF';
        c.beginPath();
        c.moveTo(0, 0);
        c.lineTo(0, -h * 0.1);
        c.lineTo(h * 0.018, -h * 0.02);
        c.closePath();
        c.fill();
      }
      c.restore();
      fillCircle(c, tx, ty - h * 0.16, 2.5, '#E8E8E8');
    }
    // 沙滩
    c.fillStyle = '#F7E3B8';
    c.beginPath();
    c.moveTo(x, y + h);
    c.lineTo(x, y + h * 0.84);
    c.quadraticCurveTo(x + w * 0.5, y + h * 0.78, x + w, y + h * 0.86);
    c.lineTo(x + w, y + h);
    c.closePath();
    c.fill();
    // 圆陀角灯塔
    var lhX = x + w * 0.14;
    var lhBase = y + h * 0.86;
    c.fillStyle = '#FFFFFF';
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 1.8;
    c.beginPath();
    c.moveTo(lhX - w * 0.03, lhBase);
    c.lineTo(lhX - w * 0.02, lhBase - h * 0.24);
    c.lineTo(lhX + w * 0.02, lhBase - h * 0.24);
    c.lineTo(lhX + w * 0.03, lhBase);
    c.closePath();
    c.fill();
    c.stroke();
    c.fillStyle = '#E2603C';
    c.fillRect(lhX - w * 0.027, lhBase - h * 0.16, w * 0.054, h * 0.045);
    c.fillRect(lhX - w * 0.024, lhBase - h * 0.08, w * 0.048, h * 0.04);
    fillCircle(c, lhX, lhBase - h * 0.26, w * 0.024, '#FFE07A');
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 1.8;
    c.beginPath();
    c.moveTo(lhX - w * 0.028, lhBase - h * 0.24);
    c.lineTo(lhX, lhBase - h * 0.29);
    c.lineTo(lhX + w * 0.028, lhBase - h * 0.24);
    c.closePath();
    c.fillStyle = '#E2603C';
    c.fill();
    c.stroke();
    // 海鸥
    c.save();
    c.strokeStyle = 'rgba(43,38,34,0.55)';
    c.lineWidth = 1.8;
    c.lineCap = 'round';
    for (var gb = 0; gb < 3; gb++) {
      var gx = x + mod(w * (0.24 + gb * 0.22) + t * 10, w - 20) + 10;
      var gy = y + h * (0.2 + gb * 0.05) + Math.sin(t * 2 + gb) * 4;
      var gw = 8 + gb * 2;
      c.beginPath();
      c.moveTo(gx - gw, gy);
      c.quadraticCurveTo(gx - gw * 0.4, gy - 5, gx, gy);
      c.quadraticCurveTo(gx + gw * 0.4, gy - 5, gx + gw, gy);
      c.stroke();
    }
    c.restore();
    // 海星
    drawStarShape(c, x + w * 0.72, y + h * 0.92, 8, COLORS.star, 'rgba(43,38,34,0.4)');
    fillCircle(c, x + w * 0.82, y + h * 0.94, 4, '#FFD9E0');
  }

  function drawGenericCityScene(c, x, y, w, h, t) {
    var g = c.createLinearGradient(0, y, 0, y + h);
    g.addColorStop(0, '#CDE7FF');
    g.addColorStop(1, '#FFF4E0');
    c.fillStyle = g;
    c.fillRect(x, y, w, h);
    drawSun(c, x + w * 0.8, y + h * 0.22, h * 0.07, '#FFE08A', 'rgba(255,224,138,0.45)');
    drawCloud(c, x + w * 0.22 + Math.sin(t * 0.25) * 5, y + h * 0.18, h * 0.0026, '#FFFFFF', 0.85);
    var colors = ['#4E8FE0', '#35A98A', '#E2603C', '#8B72E0', '#FF9F43'];
    for (var i = 0; i < 5; i++) {
      var bw = w * 0.1;
      var bh = h * (0.24 + ((i * 7) % 3) * 0.12);
      var bx = x + w * (0.16 + i * 0.14);
      c.fillStyle = colors[i % colors.length];
      c.fillRect(bx, y + h * 0.8 - bh, bw, bh);
      c.fillStyle = 'rgba(255,255,255,0.75)';
      for (var wy = y + h * 0.8 - bh + 8; wy < y + h * 0.8 - 8; wy += 12) {
        c.fillRect(bx + bw * 0.25, wy, bw * 0.2, 5);
        c.fillRect(bx + bw * 0.58, wy, bw * 0.2, 5);
      }
    }
    c.fillStyle = '#7FCB96';
    c.fillRect(x, y + h * 0.8, w, h * 0.2);
  }

  function drawRidePills(c, x, y, w, rides, st, a, compact) {
    var gap = 10;
    var two = rides.length >= 2;
    var cardH = compact ? 46 : 54;
    var cardW = two ? (w - gap) / 2 : Math.min(w, 220);
    var roll = easeOutCubic(clamp01((st - 0.4) / 1.1));
    for (var r = 0; r < rides.length && r < 2; r++) {
      var row = rides[r];
      var rx = two ? x + r * (cardW + gap) : x + (w - cardW) / 2;
      c.save();
      c.globalAlpha = a;
      drawPanel(c, rx, y, cardW, cardH, 14);
      var ix = rx + (compact ? 24 : 30);
      var iy = y + cardH / 2;
      var isz = compact ? 17 : 21;
      fillCircle(c, ix, iy, isz, COLORS.ink);
      fillCircle(c, ix, iy, isz - 2.5, row.color);
      c.fillStyle = '#FFFFFF';
      c.font = '800 ' + (compact ? 11 : 14) + 'px ' + FONT;
      c.textAlign = 'center';
      c.textBaseline = 'middle';
      c.fillText(row.kind === 'subway' ? '地' : '公', ix, iy + 1);
      c.textAlign = 'left';
      c.fillStyle = COLORS.fg;
      c.font = '700 ' + (compact ? 12.5 : 15.5) + 'px ' + FONT;
      var tx = ix + isz + (compact ? 8 : 10);
      c.fillText(row.label, tx, iy);
      var lw = c.measureText(row.label).width;
      c.fillStyle = row.color;
      c.fillText(String(Math.round(row.count * roll)), tx + lw + 5, iy);
      var nw = c.measureText(String(Math.round(row.count * roll))).width;
      c.fillStyle = COLORS.fg;
      c.font = '600 12px ' + FONT;
      c.fillText(row.unit, tx + lw + nw + 8, iy + 2);
      c.restore();
    }
  }

  function drawTravelOverlay(c, st, t, W, H, lay, alpha) {
    var extras = state.payload.extras;
    var a = alpha === undefined ? 1 : alpha;
    var cities = extras.cities;
    var rides = [];
    if (extras.subwayTrips > 0) {
      rides.push({ kind: 'subway', count: extras.subwayTrips, label: '坐地铁', unit: '次', color: COLORS.math });
    }
    if (extras.busTrips > 0) {
      rides.push({ kind: 'bus', count: extras.busTrips, label: '坐公交', unit: '次', color: COLORS.english });
    }
    drawTitle(c, cities.length > 0 ? '我去过的城市' : '我去过的地方', W, lay.titleY, false, lay.compact, a);

    if (cities.length > 0) {
      var stage = currentStage();
      var stageDur = stage && stage.id === 'travel' ? stage.duration : 8;
      var n = cities.length;
      var segDur = Math.max(1, (stageDur - 0.6) / n);
      var seg = Math.min(n - 1, Math.floor(st / segDur));
      var q = clamp01((st - seg * segDur) / segDur);
      var city = cities[seg];
      var cardW, cardH, cardX, cardY;
      if (lay.compact) {
        cardW = Math.min(W * 0.5, 400);
        cardH = Math.max(120, Math.min(150, H * 0.38));
        cardX = 22;
        cardY = lay.titleY + 16;
      } else {
        cardW = Math.min(W - 32, 360);
        cardH = Math.min(Math.max(190, H * 0.32), 280);
        cardX = (W - cardW) / 2;
        cardY = lay.titleY + 28;
      }
      var inP = easeOutCubic(clamp01(q / 0.2));
      var outP = clamp01((q - 0.88) / 0.12);
      var slide = (1 - inP) * 44 - outP * 44;
      var cardA = Math.min(clamp01(q / 0.14), 1 - outP);
      c.save();
      c.globalAlpha = a * cardA;
      c.translate(slide, 0);
      c.fillStyle = 'rgba(43,38,34,0.12)';
      rr(c, cardX, cardY + 5, cardW, cardH, 18);
      c.fill();
      rr(c, cardX, cardY, cardW, cardH, 18);
      c.fillStyle = '#FFFDF8';
      c.fill();
      c.strokeStyle = 'rgba(43,38,34,0.15)';
      c.lineWidth = 1.5;
      c.stroke();
      var pad = lay.compact ? 6 : 10;
      var illoX = cardX + pad;
      var illoY = cardY + pad;
      var illoW = cardW - pad * 2;
      var textH = lay.compact ? 36 : 62;
      var illoH = cardH - pad * 2 - textH;
      var info = cityFeature(city);
      c.save();
      rr(c, illoX, illoY, illoW, illoH, 12);
      c.clip();
      if (info.key === 'hangzhou') {
        drawHangzhouScene(c, illoX, illoY, illoW, illoH, t);
      } else if (info.key === 'ningbo') {
        drawNingboScene(c, illoX, illoY, illoW, illoH, t);
      } else if (info.key === 'qidong') {
        drawQidongScene(c, illoX, illoY, illoW, illoH, t);
      } else {
        drawGenericCityScene(c, illoX, illoY, illoW, illoH, t);
      }
      c.restore();
      c.textBaseline = 'middle';
      c.textAlign = 'left';
      c.fillStyle = COLORS.fg;
      c.font = '800 ' + (lay.compact ? 14 : 19) + 'px ' + FONT;
      c.fillText(city, illoX + 4, illoY + illoH + textH * 0.36, illoW * 0.42);
      c.textAlign = 'right';
      c.fillStyle = COLORS.muted;
      c.font = '600 ' + (lay.compact ? 9 : 11.5) + 'px ' + FONT;
      c.fillText(info.tag, illoX + illoW - 4, illoY + illoH + textH * 0.38, illoW * 0.56);
      c.restore();

      // 城市圆点
      var dotsY = cardY + cardH + (lay.compact ? 8 : 12);
      var dotGap = 12;
      var dotsX0 = cardX + cardW / 2 - ((n - 1) * dotGap) / 2;
      c.save();
      for (var di = 0; di < n; di++) {
        if (di === seg) {
          rr(c, dotsX0 + di * dotGap - 5, dotsY - 2.5, 10, 5, 2.5);
          c.fillStyle = COLORS.fg;
          c.fill();
        } else {
          fillCircle(c, dotsX0 + di * dotGap, dotsY, 2.5, 'rgba(36,33,28,0.25)');
        }
      }
      c.restore();

      if (rides.length > 0) {
        if (lay.compact) {
          var rx0 = cardX + cardW + 18;
          var availW = W - rx0 - 20;
          var rw = Math.min(availW, 300);
          drawRidePills(c, rx0 + (availW - rw) / 2, cardY + cardH / 2 - 23, rw, rides, st, a, true);
        } else {
          var rw2 = Math.min(W - 32, 360);
          drawRidePills(c, (W - rw2) / 2, dotsY + 14, rw2, rides, st, a, false);
        }
      }
    } else if (rides.length > 0) {
      var rw3 = Math.min(W - 32, 360);
      drawRidePills(c, (W - rw3) / 2, lay.titleY + 40, rw3, rides, st, a, !lay.compact);
    }
  }

  // ---------------- 英语 / 语文小达人（共用版式） ----------------

  function drawEnglishBg(c, st, t, W, H, scroll, lay) {
    var gy = lay.gy;
    drawSky(c, W, H, '#DCEBFF', '#FFF9EF');
    drawSun(c, W * 0.82, H * 0.14, Math.min(W, H) * 0.055, '#FFE07A', 'rgba(255,224,122,0.45)');
    for (var i = 0; i < 3; i++) {
      var cx = mod(W * (0.2 + i * 0.28) - scroll * 0.06, W + 140) - 70;
      drawCloud(c, cx, H * (0.12 + (i % 2) * 0.06), 0.85 + (i % 2) * 0.3, '#FFFFFF', 0.85);
    }
    var letters = ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'];
    var lcols = [COLORS.math, COLORS.english, COLORS.chinese, COLORS.games, COLORS.star];
    for (var li = 0; li < letters.length; li++) {
      var lx = mod(W * (0.08 + li * 0.13) - scroll * 0.18, W + 120) - 60;
      var ly = H * (0.17 + (li % 3) * 0.09) + Math.sin(t * 1.2 + li) * 9;
      c.save();
      c.globalAlpha = 0.2;
      c.translate(lx, ly);
      c.rotate(Math.sin(t * 0.9 + li) * 0.16);
      c.fillStyle = lcols[li % lcols.length];
      c.font = '800 ' + (28 + (li % 3) * 12) + 'px ' + FONT;
      c.textAlign = 'center';
      c.textBaseline = 'middle';
      c.fillText(letters[li], 0, 0);
      c.restore();
    }
    drawHills(c, W, gy, 30, 80, 0.8, '#BFE6DC', 0.0055, 0.14, scroll);
    drawHills(c, W, gy, 42, 36, 2.4, '#93D2C2', 0.009, 0.3, scroll);
    var span = 270;
    var start = -mod(scroll * 0.55, span);
    var blockColors = [COLORS.math, COLORS.english, COLORS.chinese, COLORS.games, COLORS.star];
    for (var bx = start - span; bx < W + span; bx += span) {
      var idx = Math.round((bx - start) / span);
      var letter = letters[mod(idx, letters.length)];
      var bc = blockColors[mod(idx, blockColors.length)];
      var bsz = 42;
      rr(c, bx + 60, gy - bsz - 8, bsz, bsz, 8);
      c.fillStyle = bc;
      c.fill();
      c.strokeStyle = COLORS.ink;
      c.lineWidth = 2.5;
      c.stroke();
      c.fillStyle = '#FFFFFF';
      c.font = '800 22px ' + FONT;
      c.textAlign = 'center';
      c.textBaseline = 'middle';
      c.fillText(letter, bx + 60 + bsz / 2, gy - bsz / 2 - 6);
      // 小书本
      c.fillStyle = '#FFFDF8';
      c.fillRect(bx + 118, gy - 26, 44, 26);
      c.strokeStyle = COLORS.ink;
      c.lineWidth = 2;
      c.strokeRect(bx + 118, gy - 26, 44, 26);
      c.beginPath();
      c.moveTo(bx + 140, gy - 26);
      c.lineTo(bx + 140, gy);
      c.stroke();
      c.fillStyle = bc;
      c.fillRect(bx + 121, gy - 22, 16, 4);
      c.fillRect(bx + 143, gy - 22, 16, 4);
    }
    drawRoad(c, W, H, gy, '#F4E9D6', '#E2D0B2', 'rgba(255,255,255,0.92)', scroll);
  }

  function drawChineseBg(c, st, t, W, H, scroll, lay) {
    var gy = lay.gy;
    drawSky(c, W, H, '#FFF3E0', '#FFFBF2');
    drawHills(c, W, gy, 34, 96, 0.6, 'rgba(130,115,100,0.16)', 0.0055, 0.14, scroll);
    drawHills(c, W, gy, 46, 44, 2.2, 'rgba(130,115,100,0.26)', 0.009, 0.3, scroll);
    var chars = ['山', '水', '日', '月', '人', '口', '手', '木'];
    for (var i = 0; i < chars.length; i++) {
      var x = mod(W * (0.1 + i * 0.13) - scroll * 0.16, W + 120) - 60;
      var y = H * (0.16 + (i % 3) * 0.09) + Math.sin(t * 1.1 + i) * 9;
      c.save();
      c.globalAlpha = 0.18;
      c.translate(x, y);
      c.rotate(Math.sin(t * 0.8 + i) * 0.12);
      c.fillStyle = COLORS.fg;
      c.font = '700 ' + (30 + (i % 3) * 12) + 'px ' + FONT;
      c.textAlign = 'center';
      c.textBaseline = 'middle';
      c.fillText(chars[i], 0, 0);
      c.restore();
    }
    var span = 290;
    var start = -mod(scroll * 0.55, span);
    for (var bx = start - span; bx < W + span; bx += span) {
      var idx = Math.round((bx - start) / span);
      // 毛笔
      var px = bx + 64;
      c.strokeStyle = '#9A6B43';
      c.lineWidth = 4;
      c.lineCap = 'round';
      c.beginPath();
      c.moveTo(px, gy - 6);
      c.lineTo(px + 6, gy - 70);
      c.stroke();
      c.fillStyle = '#3B3B3B';
      c.beginPath();
      c.moveTo(px + 5, gy - 66);
      c.quadraticCurveTo(px + 2, gy - 84, px + 12, gy - 98);
      c.quadraticCurveTo(px + 14, gy - 80, px + 9, gy - 64);
      c.closePath();
      c.fill();
      // 卷轴
      var sx = bx + 140;
      c.fillStyle = '#FFF8E8';
      c.strokeStyle = COLORS.ink;
      c.lineWidth = 2;
      c.fillRect(sx, gy - 54, 54, 44);
      c.strokeRect(sx, gy - 54, 54, 44);
      c.fillStyle = '#B98A5A';
      c.fillRect(sx - 4, gy - 58, 62, 7);
      c.fillRect(sx - 4, gy - 13, 62, 7);
      c.strokeStyle = 'rgba(43,38,34,0.5)';
      c.lineWidth = 1.5;
      c.beginPath();
      c.moveTo(sx + 10, gy - 40);
      c.lineTo(sx + 44, gy - 40);
      c.moveTo(sx + 10, gy - 30);
      c.lineTo(sx + 44, gy - 30);
      c.moveTo(sx + 10, gy - 20);
      c.lineTo(sx + 34, gy - 20);
      c.stroke();
      // 红灯笼
      if (idx % 2 === 0) {
        var lx2 = bx + 230;
        var ly2 = gy - 62 + Math.sin(t * 1.6 + idx) * 3;
        c.strokeStyle = COLORS.ink;
        c.lineWidth = 1.5;
        c.beginPath();
        c.moveTo(lx2, gy);
        c.lineTo(lx2, ly2 - 12);
        c.stroke();
        c.fillStyle = COLORS.chinese;
        c.beginPath();
        c.ellipse(lx2, ly2, 11, 14, 0, 0, TAU);
        c.fill();
        c.strokeStyle = COLORS.ink;
        c.lineWidth = 1.5;
        c.stroke();
        c.fillStyle = '#FFD36B';
        c.fillRect(lx2 - 5, ly2 - 16, 10, 4);
        c.fillRect(lx2 - 5, ly2 + 12, 10, 4);
      }
    }
    drawRoad(c, W, H, gy, '#F6EBD8', '#E6D3B6', 'rgba(255,255,255,0.9)', scroll);
  }

  function drawSubjectOverlay(c, st, t, W, H, lay, alpha, opts) {
    var a = alpha === undefined ? 1 : alpha;
    var prog = opts.progress;
    drawTitle(c, opts.title, W, lay.titleY, false, lay.compact, a);
    var contentW = Math.min(W - 32, 430);
    var left = (W - contentW) / 2;
    var top = lay.titleY + (lay.compact ? 16 : 28);
    var bannerH = lay.compact ? 60 : 92;
    c.save();
    c.globalAlpha = a;
    drawPanel(c, left, top, contentW, bannerH, 16);
    c.textAlign = 'left';
    c.textBaseline = 'middle';
    c.fillStyle = COLORS.fg;
    c.font = '700 ' + (lay.compact ? 11.5 : 14) + 'px ' + FONT;
    c.fillText(trendCopy(prog), left + 14, top + (lay.compact ? 13 : 22), contentW - 28);
    var statLine;
    if (prog.masteredCount > 0 || prog.practicedCount > 0 || prog.itemCount > 0) {
      statLine = opts.noun + '成果：掌握 ' + prog.masteredCount + ' 个 · 练过 ' + prog.practicedCount +
        ' 个 · 接触过 ' + prog.itemCount + ' 个';
    } else {
      statLine = opts.noun + '：这一年练了 ' + prog.activityCount + ' 次';
    }
    c.fillStyle = opts.accent;
    c.font = '600 ' + (lay.compact ? 9.5 : 11.5) + 'px ' + FONT;
    c.fillText(statLine, left + 14, top + (lay.compact ? 32 : 46), contentW - 28);
    // 上半年 / 下半年 对比条
    var barX = left + 14;
    var barY = top + (lay.compact ? 50 : 72);
    var barW = contentW - 28;
    var maxHalf = Math.max(1, prog.firstHalfCount, prog.secondHalfCount);
    var grow = easeOutCubic(clamp01((st - 0.35) / 0.9));
    var halfW = barW * 0.46;
    rr(c, barX, barY, Math.max(2, halfW * (prog.firstHalfCount / maxHalf) * grow), 6, 3);
    c.fillStyle = 'rgba(116,110,100,0.45)';
    c.fill();
    var secondX = barX + barW * 0.54;
    rr(c, secondX, barY, Math.max(2, halfW * (prog.secondHalfCount / maxHalf) * grow), 6, 3);
    c.fillStyle = opts.accent;
    c.fill();
    c.fillStyle = COLORS.muted;
    c.font = '500 ' + (lay.compact ? 8 : 9.5) + 'px ' + FONT;
    c.textAlign = 'left';
    c.fillText('上半年 ' + prog.firstHalfCount + ' 次', barX, barY - 8);
    c.textAlign = 'right';
    c.fillText('下半年 ' + prog.secondHalfCount + ' 次', barX + barW, barY - 8);
    c.restore();

    var skills = prog.skills || [];
    if (skills.length === 0) { return; }
    var skillsTop = top + bannerH + (lay.compact ? 8 : 12);
    if (lay.compact) {
      var gapC = 6;
      var pw = (contentW - gapC * (skills.length - 1)) / skills.length;
      var ph = 46;
      for (var i = 0; i < skills.length; i++) {
        var sk = skills[i];
        var px = left + i * (pw + gapC);
        var pop = clamp01((st - (0.25 + i * 0.1)) / 0.35);
        if (pop <= 0) { continue; }
        c.save();
        c.globalAlpha = a * pop;
        drawPanel(c, px, skillsTop, pw, ph, 10);
        c.textAlign = 'center';
        c.textBaseline = 'middle';
        c.fillStyle = COLORS.fg;
        c.font = '700 9.5px ' + FONT;
        c.fillText(sk.label, px + pw / 2, skillsTop + 13, pw - 6);
        for (var s2 = 0; s2 < 5; s2++) {
          var sx2 = px + pw / 2 - 22 + s2 * 11;
          starPath(c, sx2, skillsTop + 27, 4, 1.8, 5, 0);
          if (s2 < sk.level) { c.fillStyle = COLORS.starGold; c.fill(); }
          else { c.strokeStyle = COLORS.border; c.lineWidth = 1.1; c.stroke(); }
        }
        c.fillStyle = COLORS.muted;
        c.font = '500 8.5px ' + FONT;
        c.fillText(sk.levelLabel, px + pw / 2, skillsTop + 39, pw - 4);
        c.restore();
      }
    } else {
      var cardH = Math.min(150, Math.max(116, skills.length * 26 + 20));
      c.save();
      c.globalAlpha = a;
      drawPanel(c, left, skillsTop, contentW, cardH, 16);
      var rowH = (cardH - 16) / skills.length;
      for (var r = 0; r < skills.length; r++) {
        var skill = skills[r];
        var rowY = skillsTop + 8 + rowH * (r + 0.5);
        var rowA = clamp01((st - (0.35 + r * 0.09)) / 0.3);
        c.save();
        c.globalAlpha = a * rowA;
        c.textAlign = 'left';
        c.textBaseline = 'middle';
        c.fillStyle = COLORS.fg;
        c.font = '700 13px ' + FONT;
        c.fillText(skill.label, left + 16, rowY);
        for (var s3 = 0; s3 < 5; s3++) {
          var sx3 = left + 116 + s3 * 14;
          starPath(c, sx3, rowY, 5.2, 2.3, 5, 0);
          if (s3 < skill.level) { c.fillStyle = COLORS.starGold; c.fill(); }
          else { c.strokeStyle = COLORS.border; c.lineWidth = 1.3; c.stroke(); }
        }
        var word;
        if (skill.level >= 5) { word = '已经掌握啦'; }
        else if (skill.level <= 0) { word = '等你来挑战'; }
        else if (skill.level >= 3) { word = skill.levelLabel + ' · 越来越熟练'; }
        else { word = skill.levelLabel + ' · 继续加油'; }
        c.textAlign = 'right';
        c.fillStyle = opts.accent;
        c.font = '600 10.5px ' + FONT;
        c.fillText(word, left + contentW - 16, rowY, contentW - 200);
        c.restore();
      }
      c.restore();
    }
  }

  function drawEnglishOverlay(c, st, t, W, H, lay, alpha) {
    var prog = findSubjectProgress(state.payload, 'english');
    drawSubjectOverlay(c, st, t, W, H, lay, alpha, {
      title: '英语小达人', accent: COLORS.english, progress: prog, noun: '英语'
    });
  }

  function drawChineseOverlay(c, st, t, W, H, lay, alpha) {
    var prog = findSubjectProgress(state.payload, 'chinese');
    drawSubjectOverlay(c, st, t, W, H, lay, alpha, {
      title: '语文小达人', accent: COLORS.chinese, progress: prog, noun: '语文'
    });
  }

  // ---------------- 阶段 7：长高长大 ----------------

  function drawGardenFlowers(c, W, gy, scroll) {
    var span = 200;
    var start = -mod(scroll * 0.55, span);
    var colors = [COLORS.chinese, COLORS.star, COLORS.games, COLORS.english];
    for (var x = start - span; x < W + span; x += span) {
      var idx = Math.round((x - start) / span);
      var fx = x + 40;
      c.strokeStyle = 'rgba(53,169,138,0.65)';
      c.lineWidth = 2.5;
      c.beginPath();
      c.moveTo(fx, gy);
      c.quadraticCurveTo(fx + 4, gy - 18, fx, gy - 32);
      c.stroke();
      fillCircle(c, fx, gy - 34, 5, colors[mod(idx, colors.length)]);
      fillCircle(c, fx - 6, gy - 28, 4, colors[mod(idx + 1, colors.length)]);
      fillCircle(c, fx + 6, gy - 28, 4, colors[mod(idx + 2, colors.length)]);
    }
  }

  function drawGiantRuler(c, x, gy, h) {
    c.save();
    c.translate(x, gy);
    rr(c, -16, -h, 32, h, 6);
    c.fillStyle = 'rgba(255,253,248,0.92)';
    c.fill();
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 2.5;
    c.stroke();
    c.strokeStyle = COLORS.muted;
    c.lineWidth = 1.5;
    for (var y = 12; y < h - 6; y += 18) {
      var major = Math.round(y / 18) % 3 === 0;
      c.beginPath();
      c.moveTo(-16, -y);
      c.lineTo(-16 + (major ? 14 : 8), -y);
      c.stroke();
    }
    c.restore();
  }

  function drawGrowthBg(c, st, t, W, H, scroll, lay) {
    var gy = lay.gy;
    drawSky(c, W, H, '#FFE4D2', '#FFF8EC');
    drawSun(c, W * 0.8, H * 0.15, Math.min(W, H) * 0.06, '#FFE07A', 'rgba(255,224,122,0.45)');
    for (var i = 0; i < 3; i++) {
      var cx = mod(W * (0.2 + i * 0.28) - scroll * 0.05, W + 140) - 70;
      drawCloud(c, cx, H * (0.13 + (i % 2) * 0.06), 0.85 + (i % 2) * 0.3, '#FFFFFF', 0.85);
    }
    drawHills(c, W, gy, 30, 80, 1.0, '#FFCDB8', 0.0055, 0.14, scroll);
    drawHills(c, W, gy, 42, 36, 2.4, '#FFAE8C', 0.009, 0.3, scroll);
    drawGardenFlowers(c, W, gy, scroll);
    // 路边身高尺
    var rulerH = Math.min(lay.H * 0.36, 180);
    var span = 430;
    var rs = -mod(scroll * 0.85, span);
    for (var rx = rs - span; rx < W + span; rx += span) {
      drawGiantRuler(c, rx + 90, gy, rulerH);
    }
    drawRoad(c, W, H, gy, '#F2E2CC', '#E0C9A8', 'rgba(255,255,255,0.9)', scroll);
  }

  function drawImageCover(c, img, dx, dy, dw, dh, focusY) {
    var iw = img.naturalWidth || img.width;
    var ih = img.naturalHeight || img.height;
    if (!iw || !ih) { return false; }
    var scale = Math.max(dw / iw, dh / ih);
    var sw = dw / scale;
    var sh = dh / scale;
    var sx = (iw - sw) / 2;
    var sy = (ih - sh) * (focusY === undefined ? 0.2 : focusY);
    c.drawImage(img, sx, sy, sw, sh, dx, dy, dw, dh);
    return true;
  }

  function drawPhotoCard(c, x, y, w, h, key, title, detail, accent, appear) {
    if (appear <= 0) { return; }
    var scale = easeOutBack(clamp01(appear));
    var cx = x + w / 2;
    var cy = y + h / 2;
    c.save();
    c.translate(cx, cy);
    c.scale(scale, scale);
    c.globalAlpha *= clamp01(appear * 1.4);
    c.translate(-cx, -cy);
    drawPanel(c, x, y, w, h, 14);
    var pad = 6;
    var compactCard = h < 176;
    var labelH = compactCard ? 30 : 26;
    var ix = x + pad;
    var iy = y + pad;
    var iw = w - pad * 2;
    var ih = h - pad * 2 - labelH;
    c.save();
    rr(c, ix, iy, iw, ih, 10);
    c.clip();
    var img = state.photos ? state.photos[key] : null;
    var drawn = false;
    if (img && img.complete && img.naturalWidth > 0) {
      drawn = drawImageCover(c, img, ix, iy, iw, ih, 0.16);
    }
    if (!drawn) {
      // 占位小插画（图片未加载时兜底）
      var g = c.createLinearGradient(0, iy, 0, iy + ih);
      g.addColorStop(0, '#FFE7C2');
      g.addColorStop(1, '#FFD3A6');
      c.fillStyle = g;
      c.fillRect(ix, iy, iw, ih);
      var midX = ix + iw / 2;
      var baseY = iy + ih * 0.82;
      var figH = ih * 0.5;
      c.strokeStyle = '#3B3552';
      c.lineWidth = 3;
      c.lineCap = 'round';
      c.beginPath();
      c.moveTo(midX - figH * 0.07, baseY - figH * 0.32);
      c.lineTo(midX - figH * 0.07, baseY);
      c.moveTo(midX + figH * 0.07, baseY - figH * 0.32);
      c.lineTo(midX + figH * 0.07, baseY);
      c.stroke();
      c.fillStyle = accent;
      rr(c, midX - figH * 0.16, baseY - figH * 0.86, figH * 0.32, figH * 0.55, 6);
      c.fill();
      fillCircle(c, midX, baseY - figH, figH * 0.17, '#FFD8B0');
    }
    c.restore();
    c.textBaseline = 'middle';
    if (compactCard) {
      c.textAlign = 'left';
      c.fillStyle = accent;
      c.font = '800 10.5px ' + FONT;
      c.fillText(title, x + pad + 2, y + h - 20);
      c.textAlign = 'right';
      c.fillStyle = COLORS.fg;
      c.font = '700 8.5px ' + FONT;
      c.fillText(detail, x + w - pad - 2, y + h - 8, iw - 2);
    } else {
      c.textAlign = 'left';
      c.fillStyle = accent;
      c.font = '800 12.5px ' + FONT;
      c.fillText(title, x + pad + 4, y + h - labelH / 2 - 2);
      c.textAlign = 'right';
      c.fillStyle = COLORS.fg;
      c.font = '700 11.5px ' + FONT;
      c.fillText(detail, x + w - pad - 4, y + h - labelH / 2 - 2, iw * 0.72);
    }
    c.restore();
  }

  function drawGrowthStatRow(c, x, y, w, h, label, startText, endText, currentText, deltaText, accent, ratio, badgeA, compact) {
    c.save();
    c.textBaseline = 'middle';
    c.textAlign = 'left';
    c.fillStyle = COLORS.fg;
    c.font = '700 ' + (compact ? 12 : 13.5) + 'px ' + FONT;
    c.fillText(label, x + 12, y + h * 0.33);
    c.font = '800 ' + (compact ? 13.5 : 16.5) + 'px ' + FONT;
    c.fillStyle = accent;
    c.fillText(currentText, x + (compact ? 46 : 52), y + h * 0.33);
    c.fillStyle = COLORS.muted;
    c.font = '500 ' + (compact ? 9 : 10.5) + 'px ' + FONT;
    c.fillText(startText + ' → ' + endText, x + (compact ? 46 : 52), y + h * 0.64);
    if (badgeA > 0) {
      c.save();
      c.globalAlpha *= badgeA;
      c.font = '700 ' + (compact ? 10 : 11.5) + 'px ' + FONT;
      var bw = c.measureText(deltaText).width + 16;
      var bx = x + w - bw - 10;
      var by = y + h * 0.3 - 10;
      rr(c, bx, by, bw, 20, 10);
      c.fillStyle = accent;
      c.fill();
      c.fillStyle = '#FFFFFF';
      c.textAlign = 'center';
      c.fillText(deltaText, bx + bw / 2, by + 10.5);
      c.restore();
    }
    var barX = x + 12;
    var barY = y + h * 0.84;
    var barW = w - 24;
    rr(c, barX, barY, barW, 5, 2.5);
    c.fillStyle = '#ECE5D8';
    c.fill();
    if (ratio > 0.001) {
      rr(c, barX, barY, Math.max(5, barW * ratio), 5, 2.5);
      c.fillStyle = accent;
      c.fill();
    }
    c.restore();
  }

  function drawGrowthOverlay(c, st, t, W, H, lay, alpha) {
    var extras = state.payload.extras;
    var hasH = extras.heightStartCm > 0 && extras.heightEndCm > 0;
    var hasW = extras.weightStartKg > 0 && extras.weightEndKg > 0;
    if (!hasH && !hasW) { return; }
    var a = alpha === undefined ? 1 : alpha;
    drawTitle(c, '我长高了', W, lay.titleY, false, lay.compact, a);
    var contentW = Math.min(W - 32, 460);
    var left = (W - contentW) / 2;
    var top = lay.titleY + (lay.compact ? 16 : 28);

    var photoCardW, photoCardH, photoX1, photoX2, photoY;
    var statX, statY, statW, statH;
    if (lay.compact) {
      var availH = Math.max(112, lay.gy - lay.riderH - 10 - top);
      photoCardW = Math.min(96, availH * 0.68);
      photoCardH = availH;
      photoX1 = 20;
      photoX2 = photoX1 + photoCardW + 10;
      photoY = top;
      statX = photoX2 + photoCardW + 16;
      statY = top;
      statW = W - statX - 20;
      statH = availH;
    } else {
      photoCardW = Math.min((contentW - 12) / 2, 168);
      photoCardH = Math.min(photoCardW * 4 / 3 + 12 + 26, 260);
      var pairW = photoCardW * 2 + 12;
      var pairX = (W - pairW) / 2;
      photoX1 = pairX;
      photoX2 = pairX + photoCardW + 12;
      photoY = top;
      statX = left;
      statY = photoY + photoCardH + 12;
      statW = contentW;
      statH = Math.min(96, Math.max(72, lay.gy - lay.riderH - 8 - statY));
    }

    var bgA = clamp01((st - 0.15) / 0.45);
    var agA = clamp01((st - 0.45) / 0.45);
    var beforeDetail = (hasH ? fmtDec(extras.heightStartCm) + 'cm' : '') +
      (hasH && hasW ? ' · ' : '') + (hasW ? fmtDec(extras.weightStartKg) + 'kg' : '');
    var afterDetail = (hasH ? fmtDec(extras.heightEndCm) + 'cm' : '') +
      (hasH && hasW ? ' · ' : '') + (hasW ? fmtDec(extras.weightEndKg) + 'kg' : '');
    c.save();
    c.globalAlpha = a;
    drawPhotoCard(c, photoX1, photoY, photoCardW, photoCardH, 'before', '去年', beforeDetail, COLORS.muted, bgA);
    drawPhotoCard(c, photoX2, photoY, photoCardW, photoCardH, 'after', '今年', afterDetail, COLORS.english, agA);
    // 中间箭头徽章
    var arrowA = clamp01((st - 0.75) / 0.3);
    if (arrowA > 0) {
      var arrowX = photoX1 + photoCardW + 6;
      var arrowY = photoY + photoCardH * 0.42;
      c.save();
      c.globalAlpha = a * arrowA;
      var asc = easeOutBack(arrowA);
      c.translate(arrowX, arrowY);
      c.scale(asc, asc);
      fillCircle(c, 0, 0, 13, COLORS.star);
      c.strokeStyle = '#FFFFFF';
      c.lineWidth = 2;
      c.beginPath();
      c.arc(0, 0, 13, 0, TAU);
      c.stroke();
      c.fillStyle = '#FFFFFF';
      c.beginPath();
      c.moveTo(-5, -5);
      c.lineTo(5, 0);
      c.lineTo(-5, 5);
      c.closePath();
      c.fill();
      c.restore();
    }
    // 身高 / 体重变化面板
    c.save();
    c.globalAlpha = a * clamp01((st - 0.85) / 0.4);
    drawPanel(c, statX, statY, statW, statH, 14);
    var rowCount = (hasH ? 1 : 0) + (hasW ? 1 : 0);
    var rowH = statH / rowCount;
    var p = easeOutCubic(clamp01((st - 1.0) / 2.2));
    var badgeA = clamp01((st - 2.8) / 0.4);
    var rowIdx = 0;
    if (hasH) {
      var curH = lerp(extras.heightStartCm, extras.heightEndCm, p);
      var deltaH = round1(extras.heightEndCm - extras.heightStartCm);
      drawGrowthStatRow(c, statX, statY + rowIdx * rowH, statW, rowH, '身高',
        fmtDec(extras.heightStartCm) + ' cm', fmtDec(extras.heightEndCm) + ' cm',
        fmtDec(curH) + ' cm', '长高 ' + fmtDec(deltaH) + ' 厘米', COLORS.english, p, badgeA, lay.compact);
      rowIdx++;
    }
    if (hasW) {
      var curW = lerp(extras.weightStartKg, extras.weightEndKg, p);
      var deltaW = round1(extras.weightEndKg - extras.weightStartKg);
      drawGrowthStatRow(c, statX, statY + rowIdx * rowH, statW, rowH, '体重',
        fmtDec(extras.weightStartKg) + ' kg', fmtDec(extras.weightEndKg) + ' kg',
        fmtDec(curW) + ' kg', '重了 ' + fmtDec(deltaW) + ' 公斤', COLORS.games, p, badgeA, lay.compact);
    }
    if (rowCount === 2) {
      c.strokeStyle = COLORS.border;
      c.lineWidth = 1;
      c.beginPath();
      c.moveTo(statX + 12, statY + rowH);
      c.lineTo(statX + statW - 12, statY + rowH);
      c.stroke();
    }
    c.restore();
    c.restore();
  }

  // ---------------- 阶段 7.6：学会骑自行车 ----------------

  function drawBikeBg(c, st, t, W, H, scroll, lay) {
    var gy = lay.gy;
    drawSky(c, W, H, '#CDEBFF', '#FFF7E8');
    drawSun(c, W * 0.82, H * 0.15, Math.min(W, H) * 0.06, '#FFE07A', 'rgba(255,224,122,0.45)');
    for (var i = 0; i < 3; i++) {
      var cx = mod(W * (0.2 + i * 0.28) - scroll * 0.05, W + 140) - 70;
      drawCloud(c, cx, H * (0.13 + (i % 2) * 0.06), 0.85 + (i % 2) * 0.3, '#FFFFFF', 0.85);
    }
    drawBirds(c, t, W, H, 'rgba(43,38,34,0.4)');
    drawHills(c, W, gy, 30, 80, 0.9, '#BFE8C8', 0.0055, 0.14, scroll);
    drawHills(c, W, gy, 42, 38, 2.5, '#94D5A2', 0.009, 0.3, scroll);
    var span = 300;
    var start = -mod(scroll * 0.55, span);
    for (var tx = start - span; tx < W + span; tx += span) {
      var idx = Math.round((tx - start) / span);
      var x = tx + 80;
      c.fillStyle = '#9A6B43';
      c.fillRect(x - 5, gy - 58, 10, 58);
      fillCircle(c, x, gy - 78, 30, idx % 2 === 0 ? '#5FB377' : '#4FA26A');
      fillCircle(c, x - 18, gy - 66, 20, '#5FB377');
      fillCircle(c, x + 18, gy - 66, 20, '#4FA26A');
      var fx = tx + 220;
      c.strokeStyle = COLORS.ink;
      c.lineWidth = 2;
      c.beginPath();
      c.moveTo(fx, gy);
      c.lineTo(fx, gy - 52);
      c.stroke();
      c.fillStyle = idx % 2 === 0 ? COLORS.star : COLORS.english;
      c.beginPath();
      c.moveTo(fx, gy - 52);
      c.lineTo(fx + 22 + Math.sin(t * 2 + idx) * 3, gy - 46);
      c.lineTo(fx, gy - 38);
      c.closePath();
      c.fill();
    }
    drawGrassTufts(c, W, gy, scroll, 'rgba(53,169,138,0.5)');
    drawRoad(c, W, H, gy, '#F4E9D6', '#E2D0B2', 'rgba(255,255,255,0.92)', scroll);
  }

  function bikeIk(hx, hy, fx, fy, l1, l2, bend) {
    var dx = fx - hx;
    var dy = fy - hy;
    var d = Math.max(1e-3, Math.hypot(dx, dy));
    var dc = Math.min(d, l1 + l2 - 0.5);
    var ux = dx / d;
    var uy = dy / d;
    var a = (l1 * l1 - l2 * l2 + dc * dc) / (2 * dc);
    var hh = Math.sqrt(Math.max(0, l1 * l1 - a * a));
    return [hx + ux * a + bend * uy * hh, hy + uy * a - bend * ux * hh];
  }

  function drawBikeLeg(c, hip, pedal, color, shoeColor) {
    var foot = [pedal[0] + 2, pedal[1] - 2];
    var knee = bikeIk(hip[0], hip[1], foot[0], foot[1], 27, 29, 1);
    c.save();
    c.lineCap = 'round';
    c.lineJoin = 'round';
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 9.5;
    c.beginPath();
    c.moveTo(hip[0], hip[1]);
    c.lineTo(knee[0], knee[1]);
    c.lineTo(foot[0], foot[1]);
    c.stroke();
    c.strokeStyle = color;
    c.lineWidth = 5.4;
    c.beginPath();
    c.moveTo(hip[0], hip[1]);
    c.lineTo(knee[0], knee[1]);
    c.lineTo(foot[0], foot[1]);
    c.stroke();
    // 小鞋子
    c.translate(foot[0], foot[1]);
    c.fillStyle = shoeColor;
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 2.4;
    c.beginPath();
    c.ellipse(3, 1.2, 7, 4, 0.08, 0, TAU);
    c.fill();
    c.stroke();
    c.restore();
  }

  function drawKidBike(c, s, opts) {
    c.save();
    c.rotate(opts.wobble || 0);
    c.scale(s, s);
    c.lineCap = 'round';
    c.lineJoin = 'round';
    var t = opts.t || 0;
    var wheelAng = t * 5.6;
    var crank = t * 3.6;

    function wheel(cx2, cy2, r, ang) {
      c.save();
      c.translate(cx2, cy2);
      c.strokeStyle = '#2B2622';
      c.lineWidth = 5;
      c.beginPath();
      c.arc(0, 0, r, 0, TAU);
      c.stroke();
      c.strokeStyle = '#F1E3C8';
      c.lineWidth = 1.8;
      c.beginPath();
      c.arc(0, 0, r - 4.5, 0, TAU);
      c.stroke();
      c.strokeStyle = 'rgba(43,38,34,0.5)';
      c.lineWidth = 1.2;
      for (var k = 0; k < 6; k++) {
        var a = ang + (k * TAU) / 6;
        c.beginPath();
        c.moveTo(0, 0);
        c.lineTo(Math.cos(a) * (r - 5), Math.sin(a) * (r - 5));
        c.stroke();
      }
      fillCircle(c, 0, 0, 3.2, '#2B2622');
      // 辐条反光小点
      c.globalAlpha *= 0.7;
      fillCircle(c, Math.cos(ang) * (r - 8), Math.sin(ang) * (r - 8), 1.3, '#FFFFFF');
      c.restore();
    }

    // 辅助轮（在远侧腿之后）
    if (opts.twAlpha > 0) {
      c.save();
      c.globalAlpha *= opts.twAlpha;
      c.translate(opts.twX || 0, opts.twY || 0);
      c.rotate(opts.twSpin || 0);
      c.strokeStyle = COLORS.ink;
      c.lineWidth = 3;
      c.beginPath();
      c.moveTo(-44, -22);
      c.lineTo(-64, -9);
      c.moveTo(-38, -22);
      c.lineTo(-24, -9);
      c.stroke();
      fillCircle(c, -64, -9, 8, '#FF9F43');
      fillCircle(c, -24, -9, 8, '#FF9F43');
      c.strokeStyle = COLORS.ink;
      c.lineWidth = 2;
      c.beginPath();
      c.arc(-64, -9, 8, 0, TAU);
      c.stroke();
      c.beginPath();
      c.arc(-24, -9, 8, 0, TAU);
      c.stroke();
      fillCircle(c, -64, -9, 2.5, '#FFF3D6');
      fillCircle(c, -24, -9, 2.5, '#FFF3D6');
      c.restore();
    }

    // 远侧腿（在车架后面，颜色暗一点）
    var bb = [-4, -24];
    var crankR = 12;
    var nearPedal = [bb[0] + Math.cos(crank) * crankR, bb[1] + Math.sin(crank) * crankR];
    var farPedal = [bb[0] - Math.cos(crank) * crankR, bb[1] - Math.sin(crank) * crankR];
    drawBikeLeg(c, [-8, -70], farPedal, '#27406B', '#B8862B');

    // 远侧曲柄
    strokeLine(c, bb[0], bb[1], farPedal[0], farPedal[1], COLORS.ink, 4);

    // 车轮
    wheel(-44, -22, 22, wheelAng);
    wheel(48, -22, 22, wheelAng + 0.5);

    // 链条
    c.strokeStyle = 'rgba(43,38,34,0.55)';
    c.lineWidth = 2;
    c.beginPath();
    c.moveTo(-44, -25);
    c.lineTo(bb[0], bb[1] - 7);
    c.moveTo(-44, -19);
    c.lineTo(bb[0], bb[1] + 7);
    c.stroke();
    fillCircle(c, -44, -22, 3.2, '#2B2622');

    // 车架（粗墨线 + 绿色）
    var lines = [
      [[-44, -22], [-16, -64]],
      [[-16, -64], [-4, -24]],
      [[-44, -22], [-4, -24]],
      [[-16, -64], [34, -68]],
      [[-4, -24], [38, -56]],
      [[34, -68], [38, -56]],
      [[38, -56], [48, -22]],
      [[34, -68], [43, -84]]
    ];
    for (var pass = 0; pass < 2; pass++) {
      c.strokeStyle = pass === 0 ? COLORS.ink : '#2E9A83';
      c.lineWidth = pass === 0 ? 7 : 4;
      for (var i = 0; i < lines.length; i++) {
        c.beginPath();
        c.moveTo(lines[i][0][0], lines[i][0][1]);
        c.lineTo(lines[i][1][0], lines[i][1][1]);
        c.stroke();
      }
    }
    // 上管高光
    c.strokeStyle = 'rgba(134,216,115,0.65)';
    c.lineWidth = 1.8;
    c.beginPath();
    c.moveTo(-12, -65);
    c.lineTo(30, -68.5);
    c.stroke();

    // 车把（微弯）+ 车铃
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 4;
    c.beginPath();
    c.moveTo(32, -86);
    c.quadraticCurveTo(42, -90, 52, -84);
    c.stroke();
    fillCircle(c, 40, -87, 2.6, '#FFD36B');
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 1.2;
    c.beginPath();
    c.arc(40, -87, 2.6, 0, TAU);
    c.stroke();

    // 坐垫
    c.fillStyle = COLORS.ink;
    c.beginPath();
    c.ellipse(-20, -67, 13, 5, 0, 0, TAU);
    c.fill();
    fillCircle(c, -16, -67, 2.2, 'rgba(255,255,255,0.25)');

    // 近侧牙盘 + 曲柄 + 踏板
    fillCircle(c, bb[0], bb[1], 6.2, '#2B2622');
    fillCircle(c, bb[0], bb[1], 2.2, '#FFD36B');
    strokeLine(c, bb[0], bb[1], nearPedal[0], nearPedal[1], COLORS.ink, 4.5);
    strokeLine(c, nearPedal[0] - 4.5, nearPedal[1], nearPedal[0] + 4.5, nearPedal[1], COLORS.ink, 4);

    // 小朋友（随踩踏轻微起伏）
    var bob = Math.sin(crank * 2) * 1.1;
    var headBob = Math.sin(crank * 2 - 0.4) * 1.3;
    c.save();
    c.translate(0, bob);

    // 身体（蓝色上衣，前倾）
    var bodyPts = [
      [-18, -64], [-22, -82], [-8, -99], [8, -100],
      [18, -88], [10, -68], [-4, -62]
    ];
    smoothPath(c, bodyPts, true, 0.55);
    var bodyGrad = c.createLinearGradient(-18, -100, 16, -64);
    bodyGrad.addColorStop(0, '#6AA9F5');
    bodyGrad.addColorStop(1, COLORS.math);
    c.fillStyle = bodyGrad;
    c.fill();
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 3.2;
    c.stroke();
    // 衣服拉链/高光
    c.strokeStyle = 'rgba(255,255,255,0.55)';
    c.lineWidth = 1.6;
    c.beginPath();
    c.moveTo(2, -94);
    c.quadraticCurveTo(8, -82, 2, -68);
    c.stroke();

    // 手臂（带肘部弯曲，握车把）
    var handX = 46;
    var handY = -85;
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 8.5;
    c.lineCap = 'round';
    c.lineJoin = 'round';
    c.beginPath();
    c.moveTo(4, -92);
    c.quadraticCurveTo(26, -98, handX, handY);
    c.stroke();
    c.strokeStyle = '#5C9CF0';
    c.lineWidth = 4.8;
    c.beginPath();
    c.moveTo(4, -92);
    c.quadraticCurveTo(26, -98, handX, handY);
    c.stroke();
    fillCircle(c, handX + 1, handY, 4, '#FFD8B0');
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 1.8;
    c.beginPath();
    c.arc(handX + 1, handY, 4, 0, TAU);
    c.stroke();

    // 近侧腿
    drawBikeLeg(c, [-12, -68], nearPedal, '#33507A', '#E0A93B');

    // 头部（略随踩踏点头）
    c.save();
    c.translate(14, -112 + headBob);
    // 脖子
    c.strokeStyle = '#FFD8B0';
    c.lineWidth = 7;
    c.beginPath();
    c.moveTo(-2, 10);
    c.lineTo(-4, 16);
    c.stroke();
    // 耳朵
    fillCircle(c, -13.5, 0.5, 3.2, '#FFD8B0');
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 1.8;
    c.beginPath();
    c.arc(-13.5, 0.5, 3.2, 0, TAU);
    c.stroke();
    // 脸
    fillCircle(c, 0, 0, 14.5, '#FFD8B0');
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 3;
    c.beginPath();
    c.arc(0, 0, 14.5, 0, TAU);
    c.stroke();
    // 头发（刘海 + 小发旋）
    c.fillStyle = '#3A2E28';
    c.beginPath();
    c.arc(0, -1.5, 15, Math.PI * 1.02, Math.PI * 1.98);
    c.quadraticCurveTo(8, -6, 4, -3);
    c.quadraticCurveTo(0, -6, -4, -3);
    c.quadraticCurveTo(-9, -5, -15, -1.5);
    c.closePath();
    c.fill();
    c.beginPath();
    c.moveTo(-2, -16);
    c.quadraticCurveTo(3, -22, 8, -16);
    c.quadraticCurveTo(4, -17, -2, -16);
    c.fill();
    // 眼睛（会眨）
    var blink = mod(t, 3.4) > 3.26 ? 0.15 : 1;
    c.save();
    c.translate(0, 1);
    c.scale(1, blink);
    fillCircle(c, -4.5, 0, 2, COLORS.ink);
    fillCircle(c, 5, 0, 2, COLORS.ink);
    fillCircle(c, -3.9, -0.7, 0.7, '#FFFFFF');
    fillCircle(c, 5.6, -0.7, 0.7, '#FFFFFF');
    c.restore();
    // 腮红
    c.globalAlpha *= 0.45;
    fillCircle(c, -8.5, 5.5, 3, '#FF8A6B');
    fillCircle(c, 9, 5.5, 3, '#FF8A6B');
    c.globalAlpha /= 0.45;
    // 微笑
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 1.9;
    c.beginPath();
    c.arc(0.5, 3.5, 5.2, 0.18 * Math.PI, 0.82 * Math.PI);
    c.stroke();
    c.restore();

    c.restore();
    c.restore();
  }

  function drawBikeOverlay(c, st, t, W, H, lay, alpha) {
    var a = alpha === undefined ? 1 : alpha;
    drawTitle(c, '学会骑自行车啦', W, lay.titleY, false, lay.compact, a);
    var contentW = Math.min(W - 32, 400);
    var left = (W - contentW) / 2;
    var top = lay.titleY + (lay.compact ? 16 : 28);
    var maxBottom = lay.gy - lay.riderH - 12;
    var panelH = lay.compact ? Math.max(120, maxBottom - top) : Math.min(280, maxBottom - top);
    c.save();
    c.globalAlpha = a * clamp01((st - 0.1) / 0.4);
    drawPanel(c, left, top, contentW, panelH, 18);

    // 阶段：0 要辅助轮 → 1 正在拆辅助轮 → 2 自己骑
    var phase;
    var detachRaw = clamp01((st - 2.6) / 1.4);
    var detach = easeInOutCubic(detachRaw);
    if (st < 2.6) { phase = 0; }
    else if (st < 4.0) { phase = 1; }
    else { phase = 2; }
    var phaseStart = phase === 0 ? 0 : (phase === 1 ? 2.6 : 4.0);
    var phaseLocal = clamp01((st - phaseStart) / 0.3);

    // 顶部两个步骤标签（当前步骤平滑高亮）
    var stepY = top + (lay.compact ? 12 : 18);
    var stepH = lay.compact ? 20 : 24;
    var w0 = phase === 0 ? 1 : (phase === 1 ? 1 - phaseLocal : 0);
    var w1 = phase === 0 ? 0 : (phase === 1 ? phaseLocal : 1);
    c.save();
    c.textBaseline = 'middle';
    c.textAlign = 'center';
    c.font = '700 ' + (lay.compact ? 10.5 : 12.5) + 'px ' + FONT;
    var t1 = '① 一开始 · 要辅助轮';
    var t2 = '② 后来 · 不用辅助轮';
    var wA = c.measureText(t1).width + 18;
    var wB = c.measureText(t2).width + 18;
    var gapS = 14;
    var sx0 = left + (contentW - (wA + wB + gapS)) / 2;
    rr(c, sx0, stepY, wA, stepH, stepH / 2);
    c.fillStyle = 'rgba(236,229,216,0.7)';
    c.fill();
    if (w0 > 0) {
      c.save();
      c.globalAlpha *= 0.22 * w0;
      rr(c, sx0, stepY, wA, stepH, stepH / 2);
      c.fillStyle = COLORS.star;
      c.fill();
      c.restore();
    }
    c.fillStyle = COLORS.fg;
    c.globalAlpha = (a * clamp01((st - 0.1) / 0.4)) * (0.35 + 0.65 * w0);
    c.fillText(t1, sx0 + wA / 2, stepY + stepH / 2 + 1);
    c.globalAlpha = (a * clamp01((st - 0.1) / 0.4));
    c.fillStyle = COLORS.muted;
    c.fillText('→', sx0 + wA + gapS / 2, stepY + stepH / 2 + 1);
    var p2x = sx0 + wA + gapS;
    rr(c, p2x, stepY, wB, stepH, stepH / 2);
    c.fillStyle = 'rgba(236,229,216,0.7)';
    c.fill();
    if (w1 > 0) {
      c.save();
      c.globalAlpha *= 0.24 * w1;
      rr(c, p2x, stepY, wB, stepH, stepH / 2);
      c.fillStyle = COLORS.english;
      c.fill();
      c.restore();
    }
    c.fillStyle = COLORS.english;
    c.globalAlpha = (a * clamp01((st - 0.1) / 0.4)) * (0.35 + 0.65 * w1);
    c.fillText(t2, p2x + wB / 2, stepY + stepH / 2 + 1);
    c.restore();

    var capH = lay.compact ? 26 : 34;
    var areaTop = stepY + stepH + (lay.compact ? 6 : 10);
    var areaBottom = top + panelH - capH;
    var areaH = Math.max(60, areaBottom - areaTop);
    var s = Math.min((contentW - 40) / 150, (areaH - 10) / 140);
    s = Math.max(0.55, s);
    var cx = left + contentW / 2;
    var baseY = areaBottom - 8;

    // 摇摆幅度随辅助轮拆掉平滑收敛
    var wobbleAmp;
    var wobbleFreq;
    if (phase === 0) {
      wobbleAmp = 0.05;
      wobbleFreq = 4;
    } else if (phase === 1) {
      wobbleAmp = lerp(0.05, 0.012, detach);
      wobbleFreq = lerp(4, 2.4, detach);
    } else {
      wobbleAmp = 0.012;
      wobbleFreq = 2.4;
    }
    var wobble = Math.sin(t * wobbleFreq) * wobbleAmp;

    var twAlpha = phase === 0 ? 1 : (phase === 1 ? 1 - detachRaw : 0);
    var twX = phase === 1 ? easeOutCubic(detachRaw) * 58 : 0;
    var twY = phase === 1 ? -Math.sin(detachRaw * Math.PI) * 26 + easeInCubic(detachRaw) * 48 : 0;
    var twSpin = phase === 1 ? easeOutCubic(detachRaw) * 7 : 0;

    c.save();
    rr(c, left + 1, top + 1, contentW - 2, panelH - 2, 17);
    c.clip();

    // 地面阴影（随摇摆轻微移动）
    c.save();
    c.globalAlpha *= 0.16;
    c.fillStyle = COLORS.fg;
    c.beginPath();
    c.ellipse(cx + wobble * 60, baseY + 2, 82 * s, 7.5 * s, 0, 0, TAU);
    c.fill();
    c.restore();

    // 骑行后的小尘土
    if (phase === 2) {
      for (var dp = 0; dp < 3; dp++) {
        var dph = mod(t * 1.6 + dp * 0.33, 1);
        c.save();
        c.globalAlpha *= (1 - dph) * 0.35;
        fillCircle(c, cx - (74 + dph * 40) * s, baseY - (4 + dph * 10) * s, (3 + dph * 4) * s, '#D8C8AC');
        c.restore();
      }
    }

    c.save();
    c.translate(cx, baseY);
    drawKidBike(c, s, { wobble: wobble, twAlpha: twAlpha, twX: twX, twY: twY, twSpin: twSpin, t: t });
    c.restore();

    // 辅助轮飞走时的星星 poof
    if (phase === 1) {
      for (var k2 = 0; k2 < 5; k2++) {
        var a2 = -Math.PI * 0.9 + k2 * 0.36;
        var rr2 = (12 + detachRaw * 22) * s;
        c.save();
        c.globalAlpha *= (1 - detachRaw * 0.55);
        drawStarShape(c, cx + (Math.cos(a2) * rr2 - 46 * s + detachRaw * 50 * s),
          baseY - 8 * s + Math.sin(a2) * rr2, (4.5 + (k2 % 2) * 1.6) * s, '#FFD36B', null);
        c.restore();
      }
    }
    // 成功后的闪光和速度线
    if (phase === 2) {
      var since = st - 4.0;
      var sparkA = clamp01(since / 0.5);
      for (var k3 = 0; k3 < 8; k3++) {
        var ang = (TAU * k3) / 8 + since * 0.4;
        var rad = (50 + Math.sin(since * 2 + k3) * 6) * s;
        c.save();
        c.globalAlpha *= sparkA * (0.6 + 0.4 * Math.sin(t * 4 + k3));
        drawStarShape(c, cx + Math.cos(ang) * rad, baseY - 64 * s + Math.sin(ang) * rad * 0.5,
          (5 + (k3 % 2) * 2) * s, k3 % 2 === 0 ? '#F5B301' : '#FF9F43', null);
        c.restore();
      }
      c.save();
      c.strokeStyle = 'rgba(53,169,138,0.5)';
      c.lineWidth = 2.5;
      c.lineCap = 'round';
      for (var sl = 0; sl < 3; sl++) {
        var ly = baseY - (40 + sl * 16) * s;
        var lx = cx - (86 + sl * 7) * s - Math.sin(t * 3 + sl) * 4;
        c.beginPath();
        c.moveTo(lx, ly);
        c.lineTo(lx + 20 * s, ly);
        c.stroke();
      }
      c.restore();
    }
    c.restore();

    // 底部字幕（切换时淡入）
    var capText;
    if (phase === 0) { capText = '一开始，要辅助轮帮忙保持平衡'; }
    else if (phase === 1) { capText = '拆掉辅助轮，勇敢试着自己骑！'; }
    else { capText = '成功啦！不用辅助轮也能骑自行车啦'; }
    c.save();
    c.globalAlpha *= clamp01((st - phaseStart) / 0.28);
    c.textAlign = 'center';
    c.textBaseline = 'middle';
    c.fillStyle = phase === 2 ? COLORS.english : COLORS.fg;
    c.font = '700 ' + (lay.compact ? 11 : 13.5) + 'px ' + FONT;
    c.fillText(capText, cx, top + panelH - capH / 2 - 2, contentW - 24);
    c.restore();
    c.restore();
  }

  // ---------------- 阶段 8：日落终点 ----------------

  function drawStarCharacter(c, cx, cy, r, t) {
    c.save();
    c.translate(cx, cy + Math.sin(t * 2) * 6);
    c.rotate(Math.sin(t * 1.4) * 0.06);
    var halo = c.createRadialGradient(0, 0, r * 0.4, 0, 0, r * 2);
    halo.addColorStop(0, 'rgba(255,214,138,0.5)');
    halo.addColorStop(1, 'rgba(255,214,138,0)');
    c.fillStyle = halo;
    c.beginPath();
    c.arc(0, 0, r * 2, 0, TAU);
    c.fill();
    var grad = c.createLinearGradient(0, -r, 0, r);
    grad.addColorStop(0, '#FFD36B');
    grad.addColorStop(1, COLORS.star);
    c.fillStyle = grad;
    starPath(c, 0, 0, r, r * 0.52, 5, 0);
    c.fill();
    c.strokeStyle = 'rgba(122,61,0,0.35)';
    c.lineWidth = 3;
    c.stroke();
    fillCircle(c, -r * 0.2, -r * 0.06, r * 0.075, COLORS.ink);
    fillCircle(c, r * 0.2, -r * 0.06, r * 0.075, COLORS.ink);
    c.strokeStyle = COLORS.ink;
    c.lineWidth = 2.4;
    c.lineCap = 'round';
    c.beginPath();
    c.arc(0, r * 0.06, r * 0.16, 0.15 * Math.PI, 0.85 * Math.PI);
    c.stroke();
    c.restore();
  }

  function drawEndingBg(c, st, t, W, H, scroll, lay) {
    var gy = lay.gy;
    drawSky(c, W, H, '#2B2756', '#FF9A62');
    // 地平线太阳
    var sunY = gy - 10;
    drawSun(c, W * 0.5, sunY, Math.min(W, H) * 0.12, '#FFD36B', 'rgba(255,211,107,0.55)');
    drawStars(c, W, H, 0.8, t);
    drawHills(c, W, gy, 32, 84, 1.3, '#4A3A66', 0.006, 0.12, scroll);
    drawHills(c, W, gy, 44, 36, 2.6, '#382D52', 0.009, 0.25, scroll);
    drawRoad(c, W, H, gy, '#2C2440', '#4A3A66', 'rgba(255,208,138,0.6)', scroll);
  }

  function drawEndingOverlay(c, st, t, W, H, lay, alpha) {
    var payload = state.payload;
    var a = alpha === undefined ? 1 : alpha;
    c.save();
    c.globalAlpha = a;
    var starR = Math.min(W, H) * 0.09 + 16;
    var starY = lay.compact ? 78 : Math.max(112, H * 0.22);
    drawStarCharacter(c, W * 0.5, starY, starR, t);
    // 周围小星
    for (var i = 0; i < 6; i++) {
      var ang = (TAU * i) / 6 + t * 0.25;
      var ox = W * 0.5 + Math.cos(ang) * starR * 2.1;
      var oy = starY + Math.sin(ang) * starR * 1.3;
      c.save();
      c.globalAlpha = a * (0.5 + 0.3 * Math.sin(t * 3 + i));
      drawStarShape(c, ox, oy, 6, '#FFE07A', null);
      c.restore();
    }
    // 彩带星星雨
    for (var d = 0; d < 14; d++) {
      var r1 = makeRand(d + 101);
      var x = r1() * W;
      var y = mod(r1() * H + t * (24 + r1() * 36), H);
      var col = [COLORS.star, COLORS.english, COLORS.math, COLORS.chinese][d % 4];
      c.save();
      c.globalAlpha = a * 0.55;
      c.translate(x, y);
      c.rotate(t * 0.8 + d);
      c.fillStyle = col;
      c.fillRect(-4, -2, 8, 4);
      c.restore();
    }
    c.textAlign = 'center';
    c.textBaseline = 'middle';
    var textY = starY + starR + (lay.compact ? 28 : 46);
    c.fillStyle = '#FFF8EF';
    c.font = '800 ' + Math.max(18, Math.min(26, W * 0.055)) + 'px ' + FONT;
    c.fillText('这一年你一共得到 ' + payload.learning.totalStars + ' 颗星星', W * 0.5, textY, W - 30);
    c.fillStyle = 'rgba(255,248,239,0.82)';
    c.font = '600 14px ' + FONT;
    c.fillText('明年也要开开心心学习哦', W * 0.5, textY + (lay.compact ? 24 : 32));

    // 再看一遍按钮
    var btnA = clamp01((st - 1.0) / 0.45);
    if (btnA > 0) {
      var bw = 156;
      var bh = 44;
      var bx = (W - bw) / 2;
      var by = Math.min(textY + (lay.compact ? 50 : 74), lay.gy - lay.riderH - bh - 6);
      if (by < textY + (lay.compact ? 34 : 46)) { by = textY + (lay.compact ? 34 : 46); }
      c.save();
      c.globalAlpha = a * btnA;
      c.fillStyle = 'rgba(0,0,0,0.18)';
      rr(c, bx, by + 3, bw, bh, bh / 2);
      c.fill();
      rr(c, bx, by, bw, bh, bh / 2);
      c.fillStyle = COLORS.star;
      c.fill();
      c.strokeStyle = 'rgba(255,255,255,0.75)';
      c.lineWidth = 2;
      c.stroke();
      c.fillStyle = '#FFFFFF';
      c.font = '700 15px ' + FONT;
      c.fillText('再看一遍', W * 0.5, by + bh / 2 + 1);
      c.restore();
      if (btnA > 0.5) {
        state.hitReplay = { x: bx, y: by, w: bw, h: bh };
      }
    }
    c.restore();
  }

  // ---------------- 地铁线路数据（上海地铁官方标志色，2026 年线路资料） ----------------

  var SH_METRO = {
    1: { num: 1, color: '#E3002B', fg: '#FFFFFF', name: '1号线', tag: '上海第一条地铁 · 1993年开通', route: '莘庄 ↔ 富锦路' },
    2: { num: 2, color: '#82BF25', fg: '#173300', name: '2号线', tag: '连接虹桥和浦东两个机场', route: '蟠祥路 ↔ 浦东1号2号航站楼' },
    3: { num: 3, color: '#FCD600', fg: '#3A2B00', name: '3号线', tag: '很多高架站 · 像空中列车', route: '上海南站 ↔ 江杨北路' },
    4: { num: 4, color: '#461D84', fg: '#FFFFFF', name: '4号线', tag: '上海唯一的地铁环线', route: '宜山路 ↻ 宜山路' },
    7: { num: 7, color: '#ED6F00', fg: '#3B1900', name: '7号线', tag: '经过世博园区 · 开往美兰湖', route: '花木路 ↔ 美兰湖' },
    8: { num: 8, color: '#0094D8', fg: '#FFFFFF', name: '8号线', tag: '穿过人民广场 · 蓝色小车', route: '沈杜公路 ↔ 市光路' },
    9: { num: 9, color: '#87CAED', fg: '#0E2A3A', name: '9号线', tag: '开往松江 · 经过七宝和徐家汇', route: '上海松江站 ↔ 曹路' },
    17: { num: 17, color: '#BC796F', fg: '#FFFFFF', name: '17号线', tag: '青浦线 · 去朱家角古镇和东方绿舟', route: '虹桥火车站 ↔ 西岑' }
  };
  var METRO_FALLBACK_COLORS = ['#E3002B', '#82BF25', '#FCD600', '#461D84', '#ED6F00',
    '#0094D8', '#87CAED', '#BC796F', '#00A3A3', '#9B4DCA'];

  function parseMetroLine(raw) {
    var text = typeof raw === 'string' ? raw.trim() : '';
    var m = /\d+/.exec(text);
    var num = m ? parseInt(m[0], 10) : 0;
    var knownCity = /北京|广州|深圳|成都|杭州|南京|武汉|重庆|西安|苏州|天津|青岛|大连|郑州|长沙|昆明|合肥|厦门|福州|宁波|无锡|南昌|贵阳|南宁|济南|沈阳|哈尔滨|长春|石家庄|太原|兰州|乌鲁木齐|呼和浩特|香港|台北/.test(text);
    var isShanghai = !knownCity;
    if (num > 0 && SH_METRO[num] && isShanghai) {
      var def = SH_METRO[num];
      return {
        num: def.num, city: '上海', color: def.color, fg: def.fg,
        displayName: '上海' + def.name, shortName: def.name, tag: def.tag, route: def.route
      };
    }
    var color = METRO_FALLBACK_COLORS[(num + text.length) % METRO_FALLBACK_COLORS.length];
    var shown = text.length > 0 ? text : (num > 0 ? (num + '号线') : '地铁');
    return {
      num: num, city: '', color: color, fg: '#FFFFFF',
      displayName: shown, shortName: shown, tag: '坐过的新线路', route: ''
    };
  }

  function collectMetroLines(extras) {
    var raw = extras && Array.isArray(extras.subwayLines) ? extras.subwayLines : [];
    var lines = [];
    for (var i = 0; i < raw.length; i++) {
      lines.push(parseMetroLine(raw[i]));
    }
    return lines;
  }

  function buildSubwayNarration(lines) {
    var names = [];
    var allSh = true;
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].city !== '上海') { allSh = false; }
      names.push(lines[i].shortName);
    }
    return '你坐过' + (allSh ? '上海地铁的' : '') + lines.length + '条线路：' + names.join('、');
  }

  function drawMetroTrain(c, x, baseY, carW, carH, line, t) {
    var gap = 8;
    for (var i = 0; i < 3; i++) {
      var cx = x + i * (carW + gap);
      var cy = baseY - carH;
      c.fillStyle = 'rgba(43,38,34,0.16)';
      rr(c, cx + 6, baseY - 3, carW - 12, 6, 3);
      c.fill();
      rr(c, cx, cy, carW, carH, i === 0 ? 14 : 8);
      c.fillStyle = line.color;
      c.fill();
      c.strokeStyle = COLORS.ink;
      c.lineWidth = 3;
      c.stroke();
      // 车窗
      var winY = cy + carH * 0.18;
      var winH = carH * 0.34;
      var slots = 3;
      var pad = 10;
      var wGap = 8;
      var wW = (carW - pad * 2 - wGap * (slots - 1)) / slots;
      for (var k = 0; k < slots; k++) {
        rr(c, cx + pad + k * (wW + wGap), winY, wW, winH, 4);
        c.fillStyle = '#EAF6FF';
        c.fill();
        c.strokeStyle = 'rgba(43,38,34,0.5)';
        c.lineWidth = 1.5;
        c.stroke();
      }
      // 腰线
      c.fillStyle = 'rgba(255,255,255,0.85)';
      c.fillRect(cx + 2, cy + carH * 0.66, carW - 4, 4);
      // 线路牌
      var bR = Math.max(8, Math.min(carH * 0.2, 13));
      var badgeY = cy + carH * 0.83;
      fillCircle(c, cx + carW / 2, badgeY, bR, '#FFFDF8');
      c.strokeStyle = line.color;
      c.lineWidth = 2;
      c.beginPath();
      c.arc(cx + carW / 2, badgeY, bR, 0, TAU);
      c.stroke();
      c.fillStyle = COLORS.fg;
      c.font = '800 ' + (String(line.num).length > 1 ? bR * 0.95 : bR * 1.2) + 'px ' + FONT;
      c.textAlign = 'center';
      c.textBaseline = 'middle';
      c.fillText(line.num > 0 ? String(line.num) : '·', cx + carW / 2, badgeY + 1);
      // 车轮
      fillCircle(c, cx + carW * 0.24, baseY, 5, '#2B2622');
      fillCircle(c, cx + carW * 0.76, baseY, 5, '#2B2622');
      // 车头（左侧）驾驶窗 + 车灯
      if (i === 0) {
        rr(c, cx + 3, cy + 6, 10, carH - 12, 4);
        c.fillStyle = '#FFFFFF';
        c.fill();
        fillCircle(c, cx + 11, cy + carH * 0.55, 4, '#FFE07A');
      }
    }
  }

  function drawSubwayBg(c, st, t, W, H, scroll, lay) {
    var gy = lay.gy;
    drawSky(c, W, H, '#E3F1F7', '#FBFAF4');
    // 吊顶 + 灯带
    var ceilH = Math.max(26, H * 0.045);
    c.fillStyle = '#2D3B55';
    c.fillRect(0, 0, W, ceilH);
    var lOff = mod(scroll * 0.5, 120);
    for (var lx = -120 - lOff; lx < W + 120; lx += 120) {
      rr(c, lx + 34, ceilH * 0.36, 42, 6, 3);
      c.fillStyle = 'rgba(255,240,190,0.9)';
      c.fill();
    }
    // 墙砖
    c.save();
    c.strokeStyle = 'rgba(120,160,180,0.18)';
    c.lineWidth = 1;
    var tile = 46;
    var tOff = mod(scroll * 0.5, tile);
    for (var tx = -tile - tOff; tx < W + tile; tx += tile) {
      c.beginPath();
      c.moveTo(tx, ceilH);
      c.lineTo(tx, gy);
      c.stroke();
    }
    for (var ty = ceilH + 40; ty < gy; ty += tile) {
      c.beginPath();
      c.moveTo(0, ty);
      c.lineTo(W, ty);
      c.stroke();
    }
    // 墙面蓝色腰线
    c.fillStyle = 'rgba(78,143,224,0.16)';
    c.fillRect(0, gy - 42, W, 12);
    c.restore();
    // 立柱
    var pOff = mod(scroll * 0.55, 230);
    for (var px = -230 - pOff; px < W + 230; px += 230) {
      c.fillStyle = 'rgba(150,180,198,0.35)';
      c.fillRect(px + 60, ceilH, 16, gy - ceilH);
    }
    // 高架轨道（背景）
    var trackY = gy - Math.max(40, lay.riderH * 0.32);
    var tpOff = mod(scroll * 0.8, 170);
    c.strokeStyle = 'rgba(90,110,130,0.45)';
    c.lineWidth = 3;
    for (var q = -170 - tpOff; q < W + 170; q += 170) {
      c.beginPath();
      c.moveTo(q, trackY);
      c.lineTo(q, gy);
      c.stroke();
    }
    c.fillStyle = 'rgba(90,110,130,0.22)';
    c.fillRect(0, trackY - 4, W, 10);
    c.strokeStyle = 'rgba(43,38,34,0.55)';
    c.lineWidth = 2;
    c.beginPath();
    c.moveTo(0, trackY + 2);
    c.lineTo(W, trackY + 2);
    c.stroke();
    var slOff = mod(scroll, 26);
    c.strokeStyle = 'rgba(43,38,34,0.25)';
    for (var sx = -26 - slOff; sx < W + 26; sx += 26) {
      c.beginPath();
      c.moveTo(sx, trackY - 2);
      c.lineTo(sx, trackY + 6);
      c.stroke();
    }
    // 站台地面 + 黄色安全线 + 地砖缝
    c.fillStyle = '#E8EBEF';
    c.fillRect(0, gy, W, H - gy);
    c.fillStyle = '#F4C542';
    c.fillRect(0, gy, W, 4);
    var fOff = mod(scroll, 90);
    c.fillStyle = 'rgba(255,255,255,0.92)';
    for (var x = -90 - fOff; x < W + 90; x += 90) {
      rr(c, x, gy + Math.min(28, (H - gy) * 0.5), 40, 5, 2.5);
      c.fill();
    }
  }

  function drawSubwayOverlay(c, st, t, W, H, lay, alpha) {
    var extras = state.payload.extras;
    var lines = collectMetroLines(extras);
    if (lines.length === 0) { return; }
    var a = alpha === undefined ? 1 : alpha;
    var n = lines.length;
    var stage = currentStage();
    var stageDur = stage && stage.id === 'subway' ? stage.duration : Math.max(8, n * 1.75);
    var segDur = stageDur / n;
    var seg = Math.min(n - 1, Math.floor(st / segDur));
    var q = clamp01((st - seg * segDur) / segDur);
    var line = lines[seg];

    drawTitle(c, '坐过的地铁', W, lay.titleY, false, lay.compact, a);

    // 全部线路徽标行
    var maxShow = Math.min(n, 10);
    var gap = 8;
    var d = Math.max(22, Math.min(34, (W - 40 - (maxShow - 1) * gap) / maxShow));
    var totalW = maxShow * d + (maxShow - 1) * gap;
    var startX = (W - totalW) / 2;
    var rowY = lay.titleY + (lay.compact ? 20 : 30);
    c.save();
    c.globalAlpha = a;
    for (var b = 0; b < maxShow; b++) {
      var bLine = lines[b];
      var active = b === seg;
      var bx = startX + d / 2 + b * (d + gap);
      var by = rowY + d / 2;
      var popB = active ? 1 + 0.16 * (1 - easeOutCubic(clamp01(q / 0.3))) : 1;
      c.save();
      c.translate(bx, by);
      c.scale(popB, popB);
      fillCircle(c, 0, 0, d / 2, bLine.color);
      c.strokeStyle = active ? COLORS.fg : 'rgba(255,255,255,0.85)';
      c.lineWidth = active ? 2.5 : 1.5;
      c.beginPath();
      c.arc(0, 0, d / 2, 0, TAU);
      c.stroke();
      c.fillStyle = bLine.fg;
      c.font = '800 ' + (bLine.num > 0 && String(bLine.num).length > 1 ? d * 0.38 : d * 0.48) + 'px ' + FONT;
      c.textAlign = 'center';
      c.textBaseline = 'middle';
      c.fillText(bLine.num > 0 ? String(bLine.num) : '·', 0, 1);
      c.restore();
    }
    c.restore();

    // 当前线路信息卡
    var cardW = Math.min(W - 32, 380);
    var cardH = lay.compact ? 66 : 96;
    var cardX = (W - cardW) / 2;
    var cardY = rowY + d + (lay.compact ? 8 : 12);
    var cardPop = 0.86 + 0.14 * easeOutBack(clamp01(q / 0.32));
    c.save();
    c.globalAlpha = a;
    c.translate(W / 2, cardY + cardH / 2);
    c.scale(cardPop, cardPop);
    c.translate(-W / 2, -(cardY + cardH / 2));
    drawPanel(c, cardX, cardY, cardW, cardH, 16);
    var br = lay.compact ? 17 : 22;
    var bcx = cardX + (lay.compact ? 30 : 38);
    var bcy = cardY + cardH / 2;
    fillCircle(c, bcx, bcy, br, line.color);
    c.strokeStyle = 'rgba(255,255,255,0.9)';
    c.lineWidth = 2;
    c.beginPath();
    c.arc(bcx, bcy, br, 0, TAU);
    c.stroke();
    c.fillStyle = line.fg;
    c.font = '800 ' + (line.num > 0 && String(line.num).length > 1 ? br * 0.82 : br * 1.0) + 'px ' + FONT;
    c.textAlign = 'center';
    c.textBaseline = 'middle';
    c.fillText(line.num > 0 ? String(line.num) : '·', bcx, bcy + 1);
    var txL = bcx + br + 12;
    c.textAlign = 'left';
    c.fillStyle = COLORS.fg;
    c.font = '700 ' + (lay.compact ? 14 : 17) + 'px ' + FONT;
    c.fillText(line.displayName, txL, cardY + (lay.compact ? 16 : 23));
    c.fillStyle = COLORS.muted;
    c.font = '600 ' + (lay.compact ? 10 : 12) + 'px ' + FONT;
    c.fillText(line.tag, txL, cardY + (lay.compact ? 34 : 46), cardW - (txL - cardX) - 12);
    if (!lay.compact && line.route) {
      c.fillStyle = COLORS.muted;
      c.font = '500 11px ' + FONT;
      c.fillText('线路：' + line.route, txL, cardY + 70, cardW - (txL - cardX) - 12);
    }
    c.restore();

    // 墙面线路图（卡片与鹈鹕之间）
    var mapTop = cardY + cardH;
    var riderTop = lay.gy - lay.riderH;
    var space = riderTop - mapTop;
    if (space > 46 && line.route) {
      var mapY = mapTop + Math.max(26, Math.min(space * 0.45, 62));
      var lx0 = 48;
      var lx1 = W - 48;
      c.save();
      c.globalAlpha = a;
      var mapPop = easeOutCubic(clamp01(q / 0.38));
      c.strokeStyle = line.color;
      c.lineWidth = Math.max(5, Math.min(8, d * 0.22));
      c.lineCap = 'round';
      c.beginPath();
      c.moveTo(lx0, mapY);
      c.lineTo(lerp(lx0, lx1, mapPop), mapY);
      c.stroke();
      for (var k = 0; k < 5; k++) {
        var dxp = lx0 + (lx1 - lx0) * (k / 4);
        var dotA = clamp01((q - 0.08 - k * 0.07) / 0.22);
        if (dotA <= 0) { continue; }
        var dr = 6.5 * easeOutBack(dotA);
        fillCircle(c, dxp, mapY, dr, '#FFFDF8');
        c.strokeStyle = line.color;
        c.lineWidth = 3;
        c.beginPath();
        c.arc(dxp, mapY, dr, 0, TAU);
        c.stroke();
      }
      c.fillStyle = COLORS.fg;
      c.textBaseline = 'middle';
      c.font = '700 ' + (lay.compact ? 10 : 12) + 'px ' + FONT;
      var routeParts = line.route.split(/ [↔↻] /);
      if (routeParts.length === 2) {
        c.textAlign = 'left';
        c.fillText(routeParts[0], 20, mapY - 20, W * 0.42);
        c.textAlign = 'right';
        c.fillText(routeParts[1], W - 20, mapY - 20, W * 0.42);
      }
      c.restore();
    }

    // 高架小火车：逐条线路驶入 → 停留 → 驶出
    var trackY = lay.gy - Math.max(40, lay.riderH * 0.32);
    var carH = Math.max(34, Math.min(66, lay.riderH * 0.42));
    var carW = Math.max(84, Math.min(132, W * 0.27));
    var trainW = carW * 3 + 16;
    var inP = easeOutCubic(clamp01(q / 0.24));
    var outP = easeInCubic(clamp01((q - 0.8) / 0.2));
    var restX = W * 0.5 - trainW * 0.5 + carW * 0.08;
    var tx;
    if (q < 0.24) {
      tx = lerp(W + 20, restX, inP);
    } else if (q > 0.8) {
      tx = lerp(restX, -trainW - 20, outP);
    } else {
      tx = restX - (q - 0.24) * 18;
    }
    c.save();
    c.globalAlpha = a;
    drawMetroTrain(c, tx, trackY, carW, carH, line, t);
    c.restore();
  }

  // ---------------- 阶段编排 ----------------

  function buildTravelNarration(extras) {
    var parts = [];
    if (extras.cities.length > 0) { parts.push('你还去过了' + extras.cities.length + '座城市'); }
    if (extras.subwayTrips > 0) { parts.push('坐了' + extras.subwayTrips + '次地铁'); }
    if (extras.busTrips > 0) { parts.push('坐了' + extras.busTrips + '次公交车'); }
    return parts.join('，');
  }

  function buildGrowthNarration(extras) {
    var parts = [];
    if (extras.heightStartCm > 0 && extras.heightEndCm > 0) {
      parts.push('身高从' + fmtDec(extras.heightStartCm) + '厘米长到了' + fmtDec(extras.heightEndCm) + '厘米');
    }
    if (extras.weightStartKg > 0 && extras.weightEndKg > 0) {
      parts.push('体重从' + fmtDec(extras.weightStartKg) + '公斤长到了' + fmtDec(extras.weightEndKg) + '公斤');
    }
    return parts.join('，');
  }

  function mathSkillLearnedText(skill) {
    if (skill.hasTrackDetail && skill.trackLabel) {
      var label = skill.trackLabel
        .replace(/进位\/退位/g, '进位、退位')
        .replace(/不进位\/不退位/g, '不进位、不退位')
        .replace(/不进位\/退位/g, '不进位、退位');
      return skill.label + '学会了' + label + '的题';
    }
    if (skill.level >= 5) { return skill.label + '已经学得很精啦'; }
    if (skill.level >= 3) { return skill.label + '已经掌握得不错啦'; }
    if (skill.level >= 1) { return skill.label + '已经开始学了'; }
    return skill.label + '还没开始';
  }

  function clockLearnedText(skill) {
    if (skill.hasTrackDetail && skill.trackLabel) {
      var t = skill.trackLabel;
      if (t.indexOf('临近') >= 0) { return '认识时间，已经会看快几分、慢几分的钟点啦'; }
      if (t.indexOf('5 分') >= 0 || t.indexOf('5分') >= 0) { return '认识时间，已经会看钟表上的分钟刻度啦'; }
      if (t.indexOf('半点') >= 0) { return '认识时间，已经会看整点和半点啦'; }
      if (t.indexOf('整点') >= 0) { return '认识时间，已经会看整点啦'; }
      return '认识时间，学会了' + t;
    }
    if (skill.level >= 5) { return '认识时间已经很熟练啦'; }
    if (skill.level >= 3) { return '认识时间，已经会看钟表上的时间啦'; }
    if (skill.level >= 1) { return '认识时间，开始学会看钟表啦'; }
    return '认识时间还没开始';
  }

  function shapeLearnedText(skill) {
    if (skill.hasTrackDetail && skill.trackLabel) {
      var t = skill.trackLabel;
      if (t.indexOf('认') >= 0) { return '认识形状，学会了认圆形、三角形、正方形这些图形'; }
      if (t.indexOf('数角') >= 0) {
        return t.indexOf('5') >= 0 ? '认识形状，学会了数五边形的角' : '认识形状，学会了数图形的角';
      }
      if (t.indexOf('数边') >= 0) {
        return t.indexOf('5') >= 0 ? '认识形状，学会了数五边形的边' : '认识形状，学会了数图形的边';
      }
      return '认识形状，学会了' + t;
    }
    if (skill.level >= 5) { return '认识形状已经很熟练啦'; }
    if (skill.level >= 3) { return '认识形状，会认图形、也会数边和角啦'; }
    if (skill.level >= 1) { return '认识形状，认识了好多新图形'; }
    return '认识形状还没开始';
  }

  function buildMathNarration(payload, mathProg) {
    var add = findMathSkill(payload, 'add');
    var sub = findMathSkill(payload, 'sub');
    var text = '数学小达人！' + mathSkillLearnedText(add) + '；' + mathSkillLearnedText(sub);
    if (mathProg.activityCount > 0) {
      if (mathProg.delta > 0) {
        text += '。下半年比上半年多练了' + mathProg.delta + '次，越来越熟练';
      } else if (mathProg.delta === 0) {
        text += '。这一年一共练了' + mathProg.activityCount + '次，很坚持';
      } else {
        text += '。下半年也坚持练了' + mathProg.secondHalfCount + '次';
      }
    }
    return text;
  }

  function buildEnglishNarration(progress) {
    var parts = ['英语进步啦'];
    if (progress.activityCount > 0) {
      if (progress.delta > 0) { parts.push('下半年比上半年多练了' + progress.delta + '次'); }
      else if (progress.delta === 0) { parts.push('这一年一共练了' + progress.activityCount + '次'); }
      else { parts.push('下半年也坚持练了' + progress.secondHalfCount + '次'); }
    }
    if (progress.masteredCount > 0) { parts.push('已经掌握了' + progress.masteredCount + '个单词和句子'); }
    else if (progress.practicedCount > 0) { parts.push('练过' + progress.practicedCount + '个单词和句子'); }
    else if (progress.itemCount > 0) { parts.push('接触过' + progress.itemCount + '个新单词'); }
    return parts.join('，') + '，继续加油';
  }

  function buildChineseNarration(progress) {
    var parts = ['语文也很棒'];
    if (progress.activityCount > 0) {
      if (progress.delta > 0) { parts.push('下半年比上半年多练了' + progress.delta + '次'); }
      else if (progress.delta === 0) { parts.push('这一年一共练了' + progress.activityCount + '次'); }
      else { parts.push('下半年也坚持练了' + progress.secondHalfCount + '次'); }
    }
    if (progress.masteredCount > 0) { parts.push('已经掌握了' + progress.masteredCount + '个汉字和词语'); }
    else if (progress.practicedCount > 0) { parts.push('练过' + progress.practicedCount + '个汉字和词语'); }
    else if (progress.itemCount > 0) { parts.push('接触过' + progress.itemCount + '个新字词'); }
    return parts.join('，') + '，继续加油';
  }

  function buildStages(payload) {
    var name = (payload.childName || '').trim() || '小朋友';
    var learning = payload.learning;
    var stages = [];
    stages.push({
      id: 'start', duration: 3.8, dark: false,
      narration: name + '，这是你的这一年',
      drawBg: drawStartBg, drawOverlay: drawStartOverlay
    });
    stages.push({
      id: 'learning', duration: 8.5, dark: false,
      narration: '这一年，你学习了' + learning.learningDays + '天，得到了' + learning.totalStars + '颗星星',
      drawBg: drawLearningBg, drawOverlay: drawLearningOverlay
    });
    if (payload.hasMath) {
      var add = findMathSkill(payload, 'add');
      var sub = findMathSkill(payload, 'sub');
      var clockSkill = findMathSkill(payload, 'clock');
      var shapeSkill = findMathSkill(payload, 'shape');
      var mathProg = findSubjectProgress(payload, 'math');
      stages.push({
        id: 'numbers', duration: 12, dark: false,
        narration: buildMathNarration(payload, mathProg),
        drawBg: drawNumbersBg, drawOverlay: drawNumbersOverlay
      });
      stages.push({
        id: 'clock', duration: 9.5, dark: true,
        narration: '时钟小镇！' + clockLearnedText(clockSkill),
        drawBg: drawClockBg, drawOverlay: drawClockOverlay
      });
      stages.push({
        id: 'shapes', duration: 9.5, dark: false,
        narration: '形状花园！' + shapeLearnedText(shapeSkill),
        drawBg: drawShapesBg, drawOverlay: drawShapesOverlay
      });
    }
    if (payload.hasEnglish) {
      var enProg = findSubjectProgress(payload, 'english');
      stages.push({
        id: 'english', duration: 10.5, dark: false,
        narration: buildEnglishNarration(enProg),
        drawBg: drawEnglishBg, drawOverlay: drawEnglishOverlay
      });
    }
    if (payload.hasChinese) {
      var zhProg = findSubjectProgress(payload, 'chinese');
      stages.push({
        id: 'chinese', duration: 10.5, dark: false,
        narration: buildChineseNarration(zhProg),
        drawBg: drawChineseBg, drawOverlay: drawChineseOverlay
      });
    }
    if (payload.hasTravel) {
      var cityCount = payload.extras.cities.length;
      var travelDur = cityCount > 0 ? Math.max(7.5, Math.min(16, 1.2 + cityCount * 2.7)) : 7.5;
      stages.push({
        id: 'travel', duration: travelDur, dark: false,
        narration: buildTravelNarration(payload.extras),
        drawBg: drawTravelBg, drawOverlay: drawTravelOverlay
      });
    }
    var metroLines = collectMetroLines(payload.extras);
    if (metroLines.length > 0) {
      var metroDur = Math.max(8, Math.min(15.5, metroLines.length * 1.75));
      stages.push({
        id: 'subway', duration: metroDur, dark: false,
        narration: buildSubwayNarration(metroLines),
        drawBg: drawSubwayBg, drawOverlay: drawSubwayOverlay
      });
    }
    if (payload.hasGrowth) {
      stages.push({
        id: 'growth', duration: 7.5, dark: false,
        narration: buildGrowthNarration(payload.extras),
        drawBg: drawGrowthBg, drawOverlay: drawGrowthOverlay
      });
    }
    stages.push({
      id: 'bike', duration: 8, dark: false,
      narration: '今年你还学会了骑自行车！从一开始需要辅助轮，到后来不用辅助轮，也能自己骑起来啦，真勇敢！',
      drawBg: drawBikeBg, drawOverlay: drawBikeOverlay
    });
    stages.push({
      id: 'ending', duration: 6.5, dark: true,
      narration: '明年也要开开心心学习哦',
      drawBg: drawEndingBg, drawOverlay: drawEndingOverlay
    });
    return stages;
  }

  // ---------------- 顶部控件 / 进度点 ----------------

  function drawControls(c, W, H, dark) {
    var cy = 48;
    var closeX = W - 34;
    var muteX = closeX - 54;
    var r = 20;
    var bg = dark ? 'rgba(255,248,239,0.18)' : 'rgba(36,33,28,0.08)';
    var ink = dark ? '#FFF8EF' : COLORS.fg;

    c.save();
    fillCircle(c, closeX, cy, r, bg);
    c.strokeStyle = ink;
    c.lineWidth = 2.2;
    c.lineCap = 'round';
    c.beginPath();
    c.moveTo(closeX - 6, cy - 6);
    c.lineTo(closeX + 6, cy + 6);
    c.moveTo(closeX + 6, cy - 6);
    c.lineTo(closeX - 6, cy + 6);
    c.stroke();
    state.hitClose = { cx: closeX, cy: cy, r: r + 10 };

    fillCircle(c, muteX, cy, r, bg);
    c.fillStyle = ink;
    c.beginPath();
    c.moveTo(muteX - 10, cy - 4);
    c.lineTo(muteX - 4, cy - 4);
    c.lineTo(muteX + 2, cy - 10);
    c.lineTo(muteX + 2, cy + 10);
    c.lineTo(muteX - 4, cy + 4);
    c.lineTo(muteX - 10, cy + 4);
    c.closePath();
    c.fill();
    c.strokeStyle = ink;
    c.lineWidth = 2;
    c.lineCap = 'round';
    if (audio.muted) {
      c.beginPath();
      c.moveTo(muteX + 6, cy - 5);
      c.lineTo(muteX + 14, cy + 5);
      c.moveTo(muteX + 14, cy - 5);
      c.lineTo(muteX + 6, cy + 5);
      c.stroke();
    } else {
      c.beginPath();
      c.arc(muteX + 2, cy, 6, -Math.PI / 3, Math.PI / 3);
      c.stroke();
      c.beginPath();
      c.arc(muteX + 2, cy, 11, -Math.PI / 3, Math.PI / 3);
      c.stroke();
    }
    state.hitMute = { cx: muteX, cy: cy, r: r + 10 };
    c.restore();
  }

  function drawProgressDots(c, W, H, dark) {
    var n = state.stages.length;
    if (n <= 1) { return; }
    var gap = 14;
    var total = (n - 1) * gap;
    var x0 = W / 2 - total / 2;
    var y = H - 16;
    c.save();
    for (var i = 0; i < n; i++) {
      var active = i === state.stageIndex;
      if (active) {
        rr(c, x0 + i * gap - 7, y - 3, 14, 6, 3);
        c.fillStyle = dark ? '#FFF8EF' : COLORS.fg;
        c.fill();
      } else {
        fillCircle(c, x0 + i * gap, y, 3, dark ? 'rgba(255,248,239,0.4)' : 'rgba(36,33,28,0.25)');
      }
    }
    c.restore();
  }

  // ---------------- 场景切换 / 主循环 ----------------

  function currentStage() {
    return state.stages[state.stageIndex] || null;
  }

  function goStage(index) {
    if (index < 0 || index >= state.stages.length) { return; }
    audio.stopSpeak();
    state.stageIndex = index;
    state.stageElapsed = 0;
    state.speechWait = 0;
    state.hitReplay = null;
    var stage = currentStage();
    if (stage && stage.narration) {
      audio.speak(stage.narration);
    }
  }

  function skip() {
    if (state.stageIndex < state.stages.length - 1) {
      goStage(state.stageIndex + 1);
    }
  }

  function restart() {
    goStage(0);
  }

  function resize() {
    state.W = state.debugW > 0 ? state.debugW : window.innerWidth;
    state.H = state.debugH > 0 ? state.debugH : window.innerHeight;
    state.dpr = Math.min(window.devicePixelRatio || 1, 2);
    canvas.width = Math.round(state.W * state.dpr);
    canvas.height = Math.round(state.H * state.dpr);
    canvas.style.width = state.W + 'px';
    canvas.style.height = state.H + 'px';
  }

  function render() {
    var W = state.W;
    var H = state.H;
    var lay = getLayout(W, H);
    ctx.setTransform(state.dpr, 0, 0, state.dpr, 0, 0);
    ctx.clearRect(0, 0, W, H);
    state.hitReplay = null;
    var idx = state.stageIndex;
    var stages = state.stages;
    var cur = stages[idx];
    if (!cur) { return; }
    var st = state.stageElapsed;
    var gT = state.globalT;
    var dist = state.rideDist;

    if (idx > 0 && st < TRANSITION_SEC) {
      var prev = stages[idx - 1];
      ctx.save();
      prev.drawBg(ctx, prev.duration, gT, W, H, dist, lay);
      ctx.restore();
      var a = easeInOutCubic(st / TRANSITION_SEC);
      ctx.save();
      ctx.globalAlpha = a;
      cur.drawBg(ctx, st, gT, W, H, dist, lay);
      ctx.restore();
      cur.drawOverlay(ctx, st, gT, W, H, lay, a);
    } else {
      cur.drawBg(ctx, st, gT, W, H, dist, lay);
      var overlayA = idx > 0 ? clamp01((st - 0.1) / 0.5) : 1;
      cur.drawOverlay(ctx, st, gT, W, H, lay, overlayA);
    }

    drawPelicanRider(ctx, gT, dist, lay.riderX, lay.gy, lay.riderH / 340);
    drawControls(ctx, W, H, cur.dark);
    drawProgressDots(ctx, W, H, cur.dark);
  }

  function frame(ts) {
    if (!state.running) { return; }
    requestAnimationFrame(frame);
    if (!state.lastTs) { state.lastTs = ts; }
    var dt = Math.min(0.05, Math.max(0, (ts - state.lastTs) / 1000));
    state.lastTs = ts;
    if (!state.hidden && !state.paused) {
      state.globalT += dt;
      var lay = getLayout(state.W, state.H);
      var stage = currentStage();
      var factor = (stage && stage.id === 'ending') ? 0.35 : 1;
      state.rideDist += dt * lay.speed * factor;
      state.stageElapsed += dt;
      if (stage) {
        if (state.stageIndex < state.stages.length - 1 && state.stageElapsed >= stage.duration) {
          // 旁白没读完就先停在当前画面，读完后（或等待超时兜底）再进下一幕
          var speechActive = audio.speaking && !audio.muted;
          if (speechActive && state.speechWait < MAX_SPEECH_WAIT_SEC) {
            state.stageElapsed = stage.duration;
            state.speechWait += dt;
          } else {
            goStage(state.stageIndex + 1);
          }
        } else if (state.stageElapsed > stage.duration) {
          state.stageElapsed = stage.duration;
        }
      }
    }
    render();
  }

  // ---------------- 输入 ----------------

  function hitCircle(circle, x, y) {
    if (!circle) { return false; }
    var dx = x - circle.cx;
    var dy = y - circle.cy;
    return dx * dx + dy * dy <= circle.r * circle.r;
  }

  function hitRect(rect, x, y) {
    if (!rect) { return false; }
    return x >= rect.x && x <= rect.x + rect.w && y >= rect.y && y <= rect.y + rect.h;
  }

  function pointerPos(ev) {
    var rect = canvas.getBoundingClientRect();
    return { x: ev.clientX - rect.left, y: ev.clientY - rect.top };
  }

  function onPointerDown(ev) {
    ev.preventDefault();
    var pos = pointerPos(ev);
    if (hitCircle(state.hitClose, pos.x, pos.y)) {
      audio.stopSpeak();
      var b = nativeBridge();
      if (b) {
        try { b.close(); } catch (e) { /* ignore */ }
      }
      return;
    }
    if (hitCircle(state.hitMute, pos.x, pos.y)) {
      audio.toggleMute();
      return;
    }
    if (state.hitReplay && hitRect(state.hitReplay, pos.x, pos.y)) {
      restart();
      return;
    }
    skip();
  }

  function onVisibilityChange() {
    state.hidden = document.hidden;
    if (state.hidden) {
      audio.stopSpeak();
    } else {
      state.lastTs = 0;
      var stage = currentStage();
      if (stage && stage.narration && !audio.muted) {
        audio.speak(stage.narration);
      }
    }
  }

  // ---------------- 启动 ----------------

  function loadYearbookPhotos() {
    if (typeof Image === 'undefined') { return; }
    var paths = {
      before: './photos/growth_before.jpg',
      after: './photos/growth_after.jpg'
    };
    var keys = ['before', 'after'];
    for (var i = 0; i < keys.length; i++) {
      try {
        var img = new Image();
        img.src = paths[keys[i]];
        state.photos[keys[i]] = img;
      } catch (e) {
        // ignore
      }
    }
  }

  function boot() {
    canvas = document.getElementById('stage');
    if (!canvas) { return; }
    ctx = canvas.getContext('2d');
    if (typeof window.YearbookNativeBridge === 'undefined' && typeof location !== 'undefined' && location.search) {
      var wm = /[?&]w=(\d+)/.exec(location.search);
      var hm = /[?&]h=(\d+)/.exec(location.search);
      if (wm) { state.debugW = parseInt(wm[1], 10) || 0; }
      if (hm) { state.debugH = parseInt(hm[1], 10) || 0; }
    }
    resize();
    loadYearbookPhotos();
    window.addEventListener('resize', resize);
    canvas.addEventListener('pointerdown', onPointerDown, { passive: false });
    document.addEventListener('visibilitychange', onVisibilityChange);

    loadPayload().then(function (payload) {
      state.payload = payload;
      state.stages = buildStages(payload);
      state.globalT = 0;
      state.rideDist = 0;
      var startIdx = 0;
      var startAt = 0;
      // 桌面预览调试参数（仅无桥时生效）：?stage=numbers&at=5 直接跳到某阶段某一时刻
      if (typeof window.YearbookNativeBridge === 'undefined' && typeof location !== 'undefined' && location.search) {
        var sm = /[?&]stage=([a-z]+)/.exec(location.search);
        if (sm) {
          for (var si = 0; si < state.stages.length; si++) {
            if (state.stages[si].id === sm[1]) { startIdx = si; }
          }
        }
        var tm = /[?&]at=([0-9.]+)/.exec(location.search);
        if (tm) { startAt = parseFloat(tm[1]) || 0; }
      }
      goStage(startIdx);
      if (startAt > 0) {
        state.stageElapsed = startAt;
        state.globalT = startAt;
        state.rideDist = startAt * 180;
      }
      state.lastTs = 0;
      state.running = true;
      requestAnimationFrame(frame);
    });
  }

  window.YearbookApp = {
    restart: restart,
    skip: skip,
    getState: function () {
      var stage = currentStage();
      return {
        sceneIndex: state.stageIndex,
        sceneId: stage ? stage.id : '',
        paused: state.paused,
        muted: audio.muted,
        speaking: audio.speaking
      };
    }
  };

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', boot);
  } else {
    boot();
  }
})();
