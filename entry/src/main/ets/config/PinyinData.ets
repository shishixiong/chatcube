/**
 * 拼音字典（供 pinyin_quiz / hanzi_card / pinyin_card 使用）
 *
 * 字集：统编版一年级识字表 700 字（上册 300 + 下册 400），与课标「一年级认识 700 字」一致。
 * 读音：pinyin-pro 全读音。readings[0] 是主读音（低年级教材优先），
 *       其余为多音字读音——校验时命中任一即通过。
 *
 * 历史变更：2026-11-28 从 111 字扩到 700 字并支持多音字。
 * 之前「长/行/重/了/着」等只能按单一读音处理，一出题就可能判错。
 *
 * 数据由 tools/hanzi-assets/build-pinyin.mjs 生成，分片在 config/pinyin/。
 */

import { PinyinEntry } from './pinyin/Types'
import { PINYIN_SHARDS, PINYIN_BUCKETS } from './pinyin/Shards'

export { PinyinEntry }

/** 每个桶的 Map 惰性构建 */
const bucketMaps: (Map<string, PinyinEntry> | null)[] = []
for (let i = 0; i < PINYIN_BUCKETS; i++) {
  bucketMaps.push(null)
}

function getBucketMap(index: number): Map<string, PinyinEntry> {
  const existing = bucketMaps[index]
  if (existing !== null && existing !== undefined) {
    return existing
  }
  const entries = PINYIN_SHARDS[index]
  const built = new Map<string, PinyinEntry>()
  for (let i = 0; i < entries.length; i++) {
    built.set(entries[i].char, entries[i])
  }
  bucketMaps[index] = built
  return built
}

function findEntry(char: string): PinyinEntry | null {
  if (char.length !== 1) {
    return null
  }
  const entry = getBucketMap(char.charCodeAt(0) % PINYIN_BUCKETS).get(char)
  if (entry === undefined) {
    return null
  }
  return entry
}

/**
 * 查询单字的主读音（readings[0]）。不在字典内返回 null。
 * 出题时「正确拼音」应当用这个，但校验要按 isPinyinOf 判全读音。
 */
export function getPinyin(char: string): string | null {
  const entry = findEntry(char)
  if (entry === null || entry.readings.length === 0) {
    return null
  }
  return entry.readings[0]
}

/**
 * 查询单字的全部读音。不在字典内返回空数组。
 */
export function getPinyinReadings(char: string): string[] {
  const entry = findEntry(char)
  if (entry === null) {
    return []
  }
  return entry.readings
}

/**
 * 该读音是否是这个字的合法读音之一。
 * 多音字校验用：「长」的 cháng 和 zhǎng 都算对。
 */
export function isPinyinOf(char: string, reading: string): boolean {
  const entry = findEntry(char)
  if (entry === null) {
    return false
  }
  const needle = reading.trim()
  for (let i = 0; i < entry.readings.length; i++) {
    if (entry.readings[i] === needle) {
      return true
    }
  }
  return false
}

/** 是否多音字 */
export function isPolyphonic(char: string): boolean {
  const entry = findEntry(char)
  if (entry === null) {
    return false
  }
  return entry.readings.length > 1
}

/**
 * 判断单字是否在拼音字典内。
 */
export function hasPinyin(char: string): boolean {
  return findEntry(char) !== null
}

/**
 * 字典内所有汉字（按分片顺序）。
 */
let pinyinChars: string[] | null = null

export function getPinyinChars(): string[] {
  if (pinyinChars === null) {
    const chars: string[] = []
    for (let i = 0; i < PINYIN_SHARDS.length; i++) {
      const entries = PINYIN_SHARDS[i]
      for (let j = 0; j < entries.length; j++) {
        chars.push(entries[j].char)
      }
    }
    pinyinChars = chars
  }
  return pinyinChars
}

/**
 * 拼接字典内所有汉字为「一 二 三 ...」空格分隔字符串。
 * 用于嵌入 tool schema description，让 AI 只从支持的字表里出题（防字典外字符重试死循环）。
 */
let pinyinCharsJoined: string | null = null

export function getPinyinCharsJoined(): string {
  if (pinyinCharsJoined === null) {
    pinyinCharsJoined = getPinyinChars().join(' ')
  }
  return pinyinCharsJoined
}

/** 统计信息，供测试与自查 */
export interface PinyinDataStats {
  charCount: number
  polyphonicCount: number
  readingTotal: number
}

export function getPinyinDataStats(): PinyinDataStats {
  let polyphonic = 0
  let readingTotal = 0
  for (let i = 0; i < PINYIN_SHARDS.length; i++) {
    const entries = PINYIN_SHARDS[i]
    for (let j = 0; j < entries.length; j++) {
      const n = entries[j].readings.length
      readingTotal += n
      if (n > 1) {
        polyphonic++
      }
    }
  }
  return {
    charCount: getPinyinChars().length,
    polyphonicCount: polyphonic,
    readingTotal: readingTotal
  }
}
