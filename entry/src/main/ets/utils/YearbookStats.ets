/**
 * 「我的这一年」成长动画纯函数层：
 * - 时间窗口判定（12/15 ~ 次年 1/15）
 * - 最近 12 个自然月范围与月份桶
 * - 星星事件聚合（5 学科桶，含历史遗留 activityType 归属）
 * - 预留 extras 解析 / 校验 / 派生布尔值
 *
 * 不依赖 DB / Preferences / ArkUI，可直接被 hypium 单测覆盖。
 */

import {
  YearbookCategoryStat,
  YearbookEvent,
  YearbookExtras,
  YearbookFlags,
  YearbookLearningStats,
  YearbookLedgerCounts,
  YearbookMathSkill,
  YearbookMonthBucket,
  YearbookPayload,
  YearbookProfileLike,
  YearbookSubjectProgress,
  YearbookSubjectSkill,
  emptyYearbookExtras
} from '../models/YearbookModels'

export interface YearbookRange {
  startMs: number
  endMs: number
  label: string
}

const CATEGORY_MATH: string = 'math'
const CATEGORY_ENGLISH: string = 'english'
const CATEGORY_CHINESE: string = 'chinese'
const CATEGORY_GAMES: string = 'games'
const CATEGORY_OTHER: string = 'other'

const MATH_TYPES: string[] = [
  'math_quiz', 'vertical_math',
  'shape_quiz', 'shape_teach', 'shape_puzzle', 'vertical_arithmetic', 'math_level_game'
]
const ENGLISH_TYPES: string[] = [
  'english_quiz', 'picture_vocab', 'listening_quiz', 'room3d_english'
]
const CHINESE_TYPES: string[] = [
  'pinyin_quiz', 'handwriting_practice', 'hanzi_card', 'pinyin_card', 'picture_talk', 'chinese_quiz',
  'pinyin_reading', 'chinese_literacy'
]
const GAMES_TYPES: string[] = [
  'number_puzzle', 'maze', 'sudoku', 'matching_pairs', 'memory_match', 'categorization',
  'snake_game', 'whack_a_mole', 'bubble_shooter', 'robot_coder', 'music_ear', 'chain_factory'
]

const MASTERED_MIN_LEVEL: number = 2
const MASTERED_MAX_COUNT: number = 6
const LEVEL_LABELS: string[] = ['未开始', '入门', '初步', '中等', '良好', '精通']
const MATH_DEFAULT_NEEDED: number = 10

function pad2(n: number): string {
  return n < 10 ? `0${n}` : `${n}`
}

function localYmd(ms: number): string {
  const d: Date = new Date(ms)
  return `${d.getFullYear()}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())}`
}

/**
 * 入口按钮显示窗口：本地时间 12 月 15 日 ~ 次年 1 月 15 日（两端包含）。
 */
export function isYearbookWindow(nowMs: number): boolean {
  const d: Date = new Date(nowMs)
  const month: number = d.getMonth()
  const day: number = d.getDate()
  return (month === 11 && day >= 15) || (month === 0 && day <= 15)
}

/**
 * 最近 12 个自然月：startMs = 11 个月前那个月的 1 日 00:00（本地时间），endMs = nowMs。
 */
export function computeYearbookRange(nowMs: number): YearbookRange {
  const d: Date = new Date(nowMs)
  const start: Date = new Date(d.getFullYear(), d.getMonth() - 11, 1, 0, 0, 0, 0)
  const startLabel: string = `${start.getFullYear()}.${pad2(start.getMonth() + 1)}`
  const endLabel: string = `${d.getFullYear()}.${pad2(d.getMonth() + 1)}`
  const range: YearbookRange = {
    startMs: start.getTime(),
    endMs: nowMs,
    label: `${startLabel} — ${endLabel}`
  }
  return range
}

