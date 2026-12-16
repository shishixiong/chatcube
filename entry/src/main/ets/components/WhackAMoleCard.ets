/**
 * WhackAMoleCard - 开心打地鼠互动卡片（儿童绘本风）
 *
 * 参考 ~/mygame/dishu/打地鼠.html 的机制（3×3 洞、限时计分、连击奖励、黄金/钻石/盲盒地鼠、
 * 扣分物），按 5-8 岁重新设计了难度、安全性与整套 UI：
 * - 天空 + 草地 + 太阳/云朵的花园场景，Canvas 手绘地鼠（普通/黄金/钻石/盲盒/彩虹/小刺猬）
 * - 【欢乐元素】彩虹地鼠 → 触发 6 秒「欢乐时间」：双倍得分 + 立即加时 3 秒 + 彩带飘落 + 彩虹横幅
 * - 【欢乐元素】飘落云朵：参考页的 +5s 云朵（每局最多 3 朵，从左飘到右 8 秒），点中立即加时 5 秒，
 *   只加时间不加分 —— 与彩虹地鼠的「欢乐时间」是两条独立加时线
 * - 【排行榜】按难度分组前 5 名（分数降序、同分先到先排），奖牌 🥇🥈🥉；名字取孩子画像昵称
 *   （没填就用「小勇士」）；落 Preferences，入口在开始页与结算页的「🏆 排行榜」按钮
 * - 参考里的「地雷」改为「小刺猬」：不爆炸不吓人，只是不能点（点了 -10 分并中断连击）
 * - 难度 3 档：1=慢慢来(40s,5-6岁) 2=正常打(45s,6-7岁) 3=眼疾手快(50s,7-8岁)
 * - 星级：完整玩完一局（得分 > 0）保底 1 星，得分达二档/三档给 2/3 星；公式与
 *   StarRewardService 共用 computeWhackAMoleStars（utils/WhackAMoleLogic.ets）
 *
 * 交互模型：
 * - 全屏 sheet（largeSize=true）里玩，气泡里只是一张入口横幅（MessageBubble 挂载）
 * - 结算走「单独玩 session 模型」（镜像 SnakeCard / ChainFactoryCard）：一局结束不提交，
 *   累计进本次 session 弹「再来一局 / 玩够了」；只有点「玩够了」、放弃链、或卡片销毁时才
 *   提交一次回执，取最好一局作为主字段。原因：一旦提交 approvalState 变 answered，
 *   入口横幅就从消息流消失，单独玩的孩子会直接失去游戏。
 * - 最佳得分按难度持久化（whack_a_mole_best_score_<difficulty>，bestLoaded 竞态守卫镜像
 *   SnakeCard / MemoryMatchCard）
 * - 音效不做（与 SnakeCard 一致），用粒子 / 飘字 / 挤压动画 / 彩带补足反馈
 *
 * aboutToAppear 做防御性难度 clamp（双保险, 历史消息渲染不经 handler）。
 */

import { ToolCall } from '../models/ChatModels'
import { getPreferencesService, PreferenceKeys } from '../services/PreferencesService'
import { ServiceRegistry } from '../services/ServiceRegistry'
import { AppStorageKeys } from '../config/AppStorageKeys'
import { buildWhackAMoleOpeningSpeech } from '../utils/WhackAMoleSpeech'
import {
  WAM_HOLE_COUNT,
  WAM_HAPPY_TIME_MS,
  WAM_HAPPY_TIME_BONUS_MS,
  WAM_HAPPY_MULTIPLIER,
  WAM_MOLE_SCORE,
  WAM_GOLDEN_SCORE,
  WAM_DIAMOND_SCORE,
  WAM_RAINBOW_SCORE,
  WAM_HEDGEHOG_PENALTY,
  WAM_CLOUD_BONUS_MS,
  WAM_CLOUD_MAX_PER_ROUND,
  WAM_CLOUD_DRIFT_MS,
  WAM_LEVELS,
  WamHoleKind,
  WamLevel,
  clampWamDifficulty,
  comboBonusFor,
  computeWhackAMoleStars,
  getWamLevel,
  pickWamKind,
  wamCloudFirstDelayMs,
  wamCloudGapMs,
  wamKindDurationMs,
  wamMysteryScore
} from '../utils/WhackAMoleLogic'
import {
  WAM_LEADERBOARD_MAX_PER_DIFFICULTY,
  WamLeaderboardEntry,
  filterWhackAMoleLeaderboardByDifficulty,
  parseWhackAMoleLeaderboard,
  recordWhackAMoleScore,
  topWhackAMoleLeaderboard,
  whackAMoleMedal
} from '../utils/WhackAMoleLeaderboard'
import { getChildProfileService, ChildKnowledgeProfile } from '../services/ChildProfileService'
import { formatYMD } from '../utils/DateFormatUtils'
import { whackAMoleDifficultyLabel } from '../utils/WhackAMoleValidation'
import { withColorAlpha } from '../utils/ColorAlphaUtils'

/** 对外结果载荷（ToolResult 经 recordStarEvent → computeStars 消费） */
export interface WhackAMoleResult {
  difficulty: number
  level_name: string
  /** 最好一局的得分（主字段, 与星星计算对齐） */
  score: number
  /** 最好一局打中的地鼠数（不含小刺猬） */
  hits: number
  best_combo: number
  hedgehog_hits: number
  happy_times: number
  missed: number
  stars: number
  completed: boolean
  /** session 聚合：本次一共打完几局 / 跨局总分（旧 payload 无 → 缺省按 1） */
  rounds?: number
  session_score?: number
}

interface WamArgsShape {
  difficulty?: number
}

// ── 动画/时序常量 ────────────────────────────────────────────
const RENDER_TICK_MS: number = 50
const RISE_MS: number = 170
const LEAVE_MS: number = 220
const HIT_MS: number = 380
const SPAWN_RETRY_MS: number = 160
const COUNTDOWN_STEP_MS: number = 620
const CONFETTI_INTERVAL_MS: number = 130
/** sheet 打开后稍等一下再开口，避免抢在弹入动画前盖掉 AI 正在读的引导语 */
const OPENING_SPEECH_DELAY_MS: number = 420
/** 云朵被点中后的爆散特效时长 */
const CLOUD_HIT_FX_MS: number = 380

// ── 主题色（儿童绘本暖色，不随深色模式切换，与 KidsBrandTokens 同思路）──
const INK_PRIMARY: string = '#3E2723'
const INK_SECONDARY: string = '#6B5B4E'
const INK_TERTIARY: string = '#8D7B6B'
const CREAM_BG: string = '#FFF9EE'
const ACCENT_ORANGE: string = '#FF7043'
const GOLD_TEXT: string = '#E08A00'
const RAINBOW_BANDS: string[] = ['#FF5C7A', '#FF9F43', '#FFE14D', '#5ED67B', '#4FB8F5', '#A985FF']

// ── 场景色 ──────────────────────────────────────────────────
const SKY_TOP: string = '#BFE9FF'
const SKY_BOTTOM: string = '#FFF6DC'
const GRASS_TOP: string = '#B7E88A'
const GRASS_MID: string = '#83CE55'
const GRASS_BOTTOM: string = '#63B23F'
const HILL_BACK: string = '#9EDB6E'
const HILL_FRONT: string = '#8DD25E'
const HOLE_RIM: string = '#5EA43C'
const HOLE_DARK: string = '#43271A'
const HOLE_DEEP: string = '#2E1A10'

interface MolePalette {
  body: string
  face: string
  belly: string
  ear: string
  nose: string
  spike: string
  fx: string
}

interface WamParticle {
  x: number
  y: number
  vx: number
  vy: number
  life: number
  maxLife: number
  color: string
  size: number
  kind: string
  rot: number
  vr: number
  gravity: number
}

interface WamPopup {
  x: number
  y: number
  text: string
  color: string
  life: number
  maxLife: number
  size: number
  vy: number
}

class WamHole {
  kind: WamHoleKind = 'none'
  state: string = 'idle' // idle | rising | up | hit | leaving
  appearAt: number = 0
  duration: number = 0
  hitAt: number = 0
  seed: number = 0
}

/** 飘落云朵：参考页的 +5s 云朵。从画布左侧飘到右侧，飘完自动消失，点中加时 */
class WamCloud {
  /** 本朵开始飘的时刻（ms） */
  spawnAt: number = 0
  /** 横向速度（画布宽度/秒）—— 8 秒从左到右 */
  speedPx: number = 0
  /** 纵向基线（画布高度比例 0-1） */
  yRatio: number = 0.12
}

interface WamCloudView {
  x: number
  y: number
  alpha: number
  hit: boolean
}

function clamp01(v: number): number {
  if (v < 0) {
    return 0
  }
  if (v > 1) {
    return 1
  }
  return v
}

function easeOutBack(t: number): number {
  const c1 = 1.70158
  const c3 = c1 + 1
  const x = t - 1
  return 1 + c3 * x * x * x + c1 * x * x
}

function hexToRgb(hex: string): number[] {
  const s = hex.startsWith('#') ? hex.substring(1) : hex
  if (s.length !== 6) {
    return [128, 128, 128]
  }
  const n = parseInt(s, 16)
  if (Number.isNaN(n)) {
    return [128, 128, 128]
  }
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255]
}

/** 两色线性混合（Canvas 不用 createLinearGradient，靠分带混色近似渐变） */
function mixHex(a: string, b: string, t: number): string {
  const k = clamp01(t)
  const ca = hexToRgb(a)
  const cb = hexToRgb(b)
  const r = Math.round(ca[0] + (cb[0] - ca[0]) * k)
  const g = Math.round(ca[1] + (cb[1] - ca[1]) * k)
  const bl = Math.round(ca[2] + (cb[2] - ca[2]) * k)
  return `rgb(${r},${g},${bl})`
}

function paletteOf(kind: WamHoleKind): MolePalette {
  if (kind === 'golden') {
    return { body: '#F2B22E', face: '#FFD97A', belly: '#FFE9B0', ear: '#FFD37A', nose: '#FF9F43', spike: '#D9534F', fx: '#FFE066' }
  }
  if (kind === 'diamond') {
    return { body: '#6FC7F5', face: '#B7E6FF', belly: '#D9F2FF', ear: '#A9E2FF', nose: '#4FA8E8', spike: '#D9534F', fx: '#BFF0FF' }
  }
  if (kind === 'mystery') {
    return { body: '#C3A6FF', face: '#DCCBFF', belly: '#EFE6FF', ear: '#DCCBFF', nose: '#9B7BE0', spike: '#D9534F', fx: '#E2D5FF' }
  }
  if (kind === 'rainbow') {
    return { body: '#FF8FB1', face: '#FFC2D4', belly: '#FFDDE8', ear: '#FFC2D4', nose: '#FF5C8A', spike: '#D9534F', fx: '#FFB3C9' }
  }
  if (kind === 'hedgehog') {
    return { body: '#A48C74', face: '#E8D2B4', belly: '#D8C0A0', ear: '#E8D2B4', nose: '#4A3A2E', spike: '#D9534F', fx: '#C9A88A' }
  }
  return { body: '#9B6A4B', face: '#C69067', belly: '#D9A87E', ear: '#F2A7A0', nose: '#F48FB1', spike: '#D9534F', fx: '#FFD86B' }
}

function kindName(kind: WamHoleKind): string {
  if (kind === 'golden') {
    return '黄金地鼠'
  }
  if (kind === 'diamond') {
    return '钻石地鼠'
  }
  if (kind === 'mystery') {
    return '盲盒地鼠'
  }
  if (kind === 'rainbow') {
    return '彩虹地鼠'
  }
  if (kind === 'hedgehog') {
    return '小刺猬'
  }
  return '地鼠'
}

@ComponentV2
export struct WhackAMoleCard {
  @Param toolCall: ToolCall = new ToolCall()
  @Param isAnswered: boolean = false
  @Param answeredPayload: string = ''
  @Param largeSize: boolean = false
  @Event onAnswer: (toolCallId: string, answerJson: string) => void = () => {}
  @Event onRequestClose: () => void = () => {}

  // ── 难度 / 阶段 ───────────────────────────────────────────
  @Local difficulty: number = 1
  @Local levelName: string = '慢慢来'
  @Local phase: string = 'idle' // idle | countdown | playing | over

  // ── HUD ───────────────────────────────────────────────────
  @Local score: number = 0
  @Local timeLeftSec: number = 40
  @Local timePct: number = 100
  @Local combo: number = 0
  @Local bestCombo: number = 0
  @Local hits: number = 0
  @Local happyTimes: number = 0
  @Local happyActive: boolean = false
  @Local happySecLeft: number = 0

  // ── 覆盖层 ────────────────────────────────────────────────
  @Local overlayShow: boolean = true
  @Local overlayCount: string = ''
  @Local overlayTitle: string = ''
  @Local overlaySub: string = ''
  @Local overlayShowSessionDone: boolean = false
  @Local overlayIsResult: boolean = false
  @Local overlayStars: number = 0
  @Local overlayNewBest: boolean = false
  /** 本局点亮了几朵飘落云朵（结算时展示） */
  @Local cloudsHit: number = 0
  /** 排行榜弹层 */
  @Local showLeaderboard: boolean = false
  /** 排行榜当前展示的难度（全局三档，切换即可看各自前 5） */
  @Local leaderboardDifficulty: number = 1
  /** 排行榜数据版本号（异步加载/写入后 +1 驱动 ForEach 重建） */
  @Local leaderboardTick: number = 0
  /** 本局在排行榜里的名次（结算页展示；-1 = 未上榜/没上榜） */
  @Local overlayRank: number = -1

