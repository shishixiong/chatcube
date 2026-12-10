// 笔顺数据分片索引 — 由 tools/hanzi-assets/build-stroke-order.mjs 生成，请勿手改
// 统编版一二年级写字表 799 个汉字，分散在 12 个分片（按 codePoint % 12 分桶）
// Legacy 分片是人手维护的地图省名用字与拉丁字母，不参与分桶。
import { HandwritingStroke } from './Types'
import { STROKE_ENTRIES_0 } from './Shard0'
import { STROKE_ENTRIES_1 } from './Shard1'
import { STROKE_ENTRIES_2 } from './Shard2'
import { STROKE_ENTRIES_3 } from './Shard3'
import { STROKE_ENTRIES_4 } from './Shard4'
import { STROKE_ENTRIES_5 } from './Shard5'
import { STROKE_ENTRIES_6 } from './Shard6'
import { STROKE_ENTRIES_7 } from './Shard7'
import { STROKE_ENTRIES_8 } from './Shard8'
import { STROKE_ENTRIES_9 } from './Shard9'
import { STROKE_ENTRIES_10 } from './Shard10'
import { STROKE_ENTRIES_11 } from './Shard11'
import { STROKE_ENTRIES_LEGACY } from './Legacy'

/** 分桶数，必须与 build-stroke-order.mjs 的 BUCKETS 一致 */
export const STROKE_BUCKETS: number = 12

/** 统编版写字表分片，下标 = codePoint % STROKE_BUCKETS */
export const STROKE_SHARDS: [string, HandwritingStroke[]][][] = [
  STROKE_ENTRIES_0,
  STROKE_ENTRIES_1,
  STROKE_ENTRIES_2,
  STROKE_ENTRIES_3,
  STROKE_ENTRIES_4,
  STROKE_ENTRIES_5,
  STROKE_ENTRIES_6,
  STROKE_ENTRIES_7,
  STROKE_ENTRIES_8,
  STROKE_ENTRIES_9,
  STROKE_ENTRIES_10,
  STROKE_ENTRIES_11,
]

/** 地图省名用字 + 拉丁字母（不在写字表内，但地图拼图与字母练字需要） */
export const STROKE_ENTRIES_MANUAL: [string, HandwritingStroke[]][] = STROKE_ENTRIES_LEGACY