function categoryOfActivity(activityType: string): string {
  if (MATH_TYPES.includes(activityType)) {
    return CATEGORY_MATH
  }
  if (ENGLISH_TYPES.includes(activityType)) {
    return CATEGORY_ENGLISH
  }
  if (CHINESE_TYPES.includes(activityType)) {
    return CATEGORY_CHINESE
  }
  if (GAMES_TYPES.includes(activityType)) {
    return CATEGORY_GAMES
  }
  return CATEGORY_OTHER
}

function createCategories(): YearbookCategoryStat[] {
  const math: YearbookCategoryStat = { id: CATEGORY_MATH, label: '数学', unit: '题', count: 0, stars: 0 }
  const english: YearbookCategoryStat = { id: CATEGORY_ENGLISH, label: '英语', unit: '题', count: 0, stars: 0 }
  const chinese: YearbookCategoryStat = { id: CATEGORY_CHINESE, label: '语文', unit: '题', count: 0, stars: 0 }
  const games: YearbookCategoryStat = { id: CATEGORY_GAMES, label: '小游戏', unit: '局', count: 0, stars: 0 }
  const other: YearbookCategoryStat = { id: CATEGORY_OTHER, label: '其他', unit: '次', count: 0, stars: 0 }
  return [math, english, chinese, games, other]
}

function createMonthly(nowMs: number): YearbookMonthBucket[] {
  const now: Date = new Date(nowMs)
  const buckets: YearbookMonthBucket[] = []
  for (let i = 0; i < 12; i++) {
    const d: Date = new Date(now.getFullYear(), now.getMonth() - 11 + i, 1, 0, 0, 0, 0)
    const bucket: YearbookMonthBucket = {
      key: `${d.getFullYear()}-${pad2(d.getMonth() + 1)}`,
      year: d.getFullYear(),
      label: `${d.getMonth() + 1}月`,
      count: 0,
      stars: 0
    }
    buckets.push(bucket)
  }
  return buckets
}

interface MasteredCandidate {
  label: string
  level: number
  order: number
}

function collectMastered(profile: YearbookProfileLike | null): string[] {
  if (profile === null) {
    return []
  }
  const keys: string[] = Object.keys(profile.skills)
  const candidates: MasteredCandidate[] = []
  for (let i = 0; i < keys.length; i++) {
    const skill = profile.skills[keys[i]]
    if (skill !== undefined && skill.level >= MASTERED_MIN_LEVEL) {
      const candidate: MasteredCandidate = { label: skill.label, level: skill.level, order: i }
      candidates.push(candidate)
    }
  }
  candidates.sort((a: MasteredCandidate, b: MasteredCandidate): number => {
    if (b.level !== a.level) {
      return b.level - a.level
    }
    return a.order - b.order
  })
  const result: string[] = []
  const limit: number = Math.min(MASTERED_MAX_COUNT, candidates.length)
  for (let i = 0; i < limit; i++) {
    result.push(candidates[i].label)
  }
  return result
}

function countAssessed(profile: YearbookProfileLike | null): number {
  if (profile === null) {
    return 0
  }
  let count: number = 0
  const keys: string[] = Object.keys(profile.skills)
  for (let i = 0; i < keys.length; i++) {
    const skill = profile.skills[keys[i]]
    if (skill !== undefined && skill.level > 0) {
      count++
    }
  }
  return count
}

export function aggregateLearning(
  events: YearbookEvent[],
  profile: YearbookProfileLike | null,
  nowMs: number
): YearbookLearningStats {
  const range: YearbookRange = computeYearbookRange(nowMs)
  const categories: YearbookCategoryStat[] = createCategories()
  const monthly: YearbookMonthBucket[] = createMonthly(nowMs)
  const monthIndex: Map<string, number> = new Map<string, number>()
  for (let i = 0; i < monthly.length; i++) {
    monthIndex.set(monthly[i].key, i)
  }
  const daySet: Set<string> = new Set<string>()
  let totalStars: number = 0

  for (let i = 0; i < events.length; i++) {
    const event: YearbookEvent = events[i]
    if (event.createdAt < range.startMs || event.createdAt > nowMs) {
      continue
    }
    daySet.add(localYmd(event.createdAt))
    totalStars += event.stars

    const categoryId: string = categoryOfActivity(event.activityType)
    for (let c = 0; c < categories.length; c++) {
      if (categories[c].id === categoryId) {
        categories[c].count += 1
        categories[c].stars += event.stars
        break
      }
    }

    const d: Date = new Date(event.createdAt)
    const key: string = `${d.getFullYear()}-${pad2(d.getMonth() + 1)}`
    const idx: number | undefined = monthIndex.get(key)
    if (idx !== undefined) {
      monthly[idx].count += 1
      monthly[idx].stars += event.stars
    }
  }

  const stats: YearbookLearningStats = {
    learningDays: daySet.size,
    totalStars,
    categories,
    monthly,
    masteredSkills: collectMastered(profile),
    assessedSkillCount: countAssessed(profile)
  }
  return stats
}

