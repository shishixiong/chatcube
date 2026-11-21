# 英语跟读音素级模糊评分（read_aloud v2）设计

**日期：** 2026-11-21
**范围：** `english_quiz` 的 `read_aloud` mode——把「ASR 转写 → 字符串全等/包含」换成「ASR 转写 → 音素级模糊匹配」
**状态：** 已实现。v2.1（2026-11-21）补上跨词拆分/合并与 cozy_farm 词典覆盖（beehive → "be high"）。

---

## 1. 背景与根因

当前链路（`ReadAloudBody.evaluateAttempt` → `isReadAloudMatch`）：

1. `SpeechRecognitionService` 用 `@kit.CoreSpeechKit`，`language: 'zh-CN'`；
2. 官方能力：鸿蒙 `speechRecognizer` 仅支持中文普通话（`listLanguages` 返回 `["zh-CN"]`），"中文语境下的英文" 只是附带能力；
3. `ReadAloudMatcher.isReadAloudMatch` 归一化后做 **全等或子串包含**。

于是：孩子读 `cat`，ASR 可能转成 `cap` / `cut`，字符串比不过就判错；这类"读音相近但转写错一个字母"是主要假阴性来源。另一方面 `includes` 又会在 `caterpillar` 里放过 `cat`——该宽容的地方不宽容，不该宽容的地方乱宽容。

**本方案不解决**：ASR 把整句英文转成中文（如 `apple` → "阿婆"）的情况——没有英文音素序列可比，只能让孩子重读；这类情况按"未命中"处理并保留重试入口。

## 2. 目标 / 非目标

**目标**
- 对"读音相近的词被 ASR 转错"（cat/cap、ship/sheep、three/tree、单复数、词尾吞音）宽容；
- 对"真的说错/说别的词"保持严格（I see the cat vs I see the dog 必须判错）；
- 纯本地、零新增依赖、零网络、零权限；
- 可单测（纯函数 + 内置测试词典）。

**非目标**
- 不评发音好坏（准确度/流利度/完整度）——那是云端发音评测 API 的范畴；
- 不换 ASR 引擎、不改录音参数、不做中文同音字反查；
- 不处理 ASR 把目标词转成完全无关的中文/其它词的情况——没有音素序列可比，只能重读。v2.1 已支持 1 个目标词 ↔ 最多 3 个连续听到词（`beehive` → `be high`），以及反向合词（`ice cream` → `icecream`）。

## 3. 方案对比（已选 2）

| 方案 | 结果 | 取舍 |
|---|---|---|
| 1. 云端口语评测 API | 真发音评分 | 新厂商 key、按次计费、音频出端 |
| **2. 本地音素级模糊匹配（本方案）** | **容忍 ASR 近音转写错误** | 受 ASR 中文模型上限约束 |
| 3. 纯产品兜底（自评/参与给星） | 不判对错 | 不解决"读对没" |

## 4. 数据：精简发音词典

**文件：** `entry/src/main/resources/rawfile/pronunciation/cmudict.txt`

- 来源：CMU Pronouncing Dictionary（public domain）+ google-10000-english 频率表（CC-BY 3.0）+ 项目内置词库（`LocalVocabCatalog`）、3D 场景词表（room/city/farm/airport）。
- 生成范围：10,000 高频词 ∪ CMUdict 中**长度 ≤ 5** 的常见短词（覆盖 ASR 可能吐出的真实近音词，如 cot）∪ 项目词汇 ∪ 其常见屈折形式（s/es/ed/ing/er/est/ly）∩ CMUdict。
- 规模：**39,683 条 / 730 KB**。
- 格式：`word<TAB>PH1 PH2 ...`，ARPAbet、**去掉重音数字**（`AH0`→`AH`）。
- 7 个项目专用词手工补音：`airstairs / clothespin / paperclip / papi / pushback / streetlight / windsock`。
- v2.1 追加 12 个 cozy_farm_english 目标词手工补音（CMUdict 有、但被 10k/≤5 字母范围滤掉）：`beehive / compost / firewood / lantern / mushroom / potting / scarecrow / seedling / signpost / trough / turnip / windpump`。
- 许可与来源写在同目录 `NOTICE.md`。
- 只收录单字词；撇号词（`don't`）以 `dont` 为 key；查词时同样去掉撇号。

## 5. 纯逻辑：`utils/ReadAloudScorer.ets`

### 5.1 词典解析

```ts
export function parsePronunciationDictionary(raw: string): Map<string, string[]>
export function normalizeWordKey(word: string): string // 小写 + 去掉非 a-z
```

