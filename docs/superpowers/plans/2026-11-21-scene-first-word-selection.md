# 3D 农场开场单词选择 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 两个 3D 农场打开时不再固定显示同一个单词，而是按学习台账的熟悉度加权随机选择开场词（AI 传 ≥2 个 words 时只在这些词里换）。

**Architecture:** 新增一个纯逻辑 `utils/SceneWordPicker.ets`（候选池决议 + 熟悉度分层 + 层内随机 + 避开上次词），由两个农场卡在 `applyFocusWords` 中异步读取 `LearningLedgerService` / `PreferencesService` 后调用；没拿到底牌时退回纯随机，不阻塞场景。

**Tech Stack:** ArkTS（HarmonyOS API 23）、hypium 单测（Node harness 可跑纯逻辑）、relationalStore 台账（只读）、preferences KV。

**Spec:** `docs/superpowers/specs/2026-11-21-scene-first-word-selection-design.md`

## Global Constraints

- 纯逻辑文件不得 import ArkUI / 数据库；只依赖 `models/LearningLedgerModels.ets`。
- 台账读取失败、偏好读取失败、候选为空时都必须继续打开场景，不得抛错。
- 只改开场词选择；不改 3D 网页、工具 schema、星星/回执/read_aloud。
- ArkTS 严格模式：不允许解构、`Record` 字面量 key 必须加引号、内联对象字面量需显式类型。
- 单测运行：`.superpowers/harness/run-test.sh <test.ets> <src.ets>...`
- 编译：`DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk /Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw assembleHap --mode module -p product=default -p buildMode=debug`

## Review Focus

- **候选为空 / words 只有 1 个**：不能崩，也不该随机换掉老师明确的单词语——`pickSceneWord('')` 返回 `''`，卡片回退 `setView`；单词目标必须原样返回。
- **台账查询慢/失败**：开场词仍要出现，退化为层内纯随机；不能让 3D 场景卡在“已就绪但不选词”。
- **上次词已不在候选池**：偏好里残留旧 id（换版本/换场景）不能导致选词失败或偏向错误词——匹配不到就忽略。
- **focus 是具体分区**：老师明确要某分区时不能随机跳到别的分区打开单词卡——候选池为空、保留原 `setView(focus)` 行为。
- **偏好/台账异步竞态**：`focusApplied` 必须在异步开始前置位，避免 onReady 重入导致选两次/打开两张卡。

Each line gets a test in the owning task below.

---

### Task 1: 纯逻辑选词器 + 单测

**Files:**
- Create: `entry/src/main/ets/utils/SceneWordPicker.ets`
- Create: `entry/src/ohosTest/ets/test/utils/SceneWordPicker.test.ets`
- Modify: `entry/src/ohosTest/ets/test/List.test.ets`

**Interfaces:**
- Consumes: `LearningItem` from `entry/src/main/ets/models/LearningLedgerModels.ets`（字段 `display: string`、`mastery: number`、`nextReviewAt: number`、`wrongCount: number`、`lastSeenAt: number`、`exposureCount: number`）。
- Produces:
  - `export function familiarityKey(id: string): string`
  - `export function buildFamiliarityMap(items: LearningItem[]): Map<string, LearningItem>`
  - `export function resolveSceneOpeningCandidates(words: string[], sceneIds: string[], focusRaw: string, focusIsOverview: boolean): string[]`
  - `export function pickSceneWord(candidates: string[], familiarity: Map<string, LearningItem>, lastPicked: string, randomValue: number, nowMs: number): string`

- [ ] **Step 1: Write the failing test**

Create `entry/src/ohosTest/ets/test/utils/SceneWordPicker.test.ets`:

