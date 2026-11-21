# 3D 农场开场单词选择（farm_english / cozy_farm_english）设计

**日期：** 2026-11-21
**范围：** `components/farm/FarmEnglishCard.ets` + `components/cozyfarm/CozyFarmEnglishCard.ets` 打开时的第一个单词
**状态：** 待实现（方案已选：熟悉度加权 + 随机；AI 给 ≥2 个 words 时才换开场词）

---

## 1. 问题与现状

两个 3D 农场打开时，第一张单词卡总是固定的：farm_english 常见 `cow`，cozy_farm_english 常见 `beehive`。

根因不是场景数据，而是：

- 卡片只做 `words[0]`：`FarmEnglishCard.ets:425`、`CozyFarmEnglishCard.ets:400`；
- AI 每次把同样的 `words` 传给工具（`beehive` 是 cozy 工具描述里的 signature object；farm 的 overview 网页首词其实是 `farmer`，不是 `cow`，所以 `cow` 也来自 AI 的 `words`）；
- `words` 为空时 farm 由网页 `setView` 在 960ms 后打开 focus[0]，cozy 不自动开。

现有可复用数据：

- `LearningLedgerService.listWords('en', 'vocab', 500)` → 每个词的 `mastery`（0–5）、`lastSeenAt`、`exposureCount`、`wrongCount`、`nextReviewAt`；
- farm/cozy 打开时 `recordLedgerServed` 会把 AI 传的 `words` 记为“已曝光”（mastery 不变），所以台账能区分“完全没出现过的词”和“出现过但没学会的词”；
- 原生侧已有完整词 id 列表：`FARM_WORD_IDS` / `COZY_FARM_WORD_IDS`。

## 2. 已确定的决策

- **策略：熟悉度加权 + 随机**，台账读取失败时退化为纯随机。
- **AI 传了 words：只在 `words.length >= 2` 时从这几个词里换开场词；只给 1 个词则尊重老师，保持不动。**
- 熟悉度方向：**未学 / 薄弱优先**，同级随机；已掌握词排最后。
- 每个场景记住上次打开的单词，候选 >1 时避开它。

## 3. 选择算法（纯函数 `utils/SceneWordPicker.ets`）

输入：候选 id 列表、`LearningItem[]`、上次打开的 id、`randomValue`、`nowMs`。

1. 把 id 转成台账 key：`id.replace(/_/g, ' ')` 小写（`apple_tree` → `apple tree`，与 `en:vocab:<display>` 一致）。
2. 分层（数字越小越优先）：
   - 0：台账里没有该词；或 `nextReviewAt <= now`（到期复习）
   - 1：`mastery <= 1`（刚接触 / 薄弱）
   - 2：`mastery 2–3`
   - 3：`mastery 4–5`（已掌握）
3. 取最小层；层内**均匀随机**（不排序，避免总是锁死在同一小撮词）。
4. 若 `lastPicked` 在池里且池 >1，先排除它。
5. 空候选返回 `''`。

> 随机只发生在同一熟悉度层内，保证“不熟的词优先”，同时不会每次都是同一个最不熟的词。

## 4. 候选池与 focus 规则

| 情况 | 候选池 | 开场行为 |
|------|--------|----------|
| `words.length >= 2` | 这几个词 | 按算法换一个 |
| `words.length == 1` | 该词 | 保持不动 |
| `words` 为空，focus 为空 / `overview` | 整个场景词表 | 按算法随机 + 熟悉度选一个 |
| `words` 为空，focus 是具体分区 | 不选 | 保留现有 `setView(focus)`（farm 仍开 focus[0]，cozy 不自动开），不覆盖老师的分区意图 |

## 5. 触点

| 文件 | 改动 |
|------|------|
| `utils/SceneWordPicker.ets`（新建） | 纯函数：建熟悉度 map + 选词 |
| `entry/src/ohosTest/ets/test/utils/SceneWordPicker.test.ets`（新建） | hypium / harness 单测 |
| `entry/src/ohosTest/ets/test/List.test.ets` | 注册新测试 |
| `services/PreferencesService.ets` | 两个“上次开场词”key |
| `components/farm/FarmEnglishCard.ets` | `applyFocusWords` 改 async：读台账 + 上次词 → 选词 → `app.select` |
| `components/cozyfarm/CozyFarmEnglishCard.ets` | 同上 |

台账通过 `ServiceRegistry.learningLedger().listWords('en', 'vocab', 500)` 读取；偏好通过 `ServiceRegistry.preferences()`。任何一步失败都退回随机，不阻塞场景加载。

## 6. 非目标

- 不改 3D 网页场景、不改工具 schema / 系统提示词；
- 不新建数据库表；
- 不记录“本次随机选中的词”为 ledger served（v1 只依赖 AI words 曝光 + 上次词偏好；后续如需更准的轮换再补）；
- 不影响“我学会了”回执、星星、`read_aloud` 复测。

## 7. 验证

- `SceneWordPicker` 单测：未学优先、到期复习、薄弱优先、同级随机、避开上次、单个候选不变、空候选返回空、台账缺失退化随机；
- `.superpowers/harness/run-test.sh` 全绿；
- `assembleHap` 编译通过；
- 真机：连续打开同一个 farm 多次，开场词应变化且不重复上一个；只传 1 个 words 时应保持该词。
