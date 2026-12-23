/**
 * 「我的这一年」数据服务：拉取星星事件 + 孩子画像 + Preferences 预留数据，
 * 组装成传给动画 HTML 的 YearbookPayload。
 *
 * - 任何异常都回退为空数据 payload（动画照常播，显示 0，不阻塞入口）
 * - 预留数据（身高体重 / 城市 / 地铁公交）通过 loadExtras / saveExtras 读写，
 *   本期只留读写通路，家长补录 UI 后续再接
 */

import { StarEventRow } from '../models/StarEventModels'
import {
  YearbookExtras,
  YearbookLedgerCounts,
  YearbookMathSkill,
  YearbookPayload,
  YearbookProfileLike,
  YearbookSkillLike,
  YearbookSubjectProgress,
  emptyLedgerCounts,
  emptyYearbookExtras
} from '../models/YearbookModels'
import { ChildProfileMathProgress, MathQuizProgressRow, MathQuizTrack } from '../models/MathQuizProgressionModels'
import {
  YearbookRange,
  buildMathSkill,
  buildSubjectProgress,
  buildYearbookPayload,
  computeYearbookRange,
  parseYearbookExtras
} from '../utils/YearbookStats'
import { getDatabaseService } from './DatabaseService'
import { ChildKnowledgeProfile, getChildProfileService } from './ChildProfileService'
import { getMathQuizHistoryService } from './MathQuizHistoryService'
import { PreferenceKeys, getPreferencesService } from './PreferencesService'

interface YearbookMathSpec {
  id: string
  label: string
  profileKey: string
  track: MathQuizTrack
}

/**
 * 默认地铁线路（2026-12-22 用户提供：小朋友今年坐过上海 1/2/3/4/7/8/9/17 号线）。
 * 仅在家长尚未在 yearbook_extras_json 填 subwayLines 时兜底；填写后以家长数据为准。
 */
const DEFAULT_SUBWAY_LINES: string[] = [
  '上海1号线', '上海2号线', '上海3号线', '上海4号线',
  '上海7号线', '上海8号线', '上海9号线', '上海17号线'
]

/**
 * 默认去过的城市（2026-12-22 用户提供：杭州、宁波、启东）。
 * 仅在家长尚未在 yearbook_extras_json 填 cities 时兜底；填写后以家长数据为准。
 */
const DEFAULT_CITIES: string[] = ['杭州', '宁波', '启东']

/**
 * 默认身高体重变化（2026-12-22 用户提供：身高 108cm → 114cm，体重 18kg → 20.5kg）。
 * 仅在家长尚未在 yearbook_extras_json 填写时兜底；填写后以家长数据为准。
 */
const DEFAULT_HEIGHT_START_CM: number = 108
const DEFAULT_HEIGHT_END_CM: number = 114
const DEFAULT_WEIGHT_START_KG: number = 18
const DEFAULT_WEIGHT_END_KG: number = 20.5

const YEARBOOK_MATH_SPECS: YearbookMathSpec[] = [
  { id: 'add', label: '加法', profileKey: 'math_addition', track: 'add' },
  { id: 'sub', label: '减法', profileKey: 'math_subtraction', track: 'sub' },
  { id: 'clock', label: '认识时间', profileKey: 'math_time', track: 'clock' },
  { id: 'shape', label: '认识形状', profileKey: 'math_shapes', track: 'shape' }
]

function toProfileLike(profile: ChildKnowledgeProfile): YearbookProfileLike {
  const skills: Record<string, YearbookSkillLike> = {}
  const keys: string[] = Object.keys(profile.skills)
  for (let i = 0; i < keys.length; i++) {
    const dim = profile.skills[keys[i]]
    if (dim !== undefined) {
      const skill: YearbookSkillLike = { label: dim.label, level: dim.level }
      skills[keys[i]] = skill
    }
  }
  const like: YearbookProfileLike = { childName: profile.childName, skills }
  return like
}

export class YearbookService {
  private static instance: YearbookService | null = null

  static getInstance(): YearbookService {
    if (YearbookService.instance === null) {
      YearbookService.instance = new YearbookService()
    }
    return YearbookService.instance
  }

