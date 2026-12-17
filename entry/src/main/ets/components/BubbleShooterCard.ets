/**
 * BubbleShooterCard - 泡泡龙互动卡片（全屏 sheet）
 *
 * 给 5-9 岁孩子的泡泡龙适配：
 * - 不用计时器，也没有「几分钟内通关」的压力；
 * - 拖动盘面瞄准，虚线 + 幽灵泡泡会提前告诉孩子「这一发会落在哪里」；
 * - 拖动不会误发射，确认后按大按钮「发射」，避免 5 岁孩子手一抖浪费子弹；
 * - 8 种泡泡颜色/形状；「换泡泡」交换当前/下一颗，「小提示」在 73 个方向里挑当枪最优；
 * - 下一颗泡泡只会从「场上还有至少 2 个同色」的颜色里挑，不给孩子场上根本没有的颜色；
 * - 20 档难度、每档 3 关；每关初始盘面无现成三连；3-4 色的低 8 档还保证每色有同色对；
 * - 4 个世界（云朵/森林/海洋/星空），逐步出现炸弹、彩虹、冰块；
 * - 目标轮流：清盘 / 救龙蛋 / 限发数清盘 / 收集星星泡泡；每关一张贴纸，首次通关解锁；
 * - 学习模式：颜色/形状/数字(1-20)/字母(A-Z) 显示在泡泡上，破泡时语音读出；
 * - 逐关进度持久化；一档的 3 关都通关后，下次自动从下一难度开始；
 * - 每通过一关 1 颗星，放弃/没通关 0 颗（一次 session 通过几关就是几颗）；
 * - 一局结束不提交，累计 session（镜像 ChainFactoryCard），孩子点「玩够了」/「不玩了」
 *   或卡片销毁时才提交一次；提交后 approvalState 变 answered，卡片会从消息流消失。
 *
 * 为什么不直接用「松手发射」：5 岁孩子的手指常常在瞄准过程中抖动或误触，
 * 一旦松手就浪费一发；把发射做成独立的 44vp 大按钮更稳，也让「换泡泡 / 小提示」
 * 可以在不打断瞄准的情况下使用。瞄准虚线和落点幽灵会让「按压-移动-按按钮」
 * 的因果关系清楚可见。
 *
 * 音频：SoundPool 循环 BGM + 9 个反馈音，卡片有「♪ 开/关」；学习模式破泡时
 * 通过 TTSService 朗读颜色/形状/数字/字母（同样受总静音开关控制）。
 * 画面全部 Canvas 自绘（镜像 ChainFactoryCard / SnakeCard），无第三方依赖。
 */

import { common } from '@kit.AbilityKit'
import { ToolCall } from '../models/ChatModels'
import { CardShell } from './cardshell/CardShell'
import { CardShellConfig } from './cardshell/CardShellTypes'
import { CardShellState } from './cardshell/CardShellState'
import { BubbleShooterAudioService } from '../services/BubbleShooterAudioService'
import { BubbleShooterProgressService, getBubbleShooterProgressService } from '../services/BubbleShooterProgressService'
import { ServiceRegistry } from '../services/ServiceRegistry'
import {
  BUBBLE_MAX_ANGLE,
  BubbleGeometry,
  BubbleHint,
  BubblePoint,
  BubbleRng,
  BubbleShotResult,
  BubbleShotSimulation,
  BubbleSpecialState,
  applyBubbleShot,
  bubbleCellX,
  bubbleCellY,
  computeBubbleGeometry,
  countBubbles,
  createBubbleSpecialState,
  findBestBubbleShot,
  findBubbleBounceIndices,
  hasBubbleColor,
  pickBubbleColor,
  simulateBubbleShot
} from '../utils/BubbleShooterLogic'
import { BUBBLE_SHOOTER_MAX_DIFFICULTY, BubbleLevelSpec, levelsOfBubbleDifficulty } from '../utils/BubbleShooterLevels'
import {
  bubbleLearnDisplayText,
  bubbleLearnModeLabel,
  bubbleLearnSpeakText,
  nextBubbleLearnMode
} from '../utils/BubbleShooterLearn'
import {
  BUBBLE_GOAL_RESCUE,
  BUBBLE_GOAL_STARS,
  bubbleGoalHeadBadge,
  bubbleGoalHint,
  bubbleGoalNeedsTargets,
  bubbleGoalWinText
} from '../utils/BubbleShooterGoals'
import {
  BUBBLE_STICKERS,
  BubbleStickerSpec,
  bubbleStickerCount,
  bubbleStickerForLevelIndex
} from '../utils/BubbleShooterStickers'
import { BUBBLE_WORLDS, BubbleWorldSpec, bubbleWorldForDifficulty } from '../utils/BubbleShooterWorlds'
import { BubbleLevelRuntime, buildBubbleLevelRuntime } from '../utils/BubbleShooterSetup'
import {
  BubbleShooterArgsValidation,
  validateBubbleShooterArgs
} from '../utils/BubbleShooterValidation'

/** 对外结果载荷（ToolResult 经 recordStarEvent → computeStars 消费） */
export interface BubbleShooterResult {
  completed: boolean
  difficulty: number
  level_id: string
  /** 本次最佳一局的泡泡弹数据（没有通关过时为当前局） */
  shots_total: number
  shots_left: number
  misfires: number
  best_stars: number
  star: number
  rounds_played: number
  rounds_won: number
  session_popped: number
  bubbles_left: number
  next_difficulty: number
  learn_mode: string
  goal: string
  goal_met: boolean
  sticker_unlocked: boolean
  sticker: string
}

interface BubbleFx {
  x: number
  y: number
  color: number
  kind: string
  startMs: number
}

/** 泡泡颜色/形状：红心、黄星、蓝水滴、绿四叶草、紫菱形、橙三角、粉花朵、青六边形 */
const BUBBLE_FILL: string[] = ['#FF6B6B', '#FFC83D', '#4EA8F5', '#52C77A', '#A78BFA', '#FF9F45', '#FF7FB6', '#22C7B8']
const BUBBLE_STROKE: string[] = ['#D94F4F', '#D9A21B', '#2C7CC4', '#2E9E59', '#7C5FD6', '#D97C1A', '#D9518D', '#128F85']
const BUBBLE_GLYPH: string[] = ['#FFFFFF', '#8A5A00', '#FFFFFF', '#FFFFFF', '#FFFFFF', '#FFFFFF', '#FFFFFF', '#FFFFFF']

const DRAGON_BODY: string = '#7ED9B5'
const DRAGON_STROKE: string = '#4AA887'
const HORN_FILL: string = '#FFD45C'
const HORN_STROKE: string = '#D9A21B'
const EYE_WHITE: string = '#FFFFFF'
const PUPIL: string = '#32485A'
const AIM_BLUE: string = '#2F7DE1'
const CARD_SURFACE: string = '#FFFDF8'
const BUTTON_BLUE: string = '#3B82E0'

const DEFAULT_HINT_TEXT: string = '拖一拖瞄准，再点「发射」！3 个同色的连在一起就会消。'
const FLIGHT_SPEED_PER_MS: number = 0.9
const FLIGHT_MIN_MS: number = 150
const ANIM_TICK_MS: number = 20
const EFFECT_POP_MS: number = 300
const EFFECT_FALL_MS: number = 560
const EFFECT_TOTAL_MS: number = 620
const MAX_COLORS: number = BUBBLE_FILL.length

function makeFx(x: number, y: number, color: number, kind: string, startMs: number): BubbleFx {
  const fx: BubbleFx = { x: x, y: y, color: color, kind: kind, startMs: startMs }
  return fx
}

function starTextOf(count: number): string {
  let out: string = ''
  for (let i = 0; i < count; i++) {
    out += '★'
  }
  return out
}

@ComponentV2
export struct BubbleShooterCard {
  @Param toolCall: ToolCall = new ToolCall()
  @Param isAnswered: boolean = false
  @Param answeredPayload: string = ''
  @Param largeSize: boolean = false
  @Event onAnswer: (toolCallId: string, answerJson: string) => void = () => {}
  /** 请求外层关闭全屏 sheet（「不玩了」「玩够了」） */
  @Event onRequestClose: () => void = () => {}

  // ── 游戏状态 ────────────────────────────────────────
  @Local phase: string = 'playing' // playing | flying | resolving | win | lose
  @Local loading: boolean = true
  @Local difficulty: number = 1
  @Local levelIndexInTier: number = 0
  @Local levelName: string = ''
  @Local remainingBubbles: number = 0
  @Local shotsLeft: number = 0
  @Local shotsTotal: number = 0
  @Local hintText: string = DEFAULT_HINT_TEXT
  @Local roundStars: number = 0
  @Local outcomeReason: string = ''
  @Local sessionStars: number = 0
  @Local sessionRoundsWon: number = 0
  @Local sessionRoundsPlayed: number = 0
  @Local difficultyJustCompleted: boolean = false
  @Local soundOn: boolean = true
  @Local learnMode: string = 'off'
  @Local goal: string = 'clear'
  @Local goalRemaining: number = 0
  @Local goalTotal: number = 0
  @Local newStickerUnlocked: boolean = false
  @Local newStickerEmoji: string = ''
  @Local newStickerName: string = ''
  @Local showStickerBook: boolean = false

