/**
 * LearningDashboardModels - 学习看板（家长端）数据模型 + 纯聚合函数
 *
 * 设计来源：家长在画像页想「一眼看出三科能力」，而现有 LearningProfilePage
 * 只有 23 维技能点 + 词汇台账计数，缺可视化。
 *
 * 数据事实（2026-12-04 核对代码后确认，勿凭想象改）：
 * - 数学：math_quiz_records 有逐题明细（轨道/等级/对错/首答），
 *   math_quiz_progress 有 8 条轨道当前等级。三科里粒度最细。
 * - 英语：learning_items(subject='en') 有认/听/读/写四维 tries+ok，四维齐全。
 * - 语文：learning_items(subject='zh') 只有认/写两维有真实数据
 *   （无听写工具，朗读未上线），故 ledgersDimensionsForSubject 只认这两维。
 *   强行按四维画雷达会多出两条恒 0 轴 —— 那是数据缺口，不是能力弱，
 *   所以本文件用 `dimensionAxisAvailable` 把「未测」和「考了 0 分」区分开。
 * - 三科共有：star_events（答对 1 星、答错 0 星），可反推每日练习量与正确率。
 *
 * 全部为纯数据/纯函数，不依赖 ArkUI 与数据库，可被 hypium 直接单测。
 */

import { LearningItem, LEDGER_DIMENSIONS, LEDGER_DIM_LISTEN, LEDGER_DIM_READ, LEDGER_DIM_RECOGNIZE,
  LEDGER_DIM_WRITE, dimensionCountsOf, ledgerDimensionsForSubject, skillDimensionLevel } from './LearningLedgerModels'
import { StarEventRow } from './StarEventModels'

/** 看板学科代号 */
export const DASH_SUBJECT_MATH: string = 'math'
export const DASH_SUBJECT_ENGLISH: string = 'en'
export const DASH_SUBJECT_CHINESE: string = 'zh'

/** 学科展示名 */
export function dashSubjectLabel(subject: string): string {
  if (subject === DASH_SUBJECT_MATH) {
    return '数学'
  }
  if (subject === DASH_SUBJECT_ENGLISH) {
    return '英语'
  }
  if (subject === DASH_SUBJECT_CHINESE) {
    return '语文'
  }
  return subject
}

/**
 * star_events.activity_type → 看板学科。
 *
 * 归属口径与组件/kids/KidsSubjectCatalog 的 activityTypes 对齐（那套决定「今日 N 题」），
 * 差异只有一处：map_* / geography_quiz 归「常识」而非语文 —— catalog 里已把地图从语文摘掉了。
 * 返回 '' = 不属于三科（小游戏、聊天答对等），不参与三科统计。
 *
 * 【重要】后半段兼容了 2026 年 6-11 月旧版本的 activity_type
 * （shape_* / vertical_arithmetic / pinyin_reading / chinese_literacy / math_level_game）。
 * 这些类型在当前代码里已不存在，但历史 star_events 里仍有 20+ 条真实记录。
 * 若丢弃，孩子 7 月和 11 月初练的图形、拼音就跟没练过一样。
 * 新增学科工具时，这里必须同步，否则看板会静默漏统计。
 */
