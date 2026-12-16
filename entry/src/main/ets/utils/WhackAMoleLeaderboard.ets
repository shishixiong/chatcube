/**
 * WhackAMoleLeaderboard - 开心打地鼠排行榜（纯函数，可单测）
 *
 * 参考 ~/mygame/dishu/打地鼠.html 的排行榜：按难度分组、每组保留前 5 名、
 * 分数降序；第一名 🥇 第二名 🥈 第三名 🥉，之后显示序号。
 *
 * 与参考页的差异（按项目约束裁剪）：
 * - 参考页用 localStorage + 玩家名切换；这里落 Preferences（JSON 字符串），
 *   名字来自 ChildProfile.childName，没填就是「小勇士」——不让孩子在小游戏里
 *   先填名字才能玩。
 * - 同一局提交可能被调用两次（「玩够了」时 submitOnce 幂等；但中途退出与正常结算
 *   不会重复）。这里用 recordId 去重，规则是「同难度 + 同分数 + 同时间戳秒」，
 *   避免一次成绩占两个名次。
 */

import { clampWamDifficulty } from './WhackAMoleLogic'

export interface WamLeaderboardEntry {
  /** 玩家名（孩子昵称或「小勇士」） */
  name: string
  score: number
  difficulty: number
  maxCombo: number
  /** 日期字符串 YYYY-MM-DD（排行榜展示用） */
  date: string
  /** 写入时间戳 ms（排序 / 去重 / 展示都用它） */
  createdAt: number
}

export const WAM_LEADERBOARD_MAX_PER_DIFFICULTY: number = 5

/**
 * 解析持久化 JSON → 合法条目数组。
 * 任何脏数据（非数组 / 缺字段 / 非法难度 / 负分）都丢弃而不是抛错：
 * 排行榜坏了最多是「暂无记录」，不能影响游戏本身。
 */
export function parseWhackAMoleLeaderboard(raw: string): WamLeaderboardEntry[] {
  const text = raw.trim()
  if (text === '') {
    return []
  }
  let parsed: Object | null = null
  try {
    parsed = JSON.parse(text) as Object
  } catch (_e) {
    return []
  }
  if (parsed === null || !Array.isArray(parsed)) {
    return []
  }
  const list = parsed as Object[]
  const out: WamLeaderboardEntry[] = []
  for (let i = 0; i < list.length; i++) {
    const item = list[i]
    if (item === null || item === undefined || typeof item !== 'object') {
      continue
    }
    const obj = item as Record<string, Object>
    const scoreRaw = obj['score']
    const diffRaw = obj['difficulty']
    if (typeof scoreRaw !== 'number' || typeof diffRaw !== 'number') {
      continue
    }
    const score = Math.floor(scoreRaw as number)
    const difficulty = clampWamDifficulty(diffRaw as number)
    if (score < 0) {
      continue
    }
    const nameRaw = obj['name']
    const name = typeof nameRaw === 'string' && (nameRaw as string).trim() !== ''
      ? (nameRaw as string).trim()
      : '小勇士'
    const comboRaw = obj['maxCombo']
    const maxCombo = typeof comboRaw === 'number' ? Math.max(0, Math.floor(comboRaw as number)) : 0
    const dateRaw = obj['date']
    const date = typeof dateRaw === 'string' ? (dateRaw as string) : ''
    const createdRaw = obj['createdAt']
    const createdAt = typeof createdRaw === 'number' ? Math.floor(createdRaw as number) : 0
    const entry: WamLeaderboardEntry = {
      name: name,
      score: score,
      difficulty: difficulty,
      maxCombo: maxCombo,
      date: date,
      createdAt: createdAt
    }
    out.push(entry)
  }
  return out
}

/** 按难度筛选（只保留该档），返回副本 */
export function filterWhackAMoleLeaderboardByDifficulty(entries: WamLeaderboardEntry[], difficulty: number): WamLeaderboardEntry[] {
  const d = clampWamDifficulty(difficulty)
  const out: WamLeaderboardEntry[] = []
  for (let i = 0; i < entries.length; i++) {
    if (entries[i].difficulty === d) {
      out.push(entries[i])
    }
  }
  return out
}

/** 该难度下给榜单展示/查询用：按分数降序、同分按时间先后 */
export function sortWhackAMoleLeaderboard(entries: WamLeaderboardEntry[]): WamLeaderboardEntry[] {
  const copy: WamLeaderboardEntry[] = entries.slice(0)
  copy.sort((a: WamLeaderboardEntry, b: WamLeaderboardEntry): number => {
    if (b.score !== a.score) {
      return b.score - a.score
    }
    if (a.createdAt !== b.createdAt) {
      return a.createdAt - b.createdAt
    }
    return b.maxCombo - a.maxCombo
  })
  return copy
}

/** 该难度下的前 N 名（默认 5） */
export function topWhackAMoleLeaderboard(entries: WamLeaderboardEntry[], difficulty: number,
  limit: number = WAM_LEADERBOARD_MAX_PER_DIFFICULTY): WamLeaderboardEntry[] {
  const sorted = sortWhackAMoleLeaderboard(filterWhackAMoleLeaderboardByDifficulty(entries, difficulty))
  const n = limit < 1 ? 1 : limit
  return sorted.slice(0, n)
}

