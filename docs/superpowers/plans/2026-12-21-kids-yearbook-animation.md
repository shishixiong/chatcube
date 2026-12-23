# 儿童主屏「我的这一年」成长动画 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 儿童主屏在 12/15–次年 1/15 出现「我的这一年」入口，点击全屏播放一段有背景音乐和语音旁白的 Canvas 2D 程序动画，展示孩子最近 12 个自然月的学习数据，并预留（暂为空、自动跳过）出行与身高体重场景。

**Architecture:** 原生侧用纯函数 `utils/YearbookStats.ets` 聚合 `star_events` + 孩子画像 + Preferences 预留 JSON 成 payload，`YearbookService` 拉数据，`Index` 以 `bindContentCover` 打开全屏 `YearbookPlayerCover`（Web 容器加载 `rawfile/yearbook/index.html`，`javaScriptProxy` 注入数据/播报/静音/关闭桥）；动画本体是零依赖 Canvas 2D HTML；BGM 由原生 `YearbookAudioService`（AVPlayer 循环）播放，旁白走 `ServiceRegistry.tts()`。

**Tech Stack:** ArkTS / ArkUI (@ComponentV2) / ArkWeb Web + javaScriptProxy / AVPlayer / System TTS / Canvas 2D + requestAnimationFrame / @ohos/hypium。

**Spec:** `docs/superpowers/specs/2026-12-21-kids-yearbook-animation-design.md`

## Global Constraints

- 目标平台 HarmonyOS 6 (API 23)；ArkTS 严格模式：对象字面量须显式类型（`10605038`/`10605040`）、禁止解构（`10605074`）、`@Builder` 体内不写 `const`、ForEach 回调内不写 `const x: T = {...}`。
- 时间窗口用设备本地时间：12 月 15 日 ~ 次年 1 月 15 日（两端包含）。
- 数据范围 = 最近 12 个自然月（当前月 + 之前 11 个月），`startMs` = 11 个月前那个月的 1 日 00:00 本地时间；`monthly` 12 桶与该范围完全对齐，`sum(monthly) === totalStars`。
- 品牌色：底色 `#FFF8EF`、墨色 `#24211C`、数学 `#4E8FE0`、英语 `#35A98A`、语文 `#E2603C`、游戏 `#8B72E0`、星星琥珀 `#FF9F43`。
- 动画 HTML 完全离线自包含（`rawfile/yearbook/`，无外部 URL、无第三方库、无外链字体）。
- 真机上 `YearbookNativeBridge` 存在时**绝不**显示 demo 假数据；读取失败按空 payload（全 0、无出行/身体场景、名字「小朋友」）播放。demo 数据只在桌面浏览器（无桥对象）预览时使用。
- BGM：CC0 1.0 曲目，落盘 `entry/src/main/resources/rawfile/yearbook/assets/bgm.mp3`，同目录 `CREDITS.txt` 记录曲名/作者/来源/授权。
- 构建验证命令：
  `DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk /Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw assembleHap --mode module -p product=default -p buildMode=debug`
- `hvigorw test` CLI 不可用；hypium 单测写到 `entry/src/ohosTest/ets/test/utils/` 并在 DevEco Studio 中运行。新增原生文件必须被实际 import 才会被编译（避免未编译盲区）。
- 提交信息用中文或英文均可，遵循仓库现有风格（`feat: ...` / `feat(kids): ...`）。

## Review Focus

1. 真机桥对象存在但 `getData()` 返回空串/非法 JSON/抛错时，动画播空数据（全 0、无出行/身体场景、名字「小朋友」），不出现 demo 假数据。
2. 历史遗留 `activityType`（`shape_quiz`/`shape_teach`/`shape_puzzle`/`vertical_arithmetic`/`math_level_game`/`room3d_english`/`pinyin_reading`/`chinese_literacy`）与未知类型分别进对应学科桶 / `other` 桶，不丢失、不误归。
3. 跨年与 1 月查看：12/14 不显示、12/15 显示、1/15 显示、1/16 不显示；1 月查看时 12 个月桶为「上一年 2 月 ~ 当年 1 月」。
4. TTS 不可用或朗读报错时动画继续播、不卡死；静音后不再调用 `speak`，取消静音后下次切场景恢复朗读。
5. 反复打开/关闭覆盖层、关闭后再进：BGM 不叠播、不残留（`release()` 释放 AVPlayer）、TTS 被 `stop()`。

---

### Task 1: 数据模型 + 纯函数聚合 + hypium 单测

**Files:**
- Create: `entry/src/main/ets/models/YearbookModels.ets`
- Create: `entry/src/main/ets/utils/YearbookStats.ets`
- Create: `entry/src/ohosTest/ets/test/utils/YearbookStats.test.ets`
- Modify: `entry/src/ohosTest/ets/test/List.test.ets`（顶部加 import、末尾调用 `yearbookStatsTest()`）

**Interfaces:**
- Consumes: `StarEventRow`（`models/StarEventModels.ets`）、`ChildKnowledgeProfile` / `SkillDimension`（`services/ChildProfileService.ets`）
- Produces（`models/YearbookModels.ets`）:
  - `interface YearbookCategoryStat { id: string; label: string; unit: string; count: number; stars: number }`
  - `interface YearbookMonthBucket { key: string; year: number; label: string; count: number; stars: number }`
  - `interface YearbookLearningStats { learningDays: number; totalStars: number; categories: YearbookCategoryStat[]; monthly: YearbookMonthBucket[]; masteredSkills: string[]; assessedSkillCount: number }`
  - `interface YearbookExtras { heightStartCm: number; heightEndCm: number; weightStartKg: number; weightEndKg: number; cities: string[]; subwayTrips: number; busTrips: number }`
  - `interface YearbookPayload { childName: string; rangeLabel: string; learning: YearbookLearningStats; extras: YearbookExtras; hasTravel: boolean; hasGrowth: boolean }`
  - `function emptyYearbookExtras(): YearbookExtras`
