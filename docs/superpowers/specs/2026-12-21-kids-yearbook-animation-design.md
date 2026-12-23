# 儿童主屏「我的这一年」成长动画 — 设计文档

**日期：** 2026-12-21
**范围：** 儿童模式主屏入口 + 近一年学习数据聚合 + rawfile HTML 动画全屏播放 + 身体/出行数据的预留存储
**状态：** 待评审

---

## 1. 意图与背景

给小朋友看一个「这一年的成长足迹」动画：点一下主屏上的入口按钮，全屏播放一段约半分钟的程序动画，回顾最近一年在应用里学到的东西（学习天数、星星、各科做了多少、每月分布），并预留「去过哪些城市 / 坐过几次地铁、公交」和「长高了多少、重了多少」两段成长场景——这两类数据应用里目前没有，先把存储结构、数据通路和动画场景都做好，后面由家长在设置里补录后自动显示。

入口只在每年 **12 月 15 日 到 次年 1 月 15 日** 期间出现在儿童主屏，小朋友自己点开看；其余日期不显示。

### 目标

- 儿童主屏在时间窗口内出现入口按钮，小朋友点击后全屏播放动画
- 学习数据全部来自应用内真实记录（`star_events` + 孩子画像），按「最近一年」实时聚合
- 出行 / 身体变化两段场景与数据模型一次做好：数据为空时自动跳过该场景；一旦家长以后填了数据就自动出现
- 数据聚合写成可测纯函数 + hypium 单测；动画视觉接近 `pelican-art-ride.html` 的 Canvas 2D 程序动画质感

### 非目标（本期不做）

- 家长端补录界面（身高 / 体重 / 城市 / 地铁公交次数的填写页）——本期只留存储键、读写函数和动画消费路径
- 导出视频 / 分享 / 上传云端
- 成人模式下的入口
- 联网在线拉取音乐（BGM 随包离线内置）

### 反目标

- 不修改儿童主屏现有布局语义（hero / 学科卡 / 学习乐园保持不变，入口是追加的一块）
- 不引入任何外部网络资源或第三方 JS 库（动画 HTML 完全离线自包含）
- 不因为动画数据聚合失败阻塞主屏或进入失败——任何异常回退到空数据也能播

---

## 2. 方案对比（已选定 A）

| 方案 | 说明 | 取舍 |
|------|------|------|
| **A. rawfile HTML + ArkWeb 全屏覆盖层（已选）** | Canvas 2D + rAF 自包含 HTML 放 `rawfile/yearbook/`，原生聚合数据后经 `javaScriptProxy` 注入；`bindContentCover` 全屏播放（沿用 `CartoonPlayerCover` 模式） | 动画表现力强、可独立在浏览器里用 demo 数据调视觉；代价是多一个 Web 容器和一层数据桥。项目内已有 9 处 Web 加载 rawfile 先例 |
| B. 纯 ArkUI 原生页面 | NavDestination / 全屏层 + ArkUI 属性动画或 Canvas | 不依赖 Web 运行时、体积小，但多段编排动画开发成本高、视觉上限低 |

选择 A：与 `pelican-art-ride.html` 同源做法，且项目基建成熟。

---

## 3. 已确定的设计决定

### 3.1 入口与时间窗口（`KidsHomeView`）

- 判定纯函数：`isYearbookWindow(nowMs: number): boolean` —— 用设备本地时间，`(month === 11 && day >= 15) || (month === 0 && day <= 15)`（JS month 0-based），两端包含。
- 按钮文案：标题「我的这一年」，副标题「看看这一年的成长足迹」。位置：儿童主屏「继续学习」hero 之后、2×2 学科卡之前，一行整宽暖色胶囊卡片（风格沿用 Kids UI 圆角 + 轻阴影，品牌色用 `KidsBrandTokens` 的琥珀系）。
- 不显示时完全不渲染，不占位。日期判断在组件 `aboutToAppear` / `onSessionsChanged` 时刷新（页面跨午夜停留的极端情况忽略）。
- 点击仅抛 `@Event onOpenYearbook: () => void`，由 `Index` 负责加载数据并打开覆盖层。
- 仅儿童模式可见（按钮在 KidsHomeView 内）。

### 3.2 数据窗口与统计口径（`utils/YearbookStats.ets`）

- 时间范围：`computeYearbookRange(nowMs)` → **最近 12 个自然月**：`startMs` = 当前月的 11 个月前的那个月 1 日 00:00（本地时间，如 2026-12 查看 → 2026-01-01 00:00），`endMs = nowMs`。这样时间范围与下方 12 个 `monthly` 桶**完全对齐**，月柱之和恒等于总星星/学习天数口径。文字标签 `YYYY.MM — YYYY.MM`（起止年月）。
- 数据源：
  - `DatabaseService.getStarEventsInRange(startMs, endMs)`（走 `created_at` 索引）
  - `ChildProfileService.getProfile()`（`childName`、`skills`）
  - Preferences `yearbook_extras_json`（见 3.3）
