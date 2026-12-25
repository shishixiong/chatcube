import {
  AttachmentType,
  MessageAttachment,
  ModelProvider,
  ToolApprovalPolicy,
  ToolCall,
  ToolPermissionLevel,
  ToolResult,
  ToolSourceType
} from '../models/ChatModels'
import common from '@ohos.app.ability.common'
import { ChinaMapData, ChinaProvince, findProvinceByRef, getCachedChinaMapData, loadChinaMapData } from '../utils/ChinaMapData'
import { validateMapCardArgs, validateMapQuizArgs } from '../utils/MapToolValidation'
import { validateMapPuzzleArgs } from '../utils/MapPuzzleValidation'
import { validateRoomEnglishArgs } from '../utils/RoomEnglishValidation'
import { validateCityEnglishArgs } from '../utils/CityEnglishValidation'
import { validateMusicEarArgs } from '../utils/MusicEarValidation'
import { validateChainFactoryArgs, ChainFactoryArgsValidation } from '../utils/ChainFactoryValidation'
import { validateWhackAMoleArgs } from '../utils/WhackAMoleValidation'
import { validateBubbleShooterArgs, BubbleShooterArgsValidation } from '../utils/BubbleShooterValidation'
import { validateRobotCoderArgs, RobotCoderArgsValidation } from '../utils/RobotCoderValidation'
import { validateEnglishRoleplayArgs } from '../utils/RoleplayValidation'
import { validateFarmEnglishArgs } from '../utils/FarmEnglishValidation'
import { validateAirportEnglishArgs } from '../utils/AirportEnglishValidation'
import { validateChristmasEnglishArgs } from '../utils/ChristmasEnglishValidation'
import { validateCozyFarmEnglishArgs } from '../utils/CozyFarmEnglishValidation'
import { validateConstructionSiteEnglishArgs } from '../utils/ConstructionSiteEnglishValidation'
import { validateNumberBlocksArgs } from '../utils/NumberBlocksValidation'
import { getToolRegistry, RegisteredTool, ToolRegistry } from './ToolRegistry'
import {
  ASK_USER_TOOL_ID,
  LEGACY_WEB_SEARCH_TOOL_ID,
  SCRAPE_WEB_TOOL_ID,
  SEARCH_WEB_TOOL_ID,
  MATH_QUIZ_TOOL_ID,
  ENGLISH_QUIZ_TOOL_ID,
  NUMBER_PUZZLE_TOOL_ID,
  HANDWRITING_PRACTICE_TOOL_ID,
  CATEGORIZATION_TOOL_ID,
  VERTICAL_MATH_TOOL_ID,
  MAZE_TOOL_ID,
  SUDOKU_TOOL_ID,
  PICTURE_VOCAB_TOOL_ID,
  LISTENING_QUIZ_TOOL_ID,
  PINYIN_QUIZ_TOOL_ID,
  MATCHING_PAIRS_TOOL_ID,
  MEMORY_MATCH_TOOL_ID,
  SNAKE_GAME_TOOL_ID,
  MUSIC_EAR_TOOL_ID,
  MATH_TEACH_TOOL_ID,
  HANZI_CARD_TOOL_ID,
  PINYIN_CARD_TOOL_ID,
  PICTURE_TALK_TOOL_ID,
  CHINESE_QUIZ_TOOL_ID,
  isAskUserFunctionName,
  isMathQuizFunctionName,
  isMathTeachFunctionName,
  isEnglishQuizFunctionName,
  isHuarongdaoFunctionName,
  isNumberPuzzleFunctionName,
  isHandwritingPracticeFunctionName,
  isCategorizationFunctionName,
  isVerticalMathFunctionName,
  isMazeFunctionName,
  isSudokuFunctionName,
  isPictureVocabFunctionName,
  isListeningQuizFunctionName,
  isPinyinQuizFunctionName,
  isMatchingPairsFunctionName,
  isMemoryMatchFunctionName,
  isSnakeGameFunctionName,
  isMusicEarFunctionName,
  isChainFactoryFunctionName,
  CHAIN_FACTORY_TOOL_ID,
  isWhackAMoleFunctionName,
  WHACK_A_MOLE_TOOL_ID,
  isBubbleShooterFunctionName,
  BUBBLE_SHOOTER_TOOL_ID,
  isRobotCoderFunctionName,
  ROBOT_CODER_TOOL_ID,
  isHanziCardFunctionName,
  isPinyinCardFunctionName,
  isPictureTalkFunctionName,
  isChineseQuizFunctionName,
  isMapCardFunctionName,
  isRoomEnglishFunctionName,
  isCityEnglishFunctionName,
  isFarmEnglishFunctionName,
  isAirportEnglishFunctionName,
  isChristmasEnglishFunctionName,
  isNumberBlocksFunctionName,
  isMapQuizFunctionName,
  isMapPuzzleFunctionName,
  MAP_CARD_TOOL_ID,
  MAP_QUIZ_TOOL_ID,
  MAP_PUZZLE_TOOL_ID,
  ROOM_ENGLISH_TOOL_ID,
  CITY_ENGLISH_TOOL_ID,
  FARM_ENGLISH_TOOL_ID,
  AIRPORT_ENGLISH_TOOL_ID,
  CHRISTMAS_ENGLISH_TOOL_ID,
  COZY_FARM_ENGLISH_TOOL_ID,
  CONSTRUCTION_SITE_ENGLISH_TOOL_ID,
  NUMBER_BLOCKS_TOOL_ID,
  PLAY_CARTOON_TOOL_ID,
  isScrapeWebFunctionName,
  isSearchWebFunctionName,
  isGrantStarFunctionName,
  isPlayCartoonFunctionName,
  isCozyFarmEnglishFunctionName,
  isConstructionSiteEnglishFunctionName,
  isEnglishRoleplayFunctionName,
  ENGLISH_ROLEPLAY_TOOL_ID
} from '../utils/SearchToolIdentityUtils'
import { AppStorageKeys } from '../config/AppStorageKeys'
import { setAppUiStateValue } from '../state/AppUiState'
import { getImageIndexService, ImageIndexService } from './ImageIndexService'
import { getCartoonLibraryService } from './CartoonLibraryService'
import { getCartoonWatchService } from './CartoonWatchService'
import { CartoonAvailableItem, CartoonQuotaSnapshot } from '../models/CartoonModels'
import { ImageSource } from '../models/ImageIndexModels'
import { generateMaze, getGridDimensions, getGridSizeLabel, getMazeExtras, getCarrotCount } from '../utils/MazeGame'
import type { MazeDimensions, MazeExtras, MazeDifficulty } from '../utils/MazeGame'
import { generateSudoku, getDifficultyConfig } from '../utils/SudokuGenerator'
import { validateAndNormalizeCategorization } from '../utils/CategorizationValidation'
import { validateMathQuizArgs } from '../utils/MathQuizValidation'
import { normalizeExpressionText } from '../utils/MathQuizGame'
import { getMathQuizHistoryService } from './MathQuizHistoryService'
import type { MathQuizProgressHint } from '../models/MathQuizProgressionModels'
import { validateMathTeachArgs, MathTeachValidationResult } from '../utils/MathTeachValidation'
import { validateEnglishQuizArgs } from '../utils/EnglishQuizValidation'
import { findLocalVocabEntry, findLocalVocabEntryForMode } from '../utils/LocalVocabCatalog'
import { validatePictureVocabArgs } from '../utils/PictureVocabValidation'
import { validateListeningQuizArgs } from '../utils/ListeningQuizValidation'
import { validatePinyinQuizArgs } from '../utils/PinyinQuizValidation'
import { validateHanziCardArgs } from '../utils/HanziCardValidation'
import { validatePinyinCardArgs } from '../utils/PinyinCardValidation'
import { validatePictureTalkArgs } from '../utils/PictureTalkValidation'
import { validateChineseQuizArgs } from '../utils/ChineseQuizValidation'
import { validateAndNormalizeMatchingPairs } from '../utils/MatchingPairsGame'
import { ServiceRegistry } from './ServiceRegistry'
import { modelSupportsVision } from './registry/ModelAbilityRegistry'
import { RequestMessage, AIApiConfig } from './AIApiService'
import { getProviderViewModel } from '../viewmodels/ProviderViewModel'
import { getEffectiveApiKey } from '../config/PresetProviders'
import { getStarRewardService } from './StarRewardService'
import { getChildProfileService } from './ChildProfileService'
import { StarActivityType } from '../models/StarEventModels'
import { getLearningLedgerService } from './LearningLedgerService'
import {
  extractLedgerItemsFromTool,
  extractLedgerAnswerItems,
  normalizeItemKey,
  GeoLedgerResolver
} from '../utils/LedgerExtractUtils'
import { LedgerRecord } from '../models/LearningLedgerModels'
import { parsePurpose, buildRepeatBlockedMessage } from '../utils/VocabRepeatValidation'


// 取消检查回调类型
type CancelCheckCallback = () => boolean
export type PendingToolInteractionChangeCallback = () => void

export enum PendingToolInteractionKind {
  APPROVAL = 'approval',
  ASK_USER = 'ask_user'
}

export class ToolExecutionContext {
  sessionId: string
  sessionTitle: string

  constructor(sessionId: string = '', sessionTitle: string = '') {
    this.sessionId = sessionId
    this.sessionTitle = sessionTitle
  }
}

// 待确认/待答复的工具交互快照。
//
// 注意:
// - 这些快照只存在内存里 (pendingApprovals / pendingAnswers Map)。
// - App 进程被系统杀死或主动 kill 后, 内存里的 Promise resolver 与 HTTP 流都会一起丢失,
//   下次冷启动只能依赖 ChatPage.fixInconsistentState + RUNNING_CHAT_TASK_COUNT 把残留的
//   isGenerating / isSearching 状态重置, 从用户视角等同于"任务中断"。
// - 不要试图用 Preferences 持久化这里的 resolver, resolver 跨进程没有意义。
// - sourceType / permissionLevel 之所以写成 string 而不是 enum, 是因为 ChatModels.ToolCall /
//   ToolConfig 里这两个字段就是 string 类型(历史选择, 整改要触及全工程, 这里跟随上游)。
//   通过 ToolSourceType / ToolPermissionLevel 比较时仍然是字符串相等, 不影响语义。
export class PendingToolInteractionSnapshot {
  id: string = ''
  kind: PendingToolInteractionKind = PendingToolInteractionKind.APPROVAL
  sessionId: string = ''
  sessionTitle: string = ''
  toolId: string = ''
  toolName: string = ''
  sourceLabel: string = ''
  sourceType: string = ToolSourceType.BUILTIN
  sourceId: string = ''
  permissionLevel: string = ToolPermissionLevel.READ
  argumentsJson: string = ''
  createdAt: number = 0
}

// 工具结果是否被取消的语义化判定结果, 取代裸 JSON 检查。
export class CancelledToolResultInfo {
  cancelled: boolean = false
  // 取消时希望透传给用户的简短文案, 取消标志为 false 时无意义。
  reason: string = ''
}

// 解析单条 ToolResult 是否被取消, 取消时同时透出原因字符串。
//
// 之前是用 `content.includes('"cancelled":true')` 这种字符串子串匹配, 模型把 cancelled 拼到
// 普通业务字段里就会误判。这里改走 JSON.parse + Object 索引访问, 失败时按"未取消"处理。
export function isCancelledToolResult(result: ToolResult): CancelledToolResultInfo {
  const info = new CancelledToolResultInfo()
  const content = result.content.trim()
  if (content === '') {
    return info
  }
  let parsed: Object | null = null
  try {
    parsed = JSON.parse(content) as Object
  } catch (_error) {
    return info
  }
  if (parsed === null || typeof parsed !== 'object') {
    return info
  }
  const record = parsed as Record<string, Object>
  const cancelledRaw = record['cancelled']
  if (cancelledRaw !== true) {
    return info
  }
  info.cancelled = true
  const errorRaw = record['error']
  if (typeof errorRaw === 'string') {
    info.reason = (errorRaw as string).trim()
  }
  return info
}

class PendingToolApprovalRuntime {
  snapshot: PendingToolInteractionSnapshot
  resolve: (approved: boolean) => void

  constructor(snapshot: PendingToolInteractionSnapshot, resolve: (approved: boolean) => void) {
    this.snapshot = snapshot
    this.resolve = resolve
  }
}

class PendingToolAnswerRuntime {
  snapshot: PendingToolInteractionSnapshot
  resolve: (answerJson: string | null) => void

  constructor(snapshot: PendingToolInteractionSnapshot, resolve: (answerJson: string | null) => void) {
    this.snapshot = snapshot
    this.resolve = resolve
  }
}

// 工具执行服务 - 负责执行工具调用
export class ToolExecutionService {
  private static instance: ToolExecutionService | null = null
  private registry: ToolRegistry
  // UIAbilityContext（EntryAbility.onCreate 注入，供 map 工具读 rawfile 地图数据）
  private appContext: common.UIAbilityContext | null = null
  // 当前取消检查回调
  private cancelCheckCallback: CancelCheckCallback | null = null
  private pendingApprovals: Map<string, PendingToolApprovalRuntime> = new Map()
  private pendingAnswers: Map<string, PendingToolAnswerRuntime> = new Map()
  private pendingInteractionChangeCallbacks: PendingToolInteractionChangeCallback[] = []

  private constructor() {
    this.registry = getToolRegistry()
  }

  // 注入 UIAbilityContext（镜像 ShareService.init / PreferencesService.initialize 模式）
  init(context: common.UIAbilityContext): void {
    this.appContext = context
  }

  static getInstance(): ToolExecutionService {
    if (ToolExecutionService.instance === null) {
      ToolExecutionService.instance = new ToolExecutionService()
    }
    return ToolExecutionService.instance
  }

  // 设置取消检查回调
  setCancelCheckCallback(callback: CancelCheckCallback | null): void {
    this.cancelCheckCallback = callback
  }

  // 清除取消检查回调
  clearCancelCheckCallback(): void {
    this.cancelCheckCallback = null
  }

  // 检查是否已取消
  private isCancelled(): boolean {
    if (this.cancelCheckCallback !== null) {
      return this.cancelCheckCallback()
    }
    return false
  }

