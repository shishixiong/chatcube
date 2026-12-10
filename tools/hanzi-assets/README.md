# 笔顺 / 拼音 数据管线

小星语文老师的两个字典都由脚本生成，**不要手改**生成的 `.ets` 分片。

## 一、字表（数据的边界）

| 文件 | 内容 | 来源 |
|---|---|---|
| `data/xiezi-1-2.json` | 799 字 | 统编版写字表：一上 100 + 一下 200 + 二上 250 + 二下 250 |
| `data/shizi-1.json` | 700 字 | 统编版一年级识字表：一上 300 + 一下 400 |

两者都是「会写」与「会认」的官方口径，与课标一致（一年级认 700、一二年级写 800）。
字表原样保存在 `data/`，是数据的边界定义，改动它等于改变产品覆盖范围。

> 课标全量：一二年级会认 1600、会写 800。当前只做了**写字表全量 + 一年级识字表**。
> 二年级识字表（450 + 450，去重后约 700 新字）尚未纳入——拼音字典要扩到二年级时，
> 往 `data/shizi-1.json` 追加即可，脚本无需改。

## 二、生成脚本

### 笔顺

```bash
node tools/hanzi-assets/build-stroke-order.mjs
```

- **轮廓**：`hanzi-writer-data@2.0.1` 的 `<字>.json` → `strokes[]`（SVG path，1024×1024 Y-up）
- **笔画序**：`cnchar-order` 的 `dict.orders`（字母编码，如 `大` = `jsl`）
- **笔画名**：`cnchar-order` 的 `dict.strokeTable`（字母 → 28 个规范名）
- **产物**：`entry/src/main/ets/config/strokeorder/Shard0..11.ets` + `Shards.ets`
  （按 `codePoint % 12` 分桶，单片 93–145KB）

依赖路径默认指向 `/tmp`，可用环境变量覆盖：

```bash
HWD_DIR=/path/to/hanzi-writer-data node tools/hanzi-assets/build-stroke-order.mjs
CNCHAR_MAIN=/path/cnchar.min.js CNCHAR_ORDER=/path/cnchar.order.min.js node ...
```

### 拼音

```bash
node tools/hanzi-assets/build-pinyin.mjs
```

- **读音**：`pinyin-pro@3.29.5` 的 `pinyin(c, {multiple:true, toneType:'symbol'})`
- **产物**：`entry/src/main/ets/config/pinyin/Shard0..7.ets` + `Shards.ets`（按 `codePoint % 8`）

## 三、笔画名消歧（最容易错的地方）

cnchar 用 26 个字母编码笔画，其中 **5 个是多义字母**，取第一项会错：

| 字母 | 候选 | 判据（medians 包围盒 h/w 比） | 实例 |
|---|---|---|---|
| `d` | 点2 / 点 | 一律归一成「点」 | `火` dssl = 点撇撇捺 |
| `e` | 横撇 / 横钩 | `ratio < 0.5` → 横钩 | `写` 0.28→横钩, `又` 1.18→横撇 |
| `y` | 斜钩 / 卧钩 | `ratio < 1.0` → 卧钩 | `心` 0.61→卧钩, `我` 1.98→斜钩 |
| `v` | 横折折 / 横折弯 | 本批全部横折弯 | `朵` `没` `船` `段` |
| `w` | 横折折折钩 / 横撇弯钩 | 本批全部横撇弯钩 | `阳` `队` `都` `哪` |
| `x` | 竖折撇 / 竖折折 | 本批全部竖折折 | `转` `传` |

`v`/`w`/`x` 目前是「本批样本只有一种解」的实测结论。**若把字表扩到二年级以上，
需要重新验证这三条**——更高年级会出现另一解的字。

## 四、验证

```bash
# 数据自检（不依赖鸿蒙环境）
node -e "..."   # 或直接跑单测
```

单元测试（DevEco 里运行）：

- `StrokeOrderExpansion.test.ets` —— 799 字规模、笔画名白名单、卧钩/斜钩/横钩/横撇 四个歧义点、
  结构一致性（笔画数 1–40、path 非空、字典外返回 null）
- `PinyinDataExpansion.test.ets` —— 700 字规模、一年级高频字收录、多音字读全、主读音、
  读音格式（含轻声）

两者都已在 `List.test.ets` 注册。

## 五、已知坑

1. **不要改 `STROKE_BUCKETS` 而不改脚本**。`StrokeOrderData` 的 `bucketMaps` 用数组下标存桶，
   下标必须等于桶号。已加 `assertShardsAligned()` 在首次查询时自检并打 error 日志。
2. **生成脚本的 `reorderPrimary` 曾返回原数组引用**，调用方 `uniq.length = 0` 会把返回值一起清空，
   导致 178 个多音字 `readings` 变空数组。现在返回新数组，并加了空数组兜底。
3. **`Legacy.ets` 是人手维护的**（地图省名 78 字 + 拉丁字母 52 条），从旧 `StrokeOrderData.ets`
   搬运而来，不经生成脚本。若日后再从旧文件搬运，注意条目间逗号——曾出现 `]],,` 双逗号
   导致 1089 个编译错误。
