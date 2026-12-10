# 小星语文老师 · 现状梳理与扩展建议（v3）

面向 `chatcube`（ArkTS）。v2（`chinese-teaching-prompt-v2.md`）设计的六步识字套件**已全部落地**，本文做三件事：核对真实落地状态、指出三条硬约束、给出对齐小学 1–2 年级课标的扩展优先级。

---

## 1. 现状：已落地的四层骨架

| 层 | 内容 | 代码位置 |
|---|---|---|
| 助手 | 小星老师 `default`（36 工具，全科）/ 小星语文老师 `kids_chinese`（10 工具） | `models/AssistantModels.ets:132` / `:207` |
| 讲解（不判对错，完成门槛后 1 星） | `hanzi_card` 汉字小课堂（米字格 + 逐笔动画）/ `pinyin_card` 拼音小课堂（拼装式 + 四声 TTS）/ `picture_talk` 看图说话（生图 + ASR） | `components/HanziCard.ets`(697) / `PinyinCard.ets`(454) / `PictureTalkCard.ets`(587) |
| 练习（即判即交，答对 1 星） | `chinese_quiz` 4 mode（word_build / sentence_order / lookalike / antonym）/ `pinyin_quiz` / `handwriting_practice(type:"chinese")` | `components/chinese/` / `PinyinQuizCard.ets` / `HandwritingCard.ets` |
| 底座 | 笔顺字典 `StrokeOrderData` / 拼音字典 `PinyinData` / 学习台账 `LearningLedgerService` / 画像 `ChildProfileService`（语文 4 维） | `config/*.ets` / `services/*.ets` |

提示词侧：`DEFAULT_ASSISTANT_SYSTEM_PROMPT` 的「语文（六步识字）」段 + 「出题契约」段（含 `purpose` 契约、`explanation` 必填、讲练分离纪律），`KIDS_CHINESE_SYSTEM_PROMPT` 整段对应。备课侧：`LessonPlanChineseItem`（dimension 白名单 `pinyin` / `chinese_vocab` / `chinese_reading`），下限「chinese 至少 2 个」，`topicKey` 形如 `chinese.<dimension>.<topic>`，台账种子按 dimension 映射 `zh:pinyin` / `zh:char|phrase` / `zh:sentence`。

**v2 验收 6 条全部通过**：讲解可触达、先讲后练、笔顺数据命中、维度可读写、表达有反馈、不回归。

---

## 2. 三条硬约束（比"缺工具"更致命）

### 2.1 字典容量是天花板：143 字 vs 课标 1600 字

> **2026-11-28 已修复**：笔顺扩到 799 字（统编版一二年级写字表全量）、拼音扩到 700 字（一年级识字表全量）并支持多音字。以下为修复前的诊断记录，保留作背景。

实测（`StrokeOrderData.ets` / `PinyinData.ets`）：

| 字典 | 条目 | 实际可用 |
|---|---|---|
| 笔顺 | 221 汉字 + 52 字母 | **143 汉字**（78 个是地图省名用字：京冀兰呼浩特…) |
| 拼音 | 111 汉字 | 111（无一字多音） |

课标要求（统编版）：

| 册次 | 会认 | 会写 |
|---|---|---|
| 一上 | 300 | 100 |
| 一下 | 400 | 200 |
| 二上 | 450 | 250 |
| 二下 | 450 | 250 |
| **一二年级累计** | **1600** | **800** |

抽样一上高频字 97 个：笔顺命中 64（66%），拼音命中 46（57%）。缺失的都是低年级核心字：`早 秋 气 叶 少 果 左 右 红 绿 黄 黑 短 高 矮 前 后 里 外 来 去 关 窗 树 春 夏 冬 男 老 爷 哥 姐 弟`。

**后果**：`HanziCardValidation` 与 `PinyinQuizValidation` 会硬拒字典外字符，LLM 被反复打回后只会挑那 143 个字反刍 → 孩子学来学去就是"山水日月"。这不是 prompt 能修的，只能补数据。

### 2.2 语文不推进掌握度：`dimension` 恒为空

> **2026-11-28 已修复**：语文按题型分派「认/读/写」维度，弱项判定按学科收窄。以下为修复前诊断。

`utils/LedgerExtractUtils.ets:176`：

```ts
export function skillDimensionFor(toolId, mode, subject) {
  if (subject !== 'en') { return '' }   // 语文全部落空
  ...
}
```

语文的曝光、作答、正确率都进了台账（`zh:char` / `zh:pinyin` / `zh:phrase` / `zh:sentence` 四类 key 齐全，去重与冷却正常），但 `learning_items` 的四维掌握度（`recognize` / `listen` / `read` / `write`）**永远是 0**。英语早就是"认听读写"四维，语文只有画像上 AI 手填的 4 个 level —— 台账算出来的客观数据没被用起来。

### 2.3 题目的语义正确性无任何本地护栏

英语 `english_quiz` 的 4 个选项只能从 `LocalVocabCatalog`（120 条）里选，越界即 `should_retry`。语文侧：

