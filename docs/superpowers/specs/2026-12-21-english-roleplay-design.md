# 英语小剧场（english_roleplay）M0 设计

日期：2026-12-21
状态：M0 已实现（点选句子 + 词块排句；语音输入留待 M1）

## 目标

给 6–8 岁孩子一个**输出型**英语练习：在情景里用英语完成一件小事（买早餐、点餐、逛动物园），
而不是继续认词/点读。小星英语老师通过工具调用开课，孩子在卡片内完成 4 轮对话。

## 形态

- **2D 绘本舞台**，不依赖现有 3D 模型：一张 SVG 场景插画 + NPC 立绘 + 对话气泡 + 作答区。
- 卡片由**原生 ArkUI**渲染，作为全屏 sheet 打开（待答态横幅 → 全屏 sheet，与 WhackAMoleCard /
  MusicEarCard 同模式）。
- 每课 4 轮、3–5 分钟；每轮必须作答一次。

## 作答方式（M0）

1. **choice**：从 2–4 个完整句子中选一个（带图片 + 中文小字）。
2. **order**：点词块排成句子，点「检查一下 ✓」提交。

答错 → NPC 用 recast 重述正确说法（不扣分、可无限重试）。
三级提示：看图 → 关键词 → 完整示范（TTS 慢速朗读）。
语音开口与跟读评分留到 M1（复用 SpeechRecognitionService / ReadAloudScorer）。

## 星级

`computeRoleplayStars(roundsTotal, firstTryCorrect, hintsUsed)`：

- 完成即 1 星（不出现 0 星）
- 首答正确 ≥ 3/4 → 2 星
- 全部首答正确且没用提示 → 3 星

`firstTryCorrect` 的口径：该轮第一次提交即答对且该轮未点过提示。

## 预置剧本库

`entry/src/main/ets/config/RoleplayScripts.ets`（纯数据，无 UI/网络依赖）：

| id | 主题 | 目标词 | 句型 |
|---|---|---|---|
| `bakery_breakfast` | 面包店买早餐 | bread / egg / milk / please / thank you | I want ... |
| `restaurant_order` | 餐厅点餐 | hamburger / orange juice / please / thank you / Here you are | I want ... |
| `zoo_visit` | 去动物园 | panda / tiger / monkey / banana / I want to see | I want to see ... |

选项图片复用 `rawfile/kids/vocab/*.svg`；场景与 NPC 立绘在 `rawfile/roleplay/`。
新增剧本时需保证：每轮 3 条 hints、choice 的 answerId 存在、order 的 chips 与 answerTokens
互为排列；单元测试会检查这些约束。

## 数据流与接入

```
小星/小鹿 LLM
  → tool call english_roleplay({ scenario })
  → ToolExecutionService.handleEnglishRoleplay
      · validateEnglishRoleplayArgs（别名归一化 / should_retry）
      · pending answer（ASK_USER 快照，与 listening_quiz 同模式）
  → MessageBubble 待答横幅 → ChatPage 全屏 sheet → RoleplayCard
      · 卡片内完成 4 轮；TTS 走 ServiceRegistry.tts()
      · 完成时 onAnswer(payload)，提前关闭时 aboutToDisappear 兜底提交 cancelled
  → ToolExecutionService 记录星事件 english_roleplay（1–3 星，完成才授）
  → AI 收到回执（completed / first_try_correct / hints_used / stars / sentences / target_words）
```

修改清单：

- `utils/SearchToolIdentityUtils.ets`：`ENGLISH_ROLEPLAY_TOOL_ID` + `isEnglishRoleplayFunctionName`，
  并加入 `isInteractiveQuizFunctionName`
- `config/BuiltinTools.ets`：工具 schema / executor / config / 注册 / `getBuiltinToolIds`
- `services/ToolExecutionService.ets`：handler + dispatch（在 `resolveToolId` 兜底之前）
- `models/StarEventModels.ets`：`english_roleplay` 的 10 处接入
- `services/StarRewardService.ets`：`computeStars` 分支（复用 `computeRoleplayStars`）
- `models/AssistantModels.ets`：小星老师 & 小星英语老师的白名单与提示词
- `models/LearningDashboardModels.ets` / `components/kids/KidsSubjectCatalog.ets` /
  `utils/SessionSummaryUtils.ets` / `utils/ToolTitleBuilder.ets` / `utils/SharedPromptFragments.ets`：英语归属与文案
- `components/MessageBubble.ets` + `components/chat/ChatMessageListSection.ets` + `pages/ChatPage.ets`：
  入口横幅、事件透传、全屏 sheet、完成后的 timeline 摘要
- `components/roleplay/RoleplayCard.ets`：卡片本体

## 回执字段

| 字段 | 说明 |
|---|---|
| `completed` | 是否完成全部 4 轮 |
| `cancelled` | 是否中途关闭 sheet |
| `scenario` / `scenario_title` | 剧本 id / 中文标题 |
| `rounds_completed` / `rounds_total` | 完成轮数 / 总轮数 |
| `first_try_correct` | 首答正确（且该轮未用提示）的轮数 |
| `hints_used` | 提示总次数 |
| `stars` | 结算星数（与 StarRewardService 重算结果一致） |
| `sentences` | 孩子说/选出的英文句子列表 |
| `target_words` | 本课目标词 |
| `skill_key` | 固定 `english_sentence` |

## M1 预留

- 语音开口：给卡片增加 `speak` 输入类型，桥接原生 SpeechRecognitionService + ReadAloudScorer
  （英文 ASR 靠音素模糊评分；必须可降级回点选/词块）。
- 按孩子画像/兴趣生成新剧本与插图（ImageGenerationService + 校验 + 模板兜底）。
