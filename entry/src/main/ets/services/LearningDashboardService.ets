/**
 * LearningDashboardService - 学习看板数据装配
 *
 * 只做「取数 + 调用纯函数聚合」，结果交给 components/learning/LearningDashboardCard 渲染。
 * 所有聚合逻辑在 models/LearningDashboardModels.ets（纯函数，可单测）。
 *
 * 铁律（与 LearningLedgerService 一致）：任何失败都静默降级为空看板，
 * 绝不因为统计出错而让家长页面白屏或崩溃。
 */

import { hilog } from '@kit.PerformanceAnalysisKit'
import { getDatabaseService } from './DatabaseService'
import type { MathQuizTrackStatRow } from './DatabaseService'
import { getLearningLedgerService } from './LearningLedgerService'
import { getMathQuizHistoryService } from './MathQuizHistoryService'
import { LearningItem } from '../models/LearningLedgerModels'
import { StarEventRow } from '../models/StarEventModels'
import { ChildProfileMathProgress } from '../models/MathQuizProgressionModels'
import type { MathQuizTrack } from '../models/MathQuizProgressionModels'
import { getLevelSpec, getMaxLevel, getTrackLabel } from '../utils/MathQuizProgression'
import {
  DASH_SUBJECT_CHINESE,
  DASH_SUBJECT_ENGLISH,
  LearningDashboard,
  MathTrackProgress,
  SubjectCapability,
  SubjectCapabilityResult,
  buildDailyPractice,
  buildDimensionAxes,
  buildSubjectCapabilitiesWithMeta,
  computeStreakDays,
  computeTotalAccuracy,
  createEmptyDashboard,
  startOfDayMs,
  DAY_MS
} from '../models/LearningDashboardModels'

const DOMAIN = 0x0000
const TAG = 'LearningDashboardService'

/**
 * 看板默认统计窗口（天）。
 *
 * 为什么是 30 而不是 7：真实数据揭示孩子练得不均匀 —— 有连续几天的爆发，
 * 也有整周不练的空档。7 天窗口经常只撞到 4 条事件甚至 0 条，柱状图和正确率
 * 会大面积空白，看起来像「孩子什么都没干」。30 天能覆盖 16 个活跃日，
 * 才是对真实学习节奏的诚实呈现。
 */
export const DASHBOARD_WINDOW_DAYS: number = 30

/** 看板可取的最长窗口（受 learning_item_events 90 天保留期约束的保守值） */
export const DASHBOARD_MAX_WINDOW_DAYS: number = 90

/** 可切换的窗口选项（UI 分段控件用） */
export const DASHBOARD_WINDOW_OPTIONS: number[] = [7, 30, 90]

export class LearningDashboardService {
  private static instance: LearningDashboardService | null = null

  private constructor() {
  }

  static getInstance(): LearningDashboardService {
    if (LearningDashboardService.instance === null) {
      LearningDashboardService.instance = new LearningDashboardService()
    }
    return LearningDashboardService.instance
  }

