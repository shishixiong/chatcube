/**
 * SceneWordPicker - 3D 场景（农场 / 暖阳农场等）开场单词的纯逻辑选择器
 *
 * 背景：卡片过去固定打开 words[0]，孩子每次看到同一个词。这里按学习台账的
 * 掌握度分层（未出现 / 到期复习 → 薄弱 → 中等 → 已掌握），只在最小层内随机，
 * 并尽量避开上一次打开的单词；AI 明确只给 1 个词时保持老师的意图不变。
 *
 * 纯函数层：不读数据库 / preferences / ArkUI；台账行与随机值由调用方传入，便于单测。
 * 设计见 docs/superpowers/specs/2026-11-21-scene-first-word-selection-design.md。
 */

import { LearningItem } from '../models/LearningLedgerModels'

/** 场景 id → 台账 key（apple_tree → apple tree） */
export function familiarityKey(id: string): string {
  return id.replace(/_/g, ' ').trim().toLowerCase()
}

/** 台账行按 display 小写建索引；重复 key 保留首条 */
export function buildFamiliarityMap(items: LearningItem[]): Map<string, LearningItem> {
  const map = new Map<string, LearningItem>()
  for (let i = 0; i < items.length; i++) {
    const key: string = items[i].display.trim().toLowerCase()
    if (key !== '' && !map.has(key)) {
      map.set(key, items[i])
    }
  }
  return map
}

/**
 * 候选池：
 * - words >= 2 → 只用这些词
 * - words == 1 → 保留该词
 * - words 为空 + focus 是具体分区 → 空（保留分区镜头行为，不覆盖老师意图）
 * - words 为空 + 默认 focus → 整个场景词表
 */
export function resolveSceneOpeningCandidates(words: string[], sceneIds: string[],
  focusRaw: string, focusIsOverview: boolean): string[] {
  if (words.length >= 2) {
    return words
  }
  if (words.length === 1) {
    return [words[0]]
  }
  if (focusRaw.trim() !== '' && !focusIsOverview) {
    return []
  }
  return sceneIds
}

/** 熟悉度分层：0 最该先学，3 已掌握 */
function tierOf(item: LearningItem | undefined, nowMs: number): number {
  if (item === undefined) {
    return 0
  }
  if (item.nextReviewAt > 0 && item.nextReviewAt <= nowMs) {
    return 0
  }
  if (item.mastery <= 1) {
    return 1
  }
  if (item.mastery <= 3) {
    return 2
  }
  return 3
}

/**
 * 在最小熟悉度层里均匀随机；候选 >1 时避开 lastPicked。
 * randomValue ∈ [0,1)，调用方传 Math.random()；测试可传固定值。
 */
export function pickSceneWord(candidates: string[], familiarity: Map<string, LearningItem>,
  lastPicked: string, randomValue: number, nowMs: number): string {
  const deduped: string[] = []
  for (let i = 0; i < candidates.length; i++) {
    if (candidates[i] !== '' && deduped.indexOf(candidates[i]) < 0) {
      deduped.push(candidates[i])
    }
  }
  if (deduped.length === 0) {
    return ''
  }
  let minTier: number = 4
  for (let i = 0; i < deduped.length; i++) {
    const tier: number = tierOf(familiarity.get(familiarityKey(deduped[i])), nowMs)
    if (tier < minTier) {
      minTier = tier
    }
  }
  let pool: string[] = []
  for (let i = 0; i < deduped.length; i++) {
    if (tierOf(familiarity.get(familiarityKey(deduped[i])), nowMs) === minTier) {
      pool.push(deduped[i])
    }
  }
  if (pool.length > 1 && lastPicked !== '') {
    const withoutLast: string[] = []
    for (let i = 0; i < pool.length; i++) {
      if (pool[i] !== lastPicked) {
        withoutLast.push(pool[i])
      }
    }
    if (withoutLast.length > 0) {
      pool = withoutLast
    }
  }
  let value: number = randomValue
  if (value < 0) {
    value = 0
  }
  if (value >= 1) {
    value = 0.999999
  }
  return pool[Math.floor(value * pool.length)]
}