- 学习统计 `aggregateLearning(events, profile, nowMs)`：
  - `learningDays`：范围内事件的本地日期（YYYY-MM-DD）去重数
  - `totalStars`：范围内所有事件 `stars` 之和
  - `categories`：固定 5 个桶，按事件条数计 `count`、按 `stars` 之和计 `stars`（0 星事件也计入 `count`，代表「做了/玩了」）。学科归属对齐 `models/LearningDashboardModels.ets` 的 `dashSubjectOfActivity`（含历史遗留类型，真实历史数据里存在这些 activityType，不能丢进 other）：

    | id | 标签 | 单位 | activityType |
    |----|------|------|--------------|
    | `math` | 数学 | 题 | `math_quiz`, `vertical_math`；遗留：`shape_quiz`, `shape_teach`, `shape_puzzle`, `vertical_arithmetic`, `math_level_game` |
    | `english` | 英语 | 题 | `english_quiz`, `picture_vocab`, `listening_quiz`；遗留：`room3d_english`（3D 探索类不写星星事件，无需列入） |
    | `chinese` | 语文 | 题 | `pinyin_quiz`, `handwriting_practice`, `hanzi_card`, `pinyin_card`, `picture_talk`, `chinese_quiz`；遗留：`pinyin_reading`, `chinese_literacy` |
    | `games` | 小游戏 | 局 | `number_puzzle`, `maze`, `sudoku`, `matching_pairs`, `memory_match`, `categorization`, `snake_game`, `whack_a_mole`, `bubble_shooter`, `music_ear`, `chain_factory` |
    | `other` | 其他 | 次 | `chat_correct`, `map_quiz`, `map_puzzle`，以及任何未来未知类型（兜底桶，保证事件不丢） |

  - `monthly`：就是上表时间范围对应的 **12 个自然月**（key `YYYY-MM`，label `M月`，附 `year`），每桶 `count` + `stars`，没有活动的月份填 0；`sum(monthly)` 恒等于 `totalStars` 与事件总数
  - `masteredSkills`：画像中 `level >= 2` 的维度 `label`，按 level 降序（同级按定义顺序），最多 6 个；`assessedSkillCount`：`level > 0` 的维度数
- 空数据（新用户 / 0 事件）必须返回全 0 结构而不是 `null`，动画照常播放。

### 3.3 预留数据（身高/体重/出行）

- 存储键：`PreferenceKeys.YEARBOOK_EXTRAS_JSON = 'yearbook_extras_json'`，Preferences 单条 JSON 字符串，缺省视为全空。
- 模型 `YearbookExtras`（全部字段可缺省，0 / `[]` 表示未填写）：

  ```json
  {
    "heightStartCm": 0, "heightEndCm": 0,
    "weightStartKg": 0, "weightEndKg": 0,
    "cities": ["杭州", "厦门"],
    "subwayTrips": 0, "busTrips": 0
  }
  ```

- 派生布尔值（在 `buildYearbookPayload` 里算好）：
  - `hasGrowth` = (`heightStartCm > 0 && heightEndCm > 0`) || (`weightStartKg > 0 && weightEndKg > 0`)
  - `hasTravel` = `cities.length > 0` || `subwayTrips > 0` || `busTrips > 0`
- 本期 `YearbookService` 提供 `loadExtras()` / `saveExtras(extras)` 两个方法给后续家长设置页调用；不建任何 UI。`saveExtras` 写入前 clamp 负数→0、城市去空串去重。
- 数据为空时动画跳过对应场景（出行 / 身体变化），不显示「待填写」这类占位文字。

### 3.4 传给 HTML 的 Payload（JSON 字符串）

```json
{
  "childName": "小明",
  "rangeLabel": "2025.12 — 2026.12",
  "learning": {
    "learningDays": 123,
    "totalStars": 456,
    "categories": [
      {"id": "math", "label": "数学", "unit": "题", "count": 80, "stars": 80}
    ],
    "monthly": [
      {"key": "2026-01", "year": 2026, "label": "1月", "count": 10, "stars": 20}
    ],
    "masteredSkills": ["拼音认读", "加法"],
    "assessedSkillCount": 12
  },
  "extras": { "heightStartCm": 112, "heightEndCm": 118, "weightStartKg": 20,
              "weightEndKg": 23, "cities": ["杭州"], "subwayTrips": 4, "busTrips": 12 },
  "hasTravel": true,
  "hasGrowth": true
}
```

`childName` 为空串时动画显示默认称呼「小朋友」。

### 3.5 原生侧结构