  // ── 最佳成绩 ──────────────────────────────────────────────
  @Local bestScore: number = -1
  @Local bestLoaded: boolean = false

  // ── 历史回看（isAnswered）──────────────────────────────────
  @Local prevScore: number = 0
  @Local prevStars: number = 0
  @Local prevCompleted: boolean = false

  // ── 非响应式游戏状态 ──────────────────────────────────────
  private holes: WamHole[] = []
  private particles: WamParticle[] = []
  private popups: WamPopup[] = []
  private roundTotalMs: number = 40000
  private endAt: number = 0
  private nextSpawnAt: number = 0
  private happyUntil: number = 0
  private lastConfettiAt: number = 0
  private hedgehogHits: number = 0
  private missed: number = 0
  private sessionRounds: number = 0
  private sessionScoreTotal: number = 0
  private bestRoundScore: number = 0
  private bestRoundHits: number = 0
  private bestRoundComplete: boolean = false
  private bestRoundDifficulty: number = 1
  private resultRoundDifficulty: number = 0
  private bestRoundCombo: number = 0
  private bestRoundHedgehog: number = 0
  private bestRoundHappy: number = 0
  private bestRoundMissed: number = 0
  private submitted: boolean = false
  private tickTimerId: number = -1
  private countdownTimerId: number = -1
  private lastTickTs: number = 0
  private lastSecShown: number = -1
  // ── 飘落云朵（参考页 +5s 云朵）─────────────────────────
  private cloud: WamCloud | null = null
  /** 本局已放出几朵云（上限 WAM_CLOUD_MAX_PER_ROUND） */
  private cloudsSpawned: number = 0
  /** 下一朵云的投放时刻（ms）；0 = 还没排 */
  private nextCloudAt: number = 0
  /** 云朵被点中后的爆散特效起始时间；0 = 没有 */
  private cloudHitFxAt: number = 0
  private cloudHitFxX: number = 0
  private cloudHitFxY: number = 0
  // ── 排行榜 ────────────────────────────────────────────────
  private leaderboard: WamLeaderboardEntry[] = []
  /** 孩子昵称（画像里填的；空 → 排行榜用「小勇士」） */
  private playerName: string = ''
  /** 排行榜是否已从 Preferences 读出来（读出来前不入榜，避免空榜被覆盖） */
  private leaderboardLoaded: boolean = false
  /** 本次会话新上榜的记录 id（高亮用）：difficulty_score_createdAt */
  private newEntryKey: string = ''
  // 语音模式开场提示：只在地鼠卡片首次出现时读一次，startedSpeak 用于销毁时只停自己播过的语音
  private openingSpeechDone: boolean = false
  private startedSpeak: boolean = false
  private openingSpeechTimerId: number = -1

  // ── Canvas ────────────────────────────────────────────────
  private canvasCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(
    new RenderingContextSettings(true)
  )
  private canvasW: number = 0
  private canvasH: number = 0

  aboutToAppear(): void {
    this.initHoles()
    let difficulty = 1
    try {
      const parsed = JSON.parse(this.toolCall.arguments) as WamArgsShape
      difficulty = clampWamDifficulty((parsed.difficulty as number) ?? 1)
    } catch (_e) {
      difficulty = 1
    }
    this.applyDifficulty(difficulty)
    this.resetRoundState()

    if (this.isAnswered && this.answeredPayload !== '') {
      this.restoreAnsweredState(difficulty)
      void this.loadLeaderboardAndName()
      return
    }
    void this.loadBestScore(difficulty)
    void this.loadLeaderboardAndName()
    this.phase = 'idle'
    this.overlayIsResult = false
    this.overlayShow = true
    this.overlayCount = ''
    this.overlayTitle = ''
    this.overlaySub = ''
    this.overlayShowSessionDone = false
    // 语音模式：sheet 打开时朗读开场提示（给出玩法 + 本档秒数 + 欢乐时间）
    this.scheduleOpeningSpeech()
  }

  aboutToDisappear(): void {
    // 单独玩兜底：卡片被回收（列表滚动/切页/下拉关 sheet）时，已玩过的成绩不能静默丢失。
    if (!this.submitted && !this.isAnswered) {
      this.finalizeOngoingRoundIfNeeded()
      // 哪怕一局没打完也要提交一次（completed=false, 0 星）：释放 ToolExecutionService 的
      // pending 等待，否则工具调用会一直挂着，AI 没法继续说话。
      this.submitOnce()
    }
    this.clearAllTimers()
    // 只有本卡真正播过语音才 stop —— 历史回看态卡片被列表回收时不误杀别的语音
    if (this.startedSpeak) {
      try {
        ServiceRegistry.tts().stop()
      } catch (_e) {
      }
    }
  }

  // ── 初始化 ────────────────────────────────────────────────

  private initHoles(): void {
    const list: WamHole[] = []
    for (let i = 0; i < WAM_HOLE_COUNT; i++) {
      list.push(new WamHole())
    }
    this.holes = list
  }

  private applyDifficulty(d: number): void {
    this.difficulty = clampWamDifficulty(d)
    const level = getWamLevel(this.difficulty)
    this.levelName = level.name
    this.roundTotalMs = level.gameTimeMs
    this.timeLeftSec = Math.ceil(level.gameTimeMs / 1000)
    this.timePct = 100
  }

  private resetRoundState(): void {
    for (let i = 0; i < this.holes.length; i++) {
      const h = this.holes[i]
      h.kind = 'none'
      h.state = 'idle'
      h.appearAt = 0
      h.duration = 0
      h.hitAt = 0
    }
    this.particles = []
    this.popups = []
    this.score = 0
    this.combo = 0
    this.bestCombo = 0
    this.hits = 0
    this.happyTimes = 0
    this.happyActive = false
    this.happySecLeft = 0
    this.hedgehogHits = 0
    this.missed = 0
    this.happyUntil = 0
    this.endAt = 0
    this.lastSecShown = -1
    // 云朵每局重置：计数清零，下一朵等开局后再排
    this.cloud = null
    this.cloudsSpawned = 0
    this.nextCloudAt = 0
    this.cloudHitFxAt = 0
    this.cloudsHit = 0
    this.redraw()
  }

  private restoreAnsweredState(difficulty: number): void {
    // 先重置棋面, 再回填最终成绩——顺序反了会被 resetRoundState 的清零覆盖
    this.resetRoundState()
    this.phase = 'over'
    this.overlayShow = false
    this.overlayShowSessionDone = false
    this.overlayIsResult = false
    this.submitted = true
    try {
      const prev = JSON.parse(this.answeredPayload) as WhackAMoleResult
      this.prevCompleted = prev.completed === true
      this.prevScore = (prev.score as number) ?? 0
      this.prevStars = (prev.stars as number) ?? 0
      this.score = this.prevScore
      this.hits = (prev.hits as number) ?? 0
      this.bestCombo = (prev.best_combo as number) ?? 0
      this.happyTimes = (prev.happy_times as number) ?? 0
      this.hedgehogHits = (prev.hedgehog_hits as number) ?? 0
      this.sessionRounds = (prev.rounds as number) ?? 1
      this.sessionScoreTotal = (prev.session_score as number) ?? this.prevScore
      if (prev.level_name !== undefined && prev.level_name !== '') {
        this.levelName = prev.level_name
      }
    } catch (_e) {
      this.prevCompleted = false
    }
    this.difficulty = difficulty
    void this.loadBestScore(difficulty)
    this.redraw()
  }

  // ── 最佳成绩（按难度）──────────────────────────────────────

  private async loadBestScore(difficulty: number): Promise<void> {
    const prefs = getPreferencesService()
    try {
      this.bestScore = await prefs.getNumber(PreferenceKeys.WHACK_A_MOLE_BEST_SCORE_PREFIX + difficulty.toString(), -1)
      this.bestLoaded = true
    } catch (_e) {
      this.bestScore = -1
      this.bestLoaded = true
    }
  }

  private async saveBestScoreIfImproved(score: number): Promise<void> {
    if (!this.bestLoaded) {
      return
    }
    if (score <= 0 || score <= this.bestScore) {
      return
    }
    const prefs = getPreferencesService()
    try {
      await prefs.setNumber(PreferenceKeys.WHACK_A_MOLE_BEST_SCORE_PREFIX + this.difficulty.toString(), score)
      this.bestScore = score
    } catch (_e) {
      // 持久化失败静默：星星与回执不受影响
    }
  }

  // ── 排行榜（按难度分组前 5，参考页同款规则）──────────────

  private async loadLeaderboardAndName(): Promise<void> {
    try {
      const prefs = getPreferencesService()
      const raw = await prefs.getString(PreferenceKeys.WHACK_A_MOLE_LEADERBOARD, '')
      this.leaderboard = parseWhackAMoleLeaderboard(raw)
      this.leaderboardLoaded = true
      this.leaderboardTick += 1
    } catch (_e) {
      this.leaderboard = []
      this.leaderboardLoaded = true
      this.leaderboardTick += 1
    }
    try {
      const profile: ChildKnowledgeProfile = await getChildProfileService().getProfile()
      this.playerName = profile.childName.trim()
    } catch (_e) {
      this.playerName = ''
    }
  }

  private async persistLeaderboard(entries: WamLeaderboardEntry[]): Promise<void> {
    try {
      const prefs = getPreferencesService()
      await prefs.setString(PreferenceKeys.WHACK_A_MOLE_LEADERBOARD, JSON.stringify(entries))
    } catch (_e) {
      // 持久化失败静默：本局成绩与星星不受影响
    }
  }

  /** 排行榜展示用的名字：画像昵称优先，没填用「小勇士」 */
  private leaderboardName(): string {
    return this.playerName !== '' ? this.playerName : '小勇士'
  }

  /** 把刚打完的一局写入排行榜，并回填结算页名次 */
  private recordLeaderboardEntry(): void {
    if (!this.leaderboardLoaded) {
      // 排行榜还没读出来就入榜会覆盖历史记录 → 放弃这次入榜（下次加载后仍会看到历史榜）
      this.overlayRank = -1
      return
    }
    if (this.score <= 0) {
      this.overlayRank = -1
      return
    }
    const now = Date.now()
    const entry: WamLeaderboardEntry = {
      name: this.leaderboardName(),
      score: this.score,
      difficulty: this.difficulty,
      maxCombo: this.bestCombo,
      date: formatYMD(now),
      createdAt: now
    }
    const result = recordWhackAMoleScore(this.leaderboard, entry, WAM_LEADERBOARD_MAX_PER_DIFFICULTY)
    this.leaderboard = result.entries
    this.overlayRank = result.rank
    if (result.rank > 0) {
      this.newEntryKey = this.entryKey(entry.difficulty, entry.score, entry.createdAt)
    }
    this.leaderboardTick += 1
    void this.persistLeaderboard(result.entries)
  }

  private entryKey(difficulty: number, score: number, createdAt: number): string {
    return `${difficulty}_${score}_${Math.floor(createdAt / 1000)}`
  }

  /** 排行榜弹层里某档位的前 5（每次 leaderboardTick 变化重算） */
  private leaderboardRows(): WamLeaderboardEntry[] {
    // 依赖 leaderboardTick 触发响应式重算（本方法在 Builder 内调用）
    const tick = this.leaderboardTick
    if (tick < 0) {
      return []
    }
    return topWhackAMoleLeaderboard(this.leaderboard, this.leaderboardDifficulty, WAM_LEADERBOARD_MAX_PER_DIFFICULTY)
  }

  private leaderboardRowKey(entry: WamLeaderboardEntry, index: number): string {
    return `lb_${entry.difficulty}_${entry.score}_${entry.createdAt}_${index}`
  }

  private isNewLeaderboardRow(entry: WamLeaderboardEntry): boolean {
    return this.newEntryKey !== ''
      && this.newEntryKey === this.entryKey(entry.difficulty, entry.score, entry.createdAt)
  }

  private openLeaderboard(): void {
    // 打开时默认看当前档位（结算页换过难度也行，看到的就是刚打的档）
    this.leaderboardDifficulty = this.phase === 'over' && this.resultRoundDifficulty > 0
      ? this.resultRoundDifficulty
      : this.difficulty
    this.showLeaderboard = true
  }

  private closeLeaderboard(): void {
    this.showLeaderboard = false
  }

  private pickLeaderboardDifficulty(d: number): void {
    this.leaderboardDifficulty = clampWamDifficulty(d)
  }

  /** 该难度有没有记录（空榜展示「还没有记录」） */
  private hasLeaderboardFor(d: number): boolean {
    const tick = this.leaderboardTick
    if (tick < 0) {
      return false
    }
    return filterWhackAMoleLeaderboardByDifficulty(this.leaderboard, d).length > 0
  }

  // ── 流程：开局 / 倒计时 ────────────────────────────────────

  private pickDifficulty(d: number): void {
    if (this.phase !== 'idle' || this.isAnswered) {
      return
    }
    if (d === this.difficulty) {
      return
    }
    this.applyDifficulty(d)
    this.bestScore = -1
    this.bestLoaded = false
    void this.loadBestScore(this.difficulty)
  }