  // ── 棋盘/几何（Canvas 手动重绘，无需响应式）──────────
  private level: BubbleLevelSpec | null = null
  private board: number[][] = []
  private colors: number = 3
  private geo: BubbleGeometry = computeBubbleGeometry(0, 0, 1)
  private angle: number = 0
  private preview: BubbleShotSimulation | null = null
  private queueRng: BubbleRng = new BubbleRng(1)
  private currentColor: number = 0
  private nextColor: number = 0
  private misfires: number = 0
  private goalTargets: Set<string> = new Set<string>()
  private specialState: BubbleSpecialState = createBubbleSpecialState()
  private requestedDifficulty: number = 0
  private progress: BubbleShooterProgressService = getBubbleShooterProgressService()
  private audio: BubbleShooterAudioService = new BubbleShooterAudioService()
  private appBackgroundListener = (): void => {
    this.audio.pauseForBackground()
  }
  private bounceIndices: number[] = []
  private bounceNext: number = 0
  private delayedSfxTimerId: number = -1

  // ── Canvas ──────────────────────────────────────────
  private canvasCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(
    new RenderingContextSettings(true)
  )
  private canvasW: number = 0
  private canvasH: number = 0

  // ── 飞行/消除动画 ────────────────────────────────────
  private flightPath: BubblePoint[] = []
  private flightStartMs: number = 0
  private flightDurationMs: number = 0
  private flyingColor: number = 0
  private flyingX: number = 0
  private flyingY: number = 0
  private flyingActive: boolean = false
  private effects: BubbleFx[] = []
  private effectsEndMs: number = 0
  private pendingOutcome: string = ''
  private pendingReason: string = ''
  private animTimerId: number = -1

  // ── Session 聚合 ─────────────────────────────────────
  private bestShotsLeft: number = 0
  private bestShotsTotal: number = 0
  private bestMisfires: number = 0
  private bestLevelId: string = ''
  private sessionPopped: number = 0
  private submitted: boolean = false
  private disposed: boolean = false

  private shellState: CardShellState = new CardShellState()

  aboutToAppear(): void {
    const validation: BubbleShooterArgsValidation = validateBubbleShooterArgs(this.toolCall.arguments)
    this.requestedDifficulty = validation.ok ? validation.difficulty : 0
    this.learnMode = validation.ok ? validation.learnMode : 'off'
    this.difficulty = 1
    this.loading = true
    this.sessionStars = 0
    this.sessionRoundsWon = 0
    this.sessionRoundsPlayed = 0
    this.sessionPopped = 0
    this.bestShotsLeft = 0
    this.bestShotsTotal = 0
    this.bestMisfires = 0
    this.bestLevelId = ''
    this.difficultyJustCompleted = false
    this.goal = 'clear'
    this.goalRemaining = 0
    this.goalTotal = 0
    this.goalTargets.clear()
    this.newStickerUnlocked = false
    this.newStickerEmoji = ''
    this.newStickerName = ''
    this.showStickerBook = false
    this.startAudio()
    try {
      getContext(this).eventHub.on('app_background', this.appBackgroundListener)
    } catch (_error) {
      // 没有 eventHub 时不影响游戏
    }
    this.initProgressAndLevel()
  }

  /**
   * 读存档后再开局：不传 difficulty（或传 0）时自动从第一个没完成的难度开始；
   * 传 1-20 是手动指定。无论哪种，都从该难度第一个未通关的关卡开始。
   */
  private async initProgressAndLevel(): Promise<void> {
    try {
      await this.progress.ensureLoaded()
    } catch (_error) {
      // 读失败也按空进度继续
    }
    if (this.disposed) {
      return
    }
    let target: number = this.requestedDifficulty
    if (target <= 0) {
      target = this.progress.getAutoStartDifficulty()
    }
    target = Math.max(1, Math.min(BUBBLE_SHOOTER_MAX_DIFFICULTY, target))
    this.difficulty = target
    let startIndex: number = this.progress.getFirstUnclearedLevelIndex(target)
    if (startIndex < 0) {
      startIndex = 0
    }
    this.loadLevel(startIndex)
    this.loading = false
  }

  aboutToDisappear(): void {
    this.disposed = true
    this.clearAnimTimer()
    this.clearDelayedSfx()
    try {
      getContext(this).eventHub.off('app_background', this.appBackgroundListener)
    } catch (_error) {
      // ignore
    }
    // 先收音频，避免 sheet 关闭动画期间 BGM 还在播
    this.audio.release()
    this.finalizePendingIfAny()
    // 孩子直接切走会话或下拉关闭 sheet 时不能丢结果
    this.submitOnce()
  }

  private startAudio(): void {
    if (this.isAnswered) {
      return
    }
    try {
      const context = getContext(this) as common.UIAbilityContext
      this.audio.setSoundOn(this.soundOn)
      this.audio.init(context).catch((_error: Object) => {
        // 音频不可用不影响游戏
      })
    } catch (_error) {
      // 无音频上下文时静默降级
    }
  }

  private handleToggleSound(): void {
    this.soundOn = !this.soundOn
    this.audio.setSoundOn(this.soundOn)
  }

  private clearDelayedSfx(): void {
    if (this.delayedSfxTimerId >= 0) {
      clearTimeout(this.delayedSfxTimerId)
      this.delayedSfxTimerId = -1
    }
  }

  private resetBounceSfx(): void {
    this.bounceIndices = []
    this.bounceNext = 0
  }

  /** 飞行进度越过墙点索引时播撞墙音；同一枪最多每面墙响一次 */
  private updateBounceSfx(progress: number): void {
    if (this.bounceIndices.length === 0 || this.flightPath.length < 2) {
      return
    }
    const index: number = progress * (this.flightPath.length - 1)
    while (this.bounceNext < this.bounceIndices.length &&
      index >= this.bounceIndices[this.bounceNext]) {
      this.audio.playSfx('bounce')
      this.bounceNext++
    }
  }

  // ─────────────────────────────────────────────────────
  // 初始化 / 切关
  // ─────────────────────────────────────────────────────

  private loadLevel(index: number): void {
    const pool: BubbleLevelSpec[] = levelsOfBubbleDifficulty(this.difficulty)
    if (pool.length === 0) {
      return
    }
    const safeIndex: number = ((index % pool.length) + pool.length) % pool.length
    this.levelIndexInTier = safeIndex
    const level: BubbleLevelSpec = pool[safeIndex]
    this.level = level
    this.levelName = level.name
    this.colors = Math.max(1, Math.min(MAX_COLORS, level.colors))
    this.clearDelayedSfx()
    this.resetBounceSfx()
    const runtime: BubbleLevelRuntime = buildBubbleLevelRuntime(level)
    this.board = runtime.board
    this.specialState = runtime.specials
    this.goal = level.goal
    this.goalTargets = runtime.targets
    this.goalTotal = this.goalTargets.size
    this.goalRemaining = this.goalTotal
    this.showStickerBook = false
    this.newStickerUnlocked = false
    this.newStickerEmoji = ''
    this.newStickerName = ''
    this.shotsTotal = level.shots
    this.shotsLeft = level.shots
    this.misfires = 0
    this.remainingBubbles = countBubbles(this.board)
    this.queueRng = new BubbleRng(level.queueSeed)
    this.currentColor = pickBubbleColor(this.board, this.colors, this.queueRng)
    this.nextColor = pickBubbleColor(this.board, this.colors, this.queueRng)
    this.angle = 0
    this.preview = null
    this.phase = 'playing'
    this.roundStars = 0
    this.difficultyJustCompleted = false
    this.outcomeReason = ''
    this.pendingOutcome = ''
    this.pendingReason = ''
    this.effects = []
    this.flyingActive = false
    this.flightPath = []
    this.clearAnimTimer()
    this.hintText = bubbleGoalHint(level.goal, this.goalTotal, level.shots)
    if (this.canvasW > 0 && this.canvasH > 0) {
      this.geo = computeBubbleGeometry(this.canvasW, this.canvasH, level.rows)
    }
    this.recomputePreview()
    this.refreshShell()
    this.redraw()
    this.audio.resumeAfterBackground()
  }

  /** 当前难度三关都过之后，下一难度（跳过已完成的更高档）；封顶在最大难度 */
  private nextDifficultyAfterCompletion(): number {
    let next: number = this.difficulty + 1
    while (next <= BUBBLE_SHOOTER_MAX_DIFFICULTY && this.progress.isDifficultyComplete(next)) {
      next++
    }
    if (next > BUBBLE_SHOOTER_MAX_DIFFICULTY) {
      next = BUBBLE_SHOOTER_MAX_DIFFICULTY
    }
    return next
  }

  private nextLevel(): void {
    if (this.level === null) {
      return
    }
    if (this.progress.isDifficultyComplete(this.difficulty)) {
      this.difficulty = this.nextDifficultyAfterCompletion()
    }
    let index: number = this.progress.getFirstUnclearedLevelIndex(this.difficulty)
    if (index < 0) {
      index = 0
    }
    this.loadLevel(index)
  }