```ts
import { describe, it, expect } from '@ohos/hypium'
import { LearningItem } from '../../../../main/ets/models/LearningLedgerModels'
import {
  familiarityKey,
  buildFamiliarityMap,
  resolveSceneOpeningCandidates,
  pickSceneWord
} from '../../../../main/ets/utils/SceneWordPicker'

function item(display: string, mastery: number, nextReviewAt: number = 0): LearningItem {
  const row = new LearningItem()
  row.display = display
  row.mastery = mastery
  row.nextReviewAt = nextReviewAt
  return row
}

export default function sceneWordPickerTest() {
  const NOW = 1000000
  const DAY = 24 * 60 * 60 * 1000

  describe('familiarityKey', () => {
    it('场景 id 下划线转空格并小写', 0, () => {
      expect(familiarityKey('apple_tree')).assertEqual('apple tree')
    })
  })

  describe('buildFamiliarityMap', () => {
    it('按 display 小写建索引', 0, () => {
      const map = buildFamiliarityMap([item('Apple Tree', 3)])
      const hit = map.get('apple tree')
      expect(hit !== undefined).assertTrue()
      if (hit !== undefined) {
        expect(hit.mastery).assertEqual(3)
      }
    })
  })

  describe('resolveSceneOpeningCandidates', () => {
    it('AI 给 2 个以上词时只用这些词', 0, () => {
      const got = resolveSceneOpeningCandidates(['cow', 'pig'], ['cow', 'pig', 'bee'], '', true)
      expect(got.length).assertEqual(2)
      expect(got[0]).assertEqual('cow')
    })
    it('AI 只给 1 个词时保留它', 0, () => {
      const got = resolveSceneOpeningCandidates(['cow'], ['cow', 'pig'], '', true)
      expect(got.length).assertEqual(1)
      expect(got[0]).assertEqual('cow')
    })
    it('没 words、focus 默认时用整个场景词表', 0, () => {
      const got = resolveSceneOpeningCandidates([], ['cow', 'pig'], '', true)
      expect(got.length).assertEqual(2)
    })
    it('没 words、focus 是具体分区时不选词', 0, () => {
      const got = resolveSceneOpeningCandidates([], ['cow', 'pig'], 'pasture_zone', false)
      expect(got.length).assertEqual(0)
    })
  })

  describe('pickSceneWord', () => {
    it('没出现过的词优先于已掌握词', 0, () => {
      const map = buildFamiliarityMap([item('cow', 5), item('pig', 5)])
      map.delete('pig')
      expect(pickSceneWord(['cow', 'pig'], map, '', 0.5, NOW)).assertEqual('pig')
    })
    it('到期复习词优先', 0, () => {
      const map = buildFamiliarityMap([
        item('cow', 5, NOW - 1),
        item('pig', 0, NOW + DAY)
      ])
      expect(pickSceneWord(['cow', 'pig'], map, '', 0.5, NOW)).assertEqual('cow')
    })
    it('薄弱词优先于已掌握词', 0, () => {
      const map = buildFamiliarityMap([item('cow', 1), item('pig', 4)])
      expect(pickSceneWord(['cow', 'pig'], map, '', 0.5, NOW)).assertEqual('cow')
    })
    it('同一层内按 randomValue 取不同词', 0, () => {
      const map = buildFamiliarityMap([])
      const a = pickSceneWord(['a', 'b', 'c'], map, '', 0, NOW)
      const b = pickSceneWord(['a', 'b', 'c'], map, '', 0.5, NOW)
      const c = pickSceneWord(['a', 'b', 'c'], map, '', 0.99, NOW)
      expect(a).assertEqual('a')
      expect(b).assertEqual('b')
      expect(c).assertEqual('c')
    })
    it('避开上次打开的词', 0, () => {
      const map = buildFamiliarityMap([])
      expect(pickSceneWord(['a', 'b'], map, 'a', 0, NOW)).assertEqual('b')
    })
    it('上次词已不在候选池时忽略它', 0, () => {
      const map = buildFamiliarityMap([])
      expect(pickSceneWord(['a', 'b'], map, 'stale_id', 0, NOW)).assertEqual('a')
    })
    it('只剩上次那个词时仍然返回它', 0, () => {
      const map = buildFamiliarityMap([])
      expect(pickSceneWord(['a'], map, 'a', 0, NOW)).assertEqual('a')
    })
    it('空候选返回空串', 0, () => {
      expect(pickSceneWord([], buildFamiliarityMap([]), '', 0.5, NOW)).assertEqual('')
    })
    it('下划线 id 能命中台账里的空格 display', 0, () => {
      const map = buildFamiliarityMap([item('apple tree', 1)])
      // apple_tree 比 apple_tree2 更薄弱时优先；这里只验证 key 命中（不会走 tier0 随机）
      expect(pickSceneWord(['apple_tree'], map, '', 0.5, NOW)).assertEqual('apple_tree')
    })
  })
}
```

- [ ] **Step 2: Register the test in `List.test.ets`**

Add import `sceneWordPickerTest from './utils/SceneWordPicker.test';` and call `sceneWordPickerTest();` next to the other util tests.

- [ ] **Step 3: Run tests to verify they fail**

Run:
```bash
.superpowers/harness/run-test.sh entry/src/ohosTest/ets/test/utils/SceneWordPicker.test.ets entry/src/main/ets/utils/SceneWordPicker.ets entry/src/main/ets/models/LearningLedgerModels.ets
```
Expected: FAIL — module `SceneWordPicker` cannot be resolved / functions not exported.

- [ ] **Step 4: Implement `SceneWordPicker.ets`**