- `chinese_quiz` 的 `lookalike` / `antonym` / `word_build` 的干扰项**全靠 LLM 现场编**，没有形近字表、同音字表、反义词表、组词表可校验
- `explanation` 只校验非空
- `hanzi_card` 的 `origin`（字理）、`lookalikes` 的 `note`（区分口诀）同样无据可查

现在的护栏只有结构校验（4 选 1、答案在选项内、`___` 恰好一个、词卡顺序≠答案）。语义错题（如"大"的反义词给"高"）会直接渲染给孩子。

---

## 3. 扩展建议（按对齐 1–2 年级课标的优先级）

### P0 · 补数据（阻塞一切，先做这个）

> **状态：已完成（2026-11-28）**

1. ~~**笔顺字典扩到 800 字**~~ ✅ **已完成**：799 字（一上 100 + 一下 200 + 二上 250 + 二下 250，去重 799）。数据源 `hanzi-writer-data` 2.0.1 的 SVG 轮廓 + `cnchar-order` 的权威笔画名（28 个规范名，取代原先的「横/竖/折/撇/捺点」粗分类与「笔画N」兜底）。生成脚本 `tools/hanzi-assets/build-stroke-order.mjs`，产物按 `codePoint % 12` 分 12 片存于 `config/strokeorder/`。地图那 78 字与拉丁字母保留在 `Legacy.ets`，`hanzi_card` 的 schema 字表改用写字表（`getXieziCharsJoined`）以免 AI 挑到省名用字。
2. ~~**拼音字典扩到 700 字**~~ ✅ **已完成**：700 字（一上 300 + 一下 400，与课标「一年级认 700 字」吻合），178 个多音字。`PinyinEntry` 改为 `readings: string[]`，`readings[0]` 为主读音（教材优先），新增 `isPinyinOf()` 命中任一读音即通过。生成脚本 `tools/hanzi-assets/build-pinyin.mjs`。
   - 配套修正：`pinyin_quiz` 新增校验——干扰项不能是该字的另一个合法读音，否则「长」考 cháng 时放 zhǎng 会一题多解。
3. **笔画名称补规范名** ✅ 随 1 完成。
4. **部首表**（214 部首的名称、笔画数、常见变形如 氵/忄/艹/讠）—— 未做，依赖它的「部首查字法」在 P1。

### P1 · 补一二年级核心教学法（真正的功能缺口）

| 缺口 | 现状 | 建议 | 复用什么 |
|---|---|---|---|
| **朗读（读）** | 语文完全没有朗读题。英语 `read_aloud` 有 ASR + 音素打分 | 新增 `chinese_quiz(mode:"read_aloud")`：给注音句子/词语，孩子朗读，ASR 比对 | `SpeechRecognitionService` 语言就是 `zh-CN`——**中文识别比英文准得多**，`ReadAloudScorer` 的编辑距离框架可改造（音素→声母韵母/整音节比对，比 ARPAbet 更简单）。这是性价比最高的一项 |
| **听写（写）** | 英语有 `spell_word`（听音+看中文默写整词），语文无 | 新增 `chinese_quiz(mode:"dictation")`：TTS 读词语，孩子在米字格里写，AI vision 评字 | `HandwritingCard` 的画布 + `evaluateHandwriting()`（已支持 `charType='chinese'`）现成可用 |
| **田字格定位** | `HandwritingCard` 画布是**空白画布 + 虚线边框**，没有格线 | 写字画布加田字格（横中线/竖中线/米字线可切换），并能画出"参考字浅底"供描红 | `HanziCard.drawGrid()` 的米字格绘制逻辑可直接搬 |
| **韵语识字** | 零。一上有《对韵歌》《金木水火土》，二上有《场景歌》《树之歌》《拍手歌》《田家四季歌》 | 新增 `chinese_rhyme`（韵语诵读卡）：短韵文 + 逐句 TTS + 高亮生字 + 点字进 `hanzi_card` | `PinyinCard` 的逐行 TTS 高亮范式；`music_ear` 的 PCM 合成也可考虑做打拍子 |
| **古诗** | 零。小学 12 册共 132 篇古诗文，一上就有《咏鹅》《江南》 | 同上 `chinese_rhyme` 加 `type:"poem"`，带配图（走 `image_generation` 或预生成） | 同上 |
| **形旁表义 / 字理分类** | 只有 `hanzi_card.origin` 一句话小故事 | 新增 `chinese_quiz(mode:"radical_meaning")`：给"氵/艹/忄/木"，选出同偏旁字族；`hanzi_card` 增 `word_family`（同偏旁字族）字段 | 二上"形旁表义识字"是课标重点，现在完全空缺 |
| **部首查字法** | 零 | 二上重点技能。可做 `chinese_quiz(mode:"lookup")`：给字→选部首→选剩余笔画数 | 需要 P0-4 的部首表 |
| **识字方法（加一加/换一换）** | 零 | `chinese_quiz(mode:"add_stroke")`：日+一=？ / 换偏旁成新字 | 数据可现算 |
| **笔顺/笔画数考核** | `hanzi_card` 只演示，不考 | `chinese_quiz(mode:"stroke_count")` / `(mode:"stroke_order")`：几笔？第三笔是什么？ | `StrokeOrderData` 现成 |
| **词语层级** | 全部围绕单字，`word_build` 只是选词 | 新增"词语卡"或在 `hanzi_card` 强化 `words` 区块，做成可点进二级词卡（词义 + 例句） | `LessonPlanChineseItem` 需增 `words` 字段 |
| **短文阅读** | `chinese_reading` 只有 `picture_talk` + `sentence_order` | 拼音注音短文 + 理解问答（谁/哪里/为什么） | 与英语 `english_reading` 对称 |

