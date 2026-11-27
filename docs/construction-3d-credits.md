# 3D 工地模型署名（construction_site_english）

本工具的 3D 模型来自 [Polyfork Construction Site Kit](https://polyfork.dev/kit/construction-site-9e40b0)，每个 GLB 网格按 **CC BY 4.0** 使用。改动：将 `preview_glb` 打包为离线 base64、按 4 m 网格重新摆放到自制工地场景、统一使用平面着色材质、由代码驱动命名枢轴（挖掘机臂 / 塔吊回转 / 搅拌筒等）的动画、把人物从绑定姿势摆成垂手站姿。

kit 的官方组合布局（`scene.glb` / `LAYOUT.json`）、`.mjs` 源码与 HD 版本不在 CC BY 范围内，本工具不使用、不分发。

素材只作为 App 内嵌资源，不作为独立资产包再分发。

```
3D models: Polyfork Construction Site Kit (https://polyfork.dev/kit/construction-site-9e40b0)
License: CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/)
Changes: repacked as JS data files, bundled offline as base64, placed on our own 4 m grid layout, rendered with flat shading, rigid pivots animated in code.

Tracked Excavator by Polyfork (https://polyfork.dev/asset/tracked-excavator-8ebd3c), CC BY 4.0
Mini Excavator by Polyfork (https://polyfork.dev/asset/mini-excavator-cbe1ae), CC BY 4.0
Crawler Bulldozer by Polyfork (https://polyfork.dev/asset/crawler-bulldozer-b851fb), CC BY 4.0
Wheeled Loader by Polyfork (https://polyfork.dev/asset/wheeled-loader-29dc45), CC BY 4.0
Backhoe Loader by Polyfork (https://polyfork.dev/asset/backhoe-loader-66dccb), CC BY 4.0
Articulated Dump Truck by Polyfork (https://polyfork.dev/asset/articulated-dump-truck-ee50f3), CC BY 4.0
Rigid Site Dumper by Polyfork (https://polyfork.dev/asset/rigid-site-dumper-224eb0), CC BY 4.0
Concrete Mixer Truck by Polyfork (https://polyfork.dev/asset/concrete-mixer-truck-4a8d94), CC BY 4.0
Concrete Pump by Polyfork (https://polyfork.dev/asset/concrete-pump-c073ef), CC BY 4.0
Flatbed Delivery Lorry by Polyfork (https://polyfork.dev/asset/flatbed-delivery-lorry-571458), CC BY 4.0
Telehandler by Polyfork (https://polyfork.dev/asset/telehandler-88c668), CC BY 4.0
Tandem Road Roller by Polyfork (https://polyfork.dev/asset/tandem-road-roller-f7d8f3), CC BY 4.0
Chain Trencher by Polyfork (https://polyfork.dev/asset/chain-trencher-215857), CC BY 4.0
Mobile Crane by Polyfork (https://polyfork.dev/asset/mobile-crane-671d3f), CC BY 4.0
Tower Crane Top by Polyfork (https://polyfork.dev/asset/tower-crane-top-d8d9c9), CC BY 4.0
Tower Crane Mast by Polyfork (https://polyfork.dev/asset/tower-crane-mast-1784a3), CC BY 4.0
Cherry Picker by Polyfork (https://polyfork.dev/asset/cherry-picker-38c4af), CC BY 4.0
Scissor Lift Platform by Polyfork (https://polyfork.dev/asset/scissor-lift-platform-3eae3f), CC BY 4.0
Skid-Steer Loader by Polyfork (https://polyfork.dev/asset/skid-steer-loader-268f4d), CC BY 4.0
Site Cabin by Polyfork (https://polyfork.dev/asset/site-cabin-e9ee10), CC BY 4.0
Scaffold Bay by Polyfork (https://polyfork.dev/asset/scaffold-bay-4e051b), CC BY 4.0
Steel Frame Bay by Polyfork (https://polyfork.dev/asset/steel-frame-bay-91d3b6), CC BY 4.0
Metal Deck Floor Plate by Polyfork (https://polyfork.dev/asset/metal-deck-floor-plate-6cdd1c), CC BY 4.0
Open Trench Bay by Polyfork (https://polyfork.dev/asset/open-trench-bay-45eddb), CC BY 4.0
Pedestrian Walkway Tunnel by Polyfork (https://polyfork.dev/asset/pedestrian-walkway-tunnel-0b194e), CC BY 4.0
Portable Toilet by Polyfork (https://polyfork.dev/asset/portable-toilet-a3f1a2), CC BY 4.0
Site Hoarding Run by Polyfork (https://polyfork.dev/asset/site-hoarding-run-0273b4), CC BY 4.0
Mesh Site Fence Run by Polyfork (https://polyfork.dev/asset/mesh-site-fence-run-a798a0), CC BY 4.0
Wheel Wash by Polyfork (https://polyfork.dev/asset/wheel-wash-d1ca0f), CC BY 4.0
Site Lighting Tower by Polyfork (https://polyfork.dev/asset/site-lighting-tower-674c45), CC BY 4.0
Loading Gantry by Polyfork (https://polyfork.dev/asset/loading-gantry-34460f), CC BY 4.0
Concrete Core Section by Polyfork (https://polyfork.dev/asset/concrete-core-section-39af7c), CC BY 4.0
Formwork Wall Panel Run by Polyfork (https://polyfork.dev/asset/formwork-wall-panel-run-52e9f5), CC BY 4.0
Smoking Shelter by Polyfork (https://polyfork.dev/asset/smoking-shelter-7e149f), CC BY 4.0
Crane Banksman by Polyfork (https://polyfork.dev/asset/crane-banksman-3994e0), CC BY 4.0
Groundworker by Polyfork (https://polyfork.dev/asset/groundworker-083f5c), CC BY 4.0
Site Manager by Polyfork (https://polyfork.dev/asset/site-manager-d60b95), CC BY 4.0
Steel Erector by Polyfork (https://polyfork.dev/asset/steel-erector-124bef), CC BY 4.0
Surveyor by Polyfork (https://polyfork.dev/asset/surveyor-82e5c7), CC BY 4.0
Site Traffic Cone by Polyfork (https://polyfork.dev/asset/site-traffic-cone-d3ce94), CC BY 4.0
Temporary Traffic Light by Polyfork (https://polyfork.dev/asset/temporary-traffic-light-04c866), CC BY 4.0
Crash Barrier Run by Polyfork (https://polyfork.dev/asset/crash-barrier-run-b47d1d), CC BY 4.0
Site Safety Sign Board by Polyfork (https://polyfork.dev/asset/site-safety-sign-board-5408d5), CC BY 4.0
Arrow Board by Polyfork (https://polyfork.dev/asset/arrow-board-2eea6b), CC BY 4.0
Site Tool Vault by Polyfork (https://polyfork.dev/asset/site-tool-vault-200e38), CC BY 4.0
Site Generator by Polyfork (https://polyfork.dev/asset/site-generator-298792), CC BY 4.0
Cement Mixer on a Stand by Polyfork (https://polyfork.dev/asset/cement-mixer-on-a-8fb979), CC BY 4.0
Material Pallet by Polyfork (https://polyfork.dev/asset/material-pallet-6af263), CC BY 4.0
Builder's Skip by Polyfork (https://polyfork.dev/asset/builder-s-skip-191d35), CC BY 4.0
Rebar Assembly by Polyfork (https://polyfork.dev/asset/rebar-assembly-889031), CC BY 4.0
Trench Plate by Polyfork (https://polyfork.dev/asset/trench-plate-30c3a3), CC BY 4.0
Spoil Heap by Polyfork (https://polyfork.dev/asset/spoil-heap-9aaa11), CC BY 4.0
Towed Air Compressor by Polyfork (https://polyfork.dev/asset/towed-air-compressor-11f9ea), CC BY 4.0
Compactor Plate by Polyfork (https://polyfork.dev/asset/compactor-plate-e76b28), CC BY 4.0
Water Bowser by Polyfork (https://polyfork.dev/asset/water-bowser-f6768c), CC BY 4.0
Builder's Dumpy Bag by Polyfork (https://polyfork.dev/asset/builder-s-dumpy-bag-89fd1b), CC BY 4.0
Precast Concrete Stack by Polyfork (https://polyfork.dev/asset/precast-concrete-stack-8945ac), CC BY 4.0
Scaffold Material Stack by Polyfork (https://polyfork.dev/asset/scaffold-material-stack-836dd2), CC BY 4.0
Mud and Rut Tile by Polyfork (https://polyfork.dev/asset/mud-and-rut-tile-858785), CC BY 4.0
Fresh Concrete Slab Tile by Polyfork (https://polyfork.dev/asset/fresh-concrete-slab-tile-66b6a8), CC BY 4.0
Compacted Hardcore Tile by Polyfork (https://polyfork.dev/asset/compacted-hardcore-tile-a7a8ee), CC BY 4.0
Broken-Out Road Tile by Polyfork (https://polyfork.dev/asset/broken-out-road-tile-c9e990), CC BY 4.0
```
