/*
 * character-app.js —— 3D 人物页面逻辑（经典脚本，ES5 写法）
 *
 * 三类单词：身体 body / 动作 action / 表情 expression。
 * 老师（原生卡片）就绪后调用 CharacterApp.start(mode, words)：先自动把 words 逐个演示一遍
 * （演示 + 朗读），然后交给孩子自己点。孩子点画布上的身体部位、点单词条都会切到对应单词。
 *
 * 原生桥：window.CharacterNativeBridge（speak / stopSpeak / onReady / onError / onSelect / onProgress）。
 * 页面从不假设桥存在，没有桥时在普通浏览器里也能用（发音退化为 speechSynthesis）。
 */
(function (global) {
  'use strict';

  var doc = global.document;
  var S = global.CharacterScene;
  var DATA = global.CHARACTER_DATA || { body: [], action: [], expression: [] };

  var MODES = ['body', 'action', 'expression'];
  var MODE_LABEL = { body: '身体', action: '动作', expression: '表情' };
  var STORAGE_KEY = 'character.learned.v1';
  var AUTOTEACH_MS = 3800;

  var mode = 'body';
  var selectedId = null;
  var learned = {};
  var focusWords = {};
  var queue = [];
  var queueTimer = 0;
  var booted = false;
  var sceneReady = false;
  var pendingStart = null;
  var pointerStart = null;
  var toastTimer = 0;

  // ------------------------------------------------------------------ 小工具
  function $(id) {
    return doc.getElementById(id);
  }

  function setText(id, text) {
    var el = $(id);
    if (el) el.textContent = text;
  }

  function bridgeCall(name, args) {
    var b = global.CharacterNativeBridge;
    if (b && typeof b[name] === 'function') {
      try { return b[name].apply(b, args || []); } catch (e) { /* ignore */ }
    }
    return null;
  }

  var all = [];
  var byId = {};
  (function buildIndex() {
    for (var m = 0; m < MODES.length; m++) {
      var list = DATA[MODES[m]] || [];
      for (var i = 0; i < list.length; i++) {
        var w = list[i];
        var entry = { id: w.id, en: w.en, zh: w.zh, mode: MODES[m], action: w.action, expression: w.expression, wear: w.wear };
        all.push(entry);
        byId[w.id] = entry;
      }
    }
  })();

  function wordsOf(m) {
    return DATA[m] || [];
  }

  function learnedIds() {
    var ids = [];
    for (var id in learned) if (learned[id]) ids.push(id);
    return ids;
  }

  function loadLearned() {
    try {
      var raw = global.localStorage.getItem(STORAGE_KEY);
      if (!raw) return;
      var arr = JSON.parse(raw);
      if (Array.isArray(arr)) {
        for (var i = 0; i < arr.length; i++) {
          if (typeof arr[i] === 'string' && byId[arr[i]]) learned[arr[i]] = true;
        }
      }
    } catch (e) { /* ignore */ }
  }

  function saveLearned() {
    try { global.localStorage.setItem(STORAGE_KEY, JSON.stringify(learnedIds())); } catch (e) { /* ignore */ }
  }

  function toast(text) {
    var el = $('sceneToast');
    if (!el) return;
    el.textContent = text;
    el.classList.add('show');
    if (toastTimer) global.clearTimeout(toastTimer);
    toastTimer = global.setTimeout(function () { el.classList.remove('show'); }, 1600);
  }

  // ------------------------------------------------------------------ 发音
  function speak(w) {
    if (!w) return;
    S.talk(1.4);
    var b = global.CharacterNativeBridge;
    if (b && typeof b.speak === 'function') {
      // 原生侧 speakWord 会先停掉上一句再念（先中文后英文），页面不用重复调 stopSpeak
      bridgeCall('speak', [w.en, w.zh]);
      return;
    }
    // 没有原生桥（桌面浏览器调试）：退化为浏览器自带的语音合成
    try {
      if (global.speechSynthesis && global.SpeechSynthesisUtterance) {
        global.speechSynthesis.cancel();
        var u = new global.SpeechSynthesisUtterance(w.en);
        u.lang = 'en-US';
        u.rate = 0.85;
        global.speechSynthesis.speak(u);
      }
    } catch (e) { /* ignore */ }
  }

  // ------------------------------------------------------------------ 渲染
  function buildModeTabs() {
    var host = $('modeTabs');
    if (!host) return;
    for (var i = 0; i < MODES.length; i++) {
      (function (m) {
        var b = doc.createElement('button');
        b.className = 'mode-tab';
        b.type = 'button';
        b.setAttribute('role', 'tab');
        b.setAttribute('data-mode', m);
        b.setAttribute('aria-selected', m === mode ? 'true' : 'false');
        b.textContent = MODE_LABEL[m];
        b.addEventListener('click', function () {
          stopQueue();
          setMode(m, true);
        });
        host.appendChild(b);
      })(MODES[i]);
    }
  }

  function syncModeTabs() {
    var tabs = doc.querySelectorAll('.mode-tab');
    for (var i = 0; i < tabs.length; i++) {
      tabs[i].setAttribute('aria-selected', tabs[i].getAttribute('data-mode') === mode ? 'true' : 'false');
    }
  }

  function renderChips() {
    var host = $('wordChips');
    if (!host) return;
    host.textContent = '';
    var list = wordsOf(mode);
    for (var i = 0; i < list.length; i++) {
      (function (w) {
        var b = doc.createElement('button');
        b.className = 'chip' + (learned[w.id] ? ' got' : '') + (focusWords[w.id] ? ' focus' : '');
        b.type = 'button';
        b.setAttribute('data-id', w.id);
        b.setAttribute('aria-pressed', w.id === selectedId ? 'true' : 'false');
        var strong = doc.createElement('strong');
        strong.textContent = w.en;
        var zh = doc.createElement('span');
        zh.textContent = w.zh;
        b.appendChild(strong);
        b.appendChild(zh);
        b.addEventListener('click', function () {
          stopQueue();
          select(w.id);
        });
        host.appendChild(b);
      })(list[i]);
    }
    var active = host.querySelector('[aria-pressed="true"]');
    if (active && active.scrollIntoView) {
      try { active.scrollIntoView({ block: 'nearest', inline: 'center' }); } catch (e) { /* ignore */ }
    }
  }

  function renderCard(w) {
    var card = $('wordCard');
    var empty = $('emptyState');
    if (!card) return;
    if (!w) {
      card.hidden = true;
      if (empty) empty.hidden = false;
      return;
    }
    card.hidden = false;
    if (empty) empty.hidden = true;
    var list = wordsOf(w.mode);
    var idx = 0;
    for (var i = 0; i < list.length; i++) if (list[i].id === w.id) idx = i;
    setText('cardCat', MODE_LABEL[w.mode]);
    setText('cardIndex', (idx + 1) + ' / ' + list.length);
    setText('cardWord', w.en);
    setText('cardZh', w.zh);
  }

  function updateCounts() {
    var total = all.length;
    var n = learnedIds().length;
    setText('panelCount', '已学 ' + n + ' / ' + total);
    setText('metaPill', '3 类 · ' + total + ' 个单词');
    setText('panelMode', MODE_LABEL[mode]);
    var peek = $('panelPeek');
    if (peek) {
      peek.textContent = n > 0 ? '已经学了 ' + n + ' 个单词，继续点一点小星吧。' : '点一点小星的身体、动作或表情，听一听英文。';
    }
  }

  // ------------------------------------------------------------------ 选词 / 演示
  function setMode(m, pickFirst) {
    if (MODES.indexOf(m) < 0) m = 'body';
    mode = m;
    syncModeTabs();
    updateCounts();
    if (pickFirst) {
      var list = wordsOf(mode);
      selectedId = null;
      renderChips();
      renderCard(null);
      if (list.length) select(list[0].id, true);
    }
  }

  function markLearned(w) {
    if (learned[w.id]) return;
    learned[w.id] = true;
    saveLearned();
    bridgeCall('onProgress', [JSON.stringify(learnedIds())]);
  }

  function select(id, keepQueue) {
    var w = byId[id];
    if (!w) return;
    if (!keepQueue) stopQueue();
    if (w.mode !== mode) {
      mode = w.mode;
      syncModeTabs();
    }
    selectedId = id;
    if (w.mode === 'body') S.showBody(w);
    else if (w.mode === 'action') S.playAction(w);
    else S.showExpression(w);
    renderCard(w);
    renderChips();
    updateCounts();
    markLearned(w);
    bridgeCall('onSelect', [w.id, w.en]);
    speak(w);
  }

  function stepWord(delta) {
    var list = wordsOf(mode);
    if (!list.length) return;
    var idx = 0;
    for (var i = 0; i < list.length; i++) if (list[i].id === selectedId) idx = i;
    select(list[(idx + delta + list.length) % list.length].id);
  }

  // ------------------------------------------------------------------ 自动演示老师指定的词
  function stopQueue() {
    if (queueTimer) global.clearTimeout(queueTimer);
    queueTimer = 0;
    queue = [];
  }

  function nextInQueue() {
    queueTimer = 0;
    if (!queue.length) {
      toast('轮到你了，点一点小星试试');
      return;
    }
    select(queue.shift(), true);
    queueTimer = global.setTimeout(nextInQueue, AUTOTEACH_MS);
  }

  function start(m, words) {
    if (!sceneReady) { pendingStart = { mode: m, words: words }; return; }
    stopQueue();
    if (MODES.indexOf(m) < 0) m = 'body';
    if (typeof words === 'string') {
      try { words = JSON.parse(words); } catch (e) { words = []; }
    }
    if (!Array.isArray(words)) words = [];
    mode = m;
    syncModeTabs();
    queue = [];
    focusWords = {};
    for (var i = 0; i < words.length; i++) {
      var w = byId[String(words[i]).trim().toLowerCase()];
      if (w && w.mode === m && !focusWords[w.id]) {
        queue.push(w.id);
        focusWords[w.id] = true;
      }
    }
    updateCounts();
    if (queue.length) {
      nextInQueue();
    } else {
      var list = wordsOf(mode);
      renderChips();
      if (list.length) select(list[0].id, true);
    }
  }

  // ------------------------------------------------------------------ 指示标签（跟着被点亮的部位走）
  function updateLabel() {
    var el = $('partLabel');
    if (!el) return;
    var w = selectedId ? byId[selectedId] : null;
    if (!w || w.mode !== 'body' || !sceneReady) {
      if (!el.hidden) el.hidden = true;
      return;
    }
    var p = S.projectPart(w.id);
    if (!p) {
      if (!el.hidden) el.hidden = true;
      return;
    }
    if (el.textContent !== w.en) el.textContent = w.en;
    el.hidden = false;
    el.style.transform = 'translate(' + p.x.toFixed(1) + 'px,' + p.y.toFixed(1) + 'px) translate(-50%,-100%) translateY(-10px)';
  }

  // ------------------------------------------------------------------ 交互
  function wirePointer() {
    var canvas = $('stageCanvas');
    if (!canvas) return;
    canvas.addEventListener('pointerdown', function (e) {
      pointerStart = { x: e.clientX, y: e.clientY, t: Date.now() };
    });
    canvas.addEventListener('pointerup', function (e) {
      if (!pointerStart) return;
      var dx = e.clientX - pointerStart.x;
      var dy = e.clientY - pointerStart.y;
      var moved = Math.sqrt(dx * dx + dy * dy);
      var dt = Date.now() - pointerStart.t;
      pointerStart = null;
      if (moved > 8 || dt > 900) return;
      var part = S.pick(e.clientX, e.clientY);
      if (part && byId[part] && byId[part].mode === 'body') {
        select(part);
      } else if (mode !== 'body') {
        toast('点下面的单词条，看小星' + MODE_LABEL[mode]);
      } else {
        toast('这里没有单词，点一点小星的身体吧');
      }
    });
  }

  function wireUi() {
    function on(id, fn) {
      var el = $(id);
      if (el) el.addEventListener('click', fn);
    }
    on('cardSpeak', function () { speak(selectedId ? byId[selectedId] : null); });
    on('cardPrev', function () { stepWord(-1); });
    on('cardNext', function () { stepWord(1); });
    on('resetBtn', function () { S.resetView(); });
    on('failRetryBtn', function () { global.location.reload(); });
    on('panelToggle', function () {
      var panel = $('panel');
      if (!panel) return;
      var expanded = panel.getAttribute('data-state') === 'expanded';
      panel.setAttribute('data-state', expanded ? 'collapsed' : 'expanded');
      var btn = $('panelToggle');
      if (btn) btn.setAttribute('aria-expanded', expanded ? 'false' : 'true');
    });
  }

  // ------------------------------------------------------------------ 加载 / 失败
  function setLoadProgress(done, total) {
    var bar = $('loadBar');
    var text = $('loadText');
    if (bar) bar.style.width = (total > 0 ? Math.round(done / total * 100) : 0) + '%';
    if (text) text.textContent = done >= total ? '小星来啦…' : '正在叫醒小星…';
  }

  function showFail(reason) {
    var load = $('loadScreen');
    var fail = $('failCard');
    if (load) load.classList.add('done');
    if (fail) fail.hidden = false;
    var why = $('failReason');
    if (why) why.textContent = reason || 'unknown';
    bridgeCall('onError', [reason || 'unknown']);
  }

  function hideLoad() {
    var load = $('loadScreen');
    var fail = $('failCard');
    if (load) load.classList.add('done');
    if (fail) fail.hidden = true;
  }

  // ------------------------------------------------------------------ 启动
  function boot() {
    if (booted) return;
    booted = true;
    loadLearned();
    buildModeTabs();
    renderChips();
    renderCard(null);
    updateCounts();
    wirePointer();
    wireUi();

    try {
      S.init();
    } catch (e) {
      showFail('webgl: ' + (e && e.message ? e.message : e));
      return;
    }

    S.load(setLoadProgress, function onReady() {
      sceneReady = true;
      S.setOnFrame(updateLabel);
      S.start();
      hideLoad();
      // 有原生桥时不自动选词：原生卡片就绪后会调用 start(mode, words)，由它决定先教哪个词，
      // 免得页面一加载就抢着念一遍「头 head」。没有桥（桌面浏览器调试）才自己演示第一个词。
      setMode(mode, false);
      if (!global.CharacterNativeBridge) global.setTimeout(function () { setMode(mode, true); }, 600);
      bridgeCall('onProgress', [JSON.stringify(learnedIds())]);
      bridgeCall('onReady', []);
      if (pendingStart) {
        var p = pendingStart;
        pendingStart = null;
        start(p.mode, p.words);
      }
    }, function onError(reason) {
      showFail(reason);
    });
  }

  function setHostMode(on) {
    doc.body.classList.toggle('host', !!on);
  }

  global.CharacterApp = {
    boot: boot,
    setHostMode: setHostMode,
    start: start,
    select: select,
    resetView: function () { S.resetView(); },
    stats: function () { return S.stats(); }
  };

  if (doc.readyState === 'loading') doc.addEventListener('DOMContentLoaded', boot);
  else boot();
})(typeof window !== 'undefined' ? window : globalThis);