  /**
   * 装配整页看板。
   * @param windowDays 统计窗口天数，钳到 [1, DASHBOARD_MAX_WINDOW_DAYS]
   */
  async loadDashboard(windowDays: number = DASHBOARD_WINDOW_DAYS): Promise<LearningDashboard> {
    const now: number = Date.now()
    const days: number = this.clampWindow(windowDays)
    const dashboard: LearningDashboard = createEmptyDashboard(days, now)
    const windowStartMs: number = startOfDayMs(now) - (days - 1) * DAY_MS

    const events: StarEventRow[] = await this.safeLoadEvents(windowStartMs)
    const enItems: LearningItem[] = await this.safeLoadLedger(DASH_SUBJECT_ENGLISH)
    const zhItems: LearningItem[] = await this.safeLoadLedger(DASH_SUBJECT_CHINESE)
    const mathTracks: MathTrackProgress[] = await this.safeLoadMathTracks()

    const itemCounts: Map<string, number> = new Map()
    const masteredCounts: Map<string, number> = new Map()
    const practicedCounts: Map<string, number> = new Map()
    // 条目数走 COUNT(*) 而不是 items.length：listItemsBySubject 有 500 上限，
    // 学得多的孩子会被少报。掌握数、实练数同理走 SQL 聚合。
    itemCounts.set(DASH_SUBJECT_ENGLISH, await this.safeLoadItemCount(DASH_SUBJECT_ENGLISH))
    itemCounts.set(DASH_SUBJECT_CHINESE, await this.safeLoadItemCount(DASH_SUBJECT_CHINESE))
    // 数学没有词汇台账，用「有几条轨道在往上走」由 mathTracks 表达，这里不填。
    masteredCounts.set(DASH_SUBJECT_ENGLISH, await this.safeLoadMasteredCount(DASH_SUBJECT_ENGLISH))
    masteredCounts.set(DASH_SUBJECT_CHINESE, await this.safeLoadMasteredCount(DASH_SUBJECT_CHINESE))
    practicedCounts.set(DASH_SUBJECT_ENGLISH, await this.safeLoadPracticedCount(DASH_SUBJECT_ENGLISH))
    practicedCounts.set(DASH_SUBJECT_CHINESE, await this.safeLoadPracticedCount(DASH_SUBJECT_CHINESE))

    const capsResult: SubjectCapabilityResult =
      buildSubjectCapabilitiesWithMeta(events, windowStartMs, itemCounts, masteredCounts, practicedCounts)
    const caps: SubjectCapability[] = capsResult.capabilities
    dashboard.lastActiveAt = capsResult.lastActiveAt

    dashboard.subjects = caps
    dashboard.daily = buildDailyPractice(events, days, now)
    dashboard.streakDays = computeStreakDays(dashboard.daily, now)
    dashboard.totalAccuracy = computeTotalAccuracy(caps)
    let total: number = 0
    for (let i = 0; i < caps.length; i++) {
      total += caps[i].practiceCount
    }
    dashboard.totalPractice = total
    dashboard.mathTracks = mathTracks
    dashboard.englishAxes = buildDimensionAxes(enItems, DASH_SUBJECT_ENGLISH)
    dashboard.chineseAxes = buildDimensionAxes(zhItems, DASH_SUBJECT_CHINESE)
    // 三科各自「真正练过」的题数（数学用 math_quiz_records，语文英语用 star_events 已含）
    dashboard.computedAt = now

    hilog.info(DOMAIN, TAG, `dashboard loaded: window=${days}d, events=${events.length}, ` +
      `en=${enItems.length}, zh=${zhItems.length}, tracks=${mathTracks.length}, total=${total}`)
    return dashboard
  }

  /** 窗口天数钳制（非法值回落到默认窗口） */
  private clampWindow(days: number): number {
    if (!Number.isFinite(days) || Number.isNaN(days) || days < 1) {
      return DASHBOARD_WINDOW_DAYS
    }
    const rounded: number = Math.floor(days)
    return rounded > DASHBOARD_MAX_WINDOW_DAYS ? DASHBOARD_MAX_WINDOW_DAYS : rounded
  }

  /**
   * 取窗口起点之后的星事件。
   * 起点取「自然日 0 点」，因此窗口边界日是完整的，不会漏掉当天更早的记录。
   * 查询走 idx_star_events_created_at 索引，7 天窗口的数据量很小。
   */
  private async safeLoadEvents(windowStartMs: number): Promise<StarEventRow[]> {
    try {
      const database = getDatabaseService()
      return await database.getStarEventsSince(windowStartMs)
    } catch (error) {
      hilog.warn(DOMAIN, TAG, `load events failed (empty): ${String(error)}`)
      const empty: StarEventRow[] = []
      return empty
    }
  }