| 文件 | 职责 |
|------|------|
| `models/YearbookModels.ets` | 上述全部接口 + `emptyYearbookExtras()` 等工厂函数（ArkTS 严格模式：内联对象字面量必须显式标注类型，禁止解构） |
| `utils/YearbookStats.ets` | 纯函数：`isYearbookWindow`、`computeYearbookRange`、`buildYearbookPayload(childName, events, profile, extras, nowMs)`、`summarizeExtras(extras)`；无 ArkUI / 无 DB 依赖 |
| `services/YearbookService.ets` | 单例 `getYearbookService()`：`buildPayload(nowMs?)`（查 DB + 画像 + Preferences，异常吞掉回退空数据）；`loadExtras()` / `saveExtras(extras)` |
| `components/YearbookPlayerCover.ets` | `@ComponentV2` 全屏覆盖层：`@Param payloadJson: string`、`@Event onClose`；全屏 `Web({ src: 'resource://rawfile/yearbook/index.html', controller })`，`javaScriptProxy` 注入对象名 `YearbookNativeBridge`，类内方法 `getData(): string`（同步返回 `payloadJson`）、`close()`（触发 `onClose`）、`speak(text)` / `stopSpeak()`（转 `ServiceRegistry.tts()`）、`setMuted(on)`（BGM 静音开关）；背景色 `#FFF8EF`；覆盖全窗口（沿用卡通覆盖层 `bindContentCover` 挂法）；持有 `YearbookAudioService` 播 BGM |
| `services/YearbookAudioService.ets` | BGM 播放单例：首次 `start(context)` 时把 `rawfile/yearbook/assets/bgm.mp3` 复制到 `context.cacheDir`（已存在则跳过），照搬 `MusicAudioPlayer` 的 `media.createAVPlayer` + `fd://` 状态机（initialized→prepare→prepared→play），`player.loop = true` 循环；`start(context)` / `stop()` / `setMuted(muted)` / `duck(on)`（`player.setVolume(0.3 / 0.22)`，TTS 期间仅轻微压低保持中等音量）/ `release()`（停播 + 释放 AVPlayer，覆盖层消失时调）。注：SDK 的 `SoundPool` 没有 setVolume，所以不用 SoundPool，改用 AVPlayer 才能做 TTS 朗读时的 duck |
| `components/kids/KidsHomeView.ets` | 新增 `@Event onOpenYearbook`；窗口内渲染入口卡片 |
| `pages/Index.ets` | 新增 `showYearbookCover` / `yearbookPayloadJson` 状态与 `openYearbook()`（异步取 payload → JSON 字符串 → 打开覆盖层）；给 `KidsHomeView` 传 `onOpenYearbook`；根 `Stack` 里加 `Column().width(0).height(0).bindContentCover(...)`（参照现有卡通覆盖层，`ModalTransition.NONE`，`onWillDismiss` 直接 dismiss） |
| `services/PreferencesService.ets` | `PreferenceKeys.YEARBOOK_EXTRAS_JSON` |

### 3.6 rawfile 动画（`rawfile/yearbook/`）

- 文件：`index.html` + `assets/yearbook.js`（+ 内联少量 CSS，不引外部资源/字体）。
- 数据入口：脚本启动时读 `window.YearbookNativeBridge.getData()`。
  - **仅在 `typeof window.YearbookNativeBridge === 'undefined'`（桌面浏览器直接打开预览）时**才使用内置 demo 数据（含 `hasTravel/hasGrowth=true` 的样例，便于调出行/身体两段视觉）。
  - 真机上桥对象存在但 `getData()` 返回空串/非法 JSON 时，**绝不能显示 demo 数据**——按空 payload 渲染（名字「小朋友」、数字全 0、跳过出行/身体场景）。
  - 为避免注入时序问题，脚本在读取失败时等待 DOMContentLoaded 后重试一次，仍无桥才走 demo。
- 渲染：全屏 Canvas 2D + `requestAnimationFrame`，按 `performance.now()` 时间轴推进（不依赖固定帧率）；DPR 上限 2；横竖屏都自适应（儿童手机大概率竖屏）。
- 场景顺序（自动播放，单击/触摸画面跳到下一场景）：
  0. **开场**：暖奶油底色，小朋友名字 +「我的这一年」+ 年份范围，一个小星星角色飞入
  1. **学习足迹**：学习天数 / 总星星数字滚动；数学·英语·语文·小游戏·其他 **5 张卡片**依次弹出并显示次数（`other` 用中性灰卡，保证卡片次数之和与总事件数对得上）；底部 12 个月柱状图逐月生长
  2. **出行**（仅 `hasTravel`）：去过 N 座城市——城市名胶囊依次弹出；地铁 / 公交次数数字滚动，小地铁 / 小公交沿路线跑
  3. **身体变化**（仅 `hasGrowth`）：身高尺刻度 + 小人长高动画，显示「长高了 X 厘米」；体重秤动画显示「重了 X 公斤」（只填了其中一项就只播那一项）
  4. **结尾**：总星星数 + 鼓励语 +「再看一遍」按钮
