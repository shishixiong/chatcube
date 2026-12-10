#!/usr/bin/env node
/**
 * build-pinyin.mjs — 生成拼音字典 ArkTS 数据
 *
 * 数据源:
 *   - tools/hanzi-assets/data/shizi-1.json  统编版一年级识字表 700 字（会认）
 *   - pinyin-pro 3.29.5  多音字全读音（toneType: symbol）
 *
 * 产物: entry/src/main/ets/config/pinyin/*.ets + index
 *
 * 设计要点:
 *   1. 每个字存「全读音数组」，第一个是该字最常用读音（主读音）。
 *      pinyin_quiz 校验时命中任一读音即通过——「长」既可以是 cháng 也可以是 zhǎng。
 *   2. 按 codePoint % 8 分片，单片约 40–70KB。
 *   3. 同时输出「教学优先读音」：低年级只教教材里出现的那个读音，
 *      由 selectTeachingTone 从全读音里挑，供 hanzi_card / pinyin_card 建议使用。
 *
 * 用法: node tools/hanzi-assets/build-pinyin.mjs
 */

import fs from 'fs'
import path from 'path'
import { fileURLToPath } from 'url'
import { createRequire } from 'module'

const __dirname = path.dirname(fileURLToPath(import.meta.url))
const ROOT = path.resolve(__dirname, '../..')
const OUT_DIR = path.join(ROOT, 'entry/src/main/ets/config/pinyin')

const require = createRequire(import.meta.url)
const PINYIN_PRO = process.env.PINYIN_PRO || '/tmp/py/package/dist/index.js'

const { pinyin } = require(PINYIN_PRO)

/**
 * 少数多音字在一年级教材里固定读某一个音，而 pinyin-pro 的默认顺序不一定对。
 * 只列「教材用法与库默认不一致」的字，其余全部信任 pinyin-pro 的首位。
 */
const PRIMARY_OVERRIDE = {
  // 教材（一年级）中出现的主读音
  '了': 'le',
  '着': 'zhe',
  '地': 'dì',
  '得': 'de',
  '只': 'zhǐ',
  '还': 'hái',
  '种': 'zhǒng',
  '长': 'cháng',
  '数': 'shǔ',
  '觉': 'jué',
  '空': 'kōng',
  '干': 'gān',
  '为': 'wèi',
  '会': 'huì',
  '行': 'xíng',
  '相': 'xiāng',
  '都': 'dōu',
  '要': 'yào',
  '好': 'hǎo',
  '没': 'méi',
  '几': 'jǐ',
  '和': 'hé',
  '乐': 'lè',
  '少': 'shǎo',
  '量': 'liàng',
  '藏': 'cáng',
  '露': 'lù',
  '散': 'sàn',
  '挑': 'tiāo',
  '折': 'zhé',
  '当': 'dāng',
  '答': 'dá',
  '磨': 'mó',
  '弹': 'tán',
  '倒': 'dào',
  '背': 'bèi',
  '重': 'zhòng',
  '教': 'jiāo',
  '漂': 'piāo',
  '划': 'huá',
  '挑': 'tiāo',
  '似': 'sì',
  '转': 'zhuǎn',
  '传': 'chuán',
  '处': 'chù',
  '尽': 'jìn',
  '更': 'gèng',
  '间': 'jiān',
  '奔': 'bēn',
  '撒': 'sā',
  '铺': 'pū',
  '盛': 'shèng',
  '将': 'jiāng',
  '冲': 'chōng',
  '奔': 'bēn',
  '识': 'shí',
  '啊': 'a',
  '哪': 'nǎ',
  '啦': 'la',
  '吧': 'ba',
  '吗': 'ma',
  '呀': 'ya',
  '呢': 'ne',
  '啊': 'a'
}

/** 把主读音调整到数组首位（返回新数组，不改动入参） */
function reorderPrimary(readings, primary) {
  const out = []
  const idx = readings.indexOf(primary)
  if (idx > 0) {
    out.push(primary)
  }
  for (let i = 0; i < readings.length; i++) {
    // idx > 0 时跳过原位，其余按序保留；idx <= 0 时原样保留
    if (idx > 0 && i === idx) {
      continue
    }
    out.push(readings[i])
  }
  return out
}

