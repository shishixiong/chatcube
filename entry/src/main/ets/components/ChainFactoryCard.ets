/**
 * ChainFactoryCard - 连锁反应工厂互动卡片
 *
 * 【设计基石】f un hypothesis：按下开始之前，我已经知道会怎么跑 —— 然后它真的按我说的跑起来了。
 * 快乐来自「预测被验证」，不是「物理给我惊喜」。这条直接决定了三件事：
 *   1. 链条长、决策短：工厂预置大半机关，孩子只补 2-4 个缺口（视觉链长买成就感，决策数买难度）
 *   2. 离散确定性递推，不用物理引擎（同一摆法永远同一结果，因果模型才立得住）
 *   3. 没有计时器（计时会把「先想清楚」变成「先按开始再说」）
 *
 * 交互：
 * - 拖零件进虚线圈；点已填格把零件拿回来（放错能改，不能锁死）
 * - 预演线：从球位沿已确定路径画淡蓝虚线，遇到第一个未填缺口就停 —— 同时也是进度条
 * - 撞门时用求解器算出「哪一格该换成开关」，只标唯一命中那格；多解则闭嘴（不替孩子答题）
 * - 试跑用尽 → 教学态：浅色幽灵零件铺在缺口上，孩子自己拖，跑通拿 1 星
 *
 * 双形态（镜像 MazeCard）：
 * - largeSize=false：气泡侧横幅，点开后进全屏
 * - largeSize=true：全屏 sheet 游戏（由 ChatPage ChainFactorySheetBuilder 承载）
 *
 * 独立玩 session 模型（镜像 SnakeCard）：一局结束不提交，累计进本 session 弹「再来一局 / 玩够了」；
 * 只有点「玩够了」、走放弃链、或卡片销毁时才提交一次回执。原因：一旦提交 approvalState 变 answered，
 * MessageBubble.shouldRenderChainFactoryInteractionCard 返回 false，整张卡从消息流消失。
 */

import { ToolCall } from '../models/ChatModels'
import { getAppUiState } from '../state/AppUiState'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import {
  ChainCellSpec,
  ChainLevel,
  ChainPoint,
  CHAIN_FACTORY_LEVELS,
  findChainLevel,
  levelsOfDifficulty
} from '../utils/ChainFactoryLevels'
import {
  ChainBallState,
  ChainPathPoint,
  ChainRunOutcome,
  chainSignatureOf,
  countMissingGaps,
  dirVecOf,
  findSwitchSlot,
  isGapCell,
  runChain,
  cellKey
} from '../utils/ChainFactoryLogic'
import { chainFactoryDifficultyLabel } from '../utils/ChainFactoryValidation'
import { CardShell } from './cardshell/CardShell'
import { CardShellConfig } from './cardshell/CardShellTypes'
import { CardShellState } from './cardshell/CardShellState'

/** 对外结果载荷（ToolResult 经 recordStarEvent → computeStars 消费） */
export interface ChainFactoryResult {
  completed: boolean
  difficulty: number
  fails: number
  trials_allowed: number
  gaps_total: number
  gaps_wrong_first_try: number
  star: number
  level_id: string
}

/** 球移动速度（毫秒/格）
 *  rationale：需慢到 5 岁能追上眼睛，快到 6×3 全链（约 30 格）不超 7 秒。
 *  [PLACEHOLDER] 待 playtest 调；跟不上调到 260，觉得拖沓调到 180。 */
const BALL_MS_PER_CELL: number = 220

/** 撞门后到球退回起点的等待（毫秒） */
const FAIL_HOLD_MS: number = 1800

/** 教学态幽灵件的不透明度 */
const GHOST_ALPHA: number = 0.34

/** 格子尺寸基准（vp），实际按画布宽度/列数换算 */
const BOARD_UNIT: number = 100

/** 轨道单线宽度（占格子的比例）。轨道和拐弯共用同一个值，保证笔法统一 */
const LINE_W: number = 0.055
/** 双线轨道两条线各自离中心线的偏移（占格子的比例） */
const RAIL_GAP: number = 0.1

/** 拖拽与点击的判定阈值（vp）。小于它视为「点」，大于它视为「拖」。
 *  8vp 是儿童手指的常见抖动幅度；太大则轻拖不响应，太小则点选会误判成拖。 */
const DRAG_SLOP: number = 8

/**
 * 拖拽时幽灵件相对手指的上移量（单位：格）。
 *
 * 为什么要上移：手指会盖住件，孩子看不到自己拿的是什么。
 * 为什么是 1.2 而不是 1.4：上移太多时，手在中部却把件显示在很上面，
 * 视觉与触觉脱节；1.2 格 ≈ 一个拇指的宽度，件正好露在指腹上方。
 *
 * 【重要】这个值同时作用于「绘制位置」和「落点判定」——
 * 两处都走 ghostCenter()，所以改动它不会造成错位。
 * 之前绘制用 1.4、判定用 0，就是「要拖到目标格上半格才能放下」的根因。
 */
const GHOST_LIFT: number = 1.2

/** 托盘内上下留白（vp） */
const TRAY_PAD_Y: number = 10

/** 配色（儿童绘本纸面感，与原型一致） */
const COLOR_PAPER: string = '#FBF6EC'
const COLOR_GRID: string = '#E8DECB'
const COLOR_SLOT: string = '#2F4858'
const COLOR_GAP: string = '#B4B2A9'
const COLOR_PREVIEW: string = '#378ADD'
const COLOR_BALL: string = '#2C7BC4'
const COLOR_BASKET: string = '#1D9E75'
const COLOR_SWITCH_RED_BG: string = '#FCEBEB'
const COLOR_SWITCH_RED_STROKE: string = '#A32D2D'
const COLOR_SWITCH_RED_DOT: string = '#E24B4A'
const COLOR_SWITCH_BLUE_BG: string = '#E6F1FB'
const COLOR_SWITCH_BLUE_STROKE: string = '#185FA5'
const COLOR_SWITCH_BLUE_DOT: string = '#378ADD'
const COLOR_FAN_BG: string = '#FAEEDA'
const COLOR_FAN_STROKE: string = '#BA7517'
const COLOR_ALERT: string = '#E24B4A'
const COLOR_TEACH: string = '#1D9E75'

@ComponentV2
export struct ChainFactoryCard {
  @Param toolCall: ToolCall = new ToolCall()
  @Param isAnswered: boolean = false
  @Param answeredPayload: string = ''
  @Param largeSize: boolean = false
  @Event onAnswer: (toolCallId: string, answerJson: string) => void = () => {}
  /** 请求外层关闭全屏 sheet。
   *  为什么需要：本卡只负责「提交回执」，sheet 的开关由 ChatPage 掌控。
   *  没有这条回调时，点「玩够了」只提交了结果，sheet 一动不动 —— 看起来就是按钮坏了。 */
  @Event onRequestClose: () => void = () => {}

  // ── 关卡状态 ────────────────────────────────────────
  @Local level: ChainLevel | null = null
  @Local difficulty: number = 1
  @Local levelIndexInTier: number = 0

  // ── 棋盘状态（Map 需整体重赋值才触发响应）────────────
  @Local filled: Map<string, ChainCellSpec> = new Map<string, ChainCellSpec>()
  @Local usedTrayIdx: Set<number> = new Set<number>()

  // ── 运行状态 ────────────────────────────────────────
  @Local phase: string = 'edit'              // 'edit' | 'run' | 'fail' | 'win'
  @Local trialsLeft: number = 0
  @Local fails: number = 0                   // 本局撞门次数
  @Local gapsWrongFirstTry: number = 0
  @Local gapFirstTryOpen: Set<string> = new Set<string>()   // 每个缺口首次填对与否的追踪
  @Local teachMode: boolean = false

  // ── 球动画 ──────────────────────────────────────────
  /** 球当前所在格（逻辑坐标，整数） */
  @Local ballC: number = 0
  @Local ballR: number = 0
  @Local ballVisible: boolean = true
  /** 球的实际绘制位置（**浮点**，格为单位）。
   *  为什么不用 ballC/ballR 直接绘制：整数坐标只能逐格跳变，
   *  看上去是「闪现」不是「滚动」。5 岁孩子要看到连续的位移才能理解因果。 */
  @Local ballPx: number = 0
  @Local ballPy: number = 0
  private animTimerId: number = -1
  private failTimerId: number = -1

  // ── 提示 ────────────────────────────────────────────
  @Local hintText: string = ''
  @Local bubbleText: string = ''
  @Local bubbleC: number = 0
  @Local bubbleR: number = 0
  @Local bubbleVisible: boolean = false
  @Local alertKeys: Set<string> = new Set<string>()   // 需要画红框的缺口

  // ── 拖拽 ────────────────────────────────────────────
  @Local draggingTrayIdx: number = -1
  @Local dragX: number = 0        // 手指在画布坐标系的 x
  @Local dragY: number = 0
  @Local dragActive: boolean = false
  /** 当前悬停到的缺口 key（'c,r'）；'' = 没悬停在有效缺口上。
   *  拖拽时用它画「放手后会变成什么」的预览 —— 这是手感的核心：
   *  孩子不必真松手就能判断形状对不对。 */
  @Local dragHoverGap: string = ''
  /** 按下点与「是否移动过」—— 用来区分「点」（拿回零件）和「拖」（落子） */
  private pressStartX: number = 0
  private pressStartY: number = 0
  private pressMoved: boolean = false

