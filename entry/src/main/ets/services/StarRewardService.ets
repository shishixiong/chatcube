/**
 * 星星奖励服务
 *
 * 为数学题/英语题/数字华容道三块可评分卡片提供星星奖励:
 * - 计算公式集中在 computeStars (纯函数, 易测试)
 * - 写入 SQLite star_events 表
 * - 同步 AppUiState.todayStarSummary (顶层小卡) 与 lastStarGrant (即时浮层)
 * - 递增 starEarnedTick 触发 ChatPage 浮层
 *
 * 与 ChildProfileService / child_profile 工具完全正交——本服务不参与 AI 推理。
 */

import { getDatabaseService, DatabaseService } from './DatabaseService'
import {
  LastStarGrant,
  RecordStarEventResult,
  StarActivityType,
  StarEventInsert,
  StarEventRow,
  StarTypeBucket,
  TodayStarSummary,
  createEmptyTodayStarSummary,
  getBucketFromSummary,
  STAR_ACTIVITY_TYPES
} from '../models/StarEventModels'
import { getAppUiState, setAppUiStateValue } from '../state/AppUiState'
import { AppStorageKeys } from '../config/AppStorageKeys'
import { getStartOfMonthMs } from '../utils/DateFormatUtils'
import { computeMusicEarStars } from '../utils/MusicEarLogic'
import { computeChainFactoryStars } from '../utils/ChainFactoryLogic'
import { computeWhackAMoleStars } from '../utils/WhackAMoleLogic'
import { computeBubbleShooterStars } from '../utils/BubbleShooterLogic'
import { computeRoleplayStars } from '../utils/RoleplayValidation'
import { hilog } from '@kit.PerformanceAnalysisKit'

const DOMAIN = 0x0000
const TAG = 'StarRewardService'

const DIFFICULTY_STARS: Record<number, number> = {
  2: 1,
  3: 2,
  4: 3,
  5: 5
}

function getStartOfTodayMs(): number {
  const now = new Date()
  now.setHours(0, 0, 0, 0)
  return now.getTime()
}

export interface RecordStarEventInput {
  activityType: StarActivityType
  payloadJson: string
  toolCallId: string
  sessionId: string
}

export class StarRewardService {
  private static instance: StarRewardService | null = null
  private database: DatabaseService

  private constructor() {
    this.database = getDatabaseService()
  }

  static getInstance(): StarRewardService {
    if (StarRewardService.instance === null) {
      StarRewardService.instance = new StarRewardService()
    }
    return StarRewardService.instance
  }