- Produces（`utils/YearbookStats.ets`）:
  - `interface YearbookRange { startMs: number; endMs: number; label: string }`
  - `interface YearbookFlags { hasTravel: boolean; hasGrowth: boolean }`
  - `function isYearbookWindow(nowMs: number): boolean`
  - `function computeYearbookRange(nowMs: number): YearbookRange`
  - `function parseYearbookExtras(json: string): YearbookExtras`
  - `function summarizeYearbookExtras(extras: YearbookExtras): YearbookFlags`
  - `function aggregateLearning(events: StarEventRow[], profile: ChildKnowledgeProfile | null, nowMs: number): YearbookLearningStats`
  - `function buildYearbookPayload(childName: string, events: StarEventRow[], profile: ChildKnowledgeProfile | null, extras: YearbookExtras, nowMs: number): YearbookPayload`

- [ ] **Step 1: 写失败测试** `entry/src/ohosTest/ets/test/utils/YearbookStats.test.ets`

```ts
import { describe, it, expect } from '@ohos/hypium'
import {
  isYearbookWindow, computeYearbookRange, parseYearbookExtras,
  summarizeYearbookExtras, buildYearbookPayload
} from '../../../../main/ets/utils/YearbookStats'
import { StarEventRow } from '../../../../main/ets/models/StarEventModels'
import { ChildKnowledgeProfile, SkillDimension } from '../../../../main/ets/services/ChildProfileService'
import { emptyYearbookExtras } from '../../../../main/ets/models/YearbookModels'

function ev(createdAt: number, activityType: string, stars: number): StarEventRow {
  const row: StarEventRow = {
    id: 0, createdAt, activityType, stars, toolCallId: '', sessionId: '', skillKey: '', metadataJson: ''
  }
  return row
}

export default function yearbookStatsTest() {
  describe('isYearbookWindow', () => {
    it('false on Dec 14', 0, () => {
      expect(isYearbookWindow(new Date(2026, 11, 14, 23, 59).getTime())).assertFalse()
    })
    it('true on Dec 15', 0, () => {
      expect(isYearbookWindow(new Date(2026, 11, 15, 0, 0).getTime())).assertTrue()
    })
    it('true on Jan 15 next year', 0, () => {
      expect(isYearbookWindow(new Date(2027, 0, 15, 23, 59).getTime())).assertTrue()
    })
    it('false on Jan 16', 0, () => {
      expect(isYearbookWindow(new Date(2027, 0, 16, 0, 0).getTime())).assertFalse()
    })
    it('false in June', 0, () => {
      expect(isYearbookWindow(new Date(2026, 5, 1, 12, 0).getTime())).assertFalse()
    })
  })

  describe('computeYearbookRange', () => {
    it('Dec 2026 view spans Jan..Dec 2026', 0, () => {
      const r = computeYearbookRange(new Date(2026, 11, 21, 10, 0).getTime())
      expect(r.startMs).assertEqual(new Date(2026, 0, 1, 0, 0, 0, 0).getTime())
      expect(r.label).assertEqual('2026.01 — 2026.12')
    })
    it('Jan 2027 view spans Feb 2026..Jan 2027', 0, () => {
      const r = computeYearbookRange(new Date(2027, 0, 5, 8, 0).getTime())
      expect(r.startMs).assertEqual(new Date(2026, 1, 1, 0, 0, 0, 0).getTime())
      expect(r.label).assertEqual('2026.02 — 2027.01')
    })
  })

  describe('extras', () => {
    it('parses empty json to all-empty extras', 0, () => {
      const e = parseYearbookExtras('')
      expect(e.cities.length).assertEqual(0)
      expect(e.heightEndCm).assertEqual(0)
    })
    it('sanitizes negatives, blank and duplicate cities', 0, () => {
      const e = parseYearbookExtras('{"heightStartCm":-1,"cities":[" 杭州 ","","杭州","厦门"],"subwayTrips":-3}')
      expect(e.heightStartCm).assertEqual(0)
      expect(e.subwayTrips).assertEqual(0)
      expect(e.cities.length).assertEqual(2)
    })
    it('flags travel on cities only / growth on height pair only', 0, () => {
      const e = emptyYearbookExtras()
      e.cities = ['杭州']
      expect(summarizeYearbookExtras(e).hasTravel).assertTrue()
      expect(summarizeYearbookExtras(e).hasGrowth).assertFalse()
      const g = emptyYearbookExtras()
      g.heightStartCm = 112
      expect(summarizeYearbookExtras(g).hasGrowth).assertFalse()
      g.heightEndCm = 118
      expect(summarizeYearbookExtras(g).hasGrowth).assertTrue()
      expect(summarizeYearbookExtras(g).hasTravel).assertFalse()
    })
  })

  describe('buildYearbookPayload', () => {
    const now: number = new Date(2026, 11, 21, 10, 0).getTime()
    it('empty events -> zeroed 12 buckets', 0, () => {
      const p = buildYearbookPayload('', [], null, emptyYearbookExtras(), now)
      expect(p.learning.learningDays).assertEqual(0)
      expect(p.learning.totalStars).assertEqual(0)
      expect(p.learning.monthly.length).assertEqual(12)
      expect(p.learning.monthly[0].key).assertEqual('2026-01')
      expect(p.learning.monthly[11].key).assertEqual('2026-12')
      expect(p.learning.categories.length).assertEqual(5)
      expect(p.hasTravel).assertFalse()
      expect(p.hasGrowth).assertFalse()
    })
    it('buckets known + legacy + unknown types; picture_vocab only english', 0, () => {
      const events: StarEventRow[] = [
        ev(new Date(2026, 2, 3, 9, 0).getTime(), 'math_quiz', 1),
        ev(new Date(2026, 2, 3, 9, 5).getTime(), 'shape_quiz', 1),        // legacy math
        ev(new Date(2026, 2, 3, 9, 6).getTime(), 'room3d_english', 1),    // legacy english
        ev(new Date(2026, 2, 4, 9, 0).getTime(), 'pinyin_reading', 1),    // legacy chinese
        ev(new Date(2026, 2, 4, 9, 1).getTime(), 'picture_vocab', 1),     // english only
        ev(new Date(2026, 2, 5, 9, 0).getTime(), 'maze', 2),
        ev(new Date(2026, 2, 5, 9, 1).getTime(), 'chat_correct', 1),
        ev(new Date(2026, 2, 5, 9, 2).getTime(), 'map_quiz', 1),
        ev(new Date(2026, 2, 5, 9, 3).getTime(), 'some_future_type', 0)
      ]
      const p = buildYearbookPayload('小明', events, null, emptyYearbookExtras(), now)
      const byId: Record<string, number> = {}
      for (let i = 0; i < p.learning.categories.length; i++) {
        byId[p.learning.categories[i].id] = p.learning.categories[i].count
      }
      expect(byId['math']).assertEqual(2)
      expect(byId['english']).assertEqual(2)
      expect(byId['chinese']).assertEqual(1)
      expect(byId['games']).assertEqual(1)
      expect(byId['other']).assertEqual(3)
      expect(p.learning.totalStars).assertEqual(8)
      expect(p.learning.learningDays).assertEqual(3)
      expect(p.learning.monthly[2].count).assertEqual(9)   // March bucket
      expect(p.learning.monthly[2].stars).assertEqual(8)
      expect(p.childName).assertEqual('小明')
    })
    it('drops out-of-range events and reconciles monthly sum', 0, () => {
      const events: StarEventRow[] = [
        ev(new Date(2025, 10, 20, 9, 0).getTime(), 'math_quiz', 1),  // before 2026-01
        ev(new Date(2026, 0, 1, 0, 0).getTime(), 'math_quiz', 1),   // first second in range
        ev(new Date(2026, 11, 21, 10, 0, 1).getTime(), 'maze', 2)    // after now
      ]
      const p = buildYearbookPayload('小明', events, null, emptyYearbookExtras(), now)
      expect(p.learning.totalStars).assertEqual(1)
      let sumStars: number = 0
      for (let i = 0; i < p.learning.monthly.length; i++) {
        sumStars += p.learning.monthly[i].stars
      }
      expect(sumStars).assertEqual(p.learning.totalStars)
    })
    it('masteredSkills = level>=2 sorted desc, max 6; assessed = level>0', 0, () => {
      const profile = new ChildKnowledgeProfile()
      const s1 = new SkillDimension('math_addition', '加法', 4, 1, '', '', '')
      const s2 = new SkillDimension('pinyin', '拼音认读', 2, 1, '', '', '')
      const s3 = new SkillDimension('math_counting', '数数', 5, 1, '', '', '')
      const s4 = new SkillDimension('english_vocab', '英语词汇', 1, 1, '', '', '')
      profile.skills = { math_addition: s1, pinyin: s2, math_counting: s3, english_vocab: s4 }
      const p = buildYearbookPayload('小明', [], profile, emptyYearbookExtras(), now)
      expect(p.learning.masteredSkills.length).assertEqual(3)
      expect(p.learning.masteredSkills[0]).assertEqual('数数')
      expect(p.learning.masteredSkills[1]).assertEqual('加法')
      expect(p.learning.assessedSkillCount).assertEqual(4)
    })
  })
}
```

