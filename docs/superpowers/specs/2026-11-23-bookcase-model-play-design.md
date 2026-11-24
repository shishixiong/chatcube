# bookcase / bathtub / bed「玩一玩」独立模型台

**日期：** 2026-11-23
**状态：** 已确认（用户选 A：程序化书柜）
**范围：** room_english Web 场景内的一个覆盖层；首版 bookcase，2026-11-23 扩展 bathtub + bed；房间/楼层/55 词不变

---

## 1. 意图

现在点 bookcase 只弹单词卡（bookcase / 书架 + 发音）。用户希望保留这个单词卡，再给一个「🧸 玩一玩」按钮：点开后进入独立模型台，孩子能看到一个单独的书柜，按按钮做动作（开门、装满书、加/减层、换色），每个动作配一句带动词的英文短句 + 中文，并用原生 TTS 先中文后英文朗读。

## 2. 模型来源

- **bookcase**：程序化（GLB 的隔板烘在同一个 mesh 里，层数控制需要自己的几何）。
- **bathtub / bed**：真实 GLB（`bath-fad968` 的 `handle-l/handle-r/towel`、`bed-6e10e8` 的 `duvet/pillows` 都是独立节点）；水面/泡泡是程序化补充。

## 2.1 为什么 bookcase 是程序化

`alcove-bookcase` 的 GLB 把 5 层隔板烘在同一个 body mesh 里，没有独立 shelf 节点；polyfork 的 shelves 参数在 `.mjs`（不在 CC BY）。所以 playground 用**自己程序化拼的书柜**（按 kit 尺寸/配色/门/彩色书），层数 2–6 可调；房间场景继续用真实 GLB。授权干净。

## 3. bathtub / bed 控件

**🛁 bathtub**

| 按钮 | 动作 | 英文 | 中文 |
|---|---|---|---|
| 🚰 开水龙头 / 关水龙头 | 把手旋转 + 水面升降 | Turn on the tap. / Turn off the tap. | 打开水龙头。/ 关上水龙头。 |
| 🫧 加泡泡 / 收泡泡 | 泡泡显示/隐藏 | Add bubbles. / Pop the bubbles. | 加点泡泡。/ 把泡泡收起来。 |
| 🧺 拿毛巾 / 挂毛巾 | `towel` 显示/隐藏 | Take the towel. / Hang the towel. | 拿毛巾。/ 把毛巾挂回去。 |
| 🎨 换水色 | 水面 3 色 | Change the water color. | 换一个水的颜色。 |

**🛏️ bed**

| 按钮 | 动作 | 英文 | 中文 |
|---|---|---|---|
| 🛏️ 铺床 / 弄乱 | duvet/pillows 复位 vs 歪斜 | Make the bed. / Mess up the bed. | 把床铺好。/ 把床弄乱。 |
| 🧺 盖好被子 / 掀开被子 | duvet 位置/缩放 | Pull up the blanket. / Fold the blanket. | 盖好被子。/ 掀开被子。 |
| 🛌 拍松枕头 / 压扁枕头 | pillows 旋转/缩放 | Fluff the pillows. / Squash the pillows. | 拍松枕头。/ 压扁枕头。 |
| 🎨 换被子颜色 | 被子 3 色 | Change the blanket color. | 换一个被子的颜色。 |

## 3.1 bookcase 交互

```
单词卡（bookcase / 书架）→ 「🧸 玩一玩」→ 全屏模型台
┌────────────────────────────────┐
│ 书架 · bookcase            ✕   │
│          [独立 3D 书柜]         │
│      拖动旋转 · 双指缩放        │
│  ┌─────────┬─────────┬────────┐│
│  │🚪 开门   │📚 装满书 │🎨 换颜色││
│  ├─────────┼─────────┼────────┤│
│  │➕ 加一层 │➖ 减一层 │  5 层  ││
│  └─────────┴─────────┴────────┘│
│ Open the door. / 打开柜门。     │
└────────────────────────────────┘
```