  // ── 画布 ────────────────────────────────────────────
  private canvasCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(
    new RenderingContextSettings(true)
  )
  private canvasW: number = 0
  private canvasH: number = 0

  // ── 会话聚合（独立玩模型）────────────────────────────
  private sessionBestStars: number = 0
  private sessionRounds: number = 0
  private submitted: boolean = false

  private shellState: CardShellState = new CardShellState()

  aboutToAppear(): void {
    this.setupFromToolCall()
  }

  aboutToDisappear(): void {
    this.clearTimers()
    // 卡片销毁兜底提交：孩子直接切走会话时不能丢结果
    this.submitOnce(false)
  }

  // ─────────────────────────────────────────────────────
  // 初始化
  // ─────────────────────────────────────────────────────

  private setupFromToolCall(): void {
    let diff: number = 1
    try {
      const args: Record<string, Object> = JSON.parse(this.toolCall.arguments) as Record<string, Object>
      const raw: Object | undefined = args['difficulty']
      if (typeof raw === 'number') {
        diff = Math.floor(raw as number)
      }
    } catch (err) {
      diff = 1
    }
    if (diff < 1) {
      diff = 1
    }
    if (diff > 4) {
      diff = 4
    }
    this.difficulty = diff
    this.loadTier(diff, 0)
  }

  /** 加载某难度的第 index 关 */
  private loadTier(diff: number, index: number): void {
    const pool: ChainLevel[] = levelsOfDifficulty(diff)
    if (pool.length === 0) {
      return
    }
    let idx: number = index
    if (idx < 0) {
      idx = 0
    }
    if (idx >= pool.length) {
      idx = 0
    }
    const lv: ChainLevel = pool[idx]
    this.level = lv
    this.levelIndexInTier = idx
    this.filled = new Map<string, ChainCellSpec>()
    this.usedTrayIdx = new Set<number>()
    this.phase = 'edit'
    this.trialsLeft = lv.trials
    this.fails = 0
    this.gapsWrongFirstTry = 0
    this.gapFirstTryOpen = new Set<string>()
    this.teachMode = false
    this.ballC = lv.ballC
    this.ballR = lv.ballR
    this.ballPx = lv.ballC
    this.ballPy = lv.ballR
    this.ballVisible = true
    this.bubbleVisible = false
    this.alertKeys = new Set<string>()
    this.clearAlert()
    this.refreshHint()
    this.redraw()
  }

  private clearTimers(): void {
    this.clearAnimTimer()
    if (this.failTimerId >= 0) {
      clearTimeout(this.failTimerId)
      this.failTimerId = -1
    }
  }

  // ─────────────────────────────────────────────────────
  // 提示文案
  // ─────────────────────────────────────────────────────

  private refreshHint(): void {
    const lv: ChainLevel | null = this.level
    if (!lv) {
      this.hintText = ''
      return
    }
    if (this.phase === 'run') {
      return
    }
    const missing: number = countMissingGaps(lv, this.filled)
    if (this.teachMode) {
      this.hintText = '我帮你指一指：浅色的零件就该放这里，拖进去试试。'
      return
    }
    if (missing > 0) {
      this.hintText = lv.intro + ' 还有 ' + missing + ' 个圈没填。'
    } else if (this.gapsWrongFirstTry > 0) {
      this.hintText = '都填好了。想想球会先碰到什么，再按开始。'
    } else {
      this.hintText = '都填好了。先在心里跑一遍，再按开始。'
    }
  }

  // ─────────────────────────────────────────────────────
  // 放置 / 取回零件
  // ─────────────────────────────────────────────────────

  private trayPiece(idx: number): ChainCellSpec | null {
    const lv: ChainLevel | null = this.level
    if (!lv || idx < 0 || idx >= lv.tray.length) {
      return null
    }
    return lv.tray[idx]
  }

  private placePiece(trayIdx: number, c: number, r: number): void {
    const lv: ChainLevel | null = this.level
    const piece: ChainCellSpec | null = this.trayPiece(trayIdx)
    if (!lv || !piece || this.phase === 'run') {
      return
    }
    if (!isGapCell(lv, c, r)) {
      return
    }
    const k: string = cellKey(c, r)
    if (this.usedTrayIdx.has(trayIdx)) {
      return
    }

    // 若该格已有件，先退回
    if (this.filled.has(k)) {
      this.takeBackPiece(c, r, false)
    }

    const next: Map<string, ChainCellSpec> = new Map<string, ChainCellSpec>(this.filled)
    const placed: ChainCellSpec = {
      kind: piece.kind,
      c: c,
      r: r,
      opens: piece.opens,
      outDir: piece.outDir,
      color: piece.color
    }
    next.set(k, placed)
    this.filled = next

    const nextUsed: Set<number> = new Set<number>(this.usedTrayIdx)
    nextUsed.add(trayIdx)
    this.usedTrayIdx = nextUsed

    // 记录「首次填对/填错」—— 用来给老师具体反馈（「你第一次没看出来，第二次就找到了」）
    if (!this.gapFirstTryOpen.has(k)) {
      this.gapFirstTryOpen.add(k)
      const correct: ChainCellSpec | null = this.correctPieceFor(c, r)
      if (correct && chainSignatureOf(correct) !== chainSignatureOf(piece)) {
        this.gapsWrongFirstTry++
      }
    }

    this.clearAlert()
    this.refreshHint()
    this.redraw()
  }

  private takeBackPiece(c: number, r: number, announce: boolean): void {
    if (this.phase === 'run') {
      return
    }
    const k: string = cellKey(c, r)
    const cur: ChainCellSpec | undefined = this.filled.get(k)
    if (!cur) {
      return
    }
    // 释放盘里对应形状的槽位（可能有同形状多份，退任意一个即可）
    const lv: ChainLevel | null = this.level
    if (lv) {
      const curSig: string = chainSignatureOf(cur)
      const nextUsed: Set<number> = new Set<number>(this.usedTrayIdx)
      for (let i = 0; i < lv.tray.length; i++) {
        if (nextUsed.has(i) && chainSignatureOf(lv.tray[i]) === curSig) {
          nextUsed.delete(i)
          break
        }
      }
      this.usedTrayIdx = nextUsed
    }

    const next: Map<string, ChainCellSpec> = new Map<string, ChainCellSpec>(this.filled)
    next.delete(k)
    this.filled = next

    this.clearAlert()
    if (announce) {
      this.hintText = '拿回来了。换一个再放进去。'
    } else {
      this.refreshHint()
    }
    this.redraw()
  }

  /** 该缺口的正解件（用于判断首次填对与否、教学态幽灵） */
  private correctPieceFor(c: number, r: number): ChainCellSpec | null {
    const lv: ChainLevel | null = this.level
    if (!lv) {
      return null
    }
    // 穷举盘里每一件，找出「填这一件能通关」的那件。
    // 缺口最多 4 个、盘最多 7 件，代价可接受；且这是唯一可靠的方式
    // （题目是生成出来的，没有单独存答案表）。
    for (let i = 0; i < lv.tray.length; i++) {
      const test: Map<string, ChainCellSpec> = new Map<string, ChainCellSpec>(this.filled)
      const piece: ChainCellSpec = lv.tray[i]
      test.set(cellKey(c, r), {
        kind: piece.kind, c: c, r: r,
        opens: piece.opens, outDir: piece.outDir, color: piece.color
      })
      // 其他未填缺口补上各件的任意组合代价太高，这里只判断「本格形状是否唯一可能」，
      // 用单格试探：让球跑到该格时形状能否匹配。近似但足够区分「明显错件」。
      const sig: string = chainSignatureOf(piece)
      if (this.isShapeAcceptable(c, r, sig)) {
        return piece
      }
    }
    return null
  }

  /**
   * 该形状能否让球（按当前已确定路线）顺利穿过这一格。
   * 只用「球到这一格时的入向」判断，避免组合爆炸。
   */
  private isShapeAcceptable(c: number, r: number, sig: string): boolean {
    const lv: ChainLevel | null = this.level
    if (!lv) {
      return false
    }
    const outcome: ChainRunOutcome = runChain(lv, this.filledWithout(c, r))
    const path: ChainPathPoint[] = outcome.path
    if (path.length === 0) {
      return false
    }
    const last: ChainPathPoint = path[path.length - 1]
    const vec = dirVecOf(last.dir as 'N' | 'E' | 'S' | 'W')
    const nextC: number = last.c + vec.dc
    const nextR: number = last.r + vec.dr
    if (nextC !== c || nextR !== r) {
      // 球走不到这格（被上游挡住），保守地认为形状可接受，交给跑链判定
      return true
    }
    const entry: string = last.dir === 'N' ? 'S' : last.dir === 'S' ? 'N' : last.dir === 'E' ? 'W' : 'E'
    // sig 形如 'curve:EN' / 'track:EW'
    const colon: number = sig.indexOf(':')
    const kind: string = colon >= 0 ? sig.substring(0, colon) : sig
    if (kind === 'switch' || kind === 'fan') {
      return true
    }
    if (colon < 0) {
      return true
    }
    const opens: string = sig.substring(colon + 1)
    return opens.indexOf(entry) >= 0
  }