- [ ] **Step 2: 在 `List.test.ets` 注册测试**（顶部 `import yearbookStatsTest from './utils/YearbookStats.test';`，末尾调用 `yearbookStatsTest();`），然后在 DevEco Studio 里运行 `YearbookStats.test.ets`，确认失败（模块不存在）。

- [ ] **Step 3: 写 `entry/src/main/ets/models/YearbookModels.ets`**

  - 按 Interfaces 块定义 5 个 interface，全部字段显式类型、无类方法。
  - `emptyYearbookExtras()` 返回 `const extras: YearbookExtras = { heightStartCm: 0, heightEndCm: 0, weightStartKg: 0, weightEndKg: 0, cities: [], subwayTrips: 0, busTrips: 0 }; return extras`。

- [ ] **Step 4: 写 `entry/src/main/ets/utils/YearbookStats.ets`**

  实现规则（全部纯函数，不 import 任何服务/UI）：
  - `isYearbookWindow(nowMs)`：`const d: Date = new Date(nowMs); const m: number = d.getMonth(); const day: number = d.getDate(); return (m === 11 && day >= 15) || (m === 0 && day <= 15)`。
  - `computeYearbookRange(nowMs)`：`const d = new Date(nowMs)`；`start = new Date(d.getFullYear(), d.getMonth() - 11, 1, 0, 0, 0, 0)`；`label = `${startY}.${pad2(startM+1)} — ${curY}.${pad2(curM+1)}``（不要求 `2017` 格式化，4 位年份直接拼接）。
  - 活动分桶 `categoryOfActivity(type: string): string` 返回 `'math' | 'english' | 'chinese' | 'games' | 'other'`：
    - math：`math_quiz`, `vertical_math`, `shape_quiz`, `shape_teach`, `shape_puzzle`, `vertical_arithmetic`, `math_level_game`
    - english：`english_quiz`, `picture_vocab`, `listening_quiz`, `room3d_english`
    - chinese：`pinyin_quiz`, `handwriting_practice`, `hanzi_card`, `pinyin_card`, `picture_talk`, `chinese_quiz`, `pinyin_reading`, `chinese_literacy`
    - games：`number_puzzle`, `maze`, `sudoku`, `matching_pairs`, `memory_match`, `categorization`, `snake_game`, `whack_a_mole`, `bubble_shooter`, `music_ear`, `chain_factory`
    - 其余（`chat_correct`, `map_quiz`, `map_puzzle`, 未知类型）→ `other`
  - `aggregateLearning`：先 `const range = computeYearbookRange(nowMs)`；只保留 `createdAt >= range.startMs && createdAt <= nowMs` 的事件；`learningDays` 用 `Set<string>` 存本地 `YYYY-MM-DD`；`totalStars` 求和；5 个固定桶按上表初始化（label：数学/英语/语文/小游戏/其他，unit：题/题/题/局/次）累加；`monthly` 固定 12 桶（`for i = 0..11`：`d = new Date(now.getFullYear(), now.getMonth() - 11 + i, 1)`，`key = YYYY-MM`，`label = `${month+1}月``，`year = d.getFullYear()`），按本地日期月份归桶；`masteredSkills`：遍历 `profile.skills` 取 `level >= 2` 的 `label`，按 level 降序（稳定排序：构造 `{label, level, order}` 数组按 `level` 降序、同级 `order` 升序），截取前 6；`assessedSkillCount` = `level > 0` 的维度数。`profile === null` 时两个画像字段为空/0。
  - `summarizeYearbookExtras`：`hasGrowth = (heightStartCm > 0 && heightEndCm > 0) || (weightStartKg > 0 && weightEndKg > 0)`；`hasTravel = cities.length > 0 || subwayTrips > 0 || busTrips > 0`。
  - `parseYearbookExtras(json)`：`json` 为空或 `JSON.parse` 抛错 → `emptyYearbookExtras()`；用接口结构读取（缺省字段按 0/[]），数值 `< 0` 或非有限 → 0，`cities` 逐项 `trim`、去空、去重（保序）。
  - `buildYearbookPayload(childName, events, profile, extras, nowMs)`：`range = computeYearbookRange(nowMs)`，调用 `aggregateLearning` 与 `summarizeYearbookExtras` 组装返回。