| 控件 | 动作 | 英文短句 | 中文 |
|---|---|---|---|
| 🚪 开门/关门 | 两扇门绕铰链旋转 | Open the door. / Close the door. | 打开柜门。/ 关上柜门。 |
| 📚 装满书/清空 | books 组显示/隐藏 | Fill the shelves with books. / Take the books off the shelves. | 把书放上书架。/ 把书从书架上拿下来。 |
| ➕ 加一层 | 层数 +1（上界 6） | Add a shelf. | 加一层书架。 |
| ➖ 减一层 | 层数 −1（下界 2） | Remove a shelf. | 减少一层书架。 |
| 🎨 换颜色 | 3 个木色色板循环 | Change the color. | 换一个颜色。 |

- 层数默认 5，上下界 2–6；到边界时按钮禁用并显示提示。
- 每次按钮动作更新底部句子气泡，并调用 `RoomNativeBridge.speak(en, zh)`（先中文后英文）。
- 打开 playground 时先读一句开场：`This is a bookcase. / 这是一个书架。`（不是动作按钮）。
- 拖动旋转、滚轮/双指缩放；右上角 ✕ 关闭并销毁 renderer。
- 词卡只在 `ModelPlay.has(part)` 时显示「玩一玩」；目前只有 `alcove-bookcase-83894d`。

## 4. 程序化书柜

- 尺寸按 kit：宽 1.0m、高 2.2m、深 0.4m；底部双门高 0.5m，上部 N 层开放书架。
- 材质：暖木色 + 彩色书本；3 个色板（自然浅木 / 焦糖木 / 鼠尾草木），书本颜色随色板微调。
- 书本：每层 4–7 本不同高矮/颜色的盒子；「清空」隐藏整组。
- 层数变化：重建隔板和书本；层距按可用高度均分；到 2/6 禁用。
- 门：左右门分别以 ±0.45 为铰链，绕 Y 轴 ±1.2rad 开合；动画在 render loop 里缓动。
- 灯光：hemisphere + warm key + cool fill；浅暖背景；不开实时阴影（playground 独立、轻量）。

## 5. 文件

- `entry/src/main/resources/rawfile/room3d/assets/model-play.js` — 覆盖层 + 程序化书柜 + 控件逻辑
- `entry/src/main/resources/rawfile/room3d/assets/model-play.css` — 覆盖层样式
- `entry/src/main/resources/rawfile/room3d/index.html` — 覆盖层 DOM + 脚本/样式引用 + 词卡「玩一玩」按钮
- `entry/src/main/resources/rawfile/room3d/assets/room-app.js` — 词卡按钮显示/绑定、关闭词卡时关闭 playground
- `scripts/verify-room-model-play.mjs` — headless 回归 + 截图
- 原生不改：TTS 走现有 `RoomEnglishCard` 的 `RoomNativeBridge.speak`

## 6. 验收

- [ ] 点 bookcase → 词卡 → 「玩一玩」打开独立书柜；其他词没有这个按钮。
- [ ] 开门/关门、装满/清空、加层/减层、换色都能动；句子气泡和 TTS 同步。
- [ ] 层数在 2–6 之间；到边界按钮禁用。
- [ ] 关闭 playground 后词卡和房间场景还在；renderer 被销毁。
- [ ] `verify-room-model-play.mjs` 通过（初始 5 层、+ 到 6 禁用、− 到 2 禁用、门/书/色板状态、句子）；截图 `/tmp/room3d-play.png`。
- [ ] `verify-room3d-*` 仍全绿；HAP 构建成功（纯 Web 改动）。

## 7. 非目标

- 不做其他词（只 bookcase），不做配置面板/编辑代码。
- 不替换房间里真实 GLB 的书柜。
- 不使用 polyfork 的 `.mjs` / PARTS.json。