- 控件：右上角 ✕ 始终可见（点击调 `YearbookNativeBridge.close()`）；顶部小喇叭按钮切换静音（调 `bridge.setMuted` + 本地停止朗读）；结尾页「再看一遍」从头播；页面切后台（`visibilitychange`）暂停计时。
- 视觉品牌：底色 `#FFF8EF`，墨色 `#24211C`，学科色沿用 KidsBrandTokens（数学 `#4E8FE0`、英语 `#35A98A`、语文 `#E2603C`、游戏 `#8B72E0`），星星琥珀 `#FF9F43`。文案面向 6–7 岁小朋友，字少、数大。
- 不强制横屏（与卡通播放层不同），竖屏优先适配。

### 3.7 测试

- `entry/src/ohosTest/ets/test/utils/YearbookStats.test.ets`（hypium）覆盖：
  - `isYearbookWindow`：12/14 否、12/15 是、1/15 是、1/16 否、年中否
  - `computeYearbookRange`：起点为 11 个月前那个月的 1 日 00:00（本地时间），与 `monthly[0]` 对齐；跨年（1 月查看）正确
  - `buildYearbookPayload`：空事件全 0；5 分桶归属（含遗留类型 `shape_quiz`/`room3d_english`/`pinyin_reading` 等、`map_*`→other、未知类型→other、`picture_vocab` 只进 english 不重复计）；`learningDays` 去重；`totalStars` 求和；`sum(monthly) === totalStars` 且 12 个月桶对齐；`masteredSkills` level≥2 过滤排序；`hasTravel` / `hasGrowth` 各分支
- 动画 HTML 在桌面浏览器用内置 demo 数据预览验收（含无出行/无身体数据的分支，可在 demo 数据里关掉验证）
- 注：CLI 的 `hvigorw test` 不可用（已知问题），单测写到 `ohosTest`，在 DevEco Studio 中运行；CLI 侧用 `assembleHap` 验证编译（新文件都要被实际 import，避免未编译盲区）

### 3.8 已知约束 / 踩坑提醒

- ArkTS 严格模式：对象字面量必须显式类型（`10605038`/`10605040`）、禁止解构、`@Builder` 体内不能写 `const`。
- `javaScriptProxy` 的桥对象建议用类实例（类里写 `getData()` / `close()` 方法），同步返回字符串；HTML 侧 `window.YearbookNativeBridge.getData()`。
- rawfile 相对路径由 ArkWeb 同源解析，无需 `fileAccess`；页面内不能依赖 `localStorage` 以外的新 API。
- `star_events` 存在 0 星记录，聚合口径已按「事件条数 vs 星星求和」分开定义，别只数 `stars > 0`。
- 日期窗口判定用本地时间（`Date` 的 `getMonth/getDate`），不要用 UTC。

### 3.9 背景音乐与语音旁白

**背景音乐（随包离线内置）**

- 素材来源：**CC0 1.0 公共领域** 曲目（免署名、可商用、可剪辑循环、可随软件分发），从 FreePD 镜像站 `freepd.cn` 下载（原站 `freepd.com` 已下线）。候选：
  - 《And Just Like That》— Bryan Teoh，1:54，160kbps 约 2.2MB，原站描述「fun, shiny, clean toddler and playful」
  - 《Ukulele Song》— Rafael Krux，2:19，320kbps 约 5.5MB（可压缩）
  - 直接下载接口形如 `https://freepd.cn/api/music/<hex(路径)>`（已实测返回 `audio/mpeg`）；实现时下载后可用 ffmpeg 压到 ~1.5MB 或截取 60–90 秒并做首尾淡入淡出保证循环自然
- 落盘：`rawfile/yearbook/assets/bgm.mp3`，同目录 `CREDITS.txt` 写明曲名 / 作者 / 来源 URL / CC0 授权（虽免署名，留档便于合规核查）
- 播放：原生 `YearbookAudioService`（AVPlayer 循环，见 3.5 表）；覆盖层出现时 `start(context)`，关闭（`onClose` / `aboutToDisappear`）时 `release()`；音量约 0.3 当背景垫乐（TTS 期间 duck 到 0.22，保持中等音量），不做网页内 `<audio>`（避免 ArkWeb 自动播放手势限制）

**语音旁白**

- ArkWeb 没有 `speechSynthesis`（项目已知踩坑），语音走 `javaScriptProxy` 桥：Web 调 `window.YearbookNativeBridge.speak(text)` → 原生 `ServiceRegistry.tts().speak(text, {onStart, onComplete, onError}, 0.85)`；`stopSpeak()` 转 `tts.stop()`
- 每个场景进入时调用 `speak(旁白脚本)`，切场景/跳过/关闭/静音时先 `stopSpeak()`；朗读期间 BGM 轻微压低（0.3→0.22），完成/出错恢复
- 旁白脚本很短的儿童口吻句子（例：开场「小明，这是你的这一年」；学习「这一年你学习了 123 天，赚到了 456 颗星星」；出行「你还去过了 3 座城市」；身体「你长高了 6 厘米」；结尾「明年也要开开心心学习哦」）
- **降级**：TTS 未初始化 / 朗读报错 / 静默失败时捕获并忽略，动画照常播放、文字仍在画面上；不弹错误提示
- 没有单独的语音开关：与静音按钮联动（静音时 `stopSpeak()` 且不再调 `speak`；取消静音后下一次场景切换恢复朗读）

