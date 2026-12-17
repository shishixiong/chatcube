# 梦想小屋 · 全屋装修第一版设计

- 日期：2026-12-17
- 状态：第一版已实现；已接入儿童主屏「动手玩」入口
- 目标：在一个空的全屋里选择餐桌、餐椅，摆到任意位置；布局可保存恢复。

## 范围

第一版按用户选择的范围做：

- 场景：完整全屋 `house.glb`（12.55m × 9.00m，墙高 3.00m）。
- 家具：2 张餐桌 + 2 把餐椅。
- 入口：儿童主屏「动手玩 · 梦想小屋」卡片，经 `chatTabNavStack.pushPath({ name: 'HouseDecorPage' })` 打开；暂不接聊天工具卡片。
- 交互：俯视摆放；点选家具 → 点地面放下；点已放家具选中，再点地面移动；
  旋转 ±15°、删除、清空、自动保存。
- 不做：碰撞检测、连续拖动、自由旋转、任务评分、房间镜头、撤销/重做。

## 页面与资源

| 内容 | 路径 |
|---|---|
| 页面 | `entry/src/main/ets/pages/HouseDecorPage.ets` |
| 路由注册 | `entry/src/main/resources/base/profile/router_map.json` |
| 全屋 GLB | `entry/src/main/resources/rawfile/house3d/house.glb` |
| 家具 GLB | `entry/src/main/resources/rawfile/house3d/furniture/*.glb` |
| 家具缩略图 | `entry/src/main/resources/rawfile/house3d/thumbs/*.png` |
| 资产生成 | `tools/character-assets/blender/house_decor_assets.py` |

家具：

- `table_rect` 原木长餐桌 1400×800×750mm（复用家具课的餐桌）
- `table_round` 圆餐桌 Ø1100×750mm
- `chair_wood` 原木餐椅 450×460×860mm
- `chair_soft` 软包餐椅 490×500×885mm

全屋底模自带一张 `dining_table`，进入游戏时隐藏，保证从空屋开始。

## 交互实现

- 页面强制横屏；退出时恢复原方向。
- 3D 视图使用 `Component3D` 渲染。
- 创建自己的相机，俯视全屋；按视图宽高比计算相机高度，适配横屏。
- 点地面：`Camera.raycast` 只对 `house_floors` 节点做射线检测，取 `hitPosition` 作为落点。
- 点家具：对全场景射线检测，沿 `parent` 向上找到名字以 `item_` 开头的家具根节点。
- 放下家具：`Scene.importScene(uid, 家具模板场景, null)`，再设置根节点的
  `position` / `rotation`。家具 GLB 原点在底部中心。
- 旋转：Y 轴四元数，每次 ±15°。
- 删除：从父节点的 `children` 移除。
- 保存：Preferences 键 `house_decor_layout_json`，内容为
  `[{assetId, x, y, z, rotationY}]`；进页面时恢复。
- 清空：`AlertDialog` 二次确认。
- 隐藏全屋底模里的 `dining_table`。

## 打开方式

- 儿童主屏：点「动手玩 · 梦想小屋」卡片；
- DevEco 直接预览 `HouseDecorPage.ets`；
- 或在任意已有 `NavPathStack` 里执行：

```ts
navStack.pushPath({ name: 'HouseDecorPage' })
```

## 已知限制 / 后续

1. 第一版俯视摆放，没有 3D 环视；后续可以加相机模式切换。
2. 没有墙体/家具碰撞，允许重叠；后续可按房间多边形和家具 footprint 做约束。
3. 家具旋转每次 15°，没有拖拽和缩放。
4. 没有任务、星级或房间聚焦；后续可继续接小星老师工具卡片。
5. 家具库先 2 桌 2 椅，后续补客厅、卧室、厨房等资产。