### P2 · 补架构（工程量小、感知明显）

> **1 / 2 / 4 / 5 已完成（2026-11-28，第二批）**

1. ~~**语文推进掌握度**~~ ✅ **已完成**：`skillDimensionFor` 增加语文分支（`chineseSkillDimension`）——
   `pinyin_quiz` / `picture_vocab(zh)` / `chinese_quiz` 的 word_build·lookalike·antonym → **认**；
   `handwriting_practice` → **写**；`chinese_quiz(sentence_order)` → **读**；讲解型三件套不推进（看了不等于会了）。
   - 附带修一个隐患：语文没有「听」类题型，若按四维判弱项，每个字都会因「听未测」被永久标成弱项。
     新增 `ledgerDimensionsForSubject()`，语文只考察「认/写」，英语仍是四维。
2. ~~**生词本支持语文**~~ ✅ **已完成**：`LearningWordLibraryPage` 加学科切换（英语 / 语文），
   数据源改为 `listItemsBySubject`（不限定 item_type，因为语文分散在 char/phrase/pinyin/sentence 四类）。
   行副标题按条目类型区分：汉字显示读音、拼音条目显示「拼音」、词/句显示类型。页面标题从「单词库」改为「生词本」。
3. **画像维度细化**：现在 `chinese_vocab` 一个维度混了"识字量 + 部首结构辨识 + 组词能力"三件事，无法因材施教。建议拆 `chinese_character`（识字）/ `chinese_radical`（部首结构）/ `chinese_word`（组词）。
4. ~~**`kids_chinese` 白名单收拾**~~ ✅ **已完成**：移除 `map_card` / `map_quiz` / `map_puzzle`；加入 `picture_vocab`。
   同步把 `KidsSubjectCatalog` 语文的 `activityTypes` 里的 `map_*` 去掉（否则地理题会算进「今日语文 N 题」）。
5. ~~**首页语文入口对齐**~~ ✅ **已完成**：`subtitle` 改为「识字 · 拼音 · 写字」，`startPrompt` 改为涵盖认字/拼音/看图说话/写字。
   `KIDS_CHINESE_SYSTEM_PROMPT` 语文策略里的「⑦ 地图课」换成「⑦ 看图识字（picture_vocab mode:zh）」。
6. **备课语文项补字段**：`LessonPlanChineseItem` 只有 `character` + `description` + `targetSkillLevel`。v2 §7 建议的 `pinyin` / `words` / `teachingTip` 未落地，导致备课老师无法预置"明天讲哪个字、组什么词、讲什么字理"，小星老师只能即兴。
7. **授星口径**：讲解卡 1 星、答对题也 1 星，孩子刷 3 张讲解卡就到手 3 星且不用答题。建议讲解卡 0 星（对齐 `map_card` / 3D 探索卡的先例）或讲解+练习成套才计。
8. **拼音体系课**：`pinyin_card` 是单音节讲解，缺"声母表 23 / 韵母表 24 / 整体认读 16"的系统教学单元与顺序推进。
9. **中文场景识字**：英语有 7 个 3D 场景（房间/城市/农场/机场/圣诞/暖阳/工地），语文零。超市、菜市场、公园、动物园这类场景做"场景识字"（点物 → 汉字卡）天然契合低年级，且技术栈完全复用 `room3d`。

---

## 4. 建议的落地顺序

```
第 1 批（数据）        ✅ 已完成 2026-11-28
                       笔顺 799 字（规范笔画名）+ 拼音 700 字（178 多音字）
                       → 已解除所有功能的天花板，未改任何 UI
第 2 批（架构）        ✅ 已完成 2026-11-28
                       语文掌握度分派 + 弱项按学科收窄 + 生词本学科切换 + 白名单收拾
                       → 家长端可见、统计口径正确
第 3 批（教法，1-2 周）  read_aloud（朗读）+ dictation（听写）+ 田字格
                        → 一二年级日常作业的两个核心动作
第 4 批（内容，2-3 周）  chinese_rhyme（韵语/古诗）+ 形旁表义 + 部首查字
                        → 对齐"韵语识字""形旁表义识字"课标重点
第 5 批（体验）          中文 3D 场景识字（超市/公园）
```

> 第 3 批做完后记得回来扩展 `ledgerDimensionsForSubject`：朗读题上线即可把「读」纳入语文考察维度，
> 听写上线即可把「听」纳入（见 `LearningLedgerModels.ets` 该函数注释）。

---

## 5. 不在本轮范围

- 阅读理解（段落级、非注音）——属中高年级
- 作文/写话批改——`picture_talk` 的语音点评已覆盖起步
- 成语、谚语——二年级下才零星出现