/** 画像 0–5 档 → 等级词（越界自动 clamp） */
export function levelLabel(level: number): string {
  let idx: number = Math.floor(level)
  if (!isFinite(idx) || idx < 0) {
    idx = 0
  }
  if (idx > 5) {
    idx = 5
  }
  return LEVEL_LABELS[idx]
}

export function buildMathSkill(
  id: string,
  label: string,
  level: number,
  trackLevel: number,
  trackLabel: string,
  correctAtLevel: number,
  needed: number,
  hasTrackDetail: boolean
): YearbookMathSkill {
  let clampedLevel: number = Math.floor(level)
  if (!isFinite(clampedLevel) || clampedLevel < 0) {
    clampedLevel = 0
  }
  if (clampedLevel > 5) {
    clampedLevel = 5
  }
  let clampedTrackLevel: number = Math.floor(trackLevel)
  if (!isFinite(clampedTrackLevel) || clampedTrackLevel < 0) {
    clampedTrackLevel = 0
  }
  let clampedNeeded: number = Math.floor(needed)
  if (!isFinite(clampedNeeded) || clampedNeeded <= 0) {
    clampedNeeded = MATH_DEFAULT_NEEDED
  }
  let clampedCorrect: number = Math.floor(correctAtLevel)
  if (!isFinite(clampedCorrect) || clampedCorrect < 0) {
    clampedCorrect = 0
  }
  if (clampedCorrect > clampedNeeded) {
    clampedCorrect = clampedNeeded
  }
  const skill: YearbookMathSkill = {
    id,
    label,
    level: clampedLevel,
    levelLabel: levelLabel(clampedLevel),
    trackLevel: clampedTrackLevel,
    trackLabel: trackLabel.trim(),
    correctAtLevel: clampedCorrect,
    needed: clampedNeeded,
    hasTrackDetail
  }
  return skill
}

export function hasAnyMathSkill(skills: YearbookMathSkill[]): boolean {
  for (let i = 0; i < skills.length; i++) {
    if (skills[i].level > 0 || skills[i].hasTrackDetail) {
      return true
    }
  }
  return false
}

export function summarizeYearbookExtras(extras: YearbookExtras): YearbookFlags {
  const hasGrowth: boolean = (extras.heightStartCm > 0 && extras.heightEndCm > 0) ||
    (extras.weightStartKg > 0 && extras.weightEndKg > 0)
  const hasTravel: boolean = extras.cities.length > 0 || extras.subwayTrips > 0 || extras.busTrips > 0
  const flags: YearbookFlags = { hasTravel, hasGrowth }
  return flags
}

function sanitizeNonNegative(value: Object | undefined | null): number {
  if (typeof value !== 'number' || !isFinite(value) || value < 0) {
    return 0
  }
  return value
}

function sanitizeStringList(value: Object | undefined | null): string[] {
  if (!Array.isArray(value)) {
    return []
  }
  const result: string[] = []
  const arr: Object[] = value as Object[]
  for (let i = 0; i < arr.length; i++) {
    const item: Object = arr[i]
    if (typeof item !== 'string') {
      continue
    }
    const trimmed: string = (item as string).trim()
    if (trimmed.length === 0 || result.includes(trimmed)) {
      continue
    }
    result.push(trimmed)
  }
  return result
}