  /**
   * 纯计算: 根据 activityType 与 payload 计算应得星星数
   * - math_quiz / english_quiz: correct=true → 1, 否则 0
   * - number_puzzle: completed=false → 0; 否则按 difficulty 2→1, 3→2, 4→3, 5→5
   * - handwriting_practice: completed=true → 1, 否则 0
   * - 任何解析失败 / 边界外值 → 0
   */
  computeStars(activityType: string, payload: Record<string, Object>): number {
    if (activityType === 'math_quiz' || activityType === 'english_quiz') {
      const correct = payload['correct']
      return correct === true ? 1 : 0
    }
    if (activityType === 'number_puzzle') {
      const completed = payload['completed']
      if (completed !== true) {
        return 0
      }
      const difficulty = (payload['difficulty'] as number) ?? 0
      return DIFFICULTY_STARS[difficulty] ?? 0
    }
    if (activityType === 'handwriting_practice') {
      const completed = payload['completed']
      return completed === true ? 1 : 0
    }
    if (activityType === 'categorization') {
      const completed = payload['completed']
      if (completed !== true) {
        return 0
      }
      const correct = (payload['correct'] as number) ?? 0
      const total = (payload['total'] as number) ?? 0
      if (total <= 0 || correct < total) {
        return 1
      }
      const difficulty = (payload['difficulty'] as number) ?? 0
      return DIFFICULTY_STARS[difficulty] ?? 1
    }
    if (activityType === 'maze') {
      const completed = payload['completed']
      if (completed !== true) {
        return 0
      }
      // 走迷宫 v3: 按表现评级 1-3 星(星级由 MazeCard 胜利时按 par 步数+胡萝卜计算)
      const rating = (payload['stars'] as number) ?? 1
      return Math.min(3, Math.max(1, rating))
    }
    if (activityType === 'sudoku') {
      const completed = payload['completed']
      if (completed !== true) {
        return 0
      }
      // 数独: 按难度授予 milestone 星 (镜像 number_puzzle 的 1/2/3/5 体系, 5 级梯度版)
      const difficulty = (payload['difficulty'] as number) ?? 0
      const SUDOKU_DIFFICULTY_STARS: Record<number, number> = {
        1: 1,
        2: 2,
        3: 3,
        4: 5,
        5: 7
      }
      return SUDOKU_DIFFICULTY_STARS[difficulty] ?? 1
    }
    if (activityType === 'chat_correct') {
      return 1
    }
    if (activityType === 'picture_vocab') {
      const correct = payload['correct']
      return correct === true ? 1 : 0
    }
    if (activityType === 'listening_quiz') {
      const correct = payload['correct']
      return correct === true ? 1 : 0
    }
    if (activityType === 'pinyin_quiz') {
      const correct = payload['correct']
      return correct === true ? 1 : 0
    }
    if (activityType === 'matching_pairs') {
      const completed = payload['completed']
      if (completed !== true) {
        return 0
      }
      // 连一连: 镜像 categorization——全对 (mistakes=0) 按难度授星, 有失误 1 星, 放弃 0 星。
      // 用本地映射 {1:1, 2:2, 3:3} (全局 DIFFICULTY_STARS 只有 2-5 键)。
      const mistakes = (payload['mistakes'] as number) ?? -1
      if (mistakes !== 0) {
        return 1
      }
      const difficulty = (payload['difficulty'] as number) ?? 0
      const MATCHING_DIFFICULTY_STARS: Record<number, number> = {
        1: 1,
        2: 2,
        3: 3
      }
      return MATCHING_DIFFICULTY_STARS[difficulty] ?? 1
    }
    if (activityType === 'memory_match') {
      const completed = payload['completed']
      if (completed !== true) {
        return 0
      }
      // 记忆翻牌: 难度定基数 1-5 星, 步数效率评级 (1-3 星) 调节——
      // 3 星评价拿满额, 2 星评价减 1 (最低 1), 1 星评价给 1 星。放弃 0 星。
      const difficulty = (payload['difficulty'] as number) ?? 0
      const rating = (payload['rating'] as number) ?? 1
      const MEMORY_DIFFICULTY_STARS: Record<number, number> = {
        1: 1,
        2: 2,
        3: 3,
        4: 4,
        5: 5
      }
      const base = MEMORY_DIFFICULTY_STARS[difficulty] ?? 1
      if (rating >= 3) {
        return base
      }
      if (rating === 2) {
        return Math.max(1, base - 1)
      }
      return 1
    }
    if (activityType === 'hanzi_card') {
      // 汉字小课堂 (讲解型): 只有点「跟着写一遍」(next_action=practice) 才授星,
      // 与数学讲解板 math_teach 不授星的口径保持一致——「看了」不等于「学会了」。
      // 老客户端回执无 next_action 字段时按 completed 兼容, 避免历史会话全部 0 星。
      const completed = payload['completed']
      if (completed !== true) {
        return 0
      }
      const action = payload['next_action']
      if (action === undefined || action === '') {
        return 1
      }
      return action === 'practice' ? 1 : 0
    }
    if (activityType === 'snake_game') {
      const completed = payload['completed']
      if (completed !== true) {
        return 0
      }
      // 贪吃蛇(目标果子制)星级规则 (2026-11-19 调整):
      //   通关: 难度1/2 给 2 星, 难度3 给 3 星
      //   未通关: 吃满 4 颗给 1 星, 不足 4 颗 0 星
      // 调整原因: 原规则要求吃到目标的一半 (难度2 = 6 颗) 才给参与星, 对 6-7 岁
      // 孩子门槛偏高; 12 颗通关本身已是有难度的目标, 参与星应当更早兑现。
      // 「4 颗」是三档统一的固定门槛 (不按目标比例换算), 让孩子记一条规则就够。
      // 注: 难度3 目标 16 颗, 4 颗 = 1/4 即可拿星, 门槛偏松是已知的取舍 ——
      // 保留 3 星上限作为「真的打穿」的激励, 不让参与星成为终点。
      if (payload['won'] === true) {
        const difficulty = (payload['difficulty'] as number) ?? 1
        return difficulty >= 3 ? 3 : 2
      }
      const eaten = (payload['apples_eaten'] as number) ?? 0
      const target = (payload['target_fruits'] as number) ?? 0
      // target 缺失时退回旧口径 (给 1 星), 兼容历史 payload
      if (target <= 0) {
        return 1
      }
      return eaten >= 4 ? 1 : 0
    }
    if (activityType === 'pinyin_card') {
      // 拼音小课堂 (讲解型): 只有点「去考一考」(next_action=quiz) 才授星。
      // 讲了就必须考, 这个星是对「答应去考」的即时鼓励, 不是对「听了一遍」的奖励。
      const completed = payload['completed']
      if (completed !== true) {
        return 0
      }
      const action = payload['next_action']
      if (action === undefined || action === '') {
        return 1
      }
      return action === 'quiz' ? 1 : 0
    }
    if (activityType === 'picture_talk') {
      // 看图说话 (表达型): 完成一次表达即授星
      const completed = payload['completed']
      return completed === true ? 1 : 0
    }
    if (activityType === 'chinese_quiz') {
      // 语文小练习 (练习型): 答对授星, 答错 0
      const correct = payload['correct']
      return correct === true ? 1 : 0
    }
    if (activityType === 'map_card') {
      // 中国地图小课堂 (讲解型): 完成探索提交即授星（hanzi_card 同款）
      const completed = payload['completed']
      return completed === true ? 1 : 0
    }
    if (activityType === 'map_quiz') {
      // 中国地图出题 (练习型): 答对授星，答错/自评未过 0
      const correct = payload['correct']
      return correct === true ? 1 : 0
    }
    if (activityType === 'map_puzzle') {
      // 中国地图拼图 (练习型): 没拼完 0; 拼完按错误次数 3/2/1（卡片已算好放 payload.stars）
      const completed = payload['completed']
      if (completed !== true) {
        return 0
      }
      const stars = (payload['stars'] as number) ?? 1
      return Math.min(3, Math.max(1, Math.floor(stars)))
    }
    if (activityType === 'vertical_math') {
      // 竖式练习 (练习型): 按答对题数授星, 1 题对 1 星, 封顶 5 (一卡最多 10 题, 防刷星)
      const correctCount = (payload['correct_count'] as number) ?? 0
      return Math.min(5, Math.max(0, Math.floor(correctCount)))
    }
    if (activityType === 'chain_factory') {
      // 连锁反应工厂：难度定基数（1/2/3/5），撞门失败次数扣减，最低 1 星。
      // 与 memory_match「难度定基数 + 效率调节」同构，复用项目已建立的语义。
      // 未通关（点「玩够了」退出）= 0 星。
      const completed = payload['completed']
      if (completed !== true) {
        return 0
      }
      const difficulty = (payload['difficulty'] as number) ?? 1
      const fails = (payload['fails'] as number) ?? 0
      return computeChainFactoryStars(difficulty, fails)
    }
    if (activityType === 'whack_a_mole') {
      // 开心打地鼠：未完成（点「玩够了」但一局没打完）0 星；完整打完一局保底 1 星，
      // 得分达到难度二档/三档给 2/3 星。公式与卡片结算页共用 computeWhackAMoleStars。
      if (payload['completed'] !== true) {
        return 0
      }
      const difficulty = (payload['difficulty'] as number) ?? 1
      const score = (payload['score'] as number) ?? 0
      return computeWhackAMoleStars(difficulty, score)
    }
    if (activityType === 'bubble_shooter') {
      // 泡泡龙：难度统一，每通过一关 1 颗星；放弃/未通关 0 颗。
      // 一次 session 内通过的关数在 rounds_won 里。与卡片共用 computeBubbleShooterStars。
      const completed = payload['completed']
      if (completed !== true) {
        return 0
      }
      const roundsWon = (payload['rounds_won'] as number) ?? 0
      return computeBubbleShooterStars(true, roundsWon)
    }
    if (activityType === 'robot_coder') {
      // 机器人编程：本会话每关按「一次成功且最优 / ≤2 次运行 / 其余」给 1-3 星，
      // 卡片用 computeRobotCoderStars 逐关计算并汇总到 stars_total。
      if (payload['completed'] !== true) {
        return 0
      }
      const total = (payload['stars_total'] as number) ?? 0
      return Math.max(0, Math.floor(total))
    }
    if (activityType === 'music_ear') {
      // 音符小耳朵 (练习型): 未完成 0 星; 首答正确率 >= 80% 按难度 2/3 星, 否则 1 星参与。
      // 公式与卡片结算页共用 computeMusicEarStars, 避免两处漂移。
      if (payload['completed'] !== true) {
        return 0
      }
      return computeMusicEarStars(
        (payload['difficulty'] as number) ?? 1,
        (payload['total'] as number) ?? 5,
        (payload['first_try_correct'] as number) ?? 0
      )
    }
    if (activityType === 'english_roleplay') {
      // 英语小剧场 (情景对话任务): 未完成/提前退出 0 星; 完成保底 1 星,
      // 3/4 首答正确 2 星, 全部首答正确且没用提示 3 星。公式与卡片结算共用。
      if (payload['completed'] !== true) {
        return 0
      }
      return computeRoleplayStars(
        (payload['rounds_total'] as number) ?? 4,
        (payload['first_try_correct'] as number) ?? 0,
        (payload['hints_used'] as number) ?? 0
      )
    }
    return 0
  }