- [ ] **Step 5: 在 DevEco Studio 跑 `YearbookStats.test.ets`**，确认所有用例 PASS。

- [ ] **Step 6: Commit**

```bash
git add entry/src/main/ets/models/YearbookModels.ets entry/src/main/ets/utils/YearbookStats.ets entry/src/ohosTest/ets/test/utils/YearbookStats.test.ets entry/src/ohosTest/ets/test/List.test.ets
git commit -m "feat(kids): add yearbook stats models and pure aggregation utils"
```

---

### Task 2: 预留数据存储键 + YearbookService

**Files:**
- Modify: `entry/src/main/ets/services/PreferencesService.ets`（`PreferenceKeys` 类内新增键）
- Create: `entry/src/main/ets/services/YearbookService.ets`

**Interfaces:**
- Consumes: Task 1 的全部纯函数；`getDatabaseService().getStarEventsInRange(startMs: number, endMs: number): Promise<StarEventRow[]>`（注意区间是 `[startMs, endMs)`）；`getChildProfileService().getProfile(): Promise<ChildKnowledgeProfile>`；`getPreferencesService().getString(key, def)` / `.setString(key, value)`
- Produces（`services/YearbookService.ets`）:
  - `class YearbookService { static getInstance(): YearbookService; buildPayload(nowMs?: number): Promise<YearbookPayload>; loadExtras(): Promise<YearbookExtras>; saveExtras(extras: YearbookExtras): Promise<void> }`
  - `function getYearbookService(): YearbookService`
- Produces（`PreferencesService.ets`）: `PreferenceKeys.YEARBOOK_EXTRAS_JSON = 'yearbook_extras_json'`

- [ ] **Step 1:** 在 `PreferenceKeys` 末尾加 `static readonly YEARBOOK_EXTRAS_JSON: string = 'yearbook_extras_json'`。

- [ ] **Step 2:** 写 `YearbookService`：
  - 单例模式与 `ChildProfileService` 一致（`private static instance`、`getInstance()`、模块级 `getYearbookService()`）。
  - `loadExtras()`：`const json: string = await getPreferencesService().getString(PreferenceKeys.YEARBOOK_EXTRAS_JSON, '')`；`return parseYearbookExtras(json)`（读取异常 catch 后返回 `emptyYearbookExtras()`）。
  - `saveExtras(extras)`：先走 `parseYearbookExtras(JSON.stringify(extras))` 做 clamp/去重（`JSON.parse` 合法），再 `setString(PreferenceKeys.YEARBOOK_EXTRAS_JSON, JSON.stringify(sanitized))`；异常 catch 记日志吞掉。
  - `buildPayload(nowMs: number = Date.now())`：整段 try/catch：
    ```ts
    const range: YearbookRange = computeYearbookRange(nowMs)
    const events: StarEventRow[] = await getDatabaseService().getStarEventsInRange(range.startMs, range.endMs + 1)
    const profile: ChildKnowledgeProfile = await getChildProfileService().getProfile()
    const extras: YearbookExtras = await this.loadExtras()
    return buildYearbookPayload(profile.childName.trim(), events, profile, extras, nowMs)
    ```
    catch 分支 `console.error('YearbookService', ...)` 后返回 `buildYearbookPayload('', [], null, emptyYearbookExtras(), nowMs)`。注意 `endMs + 1` 因为 DB 区间右开。
  - 文件顶部 import 所需类型与函数；不要引入任何 UI 依赖。

- [ ] **Step 3: Commit**（本任务暂未接入 UI，编译验证并入 Task 6；文件在 Task 6 被 Index import 后会参与全量编译）

```bash
git add entry/src/main/ets/services/PreferencesService.ets entry/src/main/ets/services/YearbookService.ets
git commit -m "feat(kids): add yearbook service and extras preference key"
```

---

### Task 3: CC0 背景音乐素材 + YearbookAudioService

**Files:**
- Create: `entry/src/main/resources/rawfile/yearbook/assets/bgm.mp3`
- Create: `entry/src/main/resources/rawfile/yearbook/CREDITS.txt`
- Create: `entry/src/main/ets/services/YearbookAudioService.ets`

**Interfaces:**
- Consumes: `media.createAVPlayer` / AVPlayer `stateChange`、`loop = true`、`setVolume(volume)`、`fd://` 路径（参考 `services/MusicAudioPlayer.ets` 的状态机）
- Produces（`services/YearbookAudioService.ets`）:
  - `class YearbookAudioService { static getInstance(): YearbookAudioService; start(context: common.UIAbilityContext): Promise<void>; stop(): void; setMuted(muted: boolean): void; duck(on: boolean): void; release(): void }`
  - `function getYearbookAudioService(): YearbookAudioService`

- [ ] **Step 1: 下载 CC0 曲目**（《And Just Like That》— Bryan Teoh，CC0 1.0，1:54，160kbps ~2.2MB，freepd.cn 镜像）：

```bash
mkdir -p entry/src/main/resources/rawfile/yearbook/assets
curl -sL --max-time 60 "https://freepd.cn/api/music/5570626561742f416e64204a757374204c696b6520546861742e6d7033" \
  -o entry/src/main/resources/rawfile/yearbook/assets/bgm.mp3
file entry/src/main/resources/rawfile/yearbook/assets/bgm.mp3
ls -lh entry/src/main/resources/rawfile/yearbook/assets/bgm.mp3
```