/**
 * 解析 Preferences 中的 yearbook_extras_json。空串 / 非法 JSON / 非法字段均回退为空值。
 */
export function parseYearbookExtras(json: string): YearbookExtras {
  if (json === '') {
    return emptyYearbookExtras()
  }
  let parsed: Object | null = null
  try {
    parsed = JSON.parse(json) as Object | null
  } catch (error) {
    return emptyYearbookExtras()
  }
  if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) {
    return emptyYearbookExtras()
  }
  const raw: Record<string, Object> = parsed as Record<string, Object>
  const extras: YearbookExtras = {
    heightStartCm: sanitizeNonNegative(raw['heightStartCm']),
    heightEndCm: sanitizeNonNegative(raw['heightEndCm']),
    weightStartKg: sanitizeNonNegative(raw['weightStartKg']),
    weightEndKg: sanitizeNonNegative(raw['weightEndKg']),
    cities: sanitizeStringList(raw['cities']),
    subwayTrips: sanitizeNonNegative(raw['subwayTrips']),
    busTrips: sanitizeNonNegative(raw['busTrips']),
    subwayLines: sanitizeStringList(raw['subwayLines'])
  }
  return extras
}

interface SubjectSkillSpec {
  key: string
  label: string
}

interface SubjectSpec {
  id: string
  label: string
  skills: SubjectSkillSpec[]
}

const SUBJECT_SPECS: SubjectSpec[] = [
  {
    id: 'math',
    label: '数学',
    skills: [
      { key: 'math_addition', label: '加法' },
      { key: 'math_subtraction', label: '减法' },
      { key: 'math_multiply', label: '乘法' },
      { key: 'math_divide', label: '除法' },
      { key: 'math_shapes', label: '图形认知' },
      { key: 'math_time', label: '时间认知' }
    ]
  },
  {
    id: 'english',
    label: '英语',
    skills: [
      { key: 'english_alphabet', label: '英语字母' },
      { key: 'english_vocab', label: '英语词汇' },
      { key: 'english_sentence', label: '英语句子' },
      { key: 'english_phonics', label: '自然拼读' },
      { key: 'english_reading', label: '英语跟读' }
    ]
  },
  {
    id: 'chinese',
    label: '语文',
    skills: [
      { key: 'pinyin', label: '拼音认读' },
      { key: 'chinese_vocab', label: '识字组词' },
      { key: 'chinese_reading', label: '阅读表达' },
      { key: 'chinese_writing', label: '中文书写' }
    ]
  }
]

/**
 * 数学 / 英语 / 语文三科进度：
 * - activityCount / firstHalfCount / secondHalfCount / delta：按 12 个月桶前 6 后 6 统计活动次数
 * - masteredCount / practicedCount / itemCount：词汇台账（英语 en / 语文 zh）
 * - skills：画像 0–5 档（附等级词）
 */
