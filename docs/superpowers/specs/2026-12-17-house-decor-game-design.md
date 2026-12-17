# 梦想小屋 · 全屋装修第一版设计

- 日期：2026-12-17
- 状态：第一版已实现；儿童主屏入口经根节点全屏 content cover 打开
- 目标：在一个空的全屋里选择餐桌、餐椅，摆到任意位置；布局可保存恢复。

## 范围

第一版按用户选择的范围做：

- 场景：完整全屋 `house.glb`（12.55m × 9.00m，墙高 3.00m）。
- 家具：2 张餐桌 + 2 把餐椅。
- 入口：儿童主屏「动手玩 · 梦想小屋」卡片 → Index `bindContentCover` 全屏打开 `HouseDecorGame`，避开 Navigation 分栏和底部 Tab；暂不接聊天工具卡片。
- 交互：俯视摆放；点选家具 → 点地面放下，或把家具卡片直接拖进小屋松手放下；
  点已放家具选中，再点地面移动或按住拖动；旋转 ±15°、删除、清空、自动保存。
- 视角：左上「视角」模式；单指拖动旋转，双指捏合缩放，双指拖动平移/换中心，
  点地面设中心；按钮切换俯视 / 3D / 室内；退出视角回到俯视装修。
- 不做：碰撞检测、家具缩放、任务评分、撤销/重做。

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
- 创建自己的相机：装修模式用俯视 fit；视角模式用 yaw/pitch/distance 轨道相机或室内相机，
  通过 `decorLookAt` 求相机四元数；按视图宽高比计算 fit 距离。
- 点地面：`Camera.raycast` 只对 `house_floors` 节点做射线检测，取 `hitPosition` 作为落点。
- 拖卡片：卡片 `onTouch` 用 `TouchObject.windowX/windowY` 跟踪手指；超过 10vp 显示
  `DragPreview` 浮层；松手时若落点在 `Component3D` 区域内，换算成控件内坐标后
  走同一条地面射线放置。轻点卡片仍走原来的选中/点地面流程。
- 拖已放家具：选中后，在 3D 视图按住拖动超过 8vp，按手指位置做地面射线并更新
  节点；拖动过程中节流写入，抬手时落盘一次。轻点仍走点地面移动/选中逻辑。
- 点家具：对全场景射线检测，沿 `parent` 向上找到名字以 `item_` 开头的家具根节点。
- 放下家具：`Scene.importScene(uid, 家具模板场景, null)`，再设置根节点的
  `position` / `rotation`。家具 GLB 原点在底部中心。
- 旋转：Y 轴四元数，每次 ±15°。
- 删除：从父节点的 `children` 移除。
- 保存：Preferences 键 `house_decor_layout_json`，内容为
  `[{assetId, x, y, z, rotationY}]`；进页面时恢复。
- 清空：`AlertDialog` 二次确认。
- 隐藏全屋底模里的 `dining_table`。
- 全屏：Index 根部 `bindContentCover` 挂 `HouseDecorGame`；关闭由游戏返回按钮调用 `onClose`，
  系统返回通过 cover 的 `onWillDismiss` 关闭。

## 打开方式

- 正常入口：儿童主屏点「动手玩 · 梦想小屋」卡片，全屏覆盖打开；关闭后回到儿童主屏。
- DevEco 可直接预览 `HouseDecorPage.ets`；`HouseDecorPage` 路由保留仅作预览，
  正常入口不走 NavDestination，因此不会出现分栏。

## 已知限制 / 后续

1. 视角模式与装修模式分开；视角模式下不能摆放，点家具卡片会自动退出视角模式。
2. 没有墙体/家具碰撞，允许重叠；后续可按房间多边形和家具 footprint 做约束。
3. 家具旋转每次 15°；已放家具需先选中再按住拖动，暂不支持缩放。
4. 没有任务、星级；切换中心点需在视角模式点地面或双指平移，暂无房间快捷按钮。
5. 家具库先 2 桌 2 椅，后续补客厅、卧室、厨房等资产。