预期：`file` 输出含 `MPEG ADTS, layer III`（或 `Audio file with ID3`），大小约 2.2MB。若接口失效，改用备选《Ukulele Song》— Rafael Krux：`https://freepd.cn/api/music/5570626561742f556b756c656c6520536f6e672e6d7033`（~5.5MB），并在 CREDITS 中如实记录。

- [ ] **Step 2: 写 `entry/src/main/resources/rawfile/yearbook/CREDITS.txt`**：曲名、作者、来源站点与下载 URL、授权「CC0 1.0 Universal (Public Domain Dedication) — 免署名，可商用/剪辑/循环/随软件分发」。

- [ ] **Step 3: 实现 `YearbookAudioService.ets`**：
  - 常量：`BGM_RAWFILE = 'yearbook/assets/bgm.mp3'`、`BGM_CACHE_NAME = 'yearbook_bgm.mp3'`、`BGM_VOLUME = 0.3`、`BGM_DUCK_VOLUME = 0.08`。
  - 字段：`player: media.AVPlayer | null`、`currentFd: number = -1`、`muted: boolean = false`、`ducked: boolean = false`、`wantPlaying: boolean = false`、`starting: boolean = false`（防并发 start 建两个 player）。
  - `start(context)`：`wantPlaying = true`；若 `starting` 或 `player !== null` return；正式 play 前若 `muted` 则不播（只记 `wantPlaying`）。流程：把 rawfile 复制到 `${context.cacheDir}/yearbook_bgm.mp3`（`fileIo.accessSync` 已存在则跳过；否则 `context.resourceManager.getRawFileContentSync(BGM_RAWFILE)` 拿 `Uint8Array`，`fileIo.openSync(path, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC)` + `fileIo.writeSync(fd, buf.buffer)` + `fileIo.closeSync(fd)`；失败则直接 return，BGM 缺失不影响动画）→ `fileIo.openSync(path, READ_ONLY)` 记 fd → `media.createAVPlayer()` → 绑定 `stateChange`：`initialized` → `prepare()`；`prepared` → 设 `player.loop = true`、`player.setVolume(this.targetVolume())`、`player.play()`；`error` 记日志。`player.url = 'fd://' + fd`。所有异常吞掉并清理 `starting`。
  - `targetVolume()`：`muted ? 0 : (ducked ? BGM_DUCK_VOLUME : BGM_VOLUME)`。
  - `duck(on)`：`ducked = on`；若 `player` 存在且状态允许调 `setVolume`，try 调 `player.setVolume(this.targetVolume())`。
  - `setMuted(muted)`：`this.muted = muted`；若 `player` 在播放中 `setVolume(targetVolume())`；若未播放且 `muted === false && wantPlaying` 需要时重新拉起（simplest：若 `player === null` 且持有 lastContext 则再 `start(lastContext)`——在 `start` 里保存 `lastContext`）。注意静音也由 Web 侧停止 TTS，原生只负责 BGM。
  - `stop()`：`wantPlaying = false`；若 player 存在 try `player.pause()`（保留资源）；`release()`：`wantPlaying = false`；try `player.off('stateChange')`、`stop()`、`reset()`、`release()`；关闭 fd；清空引用（参考 `MusicAudioPlayer.releaseInternal`）。
  - 全部 public 方法内部 try/catch，任何音频失败不影响页面。

- [ ] **Step 4: Commit**

```bash
git add entry/src/main/resources/rawfile/yearbook/assets/bgm.mp3 entry/src/main/resources/rawfile/yearbook/CREDITS.txt entry/src/main/ets/services/YearbookAudioService.ets
git commit -m "feat(kids): add yearbook CC0 bgm asset and audio service"
```

---

### Task 4: rawfile 动画 HTML（上半：外壳 + 数据启动 + 场景框架 + 开场/学习场景）

**Files:**
- Create: `entry/src/main/resources/rawfile/yearbook/index.html`
- Create: `entry/src/main/resources/rawfile/yearbook/assets/yearbook.js`

**Interfaces:**
- Consumes: payload JSON 字符串（来自 `window.YearbookNativeBridge.getData()`；桥方法见 Task 6：`getData()`, `speak(text)`, `stopSpeak()`, `setMuted('1'|'0')`, `close()`）
- Produces（供 Task 5 使用，同一 JS 文件内）:
  - `window.YearbookApp = { restart(): void, skip(): void, getState(): { sceneIndex: number, paused: boolean } }`
  - 场景列表构建函数 `buildScenes(payload): SceneSpec[]`，`SceneSpec = { id: string, durationSec: number, narration: string, draw(ctx, t, W, H, payload): void }`