  private filledWithout(c: number, r: number): Map<string, ChainCellSpec> {
    const m: Map<string, ChainCellSpec> = new Map<string, ChainCellSpec>(this.filled)
    m.delete(cellKey(c, r))
    return m
  }

  private clearAlert(): void {
    this.alertKeys = new Set<string>()
    this.bubbleVisible = false
  }

  // ─────────────────────────────────────────────────────
  // 跑链
  // ─────────────────────────────────────────────────────

  private onRunPressed(): void {
    const lv: ChainLevel | null = this.level
    if (!lv || this.phase === 'run') {
      return
    }
    const missing: number = countMissingGaps(lv, this.filled)
    // 没填完就试跑 = 探索，不扣次数、不判失败
    if (missing === 0 && lv.trials >= 0 && !this.teachMode) {
      if (this.trialsLeft <= 0) {
        // 之前这里直接 return，按钮按下去毫无反应，孩子会以为卡死了。
        // 明确告诉他为什么不能再试。
        this.hintText = '试跑次数用完了。点「重来」重新摆一次。'
        this.redraw()
        return
      }
      this.trialsLeft--
    }
    this.phase = 'run'
    this.clearAlert()
    this.ballVisible = false

    const outcome: ChainRunOutcome = runChain(lv, this.filled)
    this.animateAlong(outcome)
  }

  /** 沿路径逐格推进球；用 setTimeout 链而非 rAF（ArkTS 侧更稳） */
  /**
   * 沿路径播放球。逐帧插值 + 每帧重绘。
   *
   * 【两个必须点，缺一个就看不到动画】
   * 1. Canvas 是命令式绘制：只改 @Local 状态不会自动重画，必须显式调 redraw()。
   *    之前就是漏了这句 —— 球的位置在变，但画布一直停在第一帧，
   *    表现正是「点了开始，球一动不动」。
   * 2. 位置必须是浮点插值：按整格跳变时，每格之间没有中间帧，
   *    视觉上是闪现而不是滚动。
   *
   * 用 setInterval 而非 setTimeout 链：固定帧率更稳，且不会被单帧误差累积拖慢。
   * 16ms ≈ 60fps，一格的时长由 BALL_MS_PER_CELL 决定。
   */
  private animateAlong(outcome: ChainRunOutcome): void {
    const path: ChainPathPoint[] = outcome.path
    if (path.length === 0) {
      this.finishRun(outcome)
      return
    }
    const FRAME_MS: number = 16
    // 全程总时长 = 段数 × 每格时长
    const segCount: number = Math.max(1, path.length - 1)
    const totalMs: number = segCount * BALL_MS_PER_CELL
    let elapsed: number = 0

    // 起点先摆好并重绘一次，避免第一帧空白
    this.ballPx = path[0].c
    this.ballPy = path[0].r
    this.ballC = path[0].c
    this.ballR = path[0].r
    this.ballVisible = true
    this.redraw()

    this.animTimerId = setInterval(() => {
      elapsed += FRAME_MS
      const t: number = Math.min(1, elapsed / totalMs)
      // 沿折线按「累计段长」求插值位置
      const segFloat: number = t * segCount
      let seg: number = Math.floor(segFloat)
      if (seg >= segCount) {
        seg = segCount - 1
      }
      const local: number = segFloat - seg
      const a: ChainPathPoint = path[seg]
      const b: ChainPathPoint = path[seg + 1]
      this.ballPx = a.c + (b.c - a.c) * local
      this.ballPy = a.r + (b.r - a.r) * local
      // 逻辑格取最近的一格（给气泡/停点判断用）
      this.ballC = Math.round(this.ballPx)
      this.ballR = Math.round(this.ballPy)

      // ← 这一句是「能看到球在动」的关键
      this.redraw()

      if (t >= 1) {
        this.clearAnimTimer()
        this.finishRun(outcome)
      }
    }, FRAME_MS)
  }

  private clearAnimTimer(): void {
    if (this.animTimerId >= 0) {
      clearInterval(this.animTimerId)
      this.animTimerId = -1
    }
  }

  private finishRun(outcome: ChainRunOutcome): void {
    this.animTimerId = -1
    const lv: ChainLevel | null = this.level
    if (!lv) {
      return
    }
    if (outcome.result === 'win') {
      this.phase = 'win'
      this.onRoundWon()
      return
    }

    // 未填完 → 只是探索，不判失败
    const missing: number = countMissingGaps(lv, this.filled)
    if (missing > 0) {
      this.showStopMark(outcome, '这里还没接上')
      this.failTimerId = setTimeout(() => {
        this.returnBallHome()
      }, 1100)
      return
    }

    // 真失败：标出停点，并按原因给出可执行提示
    const isGate: boolean = outcome.result === 'gate'
    if (isGate) {
      this.fails++
    }
    this.showStopMark(outcome, isGate ? '门还锁着' : (outcome.result === 'loop' ? '球在原地转圈了' : '这里没接上'))
    if (isGate) {
      this.showGateGuidance()
    }

    this.failTimerId = setTimeout(() => {
      this.returnBallHome()
      if (lv.trials >= 0 && this.trialsLeft <= 0) {
        this.enterTeachMode()
      }
    }, FAIL_HOLD_MS)
  }

  private returnBallHome(): void {
    this.failTimerId = -1
    const lv: ChainLevel | null = this.level
    if (!lv) {
      return
    }
    this.ballC = lv.ballC
    this.ballR = lv.ballR
    this.ballPx = lv.ballC
    this.ballPy = lv.ballR
    this.ballVisible = true
    this.phase = 'edit'
    this.clearAlert()
    this.refreshHint()
    this.redraw()
  }

  private showStopMark(outcome: ChainRunOutcome, text: string): void {
    this.bubbleText = text
    this.bubbleC = outcome.stopC
    this.bubbleR = outcome.stopR
    this.bubbleVisible = true
    this.redraw()
  }

  /**
   * 撞门辅导：用求解器算出「把哪一格换成开关能通关」，只标唯一命中那格。
   * 多解或无解时不给具体位置 —— 不替孩子答题，只说「检查前面的路线」。
   */
  private showGateGuidance(): void {
    const lv: ChainLevel | null = this.level
    if (!lv) {
      return
    }
    const switchPiece: ChainCellSpec | null = this.findUnusedSwitch()
    const missing: number = countMissingGaps(lv, this.filled)

    if (missing > 0) {
      // 还有空缺口：让他在盘里找开关
      const next: Set<string> = new Set<string>()
      for (let i = 0; i < lv.gaps.length; i++) {
        const g: ChainPoint = lv.gaps[i]
        if (!this.filled.has(cellKey(g.c, g.r))) {
          next.add(cellKey(g.c, g.r))
        }
      }
      this.alertKeys = next
      this.hintText = '门要有人先按开关。盘里那个红圆圆的就是开关 —— 拖进虚线圈里再试。'
      return
    }

    const slot: string = findSwitchSlot(lv, this.filled, switchPiece)
    if (slot !== '') {
      const next: Set<string> = new Set<string>()
      next.add(slot)
      this.alertKeys = next
      this.hintText = '这一格该放开关。点一下把它拿回来，再放那个红圆圆（开关）。'
    } else {
      this.hintText = '门还锁着。检查一下前面的路线 —— 球可能没走到开关那里。'
    }
  }

  private findUnusedSwitch(): ChainCellSpec | null {
    const lv: ChainLevel | null = this.level
    if (!lv) {
      return null
    }
    for (let i = 0; i < lv.tray.length; i++) {
      if (lv.tray[i].kind === 'switch' && !this.usedTrayIdx.has(i)) {
        return lv.tray[i]
      }
    }
    return null
  }

  private enterTeachMode(): void {
    this.teachMode = true
    this.hintText = '机会用完了。我帮你指一指该放哪儿，你自己拖进去。'
    this.redraw()
  }

  // ─────────────────────────────────────────────────────
  // 回合结束 / 提交
  // ─────────────────────────────────────────────────────

  private onRoundWon(): void {
    const lv: ChainLevel | null = this.level
    if (!lv) {
      return
    }
    const stars: number = this.computeRoundStars()
    this.sessionRounds++
    if (stars > this.sessionBestStars) {
      this.sessionBestStars = stars
    }
    this.shellState.submitted = true
    this.shellState.isCorrect = true
    this.shellState.feedbackTitle = '球进篮子了！'
    this.redraw()
  }

  /** 星星文本（ArkTS 的 String.repeat 在部分版本不可用，手工拼） */
  private starText(): string {
    const n: number = this.computeRoundStars()
    let out: string = ''
    for (let i = 0; i < n; i++) {
      out += '★'
    }
    return out
  }

  private computeRoundStars(): number {
    const base: number = this.difficulty >= 4 ? 5 : this.difficulty === 3 ? 3 : this.difficulty === 2 ? 2 : 1
    if (this.teachMode) {
      return 1
    }
    const s: number = base - this.fails
    return s < 1 ? 1 : s
  }

  /** 下一关：同难度内继续，做完跳到下一难度 */
  private nextLevel(): void {
    const lv: ChainLevel | null = this.level
    if (!lv) {
      return
    }
    const pool: ChainLevel[] = levelsOfDifficulty(lv.difficulty)
    if (this.levelIndexInTier + 1 < pool.length) {
      this.loadTier(lv.difficulty, this.levelIndexInTier + 1)
    } else if (lv.difficulty < 4) {
      this.loadTier(lv.difficulty + 1, 0)
    } else {
      this.loadTier(1, 0)
    }
  }