  /** 当前难度下 2 星 / 3 星门槛文案，开始页与结果页共用，让孩子知道下一个目标在哪 */
  private starHintText(): string {
    const lv = getWamLevel(this.difficulty)
    return `2 星 ${lv.starTwo} 分 · 3 星 ${lv.starThree} 分`
  }

  /** 结果页文案对应的「刚打完那局」的档位（结果页可换难度，this.difficulty 会被改掉） */
  private resultDifficulty(): number {
    return this.resultRoundDifficulty > 0 ? this.resultRoundDifficulty : this.difficulty
  }

  /**
   * 结果页换难度：只切档位，不自动开局（孩子还要自己点「再来一局」）。
   * 刻意不调 applyDifficulty：那会把 timeLeftSec/timePct 重置成满值，
   * 叠在结果页背后的 HUD 会突然从 0s 跳回 40s。新时长由 startGame 统一重置。
   */
  private switchDifficultyForNextRound(d: number): void {
    if (this.isAnswered || d === this.difficulty) {
      return
    }
    this.difficulty = clampWamDifficulty(d)
    this.levelName = getWamLevel(this.difficulty).name
    this.bestScore = -1
    this.bestLoaded = false
    void this.loadBestScore(this.difficulty)
  }

  // ── 语音模式开场提示 ──────────────────────────────────────

  private isVoiceEnabled(): boolean {
    return AppStorage.get<number>(AppStorageKeys.VOICE_MODE_ENABLED) === 1
  }

  /** sheet 打开后稍候开口：语音模式才读，历史回看态不读 */
  private scheduleOpeningSpeech(): void {
    if (!this.largeSize || this.isAnswered || this.openingSpeechDone) {
      return
    }
    if (!this.isVoiceEnabled()) {
      return
    }
    if (this.openingSpeechTimerId >= 0) {
      clearTimeout(this.openingSpeechTimerId)
    }
    this.openingSpeechTimerId = setTimeout(() => {
      this.openingSpeechTimerId = -1
      this.speakOpeningHint()
    }, OPENING_SPEECH_DELAY_MS)
  }

  /** 朗读本局开场提示（进入卡片自动一次，点 🔊 可重听） */
  private speakOpeningHint(): void {
    if (this.isAnswered || !this.isVoiceEnabled()) {
      return
    }
    const text = buildWhackAMoleOpeningSpeech(this.difficulty)
    if (text === '') {
      return
    }
    this.openingSpeechDone = true
    this.startedSpeak = true
    try {
      // 开场提示接管所有在播语音，让孩子听到的是当前这一局的玩法
      ServiceRegistry.tts().stop()
    } catch (_e) {
    }
    ServiceRegistry.tts().speak(text, {
      onStart: () => {},
      onComplete: () => {},
      onError: (_error: string) => {}
    }).catch((_e: Error) => {})
  }

  /**
   * 顶部 🔊 重听：手动触发，不要求语音模式开关（孩子想听就听）。
   * 与自动开场共用同一份文案，避免两处漂移。
   */
  private speakOpeningHintManually(): void {
    if (this.isAnswered) {
      return
    }
    // 取消还没触发的自动开场，避免手动点了之后又自动读一遍
    if (this.openingSpeechTimerId >= 0) {
      clearTimeout(this.openingSpeechTimerId)
      this.openingSpeechTimerId = -1
    }
    this.openingSpeechDone = true
    const text = buildWhackAMoleOpeningSpeech(this.difficulty)
    if (text === '') {
      return
    }
    this.startedSpeak = true
    try {
      ServiceRegistry.tts().stop()
    } catch (_e) {
    }
    ServiceRegistry.tts().speak(text, {
      onStart: () => {},
      onComplete: () => {},
      onError: (_error: string) => {}
    }).catch((_e: Error) => {})
  }

  private startGame(): void {
    this.clearAllTimers()
    // 开局就停掉开场提示，免得和倒计时/游戏音混在一起
    if (this.startedSpeak) {
      try {
        ServiceRegistry.tts().stop()
      } catch (_e) {
      }
    }
    this.resetRoundState()
    const level = getWamLevel(this.difficulty)
    this.roundTotalMs = level.gameTimeMs
    this.timeLeftSec = Math.ceil(level.gameTimeMs / 1000)
    this.timePct = 100
    this.phase = 'countdown'
    this.overlayIsResult = false
    this.overlayShow = true
    this.overlayCount = '3'
    this.overlayTitle = ''
    this.overlaySub = ''
    this.overlayShowSessionDone = false
    this.countdownStep(1)
  }

  private countdownStep(step: number): void {
    if (this.phase !== 'countdown') {
      return
    }
    const seq: string[] = ['3', '2', '1', '开始！']
    if (step < seq.length) {
      this.overlayCount = seq[step]
      this.countdownTimerId = setTimeout(() => {
        this.countdownTimerId = -1
        if (this.phase === 'countdown') {
          this.countdownStep(step + 1)
        }
      }, COUNTDOWN_STEP_MS)
    } else {
      this.overlayCount = ''
      this.overlayShow = false
      this.beginRound()
    }
  }

  private beginRound(): void {
    const now = Date.now()
    const level = getWamLevel(this.difficulty)
    this.phase = 'playing'
    this.endAt = now + level.gameTimeMs
    this.happyUntil = 0
    this.nextSpawnAt = now + 420
    this.lastTickTs = now
    this.lastConfettiAt = 0
    // 第一朵云：开局 3.5-5.5 秒后（给孩子先熟悉 9 个洞的时间）
    this.cloudsSpawned = 0
    this.cloud = null
    this.nextCloudAt = now + wamCloudFirstDelayMs(Math.random())
    this.startTickLoop()
    this.redraw()
  }

  private startTickLoop(): void {
    this.stopTickLoop()
    this.tickTimerId = setInterval(() => {
      this.tick()
    }, RENDER_TICK_MS)
  }

  private stopTickLoop(): void {
    if (this.tickTimerId >= 0) {
      clearInterval(this.tickTimerId)
      this.tickTimerId = -1
    }
  }

  private clearAllTimers(): void {
    this.stopTickLoop()
    if (this.countdownTimerId >= 0) {
      clearTimeout(this.countdownTimerId)
      this.countdownTimerId = -1
    }
    if (this.openingSpeechTimerId >= 0) {
      clearTimeout(this.openingSpeechTimerId)
      this.openingSpeechTimerId = -1
    }
  }

  // ── 主循环 ────────────────────────────────────────────────

  private tick(): void {
    const now = Date.now()
    const dt = Math.min(60, now - this.lastTickTs)
    this.lastTickTs = now

    if (this.phase === 'playing') {
      if (now >= this.endAt) {
        this.updateEffects(dt)
        this.finishRound()
        return
      }
      const remain = this.endAt - now
      const remainSec = Math.ceil(remain / 1000)
      if (remainSec !== this.lastSecShown) {
        this.lastSecShown = remainSec
        this.timeLeftSec = remainSec
      }
      const pct = Math.max(0, Math.min(100, Math.round((remain / this.roundTotalMs) * 100)))
      if (pct !== this.timePct) {
        this.timePct = pct
      }

      // 欢乐时间状态
      if (this.happyUntil > now) {
        const hs = Math.max(1, Math.ceil((this.happyUntil - now) / 1000))
        if (!this.happyActive) {
          this.happyActive = true
        }
        if (hs !== this.happySecLeft) {
          this.happySecLeft = hs
        }
        if (this.lastConfettiAt === 0 || now - this.lastConfettiAt >= CONFETTI_INTERVAL_MS) {
          this.lastConfettiAt = now
          this.spawnConfetti(3)
        }
      } else if (this.happyActive) {
        this.happyActive = false
        this.happySecLeft = 0
      }

      this.updateSpawns(now)
      this.updateHoles(now)
      this.updateCloud(now)
    }

    this.updateEffects(dt)
    this.redraw()
    if (this.phase === 'over' && this.particles.length === 0 && this.popups.length === 0) {
      // 结算彩带/飘字播完即停：不在结果页上空转 20fps 重绘
      this.stopTickLoop()
    }
  }

  private updateSpawns(now: number): void {
    if (now < this.nextSpawnAt) {
      return
    }
    const level = getWamLevel(this.difficulty)
    const active = this.countActiveHoles()
    if (active >= level.maxActive) {
      this.nextSpawnAt = now + SPAWN_RETRY_MS
      return
    }
    const free: number[] = []
    for (let i = 0; i < this.holes.length; i++) {
      const h = this.holes[i]
      if (h.state === 'idle' && h.kind === 'none') {
        free.push(i)
      }
    }
    if (free.length === 0) {
      this.nextSpawnAt = now + SPAWN_RETRY_MS
      return
    }
    const idx = free[Math.floor(Math.random() * free.length)]
    const kind = pickWamKind(level.weights, Math.random())
    const hole = this.holes[idx]
    hole.kind = kind
    hole.state = 'rising'
    hole.appearAt = now
    hole.duration = wamKindDurationMs(level, kind)
    hole.hitAt = 0
    hole.seed = Math.floor(Math.random() * 1000)
    this.nextSpawnAt = now + level.minIntervalMs + Math.random() * (level.maxIntervalMs - level.minIntervalMs)
  }

  private countActiveHoles(): number {
    let n = 0
    for (let i = 0; i < this.holes.length; i++) {
      const st = this.holes[i].state
      if (st === 'rising' || st === 'up') {
        n += 1
      }
    }
    return n
  }

  private updateHoles(now: number): void {
    for (let i = 0; i < this.holes.length; i++) {
      const h = this.holes[i]
      if (h.state === 'rising') {
        if (now - h.appearAt >= RISE_MS) {
          h.state = 'up'
        }
      } else if (h.state === 'up') {
        if (now - h.appearAt >= h.duration) {
          if (h.kind !== 'hedgehog' && h.kind !== 'none') {
            this.missed += 1
          }
          h.state = 'leaving'
          h.appearAt = now
        }
      } else if (h.state === 'leaving') {
        if (now - h.appearAt >= LEAVE_MS) {
          h.state = 'idle'
          h.kind = 'none'
        }
      } else if (h.state === 'hit') {
        if (now - h.hitAt >= HIT_MS) {
          h.state = 'idle'
          h.kind = 'none'
        }
      }
    }
  }

  // ── 飘落云朵（参考页 +5s 云朵）────────────────────────────

  /**
   * 主循环里每帧推进云朵：到点放一朵；飞过右侧边界或飘满 8 秒就回收；
   * 本局最多 WAM_CLOUD_MAX_PER_ROUND 朵，放满后不再排下一朵。
   */
  private updateCloud(now: number): void {
    // ① 回收：飘满 8 秒或飞出右边界
    if (this.cloud !== null) {
      const age = now - this.cloud.spawnAt
      const view = this.cloudView(now)
      if (age >= WAM_CLOUD_DRIFT_MS || view.x > this.canvasW + this.cloudRx()) {
        this.cloud = null
        // 回收后若还没到上限，排下一朵（hitCloud 里已经排过的不重复排）
        this.scheduleNextCloud(now)
      }
    }
    // ② 投放：当前没云、还没到上限、到点
    if (this.cloud === null && this.cloudsSpawned < WAM_CLOUD_MAX_PER_ROUND && this.nextCloudAt > 0 && now >= this.nextCloudAt) {
      this.spawnCloud(now)
    }
  }

  /** 排出下一朵云的时刻（已到上限则清 0，永不再排） */
  private scheduleNextCloud(now: number): void {
    if (this.cloudsSpawned >= WAM_CLOUD_MAX_PER_ROUND) {
      this.nextCloudAt = 0
      return
    }
    if (this.nextCloudAt === 0) {
      this.nextCloudAt = now + wamCloudGapMs(Math.random())
    }
  }

  private spawnCloud(now: number): void {
    this.cloudsSpawned += 1
    this.nextCloudAt = 0
    const c = new WamCloud()
    c.spawnAt = now
    // 8 秒飘过整块画布：速度 = (画布宽 + 2*云半径)/8s，起点在左边界外
    c.speedPx = (this.canvasW + this.cloudRx() * 2) / (WAM_CLOUD_DRIFT_MS / 1000)
    // 纵向基线：0.07-0.13 之间随机（纯天空带，不压第一排地鼠的头顶）
    c.yRatio = 0.07 + Math.random() * 0.06
    this.cloud = c
    this.addPopup(this.canvasW * 0.5, this.canvasH * 0.07, '☁️ 点云朵 +5 秒！', '#2F8FCF', 0.95)
  }

  private cloudRx(): number {
    return this.canvasW * 0.072
  }

  private cloudRy(): number {
    return this.canvasH * 0.042
  }

  /** 当前云朵在画布里的横向位置与透明度（飞到两端 10% 路程做淡入淡出） */
  private cloudView(now: number): WamCloudView {
    const c = this.cloud
    if (c === null) {
      return { x: -9999, y: -9999, alpha: 0, hit: false }
    }
    const age = now - c.spawnAt
    const t = clamp01(age / WAM_CLOUD_DRIFT_MS)
    const rx = this.cloudRx()
    const x = -rx * 1.4 + t * (this.canvasW + rx * 2.8)
    const y = this.canvasH * c.yRatio
    let alpha = 1
    if (t < 0.06) {
      alpha = t / 0.06
    } else if (t > 0.94) {
      alpha = (1 - t) / 0.06
    }
    const hit = this.cloudHitFxAt > 0 && now - this.cloudHitFxAt < CLOUD_HIT_FX_MS
    return { x: x, y: y, alpha: alpha, hit: hit }
  }