- [ ] **Step 1: 写 `index.html`**：`<!doctype html><html lang="zh-CN">`，`<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">`，`<title>我的这一年</title>`，内联 `<style>`（`html,body{margin:0;height:100%;background:#FFF8EF;overflow:hidden;touch-action:none;user-select:none}`，`#stage{display:block;width:100vw;height:100vh}`，顶部右侧按钮样式 `.top-btn`），`<canvas id="stage">`，`<script src="./assets/yearbook.js"></script>`。不含任何外部 URL。
- [ ] **Step 2: 写 `assets/yearbook.js` 骨架**（IIFE，严格模式）：
  - 常量色板（见 Global Constraints）；工具函数 `lerp`、`clamp01(x)`、`easeOutCubic`、`easeOutBack`、`fmtInt`。
  - 数据启动 `loadPayload()`：
    - 若 `typeof window.YearbookNativeBridge === 'undefined'` → 返回 `buildDemoPayload()`（demo：名字「小明」、learningDays 123、totalStars 456、5 类别各若干、12 个月桶、masteredSkills 3 个、extras 含 杭州/厦门 城市、subwayTrips 4、busTrips 12、height 112→118、weight 20→23；URL 带 `?demo=empty` 时返回空 payload 便于验证降级）。
    - 否则调 `window.YearbookNativeBridge.getData()`；若返回空串/非法 JSON/抛错 → 重试一次（`setTimeout 200ms`），仍失败 → `buildEmptyPayload()`（名字「小朋友」、全 0、12 个 0 桶、5 个 0 类别、`hasTravel=false`、`hasGrowth=false`）——**绝不返回 demo 数据**。
  - 场景构建 `buildScenes(payload)`：
    - 固定：`intro`（4s，旁白「{名字}，这是你的这一年」）、`learning`（10s，旁白「这一年你学习了 {天} 天，赚到了 {星} 颗星星」）、`ending`（5s，旁白「明年也要开开心心学习哦」）
    - 条件插入：`travel`（7s，仅 `payload.hasTravel`，旁白「你还去过了 {N} 座城市」+ 有地铁/公交次数时补「坐过 {n} 次地铁」/「{n} 次公交车」）；`growth`（7s，仅 `payload.hasGrowth`，旁白按填了的项拼：长高「你长高了 X 厘米」/ 体重「重了 X 公斤」）。
  - 场景框架 `run()`：全屏 canvas、DPR `Math.min(window.devicePixelRatio || 1, 2)`；`resize()` 监听；rAF 循环用 `performance.now()` 计算 `elapsed`；场景切换时调 `announce(scene.narration)`（见 Task 5 的音频逻辑占位：`speak(text)`，Task 4 先写成调用 `window.__yearbookAudio.speak` 的空实现，Task 5 填充）；点击/触摸 canvas → 跳下一场景；`document.visibilitychange` 切后台暂停计时、回前台续上；结尾场景不自动退出。
  - `buildDemoPayload()` / `buildEmptyPayload()` 也放这里；`window.YearbookApp = { restart, skip, getState }`。
- [ ] **Step 3: 绘制 `intro` 场景**：暖奶油底 + 柔和径向光晕 + 缓慢漂浮的小圆点/小星星；居中大字 `{名字}的这一年`、下方 `{rangeLabel}`；一个小星星角色从左侧滑入并轻轻上下浮动（画圆弧 + 星星多边形即可，满足 easeOutCubic 入场）。
- [ ] **Step 4: 绘制 `learning` 场景**：
  - 上半区两枚大数字：学习天数（`学习 N 天`）、总星星（`N 颗星星`），数字从 0 按 easeOutCubic 滚动到目标值（前 1.2s）；旁边画几颗弹出的小星星。
  - 中部 5 张圆角卡片（数学/英语/语文/小游戏/其他，按 payload `categories` 顺序），每张 tag 用其学科色（其他用 `#746E64`），依次在 0.3s 间隔 easeOutBack 弹出，显示 `label` + `count` + `unit`。
  - 底部 12 根柱状图（按 `monthly`）：每根 0.08s 起依次生长（高度 ∝ 最大 count，最大 0 时全画基线小点），柱下小字 `M月`（窄屏每 2 个月标一次避免挤）；总时长 10s 内完成。
  - 所有绘制使用相对 W/H 的比例坐标，竖屏/横屏自适配；文字用 `system-ui, -apple-system, 'HarmonyOS Sans', sans-serif`。
- [ ] **Step 5: 桌面浏览器验证**：直接双击 `entry/src/main/resources/rawfile/yearbook/index.html`（file:// 打开即可），确认：无 console 报错；开场与学习场景按时间自动推进；点击可跳过；窗口缩放不破版；`?demo=empty` 时学习场景全 0 正常显示且（Task 4 阶段）后续场景数量减少。记录实拍（截图）备查。
- [ ] **Step 6: Commit**

```bash
git add entry/src/main/resources/rawfile/yearbook/index.html entry/src/main/resources/rawfile/yearbook/assets/yearbook.js
git commit -m "feat(kids): add yearbook animation html with intro and learning scenes"
```

---

### Task 5: rawfile 动画 HTML（下半：出行/身体/结尾场景 + 语音桥 + 控件）

**Files:**
- Modify: `entry/src/main/resources/rawfile/yearbook/assets/yearbook.js`
- Modify: `entry/src/main/resources/rawfile/yearbook/index.html`（如需顶部按钮 DOM，也可全部 canvas 绘制）

**Interfaces:**
- Consumes: Task 4 的 `window.YearbookApp` / `buildScenes` / `payload`；桥 `window.YearbookNativeBridge` 的 `speak(text)`, `stopSpeak()`, `setMuted('1'|'0')`, `close()`
- Produces: 最终可播动画；`window.__yearbookAudio` 内部对象 `{ speak(text), stopSpeak(), setMuted(boolean) }`

- [ ] **Step 1: 实现音频控制对象 `window.__yearbookAudio`**：
  - `let muted = false`；`speak(text)`：`if (muted || !text) return;` 若桥存在调 `bridge.stopSpeak()` 再 `bridge.speak(text)`（try/catch）；`stopSpeak()`：桥存在时 `bridge.stopSpeak()`；`toggleMute()`：翻转 `muted`，`bridge.setMuted(muted ? '1' : '0')`，静音时同时 `stopSpeak()`。
  - 在场景进入时（`announce(scene.narration)`）调用 `speak`；离开场景（点击跳过 / 重启 / 关闭 / 静音 / 切后台）先 `stopSpeak()`；回前台且非静音时对当前场景重新 `speak`。
- [ ] **Step 2: 绘制 `travel` 场景**（仅 `hasTravel`）：
  - 标题「我去过的地方」；`extras.cities` 城市名胶囊依次 easeOutBack 弹出（居中换行排布，最多展示前 8 个，多于 8 个末尾显示 `…等 N 座城市`）；下方两行计数（`坐地铁 N 次` / `坐公交 N 次`，数字滚动，次数为 0 的不显示该行）；底部画一条简化道路，小公交/小地铁图标沿路来回滑动。
- [ ] **Step 3: 绘制 `growth` 场景**（仅 `hasGrowth`）：
  - 左侧画竖直身高尺（刻度线 + 若干数字），小人从 `heightStartCm` 高度长到 `heightEndCm` 高度（easeOutCubic，2.5s），顶部标注「长高了 X 厘米」（仅 `heightStartCm>0 && heightEndCm>0` 时）；
  - 右侧画体重秤/圆环，数字从 `weightStartKg` 滚到 `weightEndKg`，标注「重了 Y 公斤」（仅 `weightStartKg>0 && weightEndKg>0` 时）；只有一项填了就只画那一项（另一侧不画）。