export function dashSubjectOfActivity(activityType: string): string {
  if (activityType === 'math_quiz' || activityType === 'vertical_math') {
    return DASH_SUBJECT_MATH
  }
  if (activityType === 'english_quiz' || activityType === 'listening_quiz') {
    return DASH_SUBJECT_ENGLISH
  }
  if (activityType === 'english_roleplay') {
    return DASH_SUBJECT_ENGLISH
  }
  // picture_vocab 双语共用（mode=en / mode=zh），星星事件区分不了，
  // 按 catalog 口径归英语；语文的看图识字量走 learning_items 侧，不重复计。
  if (activityType === 'picture_vocab') {
    return DASH_SUBJECT_ENGLISH
  }
  if (activityType === 'pinyin_quiz' || activityType === 'chinese_quiz' ||
    activityType === 'hanzi_card' || activityType === 'pinyin_card' || activityType === 'picture_talk') {
    return DASH_SUBJECT_CHINESE
  }
  // handwriting_practice 中英通用（type=letter/number/chinese），星星侧无法分辨。
  // 归语文：中文书写是主要使用场景，且 letter 类练习量远小于汉字。
  if (activityType === 'handwriting_practice') {
    return DASH_SUBJECT_CHINESE
  }
  // ---- 以下为历史版本遗留类型（当前代码已无，但历史数据里真实存在）----
  // 旧图形套件（2026-11 提交 db25a2c）：数学图形认知
  if (activityType === 'shape_quiz' || activityType === 'shape_teach' || activityType === 'shape_puzzle') {
    return DASH_SUBJECT_MATH
  }
  // 旧竖式运算工具：数学
  if (activityType === 'vertical_arithmetic') {
    return DASH_SUBJECT_MATH
  }
  // 旧数学关卡游戏：数学
  if (activityType === 'math_level_game') {
    return DASH_SUBJECT_MATH
  }
  // 旧拼音朗读：语文（读音维度）
  if (activityType === 'pinyin_reading') {
    return DASH_SUBJECT_CHINESE
  }
  // 旧识字工具：语文
  if (activityType === 'chinese_literacy') {
    return DASH_SUBJECT_CHINESE
  }
  // 旧 3D 场景英语：英语
  if (activityType === 'room3d_english') {
    return DASH_SUBJECT_ENGLISH
  }
  return ''
}

/**
 * 该活动类型是否「有对错」——只有答对/答错之分的练习才配算正确率。
 *
 * 为什么必须区分（真实数据揭示的严重失真）：
 * 语文活动大多是「完成即授星」的完成型/讲解型（handwriting_practice 练完就 1 星、
 * hanzi_card 学完就 1 星、pinyin_card 点了去考就 1 星），本身没有答错的概念。
 * 若把这些也算进正确率，语文会显示 100% —— 真实数据里语文 14 次练习
 * 算出 100%，而孩子明明有很多只是「看完了」。这不叫正确率，叫完成率。
 *
 * 完成率仍有价值，但它跟正确率是两回事，混在一个数里会误导家长。
 */
export function isScoredActivity(activityType: string): boolean {
  if (activityType === 'math_quiz' || activityType === 'vertical_math') {
    return true
  }
  if (activityType === 'english_quiz' || activityType === 'listening_quiz' ||
    activityType === 'picture_vocab') {
    return true
  }
  if (activityType === 'pinyin_quiz' || activityType === 'chinese_quiz') {
    return true
  }
  // 历史类型：图形题 / 竖式 / 拼音朗读 有对错
  if (activityType === 'shape_quiz' || activityType === 'vertical_arithmetic' ||
    activityType === 'pinyin_reading') {
    return true
  }
  // handwriting_practice / hanzi_card / pinyin_card / picture_talk /
  // chinese_literacy / map_* ：完成型或讲解型，无对错
  return false
}

/** 单项学科能力快照 */
export class SubjectCapability {
  subject: string = ''
  /** 该学科最近 window 天内的练习次数（星星事件数） */
  practiceCount: number = 0
  /** 答对次数（stars>0 的事件数） */
  correctCount: number = 0
  /**
   * 有对错的练习次数（isScoredActivity 为真的事件数）。
   * accuracy 的分母必须是它，而不是 practiceCount —— 否则完成型活动
   * 会以「100% 正确」的身份稀释或抬高正确率。
   */
  scoredCount: number = 0
  /** 有对错的练习里答对的次数 */
  scoredCorrectCount: number = 0
  /** 累计星数 */
  stars: number = 0
  /** 正确率 0-1；无评分样本时返回 -1（UI 画「暂无」而非 0%） */
  accuracy: number = -1
  /** 涉及的条目/题型数（learning_items 行数或数学题数） */
  itemCount: number = 0
  /** 已掌握条目数（mastery=5） */
  masteredCount: number = 0
  /**
   * 有实质作答的条目数（任一维度 tries>0）。
   *
   * 真实数据里的关键区分：台账 280 条中绝大多数只是「曝光」（3D 场景里讲过这个词），
   * 从没被考过；有作答的只有 20 条左右。只报 itemCount 会让家长以为练了 176 个词，
   * 只报 masteredCount(=0) 又像什么都没学会。两者都不如实，故单独统计这个数。
   */
  practicedCount: number = 0
  /** 最近一次练习时间戳；0 = 从未练过 */
  lastPracticedAt: number = 0
}

