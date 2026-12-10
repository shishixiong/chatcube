// HandwritingCard / HanziCard / MapWriteBody 的本地笔顺数据
//
// 数据来源与组织：
//   1. 统编版小学语文一二年级写字表 799 字 —— tools/hanzi-assets/build-stroke-order.mjs
//      从 hanzi-writer-data 2.0.1 抽 SVG 轮廓，笔画名取 cnchar-order 的权威数据。
//      按 codePoint % 12 分桶成 12 个分片（config/strokeorder/Shard*.ets），
//      单片 93–145KB，避免单文件过大拖慢 ArkTS 编译。
//   2. 地图省名用字 78 字 + 拉丁字母 52 条 —— 人手维护，在 strokeorder/Legacy.ets。
//
// API 全部保持同步：调用方（HanziCardValidation 的工具 schema、HanziCard、
// HandwritingCard、MapWriteBody）都是同步取数据，改成 rawfile 异步会牵动整条调用链。
// 分片是静态 import，首次访问某桶时才构建该桶的 Map，其余桶不付构建成本。

import { HandwritingStroke } from './strokeorder/Types'
import { STROKE_SHARDS, STROKE_BUCKETS, STROKE_ENTRIES_MANUAL } from './strokeorder/Shards'

export { HandwritingStroke }

/**
 * 每个桶的 Map 惰性构建。
 * 数组长度 = STROKE_BUCKETS，null 表示尚未构建。
 */
const bucketMaps: (Map<string, HandwritingStroke[]> | null)[] = []
for (let i = 0; i < STROKE_BUCKETS; i++) {
  bucketMaps.push(null)
}
let manualMap: Map<string, HandwritingStroke[]> | null = null

function bucketIndexOf(character: string): number {
  return character.charCodeAt(0) % STROKE_BUCKETS
}

/**
 * 分片数组下标必须严格等于桶号（0..STROKE_BUCKETS-1）。
 * 若有人改了 BUCKETS 却忘了同步生成脚本，这里会在首次查询时立刻发现，
 * 而不是让孩子查字时静默返回「没有笔顺」。
 */
function assertShardsAligned(): void {
  if (STROKE_SHARDS.length !== STROKE_BUCKETS) {
    console.error('StrokeOrderData', `分片数 ${STROKE_SHARDS.length} 与 STROKE_BUCKETS ${STROKE_BUCKETS} 不一致，` +
      '请重跑 tools/hanzi-assets/build-stroke-order.mjs')
    return
  }
  for (let i = 0; i < STROKE_SHARDS.length; i++) {
    const entries = STROKE_SHARDS[i]
    for (let j = 0; j < entries.length; j++) {
      const ch = entries[j][0]
      if (ch.length === 1 && bucketIndexOf(ch) !== i) {
        console.error('StrokeOrderData', `「${ch}」应在分片 ${bucketIndexOf(ch)}，实际在 ${i}，` +
          '分片顺序错位，请重跑生成脚本')
        return
      }
    }
  }
}

let shardsChecked: boolean = false

function getBucketMap(index: number): Map<string, HandwritingStroke[]> {
  if (!shardsChecked) {
    shardsChecked = true
    assertShardsAligned()
  }
  const existing = bucketMaps[index]
  if (existing !== null && existing !== undefined) {
    return existing
  }
  const built = new Map<string, HandwritingStroke[]>(STROKE_SHARDS[index])
  bucketMaps[index] = built
  return built
}

function getManualMap(): Map<string, HandwritingStroke[]> {
  if (manualMap === null) {
    manualMap = new Map<string, HandwritingStroke[]>(STROKE_ENTRIES_MANUAL)
  }
  return manualMap
}

function isCJKChar(value: string): boolean {
  if (value.length !== 1) {
    return false
  }
  const code = value.charCodeAt(0)
  return code >= 0x4E00 && code <= 0x9FFF
}

function isLatinLetter(value: string): boolean {
  if (value.length !== 1) {
    return false
  }
  const code = value.charCodeAt(0)
  return (code >= 0x41 && code <= 0x5A) || (code >= 0x61 && code <= 0x7A)
}

