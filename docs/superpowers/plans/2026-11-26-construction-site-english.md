# 3D 工地英语探索（construction_site_english）实施记录

**日期：** 2026-11-26
**分支：** `feature/construction-english`（worktree，基于 `sensenlearning`@08eca99）
**对应 spec：** `docs/superpowers/specs/2026-11-26-construction-site-english-design.md`

> 本文是**实施记录**（做了什么、怎么验证），不是待执行的 plan。任务按依赖顺序列出，勾选 =
> 已验证。验证分三层：纯函数单测（node + hypium shim）、页面内自检（headless Chromium）、
> `hvigorw assembleHap`。

---

## 阶段 0 · 隔离工作区

- [x] 在 `sensenlearning`@08eca99 上开 worktree `.claude/worktrees/construction-english`，分支
  `feature/construction-english`（主检出上还有别的 agent 的未提交改动，不能碰）。
- [x] 复制被 git 忽略的 `build-profile.json5` / `local.properties`；`ohpm install --all`。
- [x] 基线构建通过（未改动的 worktree `BUILD SUCCESSFUL`，签名 HAP 约 106MB），后面任何
  构建失败都能确定是自己的改动引起的。

## 阶段 1 · 素材（`tools/construction-assets/`）

- [x] 授权核查：每个 GLB 的 `asset.copyright` 内嵌 `… by Polyfork (…), CC BY 4.0`；资产 API 的
  `license` 字段与 `docs/` 里既有结论一致（网格 CC BY 4.0；`.mjs`/HD 仅 Polyfork 许可；kit
  官方组合在 zip / `/layout` 里，匿名 401）。
- [x] `fetch_meta.py` → 62 个部件的 API 记录；`gen_manifest.py` + `word-models.json` → manifest。
- [x] `download.py`：CDN 每连接限速 1–3 KB/s 且忽略 `Range`，改成 20–24 并发 + 6 次重试 +
  120s 读超时（僵住的连接快速重试）。
- [x] `verify_glb.mjs`：62 个 GLB 全部被 three r128 解析；打印网格/三角形/包围盒/枢轴节点，
  并把内嵌授权串打印出来供人工核对。
- [x] `pack.py` → `rawfile/construction3d/assets/models/*.js` + `models-manifest.js` + `credits.txt`。
- [x] `verify_data.mjs`：五处镜像词表交叉校验（Web 词表 / 原生 id 表 / schema 描述 / 卡片常量 /
  已打包模型）。

## 阶段 2 · 原生接线（`entry/src/main/ets/`）

按 `adding-mini-game-tool` 配方的依赖顺序：

- [x] 1 `utils/SearchToolIdentityUtils.ets`：工具 id 常量 + `isConstructionSiteEnglishFunctionName`
  + 归入互动工具判断。
- [x] 2 `config/BuiltinTools.ets`：args / executor / schema / config / 注册 / `getBuiltinToolIds()`。
  JSON.parse 关卡：全部 `rawSchemaJson` 可解析，且 schema 的 focus 枚举与 50 个词 id 与
  `ConstructionSiteEnglishValidation.ets` 逐字一致。
- [x] 3 `services/ToolExecutionService.ets`：`handleConstructionSiteEnglish`（校验 → pending →
  Promise）、分发分支（在 `resolveToolId` 兜底之前）、台账"只记曝光"名单。
- [x] 4 StarEventModels / StarRewardService：**不改**（讲解型不授星，不新增星星类型）。
- [x] 5 `models/AssistantModels.ets`：锁进 `default` + `kids_english`，两份提示词各加一段。
- [x] 6 `components/construction/ConstructionSiteEnglishCard.ets`（新建，镜像 cozy_farm 卡）。
- [x] 7 `components/MessageBubble.ets`：11 处（import / 导出词读取 / 待答横幅 / 可点判断 /
  默认展开两处 or 链 / 交互卡判定 / 点击分发 / 步骤内容 / 步骤渲染）。`@Builder` 计数 71→73，
  文件结构调整后所有横幅的嵌套深度与基线一致。