/** 单维能力（雷达图一轴） */
export class DimensionAxis {
  dimension: string = ''
  label: string = ''
  /** 0-5；-1 = 该学科不考察此维度（画成空轴） */
  level: number = -1
  /** 该维度累计作答数，0 = 测过但没答过 → UI 提示「未测」 */
  tries: number = 0
  ok: number = 0
  /**
   * level = -1 时，该维度是「功能还没做」还是「只是没有题型」。
   * 语文的听（听写）、读（朗读）都是前者 —— UI 要写「未上线」而不是「未开」，
   * 免得家长以为是自己没给孩子练这个维度。
   */
  untestedButPlanned: boolean = false
}

/** 每日练习量（趋势柱） */
export class DailyPractice {
  /** 'YYYY-MM-DD' */
  ymd: string = ''
  /** 该日练习次数 */
  count: number = 0
  /** 该日答对次数 */
  correct: number = 0
  /** 周几短名：一/二/.../日 */
  weekdayLabel: string = ''
}

/** 数学单轨道进度（能力条） */
export class MathTrackProgress {
  track: string = ''
  label: string = ''
  level: number = 0
  /** 该轨道总等级数 */
  maxLevel: number = 0
  /** 本级已答对数 */
  correctAtLevel: number = 0
  /** 升级所需对数 */
  needed: number = 0
  /** 当前等级的人类可读目标，如「100 以内进位/退位」 */
  levelLabel: string = ''
  /**
   * 该轨道是否有真实的做过题数（math_quiz_records 行数）。
   *
   * 为什么必须有这个字段：当前等级可能来自「画像推导的起点」而不是实际作答。
   * 真实数据里 muldiv 显示 Lv.10 却只有 1 道题 —— 那是按孩子画像估算的起点。
   * 若不区分，家长会以为孩子乘法已经练到 10 级。
   */
  practicedQuestions: number = 0
}

/** 一条单轨记录汇总（服务层从 math_quiz_records 聚合出来，纯数据传参） */
export interface MathTrackStat {
  track: string
  /** 该轨道做过多少题 */
  questions: number
  /** 答对多少题 */
  correct: number
  /** 首答正确多少题 */
  firstTry: number
}

/** 整页看板数据 */
export class LearningDashboard {
  /** 统计窗口天数 */
  windowDays: number = 7
  /** 统计窗口起点（含） */
  windowStartMs: number = 0
  subjects: SubjectCapability[] = []
  /** 三科合计练习次数 */
  totalPractice: number = 0
  /** 三科合计正确率 -1 = 无样本 */
  totalAccuracy: number = -1
  /** 连续练习天数（含今天向前数） */
  streakDays: number = 0
  /** 近 windowDays 天每日练习量，按日期升序 */
  daily: DailyPractice[] = []
  /** 数学 8 轨道进度 */
  mathTracks: MathTrackProgress[] = []
  /** 英语四维 */
  englishAxes: DimensionAxis[] = []
  /** 语文实际考察维度的轴（认/写；听/读 也返回，level=-1 表示不考察） */
  chineseAxes: DimensionAxis[] = []
  /** 本次计算时间 */
  computedAt: number = 0
  /**
   * 全部历史最后一次练习时间（不限窗口）。
   *
   * 真实场景：孩子最后一次练习可能就在窗口外（真实数据里是 6 天前）。
   * 若不单独给这个数，家长看到「本期 0 次」会以为记录丢了，
   * 实际是「最近没练」。UI 必须能区分「没练过」和「最近没练」。
   */
  lastActiveAt: number = 0
}