  private retryLevel(): void {
    this.loadLevel(this.levelIndexInTier)
  }

  private refreshShell(): void {
    this.shellState.headBadge = bubbleGoalHeadBadge(
      this.goal,
      this.goalRemaining,
      this.goalTotal,
      this.remainingBubbles
    )
    this.shellState.headPill = '泡泡弹 ' + this.shotsLeft.toString()
    this.shellState.headPillColor = this.shotsLeft <= 3 ? '#E24B4A' : '#8B72E0'
  }

  // ─────────────────────────────────────────────────────
  // 几何 / 瞄准 / 发射
  // ─────────────────────────────────────────────────────

  private recomputePreview(): void {
    if (this.phase !== 'playing' || this.level === null || this.geo.radius <= 0 || this.board.length === 0) {
      this.preview = null
      return
    }
    this.preview = simulateBubbleShot(this.board, this.angle, this.geo)
  }

  private updateGeometry(width: number, height: number): void {
    this.canvasW = width
    this.canvasH = height
    if (width <= 0 || height <= 0 || this.level === null) {
      return
    }
    this.geo = computeBubbleGeometry(width, height, this.level.rows)
    this.recomputePreview()
    this.redraw()
  }

  private handleTouch(event: TouchEvent): void {
    if (this.phase !== 'playing' || this.level === null || this.geo.radius <= 0) {
      return
    }
    this.audio.resumeAfterBackground()
    if (event.type !== TouchType.Down && event.type !== TouchType.Move) {
      return
    }
    if (event.touches.length <= 0) {
      return
    }
    const touch: TouchObject = event.touches[0]
    const x: number = touch.x
    const y: number = touch.y
    // 手指落在泡泡龙所在的下方区域时不改角度，避免误触
    if (y > this.geo.shooterY + this.geo.radius * 0.5) {
      return
    }
    // 下一颗泡泡只用于展示，点它不该改瞄准方向
    const nextX: number = this.geo.shooterX + this.geo.radius * 4.4
    const nextY: number = this.geo.shooterY - this.geo.radius * 0.1
    const nextDx: number = x - nextX
    const nextDy: number = y - nextY
    const nextGuard: number = this.geo.radius * 1.2
    if (nextDx * nextDx + nextDy * nextDy <= nextGuard * nextGuard) {
      return
    }
    const dx: number = x - this.geo.shooterX
    const dy: number = Math.max(this.geo.radius * 0.5, this.geo.shooterY - y)
    let nextAngle: number = Math.atan2(dx, dy)
    if (nextAngle < -BUBBLE_MAX_ANGLE) {
      nextAngle = -BUBBLE_MAX_ANGLE
    }
    if (nextAngle > BUBBLE_MAX_ANGLE) {
      nextAngle = BUBBLE_MAX_ANGLE
    }
    this.angle = nextAngle
    this.recomputePreview()
    this.redraw()
  }

  private handleFire(): void {
    if (this.phase !== 'playing' || this.level === null || this.shotsLeft <= 0) {
      return
    }
    this.audio.resumeAfterBackground()
    const sim: BubbleShotSimulation = simulateBubbleShot(this.board, this.angle, this.geo)
    if (!sim.valid) {
      this.hintText = '这个角度接不住泡泡，换个方向试试。'
      this.redraw()
      return
    }
    const path: BubblePoint[] = []
    for (let i = 0; i < sim.path.length; i++) {
      const point: BubblePoint = { x: sim.path[i].x, y: sim.path[i].y }
      path.push(point)
    }
    const landing: BubblePoint = {
      x: bubbleCellX(sim.snapRow, sim.snapCol, this.geo),
      y: bubbleCellY(sim.snapRow, this.geo)
    }
    path.push(landing)
    let length: number = 0
    for (let i = 1; i < path.length; i++) {
      const dx: number = path[i].x - path[i - 1].x
      const dy: number = path[i].y - path[i - 1].y
      length += Math.sqrt(dx * dx + dy * dy)
    }
    this.resetBounceSfx()
    this.bounceIndices = findBubbleBounceIndices(sim.path, this.geo)
    this.audio.playSfx('fire')
    this.flightPath = path
    this.flightStartMs = Date.now()
    this.flightDurationMs = Math.max(FLIGHT_MIN_MS, length / FLIGHT_SPEED_PER_MS)
    this.flyingColor = this.currentColor
    this.flyingX = path.length > 0 ? path[0].x : this.geo.shooterX
    this.flyingY = path.length > 0 ? path[0].y : this.geo.shooterY
    this.flyingActive = true
    this.preview = null
    this.phase = 'flying'
    this.hintText = '泡泡飞出去啦～'
    this.ensureAnimTimer()
    this.redraw()
  }

  private handleSwap(): void {
    if (this.phase !== 'playing') {
      return
    }
    this.audio.resumeAfterBackground()
    const tmp: number = this.currentColor
    this.currentColor = this.nextColor
    this.nextColor = tmp
    this.audio.playSfx('swap')
    this.hintText = '换好啦！再瞄一瞄。'
    this.recomputePreview()
    this.redraw()
  }

  private handleCycleLearnMode(): void {
    this.learnMode = nextBubbleLearnMode(this.learnMode)
    this.redraw()
  }

  private speakLearn(colorIndex: number): void {
    if (!this.soundOn || this.learnMode === 'off') {
      return
    }
    const text: string = bubbleLearnSpeakText(
      this.learnMode,
      colorIndex,
      this.difficulty,
      this.levelIndexInTier
    )
    if (text === '') {
      return
    }
    try {
      ServiceRegistry.tts().speak(text, {
        onStart: () => {},
        onComplete: () => {},
        onError: (_error: string) => {}
      }, 0.9).catch((_e: Error) => {})
    } catch (_error) {
      // TTS 未初始化/不可用时安静降级
    }
  }

  private handleHint(): void {
    if (this.phase !== 'playing') {
      return
    }
    this.audio.resumeAfterBackground()
    const hint: BubbleHint = findBestBubbleShot(
      this.board, this.currentColor, this.geo, this.specialState
    )
    if (!hint.found) {
      this.hintText = '这个位置有点难，换个方向试试。'
      this.redraw()
      return
    }
    this.audio.playSfx('hint')
    this.angle = hint.angle
    if (hint.poppedCount > 0) {
      const total: number = hint.poppedCount + hint.floatingCount
      this.hintText = '提示：试试这个方向，可以消掉 ' + total.toString() + ' 个泡泡！'
    } else if (hint.iceBrokenCount > 0) {
      this.hintText = '提示：这个方向可以打碎冰块！'
    } else if (hint.sameNeighbors > 0) {
      this.hintText = '提示：先接到同色的泡泡上，下一次就能消掉。'
    } else {
      this.hintText = '提示：先试试这个方向。'
    }
    this.recomputePreview()
    this.redraw()
  }

  // ─────────────────────────────────────────────────────
  // 发射后的动画/结算
  // ─────────────────────────────────────────────────────

  private sampleFlight(progress: number): void {
    if (this.flightPath.length === 0) {
      return
    }
    this.updateBounceSfx(progress)
    const maxIndex: number = this.flightPath.length - 1
    const f: number = Math.max(0, Math.min(1, progress)) * maxIndex
    const i: number = Math.floor(f)
    const j: number = Math.min(maxIndex, i + 1)
    const t: number = f - i
    const a: BubblePoint = this.flightPath[i]
    const b: BubblePoint = this.flightPath[j]
    this.flyingX = a.x + (b.x - a.x) * t
    this.flyingY = a.y + (b.y - a.y) * t
  }

