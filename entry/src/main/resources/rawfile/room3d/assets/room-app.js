// 小词屋 2.0 —— 界面与教学交互层
// 只做 DOM/状态；3D 由 room-scene.js 负责。对外暴露 window.WordRoomApp 供原生桥调用。
(function (global) {
  'use strict';

  var doc = global.document;
  var DATA = global.WordRoomData;
  var LAYOUT = global.WordRoomLayout;

  var state = {
    room: 'overview',
    floor: 'all',
    selectedId: null,
    discovered: {},
    labelsOn: false,
    autoSpeak: true,
    vocabFilter: 'all',
    vocabQuery: ''
  };

  var DOM = {};
  var scene = null;
  var pendingRoom = '';   // 场景就绪前先记下要落的视角
  var words = [];
  var byId = {};
  var categoryOf = {};

  // ---------- 分类（按房间聚合，教学上更直观）----------
  var CATEGORIES = {
    kitchen: { label: '厨房', color: '#7BA05B' },
    dining: { label: '餐厅', color: '#C9803F' },
    living: { label: '客厅', color: '#D98E5A' },
    stairs: { label: '楼梯', color: '#8E8A7E' },
    master: { label: '主卧', color: '#7D9BB8' },
    bath: { label: '浴室', color: '#6FA8AE' },
    study: { label: '书房', color: '#8A7A62' }
  };

  // ---------- 原生桥 ----------
  function bridgeCall(name) {
    var b = global.RoomNativeBridge;
    if (!b || typeof b[name] !== 'function') return null;
    try {
      return b[name].apply(b, Array.prototype.slice.call(arguments, 1));
    } catch (e) {
      return null;
    }
  }

  function speak(text, zh) {
    bridgeCall('speak', text || '', zh || '');
  }

  function stopSpeak() {
    bridgeCall('stopSpeak');
  }

  // ---------- 持久化 ----------
  function loadProgress() {
    try {
      var raw = global.sessionStorage && global.sessionStorage.getItem(DATA.storageKey);
      if (!raw) return;
      var arr = JSON.parse(raw);
      if (Array.isArray(arr)) {
        arr.forEach(function (id) {
          if (byId[id]) state.discovered[id] = 1;
        });
      }
    } catch (e) {}
  }

  function saveProgress() {
    try {
      if (global.sessionStorage) {
        global.sessionStorage.setItem(DATA.storageKey, JSON.stringify(Object.keys(state.discovered)));
      }
    } catch (e) {}
    bridgeCall('onProgress', JSON.stringify(Object.keys(state.discovered)));
  }

  // ---------- 视图 ----------
  function roomFloor(id) {
    var r = DATA.rooms[id];
    return r ? (r.floor || 1) : 1;
  }

  function wordsInRoom(room) {
    if (room === 'overview') return words;
    if (room === 'floor1') return words.filter(function (w) { return roomFloor(w.room) === 1; });
    if (room === 'floor2') return words.filter(function (w) { return roomFloor(w.room) === 2; });
    return words.filter(function (w) { return w.room === room; });
  }

  function wordOf(id) { return byId[id] || null; }

  function syncFloorButtons() {
    if (!DOM.floorTabs) return;
    Array.prototype.forEach.call(DOM.floorTabs.querySelectorAll('[data-floor]'), function (btn) {
      var on = btn.getAttribute('data-floor') === state.floor;
      btn.classList.toggle('is-active', on);
      btn.setAttribute('aria-pressed', on ? 'true' : 'false');
    });
  }

  function setFloor(floor, keepView) {
    if (floor !== 'all' && floor !== '1' && floor !== '2') return;
    if (global.ModelPlay) global.ModelPlay.close();
    state.floor = floor;
    if (scene) {
      scene.setFloors(floor !== '2', floor !== '1');
      scene.unmark();
    }
    syncFloorButtons();
    if (!keepView) {
      if (floor === 'all') {
        state.room = 'overview';
        if (scene) scene.applyView('overview');
      } else {
        state.room = 'floor' + floor;
        if (scene) scene.applyView('floor' + floor);
      }
      setRoomTabActive();
    }
    updatePanel();
    updateStageMeta();
    hideHover();
  }

  function setRoom(roomId) {
    if (roomId !== 'overview' && !DATA.rooms[roomId]) return;
    if (global.ModelPlay) global.ModelPlay.close();
    state.room = roomId;
    var floor = roomId === 'overview' ? 'all' : String(roomFloor(roomId));
    state.floor = floor;
    if (scene) {
      scene.setFloors(floor !== '2', floor !== '1');
      scene.unmark();
      scene.applyView(roomId);
    }
    syncFloorButtons();

    Array.prototype.forEach.call(DOM.roomTabs.querySelectorAll('[data-room]'), function (btn) {
      var on = btn.getAttribute('data-room') === roomId;
      btn.classList.toggle('is-active', on);
      btn.setAttribute('aria-selected', on ? 'true' : 'false');
    });

    updatePanel();
    updateStageMeta();
    hideHover();
  }

  function updateStageMeta() {
    var list = wordsInRoom(state.room);
    var done = list.filter(function (w) { return state.discovered[w.id]; }).length;
    setText(DOM.sceneCount, String(list.length));
    setText(DOM.sceneDone, String(done));
    var label = state.room === 'overview' ? '全屋 · 两层'
      : (state.room === 'floor1' ? '一层 · 起居'
        : (state.room === 'floor2' ? '二层 · 卧室' : DATA.rooms[state.room].label));
    setText(DOM.sceneEyebrow, label);
    setText(DOM.sceneHeading, state.room === 'overview' ? 'Open Plan 全屋'
      : (state.room === 'floor1' ? '一层 3D 探索'
        : (state.room === 'floor2' ? '二层 3D 探索' : DATA.rooms[state.room].label + ' 3D 探索')));
    setText(DOM.sceneSize, '12.0m × 10.0m · 两层');
  }

  // ---------- 单词卡 ----------
  function selectWord(id) {
    var w = wordOf(id);
    if (!w) return;
    // 如果单词所在房间与当前视图不同，先切过去
    if (state.room !== 'overview' && w.room !== state.room) {
      setRoom(w.room);
    }
    state.selectedId = id;
    if (!state.discovered[id]) {
      state.discovered[id] = 1;
      saveProgress();
    }
    renderWordCard(w);
    updatePanel();
    hideHover();
    bridgeCall('onSelect', id, w.word);
    if (state.autoSpeak) speak(w.word, w.zh);
  }

  function renderWordCard(w) {
    DOM.wordView.hidden = false;
    DOM.welcomeView.hidden = true;
    var cat = CATEGORIES[w.room] || { label: '房间' };
    setText(DOM.wordCategory, cat.label);
    setText(DOM.wordIndex, String(words.indexOf(w) + 1).padStart(2, '0') + ' / ' + words.length);
    setText(DOM.wordEnglish, w.word);
    setText(DOM.wordPhonetic, w.phonetic);
    setText(DOM.wordZh, w.zh);
    setText(DOM.wordDefinition, w.kidDefinition);
    setText(DOM.wordExample, w.example);
    if (DOM.playModelButton) {
      DOM.playModelButton.hidden = !(global.ModelPlay && global.ModelPlay.has(w.part));
    }
    DOM.closeWord.hidden = false;
    setText(DOM.progressCount, String(Object.keys(state.discovered).length));
  }

  function closeWord() {
    state.selectedId = null;
    DOM.wordView.hidden = true;
    DOM.welcomeView.hidden = false;
    DOM.closeWord.hidden = true;
    if (scene) scene.unmark();
    if (global.ModelPlay) global.ModelPlay.close();
    stopSpeak();
    updatePanel();
  }

  // ---------- 学习面板 ----------
  function updatePanel() {
    var total = words.length;
    var done = Object.keys(state.discovered).length;
    setText(DOM.panelCount, done + ' / ' + total);
    setText(DOM.progressCount, String(done));
    setText(DOM.welcomeCount, String(done));
    renderDotGrid();
    renderRoomStats();
    renderPassport();
  }

  function renderDotGrid() {
    if (!DOM.dotGrid) return;
    if (DOM.dotGrid.childElementCount === words.length) {
      var kids = DOM.dotGrid.children;
      for (var i = 0; i < words.length; i++) {
        kids[i].classList.toggle('is-on', !!state.discovered[words[i].id]);
      }
      return;
    }
    setHTML(DOM.dotGrid, '');
    words.forEach(function (w) {
      var d = doc.createElement('span');
      d.className = 'dot' + (state.discovered[w.id] ? ' is-on' : '');
      d.title = w.word;
      DOM.dotGrid.appendChild(d);
    });
  }

  function renderRoomStats() {
    if (!DOM.roomStats) return;
    setHTML(DOM.roomStats, '');
    DATA.roomOrder.forEach(function (rid) {
      var r = DATA.rooms[rid];
      var list = words.filter(function (w) { return w.room === rid; });
      if (!list.length) return;
      var done = list.filter(function (w) { return state.discovered[w.id]; }).length;
      var el = doc.createElement('button');
      el.type = 'button';
      el.className = 'room-stat';
      el.innerHTML = '<strong></strong><span></span><em></em>';
      el.querySelector('strong').textContent = String(list.length);
      el.querySelector('span').textContent = r.label;
      el.querySelector('em').textContent = done + '/' + list.length;
      el.addEventListener('click', function () { setRoom(rid); });
      DOM.roomStats.appendChild(el);
    });
  }

  function renderPassport() {
    if (!DOM.passportGrid) return;
    setHTML(DOM.passportGrid, '');
    var list = wordsInRoom(state.room);
    list.forEach(function (w) {
      var el = doc.createElement('button');
      el.type = 'button';
      el.className = 'passport-cell' + (state.discovered[w.id] ? ' is-on' : '');
      el.title = w.word;
      el.innerHTML = '<span></span>';
      el.querySelector('span').textContent = state.discovered[w.id] ? w.word : '?';
      el.addEventListener('click', function () {
        selectWord(w.id);
        if (scene) { scene.focusWord(w.id, 4.2); scene.marked(w.id); }
      });
      DOM.passportGrid.appendChild(el);
    });
    var done = list.filter(function (w) { return state.discovered[w.id]; }).length;
    setText(DOM.passportCount, done + ' / ' + list.length);
  }

  // ---------- 悬停提示 ----------
  function showHover(w) {
    if (!DOM.hoverChip || !w) return;
    setText(DOM.hoverChip, w.word);
    DOM.hoverChip.classList.add('is-on');
  }
  function hideHover() {
    if (DOM.hoverChip) DOM.hoverChip.classList.remove('is-on');
  }

  // ---------- 词汇表 ----------
  function openVocab() {
    DOM.glossaryModal.hidden = false;
    renderVocab();
    doc.body.classList.add('is-modal');
    bridgeCall('onMode', 'vocab');
  }
  function closeVocab() {
    DOM.glossaryModal.hidden = true;
    doc.body.classList.remove('is-modal');
  }

  function renderVocab() {
    var q = state.vocabQuery.trim().toLowerCase();
    var filter = state.vocabFilter;
    setHTML(DOM.vocabBody, '');
    var shown = 0;
    words.forEach(function (w) {
      if (filter !== 'all' && w.room !== filter) return;
      if (q && w.word.toLowerCase().indexOf(q) < 0 && w.zh.indexOf(q) < 0) return;
      shown++;
      var el = doc.createElement('button');
      el.type = 'button';
      el.className = 'vocab-row' + (state.discovered[w.id] ? ' is-on' : '');
      el.innerHTML = '<span class="vocab-word"></span><span class="vocab-zh"></span><span class="vocab-room"></span>';
      el.querySelector('.vocab-word').textContent = w.word;
      el.querySelector('.vocab-zh').textContent = w.zh;
      el.querySelector('.vocab-room').textContent = (CATEGORIES[w.room] || {}).label || '';
      el.addEventListener('click', function () {
        closeVocab();
        setRoom(w.room);
        selectWord(w.id);
        if (scene) { scene.focusWord(w.id, 4.0); scene.marked(w.id); }
      });
      DOM.vocabBody.appendChild(el);
    });
    DOM.vocabEmpty.hidden = shown > 0;
    setText(DOM.vocabEmpty, shown > 0 ? '' : '没有找到这个单词，换个词试试。');
  }

  function renderVocabFilters() {
    setHTML(DOM.vocabFilters, '');
    var all = doc.createElement('button');
    all.type = 'button';
    all.className = 'chip' + (state.vocabFilter === 'all' ? ' is-active' : '');
    all.textContent = '全部';
    all.addEventListener('click', function () { state.vocabFilter = 'all'; renderVocabFilters(); renderVocab(); });
    DOM.vocabFilters.appendChild(all);
    DATA.roomOrder.forEach(function (rid) {
      var r = DATA.rooms[rid];
      var n = words.filter(function (w) { return w.room === rid; }).length;
      if (!n) return;
      var b = doc.createElement('button');
      b.type = 'button';
      b.className = 'chip' + (state.vocabFilter === rid ? ' is-active' : '');
      b.textContent = r.label + ' ' + n;
      b.addEventListener('click', function () { state.vocabFilter = rid; renderVocabFilters(); renderVocab(); });
      DOM.vocabFilters.appendChild(b);
    });
  }

  // ---------- 单词卡按钮 ----------
  function stepWord(delta) {
    if (!state.selectedId) return;
    var list = wordsInRoom(state.room);
    var idx = list.findIndex(function (w) { return w.id === state.selectedId; });
    if (idx < 0) { list = words; idx = list.findIndex(function (w) { return w.id === state.selectedId; }); }
    if (idx < 0) return;
    var next = (idx + delta + list.length) % list.length;
    var w = list[next];
    selectWord(w.id);
    if (scene) { scene.focusWord(w.id, 4.2); scene.marked(w.id); }
  }

  // ---------- 引导层 ----------
  function query(name) {
    try {
      var m = global.location.search.match(new RegExp('[?&]' + name + '=([^&]+)'));
      return m ? decodeURIComponent(m[1]) : '';
    } catch (e) { return ''; }
  }

  function showOnboard() {
    // 调试/截图用：?nofirst=1 直接跳过引导
    if (query('nofirst') === '1') { hideOnboard(); return; }
    try {
      if (global.localStorage && global.localStorage.getItem(DATA.onboardKey) === '1') return;
    } catch (e) {}
    if (DOM.onboard) DOM.onboard.hidden = false;
  }
  function hideOnboard() {
    DOM.onboard.hidden = true;
    try { if (global.localStorage) global.localStorage.setItem(DATA.onboardKey, '1'); } catch (e) {}
  }

  // ---------- 提示 ----------
  var toastTimer = -1;
  function toast(msg) {
    setText(DOM.sceneToast, msg);
    DOM.sceneToast.classList.add('is-visible');
    if (toastTimer >= 0) clearTimeout(toastTimer);
    toastTimer = setTimeout(function () { DOM.sceneToast.classList.remove('is-visible'); }, 2200);
  }

  // ---------- 启动 ----------
  var DOM_IDS = [
    'stage', 'roomCanvas', 'labelLayer', 'labelToggle', 'resetView', 'vocabBtn',
    'sceneToast', 'loadScreen', 'loadText', 'failCard', 'retryBtn', 'failVocabBtn',
    'sceneEyebrow', 'sceneHeading', 'sceneSize', 'sceneCount', 'sceneDone',
    'panel', 'panelCount', 'progressCount', 'welcomeCount', 'welcomeView', 'wordView',
    'wordCategory', 'wordIndex', 'wordEnglish', 'wordPhonetic', 'wordZh',
    'wordDefinition', 'wordExample', 'pronounceButton', 'playModelButton', 'prevWord', 'nextWord',
    'wordNavIndex', 'closeWord', 'dotGrid', 'roomStats', 'passportGrid', 'passportCount',
    'glossaryModal', 'vocabBody', 'vocabFilters', 'vocabSearch', 'vocabEmpty',
    'closeGlossary', 'glossaryInline', 'onboard', 'onboardStart', 'hoverChip',
    'roomTabs', 'floorTabs', 'gestureHint'
  ];

  /** 启动时统一抓一遍节点；缺元素时不让整页挂掉。 */
  function cache() {
    DOM_IDS.forEach(function (id) {
      DOM[id] = doc.getElementById(id);
    });
    var missing = DOM_IDS.filter(function (id) { return !DOM[id]; });
    if (missing.length && global.console) {
      console.warn('room3d: missing nodes → ' + missing.join(', '));
    }
  }

  /** 空安全的文本写入：节点缺失时静默跳过，避免一个 id 打错就把整页拖死。 */
  function setText(el, value) {
    if (el) el.textContent = value;
  }
  function setHTML(el, value) {
    if (el) el.innerHTML = value;
  }

  function bindUI() {
    var tabs = doc.querySelectorAll('#roomTabs [data-room]');
    Array.prototype.forEach.call(tabs, function (btn) {
      btn.addEventListener('click', function () {
        setRoom(btn.getAttribute('data-room'));
      });
    });

    if (DOM.floorTabs) {
      Array.prototype.forEach.call(DOM.floorTabs.querySelectorAll('[data-floor]'), function (btn) {
        btn.addEventListener('click', function () {
          setFloor(btn.getAttribute('data-floor'), false);
        });
      });
    }

    DOM.labelToggle.addEventListener('click', function () {
      state.labelsOn = !state.labelsOn;
      DOM.labelToggle.setAttribute('aria-checked', state.labelsOn ? 'true' : 'false');
      DOM.labelToggle.classList.toggle('is-on', state.labelsOn);
      if (scene) scene.setLabels(state.labelsOn);
      toast(state.labelsOn ? '英文标签已打开' : '英文标签已关闭');
    });

    DOM.resetView.addEventListener('click', function () {
      if (scene) scene.applyView(state.room);
      toast('视角已重置');
    });

    DOM.vocabBtn.addEventListener('click', openVocab);
    DOM.glossaryInline.addEventListener('click', openVocab);
    DOM.closeGlossary.addEventListener('click', closeVocab);
    DOM.glossaryModal.addEventListener('click', function (ev) {
      if (ev.target === DOM.glossaryModal) closeVocab();
    });
    DOM.vocabSearch.addEventListener('input', function () {
      state.vocabQuery = DOM.vocabSearch.value;
      renderVocab();
    });

    DOM.pronounceButton.addEventListener('click', function () {
      var w = wordOf(state.selectedId);
      if (w) speak(w.word, w.zh);
    });
    if (DOM.playModelButton) {
      DOM.playModelButton.addEventListener('click', function () {
        var w = wordOf(state.selectedId);
        if (w && global.ModelPlay) global.ModelPlay.open(w);
      });
    }
    DOM.prevWord.addEventListener('click', function () { stepWord(-1); });
    DOM.nextWord.addEventListener('click', function () { stepWord(1); });
    DOM.closeWord.addEventListener('click', closeWord);

    DOM.onboardStart.addEventListener('click', hideOnboard);
    DOM.onboard.addEventListener('click', function (ev) {
      if (ev.target === DOM.onboard) hideOnboard();
    });

    DOM.retryBtn.addEventListener('click', function () { global.location.reload(); });
    DOM.failVocabBtn.addEventListener('click', openVocab);

    doc.addEventListener('keydown', function (ev) {
      if (ev.key === 'Escape') {
        if (!DOM.glossaryModal.hidden) { closeVocab(); return; }
        if (state.selectedId) { closeWord(); return; }
      }
      if (ev.key === 'ArrowLeft') stepWord(-1);
      if (ev.key === 'ArrowRight') stepWord(1);
    });

    global.addEventListener('resize', function () {
      if (scene) scene.resize();
    });
    doc.addEventListener('modelplayopen', function () { if (scene) scene.pause(); });
    doc.addEventListener('modelplayclose', function () { if (scene) scene.resume(); });
  }

  function setRoomTabActive() {
    Array.prototype.forEach.call(DOM.roomTabs.querySelectorAll('[data-room]'), function (btn) {
      var on = btn.getAttribute('data-room') === state.room;
      btn.classList.toggle('is-active', on);
      btn.setAttribute('aria-selected', on ? 'true' : 'false');
    });
  }

  function writeSelftest() {
    if (query('selftest') !== '1') return;
    var el = doc.getElementById('selftest');
    if (!el) return;
    if (scene && scene.applyView && scene.renderNow) {
      scene.applyView(state.room === 'overview' ? 'overview' : state.room, true);
      scene.renderNow();
    }
    var st = scene && scene.stats ? scene.stats() : {};
    el.setAttribute('data-ok', scene ? '1' : '0');
    el.setAttribute('data-words', String(words.length));
    el.setAttribute('data-draws', String(st.draws || 0));
    el.setAttribute('data-views', String(Object.keys(DATA.views).length));
    el.setAttribute('data-tabs', String(doc.querySelectorAll('#roomTabs [data-room]').length));
    el.setAttribute('data-ids', String(global.WordRoomApp.ids.length));
    el.setAttribute('data-floors', String((DATA.floors || []).length));
    el.setAttribute('data-floor', state.floor);
    el.setAttribute('data-missing', String(st.failed || 0));
    if (query('pick') && scene && scene.pickWord) {
      el.setAttribute('data-pick', scene.pickWord(query('pick')));
    }
    el.hidden = false;
  }

  function boot() {
    cache();
    words = DATA.words.slice();
    words.forEach(function (w) { byId[w.id] = w; });
    global.WordRoomApp.ids = words.map(function (w) { return w.id; });
    loadProgress();
    renderVocabFilters();
    bindUI();
    setRoomTabActive();
    updatePanel();
    updateStageMeta();

    // 二楼默认隐藏一半内容，先按全屋打开（两层都可见）
    scene = global.WordRoomScene.create({
      canvas: DOM.roomCanvas,
      data: DATA,
      layout: LAYOUT,
      manifest: global.OPEN_PLAN_MANIFEST || [],
      labelLayer: DOM.labelLayer,
      onProgress: function (done, total) {
        setText(DOM.loadText, done + ' / ' + total);
      },
      onReady: function (missing) {
        if (DOM.loadScreen) {
          DOM.loadScreen.classList.add('is-hidden');
          setTimeout(function () { DOM.loadScreen.style.display = 'none'; }, 520);
        }
        // 场景装载完成后再应用初始视角，否则会被 build() 里的 overview 覆盖
        if (pendingRoom !== '') {
          if (pendingRoom === 'floor1') setFloor('1', false);
          else if (pendingRoom === 'floor2') setFloor('2', false);
          else setRoom(pendingRoom);
          pendingRoom = '';
        }
        if (DOM.labelLayer) DOM.labelLayer.hidden = false;
        if (missing && missing.length) toast('有 ' + missing.length + ' 个模型没加载成功');
        bridgeCall('onReady');
        showOnboard();
        writeSelftest();
      },
      onError: function (msg) {
        if (DOM.loadScreen) {
          DOM.loadScreen.classList.add('is-hidden');
          setTimeout(function () { DOM.loadScreen.style.display = 'none'; }, 520);
        }
        if (DOM.failCard) DOM.failCard.hidden = false;
        console.error('room3d:', msg);
      },
      onPick: function (wordId) {
        if (scene) scene.marked(wordId);
        selectWord(wordId);
      },
      onTapEmpty: function () {
        closeWord();
      }
    });

    // 调试句柄：控制台里可 window.__scene.stats() 看加载情况
    window.__scene = scene;
    if (DOM.labelLayer) DOM.labelLayer.hidden = false;

    // 调试/截图用：?view=kitchen 直接落到指定视角
    var want = query('view');
    if (want && (want === 'overview' || want === 'floor1' || want === 'floor2' || DATA.rooms[want])) {
      pendingRoom = want;
    }
    // 调试/回归用：?pick=bathtub 打开指定单词卡
    var pick = query('pick');
    if (pick && byId[pick]) {
      setTimeout(function () {
        try { global.WordRoomApp.select(pick); } catch (e) {}
      }, 700);
    }
    if (query('labels') === '1') {
      state.labelsOn = true;
      if (DOM.labelToggle) {
        DOM.labelToggle.setAttribute('aria-checked', 'true');
        DOM.labelToggle.classList.add('is-on');
      }
      if (scene) scene.setLabels(true);
    }
  }

  // ---------- 对外 API（原生桥调用）----------
  global.WordRoomApp = {
    select: function (id) {
      if (!byId[id]) return false;
      var w = byId[id];
      setRoom(w.room);
      selectWord(id);
      if (scene) { scene.focusWord(id, 4.0); scene.marked(id); }
      return true;
    },
    setRoom: function (id) { setRoom(id); return true; },
    setFloor: function (id) { setFloor(String(id), false); return true; },
    setLabels: function (on) {
      state.labelsOn = !!on;
      DOM.labelToggle.setAttribute('aria-checked', state.labelsOn ? 'true' : 'false');
      DOM.labelToggle.classList.toggle('is-on', state.labelsOn);
      if (scene) scene.setLabels(state.labelsOn);
      return state.labelsOn;
    },
    setAutoSpeak: function (on) { state.autoSpeak = !!on; },
    prepareFind: function (id) {
      if (!byId[id]) return false;
      var w = byId[id];
      setRoom(w.room);
      closeWord();
      if (scene) { scene.focusWord(id, 4.6); scene.unmark(); }
      return true;
    },
    getDiscovered: function () { return JSON.stringify(Object.keys(state.discovered)); },
    ids: []
  };

  if (doc.readyState === 'loading') doc.addEventListener('DOMContentLoaded', boot);
  else boot();
})(typeof window !== 'undefined' ? window : globalThis);