  /** 点中云朵：+5 秒、爆散特效、飘字；云朵立刻回收并排下一朵 */
  private hitCloud(now: number): void {
    const view = this.cloudView(now)
    if (this.cloud === null) {
      return
    }
    this.cloudsHit += 1
    this.endAt += WAM_CLOUD_BONUS_MS
    this.cloudHitFxAt = now
    this.cloudHitFxX = view.x
    this.cloudHitFxY = view.y
    this.addPopup(view.x, view.y - this.cloudRy() * 0.6, `+${WAM_CLOUD_BONUS_MS / 1000} 秒`, '#2F8FCF', 1.15)
    this.spawnBurst(view.x, view.y, ['#FFFFFF', '#9BD9FF', '#FFE066'], 10, 'dot')
    this.spawnRing(view.x, view.y, '#9BD9FF')
    // 回收这朵 + 排下一朵
    this.cloud = null
    this.scheduleNextCloud(now)
    this.redraw()
  }

  /** 点是否落在云朵身上（云身 + 上面两朵小凸起，整体外扩 10% 容错） */
  private isPointOnCloud(x: number, y: number, now: number): boolean {
    if (this.cloud === null) {
      return false
    }
    const v = this.cloudView(now)
    if (v.alpha <= 0.05) {
      return false
    }
    const rx = this.cloudRx() * 1.75
    const ry = this.cloudRy() * 1.9
    const dx = (x - v.x) / rx
    const dy = (y - v.y) / ry
    return dx * dx + dy * dy <= 1
  }

  // ── 输入：点洞 ────────────────────────────────────────────

  private handleBoardTouch(event: TouchEvent): void {
    event.stopPropagation()
    if (event.type !== TouchType.Down) {
      return
    }
    // 排行榜弹层打开时不让点击穿透到棋盘
    if (this.showLeaderboard) {
      return
    }
    if (this.phase !== 'playing' || this.canvasW <= 0) {
      return
    }
    const t: TouchObject = event.touches.length > 0 ? event.touches[0] : event.changedTouches[0]
    if (!t) {
      return
    }
    this.handleTap(t.x, t.y)
  }

  private handleTap(x: number, y: number): void {
    // 云朵在天空带（画布顶部），和洞口不重叠：先判云朵
    if (this.isPointOnCloud(x, y, Date.now())) {
      this.hitCloud(Date.now())
      return
    }
    // 只在「正在冒头的」洞里找：取命中区域内最近的一个（避免相邻洞误判）
    let bestIdx = -1
    let bestDist = 999999
    for (let i = 0; i < WAM_HOLE_COUNT; i++) {
      const h = this.holes[i]
      const cx = this.holeCx(i)
      const cyHole = this.holeCy(i)
      const rx = this.holeRx()
      const cell = this.cellSize()
      // 命中区：地鼠整只 + 洞口（纵向放宽到洞上方 0.62 格）
      const hitCx = cx
      const hitCy = cyHole - cell * 0.20
      const dx = (x - hitCx) / (rx * 1.12)
      const dy = (y - hitCy) / (cell * 0.50)
      const d = dx * dx + dy * dy
      if (d > 1) {
        continue
      }
      const active = h.state === 'rising' || h.state === 'up'
      if (active) {
        if (d < bestDist) {
          bestDist = d
          bestIdx = i
        }
      }
    }
    if (bestIdx < 0) {
      // 点空了：不扣分不打断（对 5 岁孩子，误触空处不该受罚）
      return
    }
    this.hitHole(bestIdx)
  }

  private hitHole(index: number): void {
    const now = Date.now()
    const hole = this.holes[index]
    if (hole.state !== 'rising' && hole.state !== 'up') {
      return
    }
    hole.state = 'hit'
    hole.hitAt = now
    const cx = this.holeCx(index)
    const cy = this.holeCy(index) - this.cellSize() * 0.22

    if (hole.kind === 'hedgehog') {
      // 小刺猬：不吓人，只是轻轻弹一下 + 扣分 + 断连击
      this.hedgehogHits += 1
      this.score = Math.max(0, this.score - WAM_HEDGEHOG_PENALTY)
      this.combo = 0
      this.addPopup(cx, cy - this.cellSize() * 0.16, `-${WAM_HEDGEHOG_PENALTY}`, '#E0603A', 1.0)
      this.addPopup(cx, cy - this.cellSize() * 0.42, '小刺猬不能点哦', '#E0603A', 0.72)
      this.spawnBurst(cx, cy, ['#D9534F', '#F2A08E', '#FFFFFF'], 7, 'dot')
      return
    }

    const happy = now < this.happyUntil
    const mult = happy ? WAM_HAPPY_MULTIPLIER : 1
    let base = WAM_MOLE_SCORE
    let fxColor = paletteOf(hole.kind).fx
    if (hole.kind === 'golden') {
      base = WAM_GOLDEN_SCORE
    } else if (hole.kind === 'diamond') {
      base = WAM_DIAMOND_SCORE
    } else if (hole.kind === 'mystery') {
      base = wamMysteryScore(Math.random())
    } else if (hole.kind === 'rainbow') {
      base = WAM_RAINBOW_SCORE
    }
    const pts = base * mult

    this.hits += 1
    this.combo += 1
    if (this.combo > this.bestCombo) {
      this.bestCombo = this.combo
    }
    let gained = pts
    const bonus = comboBonusFor(this.combo)
    if (bonus > 0) {
      gained += bonus
    }
    this.score += gained

    // 飘字：主分 + 连击/加倍提示
    this.addPopup(cx, cy - this.cellSize() * 0.18, `+${pts}`, fxColor, hole.kind === 'mystery' ? 1.25 : 1.0)
    if (happy) {
      this.addPopup(cx + this.cellSize() * 0.26, cy - this.cellSize() * 0.40, 'x2', '#E0457B', 0.9)
    }
    if (bonus > 0) {
      this.addPopup(cx, cy - this.cellSize() * 0.46, `连击 x${this.combo}！+${bonus}`, GOLD_TEXT, 0.95)
    }

    // 粒子
    const burstColors: string[] = [fxColor, '#FFFFFF', '#FFE066']
    const count = hole.kind === 'diamond' ? 14 : (hole.kind === 'golden' ? 12 : 9)
    this.spawnBurst(cx, cy, burstColors, count, hole.kind === 'rainbow' ? 'star' : 'star')
    this.spawnRing(cx, cy, fxColor)

    // 彩虹地鼠：触发欢乐时间（双倍得分 + 加时 3 秒 + 彩带）
    if (hole.kind === 'rainbow') {
      this.triggerHappyTime(now, cx, cy)
    }
  }

  private triggerHappyTime(now: number, cx: number, cy: number): void {
    this.happyTimes += 1
    const wasActive = this.happyUntil > now
    const base = wasActive ? this.happyUntil : now
    this.happyUntil = base + WAM_HAPPY_TIME_MS
    this.endAt += WAM_HAPPY_TIME_BONUS_MS
    this.happyActive = true
    this.lastConfettiAt = 0
    this.addPopup(cx, cy - this.cellSize() * 0.52, '🌈 欢乐时间！', '#E0457B', 1.2)
    this.addPopup(cx, cy - this.cellSize() * 0.85, `+${WAM_HAPPY_TIME_BONUS_MS / 1000} 秒`, '#2F9550', 1.0)
    this.spawnConfetti(26)
  }

  // ── 特效 ──────────────────────────────────────────────────

  private addPopup(x: number, y: number, text: string, color: string, scale: number): void {
    const popup: WamPopup = {
      x: x,
      y: y,
      text: text,
      color: color,
      life: 1,
      maxLife: 1,
      size: scale,
      vy: 0.055
    }
    this.popups.push(popup)
    if (this.popups.length > 24) {
      this.popups.splice(0, this.popups.length - 24)
    }
  }

  private spawnBurst(x: number, y: number, colors: string[], count: number, kind: string): void {
    const w = this.canvasW > 0 ? this.canvasW : 320
    for (let i = 0; i < count; i++) {
      const ang = (Math.PI * 2 * i) / count + (Math.random() - 0.5) * 0.6
      const speed = 90 + Math.random() * 130
      const color = colors[i % colors.length]
      const p: WamParticle = {
        x: x,
        y: y,
        vx: Math.cos(ang) * speed,
        vy: Math.sin(ang) * speed - 40,
        life: 1,
        maxLife: 1,
        color: color,
        size: (w * 0.011) * (0.7 + Math.random() * 0.7),
        kind: kind,
        rot: Math.random() * Math.PI,
        vr: (Math.random() - 0.5) * 10,
        gravity: 260
      }
      this.particles.push(p)
    }
  }

  private spawnRing(x: number, y: number, color: string): void {
    const w = this.canvasW > 0 ? this.canvasW : 320
    const p: WamParticle = {
      x: x,
      y: y,
      vx: 0,
      vy: 0,
      life: 1,
      maxLife: 1,
      color: color,
      size: w * 0.06,
      kind: 'ring',
      rot: 0,
      vr: 0,
      gravity: 0
    }
    this.particles.push(p)
  }

  private spawnConfetti(count: number): void {
    const w = this.canvasW > 0 ? this.canvasW : 320
    const h = this.canvasH > 0 ? this.canvasH : 320
    const colors: string[] = ['#FF5C7A', '#FF9F43', '#FFE14D', '#5ED67B', '#4FB8F5', '#A985FF']
    for (let i = 0; i < count; i++) {
      const p: WamParticle = {
        x: Math.random() * w,
        y: -h * 0.04 - Math.random() * h * 0.12,
        vx: (Math.random() - 0.5) * 46,
        vy: 70 + Math.random() * 90,
        life: 1,
        maxLife: 1,
        color: colors[i % colors.length],
        size: w * 0.016 * (0.7 + Math.random() * 0.8),
        kind: 'confetti',
        rot: Math.random() * Math.PI,
        vr: (Math.random() - 0.5) * 12,
        gravity: 30
      }
      this.particles.push(p)
    }
  }

  private updateEffects(dt: number): void {
    const sec = dt / 1000
    // 粒子
    for (let i = this.particles.length - 1; i >= 0; i--) {
      const p = this.particles[i]
      if (p.kind === 'ring') {
        p.life -= dt / 380
        if (p.life <= 0) {
          this.particles.splice(i, 1)
        }
        continue
      }
      p.x += p.vx * sec
      p.y += p.vy * sec
      p.vy += p.gravity * sec
      p.vx *= 0.985
      p.rot += p.vr * sec
      p.life -= dt / (p.kind === 'confetti' ? 2000 : 760)
      if (p.life <= 0 || p.y > this.canvasH + 40) {
        this.particles.splice(i, 1)
      }
    }
    if (this.particles.length > 160) {
      this.particles.splice(0, this.particles.length - 160)
    }
    // 飘字
    for (let i = this.popups.length - 1; i >= 0; i--) {
      const q = this.popups[i]
      q.y -= q.vy * this.canvasH * (dt / 1000) * 6
      q.life -= dt / 900
      if (q.life <= 0) {
        this.popups.splice(i, 1)
      }
    }
  }

  // ── 回合结束 / 提交 ────────────────────────────────────────

  private finishRound(): void {
    if (this.phase !== 'playing') {
      return
    }
    this.phase = 'over'
    this.happyActive = false
    this.happySecLeft = 0
    // 收尾：未打完的冒头收回
    for (let i = 0; i < this.holes.length; i++) {
      const h = this.holes[i]
      if (h.state === 'rising' || h.state === 'up') {
        h.state = 'leaving'
        h.appearAt = Date.now()
      }
    }
    this.recordRoundResult(true)
    this.timePct = 0
    this.timeLeftSec = 0
    // 收尾：云朵直接撤掉（不留在结算页飘）
    this.cloud = null
    this.nextCloudAt = 0
    this.recordLeaderboardEntry()

    // 结算覆盖层
    this.resultRoundDifficulty = this.difficulty
    const stars = computeWhackAMoleStars(this.difficulty, this.score)
    this.overlayStars = stars
    this.overlayIsResult = true
    this.overlayShowSessionDone = true
    this.overlayCount = ''
    this.overlayNewBest = this.isNewBestScore()
    if (stars >= 3) {
      this.overlayTitle = '太厉害啦！'
    } else if (stars === 2) {
      this.overlayTitle = '真棒！'
    } else {
      this.overlayTitle = '不错哦！'
    }
    this.overlaySub = `打中 ${this.hits} 只 · 最高连击 ${this.bestCombo} · 欢乐时间 ${this.happyTimes} 次 · 云朵 ${this.cloudsHit} 朵`
    this.overlayShow = true
    this.spawnConfetti(stars >= 2 ? 22 : 8)
    // 结算后不立刻停掉渲染循环：彩带还要继续落。tick 里 phase!=='playing' 只跑特效部分，
    // 粒子清空后由 tick 自己停循环（见 tick 末尾）。
    this.redraw()
    void this.saveBestScoreIfImproved(this.score)
  }