---

## 4. 留给实现者决定的部分

- 动画的具体美术风格、角色造型、转场缓动、每个场景的精确秒数（总时长建议 25–40 秒）。视觉参考文件在本仓库之外：`/Users/mac/pelican-art-ride.html`（单文件 Canvas 2D 程序动画，可直接打开看效果）
- 入口卡片的具体图标（可用 `rawfile/kids/star.svg` 或内联简单图形）与微动效
- 场景文案措辞（保持短句、儿童口吻）
- 沙盒边界情况下的降级文案（如数据加载失败时显示 0 也能播）
- BGM 具体选哪首候选曲、是否用 ffmpeg 裁剪重编码，以及旁白的最终措辞（见 §3.9）

---

## 5. 增量扩充 1：数学小达人场景（2026-12-22）

在三段式动画的学习足迹之后、出行之前插入 `math` 场景（`hasMath === true` 时显示），展示 4 项数学能力的「学会程度」+ 对应动画：

| 展示项 | 画像维度（0–5 档） | 刷题轨（MathQuizHistoryService） |
|--------|---------------------|-----------------------------------|
| 加法 | `math_addition` | `add`（1–15 级，如「100 以内进位/退位」） |
| 减法 | `math_subtraction` | `sub`（1–15 级） |
| 认识时间 | `math_time` | `clock`（1–4 级：整点/半点/5 分刻度/临近整点） |
| 认识形状 | `math_shapes` | `shape`（1–5 级：认名/数边/数角） |

- **程度口径（已确认）**：画像 5 档为主视觉——等级词（0 未开始 / 1 入门 / 2 初步 / 3 中等 / 4 良好 / 5 精通）+ 5 颗星进度；刷题明细为副信息——当前能力标签 + 本级进度 `correct_at_level / needed`，仅当画像 level>0 或该 track 有真实刷题记录（`getEffectiveProgress(track).updatedAt > 0`）时显示，避免新用户被兜底第 1 级误导。
- **场景显隐**：4 项任一画像 level > 0 或任一 track 有真实记录 → `hasMath = true`，否则跳过整个场景。
- **Payload 新增**：`mathSkills: YearbookMathSkill[]`（固定 4 项，id `add|sub|clock|shape`）+ `hasMath: boolean`。字段：`id, label, level, levelLabel, trackLevel, trackLabel, correctAtLevel, needed, hasTrackDetail`。
- **场景排版**：标题「数学小达人」+ 4 张卡片（竖屏 2×2 / 横屏 2×2 居中）；每张卡含技能名、等级词 chip、5 星进度、底部刷题明细或「还没开始，等你来挑战」，中间是该技能的循环动画：
  - 加法：两串小星星从左右滑入合并，`3 + 4 = 7`
  - 减法：7 个小苹果飞走 3 个，`7 − 3 = 4`
  - 认识时间：模拟时钟指针按 trackLevel 拨到对应示例时间（整点 3:00 / 半点 3:30 / 5 分 3:15 / 临近整点 3:55）+ 数字时间
  - 认识形状：圆形/三角形/正方形/五边形依次弹出，标注边数（level ≥ 4 时标角数）
- **旁白**：「数学小达人！加法{levelLabel}，减法{levelLabel}，认识时间{levelLabel}，认识形状{levelLabel}」
- **测试**：`levelLabel` 0–5 映射、`hasAnyMathSkill`、payload 携带 `mathSkills` / `hasMath`；动画 headless smoke 覆盖含数学场景场景序与渲染无异常。

---

## 6. 画面重做：鹈鹕骑行长卷（2026-12-22）

用户反馈原四宫格卡片画面过于简单，改为参考 `pelican-art-ride.html` 的连续横版骑行长卷：一只鹈鹕骑自行车沿路前进，依次骑过多个主题阶段，每阶段有完整场景插画 + 动态演示 + 数据徽标：

| 阶段 id | 场景 | 动态画面 | 叠加数据 |
|---------|------|----------|----------|
| `start` | 阳光草地出发 | 云朵/太阳/山坡/彩旗、鹈鹕踏车 | 标题「{名字}的这一年」+ 起止年月 |
| `learning` | 暖黄山坡 | 星星气球、道路 | 学习天数/星星数滚动 + 12 个月柱状图卡片 |
| `numbers` | 数字乐园 | 大数字漂浮；算式演示循环：3+4=7（合并）、7−3=4（飞走）、3×4=12（点阵）、12÷3=4（分组） | 加法/减法技能徽标（等级词 + 5 星 + 刷题明细） |
| `clock` | 时钟小镇（暮色） | 大钟表指针转动 + 数字时间、太阳月亮弧线、亮灯小屋 | 认识时间技能徽标 |
| `shapes` | 形状花园 | 圆形/三角形/正方形/长方形/五边形/六边形轮播（带表情）+ 边/角标注； roadside 形状房子树 | 认识形状技能徽标 |
| `travel`（hasTravel） | 城市旅行 | 天际线、高架小火车驶过、城市路牌、公交 | 城市名胶囊 + 地铁/公交次数 |
| `growth`（hasGrowth） | 暖色花园 | 路边身高尺、花朵 | 身高尺长高动画 + 体重秤卡片 |
| `ending` | 日落终点 | 大星星 + 彩带星星雨 + 鹈鹕慢骑 | 总星星数 + 鼓励语 + 再看一遍 |