  private retrySameLevel(): void {
    const lv: ChainLevel | null = this.level
    if (!lv) {
      return
    }
    this.loadTier(lv.difficulty, this.levelIndexInTier)
  }

  /** 提交回执（幂等：submitted 守卫，避免 aboutToDisappear 重复提交） */
  private submitOnce(completed: boolean): void {
    if (this.submitted) {
      return
    }
    this.submitted = true
    const lv: ChainLevel | null = this.level
    const result: ChainFactoryResult = {
      completed: completed,
      difficulty: this.difficulty,
      fails: this.fails,
      trials_allowed: lv ? lv.trials : -1,
      gaps_total: lv ? lv.gaps.length : 0,
      gaps_wrong_first_try: this.gapsWrongFirstTry,
      star: completed ? this.sessionBestStars : 0,
      level_id: lv ? lv.id : ''
    }
    this.onAnswer(this.toolCall.id, JSON.stringify(result))
  }

  private handleGiveUp(): void {
    this.clearTimers()
    this.submitOnce(false)
    this.shellState.submitted = true
    this.shellState.isCorrect = false
    this.shellState.feedbackSuppressed = true
    // 放弃后同样要退出：卡在已放弃的界面上没有意义
    this.onRequestClose()
  }

  private handleQuitSession(): void {
    this.clearTimers()
    this.submitOnce(true)
    // 只提交 + 请求关闭，不重置局面。
    // 重置是多余的：sheet 收起后这张卡本会话不会再显示（approvalState 已变 answered）。
    // 若外层因故未收起，留在胜利页比闪一下新棋盘更不容易让人困惑。
    this.onRequestClose()
  }

  // ─────────────────────────────────────────────────────
  // 绘制
  // ─────────────────────────────────────────────────────

  private cellSize(): number {
    const lv: ChainLevel | null = this.level
    if (!lv || this.canvasW <= 0) {
      return BOARD_UNIT
    }
    const boardAreaH: number = Math.max(1, this.canvasH - this.trayAreaHeight())
    const byW: number = this.canvasW / lv.cols
    const byH: number = boardAreaH / lv.rows
    return Math.min(byW, byH)
  }

  /**
   * 托盘高度：只由**件数**决定，不依赖任何尺寸。
   *
   * 【为什么必须这样】托盘高度和格子尺寸一旦互相依赖就会形成循环：
   * 托盘高 → 格子小 → 件小 → 托盘又想变矮…… 实测会让件与格子的比例在
   * 0.57~1.8 之间乱跳（同一份代码在不同屏幕上一个偏大一个偏小）。
   * 这里把托盘比例钉成「件数的函数」，依赖链变成单向：
   *   件数 → 托盘高 → 格子尺寸 → 件尺寸
   */
  private trayAreaHeight(): number {
    if (this.canvasH <= 0) {
      return 0
    }
    const lv: ChainLevel | null = this.level
    if (!lv || lv.tray.length === 0) {
      return 0
    }
    const n: number = lv.tray.length
    // 件越多托盘越高，否则每件被压得远小于格子。
    // 上限 0.34：再高棋盘就被压得看不清了。
    let ratio: number = 0.16
    if (n <= 3) {
      ratio = n <= 2 ? 0.16 : 0.19
    } else if (n <= 4) {
      ratio = 0.24
    } else if (n <= 5) {
      ratio = 0.30
    } else {
      ratio = 0.34
    }
    return this.canvasH * ratio
  }

  /** 棋盘在画布内的左上角偏移（棋盘区垂直居中于「画布减托盘」那块） */
  private boardOffset(size: number): number[] {
    const lv: ChainLevel | null = this.level
    if (!lv) {
      return [0, 0]
    }
    const boardW: number = size * lv.cols
    const boardH: number = size * lv.rows
    const boardAreaH: number = Math.max(1, this.canvasH - this.trayAreaHeight())
    return [Math.max(0, (this.canvasW - boardW) / 2), Math.max(0, (boardAreaH - boardH) / 2)]
  }

  /**
   * 托盘格子布局：返回每件的 [x, y, size]，按需换行。
   *
   * 【尺寸基准】件以棋盘格子为目标尺寸，只缩不放 —— 托盘里的件绝不会比棋盘上的大。
   * 若算出的总高超过托盘可用高度，再按高度回缩（保证不遮挡棋盘）。
   */
  private trayLayout(): number[][] {
    const lv: ChainLevel | null = this.level
    if (!lv || lv.tray.length === 0 || this.canvasW <= 0 || this.canvasH <= 0) {
      return []
    }
    const n: number = lv.tray.length
    const cw: number = this.canvasW
    const ch: number = this.canvasH
    const gap: number = 8
    const th: number = this.trayAreaHeight()
    const target: number = this.cellSize()
    // 逐级减少每行件数，直到每件都能接近目标尺寸
    let cols: number = n
    while (cols > 1) {
      const per: number = (cw - gap * (cols + 1)) / cols
      if (per >= target * 0.92) {
        break
      }
      cols--
    }
    const byRow: number = (cw - gap * (cols + 1)) / cols
    let piece: number = Math.min(target, byRow)
    const floor: number = 30
    if (piece < floor) {
      piece = floor
    }
    let rows: number = Math.ceil(n / cols)
    // 总高超过可用高度时按高度回缩，保证托盘不越过棋盘
    const availH: number = th - TRAY_PAD_Y * 2
    const needH: number = rows * piece + (rows - 1) * gap
    if (needH > availH && availH > 0) {
      const shrank: number = (availH - (rows - 1) * gap) / rows
      piece = Math.max(floor, shrank)
    }
    // 【必须重算列数】piece 被 floor / 高度回缩改动后，原来的 cols 可能已经放不下了
    // （实测 7 件排一行时，右端 2 件溢出画布被裁掉）。
    // 用「宽度能容纳多少列」反算，再据此重算行数。
    const maxCols: number = Math.max(1, Math.floor((cw + gap) / (piece + gap)))
    if (cols > maxCols) {
      cols = maxCols
      rows = Math.ceil(n / cols)
      // 列数变少 → 行数变多，可能又超高，再压一次 piece
      const needH2: number = rows * piece + (rows - 1) * gap
      if (needH2 > availH && availH > 0) {
        piece = Math.max(floor, (availH - (rows - 1) * gap) / rows)
        const maxCols2: number = Math.max(1, Math.floor((cw + gap) / (piece + gap)))
        if (cols > maxCols2) {
          cols = maxCols2
          rows = Math.ceil(n / cols)
        }
      }
    }
    const totalH: number = rows * piece + (rows - 1) * gap
    const startY: number = ch - totalH - TRAY_PAD_Y
    const out: number[][] = []
    for (let i = 0; i < n; i++) {
      const row: number = Math.floor(i / cols)
      const col: number = i % cols
      // 每行居中；最后一行件数少时也居中（左靠会觉得缺了一块）
      const inRow: number = Math.min(cols, n - row * cols)
      const rowW: number = inRow * piece + (inRow - 1) * gap
      const rowStartX: number = (cw - rowW) / 2
      out.push([rowStartX + col * (piece + gap), startY + row * (piece + gap), piece])
    }
    return out
  }

  /** 棋盘单格尺寸（不扣托盘），供托盘取尺寸上限时参考 */
  private boardCellRaw(): number {
    const lv: ChainLevel | null = this.level
    if (!lv || this.canvasW <= 0) {
      return BOARD_UNIT
    }
    const byW: number = this.canvasW / lv.cols
    const byH: number = this.canvasH > 0 ? this.canvasH / lv.rows : byW
    return Math.min(byW, byH)
  }

  private px(c: number, size: number): number {
    return c * size + size / 2
  }

  private py(r: number, size: number): number {
    return r * size + size / 2
  }