export function buildSubjectProgress(
  events: YearbookEvent[],
  profile: YearbookProfileLike | null,
  ledger: YearbookLedgerCounts,
  nowMs: number
): YearbookSubjectProgress[] {
  const range: YearbookRange = computeYearbookRange(nowMs)
  const monthly: YearbookMonthBucket[] = createMonthly(nowMs)
  const monthIndex: Map<string, number> = new Map<string, number>()
  for (let i = 0; i < monthly.length; i++) {
    monthIndex.set(monthly[i].key, i)
  }
  const counts: Record<string, number> = {}
  const firstHalf: Record<string, number> = {}
  const secondHalf: Record<string, number> = {}
  const ids: string[] = ['math', 'english', 'chinese']
  for (let s = 0; s < ids.length; s++) {
    counts[ids[s]] = 0
    firstHalf[ids[s]] = 0
    secondHalf[ids[s]] = 0
  }
  for (let i = 0; i < events.length; i++) {
    const event: YearbookEvent = events[i]
    if (event.createdAt < range.startMs || event.createdAt > nowMs) {
      continue
    }
    const category: string = categoryOfActivity(event.activityType)
    if (category === CATEGORY_MATH || category === CATEGORY_ENGLISH || category === CATEGORY_CHINESE) {
      counts[category] += 1
      const d: Date = new Date(event.createdAt)
      const key: string = `${d.getFullYear()}-${pad2(d.getMonth() + 1)}`
      const idx: number | undefined = monthIndex.get(key)
      if (idx !== undefined) {
        if (idx < 6) {
          firstHalf[category] += 1
        } else {
          secondHalf[category] += 1
        }
      }
    }
  }

  const result: YearbookSubjectProgress[] = []
  for (let s = 0; s < SUBJECT_SPECS.length; s++) {
    const spec: SubjectSpec = SUBJECT_SPECS[s]
    const skills: YearbookSubjectSkill[] = []
    if (profile !== null) {
      for (let k = 0; k < spec.skills.length; k++) {
        const skillSpec: SubjectSkillSpec = spec.skills[k]
        const dim = profile.skills[skillSpec.key]
        const level: number = dim !== undefined ? dim.level : 0
        const label: string = dim !== undefined ? dim.label : skillSpec.label
        const skill: YearbookSubjectSkill = {
          key: skillSpec.key,
          label,
          level,
          levelLabel: levelLabel(level)
        }
        skills.push(skill)
      }
    }
    const isEn: boolean = spec.id === 'english'
    const isZh: boolean = spec.id === 'chinese'
    const activityCount: number = counts[spec.id]
    const fh: number = firstHalf[spec.id]
    const sh: number = secondHalf[spec.id]
    const progress: YearbookSubjectProgress = {
      id: spec.id,
      label: spec.label,
      activityCount,
      firstHalfCount: fh,
      secondHalfCount: sh,
      delta: sh - fh,
      masteredCount: isEn ? ledger.enMastered : (isZh ? ledger.zhMastered : 0),
      practicedCount: isEn ? ledger.enPracticed : (isZh ? ledger.zhPracticed : 0),
      itemCount: isEn ? ledger.enItem : (isZh ? ledger.zhItem : 0),
      skills
    }
    result.push(progress)
  }
  return result
}

function subjectHasProgressData(progress: YearbookSubjectProgress | undefined): boolean {
  if (progress === undefined) {
    return false
  }
  if (progress.activityCount > 0 || progress.masteredCount > 0 ||
    progress.practicedCount > 0 || progress.itemCount > 0) {
    return true
  }
  for (let i = 0; i < progress.skills.length; i++) {
    if (progress.skills[i].level > 0) {
      return true
    }
  }
  return false
}

export function buildYearbookPayload(
  childName: string,
  events: YearbookEvent[],
  profile: YearbookProfileLike | null,
  extras: YearbookExtras,
  nowMs: number,
  mathSkills: YearbookMathSkill[] = [],
  subjectProgress: YearbookSubjectProgress[] = []
): YearbookPayload {
  const range: YearbookRange = computeYearbookRange(nowMs)
  const flags: YearbookFlags = summarizeYearbookExtras(extras)
  let englishProgress: YearbookSubjectProgress | undefined = undefined
  let chineseProgress: YearbookSubjectProgress | undefined = undefined
  for (let i = 0; i < subjectProgress.length; i++) {
    if (subjectProgress[i].id === 'english') {
      englishProgress = subjectProgress[i]
    } else if (subjectProgress[i].id === 'chinese') {
      chineseProgress = subjectProgress[i]
    }
  }
  const payload: YearbookPayload = {
    childName,
    rangeLabel: range.label,
    learning: aggregateLearning(events, profile, nowMs),
    extras,
    hasTravel: flags.hasTravel,
    hasGrowth: flags.hasGrowth,
    mathSkills,
    hasMath: hasAnyMathSkill(mathSkills),
    subjectProgress,
    hasEnglish: subjectHasProgressData(englishProgress),
    hasChinese: subjectHasProgressData(chineseProgress)
  }
  return payload
}
