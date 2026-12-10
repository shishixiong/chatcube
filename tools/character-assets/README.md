# character-assets —— 小星老师 3D 角色（Blender 程序化建模）

一个偏儿童化的 Q 版人物：头大身小，约 1.5 m 高（虚构单位，1 单位 = 1 m）。
每个身体部位是独立节点，可以单独点击；发型、眼睛、眉毛、鼻子、嘴巴、帽子、眼镜可以互换；
自带 9 种表情和站立、待机、走、跑、跳、坐、躺、挥手等动作。全部由脚本生成，可重复构建、可扩展。

## 产物（`out/`）

| 文件 | 用途 |
|---|---|
| `character.glb` | 运行时模型（three.js r128 可直接加载，约 1.1 MB，5.3 万三角形，无贴图） |
| `character.json` | 清单：部件 / 款式 / 表情 / 动作 / 挂点 / 包围球，以及每个部件的中英文单词 |
| `character.blend` | Blender 源文件（骨架、NLA 轨道、预览灯光） |
| `preview/*.png` | 预览图：静止四视图、脸部特写、动作总览 `sheet.png`、发型总览 `hair_sheet.png`、表情总览 `expression_sheet.png`、换装组合 |

## 体积

单文件约 1090 KB，构成为：网格 959 KB（5.5 万个顶点 × 24 字节 + 索引）、动画 75 KB、JSON 描述 177 KB。
网格里只有默认造型是默认显示的，其余 43 个款式节点（另外 5 个发型、9 套眼睛、4 套眉毛、6 个嘴型、1 个鼻子、帽子、眼镜）都躺在文件里。

| 做法 | 大小 | 代价 |
|---|---|---|
| 默认（已含动画去冗余） | 1090 KB | 无 |
| `detail=0.75` | 约 740 KB | 三角形 5.3 万 → 3.1 万；肢体从 16 边变 12 边 |
| `split=True` | 主文件 419 KB + 扩展 696 KB | 要加载两个文件；`character-viewer.js` 还没支持扩展文件 |
| meshopt 压缩 | 369 KB（叠加 `detail=0.75` 后 293 KB） | App 要带 three r128 的 `meshopt_decoder.js`（约 30 KB）并调用 `setMeshoptDecoder` |

```python
build_character.run(detail=0.75)   # 降低细分
build_character.run(split=True)     # 拆成 character.glb + character-extras.glb
```

```bash
# meshopt 压缩（npm 包 gltfpack）；-kn -km -ke 保留节点名、材质名和 extras，-af 0 不重采样动作
npx gltfpack -i out/character.glb -o out/character.meshopt.glb -cc -kn -km -ke -af 0 -ac
```

## 命名约定

| 前缀 | 含义 | 例子 |
|---|---|---|
| `part_*` | 固定部件 | `part_head`、`part_ear_L`、`part_hand_R` |
| `var_<集合>_<款式>[_L\|_R]` | 可替换款式（默认只显示清单里的 default） | `var_hair_bob`、`var_eyes_round_L`、`var_hat_cap` |
| `slot_*` | 预留挂点（空节点，挂在头骨下） | `slot_hat`、`slot_glasses`、`slot_hair`、`slot_face` |
| `CharacterRig` | 骨架根；骨骼名见清单 `bones` | `hips`、`head`、`upperarm_L` |

左右以角色自己为准：`_L` 是角色左手边（+X）。坐标：glTF 里 Y 向上、角色面朝 +Z。

## 部件与单词

| 部件 id | 默认节点 | 英文 | 中文 | 可替换款式 |
|---|---|---|---|---|
| head | `part_head` | head | 头 | — |
| hair | `var_hair_short` | hair | 头发 | short / bob / ponytail / twin_tails / bun / long |
| eye | `var_eyes_round_L/R` | eye | 眼睛 | round / happy / closed / wide / sad / angry / sleepy / wink / heart / cry |
| eyebrow | `var_brows_neutral_L/R` | eyebrow | 眉毛 | neutral / raised / sad / angry / sleepy |
| ear | `part_ear_L/R` | ear | 耳朵 | — |
| nose | `var_nose_button` | nose | 鼻子 | button / round |
| mouth | `var_mouth_smile` | mouth | 嘴巴 | smile / open / laugh / o / frown / pout / yawn |
| cheek | `part_cheek_L/R` | cheek | 脸颊 | — |
| torso | `part_torso` | shirt | 上衣 | — |
| pelvis | `part_pelvis` | shorts | 短裤 | — |
| arm | `part_arm_upper_L/R`、`part_arm_lower_L/R` | arm | 手臂 | — |
| hand | `part_hand_L/R` | hand | 手 | — |
| leg | `part_leg_upper_L/R`、`part_leg_lower_L/R` | leg | 腿 | — |
| foot | `part_foot_L/R` | foot | 脚 | — |
| hat | 默认不戴 | hat | 帽子 | cap / beanie |
| glasses | 默认不戴 | glasses | 眼镜 | round / square |

脖子被大头完全挡住，点不到，所以没有做成部件（保留了一个辅助节点 `aux_neck`）。