  private publishPendingInteractionChanged(): void {
    setAppUiStateValue(AppStorageKeys.PENDING_TOOL_INTERACTION_TICK, Date.now())
    const callbacks = this.pendingInteractionChangeCallbacks.slice()
    for (let i = 0; i < callbacks.length; i++) {
      callbacks[i]()
    }
  }

  addPendingInteractionChangeCallback(callback: PendingToolInteractionChangeCallback): () => void {
    this.pendingInteractionChangeCallbacks.push(callback)
    return (): void => {
      const index = this.pendingInteractionChangeCallbacks.indexOf(callback)
      if (index >= 0) {
        this.pendingInteractionChangeCallbacks.splice(index, 1)
      }
    }
  }

  private clonePendingSnapshot(snapshot: PendingToolInteractionSnapshot): PendingToolInteractionSnapshot {
    const cloned = new PendingToolInteractionSnapshot()
    cloned.id = snapshot.id
    cloned.kind = snapshot.kind
    cloned.sessionId = snapshot.sessionId
    cloned.sessionTitle = snapshot.sessionTitle
    cloned.toolId = snapshot.toolId
    cloned.toolName = snapshot.toolName
    cloned.sourceLabel = snapshot.sourceLabel
    cloned.sourceType = snapshot.sourceType
    cloned.sourceId = snapshot.sourceId
    cloned.permissionLevel = snapshot.permissionLevel
    cloned.argumentsJson = snapshot.argumentsJson
    cloned.createdAt = snapshot.createdAt
    return cloned
  }

  private buildApprovalSnapshot(
    toolCall: ToolCall,
    tool: RegisteredTool,
    context: ToolExecutionContext
  ): PendingToolInteractionSnapshot {
    const snapshot = new PendingToolInteractionSnapshot()
    snapshot.id = toolCall.id
    snapshot.kind = PendingToolInteractionKind.APPROVAL
    snapshot.sessionId = context.sessionId
    snapshot.sessionTitle = context.sessionTitle
    snapshot.toolId = tool.config.id
    snapshot.toolName = tool.config.name
    snapshot.sourceLabel = tool.config.sourceLabel
    snapshot.sourceType = tool.config.sourceType
    snapshot.sourceId = tool.config.sourceId
    snapshot.permissionLevel = tool.config.permissionLevel
    snapshot.argumentsJson = toolCall.arguments
    snapshot.createdAt = Date.now()
    return snapshot
  }

  private buildAskUserSnapshot(toolCall: ToolCall, context: ToolExecutionContext): PendingToolInteractionSnapshot {
    const snapshot = new PendingToolInteractionSnapshot()
    snapshot.id = toolCall.id
    snapshot.kind = PendingToolInteractionKind.ASK_USER
    snapshot.sessionId = context.sessionId
    snapshot.sessionTitle = context.sessionTitle
    snapshot.toolId = ASK_USER_TOOL_ID
    snapshot.toolName = toolCall.displayName
    snapshot.sourceLabel = toolCall.sourceLabel
    snapshot.sourceType = toolCall.sourceType
    snapshot.sourceId = ''
    snapshot.permissionLevel = toolCall.permissionLevel
    snapshot.argumentsJson = toolCall.arguments
    snapshot.createdAt = Date.now()
    return snapshot
  }

  getPendingInteractionForSession(sessionId: string): PendingToolInteractionSnapshot | null {
    if (sessionId === '') {
      return null
    }
    let found: PendingToolInteractionSnapshot | null = null
    this.pendingApprovals.forEach((runtime: PendingToolApprovalRuntime) => {
      if (found === null && runtime.snapshot.sessionId === sessionId) {
        found = this.clonePendingSnapshot(runtime.snapshot)
      }
    })
    if (found !== null) {
      return found
    }
    this.pendingAnswers.forEach((runtime: PendingToolAnswerRuntime) => {
      if (found === null && runtime.snapshot.sessionId === sessionId) {
        found = this.clonePendingSnapshot(runtime.snapshot)
      }
    })
    return found
  }

  getFirstPendingInteraction(): PendingToolInteractionSnapshot | null {
    const snapshots = this.getPendingInteractions()
    return snapshots.length > 0 ? snapshots[0] : null
  }

  getPendingInteractions(): PendingToolInteractionSnapshot[] {
    const interactions: PendingToolInteractionSnapshot[] = []
    this.pendingApprovals.forEach((runtime: PendingToolApprovalRuntime) => {
      interactions.push(this.clonePendingSnapshot(runtime.snapshot))
    })
    this.pendingAnswers.forEach((runtime: PendingToolAnswerRuntime) => {
      interactions.push(this.clonePendingSnapshot(runtime.snapshot))
    })
    return interactions
  }

  hasPendingInteractionForSession(sessionId: string): boolean {
    return this.getPendingInteractionForSession(sessionId) !== null
  }

  resolvePendingApproval(toolCallId: string, approved: boolean): boolean {
    const runtime = this.pendingApprovals.get(toolCallId)
    if (runtime === undefined) {
      return false
    }
    this.pendingApprovals.delete(toolCallId)
    runtime.resolve(approved)
    this.publishPendingInteractionChanged()
    return true
  }

  resolvePendingAnswer(toolCallId: string, answerJson: string | null): boolean {
    const runtime = this.pendingAnswers.get(toolCallId)
    if (runtime === undefined) {
      return false
    }
    this.pendingAnswers.delete(toolCallId)
    runtime.resolve(answerJson)
    this.publishPendingInteractionChanged()
    return true
  }

  cancelPendingInteractionsForSession(sessionId: string): void {
    if (sessionId === '') {
      return
    }
    const approvalIds: string[] = []
    this.pendingApprovals.forEach((runtime: PendingToolApprovalRuntime, key: string) => {
      if (runtime.snapshot.sessionId === sessionId) {
        approvalIds.push(key)
      }
    })
    for (let i = 0; i < approvalIds.length; i++) {
      this.resolvePendingApproval(approvalIds[i], false)
    }

    const answerIds: string[] = []
    this.pendingAnswers.forEach((runtime: PendingToolAnswerRuntime, key: string) => {
      if (runtime.snapshot.sessionId === sessionId) {
        answerIds.push(key)
      }
    })
    for (let i = 0; i < answerIds.length; i++) {
      this.resolvePendingAnswer(answerIds[i], null)
    }
  }

  // 全局拒绝并清空所有 pending 工具交互。
  // 仅在 ChatViewModel.stopGeneration() 全局停止路径里调用, 与逐 session 调用相比少一次
  // 通过 activeRequests 反推 sessionId 的间接路径, 也避免漏掉 activeRequests 已被清空但
  // pending 还在的边界场景。
  cancelAllPendingInteractions(): void {
    const approvalIds: string[] = []
    this.pendingApprovals.forEach((_runtime: PendingToolApprovalRuntime, key: string) => {
      approvalIds.push(key)
    })
    for (let i = 0; i < approvalIds.length; i++) {
      this.resolvePendingApproval(approvalIds[i], false)
    }

    const answerIds: string[] = []
    this.pendingAnswers.forEach((_runtime: PendingToolAnswerRuntime, key: string) => {
      answerIds.push(key)
    })
    for (let i = 0; i < answerIds.length; i++) {
      this.resolvePendingAnswer(answerIds[i], null)
    }
  }

  private normalizeFunctionName(functionName: string): string {
    const rawName = functionName as string | null | undefined
    if (rawName === undefined || rawName === null) {
      return ''
    }
    return rawName.trim()
  }

  private resolveToolId(functionName: string): string | undefined {
    if (functionName !== '') {
      const direct = this.registry.getToolIdByFunctionName(functionName)
      if (direct !== undefined) {
        return direct
      }
    }

    if (isScrapeWebFunctionName(functionName) && this.registry.isToolRegistered(SCRAPE_WEB_TOOL_ID)) {
      return SCRAPE_WEB_TOOL_ID
    }

    if (isSearchWebFunctionName(functionName)) {
      if (this.registry.isToolRegistered(SEARCH_WEB_TOOL_ID)) {
        return SEARCH_WEB_TOOL_ID
      }
      if (this.registry.isToolRegistered(LEGACY_WEB_SEARCH_TOOL_ID)) {
        return LEGACY_WEB_SEARCH_TOOL_ID
      }
    }
    return undefined
  }

  private recordStarEvent(
    activityType: StarActivityType,
    toolCall: ToolCall,
    context: ToolExecutionContext,
    answerJson: string
  ): void {
    void getStarRewardService().recordEvent({
      activityType: activityType,
      payloadJson: answerJson,
      toolCallId: toolCall.id,
      sessionId: context.sessionId
    })
    // 词级台账作答回写 (fire-and-forget): 非台账工具 extract 返回空, 天然 no-op
    this.recordLedgerAnswered(activityType, toolCall, context, answerJson)
  }

  /**
   * 出题曝光登记 (fire-and-forget, spec §6.2): 在 handler 进入 pending 态后调用。
   * 静默失败——台账任何异常不影响出题。
   */
  private recordLedgerServed(toolId: string, toolCall: ToolCall, context: ToolExecutionContext): void {
    const items = extractLedgerItemsFromTool(toolId, toolCall.arguments, this.geoLedgerResolver())
    if (items.length === 0) {
      return
    }
    const now = Date.now()
    for (let i = 0; i < items.length; i++) {
      const item = items[i]
      const record: LedgerRecord = {
        itemKey: normalizeItemKey(item.subject, item.itemType, item.display),
        subject: item.subject,
        itemType: item.itemType,
        display: item.display,
        skillKey: item.skillKey,
        mode: item.mode,
        toolId: toolId,
        sessionId: context.sessionId,
        now: now
      }
      // 讲解型工具是「教学」而非出题: 只记曝光, 不进入会话环形缓冲。
      // 否则「讲完一个字立刻练同一个字」会被 session_gap 误拦——
      // hanzi_card 与 chinese_quiz(word_build) 共用 zh:char:<字> 键,
      // pinyin_card 与 pinyin_quiz 共用 zh:pinyin:<音节> 键, 同 key 必撞门禁。
      const taughtOnly = toolId === 'room_english' || toolId === 'city_english' || toolId === 'farm_english' || toolId === 'airport_english' || toolId === 'christmas_english'
        || toolId === 'cozy_farm_english' || toolId === 'construction_site_english'
        || toolId === HANZI_CARD_TOOL_ID || toolId === PINYIN_CARD_TOOL_ID
        || toolId === PICTURE_TALK_TOOL_ID
      const ledger = getLearningLedgerService()
      if (taughtOnly) {
        ledger.recordTaught(record).catch((_e: Object) => {
          // 静默: 台账失败不阻断教学
        })
      } else {
        ledger.recordServed(record).catch((_e: Object) => {
          // 静默: 台账失败不阻断出题
        })
      }
    }
  }

  /**
   * 作答对账 (fire-and-forget): 仅由 recordStarEvent 调用——该方法只在拿到 answerJson 的
   * 路径被触达 (取消/关闭卡片的 null 路径在此之前已 early-return), 因此取消不写掌握度。
   */
  private recordLedgerAnswered(toolId: string, toolCall: ToolCall, context: ToolExecutionContext,
    answerJson: string): void {
    const answers = extractLedgerAnswerItems(toolId, toolCall.arguments, answerJson,
      this.geoLedgerResolver())
    if (answers.length === 0) {
      return
    }
    getLearningLedgerService().recordAnswer(answers, Date.now()).catch((_e: Object) => {
      // 静默: 台账失败不阻断授星与对话
    })
  }

  /**
   * 出题重复度硬门禁 (spec §9): 预校验通过后、进 pending 前调用。
   * 返回 null = 放行; 非 null = 已构造 repeat_blocked ToolResult (should_retry, LLM 自纠换词)。
   * 台账任何异常 → 放行 (静默失败铁律)。
   */
  private async runVocabRepeatGate(toolId: string, toolCall: ToolCall,
    context: ToolExecutionContext): Promise<ToolResult | null> {
    try {
      const items = extractLedgerItemsFromTool(toolId, toolCall.arguments)
      if (items.length === 0) {
        return null
      }
      const purpose = parsePurpose(toolCall.arguments)
      const now = Date.now()
      for (let i = 0; i < items.length; i++) {
        const item = items[i]
        const itemKey = normalizeItemKey(item.subject, item.itemType, item.display)
        const check = await getLearningLedgerService()
          .checkRepeat(context.sessionId, itemKey, item.mode, purpose, now, item.display)
        if (!check.allowed) {
          const message = buildRepeatBlockedMessage(check.reason, check.display)
          console.warn('ToolExecutionService', `${toolId} repeat blocked (${check.reason}): ${check.display}`)
          toolCall.approvalState = 'denied'
          // ToolResult 构造: 逐字镜像各 handler 内 validation_failed 失败分支的构造方式
          return new ToolResult(
            toolCall.id,
            JSON.stringify({
              error: 'repeat_blocked',
              message: message,
              should_retry: true
            }),
            true,
            toolCall.displayName,
            toolCall.sourceLabel
          )
        }
      }
      return null
    } catch (_e) {
      return null
    }
  }

  private buildCancelledResult(toolCall: ToolCall, displayName: string, sourceLabel: string): ToolResult {
    return new ToolResult(
      toolCall.id,
      JSON.stringify({ error: '工具执行已取消', cancelled: true }),
      true,
      displayName,
      sourceLabel
    )
  }

  private async requestApprovalIfNeeded(
    toolCall: ToolCall,
    tool: RegisteredTool,
    context: ToolExecutionContext
  ): Promise<boolean> {
    if (tool.config.sourceType === ToolSourceType.MCP) {
      if (tool.config.approvalPolicy === ToolApprovalPolicy.ALWAYS_ALLOW) {
        toolCall.approvalState = 'auto'
        toolCall.approvalReason = 'always_allow'
        return true
      }
      return await this.requestManualApproval(toolCall, tool, context)
    }

    if (tool.config.permissionLevel !== 'write') {
      toolCall.approvalState = 'auto'
      return true
    }

    return await this.requestManualApproval(toolCall, tool, context)
  }

