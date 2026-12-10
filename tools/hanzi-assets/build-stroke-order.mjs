#!/usr/bin/env node
/**
 * build-stroke-order.mjs — 从 hanzi-writer-data 生成 ArkTS 笔顺分片
 *
 * 数据源:
 *   - /tmp/hwd/package/<字>.json  (hanzi-writer-data 2.0.1, SVG 路径, 1024×1024 Y-up)
 *   - tools/hanzi-assets/data/xiezi-1-2.json  (统编版一二年级写字表 799 字)
 *   - cnchar-order 的 orders/strokeTable (权威笔画名)
 *
 * 产物: entry/src/main/ets/config/strokeorder/*.ets + index 聚合
 *
 * 为什么拆片: 799 字约 1.3MB, 单文件会让 ArkTS 编译变慢且 IDE 卡顿。
 * 按拼音首字母分片后单片最大约 200KB, 且保持同步 API 不变。
 *
 * 用法: node tools/hanzi-assets/build-stroke-order.mjs
 */

import fs from 'fs'
import path from 'path'
import { fileURLToPath } from 'url'
import { createRequire } from 'module'

const __dirname = path.dirname(fileURLToPath(import.meta.url))
const ROOT = path.resolve(__dirname, '../..')

const HWD_DIR = process.env.HWD_DIR || '/tmp/hwd/package'
const CNCHAR_MAIN = process.env.CNCHAR_MAIN || '/tmp/py/cc/package/cnchar.min.js'
const CNCHAR_ORDER = process.env.CNCHAR_ORDER || '/tmp/py/package/cnchar.order.min.js'
const OUT_DIR = path.join(ROOT, 'entry/src/main/ets/config/strokeorder')

const require = createRequire(import.meta.url)

// ── 笔画字母 → 规范笔画名 ──────────────────────────────────────────────
// cnchar 的 strokeTable 用 26 个字母编码笔画，其中 5 个是多义字母：
//   d: "点2"（㇀ 提的变体）→ 语义上就是「点」，统一显示为「点」
//   e: 横撇 | 横钩
//   y: 斜钩 | 卧钩
//   v: 横折折 | 横折弯
//   w: 横折折折钩 | 横撇弯钩
//   x: 竖折撇 | 竖折折
// 取第一项会错（「心」第二笔实为卧钩，「写」第二笔实为横钩）。
// 用 medians 的包围盒长宽比消歧，实测区分度很高，见 resolveAmbiguous()。

function loadCncharDict() {
  const cnchar = require(CNCHAR_MAIN)
  const order = require(CNCHAR_ORDER)
  cnchar.use(order)
  const dict = cnchar.order.dict
  const table = {}
  for (const k of Object.keys(dict.strokeTable)) {
    table[k] = normalizeNames(dict.strokeTable[k].name)
  }
  return { orders: dict.orders, table }
}

/** 把 cnchar 的 name 拆成候选数组，并把「点2」归一成「点」 */
function normalizeNames(raw) {
  return String(raw).split('|').map(n => (n === '点2' ? '点' : n))
}

/** medians 包围盒长宽比，用于消歧 */
function aspect(median) {
  if (!median || median.length === 0) {
    return { w: 0, h: 0, ratio: 1 }
  }
  const xs = median.map(p => p[0])
  const ys = median.map(p => p[1])
  const w = Math.max(...xs) - Math.min(...xs)
  const h = Math.max(...ys) - Math.min(...ys)
  const ratio = w > 0 ? h / w : 99
  return { w, h, ratio }
}

/**
 * 多义字母消歧，返回确定的笔画名。
 *
 * 实测判据（799 字样本）：
 *   e 横撇 vs 横钩 —— 横钩扁而宽（写 127/459=0.28、学 128/576=0.22），
 *                    横撇高（又 594/503=1.18、冬 450/549=0.82）→ ratio < 0.5 取横钩
 *   y 斜钩 vs 卧钩 —— 卧钩宽扁（心 290/478=0.61），斜钩高瘦（我 795/402=1.98）
 *                    → ratio < 1.0 取卧钩
 *   v 横折折 vs 横折弯 —— 本批 8 次全是横折弯（朵/没/船/段…）→ 固定横折弯
 *   w 横折折折钩 vs 横撇弯钩 —— 本批 17 次全是横撇弯钩（阳/队/都/哪…）→ 固定横撇弯钩
 *   x 竖折撇 vs 竖折折 —— 本批 2 次全是竖折折（转/传）→ 固定竖折折
 */
function resolveAmbiguous(letter, variants, median) {
  if (variants.length === 1) {
    return variants[0]
  }
  const { ratio, w, h } = aspect(median)
  if (letter === 'e') {
    return ratio < 0.5 ? '横钩' : '横撇'
  }
  if (letter === 'y') {
    return ratio < 1.0 ? '卧钩' : '斜钩'
  }
  if (letter === 'v') {
    return variants.includes('横折弯') ? '横折弯' : variants[0]
  }
  if (letter === 'w') {
    return variants.includes('横撇弯钩') ? '横撇弯钩' : variants[0]
  }
  if (letter === 'x') {
    return variants.includes('竖折折') ? '竖折折' : variants[0]
  }
  // 兜底：取较宽的那个（横类笔画通常更宽）
  return w >= h ? variants[0] : variants[variants.length - 1]
}

