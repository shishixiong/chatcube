// 暖阳农场 Cozy Farm — web shell.
// Bridge contract: window.CozyFarmNativeBridge.{speak,stopSpeak,onReady,onError,onSelect,onProgress}
(function (global) {
  'use strict';

  var doc = global.document;
  var STORAGE_KEY = 'cozyfarm.discovered.v1';
  var discovered = {};
  var sessionIds = [];
  var scene = null;
  var data = null;
  var currentWord = null;
  var labelsOn = false;
  var toastTimer = 0;

  function bridgeCall(name, args) {
    var b = global.CozyFarmNativeBridge;
    if (!b || typeof b[name] !== 'function') return null;
    try { return b[name].apply(b, args || []); } catch (e) { return null; }
  }

  function storageGet() {
    try { return global.localStorage.getItem(STORAGE_KEY); } catch (e) { return null; }
  }

  function storageSet(value) {
    try { global.localStorage.setItem(STORAGE_KEY, value); } catch (e) { /* ignore */ }
  }

  function parseDiscovered(raw) {
    var out = [];
    try {
      var arr = JSON.parse(raw);
      if (!Array.isArray(arr)) return out;
      for (var i = 0; i < arr.length; i++) {
        if (typeof arr[i] === 'string' && out.indexOf(arr[i]) < 0) out.push(arr[i]);
      }
    } catch (e) {
      return [];
    }
    return out;
  }

  function serializeDiscovered() {
    var out = [];
    for (var id in discovered) {
      if (Object.prototype.hasOwnProperty.call(discovered, id)) out.push(id);
    }
    return JSON.stringify(out);
  }

  function discoveredIds() {
    var out = [];
    if (!data) return out;
    for (var i = 0; i < data.objects.length; i++) {
      if (discovered[data.objects[i].id]) out.push(data.objects[i].id);
    }
    return out;
  }

  function loadDiscovered() {
    var ids = parseDiscovered(storageGet());
    for (var i = 0; i < ids.length; i++) discovered[ids[i]] = true;
  }

  function markDiscovered(id) {
    if (!id || discovered[id]) return;
    discovered[id] = true;
    storageSet(serializeDiscovered());
    bridgeCall('onProgress', [serializeDiscovered()]);
    updateCounts();
  }

  function $(id) { return doc.getElementById(id); }

  function toast(text) {
    var el = $('sceneToast');
    if (!el) return;
    el.textContent = text;
    el.classList.add('show');
    if (toastTimer) global.clearTimeout(toastTimer);
    toastTimer = global.setTimeout(function () { el.classList.remove('show'); }, 1600);
  }

  function updateCounts() {
    var got = discoveredIds().length;
    if ($('metaPill')) $('metaPill').textContent = '收集 ' + got + ' / ' + data.objects.length;
    if ($('vocabCount')) $('vocabCount').textContent = '收集 ' + got + ' / ' + data.objects.length;
    var items = doc.querySelectorAll('.vocab-item');
    for (var i = 0; i < items.length; i++) {
      var id = items[i].getAttribute('data-id');
      if (id && discovered[id]) items[i].classList.add('got');
      else items[i].classList.remove('got');
    }
  }

  function wordById(id) {
    if (!data) return null;
    for (var i = 0; i < data.objects.length; i++) {
      if (data.objects[i].id === id) return data.objects[i];
    }
    return null;
  }

  function speakWord(word) {
    bridgeCall('stopSpeak', []);
    bridgeCall('speak', [word.word, word.zh]);
  }

  function speakZh(word) {
    bridgeCall('stopSpeak', []);
    bridgeCall('speak', [word.zh, '']);
  }

  function openCard(id) {
    var word = wordById(id);
    if (!word) return;
    currentWord = word;
    markDiscovered(id);
    if (sessionIds.indexOf(id) < 0) sessionIds.push(id);
    if ($('wordEn')) $('wordEn').textContent = word.word;
    if ($('wordPhonetic')) $('wordPhonetic').textContent = word.phonetic;
    if ($('wordZh')) $('wordZh').textContent = word.zh;
    if ($('wordDef')) $('wordDef').textContent = word.kidDefinition;
    if ($('wordExample')) $('wordExample').textContent = word.example;
    if ($('wordCard')) $('wordCard').hidden = false;
    bridgeCall('onSelect', [id, word.word]);
    speakWord(word);
  }

  function closeCard() {
    currentWord = null;
    if ($('wordCard')) $('wordCard').hidden = true;
    bridgeCall('stopSpeak', []);
  }

  function setHostMode(on) {
    if (doc.body) doc.body.classList.toggle('host', !!on);
  }

  function setLabels(on) {
    labelsOn = !!on;
    if (scene) scene.setLabels(labelsOn);
    var btn = $('labelsBtn');
    if (btn) btn.setAttribute('aria-pressed', labelsOn ? 'true' : 'false');
  }

  function setView(key) {
    if (scene) scene.setView(key);
    var tabs = doc.querySelectorAll('.zone-tab');
    for (var i = 0; i < tabs.length; i++) {
      tabs[i].setAttribute('aria-selected', tabs[i].getAttribute('data-zone') === key ? 'true' : 'false');
    }
  }

  function select(id) {
    var word = wordById(id);
    if (!word) return;
    if (scene) scene.focusOnWord(id);
    openCard(id);
  }

  function openVocab() {
    if ($('vocabDrawer')) $('vocabDrawer').hidden = false;
    updateCounts();
  }

  function closeVocab() {
    if ($('vocabDrawer')) $('vocabDrawer').hidden = true;
  }

  function renderZones() {
    var host = $('zoneTabs');
    if (!host) return;
    host.innerHTML = '';
    for (var i = 0; i < data.zones.length; i++) {
      var zone = data.zones[i];
      var btn = doc.createElement('button');
      btn.className = 'zone-tab';
      btn.type = 'button';
      btn.textContent = zone.label;
      btn.setAttribute('role', 'tab');
      btn.setAttribute('data-zone', zone.id);
      btn.setAttribute('aria-selected', zone.id === 'overview' ? 'true' : 'false');
      btn.addEventListener('click', (function (id) {
        return function () { setView(id); };
      })(zone.id));
      host.appendChild(btn);
    }
  }

  function renderVocab() {
    var body = $('vocabBody');
    if (!body) return;
    body.innerHTML = '';
    for (var c = 0; c < data.categories.length; c++) {
      var cat = data.categories[c];
      var group = doc.createElement('div');
      group.className = 'vocab-group';
      var title = doc.createElement('h4');
      title.textContent = cat.label;
      group.appendChild(title);
      for (var i = 0; i < data.objects.length; i++) {
        var word = data.objects[i];
        if (word.category !== cat.id) continue;
        var item = doc.createElement('button');
        item.className = 'vocab-item';
        item.type = 'button';
        item.setAttribute('data-id', word.id);
        var dot = doc.createElement('span');
        dot.className = 'dot';
        var en = doc.createElement('span');
        en.className = 'en';
        en.textContent = word.word;
        var zh = doc.createElement('span');
        zh.className = 'zh';
        zh.textContent = word.zh;
        item.appendChild(dot);
        item.appendChild(en);
        item.appendChild(zh);
        item.addEventListener('click', (function (id) {
          return function () { closeVocab(); select(id); };
        })(word.id));
        group.appendChild(item);
      }
      body.appendChild(group);
    }
  }

  function notifyNativeReady() {
    // Historical discoveries must reach the native header before ready.
    bridgeCall('onProgress', [serializeDiscovered()]);
    bridgeCall('onReady', []);
  }

  function showError(reason) {
    if ($('loadScreen')) $('loadScreen').hidden = true;
    if ($('errorText')) $('errorText').textContent = reason || '未知错误';
    if ($('errorPanel')) $('errorPanel').hidden = false;
    bridgeCall('onError', [reason || 'unknown']);
  }

  function bindUi() {
    if ($('labelsBtn')) {
      $('labelsBtn').addEventListener('click', function () { setLabels(!labelsOn); });
    }
    if ($('vocabBtn')) $('vocabBtn').addEventListener('click', openVocab);
    if ($('vocabClose')) $('vocabClose').addEventListener('click', closeVocab);
    if ($('wordClose')) $('wordClose').addEventListener('click', closeCard);
    if ($('speakEn')) {
      $('speakEn').addEventListener('click', function () { if (currentWord) speakWord(currentWord); });
    }
    if ($('speakZh')) {
      $('speakZh').addEventListener('click', function () { if (currentWord) speakZh(currentWord); });
    }
    if ($('resetBtn')) $('resetBtn').addEventListener('click', function () { setView('overview'); });
    if ($('retryBtn')) {
      $('retryBtn').addEventListener('click', function () { global.location.reload(); });
    }
    global.addEventListener('resize', function () { if (scene) scene.resize(); });
  }

  function init() {
    data = global.CozyFarmData;
    var layout = global.COZY_FARM_LAYOUT;
    var manifest = global.CozyFarmModelManifest;
    var canvas = $('cozyCanvas');
    if (!data || !layout || !manifest || !canvas) return;

    loadDiscovered();
    renderZones();
    renderVocab();
    updateCounts();
    bindUi();

    if (/[?&]failtest=1/.test(global.location.search)) {
      showError('failtest: injected load failure');
      return;
    }

    try {
      scene = global.CozyFarmScene.create({
        canvas: canvas,
        data: data,
        layout: layout,
        manifest: manifest,
        labelLayer: $('labelLayer'),
        onProgress: function (done, total) {
          if ($('loadText')) $('loadText').textContent = done + ' / ' + total;
        },
        onReady: function () {
          if ($('loadScreen')) $('loadScreen').hidden = true;
          updateCounts();
          notifyNativeReady();
        },
        onError: showError,
        onPick: function (wordId, part) {
          if (wordId) {
            select(wordId);
          } else if (part) {
            toast('这里是地面，点点农场里的东西吧');
          }
        }
      });
    } catch (e) {
      showError(e && e.message ? e.message : String(e));
    }
  }

  var api = {
    setHostMode: setHostMode,
    setView: setView,
    select: select,
    setLabels: setLabels,
    openVocab: openVocab,
    discoveredIds: discoveredIds,
    sessionIds: function () { return sessionIds.slice(); },
    parseDiscovered: parseDiscovered,
    serializeDiscovered: serializeDiscovered,
    notifyNativeReady: notifyNativeReady,
    stats: function () { return scene ? scene.stats() : null; },
    animalStats: function () { return scene && scene.animalStats ? scene.animalStats() : null; }
  };

  global.CozyFarmApp = api;

  if (doc && doc.getElementById && doc.getElementById('cozyCanvas')) {
    if (doc.readyState === 'loading') doc.addEventListener('DOMContentLoaded', init);
    else init();
  }
})(typeof window !== 'undefined' ? window : globalThis);