function lookup(character: string): HandwritingStroke[] | null {
  if (character.length !== 1) {
    return null
  }
  const fromShard = getBucketMap(bucketIndexOf(character)).get(character)
  if (fromShard !== undefined) {
    return fromShard
  }
  const fromManual = getManualMap().get(character)
  if (fromManual !== undefined) {
    return fromManual
  }
  return null
}

/** 取某字的逐笔数据；不在字典内返回 null */
export function getStrokeOrder(character: string): HandwritingStroke[] | null {
  return lookup(character)
}

/** 是否有逐笔数据（含地图省名用字与拉丁字母） */
export function hasStrokeOrder(character: string): boolean {
  return lookup(character) !== null
}

/**
 * 是否是可讲汉字的字（CJK 且有笔顺数据）。
 * hanzi_card 要讲的是「认字」而不是字母，故单列一个判据。
 */
export function isHanziWithStrokeOrder(character: string): boolean {
  return isCJKChar(character) && lookup(character) !== null
}

// 汉字的字表（过滤掉拉丁字母描红条目），供 hanzi_card 工具 schema 描述与
// HanziCardValidation 提示 AI 可选字范围。首次调用构建一次并缓存。
let strokeOrderHanziChars: string[] | null = null

export function getStrokeOrderChars(): string[] {
  if (strokeOrderHanziChars === null) {
    const chars: string[] = []
    for (let i = 0; i < STROKE_SHARDS.length; i++) {
      const entries = STROKE_SHARDS[i]
      for (let j = 0; j < entries.length; j++) {
        const ch = entries[j][0]
        if (isCJKChar(ch)) {
          chars.push(ch)
        }
      }
    }
    for (let i = 0; i < STROKE_ENTRIES_MANUAL.length; i++) {
      const ch = STROKE_ENTRIES_MANUAL[i][0]
      if (isCJKChar(ch)) {
        chars.push(ch)
      }
    }
    strokeOrderHanziChars = chars
  }
  return strokeOrderHanziChars
}

/** 空格分隔的全量汉字字表（塞进工具 schema 的 enum 描述） */
export function getStrokeOrderCharsJoined(): string {
  return getStrokeOrderChars().join(' ') as string
}

/**
 * 只包含一二年级写字表（不含地图省名用字）的汉字字表。
 * 语文教学应当优先从这里挑字——省名用字（冀/皖/赣…）对低年级认字毫无价值。
 */
let xieziChars: string[] | null = null

export function getXieziChars(): string[] {
  if (xieziChars === null) {
    const chars: string[] = []
    for (let i = 0; i < STROKE_SHARDS.length; i++) {
      const entries = STROKE_SHARDS[i]
      for (let j = 0; j < entries.length; j++) {
        const ch = entries[j][0]
        if (isCJKChar(ch)) {
          chars.push(ch)
        }
      }
    }
    xieziChars = chars
  }
  return xieziChars
}

/** 空格分隔的写字表字表，供 hanzi_card 的 character 参数描述使用 */
export function getXieziCharsJoined(): string {
  return getXieziChars().join(' ') as string
}

/** 统计信息，供测试与自查 */
export interface StrokeOrderStats {
  xieziCount: number
  manualHanziCount: number
  hanziTotal: number
  latinCount: number
}

export function getStrokeOrderStats(): StrokeOrderStats {
  const xiezi = getXieziChars()
  let manualHanzi = 0
  let latin = 0
  for (let i = 0; i < STROKE_ENTRIES_MANUAL.length; i++) {
    const ch = STROKE_ENTRIES_MANUAL[i][0]
    if (isCJKChar(ch)) {
      manualHanzi++
    } else if (isLatinLetter(ch)) {
      latin++
    }
  }
  return {
    xieziCount: xiezi.length,
    manualHanziCount: manualHanzi,
    hanziTotal: xiezi.length + manualHanzi,
    latinCount: latin
  }
}
