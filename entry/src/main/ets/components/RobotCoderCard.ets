/**
 * RobotCoderCard - 机器人编程启蒙全屏卡片
 *
 * 孩子用「前进 / 左转 / 右转 / 重复 N 次」积木拼出程序，让机器人收集宝石走到星星。
 * - 4 档难度 × 8 关内置关卡（自动从存档里第一个未通关关卡开始）；
 * - 运行逐条播放动画、当前指令高亮；撞墙/停错回起点、保留程序，不扣星；
 * - 每题按「一次成功且指令最短 3 星 / ≤2 次运行成功 2 星 / 其余通关 1 星」给星；
 * - 一局 session 内可连续玩多关，同关重复通关不重复计星；点「玩够了」/关闭时唯一提交；
 * - 纯 ArkTS 网格与 emoji 渲染，零外部素材；TTS 朗读开场目标与通关夸奖。
 */

import { ToolCall } from '../models/ChatModels'
import { getAppUiState } from '../state/AppUiState'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import {
  RobotCoderLevel,
  RobotDirection,
  RobotProgram,
  RobotRepeatNode,
  RobotRunFrame,
  RobotRunResult,
  RobotSimpleOp,
  RobotSimpleToken,
  RobotToken,
  computeRobotCoderStars,
  runProgram,
  tokenCount
} from '../utils/RobotCoderEngine'
import {
  RobotProgramEditResult,
  RobotProgramTarget,
  RobotProgramTargetKind,
  appendLoop,
  appendSimpleOp,
  clearProgram,
  createLoopTarget,
  createMainTarget,
  removeLoop,
  removeLoopBodyOp,
  removeMainToken,
  setLoopRepeatCount
} from '../utils/RobotCoderProgram'
import {
  findRobotLevelById,
  levelsOfRobotDifficulty
} from '../utils/RobotCoderLevels'
import {
  RobotCoderThemeSpec,
  resolveRobotCoderTheme
} from '../utils/RobotCoderThemes'
import {
  RobotCoderArgsValidation,
  validateRobotCoderArgs
} from '../utils/RobotCoderValidation'
import {
  RobotCoderResultPayload,
  RobotCoderSessionState,
  buildRobotCoderPayload,
  createRobotCoderSession,
  recordRobotLevelCleared,
  recordRobotLevelStarted
} from '../utils/RobotCoderSession'
import {
  RobotCoderProgressService,
  getRobotCoderProgressService
} from '../services/RobotCoderProgressService'
import { CardShell } from './cardshell/CardShell'
import { CardShellConfig } from './cardshell/CardShellTypes'
import { CardShellState } from './cardshell/CardShellState'
import { ServiceRegistry } from '../services/ServiceRegistry'
import {
  formatRobotCoderHeadBadge,
  robotArrowForDirection,
  robotCellKey,
  robotCellOffsetX,
  robotCellOffsetY,
  robotClearedHintText,
  robotCoderQuitDialogCopy,
  robotEditErrorText,
  robotFailureText
} from '../utils/RobotCoderUiLogic'

/** 对外结果载荷（与 RobotCoderResultPayload 同构） */
export interface RobotCoderResult {
  completed: boolean
  difficulty: number
  theme: string
  levels_played: number
  levels_cleared: number
  stars_total: number
  best_stars: number
  last_level_id: string
  last_level_stars: number
  last_runs: number
  last_tokens_used: number
  last_optimal_tokens: number
  next_level_id: string
  suggest_next_difficulty: number
}

const ROBOT_CELL_SIZE: number = 46
const ROBOT_CELL_GAP: number = 6

interface RobotBoardCellModel {
  key: string
  emoji: string
  bgColor: string
  borderColor: string
  hasEmoji: boolean
}

interface RobotBoardRowModel {
  key: string
  cells: RobotBoardCellModel[]
}

interface RobotBodyTokenModel {
  key: string
  label: string
  active: boolean
  bodyIndex: number
}

interface RobotProgramItemModel {
  key: string
  kind: string
  tokenIndex: number
  label: string
  active: boolean
  isLoop: boolean
  count: number
  loopBody: RobotBodyTokenModel[]
  loopTargeted: boolean
  loopBodyEmpty: boolean
}

@ComponentV2
export struct RobotCoderCard {
  @Param toolCall: ToolCall = new ToolCall()
  @Param isAnswered: boolean = false
  @Param answeredPayload: string = ''
  @Param largeSize: boolean = false
  @Event onAnswer: (toolCallId: string, answerJson: string) => void = () => {}
  @Event onRequestClose: () => void = () => {}