- [ ] **Step 4: 绘制 `ending` 场景**：大星星 + 「这一年你一共得到 N 颗星星」+ 一句鼓励语 + 圆角按钮「再看一遍」（点击调 `restart()`；注意点击按钮时不要同时触发视频跳转，用命中区判断或 `stopPropagation` 方式阻止冒泡）。
- [ ] **Step 5: 顶部控件**：右上角 ✕ 按钮（canvas 绘制 + 命中检测，点击 `bridge.close()`，无桥时无操作）；左上/右上小喇叭按钮（绘制开/关两种图标，点击 `toggleMute()` 并阻止跳场景）——都画在 canvas 上，用 `pointerdown` 坐标命中判断，避免额外 DOM。
- [ ] **Step 6: 桌面浏览器验证**（无桥 → demo 数据）：完整播放 5 个场景（含出行/身体）；点击画面跳转生效；「再看一遍」回到开场；✕ 与静音不报错；打开 `index.html?demo=empty` 只播开场→学习（全 0）→结尾；用 DevTools 模拟手机竖屏尺寸（390×844）与横屏（844×390）布局均不越界。
- [ ] **Step 7: Commit**

```bash
git add entry/src/main/resources/rawfile/yearbook/assets/yearbook.js entry/src/main/resources/rawfile/yearbook/index.html
git commit -m "feat(kids): finish yearbook travel/growth/ending scenes with audio and controls"
```

---

### Task 6: 原生集成（入口按钮 + 全屏覆盖层 + Index 接线）

**Files:**
- Create: `entry/src/main/ets/components/YearbookPlayerCover.ets`
- Modify: `entry/src/main/ets/components/kids/KidsHomeView.ets`
- Modify: `entry/src/main/ets/pages/Index.ets`

**Interfaces:**
- Consumes: Task 1/2 的 `getYearbookService().buildPayload()`、`YearbookRange` 无关字段（只用 payload JSON）；Task 3 的 `getYearbookAudioService()`；Task 4/5 的 `resource://rawfile/yearbook/index.html` 与桥方法
- Produces:
  - `@ComponentV2 export struct YearbookPlayerCover { @Param payloadJson: string = ''; @Event onClose: () => void = () => {} }`
  - `KidsHomeView` 新增 `@Event onOpenYearbook: () => void = () => {}`
  - `Index` 新增 `@Local showYearbookCover: boolean = false`、`@Local yearbookPayloadJson: string = ''`、`private openYearbook(): void`、`@Builder private YearbookCoverBuilder()`

- [ ] **Step 1: `KidsHomeView.ets` 加入口**
  - import `isYearbookWindow` from `../../utils/YearbookStats` 与 `KIDS_ACCENT`、`KIDS_ACCENT_2`、`KIDS_ON_HERO` 等现有 tokens（按实际用到的）。
  - 新增 `@Event onOpenYearbook: () => void = () => {}`；@Local `showYearbookEntry: boolean = false`；`aboutToAppear()` 里 `this.showYearbookEntry = isYearbookWindow(Date.now())`。
  - scroll Column 内在 `this.HeroCard()` 之后、`this.SubjectSection()` 之前加：
    ```ts
    if (this.showYearbookEntry) {
      this.YearbookEntryCard()
    }
    ```
  - 新增 `@Builder YearbookEntryCard()`：整宽 `Row`，`padding({ left: 16, right: 16, top: 12, bottom: 12 })`、`borderRadius(18)`、`linearGradient({ angle: 135, colors: [[KIDS_ACCENT_2, 0], [KIDS_ACCENT, 1]] })`、轻阴影 `shadow({ radius: 8, color: '#26FF9F43', offsetY: 3 })`；左侧 `Image($rawfile('kids/star.svg')).width(24).height(24)`；中间 `Column`：标题「我的这一年」`fontSize(16) fontWeight(FontWeight.Bold) fontColor(KIDS_ON_HERO)` + 副标题「看看这一年的成长足迹」`fontSize(12) fontColor(KIDS_ON_HERO)`；右侧 `Image($rawfile('kids/chevron.svg')).width(16).height(16)`；`.onClick(() => this.onOpenYearbook())`；`.accessibilityText('我的这一年，看看这一年的成长足迹')`。