- 前景：鹈鹕骑手（白色身体/橙色长喙喉囊/红围巾/踏车双腿/旋转轮辐/尾后尘土），整体随节拍上下起伏；轮辐角度由滚行距离驱动。
- 转场：阶段边界 0.6s 背景交叉淡入；点击画面跳到下一阶段；底部阶段进度点；最后阶段不自动退出。
- 阶段间数据规则不变：`hasMath` 控制 numbers/clock/shapes 是否出现；`hasTravel` / `hasGrowth` 控制对应阶段；语音旁白在各阶段进入时播报（静音逻辑不变）。
- 画面全部程序化 Canvas 2D 绘制，无外链资源；保持 `getWindow` / `yearbook` html 文件与原生桥接口不变。

### 6.1 算式演示改用 Numberblocks 风格方块小人（2026-12-22）

数字乐园的 4 组算式演示从「圆点/星星」改为 Numberblocks 风格方块小人（参照 `rawfile/numberblocks/` 的方块配色与造型，在 yearbook.js 内用 Canvas 2D 重绘，不跨页嵌 iframe）：
- 方块：圆角渐变方块（亮→基色→暗）+ 墨线描边 + 左上高光；笑脸眼睛/微笑按角色尺寸参数化绘制。
- `3 + 4 = 7`：黄色 3 号（竖排 3 块）与绿色 4 号（2×2）从两侧滑入，组合成 7 块（黄 3 + 绿 4）并出现 7 的笑脸。
- `7 − 3 = 4`：7 块中 3 个黄块向上飞走淡出，剩下 2×2 绿块移到中间成为 4 号并出现笑脸。
- `3 × 4 = 12`：12 号（4 宽 × 3 高，红色 `#d9202e`）从底行起逐行逐块弹出，`3 × 4 = 12`。
- `12 ÷ 3 = 4`：12 号按行拆开、每行 4 块聚成一个 2×2 的 4 号（颜色由红渐变到绿），最终并排出现 3 个带笑脸的 4 号。

### 6.2 新增「坐过的地铁」阶段（2026-12-22）

- 数据：`YearbookExtras` 新增 `subwayLines: string[]`（Preferences `yearbook_extras_json`，家长可填；2026-12-22 用户提供默认兜底：上海 1/2/3/4/7/8/9/17 号线，`YearbookService` 在 `subwayLines` 为空时填入 `DEFAULT_SUBWAY_LINES`，家长填写后以填写为准）。
- 阶段：`subway` 插在出行（travel）之后、长高长大（growth）之前，仅当 `extras.subwayLines.length > 0` 时出现；时长 `clamp(lines.length × 1.75, 8, 15.5)` 秒，旁白「你坐过上海地铁的 N 条线路：1号线、2号线…」。
- 画面：地铁站台（吊顶灯带、墙砖、立柱、蓝色腰线、高架轨道 + 枕木、站台黄色安全线）滚动；
  - 顶部全部线路徽标行（官方标志色圆牌，当前线路放大高亮）；
  - 线路信息卡：线路大圆牌 + 「上海 N 号线」+ 特点 + 线路起终点；
  - 墙面线路图：当前线路色横线 + 5 个站点圆点依次弹出 + 两端终点站名；
  - 高架小火车：3 节车厢按当前线路涂色（车窗/腰线/线路圆牌/车头灯），逐条线路驶入 → 停留 → 驶出。
- 线路资料（上海地铁官方标志色，2026 年线路数据）：1 号线 `#E3002B` 上海第一条地铁（1993 年开通，莘庄↔富锦路）；2 号线 `#82BF25` 连接虹桥和浦东机场（蟠祥路↔浦东1号2号航站楼）；3 号线 `#FCD600` 很多高架站（上海南站↔江杨北路）；4 号线 `#461D84` 上海唯一地铁环线（宜山路↻宜山路）；7 号线 `#ED6F00` 经过世博园区、开往美兰湖（花木路↔美兰湖）；8 号线 `#0094D8` 穿过人民广场、蓝色小车（沈杜公路↔市光路）；9 号线 `#87CAED` 开往松江、经过七宝和徐家汇（上海松江站↔曹路）；17 号线 `#BC796F` 青浦线、去朱家角古镇和东方绿舟（虹桥火车站↔西岑）。其他城市/未知线路用通用徽标与「坐过的新线路」兜底。

### 6.3 去过的城市明信片（2026-12-22）