  @Local loading: boolean = true
  @Local difficulty: number = 1
  @Local themeId: string = 'space'
  @Local levelId: string = ''
  @Local level: RobotCoderLevel | null = null
  @Local program: RobotProgram = []
  @Local targetKind: RobotProgramTargetKind = 'main'
  @Local targetLoopIndex: number = -1
  @Local runs: number = 0
  @Local phase: string = 'playing'
  @Local robotRow: number = 0
  @Local robotCol: number = 0
  @Local robotDir: RobotDirection = 'E'
  @Local gemsCollected: number = 0
  @Local collectedGemKeys: string[] = []
  @Local activeTokenIndex: number = -1
  @Local activeBodyTokenIndex: number = -1
  @Local bannerText: string = ''
  @Local lastStars: number = 0
  @Local lastRuns: number = 0
  @Local lastTokensUsed: number = 0
  @Local lastOptimalTokens: number = 0
  @Local sessionStars: number = 0
  @Local nextLevelId: string = ''
  @Local shakeOffset: number = 0

  private requestedDifficulty: number = 1
  private themeSpec: RobotCoderThemeSpec = resolveRobotCoderTheme('space')
  private progress: RobotCoderProgressService = getRobotCoderProgressService()
  private session: RobotCoderSessionState = createRobotCoderSession(1, 'space')
  private shellState: CardShellState = new CardShellState()
  private submitted: boolean = false
  private disposed: boolean = false
  private frameTimerId: number = -1
  private shakeTimerId: number = -1

  aboutToAppear(): void {
    const validation: RobotCoderArgsValidation = validateRobotCoderArgs(this.toolCall.arguments)
    this.requestedDifficulty = validation.ok ? validation.difficulty : 1
    this.difficulty = this.requestedDifficulty
    this.themeSpec = resolveRobotCoderTheme(validation.ok ? validation.theme : 'space')
    this.themeId = this.themeSpec.id
    this.session = createRobotCoderSession(this.difficulty, this.themeSpec.id)
    this.loading = true
    this.initProgressAndLevel()
  }

  private initProgressAndLevel(): void {
    this.progress.ensureLoaded().then(() => {
      if (this.disposed) {
        return
      }
      this.loadInitialLevel()
    }).catch((_error: Object) => {
      if (this.disposed) {
        return
      }
      this.loadInitialLevel()
    })
  }

  private loadInitialLevel(): void {
    const levels: RobotCoderLevel[] = levelsOfRobotDifficulty(this.difficulty)
    if (levels.length === 0) {
      this.loading = false
      return
    }
    let firstId: string = this.progress.getFirstUnclearedLevelId(this.difficulty)
    if (firstId === '') {
      firstId = levels[0].id
    }
    this.loadLevel(firstId)
    this.loading = false
  }

  private loadLevel(levelId: string): void {
    const found: RobotCoderLevel | null = findRobotLevelById(levelId)
    const fallbackLevels: RobotCoderLevel[] = levelsOfRobotDifficulty(this.difficulty)
    let chosen: RobotCoderLevel | null = found
    if (chosen === null && fallbackLevels.length > 0) {
      chosen = fallbackLevels[0]
    }
    if (chosen === null) {
      return
    }
    this.level = chosen
    this.levelId = chosen.id
    this.program = []
    this.targetKind = 'main'
    this.targetLoopIndex = -1
    this.runs = 0
    this.phase = 'playing'
    this.bannerText = ''
    this.activeTokenIndex = -1
    this.activeBodyTokenIndex = -1
    this.lastStars = 0
    this.lastRuns = 0
    this.lastTokensUsed = 0
    this.lastOptimalTokens = 0
    this.resetRobotToStart()
    this.session = recordRobotLevelStarted(this.session, chosen.id)
    this.updateShellBadge()
    this.speak(chosen.gems.length > 0 ? this.themeSpec.goalLineWithGems : this.themeSpec.goalLineNoGems)
  }

  private resetRobotToStart(): void {
    const lv: RobotCoderLevel | null = this.level
    if (lv === null) {
      return
    }
    this.robotRow = lv.start.row
    this.robotCol = lv.start.col
    this.robotDir = lv.facing
    this.gemsCollected = 0
    this.collectedGemKeys = []
    this.clearShakeTimer()
    this.shakeOffset = 0
  }

  aboutToDisappear(): void {
    this.disposed = true
    this.clearFrameTimer()
    this.clearShakeTimer()
    try {
      ServiceRegistry.tts().stop()
    } catch (_error) {
      // TTS 未初始化时忽略
    }
    this.submitOnce()
  }

  // ─────────────────────────────────────────────────────
  // 编辑
  // ─────────────────────────────────────────────────────

  private canEdit(): boolean {
    return this.phase === 'playing' && this.level !== null
  }

  private canRun(): boolean {
    return this.phase === 'playing' && this.level !== null && this.program.length > 0
  }

  private currentTarget(): RobotProgramTarget {
    if (this.targetKind === 'loop') {
      return createLoopTarget(this.targetLoopIndex)
    }
    return createMainTarget()
  }

  private handleAppendOp(op: RobotSimpleOp): void {
    if (!this.canEdit()) {
      return
    }
    const lv: RobotCoderLevel | null = this.level
    if (lv === null) {
      return
    }
    const result: RobotProgramEditResult = appendSimpleOp(this.program, this.currentTarget(), op, lv)
    if (result.ok) {
      this.program = result.program
      this.bannerText = ''
      this.updateShellBadge()
    } else {
      this.bannerText = robotEditErrorText(result.error, lv.maxRepeat)
    }
  }