  private finishFlight(now: number): void {
    const outcome: BubbleShotResult = applyBubbleShot(
      this.board, this.currentColor, this.angle, this.geo, this.specialState
    )
    this.flyingActive = false
    this.flightPath = []
    if (!outcome.valid) {
      this.phase = 'playing'
      this.hintText = '这一发没能落下，换个方向试试。'
      this.ensureColorsForBoard()
      this.recomputePreview()
      this.clearAnimTimer()
      this.redraw()
      return
    }
    this.shotsLeft = Math.max(0, this.shotsLeft - 1)
    if (outcome.misfire) {
      this.misfires++
    }
    this.remainingBubbles = outcome.bubblesLeft
    this.sessionPopped += outcome.poppedCount + outcome.floatingCount

    this.effects = []
    for (let i = 0; i < outcome.poppedCells.length; i++) {
      const cell = outcome.poppedCells[i]
      this.effects.push(makeFx(
        bubbleCellX(cell.row, cell.col, this.geo),
        bubbleCellY(cell.row, this.geo),
        cell.color,
        'pop',
        now
      ))
    }
    for (let i = 0; i < outcome.floatingCells.length; i++) {
      const cell = outcome.floatingCells[i]
      this.effects.push(makeFx(
        bubbleCellX(cell.row, cell.col, this.geo),
        bubbleCellY(cell.row, this.geo),
        cell.color,
        'fall',
        now
      ))
    }
    this.effectsEndMs = now + (this.effects.length > 0 ? EFFECT_TOTAL_MS : 0)

    this.clearDelayedSfx()
    if (outcome.poppedCount > 0) {
      this.audio.playSfx('pop')
      this.speakLearn(this.currentColor)
      if (outcome.floatingCount > 0) {
        this.delayedSfxTimerId = setTimeout(() => {
          this.delayedSfxTimerId = -1
          this.audio.playSfx('drop')
        }, 170)
      }
    } else {
      this.audio.playSfx('stick')
    }

    // 目标泡泡：被消掉或悬空掉落都算完成
    for (let i = 0; i < outcome.poppedCells.length; i++) {
      const key: string = outcome.poppedCells[i].row.toString() + ',' +
        outcome.poppedCells[i].col.toString()
      if (this.goalTargets.has(key)) {
        this.goalTargets.delete(key)
        if (this.goalRemaining > 0) {
          this.goalRemaining--
        }
      }
    }
    for (let i = 0; i < outcome.floatingCells.length; i++) {
      const key: string = outcome.floatingCells[i].row.toString() + ',' +
        outcome.floatingCells[i].col.toString()
      if (this.goalTargets.has(key)) {
        this.goalTargets.delete(key)
        if (this.goalRemaining > 0) {
          this.goalRemaining--
        }
      }
    }

    this.pendingOutcome = ''
    this.pendingReason = ''
    const goalMet: boolean = bubbleGoalNeedsTargets(this.goal) ?
      this.goalRemaining <= 0 : outcome.bubblesLeft === 0
    if (goalMet) {
      this.pendingOutcome = 'win'
    } else if (outcome.overflow) {
      this.pendingOutcome = 'lose'
      this.pendingReason = 'overflow'
    } else if (this.shotsLeft <= 0) {
      this.pendingOutcome = 'lose'
      this.pendingReason = 'shots'
    }

    if (outcome.poppedCount + outcome.floatingCount > 0) {
      if (outcome.floatingCount > 0) {
        this.hintText = '消掉 ' + (outcome.poppedCount + outcome.floatingCount).toString() +
          ' 个泡泡，还有 ' + outcome.floatingCount.toString() + ' 个掉下来啦！'
      } else {
        this.hintText = '消掉 ' + outcome.poppedCount.toString() + ' 个泡泡！'
      }
    } else {
      this.hintText = '这一发没消掉。看看颜色，或者点「小提示」。'
    }
    if (outcome.bombTriggeredCells.length > 0) {
      this.hintText = '炸弹泡泡炸开啦！'
    } else if (outcome.rainbowTriggeredCells.length > 0) {
      this.hintText = '彩虹泡泡清掉一种颜色啦！'
    } else if (outcome.iceBrokenCells.length > 0) {
      this.hintText = '冰块破了一点，下一发就能消掉它啦。'
    }

    this.phase = 'resolving'
    this.refreshShell()
    this.redraw()
  }

  private finishResolution(): void {
    const outcome: string = this.pendingOutcome
    const reason: string = this.pendingReason
    this.pendingOutcome = ''
    this.pendingReason = ''
    this.effects = []
    this.flyingActive = false

    if (outcome === 'win') {
      // 统一规则：每通过一关 1 颗星（session 里通过几关就有几颗）
      this.roundStars = 1
      this.sessionRoundsPlayed++
      this.sessionRoundsWon++
      this.sessionStars = this.sessionRoundsWon
      if (this.sessionRoundsWon === 1 || this.shotsLeft > this.bestShotsLeft) {
        this.bestShotsLeft = this.shotsLeft
        this.bestShotsTotal = this.shotsTotal
        this.bestMisfires = this.misfires
        this.bestLevelId = this.level !== null ? this.level.id : ''
      }
      if (this.level !== null) {
        const firstClear: boolean = this.progress.getClearCount(this.level.id) === 0
        this.progress.recordClear(this.level.id)
        if (firstClear) {
          const globalIndex: number = (this.difficulty - 1) * 3 + this.levelIndexInTier
          const sticker: BubbleStickerSpec = bubbleStickerForLevelIndex(globalIndex)
          this.newStickerUnlocked = true
          this.newStickerEmoji = sticker.emoji
          this.newStickerName = sticker.name
        }
        this.difficultyJustCompleted = this.progress.isDifficultyComplete(this.difficulty)
      }
      this.audio.playSfx('win')
      this.phase = 'win'
      this.hintText = bubbleGoalWinText(this.goal)
      this.refreshShell()
      this.clearAnimTimer()
      return
    }

    if (outcome === 'lose') {
      this.roundStars = 0
      this.difficultyJustCompleted = false
      this.newStickerUnlocked = false
      this.newStickerEmoji = ''
      this.newStickerName = ''
      this.outcomeReason = reason
      this.sessionRoundsPlayed++
      this.audio.playSfx('lose')
      this.phase = 'lose'
      this.hintText = '差一点点，再来一次吧。'
      this.refreshShell()
      this.clearAnimTimer()
      return
    }

    this.currentColor = this.nextColor
    if (!hasBubbleColor(this.board, this.currentColor)) {
      this.currentColor = pickBubbleColor(this.board, this.colors, this.queueRng)
    }
    this.nextColor = pickBubbleColor(this.board, this.colors, this.queueRng)
    this.phase = 'playing'
    this.recomputePreview()
    this.clearAnimTimer()
    this.redraw()
  }

  private ensureColorsForBoard(): void {
    if (this.board.length === 0) {
      return
    }
    if (!hasBubbleColor(this.board, this.currentColor)) {
      this.currentColor = pickBubbleColor(this.board, this.colors, this.queueRng)
    }
    if (!hasBubbleColor(this.board, this.nextColor)) {
      this.nextColor = pickBubbleColor(this.board, this.colors, this.queueRng)
    }
  }

  private onAnimTick(): void {
    if (this.phase !== 'flying' && this.phase !== 'resolving') {
      this.clearAnimTimer()
      return
    }
    const now: number = Date.now()
    if (this.phase === 'flying') {
      const progress: number = (now - this.flightStartMs) / Math.max(1, this.flightDurationMs)
      if (progress >= 1) {
        this.finishFlight(now)
      } else {
        this.sampleFlight(progress)
        this.redraw()
        return
      }
    }
    if (this.phase === 'resolving') {
      if (now >= this.effectsEndMs) {
        this.finishResolution()
      }
    }
    if (this.phase === 'flying' || this.phase === 'resolving') {
      this.redraw()
    }
  }

  private ensureAnimTimer(): void {
    if (this.animTimerId >= 0) {
      return
    }
    this.animTimerId = setInterval(() => {
      this.onAnimTick()
    }, ANIM_TICK_MS)
  }

  private clearAnimTimer(): void {
    if (this.animTimerId >= 0) {
      clearInterval(this.animTimerId)
      this.animTimerId = -1
    }
  }

  // ─────────────────────────────────────────────────────
  // 提交 / 退出
  // ─────────────────────────────────────────────────────

  /** 动画尚未播完就被关闭时，先把已经判定的胜负落账，别把刚赢的一局丢掉 */
  private finalizePendingIfAny(): void {
    if (this.phase === 'resolving' && this.pendingOutcome !== '') {
      this.finishResolution()
    }
  }

  private isStickerUnlocked(sticker: BubbleStickerSpec): boolean {
    return this.progress.getClearCount(sticker.levelId) > 0
  }

  private submitOnce(): void {
    if (this.submitted) {
      return
    }
    this.submitted = true
    const completed: boolean = this.sessionRoundsWon > 0
    const result: BubbleShooterResult = {
      completed: completed,
      difficulty: this.difficulty,
      level_id: completed ? this.bestLevelId : (this.level !== null ? this.level.id : ''),
      shots_total: completed ? this.bestShotsTotal : this.shotsTotal,
      shots_left: completed ? this.bestShotsLeft : this.shotsLeft,
      misfires: completed ? this.bestMisfires : this.misfires,
      best_stars: this.sessionStars,
      star: this.sessionStars,
      rounds_played: this.sessionRoundsPlayed,
      rounds_won: this.sessionRoundsWon,
      session_popped: this.sessionPopped,
      bubbles_left: this.remainingBubbles,
      next_difficulty: this.progress.getAutoStartDifficulty(),
      learn_mode: this.learnMode,
      goal: this.goal,
      goal_met: this.phase === 'win',
      sticker_unlocked: this.newStickerUnlocked,
      sticker: this.newStickerUnlocked ? this.newStickerEmoji + ' ' + this.newStickerName : ''
    }
    this.onAnswer(this.toolCall.id, JSON.stringify(result))
  }

  private handleGiveUp(): void {
    this.clearAnimTimer()
    this.finalizePendingIfAny()
    this.shellState.isFinished = true
    this.submitOnce()
    this.onRequestClose()
  }

  private handleQuitSession(): void {
    this.clearAnimTimer()
    this.finalizePendingIfAny()
    this.shellState.isFinished = true
    this.submitOnce()
    this.onRequestClose()
  }