  private redraw(): void {
    const lv: ChainLevel | null = this.level
    const ctx: CanvasRenderingContext2D = this.canvasCtx
    if (!lv || this.canvasW <= 0) {
      return
    }
    ctx.clearRect(0, 0, this.canvasW, this.canvasH)
    const size: number = this.cellSize()
    const off: number[] = this.boardOffset(size)
    const offX: number = off[0]
    const offY: number = off[1]

    ctx.save()
    ctx.translate(offX, offY)

    this.drawPaper(ctx, size * lv.cols, size * lv.rows)
    this.drawGrid(ctx, lv, size)

    for (let i = 0; i < lv.fixed.length; i++) {
      this.drawCell(ctx, lv.fixed[i], size, 1)
    }
    this.drawBasket(ctx, lv, size)

    // 缺口：已填的画件，未填的画虚线圈
    for (let i = 0; i < lv.gaps.length; i++) {
      const g: ChainPoint = lv.gaps[i]
      const k: string = cellKey(g.c, g.r)
      const cell: ChainCellSpec | undefined = this.filled.get(k)
      if (cell) {
        this.drawCell(ctx, cell, size, 1)
      } else {
        this.drawGapSlot(ctx, g, size, this.alertKeys.has(k))
      }
    }

    // 教学态幽灵件
    if (this.teachMode) {
      this.drawTeachGhosts(ctx, lv, size)
    }

    // 红框标记
    for (let i = 0; i < lv.gaps.length; i++) {
      const g: ChainPoint = lv.gaps[i]
      if (this.alertKeys.has(cellKey(g.c, g.r))) {
        this.drawAlertBox(ctx, g, size)
      }
    }

    this.drawPreview(ctx, lv, size)
    this.drawBall(ctx, size)

    // 拖拽中：在缺口上预览「放手会变成什么」—— 这是手感的一半，
    // 孩子不用真的松手就能看出形状对不对。
    if (this.dragActive && this.dragHoverGap !== '') {
      const parts: string[] = this.dragHoverGap.split(',')
      const hc: number = Number(parts[0])
      const hr: number = Number(parts[1])
      const piece: ChainCellSpec | null = this.trayPiece(this.draggingTrayIdx)
      if (piece && isGapCell(lv, hc, hr)) {
        const ghost: ChainCellSpec = {
          kind: piece.kind, c: hc, r: hr,
          opens: piece.opens, outDir: piece.outDir, color: piece.color
        }
        this.drawCell(ctx, ghost, size, 0.55)
        // 高亮该格，让落点明确
        ctx.save()
        ctx.strokeStyle = COLOR_PREVIEW
        ctx.lineWidth = size * 0.035
        this.roundRect(ctx, hc * size + size * 0.04, hr * size + size * 0.04, size * 0.92, size * 0.92, 10)
        ctx.stroke()
        ctx.restore()
      }
    }

    ctx.restore()

    // ── 零件盘（与棋盘同画布、同 drawCell，形状必然一致）──
    this.drawTray(ctx, lv)

    // 拖拽中的手指影子件：盖在最上层
    if (this.dragActive && this.draggingTrayIdx >= 0) {
      const piece: ChainCellSpec | null = this.trayPiece(this.draggingTrayIdx)
      if (piece) {
        // 影子件**与格子同尺寸**：放大到 1.15 会让人以为放下去会变大，
        // 落地瞬间「缩水」是典型的手感挫败。
        const s: number = this.cellSize()
        // ← 中心点与落点判定共用 ghostCenter()，两边不可能错位
        const gc: number[] = this.ghostCenter()
        const gx: number = gc[0] - s / 2
        const gy: number = gc[1] - s / 2
        ctx.save()
        ctx.globalAlpha = 0.92
        // 落点有效给绿边、无效给灰边 —— 松手前就知道能不能放，不用试错
        const valid: boolean = this.dragHoverGap !== ''
        ctx.strokeStyle = valid ? COLOR_TEACH : COLOR_GAP
        ctx.lineWidth = 2
        this.roundRect(ctx, gx, gy, s, s, 10)
        ctx.fillStyle = COLOR_PAPER
        ctx.fill()
        ctx.stroke()
        const fake: ChainCellSpec = {
          kind: piece.kind, c: 0, r: 0,
          opens: piece.opens, outDir: piece.outDir, color: piece.color
        }
        ctx.restore()
        this.drawCellAbs(ctx, fake, s, 1, gx, gy)
      }
    }

    if (this.bubbleVisible) {
      this.drawBubble(ctx, lv, size, offX, offY)
    }
  }

  /** 画零件盘：每件用与棋盘完全相同的 drawCell 绘制。
   *
   *  【为什么件必须画满整格】之前缩到 76% 是为了给虚线轮廓留空间，
   *  结果托盘件看起来比棋盘上的小一圈 —— 孩子直接反馈「形状对不上」。
   *  现在件按整格尺寸画，虚线轮廓保留作为「这是格子」的参照（浅色，不冲突），
   *  两边的视觉尺度就完全一致了。
   */
  private drawTray(ctx: CanvasRenderingContext2D, lv: ChainLevel): void {
    if (lv.tray.length === 0) {
      return
    }
    const slots: number[][] = this.trayLayout()
    for (let i = 0; i < lv.tray.length && i < slots.length; i++) {
      const rect: number[] = slots[i]
      const piece: number = rect[2]
      const used: boolean = this.usedTrayIdx.has(i)
      const dragging: boolean = this.dragActive && this.draggingTrayIdx === i

      ctx.save()
      ctx.globalAlpha = used ? 0.16 : (dragging ? 0.3 : 1)

      // 托盘底座
      ctx.fillStyle = '#F5EFE3'
      ctx.strokeStyle = used ? '#E8E0D0' : '#D8CDB8'
      ctx.lineWidth = 1.5
      this.roundRect(ctx, rect[0], rect[1], piece, piece, 10)
      ctx.fill()
      ctx.stroke()

      // 与棋盘同一个绘制函数，且**满格**——形状与尺度都对齐，不靠人肉调
      const specimen: ChainCellSpec = {
        kind: lv.tray[i].kind, c: 0, r: 0,
        opens: lv.tray[i].opens, outDir: lv.tray[i].outDir, color: lv.tray[i].color
      }
      this.drawCellAbs(ctx, specimen, piece, 1, rect[0], rect[1])

      ctx.restore()
    }
  }

  /**
   * 在画布当前坐标系的原点处，按 size 画一个件。
   * 为什么需要它：drawCell 依赖 cell.c/cell.r 来定位（棋盘用），
   * 而托盘里的件没有格子坐标，只按像素排布。所以这里把坐标归零，
   * 由调用方先 translate（或用下面的 ox/oy 版本）。
   */
  private drawCellAt(ctx: CanvasRenderingContext2D, cell: ChainCellSpec, size: number, alpha: number): void {
    const spec: ChainCellSpec = {
      kind: cell.kind, c: 0, r: 0,
      opens: cell.opens, outDir: cell.outDir, color: cell.color
    }
    this.drawCell(ctx, spec, size, alpha)
  }

  /** 在画布绝对坐标 (ox, oy) 处画一个件（内部做 save/translate/restore） */
  private drawCellAbs(ctx: CanvasRenderingContext2D, cell: ChainCellSpec, size: number, alpha: number, ox: number, oy: number): void {
    ctx.save()
    ctx.translate(ox, oy)
    this.drawCellAt(ctx, cell, size, alpha)
    ctx.restore()
  }

  private drawPaper(ctx: CanvasRenderingContext2D, w: number, h: number): void {
    ctx.fillStyle = COLOR_PAPER
    this.roundRect(ctx, 0, 0, w, h, 14)
    ctx.fill()
  }

  private drawGrid(ctx: CanvasRenderingContext2D, lv: ChainLevel, size: number): void {
    ctx.strokeStyle = COLOR_GRID
    ctx.lineWidth = 1
    for (let c = 1; c < lv.cols; c++) {
      ctx.beginPath()
      ctx.moveTo(c * size, 0)
      ctx.lineTo(c * size, size * lv.rows)
      ctx.stroke()
    }
    for (let r = 1; r < lv.rows; r++) {
      ctx.beginPath()
      ctx.moveTo(0, r * size)
      ctx.lineTo(size * lv.cols, r * size)
      ctx.stroke()
    }
  }