  private handleAddLoop(): void {
    if (!this.canEdit()) {
      return
    }
    const lv: RobotCoderLevel | null = this.level
    if (lv === null) {
      return
    }
    const result: RobotProgramEditResult = appendLoop(this.program, 3, lv)
    if (result.ok) {
      this.program = result.program
      this.targetKind = 'loop'
      this.targetLoopIndex = result.program.length - 1
      this.bannerText = ''
      this.updateShellBadge()
    } else {
      this.bannerText = robotEditErrorText(result.error, lv.maxRepeat)
    }
  }

  private handleSelectLoop(index: number): void {
    if (!this.canEdit()) {
      return
    }
    this.targetKind = 'loop'
    this.targetLoopIndex = index
  }

  private handleSelectMain(): void {
    if (!this.canEdit()) {
      return
    }
    this.targetKind = 'main'
    this.targetLoopIndex = -1
  }

  private handleDeleteMainToken(index: number): void {
    if (!this.canEdit()) {
      return
    }
    const result: RobotProgramEditResult = removeMainToken(this.program, index)
    if (result.ok) {
      this.program = result.program
      this.targetKind = 'main'
      this.targetLoopIndex = -1
      this.updateShellBadge()
    }
  }

  private handleDeleteLoop(index: number): void {
    if (!this.canEdit()) {
      return
    }
    const result: RobotProgramEditResult = removeLoop(this.program, index)
    if (result.ok) {
      this.program = result.program
      this.targetKind = 'main'
      this.targetLoopIndex = -1
      this.updateShellBadge()
    }
  }

  private handleDeleteLoopBody(loopIndex: number, bodyIndex: number): void {
    if (!this.canEdit()) {
      return
    }
    const result: RobotProgramEditResult = removeLoopBodyOp(this.program, loopIndex, bodyIndex)
    if (result.ok) {
      this.program = result.program
      this.updateShellBadge()
    }
  }

  private handleLoopCount(loopIndex: number, delta: number): void {
    if (!this.canEdit()) {
      return
    }
    const lv: RobotCoderLevel | null = this.level
    if (lv === null || loopIndex < 0 || loopIndex >= this.program.length) {
      return
    }
    const token: RobotToken = this.program[loopIndex]
    if (token.type !== 'repeat') {
      return
    }
    const node: RobotRepeatNode = token as RobotRepeatNode
    const result: RobotProgramEditResult = setLoopRepeatCount(
      this.program,
      loopIndex,
      node.count + delta,
      lv
    )
    if (result.ok) {
      this.program = result.program
      this.bannerText = ''
      this.targetKind = 'loop'
      this.targetLoopIndex = loopIndex
      this.updateShellBadge()
    } else {
      this.bannerText = robotEditErrorText(result.error, lv.maxRepeat)
    }
  }

  private handleClear(): void {
    if (!this.canEdit()) {
      return
    }
    this.program = clearProgram()
    this.targetKind = 'main'
    this.targetLoopIndex = -1
    this.activeTokenIndex = -1
    this.activeBodyTokenIndex = -1
    this.bannerText = ''
    this.resetRobotToStart()
    this.updateShellBadge()
  }

  // ─────────────────────────────────────────────────────
  // 运行
  // ─────────────────────────────────────────────────────

  private hasEmptyLoop(): boolean {
    for (let i = 0; i < this.program.length; i++) {
      const token: RobotToken = this.program[i]
      if (token.type === 'repeat') {
        const node: RobotRepeatNode = token as RobotRepeatNode
        if (node.body.length === 0) {
          return true
        }
      }
    }
    return false
  }

  private handleRun(): void {
    if (this.phase !== 'playing') {
      return
    }
    const lv: RobotCoderLevel | null = this.level
    if (lv === null || this.program.length === 0) {
      return
    }
    if (this.hasEmptyLoop()) {
      this.bannerText = '循环里还没有指令哦'
      return
    }
    this.runs += 1
    const result: RobotRunResult = runProgram(lv, this.program)
    this.resetRobotToStart()
    this.activeTokenIndex = -1
    this.activeBodyTokenIndex = -1
    this.bannerText = ''
    this.phase = 'running'
    this.clearFrameTimer()
    this.clearShakeTimer()
    this.shakeOffset = 0
    this.playFrames(result, 0)
  }

  private clearFrameTimer(): void {
    if (this.frameTimerId >= 0) {
      clearTimeout(this.frameTimerId)
      this.frameTimerId = -1
    }
  }

  private clearShakeTimer(): void {
    if (this.shakeTimerId >= 0) {
      clearTimeout(this.shakeTimerId)
      this.shakeTimerId = -1
    }
  }