export function createEmptyDashboard(windowDays: number, nowMs: number): LearningDashboard {
  const dashboard = new LearningDashboard()
  dashboard.windowDays = windowDays
  dashboard.windowStartMs = startOfDayMs(nowMs) - (windowDays - 1) * DAY_MS
  dashboard.computedAt = nowMs
  const subjects: string[] = [DASH_SUBJECT_MATH, DASH_SUBJECT_ENGLISH, DASH_SUBJECT_CHINESE]
  const caps: SubjectCapability[] = []
  for (let i = 0; i < subjects.length; i++) {
    const cap = new SubjectCapability()
    cap.subject = subjects[i]
    caps.push(cap)
  }
  dashboard.subjects = caps
  return dashboard
}

export const DAY_MS: number = 24 * 60 * 60 * 1000

/** 本地自然日 0 点 */
export function startOfDayMs(ms: number): number {
  const date = new Date(ms)
  date.setHours(0, 0, 0, 0)
  return date.getTime()
}

/** 本地自然日 'YYYY-MM-DD'（与 DateFormatUtils.formatYMD 同口径，此处避免跨层依赖） */
export function ymdOf(ms: number): string {
  const date = new Date(ms)
  const year: number = date.getFullYear()
  const month: string = (date.getMonth() + 1).toString().padStart(2, '0')
  const day: string = date.getDate().toString().padStart(2, '0')
  return `${year}-${month}-${day}`
}

const WEEKDAY_SHORT: string[] = ['日', '一', '二', '三', '四', '五', '六']

/**
 * 把 star_events 聚合成每日练习量（按自然日，窗口内）。
 * 只有三科相关活动计入；小游戏 / 聊天答对不计（它们不代表学科能力）。
 */
export function buildDailyPractice(events: StarEventRow[], windowDays: number, nowMs: number): DailyPractice[] {
  const result: DailyPractice[] = []
  const todayStart: number = startOfDayMs(nowMs)
  const indexByYmd: Map<string, number> = new Map()
  for (let i = 0; i < windowDays; i++) {
    const dayStart: number = todayStart - (windowDays - 1 - i) * DAY_MS
    const row = new DailyPractice()
    row.ymd = ymdOf(dayStart)
    row.weekdayLabel = WEEKDAY_SHORT[new Date(dayStart).getDay()]
    indexByYmd.set(row.ymd, result.length)
    result.push(row)
  }
  const windowStart: number = todayStart - (windowDays - 1) * DAY_MS
  for (let i = 0; i < events.length; i++) {
    const event = events[i]
    if (dashSubjectOfActivity(event.activityType) === '') {
      continue
    }
    if (event.createdAt < windowStart) {
      continue
    }
    const index: number | undefined = indexByYmd.get(ymdOf(event.createdAt))
    if (index === undefined) {
      continue
    }
    result[index].count += 1
    if (event.stars > 0) {
      result[index].correct += 1
    }
  }
  return result
}

/**
 * 三科能力快照（星星侧：练习量 / 正确率 / 星数 / 最近练习时间）。
 * ledgerItemCounts: 各学科台账条目数；ledgerMasteredCounts: mastery=5 数；
 * ledgerPracticedCounts: 有实质作答的条目数（任一维 tries>0）。数学三项都不传（无台账）。
 *
 * lastActiveAt 通过 out 参数回传：它是「全部历史」的最后一次练习，
 * 与各科 lastPracticedAt（仅窗口内）不同口径，UI 需要它来区分
 * 「从没练过」和「最近没练」（真实数据里孩子最后一次练习在 6 天前）。
 */
export class SubjectCapabilityResult {
  capabilities: SubjectCapability[] = []
  lastActiveAt: number = 0
}