/**
 * 写入一条成绩，返回 { entries: 更新后的全量, rank: 本次在该难度的名次（1 起，没进榜返回 -1）, isNewBest: 是否新最高分 }。
 * 规则：仅保留每个难度的前 N 名；同难度同分数同秒的记录去重（幂等）。
 * 0 分不入榜（没得分不占名次，避免空榜被刷满）。
 */
export function recordWhackAMoleScore(entries: WamLeaderboardEntry[], entry: WamLeaderboardEntry,
  limit: number = WAM_LEADERBOARD_MAX_PER_DIFFICULTY): RecordResult {
  const clean: WamLeaderboardEntry = {
    name: entry.name.trim() !== '' ? entry.name.trim() : '小勇士',
    score: Math.max(0, Math.floor(entry.score)),
    difficulty: clampWamDifficulty(entry.difficulty),
    maxCombo: Math.max(0, Math.floor(entry.maxCombo)),
    date: entry.date,
    createdAt: Math.max(0, Math.floor(entry.createdAt))
  }
  if (clean.score <= 0) {
    const prevBest = highestScoreOf(entries, clean.difficulty)
    return { entries: entries, rank: -1, isNewBest: false, prevBest: prevBest }
  }
  const n = limit < 1 ? 1 : limit
  // 幂等去重：同难度 + 同分 + 同秒
  const sameSecond = Math.floor(clean.createdAt / 1000)
  for (let i = 0; i < entries.length; i++) {
    const e = entries[i]
    if (e.difficulty === clean.difficulty && e.score === clean.score
      && Math.floor(e.createdAt / 1000) === sameSecond) {
      const rank = rankOfScore(entries, clean.difficulty, clean.score, clean.createdAt)
      return { entries: entries, rank: rank, isNewBest: false, prevBest: highestScoreOf(entries, clean.difficulty) }
    }
  }
  const prevBest = highestScoreOf(entries, clean.difficulty)
  const merged: WamLeaderboardEntry[] = entries.slice(0)
  merged.push(clean)

  // 按难度分组，每组只留前 n 名，再拼回（保持难度顺序 1→3）
  const result: WamLeaderboardEntry[] = []
  for (let d = 1; d <= 3; d++) {
    const group = filterWhackAMoleLeaderboardByDifficulty(merged, d)
    const top = sortWhackAMoleLeaderboard(group).slice(0, n)
    for (let i = 0; i < top.length; i++) {
      result.push(top[i])
    }
  }
  const rank = rankOfEntry(result, clean)
  return {
    entries: result,
    rank: rank,
    isNewBest: clean.score > prevBest,
    prevBest: prevBest
  }
}

export interface RecordResult {
  entries: WamLeaderboardEntry[]
  /** 本次成绩在该难度的名次（1 起）；没进榜 -1 */
  rank: number
  /** 是否刷新了该难度的历史最高分 */
  isNewBest: boolean
  /** 写入前的最高分（-1 表示此前无记录） */
  prevBest: number
}

/** 该难度下的历史最高分；无记录返回 -1（与 bestScore 的 -1 语义对齐） */
export function highestScoreOf(entries: WamLeaderboardEntry[], difficulty: number): number {
  const sorted = sortWhackAMoleLeaderboard(filterWhackAMoleLeaderboardByDifficulty(entries, difficulty))
  if (sorted.length === 0) {
    return -1
  }
  return sorted[0].score
}

/** 在已排序的全量列表里找这条记录的名次（同难度内 1 起）；找不到 -1 */
export function rankOfEntry(entries: WamLeaderboardEntry[], target: WamLeaderboardEntry): number {
  const sorted = sortWhackAMoleLeaderboard(filterWhackAMoleLeaderboardByDifficulty(entries, target.difficulty))
  for (let i = 0; i < sorted.length; i++) {
    const e = sorted[i]
    if (e.score === target.score && e.createdAt === target.createdAt && e.name === target.name) {
      return i + 1
    }
  }
  return -1
}

/** 按分数找名次（用于去重命中的老记录）；找不到 -1 */
export function rankOfScore(entries: WamLeaderboardEntry[], difficulty: number, score: number, createdAt: number): number {
  const sorted = sortWhackAMoleLeaderboard(filterWhackAMoleLeaderboardByDifficulty(entries, difficulty))
  for (let i = 0; i < sorted.length; i++) {
    const e = sorted[i]
    if (e.score === score && Math.floor(e.createdAt / 1000) === Math.floor(createdAt / 1000)) {
      return i + 1
    }
  }
  return -1
}

/**
 * 名次徽章：前 3 名用奖牌 emoji，其余用「N.」。参考页同款规则。
 */
export function whackAMoleMedal(rank: number): string {
  if (rank === 1) {
    return '🥇'
  }
  if (rank === 2) {
    return '🥈'
  }
  if (rank === 3) {
    return '🥉'
  }
  if (rank >= 4) {
    return rank.toString() + '.'
  }
  return '-'
}