  private triggerShake(): void {
    this.clearShakeTimer()
    this.shakeOffset = 4
    this.shakeTimerId = setTimeout(() => {
      this.shakeOffset = -4
      this.shakeTimerId = setTimeout(() => {
        this.shakeOffset = 0
        this.shakeTimerId = -1
      }, 90)
    }, 90)
  }

  private frameDuration(frame: RobotRunFrame): number {
    if (frame.event === 'hit_wall' || frame.event === 'out_of_bounds') {
      return 620
    }
    if (frame.event === 'turn_left' || frame.event === 'turn_right') {
      return 180
    }
    return 260
  }

  private applyFrame(frame: RobotRunFrame): void {
    this.activeTokenIndex = frame.tokenIndex
    this.activeBodyTokenIndex = frame.bodyTokenIndex
    this.robotDir = frame.dir
    if (frame.event === 'turn_left' || frame.event === 'turn_right') {
      return
    }
    this.robotRow = frame.row
    this.robotCol = frame.col
    this.gemsCollected = frame.gemsCollected
    if (frame.event === 'hit_wall' || frame.event === 'out_of_bounds') {
      this.triggerShake()
    }
    if (frame.event === 'collect') {
      const key: string = frame.row.toString() + '_' + frame.col.toString()
      if (this.collectedGemKeys.indexOf(key) < 0) {
        const next: string[] = []
        for (let i = 0; i < this.collectedGemKeys.length; i++) {
          next.push(this.collectedGemKeys[i])
        }
        next.push(key)
        this.collectedGemKeys = next
      }
    }
  }

  private playFrames(result: RobotRunResult, frameIndex: number): void {
    if (this.disposed) {
      return
    }
    if (frameIndex >= result.frames.length) {
      this.finishRun(result)
      return
    }
    const frame: RobotRunFrame = result.frames[frameIndex]
    this.applyFrame(frame)
    const duration: number = this.frameDuration(frame)
    this.frameTimerId = setTimeout(() => {
      this.frameTimerId = -1
      this.playFrames(result, frameIndex + 1)
    }, duration)
  }

  private finishRun(result: RobotRunResult): void {
    if (result.success) {
      this.handleLevelCleared()
    } else {
      this.handleRunFailed(result)
    }
  }

  private failureText(result: RobotRunResult): string {
    const lv: RobotCoderLevel | null = this.level
    if (lv === null) {
      return ''
    }
    const onGoalWithoutAllGems: boolean = result.finalRow === lv.goal.row &&
      result.finalCol === lv.goal.col && result.gemsCollected < result.gemsTotal
    return robotFailureText(result.reason, this.themeSpec.wallEmoji, onGoalWithoutAllGems)
  }

  private handleRunFailed(result: RobotRunResult): void {
    this.resetRobotToStart()
    this.activeTokenIndex = -1
    this.activeBodyTokenIndex = -1
    this.bannerText = this.failureText(result)
    this.phase = 'playing'
  }

  private praiseText(stars: number): string {
    if (stars >= 3) {
      return '太棒了！一次就对，还是最短程序！'
    }
    if (stars === 2) {
      return '通关啦！试试一次做对，或者用更短的指令'
    }
    return '通关啦！多练几次会更快'
  }

  private handleLevelCleared(): void {
    const lv: RobotCoderLevel | null = this.level
    if (lv === null) {
      return
    }
    const tokensUsed: number = tokenCount(this.program)
    const stars: number = computeRobotCoderStars(true, this.runs, tokensUsed, lv.optimalTokens)
    this.progress.recordStars(lv.id, stars)
    this.updateShellBadge()
    this.session = recordRobotLevelCleared(
      this.session, lv.id, stars, this.runs, tokensUsed, lv.optimalTokens
    )
    const allComplete: boolean = this.progress.isDifficultyComplete(this.difficulty)
    const payload: RobotCoderResultPayload = buildRobotCoderPayload(this.session, allComplete)
    this.lastStars = stars
    this.lastRuns = this.runs
    this.lastTokensUsed = tokensUsed
    this.lastOptimalTokens = lv.optimalTokens
    this.sessionStars = payload.stars_total
    this.nextLevelId = payload.next_level_id
    this.activeTokenIndex = -1
    this.activeBodyTokenIndex = -1
    this.phase = 'level_cleared'
    this.speak(this.praiseText(stars))
  }

  private handleNextLevel(): void {
    if (this.nextLevelId === '') {
      return
    }
    this.loadLevel(this.nextLevelId)
  }

  private handleFinish(): void {
    this.clearFrameTimer()
    this.clearShakeTimer()
    this.shellState.isFinished = true
    this.submitOnce()
    this.onRequestClose()
  }

  private handleGiveUp(): void {
    if (this.submitted) {
      this.onRequestClose()
      return
    }
    const copy = robotCoderQuitDialogCopy()
    AlertDialog.show({
      title: copy.title,
      message: copy.message,
      autoCancel: true,
      primaryButton: {
        value: copy.keepLabel,
        action: (): void => {}
      },
      secondaryButton: {
        value: copy.quitLabel,
        action: (): void => {
          this.clearFrameTimer()
          this.clearShakeTimer()
          this.shellState.isFinished = true
          this.submitOnce()
          this.onRequestClose()
        }
      }
    })
  }