- 数据：沿用 `YearbookExtras.cities`；2026-12-22 用户提供默认兜底 `DEFAULT_CITIES = ['杭州', '宁波', '启东']`（`YearbookService` 在 `cities` 为空时填入，家长填写后以家长数据为准）。travel 阶段时长按城市数动态：`clamp(1.2 + cities.length × 2.7, 7.5, 16)` 秒。
- 画面：travel 阶段标题改为「我去过的城市」，主视觉换成城市明信片轮播（每城一张卡片：上方程序化 Canvas 插画，下方城市名 + 特色标签；底部圆点指示当前城市；地铁/公交次数胶囊保留在下方/右侧）：
  - **杭州**：「西湖 · 雷峰塔 · 三潭印月」——远山雷峰塔（五层塔身 + 塔刹）、湖面水波与倒影、断桥、三潭印月小石灯、摇曳柳枝、荷叶荷花、漂动小船。
  - **宁波**：「天一阁 · 跨海大桥 · 港口」——白墙黛瓦两层檐天一阁、跨海斜拉桥（桥塔 + 拉索）、港口吊机、集装箱货轮、江水波纹、右下角汤圆小碗彩蛋。
  - **启东**：「圆陀角日出 · 吕四渔港 · 风车」——海平面日出与光芒、阳光倒影、圆陀角灯塔、吕四渔港红旗渔船、旋转风车、海鸥、沙滩海星贝壳。
  - 其他城市：通用彩色城市楼群 + 太阳白云插画，标签「去过的新城市」。

### 6.4 语文 / 英语学习情况 + 进度化文案（2026-12-22）

- Payload 新增 `subjectProgress: YearbookSubjectProgress[]`（`math` / `english` / `chinese` 三科）与 `hasEnglish` / `hasChinese`。每科字段：`activityCount`（年内活动次数）、`firstHalfCount` / `secondHalfCount` / `delta`（12 个月桶前 6 后 6 统计）、`masteredCount` / `practicedCount` / `itemCount`（词汇台账：英语 `en`、语文 `zh`；数学为 0）、`skills`（画像维度 0–5 档 + 等级词；英语 5 维 / 语文 4 维 / 数学 6 维）。
- `YearbookService.loadLedgerCounts()` 通过 `DatabaseService.countLedgerItemsBySubject / countLedgerPracticedBySubject / countLedgerMastered` 读取 `en` / `zh` 三个计数（单字段失败回退 0）。
- 动画新增 `english`（`hasEnglish`）与 `chinese`（`hasChinese`）两个阶段，位于形状花园之后、出行之前，各 10.5 秒：
  - 英语小达人：漂浮 ABC 字母、字母积木和书本路边景 → 顶部趋势卡（「下半年比上半年多练了 N 次，进步看得见！」+ 英语成果「掌握 / 练过 / 接触过」+ 上半年/下半年对比条）+ 5 维技能列表（5 星 +「良好 · 越来越熟练」「初步 · 继续加油」等进度文案）；
  - 语文小达人：淡墨远山、漂浮汉字、毛笔/卷轴/灯笼路边景 → 同样式趋势卡与 4 维技能列表（拼音认读/识字组词/阅读表达/中文书写）。
  - 横屏紧凑布局：技能改为一排胶囊。
- 文案润色（不只用等级词）：
  - 数学阶段标题下新增趋势句（如「下半年比上半年多练了 20 次，进步看得见！」）；技能徽标底部改为「还差 N 题升级 / 本级完成啦」（宽卡）或「差 N 题」（窄卡），去掉单纯的 6/10；
  - 旁白改为进度化：数学「加法正在练100以内进位/退位，还差4题升级；……下半年比上半年多练了20次，越来越熟练」；认识时间/形状「认识时间初步，正在练半点，还差8题升级」；英语/语文「英语进步啦，下半年比上半年多练了22次，已经掌握了34个单词和句子，继续加油」；
  - 技能进度词：掌握→「已经掌握啦」，≥3 档→「越来越熟练」，1–2 档→「继续加油」，0 档→「等你来挑战」；趋势为负时正向表述「上半年冲得猛，下半年也坚持了 N 次」。

### 6.5 旁白读完才翻页（2026-12-22）

- 问题：阶段按固定时长自动翻页，旁白较长时会被打断。
- 方案：原生桥 `YearbookNativeBridge.speak(text)` 改为返回本次朗读序号（字符串）；TTS `onComplete` / `onError` / 调用失败时，原生经 `controller.runJavaScript("window.__yearbookSpeechDone('seq')")` 回调 Web（原生 `speakSeq`/`finishedSeq` 校验，stop 后旧回调作废）。
- Web：`audio.speaking` 跟踪朗读状态；`frame()` 里阶段时长到点时若仍在朗读（且未静音）则停在当前画面（`stageElapsed` 冻结在 duration），等 `__yearbookSpeechDone` 再进下一幕；最长等待 12 秒兜底（`MAX_SPEECH_WAIT_SEC`），之后强制翻页避免卡死。
- 手动跳页（点击画面）、静音、关闭、切后台调用 `stopSpeak()` 会立即清 speaking 并作废序号，不等旁白；无桥桌面预览/朗读失败/静音状态照常按时长翻页。