  private async safeLoadLedger(subject: string): Promise<LearningItem[]> {
    try {
      // 上限取 500：看板只做维度聚合，不需要全量。
      // 单学科词量超过 500 时统计趋稳（每维 tries 已足够多），截断不影响结论。
      return await getLearningLedgerService().listItemsBySubject(subject, 500)
    } catch (error) {
      hilog.warn(DOMAIN, TAG, `load ledger(${subject}) failed (empty): ${String(error)}`)
      const empty: LearningItem[] = []
      return empty
    }
  }

  /** 学科台账条目数（走 COUNT(*)，不受 listItemsBySubject 的 500 上限影响） */
  private async safeLoadItemCount(subject: string): Promise<number> {
    try {
      return await getDatabaseService().countLedgerItemsBySubject(subject)
    } catch (error) {
      hilog.warn(DOMAIN, TAG, `load item count(${subject}) failed (0): ${String(error)}`)
      return 0
    }
  }

  /** 学科「真正被考过」的条目数（任一维 tries>0），与曝光条目数区分 */
  private async safeLoadPracticedCount(subject: string): Promise<number> {
    try {
      return await getDatabaseService().countLedgerPracticedBySubject(subject)
    } catch (error) {
      hilog.warn(DOMAIN, TAG, `load practiced count(${subject}) failed (0): ${String(error)}`)
      return 0
    }
  }

  private async safeLoadMasteredCount(subject: string): Promise<number> {
    try {
      return await getLearningLedgerService().getMasteredCount(subject)
    } catch (error) {
      hilog.warn(DOMAIN, TAG, `load mastered(${subject}) failed (0): ${String(error)}`)
      return 0
    }
  }

  /**
   * 数学 8 轨道进度。
   * getProgressSummary 内部已按「DB 进度行 → 画像推导」兜底，且单轨失败会返回初始等级，
   * 所以这里只防整体抛错。
   *
   * 关键：同时拉 math_quiz_records 的真实题数，标明哪些轨道的等级是真练出来的、
   * 哪些只是画像推导的起点（真实数据里 muldiv 是 Lv.10 但只有 1 道题）。
   */
  private async safeLoadMathTracks(): Promise<MathTrackProgress[]> {
    const tracks: MathTrackProgress[] = []
    try {
      const stats: MathQuizTrackStatRow[] = await this.safeLoadMathTrackStats()
      const byTrack: Map<string, MathQuizTrackStatRow> = new Map()
      for (let i = 0; i < stats.length; i++) {
        byTrack.set(stats[i].track, stats[i])
      }
      const summary: ChildProfileMathProgress[] = await getMathQuizHistoryService().getProgressSummary()
      for (let i = 0; i < summary.length; i++) {
        const item: ChildProfileMathProgress = summary[i]
        const spec = getLevelSpec(item.track as MathQuizTrack, item.level)
        const track = new MathTrackProgress()
        track.track = item.track
        track.label = getTrackLabel(item.track as MathQuizTrack)
        track.level = item.level
        track.maxLevel = getMaxLevel(item.track as MathQuizTrack)
        track.correctAtLevel = item.correct_at_level
        track.needed = item.needed
        track.levelLabel = spec !== null ? spec.label : ''
        const stat: MathQuizTrackStatRow | undefined = byTrack.get(item.track)
        track.practicedQuestions = stat !== undefined ? stat.questions : 0
        tracks.push(track)
      }
    } catch (error) {
      hilog.warn(DOMAIN, TAG, `load math tracks failed (empty): ${String(error)}`)
    }
    return tracks
  }

  private async safeLoadMathTrackStats(): Promise<MathQuizTrackStatRow[]> {
    try {
      return await getDatabaseService().getMathQuizTrackStats()
    } catch (error) {
      hilog.warn(DOMAIN, TAG, `load math track stats failed (empty): ${String(error)}`)
      const empty: MathQuizTrackStatRow[] = []
      return empty
    }
  }
}

export function getLearningDashboardService(): LearningDashboardService {
  return LearningDashboardService.getInstance()
}