  private recordRoundResult(roundComplete: boolean): void {
    this.sessionRounds += 1
    const total = this.score > 0 ? this.score : 0
    this.sessionScoreTotal += total
    const better = total > this.bestRoundScore
      || (total === this.bestRoundScore && this.bestCombo > this.bestRoundCombo)
    if (better) {
      this.bestRoundScore = total
      this.bestRoundHits = this.hits
      this.bestRoundCombo = this.bestCombo
      this.bestRoundHedgehog = this.hedgehogHits
      this.bestRoundHappy = this.happyTimes
      this.bestRoundMissed = this.missed
      this.bestRoundDifficulty = this.difficulty
    }
    if (roundComplete) {
      this.bestRoundComplete = true
    }
  }

  private isNewBestScore(): boolean {
    if (!this.bestLoaded || this.bestScore < 0) {
      return false
    }
    return this.score > this.bestScore
  }

  /** 中途退出（✕ / 下拉关 sheet）时，把正在玩的一局按当前成绩计入 session */
  private finalizeOngoingRoundIfNeeded(): void {
    if (this.phase === 'playing') {
      this.stopTickLoop()
      this.phase = 'over'
      if (this.score > 0 || this.hits > 0) {
        // 中途退出：只有确实打过地鼠才算「玩过一局」；没打完的局不计 complete
        this.recordRoundResult(false)
      }
    }
  }

  private submitOnce(): void {
    if (this.submitted || this.isAnswered) {
      return
    }
    this.submitted = true
    const bestScore = Math.max(0, this.bestRoundScore)
    // 「打完一局」= 至少有一局撑到时间结束（中途退出的不算）；哪怕被小刺猬扣到 0 分也保底 1 星
    const completed = this.bestRoundComplete
    // 跨难度 session（结果页换过难度）时，星级与档位名取「最好一局」的档位，避免用后一局难度套前一局分数
    const bestDifficulty = this.bestRoundDifficulty
    const stars = completed ? computeWhackAMoleStars(bestDifficulty, bestScore) : 0
    const bestLevelName = getWamLevel(bestDifficulty).name
    const result: WhackAMoleResult = {
      difficulty: bestDifficulty,
      level_name: bestLevelName,
      score: bestScore,
      hits: this.bestRoundHits,
      best_combo: this.bestRoundCombo,
      hedgehog_hits: this.bestRoundHedgehog,
      happy_times: this.bestRoundHappy,
      missed: this.bestRoundMissed,
      stars: stars,
      completed: completed,
      rounds: this.sessionRounds,
      session_score: this.sessionScoreTotal
    }
    this.onAnswer(this.toolCall.id, JSON.stringify(result))
  }

  /** 覆盖层「玩够了」/ 放弃链：提交 session 并请求关闭 */
  private handleQuitSession(): void {
    this.clearAllTimers()
    this.finalizeOngoingRoundIfNeeded()
    this.submitOnce()
    this.onRequestClose()
  }

  /** 顶部 ✕：正在玩的一局按当前成绩计入后提交并关闭 */
  private handleClosePress(): void {
    this.clearAllTimers()
    this.finalizeOngoingRoundIfNeeded()
    this.submitOnce()
    this.onRequestClose()
  }

  private handleOverlayPrimary(): void {
    if (this.phase === 'over') {
      this.startGame()
      return
    }
    if (this.phase === 'idle') {
      this.startGame()
    }
  }

  // ── 几何 ──────────────────────────────────────────────────

  private cellSize(): number {
    return this.canvasW / 3
  }

  private holeRx(): number {
    return this.cellSize() * 0.36
  }

  private holeRy(): number {
    return this.cellSize() * 0.17
  }

  private holeCx(index: number): number {
    return (index % 3 + 0.5) * this.cellSize()
  }

  /** 洞口椭圆的中心 y */
  private holeCy(index: number): number {
    const rowH = this.canvasH * 0.80 / 3
    return this.canvasH * 0.18 + (Math.floor(index / 3) + 0.66) * rowH
  }

  private moleUnit(): number {
    return this.cellSize() * 0.30
  }

  // ── Canvas 绘制 ───────────────────────────────────────────

  private fillEllipse(ctx: CanvasRenderingContext2D, cx: number, cy: number, rx: number, ry: number, color: string): void {
    ctx.fillStyle = color
    ctx.beginPath()
    ctx.ellipse(cx, cy, rx, ry, 0, 0, Math.PI * 2)
    ctx.fill()
  }

  private drawStar(ctx: CanvasRenderingContext2D, cx: number, cy: number, radius: number, points: number, inner: number, color: string): void {
    ctx.fillStyle = color
    ctx.beginPath()
    const total = points * 2
    for (let i = 0; i < total; i++) {
      const ang = -Math.PI / 2 + i * Math.PI / points
      const rad = (i % 2 === 0) ? radius : radius * inner
      const px = cx + Math.cos(ang) * rad
      const py = cy + Math.sin(ang) * rad
      if (i === 0) {
        ctx.moveTo(px, py)
      } else {
        ctx.lineTo(px, py)
      }
    }
    ctx.closePath()
    ctx.fill()
  }

  private redraw(): void {
    const ctx = this.canvasCtx
    const w = this.canvasW
    const h = this.canvasH
    if (w <= 0 || h <= 0) {
      return
    }
    const now = Date.now()
    this.drawBackground(ctx, w, h, now)
    this.drawFallingCloud(ctx, now)
    for (let i = 0; i < WAM_HOLE_COUNT; i++) {
      this.drawHole(ctx, i, now, w, h)
    }
    this.drawParticles(ctx, w, h)
    this.drawPopups(ctx, w, h)
  }

  private drawBackground(ctx: CanvasRenderingContext2D, w: number, h: number, now: number): void {
    // 天空：分带混色近似渐变
    const skyBottom = h * 0.30
    const bands = 12
    const bandH = skyBottom / bands
    for (let i = 0; i < bands; i++) {
      ctx.fillStyle = mixHex(SKY_TOP, SKY_BOTTOM, i / (bands - 1))
      ctx.fillRect(0, i * bandH, w, bandH + 1)
    }
    // 太阳（右上角，缓慢旋转的光芒）
    const sx = w * 0.84
    const sy = h * 0.095
    const sr = w * 0.052
    ctx.fillStyle = 'rgba(255,214,90,0.28)'
    ctx.beginPath()
    ctx.arc(sx, sy, sr * 1.9, 0, Math.PI * 2)
    ctx.fill()
    ctx.fillStyle = '#FFD95E'
    ctx.beginPath()
    ctx.arc(sx, sy, sr, 0, Math.PI * 2)
    ctx.fill()
    ctx.strokeStyle = '#FFD95E'
    ctx.lineWidth = Math.max(2, w * 0.008)
    ctx.lineCap = 'round'
    const spin = now / 2600
    for (let i = 0; i < 8; i++) {
      const a = spin + i * Math.PI / 4
      ctx.beginPath()
      ctx.moveTo(sx + Math.cos(a) * sr * 1.25, sy + Math.sin(a) * sr * 1.25)
      ctx.lineTo(sx + Math.cos(a) * sr * 1.62, sy + Math.sin(a) * sr * 1.62)
      ctx.stroke()
    }
    // 云朵（慢慢飘）
    const cloudY = h * 0.075
    this.drawCloud(ctx, ((now * 0.006 + w * 0.18) % (w + 140)) - 70, cloudY, w * 0.085)
    this.drawCloud(ctx, ((now * 0.004 + w * 0.62) % (w + 140)) - 70, cloudY + h * 0.075, w * 0.062)
    // 欢乐时间：彩虹画在天空
    if (this.happyUntil > now) {
      const cxr = w * 0.5
      const baseY = h * 0.33
      const bandW = w * 0.022
      ctx.globalAlpha = 0.88
      ctx.lineWidth = bandW
      for (let k = 0; k < RAINBOW_BANDS.length; k++) {
        ctx.strokeStyle = RAINBOW_BANDS[k]
        ctx.beginPath()
        ctx.arc(cxr, baseY, w * 0.42 - k * bandW, Math.PI, Math.PI * 2)
        ctx.stroke()
      }
      ctx.globalAlpha = 1
    }
    // 远山
    this.fillEllipse(ctx, w * 0.12, h * 0.305, w * 0.46, h * 0.10, HILL_BACK)
    this.fillEllipse(ctx, w * 0.90, h * 0.30, w * 0.44, h * 0.09, HILL_FRONT)
    // 草地：分带混色
    const grassTop = h * 0.25
    const gBands = 14
    const gH = (h - grassTop) / gBands
    for (let i = 0; i < gBands; i++) {
      const t = i / (gBands - 1)
      const c1 = mixHex(GRASS_TOP, GRASS_MID, Math.min(1, t * 1.6))
      ctx.fillStyle = t < 0.45 ? c1 : mixHex(GRASS_MID, GRASS_BOTTOM, (t - 0.45) / 0.55)
      ctx.fillRect(0, grassTop + i * gH, w, gH + 1)
    }
    // 草地点点（固定伪随机位置，不需要随机种子）
    ctx.fillStyle = 'rgba(255,255,255,0.16)'
    const dots = 26
    for (let i = 0; i < dots; i++) {
      const px = ((i * 73 + 19) % 100) / 100 * w
      const py = grassTop + (((i * 37 + 11) % 100) / 100) * (h - grassTop)
      const r = w * 0.006
      ctx.beginPath()
      ctx.arc(px, py, r, 0, Math.PI * 2)
      ctx.fill()
    }
  }

  private drawCloud(ctx: CanvasRenderingContext2D, x: number, y: number, s: number): void {
    ctx.globalAlpha = 0.92
    this.fillEllipse(ctx, x - s * 0.55, y + s * 0.12, s * 0.48, s * 0.30, '#FFFFFF')
    this.fillEllipse(ctx, x + s * 0.50, y + s * 0.14, s * 0.46, s * 0.28, '#FFFFFF')
    this.fillEllipse(ctx, x, y, s * 0.62, s * 0.42, '#FFFFFF')
    ctx.globalAlpha = 1
  }

  /**
   * 画飘落云朵（参考页 .falling-cloud：白渐变 + 圆角胶囊 + 两朵小凸起 + 绿色「+5s」）。
   * 云在天空带，用带光晕的白云 + 蓝色「+5秒」文字，保证浅蓝天空上也看得清。
   */
  private drawFallingCloud(ctx: CanvasRenderingContext2D, now: number): void {
    const c = this.cloud
    if (c === null) {
      return
    }
    const view = this.cloudView(now)
    if (view.alpha <= 0.02) {
      return
    }
    const w = this.canvasW
    const rx = this.cloudRx()
    const ry = this.cloudRy()
    const cx = view.x
    const cy = view.y

    ctx.save()
    ctx.globalAlpha = view.alpha
    // 软阴影（地面投影感，让云朵浮在天空上）
    this.fillEllipse(ctx, cx, cy + ry * 1.25, rx * 1.35, ry * 0.42, 'rgba(90,140,190,0.18)')
    // 云身：三团椭圆组成（左小、中大、右小）
    this.fillEllipse(ctx, cx - rx * 0.85, cy + ry * 0.25, rx * 0.72, ry * 0.86, '#FFFFFF')
    this.fillEllipse(ctx, cx + rx * 0.82, cy + ry * 0.28, rx * 0.70, ry * 0.82, '#FFFFFF')
    this.fillEllipse(ctx, cx, cy, rx * 1.18, ry * 1.05, '#FFFFFF')
    // 顶部两个小凸起（参考页的 ::before / ::after）
    this.fillEllipse(ctx, cx - rx * 0.42, cy - ry * 0.72, rx * 0.52, ry * 0.62, '#FFFFFF')
    this.fillEllipse(ctx, cx + rx * 0.38, cy - ry * 0.58, rx * 0.40, ry * 0.50, '#FFFFFF')
    // 底部淡蓝描边（让白云和浅色天分得开）
    ctx.strokeStyle = 'rgba(120,180,230,0.45)'
    ctx.lineWidth = Math.max(1.5, rx * 0.06)
    ctx.beginPath()
    ctx.ellipse(cx, cy + ry * 0.18, rx * 1.16, ry * 0.92, 0, 0, Math.PI * 2)
    ctx.stroke()

    // 「+5秒」文字（带白色描边，读得出是加时间）
    const fontSize = Math.round(rx * 0.86)
    ctx.textAlign = 'center'
    ctx.textBaseline = 'middle'
    ctx.font = `900 ${fontSize}px sans-serif`
    ctx.lineWidth = Math.max(3, fontSize * 0.22)
    ctx.strokeStyle = '#FFFFFF'
    ctx.strokeText('+5秒', cx, cy + ry * 0.22)
    ctx.fillStyle = '#2296D8'
    ctx.fillText('+5秒', cx, cy + ry * 0.22)
    ctx.textAlign = 'start'
    ctx.textBaseline = 'alphabetic'

    // 云朵旁的小闪光（吸引注意力）
    const twinkle = (now / 320) % 6.28
    this.drawSparkle(ctx, cx - rx * 1.62, cy - ry * 0.9, rx * 0.22, twinkle, '#FFE066')
    this.drawSparkle(ctx, cx + rx * 1.55, cy - ry * 0.35, rx * 0.16, twinkle + 2, '#FFFFFF')
    ctx.restore()
    ctx.globalAlpha = 1

    // 被点中的爆散特效：花瓣向外扩散的蓝白环
    if (this.cloudHitFxAt > 0) {
      const t = (now - this.cloudHitFxAt) / CLOUD_HIT_FX_MS
      if (t >= 0 && t < 1) {
        ctx.save()
        ctx.globalAlpha = (1 - t) * 0.95
        ctx.strokeStyle = '#8FD6FF'
        ctx.lineWidth = Math.max(2, rx * 0.14 * (1 - t * 0.6))
        ctx.beginPath()
        ctx.arc(this.cloudHitFxX, this.cloudHitFxY, rx * (1.1 + t * 1.5), 0, Math.PI * 2)
        ctx.stroke()
        // 几颗小水滴向外飞
        for (let i = 0; i < 6; i++) {
          const a = i * Math.PI / 3
          const dist = rx * (0.9 + t * 1.5)
          this.fillEllipse(ctx,
            this.cloudHitFxX + Math.cos(a) * dist,
            this.cloudHitFxY + Math.sin(a) * dist * 0.75,
            rx * 0.16, rx * 0.12, i % 2 === 0 ? '#FFFFFF' : '#FFE066')
        }
        ctx.restore()
      } else {
        this.cloudHitFxAt = 0
      }
    }
  }