  /**
   * 聚合最近 12 个自然月成长数据。失败回退为空 payload。
   */
  async buildPayload(nowMs: number = Date.now()): Promise<YearbookPayload> {
    try {
      const range: YearbookRange = computeYearbookRange(nowMs)
      // DB 查询区间是 [startMs, endMs)，+1 避免恰好等于 nowMs 的事件被丢掉
      const events: StarEventRow[] = await getDatabaseService().getStarEventsInRange(
        range.startMs, range.endMs + 1)
      const profile: ChildKnowledgeProfile = await getChildProfileService().getProfile()
      const extras: YearbookExtras = await this.loadExtras()
      if (extras.subwayLines.length === 0) {
        extras.subwayLines = DEFAULT_SUBWAY_LINES.slice()
      }
      if (extras.cities.length === 0) {
        extras.cities = DEFAULT_CITIES.slice()
      }
      if (extras.heightStartCm <= 0 && extras.heightEndCm <= 0) {
        extras.heightStartCm = DEFAULT_HEIGHT_START_CM
        extras.heightEndCm = DEFAULT_HEIGHT_END_CM
      }
      if (extras.weightStartKg <= 0 && extras.weightEndKg <= 0) {
        extras.weightStartKg = DEFAULT_WEIGHT_START_KG
        extras.weightEndKg = DEFAULT_WEIGHT_END_KG
      }
      const mathSkills: YearbookMathSkill[] = await this.buildMathSkills(profile)
      const ledger: YearbookLedgerCounts = await this.loadLedgerCounts()
      const subjectProgress: YearbookSubjectProgress[] =
        buildSubjectProgress(events, toProfileLike(profile), ledger, nowMs)
      return buildYearbookPayload(profile.childName.trim(), events, toProfileLike(profile), extras, nowMs,
        mathSkills, subjectProgress)
    } catch (error) {
      console.error('YearbookService', `buildPayload failed: ${JSON.stringify(error)}`)
      return buildYearbookPayload('', [], null, emptyYearbookExtras(), nowMs)
    }
  }

  /**
   * 4 项数学能力：画像 0–5 档为主 + 刷题轨标签/进度为副。
   * 任一 track 有真实刷题记录（updatedAt > 0）或画像 level > 0 才标 hasTrackDetail。
   */
  private async buildMathSkills(profile: ChildKnowledgeProfile): Promise<YearbookMathSkill[]> {
    const skills: YearbookMathSkill[] = []
    try {
      const history = getMathQuizHistoryService()
      const summary: ChildProfileMathProgress[] = await history.getProgressSummary()
      const byTrack: Record<string, ChildProfileMathProgress> = {}
      for (let i = 0; i < summary.length; i++) {
        byTrack[summary[i].track] = summary[i]
      }
      for (let i = 0; i < YEARBOOK_MATH_SPECS.length; i++) {
        const spec: YearbookMathSpec = YEARBOOK_MATH_SPECS[i]
        const dim = profile.skills[spec.profileKey]
        const profileLevel: number = dim !== undefined ? dim.level : 0
        const prog: ChildProfileMathProgress | undefined = byTrack[spec.track]
        const trackLevel: number = prog !== undefined ? prog.level : 0
        const trackLabel: string = prog !== undefined ? prog.label : ''
        const correctAtLevel: number = prog !== undefined ? prog.correct_at_level : 0
        const needed: number = prog !== undefined ? prog.needed : 10
        let hasTrackDetail: boolean = profileLevel > 0
        if (!hasTrackDetail) {
          const row: MathQuizProgressRow = await history.getEffectiveProgress(spec.track)
          hasTrackDetail = row.updatedAt > 0
        }
        skills.push(buildMathSkill(spec.id, spec.label, profileLevel, trackLevel, trackLabel,
          correctAtLevel, needed, hasTrackDetail))
      }
    } catch (error) {
      const message: string = error instanceof Error ? error.message : String(error)
      console.error('YearbookService', `buildMathSkills failed: ${message}`)
    }
    return skills
  }

  /** 英语 en / 语文 zh 词汇台账计数（失败单字段回退 0） */
  private async loadLedgerCounts(): Promise<YearbookLedgerCounts> {
    const counts: YearbookLedgerCounts = emptyLedgerCounts()
    const db = getDatabaseService()
    try { counts.enItem = await db.countLedgerItemsBySubject('en') } catch (e) { counts.enItem = 0 }
    try { counts.enPracticed = await db.countLedgerPracticedBySubject('en') } catch (e) { counts.enPracticed = 0 }
    try { counts.enMastered = await db.countLedgerMastered('en') } catch (e) { counts.enMastered = 0 }
    try { counts.zhItem = await db.countLedgerItemsBySubject('zh') } catch (e) { counts.zhItem = 0 }
    try { counts.zhPracticed = await db.countLedgerPracticedBySubject('zh') } catch (e) { counts.zhPracticed = 0 }
    try { counts.zhMastered = await db.countLedgerMastered('zh') } catch (e) { counts.zhMastered = 0 }
    return counts
  }

  async loadExtras(): Promise<YearbookExtras> {
    try {
      const json: string = await getPreferencesService().getString(PreferenceKeys.YEARBOOK_EXTRAS_JSON, '')
      return parseYearbookExtras(json)
    } catch (error) {
      console.error('YearbookService', `loadExtras failed: ${JSON.stringify(error)}`)
      return emptyYearbookExtras()
    }
  }

  async saveExtras(extras: YearbookExtras): Promise<void> {
    try {
      // 复用 parseYearbookExtras 做 clamp / 去空 / 去重
      const sanitized: YearbookExtras = parseYearbookExtras(JSON.stringify(extras))
      await getPreferencesService().setString(PreferenceKeys.YEARBOOK_EXTRAS_JSON, JSON.stringify(sanitized))
    } catch (error) {
      console.error('YearbookService', `saveExtras failed: ${JSON.stringify(error)}`)
    }
  }
}

export function getYearbookService(): YearbookService {
  return YearbookService.getInstance()
}