  // ─────────────────────────────────────────────────────
  // CardShell 配置
  // ─────────────────────────────────────────────────────

  private shellConfig(): CardShellConfig {
    return {
      title: '泡泡龙',
      subtitle: this.loading ? '正在准备泡泡…' :
        bubbleWorldForDifficulty(this.difficulty).name + ' · 难度 ' +
          this.difficulty.toString() + '/' + BUBBLE_SHOOTER_MAX_DIFFICULTY.toString() +
          ' · 第 ' + (this.levelIndexInTier + 1).toString() + '/3 关',
      icon: $r('sys.symbol.dot_grid_2x2'),
      stem: '',
      hasAudio: false,
      usesConfirm: false,
      feedbackTitleCorrect: '泡泡消完啦！',
      correctAnswerLabel: '',
      feedbackAboveSlot: true,
      usesGiveUp: true,
      giveUpLabel: '不玩了'
    }
  }

  // ─────────────────────────────────────────────────────
  // 视图
  // ─────────────────────────────────────────────────────

  build() {
    CardShell({
      config: this.shellConfig(),
      state: this.shellState,
      isAnswered: this.isAnswered,
      onGiveUp: () => {
        this.handleGiveUp()
      }
    }) {
      if (this.loading) {
        this.LoadingPanel()
      } else if (this.showStickerBook) {
        this.StickerBookPanel()
      } else if (this.phase === 'win' || this.phase === 'lose') {
        this.ResultPanel()
      } else {
        this.GameArea()
        this.ActionBar()
      }
    }
  }