// ── 主流程 ────────────────────────────────────────────────────────────

function main() {
  const cn = loadCncharDict()

  const charsFile = path.join(__dirname, 'data/xiezi-1-2.json')
  const chars = JSON.parse(fs.readFileSync(charsFile, 'utf8'))
  console.log(`写字表字数: ${chars.length}`)

  const entries = []
  const problems = []

  for (const ch of chars) {
    const code = cn.orders[ch]
    if (!code) {
      problems.push(`${ch}: cnchar 无笔画顺序`)
      continue
    }
    const hwFile = path.join(HWD_DIR, `${ch}.json`)
    if (!fs.existsSync(hwFile)) {
      problems.push(`${ch}: hanzi-writer 无路径数据`)
      continue
    }
    const hw = JSON.parse(fs.readFileSync(hwFile, 'utf8'))
    const paths = hw.strokes || []
    if (paths.length !== code.length) {
      problems.push(`${ch}: 路径 ${paths.length} 条 ≠ 笔画 ${code.length} 笔`)
      continue
    }

    const strokes = []
    for (let i = 0; i < code.length; i++) {
      const letter = code[i]
      const variants = cn.table[letter]
      if (!variants) {
        problems.push(`${ch}: 未知笔画字母 ${letter}`)
        break
      }
      const label = resolveAmbiguous(letter, variants, hw.medians ? hw.medians[i] : null)
      strokes.push({ path: paths[i], label })
    }
    if (strokes.length !== code.length) {
      continue
    }
    if (strokes.length > 40) {
      problems.push(`${ch}: 笔画数 ${strokes.length} 异常`)
      continue
    }
    entries.push({ ch, strokes })
  }

  console.log(`成功: ${entries.length} / ${chars.length}`)
  if (problems.length > 0) {
    console.log(`问题 ${problems.length} 条:`)
    problems.slice(0, 20).forEach(p => console.log('  ' + p))
  }

  writeShards(entries)
}

/**
 * 按拼音首字母分片。用 code point % BUCKETS 而非真实拼音，
 * 目的是均匀分桶（拼音首字母分布极不均匀，z/s/j 会爆桶）。
 */
const BUCKETS = 12

function bucketOf(ch) {
  return ch.codePointAt(0) % BUCKETS
}

function writeShards(entries) {
  fs.mkdirSync(OUT_DIR, { recursive: true })

  const buckets = new Map()
  for (const e of entries) {
    const b = bucketOf(e.ch)
    if (!buckets.has(b)) {
      buckets.set(b, [])
    }
    buckets.get(b).push(e)
  }

  const usedBuckets = [...buckets.keys()].sort((a, b) => a - b)
  const indexLines = []

  for (const b of usedBuckets) {
    const list = buckets.get(b)
    const lines = []
    lines.push(`// 笔顺分片 ${b} — 由 tools/hanzi-assets/build-stroke-order.mjs 生成，请勿手改`)
    lines.push(`// 汉字 ${list.length} 个；path 为 hanzi-writer-data SVG 轮廓（1024×1024 Y-up）`)
    lines.push(`import { HandwritingStroke } from './Types'`)
    lines.push('')
    lines.push(`export const STROKE_ENTRIES_${b}: [string, HandwritingStroke[]][] = [`)
    for (const { ch, strokes } of list) {
      lines.push(`  ['${ch}', [`)
      for (const s of strokes) {
        lines.push(`    { path: '${s.path}', label: '${s.label}' },`)
      }
      lines.push('  ]],')
    }
    lines.push(']')
    lines.push('')

    const file = path.join(OUT_DIR, `Shard${b}.ets`)
    fs.writeFileSync(file, lines.join('\n'), 'utf8')
    const size = fs.statSync(file).size
    console.log(`  Shard${b}.ets  ${String(list.length).padStart(3)} 字  ${(size / 1024).toFixed(0)} KB`)
    indexLines.push(`import { STROKE_ENTRIES_${b} } from './Shard${b}'`)
  }

  // index 聚合文件
  const idx = []
  idx.push('// 笔顺数据分片索引 — 由 tools/hanzi-assets/build-stroke-order.mjs 生成，请勿手改')
  idx.push(`// 共 ${entries.length} 个汉字，${usedBuckets.length} 个分片`)
  idx.push(`import { HandwritingStroke } from './Types'`)
  for (const l of indexLines) {
    idx.push(l)
  }
  idx.push('')
  idx.push('export const STROKE_SHARDS: [string, HandwritingStroke[]][][] = [')
  for (const b of usedBuckets) {
    idx.push(`  STROKE_ENTRIES_${b},`)
  }
  idx.push(']')
  idx.push('')

  fs.writeFileSync(path.join(OUT_DIR, 'Shards.ets'), idx.join('\n'), 'utf8')
  console.log(`\n总计 ${entries.length} 字，${usedBuckets.length} 分片 → ${OUT_DIR}`)
}

main()