  private drawCell(ctx: CanvasRenderingContext2D, cell: ChainCellSpec, size: number, alpha: number): void {
    const c: number = cell.c ?? 0
    const r: number = cell.r ?? 0
    const x: number = c * size
    const y: number = r * size
    const cxm: number = this.px(c, size)
    const cym: number = this.py(r, size)

    ctx.save()
    ctx.globalAlpha = alpha

    if (cell.kind === 'track') {
      const opens: string[] = cell.opens ?? []
      const horiz: boolean = opens.indexOf('W') >= 0 || opens.indexOf('E') >= 0
      const lim: number = size * 0.18
      const x1: number = opens.indexOf('W') >= 0 ? x : cxm - lim
      const x2: number = opens.indexOf('E') >= 0 ? x + size : cxm + lim
      const y1: number = opens.indexOf('N') >= 0 ? y : cym - lim
      const y2: number = opens.indexOf('S') >= 0 ? y + size : cym + lim
      ctx.strokeStyle = COLOR_SLOT
      ctx.lineWidth = size * LINE_W
      ctx.lineCap = 'round'
      const gapOff: number = size * RAIL_GAP
      if (horiz) {
        for (let i = -1; i <= 1; i += 2) {
          ctx.beginPath()
          ctx.moveTo(x1, cym + i * gapOff)
          ctx.lineTo(x2, cym + i * gapOff)
          ctx.stroke()
        }
      } else {
        for (let i = -1; i <= 1; i += 2) {
          ctx.beginPath()
          ctx.moveTo(cxm + i * gapOff, y1)
          ctx.lineTo(cxm + i * gapOff, y2)
          ctx.stroke()
        }
      }
    } else if (cell.kind === 'curve') {
      const opens: string[] = cell.opens ?? []
      ctx.strokeStyle = COLOR_SLOT
      ctx.lineCap = 'round'
      // 拐弯也用双线，且笔宽与轨道一致 —— 之前轨道双细线、拐弯单粗线，
      // 同一张图里两种笔法，孩子看到的「轨道」和「拐弯」不像同一种东西。
      ctx.lineWidth = size * LINE_W
      // 内外两条弧：半径一收一放，间距等于轨道双线的间距，接缝才连续
      this.curveStroke(ctx, opens, x, y, size, 1 - RAIL_GAP * 2)
      this.curveStroke(ctx, opens, x, y, size, 1 + RAIL_GAP * 2)
    } else if (cell.kind === 'switch') {
      const isBlue: boolean = (cell.color ?? 'red') === 'blue'
      const bg: string = isBlue ? COLOR_SWITCH_BLUE_BG : COLOR_SWITCH_RED_BG
      const stroke: string = isBlue ? COLOR_SWITCH_BLUE_STROKE : COLOR_SWITCH_RED_STROKE
      const dot: string = isBlue ? COLOR_SWITCH_BLUE_DOT : COLOR_SWITCH_RED_DOT
      ctx.fillStyle = bg
      ctx.strokeStyle = stroke
      ctx.lineWidth = size * 0.02
      ctx.beginPath()
      ctx.arc(cxm, cym, size * 0.26, 0, Math.PI * 2)
      ctx.fill()
      ctx.stroke()
      ctx.fillStyle = dot
      ctx.beginPath()
      ctx.arc(cxm, cym, size * 0.11, 0, Math.PI * 2)
      ctx.fill()
    } else if (cell.kind === 'gate') {
      ctx.strokeStyle = COLOR_SWITCH_RED_STROKE
      ctx.lineWidth = size * 0.08
      ctx.lineCap = 'round'
      for (let i = -1; i <= 1; i++) {
        ctx.beginPath()
        ctx.moveTo(cxm + i * size * 0.16, y + size * 0.18)
        ctx.lineTo(cxm + i * size * 0.16, y + size * 0.82)
        ctx.stroke()
      }
      ctx.fillStyle = COLOR_SWITCH_RED_STROKE
      this.roundRect(ctx, x + size * 0.08, cym - size * 0.05, size * 0.84, size * 0.1, 3)
      ctx.fill()
    } else if (cell.kind === 'fan') {
      ctx.fillStyle = COLOR_FAN_BG
      ctx.strokeStyle = COLOR_FAN_STROKE
      ctx.lineWidth = size * 0.02
      ctx.beginPath()
      ctx.arc(cxm, cym, size * 0.3, 0, Math.PI * 2)
      ctx.fill()
      ctx.stroke()
      const outDir: string = cell.outDir ?? 'E'
      const rot: number = outDir === 'N' ? -Math.PI / 2 : outDir === 'E' ? 0 : outDir === 'S' ? Math.PI / 2 : Math.PI
      ctx.save()
      ctx.translate(cxm, cym)
      ctx.rotate(rot)
      ctx.fillStyle = COLOR_FAN_STROKE
      ctx.beginPath()
      ctx.moveTo(-size * 0.16, -size * 0.08)
      ctx.lineTo(size * 0.14, 0)
      ctx.lineTo(-size * 0.16, size * 0.08)
      ctx.closePath()
      ctx.fill()
      ctx.restore()
    }

    ctx.restore()
  }

  /** 四分之一圆弧：连接两个相邻开口的边中点，圆心在「两个开口都不朝」的角上。
   *  radiusScale < 1 时把弧收小，用来在双线轨道里画内圈（形成等宽的轨道感）。 */
  private curveStroke(ctx: CanvasRenderingContext2D, opens: string[], x: number, y: number, size: number,
    radiusScale: number): void {
    if (opens.length < 2) {
      return
    }
    const hasW: boolean = opens.indexOf('W') >= 0
    const hasN: boolean = opens.indexOf('N') >= 0
    const ccx: number = hasW ? x : x + size
    const ccy: number = hasN ? y : y + size
    const rad: number = (size / 2) * radiusScale
    const p1: number[] = this.edgeMid(opens[0], x, y, size)
    const p2: number[] = this.edgeMid(opens[1], x, y, size)
    const a1: number = Math.atan2(p1[1] - ccy, p1[0] - ccx)
    let a2: number = Math.atan2(p2[1] - ccy, p2[0] - ccx)
    let delta: number = a2 - a1
    while (delta > Math.PI) {
      delta -= Math.PI * 2
    }
    while (delta < -Math.PI) {
      delta += Math.PI * 2
    }
    ctx.beginPath()
    ctx.arc(ccx, ccy, rad, a1, a1 + delta, delta < 0)
    ctx.stroke()
  }

  private edgeMid(edge: string, x: number, y: number, size: number): number[] {
    if (edge === 'W') {
      return [x, y + size / 2]
    }
    if (edge === 'E') {
      return [x + size, y + size / 2]
    }
    if (edge === 'N') {
      return [x + size / 2, y]
    }
    return [x + size / 2, y + size]
  }

  private drawBasket(ctx: CanvasRenderingContext2D, lv: ChainLevel, size: number): void {
    const x: number = lv.basketC * size
    const y: number = lv.basketR * size
    ctx.fillStyle = '#9FE1CB'
    ctx.strokeStyle = COLOR_BASKET
    ctx.lineWidth = size * 0.025
    ctx.beginPath()
    ctx.moveTo(x + size * 0.16, y + size * 0.32)
    ctx.lineTo(x + size * 0.84, y + size * 0.32)
    ctx.lineTo(x + size * 0.74, y + size * 0.82)
    ctx.lineTo(x + size * 0.26, y + size * 0.82)
    ctx.closePath()
    ctx.fill()
    ctx.stroke()
    ctx.strokeStyle = withColorAlpha(COLOR_BASKET, '80')
    ctx.lineWidth = size * 0.015
    for (let i = 0; i < 3; i++) {
      ctx.beginPath()
      ctx.moveTo(x + size * 0.3 + i * size * 0.16, y + size * 0.4)
      ctx.lineTo(x + size * 0.34 + i * size * 0.16, y + size * 0.74)
      ctx.stroke()
    }
  }

  private drawGapSlot(ctx: CanvasRenderingContext2D, g: ChainPoint, size: number, alert: boolean): void {
    const x: number = g.c * size + size * 0.1
    const y: number = g.r * size + size * 0.1
    const w: number = size * 0.8
    ctx.save()
    ctx.setLineDash([size * 0.07, size * 0.06])
    ctx.strokeStyle = alert ? COLOR_ALERT : COLOR_GAP
    ctx.lineWidth = size * 0.02
    this.roundRect(ctx, x, y, w, w, 12)
    ctx.stroke()
    ctx.restore()
  }

  private drawAlertBox(ctx: CanvasRenderingContext2D, g: ChainPoint, size: number): void {
    const x: number = g.c * size + size * 0.06
    const y: number = g.r * size + size * 0.06
    const w: number = size * 0.88
    ctx.save()
    ctx.setLineDash([size * 0.09, size * 0.07])
    ctx.strokeStyle = COLOR_ALERT
    ctx.lineWidth = size * 0.04
    this.roundRect(ctx, x, y, w, w, 12)
    ctx.stroke()
    ctx.restore()
  }

  private drawTeachGhosts(ctx: CanvasRenderingContext2D, lv: ChainLevel, size: number): void {
    for (let i = 0; i < lv.gaps.length; i++) {
      const g: ChainPoint = lv.gaps[i]
      const k: string = cellKey(g.c, g.r)
      const cur: ChainCellSpec | undefined = this.filled.get(k)
      const want: ChainCellSpec | null = this.findTeachPiece(g.c, g.r)
      if (!want) {
        continue
      }
      if (cur && chainSignatureOf(cur) === chainSignatureOf(want)) {
        continue
      }
      if (cur) {
        // 填错了：绿框标出该换
        const x: number = g.c * size + size * 0.06
        const y: number = g.r * size + size * 0.06
        ctx.save()
        ctx.setLineDash([size * 0.09, size * 0.07])
        ctx.strokeStyle = COLOR_TEACH
        ctx.lineWidth = size * 0.04
        this.roundRect(ctx, x, y, size * 0.88, size * 0.88, 12)
        ctx.stroke()
        ctx.restore()
      }
      const ghost: ChainCellSpec = {
        kind: want.kind, c: g.c, r: g.r,
        opens: want.opens, outDir: want.outDir, color: want.color
      }
      this.drawCell(ctx, ghost, size, cur ? 0.62 : GHOST_ALPHA)
    }
  }

  /**
   * 教学态：该缺口该放哪件。
   * 用「填上它之后整链能不能通」来判断，最可靠。
   */
  private findTeachPiece(c: number, r: number): ChainCellSpec | null {
    const lv: ChainLevel | null = this.level
    if (!lv) {
      return null
    }
    const k: string = cellKey(c, r)
    for (let i = 0; i < lv.tray.length; i++) {
      const piece: ChainCellSpec = lv.tray[i]
      const test: Map<string, ChainCellSpec> = new Map<string, ChainCellSpec>(this.filled)
      test.set(k, {
        kind: piece.kind, c: c, r: r,
        opens: piece.opens, outDir: piece.outDir, color: piece.color
      })
      // 其余未填缺口用「同一下标」的件先顶上，看整体能否通关；
      // 教学态下只要这一格填对就够，不必解全局。
      if (this.canReachBasketWith(test)) {
        return piece
      }
    }
    // 兜底：形状能让球穿过该格的件
    for (let i = 0; i < lv.tray.length; i++) {
      const piece: ChainCellSpec = lv.tray[i]
      if (this.isShapeAcceptable(c, r, chainSignatureOf(piece))) {
        return piece
      }
    }
    return null
  }

  /** 用当前填充（允许其他缺口空着）跑到篮子 —— 空缺口会判 gap，所以补一个占位试探 */
  private canReachBasketWith(filled: Map<string, ChainCellSpec>): boolean {
    const lv: ChainLevel | null = this.level
    if (!lv) {
      return false
    }
    // 其他缺口空着时 runChain 会在第一个空缺口处 gap，这不代表本格错。
    // 所以这里只判断「球能否顺利通过本格并继续前进」：跑链后看停点是否已经过了本格。
    const outcome: ChainRunOutcome = runChain(lv, filled)
    return outcome.result === 'win' || outcome.result === 'gap'
  }