  @Builder
  StickerBookPanel() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text('贴纸本 ' + this.progress.getStickerCount().toString() + '/' +
          bubbleStickerCount().toString())
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor('#2E4860')
          .layoutWeight(1)
        Button('返回')
          .type(ButtonType.Normal)
          .height(32)
          .fontSize(12)
          .fontColor('#2E6D90')
          .backgroundColor('#E6F3FB')
          .borderRadius(16)
          .padding({ left: 12, right: 12, top: 0, bottom: 0 })
          .onClick(() => {
            this.showStickerBook = false
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column({ space: 10 }) {
          ForEach(BUBBLE_WORLDS, (world: BubbleWorldSpec) => {
            Column({ space: 4 }) {
              Text(world.name + ' · ' + world.subtitle)
                .fontSize(11)
                .fontColor('#7A8E9C')
              Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
                ForEach(BUBBLE_STICKERS, (sticker: BubbleStickerSpec) => {
                  if (sticker.worldId === world.id) {
                    this.StickerCell(sticker)
                  }
                })
              }
              .width('100%')
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          })
        }
        .width('100%')
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  StickerCell(sticker: BubbleStickerSpec) {
    Column({ space: 1 }) {
      Text(this.isStickerUnlocked(sticker) ? sticker.emoji : '🔒')
        .fontSize(24)
        .opacity(this.isStickerUnlocked(sticker) ? 1 : 0.35)
      Text(sticker.name)
        .fontSize(8)
        .fontColor(this.isStickerUnlocked(sticker) ? '#5A7080' : '#AAB4BC')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width(50)
    .height(58)
    .margin({ right: 4, bottom: 4 })
    .padding({ top: 4 })
    .borderRadius(10)
    .backgroundColor(this.isStickerUnlocked(sticker) ? '#FFF9E8' : '#F5F6F7')
    .border({ width: 1, color: this.isStickerUnlocked(sticker) ? '#F0D9A6' : '#E6EAED' })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  LoadingPanel() {
    Column({ space: 12 }) {
      LoadingProgress()
        .width(34)
        .height(34)
        .color(BUTTON_BLUE)
      Text('正在准备泡泡…')
        .fontSize(14)
        .fontColor('#5A7080')
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  GameArea() {
    Stack({ alignContent: Alignment.Center }) {
      Canvas(this.canvasCtx)
        .width('100%')
        .height('100%')
        .onReady(() => {
          this.redraw()
        })
        .onAreaChange((_oldArea: Area, newArea: Area) => {
          this.updateGeometry(newArea.width as number, newArea.height as number)
        })
        .onTouch((event: TouchEvent) => {
          event.stopPropagation()
          this.handleTouch(event)
        })
        .hitTestBehavior(HitTestMode.Block)
    }
    .width('100%')
    .layoutWeight(1)
    .borderRadius(16)
    .backgroundColor(bubbleWorldForDifficulty(this.difficulty).skyTop)
    .clip(true)
  }

  @Builder
  LearnToggle() {
    Button() {
      Text('学:' + bubbleLearnModeLabel(this.learnMode))
        .fontSize(10)
        .fontColor(this.learnMode === 'off' ? '#9AA6AE' : '#8A5A00')
        .maxLines(1)
    }
    .type(ButtonType.Normal)
    .height(32)
    .padding({ left: 7, right: 7, top: 0, bottom: 0 })
    .backgroundColor(this.learnMode === 'off' ? '#F1F3F5' : '#FFF3D6')
    .borderRadius(16)
    .border({ width: 1, color: this.learnMode === 'off' ? '#DDE3E7' : '#F0D9A6' })
    .onClick(() => {
      this.handleCycleLearnMode()
    })
  }

  @Builder
  SoundToggle() {
    Button() {
      Row({ space: 2 }) {
        SymbolGlyph($r('sys.symbol.speaker_wave_2'))
          .fontSize(13)
          .fontColor([this.soundOn ? '#2E6D90' : '#9AA6AE'])
        Text(this.soundOn ? '开' : '关')
          .fontSize(11)
          .fontColor(this.soundOn ? '#2E6D90' : '#9AA6AE')
      }
      .alignItems(VerticalAlign.Center)
    }
    .type(ButtonType.Normal)
    .height(32)
    .padding({ left: 8, right: 8, top: 0, bottom: 0 })
    .backgroundColor(this.soundOn ? '#E6F3FB' : '#F1F3F5')
    .borderRadius(16)
    .border({ width: 1, color: this.soundOn ? '#B9D5E8' : '#DDE3E7' })
    .onClick(() => {
      this.handleToggleSound()
    })
  }

  @Builder
  ActionBar() {
    Column({ space: 8 }) {
      Row({ space: 6 }) {
        Text(this.hintText)
          .fontSize(12)
          .fontColor('#4E6B7A')
          .lineHeight(18)
          .layoutWeight(1)
          .constraintSize({ minHeight: 36 })

        this.LearnToggle()
        this.SoundToggle()
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 8 }) {
        Button('换泡泡')
          .layoutWeight(1)
          .height(44)
          .fontSize(14)
          .fontColor('#2E6D90')
          .backgroundColor(Color.Transparent)
          .borderRadius(12)
          .border({ width: 1.5, color: '#B9D5E8' })
          .enabled(this.phase === 'playing')
          .onClick(() => {
            this.handleSwap()
          })

        Button('小提示')
          .layoutWeight(1)
          .height(44)
          .fontSize(14)
          .fontColor('#8A5A00')
          .backgroundColor('#FFF3D6')
          .borderRadius(12)
          .border({ width: 1.5, color: '#F0D9A6' })
          .enabled(this.phase === 'playing')
          .onClick(() => {
            this.handleHint()
          })

        Button('发射')
          .layoutWeight(1.2)
          .height(44)
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(Color.White)
          .backgroundColor(BUTTON_BLUE)
          .borderRadius(12)
          .enabled(this.phase === 'playing' && this.shotsLeft > 0)
          .onClick(() => {
            this.handleFire()
          })
      }
      .width('100%')
    }
    .width('100%')
  }

  @Builder
  ResultPanel() {
    Column({ space: 10 }) {
      Row({ space: 6 }) {
        Blank()
        Button('贴纸本 ' + this.progress.getStickerCount().toString() + '/' +
          bubbleStickerCount().toString())
          .type(ButtonType.Normal)
          .height(32)
          .padding({ left: 8, right: 8, top: 0, bottom: 0 })
          .fontSize(10)
          .fontColor('#8A5A00')
          .backgroundColor('#FFF3D6')
          .borderRadius(16)
          .border({ width: 1, color: '#F0D9A6' })
          .onClick(() => {
            this.showStickerBook = true
          })
        this.SoundToggle()
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(this.phase === 'win' ? '🎉 太棒啦！' : '💪 差一点点！')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor('#2E4860')

      Text('难度 ' + this.difficulty.toString() + ' · 第 ' + (this.levelIndexInTier + 1).toString() +
        ' 关 · ' + this.levelName)
        .fontSize(12)
        .fontColor('#7A8E9C')

      Text((this.phase === 'win' ? '✅ ' : '🎯 ') +
        bubbleGoalHint(this.goal, this.goalTotal, this.shotsTotal))
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.phase === 'win' ? '#2E8B57' : '#8A5A00')
        .textAlign(TextAlign.Center)

      if (this.phase === 'win') {
        Text(starTextOf(this.roundStars))
          .fontSize(30)
          .fontColor('#F0A020')
        Text(bubbleGoalWinText(this.goal))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#2E4860')
        Text('用了 ' + (this.shotsTotal - this.shotsLeft).toString() + ' 发泡泡弹，还剩 ' +
          this.shotsLeft.toString() + ' 发。')
          .fontSize(13)
          .fontColor('#5A7080')
      } else {
        Text(this.outcomeReason === 'overflow' ? '泡泡掉到红线下面啦。' : '泡泡弹用完啦。')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#2E4860')
        Text('没关系，瞄准时虚线会告诉你落点，再试一次吧。')
          .fontSize(13)
          .fontColor('#5A7080')
          .textAlign(TextAlign.Center)
      }

      Text('这次玩了 ' + this.sessionRoundsPlayed.toString() + ' 局，通过 ' +
        this.sessionRoundsWon.toString() + ' 关，获得 ' + this.sessionStars.toString() + ' 颗星。')
        .fontSize(12)
        .fontColor('#7A8E9C')
        .textAlign(TextAlign.Center)

      if (this.phase === 'win' && this.newStickerUnlocked) {
        Text('新贴纸：' + this.newStickerEmoji + ' ' + this.newStickerName)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor('#B26A00')
          .textAlign(TextAlign.Center)
      }

      if (this.phase === 'win' && this.difficultyJustCompleted) {
        Text('这一难度的 3 关都过啦！下一次从难度 ' +
          this.nextDifficultyAfterCompletion().toString() + ' 开始。')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor('#2E8B57')
          .textAlign(TextAlign.Center)
      }

      Row({ space: 10 }) {
        Button(this.phase === 'win' ? '下一关' : '再试一次')
          .layoutWeight(1)
          .height(44)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
          .backgroundColor(BUTTON_BLUE)
          .borderRadius(12)
          .onClick(() => {
            if (this.phase === 'win') {
              this.nextLevel()
            } else {
              this.retryLevel()
            }
          })

        Button('玩够了')
          .height(44)
          .fontSize(14)
          .fontColor('#5A7080')
          .backgroundColor(Color.Transparent)
          .borderRadius(12)
          .border({ width: 1.5, color: '#D8CDB8' })
          .onClick(() => {
            this.handleQuitSession()
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding(18)
    .backgroundColor(CARD_SURFACE)
    .borderRadius(16)
    .alignItems(HorizontalAlign.Center)
  }

  // ─────────────────────────────────────────────────────
  // Canvas 绘制
  // ─────────────────────────────────────────────────────

  private redraw(): void {
    if (this.phase === 'win' || this.phase === 'lose') {
      return
    }
    const ctx: CanvasRenderingContext2D = this.canvasCtx
    const w: number = this.canvasW
    const h: number = this.canvasH
    if (w <= 0 || h <= 0 || this.geo.radius <= 0) {
      return
    }

    // 天空背景（没有渐变 API 的假设：上下两段纯色 + 几朵云）
    const world: BubbleWorldSpec = bubbleWorldForDifficulty(this.difficulty)
    ctx.fillStyle = world.skyTop
    ctx.fillRect(0, 0, w, h)
    ctx.fillStyle = world.skyBottom
    ctx.fillRect(0, h * 0.70, w, h * 0.30)
    if (world.id === 4) {
      this.drawStars(ctx, w, h)
    } else {
      this.drawClouds(ctx, w, h)
    }

    this.drawDangerLine(ctx)
    this.drawBoard(ctx)
    this.drawEffects(ctx, Date.now())
    if (this.phase === 'playing') {
      this.drawAim(ctx)
    }
    this.drawDragon(ctx)
    this.drawShooterBubble(ctx)
    if (this.phase === 'playing') {
      this.drawNextBubble(ctx)
    }
    if (this.phase === 'flying' && this.flyingActive) {
      this.drawBubble(ctx, this.flyingX, this.flyingY, this.geo.radius, this.flyingColor, 1, 1)
    }
  }

  private drawClouds(ctx: CanvasRenderingContext2D, w: number, h: number): void {
    const r: number = this.geo.radius
    ctx.save()
    ctx.fillStyle = 'rgba(255,255,255,0.55)'
    this.fillCircle(ctx, w * 0.14, h * 0.035, r * 1.5)
    this.fillCircle(ctx, w * 0.24, h * 0.015, r * 1.1)
    this.fillCircle(ctx, w * 0.80, h * 0.045, r * 1.7)
    this.fillCircle(ctx, w * 0.90, h * 0.02, r * 1.1)
    ctx.restore()
  }

  private drawStars(ctx: CanvasRenderingContext2D, w: number, h: number): void {
    ctx.save()
    for (let i = 0; i < 18; i++) {
      const x: number = ((i * 73 + 19) % 100) / 100 * w
      const y: number = ((i * 47 + 11) % 100) / 100 * h * 0.62
      const size: number = i % 3 === 0 ? 2.4 : 1.4
      ctx.fillStyle = i % 4 === 0 ? 'rgba(255,214,102,0.85)' : 'rgba(255,255,255,0.75)'
      this.fillCircle(ctx, x, y, size)
    }
    ctx.restore()
  }

  private drawDangerLine(ctx: CanvasRenderingContext2D): void {
    const geo: BubbleGeometry = this.geo
    if (geo.dangerY <= geo.radius) {
      return
    }
    ctx.save()
    ctx.setLineDash([Math.max(4, geo.radius * 0.25), Math.max(4, geo.radius * 0.25)])
    ctx.strokeStyle = 'rgba(229,72,77,0.55)'
    ctx.lineWidth = Math.max(1.5, geo.radius * 0.08)
    ctx.beginPath()
    ctx.moveTo(geo.left, geo.dangerY)
    ctx.lineTo(geo.right, geo.dangerY)
    ctx.stroke()
    ctx.setLineDash([])
    ctx.fillStyle = 'rgba(229,72,77,0.75)'
    ctx.font = `${Math.max(9, Math.round(geo.radius * 0.34))}px sans-serif`
    ctx.textAlign = 'right'
    ctx.textBaseline = 'bottom'
    ctx.fillText('别低于红线', geo.right - 4, geo.dangerY - 4)
    ctx.restore()
  }

  private drawBoard(ctx: CanvasRenderingContext2D): void {
    for (let row = 0; row < this.board.length; row++) {
      for (let col = 0; col < this.board[row].length; col++) {
        const color: number = this.board[row][col]
        if (color < 0) {
          continue
        }
        this.drawBubble(
          ctx,
          bubbleCellX(row, col, this.geo),
          bubbleCellY(row, this.geo),
          this.geo.radius,
          color,
          1,
          1
        )
        this.drawSpecialMark(ctx, row, col)
        this.drawTargetMark(ctx, row, col)
      }
    }
  }

  private drawSpecialMark(ctx: CanvasRenderingContext2D, row: number, col: number): void {
    const key: string = row.toString() + ',' + col.toString()
    const cx: number = bubbleCellX(row, col, this.geo)
    const cy: number = bubbleCellY(row, this.geo)
    const r: number = this.geo.radius
    if (r <= 0) {
      return
    }
    if (this.specialState.ice.has(key)) {
      ctx.save()
      ctx.globalAlpha = 0.28
      ctx.fillStyle = '#FFFFFF'
      ctx.beginPath()
      ctx.arc(cx, cy, r * 0.92, 0, Math.PI * 2)
      ctx.fill()
      ctx.globalAlpha = 1
      ctx.strokeStyle = 'rgba(255,255,255,0.92)'
      ctx.lineWidth = Math.max(1.5, r * 0.10)
      ctx.beginPath()
      ctx.arc(cx, cy, r * 0.84, 0, Math.PI * 2)
      ctx.stroke()
      ctx.lineWidth = Math.max(1, r * 0.06)
      for (let i = 0; i < 3; i++) {
        const ang: number = -Math.PI / 2 + (Math.PI * 2 * i) / 3
        ctx.beginPath()
        ctx.moveTo(cx + Math.cos(ang) * r * 0.22, cy + Math.sin(ang) * r * 0.22)
        ctx.lineTo(cx + Math.cos(ang) * r * 0.72, cy + Math.sin(ang) * r * 0.72)
        ctx.stroke()
      }
      ctx.restore()
    }
    if (this.specialState.bomb.has(key)) {
      const bx: number = cx + r * 0.43
      const by: number = cy - r * 0.43
      ctx.save()
      ctx.fillStyle = '#2B2B2B'
      this.fillCircle(ctx, bx, by, r * 0.24)
      ctx.strokeStyle = '#2B2B2B'
      ctx.lineWidth = Math.max(1, r * 0.08)
      ctx.beginPath()
      ctx.moveTo(bx + r * 0.12, by - r * 0.12)
      ctx.lineTo(bx + r * 0.28, by - r * 0.34)
      ctx.stroke()
      ctx.fillStyle = '#FFD43B'
      this.fillCircle(ctx, bx + r * 0.29, by - r * 0.35, r * 0.07)
      ctx.fillStyle = 'rgba(255,255,255,0.55)'
      this.fillCircle(ctx, bx - r * 0.07, by - r * 0.07, r * 0.06)
      ctx.restore()
    }
    if (this.specialState.rainbow.has(key)) {
      const rx: number = cx + r * 0.43
      const ry: number = cy - r * 0.16
      const colors: string[] = ['#FF5C5C', '#FFD43B', '#4EA8F5', '#52C77A']
      ctx.save()
      ctx.lineWidth = Math.max(1.2, r * 0.085)
      ctx.lineCap = 'round'
      for (let i = 0; i < colors.length; i++) {
        ctx.strokeStyle = colors[i]
        ctx.beginPath()
        ctx.arc(rx, ry, r * (0.20 + i * 0.075), Math.PI, Math.PI * 2)
        ctx.stroke()
      }
      ctx.restore()
    }
  }

  private drawTargetMark(ctx: CanvasRenderingContext2D, row: number, col: number): void {
    const key: string = row.toString() + ',' + col.toString()
    if (!this.goalTargets.has(key)) {
      return
    }
    const cx: number = bubbleCellX(row, col, this.geo)
    const cy: number = bubbleCellY(row, this.geo)
    const r: number = this.geo.radius
    if (r <= 0) {
      return
    }
    ctx.save()
    // 金色目标圈
    ctx.strokeStyle = '#F2B705'
    ctx.lineWidth = Math.max(1.5, r * 0.10)
    ctx.beginPath()
    ctx.arc(cx, cy, r * 0.93, 0, Math.PI * 2)
    ctx.stroke()
    if (this.goal === BUBBLE_GOAL_RESCUE) {
      // 小蛋
      ctx.fillStyle = '#FFE38A'
      ctx.strokeStyle = '#D9A21B'
      ctx.lineWidth = Math.max(1, r * 0.08)
      ctx.beginPath()
      ctx.ellipse(cx + r * 0.44, cy - r * 0.44, r * 0.30, r * 0.38, -0.3, 0, Math.PI * 2)
      ctx.fill()
      ctx.stroke()
      ctx.fillStyle = 'rgba(255,255,255,0.75)'
      ctx.beginPath()
      ctx.ellipse(cx + r * 0.37, cy - r * 0.50, r * 0.09, r * 0.13, -0.3, 0, Math.PI * 2)
      ctx.fill()
    } else if (this.goal === BUBBLE_GOAL_STARS) {
      // 小星
      ctx.fillStyle = '#FFD43B'
      ctx.strokeStyle = '#C79200'
      ctx.lineWidth = Math.max(1, r * 0.07)
      ctx.beginPath()
      const sx: number = cx + r * 0.46
      const sy: number = cy - r * 0.44
      const outer: number = r * 0.34
      for (let i = 0; i < 10; i++) {
        const rad: number = i % 2 === 0 ? outer : outer * 0.45
        const ang: number = -Math.PI / 2 + (Math.PI * i) / 5
        const px: number = sx + Math.cos(ang) * rad
        const py: number = sy + Math.sin(ang) * rad
        if (i === 0) {
          ctx.moveTo(px, py)
        } else {
          ctx.lineTo(px, py)
        }
      }
      ctx.closePath()
      ctx.fill()
      ctx.stroke()
    }
    ctx.restore()
  }

  private drawAim(ctx: CanvasRenderingContext2D): void {
    const sim: BubbleShotSimulation | null = this.preview
    if (sim === null || sim.path.length === 0 || this.geo.radius <= 0) {
      return
    }
    const radius: number = this.geo.radius
    const points: BubblePoint[] = []
    for (let i = 0; i < sim.path.length; i++) {
      points.push(sim.path[i])
    }
    if (sim.valid) {
      const landing: BubblePoint = {
        x: bubbleCellX(sim.snapRow, sim.snapCol, this.geo),
        y: bubbleCellY(sim.snapRow, this.geo)
      }
      points.push(landing)
    }
    ctx.save()
    ctx.lineCap = 'round'
    ctx.lineJoin = 'round'
    ctx.setLineDash([radius * 0.28, radius * 0.24])
    // 白色描边让虚线在浅色天空和深色泡泡上都看得见
    ctx.strokeStyle = 'rgba(255,255,255,0.85)'
    ctx.lineWidth = radius * 0.16
    ctx.beginPath()
    ctx.moveTo(points[0].x, points[0].y)
    for (let i = 1; i < points.length; i++) {
      ctx.lineTo(points[i].x, points[i].y)
    }
    ctx.stroke()
    ctx.strokeStyle = AIM_BLUE
    ctx.lineWidth = radius * 0.08
    ctx.beginPath()
    ctx.moveTo(points[0].x, points[0].y)
    for (let i = 1; i < points.length; i++) {
      ctx.lineTo(points[i].x, points[i].y)
    }
    ctx.stroke()
    ctx.setLineDash([])

    if (sim.valid) {
      const cx: number = bubbleCellX(sim.snapRow, sim.snapCol, this.geo)
      const cy: number = bubbleCellY(sim.snapRow, this.geo)
      this.drawBubble(ctx, cx, cy, radius, this.currentColor, 0.24, 1)
      ctx.save()
      ctx.setLineDash([radius * 0.22, radius * 0.18])
      ctx.strokeStyle = 'rgba(255,255,255,0.95)'
      ctx.lineWidth = radius * 0.10
      ctx.beginPath()
      ctx.arc(cx, cy, radius * 0.98, 0, Math.PI * 2)
      ctx.stroke()
      ctx.restore()
    } else {
      const last: BubblePoint = points[points.length - 1]
      this.drawCross(ctx, last.x, last.y, radius * 0.35)
    }
    ctx.restore()
  }

  private drawCross(ctx: CanvasRenderingContext2D, cx: number, cy: number, size: number): void {
    ctx.save()
    ctx.strokeStyle = 'rgba(229,72,77,0.9)'
    ctx.lineWidth = Math.max(2, size * 0.3)
    ctx.lineCap = 'round'
    ctx.beginPath()
    ctx.moveTo(cx - size, cy - size)
    ctx.lineTo(cx + size, cy + size)
    ctx.moveTo(cx + size, cy - size)
    ctx.lineTo(cx - size, cy + size)
    ctx.stroke()
    ctx.restore()
  }

  private drawEffects(ctx: CanvasRenderingContext2D, now: number): void {
    if (this.effects.length === 0) {
      return
    }
    const radius: number = this.geo.radius
    for (let i = 0; i < this.effects.length; i++) {
      const fx: BubbleFx = this.effects[i]
      const elapsed: number = now - fx.startMs
      if (fx.kind === 'pop') {
        if (elapsed >= EFFECT_POP_MS) {
          continue
        }
        const t: number = elapsed / EFFECT_POP_MS
        this.drawBubble(ctx, fx.x, fx.y, radius, fx.color, 1 - t, 1 + 0.5 * t)
      } else {
        if (elapsed >= EFFECT_FALL_MS) {
          continue
        }
        const t: number = elapsed / EFFECT_FALL_MS
        const y: number = fx.y + 95 * t * t
        this.drawBubble(ctx, fx.x, y, radius, fx.color, 1 - 0.8 * t, 1)
      }
    }
  }

  private drawDragon(ctx: CanvasRenderingContext2D): void {
    const geo: BubbleGeometry = this.geo
    const r: number = geo.radius
    if (r <= 0) {
      return
    }
    const sx: number = geo.shooterX
    const sy: number = geo.shooterY
    const headY: number = sy + 1.9 * r
    const headR: number = 1.85 * r
    const lookX: number = Math.sin(this.angle) * r * 0.10
    const lookY: number = -Math.cos(this.angle) * r * 0.10

    ctx.save()
    ctx.lineJoin = 'round'
    ctx.lineCap = 'round'

    // 两只小角
    ctx.fillStyle = HORN_FILL
    ctx.strokeStyle = HORN_STROKE
    ctx.lineWidth = Math.max(1, r * 0.08)
    ctx.beginPath()
    ctx.moveTo(sx - r * 1.05, sy + r * 0.75)
    ctx.lineTo(sx - r * 1.35, sy + r * 0.05)
    ctx.lineTo(sx - r * 0.45, sy + r * 0.55)
    ctx.closePath()
    ctx.fill()
    ctx.stroke()
    ctx.beginPath()
    ctx.moveTo(sx + r * 1.05, sy + r * 0.75)
    ctx.lineTo(sx + r * 1.35, sy + r * 0.05)
    ctx.lineTo(sx + r * 0.45, sy + r * 0.55)
    ctx.closePath()
    ctx.fill()
    ctx.stroke()

    // 脑袋
    ctx.fillStyle = DRAGON_BODY
    ctx.strokeStyle = DRAGON_STROKE
    ctx.lineWidth = Math.max(1.2, r * 0.12)
    ctx.beginPath()
    ctx.arc(sx, headY, headR, 0, Math.PI * 2)
    ctx.fill()
    ctx.stroke()

    // 腮红
    ctx.fillStyle = 'rgba(255,138,160,0.38)'
    this.fillCircle(ctx, sx - r * 1.18, sy + r * 2.35, r * 0.32)
    this.fillCircle(ctx, sx + r * 1.18, sy + r * 2.35, r * 0.32)

    // 眼睛
    ctx.fillStyle = EYE_WHITE
    this.fillCircle(ctx, sx - r * 0.62, sy + r * 1.55, r * 0.40)
    this.fillCircle(ctx, sx + r * 0.62, sy + r * 1.55, r * 0.40)
    ctx.fillStyle = PUPIL
    this.fillCircle(ctx, sx - r * 0.62 + lookX, sy + r * 1.55 + lookY, r * 0.20)
    this.fillCircle(ctx, sx + r * 0.62 + lookX, sy + r * 1.55 + lookY, r * 0.20)

    // 鼻孔
    ctx.fillStyle = DRAGON_STROKE
    this.fillCircle(ctx, sx - r * 0.20, sy + r * 2.35, r * 0.075)
    this.fillCircle(ctx, sx + r * 0.20, sy + r * 2.35, r * 0.075)

    // 微笑
    ctx.strokeStyle = DRAGON_STROKE
    ctx.lineWidth = Math.max(1, r * 0.07)
    ctx.beginPath()
    ctx.arc(sx, sy + r * 2.52, r * 0.52, Math.PI * 0.18, Math.PI * 0.82)
    ctx.stroke()

    // 脑袋高光
    ctx.fillStyle = 'rgba(255,255,255,0.25)'
    ctx.beginPath()
    ctx.ellipse(sx - r * 0.95, headY - r * 0.95, r * 0.55, r * 0.30, -0.5, 0, Math.PI * 2)
    ctx.fill()

    ctx.restore()
  }

  private drawShooterBubble(ctx: CanvasRenderingContext2D): void {
    let color: number = this.currentColor
    if (this.phase === 'flying' || this.phase === 'resolving') {
      color = this.nextColor
    }
    this.drawBubble(ctx, this.geo.shooterX, this.geo.shooterY, this.geo.radius, color, 1, 1)
  }

  private drawNextBubble(ctx: CanvasRenderingContext2D): void {
    const r: number = this.geo.radius
    const nx: number = this.geo.shooterX + 4.4 * r
    const ny: number = this.geo.shooterY - 0.1 * r
    this.drawBubble(ctx, nx, ny, r, this.nextColor, 1, 1)
    ctx.save()
    ctx.fillStyle = 'rgba(54,84,104,0.72)'
    ctx.font = `${Math.max(9, Math.round(r * 0.38))}px sans-serif`
    ctx.textAlign = 'center'
    ctx.textBaseline = 'middle'
    ctx.fillText('下一个', nx, ny + r + r * 0.6)
    ctx.restore()
  }

  /**
   * 画一颗泡泡。scale 会同时缩放高光和图案；alpha 用于淡入/爆散/幽灵预览。
   */
  private drawBubble(ctx: CanvasRenderingContext2D, cx: number, cy: number, baseRadius: number,
    colorIndex: number, alpha: number, scale: number): void {
    const paletteIndex: number = ((colorIndex % MAX_COLORS) + MAX_COLORS) % MAX_COLORS
    const radius: number = baseRadius * scale
    if (radius <= 0 || alpha <= 0) {
      return
    }
    ctx.save()
    ctx.globalAlpha = Math.max(0, Math.min(1, alpha))
    ctx.beginPath()
    ctx.arc(cx, cy, radius, 0, Math.PI * 2)
    ctx.fillStyle = BUBBLE_FILL[paletteIndex]
    ctx.fill()
    ctx.strokeStyle = BUBBLE_STROKE[paletteIndex]
    ctx.lineWidth = Math.max(1, baseRadius * 0.075)
    ctx.stroke()

    // 高光
    ctx.fillStyle = 'rgba(255,255,255,0.40)'
    ctx.beginPath()
    ctx.ellipse(cx - radius * 0.34, cy - radius * 0.42, radius * 0.28, radius * 0.18, -0.55, 0, Math.PI * 2)
    ctx.fill()

    // 颜色符号/学习模式文字（除了颜色，还让色觉不同的孩子可以靠形状区分）
    ctx.fillStyle = BUBBLE_GLYPH[paletteIndex]
    const learnText: string = bubbleLearnDisplayText(
      this.learnMode,
      paletteIndex,
      this.difficulty,
      this.levelIndexInTier
    )
    if (learnText !== '') {
      this.drawBubbleLearnText(ctx, cx, cy, radius, paletteIndex, learnText)
    } else {
      this.drawBubbleSymbol(ctx, cx, cy, radius, paletteIndex)
    }
    ctx.restore()
  }

  private drawBubbleLearnText(ctx: CanvasRenderingContext2D, cx: number, cy: number,
    radius: number, colorIndex: number, text: string): void {
    const size: number = text.length >= 2 ? radius * 0.64 : radius * 0.84
    ctx.font = `bold ${Math.max(10, Math.round(size))}px sans-serif`
    ctx.textAlign = 'center'
    ctx.textBaseline = 'middle'
    ctx.fillStyle = BUBBLE_GLYPH[colorIndex]
    ctx.fillText(text, cx, cy + radius * 0.02)
  }

  private drawBubbleSymbol(ctx: CanvasRenderingContext2D, cx: number, cy: number,
    radius: number, colorIndex: number): void {
    const s: number = radius * 0.42
    if (colorIndex === 0) {
      // 红心
      this.fillCircle(ctx, cx - s * 0.34, cy - s * 0.16, s * 0.38)
      this.fillCircle(ctx, cx + s * 0.34, cy - s * 0.16, s * 0.38)
      ctx.beginPath()
      ctx.moveTo(cx - s * 0.66, cy - s * 0.02)
      ctx.lineTo(cx + s * 0.66, cy - s * 0.02)
      ctx.lineTo(cx, cy + s * 0.74)
      ctx.closePath()
      ctx.fill()
      return
    }
    if (colorIndex === 1) {
      // 黄星
      ctx.beginPath()
      for (let i = 0; i < 10; i++) {
        const rad: number = i % 2 === 0 ? s : s * 0.45
        const ang: number = -Math.PI / 2 + (Math.PI * i) / 5
        const px: number = cx + Math.cos(ang) * rad
        const py: number = cy + Math.sin(ang) * rad
        if (i === 0) {
          ctx.moveTo(px, py)
        } else {
          ctx.lineTo(px, py)
        }
      }
      ctx.closePath()
      ctx.fill()
      return
    }
    if (colorIndex === 2) {
      // 水滴
      ctx.beginPath()
      ctx.arc(cx, cy + s * 0.20, s * 0.48, 0, Math.PI * 2)
      ctx.fill()
      ctx.beginPath()
      ctx.moveTo(cx, cy - s * 0.88)
      ctx.lineTo(cx - s * 0.45, cy + s * 0.05)
      ctx.lineTo(cx + s * 0.45, cy + s * 0.05)
      ctx.closePath()
      ctx.fill()
      return
    }
    if (colorIndex === 3) {
      // 四叶草
      this.fillCircle(ctx, cx, cy - s * 0.36, s * 0.34)
      this.fillCircle(ctx, cx, cy + s * 0.36, s * 0.34)
      this.fillCircle(ctx, cx - s * 0.36, cy, s * 0.34)
      this.fillCircle(ctx, cx + s * 0.36, cy, s * 0.34)
      return
    }
    if (colorIndex === 4) {
      // 菱形
      ctx.beginPath()
      ctx.moveTo(cx, cy - s * 0.86)
      ctx.lineTo(cx + s * 0.62, cy)
      ctx.lineTo(cx, cy + s * 0.86)
      ctx.lineTo(cx - s * 0.62, cy)
      ctx.closePath()
      ctx.fill()
      return
    }
    if (colorIndex === 5) {
      // 三角
      ctx.beginPath()
      ctx.moveTo(cx, cy - s * 0.86)
      ctx.lineTo(cx + s * 0.80, cy + s * 0.62)
      ctx.lineTo(cx - s * 0.80, cy + s * 0.62)
      ctx.closePath()
      ctx.fill()
      return
    }
    if (colorIndex === 6) {
      // 五瓣花
      for (let i = 0; i < 5; i++) {
        const ang: number = -Math.PI / 2 + (Math.PI * 2 * i) / 5
        this.fillCircle(ctx, cx + Math.cos(ang) * s * 0.48, cy + Math.sin(ang) * s * 0.48, s * 0.34)
      }
      return
    }
    // 六边形
    ctx.beginPath()
    for (let i = 0; i < 6; i++) {
      const ang: number = -Math.PI / 2 + (Math.PI * 2 * i) / 6
      const px: number = cx + Math.cos(ang) * s * 0.84
      const py: number = cy + Math.sin(ang) * s * 0.84
      if (i === 0) {
        ctx.moveTo(px, py)
      } else {
        ctx.lineTo(px, py)
      }
    }
    ctx.closePath()
    ctx.fill()
  }

  private fillCircle(ctx: CanvasRenderingContext2D, cx: number, cy: number, radius: number): void {
    ctx.beginPath()
    ctx.arc(cx, cy, radius, 0, Math.PI * 2)
    ctx.fill()
  }
}