### 5.2 词级相似度 `wordSimilarity(heard, expected, dict): number`（0..1）

- 归一化后完全相同 → `1`。
- 两边都能查到音素 → **加权音素编辑距离**：
  - 相同音素：0
  - 元音↔元音：0.4
  - 已知混淆对（T/TH、D/DH、S/TH、Z/DH、L/R、W/V、B/V、P/F、M/N、N/NG、SH/CH、JH/ZH 等）：0.5
  - **词首辅音错**（cat→bat）：1.0（可能是另一个词，保持严格）
  - **词尾辅音错**（cat→cap，ASR 常吞尾/近音）：0.5
  - 词中同族辅音：0.5
  - 其它替换：1.0
  - 增删音素：**0.7**（容忍 ASR 吞词尾）
  - `sim = 1 - distance / max(lenA, lenB)`，夹到 `[0,1]`。
- 任一边查不到音素 → 拼写兜底：完全相同 1；长度 ≥ 4 且编辑距离 = 1 → 0.8；否则 0。
- **跨词片段 `wordSpanSimilarity`（v2.1）**：连续听到词片段 vs 连续目标词片段。单对单仍走上面的词相似度；多词片段优先**拼接音素**后算加权编辑距离，任一侧查不到音素时退回**拼接拼写**。`beehive` ↔ `be high` 的拼接音素只差词尾 V（0.7/5 → 0.86，通过）。
- 混淆对补充清浊成对：`P|B`、`T|D`、`K|G`、`F|V`、`S|Z`（双向）。

### 5.3 句级评分 `scoreReadAloud(heardText, targetText, dict): ReadAloudScore`

```ts
export interface ReadAloudScore {
  correct: boolean
  wordScore: number      // 加权词覆盖分 0..1
  matchedWords: number   // 命中词数
  totalWords: number
  bestWordScore: number  // 单词最高相似度（单词题/提示用）
  nearMiss: boolean      // 0.5 <= wordScore < 通过线
}
```

流程：

1. 归一化 + 分词；空串 → `correct=false`。
2. **快速路径**：目标词序列作为**连续词子序列**出现在转写里（按词边界，不用 `includes` 子串）→ 直接通过。保留"前后粘词"的旧宽容度，去掉 `caterpillar` 含 `cat` 的误判。
3. **词级对齐**：扩展版 Needleman–Wunsch，目标词 × 转写词；替换代价 `1 - 片段相似度`，增删代价 0.8。除 1↔1 外允许：
   - 1 个目标词 ↔ 2~3 个连续听到词（ASR 拆词，如 `beehive` → `be high`）；
   - 2~3 个连续目标词 ↔ 1 个听到词（ASR 合词，如 `ice cream` → `icecream`）。
   跨词替换只有片段相似度 **≥ 0.75** 才参与 DP（避免低分跨词挤掉"多一个词 + 正常命中"的路径）；DP 同时累计命中词数与权重，代价相同时取命中权重更高的路径。
4. **加权覆盖分**：
   - 功能词（冠词/代词/介词/连词/助动词/be 动词等）权重 0.5；实词权重 1.0；否定词 `not/no` 按实词算；
   - `wordScore = 命中目标词的权重和 / 目标词总权重`。
5. **通过判定**：
   - 单词目标：`bestWordScore >= 0.75`；
   - 多词目标：`wordScore >= 0.72`。
6. `nearMiss = !correct && wordScore >= 0.5`。

> 不做整句音素相似度——它会把长句里一个错词平均掉（`I see the cat` vs `I see the dog` 只差一个音素），造成假阳性。逐词对齐 + 功能词权重能同时处理"吞掉冠词"和"实词说错"。

### 5.4 阈值汇总（常量，便于调）

| 常量 | 值 |
|---|---|
| `WORD_MATCH_THRESHOLD` | 0.75 |
| `SENTENCE_PASS` | 0.72 |
| `SINGLE_WORD_PASS` | 0.75 |
| `WORD_GAP_COST` | 0.8 |
| `PHONE_INDEL_COST` | 0.7 |
| 元音替换 / 同族辅音 / 混淆对 | 0.4 / 0.5 / 0.5 |
| `NEAR_MISS` | 0.5 |

### 5.5 行为样例