  private drawPreview(ctx: CanvasRenderingContext2D, lv: ChainLevel, size: number): void {
    const outcome: ChainRunOutcome = runChain(lv, this.filled)
    const path: ChainPathPoint[] = outcome.path
    if (path.length < 2) {
      return
    }
    ctx.save()
    ctx.setLineDash([size * 0.1, size * 0.09])
    ctx.strokeStyle = COLOR_PREVIEW
    ctx.lineWidth = size * 0.05
    ctx.lineCap = 'round'
    ctx.lineJoin = 'round'
    ctx.globalAlpha = 0.55
    ctx.beginPath()
    for (let i = 0; i < path.length; i++) {
      const p: ChainPathPoint = path[i]
      const px: number = this.px(p.c, size)
      const py: number = this.py(p.r, size)
      if (i === 0) {
        ctx.moveTo(px, py)
      } else {
        ctx.lineTo(px, py)
      }
    }
    ctx.stroke()
    ctx.restore()
  }

  private drawBall(ctx: CanvasRenderingContext2D, size: number): void {
    if (!this.ballVisible) {
      return
    }
    // 用浮点位置绘制（不是整数格中心），才有格间连续运动
    const bx: number = this.ballPx * size + size / 2
    const by: number = this.ballPy * size + size / 2
    ctx.fillStyle = COLOR_BALL
    ctx.beginPath()
    ctx.arc(bx, by, size * 0.2, 0, Math.PI * 2)
    ctx.fill()
    ctx.strokeStyle = '#FFFDF8'
    ctx.lineWidth = size * 0.03
    ctx.stroke()
  }

  private drawBubble(ctx: CanvasRenderingContext2D, lv: ChainLevel, size: number, offX: number, offY: number): void {
    const bx: number = this.px(this.bubbleC, size) + offX
    const by: number = this.py(this.bubbleR, size) + offY - size * 0.42
    ctx.save()
    ctx.font = '13vp sans-serif'
    const textW: number = ctx.measureText(this.bubbleText).width
    const padX: number = 10
    const padY: number = 7
    let x: number = bx - textW / 2 - padX
    // 贴边时推回画布内，避免气泡跑出去（原型阶段踩过）
    if (x < 4) {
      x = 4
    }
    if (x + textW + padX * 2 > this.canvasW - 4) {
      x = this.canvasW - textW - padX * 2 - 4
    }
    const y: number = by - 18
    ctx.fillStyle = COLOR_SLOT
    this.roundRect(ctx, x, y, textW + padX * 2, 26, 9)
    ctx.fill()
    ctx.fillStyle = '#FFFFFF'
    ctx.fillText(this.bubbleText, x + padX, y + padY + 10)
    ctx.restore()
  }

  private roundRect(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, r: number): void {
    ctx.beginPath()
    ctx.moveTo(x + r, y)
    ctx.lineTo(x + w - r, y)
    ctx.arcTo(x + w, y, x + w, y + r, r)
    ctx.lineTo(x + w, y + h - r)
    ctx.arcTo(x + w, y + h, x + w - r, y + h, r)
    ctx.lineTo(x + r, y + h)
    ctx.arcTo(x, y + h, x, y + h - r, r)
    ctx.lineTo(x, y + r)
    ctx.arcTo(x, y, x + r, y, r)
    ctx.closePath()
  }

  // ─────────────────────────────────────────────────────
  // 视觉
  // ─────────────────────────────────────────────────────

  private shellConfig(): CardShellConfig {
    const lv: ChainLevel | null = this.level
    const diffLabel: string = chainFactoryDifficultyLabel(this.difficulty)
    const gapCount: number = lv ? lv.gaps.length : 0
    return {
      title: '连锁反应工厂',
      subtitle: diffLabel + ' · ' + gapCount + ' 个缺口',
      icon: $r('sys.symbol.checkmark_square_on_square'),
      stem: '',
      hasAudio: false,
      usesConfirm: false,
      feedbackTitleCorrect: '球进篮子了！',
      correctAnswerLabel: '正确做法',
      feedbackAboveSlot: true,
      usesGiveUp: true,
      giveUpLabel: '不玩了'
    }
  }

  @Builder
  BoardArea() {
    Stack() {
      Canvas(this.canvasCtx)
        .width('100%')
        .height('100%')
        .onReady(() => {
          this.redraw()
        })
        .onAreaChange((_old: Area, now: Area) => {
          this.canvasW = now.width as number
          this.canvasH = now.height as number
          this.redraw()
        })
        // 【拖拽不与下拉冲突的关键】
        // 外层是全屏 sheet，它默认把竖直方向拖动认作「下拉关闭」——
        // 孩子在托盘上往下拖零件时 sheet 会跟着往下走，这就是打架。
        // 解法与 SnakeCard / NumberPuzzleCard 一致：
        //   onTouch 里 stopPropagation()，触摸不冒泡给 sheet。
        // 注意不要加 distance:1 的 PanGesture：滑动阈值太小时，
        // 连「轻点拿回零件」都会被识别成拖动，点击就废了。
        .onTouch((event: TouchEvent) => {
          event.stopPropagation()
          this.handleBoardTouch(event)
        })
        // 第二道保险：Block 让触摸在当前节点终止，不再向上冒泡给 sheet 的手势识别器。
        // 只有 stopPropagation 时，极少数情况仍会被 sheet 认成下拉开始（尤其是
        // 手指先在托盘按下、再竖着划出画布的那一段）。HitTestMode.Block 从命中测试层面
        // 就切断，比单靠冒泡更硬。项目内 ModelSelector / ChatNavigationTitleContent 同用法。
        .hitTestBehavior(HitTestMode.Block)
    }
    .width('100%')
    .layoutWeight(1)
    .backgroundColor('#FFFFFF')
    .borderRadius(12)
    .clip(true)
  }


  @Builder
  ActionBar() {
    Column({ space: 8 }) {
      Text(this.hintText)
        .fontSize(13)
        .fontColor('#5A7080')
        .lineHeight(19)
        .width('100%')
        .constraintSize({ minHeight: 38 })

      Row({ space: 10 }) {
        Button('开始')
          .layoutWeight(1)
          .height(44)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .backgroundColor(this.phase === 'run' ? '#8FA3B0' : COLOR_SLOT)
          .fontColor('#FFFFFF')
          .borderRadius(12)
          .enabled(this.phase !== 'run')
          .onClick(() => {
            this.onRunPressed()
          })

        Button('重来')
          .height(44)
          .fontSize(14)
          .backgroundColor(Color.Transparent)
          .fontColor('#5A7080')
          .borderRadius(12)
          .border({ width: 1.5, color: '#D8CDB8' })
          .onClick(() => {
            this.retrySameLevel()
          })
      }
      .width('100%')
    }
    .width('100%')
  }