function main() {
  const chars = JSON.parse(fs.readFileSync(path.join(__dirname, 'data/shizi-1.json'), 'utf8'))
  console.log(`识字表字数: ${chars.length}`)

  const entries = []
  const missing = []
  let multiCount = 0

  for (const ch of chars) {
    let readings = pinyin(ch, { type: 'array', multiple: true, toneType: 'symbol', nonZh: 'removed' })
    if (!readings || readings.length === 0) {
      missing.push(ch)
      continue
    }
    readings = readings.map(r => String(r).trim()).filter(r => r !== '')
    if (readings.length === 0) {
      missing.push(ch)
      continue
    }
    // 去重保序
    const seen = new Set()
    const uniq = []
    for (const r of readings) {
      if (!seen.has(r)) {
        seen.add(r)
        uniq.push(r)
      }
    }
    if (PRIMARY_OVERRIDE[ch] && uniq.includes(PRIMARY_OVERRIDE[ch])) {
      const fixed = reorderPrimary(uniq, PRIMARY_OVERRIDE[ch])
      uniq.length = 0
      for (const r of fixed) {
        uniq.push(r)
      }
    }
    if (uniq.length === 0) {
      missing.push(ch)
      continue
    }
    if (uniq.length > 1) {
      multiCount++
    }
    entries.push({ ch, readings: uniq })
  }

  console.log(`成功 ${entries.length} / ${chars.length}，多音字 ${multiCount}`)
  if (missing.length > 0) {
    console.log(`失败: ${missing.join('')}`)
  }

  writeShards(entries)
}

const BUCKETS = 8

function writeShards(entries) {
  fs.mkdirSync(OUT_DIR, { recursive: true })
  const buckets = new Map()
  for (const e of entries) {
    const b = e.ch.codePointAt(0) % BUCKETS
    if (!buckets.has(b)) {
      buckets.set(b, [])
    }
    buckets.get(b).push(e)
  }

  const used = [...buckets.keys()].sort((a, b) => a - b)
  const idx = []
  idx.push('// 拼音字典分片索引 — 由 tools/hanzi-assets/build-pinyin.mjs 生成，请勿手改')
  idx.push(`// 统编版一年级识字表 ${entries.length} 字，${used.length} 个分片`)
  idx.push(`import { PinyinEntry } from './Types'`)
  for (const b of used) {
    idx.push(`import { PINYIN_ENTRIES_${b} } from './Shard${b}'`)
  }
  idx.push('')
  idx.push('export const PINYIN_BUCKETS: number = ' + BUCKETS)
  idx.push('')
  idx.push('export const PINYIN_SHARDS: PinyinEntry[][] = [')
  for (const b of used) {
    idx.push(`  PINYIN_ENTRIES_${b},`)
  }
  idx.push(']')
  idx.push('')

  for (const b of used) {
    const list = buckets.get(b)
    const lines = []
    lines.push(`// 拼音字典分片 ${b} — 由 tools/hanzi-assets/build-pinyin.mjs 生成，请勿手改`)
    lines.push(`// ${list.length} 字；readings[0] 是主读音（教材优先），其余为多音字读音`)
    lines.push(`import { PinyinEntry } from './Types'`)
    lines.push('')
    lines.push(`export const PINYIN_ENTRIES_${b}: PinyinEntry[] = [`)
    for (const { ch, readings } of list) {
      const arr = readings.map(r => `'${r}'`).join(', ')
      lines.push(`  { char: '${ch}', readings: [${arr}] },`)
    }
    lines.push(']')
    lines.push('')
    const file = path.join(OUT_DIR, `Shard${b}.ets`)
    fs.writeFileSync(file, lines.join('\n'), 'utf8')
    console.log(`  Shard${b}.ets  ${String(list.length).padStart(3)} 字  ${(fs.statSync(file).size / 1024).toFixed(0)} KB`)
  }

  fs.writeFileSync(path.join(OUT_DIR, 'Shards.ets'), idx.join('\n'), 'utf8')
  console.log(`\n总计 ${entries.length} 字 → ${OUT_DIR}`)
}

main()