  /**
   * 核心入口: 被 ToolExecutionService 在 math/english/puzzle 三个 handler 末尾调用
   *
   * 副作用:
   * 1. 写一行 star_events (含 0 颗事件)
   * 2. 更新 AppUiState.todayStarSummary (UI 顶层小卡自动响应)
   * 3. 设置 AppUiState.lastStarGrant 并递增 starEarnedTick (ChatPage 浮层)
   *
   * 失败策略: 写库失败时静默 + log, 不影响主流程 (AI 拿到 result 后继续对话)
   */
  async recordEvent(input: RecordStarEventInput): Promise<RecordStarEventResult> {
    let payload: Record<string, Object> = {}
    let parseError = ''
    try {
      payload = JSON.parse(input.payloadJson) as Record<string, Object>
    } catch (error) {
      parseError = String(error)
      hilog.warn(DOMAIN, TAG, `Failed to parse payload JSON: ${parseError}`)
    }

    const stars = this.computeStars(input.activityType, payload)
    const now = Date.now()
    const skillKey = (payload['skill_key'] as string) ?? ''

    const insert: StarEventInsert = {
      createdAt: now,
      activityType: input.activityType,
      stars: stars,
      toolCallId: input.toolCallId,
      sessionId: input.sessionId,
      skillKey: skillKey,
      metadataJson: parseError !== '' ? `parse_error: ${parseError}` : ''
    }
    const rowId = await this.database.insertStarEvent(insert)
    if (rowId < 0) {
      hilog.warn(DOMAIN, TAG, `insertStarEvent returned -1, skipping UI update`)
      const failResult: RecordStarEventResult = { stars: stars }
      return failResult
    }

    // 同步顶层状态 (顶层小卡响应式更新)
    const updated = await this.refreshTodaySummaryInState()
    // 即时浮层信号
    const grant: LastStarGrant = {
      stars: stars,
      activityType: input.activityType,
      createdAt: now
    }
    setAppUiStateValue(AppStorageKeys.STAR_LAST_GRANT, JSON.stringify(grant))
    // 用递增 tick 触发 ChatPage 观察器
    const currentTick = getAppUiState().starEarnedTick
    setAppUiStateValue(AppStorageKeys.STAR_EARNED_TICK, currentTick + 1)
    hilog.info(DOMAIN, TAG, `Recorded star event: type=${input.activityType}, stars=${stars}, total=${updated.total}`)
    const successResult: RecordStarEventResult = { stars: stars }
    return successResult
  }

