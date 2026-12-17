/**
 * BubbleShooterProgress - 泡泡龙逐关进度（纯函数，可单测）
 *
 * 记录每个 level id 的通关次数；一个难度下的 3 个关卡都至少通关一次，
 * 这个难度就算完成。自动开始难度 = 第一个还没完成的难度（全完成则停在 20）。
 * 存储由 services/BubbleShooterProgressService 负责。
 */

import {
  BUBBLE_SHOOTER_LEVELS,
  BUBBLE_SHOOTER_MAX_DIFFICULTY,
  BubbleLevelSpec,
  levelsOfBubbleDifficulty
} from './BubbleShooterLevels'

export interface BubbleShooterProgressData {
  version: number
  clears: Record<string, number>
}

export function createEmptyBubbleProgress(): BubbleShooterProgressData {
  return { version: 1, clears: {} }
}

/** 解析持久化 JSON；坏数据/缺字段一律回退空进度，不让坏存档卡死游戏 */
export function parseBubbleProgress(raw: string): BubbleShooterProgressData {
  const empty: BubbleShooterProgressData = createEmptyBubbleProgress()
  if (raw === undefined || raw === null || raw.trim() === '') {
    return empty
  }
  try {
    const parsed = JSON.parse(raw) as BubbleShooterProgressData
    if (parsed === null || parsed === undefined) {
      return empty
    }
    const result: BubbleShooterProgressData = createEmptyBubbleProgress()
    const clears: Record<string, number> | undefined = parsed.clears
    if (clears === undefined || clears === null) {
      return result
    }
    const keys: string[] = Object.keys(clears)
    for (let i = 0; i < keys.length; i++) {
      const value: number = clears[keys[i]] as number
      if (typeof value === 'number' && value > 0) {
        result.clears[keys[i]] = Math.floor(value)
      }
    }
    return result
  } catch (_error) {
    return empty
  }
}

export function serializeBubbleProgress(data: BubbleShooterProgressData): string {
  return JSON.stringify(data)
}

export function bubbleLevelClearCount(data: BubbleShooterProgressData, levelId: string): number {
  const value: number = data.clears[levelId] as number
  return typeof value === 'number' && value > 0 ? Math.floor(value) : 0
}

export function incrementBubbleLevelClear(data: BubbleShooterProgressData, levelId: string): void {
  const current: number = bubbleLevelClearCount(data, levelId)
  data.clears[levelId] = current + 1
}

/** 这一难度的 3 个关卡是否都至少通关过一次 */
export function isBubbleDifficultyComplete(data: BubbleShooterProgressData, difficulty: number): boolean {
  const levels: BubbleLevelSpec[] = levelsOfBubbleDifficulty(difficulty)
  if (levels.length === 0) {
    return false
  }
  for (let i = 0; i < levels.length; i++) {
    if (bubbleLevelClearCount(data, levels[i].id) <= 0) {
      return false
    }
  }
  return true
}

/** 自动开始的难度：第一个还没完成的难度；全完成则停在最大难度 */
export function firstIncompleteBubbleDifficulty(data: BubbleShooterProgressData): number {
  for (let difficulty = 1; difficulty <= BUBBLE_SHOOTER_MAX_DIFFICULTY; difficulty++) {
    if (!isBubbleDifficultyComplete(data, difficulty)) {
      return difficulty
    }
  }
  return BUBBLE_SHOOTER_MAX_DIFFICULTY
}

/** 这一难度下第一个还没通关的关卡 index；全通关返回 0（允许重玩） */
export function firstUnclearedBubbleLevelIndex(data: BubbleShooterProgressData, difficulty: number): number {
  const levels: BubbleLevelSpec[] = levelsOfBubbleDifficulty(difficulty)
  for (let i = 0; i < levels.length; i++) {
    if (bubbleLevelClearCount(data, levels[i].id) <= 0) {
      return i
    }
  }
  return 0
}

/** 已完成的难度数量（结果/调试用） */
export function completedBubbleDifficultyCount(data: BubbleShooterProgressData): number {
  let count: number = 0
  for (let difficulty = 1; difficulty <= BUBBLE_SHOOTER_MAX_DIFFICULTY; difficulty++) {
    if (isBubbleDifficultyComplete(data, difficulty)) {
      count++
    }
  }
  return count
}

/** 所有关卡里至少通关过一次的关卡数量 */
export function clearedBubbleLevelCount(data: BubbleShooterProgressData): number {
  let count: number = 0
  for (let i = 0; i < BUBBLE_SHOOTER_LEVELS.length; i++) {
    if (bubbleLevelClearCount(data, BUBBLE_SHOOTER_LEVELS[i].id) > 0) {
      count++
    }
  }
  return count
}