## 发型

| 款式 | 说明 |
|---|---|
| `short`（默认） | 斜刘海短发：发尖从角色左侧斜扫到右侧，鬓角 + 呆毛 |
| `bob` | 齐刘海波波头：两侧和后脑盖到下巴，发尾内扣 |
| `ponytail` | 斜刘海 + 左侧单马尾 |
| `twin_tails` | 齐刘海 + 双马尾 |
| `bun` | 斜刘海 + 头顶丸子 |
| `long` | 中分长直发：垂到腰际；由头骨上的 `var_hair_long` 和脊柱上的 `var_hair_long_back` 两个节点组成 |

所有发型都带一条浅色高光带。帽子是按短发 / 波波头 / 长发的蓬松度做的，
戴在丸子头、马尾上时发束会从帽顶或帽檐穿出来。

## 表情

一个表情 = 眼睛 + 眉毛 + 嘴巴三个款式的组合，清单里的 `expressions`：

| 表情 | 眼睛 | 眉毛 | 嘴巴 | 中文 |
|---|---|---|---|---|
| `smile`（默认） | round | neutral | smile | 微笑 |
| `happy` | happy（弯弯眼） | raised | laugh（露齿） | 开心 |
| `surprised` | wide（小瞳孔） | raised | o | 惊讶 |
| `sad` | sad（垂眼 + 泪珠） | sad | frown | 难过 |
| `angry` | angry | angry | pout | 生气 |
| `sleepy` | sleepy（半闭） | sleepy | yawn | 犯困 |
| `wink` | wink（左睁右闭） | neutral | smile | 眨眼 |
| `love` | heart（爱心眼） | raised | laugh | 喜欢 |
| `cry` | cry（闭眼 + 眼泪） | sad | frown | 哭 |

## 动作（24 fps）

| 动作 | 时长 | 循环 | 说明 |
|---|---|---|---|
| `idle` | 2.0 s | 是 | 待机呼吸 |
| `stand` | 1.0 s | 是 | 站立（比 idle 更安静，教 stand 时用） |
| `walk` | 1.0 s | 是 | 走路 |
| `run` | 0.67 s | 是 | 跑步（有腾空） |
| `jump` | 1.5 s | 否 | 下蹲 → 起跳 → 落地 |
| `sit` | 2.0 s | 否 | 坐到地上，两腿前伸 |
| `sit_chair` | 2.0 s | 否 | 坐到椅子上（椅面高约 0.18） |
| `lie` | 2.0 s | 否 | 仰面躺下 |
| `wave` | 1.33 s | 是 | 挥手 |

非循环动作的第一帧都是站立姿态，播完停住，适合从 `idle` 交叉淡入。

## 在 App 里使用（three.js r128）

页面按现有 3D 卡片的写法加载 `three.min.js` + `GLTFLoader.js`，再加载 `character-viewer.js`：

```js
const gltf = await new Promise((ok, no) => new THREE.GLTFLoader().parse(buf, '', ok, no));
const ch = CharacterKit.createCharacter(THREE, gltf, manifest);   // manifest = character.json
scene.add(ch.root);
ch.play('idle');

ch.setExpression('happy');         // 整套表情
ch.setVariant('hair', 'bob');      // 只换发型
ch.setVariant('hat', 'cap');       // 戴帽子；传 null 摘掉
ch.talk(1.2);                      // 说话 1.2 秒：嘴巴在当前嘴型和 open 之间快速切换
ch.highlight('nose');              // 点亮某个部件（默认暖黄）；ch.highlight(null) 取消

// 每帧
ch.update(dt);                     // 推进动作、说话、自动眨眼（只在眼睛是 round 时眨）

// 点击（ndc 为 -1~1 的归一化坐标）
const hit = ch.pickAt(ndc, camera, canvas.width, canvas.height);
// → { part: 'nose', label: { en: 'nose', zh: '鼻子' }, node, exact } 或 null
```

`pickAt` 先做精确网格拾取，再在 12 px 内找更小的近邻部件（手指点不准时，
点在鼻子旁边会被识别成鼻子而不是头）。返回值里的 `exact` 表示是否精确命中网格。
想更偏向小部件就调大第 5 个参数 `maxPx`。

GLB 里所有款式都在（默认只显示默认款），所以加载后必须经过 `createCharacter`
或自己按清单隐藏，否则发型、眼睛、嘴巴会叠在一起。

## 重新构建

Blender 4.5 + MCP for Blender（本机已装，见 `/opt/blender-mcp`）：

```bash
# 通过 MCP 服务在 GUI 实例里构建（推荐）
/opt/blender-mcp/mcp_exec.py <(cat <<'EOF'
import sys; sys.path.insert(0, "/root/project/chatcube/tools/character-assets/blender")
import build_character; print(build_character.run())
EOF
)

# 或者命令行后台构建
blender -b --python blender/build_character.py -- --out out
```

验证：

```bash
blender -b out/character.blend --python blender/verify_character.py   # 数值体检 + 字符剪影
node verify_glb.mjs                                                    # 用 App 的 three r128 实测加载、点选、表情、动作
```