export function buildSubjectCapabilities(events: StarEventRow[], windowStartMs: number,
  ledgerItemCounts: Map<string, number>, ledgerMasteredCounts: Map<string, number>,
  ledgerPracticedCounts: Map<string, number> = new Map()): SubjectCapability[] {
  const result: SubjectCapabilityResult =
    buildSubjectCapabilitiesWithMeta(events, windowStartMs, ledgerItemCounts, ledgerMasteredCounts,
      ledgerPracticedCounts)
  return result.capabilities
}

export function buildSubjectCapabilitiesWithMeta(events: StarEventRow[], windowStartMs: number,
  ledgerItemCounts: Map<string, number>, ledgerMasteredCounts: Map<string, number>,
  ledgerPracticedCounts: Map<string, number> = new Map()): SubjectCapabilityResult {
  let lastActiveAt: number = 0
  const caps: SubjectCapability[] = []
  const subjects: string[] = [DASH_SUBJECT_MATH, DASH_SUBJECT_ENGLISH, DASH_SUBJECT_CHINESE]
  for (let i = 0; i < subjects.length; i++) {
    const cap = new SubjectCapability()
    cap.subject = subjects[i]
    cap.itemCount = ledgerItemCounts.get(subjects[i]) ?? 0
    cap.masteredCount = ledgerMasteredCounts.get(subjects[i]) ?? 0
    cap.practicedCount = ledgerPracticedCounts.get(subjects[i]) ?? 0
    caps.push(cap)
  }
  for (let i = 0; i < events.length; i++) {
    const event = events[i]
    const subject: string = dashSubjectOfActivity(event.activityType)
    if (subject === '') {
      continue
    }
    let cap: SubjectCapability | null = null
    for (let j = 0; j < caps.length; j++) {
      if (caps[j].subject === subject) {
        cap = caps[j]
        break
      }
    }
    if (cap === null) {
      continue
    }
    if (event.createdAt >= windowStartMs) {
      cap.practiceCount += 1
      if (event.stars > 0) {
        cap.correctCount += 1
      }
      // 正确率只统计有对错的活动；完成型活动不进分母
      if (isScoredActivity(event.activityType)) {
        cap.scoredCount += 1
        if (event.stars > 0) {
          cap.scoredCorrectCount += 1
        }
      }
    }
    cap.stars += event.stars
    if (event.createdAt > cap.lastPracticedAt) {
      cap.lastPracticedAt = event.createdAt
    }
    if (event.createdAt > lastActiveAt) {
      lastActiveAt = event.createdAt
    }
  }
  for (let i = 0; i < caps.length; i++) {
    const cap = caps[i]
    cap.accuracy = cap.scoredCount > 0 ? cap.scoredCorrectCount / cap.scoredCount : -1
  }
  const out = new SubjectCapabilityResult()
  out.capabilities = caps
  out.lastActiveAt = lastActiveAt
  return out
}

/**
 * 台账 → 某学科的四维轴。
 *
 * 关键区分：level = -1 表示「该学科不考察此维度」（语文的听/读），
 * level = 0 表示「考察了但孩子还没测过」。两者在 UI 上必须画得不一样，
 * 否则家长会误以为孩子「听」是 0 分。
 *
 * 聚合口径：按维度把所有条目的 (ok, tries) 求和后再算 level，
 * 而不是对每条的 level 取平均 —— 后者会让「只练过 1 次的词」和
 * 「练过 20 次的词」权重相同，反映不出整体水平。
 */
export function buildDimensionAxes(items: LearningItem[], subject: string): DimensionAxis[] {
  const candidates: string[] = ledgerDimensionsForSubject(subject)
  const axes: DimensionAxis[] = []
  for (let i = 0; i < LEDGER_DIMENSIONS.length; i++) {
    const dim: string = LEDGER_DIMENSIONS[i]
    const axis = new DimensionAxis()
    axis.dimension = dim
    axis.label = dimensionAxisLabel(dim)
    if (candidates.indexOf(dim) < 0) {
      axis.level = -1
      // 语文的听/读：工具没上线，如实标注，别让家长以为是孩子没练
      axis.untestedButPlanned = subject === 'zh' &&
        (dim === LEDGER_DIM_LISTEN || dim === LEDGER_DIM_READ)
      axes.push(axis)
      continue
    }
    let ok: number = 0
    let tries: number = 0
    for (let j = 0; j < items.length; j++) {
      const counts = dimensionCountsOf(items[j], dim)
      ok += counts.ok
      tries += counts.tries
    }
    axis.ok = ok
    axis.tries = tries
    axis.level = skillDimensionLevel(ok, tries)
    axes.push(axis)
  }
  return axes
}