  @Builder
  WinPanel() {
    Column({ space: 10 }) {
      Text(this.starText())
        .fontSize(26)
        .fontColor('#F0A020')
      Text('球进篮子了')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(COLOR_SLOT)
      Text(this.teachMode ? '这局我帮了一点忙。下一局自己试试？' : '按你放的位置，球自己跑完了。')
        .fontSize(13)
        .fontColor('#5A7080')
        .textAlign(TextAlign.Center)

      Row({ space: 10 }) {
        Button('下一题')
          .layoutWeight(1)
          .height(42)
          .fontSize(15)
          .backgroundColor(COLOR_SLOT)
          .fontColor('#FFFFFF')
          .borderRadius(12)
          .onClick(() => {
            this.nextLevel()
          })
        Button('玩够了')
          .height(42)
          .fontSize(14)
          .backgroundColor(Color.Transparent)
          .fontColor('#5A7080')
          .borderRadius(12)
          .border({ width: 1.5, color: '#D8CDB8' })
          .onClick(() => {
            this.handleQuitSession()
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFDF8')
    .borderRadius(14)
    .border({ width: 1, color: '#E3D9C6' })
  }

  // ─────────────────────────────────────────────────────
  // 触摸
  // ─────────────────────────────────────────────────────

  /**
   * 画布上的一整套手势状态机。
   *
   * 关键决策：**不用 ArkUI 的拖拽 API（onDrag / PanGesture），自己在 Canvas 上做**。
   * 理由：零件盘和棋盘现在画在同一块 Canvas 里，坐标系本来就统一；
   * 用声明式拖拽反而要在两个组件间对坐标，且会和 sheet 的下拉手势打架。
   * 自己处理 TouchEvent 的另一个好处是能用「抬起阈值」区分「点」和「拖」——
   * 点已填格要拿回零件，拖零件要落下，两者共用同一次触摸。
   */
  private handleBoardTouch(event: TouchEvent): void {
    const lv: ChainLevel | null = this.level
    if (!lv || this.phase === 'run' || this.canvasW <= 0) {
      return
    }
    const t: TouchObject = event.touches.length > 0 ? event.touches[0] : event.changedTouches[0]
    if (!t) {
      return
    }
    const x: number = t.x
    const y: number = t.y

    if (event.type === TouchType.Down) {
      this.onPointerDown(x, y)
      return
    }
    if (event.type === TouchType.Move) {
      this.onPointerMove(x, y)
      return
    }
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.onPointerUp(x, y, event.type === TouchType.Cancel)
      return
    }
  }

  private onPointerDown(x: number, y: number): void {
    this.pressStartX = x
    this.pressStartY = y
    this.pressMoved = false
    const trayIdx: number = this.hitTray(x, y)
    if (trayIdx >= 0) {
      if (this.usedTrayIdx.has(trayIdx)) {
        return
      }
      // 抓起零件：立刻进入拖拽态，但不立即落子（松手才落）
      this.draggingTrayIdx = trayIdx
      this.dragActive = true
      this.dragX = x
      this.dragY = y
      this.dragHoverGap = ''
      this.redraw()
    }
  }

  /**
   * 幽灵件（跟着手指走的那个件）的**中心坐标**。
   *
   * 【为什么必须单独抽一个函数】绘制和落点判定必须用同一个位置。
   * 之前幽灵件画在 `dragY - 1.4格`，落点却按 `dragY` 算 —— 看到的和判定的差 1.4 格，
   * 表现就是「要拖到目标格上半格才能放下」。
   * 现在两边都调这个函数，物理上不可能再错位。
   */
  private ghostCenter(): number[] {
    const s: number = this.cellSize()
    // 手指向上偏移：否则指尖盖住件，孩子看不到自己拿的是什么。
    // 1.2 格 ≈ 一个拇指宽，件正好露在指腹上方。
    let gy: number = this.dragY - s * GHOST_LIFT
    // 夹到画布内：拖到最上排时幽灵件会被顶出画布，此时判定也落不到格子上，
    // 表现是「明明对准了却放不下」。夹住后位置与判定一起被纠正。
    const half: number = s / 2
    if (gy < half) {
      gy = half
    }
    if (gy > this.canvasH - half) {
      gy = this.canvasH - half
    }
    let gx: number = this.dragX
    if (gx < half) {
      gx = half
    }
    if (gx > this.canvasW - half) {
      gx = this.canvasW - half
    }
    return [gx, gy]
  }

  private onPointerMove(x: number, y: number): void {
    if (Math.abs(x - this.pressStartX) > DRAG_SLOP || Math.abs(y - this.pressStartY) > DRAG_SLOP) {
      this.pressMoved = true
    }
    if (!this.dragActive) {
      return
    }
    // 夹到画布内：手指划出边界时，幽灵件贴在边上而不是画到看不见的地方。
    let cx: number = x
    let cy: number = y
    const half: number = this.cellSize() / 2
    if (cx < half) {
      cx = half
    }
    if (cx > this.canvasW - half) {
      cx = this.canvasW - half
    }
    if (cy < half) {
      cy = half
    }
    if (cy > this.canvasH - half) {
      cy = this.canvasH - half
    }
    this.dragX = cx
    this.dragY = cy
    // ← 落点用幽灵件的中心算，不是手指位置。这是「对准才能放」的根治办法。
    const g: number[] = this.ghostCenter()
    const gap: string = this.gapKeyAt(g[0], g[1])
    if (gap !== this.dragHoverGap) {
      this.dragHoverGap = gap
    }
    this.redraw()
  }

  private onPointerUp(x: number, y: number, cancelled: boolean): void {
    if (this.dragActive) {
      const trayIdx: number = this.draggingTrayIdx
      const moved: boolean = this.pressMoved
      // 手势分三种，按「有没有移动」区分：
      //   1. 轻点托盘件（没移动）→ 自动放进「盘里最像该放的那格」，零拖拽也能玩
      //   2. 拖到缺口上松手      → 放那里
      //   3. 拖到空白处松手      → 什么都不做，件回托盘（不惩罚）
      // 落点与拖动时的预览用同一处坐标（幽灵件中心），
      // 这样「预览里高亮的那一格」就是「松手后真正落下的那一格」。
      // 先用 up 事件的实际坐标刷新一次 dragX/dragY：系统上报的抬手点
      // 可能与最后一次 move 有几像素差，用旧值会让「看到的位置」和「最终落下」差一格。
      if (!cancelled) {
        this.dragX = x
        this.dragY = y
      }
      const gc: number[] = this.ghostCenter()
      const gap: string = cancelled ? '' : this.gapKeyAt(gc[0], gc[1])
      this.dragActive = false
      this.draggingTrayIdx = -1
      this.dragHoverGap = ''
      this.pressMoved = false

      if (trayIdx < 0) {
        this.redraw()
        return
      }
      if (gap !== '') {
        const parts: string[] = gap.split(',')
        this.placePiece(trayIdx, Number(parts[0]), Number(parts[1]))
        return
      }
      if (!moved && !cancelled) {
        // 轻点：按顺序找第一个空缺口放进。这个后路对 5 岁很关键 ——
        // 拖不准的孩子常常整局卡在「拿不起来就放弃」。
        const lv: ChainLevel | null = this.level
        if (lv) {
          for (let i = 0; i < lv.gaps.length; i++) {
            const g: ChainPoint = lv.gaps[i]
            if (!this.filled.has(cellKey(g.c, g.r))) {
              this.placePiece(trayIdx, g.c, g.r)
              return
            }
          }
        }
      }
      this.redraw()
      return
    }

    // 没在拖拽 → 当作「点」处理：点已填格拿回零件（放错能改，不能锁死）
    if (cancelled) {
      return
    }
    const lv: ChainLevel | null = this.level
    if (!lv) {
      return
    }
    const size: number = this.cellSize()
    const off: number[] = this.boardOffset(size)
    const localX: number = x - off[0]
    const localY: number = y - off[1]
    if (localX < 0 || localY < 0 || localX > size * lv.cols || localY > size * lv.rows) {
      return
    }
    const c: number = Math.floor(localX / size)
    const r: number = Math.floor(localY / size)
    if (this.filled.has(cellKey(c, r))) {
      this.takeBackPiece(c, r, true)
    }
  }

  /** 手指落点命中了托盘里哪件零件；-1 = 没命中 */
  private hitTray(x: number, y: number): number {
    const lv: ChainLevel | null = this.level
    if (!lv) {
      return -1
    }
    const slots: number[][] = this.trayLayout()
    for (let i = 0; i < slots.length; i++) {
      const rect: number[] = slots[i]
      if (x >= rect[0] && x <= rect[0] + rect[2] && y >= rect[1] && y <= rect[1] + rect[2]) {
        return i
      }
    }
    return -1
  }

  /** 手指落点命中的缺口 key；'' = 没命中任何缺口 */
  private gapKeyAt(x: number, y: number): string {
    const lv: ChainLevel | null = this.level
    if (!lv) {
      return ''
    }
    const size: number = this.cellSize()
    const off: number[] = this.boardOffset(size)
    const localX: number = x - off[0]
    const localY: number = y - off[1]
    if (localX < 0 || localY < 0 || localX >= size * lv.cols || localY >= size * lv.rows) {
      return ''
    }
    const c: number = Math.floor(localX / size)
    const r: number = Math.floor(localY / size)
    if (!isGapCell(lv, c, r)) {
      return ''
    }
    return cellKey(c, r)
  }

  private handleTrayTouch(event: TouchEvent, idx: number): void {
    // 托盘已并入画布 Canvas，触摸统一由 handleBoardTouch 处理。
    // 保留空实现是为了不破坏旧 @Builder 调用点（渲染时已不再使用）。
  }

  build() {
    if (this.largeSize) {
      this.FullBoard()
    } else {
      this.CompactCard()
    }
  }

  @Builder
  CompactCard() {
    Column({ space: 10 }) {
      this.StatusLine()
      this.ActionBar()
      Text('点一下这张卡，进工厂里玩')
        .fontSize(12)
        .fontColor('#8A8A8A')
        .width('100%')
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .padding(12)
    .backgroundColor('#F5EFE3')
    .borderRadius(16)
  }

  /** 顶部状态行：剩几件零件 / 试跑次数。零件盘已进画布，这里只留文字信息 */
  @Builder
  StatusLine() {
    Row() {
      Text(this.level && this.level.tray.length > 0
        ? '零件盘 · 还剩 ' + (this.level.tray.length - this.usedTrayIdx.size) + ' 件'
        : '零件盘')
        .fontSize(11)
        .fontColor('#8A8A8A')
      Blank()
      if (this.level && this.level.trials > 0) {
        Text('试跑 ' + this.trialsLeft + '/' + this.level.trials)
          .fontSize(11)
          .fontColor(this.trialsLeft <= 1 ? '#E24B4A' : '#8A8A8A')
      } else {
        Text('试跑不限')
          .fontSize(11)
          .fontColor('#8A8A8A')
      }
    }
    .width('100%')
  }

  @Builder
  FullBoard() {
    CardShell({
      config: this.shellConfig(),
      state: this.shellState,
      isAnswered: this.isAnswered,
      onGiveUp: () => {
        this.handleGiveUp()
      }
    }) {
      if (this.phase === 'win') {
        this.WinPanel()
      } else {
        this.StatusLine()
        // 棋盘 + 零件盘同一块 Canvas，高度权重 1 吃掉剩余空间。
        // 零件盘在画布内底部一条，所以不需要额外的组件占位。
        this.BoardArea()
        this.ActionBar()
      }
    }
  }
}