  private submitOnce(): void {
    if (this.submitted) {
      return
    }
    this.submitted = true
    const allComplete: boolean = this.progress.isDifficultyComplete(this.difficulty)
    const payload: RobotCoderResultPayload = buildRobotCoderPayload(this.session, allComplete)
    this.onAnswer(this.toolCall.id, JSON.stringify(payload))
  }

  private speak(text: string): void {
    if (text === '' || this.disposed) {
      return
    }
    try {
      ServiceRegistry.tts().stop()
      ServiceRegistry.tts().speak(text, {
        onStart: () => {},
        onComplete: () => {},
        onError: (_error: string) => {}
      }, 0.9).catch((_e: Error) => {})
    } catch (_error) {
      // TTS 未初始化/不可用时安静降级
    }
  }

  // ─────────────────────────────────────────────────────
  // 视图模型
  // ─────────────────────────────────────────────────────

  private isDark(): boolean {
    return getAppUiState().isDarkMode
  }

  private updateShellBadge(): void {
    const lv: RobotCoderLevel | null = this.level
    const used: number = tokenCount(this.program)
    const maxTokens: number = lv !== null ? lv.maxTokens : 0
    const best: number = lv !== null ? this.progress.getBestStars(lv.id) : 0
    this.shellState.headBadge = formatRobotCoderHeadBadge(best, used, maxTokens)
  }

  private simpleOpLabel(op: RobotSimpleOp): string {
    if (op === 'forward') {
      return '⬆ 前进'
    }
    if (op === 'left') {
      return '↰ 左转'
    }
    return '↱ 右转'
  }

  private isWallCell(level: RobotCoderLevel, row: number, col: number): boolean {
    for (let i = 0; i < level.walls.length; i++) {
      if (level.walls[i].row === row && level.walls[i].col === col) {
        return true
      }
    }
    return false
  }

  private isGemCell(level: RobotCoderLevel, row: number, col: number): boolean {
    for (let i = 0; i < level.gems.length; i++) {
      if (level.gems[i].row === row && level.gems[i].col === col) {
        return true
      }
    }
    return false
  }

  private isGemCollected(row: number, col: number): boolean {
    const key: string = row.toString() + '_' + col.toString()
    return this.collectedGemKeys.indexOf(key) >= 0
  }

  private cellEmoji(row: number, col: number): string {
    const lv: RobotCoderLevel | null = this.level
    if (lv === null) {
      return ''
    }
    if (row === lv.goal.row && col === lv.goal.col) {
      return this.themeSpec.goalEmoji
    }
    if (this.isWallCell(lv, row, col)) {
      return this.themeSpec.wallEmoji
    }
    if (this.isGemCell(lv, row, col) && !this.isGemCollected(row, col)) {
      return this.themeSpec.gemEmoji
    }
    return ''
  }

  private buildBoardRows(): RobotBoardRowModel[] {
    const rows: RobotBoardRowModel[] = []
    const lv: RobotCoderLevel | null = this.level
    if (lv === null) {
      return rows
    }
    const dark: boolean = this.isDark()
    const cellColor: string = dark ? this.themeSpec.cellDark : this.themeSpec.cellLight
    const idleBorder: string = dark ? '#22FFFFFF' : '#14000000'
    for (let r = 0; r < lv.rows; r++) {
      const cells: RobotBoardCellModel[] = []
      for (let c = 0; c < lv.cols; c++) {
        const emoji: string = this.cellEmoji(r, c)
        const cell: RobotBoardCellModel = {
          key: robotCellKey(r, c, emoji),
          emoji: emoji,
          bgColor: cellColor,
          borderColor: idleBorder,
          hasEmoji: emoji !== ''
        }
        cells.push(cell)
      }
      const rowModel: RobotBoardRowModel = {
        key: 'rrow_' + r.toString(),
        cells: cells
      }
      rows.push(rowModel)
    }
    return rows
  }

  private boardPixelWidth(): number {
    const lv: RobotCoderLevel | null = this.level
    if (lv === null) {
      return 0
    }
    return lv.cols * ROBOT_CELL_SIZE + (lv.cols - 1) * ROBOT_CELL_GAP + 24
  }

  private boardPixelHeight(): number {
    const lv: RobotCoderLevel | null = this.level
    if (lv === null) {
      return 0
    }
    return lv.rows * ROBOT_CELL_SIZE + (lv.rows - 1) * ROBOT_CELL_GAP + 24
  }

  private robotTranslateX(): number {
    return robotCellOffsetX(this.robotCol, ROBOT_CELL_SIZE, ROBOT_CELL_GAP) + this.shakeOffset
  }

  private robotTranslateY(): number {
    return robotCellOffsetY(this.robotRow, ROBOT_CELL_SIZE, ROBOT_CELL_GAP)
  }