  /**
   * 启动时预热: 把今日 summary 一次性算好写入 AppUiState
   * 调用时机: EntryAbility.initializeServices 末尾
   */
  async ensureLoaded(): Promise<void> {
    try {
      await this.refreshTodaySummaryInState()
      hilog.info(DOMAIN, TAG, 'ensureLoaded completed')
    } catch (error) {
      hilog.error(DOMAIN, TAG, `ensureLoaded failed: ${JSON.stringify(error)}`)
    }
  }

  /**
   * 拉取今日所有事件 + 聚合, 同时把结果回写 AppUiState.todayStarSummary
   */
  async refreshTodaySummaryInState(): Promise<TodayStarSummary> {
    const summary = await this.getTodaySummary()
    setAppUiStateValue(AppStorageKeys.STAR_TODAY_SUMMARY, JSON.stringify(summary))
    setAppUiStateValue(AppStorageKeys.STAR_TODAY_LOADED, true)
    return summary
  }

  /**
   * 从 DB 拉今日事件, 在内存中聚合 (不写状态, 纯查询)
   */
  async getTodaySummary(): Promise<TodayStarSummary> {
    const startMs = getStartOfTodayMs()
    const events = await this.database.getStarEventsSince(startMs)
    return this.aggregateEvents(events)
  }