### 6.6 身高体重对比照片页（2026-12-22）

- 素材：家长提供两张孩子照片，`rawfile/yearbook/photos/growth_before.jpg`（戴眼镜红外套 = 去年，616×900）与 `growth_after.jpg`（紫马甲湖边 = 今年，667×900），sips 压缩为 JPEG（合计约 308KB）；页面启动用 `new Image()` 预加载，失败/无 Image 环境（如 headless smoke）回退占位小人插画。
- 默认数据：`YearbookService` 在 extras 未填写时兜底身高 `108 → 114 cm`、体重 `18 → 20.5 kg`（2026-12-22 用户提供；家长填写后以家长数据为准）；demo 同步。
- 画面（`growth` 阶段「我长高了」重做）：
  - 两张照片卡片并排（去年 / 今年），相框内 cover 裁切（focus 0.16），底部标签：去年「108cm · 18kg」、今年「114cm · 20.5kg」；照片依次弹出，中间橙色箭头徽章弹出；
  - 下方（横屏为右侧）身高/体重变化面板：滚动数字（108→114 cm / 18→20.5 kg）+ 起止小字 + 进度条 + 徽标「长高 6 厘米 / 重了 2.5 公斤」；
  - 横屏紧凑布局照片卡片改两行小标签（去年 / 108cm · 18kg）。
- 旁白：「身高从108厘米长到了114厘米，体重从18公斤长到了20.5公斤」。

### 6.7 学会骑自行车阶段（2026-12-23）

- 新增 `bike` 阶段（固定内容，位于「我长高了」之后、日落终点之前，8 秒），画面：公园小路、小树与彩旗滚动背景 + 居中面板：
  - 顶部步骤：① 一开始 · 要辅助轮 → ② 后来 · 不用辅助轮（当前步骤高亮）；
  - 孩子骑小车插画（蓝衣小朋友、绿色车架）；0–2.6s 带两个橙色辅助轮、小幅左右摇摆（要帮助保持平衡）；2.6–4.0s 辅助轮飞起旋转淡出 + 星星 poof，车身摇摆收敛；4.0s 后两轮平稳骑行，周围闪烁星星 + 速度线；
  - 底部字幕随阶段变化：「一开始，要辅助轮帮忙保持平衡」→「拆掉辅助轮，勇敢试着自己骑！」→「成功啦！不用辅助轮也能骑自行车啦」。
- 旁白：「今年你还学会了骑自行车！从一开始需要辅助轮，到后来不用辅助轮，也能自己骑起来啦，真勇敢！」
- 常规点击跳页与「旁白读完才翻页」逻辑对所有阶段生效（含本阶段）。

### 6.8 自行车动画优化（2026-12-23）

- 小朋友改为双段 IK 踩踏：近/远两条腿（大腿+小腿带膝关节弯曲、小鞋子），随曲柄角度连续踩踏；轮辐旋转角与踩踏匹配，远侧曲柄与链条、牙盘补齐。
- 人物：蓝色渐变上衣（拉链高光）、带肘部弯曲的手臂握车把、大头微动点头、刘海+小发旋、耳朵、腮红、会眨的眼睛、微笑；身体随踩踏轻微起伏。
- 车辆细节：上管高光、弯把+黄色车铃、坐垫高光、辐条反光点、地面投影。
- 过渡更连贯：辅助轮拆掉时沿抛物线飞起旋转淡出（easeOutCubic/easeInCubic 合成）、车身摇摆幅度与频率随 detach 平滑收敛（0.05→0.012 rad）、步骤标签高亮平滑过渡、字幕切换淡入、成功阶段加入尘土粒子与闪烁星光/速度线。

### 6.9 数学 / 时间 / 形状旁白聚焦「学会了什么」（2026-12-23）

- 数学：`数学小达人！加法学会了100 以内进位、退位的题；减法学会了100 以内不进位、不退位的题。下半年比上半年多练了20次，越来越熟练`——不再说「正在练 X，还差 N 题升级」；无刷题明细时按画像档位说「开始学了 / 掌握得不错 / 学得很精」。
- 时间：`时钟小镇！认识时间，已经会看整点和半点啦`（按 trackLevel 映射：整点 →「会看整点」、半点 →「会看整点和半点」、5 分刻度 →「会看钟表上的分钟刻度」、临近整点 →「会看快几分、慢几分的钟点」；无明细按画像档位「开始学会看钟表 / 已经会看钟表上的时间 / 很熟练」）。
- 形状：`形状花园！认识形状，学会了数图形的角`（认名 →「认圆形、三角形、正方形这些图形」、数边/数角 →「学会了数图形的边/角」或五边形的边/角；无明细按画像档位「认识了好多新图形 / 会认图形、也会数边和角 / 很熟练」）。
