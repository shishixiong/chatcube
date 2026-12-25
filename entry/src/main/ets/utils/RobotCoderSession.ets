/**
 * RobotCoderSession - 一次工具调用（session）内的通关汇总（纯函数，可单测）
 *
 * 去重规则：同一 levelId 多次通关只计一次，取本会话最高星；
 * levels_played / levels_cleared 按不同关卡计数。
 */

import { nextRobotLevelIdInTier } from './RobotCoderProgress'

export interface RobotCoderLevelRecord {
  levelId: string
  stars: number
  runs: number
  tokensUsed: number
  optimalTokens: number
}

export interface RobotCoderSessionState {
  difficulty: number
  theme: string
  playedIds: string[]
  cleared: RobotCoderLevelRecord[]
  last: RobotCoderLevelRecord | null
}

export interface RobotCoderResultPayload {
  completed: boolean
  difficulty: number
  theme: string
  levels_played: number
  levels_cleared: number
  stars_total: number
  best_stars: number
  last_level_id: string
  last_level_stars: number
  last_runs: number
  last_tokens_used: number
  last_optimal_tokens: number
  next_level_id: string
  suggest_next_difficulty: number
}

export function createRobotCoderSession(difficulty: number, theme: string): RobotCoderSessionState {
  const playedIds: string[] = []
  const cleared: RobotCoderLevelRecord[] = []
  const state: RobotCoderSessionState = {
    difficulty: difficulty,
    theme: theme,
    playedIds: playedIds,
    cleared: cleared,
    last: null
  }
  return state
}

export function recordRobotLevelStarted(
  state: RobotCoderSessionState,
  levelId: string
): RobotCoderSessionState {
  const playedIds: string[] = []
  for (let i = 0; i < state.playedIds.length; i++) {
    playedIds.push(state.playedIds[i])
  }
  if (playedIds.indexOf(levelId) < 0) {
    playedIds.push(levelId)
  }
  const next: RobotCoderSessionState = {
    difficulty: state.difficulty,
    theme: state.theme,
    playedIds: playedIds,
    cleared: state.cleared,
    last: state.last
  }
  return next
}

export function recordRobotLevelCleared(
  state: RobotCoderSessionState,
  levelId: string,
  stars: number,
  runs: number,
  tokensUsed: number,
  optimalTokens: number
): RobotCoderSessionState {
  const cleared: RobotCoderLevelRecord[] = []
  let mergedStars: number = stars
  for (let i = 0; i < state.cleared.length; i++) {
    const old: RobotCoderLevelRecord = state.cleared[i]
    if (old.levelId === levelId) {
      mergedStars = old.stars > stars ? old.stars : stars
      const updated: RobotCoderLevelRecord = {
        levelId: levelId,
        stars: mergedStars,
        runs: runs,
        tokensUsed: tokensUsed,
        optimalTokens: optimalTokens
      }
      cleared.push(updated)
    } else {
      cleared.push(old)
    }
  }
  const last: RobotCoderLevelRecord = {
    levelId: levelId,
    stars: mergedStars,
    runs: runs,
    tokensUsed: tokensUsed,
    optimalTokens: optimalTokens
  }
  let foundExisting: boolean = false
  for (let i = 0; i < state.cleared.length; i++) {
    if (state.cleared[i].levelId === levelId) {
      foundExisting = true
      break
    }
  }
  if (!foundExisting) {
    cleared.push(last)
  }
  const next: RobotCoderSessionState = {
    difficulty: state.difficulty,
    theme: state.theme,
    playedIds: state.playedIds,
    cleared: cleared,
    last: last
  }
  return next
}

/** 'rc_3_2' → 2；非法 → 0。 */
export function parseRobotLevelIndex(levelId: string): number {
  if (levelId === undefined || levelId === null) {
    return 0
  }
  const parts: string[] = levelId.split('_')
  if (parts.length !== 3) {
    return 0
  }
  const parsed: number = parseInt(parts[2], 10)
  if (isNaN(parsed) || parsed < 1) {
    return 0
  }
  return parsed
}

export function buildRobotCoderPayload(
  state: RobotCoderSessionState,
  allTierComplete: boolean
): RobotCoderResultPayload {
  let starsTotal: number = 0
  let bestStars: number = 0
  const clearedIds: string[] = []
  for (let i = 0; i < state.cleared.length; i++) {
    const rec: RobotCoderLevelRecord = state.cleared[i]
    starsTotal += rec.stars
    if (rec.stars > bestStars) {
      bestStars = rec.stars
    }
    clearedIds.push(rec.levelId)
  }

  let lastLevelId: string = ''
  let lastStars: number = 0
  let lastRuns: number = 0
  let lastTokensUsed: number = 0
  let lastOptimalTokens: number = 0
  let nextLevelId: string = 'rc_' + state.difficulty.toString() + '_1'
  if (state.last !== null) {
    const last: RobotCoderLevelRecord = state.last
    lastLevelId = last.levelId
    lastStars = last.stars
    lastRuns = last.runs
    lastTokensUsed = last.tokensUsed
    lastOptimalTokens = last.optimalTokens
    nextLevelId = nextRobotLevelIdInTier(
      state.difficulty,
      parseRobotLevelIndex(last.levelId),
      clearedIds
    )
  }

  const suggest: number = allTierComplete ? Math.min(4, state.difficulty + 1) : state.difficulty
  const payload: RobotCoderResultPayload = {
    completed: state.cleared.length > 0,
    difficulty: state.difficulty,
    theme: state.theme,
    levels_played: state.playedIds.length,
    levels_cleared: state.cleared.length,
    stars_total: starsTotal,
    best_stars: bestStars,
    last_level_id: lastLevelId,
    last_level_stars: lastStars,
    last_runs: lastRuns,
    last_tokens_used: lastTokensUsed,
    last_optimal_tokens: lastOptimalTokens,
    next_level_id: nextLevelId,
    suggest_next_difficulty: suggest
  }
  return payload
}
