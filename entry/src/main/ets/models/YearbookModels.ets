/**
 * 「我的这一年」儿童成长动画数据模型。
 *
 * - 学习统计由 utils/YearbookStats.ets 纯函数从 star_events 聚合而来
 * - 出行 / 身高体重为预留字段（Preferences: yearbook_extras_json），
 *   0 / [] 表示未填写，由后续家长设置页补录
 */

/** 聚合输入：star_events 的最小结构（StarEventRow 结构兼容，便于纯函数脱离 DB 层测试） */
export interface YearbookEvent {
  createdAt: number
  activityType: string
  stars: number
}

/** 画像最小结构（ChildKnowledgeProfile 结构兼容） */
export interface YearbookSkillLike {
  label: string
  level: number
}

export interface YearbookProfileLike {
  childName: string
  skills: Record<string, YearbookSkillLike>
}

export interface YearbookCategoryStat {
  id: string
  label: string
  unit: string
  count: number
  stars: number
}

export interface YearbookMonthBucket {
  key: string
  year: number
  label: string
  count: number
  stars: number
}

export interface YearbookLearningStats {
  learningDays: number
  totalStars: number
  categories: YearbookCategoryStat[]
  monthly: YearbookMonthBucket[]
  masteredSkills: string[]
  assessedSkillCount: number
}

export interface YearbookFlags {
  hasTravel: boolean
  hasGrowth: boolean
}

export interface YearbookMathSkill {
  id: string
  label: string
  /** 画像 0–5 档 */
  level: number
  levelLabel: string
  /** 刷题轨等级（MathQuizTrack）；0 表示无 */
  trackLevel: number
  /** 刷题轨当前能力标签，如「100 以内进位/退位」「整点」；空串表示无 */
  trackLabel: string
  correctAtLevel: number
  needed: number
  /** 画像 level>0 或该 track 有真实刷题记录时才为 true */
  hasTrackDetail: boolean
}

export interface YearbookExtras {
  heightStartCm: number
  heightEndCm: number
  weightStartKg: number
  weightEndKg: number
  cities: string[]
  subwayTrips: number
  busTrips: number
  /** 坐过的地铁线路（如「上海1号线」），家长补录；空数组表示未填写 */
  subwayLines: string[]
}

export interface YearbookSubjectSkill {
  key: string
  label: string
  level: number
  levelLabel: string
}

export interface YearbookSubjectProgress {
  id: string
  label: string
  activityCount: number
  firstHalfCount: number
  secondHalfCount: number
  delta: number
  masteredCount: number
  practicedCount: number
  itemCount: number
  skills: YearbookSubjectSkill[]
}

export interface YearbookLedgerCounts {
  enItem: number
  enPracticed: number
  enMastered: number
  zhItem: number
  zhPracticed: number
  zhMastered: number
}

export interface YearbookPayload {
  childName: string
  rangeLabel: string
  learning: YearbookLearningStats
  extras: YearbookExtras
  hasTravel: boolean
  hasGrowth: boolean
  mathSkills: YearbookMathSkill[]
  hasMath: boolean
  subjectProgress: YearbookSubjectProgress[]
  hasEnglish: boolean
  hasChinese: boolean
}

export function emptyYearbookExtras(): YearbookExtras {
  const extras: YearbookExtras = {
    heightStartCm: 0,
    heightEndCm: 0,
    weightStartKg: 0,
    weightEndKg: 0,
    cities: [],
    subwayTrips: 0,
    busTrips: 0,
    subwayLines: []
  }
  return extras
}

export function emptyLedgerCounts(): YearbookLedgerCounts {
  const counts: YearbookLedgerCounts = {
    enItem: 0,
    enPracticed: 0,
    enMastered: 0,
    zhItem: 0,
    zhPracticed: 0,
    zhMastered: 0
  }
  return counts
}