function dimensionAxisLabel(dimension: string): string {
  if (dimension === LEDGER_DIM_RECOGNIZE) {
    return '认'
  }
  if (dimension === LEDGER_DIM_LISTEN) {
    return '听'
  }
  if (dimension === LEDGER_DIM_READ) {
    return '读'
  }
  if (dimension === LEDGER_DIM_WRITE) {
    return '写'
  }
  return dimension
}

/**
 * 连续练习天数：从今天（或昨天）向前数，每天至少 1 次三科练习。
 * 今天还没练不算断 —— 孩子今天还没开始不代表习惯断了，此时从昨天起算。
 *
 * 按 ymd 精确定位今天，而不是假定末位就是今天：跨零点重建窗口、
 * 或调用方传入的 nowMs 与建 daily 时不同，末位都可能不是今天。
 */
export function computeStreakDays(daily: DailyPractice[], nowMs: number): number {
  if (daily.length === 0) {
    return 0
  }
  const todayYmd: string = ymdOf(nowMs)
  let startIndex: number = -1
  for (let i = daily.length - 1; i >= 0; i--) {
    if (daily[i].ymd === todayYmd) {
      startIndex = i
      break
    }
  }
  if (startIndex < 0) {
    // 窗口里没有今天（异常入参）→ 用末位当「最近一天」
    startIndex = daily.length - 1
  } else if (daily[startIndex].count <= 0) {
    // 今天还没练 → 从昨天起算
    startIndex -= 1
  }
  let streak: number = 0
  for (let i = startIndex; i >= 0; i--) {
    if (daily[i].count <= 0) {
      break
    }
    streak += 1
  }
  return streak
}

/** 三科合计正确率；无评分样本时返回 -1 */
export function computeTotalAccuracy(caps: SubjectCapability[]): number {
  let count: number = 0
  let correct: number = 0
  for (let i = 0; i < caps.length; i++) {
    count += caps[i].scoredCount
    correct += caps[i].scoredCorrectCount
  }
  return count > 0 ? correct / count : -1
}

/** React 高度百分比（0-100），供柱状图/进度条使用；空样本给 0 */
export function ratioPercent(value: number, total: number): number {
  if (total <= 0 || value <= 0) {
    return 0
  }
  const pct: number = (value / total) * 100
  return pct > 100 ? 100 : pct
}

/** 把 0-5 的 level 换算成 0-100 的进度百分比 */
export function levelPercent(level: number, maxLevel: number): number {
  if (maxLevel <= 0 || level <= 0) {
    return 0
  }
  const pct: number = (level / maxLevel) * 100
  return pct > 100 ? 100 : pct
}

/**
 * 维度覆盖度：该学科真正被考到（tries>0）的维度占比。
 *
 * 真实数据里这是最该给家长看的一个数：
 * 英语四维中 write 一次没考过、语文只考过「写」一次 —— 号称「四维能力」
 * 但实际只测了一两维。只看雷达图会以为面面俱到，看这个数才知道覆盖面。
 * 返回 -1 = 该学科没有考察维度（异常）；0 = 一维都没测。
 */
export function dimensionCoverageRatio(axes: DimensionAxis[]): number {
  let examined: number = 0
  let tested: number = 0
  for (let i = 0; i < axes.length; i++) {
    if (axes[i].level < 0) {
      continue
    }
    examined += 1
    if (axes[i].tries > 0) {
      tested += 1
    }
  }
  if (examined === 0) {
    return -1
  }
  return tested / examined
}
