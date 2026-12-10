// 拼音字典分片索引 — 由 tools/hanzi-assets/build-pinyin.mjs 生成，请勿手改
// 统编版一年级识字表 700 字，8 个分片
import { PinyinEntry } from './Types'
import { PINYIN_ENTRIES_0 } from './Shard0'
import { PINYIN_ENTRIES_1 } from './Shard1'
import { PINYIN_ENTRIES_2 } from './Shard2'
import { PINYIN_ENTRIES_3 } from './Shard3'
import { PINYIN_ENTRIES_4 } from './Shard4'
import { PINYIN_ENTRIES_5 } from './Shard5'
import { PINYIN_ENTRIES_6 } from './Shard6'
import { PINYIN_ENTRIES_7 } from './Shard7'

export const PINYIN_BUCKETS: number = 8

export const PINYIN_SHARDS: PinyinEntry[][] = [
  PINYIN_ENTRIES_0,
  PINYIN_ENTRIES_1,
  PINYIN_ENTRIES_2,
  PINYIN_ENTRIES_3,
  PINYIN_ENTRIES_4,
  PINYIN_ENTRIES_5,
  PINYIN_ENTRIES_6,
  PINYIN_ENTRIES_7,
]