  private drawHole(ctx: CanvasRenderingContext2D, index: number, now: number, _w: number, _h: number): void {
    const cx = this.holeCx(index)
    const cy = this.holeCy(index)
    const rx = this.holeRx()
    const ry = this.holeRy()
    const u = this.moleUnit()
    const hole = this.holes[index]

    // 洞口外圈（草地被挖开的边）
    this.fillEllipse(ctx, cx, cy, rx * 1.14, ry * 1.18, HOLE_RIM)
    // 洞口
    this.fillEllipse(ctx, cx, cy, rx, ry, HOLE_DARK)
    // 洞内深处阴影（上沿）
    this.fillEllipse(ctx, cx, cy - ry * 0.16, rx * 0.84, ry * 0.58, HOLE_DEEP)

    if (hole.kind !== 'none' && hole.state !== 'idle') {
      this.drawMoleInHole(ctx, hole, index, cx, cy, rx, ry, u, now)
    }

    // 前沿（近侧嘴唇）：盖住地鼠下半身，形成「从洞里钻出来」的层次
    ctx.fillStyle = mixHex(GRASS_MID, GRASS_BOTTOM, ((cy - this.canvasH * 0.25) / Math.max(1, this.canvasH * 0.75)))
    ctx.beginPath()
    ctx.ellipse(cx, cy, rx * 1.14, ry * 1.18, 0, 0, Math.PI)
    ctx.closePath()
    ctx.fill()
    ctx.strokeStyle = 'rgba(255,255,255,0.22)'
    ctx.lineWidth = Math.max(1, rx * 0.06)
    ctx.beginPath()
    ctx.ellipse(cx, cy, rx * 1.14, ry * 1.18, 0, 0, Math.PI)
    ctx.stroke()
  }

  private drawMoleInHole(ctx: CanvasRenderingContext2D, hole: WamHole, index: number, cx: number, cy: number, rx: number, ry: number, u: number, now: number): void {
    // 进度 p：0=完全藏起来，1=完全冒头（带一点回弹）
    let p = 0
    let hitT = 0
    if (hole.state === 'rising') {
      p = easeOutBack(clamp01((now - hole.appearAt) / RISE_MS))
    } else if (hole.state === 'up') {
      p = 1
    } else if (hole.state === 'leaving') {
      p = 1 - clamp01((now - hole.appearAt) / LEAVE_MS)
    } else if (hole.state === 'hit') {
      const t = clamp01((now - hole.hitAt) / HIT_MS)
      hitT = Math.min(1, t / 0.75)
      p = 1 - t * t
    }

    // 地鼠完全冒头时，身体中心的位置（脚底压在洞口前沿下方一点）
    const baseY = cy + ry * 0.30 - u * 0.86
    // 藏起来时要整体沉到洞口下沿以下
    const hiddenShift = (cy + ry) - (baseY - u * 1.45)
    const drawY = baseY + (1 - p) * hiddenShift

    // 裁剪区：洞口正上方竖条 + 洞口下半椭圆 → 地鼠只会从洞里露出来
    ctx.save()
    // 小刺猬的背刺会稍微探出洞口 → 裁剪区比洞口略宽；普通地鼠裁到洞口内沿
    const clipScale = hole.kind === 'hedgehog' ? 1.16 : 1.0
    ctx.beginPath()
    ctx.moveTo(cx - rx * clipScale, 0)
    ctx.lineTo(cx + rx * clipScale, 0)
    ctx.lineTo(cx + rx * clipScale, cy)
    ctx.ellipse(cx, cy, rx * clipScale, ry * clipScale, 0, 0, Math.PI)
    ctx.closePath()
    ctx.clip()

    if (hole.kind === 'hedgehog') {
      this.drawHedgehog(ctx, cx, drawY, u, hitT, now, hole.seed)
    } else {
      this.drawMole(ctx, cx, drawY, u, hole.kind, hitT, now, hole.seed)
    }
    ctx.restore()
  }

  // ── 地鼠绘制（局部坐标：原点=身体中心，u=身体半宽）──────────

  private drawMole(ctx: CanvasRenderingContext2D, cx: number, cy: number, u: number, kind: WamHoleKind, hitT: number, now: number, seed: number): void {
    const pal = paletteOf(kind)
    const squash = hitT > 0 ? Math.sin(Math.min(1, hitT * 2.2) * Math.PI) : 0
    const sy = 1 - 0.26 * squash
    const sx = 1 + 0.16 * squash
    const bob = hitT > 0 ? 0 : Math.sin(now / 190 + seed * 0.9) * u * 0.04

    ctx.save()
    ctx.translate(cx, cy + bob)
    ctx.scale(sx, sy)

    // 身体 + 肚子
    this.fillEllipse(ctx, 0, 0, u, u * 0.86, pal.body)
    this.fillEllipse(ctx, 0, u * 0.26, u * 0.66, u * 0.54, pal.belly)
    // 耳朵
    this.fillEllipse(ctx, -u * 0.66, -u * 0.66, u * 0.30, u * 0.30, pal.body)
    this.fillEllipse(ctx, u * 0.66, -u * 0.66, u * 0.30, u * 0.30, pal.body)
    this.fillEllipse(ctx, -u * 0.66, -u * 0.66, u * 0.16, u * 0.16, pal.ear)
    this.fillEllipse(ctx, u * 0.66, -u * 0.66, u * 0.16, u * 0.16, pal.ear)
    // 脸部浅色区
    this.fillEllipse(ctx, 0, -u * 0.10, u * 0.66, u * 0.52, pal.face)

    // 眼睛
    const eyeX = u * 0.32
    const eyeY = -u * 0.20
    const ink = '#33221A'
    if (hitT > 0) {
      // 打中啦：眯眯笑眼 ^ ^
      ctx.strokeStyle = ink
      ctx.lineWidth = Math.max(1.5, u * 0.085)
      ctx.lineCap = 'round'
      ctx.beginPath()
      ctx.arc(-eyeX, eyeY + u * 0.05, u * 0.17, Math.PI * 1.12, Math.PI * 1.88)
      ctx.stroke()
      ctx.beginPath()
      ctx.arc(eyeX, eyeY + u * 0.05, u * 0.17, Math.PI * 1.12, Math.PI * 1.88)
      ctx.stroke()
    } else if (((now / 1000 + seed * 0.37) % 3.6) < 0.12) {
      // 眨眼
      ctx.strokeStyle = ink
      ctx.lineWidth = Math.max(1.5, u * 0.075)
      ctx.lineCap = 'round'
      ctx.beginPath()
      ctx.moveTo(-eyeX - u * 0.13, eyeY)
      ctx.lineTo(-eyeX + u * 0.13, eyeY)
      ctx.stroke()
      ctx.beginPath()
      ctx.moveTo(eyeX - u * 0.13, eyeY)
      ctx.lineTo(eyeX + u * 0.13, eyeY)
      ctx.stroke()
    } else {
      // 白眼球 + 黑眼珠 + 高光
      this.fillEllipse(ctx, -eyeX, eyeY, u * 0.19, u * 0.23, '#FFFFFF')
      this.fillEllipse(ctx, eyeX, eyeY, u * 0.19, u * 0.23, '#FFFFFF')
      this.fillEllipse(ctx, -eyeX + u * 0.03, eyeY + u * 0.03, u * 0.10, u * 0.12, ink)
      this.fillEllipse(ctx, eyeX - u * 0.03, eyeY + u * 0.03, u * 0.10, u * 0.12, ink)
      this.fillEllipse(ctx, -eyeX + u * 0.065, eyeY - u * 0.035, u * 0.038, u * 0.038, '#FFFFFF')
      this.fillEllipse(ctx, eyeX + u * 0.005, eyeY - u * 0.035, u * 0.038, u * 0.038, '#FFFFFF')
    }

    // 腮红
    ctx.globalAlpha = 0.55
    this.fillEllipse(ctx, -u * 0.56, u * 0.10, u * 0.13, u * 0.09, '#F48FB1')
    this.fillEllipse(ctx, u * 0.56, u * 0.10, u * 0.13, u * 0.09, '#F48FB1')
    ctx.globalAlpha = 1

    // 鼻子
    this.fillEllipse(ctx, 0, u * 0.05, u * 0.16, u * 0.12, pal.nose)
    this.fillEllipse(ctx, -u * 0.045, u * 0.015, u * 0.045, u * 0.035, 'rgba(255,255,255,0.7)')

    // 嘴巴 + 门牙
    ctx.strokeStyle = '#5D4037'
    ctx.lineWidth = Math.max(1.2, u * 0.055)
    ctx.lineCap = 'round'
    if (hitT > 0) {
      // 开心张嘴
      this.fillEllipse(ctx, 0, u * 0.26, u * 0.15, u * 0.13, '#7A3B2E')
      this.fillEllipse(ctx, 0, u * 0.31, u * 0.09, u * 0.06, '#F48FB1')
    } else {
      ctx.beginPath()
      ctx.arc(0, u * 0.13, u * 0.14, Math.PI * 0.16, Math.PI * 0.84)
      ctx.stroke()
      // 两颗小门牙
      ctx.fillStyle = '#FFFFFF'
      ctx.fillRect(-u * 0.105, u * 0.225, u * 0.085, u * 0.115)
      ctx.fillRect(u * 0.02, u * 0.225, u * 0.085, u * 0.115)
    }

    // 种类装饰
    if (kind === 'golden') {
      // 皇冠
      ctx.fillStyle = '#FFD23F'
      ctx.beginPath()
      ctx.moveTo(-u * 0.42, -u * 0.80)
      ctx.lineTo(-u * 0.50, -u * 1.14)
      ctx.lineTo(-u * 0.22, -u * 0.96)
      ctx.lineTo(0, -u * 1.24)
      ctx.lineTo(u * 0.22, -u * 0.96)
      ctx.lineTo(u * 0.50, -u * 1.14)
      ctx.lineTo(u * 0.42, -u * 0.80)
      ctx.closePath()
      ctx.fill()
      this.fillEllipse(ctx, 0, -u * 0.90, u * 0.075, u * 0.075, '#FF5C7A')
      this.drawSparkle(ctx, -u * 0.95, -u * 0.45, u * 0.16, (now / 300) % 6.28, '#FFF3B0')
      this.drawSparkle(ctx, u * 0.98, -u * 0.15, u * 0.12, (now / 260 + 2) % 6.28, '#FFF3B0')
    } else if (kind === 'diamond') {
      // 额前水晶
      this.drawSparkle(ctx, 0, -u * 0.66, u * 0.24, 0, '#FFFFFF')
      this.drawSparkle(ctx, -u * 0.92, -u * 0.36, u * 0.15, (now / 280) % 6.28, '#E8F8FF')
      this.drawSparkle(ctx, u * 0.94, -u * 0.10, u * 0.12, (now / 240 + 1.5) % 6.28, '#E8F8FF')
      this.drawSparkle(ctx, u * 0.7, u * 0.55, u * 0.10, (now / 320 + 3) % 6.28, '#FFFFFF')
    } else if (kind === 'mystery') {
      // 问号
      ctx.fillStyle = '#FFFFFF'
      ctx.font = `900 ${Math.round(u * 0.52)}px sans-serif`
      ctx.textAlign = 'center'
      ctx.textBaseline = 'middle'
      ctx.fillText('?', 0, -u * 0.74)
      ctx.textAlign = 'start'
      ctx.textBaseline = 'alphabetic'
      // 小礼物蝴蝶结（左耳下方）
      this.fillEllipse(ctx, -u * 0.58, -u * 0.98, u * 0.14, u * 0.10, '#FF7AA8')
      this.fillEllipse(ctx, -u * 0.34, -u * 0.98, u * 0.14, u * 0.10, '#FF7AA8')
      this.fillEllipse(ctx, -u * 0.46, -u * 0.98, u * 0.06, u * 0.06, '#FFD23F')
    } else if (kind === 'rainbow') {
      // 彩虹帽：6 道弧 + 两端白云
      const hatCx = 0
      const hatCy = -u * 0.50
      const bandW = u * 0.085
      ctx.lineWidth = bandW + 0.6
      for (let k = 0; k < RAINBOW_BANDS.length; k++) {
        ctx.strokeStyle = RAINBOW_BANDS[k]
        ctx.beginPath()
        ctx.arc(hatCx, hatCy, u * 0.66 - k * bandW, Math.PI, Math.PI * 2)
        ctx.stroke()
      }
      this.fillEllipse(ctx, -u * 0.68, hatCy, u * 0.17, u * 0.13, '#FFFFFF')
      this.fillEllipse(ctx, u * 0.68, hatCy, u * 0.17, u * 0.13, '#FFFFFF')
      this.drawSparkle(ctx, -u * 0.98, -u * 0.72, u * 0.13, (now / 260) % 6.28, '#FFFFFF')
      this.drawSparkle(ctx, u * 1.0, -u * 0.5, u * 0.11, (now / 300 + 2) % 6.28, '#FFFFFF')
    } else {
      // 普通地鼠：脑门上一点呆毛
      ctx.strokeStyle = pal.body
      ctx.lineWidth = Math.max(1.5, u * 0.07)
      ctx.lineCap = 'round'
      ctx.beginPath()
      ctx.moveTo(-u * 0.06, -u * 0.80)
      ctx.quadraticCurveTo(u * 0.04, -u * 1.02, u * 0.20, -u * 0.96)
      ctx.stroke()
    }

    ctx.restore()
  }