  private buildProgramItems(): RobotProgramItemModel[] {
    const items: RobotProgramItemModel[] = []
    for (let i = 0; i < this.program.length; i++) {
      const token: RobotToken = this.program[i]
      const active: boolean = this.activeTokenIndex === i
      if (token.type === 'repeat') {
        const node: RobotRepeatNode = token as RobotRepeatNode
        const bodyModels: RobotBodyTokenModel[] = []
        for (let b = 0; b < node.body.length; b++) {
          const bodyActive: boolean = active && this.activeBodyTokenIndex === b
          const label: string = this.simpleOpLabel(node.body[b])
          const bodyModel: RobotBodyTokenModel = {
            key: 'b_' + i.toString() + '_' + b.toString() + '_' + node.body[b] + '_' +
              (bodyActive ? 'a' : 'i'),
            label: label,
            active: bodyActive,
            bodyIndex: b
          }
          bodyModels.push(bodyModel)
        }
        const targeted: boolean = this.targetKind === 'loop' && this.targetLoopIndex === i
        const loopModel: RobotProgramItemModel = {
          key: 'loop_' + i.toString() + '_' + node.count.toString() + '_' +
            node.body.length.toString() + '_' + (active ? 'a' : 'i') + '_' +
            (targeted ? 't' : 'n'),
          kind: 'repeat',
          tokenIndex: i,
          label: '🔁 重复',
          active: active,
          isLoop: true,
          count: node.count,
          loopBody: bodyModels,
          loopTargeted: targeted,
          loopBodyEmpty: node.body.length === 0
        }
        items.push(loopModel)
      } else {
        const simple: RobotSimpleToken = token as RobotSimpleToken
        const simpleModel: RobotProgramItemModel = {
          key: 'simple_' + i.toString() + '_' + simple.type + '_' + (active ? 'a' : 'i'),
          kind: simple.type,
          tokenIndex: i,
          label: this.simpleOpLabel(simple.type),
          active: active,
          isLoop: false,
          count: 0,
          loopBody: [],
          loopTargeted: false,
          loopBodyEmpty: false
        }
        items.push(simpleModel)
      }
    }
    return items
  }

  private starsText(stars: number): string {
    let text: string = ''
    for (let i = 0; i < 3; i++) {
      text += i < stars ? '⭐' : '☆'
    }
    return text
  }

  private isLoopEnabled(): boolean {
    const lv: RobotCoderLevel | null = this.level
    return lv !== null && lv.loopEnabled
  }

  private levelSubtitle(): string {
    const lv: RobotCoderLevel | null = this.level
    if (this.loading || lv === null) {
      return '正在准备关卡…'
    }
    return this.themeSpec.label + ' · 难度 ' + this.difficulty.toString() + ' · 第 ' +
      lv.index.toString() + '/8 关'
  }

  // ─────────────────────────────────────────────────────
  // CardShell 配置与布局
  // ─────────────────────────────────────────────────────