  /**
   * 取今日事件列表 (按 createdAt 升序, 供明细页渲染)
   */
  async getTodayEvents(): Promise<StarEventRow[]> {
    const startMs = getStartOfTodayMs()
    return await this.database.getStarEventsSince(startMs)
  }

  /**
   * 取指定年月的所有星事件 (1≤month≤12, 含 startMs 不含 endMs)
   * - 用于日历视图按月分页; month=13 自动回卷到次年 1 月
   * - 走 idx_star_events_created_at 索引, 性能优于 getStarEventsSince(0) + 客户端过滤
   */
  async getMonthStarEvents(year: number, month: number): Promise<StarEventRow[]> {
    const startMs = getStartOfMonthMs(year, month)
    const endMs = getStartOfMonthMs(year, month + 1)
    return await this.database.getStarEventsInRange(startMs, endMs)
  }

  /**
   * 取全部历史星事件的累计星星总数
   * - MVP 阶段走 client-side 聚合: getStarEventsSince(0) + aggregateEvents
   * - 长生命周期用户后续可切 SQL SUM(stars) 单值查询
   */
  async getAllTimeStarTotal(): Promise<number> {
    const events = await this.database.getStarEventsSince(0)
    const summary = this.aggregateEvents(events)
    return summary.total
  }

  /**
   * 取 sinceMs (含) 之后的星星总数——儿童主屏「本周 +N」徽章用
   * (sinceMs = getStartOfWeekMs(Date.now()))。查询失败由调用方兜底为 0。
   */
  async getStarsSinceMs(sinceMs: number): Promise<number> {
    const events = await this.database.getStarEventsSince(sinceMs)
    const summary = this.aggregateEvents(events)
    return summary.total
  }

  /**
   * 可用余额 = 累计获得 − 累计兑换（spec §4.3）。
   * 兑换流水独立存 gift_redemptions 表，不写 star_events（避开 10 处漂移点）。
   * 负数余额没有意义，防御性钳到 0（数据异常时可见 0 而非负数）。
   */
  async getStarBalance(): Promise<number> {
    const earned = await this.getAllTimeStarTotal()
    const redeemed = await this.database.getRedeemedStarsTotal()
    return Math.max(0, earned - redeemed)
  }

  private aggregateEvents(events: StarEventRow[]): TodayStarSummary {
    const summary = createEmptyTodayStarSummary()
    for (let i = 0; i < events.length; i++) {
      const event = events[i]
      const type = event.activityType as StarActivityType
      // 跳过非 StarActivityType 联合的未知类型（如旧版本数据库中的脏数据）
      if (STAR_ACTIVITY_TYPES.indexOf(type) < 0) {
        continue
      }
      const bucket: StarTypeBucket = getBucketFromSummary(summary, type)
      bucket.count += 1
      if (event.stars > 0) {
        bucket.stars += event.stars
        summary.total += event.stars
      }
    }
    return summary
  }
}

export function getStarRewardService(): StarRewardService {
  return StarRewardService.getInstance()
}