  private drawSparkle(ctx: CanvasRenderingContext2D, cx: number, cy: number, r: number, rot: number, color: string): void {
    ctx.save()
    ctx.translate(cx, cy)
    ctx.rotate(rot)
    ctx.fillStyle = color
    ctx.beginPath()
    ctx.moveTo(0, -r)
    ctx.quadraticCurveTo(r * 0.18, -r * 0.18, r, 0)
    ctx.quadraticCurveTo(r * 0.18, r * 0.18, 0, r)
    ctx.quadraticCurveTo(-r * 0.18, r * 0.18, -r, 0)
    ctx.quadraticCurveTo(-r * 0.18, -r * 0.18, 0, -r)
    ctx.closePath()
    ctx.fill()
    ctx.restore()
  }

  private drawHedgehog(ctx: CanvasRenderingContext2D, cx: number, cy: number, u: number, hitT: number, now: number, seed: number): void {
    const pal = paletteOf('hedgehog')
    const squash = hitT > 0 ? Math.sin(Math.min(1, hitT * 2.2) * Math.PI) : 0
    const sy = 1 - 0.22 * squash
    const sx = 1 + 0.14 * squash
    const bob = hitT > 0 ? 0 : Math.sin(now / 210 + seed * 1.1) * u * 0.035
    ctx.save()
    ctx.translate(cx, cy + bob)
    ctx.scale(sx, sy)

    // 背刺（画在身体后面，只露上半圈）— 红色尖刺，一眼就能认出「不能点」
    const spikes = 11
    for (let i = 0; i < spikes; i++) {
      const ang = Math.PI * 1.08 + (i / (spikes - 1)) * Math.PI * 0.84
      const bx = Math.cos(ang) * u * 0.88
      const by = Math.sin(ang) * u * 0.72
      const tx = Math.cos(ang) * u * 1.26
      const ty = Math.sin(ang) * u * 1.04
      const px = -Math.sin(ang) * u * 0.15
      const py = Math.cos(ang) * u * 0.15
      ctx.fillStyle = pal.spike
      ctx.beginPath()
      ctx.moveTo(bx + px, by + py)
      ctx.lineTo(tx, ty)
      ctx.lineTo(bx - px, by - py)
      ctx.closePath()
      ctx.fill()
      // 刺尖浅色小点
      ctx.fillStyle = '#FFD9D2'
      ctx.beginPath()
      ctx.arc(tx, ty, u * 0.035, 0, Math.PI * 2)
      ctx.fill()
    }
    // 身体
    this.fillEllipse(ctx, 0, 0, u, u * 0.82, pal.body)
    // 浅色脸颊/肚子
    this.fillEllipse(ctx, 0, u * 0.16, u * 0.62, u * 0.50, pal.face)
    // 小耳朵
    this.fillEllipse(ctx, -u * 0.60, -u * 0.52, u * 0.16, u * 0.16, pal.body)
    this.fillEllipse(ctx, u * 0.60, -u * 0.52, u * 0.16, u * 0.16, pal.body)
    // 眼睛（小豆豆；打中时变成 >_< 的委屈样子）
    const ink = '#33221A'
    if (hitT > 0) {
      ctx.strokeStyle = ink
      ctx.lineWidth = Math.max(1.4, u * 0.07)
      ctx.lineCap = 'round'
      ctx.beginPath()
      ctx.moveTo(-u * 0.40, -u * 0.18)
      ctx.lineTo(-u * 0.24, -u * 0.06)
      ctx.lineTo(-u * 0.40, u * 0.04)
      ctx.stroke()
      ctx.beginPath()
      ctx.moveTo(u * 0.40, -u * 0.18)
      ctx.lineTo(u * 0.24, -u * 0.06)
      ctx.lineTo(u * 0.40, u * 0.04)
      ctx.stroke()
    } else {
      this.fillEllipse(ctx, -u * 0.32, -u * 0.06, u * 0.085, u * 0.10, ink)
      this.fillEllipse(ctx, u * 0.32, -u * 0.06, u * 0.085, u * 0.10, ink)
      this.fillEllipse(ctx, -u * 0.30, -u * 0.10, u * 0.032, u * 0.032, '#FFFFFF')
      this.fillEllipse(ctx, u * 0.34, -u * 0.10, u * 0.032, u * 0.032, '#FFFFFF')
    }
    // 鼻子（小圆鼻，朝前）
    this.fillEllipse(ctx, 0, u * 0.12, u * 0.17, u * 0.135, pal.nose)
    this.fillEllipse(ctx, -u * 0.05, u * 0.08, u * 0.05, u * 0.035, 'rgba(255,255,255,0.5)')
    // 腮红
    ctx.globalAlpha = 0.5
    this.fillEllipse(ctx, -u * 0.52, u * 0.18, u * 0.12, u * 0.08, '#F48FB1')
    this.fillEllipse(ctx, u * 0.52, u * 0.18, u * 0.12, u * 0.08, '#F48FB1')
    ctx.globalAlpha = 1

    ctx.restore()
  }

  private drawParticles(ctx: CanvasRenderingContext2D, _w: number, _h: number): void {
    for (let i = 0; i < this.particles.length; i++) {
      const p = this.particles[i]
      const a = clamp01(p.life)
      if (p.kind === 'ring') {
        ctx.globalAlpha = a * 0.8
        ctx.strokeStyle = p.color
        ctx.lineWidth = Math.max(2, p.size * 0.24 * a)
        ctx.beginPath()
        ctx.arc(p.x, p.y, p.size * (1.6 - a * 0.9), 0, Math.PI * 2)
        ctx.stroke()
        continue
      }
      ctx.globalAlpha = a
      if (p.kind === 'confetti') {
        ctx.save()
        ctx.translate(p.x, p.y)
        ctx.rotate(p.rot)
        ctx.fillStyle = p.color
        ctx.fillRect(-p.size, -p.size * 0.55, p.size * 2, p.size * 1.1)
        ctx.restore()
        continue
      }
      if (p.kind === 'star') {
        this.drawStar(ctx, p.x, p.y, p.size * (0.5 + a * 0.7), 5, 0.46, p.color)
        continue
      }
      ctx.fillStyle = p.color
      ctx.beginPath()
      ctx.arc(p.x, p.y, Math.max(1, p.size * (0.5 + a * 0.5)), 0, Math.PI * 2)
      ctx.fill()
    }
    ctx.globalAlpha = 1
  }

  private drawPopups(ctx: CanvasRenderingContext2D, _w: number, h: number): void {
    if (this.popups.length === 0) {
      return
    }
    ctx.textAlign = 'center'
    ctx.textBaseline = 'middle'
    for (let i = 0; i < this.popups.length; i++) {
      const q = this.popups[i]
      const life = clamp01(q.life)
      const appear = clamp01((q.maxLife - q.life) / 0.16)
      const scale = 0.5 + appear * 0.5 + (1 - appear) * 0.18
      const baseSize = Math.max(16, h * 0.052) * q.size
      const fontSize = Math.round(baseSize * scale)
      ctx.globalAlpha = Math.min(1, life * 2.2)
      // 描边加粗提升草地上的可读性
      ctx.lineWidth = Math.max(3, fontSize * 0.18)
      ctx.strokeStyle = 'rgba(62,39,35,0.85)'
      ctx.font = `900 ${fontSize}px sans-serif`
      ctx.strokeText(q.text, q.x, q.y)
      ctx.fillStyle = q.color
      ctx.fillText(q.text, q.x, q.y)
    }
    ctx.globalAlpha = 1
    ctx.textAlign = 'start'
    ctx.textBaseline = 'alphabetic'
  }

  // ── 视图 ─────────────────────────────────────────────────

  build() {
    if (this.largeSize) {
      this.FullGame()
    } else {
      this.CompactCard()
    }
  }