```ts
import { LearningItem } from '../models/LearningLedgerModels'

/** 场景 id → 台账 key（apple_tree → apple tree） */
export function familiarityKey(id: string): string {
  return id.replace(/_/g, ' ').trim().toLowerCase()
}

export function buildFamiliarityMap(items: LearningItem[]): Map<string, LearningItem> {
  const map = new Map<string, LearningItem>()
  for (let i = 0; i < items.length; i++) {
    const key: string = items[i].display.trim().toLowerCase()
    if (key !== '' && !map.has(key)) {
      map.set(key, items[i])
    }
  }
  return map
}

/**
 * 候选池：
 * - words >= 2 → 只用这些词
 * - words == 1 → 保留该词
 * - words 为空 + focus 是具体分区 → 空（保留分区镜头行为）
 * - words 为空 + 默认 focus → 整个场景词表
 */
export function resolveSceneOpeningCandidates(words: string[], sceneIds: string[],
  focusRaw: string, focusIsOverview: boolean): string[] {
  if (words.length >= 2) {
    return words
  }
  if (words.length === 1) {
    return [words[0]]
  }
  if (focusRaw.trim() !== '' && !focusIsOverview) {
    return []
  }
  return sceneIds
}

function tierOf(item: LearningItem | undefined, nowMs: number): number {
  if (item === undefined) {
    return 0
  }
  if (item.nextReviewAt > 0 && item.nextReviewAt <= nowMs) {
    return 0
  }
  if (item.mastery <= 1) {
    return 1
  }
  if (item.mastery <= 3) {
    return 2
  }
  return 3
}

/**
 * 在最小熟悉度层里均匀随机；候选 >1 时避开 lastPicked。
 * randomValue ∈ [0,1)，调用方传 Math.random()；测试可传固定值。
 */
export function pickSceneWord(candidates: string[], familiarity: Map<string, LearningItem>,
  lastPicked: string, randomValue: number, nowMs: number): string {
  const unique: string[] = []
  for (let i = 0; i < candidates.length; i++) {
    if (candidates[i] !== '' && unique.indexOf(candidates[i]) < 0) {
      unique.push(candidates[i])
    }
  }
  if (unique.length === 0) {
    return ''
  }
  let minTier: number = 4
  for (let i = 0; i < unique.length; i++) {
    const tier: number = tierOf(familiarity.get(familiarityKey(unique[i])), nowMs)
    if (tier < minTier) {
      minTier = tier
    }
  }
  let pool: string[] = []
  for (let i = 0; i < unique.length; i++) {
    if (tierOf(familiarity.get(familiarityKey(unique[i])), nowMs) === minTier) {
      pool.push(unique[i])
    }
  }
  if (pool.length > 1 && lastPicked !== '') {
    const withoutLast: string[] = []
    for (let i = 0; i < pool.length; i++) {
      if (pool[i] !== lastPicked) {
        withoutLast.push(pool[i])
      }
    }
    if (withoutLast.length > 0) {
      pool = withoutLast
    }
  }
  let value: number = randomValue
  if (value < 0) {
    value = 0
  }
  if (value >= 1) {
    value = 0.999999
  }
  return pool[Math.floor(value * pool.length)]
}
```

- [ ] **Step 5: Run tests to verify they pass**

Run the same harness command. Expected: all PASS, `RESULT n passed, 0 failed`.

- [ ] **Step 6: Commit**

```bash
git add entry/src/main/ets/utils/SceneWordPicker.ets \
  entry/src/ohosTest/ets/test/utils/SceneWordPicker.test.ets \
  entry/src/ohosTest/ets/test/List.test.ets
git commit -m "feat(scene-word): familiarity-weighted opening word picker"
```

---

### Task 2: Preferences 键 + FarmEnglishCard 接入

**Files:**
- Modify: `entry/src/main/ets/services/PreferencesService.ets`（`PreferenceKeys` 常量区）
- Modify: `entry/src/main/ets/components/farm/FarmEnglishCard.ets:420-432`（`applyFocusWords`）
- Modify: `entry/src/main/ets/components/farm/FarmEnglishCard.ets:207`（onReady 调用点）

**Interfaces:**
- Consumes: Task 1 的 `pickSceneWord` / `buildFamiliarityMap` / `resolveSceneOpeningCandidates`；`ServiceRegistry.learningLedger().listWords('en', 'vocab', 500)`；`ServiceRegistry.preferences().getString/setString`。
- Produces: `PreferenceKeys.SCENE_OPENING_WORD_FARM_ENGLISH`（string）、`PreferenceKeys.SCENE_OPENING_WORD_COZY_FARM_ENGLISH`（string）。

- [ ] **Step 1: Add the two preference keys**

In `PreferencesService.ets` `PreferenceKeys`, add:

```ts
static readonly SCENE_OPENING_WORD_FARM_ENGLISH: string = 'scene_opening_word_farm_english'
static readonly SCENE_OPENING_WORD_COZY_FARM_ENGLISH: string = 'scene_opening_word_cozy_farm_english'
```

- [ ] **Step 2: Rewrite `FarmEnglishCard.applyFocusWords` as async selection**

Keep the existing script/`setHostMode`/`setView` shape. Replace the fixed `words[0]` with `await this.chooseOpeningWord()`; if it returns `''`, keep `setView(view)`; set `focusApplied = true` **before** the first `await`.

`chooseOpeningWord()` rules (exact):
- `candidates = resolveSceneOpeningCandidates(this.argsView.words, FARM_WORD_IDS, this.argsView.focus, resolveFarmEnglishView(this.argsView.focus) === 'overview')`
- read `ServiceRegistry.learningLedger().listWords('en', 'vocab', 500)` in try/catch → `LearningItem[]` (failure = empty)
- read last word via `ServiceRegistry.preferences().getString(PreferenceKeys.SCENE_OPENING_WORD_FARM_ENGLISH, '')` in try/catch
- `chosen = pickSceneWord(candidates, buildFamiliarityMap(items), lastPicked, Math.random(), Date.now())`
- if `chosen !== ''`, fire-and-forget `setString` of the same key to `chosen`
- return `chosen`

Change the onReady call site to `this.applyFocusWords().catch(...)` so a rejected promise cannot escape.

- [ ] **Step 3: Build to verify ArkTS**

Run the `assembleHap` command from Global Constraints. Expected: `BUILD SUCCESSFUL`.

- [ ] **Step 4: Commit**

```bash
git add entry/src/main/ets/services/PreferencesService.ets \
  entry/src/main/ets/components/farm/FarmEnglishCard.ets
git commit -m "feat(farm): pick a familiarity-weighted opening word"
```

---

### Task 3: CozyFarmEnglishCard 接入

**Files:**
- Modify: `entry/src/main/ets/components/cozyfarm/CozyFarmEnglishCard.ets:395-407`（`applyFocusWords`）
- Modify: `entry/src/main/ets/components/cozyfarm/CozyFarmEnglishCard.ets:184`（onReady 调用点）

**Interfaces:**
- Consumes: Task 1 helpers; `COZY_FARM_WORD_IDS` from `utils/CozyFarmEnglishValidation.ets`（currently not imported）; Task 2 preference keys.
- Produces: no new API.

- [ ] **Step 1: Import `COZY_FARM_WORD_IDS`**

Add it to the existing `from '../../utils/CozyFarmEnglishValidation'` import list.

- [ ] **Step 2: Rewrite `applyFocusWords` the same way as Task 2**

Use:
- `resolveSceneOpeningCandidates(this.argsView.words, COZY_FARM_WORD_IDS, this.argsView.focus, resolveCozyFarmEnglishView(this.argsView.focus) === 'overview')`
- `PreferenceKeys.SCENE_OPENING_WORD_COZY_FARM_ENGLISH`
- same try/catch fallbacks, `focusApplied = true` before awaits
- onReady: `this.applyFocusWords().catch(...)`

- [ ] **Step 3: Build to verify ArkTS**

Run `assembleHap`. Expected: `BUILD SUCCESSFUL`.

- [ ] **Step 4: Commit**

```bash
git add entry/src/main/ets/components/cozyfarm/CozyFarmEnglishCard.ets
git commit -m "feat(cozy-farm): pick a familiarity-weighted opening word"
```

---

### Task 4: Full verification

**Files:** none.

- [ ] **Step 1: Run the pure-logic suite**

```bash
.superpowers/harness/run-test.sh entry/src/ohosTest/ets/test/utils/SceneWordPicker.test.ets entry/src/main/ets/utils/SceneWordPicker.ets entry/src/main/ets/models/LearningLedgerModels.ets
```
Expected: `RESULT 15 passed, 0 failed`.

- [ ] **Step 2: Run a clean HAP build**

Run the `assembleHap` command from Global Constraints. Expected: `BUILD SUCCESSFUL`.

- [ ] **Step 3: Manual QA checklist (device)**

- 连续打开 farm_english 3 次（AI 不传 words）：开场词应变化，且不连续重复同一个词；
- 连续打开 cozy_farm_english 3 次：同上；
- AI 只传 1 个 words（如 `["cow"]`）：开场词应始终是 cow；
- AI 传 3 个 words：开场词应在这 3 个里变化；
- 带具体 focus（如 `pasture_zone`）且不传 words：应仍然飞进该分区，不随机跳词。