  private shellConfig(): CardShellConfig {
    return {
      title: '机器人编程',
      subtitle: this.levelSubtitle(),
      icon: $r('sys.symbol.dot_grid_2x2'),
      stem: '',
      hasAudio: false,
      usesConfirm: false,
      feedbackTitleCorrect: '机器人走到星星啦！',
      correctAnswerLabel: '',
      feedbackAboveSlot: true,
      usesGiveUp: true,
      giveUpLabel: '不玩了'
    }
  }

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
      } else if (this.phase === 'level_cleared') {
        this.LevelClearedPanel()
      } else {
        this.GamePanel()
      }
    }
  }

  @Builder
  LoadingPanel() {
    Column({ space: 10 }) {
      Text('正在准备关卡…')
        .fontSize(14)
        .fontColor($r('app.color.text_secondary'))
    }
    .width('100%')
    .padding(24)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  GamePanel() {
    Scroll() {
      Column({ space: 10 }) {
        this.BoardArea()
        if (this.bannerText !== '') {
          this.BannerArea()
        }
        this.ProgramArea()
        this.PaletteArea()
        this.RunBar()
      }
      .width('100%')
      .padding({ bottom: 12 })
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .scrollBar(BarState.Off)
  }

  @Builder
  BoardArea() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column({ space: ROBOT_CELL_GAP }) {
        ForEach(this.buildBoardRows(), (row: RobotBoardRowModel) => {
          Row({ space: ROBOT_CELL_GAP }) {
            ForEach(row.cells, (cell: RobotBoardCellModel) => {
              Column() {
                if (cell.hasEmoji) {
                  Text(cell.emoji)
                    .fontSize(26)
                } else {
                  Text('·')
                    .fontSize(10)
                    .fontColor($r('app.color.text_tertiary'))
                }
              }
              .width(ROBOT_CELL_SIZE)
              .height(ROBOT_CELL_SIZE)
              .borderRadius(10)
              .backgroundColor(cell.bgColor)
              .border({ width: 1, color: cell.borderColor })
              .justifyContent(FlexAlign.Center)
              .alignItems(HorizontalAlign.Center)
            }, (cell: RobotBoardCellModel) => cell.key)
          }
        }, (row: RobotBoardRowModel) => row.key)
      }
      // 机器人叠加层：只做 translate 动画，底层网格不重建
      Column({ space: 1 }) {
        Text(this.themeSpec.robotEmoji)
          .fontSize(26)
        Text(robotArrowForDirection(this.robotDir))
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.themeSpec.accent)
      }
      .width(ROBOT_CELL_SIZE)
      .height(ROBOT_CELL_SIZE)
      .borderRadius(10)
      .backgroundColor(withColorAlpha(this.themeSpec.accent, '30'))
      .border({ width: 2, color: this.themeSpec.accent })
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .translate({ x: this.robotTranslateX(), y: this.robotTranslateY() })
      .animation({ duration: 240, curve: Curve.EaseOut })
    }
    .width(this.boardPixelWidth())
    .height(this.boardPixelHeight())
    .padding(12)
    .borderRadius(16)
    .backgroundColor(this.isDark() ? this.themeSpec.backgroundDark : this.themeSpec.backgroundLight)
  }

  @Builder
  BannerArea() {
    Row() {
      Text(this.bannerText)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor('#B45309')
        .lineHeight(18)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 8, bottom: 8 })
    .borderRadius(12)
    .backgroundColor(withColorAlpha('#F59E0B', '1F'))
    .border({ width: 1, color: withColorAlpha('#F59E0B', '55') })
  }

  @Builder
  ProgramArea() {
    Column({ space: 6 }) {
      Row() {
        Text('程序')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
        Blank()
        Text('主程序')
          .fontSize(12)
          .fontColor(this.targetKind === 'main' ? this.themeSpec.accent : $r('app.color.text_tertiary'))
          .fontWeight(this.targetKind === 'main' ? FontWeight.Bold : FontWeight.Normal)
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .borderRadius(10)
          .backgroundColor(this.targetKind === 'main' ?
            withColorAlpha(this.themeSpec.accent, '1F') : withColorAlpha('#000000', '00'))
          .onClick(() => {
            this.handleSelectMain()
          })
      }
      .width('100%')

      Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
        ForEach(this.buildProgramItems(), (item: RobotProgramItemModel) => {
          if (item.isLoop) {
            this.LoopTokenCard(item)
          } else {
            this.SimpleTokenPill(item)
          }
        }, (item: RobotProgramItemModel) => item.key)
        if (this.program.length === 0) {
          Text('点下面的指令，拼出机器人的路线吧')
            .fontSize(12)
            .fontColor($r('app.color.text_tertiary'))
            .padding({ top: 6, bottom: 6 })
        }
      }
      .width('100%')
      .padding(8)
      .borderRadius(12)
      .backgroundColor(this.isDark() ? '#141A28' : '#F7F8FC')
      .border({ width: 1, color: $r('app.color.divider') })
    }
    .width('100%')
  }

  @Builder
  SimpleTokenPill(item: RobotProgramItemModel) {
    Row({ space: 4 }) {
      Text(item.label)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
      Text('✕')
        .fontSize(12)
        .fontColor($r('app.color.text_tertiary'))
        .padding({ left: 4, right: 4, top: 2, bottom: 2 })
        .onClick(() => {
          this.handleDeleteMainToken(item.tokenIndex)
        })
    }
    .padding({ left: 10, right: 6, top: 6, bottom: 6 })
    .margin(3)
    .borderRadius(12)
    .backgroundColor(item.active ?
      withColorAlpha(this.themeSpec.accent, '40') : withColorAlpha(this.themeSpec.accent, '14'))
    .border({ width: item.active ? 2 : 1, color: item.active ? this.themeSpec.accent :
      withColorAlpha(this.themeSpec.accent, '33') })
  }

  @Builder
  LoopTokenCard(item: RobotProgramItemModel) {
    Column({ space: 4 }) {
      Row({ space: 6 }) {
        Text('🔁 重复')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
        Text('−')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.themeSpec.accent)
          .width(26)
          .height(26)
          .textAlign(TextAlign.Center)
          .borderRadius(13)
          .backgroundColor(withColorAlpha(this.themeSpec.accent, '1A'))
          .onClick(() => {
            this.handleLoopCount(item.tokenIndex, -1)
          })
        Text(item.count.toString())
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Text('＋')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.themeSpec.accent)
          .width(26)
          .height(26)
          .textAlign(TextAlign.Center)
          .borderRadius(13)
          .backgroundColor(withColorAlpha(this.themeSpec.accent, '1A'))
          .onClick(() => {
            this.handleLoopCount(item.tokenIndex, 1)
          })
        Text('次')
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
        Blank()
        Text('✕')
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
          .padding({ left: 4, right: 4, top: 2, bottom: 2 })
          .onClick(() => {
            this.handleDeleteLoop(item.tokenIndex)
          })
      }
      .width('100%')

      Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
        ForEach(item.loopBody, (body: RobotBodyTokenModel) => {
          Row({ space: 2 }) {
            Text(body.label)
              .fontSize(12)
              .fontColor($r('app.color.text_primary'))
            Text('✕')
              .fontSize(11)
              .fontColor($r('app.color.text_tertiary'))
              .onClick(() => {
                this.handleDeleteLoopBody(item.tokenIndex, body.bodyIndex)
              })
          }
          .padding({ left: 6, right: 4, top: 4, bottom: 4 })
          .borderRadius(8)
          .backgroundColor(body.active ?
            withColorAlpha(this.themeSpec.accent, '40') : withColorAlpha(this.themeSpec.accent, '14'))
        }, (body: RobotBodyTokenModel) => body.key)
        if (item.loopBodyEmpty) {
          Text('＋ 点这里往循环里加指令')
            .fontSize(12)
            .fontColor(this.themeSpec.accent)
            .padding({ left: 4, right: 4, top: 4, bottom: 4 })
        }
      }
      .width('100%')
    }
    .padding(8)
    .margin(3)
    .borderRadius(12)
    .backgroundColor(item.loopTargeted ?
      withColorAlpha(this.themeSpec.accent, '22') : withColorAlpha(this.themeSpec.accent, '0D'))
    .border({
      width: item.loopTargeted || item.active ? 2 : 1,
      color: item.loopTargeted || item.active ? this.themeSpec.accent :
        withColorAlpha(this.themeSpec.accent, '33')
    })
    .onClick(() => {
      this.handleSelectLoop(item.tokenIndex)
    })
  }

  @Builder
  PaletteArea() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Button('⬆ 前进')
          .height(56)
          .layoutWeight(1)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .backgroundColor(this.themeSpec.accent)
          .fontColor(Color.White)
          .enabled(this.canEdit())
          .onClick(() => {
            this.handleAppendOp('forward')
          })
        Button('↰ 左转')
          .height(56)
          .layoutWeight(1)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .backgroundColor(withColorAlpha(this.themeSpec.accent, 'D9'))
          .fontColor(Color.White)
          .enabled(this.canEdit())
          .onClick(() => {
            this.handleAppendOp('left')
          })
        Button('↱ 右转')
          .height(56)
          .layoutWeight(1)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .backgroundColor(withColorAlpha(this.themeSpec.accent, 'D9'))
          .fontColor(Color.White)
          .enabled(this.canEdit())
          .onClick(() => {
            this.handleAppendOp('right')
          })
      }
      .width('100%')

      if (this.isLoopEnabled()) {
        Button('🔁 重复 3 次')
          .height(48)
          .width('100%')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .backgroundColor(withColorAlpha(this.themeSpec.accent, '26'))
          .fontColor(this.themeSpec.accent)
          .enabled(this.canEdit())
          .onClick(() => {
            this.handleAddLoop()
          })
      }
    }
    .width('100%')
  }

  @Builder
  RunBar() {
    Row({ space: 10 }) {
      Button(this.phase === 'running' ? '运行中…' : '▶ 运行')
        .height(52)
        .layoutWeight(2)
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .backgroundColor('#22C55E')
        .fontColor(Color.White)
        .enabled(this.canRun())
        .onClick(() => {
          this.handleRun()
        })
      Button('↺ 清空')
        .height(52)
        .layoutWeight(1)
        .fontSize(15)
        .backgroundColor($r('app.color.surface'))
        .fontColor($r('app.color.text_secondary'))
        .enabled(this.canEdit())
        .onClick(() => {
          this.handleClear()
        })
    }
    .width('100%')
  }

  @Builder
  LevelClearedPanel() {
    Column({ space: 14 }) {
      Text('🎉 通关啦！')
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
      Text(this.starsText(this.lastStars))
        .fontSize(30)
        .transition(TransitionEffect.scale({ x: 0.3, y: 0.3 })
          .combine(TransitionEffect.OPACITY)
          .animation({ duration: 380, curve: Curve.EaseOut }))
      Text(robotClearedHintText(this.lastRuns, this.lastTokensUsed, this.lastOptimalTokens))
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_secondary'))
        .textAlign(TextAlign.Center)
      Text('本次已经获得 ' + this.sessionStars.toString() + ' 颗星')
        .fontSize(13)
        .fontColor($r('app.color.text_tertiary'))
      if (this.nextLevelId !== '') {
        Button('下一关')
          .height(50)
          .width('100%')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .backgroundColor(this.themeSpec.accent)
          .fontColor(Color.White)
          .onClick(() => {
            this.handleNextLevel()
          })
      } else {
        Text('这一档全部通关啦！')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.themeSpec.accent)
      }
      Button('玩够了')
        .height(46)
        .width('100%')
        .fontSize(15)
        .backgroundColor(withColorAlpha(this.themeSpec.accent, '1F'))
        .fontColor(this.themeSpec.accent)
        .onClick(() => {
          this.handleFinish()
        })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 20, bottom: 20 })
    .alignItems(HorizontalAlign.Center)
  }
}