- [ ] **Step 2: 新建 `components/YearbookPlayerCover.ets`**
  - 文件头注释说明用途；`import { webview } from '@kit.ArkWeb'`、`import { common } from '@kit.AbilityKit'`、`import { ServiceRegistry } from '../services/ServiceRegistry'`、`import { getYearbookAudioService } from '../services/YearbookAudioService'`（import 路径以仓库实际位置为准）。
  - 桥类 `YearbookNativeBridge`（同文件，参考 `CityNativeBridge`）：
    ```ts
    class YearbookNativeBridge {
      getDataHandler: () => string = (): string => ''
      closeHandler: () => void = (): void => {}
      speakHandler: (text: string) => void = (): void => {}
      stopSpeakHandler: () => void = (): void => {}
      muteHandler: (muted: string) => void = (): void => {}
      getData(): string { return this.getDataHandler() }
      close(): string { this.closeHandler(); return 'true' }
      speak(text: string): string { this.speakHandler(text); return 'true' }
      stopSpeak(): string { this.stopSpeakHandler(); return 'true' }
      setMuted(muted: string): string { this.muteHandler(muted); return 'true' }
    }
    ```
  - `@ComponentV2 export struct YearbookPlayerCover`：`@Param payloadJson: string = ''`、`@Event onClose: () => void = () => {}`；私有 `controller: webview.WebviewController = new webview.WebviewController()`、`bridge: YearbookNativeBridge = new YearbookNativeBridge()`、`uiContext: UIContext | null = null`。
  - `aboutToAppear()`：`this.uiContext = this.getUIContext()`；绑定 bridge handlers：
    - `getDataHandler = () => this.payloadJson`
    - `closeHandler = () => this.runOnUi(() => this.onClose())`
    - `speakHandler = (text) => this.speakNarration(text)`
    - `stopSpeakHandler = () => this.stopNarration()`
    - `muteHandler = (muted) => getYearbookAudioService().setMuted(muted === '1')`
    - `getYearbookAudioService().start(getContext(this) as common.UIAbilityContext).catch(...)`
  - `aboutToDisappear()`：`this.stopNarration()`；`getYearbookAudioService().release()`。
  - `runOnUi(task)`：`uiContext.runScopedTask(task)`（参考 `CityEnglishCard`：代理回调可能不在 UI 线程）。
  - `speakNarration(text)`：try `ServiceRegistry.tts().stop()`；`getYearbookAudioService().duck(true)`；`ServiceRegistry.tts().speak(text, { onStart: () => {}, onComplete: () => getYearbookAudioService().duck(false), onError: (e) => { getYearbookAudioService().duck(false); console.warn(...) } }, 0.85).catch((e) => { getYearbookAudioService().duck(false); })`。**所有分支都保证 duck(false)**。
  - `stopNarration()`：try `ServiceRegistry.tts().stop()`；`getYearbookAudioService().duck(false)`。
  - `build()`：`Web({ src: 'resource://rawfile/yearbook/index.html', controller: this.controller }).width('100%').height('100%').javaScriptAccess(true).zoomAccess(false).horizontalScrollBarAccess(false).verticalScrollBarAccess(false).backgroundColor('#FFF8EF').javaScriptProxy({ object: this.bridge, name: 'YearbookNativeBridge', methodList: ['getData', 'close', 'speak', 'stopSpeak', 'setMuted'], controller: this.controller })`。整组件宽高 100%。

- [ ] **Step 3: 修改 `pages/Index.ets`**
  - import `YearbookPlayerCover`、`getYearbookService`。
  - 在 `@Local showCartoonCover` 附近新增：
    ```ts
    @Local showYearbookCover: boolean = false
    @Local yearbookPayloadJson: string = ''
    ```
  - 新增方法：
    ```ts
    private async openYearbook(): Promise<void> {
      if (this.showYearbookCover) {
        return
      }
      try {
        const payload: YearbookPayload = await getYearbookService().buildPayload()
        this.yearbookPayloadJson = JSON.stringify(payload)
      } catch (error) {
        this.yearbookPayloadJson = ''
      }
      this.showYearbookCover = true
    }
    ```
    （`YearbookPayload` 从 `models/YearbookModels` import；失败时 `payloadJson` 为空，Web 按空 payload 播。）
  - 在 `KidsRoot()` 的 `KidsHomeView({...})` 里加 `onOpenYearbook: (): void => { void this.openYearbook() }`。
  - 新增 `@Builder private YearbookCoverBuilder()`：
    ```ts
    YearbookPlayerCover({
      payloadJson: this.yearbookPayloadJson,
      onClose: (): void => {
        this.showYearbookCover = false
      }
    })
    ```
  - 在 `build()` 根 `Stack` 里紧挨卡通覆盖层那组 `Column().width(0).height(0).bindContentCover(...)` 之后加同构的一组：
    ```ts
    Column()
      .width(0)
      .height(0)
      .bindContentCover($$this.showYearbookCover, this.YearbookCoverBuilder(), {
        modalTransition: ModalTransition.NONE,
        backgroundColor: '#FFF8EF',
        onWillDismiss: (action: DismissContentCoverAction) => {
          action.dismiss()
        },
        onDisappear: () => {
          this.showYearbookCover = false
        }
      })
    ```
    保持每个 `bindContentCover`/`bindSheet` 挂在独立组件上的既有约定。

- [ ] **Step 4: 全量编译验证**

```bash
DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk \
  /Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw assembleHap \
  --mode module -p product=default -p buildMode=debug
```

预期：`BUILD SUCCESSFUL`，产物 `entry/build/default/outputs/default/entry-default-signed.hap`。若有 ArkTS 严格模式报错（10605038/10605040/10605074 等）按仓库约定修（显式类型注解、不用解构、不用 `@Builder` 内 const）。

- [ ] **Step 5: 真机/模拟器手工验收**（当前日期 12/21 在窗口内，按钮应直接出现）：
  1. 儿童主屏 hero 下方出现「我的这一年」卡片；点开全屏动画，能听到 CC0 背景音乐和中文旁白；右上 ✕ 可关闭，关闭后音乐停止、再次打开不叠播。
  2. 动画数字与主屏/星星数据大致吻合（学习天数、星星总数、各科次数、12 月柱状图）。
  3. 修改设备日期到 6 月 → 按钮消失（验证窗口判断，验完调回）。
  4. 静音按钮生效：点击后音乐降为静音、当前旁白停止、后续场景不再朗读。
  5. 杀进程重开、锁屏/切后台回来：无崩溃，BGM 不残留。

- [ ] **Step 6: Commit**

```bash
git add entry/src/main/ets/components/kids/KidsHomeView.ets entry/src/main/ets/components/YearbookPlayerCover.ets entry/src/main/ets/pages/Index.ets
git commit -m "feat(kids): wire yearbook entry button and fullscreen animation cover"
```

---

## 自检记录

- Spec §3.1 入口与窗口 → Task 6（KidsHomeView + isYearbookWindow）；§3.2 统计口径 → Task 1；§3.3 预留数据 → Task 1/2；§3.4 payload → Task 1/2；§3.5 原生结构 → Task 2/3/6；§3.6 动画 → Task 4/5；§3.7 测试 → Task 1；§3.9 音乐/旁白 → Task 3/5/6。无遗漏。
- 类型一致性：`YearbookPayload` / `YearbookExtras` / `YearbookRange` / `YearbookFlags` 全计划同名；桥方法名 `getData`/`close`/`speak`/`stopSpeak`/`setMuted` 在 Task 4/5/6 一致；`resource://rawfile/yearbook/index.html` 一致；BGM 路径 `yearbook/assets/bgm.mp3` 在 Task 3 与 `getRawFileContentSync` 一致。
- Review Focus 5 项均已落到对应任务的测试/验收步骤。