| 听到 | 目标 | 结果 | 理由 |
|---|---|---|---|
| `cap` | `cat` | ✓ | 同族塞音替换，0.83 |
| `sheep` | `ship` | ✓ | 元音替换，0.87 |
| `tree` | `three` | ✓ | T/TH 混淆，0.83 |
| `I like apple` | `I like apples` | ✓ | 单复数，音素差 1 |
| `I see a cat` | `I see the cat` | ✓ | 冠词差异，功能词权重低 |
| `I see a cap` | `I see a cat` | ✓ | 词尾近音，0.83 |
| `I see a bat` | `I see a cat` | ✗ | 词首辅音错，0.67 |
| `I see the dog` | `I see the cat` | ✗ | 实词错误，0.67 |
| `I like` | `I like apples` | ✗ | 实词缺失，0.60 |
| `I have a cat` | `cat` | ✓ | 目标词序列包含 |
| `be high` | `beehive` | ✓ | ASR 拆词，拼接音素 0.86 |
| `the be high` | `the beehive` | ✓ | 句中拆词 |
| `icecream` | `ice cream` | ✓ | ASR 合词，拼接拼写一致 |
| `high bee` | `beehive` | ✗ | 词序颠倒，0.60 |
| `bee line` | `beehive` | ✗ | 拆分不放松无关词 |
| `caterpillar` | `cat` | ✗ | 按词边界，不再子串误判 |
| `红色巴士` | `I like apples` | ✗ | 无英文词可对齐 |

## 6. 词典加载：`utils/PronunciationDictionary.ets`

```ts
export function loadPronunciationDictionary(context: common.Context): Map<string, string[]> | null
export function getLoadedPronunciationDictionary(): Map<string, string[]> | null
```

- `context.resourceManager.getRawFileContentSync('pronunciation/cmudict.txt')` + `util.TextDecoder('utf-8')`；
- 首次调用解析并缓存；解析失败返回 `null`（调用方回退旧匹配器，不阻塞答题）；
- 由 `ReadAloudBody` 在第一次评分时懒加载（约 750 KB，一次解析）。

## 7. 集成：`components/english/bodies/ReadAloudBody.ets`

- `evaluateAttempt` 改为：
  1. `loadPronunciationDictionary(context)`；
  2. 非 `null` → `scoreReadAloud(...)`；`null` → 旧 `isReadAloudMatch`（兜底）；
  3. `correct` → `submitAttempt`；否则 `attemptFailed = true`，`nearMissHint = score.nearMiss`。
- 失败提示区分两种：
  - 近似：`就差一点点！再读清楚一些`；
  - 一般：`听到的是「xxx」, 再试一次!`（保留原文案）。
- 新录音 / 重试时重置 `nearMissHint`。
- 语音流程、权限、示范朗读、payload 全部不动。

## 8. 测试

新增 `entry/src/ohosTest/ets/test/utils/ReadAloudScorer.test.ets`（内置小词典，不读 rawfile）：

- `parsePronunciationDictionary`：正常行、空行、无 tab 行、重复词取首条；
- `wordSimilarity`：cat/cap、ship/sheep、three/tree、apple/apples、cat/dog、OOV 拼写兜底；
- `scoreReadAloud`：第 5.5 节 10 个样例 + 空串 + 纯中文 + 单词题（`cap` vs `cat`）；
- 用 `.superpowers/harness/run-test.sh` 跑 Node 侧 RED/GREEN；再把 `ReadAloudScorer.test` 与已有 `ReadAloudMatcher.test` 注册进 `List.test.ets`（后者当前未被注册）。

## 9. 验证

- `run-test.sh` 全部通过；
- `assembleHap` 干净通过（rawfile 打包、ArkTS 严格模式）；
- `assembleHap ... -p module=entry@ohosTest` 编译测试工程；
- 真机手测：读 `cat`、故意读 `cap`、读整句、读错实词、只读半句。

## 10. 风险与限制

- ASR 中文模型把英文转成中文时无解，只能重读；
- 目标词不在发音词典、且被 ASR 拆成多个词时无法挽救（词典里没有它的音素；拼接拼写通常差 2~3 个字符）——靠补词典覆盖解决，`beehive` 等 cozy_farm 词已补齐；
- 跨词片段最多 3 个词（`MAX_SPAN_WORDS`），更长的自由发挥不视为同一个词；
- 端侧 ASR 只有中文普通话（Core Speech Kit `speechRecognizer`，`listLanguages` 返回 `["zh-CN"]`；官方能力表里"中文、英文"那行是 TTS，不是 ASR）；不能切英语模型，近音转写只能靠本评分器兜底。要真正的英文 ASR / 发音评测需接云端（华为云 SIS 仅在部分区域支持英语；讯飞/Azure 等），涉及联网、密钥和音频出端；
- 音素混淆表是经验值，后续可按真机样本调；
- 词典覆盖之外的词走拼写兜底，只容忍 1 个字符差；
- 功能词权重让"漏读冠词/代词"通过，这是有意的产品取舍。