  private async requestManualApproval(
    toolCall: ToolCall,
    tool: RegisteredTool,
    context: ToolExecutionContext
  ): Promise<boolean> {
    toolCall.approvalState = 'pending'
    try {
      const approved = await new Promise<boolean>((resolve) => {
        const existing = this.pendingApprovals.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(false)
          this.pendingApprovals.delete(toolCall.id)
        }
        const snapshot = this.buildApprovalSnapshot(toolCall, tool, context)
        this.pendingApprovals.set(toolCall.id, new PendingToolApprovalRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
      toolCall.approvalState = approved ? 'approved' : 'denied'
      return approved
    } catch (error) {
      console.error('ToolExecutionService', `Approval callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return false
    }
  }

  // ask_user 特殊路径: 不走通用 executor, 挂起等待 UI 层 (AskUserCard) 的回答,
  // 拿到 answerJson 后直接作为 ToolResult 返回; 用户取消/页面销毁则按 denied 处理。
  private async handleAskUser(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    // 用 ASK_USER_TOOL_ID 回填, 保证工具卡片/消息事件按统一 id 识别
    toolCall.toolId = ASK_USER_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '向用户提问'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 标记为 pending, UI (AskUserCard) 据此判断是否可交互
    toolCall.approvalState = 'pending'

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `ask_user answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `ask_user 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    // 执行期间被取消 (例如用户在 AskUserCard 外按了停止)
    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'ask_user cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '用户未回答该问题' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    // 标记为已回答, 答案 JSON 既写入 approvalReason (UI 显示)也作为 tool_result 回传给模型
    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `ask_user answered: ${toolCall.id}`)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // math_quiz 特殊路径: 与 ask_user 类似, 挂起等待 UI 层 (MathQuizCard) 的回答。
  private async handleMathQuiz(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = MATH_QUIZ_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '数学游戏'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 预校验 (categorization 同款模式): 阻止「答案不在选项 / comparison 方向反 /
    // time 答案与钟面不一致」等坏题进入 pending 态渲染给孩子,
    // 失败直接回 error ToolResult, AI 据 message 自我修正重出。
    // 先归一 U+2212 (sanitizeExpression 会丢弃它, 导致多步减法被误判答案不一致)。
    this.normalizeMathQuizMinus(toolCall)
    const mathValidation = validateMathQuizArgs(toolCall.arguments)
    if (!mathValidation.ok) {
      console.warn('ToolExecutionService', `math_quiz validation failed: ${mathValidation.error}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: 'validation_failed',
          message: mathValidation.error,
          should_retry: true
        }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    // 难度门槛: 正式练习必须匹配当前目标等级 (最近 20 题去重 / 10 题掌握升级),
    // warm_up / review 可低于当前等级且有会话额度; 被拒时回 should_retry 让 AI 重出。
    const gate = await getMathQuizHistoryService().evaluateGate(toolCall.arguments, context.sessionId)
    if (!gate.ok) {
      console.warn('ToolExecutionService', `math_quiz gate rejected: ${gate.error} ${gate.message}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: gate.error,
          should_retry: true,
          message: gate.message,
          target: gate.target,
          progress: gate.progress
        }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'pending'

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = MATH_QUIZ_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `math_quiz answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `math_quiz 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'math_quiz cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未回答该题目' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    let progressHint: MathQuizProgressHint | null = null
    try {
      progressHint = await getMathQuizHistoryService().recordAnswer(
        toolCall.arguments, answerJson, context.sessionId, toolCall.id
      )
    } catch (error) {
      console.warn('ToolExecutionService', `math_quiz record failed: ${String(error)}`)
    }
    this.recordStarEvent('math_quiz', toolCall, context, answerJson)
    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `math_quiz answered: ${toolCall.id}`)
    return new ToolResult(
      toolCall.id,
      this.mergeMathProgressHint(answerJson, progressHint),
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // 把进度提示并入 tool_result 内容 (LLM 通道); UI 恢复仍读 approvalReason, 不受影响。
  private mergeMathProgressHint(answerJson: string, hint: MathQuizProgressHint | null): string {
    if (hint === null) {
      return answerJson
    }
    try {
      const parsed: Record<string, Object> = JSON.parse(answerJson) as Record<string, Object>
      parsed['math_progress'] = hint as Object
      return JSON.stringify(parsed)
    } catch (error) {
      console.warn('ToolExecutionService', `Failed to merge math_progress: ${String(error)}`)
      return answerJson
    }
  }

  private normalizeMathQuizMinus(toolCall: ToolCall): void {
    try {
      const args: Record<string, Object> = JSON.parse(toolCall.arguments) as Record<string, Object>
      const expression = args['expression']
      if (typeof expression !== 'string') {
        return
      }
      const text = expression as string
      const normalized = normalizeExpressionText(text)
      if (normalized !== text) {
        args['expression'] = normalized as Object
        toolCall.arguments = JSON.stringify(args)
      }
    } catch (error) {
      console.warn('ToolExecutionService', `math_quiz arg normalization skipped: ${String(error)}`)
    }
  }

  // math_teach 特殊路径: 与 math_quiz 同款 pending 挂起, 等待 MathTeachCard 完成。
  // 讲解不授星（spec §0 决策）——本函数严禁调用 recordStarEvent。
  private async handleMathTeach(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = MATH_TEACH_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '数学讲解板'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 读画像各维 level 注入难度校验（规则 4）；读取失败降级 null 跳过，不阻塞讲解
    let profileLevels: Record<string, number> | null = null
    try {
      const profile = await getChildProfileService().getProfile()
      const levels: Record<string, number> = {}
      const keys: string[] = Object.keys(profile.skills)
      for (let i = 0; i < keys.length; i++) {
        levels[keys[i]] = profile.skills[keys[i]].level
      }
      profileLevels = levels
    } catch (_e) {
      profileLevels = null
    }

    // validateMathTeachArgs 在 JSON.parse 相邻边界会 throw（如 rawArgs='null' 抛 TypeError，
    // 属纯函数设计行为）；Task 2 裁定：try/catch 包裹，throw 与 !ok 同走 denied 形状。
    let teachValidationOk: boolean = false
    let teachValidationError: string = ''
    try {
      const teachValidation: MathTeachValidationResult =
        validateMathTeachArgs(toolCall.arguments, profileLevels)
      teachValidationOk = teachValidation.ok
      teachValidationError = teachValidation.error
    } catch (_e) {
      teachValidationOk = false
      teachValidationError = 'math_teach 参数解析异常，请修正后重试'
    }
    if (!teachValidationOk) {
      console.warn('ToolExecutionService', `math_teach validation failed: ${teachValidationError}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: 'validation_failed',
          message: teachValidationError,
          should_retry: true
        }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'pending'

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = MATH_TEACH_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `math_teach answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `math_teach 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'math_teach cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成本次讲解' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `math_teach answered: ${toolCall.id}`)
    // 注意：与 handleMathQuiz 不同，这里不调 recordStarEvent（讲解不授星）
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // english_quiz 特殊路径: 与 math_quiz 类似, 挂起等待 EnglishQuizCard 回答。
  // 图片解析 (缓存查询 + API 生成) 在后台完成并注入 toolCall.arguments,
  // 卡片自身只做轻量的缓存查询作为首帧优化。
  private async handleEnglishQuiz(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = ENGLISH_QUIZ_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '英语趣味题'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 0. 预校验 (categorization 同款模式): phonics 的 letter_options 缺正确字母 /
    //    word/sentence 缺 image_prompt 等坏题在进入 pending 态和图片管线之前拦截,
    //    失败直接回 error ToolResult, AI 据 message 自我修正重出。
    const englishValidation = validateEnglishQuizArgs(toolCall.arguments)
    if (!englishValidation.ok) {
      console.warn('ToolExecutionService', `english_quiz validation failed: ${englishValidation.error}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: 'validation_failed',
          message: englishValidation.error,
          should_retry: true
        }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    // 0.5 词级重复度硬门禁 (spec §9): 台账判定重复出题 → 回 repeat_blocked, LLM 自纠换词
    const repeatBlock = await this.runVocabRepeatGate('english_quiz', toolCall, context)
    if (repeatBlock !== null) {
      return repeatBlock
    }

    // 1. 立即设置 pending 状态, 让卡片立即出现
    toolCall.approvalState = 'pending'
    this.recordLedgerServed('english_quiz', toolCall, context)

    // 2. 后台解析图片: 缓存查询 + API 生成, 完成后注入 image_path
    //    仅 picture_word / legacy word/sentence 需要图片, 其余 mode 跳过整条管线
    try {
      const parsed = JSON.parse(toolCall.arguments) as Record<string, Object>
      const resolvedMode = englishValidation.mode
      const needsImage = resolvedMode === 'picture_word' || resolvedMode === 'word' || resolvedMode === 'sentence'

      // 本地词库优先: picture_word / legacy word 的答案命中内置词库时,
      // 直接把 rawfile 插图路径注入 arguments, 跳过缓存查询与在线生成。
      const localAnswerRaw = parsed['correct_answer']
      const localAnswer = typeof localAnswerRaw === 'string' ? (localAnswerRaw as string) : ''
      const localEntry = (needsImage && resolvedMode !== 'sentence' && localAnswer !== '')
        ? findLocalVocabEntry(localAnswer)
        : null

      if (!needsImage) {
        console.info('ToolExecutionService',
          `english_quiz mode=${resolvedMode}: skip image pipeline`)
      } else if (localEntry !== null) {
        parsed['image_rawfile'] = localEntry.image as Object
        toolCall.arguments = JSON.stringify(parsed)
        console.info('ToolExecutionService',
          `english_quiz local_vocab HIT: word="${localAnswer}", image="${localEntry.image}"`)
      } else {
        const question = (parsed['question'] as string) ?? ''
        const answer = (parsed['correct_answer'] as string) ?? ''
        let word = ''
        let sentence = ''
        if (resolvedMode === 'sentence') {
          sentence = answer
        } else {
          // picture_word 与 legacy word 都是单词图
          word = answer
        }
        const imagePrompt = (parsed['image_prompt'] as string) ?? ''

        console.info('ToolExecutionService',
          `english_quiz image resolution start: question="${question}", mode="${resolvedMode}", answer="${answer}", imagePrompt="${imagePrompt.substring(0, 80)}..."`)

        // 两层查找：英语题本地缓存 → 现生图
        const imageIndex = getImageIndexService()
        const quizKey = ImageIndexService.buildEnglishQuizKey(word, sentence)
        let imagePath = ''

        // Tier 1: 英语题本地缓存（包含过去的现生图）
        const quizHit = await imageIndex.findByKey(ImageSource.ENGLISH_QUIZ, quizKey)
        if (quizHit !== null && quizHit.filePath !== '') {
          imagePath = quizHit.filePath
          console.info('ToolExecutionService',
            `english_quiz tier1 quizCache HIT: key="${quizKey}"`)
        }

        // Tier 2: 现生图（兜底）
        if (imagePath === '' && imagePrompt !== '') {
          console.info('ToolExecutionService',
            `english_quiz tier1 miss, generating: key="${quizKey}"`)
          const generated = await imageIndex.generateAndStore(ImageSource.ENGLISH_QUIZ, quizKey, imagePrompt)
          if (generated !== null) {
            imagePath = generated.filePath
            console.info('ToolExecutionService',
              `english_quiz tier3 generation SUCCESS: path="${imagePath}"`)
          } else {
            console.error('ToolExecutionService', 'english_quiz tier3 generation FAILED')
          }
        } else if (imagePath === '' && imagePrompt === '') {
          console.warn('ToolExecutionService',
            'english_quiz: no cache hit and imagePrompt empty, cannot generate')
        }

        if (imagePath !== '') {
          parsed['image_path'] = imagePath as Object
          toolCall.arguments = JSON.stringify(parsed)
        } else {
          console.warn('ToolExecutionService', 'english_quiz: imagePath still empty after resolution, card will show loading')
        }
      }
    } catch (error) {
      console.error('ToolExecutionService', `english_quiz image resolution exception: ${JSON.stringify(error)}`)
    }

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = ENGLISH_QUIZ_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `english_quiz answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `english_quiz 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'english_quiz cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未回答该题目' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `english_quiz answered: ${toolCall.id}`)
    this.recordStarEvent('english_quiz', toolCall, context, answerJson)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // picture_vocab 特殊路径: 看图识词互动工具, 由 PictureVocabCard 收集小朋友的选择。
  // 图片本地词库优先 (en 按英文词 / zh 按中文释义命中 rawfile), 未命中再用 AI image 或 image_prompt 兜底生成。
  private async handlePictureVocab(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = PICTURE_VOCAB_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '看图识词'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 0. 预校验 (categorization 同款模式): options 数量不对 / 缺正确答案等坏题
    //    在进入 pending 态和图片生成之前拦截, 失败直接回 error ToolResult,
    //    AI 据 message 自我修正重出。
    const pvValidation = validatePictureVocabArgs(toolCall.arguments)
    if (!pvValidation.ok) {
      console.warn('ToolExecutionService', `picture_vocab validation failed: ${pvValidation.error}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: 'validation_failed',
          message: pvValidation.error,
          should_retry: true
        }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    // 0.5 词级重复度硬门禁 (spec §9): 台账判定重复出题 → 回 repeat_blocked, LLM 自纠换词
    const repeatBlock = await this.runVocabRepeatGate('picture_vocab', toolCall, context)
    if (repeatBlock !== null) {
      return repeatBlock
    }

    // 1. 立即设置 pending 状态, 让卡片立即出现
    toolCall.approvalState = 'pending'
    this.recordLedgerServed('picture_vocab', toolCall, context)

    // 2. 后台解析图片: 优先用 AI 传入的 image, 未传时用 image_prompt 兜底生成
    try {
      const parsed = JSON.parse(toolCall.arguments) as Record<string, Object>
      const imageField = (parsed['image'] as string) ?? ''
      const imagePrompt = (parsed['image_prompt'] as string) ?? ''
      const correctAnswer = (parsed['correct_answer'] as string) ?? ''
      const mode = (parsed['mode'] as string) ?? 'en'

      // 本地词库优先: en 按英文词、zh 按中文释义查; 命中就注入 rawfile, 不再生图。
      const localEntry = findLocalVocabEntryForMode(mode, correctAnswer)
      if (localEntry !== null) {
        parsed['image_rawfile'] = localEntry.image as Object
        toolCall.arguments = JSON.stringify(parsed)
        console.info('ToolExecutionService',
          `picture_vocab local_vocab HIT: mode="${mode}", answer="${correctAnswer}", image="${localEntry.image}"`)
      } else if (imageField !== '') {
        parsed['image_path'] = imageField as Object
        toolCall.arguments = JSON.stringify(parsed)
        console.info('ToolExecutionService', `picture_vocab: using AI-provided image for "${correctAnswer}"`)
      } else if (imagePrompt !== '') {
        const imageIndex = getImageIndexService()
        const pvKey = `pv:${mode}:${correctAnswer.toLowerCase().trim()}`
        console.info('ToolExecutionService', `picture_vocab: generating image for key="${pvKey}"`)
        const generated = await imageIndex.generateAndStore(ImageSource.ENGLISH_QUIZ, pvKey, imagePrompt)
        if (generated !== null && generated.filePath !== '') {
          parsed['image_path'] = generated.filePath as Object
          toolCall.arguments = JSON.stringify(parsed)
          console.info('ToolExecutionService', `picture_vocab: image generation SUCCESS: path="${generated.filePath}"`)
        } else {
          console.error('ToolExecutionService', 'picture_vocab: image generation FAILED')
        }
      } else {
        console.warn('ToolExecutionService', 'picture_vocab: no image and no image_prompt, card will show loading')
      }
    } catch (error) {
      console.error('ToolExecutionService', `picture_vocab image resolution exception: ${JSON.stringify(error)}`)
    }

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = PICTURE_VOCAB_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `picture_vocab answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `picture_vocab 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'picture_vocab cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未回答该题目' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `picture_vocab answered: ${toolCall.id}`)
    this.recordStarEvent('picture_vocab', toolCall, context, answerJson)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // listening_quiz 特殊路径: 与 english_quiz 类似但无图片管线。
  // TTS 朗读由前端 ListeningQuizCard 自行调用, 这里只挂起等待回答。
  private async handleListeningQuiz(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = LISTENING_QUIZ_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '听力题'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 0. 预校验 (categorization 同款模式): word 空 / options 数量不对 / 缺正确答案等坏题
    //    在进入 pending 态之前拦截, 失败直接回 error ToolResult, AI 据 message 自我修正重出。
    const listeningValidation = validateListeningQuizArgs(toolCall.arguments)
    if (!listeningValidation.ok) {
      console.warn('ToolExecutionService', `listening_quiz validation failed: ${listeningValidation.error}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: 'validation_failed',
          message: listeningValidation.error,
          should_retry: true
        }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    // 0.5 词级重复度硬门禁 (spec §9): 台账判定重复出题 → 回 repeat_blocked, LLM 自纠换词
    const repeatBlock = await this.runVocabRepeatGate('listening_quiz', toolCall, context)
    if (repeatBlock !== null) {
      return repeatBlock
    }

    // 1. 立即设置 pending 状态, 让卡片立即出现
    toolCall.approvalState = 'pending'
    this.recordLedgerServed('listening_quiz', toolCall, context)

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = LISTENING_QUIZ_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `listening_quiz answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `listening_quiz 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'listening_quiz cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未回答该题目' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `listening_quiz answered: ${toolCall.id}`)
    this.recordStarEvent('listening_quiz', toolCall, context, answerJson)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // english_roleplay 特殊路径: 2D 绘本情景 NPC 对话任务, 由 RoleplayCard 收集完成回执。
  // 剧本预置在 config/RoleplayScripts.ets，卡片内完成 4 轮对话后提交 completed/stars。
  private async handleEnglishRoleplay(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = ENGLISH_ROLEPLAY_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '英语小剧场'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    const validation = validateEnglishRoleplayArgs(toolCall.arguments)
    if (!validation.ok) {
      console.warn('ToolExecutionService', `english_roleplay validation failed: ${validation.error}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: 'validation_failed',
          message: validation.error,
          should_retry: true
        }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }
    // 归一化参数（别名 -> 正式 id），卡片只认正式 id。
    toolCall.arguments = JSON.stringify({ scenario: validation.scenario })

    toolCall.approvalState = 'pending'

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = ENGLISH_ROLEPLAY_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `english_roleplay answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `english_roleplay 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'english_roleplay cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, completed: false, error: '小朋友未完成英语小剧场' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `english_roleplay answered: ${toolCall.id}`)
    this.recordStarEvent('english_roleplay', toolCall, context, answerJson)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // pinyin_quiz 特殊路径: 与 listening_quiz 同款但展示汉字选拼音, 无 TTS/图片管线。
  // 汉字必须在 PinyinData 字典内 (预校验拒绝), 挂起等待 PinyinQuizCard 回答。
  private async handlePinyinQuiz(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = PINYIN_QUIZ_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '拼音题'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 0. 预校验: 字典外字符 / correct_answer 与字典读音不符 / options 数量或重复等
    //    在进入 pending 态之前拦截, 失败直接回 error ToolResult, AI 据 message 自我修正重出。
    const pinyinValidation = validatePinyinQuizArgs(toolCall.arguments)
    if (!pinyinValidation.ok) {
      console.warn('ToolExecutionService', `pinyin_quiz validation failed: ${pinyinValidation.error}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: 'validation_failed',
          message: pinyinValidation.error,
          should_retry: true
        }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    // 0.5 词级重复度硬门禁 (spec §9): 台账判定重复出题 → 回 repeat_blocked, LLM 自纠换词
    const repeatBlock = await this.runVocabRepeatGate('pinyin_quiz', toolCall, context)
    if (repeatBlock !== null) {
      return repeatBlock
    }

    // 1. 立即设置 pending 状态, 让卡片立即出现
    toolCall.approvalState = 'pending'
    this.recordLedgerServed('pinyin_quiz', toolCall, context)

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = PINYIN_QUIZ_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `pinyin_quiz answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `pinyin_quiz 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'pinyin_quiz cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未回答该题目' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `pinyin_quiz answered: ${toolCall.id}`)
    this.recordStarEvent('pinyin_quiz', toolCall, context, answerJson)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // hanzi_card 特殊路径: 汉字小课堂讲解卡, 由 HanziCard 收集「我学会了」完成回执。
  // 讲解型工具: 完成即授星, 无对错判定。
  private async handleHanziCard(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = HANZI_CARD_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '汉字小课堂'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 0. 预校验: 字外字符 / 拼音与字典不符 / stroke_count 与笔顺数据不符等
    const hzValidation = validateHanziCardArgs(toolCall.arguments)
    if (!hzValidation.ok) {
      console.warn('ToolExecutionService', `hanzi_card validation failed: ${hzValidation.error}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: 'validation_failed',
          message: hzValidation.error,
          should_retry: true
        }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    // 1. 立即设置 pending 状态, 让卡片立即出现
    toolCall.approvalState = 'pending'
    this.recordLedgerServed('hanzi_card', toolCall, context)

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = HANZI_CARD_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `hanzi_card answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `hanzi_card 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'hanzi_card cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成本课学习' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `hanzi_card answered: ${toolCall.id}`)
    this.recordStarEvent('hanzi_card', toolCall, context, answerJson)
    return new ToolResult(
      toolCall.id,
      this.appendNextActionHint(answerJson),
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  /**
   * 讲解卡回执补一句「下一步该做什么」的指令 (2026-11-19)。
   *
   * 讲解卡的 next_action 是孩子点的按钮, 但模型看到的只是 JSON 回执——
   * 不显式要求它衔接, 它就会把回执当「这节讲完了」直接跳到下一个字,
   * 六步识字法的「讲完必须练」就断在这里。这里把按钮翻译成动作指令。
   */
  private appendNextActionHint(answerJson: string): string {
    let parsed: Record<string, Object>
    try {
      parsed = JSON.parse(answerJson) as Record<string, Object>
    } catch (_e) {
      return answerJson
    }
    const action = (parsed['next_action'] as string) ?? ''
    if (action === '') {
      return answerJson
    }
    let hint = ''
    if (action === 'practice') {
      const character = (parsed['character'] as string) ?? ''
      hint = `孩子点了「跟着写一遍」。请立刻调用 handwriting_practice(type:"chinese", character:"${character}")`
        + ` 让他跟写这个字, 不要换字、不要只说话不动手。`
    } else if (action === 'quiz') {
      const syllable = (parsed['syllable'] as string) ?? ''
      hint = `孩子点了「去考一考」。请立刻调用 pinyin_quiz 考同一个音节「${syllable}」`
        + ` (purpose:"new", correct_answer 必须与刚讲的音节一致), 不要换别的音节。`
    }
    if (hint === '') {
      return answerJson
    }
    return `${answerJson}\n\n【下一步】${hint}`
  }

  // map_card 特殊路径: 中国地图小课堂讲解卡, 由 MapCard 收集「我学会了」完成回执。
  // 讲解型工具: 完成即授星, 无对错判定。
  private async handleMapCard(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = MAP_CARD_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '中国地图小课堂'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 0. 地图数据就绪 + 预校验 (skill_key / focus_province 命中省份表)
    const mapData = await this.loadMapProvinces()
    const provinces: ChinaProvince[] | null = mapData !== null ? mapData.provinces : null
    const cardValidation = validateMapCardArgs(toolCall.arguments, provinces)
    if (!cardValidation.ok) {
      console.warn('ToolExecutionService', `map_card validation failed: ${cardValidation.error}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: 'validation_failed',
          message: cardValidation.error,
          should_retry: true
        }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    // 1. 立即设置 pending 状态, 让卡片立即出现
    toolCall.approvalState = 'pending'
    this.recordLedgerServed('map_card', toolCall, context)

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = MAP_CARD_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `map_card answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `map_card 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'map_card cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成本课学习' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `map_card answered: ${toolCall.id}`)
    // 讲解课不授星（2026-10-22 定案：小课堂不是题）——不再记 star_event；
    // StarEventModels/StarRewardService 的 map_card 分支保留，历史星星行仍可显示
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // map_quiz 特殊路径: 中国地图出题卡, 由 MapQuizCard 收集孩子作答。
  // 练习型工具: 答对授星 (correct === true)。
  private async handleMapQuiz(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = MAP_QUIZ_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '中国地图出题'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 0. 地图数据就绪 + 预校验 (mode 枚举 / province 命中 / clue 合法 + 自答省硬拒)
    const mapData = await this.loadMapProvinces()
    const provinces: ChinaProvince[] | null = mapData !== null ? mapData.provinces : null
    const quizValidation = validateMapQuizArgs(toolCall.arguments, provinces)
    if (!quizValidation.ok) {
      console.warn('ToolExecutionService', `map_quiz validation failed: ${quizValidation.error}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: 'validation_failed',
          message: quizValidation.error,
          should_retry: true
        }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    // 1. 立即设置 pending 状态, 让卡片立即出现
    toolCall.approvalState = 'pending'
    this.recordLedgerServed('map_quiz', toolCall, context)

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = MAP_QUIZ_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `map_quiz answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `map_quiz 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'map_quiz cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未回答该题目' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `map_quiz answered: ${toolCall.id}`)
    this.recordStarEvent('map_quiz', toolCall, context, answerJson)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }


  // map_puzzle 特殊路径: 中国地图拼图（练习型）。
  // 前端 MapPuzzleCard 拖拽/点击拼省份, 拼完自动 onAnswer; 后台这里负责预校验、挂起、授星。
  private async handleMapPuzzle(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = MAP_PUZZLE_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '中国地图拼图'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 0. 地图数据就绪 + 预校验 (skill_key / mode 枚举 / region 合法 / custom 2-8 省去重)
    const mapData = await this.loadMapProvinces()
    const provinces: ChinaProvince[] | null = mapData !== null ? mapData.provinces : null
    const puzzleValidation = validateMapPuzzleArgs(toolCall.arguments, provinces)
    if (!puzzleValidation.ok) {
      console.warn('ToolExecutionService', `map_puzzle validation failed: ${puzzleValidation.error}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: 'validation_failed',
          message: puzzleValidation.error,
          should_retry: true
        }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    // 1. 立即设置 pending 状态, 让棋牌出现
    toolCall.approvalState = 'pending'
    this.recordLedgerServed('map_puzzle', toolCall, context)

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = MAP_PUZZLE_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `map_puzzle answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `map_puzzle 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'map_puzzle cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友还没拼完这一局' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `map_puzzle answered: ${toolCall.id}`)
    // 中途关掉 sheet 的回执（cancelled:true）不记星事件：0 星也会落库，会把星星面板的局数算进去
    if (!isCancelledPuzzlePayload(answerJson)) {
      this.recordStarEvent('map_puzzle', toolCall, context, answerJson)
    }
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // room_english 特殊路径: 客餐厅 3D 英语探索（讲解型）。
  // 前端 RoomEnglishCard 用 Web 容器承载 3D 场景, 收集孩子点开的单词; 点「我学会了」完成回执。
  // 讲解型工具: 不授星（与 map_card 一致）——星星由后续 english_quiz / matching_pairs 给。
  private async handleRoomEnglish(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = ROOM_ENGLISH_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '客餐厅 3D 英语探索'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 0. 预校验: skill_key / focus 枚举 / words 必须命中 37 个物品 id（客厅 15 + 餐厅 10 + 厨房 12）
    const cardValidation = validateRoomEnglishArgs(toolCall.arguments)
    if (!cardValidation.ok) {
      console.warn('ToolExecutionService', `room_english validation failed: ${cardValidation.error}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: 'validation_failed',
          message: cardValidation.error,
          should_retry: true
        }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    // 1. 立即设置 pending 状态, 让卡片立即出现
    toolCall.approvalState = 'pending'
    this.recordLedgerServed('room_english', toolCall, context)

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = ROOM_ENGLISH_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `room_english answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `room_english 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'room_english cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成本课学习' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `room_english answered: ${toolCall.id}`)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // city_english 特殊路径: 小词城 3D 英语探索（讲解型）。
  // 前端 CityEnglishCard 用 Web 容器承载 3D 城市场景, 收集孩子点开的单词; 点「我学会了」完成回执。
  // 讲解型工具: 不授星（与 map_card / room_english 一致）——星星由后续 english_quiz 给。
  private async handleCityEnglish(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = CITY_ENGLISH_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '小词城 3D 英语探索'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 0. 预校验: skill_key / focus 枚举 / words 必须命中 50 个城市单词 id
    const cardValidation = validateCityEnglishArgs(toolCall.arguments)
    if (!cardValidation.ok) {
      console.warn('ToolExecutionService', `city_english validation failed: ${cardValidation.error}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: 'validation_failed',
          message: cardValidation.error,
          should_retry: true
        }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    // 1. 立即设置 pending 状态, 让卡片立即出现
    toolCall.approvalState = 'pending'
    this.recordLedgerServed('city_english', toolCall, context)

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = CITY_ENGLISH_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `city_english answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `city_english 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'city_english cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成本课学习' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `city_english answered: ${toolCall.id}`)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // farm_english 特殊路径: 阳光农场 3D 英语探索（讲解型）。
  // 前端 FarmEnglishCard 用 Web 容器承载 3D 农场场景, 收集孩子点开的单词; 点「我学会了」完成回执。
  // 讲解型工具: 不授星（与 map_card / room_english / city_english 一致）——星星由后续 english_quiz 给。
  private async handleFarmEnglish(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = FARM_ENGLISH_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '阳光农场 3D 英语探索'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 0. 预校验: skill_key / focus 枚举 / words 必须命中 50 个农场单词 id
    const cardValidation = validateFarmEnglishArgs(toolCall.arguments)
    if (!cardValidation.ok) {
      console.warn('ToolExecutionService', `farm_english validation failed: ${cardValidation.error}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: 'validation_failed',
          message: cardValidation.error,
          should_retry: true
        }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    // 1. 立即设置 pending 状态, 让卡片立即出现
    toolCall.approvalState = 'pending'
    this.recordLedgerServed('farm_english', toolCall, context)

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = FARM_ENGLISH_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `farm_english answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `farm_english 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'farm_english cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成本课学习' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `farm_english answered: ${toolCall.id}`)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }


  // airport_english 特殊路径: 3D 机场英语探索（讲解型）。
  // 前端 AirportEnglishCard 用 Web 容器承载 3D 机场场景, 收集孩子点开的单词; 点「我学会了」完成回执。
  // 讲解型工具: 不授星（与 farm_english / room_english / city_english 一致）——星星由后续 english_quiz 给。
  private async handleAirportEnglish(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = AIRPORT_ENGLISH_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '3D 机场英语探索'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 0. 预校验: skill_key / focus 枚举 / words 必须命中 50 个机场单词 id
    const cardValidation = validateAirportEnglishArgs(toolCall.arguments)
    if (!cardValidation.ok) {
      console.warn('ToolExecutionService', `airport_english validation failed: ${cardValidation.error}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: 'validation_failed',
          message: cardValidation.error,
          should_retry: true
        }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    // 1. 立即设置 pending 状态, 让卡片立即出现
    toolCall.approvalState = 'pending'
    this.recordLedgerServed('airport_english', toolCall, context)

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = AIRPORT_ENGLISH_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `airport_english answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `airport_english 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'airport_english cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成本课学习' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `airport_english answered: ${toolCall.id}`)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // construction_site_english 特殊路径: 3D 工地英语探索（讲解型）。
  // 前端 ConstructionSiteEnglishCard 用 Web 容器承载 3D 工地场景, 收集孩子点开的单词; 点「我学会了」完成回执。
  // 讲解型工具: 不授星（与 airport_english / farm_english 一致）——星星由后续 english_quiz 给。
  private async handleConstructionSiteEnglish(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = CONSTRUCTION_SITE_ENGLISH_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '3D 工地英语探索'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 0. 预校验: skill_key / focus 枚举 / words 必须命中 50 个工单词 id
    const cardValidation = validateConstructionSiteEnglishArgs(toolCall.arguments)
    if (!cardValidation.ok) {
      console.warn('ToolExecutionService', `construction_site_english validation failed: ${cardValidation.error}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: 'validation_failed',
          message: cardValidation.error,
          should_retry: true
        }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    // 1. 立即设置 pending 状态, 让卡片立即出现
    toolCall.approvalState = 'pending'
    this.recordLedgerServed('construction_site_english', toolCall, context)

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = CONSTRUCTION_SITE_ENGLISH_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `construction_site_english answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `construction_site_english 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'construction_site_english cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成本课学习' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `construction_site_english answered: ${toolCall.id}`)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // christmas_english 特殊路径: 3D 圣诞村英语探索（讲解型）。
  // 前端 ChristmasEnglishCard 用 Web 容器承载 3D 圣诞村场景, 收集孩子点开的单词; 点「我学会了」完成回执。
  // 讲解型工具: 不授星（与 farm_english / room_english / city_english 一致）——星星由后续 english_quiz 给。
  private async handleChristmasEnglish(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = CHRISTMAS_ENGLISH_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '3D 圣诞村英语探索'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 0. 预校验: skill_key / focus 枚举 / words 必须命中 50 个圣诞村单词 id
    const cardValidation = validateChristmasEnglishArgs(toolCall.arguments)
    if (!cardValidation.ok) {
      console.warn('ToolExecutionService', `christmas_english validation failed: ${cardValidation.error}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: 'validation_failed',
          message: cardValidation.error,
          should_retry: true
        }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    // 1. 立即设置 pending 状态, 让卡片立即出现
    toolCall.approvalState = 'pending'
    this.recordLedgerServed('christmas_english', toolCall, context)

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = CHRISTMAS_ENGLISH_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `christmas_english answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `christmas_english 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'christmas_english cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成本课学习' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `christmas_english answered: ${toolCall.id}`)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // cozy_farm_english 特殊路径: 暖阳农场 3D 英语探索（讲解型）。
  private async handleCozyFarmEnglish(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = COZY_FARM_ENGLISH_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '3D 暖阳农场英语探索'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 0. 预校验: skill_key / focus 枚举 / words 必须命中 50 个机场单词 id
    const cardValidation = validateCozyFarmEnglishArgs(toolCall.arguments)
    if (!cardValidation.ok) {
      console.warn('ToolExecutionService', `cozy_farm_english validation failed: ${cardValidation.error}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: 'validation_failed',
          message: cardValidation.error,
          should_retry: true
        }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    // 1. 立即设置 pending 状态, 让卡片立即出现
    toolCall.approvalState = 'pending'
    this.recordLedgerServed('cozy_farm_english', toolCall, context)

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = COZY_FARM_ENGLISH_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `cozy_farm_english answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `cozy_farm_english 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'cozy_farm_english cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成本课学习' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `cozy_farm_english answered: ${toolCall.id}`)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // number_blocks 特殊路径: 认数字 Numberblocks（讲解型）。
  // 前端 NumberBlocksCard 用 Web 容器承载 20 个 CSS 3D 方块小人, 收集孩子看过的数字;
  // 点「我学会了」完成回执。讲解型工具: 不授星——星星由后续 math_quiz / picture_vocab 给。
  private async handleNumberBlocks(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = NUMBER_BLOCKS_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '认数字 Numberblocks'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 0. 预校验: mode / focus / numbers 必须是 1-20 的整数集合
    const cardValidation = validateNumberBlocksArgs(toolCall.arguments)
    if (!cardValidation.ok) {
      console.warn('ToolExecutionService', `number_blocks validation failed: ${cardValidation.error}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: 'validation_failed',
          message: cardValidation.error,
          should_retry: true
        }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    // 1. 立即设置 pending 状态, 让卡片立即出现
    toolCall.approvalState = 'pending'
    this.recordLedgerServed('number_blocks', toolCall, context)

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = NUMBER_BLOCKS_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `number_blocks answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `number_blocks 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'number_blocks cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成认数字' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `number_blocks answered: ${toolCall.id}`)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // 地图数据加载: 缓存优先, miss 时经 EntryAbility 注入的 context 读 rawfile。
  // 失败返回 null → 校验层按「数据未就绪」硬拒, AI should_retry。
  /**
   * 地理台账的省份解析器 (2026-10-27): 用已缓存的地图数据把 args 里的
   * 名称/简称/id 统一成简称, 并把大区展开成省份列表。
   * 地图数据未就绪时返回 null——提取侧会退化成「不记账」, 绝不写脏 key。
   */
  private geoLedgerResolver(): GeoLedgerResolver | null {
    const data = getCachedChinaMapData()
    if (data === null || data.provinces.length === 0) {
      return null
    }
    const provinces = data.provinces
    const resolver: GeoLedgerResolver = {
      resolveProvince: (ref: string): string => {
        const hit = findProvinceByRef(provinces, ref)
        return hit !== null ? hit.short : ''
      },
      provincesInRegion: (region: string): string[] => {
        const names: string[] = []
        for (let i = 0; i < provinces.length; i++) {
          if (provinces[i].region === region) {
            names.push(provinces[i].short)
          }
        }
        return names
      }
    }
    return resolver
  }

  private async loadMapProvinces(): Promise<ChinaMapData | null> {
    if (this.appContext === null) {
      console.error('ToolExecutionService', 'map tools: UIAbilityContext not injected')
      return null
    }
    return await loadChinaMapData(this.appContext)
  }

  // pinyin_card 特殊路径: 拼音小课堂讲解卡, 由 PinyinCard 收集「我学会了」完成回执。
  // 讲解型工具: 完成即授星, 无对错判定。
  private async handlePinyinCard(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = PINYIN_CARD_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '拼音小课堂'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 0. 预校验: syllable 拼合不符 / 示范条数不足等
    const pyValidation = validatePinyinCardArgs(toolCall.arguments)
    if (!pyValidation.ok) {
      console.warn('ToolExecutionService', `pinyin_card validation failed: ${pyValidation.error}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: 'validation_failed',
          message: pyValidation.error,
          should_retry: true
        }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    // 1. 立即设置 pending 状态, 让卡片立即出现
    toolCall.approvalState = 'pending'
    this.recordLedgerServed('pinyin_card', toolCall, context)

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = PINYIN_CARD_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `pinyin_card answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `pinyin_card 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'pinyin_card cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成本课学习' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `pinyin_card answered: ${toolCall.id}`)
    this.recordStarEvent('pinyin_card', toolCall, context, answerJson)
    return new ToolResult(
      toolCall.id,
      this.appendNextActionHint(answerJson),
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // picture_talk 特殊路径: 看图说话卡, 由 PictureTalkCard 收集孩子的口语表达结果。
  // 生图在进入 pending 后后台完成 (picture_vocab 同款): 命中 image_index 缓存则秒回, 未命中生成并入库。
  private async handlePictureTalk(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = PICTURE_TALK_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '看图说话'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 0. 预校验: questions / words / sample 完整性
    const ptValidation = validatePictureTalkArgs(toolCall.arguments)
    if (!ptValidation.ok) {
      console.warn('ToolExecutionService', `picture_talk validation failed: ${ptValidation.error}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: 'validation_failed',
          message: ptValidation.error,
          should_retry: true
        }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    // 1. 立即设置 pending 状态, 让卡片立即出现
    toolCall.approvalState = 'pending'
    this.recordLedgerServed('picture_talk', toolCall, context)

    // 2. 后台解析图片: 按 image_prompt 字面键走 ImageIndexService 缓存 (永不过期)
    try {
      const parsed = JSON.parse(toolCall.arguments) as Record<string, Object>
      const imageField = (parsed['image'] as string) ?? ''
      const imagePrompt = (parsed['image_prompt'] as string) ?? ''

      if (imageField !== '') {
        parsed['image_path'] = imageField as Object
        toolCall.arguments = JSON.stringify(parsed)
        console.info('ToolExecutionService', 'picture_talk: using AI-provided image')
      } else if (imagePrompt !== '') {
        const imageIndex = getImageIndexService()
        const ptKey = `pt:${imagePrompt.trim().toLowerCase()}`
        console.info('ToolExecutionService', `picture_talk: resolving image for key="${ptKey.substring(0, 80)}..."`)
        const generated = await imageIndex.generateAndStore(ImageSource.PICTURE_TALK, ptKey, imagePrompt)
        if (generated !== null && generated.filePath !== '') {
          parsed['image_path'] = generated.filePath as Object
          toolCall.arguments = JSON.stringify(parsed)
          console.info('ToolExecutionService', `picture_talk: image resolution SUCCESS: path="${generated.filePath}"`)
        } else {
          console.error('ToolExecutionService', 'picture_talk: image generation FAILED, card will show placeholder')
        }
      } else {
        console.warn('ToolExecutionService', 'picture_talk: no image and no image_prompt, card will show placeholder')
      }
    } catch (error) {
      console.error('ToolExecutionService', `picture_talk image resolution exception: ${JSON.stringify(error)}`)
    }

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = PICTURE_TALK_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `picture_talk answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `picture_talk 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'picture_talk cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成看图说话' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `picture_talk answered: ${toolCall.id}`)
    this.recordStarEvent('picture_talk', toolCall, context, answerJson)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // chinese_quiz 特殊路径: 语文小练习 (四 mode 路由), 由 ChineseQuizCard 收集小朋友的选项 / 排序。
  private async handleChineseQuiz(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = CHINESE_QUIZ_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '语文小练习'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 0. 预校验: mode 合法性 / options 数量与去重 / answer 在 options 内 /
    //    sentence_order 的 answer 能由 words 还原等
    const cqValidation = validateChineseQuizArgs(toolCall.arguments)
    if (!cqValidation.ok) {
      console.warn('ToolExecutionService', `chinese_quiz validation failed: ${cqValidation.error}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: 'validation_failed',
          message: cqValidation.error,
          should_retry: true
        }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    // 0.5 词级重复度硬门禁 (spec §9): 台账判定重复出题 → 回 repeat_blocked, LLM 自纠换词
    const repeatBlock = await this.runVocabRepeatGate('chinese_quiz', toolCall, context)
    if (repeatBlock !== null) {
      return repeatBlock
    }

    // 1. 立即设置 pending 状态, 让卡片立即出现
    toolCall.approvalState = 'pending'
    this.recordLedgerServed('chinese_quiz', toolCall, context)

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = CHINESE_QUIZ_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `chinese_quiz answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `chinese_quiz 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'chinese_quiz cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未回答该题目' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `chinese_quiz answered: ${toolCall.id}`)
    this.recordStarEvent('chinese_quiz', toolCall, context, answerJson)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // number_puzzle 特殊路径: 与 math_quiz/english_quiz 类似, 挂起等待 NumberPuzzleCard 回答。
  // 卡片在 aboutToAppear 按 difficulty 自行洗牌, 这里不注入棋盘。
  // 历史会话的 legacy 工具名 huarongdao 由分发层兼容路由到这里。
  private async handleNumberPuzzle(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = NUMBER_PUZZLE_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '数字华容道'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 立即设置 pending 状态, 让卡片立即出现
    toolCall.approvalState = 'pending'

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = NUMBER_PUZZLE_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `number_puzzle answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `number_puzzle 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'number_puzzle cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成该谜题' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `number_puzzle answered: ${toolCall.id}`)
    this.recordStarEvent('number_puzzle', toolCall, context, answerJson)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // maze 特殊路径: 与 number_puzzle 类似, 挂起等待 MazeCard 回答。
  // 迷宫生成在后台完成并注入 toolCall.arguments (cells 网格 + 起点终点 + 收藏星)。
  private async handleMaze(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = MAZE_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '走迷宫'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 1. 立即设置 pending 状态, 让卡片立即出现
    toolCall.approvalState = 'pending'

    // 2. 后台生成迷宫并注入到 toolCall.arguments
    try {
      const parsed = JSON.parse(toolCall.arguments) as Record<string, Object>
      const difficulty = (parsed['difficulty'] as number) ?? 1
      const clampedDifficulty = Math.max(1, Math.min(4, difficulty))

      console.info('ToolExecutionService',
        `maze generation start: difficulty=${clampedDifficulty}`)

      // 走迷宫 v3.1: 尺寸按难度 9/11/13/15; 道具/宝箱/胡萝卜随难度递增; 挑战/大师档各一对传送门
      // 摆放配置统一走 MazeGame 共享表(与 MazeCard.generateFreshMaze 兜底一致, 防两处漂移)
      const mazeDiff = clampedDifficulty as MazeDifficulty
      const dims: MazeDimensions = getGridDimensions(mazeDiff)
      const extras: MazeExtras = getMazeExtras(mazeDiff)
      const carrotCount: number = getCarrotCount(mazeDiff)
      const maze = generateMaze(dims.rows, dims.cols, carrotCount, undefined, extras)

      // 序列化 cells(供 MazeCard 在 aboutToAppear 还原)
      parsed['cells'] = maze.cells as Object
      parsed['rows'] = maze.rows as Object
      parsed['cols'] = maze.cols as Object
      parsed['stars_total'] = maze.starsTotal as Object
      parsed['difficulty'] = clampedDifficulty as Object
      parsed['grid_size'] = getGridSizeLabel(mazeDiff) as Object
      toolCall.arguments = JSON.stringify(parsed)

      console.info('ToolExecutionService',
        `maze generated: rows=${maze.rows}, cols=${maze.cols}, stars=${maze.starsTotal}`)
    } catch (error) {
      console.error('ToolExecutionService', `maze generation exception: ${JSON.stringify(error)}`)
    }

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = MAZE_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `maze answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `maze 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'maze cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成该迷宫' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `maze answered: ${toolCall.id}`)
    this.recordStarEvent('maze', toolCall, context, answerJson)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // play_cartoon 特殊路径: 本地动画片播放 (spec 2026-11-10)。
  // 片源校验 / 单次与每日额度 / pending 守卫都在这里做; 播放页只负责播完回传结果。
  private async handlePlayCartoon(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = PLAY_CARTOON_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '看动画片'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    let videoId = ''
    try {
      const parsed = JSON.parse(toolCall.arguments) as Record<string, Object>
      const rawVideoId = parsed['video_id'] as string
      videoId = rawVideoId !== undefined && rawVideoId !== null ? rawVideoId : ''
    } catch (_error) {
      videoId = ''
    }
    if (videoId.trim() === '') {
      return this.buildCartoonErrorResult(toolCall, 'validation_failed', null, true)
    }

    const library = getCartoonLibraryService()
    const entry = library.findById(videoId)
    if (entry === null || entry.status !== 'ok' || !(await library.isUriReadable(entry.uri))) {
      if (entry !== null) {
        await library.markUnavailable(entry.id)
      }
      return this.buildCartoonErrorResult(toolCall, 'video_unavailable', null, true)
    }

    const watch = getCartoonWatchService()
    if (!watch.canStartNewEpisode()) {
      return this.buildCartoonErrorResult(toolCall, 'too_soon', null, false)
    }
    if (!watch.beginPending(toolCall.id)) {
      return this.buildCartoonErrorResult(toolCall, 'already_playing', null, false)
    }

    try {
      const decision = await watch.decideStart(entry.durationMs)
      if (!decision.allowed) {
        const snapshot = await watch.snapshot()
        return this.buildCartoonErrorResult(
          toolCall,
          decision.errorCode,
          snapshot,
          decision.errorCode === 'video_unavailable'
        )
      }

      // 把卡片/播放页需要的快照写进 arguments，避免 UI 再异步查库
      const enriched: Record<string, Object> = {
        'video_id': entry.id,
        'title': entry.title,
        'duration_ms': entry.durationMs,
        'uri': entry.uri,
        'series_title': entry.seriesTitle,
        'season': entry.season,
        'episode': entry.episode
      }
      toolCall.arguments = JSON.stringify(enriched)
      toolCall.approvalState = 'pending'

      let answerJson: string | null = null
      try {
        answerJson = await new Promise<string | null>((resolve) => {
          const existing = this.pendingAnswers.get(toolCall.id)
          if (existing !== undefined) {
            existing.resolve(null)
            this.pendingAnswers.delete(toolCall.id)
          }
          const snapshot = this.buildAskUserSnapshot(toolCall, context)
          snapshot.kind = PendingToolInteractionKind.ASK_USER
          snapshot.toolId = PLAY_CARTOON_TOOL_ID
          this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
          this.publishPendingInteractionChanged()
        })
      } catch (error) {
        console.error('ToolExecutionService', `play_cartoon answer callback failed: ${JSON.stringify(error)}`)
        toolCall.approvalState = 'denied'
        return new ToolResult(
          toolCall.id,
          JSON.stringify({ error: `play_cartoon 失败: ${JSON.stringify(error)}`, cancelled: true }),
          true,
          toolCall.displayName,
          toolCall.sourceLabel
        )
      }

      if (this.isCancelled()) {
        console.info('ToolExecutionService', 'play_cartoon cancelled by external stop')
        toolCall.approvalState = 'denied'
        return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
      }

      if (answerJson === null) {
        toolCall.approvalState = 'denied'
        return new ToolResult(
          toolCall.id,
          JSON.stringify({ cancelled: true, error: '小朋友没有打开播放页' }),
          true,
          toolCall.displayName,
          toolCall.sourceLabel
        )
      }

      toolCall.approvalState = 'answered'
      toolCall.approvalReason = answerJson
      console.info('ToolExecutionService', `play_cartoon answered: ${toolCall.id}`)
      return new ToolResult(
        toolCall.id,
        answerJson,
        false,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    } finally {
      watch.endPending(toolCall.id)
    }
  }

  /** 动画片失败/拒绝的统一返回；只有校验类错误标记 isError */
  private buildCartoonErrorResult(
    toolCall: ToolCall,
    errorCode: string,
    snapshot: CartoonQuotaSnapshot | null,
    shouldRetry: boolean
  ): ToolResult {
    const payload: Record<string, Object> = { 'error': errorCode }
    if (snapshot !== null) {
      payload['today_watched_seconds'] = Math.round(snapshot.dayMs / 1000)
      payload['daily_limit_seconds'] = Math.round(snapshot.dayLimitMs / 1000)
      payload['session_watched_seconds'] = Math.round(snapshot.sessionMs / 1000)
      payload['session_limit_seconds'] = Math.round(snapshot.sessionLimitMs / 1000)
    }
    if (shouldRetry) {
      payload['should_retry'] = true
    }
    if (errorCode === 'video_unavailable' || errorCode === 'validation_failed') {
      const available = this.buildAvailableCartoons()
      if (available.length > 0) {
        payload['available'] = available
      }
    }
    toolCall.approvalState = 'denied'
    return new ToolResult(
      toolCall.id,
      JSON.stringify(payload),
      shouldRetry,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  private buildAvailableCartoons(): CartoonAvailableItem[] {
    const available: CartoonAvailableItem[] = []
    const entries = getCartoonLibraryService().list()
    for (let i = 0; i < entries.length && available.length < 10; i++) {
      const entry = entries[i]
      if (entry.status !== 'ok') {
        continue
      }
      const item: CartoonAvailableItem = {
        id: entry.id,
        title: entry.title,
        duration_seconds: Math.round(entry.durationMs / 1000)
      }
      available.push(item)
    }
    return available
  }

  // sudoku 特殊路径: 与 maze 类似, 挂起等待 SudokuCard 回答。
  // 数独盘面在后台生成并注入 toolCall.arguments (givens / solution / size / boxRows / boxCols)。
  private async handleSudoku(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = SUDOKU_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '数独'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 1. 立即设置 pending 状态, 让卡片立即出现 (卡片先显示「生成中」占位)
    toolCall.approvalState = 'pending'

    // 2. 后台生成数独并注入到 toolCall.arguments
    try {
      const parsed = JSON.parse(toolCall.arguments) as Record<string, Object>
      const difficulty = (parsed['difficulty'] as number) ?? 1
      const clampedDifficulty = Math.max(1, Math.min(5, difficulty))

      console.info('ToolExecutionService',
        `sudoku generation start: difficulty=${clampedDifficulty}`)

      const board = generateSudoku(clampedDifficulty)
      const cfg = getDifficultyConfig(clampedDifficulty)

      // 序列化盘面 (供 SudokuCard 在 aboutToAppear 还原)
      parsed['size'] = board.size as Object
      parsed['box_rows'] = board.boxRows as Object
      parsed['box_cols'] = board.boxCols as Object
      parsed['difficulty'] = clampedDifficulty as Object
      parsed['grid_size'] = `${cfg.size}×${cfg.size}` as Object
      parsed['givens'] = board.givens as Object
      parsed['solution'] = board.solution as Object
      toolCall.arguments = JSON.stringify(parsed)

      console.info('ToolExecutionService',
        `sudoku generated: size=${board.size}, givens=${board.givens.filter(v => v !== 0).length}`)
    } catch (error) {
      console.error('ToolExecutionService', `sudoku generation exception: ${JSON.stringify(error)}`)
    }

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = SUDOKU_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `sudoku answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `sudoku 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'sudoku cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成该数独' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `sudoku answered: ${toolCall.id}`)
    this.recordStarEvent('sudoku', toolCall, context, answerJson)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // categorization 特殊路径: 与 math_quiz 类似, 挂起等待 CategorizationCard 回答。
  private async handleCategorization(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = CATEGORIZATION_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '分类小管家'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 预校验: AI 偶发会发出「某桶 0 件物品」等非法分布, 若进入 pending 态,
    // 卡片只渲染 ErrorPlaceholder 且永不调 onAnswer → handleCategorization 的 Promise
    // 永不 resolve → 会话卡死。这里提前用纯函数校验, 失败直接回 error ToolResult,
    // AI 收到错误后可据 message 自我修正并重新调用 categorization。
    const validation = validateAndNormalizeCategorization(toolCall.arguments)
    if (!validation.ok) {
      console.warn('ToolExecutionService', `categorization validation failed: ${validation.error}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: 'validation_failed',
          message: validation.error,
          should_retry: true
        }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'pending'

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = CATEGORIZATION_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `categorization answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `categorization 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'categorization cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成分类' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `categorization answered: ${toolCall.id}`)
    this.recordStarEvent('categorization', toolCall, context, answerJson)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // matching_pairs 特殊路径: 镜像 categorization, 挂起等待 MatchingPairsCard 回答。
  // 洗牌在卡片端种子化完成, 无后台工作。
  private async handleMatchingPairs(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = MATCHING_PAIRS_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '连一连'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 预校验: pairs 数量 / left·right 重复等非法数据在进入 pending 态之前拦截,
    // 失败直接回 error ToolResult, AI 收到错误后可据 message 自我修正重出。
    const matchingValidation = validateAndNormalizeMatchingPairs(toolCall.arguments)
    if (!matchingValidation.ok) {
      console.warn('ToolExecutionService', `matching_pairs validation failed: ${matchingValidation.error}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({
          error: 'validation_failed',
          message: matchingValidation.error,
          should_retry: true
        }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'pending'
    this.recordLedgerServed('matching_pairs', toolCall, context)

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = MATCHING_PAIRS_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `matching_pairs answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `matching_pairs 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'matching_pairs cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成配对' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `matching_pairs answered: ${toolCall.id}`)
    this.recordStarEvent('matching_pairs', toolCall, context, answerJson)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // memory_match 特殊路径: 挂起等待 MemoryMatchCard 回答。
  // 牌面布局由卡片在 aboutToAppear 内随机生成（镜像 number_puzzle 模式, 无 handler 注入）;
  // handler 只做难度规范化 + pending 等待 + 星星记录。
  private async handleMemoryMatch(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = MEMORY_MATCH_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '记忆翻牌'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 难度规范化: 非法值 clamp 回 1-5, 卡片侧仍有防御性兜底
    try {
      const parsed = JSON.parse(toolCall.arguments) as Record<string, Object>
      const difficulty = Math.max(1, Math.min(5, Math.floor((parsed['difficulty'] as number) ?? 1)))
      parsed['difficulty'] = difficulty as Object
      toolCall.arguments = JSON.stringify(parsed)
    } catch (_e) {
      // 参数不可解析时交给卡片侧兜底 (默认难度 1)
    }

    toolCall.approvalState = 'pending'
    this.recordLedgerServed('memory_match', toolCall, context)

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = MEMORY_MATCH_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `memory_match answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `memory_match 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'memory_match cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成记忆翻牌' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `memory_match answered: ${toolCall.id}`)
    this.recordStarEvent('memory_match', toolCall, context, answerJson)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // music_ear 特殊路径: 挂起等待 MusicEarCard 回答。
  // 题目由卡片内部生成（镜像 snake_game 模式, 无 handler 注入）;
  // handler 只做参数预校验 + pending 等待 + 星星记录。
  private async handleMusicEar(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = MUSIC_EAR_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '音符小耳朵'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    const validation = validateMusicEarArgs(toolCall.arguments)
    if (!validation.ok) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: 'validation_failed', message: validation.error, should_retry: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    } else {
      toolCall.arguments = JSON.stringify({
        drill: validation.drill,
        difficulty: validation.difficulty
      })
    }

    toolCall.approvalState = 'pending'
    this.recordLedgerServed('music_ear', toolCall, context)

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = MUSIC_EAR_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `music_ear answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `music_ear 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'music_ear cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成音符小耳朵' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `music_ear answered: ${toolCall.id}`)
    this.recordStarEvent('music_ear', toolCall, context, answerJson)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  private async handleChainFactory(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = CHAIN_FACTORY_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '连锁反应工厂'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    const validation: ChainFactoryArgsValidation = validateChainFactoryArgs(toolCall.arguments)
    if (!validation.ok) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: 'validation_failed', message: validation.error, should_retry: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }
    toolCall.arguments = JSON.stringify({ difficulty: validation.difficulty })

    toolCall.approvalState = 'pending'
    this.recordLedgerServed('chain_factory', toolCall, context)

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = CHAIN_FACTORY_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `chain_factory answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `chain_factory 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'chain_factory cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成连锁反应工厂' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `chain_factory answered: ${toolCall.id}`)
    this.recordStarEvent('chain_factory', toolCall, context, answerJson)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // whack_a_mole 特殊路径: 挂起等待 WhackAMoleCard 回答。
  // 地鼠刷新与计分由卡片内部运行（镜像 snake_game 模式, 无 handler 注入）;
  // handler 只做难度规范化 + pending 等待 + 星星记录。
  private async handleWhackAMole(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = WHACK_A_MOLE_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '开心打地鼠'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    const validation = validateWhackAMoleArgs(toolCall.arguments)
    if (!validation.ok) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: 'validation_failed', message: validation.error, should_retry: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }
    toolCall.arguments = JSON.stringify({ difficulty: validation.difficulty })

    toolCall.approvalState = 'pending'
    this.recordLedgerServed('whack_a_mole', toolCall, context)

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = WHACK_A_MOLE_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `whack_a_mole answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `whack_a_mole 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'whack_a_mole cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成开心打地鼠' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `whack_a_mole answered: ${toolCall.id}`)
    this.recordStarEvent('whack_a_mole', toolCall, context, answerJson)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  private async handleBubbleShooter(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = BUBBLE_SHOOTER_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '泡泡龙'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    const validation: BubbleShooterArgsValidation = validateBubbleShooterArgs(toolCall.arguments)
    if (!validation.ok) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: 'validation_failed', message: validation.error, should_retry: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }
    toolCall.arguments = JSON.stringify({ difficulty: validation.difficulty, learn_mode: validation.learnMode })

    toolCall.approvalState = 'pending'
    this.recordLedgerServed('bubble_shooter', toolCall, context)

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = BUBBLE_SHOOTER_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `bubble_shooter answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `bubble_shooter 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'bubble_shooter cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成泡泡龙' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `bubble_shooter answered: ${toolCall.id}`)
    this.recordStarEvent('bubble_shooter', toolCall, context, answerJson)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  private async handleRobotCoder(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = ROBOT_CODER_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '机器人编程'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    const validation: RobotCoderArgsValidation = validateRobotCoderArgs(toolCall.arguments)
    if (!validation.ok) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: 'validation_failed', message: validation.error, should_retry: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }
    toolCall.arguments = JSON.stringify({ difficulty: validation.difficulty, theme: validation.theme })

    toolCall.approvalState = 'pending'
    this.recordLedgerServed('robot_coder', toolCall, context)

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = ROBOT_CODER_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `robot_coder answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `robot_coder 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'robot_coder cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成机器人编程' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `robot_coder answered: ${toolCall.id}`)
    this.recordStarEvent('robot_coder', toolCall, context, answerJson)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // snake_game 特殊路径: 挂起等待 SnakeCard 回答。
  // 棋局由卡片内部运行（镜像 number_puzzle 模式, 无 handler 注入）;
  // handler 只做难度规范化 + pending 等待 + 星星记录。
  private async handleSnakeGame(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = SNAKE_GAME_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '贪吃蛇'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    // 难度规范化: 非法值 clamp 回 1-3, 卡片侧仍有防御性兜底
    try {
      const parsed = JSON.parse(toolCall.arguments) as Record<string, Object>
      const difficulty = Math.max(1, Math.min(3, Math.floor((parsed['difficulty'] as number) ?? 1)))
      parsed['difficulty'] = difficulty as Object
      toolCall.arguments = JSON.stringify(parsed)
    } catch (_e) {
      // 参数不可解析时交给卡片侧兜底 (默认难度 2)
    }

    toolCall.approvalState = 'pending'
    this.recordLedgerServed('snake_game', toolCall, context)

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = SNAKE_GAME_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `snake_game answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `snake_game 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'snake_game cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成贪吃蛇' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `snake_game answered: ${toolCall.id}`)
    this.recordStarEvent('snake_game', toolCall, context, answerJson)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // handwriting_practice 特殊路径: 与 number_puzzle 类似, 挂起等待 HandwritingCard 回答。
  // 孩子完成书写后调用 AI vision 评价, 将评价文字作为 ToolResult 返回。
  private async handleHandwriting(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = HANDWRITING_PRACTICE_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '学写字'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    toolCall.approvalState = 'pending'
    this.recordLedgerServed('handwriting_practice', toolCall, context)

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = HANDWRITING_PRACTICE_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `handwriting_practice answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `handwriting_practice 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'handwriting_practice cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成书写练习' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    // 解析结果生成反馈
    let evalText: string = ''
    try {
      const answer = JSON.parse(answerJson) as Record<string, Object>
      const handwritingBase64 = (answer['handwriting_base64'] as string) ?? ''
      const character = (answer['character'] as string) ?? '字'
      const charType = (answer['type'] as string) ?? 'letter'
      const completed = (answer['completed'] as boolean) ?? true

      if (!completed || handwritingBase64 === '') {
        // 放弃: 返回简单提示
        evalText = `小朋友这次没有完成${character}的书写，没关系，下次再来！`
      } else {
        // 调用 AI vision 评价
        evalText = await this.evaluateHandwriting(handwritingBase64, character, charType)
      }
    } catch (error) {
      console.error('ToolExecutionService', `Failed to evaluate handwriting: ${JSON.stringify(error)}`)
      evalText = '写得真棒！继续加油！'
    }

    const resultContent = JSON.stringify({ evaluation: evalText })
    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `handwriting_practice answered: ${toolCall.id}`)
    this.recordStarEvent('handwriting_practice', toolCall, context, answerJson)
    return new ToolResult(
      toolCall.id,
      resultContent,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // vertical_math 特殊路径: 与 categorization 类似, 挂起等待 VerticalMathCard 回答。
  // 回传 JSON 按 mode 区分: demo = {completed, operation, operand_a, operand_b, result, remainder, step_count};
  // practice = {mode:'practice', operation, difficulty, total, correct_count, attempt_count, best_streak, details}。
  // 仅 practice 模式授星 (走完演示不计分), 由 StarRewardService.computeStars 按 correct_count 计算。
  private async handleVerticalMath(toolCall: ToolCall, context: ToolExecutionContext): Promise<ToolResult> {
    toolCall.toolId = VERTICAL_MATH_TOOL_ID
    if (toolCall.displayName.trim() === '') {
      toolCall.displayName = '小小数学家'
    }
    toolCall.sourceType = ToolSourceType.BUILTIN
    if (toolCall.sourceLabel.trim() === '') {
      toolCall.sourceLabel = '内置工具'
    }
    toolCall.permissionLevel = ToolPermissionLevel.READ

    toolCall.approvalState = 'pending'

    let answerJson: string | null = null
    try {
      answerJson = await new Promise<string | null>((resolve) => {
        const existing = this.pendingAnswers.get(toolCall.id)
        if (existing !== undefined) {
          existing.resolve(null)
          this.pendingAnswers.delete(toolCall.id)
        }
        const snapshot = this.buildAskUserSnapshot(toolCall, context)
        snapshot.kind = PendingToolInteractionKind.ASK_USER
        snapshot.toolId = VERTICAL_MATH_TOOL_ID
        this.pendingAnswers.set(toolCall.id, new PendingToolAnswerRuntime(snapshot, resolve))
        this.publishPendingInteractionChanged()
      })
    } catch (error) {
      console.error('ToolExecutionService', `vertical_math answer callback failed: ${JSON.stringify(error)}`)
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `vertical_math 失败: ${JSON.stringify(error)}`, cancelled: true }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'vertical_math cancelled by external stop')
      toolCall.approvalState = 'denied'
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    if (answerJson === null) {
      toolCall.approvalState = 'denied'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ cancelled: true, error: '小朋友未完成竖式计算' }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.approvalState = 'answered'
    toolCall.approvalReason = answerJson
    console.info('ToolExecutionService', `vertical_math answered: ${toolCall.id}`)
    this.recordVerticalMathStars(answerJson, toolCall, context)
    return new ToolResult(
      toolCall.id,
      answerJson,
      false,
      toolCall.displayName,
      toolCall.sourceLabel
    )
  }

  // 竖式练习授星 (fire-and-forget): 仅 practice 模式回执计分; demo 演示走完不授星不写事件。
  private recordVerticalMathStars(
    answerJson: string,
    toolCall: ToolCall,
    context: ToolExecutionContext
  ): void {
    try {
      const payload = JSON.parse(answerJson) as Record<string, Object>
      if (payload['mode'] !== 'practice') {
        return
      }
      this.recordStarEvent('vertical_math', toolCall, context, answerJson)
    } catch (_e) {
      // 回执非 JSON (历史会话/异常) — 静默跳过授星
    }
  }

  // 调用 AI vision 模型评价书写
  private async evaluateHandwriting(
    base64Image: string,
    character: string,
    charType: string
  ): Promise<string> {
    try {
      // 遍历所有启用的 provider，找到第一个支持 vision 的模型
      const providerViewModel = getProviderViewModel()
      const providers: ModelProvider[] = await providerViewModel.loadProviders()

      let chosenProvider: ModelProvider | null = null
      let chosenModelId: string = ''

      for (let pi = 0; pi < providers.length; pi++) {
        const provider = providers[pi]
        if (provider === null) {
          continue
        }
        const models = provider.models
        for (let mi = 0; mi < models.length; mi++) {
          const model = models[mi]
          if (model === null) {
            continue
          }
          if (!model.isEnabled) {
            continue
          }
          if (!modelSupportsVision(model.id)) {
            continue
          }
          chosenProvider = provider
          chosenModelId = model.id
          break
        }
        if (chosenProvider !== null) {
          break
        }
      }

      if (chosenProvider === null || chosenModelId === '') {
        console.info('ToolExecutionService', 'no provider find')
        return '写得真不错！继续练习会越来越好的！'
      }

      const effectiveApiKey: string = getEffectiveApiKey(chosenProvider.id, chosenProvider.apiKey)
      if (effectiveApiKey === '') {
        return '写得很好，下次一定会更棒！'
      }

      // 构建 API 配置
      const apiConfig: AIApiConfig = {
        providerId: chosenProvider.id,
        providerType: chosenProvider.type,
        apiStyle: chosenProvider.apiStyle,
        apiKey: effectiveApiKey,
        baseUrl: chosenProvider.baseUrl
      }
      // 构造评价请求消息
      const typeLabel: string = charType === 'letter' ? '英文字母' : charType === 'number' ? '数字' : '汉字'
      const prompt: string = `请用鼓励的语气评价小朋友写的"${character}"（${typeLabel}）。

注意观察：
- 笔画方向是否正确
- 字形大小是否合适
- 整体是否端正

请给出1-2句鼓励性反馈，语气要温暖，像幼儿园老师对小朋友说话。用中文回复。`

      const attachment: MessageAttachment = new MessageAttachment(
        'handwriting_eval',
        AttachmentType.IMAGE,
        'handwriting.jpg',
        '',
        'image/jpeg',
        0
      )
      attachment.base64Data = base64Image

      const msg: RequestMessage = new RequestMessage('user', prompt)
      console.info('ToolExecutionService', `prompt, ${prompt}`)
      msg.attachments = [attachment]

      const apiResult = await ServiceRegistry.aiApi().sendChatRequest(
        apiConfig,
        [msg],
        chosenModelId
      )

      if (apiResult.success && apiResult.content.trim() !== '') {
        return apiResult.content.trim()
      }
      return '写得真好，继续练习会越来越棒！'
    } catch (error) {
      console.error('ToolExecutionService', `evaluateHandwriting failed: ${JSON.stringify(error)}`)
      return '写得很认真哦，下次一定会更好的！'
    }
  }

  // 执行单个工具调用
  async executeToolCall(
    toolCall: ToolCall,
    context: ToolExecutionContext = new ToolExecutionContext()
  ): Promise<ToolResult> {
    console.info('ToolExecutionService', `Executing tool call: ${toolCall.functionName} (${toolCall.id})`)

    // 检查是否已取消
    if (this.isCancelled()) {
      console.info('ToolExecutionService', `Tool execution cancelled: ${toolCall.functionName}`)
      return this.buildCancelledResult(toolCall, toolCall.displayName, toolCall.sourceLabel)
    }

    const normalizedFunctionName = this.normalizeFunctionName(toolCall.functionName)

    // === ask_user 特殊路径 ===
    // 人机交互工具, 不走通用 executor 和 write 审批 sheet, 由 AskUserCard 直接收集答案。
    if (isAskUserFunctionName(normalizedFunctionName)) {
      return await this.handleAskUser(toolCall, context)
    }

    // === math_quiz 特殊路径 ===
    // 数学游戏互动工具, 由 MathQuizCard 收集小朋友的答案。
    if (isMathQuizFunctionName(normalizedFunctionName)) {
      return await this.handleMathQuiz(toolCall, context)
    }

    // === math_teach 特殊路径 ===
    // 数学讲解板互动工具, 由 MathTeachCard 收集小朋友的讲解完成回执。
    if (isMathTeachFunctionName(normalizedFunctionName)) {
      return await this.handleMathTeach(toolCall, context)
    }

    // === english_quiz 特殊路径 ===
    // 英语趣味题互动工具（mode 六选一 + legacy question_type 兼容）, 由 components/english/EnglishQuizCard 收集小朋友的答案。
    if (isEnglishQuizFunctionName(normalizedFunctionName)) {
      return await this.handleEnglishQuiz(toolCall, context)
    }

    // === number_puzzle 特殊路径 ===
    // 数字华容道游戏互动工具, 由 NumberPuzzleCard 收集小朋友的答案。
    // isHuarongdaoFunctionName 是历史会话的 legacy 消息分发臂, 保留兼容。
    if (isNumberPuzzleFunctionName(normalizedFunctionName) ||
      isHuarongdaoFunctionName(normalizedFunctionName)) {
      return await this.handleNumberPuzzle(toolCall, context)
    }

    // === categorization 特殊路径 ===
    // 分类小管家互动工具, 由 CategorizationCard 收集小朋友的分类结果。
    if (isCategorizationFunctionName(normalizedFunctionName)) {
      return await this.handleCategorization(toolCall, context)
    }

    // === handwriting_practice 特殊路径 ===
    // 学写字互动工具, 由 HandwritingCard 收集小朋友的书写, 然后调用 AI vision 评价。
    if (isHandwritingPracticeFunctionName(normalizedFunctionName)) {
      return await this.handleHandwriting(toolCall, context)
    }

    // === vertical_math 特殊路径 ===
    // 竖式数学互动工具, 由 VerticalMathCard 收集孩子的计算结果。
    if (isVerticalMathFunctionName(normalizedFunctionName)) {
      return await this.handleVerticalMath(toolCall, context)
    }

    // === maze 特殊路径 ===
    // 走迷宫互动工具, 由 MazeCard 收集小朋友的移动 / 完成结果。
    if (isMazeFunctionName(normalizedFunctionName)) {
      return await this.handleMaze(toolCall, context)
    }

    // === play_cartoon 特殊路径 ===
    // 本地动画片播放, 由 CartoonCard 打开全屏播放页, 播完回传结果。
    if (isPlayCartoonFunctionName(normalizedFunctionName)) {
      return await this.handlePlayCartoon(toolCall, context)
    }

    // === sudoku 特殊路径 ===
    // 数独互动工具, 由 SudokuCard 收集孩子的填数 / 完成结果。
    if (isSudokuFunctionName(normalizedFunctionName)) {
      return await this.handleSudoku(toolCall, context)
    }

    // === picture_vocab 特殊路径 ===
    // 看图识词互动工具, 由 PictureVocabCard 收集小朋友的选项。
    if (isPictureVocabFunctionName(normalizedFunctionName)) {
      return await this.handlePictureVocab(toolCall, context)
    }

    // === listening_quiz 特殊路径 ===
    // 听力题互动工具, 由 ListeningQuizCard 收集小朋友的选项。
    if (isListeningQuizFunctionName(normalizedFunctionName)) {
      return await this.handleListeningQuiz(toolCall, context)
    }

    // === english_roleplay 特殊路径 ===
    // 英语小剧场 (2D 绘本 NPC 情景对话), 由 RoleplayCard 收集 4 轮对话的完成回执。
    if (isEnglishRoleplayFunctionName(normalizedFunctionName)) {
      return await this.handleEnglishRoleplay(toolCall, context)
    }

    // === pinyin_quiz 特殊路径 ===
    // 拼音题互动工具, 由 PinyinQuizCard 收集小朋友的选项。
    if (isPinyinQuizFunctionName(normalizedFunctionName)) {
      return await this.handlePinyinQuiz(toolCall, context)
    }

    // === matching_pairs 特殊路径 ===
    // 连一连配对互动工具, 由 MatchingPairsCard 收集小朋友的配对结果。
    if (isMatchingPairsFunctionName(normalizedFunctionName)) {
      return await this.handleMatchingPairs(toolCall, context)
    }

    // === memory_match 特殊路径 ===
    // 记忆翻牌互动工具, 由 MemoryMatchCard 收集小朋友的配对结果。
    if (isMemoryMatchFunctionName(normalizedFunctionName)) {
      return await this.handleMemoryMatch(toolCall, context)
    }

    // === snake_game 特殊路径 ===
    // 贪吃蛇互动工具, 由 SnakeCard 收集小朋友的对局结果。
    if (isSnakeGameFunctionName(normalizedFunctionName)) {
      return await this.handleSnakeGame(toolCall, context)
    }

    // === music_ear 特殊路径 ===
    // 音符小耳朵听觉训练, 由 MusicEarCard 收集最好一轮的练习结果。
    if (isMusicEarFunctionName(normalizedFunctionName)) {
      return await this.handleMusicEar(toolCall, context)
    }
    if (isChainFactoryFunctionName(normalizedFunctionName)) {
      return await this.handleChainFactory(toolCall, context)
    }

    // === whack_a_mole 特殊路径 ===
    // 打地鼠互动工具, 由 WhackAMoleCard 收集一局的得分结果。
    if (isWhackAMoleFunctionName(normalizedFunctionName)) {
      return await this.handleWhackAMole(toolCall, context)
    }

    // === bubble_shooter 特殊路径 ===
    // 泡泡龙互动小游戏, 由 BubbleShooterCard 收集本次 session 的最好成绩。
    if (isBubbleShooterFunctionName(normalizedFunctionName)) {
      return await this.handleBubbleShooter(toolCall, context)
    }

    // 机器人编程启蒙, 由 RobotCoderCard 收集本次 session 的通关结果。
    if (isRobotCoderFunctionName(normalizedFunctionName)) {
      return await this.handleRobotCoder(toolCall, context)
    }

    // === hanzi_card 特殊路径 ===
    // 汉字小课堂讲解卡, 由 HanziCard 收集「我学会了」完成回执。
    if (isHanziCardFunctionName(normalizedFunctionName)) {
      return await this.handleHanziCard(toolCall, context)
    }

    // === pinyin_card 特殊路径 ===
    // 拼音小课堂讲解卡, 由 PinyinCard 收集「我学会了」完成回执。
    if (isPinyinCardFunctionName(normalizedFunctionName)) {
      return await this.handlePinyinCard(toolCall, context)
    }

    // === picture_talk 特殊路径 ===
    // 看图说话卡, 由 PictureTalkCard 收集孩子的口语表达结果。
    if (isPictureTalkFunctionName(normalizedFunctionName)) {
      return await this.handlePictureTalk(toolCall, context)
    }

    // === chinese_quiz 特殊路径 ===
    // 语文小练习 (四 mode 路由), 由 ChineseQuizCard 收集小朋友的选项 / 排序。
    if (isChineseQuizFunctionName(normalizedFunctionName)) {
      return await this.handleChineseQuiz(toolCall, context)
    }

    // === map_card 特殊路径 ===
    // 中国地图小课堂讲解卡, 由 MapCard 收集「我学会了」完成回执。
    if (isMapCardFunctionName(normalizedFunctionName)) {
      return await this.handleMapCard(toolCall, context)
    }

    // === map_quiz 特殊路径 ===
    // 中国地图出题 (choice/locate/write), 由 MapQuizCard 收集小朋友的作答。
    if (isMapQuizFunctionName(normalizedFunctionName)) {
      return await this.handleMapQuiz(toolCall, context)
    }

    // === map_puzzle 特殊路径 ===
    // 中国地图拼图, 由 MapPuzzleCard 拖拽/点击拼完省份后回执（含 stars）。
    if (isMapPuzzleFunctionName(normalizedFunctionName)) {
      return await this.handleMapPuzzle(toolCall, context)
    }

    // === room_english 特殊路径 ===
    // 客餐厅 3D 英语探索讲解卡, 由 RoomEnglishCard 收集「我学会了」完成回执。
    if (isRoomEnglishFunctionName(normalizedFunctionName)) {
      return await this.handleRoomEnglish(toolCall, context)
    }

    // === city_english 特殊路径 ===
    // 小词城 3D 英语探索讲解卡, 由 CityEnglishCard 收集「我学会了」完成回执。
    if (isCityEnglishFunctionName(normalizedFunctionName)) {
      return await this.handleCityEnglish(toolCall, context)
    }

    // === farm_english 特殊路径 ===
    // 阳光农场 3D 英语探索讲解卡, 由 FarmEnglishCard 收集「我学会了」完成回执。
    if (isFarmEnglishFunctionName(normalizedFunctionName)) {
      return await this.handleFarmEnglish(toolCall, context)
    }

    // === airport_english 特殊路径 ===
    // 3D 机场英语探索讲解卡, 由 AirportEnglishCard 收集「我学会了」完成回执。
    if (isAirportEnglishFunctionName(normalizedFunctionName)) {
      return await this.handleAirportEnglish(toolCall, context)
    }

    // === christmas_english 特殊路径 ===
    // 3D 圣诞村英语探索讲解卡, 由 ChristmasEnglishCard 收集「我学会了」完成回执。
    if (isChristmasEnglishFunctionName(normalizedFunctionName)) {
      return await this.handleChristmasEnglish(toolCall, context)
    }

    // === cozy_farm_english 特殊路径 ===
    // 暖阳农场 3D 英语探索讲解卡, 由 CozyFarmEnglishCard 收集「我学会了」完成回执。
    if (isCozyFarmEnglishFunctionName(normalizedFunctionName)) {
      return await this.handleCozyFarmEnglish(toolCall, context)
    }

    // === construction_site_english 特殊路径 ===
    // 3D 工地英语探索讲解卡, 由 ConstructionSiteEnglishCard 收集「我学会了」完成回执。
    if (isConstructionSiteEnglishFunctionName(normalizedFunctionName)) {
      return await this.handleConstructionSiteEnglish(toolCall, context)
    }

    // === number_blocks 特殊路径 ===
    // 认数字 Numberblocks 讲解卡, 由 NumberBlocksCard 收集「我学会了」完成回执。
    if (isNumberBlocksFunctionName(normalizedFunctionName)) {
      return await this.handleNumberBlocks(toolCall, context)
    }

    // 通过函数名获取工具 ID
    const toolId = this.resolveToolId(normalizedFunctionName)
    if (toolId === undefined) {
      const displayName = normalizedFunctionName !== '' ? normalizedFunctionName : 'null'
      console.error('ToolExecutionService', `Tool not found: ${displayName}`)
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `未知工具: ${displayName}` }),
        true,
        displayName,
        toolCall.sourceLabel
      )
    }

    const registeredTool = this.registry.getTool(toolId)
    if (registeredTool === undefined) {
      console.error('ToolExecutionService', `Registered tool not found: ${toolId}`)
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `工具未注册: ${toolId}` }),
        true,
        toolCall.displayName,
        toolCall.sourceLabel
      )
    }

    toolCall.toolId = registeredTool.id
    toolCall.displayName = registeredTool.config.name
    toolCall.sourceType = registeredTool.config.sourceType
    toolCall.sourceLabel = registeredTool.config.sourceLabel
    toolCall.permissionLevel = registeredTool.config.permissionLevel
    toolCall.approvalPolicy = registeredTool.config.approvalPolicy

    const approved = await this.requestApprovalIfNeeded(toolCall, registeredTool, context)
    if (!approved) {
      const denialMessage = toolCall.approvalReason.trim() !== '' ? toolCall.approvalReason : '用户拒绝了工具调用'
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: denialMessage, cancelled: true }),
        true,
        registeredTool.config.name,
        registeredTool.config.sourceLabel
      )
    }

    // 获取工具执行器
    const executor = this.registry.getToolExecutor(toolId)
    if (executor === undefined) {
      console.error('ToolExecutionService', `Executor not found for tool: ${toolId}`)
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `工具执行器未找到: ${toolId}` }),
        true,
        registeredTool.config.name,
        registeredTool.config.sourceLabel
      )
    }

    try {
      // 执行工具
      const startTime = Date.now()
      const result = await executor.execute(toolCall.arguments)

      // 执行完成后再次检查是否取消（避免返回已取消的结果）
      if (this.isCancelled()) {
        console.info('ToolExecutionService', `Tool execution cancelled after completion: ${toolCall.functionName}`)
        return this.buildCancelledResult(toolCall, registeredTool.config.name, registeredTool.config.sourceLabel)
      }

      const duration = Date.now() - startTime
      console.info('ToolExecutionService', `Tool ${toolCall.functionName} completed in ${duration}ms`)

      // grant_star 后置星星记录
      // executor 只返回 JSON 结果, 真正的 StarRewardService.recordEvent 需要真实的 toolCall.id 和 sessionId
      if (isGrantStarFunctionName(normalizedFunctionName)) {
        this.recordStarEvent('chat_correct', toolCall, context, result)
      }

      let isError = false
      try {
        const parsed = JSON.parse(result) as Record<string, Object>
        isError = parsed.isError === true || parsed.error !== undefined
      } catch (_error) {}

      return new ToolResult(
        toolCall.id,
        result,
        isError,
        registeredTool.config.name,
        registeredTool.config.sourceLabel
      )
    } catch (error) {
      console.error('ToolExecutionService', `Tool execution error: ${JSON.stringify(error)}`)
      return new ToolResult(
        toolCall.id,
        JSON.stringify({ error: `工具执行失败: ${JSON.stringify(error)}` }),
        true,
        registeredTool.config.name,
        registeredTool.config.sourceLabel
      )
    }
  }

  // 批量执行工具调用（串行，避免多个确认框并发弹出）
  async executeToolCalls(
    toolCalls: ToolCall[],
    context: ToolExecutionContext = new ToolExecutionContext()
  ): Promise<ToolResult[]> {
    console.info('ToolExecutionService', `Executing ${toolCalls.length} tool calls`)

    // 检查是否已取消
    if (this.isCancelled()) {
      console.info('ToolExecutionService', 'Tool execution cancelled before batch execution')
      return toolCalls.map(tc => new ToolResult(
        tc.id,
        JSON.stringify({ error: '工具执行已取消', cancelled: true }),
        true,
        tc.displayName,
        tc.sourceLabel
      ))
    }

    const results: ToolResult[] = []
    for (let i = 0; i < toolCalls.length; i++) {
      results.push(await this.executeToolCall(toolCalls[i], context))
    }
    return results
  }

  // 检查工具是否可用
  isToolAvailable(functionName: string): boolean {
    const normalizedFunctionName = this.normalizeFunctionName(functionName)
    const toolId = this.resolveToolId(normalizedFunctionName)
    return toolId !== undefined
  }
}

// 导出单例实例获取方法
export function getToolExecutionService(): ToolExecutionService {
  return ToolExecutionService.getInstance()
}

/** map_puzzle 回执是否为「中途取消」（不记星事件） */
function isCancelledPuzzlePayload(answerJson: string): boolean {
  try {
    const payload = JSON.parse(answerJson) as Record<string, Object>
    return payload['cancelled'] === true
  } catch (_e) {
    return false
  }
}