## 接入 App（Cube Chat）

```bash
node pack_app.mjs        # 生成 rawfile/character3d 的单词表 / 内嵌 GLB，并复制助手和 three.js
node verify_page.mjs     # 在 Node 里用假 DOM 跑一遍页面逻辑（自动演示、点选、动作、表情、桥接）
```

| 位置 | 内容 |
|---|---|
| `entry/src/main/resources/rawfile/character3d/` | `index.html` + `assets/`（`character-app.js` 页面逻辑、`character-scene.js` 场景、`character-data.js` 单词表与清单、`character-viewer.js`、`models/character-glb.js`、vendor） |
| `utils/CharacterEnglishValidation.ets` | 参数预校验（mode 必填、words 必须属于该类别） |
| `config/BuiltinTools.ets` / `services/ToolExecutionService.ets` | 工具 `character_english` 的定义、注册和「挂起等孩子完成」的特殊路径 |
| `components/character/CharacterEnglishCard.ets` | 原生卡片：Web 容器 + `CharacterNativeBridge`（TTS、就绪看门狗、「我学会了」回执） |
| `components/MessageBubble.ets` / `chat/ChatMessageListSection.ets` / `pages/ChatPage.ets` | 气泡里的紧凑横幅 → 全屏 sheet |
| `models/AssistantModels.ets` | 小星老师和小星英语老师的工具白名单与提示词段落 |

老师调用 `character_english({ mode, words })` 后，页面先把 words 逐个演示并朗读（先中文后英文），
再交给孩子自己点；孩子点「我学会了」回执带 `explored_count` 和实际点开的 `words`。
模型或词表改了之后：重新构建（见下）→ `pack_app.mjs` → `verify_glb.mjs` + `verify_page.mjs`。

## 怎么扩展

**加一个发型**：在 `blender/char_hair.py` 里写 `build_xxx(name)`，在 `char_parts.py` 的
`VARIANT_SETS["hair"]["variants"]` 里加一行。刘海用 `fringe(...)` 发际线函数调曲线，
`Part.dome` 一次成型；马尾、丸子之类用 `tube` / `sphere` / `torus` 另加。

**加一个表情**：先在 `blender/char_face.py` 的 `build_eye` / `build_brow` / `build_mouth` 里
加款式分支，再在 `EXPRESSIONS` 里配一个组合。

**加一个动作**：在 `blender/char_anim.py` 里写一个 `pose_xxx(t)`（t 从 0 到 1），
返回语义参数（`leg_L_fwd`、`knee_L`、`arm_R_out`、`spine_pitch`……，见文件头注释），
再在 `ACTIONS` 里登记名称、帧数、是否循环。`leg_drop()` / `foot_lift()` 用来让脚贴地。

**加一个新部件**：写一个 `build_xxx(name)`，在 `BASE_PARTS` 里登记
（节点名、骨骼、部件 id、中英文单词），需要可替换就放进 `VARIANT_SETS`。

**改配色**：改 `char_head.py` 顶部的 `PALETTE`。

## 代码结构

```
blender/char_kit.py          几何小工具：Part（球/胶囊/旋转体/环/管/星/心/椭球壳）、材质
blender/char_head.py         调色板、头部椭球与贴脸定位（face_pt / face_anchor）
blender/char_face.py         眼睛、眉毛、鼻子、嘴巴的各款式 + 表情预设
blender/char_hair.py         发际线函数、高光带、鬓角、呆毛、马尾 + 6 个发型
blender/char_parts.py        身体、帽子、眼镜 + 部件注册表（BASE_PARTS / VARIANT_SETS / LABELS / SLOTS）
blender/char_rig.py          骨架与骨骼父子绑定
blender/char_anim.py         语义姿态 → 关键帧烘焙 → NLA 轨道
blender/build_character.py   一键构建：清场 → 建模 → 绑定 → 动作 → 导出 GLB → 写清单 → 存 .blend
blender/verify_character.py  数值体检（穿地、五官是否露出、动作高度、发型在坐/躺时是否穿地……）+ 字符剪影
blender/render_previews.py   预览图与三种总览图
character-viewer.js          运行时助手：换款式、换表情、播动作、点选、高亮、说话、眨眼
verify_glb.mjs               用 App 自带的 three r128 实测 GLB
```

## 设计取舍

- **部件用骨骼父子绑定，不是蒙皮**。点击拾取只按节点名判断；换款式只是换一个挂在头骨下的节点；
  导出后是“骨骼节点 → 子网格”的普通层级。代价是关节处是球头相接，像玩具/手办，没有连续皮肤。
- **纯色材质、无贴图**。文件小、加载快，也方便以后换配色。
- **刘海是发际线函数 + 一次成型的壳**，不是一块块贴上去的零件，所以边缘干净；发尖是曲线上的尖角。
- **马尾扎在两侧、丸子扎在头顶**，长发的后片挂在躯干上。放在脑后或挂在头骨上的话，
  躺下时会插进地面、低头时会穿进后背。
- **默认不戴帽子和眼镜**，其余款式都要在加载后手动隐藏（`character-viewer.js` 会处理）。
