/**
 * RobotCoderProgress - 机器人编程逐关进度（纯函数，可单测）
 *
 * 记录每个 level id 的历史最佳星数（1..3）；存储由
 * services/RobotCoderProgressService 负责。
 */

import {
  RobotCoderLevel
} from './RobotCoderEngine'
import {
  levelsOfRobotDifficulty
} from './RobotCoderLevels'

export interface RobotCoderProgressData {
  version: number
  bestStars: Record<string, number>
}

export function createEmptyRobotCoderProgress(): RobotCoderProgressData {
  const empty: Record<string, number> = {}
  const data: RobotCoderProgressData = { version: 1, bestStars: empty }
  return data
}

function clampStarValue(value: number): number {
  const floored: number = Math.floor(value)
  if (floored < 0) {
    return 0
  }
  if (floored > 3) {
    return 3
  }
  return floored
}

/** 解析持久化 JSON；坏数据/缺字段一律回退空进度，不让坏存档卡死游戏。 */
export function parseRobotCoderProgress(raw: string): RobotCoderProgressData {
  const empty: RobotCoderProgressData = createEmptyRobotCoderProgress()
  if (raw === undefined || raw === null || raw.trim() === '') {
    return empty
  }
  try {
    const parsed: RobotCoderProgressData = JSON.parse(raw) as RobotCoderProgressData
    if (parsed === null || parsed === undefined) {
      return empty
    }
    const result: RobotCoderProgressData = createEmptyRobotCoderProgress()
    const stars: Record<string, number> | undefined = parsed.bestStars
    if (stars === undefined || stars === null) {
      return result
    }
    const keys: string[] = Object.keys(stars)
    for (let i = 0; i < keys.length; i++) {
      const value: Object = stars[keys[i]] as Object
      if (typeof value === 'number') {
        const clamped: number = clampStarValue(value as number)
        if (clamped > 0) {
          result.bestStars[keys[i]] = clamped
        }
      }
    }
    return result
  } catch (_error) {
    return empty
  }
}

export function serializeRobotCoderProgress(data: RobotCoderProgressData): string {
  return JSON.stringify(data)
}

export function robotLevelBestStars(data: RobotCoderProgressData, levelId: string): number {
  const value: Object = data.bestStars[levelId] as Object
  if (typeof value !== 'number') {
    return 0
  }
  return clampStarValue(value as number)
}

/** 取 max(旧值, clamp(floor(stars), 0, 3))；原地修改 data。 */
export function recordRobotLevelStars(
  data: RobotCoderProgressData,
  levelId: string,
  stars: number
): void {
  const next: number = clampStarValue(stars)
  const current: number = robotLevelBestStars(data, levelId)
  if (next > current) {
    data.bestStars[levelId] = next
  }
}

/** 档内第一个未通关关卡 id；8 关全通关则返回该档第 1 关 id；非法难度返回 ''。 */
export function firstUnclearedRobotLevelId(
  difficulty: number,
  data: RobotCoderProgressData
): string {
  const levels: RobotCoderLevel[] = levelsOfRobotDifficulty(difficulty)
  if (levels.length === 0) {
    return ''
  }
  for (let i = 0; i < levels.length; i++) {
    if (robotLevelBestStars(data, levels[i].id) === 0) {
      return levels[i].id
    }
  }
  return levels[0].id
}

export function isRobotDifficultyComplete(
  difficulty: number,
  data: RobotCoderProgressData
): boolean {
  const levels: RobotCoderLevel[] = levelsOfRobotDifficulty(difficulty)
  if (levels.length === 0) {
    return false
  }
  for (let i = 0; i < levels.length; i++) {
    if (robotLevelBestStars(data, levels[i].id) === 0) {
      return false
    }
  }
  return true
}

/**
 * 从 currentIndex（1..8）之后循环找本档第一个不在 clearedInSession 里的关卡 id；
 * 8 个都在 clearedInSession 里则返回 ''。
 */
export function nextRobotLevelIdInTier(
  difficulty: number,
  currentIndex: number,
  clearedInSession: string[]
): string {
  const levels: RobotCoderLevel[] = levelsOfRobotDifficulty(difficulty)
  const count: number = levels.length
  if (count === 0) {
    return ''
  }
  for (let step = 1; step <= count; step++) {
    const rawIndex: number = (currentIndex - 1 + step) % count
    const idx: number = rawIndex < 0 ? rawIndex + count : rawIndex
    const id: string = levels[idx].id
    if (clearedInSession.indexOf(id) < 0) {
      return id
    }
  }
  return ''
}