  @Builder
  CompactCard() {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        Text('🐹')
          .fontSize(22)
        Column({ space: 2 }) {
          Text('开心打地鼠')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(INK_PRIMARY)
          Text(whackAMoleDifficultyLabel(this.difficulty))
            .fontSize(11)
            .fontColor(INK_TERTIARY)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        if (this.isAnswered && this.prevCompleted) {
          Text(`⭐ ${this.prevStars}`)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(GOLD_TEXT)
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(this.isAnswered ? this.compactSummaryText() : '看到小地鼠就点它，背上长刺的小刺猬不能点哦')
        .fontSize(12)
        .fontColor(INK_SECONDARY)
        .width('100%')
    }
    .width('100%')
    .padding(12)
    .backgroundColor(CREAM_BG)
    .borderRadius(14)
    .border({ width: 1, color: '#F0E2CC' })
  }

  private compactSummaryText(): string {
    if (this.prevCompleted) {
      return `这一局得了 ${this.prevScore} 分，${this.prevStars} 颗星。`
    }
    return '这一局没有打完，下次再来试试。'
  }

  @Builder
  FullGame() {
    Column({ space: 10 }) {
      this.HeaderBar()
      this.HudRow()
      this.TimeBar()
      this.BoardArea()
      Text(this.hintText())
        .fontSize(11)
        .fontColor(INK_TERTIARY)
        .width('100%')
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .constraintSize({ maxWidth: 420 })
    .padding({ left: this.largeSize ? 8 : 12, right: this.largeSize ? 8 : 12, top: this.largeSize ? 10 : 12, bottom: 8 })
    .alignItems(HorizontalAlign.Center)
    .alignSelf(ItemAlign.Center)
  }

  private hintText(): string {
    if (this.isAnswered) {
      return this.prevCompleted ? '这一局已经打完啦，回消息里告诉老师你的成绩吧' : '这一局没有打完'
    }
    if (this.phase === 'playing') {
      return this.happyActive ? '欢乐时间！快去点多倍得分～' : '看到小地鼠就点它，小刺猬不能点哦'
    }
    if (this.phase === 'over') {
      return '想再玩一局？点「再来一局」'
    }
    return '点小地鼠得分，小刺猬不能点哦'
  }

  @Builder
  HeaderBar() {
    Row({ space: 10 }) {
      Text('🐹')
        .fontSize(24)
      Column({ space: 2 }) {
        Text('开心打地鼠')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(INK_PRIMARY)
        Text(`${this.levelName} · ${whackAMoleDifficultyLabel(this.difficulty)}`)
          .fontSize(11)
          .fontColor(INK_TERTIARY)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (this.bestScore >= 0) {
        Text(`🏆 ${this.bestScore}`)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(GOLD_TEXT)
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .backgroundColor('#FFF1D6')
          .borderRadius(999)
      }

      if (!this.isAnswered) {
        Button({ type: ButtonType.Circle }) {
          Text('🔊')
            .fontSize(14)
        }
        .width(32)
        .height(32)
        .backgroundColor(withColorAlpha(ACCENT_ORANGE, '18'))
        .accessibilityText('再听一遍玩法')
        .onClick(() => {
          this.speakOpeningHintManually()
        })
        Button({ type: ButtonType.Circle }) {
          Text('✕')
            .fontSize(14)
            .fontColor(INK_SECONDARY)
        }
        .width(32)
        .height(32)
        .backgroundColor(withColorAlpha(ACCENT_ORANGE, '18'))
        .onClick(() => {
          this.handleClosePress()
        })
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  HudRow() {
    Row({ space: 8 }) {
      Column({ space: 1 }) {
        Text('得分')
          .fontSize(10)
          .fontColor(INK_TERTIARY)
        Text(`${this.score}`)
          .fontSize(22)
          .fontWeight(FontWeight.Bolder)
          .fontColor(ACCENT_ORANGE)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (this.combo >= 2) {
        Row({ space: 2 }) {
          Text('🔥')
            .fontSize(14)
          Text(`x${this.combo}`)
            .fontSize(16)
            .fontWeight(FontWeight.Bolder)
            .fontColor('#E0457B')
        }
        .padding({ left: 10, right: 10, top: 4, bottom: 4 })
        .backgroundColor('#FFE6EF')
        .borderRadius(999)
      }

      Row({ space: 4 }) {
        Text('⏱')
          .fontSize(14)
        Text(`${this.timeLeftSec}s`)
          .fontSize(16)
          .fontWeight(FontWeight.Bolder)
          .fontColor(this.timeLeftSec <= 10 && this.phase === 'playing' ? '#E0453A' : INK_PRIMARY)
      }
      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      .backgroundColor('#FFFFFF')
      .borderRadius(999)
      .border({ width: 1, color: '#F0E2CC' })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  TimeBar() {
    Stack({ alignContent: Alignment.Start }) {
      Row()
        .width('100%')
        .height(8)
        .borderRadius(999)
        .backgroundColor('#F2E4CE')
      Row()
        .width(`${this.timePct}%`)
        .height(8)
        .borderRadius(999)
        .linearGradient({
          angle: 90,
          colors: this.timeLeftSec <= 10 && this.phase === 'playing'
            ? [['#FF7A6B', 0.0], ['#E0453A', 1.0]]
            : [['#FFC24B', 0.0], ['#FF9F43', 1.0]]
        })
    }
    .width('100%')
    .height(8)
  }

  @Builder
  BoardArea() {
    Stack({ alignContent: Alignment.Center }) {
      Canvas(this.canvasCtx)
        .width('100%')
        .height('100%')
        .onReady(() => {
          this.redraw()
        })
        .onAreaChange((_oldArea: Area, newArea: Area) => {
          this.canvasW = newArea.width as number
          this.canvasH = newArea.height as number
          this.redraw()
        })
        .onTouch((event: TouchEvent) => {
          this.handleBoardTouch(event)
        })
        .hitTestBehavior(HitTestMode.Block)

      // 欢乐时间横幅（叠在画布顶部，不挤占布局）
      if (this.happyActive && !this.overlayShow) {
        Row() {
          Row({ space: 6 }) {
            Text('🌈')
              .fontSize(16)
            Text(`欢乐时间！得分翻倍 · 剩 ${this.happySecLeft} 秒`)
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor('#FFFFFF')
          }
          .padding({ left: 14, right: 14, top: 6, bottom: 6 })
          .borderRadius(999)
          .linearGradient({
            angle: 90,
            colors: [['#FF7A9B', 0.0], ['#FFB443', 0.5], ['#8B72E0', 1.0]]
          })
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .position({ x: 0, y: 10 })
        .hitTestBehavior(HitTestMode.None)
      }

      if (this.overlayShow && !this.showLeaderboard) {
        this.OverlayLayer()
      }
      if (this.showLeaderboard) {
        this.LeaderboardOverlay()
      }
    }
    .width('100%')
    .aspectRatio(1)
    .constraintSize({ maxWidth: 380 })
    .borderRadius(18)
    .clip(true)
    .border({ width: 3, color: '#FFFFFF' })
    .shadow({ radius: 14, color: 'rgba(70,45,20,0.16)', offsetX: 0, offsetY: 6 })
    .alignSelf(ItemAlign.Center)
  }

  @Builder
  OverlayLayer() {
    if (this.phase === 'countdown') {
      // 倒计时：只叠大数字，不铺遮罩，让孩子先看清 9 个洞的位置
      Column() {
        Text(this.overlayCount)
          .fontSize(78)
          .fontWeight(FontWeight.Bolder)
          .fontColor('#FFFFFF')
          .textShadow({ radius: 18, color: 'rgba(255,145,60,0.9)', offsetX: 0, offsetY: 6 })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .hitTestBehavior(HitTestMode.None)
    } else if (this.overlayIsResult) {
      this.ResultOverlay()
    } else {
      this.StartOverlay()
    }
  }

  @Builder
  StartOverlay() {
    Column({ space: 10 }) {
      Text('🐹')
        .fontSize(52)
      Text('开心打地鼠')
        .fontSize(23)
        .fontWeight(FontWeight.Bolder)
        .fontColor(INK_PRIMARY)
      Text('看到小地鼠就点它\n背上长刺的小刺猬不能点哦')
        .fontSize(12)
        .fontColor(INK_SECONDARY)
        .textAlign(TextAlign.Center)
        .lineHeight(18)

      Row({ space: 8 }) {
        ForEach(WAM_LEVELS, (lv: WamLevel) => {
          this.DifficultyChip(lv)
        }, (lv: WamLevel) => `wam_lv_${lv.difficulty}`)
      }
      .margin({ top: 2 })

      Text(this.starHintText())
        .fontSize(11)
        .fontColor(INK_TERTIARY)

      if (this.bestScore >= 0) {
        Text(`最佳成绩 ${this.bestScore} 分`)
          .fontSize(12)
          .fontColor(GOLD_TEXT)
      }

      Row({ space: 10 }) {
        Button('🏆 排行榜')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(GOLD_TEXT)
          .backgroundColor('#FFF3DC')
          .borderRadius(999)
          .height(42)
          .padding({ left: 16, right: 16 })
          .border({ width: 1.5, color: '#F2D7A0' })
          .onClick(() => {
            this.openLeaderboard()
          })
        Button('开始游戏')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .backgroundColor(ACCENT_ORANGE)
          .borderRadius(999)
          .height(46)
          .padding({ left: 34, right: 34 })
          .onClick(() => {
            this.startGame()
          })
      }
      .margin({ top: 2 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .padding(16)
    .backgroundColor('rgba(255,250,240,0.92)')
  }

  @Builder
  DifficultyChip(lv: WamLevel) {
    Column({ space: 1 }) {
      Text(lv.name)
        .fontSize(13)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.difficulty === lv.difficulty ? '#FFFFFF' : INK_PRIMARY)
      Text(lv.ageLabel)
        .fontSize(10)
        .fontColor(this.difficulty === lv.difficulty ? 'rgba(255,255,255,0.9)' : INK_TERTIARY)
    }
    .padding({ left: 12, right: 12, top: 6, bottom: 6 })
    .borderRadius(12)
    .backgroundColor(this.difficulty === lv.difficulty ? ACCENT_ORANGE : '#FFFFFF')
    .border({ width: 1, color: this.difficulty === lv.difficulty ? ACCENT_ORANGE : '#EFE0CB' })
    .onClick(() => {
      this.pickDifficulty(lv.difficulty)
    })
  }

  /**
   * 排行榜弹层（盖在画布上，参考页「🏆 排行榜」对话框）：
   * 三档切换，每档前 5 名，第一名 🥇 / 第二名 🥈 / 第三名 🥉，其余「N.」；
   * 每行：名次 名字 分数 🔥连击 日期。空榜显示「还没有记录，快去打一局吧」。
   */
  @Builder
  LeaderboardOverlay() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text('🏆 排行榜')
          .fontSize(18)
          .fontWeight(FontWeight.Bolder)
          .fontColor(INK_PRIMARY)
        Blank()
        Button({ type: ButtonType.Circle }) {
          Text('✕')
            .fontSize(13)
            .fontColor(INK_SECONDARY)
        }
        .width(28)
        .height(28)
        .backgroundColor('#F2E4CE')
        .onClick(() => {
          this.closeLeaderboard()
        })
      }
      .width('100%')

      // 三档切换（各自前 5）
      Row({ space: 6 }) {
        ForEach(WAM_LEVELS, (lv: WamLevel) => {
          Text(lv.name)
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.leaderboardDifficulty === lv.difficulty ? '#FFFFFF' : INK_SECONDARY)
            .padding({ left: 12, right: 12, top: 5, bottom: 5 })
            .borderRadius(999)
            .backgroundColor(this.leaderboardDifficulty === lv.difficulty ? ACCENT_ORANGE : '#FFFFFF')
            .border({ width: 1, color: this.leaderboardDifficulty === lv.difficulty ? ACCENT_ORANGE : '#E8DAC4' })
            .onClick(() => {
              this.pickLeaderboardDifficulty(lv.difficulty)
            })
        }, (lv: WamLevel) => `lb_lv_${lv.difficulty}`)
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)

      if (!this.hasLeaderboardFor(this.leaderboardDifficulty)) {
        Column({ space: 6 }) {
          Text('☁️')
            .fontSize(34)
          Text('还没有记录')
            .fontSize(13)
            .fontColor(INK_SECONDARY)
          Text('打一局就能上榜啦')
            .fontSize(11)
            .fontColor(INK_TERTIARY)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        Column({ space: 5 }) {
          ForEach(this.leaderboardRows(), (entry: WamLeaderboardEntry, index: number) => {
            Row({ space: 6 }) {
              Text(whackAMoleMedal(index + 1))
                .fontSize(15)
                .width(30)
                .textAlign(TextAlign.Center)
              Text(entry.name)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(INK_PRIMARY)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
              if (entry.maxCombo > 0) {
                Text(`🔥${entry.maxCombo}`)
                  .fontSize(11)
                  .fontColor('#E0457B')
                  .width(38)
              }
              Text(`${entry.score}`)
                .fontSize(15)
                .fontWeight(FontWeight.Bolder)
                .fontColor(ACCENT_ORANGE)
                .width(48)
                .textAlign(TextAlign.End)
              Text(entry.date)
                .fontSize(9)
                .fontColor(INK_TERTIARY)
                .width(66)
                .textAlign(TextAlign.End)
            }
            .width('100%')
            .padding({ left: 8, right: 8, top: 6, bottom: 6 })
            .borderRadius(10)
            .backgroundColor(this.isNewLeaderboardRow(entry) ? '#FFF1D6' : '#FFFFFF')
            .border({
              width: this.isNewLeaderboardRow(entry) ? 1.5 : 1,
              color: this.isNewLeaderboardRow(entry) ? '#FFC24B' : '#F0E2CC'
            })
          }, (entry: WamLeaderboardEntry, index: number) => this.leaderboardRowKey(entry, index))
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Start)
        .padding({ top: 2 })
      }

      Text('每档保留前 5 名 · 打地鼠 + 连击越多分越高')
        .fontSize(10)
        .fontColor(INK_TERTIARY)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 10 })
    .backgroundColor('rgba(255,250,240,0.97)')
  }

  @Builder
  ResultOverlay() {
    Column({ space: 8 }) {
      if (this.overlayNewBest) {
        Text('🎉 新纪录！')
          .fontSize(15)
          .fontWeight(FontWeight.Bolder)
          .fontColor('#E0457B')
      }
      Text(this.overlayStars >= 3 ? '🏆' : (this.overlayStars === 2 ? '🌟' : '💪'))
        .fontSize(44)
      // 三颗星
      Row({ space: 4 }) {
        Text('★')
          .fontSize(28)
          .fontColor(this.overlayStars >= 1 ? '#FFC13A' : '#E8DCC8')
        Text('★')
          .fontSize(28)
          .fontColor(this.overlayStars >= 2 ? '#FFC13A' : '#E8DCC8')
        Text('★')
          .fontSize(28)
          .fontColor(this.overlayStars >= 3 ? '#FFC13A' : '#E8DCC8')
      }
      Text(this.overlayTitle)
        .fontSize(20)
        .fontWeight(FontWeight.Bolder)
        .fontColor(INK_PRIMARY)
      Text(`${this.score} 分`)
        .fontSize(26)
        .fontWeight(FontWeight.Bolder)
        .fontColor(ACCENT_ORANGE)
      Text(this.overlaySub)
        .fontSize(11)
        .fontColor(INK_SECONDARY)
        .textAlign(TextAlign.Center)

      if (this.overlayStars < 3) {
        Text(this.overlayStars === 1
          ? `再得 ${Math.max(0, getWamLevel(this.resultDifficulty()).starTwo - this.score)} 分就 2 星啦`
          : `再得 ${Math.max(0, getWamLevel(this.resultDifficulty()).starThree - this.score)} 分就 3 星啦`)
          .fontSize(11)
          .fontColor(GOLD_TEXT)
      }

      if (this.overlayRank > 0) {
        Text(`🏆 排行榜第 ${this.overlayRank} 名`)
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor(GOLD_TEXT)
      }

      // 结果页也能直接换难度再来一局（不必先回开始页）
      Row({ space: 6 }) {
        ForEach(WAM_LEVELS, (lv: WamLevel) => {
          Text(lv.name)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.difficulty === lv.difficulty ? '#FFFFFF' : INK_SECONDARY)
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .borderRadius(999)
            .backgroundColor(this.difficulty === lv.difficulty ? ACCENT_ORANGE : '#FFFFFF')
            .border({ width: 1, color: this.difficulty === lv.difficulty ? ACCENT_ORANGE : '#E8DAC4' })
            .onClick(() => {
              this.switchDifficultyForNextRound(lv.difficulty)
            })
        }, (lv: WamLevel) => `wam_result_lv_${lv.difficulty}`)
      }
      .margin({ top: 2 })

      Row({ space: 10 }) {
        Button('🏆 排行榜')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(GOLD_TEXT)
          .backgroundColor('#FFF3DC')
          .borderRadius(999)
          .height(42)
          .padding({ left: 14, right: 14 })
          .border({ width: 1, color: '#F2D7A0' })
          .onClick(() => {
            this.openLeaderboard()
          })
        Button('再来一局')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .backgroundColor(ACCENT_ORANGE)
          .borderRadius(999)
          .height(42)
          .padding({ left: 22, right: 22 })
          .onClick(() => {
            this.handleOverlayPrimary()
          })
        if (this.overlayShowSessionDone) {
          Button('玩够了')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(INK_SECONDARY)
            .backgroundColor('#FFFFFF')
            .borderRadius(999)
            .height(42)
            .padding({ left: 16, right: 16 })
            .border({ width: 1, color: '#E8DAC4' })
            .onClick(() => {
              this.handleQuitSession()
            })
        }
      }
      .margin({ top: 4 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .padding(16)
    .backgroundColor('rgba(255,250,240,0.93)')
  }
}