- [x] 8 `pages/ChatPage.ets` + `components/chat/ChatMessageListSection.ets`：全屏 sheet。
- [x] 9 PreferencesService：开场词"上次选过的词"键（`SceneWordPicker` 用）。
- [x] 10 `utils/LedgerExtractUtils.ets`：曝光词提取 + 讲解型"回执不推进掌握度"白名单。
- [x] 11 `utils/ToolIconMapping.ets`：图标用仓库里已验证可渲染的 `wrench_and_screwdriver`。
- [x] 12 测试：`ConstructionSiteEnglishValidation.test.ets`（14 例）+ 台账 2 例，注册进 `List.test.ets`。

**TDD 记录（先红后绿）**

| 测试 | 先写测试时的失败 | 实现后 |
|---|---|---|
| 校验层 14 例 | 桩实现放行一切 → 13 例失败（另 1 例"词表唯一"在 3 元素桩下恰好通过） | 14/14 绿 |
| 台账"提取曝光词" | `expected 2, got 0` | 绿 |
| 台账"回执不推进掌握度" | `expected 0, got 1`（加了提取后暴露） | 绿 |

## 阶段 3 · Web 场景（`rawfile/construction3d/`）

- [x] 外壳（`index.html` / `construction.css` / `construction-panel.css` / `construction-host.css`）
  从机场复制后改工地调色板、图标与加载插画。
- [x] `construction-data.js`：50 词（音标 / 中文 / 儿童解释 / 例句 / 类别 / 分区），顺序与原生 id 表一致。
- [x] `construction-app.js`：UI 状态机（分区标签 / 单词卡 / 词汇表 / 收集护照 / 桥接）+ 页面内自检。
- [x] `construction-scene.js`：工地布局 + 按枢轴合并 + 重复件烘单网格 + 枢轴动画 + 环路行驶 +
  两段拾取 + 5 个镜头分区 + 聚焦。
- [x] 校准：用 `preview-grid.html`（无头截图）确认模型朝向、枢轴姿态与占位；`inspect_rig.mjs`
  打印枢轴静止变换，确定自卸车斗要 `+50°` 才放平、升降车出厂即升起、挖掘机臂的正负方向。
- [x] 走过一遍布局坐标表，修掉：环路中心线上停车、塔身压在环路转角、开沟机压沟、门口
  三个牌子互相重叠、环路四个转角缺砖。

## 阶段 4 · 验证

- [x] 纯函数单测全绿（校验 14 + 台账 42，含既有用例无回归）。
- [x] `verify_data.mjs` 全绿。
- [x] 页面内自检 `?selftest=1`：50 个词逐个「选中 → 卡片文案 → 有场景根 → 聚焦后射线拾取命中自己」。
- [x] 分区镜头 `?stats=1` 的三角形 / draw call 实测值记入 spec §8。
- [x] `hvigorw assembleHap` 成功（签名 HAP）。
- [ ] 真机安装与 AI 实调：**留给用户决定**——设备上可能装着别的 agent 的构建，安装会覆盖。

## 阶段 5 · 文档

- [x] `docs/superpowers/specs/2026-11-26-construction-site-english-design.md`
- [x] `docs/construction-3d-credits.md`（CC BY 4.0 逐条署名）
- [x] `CLAUDE.md` 互动卡片表 + `.claude/rules/teaching-architecture.md`（日期注记 / 锁定清单 /
  工具表 / 预校验名单 / 讲解型清单）
- [x] `CHANGELOG.md` 新增条目
- [x] `tools/construction-assets/README.md`

---

## 命令速查

```bash
# 素材
python3 tools/construction-assets/fetch_meta.py
python3 tools/construction-assets/gen_manifest.py
CONSTRUCTION_FETCH_WORKERS=20 python3 tools/construction-assets/download.py
node    tools/construction-assets/verify_glb.mjs
python3 tools/construction-assets/pack.py
node    tools/construction-assets/verify_data.mjs

# 单测（worktree 内）
.superpowers/harness/run-test.sh entry/src/ohosTest/ets/test/utils/ConstructionSiteEnglishValidation.test.ets \
  entry/src/main/ets/utils/ConstructionSiteEnglishValidation.ets

# 页面（需要本地静态服务 + headless Chromium）
python3 -m http.server 8791 --bind 127.0.0.1 --directory .
tools/construction-assets/shot.sh "http://127.0.0.1:8791/entry/src/main/resources/rawfile/construction3d/index.html?selftest=1&instant=1" /tmp/cs.png 1280 800 60000

# 构建
PATH=/tmp/cs-bin:$PATH DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk \
  /Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw assembleHap \
  --mode module -p product=default -p buildMode=debug
```
