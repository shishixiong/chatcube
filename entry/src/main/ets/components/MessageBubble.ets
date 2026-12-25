import {
  ChatMessage,
  MessageRole,
  MessageAttachment,
  AttachmentType,
  ToolCall,
  ToolResult,
  SearchReference
} from '../models/ChatModels'
import { Markdown, MarkdownController } from '@luvi/lv-markdown-in'
import { pasteboard } from '@kit.BasicServicesKit'
import { showToast } from '../utils/ToastUtil'
import { pickLocalizedText } from '../utils/LocalizedTextUtils'
import { shouldShowAssistantMessageToolbar } from '../utils/MessageBubbleDisplayUtils'
import { AskUserCard } from './AskUserCard'
import { MathQuizCard } from './MathQuizCard'
import { MathTeachCard } from './MathTeachCard'
import { EnglishQuizCard } from './english/EnglishQuizCard'
import { NumberPuzzleCard } from './NumberPuzzleCard'
import { HandwritingCard, HandwritingResult } from './HandwritingCard'
import { CategorizationCard, CategorizationResult } from './CategorizationCard'
import { MazeCard } from './MazeCard'
import { SudokuCard } from './SudokuCard'
import { PictureVocabCard } from './PictureVocabCard'
import { ListeningQuizCard } from './ListeningQuizCard'
import { findRoleplayScenario } from '../config/RoleplayScripts'
import { PinyinQuizCard } from './PinyinQuizCard'
import { MatchingPairsCard } from './MatchingPairsCard'
import { MemoryMatchCard } from './MemoryMatchCard'
import { SnakeCard } from './SnakeCard'
import { ChainFactoryCard } from './ChainFactoryCard'
import { WhackAMoleCard } from './WhackAMoleCard'
import { VerticalMathCard } from './VerticalMathCard'
import { HanziCard } from './HanziCard'
import { PinyinCard } from './PinyinCard'
import { PictureTalkCard } from './PictureTalkCard'
import { ChineseQuizCard } from './chinese/ChineseQuizCard'
import { MapCard } from './map/MapCard'
import { MapPuzzleCard } from './map/MapPuzzleCard'
import { MapQuizCard } from './map/MapQuizCard'
import { CartoonCard } from './cartoon/CartoonCard'
import { HtmlPreviewCard } from './HtmlPreviewCard'
import { MermaidPreviewCard } from './MermaidPreviewCard'
import { TypingDots } from './TypingDots'
import { CubeSpinnerBubble, CubeSpinnerLight } from './loading/CubeSpinner'
import { AssistantAvatarView } from './AssistantAvatar'
import { AdaptiveImageThumbnail } from './AdaptiveImageThumbnail'
import { ImageGenerationToolResult } from './chat/ImageGenerationToolResult'
import { MusicGenerationToolResult } from './chat/MusicGenerationToolResult'
import { hilog } from '@kit.PerformanceAnalysisKit'
import { SymbolGlyphModifier } from '@kit.ArkUI'
import { getAppUiState } from '../state/AppUiState'
import {
  getMarkdownBlockSpacing,
  getMarkdownQuotePadding,
  getMarkdownTextLineHeight,
  getMarkdownTitleLineHeights,
  getMarkdownTitleSizes
} from '../utils/MarkdownTypographyUtils'
import { withColorAlpha } from '../utils/ColorAlphaUtils'
import { bubbleShooterDifficultyLabel } from '../utils/BubbleShooterValidation'
import { isSearchToolFunctionName, isSearchToolId, isAskUserFunctionName, isScrapeWebFunctionName, isSearchWebFunctionName, isImageGenerationFunctionName, isMathQuizFunctionName, isMathTeachFunctionName, isEnglishQuizFunctionName, isHuarongdaoFunctionName, isNumberPuzzleFunctionName, isHandwritingPracticeFunctionName, isCategorizationFunctionName, isVerticalMathFunctionName, isMusicGenerationFunctionName, isMazeFunctionName, isSudokuFunctionName, isPictureVocabFunctionName, isListeningQuizFunctionName, isPinyinQuizFunctionName, isMatchingPairsFunctionName, isMemoryMatchFunctionName, isSnakeGameFunctionName, isHanziCardFunctionName, isPinyinCardFunctionName, isPictureTalkFunctionName, isChineseQuizFunctionName, isMapCardFunctionName, isMapQuizFunctionName, isMapPuzzleFunctionName, isRoomEnglishFunctionName, isCityEnglishFunctionName, isFarmEnglishFunctionName, isAirportEnglishFunctionName, isChristmasEnglishFunctionName, isCozyFarmEnglishFunctionName, isNumberBlocksFunctionName, isMusicEarFunctionName, isPlayCartoonFunctionName, isChainFactoryFunctionName, isConstructionSiteEnglishFunctionName, isWhackAMoleFunctionName, isBubbleShooterFunctionName, isRobotCoderFunctionName, isEnglishRoleplayFunctionName } from '../utils/SearchToolIdentityUtils'
import { MessagePart, MessagePartKind, ToolPartStatus } from '../models/MessageParts'
import {
  ensureMessageParts,
  groupMessageParts,
  MessagePartBlock,
  MessagePartBlockKind,
  resolveStepAnswerPayload
} from '../utils/ChatMessagePartsHelper'
import { resolveToolSymbol } from '../utils/ToolIconMapping'
import { buildToolTitle } from '../utils/ToolTitleBuilder'
import { fingerprintLongString } from '../utils/MessageSignatureUtils'
import { image } from '@kit.ImageKit'
import { fileIo } from '@kit.CoreFileKit'
import { fileUri } from '@kit.CoreFileKit'
import { photoAccessHelper } from '@kit.MediaLibraryKit'

const DOMAIN = 0x0002
const TAG = 'MessageBubble'

/** room_english 回执里的 words（物品 id 列表），用于时间线回看这次点开了哪些物品。 */
function readRoomEnglishWords(payload: string): string[] {
  const words: string[] = []
  if (payload === '') {
    return words
  }
  try {
    const parsed = JSON.parse(payload) as Record<string, Object>
    const list = parsed['words'] as Object[]
    if (list !== undefined && list !== null && Array.isArray(list)) {
      for (let i = 0; i < list.length; i++) {
        const item = list[i]
        if (typeof item === 'string') {
          words.push(item as string)
        }
      }
    }
  } catch (_e) {
    return words
  }
  return words
}

/** city_english 回执里的 words（单词 id 列表），结构同 room_english，用于时间线回看。 */
function readCityEnglishWords(payload: string): string[] {
  return readRoomEnglishWords(payload)
}

/** farm_english 回执里的 words（本次点开的单词 id 列表），结构同 room/city。 */
function readFarmEnglishWords(payload: string): string[] {
  return readRoomEnglishWords(payload)
}

/** airport_english 回执里的 words（本次点开的单词 id 列表），结构同 farm。 */
function readAirportEnglishWords(payload: string): string[] {
  return readRoomEnglishWords(payload)
}

/** christmas_english 回执里的 words（本次点开的单词 id 列表），结构同 farm。 */
function readChristmasEnglishWords(payload: string): string[] {
  return readRoomEnglishWords(payload)
}

/** cozy_farm_english 回执里的 words（本次点开的单词 id 列表），结构同 farm。 */
function readCozyFarmEnglishWords(payload: string): string[] {
  return readRoomEnglishWords(payload)
}

/** construction_site_english 回执里的 words（本次点开的单词 id 列表），结构同 farm。 */
function readConstructionSiteEnglishWords(payload: string): string[] {
  return readRoomEnglishWords(payload)
}

/** number_blocks 回执里的 numbers（本次进过舞台的数字，升序）。 */
function readNumberBlocksNumbers(payload: string): number[] {
  const numbers: number[] = []
  if (payload === '') {
    return numbers
  }
  try {
    const parsed = JSON.parse(payload) as Record<string, Object>
    const list = parsed['numbers'] as Object[]
    if (list !== undefined && list !== null && Array.isArray(list)) {
      for (let i = 0; i < list.length; i++) {
        const item = list[i]
        if (typeof item === 'number') {
          numbers.push(item as number)
        }
      }
    }
  } catch (_e) {
    return numbers
  }
  return numbers
}

// 翻译目标语言配置
interface TranslateLanguage {
  code: string
  name: string
  nativeName: string
}

enum ContentSegmentType {
  MARKDOWN = 'markdown',
  HTML = 'html',
  MERMAID = 'mermaid',
  CODE = 'code'
}

// 内容分段（用于可预览代码块内联渲染）
interface ContentSegment {
  type: ContentSegmentType
  renderContent: string
  language?: string
}

interface ImageAttachmentEntry {
  attachment: MessageAttachment
  originalIndex: number
}

interface ImagePartPreviewEntry {
  src: string
  previewId: string
}

interface ToolSearchResultItemPayload {
  title?: string
  url?: string
  snippet?: string
}

interface ToolSearchResultPayload {
  query?: string
  searchEngine?: string
  results?: ToolSearchResultItemPayload[]
}

interface HostedWebSearchDetailItem {
  label: string
  value: string
}

interface AskUserTimelineQuestion {
  id: string
  question: string
  selectionType: string
}

interface AskUserTimelineAnswer {
  id: string
  question: string
  answer: string
  skipped: boolean
}

@ComponentV2
export struct MessageBubble {
  @Param message: ChatMessage = new ChatMessage('', MessageRole.USER, '')
  @Param renderSignature: string = ''
  @Param contentRenderSignature: string = ''
  @Param showHeader: boolean = true  // 是否显示消息头部（模型信息）
  @Param currentModelId: string = ''  // 当前会话的模型 ID（用于图标匹配回退）
  @Param assistantAvatarSymbol: string = 'AI'
  @Param assistantAvatarColor: string = '#4E6F9E'
  @Param assistantAvatarCacheKey: number = 0
  @Param themeRenderKey: string = ''
  @Param isMultiSelectMode: boolean = false  // 是否处于多选模式
  @Param isSelected: boolean = false  // 是否被选中
  @Param isEditing: boolean = false  // 是否处于编辑状态（被编辑的消息高亮显示）
  @Param previewContent: string = ''  // 编辑时的实时预览内容
  @Param previewAttachments: MessageAttachment[] = []  // 编辑时的实时预览附件
  @Local isReasoningExpanded: boolean = false  // 用户显式展开/折叠状态
  @Local reasoningElapsedMs: number = 0         // 流式中已思考毫秒数,驱动 UI 刷新
  @Local reasoningAutoPreview: boolean = false  // 流式中自动进入的预览态,用户切换后置 false
  @Local reasoningShimmerAlpha: number = 1.0    // shimmer 呼吸动画透明度
  @Local searchStepPulseScale: number = 1.0
  @Local searchStepPulseOpacity: number = 1.0
  // timeline 模式下: 每条 reasoning step 自己的展开/折叠状态用 key 列表跟踪;
  // - 包含 `${createdAt}` 表示用户手动展开
  // - 包含 `!${createdAt}` 表示用户手动折叠 (用于覆盖 active reasoning 的默认展开行为)
  // 未在列表中: 默认折叠, 但流式中正在思考的 active reasoning 仍默认展开
  @Local expandedReasoningKeys: string[] = []
  // timeline 工具 step 的展开状态; ask_user 已回答后默认收起到标题行。
  @Local expandedToolStepKeys: string[] = []
  @Local translatedText: string = ''  // 翻译结果
  @Local isTranslating: boolean = false  // 是否正在翻译
  @Local showTranslation: boolean = false  // 是否显示翻译结果
  @Local isTranslationExpanded: boolean = true  // 翻译结果是否展开
  @Local currentTranslateLang: string = ''  // 当前翻译的目标语言
  @Local showLatexPreview: boolean = false
  @Local latexPreviewPixelMap: image.PixelMap | null = null
  @Local latexPreviewScale: number = 1
  @Local latexPreviewLastScale: number = 1
  @Local latexPreviewOffsetX: number = 0
  @Local latexPreviewOffsetY: number = 0
  @Local latexPreviewLastOffsetX: number = 0
  @Local latexPreviewLastOffsetY: number = 0
  // 深色模式状态（用于主题适配）
  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }
  // 主题颜色（从 ThemeService 同步）
  private get themeUserBubble(): string {
    return getAppUiState().themeUserBubble
  }
  private get themeUserBubbleText(): string {
    return getAppUiState().themeUserBubbleText
  }
  private get themeAiBubble(): string {
    return getAppUiState().themeAiBubble
  }
  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }
  private get themePrimaryLight(): string {
    return getAppUiState().themePrimaryLight
  }

  // 聊天字体大小
  @Param chatFontSize: number = 15

  // ========== Markdown 配置 ==========
  // MarkdownController 实例
  private markdownController: MarkdownController = new MarkdownController()
  private reasoningMarkdownController: MarkdownController = new MarkdownController()
  private translationMarkdownController: MarkdownController = new MarkdownController()
  private partMarkdownControllers: Map<string, MarkdownController> = new Map()
  private partMarkdownControllerTexts: Map<string, string> = new Map()
  private multiSelectTouchStartX: number = 0
  private multiSelectTouchStartY: number = 0
  private multiSelectTouchActive: boolean = false
  private static readonly MULTI_SELECT_TAP_THRESHOLD_VP: number = 8

  // ========== 流式渲染优化 ==========
  // lv-markdown-in 负责 Markdown 渲染；上游 ThrottleUtil 控制状态刷新频率。
  private boundMessageId: string = ''
  private translationRequestToken: number = 0
  // Reasoning 计时
  private reasoningStartAt: number = 0
  private reasoningTimerId: number = -1
  private reasoningShimmerTimerId: number = -1
  private searchStepPulseTimerId: number = -1
  private reasoningScroller: Scroller = new Scroller()
  private get speakingMessageId(): string {
    return getAppUiState().speakingMessageId
  }
  // 聊天图片紧凑展示参数
  private compactImageMaxHeight: number = 100
  private compactImageContainerWidth: number = 180
  private compactImageGap: number = 6
  private cachedDisplayContent: string = ''
  private cachedHasDisplayAttachments: boolean = false
  private cachedHasPreviewTextContent: boolean = false
  private cachedHasMessageTextContent: boolean = false
  private cachedHasToolbarPayload: boolean = false
  private cachedReadonlyTranslatedText: string = ''
  private cachedPreviewImageEntries: ImageAttachmentEntry[] = []
  private cachedMessageImageEntries: ImageAttachmentEntry[] = []
  private cachedMessageFileAttachments: MessageAttachment[] = []
  private cachedPreviewImageGridRows: number[] = []
  private cachedMessageImageGridRows: number[] = []
  private derivedCacheSignature: string = ''
  private markdownRuntimeOptionsSignature: string = ''
  private finalizedMarkdownRenderTextCache: Map<string, string> = new Map()

  @Event onRegenerate: () => void = () => {}
  @Event onCopy: () => void = () => {}
  @Event onDelete: () => void = () => {}
  @Event onEdit: () => void = () => {}
  @Event onCancelEdit: () => void = () => {}  // 取消编辑回调
  @Event onShareMessage: () => void = () => {}
  @Event onTranslate: (content: string, targetLang: string, callback: (result: string, errorMessage: string) => void) => void = () => {}
  // 图片点击预览回调
  @Event onImageClick: (images: Array<string>, index: number, sourceIds: Array<string>) => void =
    (_images: Array<string>, _index: number, _sourceIds: Array<string>): void => {}
  @Event onOpenLink: (title: string, url: string) => void = () => {}
  // TTS朗读回调
  @Event onTTS: (messageId: string, content: string) => void = () => {}
  @Event onTTSStop: () => void = () => {}
  @Event onContentLayoutChange: () => void = () => {}
  @Event onInteractiveContentResize: () => void = () => {}
  // 多选模式回调
  @Event onSelect: (messageId: string) => void = () => {}
  @Event onEnterMultiSelect: (messageId: string) => void = () => {}
  // ask_user 答复回调: 用户在 AskUserCard 点击提交后, 经此链路回到 ChatPage.handleAskUserAnswer
  @Event onAskUserAnswer: (toolCallId: string, answerJson: string) => void = () => {}
  // 写字工具大屏模式入口 (handwriting 大屏 sheet)
  @Event onOpenHandwritingSheet: (toolCall: ToolCall) => void = () => {}
  @Event onOpenMazeSheet: (toolCall: ToolCall) => void = () => {}
  @Event onOpenChainFactorySheet: (toolCall: ToolCall) => void = () => {}
  @Event onOpenWhackAMoleSheet: (toolCall: ToolCall) => void = () => {}
  @Event onOpenBubbleShooterSheet: (toolCall: ToolCall) => void = () => {}
  @Event onOpenRobotCoderSheet: (toolCall: ToolCall) => void = () => {}
  // 中国地图课/题大屏 sheet 入口 (地图在气泡内太小, 参考 maze/handwriting 模式)
  @Event onOpenMapCardSheet: (toolCall: ToolCall) => void = () => {}
  @Event onOpenMapPuzzleSheet: (toolCall: ToolCall) => void = () => {}
  @Event onOpenMapQuizSheet: (toolCall: ToolCall) => void = () => {}
  // 客餐厅 3D 英语探索 sheet 入口（3D 场景在气泡内太小，必须全屏）
  @Event onOpenRoomEnglishSheet: (toolCall: ToolCall) => void = () => {}
  // 小词城 3D 英语探索 sheet 入口（3D 场景在气泡内太小，必须全屏）
  @Event onOpenCityEnglishSheet: (toolCall: ToolCall) => void = () => {}
  // 阳光农场 3D 英语探索 sheet 入口（3D 场景在气泡内太小，必须全屏）
  @Event onOpenFarmEnglishSheet: (toolCall: ToolCall) => void = () => {}
  @Event onOpenAirportEnglishSheet: (toolCall: ToolCall) => void = () => {}
  @Event onOpenChristmasEnglishSheet: (toolCall: ToolCall) => void = () => {}
  @Event onOpenCozyFarmEnglishSheet: (toolCall: ToolCall) => void = () => {}
  // 3D 工地英语探索 sheet 入口（3D 场景在气泡内太小，必须全屏）
  @Event onOpenConstructionSiteEnglishSheet: (toolCall: ToolCall) => void = () => {}
  @Event onOpenNumberBlocksSheet: (toolCall: ToolCall) => void = () => {}
  // 音符小耳朵 sheet 入口（键盘 + 练习流程在气泡内太小，必须全屏）
  @Event onOpenMusicEarSheet: (toolCall: ToolCall) => void = () => {}
  // 英语小剧场 sheet 入口（2D 绘本对话在气泡内太小，必须全屏）
  @Event onOpenRoleplaySheet: (toolCall: ToolCall) => void = () => {}
  // 本地动画片播放页入口（视频必须全屏横屏）
  @Event onOpenCartoonPlayer: (toolCall: ToolCall) => void = () => {}

  // 支持的翻译语言列表
  private translateLanguages: TranslateLanguage[] = [
    { code: 'zh-CN', name: 'Chinese', nativeName: '简体中文' },
    { code: 'en', name: 'English', nativeName: 'English' },
    { code: 'zh-TW', name: 'Traditional Chinese', nativeName: '繁體中文' },
    { code: 'ja', name: 'Japanese', nativeName: '日本語' },
    { code: 'ko', name: 'Korean', nativeName: '한국어' },
    { code: 'fr', name: 'French', nativeName: 'Français' },
    { code: 'de', name: 'German', nativeName: 'Deutsch' },
    { code: 'it', name: 'Italian', nativeName: 'Italiano' },
    { code: 'es', name: 'Spanish', nativeName: 'Español' }
  ]

  private getPrimaryTouchPoint(event: TouchEvent): TouchObject | null {
    if (event.changedTouches && event.changedTouches.length > 0) {
      return event.changedTouches[0]
    }
    if (event.touches && event.touches.length > 0) {
      return event.touches[0]
    }
    return null
  }

  private resetMultiSelectTouchState(): void {
    this.multiSelectTouchActive = false
    this.multiSelectTouchStartX = 0
    this.multiSelectTouchStartY = 0
  }

  private handleMultiSelectTouch(event: TouchEvent): void {
    if (!this.isMultiSelectMode) {
      return
    }
    const touchPoint = this.getPrimaryTouchPoint(event)
    switch (event.type) {
      case TouchType.Down:
        if (touchPoint === null) {
          this.resetMultiSelectTouchState()
          return
        }
        this.multiSelectTouchStartX = touchPoint.x
        this.multiSelectTouchStartY = touchPoint.y
        this.multiSelectTouchActive = true
        break
      case TouchType.Move:
        if (!this.multiSelectTouchActive || touchPoint === null) {
          return
        }
        if (Math.abs(touchPoint.x - this.multiSelectTouchStartX) > MessageBubble.MULTI_SELECT_TAP_THRESHOLD_VP ||
          Math.abs(touchPoint.y - this.multiSelectTouchStartY) > MessageBubble.MULTI_SELECT_TAP_THRESHOLD_VP) {
          this.multiSelectTouchActive = false
        }
        break
      case TouchType.Up:
        if (this.multiSelectTouchActive && touchPoint !== null &&
          Math.abs(touchPoint.x - this.multiSelectTouchStartX) <= MessageBubble.MULTI_SELECT_TAP_THRESHOLD_VP &&
          Math.abs(touchPoint.y - this.multiSelectTouchStartY) <= MessageBubble.MULTI_SELECT_TAP_THRESHOLD_VP) {
          event.stopPropagation()
          this.onSelect(this.message.id)
        }
        this.resetMultiSelectTouchState()
        break
      case TouchType.Cancel:
        this.resetMultiSelectTouchState()
        break
      default:
        break
    }
  }

  aboutToAppear(): void {
    this.syncMessageScopedState()
    this.syncDerivedRenderCaches()
    // 翻译内容动态变化，使用新的 Controller
    this.translationMarkdownController = new MarkdownController()

    // 配置 Markdown 样式
    this.configureMarkdownStyles()

    this.isReasoningExpanded = false
    this.syncReasoningRuntime()
    this.syncSearchStepPulseRuntime()
  }

  aboutToDisappear(): void {
    this.stopReasoningTimer()
    this.stopReasoningShimmer()
    this.stopSearchStepPulse()
  }

  // 消息状态变化回调（优化跳动点动画性能）
  @Monitor('message')
  onMessageStateChange(): void {
    this.syncMessageScopedState()
    this.syncDerivedRenderCaches()
    this.syncReasoningRuntime()
    this.syncSearchStepPulseRuntime()
  }

  @Monitor('contentRenderSignature')
  onContentRenderSignatureChange(): void {
    this.syncMessageScopedState()
    this.syncDerivedRenderCaches()
    this.syncReasoningRuntime()
    this.syncSearchStepPulseRuntime()
    this.syncMarkdownRuntimeOptions()
  }

  @Monitor('previewContent')
  onPreviewContentChange(): void {
    this.syncDerivedRenderCaches()
  }

  @Monitor('previewAttachments')
  onPreviewAttachmentsChange(): void {
    this.syncDerivedRenderCaches()
  }

  @Monitor('isEditing')
  onIsEditingChange(): void {
    this.syncDerivedRenderCaches()
  }

  @Monitor('currentModelId')
  onCurrentModelIdChange(): void {
    this.syncDerivedRenderCaches()
  }

  @Monitor('translatedText')
  onTranslatedTextChange(): void {
    this.syncDerivedRenderCaches()
  }

  private syncMessageScopedState(): void {
    if (this.message.id === this.boundMessageId) {
      return
    }
    this.boundMessageId = this.message.id
    this.resetMessageScopedState()
  }

  private resetMessageScopedState(): void {
    this.translationRequestToken++
    this.isReasoningExpanded = false
    this.reasoningAutoPreview = false
    this.reasoningElapsedMs = 0
    this.reasoningStartAt = 0
    this.reasoningShimmerAlpha = 1.0
    this.searchStepPulseScale = 1.0
    this.searchStepPulseOpacity = 1.0
    this.expandedReasoningKeys = []
    this.expandedToolStepKeys = []
    this.stopReasoningTimer()
    this.stopReasoningShimmer()
    this.stopSearchStepPulse()
    this.translatedText = ''
    this.isTranslating = false
    this.showTranslation = false
    this.isTranslationExpanded = true
    this.currentTranslateLang = ''
    this.partMarkdownControllers.clear()
    this.partMarkdownControllerTexts.clear()
    this.markdownRuntimeOptionsSignature = ''
    this.finalizedMarkdownRenderTextCache.clear()
    // latex 预览状态: 切换消息时若上一条打开过预览, 必须复位避免新消息加载旧 pixelMap
    this.showLatexPreview = false
    this.latexPreviewPixelMap = null
    this.latexPreviewScale = 1
    this.latexPreviewLastScale = 1
    this.latexPreviewOffsetX = 0
    this.latexPreviewOffsetY = 0
    this.latexPreviewLastOffsetX = 0
    this.latexPreviewLastOffsetY = 0
    // 派生缓存指纹失效, 下一次 ensureDerivedRenderCaches 会重算
    this.derivedCacheSignature = ''
  }

  // 流式拿到第一段 reasoning 时启动定时器,每 120ms 刷新已思考时长,驱动 UI 计数和 shimmer
  private startReasoningTimer(): void {
    if (this.reasoningTimerId !== -1) {
      return
    }
    this.reasoningStartAt = Date.now()
    this.reasoningElapsedMs = 0
    this.reasoningTimerId = setInterval(() => {
      this.reasoningElapsedMs = Date.now() - this.reasoningStartAt
    }, 120)
  }

  private stopReasoningTimer(): void {
    if (this.reasoningTimerId === -1) {
      return
    }
    clearInterval(this.reasoningTimerId)
    this.reasoningTimerId = -1
  }

  private startReasoningShimmer(): void {
    if (this.reasoningShimmerTimerId !== -1) {
      return
    }
    let high = false
    this.reasoningShimmerTimerId = setInterval(() => {
      high = !high
      this.getUIContext().animateTo({ duration: 700, curve: Curve.EaseInOut }, () => {
        this.reasoningShimmerAlpha = high ? 0.55 : 1.0
      })
    }, 700)
  }

  private stopReasoningShimmer(): void {
    if (this.reasoningShimmerTimerId !== -1) {
      clearInterval(this.reasoningShimmerTimerId)
      this.reasoningShimmerTimerId = -1
    }
    this.reasoningShimmerAlpha = 1.0
  }

  private startSearchStepPulse(): void {
    if (this.searchStepPulseTimerId !== -1) {
      return
    }
    let high = false
    this.searchStepPulseScale = 1.0
    this.searchStepPulseOpacity = 1.0
    this.searchStepPulseTimerId = setInterval(() => {
      high = !high
      this.getUIContext().animateTo({ duration: 760, curve: Curve.EaseInOut }, () => {
        this.searchStepPulseScale = high ? 1.08 : 0.92
        this.searchStepPulseOpacity = high ? 1.0 : 0.52
      })
    }, 760)
  }

  private stopSearchStepPulse(): void {
    if (this.searchStepPulseTimerId !== -1) {
      clearInterval(this.searchStepPulseTimerId)
      this.searchStepPulseTimerId = -1
    }
    this.searchStepPulseScale = 1.0
    this.searchStepPulseOpacity = 1.0
  }

  private isSearchToolStepInProgress(part: MessagePart): boolean {
    return isSearchWebFunctionName(part.toolName) &&
      (part.toolStatus === ToolPartStatus.PENDING || part.toolStatus === ToolPartStatus.RUNNING)
  }

  private hasSearchToolStepInProgress(): boolean {
    for (let i = 0; i < this.message.parts.length; i++) {
      const part = this.message.parts[i]
      if (part.kind === MessagePartKind.TOOL && this.isSearchToolStepInProgress(part)) {
        return true
      }
    }
    return false
  }

  private syncSearchStepPulseRuntime(): void {
    if (this.hasSearchToolStepInProgress()) {
      this.startSearchStepPulse()
      return
    }
    this.stopSearchStepPulse()
  }

  // 根据消息当前状态驱动 reasoning 计时器/shimmer/自动预览的开关
  private syncReasoningRuntime(): void {
    const isGenerating = this.message.isGenerating
    const hasReasoning = this.message.reasoningContent.length > 0
    const usesPartsTimeline = this.shouldRenderPartsTimeline()
    if (isGenerating && hasReasoning) {
      if (this.reasoningTimerId === -1) {
        this.startReasoningTimer()
      }
      if (usesPartsTimeline) {
        this.stopReasoningShimmer()
        this.reasoningAutoPreview = false
        return
      }
      if (this.reasoningShimmerTimerId === -1) {
        this.startReasoningShimmer()
      }
      // 用户没主动操作时,流式中默认进入预览态
      if (!this.isReasoningExpanded && !this.reasoningAutoPreview) {
        this.reasoningAutoPreview = true
      }
      // 流式中滚动到思考内容底部,跟随最新输出
      if (this.reasoningAutoPreview) {
        this.reasoningScroller.scrollEdge(Edge.Bottom)
      }
    } else {
      this.stopReasoningTimer()
      this.stopReasoningShimmer()
      if (!isGenerating) {
        // 生成结束自动收起 preview,让用户看到完整对话内容
        this.reasoningAutoPreview = false
      }
    }
  }

  private buildAttachmentSignature(attachments: MessageAttachment[]): string {
    if (attachments.length <= 0) {
      return '0'
    }
    const segments: string[] = []
    for (let i = 0; i < attachments.length; i++) {
      const attachment = attachments[i]
      segments.push([
        attachment.id,
        attachment.type,
        attachment.name,
        attachment.filePath,
        attachment.mimeType,
        attachment.size.toString(),
        attachment.base64Data.length.toString()
      ].join(':'))
    }
    return segments.join('|')
  }

  private buildDerivedCacheSignature(): string {
    return [
      this.message.id,
      this.message.role,
      this.message.timestamp.toString(),
      this.contentRenderSignature,
      this.message.modelId,
      this.message.modelName,
      fingerprintLongString(this.message.content),
      fingerprintLongString(this.message.reasoningContent),
      this.message.isGenerating ? '1' : '0',
      this.message.isSearching ? '1' : '0',
      this.currentModelId,
      this.isEditing ? '1' : '0',
      fingerprintLongString(this.previewContent),
      fingerprintLongString(this.translatedText),
      this.buildAttachmentSignature(this.previewAttachments),
      this.buildAttachmentSignature(this.message.attachments)
    ].join('\u0001')
  }

  private ensureDerivedRenderCaches(): void {
    const nextSignature = this.buildDerivedCacheSignature()
    if (nextSignature === this.derivedCacheSignature) {
      return
    }
    this.derivedCacheSignature = nextSignature
    this.syncDerivedRenderCaches()
  }

  private syncDerivedRenderCaches(): void {
    this.cachedDisplayContent = this.computeDisplayContent()
    this.cachedHasDisplayAttachments = this.isEditing ? this.previewAttachments.length > 0 : this.message.hasAttachments()
    this.cachedHasPreviewTextContent = this.cachedDisplayContent.length > 0
    this.cachedHasMessageTextContent = this.message.content.trim().length > 0
    this.cachedHasToolbarPayload = this.cachedHasMessageTextContent || this.message.hasAttachments()
    this.cachedReadonlyTranslatedText = this.convertTaskListToReadonly(this.translatedText)
    this.cachedPreviewImageEntries = this.buildImageAttachmentEntries(this.previewAttachments)
    this.cachedMessageImageEntries = this.buildImageAttachmentEntries(this.message.attachments, true)
    this.cachedMessageFileAttachments = this.getFileAttachments(this.message.attachments)
    this.cachedPreviewImageGridRows = this.buildImageGridRows(this.cachedPreviewImageEntries.length)
    this.cachedMessageImageGridRows = this.buildImageGridRows(this.cachedMessageImageEntries.length)
  }

  private getMarkdownRuntimeOptionsSignature(): string {
    return this.message.isGenerating ? 'generating' : 'stable'
  }

  private shouldEnableMarkdownTextSelection(): boolean {
    // lv-markdown-in 懒渲染在文本选择开启时会自动回退普通渲染。
    // 生成中优先保证长文实时渲染性能，结束后恢复文本选择/复制能力。
    return !this.message.isGenerating
  }

  private applyMarkdownLazyRender(controller: MarkdownController): void {
    controller
      .setLazyRender(true)
      .setLazyPreloadBlockCount(3)
  }

  private applyMarkdownTextSelection(controller: MarkdownController): void {
    controller.setTextSelectionEnable(this.shouldEnableMarkdownTextSelection())
  }

  private syncMarkdownRuntimeOptions(force: boolean = false): void {
    const nextSignature = this.getMarkdownRuntimeOptionsSignature()
    if (!force && nextSignature === this.markdownRuntimeOptionsSignature) {
      return
    }
    this.markdownRuntimeOptionsSignature = nextSignature
    this.applyMarkdownLazyRender(this.markdownController)
    this.applyMarkdownTextSelection(this.markdownController)
    this.applyMarkdownLazyRender(this.reasoningMarkdownController)
    this.applyMarkdownLazyRender(this.translationMarkdownController)
    this.partMarkdownControllers.forEach((controller: MarkdownController) => {
      this.applyMarkdownLazyRender(controller)
      this.applyMarkdownTextSelection(controller)
    })
  }

  private applyMarkdownTableTextColors(
    controller: MarkdownController,
    titleColor: ResourceColor,
    normalTextColor: ResourceColor,
    interleaveTextColor: ResourceColor
  ): void {
    controller.setTableTitleTextColor(titleColor)
    controller.setTableNormalTextColor(normalTextColor)
    controller.setTableInterleaveTextColor(interleaveTextColor)
  }

  // 配置 Markdown 样式
  private configureMarkdownStyles(): void {
    const uiState = getAppUiState()
    const titleColor = uiState.themeMarkdownTitle
    const textColor = uiState.themeMarkdownText
    const reasoningTextColor = uiState.themeTextSecondary
    const quoteBgColor = uiState.themeMarkdownQuoteBg
    const linkColor = uiState.themeMarkdownLink
    const linkBgColor = uiState.themeMarkdownLinkBg
    const inlineCodeBgColor = uiState.themeMarkdownCodeBg
    const inlineCodeTextColor = uiState.themeMarkdownCodeText
    const tableBgColor = uiState.themeMarkdownTableBg
    const tableHeaderBgColor = uiState.themeMarkdownTableHeaderBg
    const tableAltBgColor = uiState.themeMarkdownTableAltBg
    const tableBorderColor = uiState.themeMarkdownTableBorder
    const codeTheme = this.isDarkMode ? 'dark' : 'light'

    // 数学公式颜色接口需要 number（ARGB），不能直接传 ResourceColor
    const latexTextColor = this.isDarkMode ? 0xFFE0E0E0 : 0xFF333333
    const latexTextColorSecondary = 0xFF999999

    const fs = this.chatFontSize
    const mainTextSize = fs - 1
    const compactTextSize = fs - 2
    const mainTitleSizes = getMarkdownTitleSizes(mainTextSize)
    const compactTitleSizes = getMarkdownTitleSizes(compactTextSize, true)
    const mainBlockSpacing = getMarkdownBlockSpacing(mainTextSize)
    const compactBlockSpacing = getMarkdownBlockSpacing(compactTextSize, true)
    const mainQuotePadding = getMarkdownQuotePadding(mainTextSize)
    const compactQuotePadding = getMarkdownQuotePadding(compactTextSize, true)

    // 配置主内容 Markdown
    const markdownController = this.markdownController
    const reasoningMarkdownController = this.reasoningMarkdownController
    const translationMarkdownController = this.translationMarkdownController

    markdownController
      .setTitleColor(titleColor)
      .setTextColor(textColor)
      .setTextSize(mainTextSize)
      .setTextLineHeight(getMarkdownTextLineHeight(mainTextSize))
      .setTitleSize(mainTitleSizes)
      .setTitleLineHeight(getMarkdownTitleLineHeights(mainTitleSizes))
      .setQuoteBackgroundColor(quoteBgColor)
      .setQuoteBorderColor(linkColor)
      .setQuotePadding(mainQuotePadding)
      .setHyperlinkTextColor(linkColor)
      .setHyperlinkBackgroundColor(linkBgColor)
      .setInlineCodeColor(inlineCodeTextColor)
      .setInlineCodeBackgroundColor(inlineCodeBgColor)
      .setCodeBlockTheme(codeTheme)
      .setLatexMathTextColor(latexTextColor)
      .setLatexMathTextSize(fs + 2)
      .setTableBackgroundColor(tableBgColor)
      .setTableTitleBackgroundColor(tableHeaderBgColor)
      .setTableInterleaveBackgroundColor(tableAltBgColor)
      .setTableOuterBorderColor(tableBorderColor)
      .setTableInnerBorderColor(tableBorderColor)
      .setUlPointColor(textColor)
      .setLineColor(tableBorderColor)
      .setFootnoteTextColor(linkColor)
      .setHyperlinkClickListener((title: string, src: string): boolean => {
        return this.openWebSheetForLink(title, src)
      })
      .setImageClickListener((src: string): boolean => {
        return this.openImagePreviewForMarkdownSource(src, this.message.content)
      })
      .setLatexClickListener((_text: string, pixelMap: image.PixelMap): boolean => {
        this.latexPreviewPixelMap = pixelMap
        this.showLatexPreview = true
        return true
      })
      .setCodeCopyListener((code: string) => {
        this.copyToClipboard(code)
      })
      .setTextSelectionEnable(this.shouldEnableMarkdownTextSelection())
      .setTextSelectionCopyListener((text: string) => {
        this.copyToClipboard(text)
      })
    this.applyMarkdownLazyRender(markdownController)
    this.applyMarkdownTableTextColors(markdownController, titleColor, textColor, textColor)
    markdownController.setBlockSpacing(mainBlockSpacing)

    // 配置推理内容 Markdown（更紧凑）
    reasoningMarkdownController
      .setTitleColor(reasoningTextColor)
      .setTextColor(reasoningTextColor)
      .setTextSize(compactTextSize)
      .setTextLineHeight(getMarkdownTextLineHeight(compactTextSize, true))
      .setTitleSize(compactTitleSizes)
      .setTitleLineHeight(getMarkdownTitleLineHeights(compactTitleSizes, true))
      .setQuoteBackgroundColor(quoteBgColor)
      .setQuoteBorderColor(linkColor)
      .setQuotePadding(compactQuotePadding)
      .setHyperlinkTextColor(linkColor)
      .setHyperlinkBackgroundColor(linkBgColor)
      .setInlineCodeColor(inlineCodeTextColor)
      .setInlineCodeBackgroundColor(inlineCodeBgColor)
      .setCodeBlockTheme(codeTheme)
      .setLatexMathTextColor(latexTextColorSecondary)
      .setLatexMathTextSize(fs)
      .setTableBackgroundColor(tableBgColor)
      .setTableTitleBackgroundColor(tableHeaderBgColor)
      .setTableInterleaveBackgroundColor(tableAltBgColor)
      .setTableOuterBorderColor(tableBorderColor)
      .setTableInnerBorderColor(tableBorderColor)
      .setUlPointColor(reasoningTextColor)
      .setLineColor(tableBorderColor)
      .setFootnoteTextColor(linkColor)
      .setHyperlinkClickListener((title: string, src: string): boolean => {
        return this.openWebSheetForLink(title, src)
      })
      .setImageClickListener((src: string): boolean => {
        return this.openImagePreviewForMarkdownSource(src, this.message.reasoningContent)
      })
      .setLatexClickListener((_text: string, pixelMap: image.PixelMap): boolean => {
        this.latexPreviewPixelMap = pixelMap
        this.showLatexPreview = true
        return true
      })
      .setCodeCopyListener((code: string) => {
        this.copyToClipboard(code)
      })
    this.applyMarkdownLazyRender(reasoningMarkdownController)
    this.applyMarkdownTableTextColors(reasoningMarkdownController, reasoningTextColor, reasoningTextColor, reasoningTextColor)
    reasoningMarkdownController.setBlockSpacing(compactBlockSpacing)

    // 配置翻译内容 Markdown
    translationMarkdownController
      .setTitleColor(titleColor)
      .setTextColor(textColor)
      .setTextSize(compactTextSize)
      .setTextLineHeight(getMarkdownTextLineHeight(compactTextSize, true))
      .setTitleSize(compactTitleSizes)
      .setTitleLineHeight(getMarkdownTitleLineHeights(compactTitleSizes, true))
      .setQuoteBackgroundColor(quoteBgColor)
      .setQuoteBorderColor(linkColor)
      .setQuotePadding(compactQuotePadding)
      .setHyperlinkTextColor(linkColor)
      .setHyperlinkBackgroundColor(linkBgColor)
      .setInlineCodeColor(inlineCodeTextColor)
      .setInlineCodeBackgroundColor(inlineCodeBgColor)
      .setCodeBlockTheme(codeTheme)
      .setLatexMathTextColor(latexTextColor)
      .setLatexMathTextSize(this.chatFontSize)
      .setTableBackgroundColor(tableBgColor)
      .setTableTitleBackgroundColor(tableHeaderBgColor)
      .setTableInterleaveBackgroundColor(tableAltBgColor)
      .setTableOuterBorderColor(tableBorderColor)
      .setTableInnerBorderColor(tableBorderColor)
      .setUlPointColor(textColor)
      .setLineColor(tableBorderColor)
      .setFootnoteTextColor(linkColor)
      .setHyperlinkClickListener((title: string, src: string): boolean => {
        return this.openWebSheetForLink(title, src)
      })
      .setImageClickListener((src: string): boolean => {
        return this.openImagePreviewForMarkdownSource(src, this.translatedText)
      })
      .setLatexClickListener((_text: string, pixelMap: image.PixelMap): boolean => {
        this.latexPreviewPixelMap = pixelMap
        this.showLatexPreview = true
        return true
      })
      .setCodeCopyListener((code: string) => {
        this.copyToClipboard(code)
      })
    this.applyMarkdownLazyRender(translationMarkdownController)
    this.applyMarkdownTableTextColors(translationMarkdownController, titleColor, textColor, textColor)
    translationMarkdownController.setBlockSpacing(compactBlockSpacing)
    this.configurePartMarkdownControllers()
    this.syncMarkdownRuntimeOptions(true)
  }

  private configurePartMarkdownController(controller: MarkdownController): void {
    const uiState = getAppUiState()
    const titleColor = uiState.themeMarkdownTitle
    const textColor = uiState.themeMarkdownText
    const quoteBgColor = uiState.themeMarkdownQuoteBg
    const linkColor = uiState.themeMarkdownLink
    const linkBgColor = uiState.themeMarkdownLinkBg
    const inlineCodeBgColor = uiState.themeMarkdownCodeBg
    const inlineCodeTextColor = uiState.themeMarkdownCodeText
    const tableBgColor = uiState.themeMarkdownTableBg
    const tableHeaderBgColor = uiState.themeMarkdownTableHeaderBg
    const tableAltBgColor = uiState.themeMarkdownTableAltBg
    const tableBorderColor = uiState.themeMarkdownTableBorder
    const codeTheme = this.isDarkMode ? 'dark' : 'light'
    const latexTextColor = this.isDarkMode ? 0xFFE0E0E0 : 0xFF333333
    const fs = this.chatFontSize
    const mainTextSize = fs - 1
    const mainTitleSizes = getMarkdownTitleSizes(mainTextSize)

    controller
      .setTitleColor(titleColor)
      .setTextColor(textColor)
      .setTextSize(mainTextSize)
      .setTextLineHeight(getMarkdownTextLineHeight(mainTextSize))
      .setTitleSize(mainTitleSizes)
      .setTitleLineHeight(getMarkdownTitleLineHeights(mainTitleSizes))
      .setQuoteBackgroundColor(quoteBgColor)
      .setQuoteBorderColor(linkColor)
      .setQuotePadding(getMarkdownQuotePadding(mainTextSize))
      .setHyperlinkTextColor(linkColor)
      .setHyperlinkBackgroundColor(linkBgColor)
      .setInlineCodeColor(inlineCodeTextColor)
      .setInlineCodeBackgroundColor(inlineCodeBgColor)
      .setCodeBlockTheme(codeTheme)
      .setLatexMathTextColor(latexTextColor)
      .setLatexMathTextSize(fs + 2)
      .setTableBackgroundColor(tableBgColor)
      .setTableTitleBackgroundColor(tableHeaderBgColor)
      .setTableInterleaveBackgroundColor(tableAltBgColor)
      .setTableOuterBorderColor(tableBorderColor)
      .setTableInnerBorderColor(tableBorderColor)
      .setUlPointColor(textColor)
      .setLineColor(tableBorderColor)
      .setFootnoteTextColor(linkColor)
      .setHyperlinkClickListener((title: string, src: string): boolean => {
        return this.openWebSheetForLink(title, src)
      })
      .setImageClickListener((src: string): boolean => {
        return this.openImagePreviewForMarkdownSource(src, this.message.content)
      })
      .setLatexClickListener((_text: string, pixelMap: image.PixelMap): boolean => {
        this.latexPreviewPixelMap = pixelMap
        this.showLatexPreview = true
        return true
      })
      .setCodeCopyListener((code: string) => {
        this.copyToClipboard(code)
      })
      .setTextSelectionEnable(this.shouldEnableMarkdownTextSelection())
      .setTextSelectionCopyListener((text: string) => {
        this.copyToClipboard(text)
      })
    this.applyMarkdownLazyRender(controller)
    this.applyMarkdownTableTextColors(controller, titleColor, textColor, textColor)
    controller.setBlockSpacing(getMarkdownBlockSpacing(mainTextSize))
  }

  private configurePartMarkdownControllers(): void {
    this.partMarkdownControllers.forEach((controller: MarkdownController) => {
      this.configurePartMarkdownController(controller)
    })
  }

  private getPartMarkdownController(
    blockIndex: number,
    partIndex: number,
    segmentIndex: number,
    content: string
  ): MarkdownController {
    const key = this.message.id + '_' + blockIndex.toString() + '_' + partIndex.toString() + '_' + segmentIndex.toString()
    let controller = this.partMarkdownControllers.get(key)
    const previousText = this.partMarkdownControllerTexts.get(key)
    if (controller === undefined || previousText !== content) {
      controller = new MarkdownController()
      this.configurePartMarkdownController(controller)
      this.partMarkdownControllers.set(key, controller)
      this.partMarkdownControllerTexts.set(key, content)
    }
    return controller
  }

  // 生成中统一走 V2 单 Markdown 增量渲染; 终态仍走 V1 稳定路径。
  private shouldUseStreamRendererV2(): boolean {
    return this.message.isGenerating
  }

  @Monitor('themeRenderKey')
  onThemeRenderKeyChange(): void {
    this.configureMarkdownStyles()
  }

  // 字体大小变化监听
  @Monitor('chatFontSize')
  onFontSizeChange(): void {
    this.configureMarkdownStyles()
  }

  build() {
    Column() {
      // 编辑状态标签（点击可取消编辑）
      if (this.isEditing) {
        Row() {
          SymbolGlyph($r('sys.symbol.square_and_pencil'))
            .fontSize(10)
            .fontColor([this.themePrimary])

          Text($r('app.string.editing_message'))
            .fontSize(10)
            .fontColor(this.themePrimary)
            .margin({ left: 4 })
        }
        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
        .backgroundColor(this.themeAiBubble)
        .borderRadius(10)
        .margin({ bottom: 4 })
        .alignSelf(ItemAlign.End)
        .onClick(() => {
          this.onCancelEdit()
        })
      }

      if (this.message.role === MessageRole.USER) {
        this.UserMessage()
      } else if (this.shouldShowStandaloneTypingIndicator()) {
        this.StandaloneTypingIndicator()
      } else {
        this.AssistantMessage()
      }
    }
    .width('100%')
    // 入退场动画: 仅 opacity, 不再用方向性 translate。
    // 原因: transition 是组件级, LazyForEach 复用未启用时, 滚出 cachedCount 后再
    // 回到视野会重新构造组件并重播该动画, 让用户误以为"消息重新加载"。
    // 缩到 150ms + 去掉 translate 让 GPU 走 compositor-only, 减少叠加可见性。
    // 真正消除重建开销需要给 MessageBubble 加 @Reusable, 后续单独 PoC。
    .transition(TransitionEffect.OPACITY.animation({ duration: 150, curve: Curve.EaseOut }))
  }

  private shouldShowStandaloneTypingIndicator(): boolean {
    return this.message.role === MessageRole.ASSISTANT &&
      this.message.isGenerating &&
      !this.message.isSearching &&
      this.message.parts.length === 0 &&
      this.message.content.length === 0 &&
      this.message.reasoningContent.length === 0 &&
      !this.message.hasAttachments() &&
      this.message.toolCalls.length === 0 &&
      this.message.toolResults.length === 0
  }

  private notifyInteractiveContentResize(): void {
    this.onInteractiveContentResize()
  }

  // 处理翻译
  private handleTranslate(targetLang: string): void {
    if (this.isTranslating) {
      return
    }
    this.notifyInteractiveContentResize()
    const requestToken = ++this.translationRequestToken
    const requestMessageId = this.message.id
    this.isTranslating = true
    this.showTranslation = true
    this.isTranslationExpanded = true
    this.translatedText = ''
    this.currentTranslateLang = targetLang

    this.onTranslate(this.message.content, targetLang, (result: string, errorMessage: string) => {
      if (requestToken !== this.translationRequestToken || this.message.id !== requestMessageId) {
        return
      }
      this.translatedText = result
      this.isTranslating = false
      if (result === '' && errorMessage !== '') {
        showToast(this.getUIContext(), errorMessage, 3000)
      }
    })
  }

  // 获取显示内容（编辑模式下使用预览内容）
  private computeDisplayContent(): string {
    if (this.isEditing) {
      return this.previewContent
    }
    return this.message.content
  }

  private getDisplayContent(): string {
    this.ensureDerivedRenderCaches()
    return this.cachedDisplayContent
  }

  // 检查内容是否包含完整的 HTML 代码块
  private hasHtmlBlocks(content: string): boolean {
    return /```html?\s*\n[\s\S]*?```/i.test(content)
  }

  private hasMermaidBlocks(content: string): boolean {
    return /```mermaid\s*\n[\s\S]*?```/i.test(content)
  }

  private hasPreviewableCodeBlocks(content: string): boolean {
    return this.hasHtmlBlocks(content) || this.hasMermaidBlocks(content)
  }

  private isCodeFenceAtLineStart(content: string, index: number): boolean {
    if (index < 0 || index >= content.length) {
      return false
    }
    if (content.substring(index, index + 3) !== '```') {
      return false
    }
    let lineStart = index
    while (lineStart > 0 && content.charAt(lineStart - 1) !== '\n') {
      lineStart--
    }
    const prefix = content.substring(lineStart, index)
    return prefix.length <= 3 && prefix.trim().length === 0
  }

  private isClosingCodeFenceLine(line: string): boolean {
    const trimmed = line.trim()
    if (!trimmed.startsWith('```')) {
      return false
    }
    for (let i = 0; i < trimmed.length; i++) {
      if (trimmed.charAt(i) !== '`') {
        return false
      }
    }
    return true
  }

  private findNextCodeFenceStart(content: string, startIndex: number): number {
    let index = content.indexOf('```', startIndex)
    while (index >= 0) {
      if (this.isCodeFenceAtLineStart(content, index)) {
        return index
      }
      index = content.indexOf('```', index + 3)
    }
    return -1
  }

  private findClosingCodeFenceStart(content: string, startIndex: number): number {
    let index = this.findNextCodeFenceStart(content, startIndex)
    while (index >= 0) {
      const lineEnd = content.indexOf('\n', index)
      const fenceLine = content.substring(index, lineEnd >= 0 ? lineEnd : content.length).trim()
      if (this.isClosingCodeFenceLine(fenceLine)) {
        return index
      }
      index = this.findNextCodeFenceStart(content, index + 3)
    }
    return -1
  }

  private normalizeCodeFenceLanguage(info: string): string {
    const trimmed = info.trim()
    if (trimmed === '') {
      return ''
    }
    const spaceIndex = trimmed.search(/\s/)
    const language = spaceIndex >= 0 ? trimmed.substring(0, spaceIndex) : trimmed
    return language.length > 24 ? language.substring(0, 24) : language
  }

  private pushStreamingMarkdownSegment(segments: ContentSegment[], content: string): void {
    if (content.trim().length === 0) {
      return
    }
    segments.push({
      type: ContentSegmentType.MARKDOWN,
      renderContent: content
    } as ContentSegment)
  }

  private splitStreamingContentToSegments(content: string): ContentSegment[] {
    const segments: ContentSegment[] = []
    let cursor = 0
    let fenceStart = this.findNextCodeFenceStart(content, cursor)

    while (fenceStart >= 0) {
      this.pushStreamingMarkdownSegment(segments, content.substring(cursor, fenceStart))
      const openerLineEnd = content.indexOf('\n', fenceStart)
      const infoEnd = openerLineEnd >= 0 ? openerLineEnd : content.length
      const language = this.normalizeCodeFenceLanguage(content.substring(fenceStart + 3, infoEnd))

      if (openerLineEnd < 0) {
        segments.push({
          type: ContentSegmentType.CODE,
          renderContent: '',
          language: language
        } as ContentSegment)
        cursor = content.length
        break
      }

      const codeStart = openerLineEnd + 1
      const closingFenceStart = this.findClosingCodeFenceStart(content, codeStart)
      if (closingFenceStart >= 0) {
        segments.push({
          type: ContentSegmentType.CODE,
          renderContent: content.substring(codeStart, closingFenceStart),
          language: language
        } as ContentSegment)
        const closingLineEnd = content.indexOf('\n', closingFenceStart)
        cursor = closingLineEnd >= 0 ? closingLineEnd + 1 : content.length
      } else {
        segments.push({
          type: ContentSegmentType.CODE,
          renderContent: content.substring(codeStart),
          language: language
        } as ContentSegment)
        cursor = content.length
        break
      }

      fenceStart = this.findNextCodeFenceStart(content, cursor)
    }

    if (cursor < content.length) {
      this.pushStreamingMarkdownSegment(segments, content.substring(cursor))
    }
    return segments
  }

  private hasStreamingCodeFence(content: string): boolean {
    return this.findNextCodeFenceStart(content, 0) >= 0
  }

  private getStreamingCodeBlockTitle(language: string | undefined): string {
    if (language === undefined || language.trim() === '') {
      return '代码'
    }
    return language.trim()
  }

  private normalizeMarkdownImageSource(src: string): string {
    let normalized = src.trim()
    if (normalized.startsWith('<') && normalized.endsWith('>')) {
      normalized = normalized.substring(1, normalized.length - 1).trim()
    }
    return normalized
  }

  private collectMarkdownImageSources(content: string): Array<string> {
    const images: Array<string> = []
    if (content.trim().length === 0) {
      return images
    }

    const markdownText = content.replace(/```[\s\S]*?```/g, '')
    const pattern = /!\[[^\]]*]\(\s*(<[^>]+>|[^\s)]+)(?:\s+["'][^"']*["'])?\s*\)/g
    let match = pattern.exec(markdownText)
    while (match !== null) {
      const src = this.normalizeMarkdownImageSource(match[1])
      if (src.length > 0) {
        images.push(src)
      }
      match = pattern.exec(markdownText)
    }
    return images
  }

  private openImagePreviewForMarkdownSource(src: string, content: string): boolean {
    const imageSrc = this.normalizeMarkdownImageSource(src)
    if (imageSrc.length === 0) {
      return false
    }

    let images = this.collectMarkdownImageSources(content)
    let imageIndex = images.indexOf(imageSrc)
    if (imageIndex < 0) {
      images = [imageSrc]
      imageIndex = 0
    }

    this.onImageClick(images, imageIndex, [])
    return true
  }

  // 将内容按可预览代码块边界分段，用于内联预览渲染
  private splitContentToSegments(content: string): ContentSegment[] {
    const segments: ContentSegment[] = []
    const pattern = /```(html?|mermaid)\s*\n([\s\S]*?)```/gi
    let lastIndex = 0
    let match = pattern.exec(content)

    while (match !== null) {
      const matchIndex = match.index
      // 添加可预览代码块之前的文本段
      if (matchIndex > lastIndex) {
        const textContent = content.substring(lastIndex, matchIndex)
        if (textContent.trim().length > 0) {
          segments.push({
            type: ContentSegmentType.MARKDOWN,
            renderContent: this.convertTaskListToReadonly(textContent)
          } as ContentSegment)
        }
      }
      const segmentType = match[1].toLowerCase() === 'mermaid' ? ContentSegmentType.MERMAID : ContentSegmentType.HTML
      segments.push({ type: segmentType, renderContent: match[2] } as ContentSegment)
      lastIndex = matchIndex + match[0].length
      match = pattern.exec(content)
    }

    // 添加最后一个可预览代码块之后的剩余文本
    if (lastIndex < content.length) {
      const remaining = content.substring(lastIndex)
      if (remaining.trim().length > 0) {
        segments.push({
          type: ContentSegmentType.MARKDOWN,
          renderContent: this.convertTaskListToReadonly(remaining)
        } as ContentSegment)
      }
    }

    return segments
  }

  // 是否有显示附件（编辑模式下使用预览附件）
  private hasDisplayAttachments(): boolean {
    this.ensureDerivedRenderCaches()
    return this.cachedHasDisplayAttachments
  }

  private hasRenderableMessageAttachments(): boolean {
    this.ensureDerivedRenderCaches()
    return this.cachedMessageImageEntries.length > 0 || this.cachedMessageFileAttachments.length > 0
  }

  // 获取附件图片数据源（优先 file://，其次 base64）
  private getAttachmentImageSource(attachment: MessageAttachment): string {
    if (attachment.filePath !== '') {
      return 'file://' + attachment.filePath
    }
    if (attachment.base64Data !== '') {
      return `data:${attachment.mimeType};base64,${attachment.base64Data}`
    }
    return ''
  }

  private getAttachmentImagePreviewId(attachment: MessageAttachment, originalIndex: number): string {
    if (attachment.id !== '') {
      return 'img_' + attachment.id
    }
    if (attachment.filePath !== '') {
      return 'img_' + attachment.filePath
    }
    return `img_attachment_${originalIndex}`
  }

  private getImagePartSource(part: MessagePart): string {
    if (part.mediaUrl === '') {
      return ''
    }
    if (part.mediaUrl.startsWith('file://') ||
      part.mediaUrl.startsWith('data:') ||
      part.mediaUrl.startsWith('http://') ||
      part.mediaUrl.startsWith('https://')) {
      return part.mediaUrl
    }
    return 'file://' + part.mediaUrl
  }

  private getImagePartPreviewId(part: MessagePart, index: number): string {
    if (part.mediaUrl !== '') {
      return 'part_img_' + part.mediaUrl
    }
    return `part_img_${index}`
  }

  private buildImagePartPreviewEntries(): ImagePartPreviewEntry[] {
    const entries: ImagePartPreviewEntry[] = []
    for (let i = 0; i < this.message.parts.length; i++) {
      const part = this.message.parts[i]
      if (part.kind !== MessagePartKind.IMAGE) {
        continue
      }
      const src = this.getImagePartSource(part)
      if (src === '') {
        continue
      }
      entries.push({
        src: src,
        previewId: this.getImagePartPreviewId(part, i)
      })
    }
    return entries
  }

  private isAttachmentRepresentedByImagePart(attachment: MessageAttachment): boolean {
    const attachmentSource = this.getAttachmentImageSource(attachment)
    if (attachmentSource === '') {
      return false
    }
    for (let i = 0; i < this.message.parts.length; i++) {
      const part = this.message.parts[i]
      if (part.kind === MessagePartKind.IMAGE && this.getImagePartSource(part) === attachmentSource) {
        return true
      }
    }
    return false
  }

  // 提取图片附件并保留原始索引（用于正确映射预览索引）
  private buildImageAttachmentEntries(
    attachments: MessageAttachment[],
    omitPartImages: boolean = false
  ): ImageAttachmentEntry[] {
    const imageEntries: ImageAttachmentEntry[] = []
    for (let i = 0; i < attachments.length; i++) {
      if (attachments[i].type === AttachmentType.IMAGE) {
        if (omitPartImages && this.isAttachmentRepresentedByImagePart(attachments[i])) {
          continue
        }
        imageEntries.push({
          attachment: attachments[i],
          originalIndex: i
        })
      }
    }
    return imageEntries
  }

  private getFileAttachments(attachments: MessageAttachment[]): MessageAttachment[] {
    const fileAttachments: MessageAttachment[] = []
    for (let i = 0; i < attachments.length; i++) {
      if (attachments[i].type === AttachmentType.FILE) {
        fileAttachments.push(attachments[i])
      }
    }
    return fileAttachments
  }

  private getPreviewImageEntries(): ImageAttachmentEntry[] {
    this.ensureDerivedRenderCaches()
    return this.cachedPreviewImageEntries
  }

  private getPreviewImageGridRows(): number[] {
    this.ensureDerivedRenderCaches()
    return this.cachedPreviewImageGridRows
  }

  private hasPreviewTextContent(): boolean {
    this.ensureDerivedRenderCaches()
    return this.cachedHasPreviewTextContent
  }

  private getMessageImageEntries(): ImageAttachmentEntry[] {
    this.ensureDerivedRenderCaches()
    return this.cachedMessageImageEntries
  }

  private getMessageImageGridRows(): number[] {
    this.ensureDerivedRenderCaches()
    return this.cachedMessageImageGridRows
  }

  private getMessageFileAttachments(): MessageAttachment[] {
    this.ensureDerivedRenderCaches()
    return this.cachedMessageFileAttachments
  }

  private hasMessageTextContent(): boolean {
    this.ensureDerivedRenderCaches()
    return this.cachedHasMessageTextContent
  }

  private hasToolbarPayload(): boolean {
    this.ensureDerivedRenderCaches()
    return this.cachedHasToolbarPayload
  }

  private getReadonlyTranslatedText(): string {
    this.ensureDerivedRenderCaches()
    return this.cachedReadonlyTranslatedText
  }

  private isMarkdownOutputFinalized(): boolean {
    // 手动停止会把 isGenerating 置为 false；只要不再吐字，就进入最终态规范化。
    return !this.message.isGenerating
  }

  private getMarkdownRenderText(content: string): string {
    if (!this.isMarkdownOutputFinalized()) {
      return content
    }
    const cachedText = this.finalizedMarkdownRenderTextCache.get(content)
    if (cachedText !== undefined) {
      return cachedText
    }
    const renderText = this.convertTaskListToReadonly(content)
    this.finalizedMarkdownRenderTextCache.set(content, renderText)
    return renderText
  }

  private shouldShowUserToolbar(): boolean {
    return !this.isMultiSelectMode && !this.isEditing && this.hasToolbarPayload()
  }

  private shouldShowAssistantToolbar(): boolean {
    return shouldShowAssistantMessageToolbar(this.message, this.isMultiSelectMode)
  }

  private canCopyMessageContent(): boolean {
    return this.hasMessageTextContent()
  }

  private canTranslateMessageContent(): boolean {
    return this.hasMessageTextContent()
  }

  private canReadMessageContent(): boolean {
    return this.hasMessageTextContent()
  }

  // 生成两列网格行索引
  private buildImageGridRows(imageCount: number): number[] {
    const rows: number[] = []
    if (imageCount <= 0) {
      return rows
    }
    const rowCount = Math.ceil(imageCount / 2)
    for (let i = 0; i < rowCount; i++) {
      rows.push(i)
    }
    return rows
  }

  // 将 hex 颜色向白色方向混合（用于多选选中态）
  private lightenColor(hex: string, amount: number): string {
    let c = hex.replace('#', '')
    if (c.length === 3) {
      c = c[0] + c[0] + c[1] + c[1] + c[2] + c[2]
    }
    const r = Math.min(255, Math.round(parseInt(c.substring(0, 2), 16) + (255 - parseInt(c.substring(0, 2), 16)) * amount))
    const g = Math.min(255, Math.round(parseInt(c.substring(2, 4), 16) + (255 - parseInt(c.substring(2, 4), 16)) * amount))
    const b = Math.min(255, Math.round(parseInt(c.substring(4, 6), 16) + (255 - parseInt(c.substring(4, 6), 16)) * amount))
    return `#${r.toString(16).padStart(2, '0')}${g.toString(16).padStart(2, '0')}${b.toString(16).padStart(2, '0')}`
  }

  private openWebSheetForLink(title: string, src: string): boolean {
    let url = src.trim()
    if (url === '') {
      return false
    }
    if (url.startsWith('mailto:') || url.startsWith('tel:')) {
      return false
    }
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      // 兼容 markdown 中的裸域名链接
      if (url.indexOf('://') < 0) {
        url = 'https://' + url
      } else {
        return false
      }
    }

    this.onOpenLink(title.trim(), url)
    return true
  }

  @Builder
  UserMessage() {
    Column() {
      Row() {
        Blank()

        Row() {
          Column() {
            // 图片附件显示
            if (this.hasDisplayAttachments()) {
              if (this.isEditing) {
                this.PreviewAttachments()
              } else {
                this.UserAttachments()
              }
            }

            // 文本内容
            if (this.getDisplayContent().length > 0) {
              Text(this.getDisplayContent())
                .fontSize(this.chatFontSize)
                .fontColor(this.themeUserBubbleText)
                .lineHeight(Math.round(this.chatFontSize * 1.4))
            }
          }
          .padding(this.hasDisplayAttachments() ? { left: 8, right: 8, top: 8, bottom: 8 } : { left: 14, right: 14, top: 10, bottom: 10 })
          .backgroundColor(this.isMultiSelectMode && this.isSelected
            ? this.lightenColor(this.themeUserBubble, 0.15)
            : this.themeUserBubble)
          .borderRadius({
            topLeft: 20,
            topRight: 20,
            bottomLeft: 20,
            bottomRight: 6
          })
          .clip(true)
          .constraintSize({ maxWidth: '75%' })
          .border({
            width: this.isEditing ? 2 : (this.isMultiSelectMode && this.isSelected ? 1.2 : 0.5),
            color: this.isEditing
              ? '#FFFFFF'
              : (this.isMultiSelectMode && this.isSelected ? withColorAlpha(this.themePrimary, '66') : 'rgba(255, 255, 255, 0.15)')
          })

          // 多选选中竖条
          if (this.isMultiSelectMode && this.isSelected) {
            Column()
              .width(3)
              .borderRadius(1.5)
              .backgroundColor(this.themePrimary)
              .alignSelf(ItemAlign.Stretch)
              .margin({ left: 4 })
              .transition(TransitionEffect.OPACITY.animation({ duration: 200 }))
          }
        }
        .enabled(!this.isMultiSelectMode)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      // 用户消息工具栏
      if (this.shouldShowUserToolbar()) {
        Row() {
          Blank()

          // 复制
          if (this.canCopyMessageContent()) {
            SymbolGlyph($r('sys.symbol.checkmark_square_on_square'))
              .fontSize(14)
              .fontColor([$r('app.color.text_tertiary')])
              .onClick(() => { this.handleCopy() })
          }

          // 重新生成
          SymbolGlyph($r('sys.symbol.arrow_clockwise'))
            .fontSize(14)
            .fontColor([$r('app.color.text_tertiary')])
            .margin({ left: this.canCopyMessageContent() ? 16 : 0 })
            .onClick(() => { this.onRegenerate() })

          // 编辑
          SymbolGlyph($r('sys.symbol.square_and_pencil'))
            .fontSize(14)
            .fontColor([$r('app.color.text_tertiary')])
            .margin({ left: 16 })
            .onClick(() => { this.onEdit() })

          // 更多
          SymbolGlyph($r('sys.symbol.dot_grid_2x2'))
            .fontSize(14)
            .fontColor([$r('app.color.text_tertiary')])
            .margin({ left: 16 })
            .bindMenu(this.UserMoreMenu())
        }
        .width('100%')
        .margin({ top: 6 })
      }

    }
    .width('100%')
    .alignItems(HorizontalAlign.End)
    .onTouch((event: TouchEvent) => {
      this.handleMultiSelectTouch(event)
    })
  }

  // 编辑模式下的简化附件预览
  @Builder
  PreviewAttachments() {
    Column() {
      if (this.getPreviewImageEntries().length === 1) {
        this.CompactPreviewSingleImage(
          this.getPreviewImageEntries()[0].attachment,
          this.getPreviewImageEntries()[0].originalIndex,
          this.hasPreviewTextContent() ? 6 : 0
        )
      } else if (this.getPreviewImageEntries().length > 1) {
        Column({ space: this.compactImageGap }) {
          ForEach(this.getPreviewImageGridRows(), (rowIndex: number) => {
            Row({ space: this.compactImageGap }) {
              this.CompactPreviewGridImage(
                this.getPreviewImageEntries()[rowIndex * 2].attachment,
                this.getPreviewImageEntries()[rowIndex * 2].originalIndex
              )

              if (rowIndex * 2 + 1 < this.getPreviewImageEntries().length) {
                this.CompactPreviewGridImage(
                  this.getPreviewImageEntries()[rowIndex * 2 + 1].attachment,
                  this.getPreviewImageEntries()[rowIndex * 2 + 1].originalIndex
                )
              }
            }
          }, (rowIndex: number) => rowIndex.toString())
        }
        .margin({ bottom: this.hasPreviewTextContent() ? 6 : 0 })
      }
    }
  }

  @Builder
  CompactPreviewSingleImage(attachment: MessageAttachment, attachmentIndex: number, bottomMargin: number) {
    if (this.getAttachmentImageSource(attachment) !== '') {
      AdaptiveImageThumbnail({
        src: this.getAttachmentImageSource(attachment),
        previewId: this.getAttachmentImagePreviewId(attachment, attachmentIndex),
        maxWidth: this.compactImageContainerWidth,
        maxHeight: this.compactImageMaxHeight,
        radius: 8,
        onContentLayoutChange: (): void => {
          this.onContentLayoutChange()
        },
        onPreview: () => {
          this.handlePreviewImagePreview(attachmentIndex)
        }
      })
        .margin({ bottom: bottomMargin })
    }
  }

  @Builder
  CompactPreviewGridImage(attachment: MessageAttachment, attachmentIndex: number) {
    if (this.getAttachmentImageSource(attachment) !== '') {
      AdaptiveImageThumbnail({
        src: this.getAttachmentImageSource(attachment),
        previewId: this.getAttachmentImagePreviewId(attachment, attachmentIndex),
        maxWidth: (this.compactImageContainerWidth - this.compactImageGap) / 2,
        maxHeight: this.compactImageMaxHeight,
        radius: 8,
        onContentLayoutChange: (): void => {
          this.onContentLayoutChange()
        },
        onPreview: () => {
          this.handlePreviewImagePreview(attachmentIndex)
        }
      })
    }
  }

  @Builder
  CompactSingleImage(attachment: MessageAttachment, attachmentIndex: number, bottomMargin: number) {
    if (this.getAttachmentImageSource(attachment) !== '') {
      AdaptiveImageThumbnail({
        src: this.getAttachmentImageSource(attachment),
        previewId: this.getAttachmentImagePreviewId(attachment, attachmentIndex),
        maxWidth: this.compactImageContainerWidth,
        maxHeight: this.compactImageMaxHeight,
        radius: 8,
        onContentLayoutChange: (): void => {
          this.onContentLayoutChange()
        },
        onPreview: () => {
          this.handleImagePreview(attachmentIndex)
        }
      })
        .margin({ bottom: bottomMargin })
    }
  }

  @Builder
  CompactGridImage(attachment: MessageAttachment, attachmentIndex: number) {
    if (this.getAttachmentImageSource(attachment) !== '') {
      AdaptiveImageThumbnail({
        src: this.getAttachmentImageSource(attachment),
        previewId: this.getAttachmentImagePreviewId(attachment, attachmentIndex),
        maxWidth: (this.compactImageContainerWidth - this.compactImageGap) / 2,
        maxHeight: this.compactImageMaxHeight,
        radius: 8,
        onContentLayoutChange: (): void => {
          this.onContentLayoutChange()
        },
        onPreview: () => {
          this.handleImagePreview(attachmentIndex)
        }
      })
    }
  }

  @Builder
  UserAttachments() {
    Column() {
      if (this.getMessageImageEntries().length === 1) {
        this.CompactSingleImage(
          this.getMessageImageEntries()[0].attachment,
          this.getMessageImageEntries()[0].originalIndex,
          this.hasMessageTextContent() ? 6 : 0
        )
      } else if (this.getMessageImageEntries().length > 1) {
        Column({ space: this.compactImageGap }) {
          ForEach(this.getMessageImageGridRows(), (rowIndex: number) => {
            Row({ space: this.compactImageGap }) {
              this.CompactGridImage(
                this.getMessageImageEntries()[rowIndex * 2].attachment,
                this.getMessageImageEntries()[rowIndex * 2].originalIndex
              )

              if (rowIndex * 2 + 1 < this.getMessageImageEntries().length) {
                this.CompactGridImage(
                  this.getMessageImageEntries()[rowIndex * 2 + 1].attachment,
                  this.getMessageImageEntries()[rowIndex * 2 + 1].originalIndex
                )
              }
            }
          }, (rowIndex: number) => `${this.message.id}_user_${rowIndex}`)
        }
        .margin({ bottom: this.hasMessageTextContent() ? 6 : 0 })
      }

      ForEach(this.getMessageFileAttachments(), (attachment: MessageAttachment, index: number) => {
        Row() {
          SymbolGlyph($r('sys.symbol.doc'))
            .fontSize(18)
            .fontColor(['rgba(255,255,255,0.8)'])

          Text(attachment.name)
            .fontSize(12)
            .fontColor('rgba(255,255,255,0.9)')
            .margin({ left: 6 })
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .padding(8)
        .backgroundColor('rgba(255,255,255,0.15)')
        .borderRadius(8)
        .margin({ bottom: this.hasMessageTextContent() ? 6 : 0 })
      }, (attachment: MessageAttachment, index: number) => attachment.id || attachment.filePath || index.toString())
    }
    .alignItems(HorizontalAlign.End)
  }

  @Builder
  AssistantAttachments() {
    Column() {
      if (this.getMessageImageEntries().length === 1) {
        this.CompactSingleImage(
          this.getMessageImageEntries()[0].attachment,
          this.getMessageImageEntries()[0].originalIndex,
          8
        )
      } else if (this.getMessageImageEntries().length > 1) {
        Column({ space: this.compactImageGap }) {
          ForEach(this.getMessageImageGridRows(), (rowIndex: number) => {
            Row({ space: this.compactImageGap }) {
              this.CompactGridImage(
                this.getMessageImageEntries()[rowIndex * 2].attachment,
                this.getMessageImageEntries()[rowIndex * 2].originalIndex
              )

              if (rowIndex * 2 + 1 < this.getMessageImageEntries().length) {
                this.CompactGridImage(
                  this.getMessageImageEntries()[rowIndex * 2 + 1].attachment,
                  this.getMessageImageEntries()[rowIndex * 2 + 1].originalIndex
                )
              }
            }
          }, (rowIndex: number) => `${this.message.id}_ai_${rowIndex}`)
        }
        .margin({ bottom: 8 })
      }

      ForEach(this.getMessageFileAttachments(), (attachment: MessageAttachment, index: number) => {
        Row() {
          SymbolGlyph($r('sys.symbol.doc'))
            .fontSize(18)
            .fontColor([$r('app.color.text_tertiary')])

          Text(attachment.name)
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
            .margin({ left: 6 })
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .padding(8)
        .backgroundColor($r('app.color.divider'))
        .borderRadius(8)
        .margin({ bottom: 8 })
      }, (attachment: MessageAttachment, index: number) => attachment.id || attachment.filePath || index.toString())
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  // 处理图片预览点击
  private handleImagePreview(clickedIndex: number): void {
    const imageEntries = this.getMessageImageEntries()
    this.openAttachmentImagePreview(imageEntries, clickedIndex)
  }

  private handlePreviewImagePreview(clickedIndex: number): void {
    const imageEntries = this.getPreviewImageEntries()
    this.openAttachmentImagePreview(imageEntries, clickedIndex)
  }

  private handleImagePartPreview(clickedPart: MessagePart): void {
    const clickedSource = this.getImagePartSource(clickedPart)
    if (clickedSource === '') {
      return
    }

    const entries = this.buildImagePartPreviewEntries()
    const imagePaths: Array<string> = []
    const imageSourceIds: Array<string> = []
    let imageIndex = 0
    for (let i = 0; i < entries.length; i++) {
      if (entries[i].src === clickedSource) {
        imageIndex = imagePaths.length
      }
      imagePaths.push(entries[i].src)
      imageSourceIds.push(entries[i].previewId)
    }

    if (imagePaths.length > 0) {
      this.onImageClick(imagePaths, imageIndex, imageSourceIds)
    }
  }

  private openAttachmentImagePreview(imageEntries: ImageAttachmentEntry[], clickedIndex: number): void {
    const imagePaths: Array<string> = []
    const imageSourceIds: Array<string> = []
    let imageIndex = 0
    let clickedImageFound = false

    for (let i = 0; i < imageEntries.length; i++) {
      const entry = imageEntries[i]
      const imageSource = this.getAttachmentImageSource(entry.attachment)
      if (imageSource !== '') {
        if (entry.originalIndex === clickedIndex) {
          imageIndex = imagePaths.length
          clickedImageFound = true
        }
        imagePaths.push(imageSource)
        imageSourceIds.push(this.getAttachmentImagePreviewId(entry.attachment, entry.originalIndex))
      }
    }

    if (imagePaths.length > 0 && clickedImageFound) {
      this.onImageClick(imagePaths, imageIndex, imageSourceIds)
    }
  }

  // 翻译子菜单
  @Builder
  TranslateSubMenu() {
    Menu() {
      ForEach(this.translateLanguages, (lang: TranslateLanguage) => {
        MenuItem({ content: lang.nativeName })
          .onClick(() => { this.handleTranslate(lang.name) })
      }, (lang: TranslateLanguage) => lang.code)
    }
  }

  // AI 消息更多菜单（分享/多选/删除）
  @Builder
  AssistantMoreMenu() {
    Menu() {
      MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.share')).fontSize(16), content: $r('app.string.menu_share') })
        .contentFont({ size: 14 })
        .onClick(() => { this.onShareMessage() })

      MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.checkmark_circle')).fontSize(16), content: $r('app.string.menu_multi_select') })
        .contentFont({ size: 14 })
        .onClick(() => { this.onEnterMultiSelect(this.message.id) })

      MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.trash')).fontSize(16), content: $r('app.string.delete') })
        .contentFont({ size: 14 })
        .contentFontColor($r('app.color.status_error'))
        .onClick(() => { this.onDelete() })
    }
  }

  @Builder
  StandaloneTypingIndicator() {
    Row() {
      CubeSpinnerLight({ sizeVp: 44, color: this.themePrimary, motionScale: 1.7 })
    }
    .width('100%')
    .padding({ top: 16, bottom: 16 })
    .justifyContent(FlexAlign.Center)
    .transition(TransitionEffect.OPACITY.animation({ duration: 150 }))
  }

  // 用户消息更多菜单（分享/多选/删除）
  @Builder
  UserMoreMenu() {
    Menu() {
      MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.share')).fontSize(16), content: $r('app.string.menu_share') })
        .contentFont({ size: 14 })
        .onClick(() => { this.onShareMessage() })

      MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.checkmark_circle')).fontSize(16), content: $r('app.string.menu_multi_select') })
        .contentFont({ size: 14 })
        .onClick(() => { this.onEnterMultiSelect(this.message.id) })

      MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.trash')).fontSize(16), content: $r('app.string.delete') })
        .contentFont({ size: 14 })
        .contentFontColor($r('app.color.status_error'))
        .onClick(() => { this.onDelete() })
    }
  }

  @Builder
  AssistantMessage() {
    Row() {
      // 多选选中竖条
      if (this.isMultiSelectMode && this.isSelected) {
        Column()
          .width(3)
          .borderRadius(1.5)
          .backgroundColor(this.themePrimary)
          .alignSelf(ItemAlign.Stretch)
          .margin({ right: 4 })
          .transition(TransitionEffect.OPACITY.animation({ duration: 200 }))
      }

      Column() {
        // 消息头部：图标 + 模型名 + 时间（水平排列）
        // 只在 showHeader 为 true 时显示
        if (this.showHeader) {
          Row() {
            AssistantAvatarView({
              value: this.assistantAvatarSymbol,
              color: this.assistantAvatarColor,
              avatarSize: 30,
              radius: 8,
              fontSize: 14,
              cacheKey: this.assistantAvatarCacheKey,
              modelId: this.message.modelId !== '' ? this.message.modelId : this.currentModelId,
              modelName: this.message.modelName
            })

            // 模型名称
            Text(this.message.modelName || 'AI')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
              .margin({ left: 10 })

            Blank()
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }

        // 内容区域 - 无气泡，全宽显示
        Column() {
          Column() {
            if (this.shouldRenderParts()) {
              // 新版统一渲染: 按 parts 的真实生成顺序渲染 text / reasoning / tool,
              // 跳过原本的聚合正文、ToolCallCard 列表和 ReasoningSection, 避免顺序错乱或重复渲染
              this.OrderedPartsTimeline()
              // ask_user 待答时保留独立交互卡片;提交后收缩到 timeline step 内。
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderAskUserInteractionCard(toolCall, index)) {
                    AskUserCard({
                      toolCall: toolCall,
                      isAnswered: false,
                      answeredPayload: toolCall.approvalReason,
                      onAnswer: (toolCallId: string, answerJson: string): void => {
                        this.onAskUserAnswer(toolCallId, answerJson)
                      }
                    })
                      .margin({ bottom: 6 })
                  }
                }, (toolCall: ToolCall, index: number) => 'ask_' + toolCall.id + '_' + index.toString())
              }
              // math_quiz 待答时保留独立互动卡片;提交后收缩到 timeline step 内。
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderMathQuizInteractionCard(toolCall, index)) {
                    MathQuizCard({
                      toolCall: toolCall,
                      isAnswered: false,
                      answeredPayload: toolCall.approvalReason,
                      onAnswer: (toolCallId: string, answerJson: string): void => {
                        this.onAskUserAnswer(toolCallId, answerJson)
                      }
                    })
                      .margin({ bottom: 6 })
                  }
                }, (toolCall: ToolCall, index: number) => 'quiz_' + toolCall.id + '_' + index.toString())
              }
              // math_teach 待答时保留独立互动卡片;提交后收缩到 timeline step 内。
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderMathTeachInteractionCard(toolCall, index)) {
                    MathTeachCard({
                      toolCall: toolCall,
                      isAnswered: false,
                      answeredPayload: toolCall.approvalReason,
                      onAnswer: (toolCallId: string, answerJson: string): void => {
                        this.onAskUserAnswer(toolCallId, answerJson)
                      }
                    })
                      .margin({ bottom: 6 })
                  }
                }, (toolCall: ToolCall, index: number) => 'teach_' + toolCall.id + '_' + index.toString())
              }
              // vertical_math 待答时保留独立互动卡片;提交后收缩到 timeline step 内。
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderVerticalMathInteractionCard(toolCall, index)) {
                    VerticalMathCard({
                      toolCall: toolCall,
                      isAnswered: false,
                      answeredPayload: toolCall.approvalReason,
                      largeSize: false,
                      onAnswer: (toolCallId: string, answerJson: string): void => {
                        this.onAskUserAnswer(toolCallId, answerJson)
                      }
                    })
                      .margin({ bottom: 6 })
                  }
                }, (toolCall: ToolCall, index: number) => 'vertical_math_' + toolCall.id + '_' + index.toString())
              }
              // english_quiz 待答时保留独立互动卡片;提交后收缩到 timeline step 内。
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderEnglishQuizInteractionCard(toolCall, index)) {
                    EnglishQuizCard({
                      toolCall: toolCall,
                      isAnswered: false,
                      answeredPayload: toolCall.approvalReason,
                      onAnswer: (toolCallId: string, answerJson: string): void => {
                        this.onAskUserAnswer(toolCallId, answerJson)
                      }
                    })
                      .margin({ bottom: 6 })
                  }
                }, (toolCall: ToolCall, index: number) => 'english_quiz_' + toolCall.id + '_' + index.toString())
              }
              // number_puzzle (含 legacy huarongdao 消息) 待答时保留独立互动卡片;提交后收缩到 timeline step 内。
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderNumberPuzzleInteractionCard(toolCall, index)) {
                    NumberPuzzleCard({
                      toolCall: toolCall,
                      isAnswered: false,
                      answeredPayload: toolCall.approvalReason,
                      onAnswer: (toolCallId: string, answerJson: string): void => {
                        this.onAskUserAnswer(toolCallId, answerJson)
                      }
                    })
                      .margin({ bottom: 6 })
                  }
                }, (toolCall: ToolCall, index: number) => 'number_puzzle_' + toolCall.id + '_' + index.toString())
              }
              // handwriting_practice 待答时显示紧凑横幅，点击打开全屏 sheet
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderHandwritingInteractionCard(toolCall, index)) {
                    Row() {
                      Column() {
                        SymbolGlyph($r('sys.symbol.AI_pencil'))
                          .fontSize(15)
                          .fontColor([this.themePrimary])
                      }
                      .width(32)
                      .height(32)
                      .borderRadius(16)
                      .backgroundColor(withColorAlpha(this.themePrimary, '18'))
                      .alignItems(HorizontalAlign.Center)
                      .justifyContent(FlexAlign.Center)

                      Column({ space: 2 }) {
                        Text(`学写字 · ${this.getHandwritingCharacter(toolCall)}`)
                          .fontSize(13)
                          .fontWeight(FontWeight.Medium)
                          .fontColor($r('app.color.text_primary'))
                        Text('点击开始写字')
                          .fontSize(11)
                          .fontColor($r('app.color.text_tertiary'))
                      }
                      .alignItems(HorizontalAlign.Start)
                      .margin({ left: 8 })
                      .layoutWeight(1)

                      Text('>')
                        .fontSize(14)
                        .fontColor($r('app.color.text_tertiary'))
                    }
                    .width('100%')
                    .padding(12)
                    .backgroundColor(this.themeAiBubble)
                    .borderRadius(12)
                    .border({ width: 1, color: $r('app.color.divider') })
                    .margin({ bottom: 6 })
                    .onClick(() => {
                      this.onOpenHandwritingSheet(toolCall)
                    })
                  }
                }, (toolCall: ToolCall, index: number) => 'handwriting_' + toolCall.id + '_' + index.toString())
              }
              // maze 待答时显示紧凑横幅, 点击打开全屏 sheet (棋盘在气泡内太小, 参考 handwriting 模式)
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderMazeInteractionCard(toolCall, index)) {
                    Row() {
                      Column() {
                        SymbolGlyph($r('sys.symbol.map'))
                          .fontSize(15)
                          .fontColor([this.themePrimary])
                      }
                      .width(32)
                      .height(32)
                      .borderRadius(16)
                      .backgroundColor(withColorAlpha(this.themePrimary, '18'))
                      .alignItems(HorizontalAlign.Center)
                      .justifyContent(FlexAlign.Center)

                      Column({ space: 2 }) {
                        Text(`走迷宫 · ${this.getMazeDifficultyText(toolCall)}`)
                          .fontSize(13)
                          .fontWeight(FontWeight.Medium)
                          .fontColor($r('app.color.text_primary'))
                        Text('点击开始走迷宫')
                          .fontSize(11)
                          .fontColor($r('app.color.text_tertiary'))
                      }
                      .alignItems(HorizontalAlign.Start)
                      .margin({ left: 8 })
                      .layoutWeight(1)

                      Text('>')
                        .fontSize(14)
                        .fontColor($r('app.color.text_tertiary'))
                    }
                    .width('100%')
                    .padding(12)
                    .backgroundColor(this.themeAiBubble)
                    .borderRadius(12)
                    .border({ width: 1, color: $r('app.color.divider') })
                    .margin({ bottom: 6 })
                    .onClick(() => {
                      this.onOpenMazeSheet(toolCall)
                    })
                  }
                }, (toolCall: ToolCall, index: number) => 'maze_' + toolCall.id + '_' + index.toString())
              }
              // play_cartoon 待答时显示「▶ 播放」横幅, 点击打开全屏横屏播放页
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderCartoonInteractionCard(toolCall, index)) {
                    CartoonCard({
                      toolCall: toolCall,
                      isAnswered: false,
                      answeredPayload: '',
                      onOpen: (tc: ToolCall): void => {
                        this.onOpenCartoonPlayer(tc)
                      }
                    })
                  }
                }, (toolCall: ToolCall, index: number) => 'cartoon_' + toolCall.id + '_' + index.toString())
              }
              // map_card 待答时显示紧凑横幅, 点击打开全屏 sheet (地图在气泡内太小, 参考 maze/handwriting 模式)
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderMapCardInteractionCard(toolCall, index)) {
                    // 入口卡式横幅（map-card-redesign 的 lesson-entry）：图标 + 课名/规模 + 「打开」
                    Row({ space: 11 }) {
                      Column() {
                        SymbolGlyph($r('sys.symbol.map'))
                          .fontSize(21)
                          .fontColor([this.themePrimary])
                      }
                      .width(42)
                      .height(42)
                      .borderRadius(13)
                      .backgroundColor(withColorAlpha(this.themePrimary, '1C'))
                      .alignItems(HorizontalAlign.Center)
                      .justifyContent(FlexAlign.Center)

                      Column({ space: 3 }) {
                        Text('中国地图小课堂')
                          .fontSize(14)
                          .fontWeight(FontWeight.Bold)
                          .fontColor($r('app.color.text_primary'))
                        Text('讲解课 · 34 个省级行政区')
                          .fontSize(11)
                          .fontColor($r('app.color.text_tertiary'))
                      }
                      .alignItems(HorizontalAlign.Start)
                      .layoutWeight(1)

                      Row({ space: 1 }) {
                        Text('打开')
                          .fontSize(11.5)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(this.themePrimary)
                        SymbolGlyph($r('sys.symbol.chevron_right'))
                          .fontSize(13)
                          .fontColor([this.themePrimary])
                      }
                      .alignItems(VerticalAlign.Center)
                    }
                    .width('100%')
                    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
                    .backgroundColor(this.themeAiBubble)
                    .borderRadius(14)
                    .border({ width: 1, color: $r('app.color.divider') })
                    .margin({ bottom: 6 })
                    .accessibilityText('打开中国地图小课堂，讲解课，34 个省级行政区')
                    .onClick(() => {
                      this.onOpenMapCardSheet(toolCall)
                    })
                  }
                }, (toolCall: ToolCall, index: number) => 'map_card_' + toolCall.id + '_' + index.toString())
              }
              // map_puzzle 待答时显示横幅, 点击打开全屏 sheet (棋盘在气泡里放不下)
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderMapPuzzleInteractionCard(toolCall, index)) {
                    Row({ space: 11 }) {
                      Column() {
                        SymbolGlyph($r('sys.symbol.puzzle'))
                          .fontSize(21)
                          .fontColor([this.themePrimary])
                      }
                      .width(42)
                      .height(42)
                      .borderRadius(13)
                      .backgroundColor(withColorAlpha(this.themePrimary, '1C'))
                      .alignItems(HorizontalAlign.Center)
                      .justifyContent(FlexAlign.Center)

                      Column({ space: 3 }) {
                        Text('中国地图拼图')
                          .fontSize(14)
                          .fontWeight(FontWeight.Bold)
                          .fontColor($r('app.color.text_primary'))
                        Text('拼图课 · 把省份拼回家')
                          .fontSize(11)
                          .fontColor($r('app.color.text_tertiary'))
                      }
                      .alignItems(HorizontalAlign.Start)
                      .layoutWeight(1)

                      Row({ space: 1 }) {
                        Text('打开')
                          .fontSize(11.5)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(this.themePrimary)
                        SymbolGlyph($r('sys.symbol.chevron_right'))
                          .fontSize(13)
                          .fontColor([this.themePrimary])
                      }
                      .alignItems(VerticalAlign.Center)
                    }
                    .width('100%')
                    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
                    .backgroundColor(this.themeAiBubble)
                    .borderRadius(14)
                    .border({ width: 1, color: $r('app.color.divider') })
                    .margin({ bottom: 6 })
                    .accessibilityText('打开中国地图拼图，拼图课')
                    .onClick(() => {
                      this.onOpenMapPuzzleSheet(toolCall)
                    })
                  }
                }, (toolCall: ToolCall, index: number) => 'map_puzzle_' + toolCall.id + '_' + index.toString())
              }
              // map_quiz 待答时显示紧凑横幅, 点击打开全屏 sheet
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderMapQuizInteractionCard(toolCall, index)) {
                    Row() {
                      Column() {
                        SymbolGlyph($r('sys.symbol.map'))
                          .fontSize(15)
                          .fontColor([this.themePrimary])
                      }
                      .width(32)
                      .height(32)
                      .borderRadius(16)
                      .backgroundColor(withColorAlpha(this.themePrimary, '18'))
                      .alignItems(HorizontalAlign.Center)
                      .justifyContent(FlexAlign.Center)

                      Column({ space: 2 }) {
                        Text('中国地图出题')
                          .fontSize(13)
                          .fontWeight(FontWeight.Medium)
                          .fontColor($r('app.color.text_primary'))
                        Text('点击打开')
                          .fontSize(11)
                          .fontColor($r('app.color.text_tertiary'))
                      }
                      .alignItems(HorizontalAlign.Start)
                      .margin({ left: 8 })
                      .layoutWeight(1)

                      Text('>')
                        .fontSize(14)
                        .fontColor($r('app.color.text_tertiary'))
                    }
                    .width('100%')
                    .padding(12)
                    .backgroundColor(this.themeAiBubble)
                    .borderRadius(12)
                    .border({ width: 1, color: $r('app.color.divider') })
                    .margin({ bottom: 6 })
                    .onClick(() => {
                      this.onOpenMapQuizSheet(toolCall)
                    })
                  }
                }, (toolCall: ToolCall, index: number) => 'map_quiz_' + toolCall.id + '_' + index.toString())
              }
              // room_english 待答时显示紧凑横幅, 点击打开全屏 3D 客餐厅
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderRoomEnglishInteractionCard(toolCall, index)) {
                    Row() {
                      Column() {
                        SymbolGlyph($r('sys.symbol.house'))
                          .fontSize(15)
                          .fontColor([this.themePrimary])
                      }
                      .width(32)
                      .height(32)
                      .borderRadius(16)
                      .backgroundColor(withColorAlpha(this.themePrimary, '18'))
                      .alignItems(HorizontalAlign.Center)
                      .justifyContent(FlexAlign.Center)

                      Column({ space: 2 }) {
                        Text('客餐厅 3D 英语探索')
                          .fontSize(13)
                          .fontWeight(FontWeight.Medium)
                          .fontColor($r('app.color.text_primary'))
                        Text('点击走进房间')
                          .fontSize(11)
                          .fontColor($r('app.color.text_tertiary'))
                      }
                      .alignItems(HorizontalAlign.Start)
                      .margin({ left: 8 })
                      .layoutWeight(1)

                      Text('>')
                        .fontSize(14)
                        .fontColor($r('app.color.text_tertiary'))
                    }
                    .width('100%')
                    .padding(12)
                    .backgroundColor(this.themeAiBubble)
                    .borderRadius(12)
                    .border({ width: 1, color: $r('app.color.divider') })
                    .margin({ bottom: 6 })
                    .onClick(() => {
                      this.onOpenRoomEnglishSheet(toolCall)
                    })
                  }
                }, (toolCall: ToolCall, index: number) => 'room_english_' + toolCall.id + '_' + index.toString())
              }
              // city_english 待答时显示紧凑横幅, 点击打开全屏 3D 小城
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderCityEnglishInteractionCard(toolCall, index)) {
                    Row() {
                      Column() {
                        SymbolGlyph($r('sys.symbol.satellite_map'))
                          .fontSize(15)
                          .fontColor([this.themePrimary])
                      }
                      .width(32)
                      .height(32)
                      .borderRadius(16)
                      .backgroundColor(withColorAlpha(this.themePrimary, '18'))
                      .alignItems(HorizontalAlign.Center)
                      .justifyContent(FlexAlign.Center)

                      Column({ space: 2 }) {
                        Text('小词城 3D 英语探索')
                          .fontSize(13)
                          .fontWeight(FontWeight.Medium)
                          .fontColor($r('app.color.text_primary'))
                        Text('点击走进小城')
                          .fontSize(11)
                          .fontColor($r('app.color.text_tertiary'))
                      }
                      .alignItems(HorizontalAlign.Start)
                      .margin({ left: 8 })
                      .layoutWeight(1)

                      Text('>')
                        .fontSize(14)
                        .fontColor($r('app.color.text_tertiary'))
                    }
                    .width('100%')
                    .padding(12)
                    .backgroundColor(this.themeAiBubble)
                    .borderRadius(12)
                    .border({ width: 1, color: $r('app.color.divider') })
                    .margin({ bottom: 6 })
                    .onClick(() => {
                      this.onOpenCityEnglishSheet(toolCall)
                    })
                  }
                }, (toolCall: ToolCall, index: number) => 'city_english_' + toolCall.id + '_' + index.toString())
              }
              // farm_english 待答时显示紧凑横幅, 点击打开全屏 3D 农场
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderFarmEnglishInteractionCard(toolCall, index)) {
                    Row() {
                      Column() {
                        SymbolGlyph($r('sys.symbol.leaf'))
                          .fontSize(15)
                          .fontColor([this.themePrimary])
                      }
                      .width(32)
                      .height(32)
                      .borderRadius(16)
                      .backgroundColor(withColorAlpha(this.themePrimary, '18'))
                      .alignItems(HorizontalAlign.Center)
                      .justifyContent(FlexAlign.Center)

                      Column({ space: 2 }) {
                        Text('阳光农场 3D 英语探索')
                          .fontSize(13)
                          .fontWeight(FontWeight.Medium)
                          .fontColor($r('app.color.text_primary'))
                        Text('点击走进农场')
                          .fontSize(11)
                          .fontColor($r('app.color.text_tertiary'))
                      }
                      .alignItems(HorizontalAlign.Start)
                      .margin({ left: 8 })
                      .layoutWeight(1)

                      Text('>')
                        .fontSize(14)
                        .fontColor($r('app.color.text_tertiary'))
                    }
                    .width('100%')
                    .padding(12)
                    .backgroundColor(this.themeAiBubble)
                    .borderRadius(12)
                    .border({ width: 1, color: $r('app.color.divider') })
                    .margin({ bottom: 6 })
                    .onClick(() => {
                      this.onOpenFarmEnglishSheet(toolCall)
                    })
                  }
                }, (toolCall: ToolCall, index: number) => 'farm_english_' + toolCall.id + '_' + index.toString())
              }

              // airport_english 待答时显示紧凑横幅, 点击打开全屏 3D 机场
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderAirportEnglishInteractionCard(toolCall, index)) {
                    Row() {
                      Column() {
                        SymbolGlyph($r('sys.symbol.satellite_map'))
                          .fontSize(15)
                          .fontColor([this.themePrimary])
                      }
                      .width(32)
                      .height(32)
                      .borderRadius(16)
                      .backgroundColor(withColorAlpha(this.themePrimary, '18'))
                      .alignItems(HorizontalAlign.Center)
                      .justifyContent(FlexAlign.Center)

                      Column({ space: 2 }) {
                        Text('3D 机场英语探索')
                          .fontSize(13)
                          .fontWeight(FontWeight.Medium)
                          .fontColor($r('app.color.text_primary'))
                        Text('点击走进机场')
                          .fontSize(11)
                          .fontColor($r('app.color.text_tertiary'))
                      }
                      .alignItems(HorizontalAlign.Start)
                      .margin({ left: 8 })
                      .layoutWeight(1)

                      Text('>')
                        .fontSize(14)
                        .fontColor($r('app.color.text_tertiary'))
                    }
                    .width('100%')
                    .padding(12)
                    .backgroundColor(this.themeAiBubble)
                    .borderRadius(12)
                    .border({ width: 1, color: $r('app.color.divider') })
                    .margin({ bottom: 6 })
                    .onClick(() => {
                      this.onOpenAirportEnglishSheet(toolCall)
                    })
                  }
                }, (toolCall: ToolCall, index: number) => 'airport_english_' + toolCall.id + '_' + index.toString())
              }

              // construction_site_english 待答时显示紧凑横幅, 点击打开全屏 3D 工地
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderConstructionSiteEnglishInteractionCard(toolCall, index)) {
                    Row() {
                      Column() {
                        SymbolGlyph($r('sys.symbol.wrench_and_screwdriver'))
                          .fontSize(15)
                          .fontColor([this.themePrimary])
                      }
                      .width(32)
                      .height(32)
                      .borderRadius(16)
                      .backgroundColor(withColorAlpha(this.themePrimary, '18'))
                      .alignItems(HorizontalAlign.Center)
                      .justifyContent(FlexAlign.Center)

                      Column({ space: 2 }) {
                        Text('3D 工地英语探索')
                          .fontSize(13)
                          .fontWeight(FontWeight.Medium)
                          .fontColor($r('app.color.text_primary'))
                        Text('点击走进工地')
                          .fontSize(11)
                          .fontColor($r('app.color.text_tertiary'))
                      }
                      .alignItems(HorizontalAlign.Start)
                      .margin({ left: 8 })
                      .layoutWeight(1)

                      Text('>')
                        .fontSize(14)
                        .fontColor($r('app.color.text_tertiary'))
                    }
                    .width('100%')
                    .padding(12)
                    .backgroundColor(this.themeAiBubble)
                    .borderRadius(12)
                    .border({ width: 1, color: $r('app.color.divider') })
                    .margin({ bottom: 6 })
                    .onClick(() => {
                      this.onOpenConstructionSiteEnglishSheet(toolCall)
                    })
                  }
                }, (toolCall: ToolCall, index: number) => 'construction_site_english_' + toolCall.id + '_' + index.toString())
              }

              // christmas_english 待答时显示紧凑横幅, 点击打开全屏 3D 圣诞村
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderChristmasEnglishInteractionCard(toolCall, index)) {
                    Row() {
                      Column() {
                        SymbolGlyph($r('sys.symbol.gift'))
                          .fontSize(15)
                          .fontColor([this.themePrimary])
                      }
                      .width(32)
                      .height(32)
                      .borderRadius(16)
                      .backgroundColor(withColorAlpha(this.themePrimary, '18'))
                      .alignItems(HorizontalAlign.Center)
                      .justifyContent(FlexAlign.Center)

                      Column({ space: 2 }) {
                        Text('3D 圣诞村英语探索')
                          .fontSize(13)
                          .fontWeight(FontWeight.Medium)
                          .fontColor($r('app.color.text_primary'))
                        Text('点击走进圣诞村')
                          .fontSize(11)
                          .fontColor($r('app.color.text_tertiary'))
                      }
                      .alignItems(HorizontalAlign.Start)
                      .margin({ left: 8 })
                      .layoutWeight(1)

                      Text('>')
                        .fontSize(14)
                        .fontColor($r('app.color.text_tertiary'))
                    }
                    .width('100%')
                    .padding(12)
                    .backgroundColor(this.themeAiBubble)
                    .borderRadius(12)
                    .border({ width: 1, color: $r('app.color.divider') })
                    .margin({ bottom: 6 })
                    .onClick(() => {
                      this.onOpenChristmasEnglishSheet(toolCall)
                    })
                  }
                }, (toolCall: ToolCall, index: number) => 'christmas_english_' + toolCall.id + '_' + index.toString())
              }

              // cozy_farm_english 待答时显示紧凑横幅, 点击打开全屏 3D 暖阳农场
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderCozyFarmEnglishInteractionCard(toolCall, index)) {
                    Row() {
                      Column() {
                        SymbolGlyph($r('sys.symbol.leaf'))
                          .fontSize(15)
                          .fontColor([this.themePrimary])
                      }
                      .width(32)
                      .height(32)
                      .borderRadius(16)
                      .backgroundColor(withColorAlpha(this.themePrimary, '18'))
                      .alignItems(HorizontalAlign.Center)
                      .justifyContent(FlexAlign.Center)

                      Column({ space: 2 }) {
                        Text('3D 暖阳农场英语探索')
                          .fontSize(13)
                          .fontWeight(FontWeight.Medium)
                          .fontColor($r('app.color.text_primary'))
                        Text('点击走进农场')
                          .fontSize(11)
                          .fontColor($r('app.color.text_tertiary'))
                      }
                      .alignItems(HorizontalAlign.Start)
                      .margin({ left: 8 })
                      .layoutWeight(1)

                      Text('>')
                        .fontSize(14)
                        .fontColor($r('app.color.text_tertiary'))
                    }
                    .width('100%')
                    .padding(12)
                    .backgroundColor(this.themeAiBubble)
                    .borderRadius(12)
                    .border({ width: 1, color: $r('app.color.divider') })
                    .margin({ bottom: 6 })
                    .onClick(() => {
                      this.onOpenCozyFarmEnglishSheet(toolCall)
                    })
                  }
                }, (toolCall: ToolCall, index: number) => 'cozy_farm_english_' + toolCall.id + '_' + index.toString())
              }

              // number_blocks 待答时显示紧凑横幅, 点击打开全屏数字乐园
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderNumberBlocksInteractionCard(toolCall, index)) {
                    Row() {
                      Column() {
                        SymbolGlyph($r('sys.symbol.dot_grid_2x2'))
                          .fontSize(15)
                          .fontColor([this.themePrimary])
                      }
                      .width(32)
                      .height(32)
                      .borderRadius(16)
                      .backgroundColor(withColorAlpha(this.themePrimary, '18'))
                      .alignItems(HorizontalAlign.Center)
                      .justifyContent(FlexAlign.Center)

                      Column({ space: 2 }) {
                        Text('认数字 Numberblocks')
                          .fontSize(13)
                          .fontWeight(FontWeight.Medium)
                          .fontColor($r('app.color.text_primary'))
                        Text('点开看看 20 个数字小人')
                          .fontSize(11)
                          .fontColor($r('app.color.text_tertiary'))
                      }
                      .alignItems(HorizontalAlign.Start)
                      .margin({ left: 8 })
                      .layoutWeight(1)

                      Text('>')
                        .fontSize(14)
                        .fontColor($r('app.color.text_tertiary'))
                    }
                    .width('100%')
                    .padding(12)
                    .backgroundColor(this.themeAiBubble)
                    .borderRadius(12)
                    .border({ width: 1, color: $r('app.color.divider') })
                    .margin({ bottom: 6 })
                    .onClick(() => {
                      this.onOpenNumberBlocksSheet(toolCall)
                    })
                  }
                }, (toolCall: ToolCall, index: number) => 'number_blocks_' + toolCall.id + '_' + index.toString())
              }

              // music_ear 待答时显示入口横幅，点开全屏 sheet 听音练习。
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderMusicEarInteractionCard(toolCall, index)) {
                    Row() {
                      Column() {
                        SymbolGlyph($r('sys.symbol.waveform'))
                          .fontSize(15)
                          .fontColor([this.themePrimary])
                      }
                      .width(32)
                      .height(32)
                      .borderRadius(16)
                      .backgroundColor(withColorAlpha(this.themePrimary, '18'))
                      .alignItems(HorizontalAlign.Center)
                      .justifyContent(FlexAlign.Center)

                      Column({ space: 2 }) {
                        Text(`音符小耳朵 · ${this.getMusicEarDrillText(toolCall)}`)
                          .fontSize(13)
                          .fontWeight(FontWeight.Medium)
                          .fontColor($r('app.color.text_primary'))
                        Text('点开听一听')
                          .fontSize(11)
                          .fontColor($r('app.color.text_tertiary'))
                      }
                      .alignItems(HorizontalAlign.Start)
                      .margin({ left: 8 })
                      .layoutWeight(1)

                      Text('>')
                        .fontSize(14)
                        .fontColor($r('app.color.text_tertiary'))
                    }
                    .width('100%')
                    .padding(12)
                    .backgroundColor(this.themeAiBubble)
                    .borderRadius(12)
                    .border({ width: 1, color: $r('app.color.divider') })
                    .margin({ bottom: 6 })
                    .onClick(() => {
                      this.onOpenMusicEarSheet(toolCall)
                    })
                  }
                }, (toolCall: ToolCall, index: number) => 'music_ear_' + toolCall.id + '_' + index.toString())
              }

              // chain_factory 待答时显示入口横幅，点开全屏 sheet 玩。
              // 7×5 棋盘 + 零件盘在气泡宽度里太挤，必须全屏（镜像 maze / music_ear）。
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderChainFactoryInteractionCard(toolCall, index)) {
                    Row() {
                      Column() {
                        SymbolGlyph($r('sys.symbol.checkmark_square_on_square'))
                          .fontSize(15)
                          .fontColor([this.themePrimary])
                      }
                      .width(32)
                      .height(32)
                      .borderRadius(16)
                      .backgroundColor(withColorAlpha(this.themePrimary, '18'))
                      .alignItems(HorizontalAlign.Center)
                      .justifyContent(FlexAlign.Center)

                      Column({ space: 2 }) {
                        Text(`连锁反应工厂 · ${this.getChainFactoryDifficultyText(toolCall)}`)
                          .fontSize(13)
                          .fontWeight(FontWeight.Medium)
                          .fontColor($r('app.color.text_primary'))
                        Text('点一下，进工厂补缺口')
                          .fontSize(11)
                          .fontColor($r('app.color.text_tertiary'))
                      }
                      .alignItems(HorizontalAlign.Start)
                      .margin({ left: 8 })
                      .layoutWeight(1)

                      Text('>')
                        .fontSize(14)
                        .fontColor($r('app.color.text_tertiary'))
                    }
                    .width('100%')
                    .padding(12)
                    .backgroundColor(this.themeAiBubble)
                    .borderRadius(12)
                    .border({ width: 1, color: $r('app.color.divider') })
                    .margin({ bottom: 6 })
                    .onClick(() => {
                      this.onOpenChainFactorySheet(toolCall)
                    })
                  }
                }, (toolCall: ToolCall, index: number) => 'chain_factory_' + toolCall.id + '_' + index.toString())
              }

              // whack_a_mole 待答时显示入口横幅，点开全屏 sheet 玩（3×3 草地棋盘在气泡里太小，
              // 必须全屏；镜像 chain_factory / music_ear）。
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderWhackAMoleInteractionCard(toolCall, index)) {
                    Row() {
                      Column() {
                        Text('🐹')
                          .fontSize(18)
                      }
                      .width(32)
                      .height(32)
                      .borderRadius(16)
                      .backgroundColor(withColorAlpha(this.themePrimary, '18'))
                      .alignItems(HorizontalAlign.Center)
                      .justifyContent(FlexAlign.Center)

                      Column({ space: 2 }) {
                        Text(`开心打地鼠 · ${this.getWhackAMoleDifficultyText(toolCall)}`)
                          .fontSize(13)
                          .fontWeight(FontWeight.Medium)
                          .fontColor($r('app.color.text_primary'))
                        Text('点一下，去草地打地鼠')
                          .fontSize(11)
                          .fontColor($r('app.color.text_tertiary'))
                      }
                      .alignItems(HorizontalAlign.Start)
                      .margin({ left: 8 })
                      .layoutWeight(1)

                      Text('>')
                        .fontSize(14)
                        .fontColor($r('app.color.text_tertiary'))
                    }
                    .width('100%')
                    .padding(12)
                    .backgroundColor(this.themeAiBubble)
                    .borderRadius(12)
                    .border({ width: 1, color: $r('app.color.divider') })
                    .margin({ bottom: 6 })
                    .onClick(() => {
                      this.onOpenWhackAMoleSheet(toolCall)
                    })
                  }
                }, (toolCall: ToolCall, index: number) => 'whack_a_mole_' + toolCall.id + '_' + index.toString())
              }

              // bubble_shooter 待答时显示入口横幅，点开全屏 sheet 玩。
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderBubbleShooterInteractionCard(toolCall, index)) {
                    Row() {
                      Column() {
                        SymbolGlyph($r('sys.symbol.dot_grid_2x2'))
                          .fontSize(15)
                          .fontColor([this.themePrimary])
                      }
                      .width(32)
                      .height(32)
                      .borderRadius(16)
                      .backgroundColor(withColorAlpha(this.themePrimary, '18'))
                      .alignItems(HorizontalAlign.Center)
                      .justifyContent(FlexAlign.Center)

                      Column({ space: 2 }) {
                        Text(`泡泡龙 · ${this.getBubbleShooterDifficultyText(toolCall)}`)
                          .fontSize(13)
                          .fontWeight(FontWeight.Medium)
                          .fontColor($r('app.color.text_primary'))
                        Text('点一下，瞄准消泡泡')
                          .fontSize(11)
                          .fontColor($r('app.color.text_tertiary'))
                      }
                      .alignItems(HorizontalAlign.Start)
                      .margin({ left: 8 })
                      .layoutWeight(1)

                      Text('>')
                        .fontSize(14)
                        .fontColor($r('app.color.text_tertiary'))
                    }
                    .width('100%')
                    .padding(12)
                    .backgroundColor(this.themeAiBubble)
                    .borderRadius(12)
                    .border({ width: 1, color: $r('app.color.divider') })
                    .margin({ bottom: 6 })
                    .onClick(() => {
                      this.onOpenBubbleShooterSheet(toolCall)
                    })
                  }
                }, (toolCall: ToolCall, index: number) => 'bubble_shooter_' + toolCall.id + '_' + index.toString())
              }

              // robot_coder 待答时显示入口横幅，点开全屏 sheet 拼指令。
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderRobotCoderInteractionCard(toolCall, index)) {
                    Row() {
                      Column() {
                        SymbolGlyph($r('sys.symbol.dot_grid_2x2'))
                          .fontSize(15)
                          .fontColor([this.themePrimary])
                      }
                      .width(32)
                      .height(32)
                      .borderRadius(16)
                      .backgroundColor(withColorAlpha(this.themePrimary, '18'))
                      .alignItems(HorizontalAlign.Center)
                      .justifyContent(FlexAlign.Center)

                      Column({ space: 2 }) {
                        Text(`机器人编程 · ${this.getRobotCoderDifficultyText(toolCall)}`)
                          .fontSize(13)
                          .fontWeight(FontWeight.Medium)
                          .fontColor($r('app.color.text_primary'))
                        Text('点一下，拼指令带机器人找星星')
                          .fontSize(11)
                          .fontColor($r('app.color.text_tertiary'))
                      }
                      .alignItems(HorizontalAlign.Start)
                      .margin({ left: 8 })
                      .layoutWeight(1)

                      Text('>')
                        .fontSize(14)
                        .fontColor($r('app.color.text_tertiary'))
                    }
                    .width('100%')
                    .padding(12)
                    .backgroundColor(this.themeAiBubble)
                    .borderRadius(12)
                    .border({ width: 1, color: $r('app.color.divider') })
                    .margin({ bottom: 6 })
                    .onClick(() => {
                      this.onOpenRobotCoderSheet(toolCall)
                    })
                  }
                }, (toolCall: ToolCall, index: number) => 'robot_coder_' + toolCall.id + '_' + index.toString())
              }

              // english_roleplay 待答时显示入口横幅，点开全屏 2D 绘本小剧场。
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderRoleplayInteractionCard(toolCall, index)) {
                    Row() {
                      Column() {
                        Text('🎭')
                          .fontSize(16)
                      }
                      .width(32)
                      .height(32)
                      .borderRadius(16)
                      .backgroundColor(withColorAlpha(this.themePrimary, '18'))
                      .alignItems(HorizontalAlign.Center)
                      .justifyContent(FlexAlign.Center)

                      Column({ space: 2 }) {
                        Text('英语小剧场 · ' + this.getRoleplayScenarioTitle(toolCall))
                          .fontSize(13)
                          .fontWeight(FontWeight.Medium)
                          .fontColor($r('app.color.text_primary'))
                        Text('点开和 NPC 说英语，4 轮完成')
                          .fontSize(11)
                          .fontColor($r('app.color.text_tertiary'))
                      }
                      .alignItems(HorizontalAlign.Start)
                      .margin({ left: 8 })
                      .layoutWeight(1)

                      Text('>')
                        .fontSize(14)
                        .fontColor($r('app.color.text_tertiary'))
                    }
                    .width('100%')
                    .padding(12)
                    .backgroundColor(this.themeAiBubble)
                    .borderRadius(12)
                    .border({ width: 1, color: $r('app.color.divider') })
                    .margin({ bottom: 6 })
                    .onClick(() => {
                      this.onOpenRoleplaySheet(toolCall)
                    })
                  }
                }, (toolCall: ToolCall, index: number) => 'english_roleplay_' + toolCall.id + '_' + index.toString())
              }

              // sudoku 待答时显示独立互动卡片;提交后收缩到 timeline step 内。
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderSudokuInteractionCard(toolCall, index)) {
                    SudokuCard({
                      toolCall: toolCall,
                      isAnswered: false,
                      answeredPayload: '',
                      largeSize: false,
                      onAnswer: (toolCallId: string, answerJson: string): void => {
                        this.onAskUserAnswer(toolCallId, answerJson)
                      }
                    })
                      .margin({ bottom: 6 })
                  }
                }, (toolCall: ToolCall, index: number) => 'sudoku_' + toolCall.id + '_' + index.toString())
              }
              // categorization 待答时显示独立互动卡片;提交后收缩到 timeline step 内。
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderCategorizationInteractionCard(toolCall, index)) {
                    CategorizationCard({
                      toolCall: toolCall,
                      isAnswered: false,
                      answeredPayload: toolCall.approvalReason,
                      largeSize: false,
                      onAnswer: (toolCallId: string, answerJson: string): void => {
                        this.onAskUserAnswer(toolCallId, answerJson)
                      }
                    })
                      .margin({ bottom: 6 })
                  }
                }, (toolCall: ToolCall, index: number) => 'categorization_' + toolCall.id + '_' + index.toString())
              }
              // picture_vocab 待答时显示独立互动卡片;提交后收缩到 timeline step 内。
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderPictureVocabInteractionCard(toolCall, index)) {
                    PictureVocabCard({
                      toolCall: toolCall,
                      isAnswered: false,
                      answeredPayload: '',
                      onAnswer: (toolCallId: string, answerJson: string): void => {
                        this.onAskUserAnswer(toolCallId, answerJson)
                      }
                    })
                      .margin({ bottom: 6 })
                  }
                }, (toolCall: ToolCall, index: number) => 'picture_vocab_' + toolCall.id + '_' + index.toString())
              }
              // listening_quiz 待答时显示独立互动卡片;提交后收缩到 timeline step 内。
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderListeningQuizInteractionCard(toolCall, index)) {
                    ListeningQuizCard({
                      toolCall: toolCall,
                      isAnswered: false,
                      answeredPayload: '',
                      onAnswer: (toolCallId: string, answerJson: string): void => {
                        this.onAskUserAnswer(toolCallId, answerJson)
                      }
                    })
                      .margin({ bottom: 6 })
                  }
                }, (toolCall: ToolCall, index: number) => 'listening_quiz_' + toolCall.id + '_' + index.toString())
              }
              // pinyin_quiz 待答时显示独立互动卡片;提交后收缩到 timeline step 内。
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderPinyinQuizInteractionCard(toolCall, index)) {
                    PinyinQuizCard({
                      toolCall: toolCall,
                      isAnswered: false,
                      answeredPayload: '',
                      onAnswer: (toolCallId: string, answerJson: string): void => {
                        this.onAskUserAnswer(toolCallId, answerJson)
                      }
                    })
                      .margin({ bottom: 6 })
                  }
                }, (toolCall: ToolCall, index: number) => 'pinyin_quiz_' + toolCall.id + '_' + index.toString())
              }
              // matching_pairs 待答时显示独立互动卡片;提交后收缩到 timeline step 内。
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderMatchingPairsInteractionCard(toolCall, index)) {
                    MatchingPairsCard({
                      toolCall: toolCall,
                      isAnswered: false,
                      answeredPayload: '',
                      onAnswer: (toolCallId: string, answerJson: string): void => {
                        this.onAskUserAnswer(toolCallId, answerJson)
                      }
                    })
                      .margin({ bottom: 6 })
                  }
                }, (toolCall: ToolCall, index: number) => 'matching_pairs_' + toolCall.id + '_' + index.toString())
              }
              // memory_match 待答时显示独立互动卡片;提交后收缩到 timeline step 内。
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderMemoryMatchInteractionCard(toolCall, index)) {
                    MemoryMatchCard({
                      toolCall: toolCall,
                      isAnswered: false,
                      answeredPayload: '',
                      onAnswer: (toolCallId: string, answerJson: string): void => {
                        this.onAskUserAnswer(toolCallId, answerJson)
                      }
                    })
                      .margin({ bottom: 6 })
                  }
                }, (toolCall: ToolCall, index: number) => 'memory_match_' + toolCall.id + '_' + index.toString())
              }
              // snake_game 待答时显示独立互动卡片;提交后收缩到 timeline step 内。
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderSnakeGameInteractionCard(toolCall, index)) {
                    SnakeCard({
                      toolCall: toolCall,
                      isAnswered: false,
                      answeredPayload: '',
                      onAnswer: (toolCallId: string, answerJson: string): void => {
                        this.onAskUserAnswer(toolCallId, answerJson)
                      }
                    })
                      .margin({ bottom: 6 })
                  }
                }, (toolCall: ToolCall, index: number) => 'snake_game_' + toolCall.id + '_' + index.toString())
              }
              // hanzi_card 待答时显示独立互动卡片;提交后收缩到 timeline step 内。
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderHanziCardInteractionCard(toolCall, index)) {
                    HanziCard({
                      toolCall: toolCall,
                      isAnswered: false,
                      answeredPayload: '',
                      onAnswer: (toolCallId: string, answerJson: string): void => {
                        this.onAskUserAnswer(toolCallId, answerJson)
                      }
                    })
                      .margin({ bottom: 6 })
                  }
                }, (toolCall: ToolCall, index: number) => 'hanzi_card_' + toolCall.id + '_' + index.toString())
              }
              // pinyin_card 待答时显示独立互动卡片;提交后收缩到 timeline step 内。
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderPinyinCardInteractionCard(toolCall, index)) {
                    PinyinCard({
                      toolCall: toolCall,
                      isAnswered: false,
                      answeredPayload: '',
                      onAnswer: (toolCallId: string, answerJson: string): void => {
                        this.onAskUserAnswer(toolCallId, answerJson)
                      }
                    })
                      .margin({ bottom: 6 })
                  }
                }, (toolCall: ToolCall, index: number) => 'pinyin_card_' + toolCall.id + '_' + index.toString())
              }
              // picture_talk 待答时显示独立互动卡片;提交后收缩到 timeline step 内。
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderPictureTalkInteractionCard(toolCall, index)) {
                    PictureTalkCard({
                      toolCall: toolCall,
                      isAnswered: false,
                      answeredPayload: '',
                      onAnswer: (toolCallId: string, answerJson: string): void => {
                        this.onAskUserAnswer(toolCallId, answerJson)
                      }
                    })
                      .margin({ bottom: 6 })
                  }
                }, (toolCall: ToolCall, index: number) => 'picture_talk_' + toolCall.id + '_' + index.toString())
              }
              // chinese_quiz 待答时显示独立互动卡片;提交后收缩到 timeline step 内。
              if (this.message.hasToolCalls()) {
                ForEach(this.message.toolCalls, (toolCall: ToolCall, index: number) => {
                  if (this.shouldRenderChineseQuizInteractionCard(toolCall, index)) {
                    ChineseQuizCard({
                      toolCall: toolCall,
                      isAnswered: false,
                      answeredPayload: '',
                      onAnswer: (toolCallId: string, answerJson: string): void => {
                        this.onAskUserAnswer(toolCallId, answerJson)
                      }
                    })
                      .margin({ bottom: 6 })
                  }
                }, (toolCall: ToolCall, index: number) => 'chinese_quiz_' + toolCall.id + '_' + index.toString())
              }
            }


            // ========== 附件区域（AI 生成的图片） ==========
            if (this.hasRenderableMessageAttachments()) {
              this.AssistantAttachments()
            }

            // ========== 加载状态（parts 为空且正在生成时） ==========
            if (this.message.parts.length === 0 && (this.message.isGenerating || this.message.isSearching)) {
              if (this.message.isSearching) {
                this.SearchingIndicatorInline()
              } else {
                this.TypingIndicator()
              }
            }

            // ========== 翻译结果区域（嵌入式可折叠卡片） ==========
            if (this.showTranslation) {
              this.TranslationCard()
            }
          }
          .width('100%')
          .onClick(() => {
            if (!this.isMultiSelectMode && (this.speakingMessageId === this.message.id)) {
              this.onTTSStop()
            }
          })
          // ========== 工具栏 ==========
          if (this.shouldShowAssistantToolbar()) {
            Row() {
              // 复制
              if (this.canCopyMessageContent()) {
                SymbolGlyph($r('sys.symbol.checkmark_square_on_square'))
                  .fontSize(14)
                  .fontColor([$r('app.color.text_tertiary')])
                  .onClick(() => { this.handleCopy() })
              }

              // 重新生成
              SymbolGlyph($r('sys.symbol.arrow_clockwise'))
                .fontSize(14)
                .fontColor([$r('app.color.text_tertiary')])
                .margin({ left: this.canCopyMessageContent() ? 16 : 0 })
                .onClick(() => { this.onRegenerate() })

              // 朗读
              if (this.canReadMessageContent()) {
                SymbolGlyph((this.speakingMessageId === this.message.id) ? $r('sys.symbol.pause') : $r('sys.symbol.speaker_wave_2'))
                  .fontSize(14)
                  .fontColor([(this.speakingMessageId === this.message.id) ? this.themePrimary : $r('app.color.text_tertiary')])
                  .margin({ left: 16 })
                  .onClick(() => {
                    if ((this.speakingMessageId === this.message.id)) { this.onTTSStop() } else { this.onTTS(this.message.id, this.message.content) }
                  })
              }

              // 翻译
              if (this.canTranslateMessageContent()) {
                SymbolGlyph($r('sys.symbol.translate'))
                  .fontSize(14)
                  .fontColor([$r('app.color.text_tertiary')])
                  .margin({ left: 16 })
                  .bindMenu(this.TranslateSubMenu())
              }

              // 更多
              SymbolGlyph($r('sys.symbol.dot_grid_2x2'))
                .fontSize(14)
                .fontColor([$r('app.color.text_tertiary')])
                .margin({ left: 16 })
                .bindMenu(this.AssistantMoreMenu())

              Blank()
            }
            .width('100%')
            .margin({ top: 6 })
          }
        }
        .width('100%')
        .margin({ top: this.showHeader ? 8 : 0 })
        .padding({ left: 12, right: 12, top: 10, bottom: 10 })
          .backgroundColor(this.isMultiSelectMode && this.isSelected
            ? this.themePrimaryLight
            : this.themeAiBubble)
          .borderRadius(16)
          .border({
            width: this.isMultiSelectMode && this.isSelected ? 1.2 : 0.5,
            color: this.isMultiSelectMode && this.isSelected ? this.themePrimary : $r('app.color.bubble_border')
          })
          .clip(true)
      }
      .enabled(!this.isMultiSelectMode)
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .constraintSize({ maxWidth: '100%' })
    .alignItems(VerticalAlign.Top)
    .onTouch((event: TouchEvent) => {
      this.handleMultiSelectTouch(event)
    })
    .bindSheet($$this.showLatexPreview, this.LatexPreviewSheetBuilder(), {
      height: SheetSize.MEDIUM,
      detents: [SheetSize.MEDIUM, SheetSize.LARGE],
      dragBar: true,
      showClose: true,
      title: { title: 'LaTeX' },
      onDisappear: () => {
        this.latexPreviewPixelMap = null
        this.latexPreviewScale = 1
        this.latexPreviewLastScale = 1
        this.latexPreviewOffsetX = 0
        this.latexPreviewOffsetY = 0
        this.latexPreviewLastOffsetX = 0
        this.latexPreviewLastOffsetY = 0
      }
    })
  }

  // 等待 AI 响应的立体跳动点动画
  @Builder
  TypingIndicator() {
    Row() {
      CubeSpinnerBubble({ dotSize: 7, spacing: 5 })
    }
    .width('100%')
    .justifyContent(FlexAlign.Start)
    // 跳动点淡出过渡动画
    .transition(TransitionEffect.OPACITY.animation({ duration: 150 }))
  }

  // 搜索状态指示器（AI 消息区域内联显示）
  @Builder
  SearchingIndicatorInline() {
    Row() {
      Row({ space: 6 }) {
        SymbolGlyph($r('sys.symbol.international_insurance'))
          .fontSize(13)
          .fontColor([this.themePrimary])

        Text(this.getSearchingIndicatorText())
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .constraintSize({ maxWidth: 150 })
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        // 三个跳动的点
        TypingDots({ dotSize: 4, spacing: 2 })
      }
      .constraintSize({ maxWidth: 220 })
      .padding({ left: 10, right: 10, top: 5, bottom: 5 })
      .backgroundColor(this.themeAiBubble)
      .borderRadius(14)
      .clip(true)
    }
    .width('100%')
    .justifyContent(FlexAlign.Start)
    // 搜索指示器淡出过渡动画
    .transition(TransitionEffect.OPACITY.animation({ duration: 150 }))
  }

  // 翻译结果卡片（嵌入式可折叠）
  @Builder
  TranslationCard() {
    Column() {
      // 翻译标题栏（点击可折叠）
      Row() {
        SymbolGlyph($r('sys.symbol.translate'))
          .fontSize(14)
          .fontColor([$r('app.color.text_secondary')])

        Text($r('app.string.translation_label'))
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
          .margin({ left: 6 })

        Blank()

        // 展开/折叠箭头
        SymbolGlyph($r('sys.symbol.chevron_down'))
          .fontSize(14)
          .fontColor([$r('app.color.text_tertiary')])
          .rotate({ angle: this.isTranslationExpanded ? 0 : -90 })
          .animation({ duration: 200, curve: Curve.EaseOut })
      }
      .width('100%')
      .height(36)
      .padding({ left: 12, right: 12 })
      .onClick(() => {
        this.notifyInteractiveContentResize()
        this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseOut }, () => {
          this.isTranslationExpanded = !this.isTranslationExpanded
        })
      })

      // 翻译内容
      if (this.isTranslationExpanded) {
        Column() {
          if (this.isTranslating) {
            Row() {
              LoadingProgress()
                .width(14)
                .height(14)
                .color(this.themePrimary)
              Text($r('app.string.translation_loading'))
                .fontSize(13)
                .fontColor($r('app.color.text_secondary'))
                .margin({ left: 8 })
            }
            .padding({ left: 12, right: 12, bottom: 12 })
          } else if (this.translatedText !== '') {
            Column() {
              Markdown({
                controller: this.translationMarkdownController,
                text: this.getReadonlyTranslatedText()
              })
                .constraintSize({ maxWidth: '100%' })
                .backgroundColor(Color.Transparent)
            }
            .width('100%')
            .padding({ left: 12, right: 12, bottom: 12 })
          }
        }
        .transition(TransitionEffect.OPACITY.animation({ duration: 200 }))
      }
    }
    .width('100%')
    .margin({ top: 8 })
    .backgroundColor($r('app.color.divider'))
    .borderRadius(12)
    .clip(true)
  }

  // assistant 消息统一优先走 parts 渲染;旧字段只作为迁移来源和极端空数据兜底。
	  private shouldRenderPartsTimeline(): boolean {
    if (this.message.role === MessageRole.ASSISTANT) {
      ensureMessageParts(this.message)
    }
	    if (this.message.parts.length === 0) {
	      return false
	    }
    for (let i = 0; i < this.message.parts.length; i++) {
      const kind = this.message.parts[i].kind
      if (kind === MessagePartKind.REASONING || kind === MessagePartKind.TOOL) {
        return true
      }
    }
	    return false
	  }

  private shouldRenderParts(): boolean {
    if (this.message.role === MessageRole.ASSISTANT) {
      ensureMessageParts(this.message)
    }
    return this.message.parts.length > 0
  }

  private getOrderedMessagePartBlocks(): MessagePartBlock[] {
    if (this.message.role === MessageRole.ASSISTANT) {
      ensureMessageParts(this.message)
    }
    return groupMessageParts(this.message.parts)
  }

  private buildPartBlockKey(block: MessagePartBlock, index: number): string {
    const firstPartKey = block.parts.length > 0 ? this.buildPartIdentityKey(block.parts[0], 0) : 'empty'
    const lastIndex = block.parts.length - 1
    const lastPartKey = lastIndex >= 0 ? this.buildPartIdentityKey(block.parts[lastIndex], lastIndex) : 'empty'
    return block.kind + '_' + index.toString() + '_' + block.parts.length.toString() + '_' +
      firstPartKey + '_' + lastPartKey
  }

  private buildPartIdentityKey(part: MessagePart, index: number): string {
    const sourceKey = this.buildPartSourceIdentityKey(part)
    if (sourceKey !== '') {
      return part.kind + '_' + sourceKey
    }
    if (part.kind === MessagePartKind.TOOL) {
      return 'tool_' + (part.toolCallId !== '' ? part.toolCallId : part.toolName + '_' + index.toString())
    }
    if (part.kind === MessagePartKind.REASONING) {
      return 'reasoning_' + part.reasoningCreatedAt.toString() + '_' + index.toString()
    }
    if (part.kind === MessagePartKind.IMAGE) {
      return 'image_' + fingerprintLongString(part.mediaUrl + '|' + part.mediaName)
    }
    return part.kind + '_' + index.toString()
  }

  private buildPartSourceIdentityKey(part: MessagePart): string {
    if (part.sourceType === '') {
      return ''
    }
    return part.sourceType + '_' + part.sourceItemId + '_' + part.sourceOutputIndex.toString() + '_' +
      part.sourceContentIndex.toString() + '_' + part.sourceSequence.toString()
  }

  private getRenderableThinkingSteps(parts: MessagePart[]): MessagePart[] {
    const steps: MessagePart[] = []
    for (let i = 0; i < parts.length; i++) {
      const p = parts[i]
      // 过滤空 reasoning: 流式期间偶尔会 push 内容为空的 reasoning part(边界重置),
      // 折叠视图里显示两条 "思考中" 且没有正文会特别奇怪, 直接剔除
      if (p.kind === MessagePartKind.REASONING) {
        if (p.text.length > 0) {
          steps.push(p)
        }
        continue
      }
      if (p.kind === MessagePartKind.TOOL) {
        steps.push(p)
      }
    }
    return steps
  }

  private getThinkingSteps(): MessagePart[] {
    return this.getRenderableThinkingSteps(this.message.parts)
  }

  // 判定某个 reasoning part 是否处于 "仍在思考中": 消息还在生成 + 该 part 是 parts 里最后一个 reasoning
  // 且其后没有任何 reasoning/tool/text part (即确实是当前正在输出的那段 reasoning)
  private isActiveReasoningPart(part: MessagePart): boolean {
    if (!this.message.isGenerating) {
      return false
    }
    if (part.kind !== MessagePartKind.REASONING) {
      return false
    }
    // 该 part 之后若还有其它 part (工具调用、文本、甚至另一段 reasoning), 说明这段已经结束
    for (let i = 0; i < this.message.parts.length; i++) {
      if (this.message.parts[i] !== part) {
        continue
      }
      return i === this.message.parts.length - 1
    }
    return false
  }

  // ===== Timeline 主题色 helper =====
  // timeline 块底色跟随当前 AI 气泡主题, 避免在自定义主题下出现固定色污染。
  private getTimelineBackgroundColor(): string {
    return this.themeAiBubble
  }
  // 竖线和图标遮罩 — 竖线要在底色上可见, 图标遮罩要和底色同色才能遮住竖线
  private getTimelineRailColor(): string {
    return withColorAlpha(this.themePrimary, this.isDarkMode ? '88' : '55')
  }

  // ===== reasoning step 独立折叠状态 =====
  private getReasoningKey(part: MessagePart): string {
    return `r_${part.reasoningCreatedAt}`
  }

  private isReasoningStepExpanded(part: MessagePart): boolean {
    const key = this.getReasoningKey(part)
    const collapsedKey = `!${key}`
    if (this.expandedReasoningKeys.includes(collapsedKey)) {
      return false
    }
    if (this.expandedReasoningKeys.includes(key)) {
      return true
    }
    // 正在输出的 reasoning 展示完整正文;生成结束后默认收起,避免深度思考长文本外露。
    if (this.isActiveReasoningPart(part)) {
      return true
    }
    return false
  }

  private toggleReasoningStep(part: MessagePart): void {
    const key = this.getReasoningKey(part)
    const wasExpanded = this.isReasoningStepExpanded(part)
    const next: string[] = []
    for (let i = 0; i < this.expandedReasoningKeys.length; i++) {
      const k = this.expandedReasoningKeys[i]
      if (k !== key && k !== `!${key}`) {
        next.push(k)
      }
    }
    if (wasExpanded) {
      next.push(`!${key}`)
    } else {
      next.push(key)
    }
    this.notifyInteractiveContentResize()
    this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseInOut }, () => {
      this.expandedReasoningKeys = next
    })
  }

  // timeline 标题只保留状态,不展示每段耗时和字数。
  private buildReasoningStepLabel(part: MessagePart): string {
    return this.isActiveReasoningPart(part) ? '深度思考中' : '深度思考'
  }

  // ===== tool step 点击行为 =====
  // 优先级:
  //  1. 抓取类 (scrape_web 等) → 直接 onOpenLink 打开 URL, 不弹中间 sheet
  //  2. OpenAI hosted web_search → 展开查看本次 action/request 和可归属引用
  //  3. 搜索类 (search_web 等) 且成功 → 弹 sheet 列本次引用
  //  4. 老消息: 仅当整条消息只有一个成功搜索 step 时,才允许降级用聚合 message.searchReferences
  //  5. 其它工具但 toolArguments 能解析出 url → 直接 onOpenLink
  //  6. 其它 → 不可点击
  private isToolStepClickable(part: MessagePart): boolean {
    if (isAskUserFunctionName(part.toolName)) {
      return false
    }
    if (isMathQuizFunctionName(part.toolName)) {
      // 数学游戏: 已完成的可以展开查看答题详情
      return this.isSuccessfulToolStep(part)
    }
    if (isMathTeachFunctionName(part.toolName)) {
      return this.isSuccessfulToolStep(part)
    }
    if (isEnglishQuizFunctionName(part.toolName)) {
      // 英语看图说话: 已完成的可以展开查看答题详情
      return this.isSuccessfulToolStep(part)
    }
    if (isNumberPuzzleFunctionName(part.toolName) || isHuarongdaoFunctionName(part.toolName)) {
      // 数字华容道 (含 legacy huarongdao): 已完成的可以展开查看答题详情
      return this.isSuccessfulToolStep(part)
    }
    if (isHandwritingPracticeFunctionName(part.toolName)) {
      // 学写字: 已完成的可以展开查看书写结果
      return this.isSuccessfulToolStep(part)
    }
    if (isCategorizationFunctionName(part.toolName)) {
      // 分类小管家: 已完成的可以展开查看分类结果
      return this.isSuccessfulToolStep(part)
    }
    if (isMazeFunctionName(part.toolName)) {
      return this.isSuccessfulToolStep(part)
    }
    if (isChainFactoryFunctionName(part.toolName)) {
      return this.isSuccessfulToolStep(part)
    }
    if (isWhackAMoleFunctionName(part.toolName)) {
      return this.isSuccessfulToolStep(part)
    }
    if (isBubbleShooterFunctionName(part.toolName)) {
      return this.isSuccessfulToolStep(part)
    }
    if (isRobotCoderFunctionName(part.toolName)) {
      return this.isSuccessfulToolStep(part)
    }
    if (isPlayCartoonFunctionName(part.toolName)) {
      return this.isSuccessfulToolStep(part)
    }
    if (isSudokuFunctionName(part.toolName)) {
      return this.isSuccessfulToolStep(part)
    }
    if (isPictureVocabFunctionName(part.toolName)) {
      return this.isSuccessfulToolStep(part)
    }
    if (isListeningQuizFunctionName(part.toolName)) {
      return this.isSuccessfulToolStep(part)
    }
    if (isPinyinQuizFunctionName(part.toolName)) {
      return this.isSuccessfulToolStep(part)
    }
    if (isHanziCardFunctionName(part.toolName)) {
      return this.isSuccessfulToolStep(part)
    }
    if (isPinyinCardFunctionName(part.toolName)) {
      return this.isSuccessfulToolStep(part)
    }
    if (isPictureTalkFunctionName(part.toolName)) {
      return this.isSuccessfulToolStep(part)
    }
    if (isChineseQuizFunctionName(part.toolName)) {
      return this.isSuccessfulToolStep(part)
    }
    if (isMapCardFunctionName(part.toolName)) {
      // 中国地图小课堂: 已完成的可以展开回看讲解
      return this.isSuccessfulToolStep(part)
    }
    if (isMapQuizFunctionName(part.toolName)) {
      // 中国地图出题: 已完成的可以展开回看答题结果
      return this.isSuccessfulToolStep(part)
    }
    if (isMapPuzzleFunctionName(part.toolName)) {
      // 中国地图拼图: 已完成的可以展开回看拼图结果
      return this.isSuccessfulToolStep(part)
    }
    if (isRoomEnglishFunctionName(part.toolName)) {
      // 客餐厅 3D 英语探索: 已完成的可以展开回看这次收集到的单词
      return this.isSuccessfulToolStep(part)
    }
    if (isCityEnglishFunctionName(part.toolName)) {
      // 小词城 3D 英语探索: 已完成的可以展开回看这次收集到的单词
      return this.isSuccessfulToolStep(part)
    }
    if (isFarmEnglishFunctionName(part.toolName)) {
      // 阳光农场 3D 英语探索: 已完成的可以展开回看这次点开的单词
      return this.isSuccessfulToolStep(part)
    }
    if (isAirportEnglishFunctionName(part.toolName)) {
      // 3D 机场英语探索: 已完成的可以展开回看这次点开的单词
      return this.isSuccessfulToolStep(part)
    }
    if (isConstructionSiteEnglishFunctionName(part.toolName)) {
      // 3D 工地英语探索: 已完成的可以展开回看这次点开的单词
      return this.isSuccessfulToolStep(part)
    }
    if (isChristmasEnglishFunctionName(part.toolName)) {
      // 3D 圣诞村英语探索: 已完成的可以展开回看这次点开的单词
      return this.isSuccessfulToolStep(part)
    }
    if (isCozyFarmEnglishFunctionName(part.toolName)) {
      // 暖阳农场 3D 英语探索: 已完成的可以展开回看这次点开的单词
      return this.isSuccessfulToolStep(part)
    }
    if (isNumberBlocksFunctionName(part.toolName)) {
      // 认数字 Numberblocks: 已完成的可以展开回看这次看过的数字
      return this.isSuccessfulToolStep(part)
    }
    if (isMusicEarFunctionName(part.toolName)) {
      // 音符小耳朵: 已完成的可以展开回看这一轮成绩
      return this.isSuccessfulToolStep(part)
    }
    if (isEnglishRoleplayFunctionName(part.toolName)) {
      // 英语小剧场: 已完成的可以展开回看这一轮成绩
      return this.isSuccessfulToolStep(part)
    }
    if (isMatchingPairsFunctionName(part.toolName)) {
      return this.isSuccessfulToolStep(part)
    }
    if (isMemoryMatchFunctionName(part.toolName)) {
      return this.isSuccessfulToolStep(part)
    }
    if (isSnakeGameFunctionName(part.toolName)) {
      return this.isSuccessfulToolStep(part)
    }
    if (isVerticalMathFunctionName(part.toolName)) {
      // 竖式计算: 已完成的可以展开查看答题详情
      return this.isSuccessfulToolStep(part)
    }
    if (isImageGenerationFunctionName(part.toolName)) {
      return this.isSuccessfulToolStep(part)
    }
    if (isMusicGenerationFunctionName(part.toolName)) {
      return this.isSuccessfulToolStep(part)
    }
    if (isScrapeWebFunctionName(part.toolName)) {
      // 抓取类只要能取到 url 就可点
      return this.extractToolStepUrl(part) !== '' || this.firstRefUrl(part) !== ''
    }
    if (isSearchWebFunctionName(part.toolName)) {
      if (this.isHostedOpenAIWebSearchStep(part)) {
        return this.hasHostedWebSearchDetails(part) || this.resolveToolStepSearchReferences(part).length > 0
      }
      if (!this.isSuccessfulToolStep(part)) {
        return false
      }
      return this.resolveToolStepSearchReferences(part).length > 0
    }
    return this.extractToolStepUrl(part) !== ''
  }

  private isSuccessfulToolStep(part: MessagePart): boolean {
    return part.toolStatus === ToolPartStatus.SUCCEEDED && !part.toolIsError
  }

  private isHostedOpenAIWebSearchStep(part: MessagePart): boolean {
    return isSearchWebFunctionName(part.toolName) &&
      (part.toolCallId.startsWith('hws_') || part.toolSourceLabel === 'OpenAI Web Search')
  }

  private hasHostedWebSearchDetails(part: MessagePart): boolean {
    return this.isHostedOpenAIWebSearchStep(part) && part.toolArguments.trim() !== '' &&
      part.toolArguments.trim() !== '{}'
  }

  private getToolStepKey(part: MessagePart): string {
    return part.toolCallId !== '' ? `tool_${part.toolCallId}` : `tool_${part.toolName}_${part.toolArguments.length}`
  }

  private isToolStepExpanded(part: MessagePart): boolean {
    const key = this.getToolStepKey(part)
    // 用户手动折叠过 → 强制折叠
    if (this.expandedToolStepKeys.includes(`!${key}`)) {
      return false
    }
    // 用户手动展开过 → 强制展开
    if (this.expandedToolStepKeys.includes(key)) {
      return true
    }
    // 默认行为: 图片生成/数学游戏/英语看图说话 成功后默认展开查看结果
    if (isImageGenerationFunctionName(part.toolName) || isMathQuizFunctionName(part.toolName) || isMathTeachFunctionName(part.toolName) || isEnglishQuizFunctionName(part.toolName) || isNumberPuzzleFunctionName(part.toolName) || isHuarongdaoFunctionName(part.toolName) || isHandwritingPracticeFunctionName(part.toolName) || isCategorizationFunctionName(part.toolName) || isMazeFunctionName(part.toolName) || isSudokuFunctionName(part.toolName) || isPictureVocabFunctionName(part.toolName) || isListeningQuizFunctionName(part.toolName) || isPinyinQuizFunctionName(part.toolName) || isMatchingPairsFunctionName(part.toolName) || isMemoryMatchFunctionName(part.toolName) || isSnakeGameFunctionName(part.toolName) || isVerticalMathFunctionName(part.toolName) || isMusicGenerationFunctionName(part.toolName) || isHanziCardFunctionName(part.toolName) || isPinyinCardFunctionName(part.toolName) || isPictureTalkFunctionName(part.toolName) || isChineseQuizFunctionName(part.toolName) || isMapCardFunctionName(part.toolName) || isMapQuizFunctionName(part.toolName) || isRoomEnglishFunctionName(part.toolName) || isCityEnglishFunctionName(part.toolName) || isFarmEnglishFunctionName(part.toolName) || isAirportEnglishFunctionName(part.toolName) || isChristmasEnglishFunctionName(part.toolName) || isCozyFarmEnglishFunctionName(part.toolName) || isNumberBlocksFunctionName(part.toolName) || isMusicEarFunctionName(part.toolName) || isPlayCartoonFunctionName(part.toolName) || isChainFactoryFunctionName(part.toolName) || isConstructionSiteEnglishFunctionName(part.toolName) || isWhackAMoleFunctionName(part.toolName) || isBubbleShooterFunctionName(part.toolName) || isRobotCoderFunctionName(part.toolName) || isEnglishRoleplayFunctionName(part.toolName)) {
      return this.isSuccessfulToolStep(part)
    }
    return false
  }

  private toggleToolStep(part: MessagePart): void {
    const key = this.getToolStepKey(part)
    // 默认展开的工具类型: 图片生成、数学游戏、英语看图说话、数字华容道、迷宫等
    const isDefaultExpanded = this.isSuccessfulToolStep(part) &&
      (isImageGenerationFunctionName(part.toolName) || isMathQuizFunctionName(part.toolName) || isMathTeachFunctionName(part.toolName) || isEnglishQuizFunctionName(part.toolName) || isNumberPuzzleFunctionName(part.toolName) || isHuarongdaoFunctionName(part.toolName) || isHandwritingPracticeFunctionName(part.toolName) || isCategorizationFunctionName(part.toolName) || isMazeFunctionName(part.toolName) || isSudokuFunctionName(part.toolName) || isPictureVocabFunctionName(part.toolName) || isListeningQuizFunctionName(part.toolName) || isPinyinQuizFunctionName(part.toolName) || isMatchingPairsFunctionName(part.toolName) || isMemoryMatchFunctionName(part.toolName) || isSnakeGameFunctionName(part.toolName) || isVerticalMathFunctionName(part.toolName) || isMusicGenerationFunctionName(part.toolName) || isHanziCardFunctionName(part.toolName) || isPinyinCardFunctionName(part.toolName) || isPictureTalkFunctionName(part.toolName) || isChineseQuizFunctionName(part.toolName) || isMapCardFunctionName(part.toolName) || isMapQuizFunctionName(part.toolName) || isRoomEnglishFunctionName(part.toolName) || isCityEnglishFunctionName(part.toolName) || isFarmEnglishFunctionName(part.toolName) || isAirportEnglishFunctionName(part.toolName) || isChristmasEnglishFunctionName(part.toolName) || isCozyFarmEnglishFunctionName(part.toolName) || isNumberBlocksFunctionName(part.toolName) || isMusicEarFunctionName(part.toolName) || isPlayCartoonFunctionName(part.toolName) || isChainFactoryFunctionName(part.toolName) || isConstructionSiteEnglishFunctionName(part.toolName) || isWhackAMoleFunctionName(part.toolName) || isBubbleShooterFunctionName(part.toolName) || isRobotCoderFunctionName(part.toolName) || isEnglishRoleplayFunctionName(part.toolName))
    const next: string[] = []
    let found = false
    let foundCollapsed = false
    for (let i = 0; i < this.expandedToolStepKeys.length; i++) {
      if (this.expandedToolStepKeys[i] === key) {
        found = true
        continue
      }
      if (this.expandedToolStepKeys[i] === `!${key}`) {
        foundCollapsed = true
        continue
      }
      next.push(this.expandedToolStepKeys[i])
    }
    if (found) {
      // 用户之前手动展开过 → 移除后回到默认状态
      // 对于默认展开的工具, 需要添加 !key 来显式折叠
      if (isDefaultExpanded) {
        next.push(`!${key}`)
      }
    } else if (foundCollapsed) {
      // 用户之前手动折叠过 → 移除折叠标记, 回到默认(默认展开=展开)
    } else {
      // 默认状态: 默认展开的工具 → 加 !key 来折叠; 其他工具 → 加 key 来展开
      if (isDefaultExpanded) {
        next.push(`!${key}`)
      } else {
        next.push(key)
      }
    }
    this.notifyInteractiveContentResize()
    this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseInOut }, () => {
      this.expandedToolStepKeys = next
    })
  }

  private findToolResultForCall(toolCallId: string): ToolResult | null {
    for (let i = 0; i < this.message.toolResults.length; i++) {
      if (this.message.toolResults[i].toolCallId === toolCallId) {
        return this.message.toolResults[i]
      }
    }
    return null
  }

  private isAskUserToolCallAnswered(toolCall: ToolCall, index: number): boolean {
    if (toolCall.approvalState === 'answered') {
      return true
    }
    if (this.findToolResultForCall(toolCall.id) !== null) {
      return true
    }
    return index < this.message.toolResults.length
  }

  private shouldRenderAskUserInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isAskUserFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderMathQuizInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isMathQuizFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderMathTeachInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isMathTeachFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderEnglishQuizInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isEnglishQuizFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  // number_puzzle (含 legacy huarongdao) 待答互动卡片守卫
  private shouldRenderNumberPuzzleInteractionCard(toolCall: ToolCall, index: number): boolean {
    if ((!isNumberPuzzleFunctionName(toolCall.functionName) && !isHuarongdaoFunctionName(toolCall.functionName)) ||
      this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderHandwritingInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isHandwritingPracticeFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private getHandwritingCharacter(toolCall: ToolCall): string {
    try {
      const args = JSON.parse(toolCall.arguments) as Record<string, Object>
      return (args['character'] as string) ?? '字'
    } catch (_e) {
      return '字'
    }
  }

  private getMazeDifficultyText(toolCall: ToolCall): string {
    try {
      const args = JSON.parse(toolCall.arguments) as Record<string, Object>
      const d = (args['difficulty'] as number) ?? 1
      if (d >= 4) {
        return '大师 · 15×15'
      }
      if (d >= 3) {
        return '挑战 · 13×13'
      }
      if (d >= 2) {
        return '进阶 · 11×11'
      }
      return '简单 · 9×9'
    } catch (_e) {
      return '简单 · 9×9'
    }
  }


  private shouldRenderCategorizationInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isCategorizationFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderMazeInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isMazeFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderCartoonInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isPlayCartoonFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderSudokuInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isSudokuFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderPictureVocabInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isPictureVocabFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderListeningQuizInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isListeningQuizFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderPinyinQuizInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isPinyinQuizFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderMatchingPairsInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isMatchingPairsFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderMemoryMatchInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isMemoryMatchFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderSnakeGameInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isSnakeGameFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderHanziCardInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isHanziCardFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderPinyinCardInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isPinyinCardFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderPictureTalkInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isPictureTalkFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderChineseQuizInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isChineseQuizFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderMapCardInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isMapCardFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderMapPuzzleInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isMapPuzzleFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderMapQuizInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isMapQuizFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderRoomEnglishInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isRoomEnglishFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderCityEnglishInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isCityEnglishFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderFarmEnglishInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isFarmEnglishFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderAirportEnglishInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isAirportEnglishFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderConstructionSiteEnglishInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isConstructionSiteEnglishFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderChristmasEnglishInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isChristmasEnglishFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderCozyFarmEnglishInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isCozyFarmEnglishFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderNumberBlocksInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isNumberBlocksFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderChainFactoryInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isChainFactoryFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private getChainFactoryDifficultyText(toolCall: ToolCall): string {
    try {
      const parsed = JSON.parse(toolCall.arguments) as Record<string, Object>
      const diff = (parsed['difficulty'] as number) ?? 1
      if (diff >= 4) {
        return '挑战 · 7-8 岁'
      }
      if (diff === 3) {
        return '进阶 · 6-7 岁'
      }
      if (diff === 2) {
        return '简单 · 5-6 岁'
      }
      return '入门 · 5 岁'
    } catch (_e) {
      return '入门 · 5 岁'
    }
  }

  private shouldRenderWhackAMoleInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isWhackAMoleFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderBubbleShooterInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isBubbleShooterFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderRobotCoderInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isRobotCoderFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private getWhackAMoleDifficultyText(toolCall: ToolCall): string {
    try {
      const parsed = JSON.parse(toolCall.arguments) as Record<string, Object>
      const diff = (parsed['difficulty'] as number) ?? 1
      if (diff >= 3) {
        return '眼疾手快 · 7-8 岁'
      }
      if (diff === 2) {
        return '正常打 · 6-7 岁'
      }
      return '慢慢来 · 5-6 岁'
    } catch (_e) {
      return '慢慢来 · 5-6 岁'
    }
  }

  private getBubbleShooterDifficultyText(toolCall: ToolCall): string {
    try {
      const parsed = JSON.parse(toolCall.arguments) as Record<string, Object>
      const diff = Math.floor((parsed['difficulty'] as number) ?? 1)
      return bubbleShooterDifficultyLabel(diff)
    } catch (_e) {
      return bubbleShooterDifficultyLabel(0)
    }
  }

  private getRobotCoderDifficultyText(toolCall: ToolCall): string {
    try {
      const parsed = JSON.parse(toolCall.arguments) as Record<string, Object>
      const diff = Math.floor((parsed['difficulty'] as number) ?? 1)
      if (diff >= 4) {
        return '小小工程师 · 7-8 岁'
      }
      if (diff === 3) {
        return '学会重复 · 6-7 岁'
      }
      if (diff === 2) {
        return '绕过障碍 · 5-6 岁'
      }
      return '小小机器人 · 5 岁'
    } catch (_e) {
      return '小小机器人 · 5 岁'
    }
  }

  private shouldRenderMusicEarInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isMusicEarFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private shouldRenderRoleplayInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isEnglishRoleplayFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private getRoleplayScenarioTitle(toolCall: ToolCall): string {
    try {
      const parsed = JSON.parse(toolCall.arguments) as Record<string, Object>
      const scenario = findRoleplayScenario((parsed['scenario'] as string) ?? '')
      if (scenario !== null) {
        return scenario.title
      }
    } catch (_e) {
    }
    return '英语小剧场'
  }

  private getMusicEarDrillText(toolCall: ToolCall): string {
    try {
      const parsed = JSON.parse(toolCall.arguments) as Record<string, Object>
      const drill = (parsed['drill'] as string) ?? 'high_low'
      if (drill === 'echo') {
        return '听音复述'
      }
      if (drill === 'guess_song') {
        return '听旋律猜歌'
      }
      return '听音辨高低'
    } catch (_e) {
      return '听音练习'
    }
  }

  private shouldRenderVerticalMathInteractionCard(toolCall: ToolCall, index: number): boolean {
    if (!isVerticalMathFunctionName(toolCall.functionName) || this.shouldHideToolCallCard(toolCall)) {
      return false
    }
    return !this.isAskUserToolCallAnswered(toolCall, index)
  }

  private getCategorizationTheme(toolCall: ToolCall): string {
    try {
      const args = JSON.parse(toolCall.arguments) as Record<string, Object>
      const theme = args['theme']
      if (typeof theme === 'string' && theme.trim() !== '') {
        return theme.trim()
      }
    } catch (_e) {
    }
    return ''
  }

  private parseAskUserQuestions(raw: string): AskUserTimelineQuestion[] {
    const questions: AskUserTimelineQuestion[] = []
    try {
      const parsed = JSON.parse(raw) as Record<string, Object>
      const rawQuestions = parsed.questions
      if (!Array.isArray(rawQuestions)) {
        return questions
      }
      const list = rawQuestions as Object[]
      for (let i = 0; i < list.length; i++) {
        const item = list[i] as Record<string, Object>
        if (item === null || item === undefined) {
          continue
        }
        const idValue = item.id
        const questionValue = item.question
        const typeValue = item.selection_type
        questions.push({
          id: typeof idValue === 'string' && idValue.trim() !== '' ? idValue : `q_${i}`,
          question: typeof questionValue === 'string' ? questionValue : '',
          selectionType: typeof typeValue === 'string' ? typeValue : 'text'
        })
      }
    } catch (_e) {
    }
    return questions
  }

  private readAskUserAnswerValue(value: Object | undefined): string {
    if (value === undefined || value === null) {
      return ''
    }
    if (typeof value === 'string') {
      return value.trim()
    }
    const record = value as Record<string, Object>
    const answer = record.answer
    if (typeof answer === 'string') {
      return answer.trim()
    }
    const customAnswer = record.custom_answer
    if (typeof customAnswer === 'string') {
      return customAnswer.trim()
    }
    const selectedOptions = record.selected_options
    if (Array.isArray(selectedOptions)) {
      const parts: string[] = []
      const selectedOptionList = selectedOptions as string[]
      for (let i = 0; i < selectedOptionList.length; i++) {
        const selected: string = selectedOptionList[i]
        if (typeof selected === 'string' && selected.trim() !== '') {
          parts.push(selected.trim())
        }
      }
      return parts.join(', ')
    }
    return ''
  }

  private isAskUserAnswerSkipped(value: Object | undefined, answer: string): boolean {
    if (value === undefined || value === null) {
      return answer === ''
    }
    if (typeof value === 'string') {
      return answer === ''
    }
    const record = value as Record<string, Object>
    const skipped = record.skipped
    return typeof skipped === 'boolean' ? skipped : answer === ''
  }

  private buildAskUserAnswerViews(part: MessagePart): AskUserTimelineAnswer[] {
    const questions = this.parseAskUserQuestions(part.toolArguments)
    const items: AskUserTimelineAnswer[] = []
    let answersRecord: Record<string, Object> | null = null
    try {
      const parsed = JSON.parse(part.toolResult.trim()) as Record<string, Object>
      const answers = parsed.answers
      if (answers !== undefined && answers !== null) {
        answersRecord = answers as Record<string, Object>
      }
    } catch (_e) {
    }

    if (questions.length > 0) {
      for (let i = 0; i < questions.length; i++) {
        const q = questions[i]
        const value = answersRecord !== null ? answersRecord[q.id] : undefined
        const answer = this.readAskUserAnswerValue(value)
        items.push({
          id: q.id,
          question: q.question,
          answer: answer,
          skipped: this.isAskUserAnswerSkipped(value, answer)
        })
      }
      return items
    }

    if (answersRecord !== null) {
      const keys = Object.keys(answersRecord)
      for (let i = 0; i < keys.length; i++) {
        const key = keys[i]
        const value = answersRecord[key]
        const answer = this.readAskUserAnswerValue(value)
        items.push({
          id: key,
          question: key,
          answer: answer,
          skipped: this.isAskUserAnswerSkipped(value, answer)
        })
      }
    }
    return items
  }

  private hasAskUserStepContent(part: MessagePart): boolean {
    return this.parseAskUserQuestions(part.toolArguments).length > 0 || this.buildAskUserAnswerViews(part).length > 0
  }

  private isAskUserStepAnswered(part: MessagePart): boolean {
    return part.toolStatus === ToolPartStatus.ANSWERED ||
      (part.toolStatus === ToolPartStatus.SUCCEEDED && part.toolResult.trim() !== '')
  }

  private buildAskUserStepStatusText(part: MessagePart): string {
    if (!this.isAskUserStepAnswered(part)) {
      return '待回答'
    }
    const items = this.buildAskUserAnswerViews(part)
    let answered = 0
    let skipped = 0
    for (let i = 0; i < items.length; i++) {
      if (items[i].answer !== '') {
        answered++
      } else {
        skipped++
      }
    }
    if (answered === 0) {
      return '已跳过'
    }
    if (skipped > 0) {
      return `已回答 ${answered}`
    }
    return '已回答'
  }

  private countSuccessfulSearchToolSteps(): number {
    let count = 0
    for (let i = 0; i < this.message.parts.length; i++) {
      const p = this.message.parts[i]
      if (p.kind === MessagePartKind.TOOL && isSearchWebFunctionName(p.toolName) && this.isSuccessfulToolStep(p)) {
        count += 1
      }
    }
    return count
  }

  private canUseAggregateSearchReferencesForToolStep(part: MessagePart): boolean {
    if (!this.isSuccessfulToolStep(part) || this.message.searchReferences.length === 0) {
      return false
    }
    // 这是老消息兜底:新消息应使用 toolSearchReferences 或 toolResult 精确切片。
    // 多个搜索 step 时聚合列表无法证明属于当前 step,不能拿来展示,否则失败/空结果会串到别的搜索结果。
    return this.countSuccessfulSearchToolSteps() === 1
  }

  private buildSearchReferencesFromToolResult(part: MessagePart): SearchReference[] {
    const raw = part.toolResult.trim()
    if (raw === '') {
      return []
    }
    try {
      const parsed = JSON.parse(raw) as ToolSearchResultPayload
      if (!Array.isArray(parsed.results)) {
        return []
      }
      const refs: SearchReference[] = []
      for (let i = 0; i < parsed.results.length; i++) {
        const item = parsed.results[i]
        const title = typeof item.title === 'string' ? item.title : ''
        const url = typeof item.url === 'string' ? item.url : ''
        const snippet = typeof item.snippet === 'string' ? item.snippet : ''
        if (url.trim() === '' && title.trim() === '' && snippet.trim() === '') {
          continue
        }
        refs.push(new SearchReference(`tool_ref_${part.toolCallId}_${i}`, title, url, snippet))
      }
      return refs
    } catch (_e) {
      return []
    }
  }

  private buildToolStatusLabel(part: MessagePart): string {
    if (part.toolStatus === ToolPartStatus.RUNNING) {
      return 'running'
    }
    if (part.toolStatus === ToolPartStatus.SUCCEEDED) {
      return 'completed'
    }
    if (part.toolStatus === ToolPartStatus.FAILED) {
      return 'failed'
    }
    if (part.toolStatus === ToolPartStatus.DENIED) {
      return 'denied'
    }
    return part.toolStatus
  }

  private readStringField(record: Record<string, Object>, key: string): string {
    const value = record[key]
    if (typeof value === 'string') {
      return value.trim()
    }
    return ''
  }

  private readStringArrayField(record: Record<string, Object>, key: string): string[] {
    const value = record[key]
    if (!Array.isArray(value)) {
      return []
    }
    const result: string[] = []
    const list = value as string[]
    for (let i = 0; i < list.length; i++) {
      const item = list[i]
      if (typeof item === 'string' && item.trim() !== '') {
        result.push(item.trim())
      }
    }
    return result
  }

  private buildHostedWebSearchDetailItems(part: MessagePart): HostedWebSearchDetailItem[] {
    const items: HostedWebSearchDetailItem[] = []
    items.push({ label: 'status', value: this.buildToolStatusLabel(part) })
    const raw = part.toolArguments.trim()
    if (raw === '' || raw === '{}') {
      return items
    }
    try {
      const parsed = JSON.parse(raw) as Record<string, Object>
      const action = this.readStringField(parsed, 'action')
      if (action !== '') {
        items.push({ label: 'action', value: action })
      }
      const queries = this.readStringArrayField(parsed, 'queries')
      if (queries.length > 0) {
        items.push({ label: 'queries', value: queries.join('\n') })
      } else {
        const query = this.readStringField(parsed, 'query')
        if (query !== '') {
          items.push({ label: 'query', value: query })
        }
      }
      const url = this.readStringField(parsed, 'url')
      if (url !== '') {
        items.push({ label: 'url', value: url })
      }
      return items
    } catch (_e) {
      items.push({ label: 'arguments', value: raw })
      return items
    }
  }

  private resolveToolStepSearchReferences(part: MessagePart): SearchReference[] {
    if (!isSearchWebFunctionName(part.toolName) || !this.isSuccessfulToolStep(part)) {
      return []
    }
    if (part.toolSearchReferences.length > 0) {
      return part.toolSearchReferences
    }
    const refsFromResult = this.buildSearchReferencesFromToolResult(part)
    if (refsFromResult.length > 0) {
      return refsFromResult
    }
    if (this.canUseAggregateSearchReferencesForToolStep(part)) {
      return this.message.searchReferences
    }
    return []
  }

  private firstRefUrl(part: MessagePart): string {
    if (part.toolSearchReferences.length > 0 && part.toolSearchReferences[0].url.trim() !== '') {
      return part.toolSearchReferences[0].url.trim()
    }
    return ''
  }

  // 尝试从 toolArguments 里取一个 url 字段(抓取类工具通常都是 {"url": "..."} 或 {"urls": [...]}  )
  private extractToolStepUrl(part: MessagePart): string {
    const raw = part.toolArguments.trim()
    if (raw === '' || raw === '{}') {
      return ''
    }
    try {
      const parsed = JSON.parse(raw) as Record<string, Object>
      const candidate = parsed.url ?? parsed.URL ?? parsed.link
      if (typeof candidate === 'string' && candidate.trim() !== '') {
        return candidate.trim()
      }
      const urls = parsed.urls
      if (Array.isArray(urls) && urls.length > 0 && typeof urls[0] === 'string') {
        return (urls[0] as string).trim()
      }
    } catch (_e) {
      return ''
    }
    return ''
  }

  private handleToolStepClick(part: MessagePart): void {
    // 图片生成: 展开/折叠查看生成结果
    if (isImageGenerationFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 数学游戏: 展开/折叠查看答题详情
    if (isMathQuizFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    if (isMathTeachFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 英语看图说话: 展开/折叠查看答题详情
    if (isEnglishQuizFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 数字华容道 (含 legacy huarongdao): 展开/折叠查看答题详情
    if (isNumberPuzzleFunctionName(part.toolName) || isHuarongdaoFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 学写字: 展开/折叠查看结果
    if (isHandwritingPracticeFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 连锁反应工厂: 展开/折叠查看结果
    if (isChainFactoryFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 开心打地鼠: 展开/折叠查看结果
    if (isWhackAMoleFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 泡泡龙: 展开/折叠查看 session 结果
    if (isBubbleShooterFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 机器人编程: 展开/折叠查看 session 结果
    if (isRobotCoderFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 分类小管家: 展开/折叠查看分类结果
    if (isCategorizationFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    if (isMazeFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    if (isPlayCartoonFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    if (isSudokuFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 看图识词: 展开/折叠查看答题结果
    if (isPictureVocabFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 听力题: 展开/折叠查看答题结果
    if (isListeningQuizFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 拼音题: 展开/折叠查看答题结果
    if (isPinyinQuizFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 连一连: 展开/折叠查看答题结果
    if (isMatchingPairsFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 记忆翻牌: 展开/折叠查看答题结果
    if (isMemoryMatchFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 贪吃蛇: 展开/折叠查看对局结果
    if (isSnakeGameFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 竖式计算: 展开/折叠查看答题结果
    if (isVerticalMathFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 汉字小课堂: 展开/折叠查看讲解
    if (isHanziCardFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 拼音小课堂: 展开/折叠查看讲解
    if (isPinyinCardFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 看图说话: 展开/折叠查看孩子说的话
    if (isPictureTalkFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 语文小练习: 展开/折叠查看答题结果
    if (isChineseQuizFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 中国地图小课堂: 展开/折叠回看讲解
    if (isMapCardFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 中国地图出题: 展开/折叠回看答题结果
    if (isMapQuizFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 中国地图拼图: 展开/折叠回看拼图结果
    if (isMapPuzzleFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    if (isRoomEnglishFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 小词城 3D 英语探索: 展开/折叠回看收集到的单词
    if (isCityEnglishFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 阳光农场 3D 英语探索: 展开/折叠回看点开的单词
    if (isFarmEnglishFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 3D 机场英语探索: 展开/折叠回看点开的单词
    if (isAirportEnglishFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 3D 工地英语探索: 展开/折叠回看点开的单词
    if (isConstructionSiteEnglishFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 3D 圣诞村英语探索: 展开/折叠回看点开的单词
    if (isChristmasEnglishFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 暖阳农场 3D 英语探索: 展开/折叠回看点开的单词
    if (isCozyFarmEnglishFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 认数字 Numberblocks: 展开/折叠回看这次看过的数字
    if (isNumberBlocksFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 音符小耳朵: 展开/折叠回看这一轮成绩
    if (isMusicEarFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 英语小剧场: 展开/折叠回看这一轮成绩
    if (isEnglishRoleplayFunctionName(part.toolName)) {
      this.toggleToolStep(part)
      return
    }
    // 抓取类: 直接打开 URL
    if (isScrapeWebFunctionName(part.toolName)) {
      const url = this.extractToolStepUrl(part) !== '' ? this.extractToolStepUrl(part) : this.firstRefUrl(part)
      if (url !== '') {
        this.onOpenLink(this.buildToolStepTitle(part), url)
      }
      return
    }
    // 其它工具: 参数里有 url 就直接打开
    const url = this.extractToolStepUrl(part)
    if (url !== '') {
      this.onOpenLink(this.buildToolStepTitle(part), url)
    }
  }

  @Builder
  OrderedPartsTimeline() {
    Column() {
      ForEach(this.getOrderedMessagePartBlocks(), (block: MessagePartBlock, index: number) => {
        if (block.kind === MessagePartBlockKind.THINKING) {
          this.PartsTimelineBlock(this.getRenderableThinkingSteps(block.parts))
        } else {
          this.PartsContentBlock(block, index)
        }
      }, (block: MessagePartBlock, index: number) => {
        // key 必须包含 block 内首尾 part 的稳定身份。OpenAI hosted 生图完成时会在正文前插入 IMAGE part,
        // 仅用 kind/index/length 会让新 IMAGE block 复用旧 TEXT block, live 态表现为正文被复制。
        return this.buildPartBlockKey(block, index)
      })
    }
    .width('100%')
  }

		  @Builder
		  PartsContentBlock(block: MessagePartBlock, blockIndex: number) {
		    Column() {
		      ForEach(block.parts, (part: MessagePart, index: number) => {
		        if (part.kind === MessagePartKind.TEXT) {
		          this.PartTextContent(part, blockIndex, index)
		        } else if (part.kind === MessagePartKind.IMAGE) {
		          this.PartImageContent(part, blockIndex, index)
		        }
		      }, (part: MessagePart, index: number) => {
		        return part.kind + '_' + blockIndex.toString() + '_' + index.toString()
		      })
	    }
	    .width('100%')
	    .margin({ bottom: 8 })
	  }

	  @Builder
	  PartImageContent(part: MessagePart, blockIndex: number, partIndex: number) {
	    if (this.getImagePartSource(part) !== '') {
	      AdaptiveImageThumbnail({
	        src: this.getImagePartSource(part),
	        previewId: this.getImagePartPreviewId(part, blockIndex * 1000 + partIndex),
	        maxWidth: this.compactImageContainerWidth,
	        maxHeight: this.compactImageMaxHeight,
	        radius: 8,
	        onContentLayoutChange: (): void => {
	          this.onContentLayoutChange()
	        },
	        onPreview: () => {
	          this.handleImagePartPreview(part)
	        }
	      })
	        .margin({ bottom: 6 })
	    }
	  }

	  // 注意: 必须接收整个 MessagePart 对象 (而非 part.text 字符串), 内部直接访问 part.text。
	  // MessagePart 是 @ObservedV2 + @Trace text, 只有在 Builder 内访问 part.text 才能让
	  // Markdown 的 text 属性建立响应式依赖, 流式增量 (pushPartText 中 last.text += delta) 才会实时刷新。
	  // 若把 part.text 在父 Builder 内提取成 string 再传入, 依赖会在参数边界处断链, 表现为正文不实时渲染。
	  @Builder
	  PartTextContent(part: MessagePart, blockIndex: number, partIndex: number) {
	    Column() {
	      if (part.text.trim() !== '') {
	        if (this.shouldUseStreamRendererV2()) {
	          this.PartTextContentV2(part, blockIndex, partIndex)
	        } else if (this.message.isGenerating && this.hasStreamingCodeFence(part.text)) {
	          ForEach(this.splitStreamingContentToSegments(part.text),
	            (segment: ContentSegment, index: number) => {
	              if (segment.type === ContentSegmentType.CODE) {
	                this.StreamingCodeBlock(segment)
	              } else {
	                Markdown({
	                  controller: this.getPartMarkdownController(blockIndex, partIndex, index, segment.renderContent),
	                  text: segment.renderContent
	                })
	                  .width('100%')
	                  .backgroundColor(Color.Transparent)
	              }
	            },
	            (segment: ContentSegment, index: number) => {
	              return 'stream_part_segment_' + blockIndex.toString() + '_' + partIndex.toString() + '_' +
	                segment.type + '_' + index.toString() + '_' + segment.renderContent.length.toString()
	            }
	          )
	        } else if (!this.message.isGenerating && this.hasPreviewableCodeBlocks(part.text)) {
	          ForEach(this.splitContentToSegments(part.text),
	            (segment: ContentSegment, index: number) => {
	              if (segment.type === ContentSegmentType.HTML) {
	                HtmlPreviewCard({
	                  htmlCode: segment.renderContent,
	                  onCopyCode: (code: string) => {
	                    this.copyToClipboard(code)
	                    showToast(this.getUIContext(), $r('app.string.copy_success'))
	                  }
	                })
	              } else if (segment.type === ContentSegmentType.MERMAID) {
	                MermaidPreviewCard({
	                  mermaidCode: segment.renderContent,
	                  onCopyCode: (code: string) => {
	                    this.copyToClipboard(code)
	                    showToast(this.getUIContext(), $r('app.string.copy_success'))
	                  }
	                })
	              } else {
	                Markdown({
	                  controller: this.getPartMarkdownController(blockIndex, partIndex, index, segment.renderContent),
	                  text: segment.renderContent
	                })
	                  .width('100%')
	                  .backgroundColor(Color.Transparent)
	              }
	            },
	            (segment: ContentSegment, index: number) => {
	              return 'part_segment_' + blockIndex.toString() + '_' + partIndex.toString() + '_' +
	                segment.type + '_' + index.toString()
	            }
	          )
	        } else {
	          Markdown({
	            controller: this.getPartMarkdownController(blockIndex, partIndex, -1, this.getMarkdownRenderText(part.text)),
	            text: this.getMarkdownRenderText(part.text)
	          })
	            .width('100%')
	            .backgroundColor(Color.Transparent)
	            .transition(TransitionEffect.OPACITY.animation({ duration: 200 }))
	        }
	      }
	    }
	    .width('100%')
	  }

  // ===== V2 流式渲染 =====
  // PartTextContentV2 由 PartTextContent 在普通正文生成中分派进来.
  // 注意: 父 Builder 已访问 part.text 建立 @Trace 依赖, 这里再访问一次以确保子 Builder 与之绑定不掉链.
  @Builder
  PartTextContentV2(part: MessagePart, blockIndex: number, partIndex: number) {
    Column() {
      // 触发 part.text @Trace 订阅
      if (part.text.length > 0) {
        // 单一 Markdown 渲染: 依赖 lv-markdown-in 的增量渲染能力
        Markdown({
          controller: this.getPartMarkdownController(blockIndex, partIndex, -1, part.text),
          text: part.text
        })
          .width('100%')
          .backgroundColor(Color.Transparent)
      }
    }
    .width('100%')
  }

  @Builder
  StreamingCodeBlock(segment: ContentSegment) {
    Column() {
      Row() {
        Text(this.getStreamingCodeBlockTitle(segment.language))
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.isDarkMode ? '#D7C4A9' : '#8F5E45')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        Row() {
          SymbolGlyph($r('sys.symbol.checkmark_square_on_square'))
            .fontSize(14)
            .fontColor([$r('app.color.text_tertiary')])
        }
        .width(28)
        .height(28)
        .borderRadius(14)
        .justifyContent(FlexAlign.Center)
        .opacity(segment.renderContent.length > 0 ? 1 : 0.45)
        .enabled(segment.renderContent.length > 0)
        .onClick(() => {
          this.copyToClipboard(segment.renderContent)
        })
      }
      .width('100%')
      .height(34)
      .padding({ left: 12, right: 8 })
      .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '1C' : '12'))

      Text(segment.renderContent.length > 0 ? segment.renderContent : ' ')
        .fontSize(Math.max(11, this.chatFontSize - 3))
        .fontFamily('monospace')
        .fontColor(this.isDarkMode ? '#E0E0E0' : '#333333')
        .lineHeight(Math.round(Math.max(11, this.chatFontSize - 3) * 1.5))
        .width('100%')
        .padding({ left: 12, right: 12, top: 10, bottom: 12 })
    }
    .width('100%')
    .backgroundColor($r('app.color.code_background'))
    .borderRadius(10)
    .border({ width: 0.5, color: $r('app.color.markdown_table_border') })
    .clip(true)
    .margin({ top: 4, bottom: 8 })
  }

	  // 交错 thinking 的时间线视图: 左侧竖线 + 依次渲染 reasoning / tool 步骤。
	  // 为了最小改动,这里不复用 ChainOfThought 组件,直接在 MessageBubble 里内联 Row/Column。
	  @Builder
	  PartsTimeline() {
	    this.PartsTimelineBlock(this.getThinkingSteps())
	  }

	  @Builder
	  PartsTimelineBlock(steps: MessagePart[]) {
	    Column() {
	      Stack({ alignContent: Alignment.TopStart }) {
	        // 整条贯穿竖线: 由图标内圆 (20×20) 遮挡, 视觉上形成 "线串珠" 时间线。
	        // left=11.5 = (图标列 24 - 线宽 1) / 2, 与图标圆心对齐。
	        // top/bottom=6 让首尾两端不被竖线穿出, 收口更干净。
	        Column()
	          .width(1)
	          .layoutWeight(1)
	          .margin({ left: 11.5, top: 6, bottom: 6 })
	          .backgroundColor(this.getTimelineRailColor())

	        Column() {
	          ForEach(steps, (step: MessagePart, index: number) => {
	            this.TimelineStepRow(step)
	          }, (step: MessagePart, index: number) => {
	            return step.kind === MessagePartKind.TOOL
	              ? `tool_${step.toolCallId}_${index}`
              : `reasoning_${step.reasoningCreatedAt}_${index}`
          })
        }
        .width('100%')
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 10, right: 10, top: 6, bottom: 6 })
    .backgroundColor(this.getTimelineBackgroundColor())
    .borderRadius(12)
    .border({ width: 0.5, color: this.getTimelineRailColor() })
    .margin({ bottom: 8 })
  }

  // 单条 timeline step 行: 左图标 + 右内容
  // 紧凑设计: 行间不再画 4vp 短连接线, 而是由 PartsTimelineBlock 的整条贯穿竖线统一串联,
  // 行 padding 给到 3+3, 图标内圆 20×20 比线宽多出的部分作为遮罩, 形成 "线串珠" 视觉。
  @Builder
  TimelineStepRow(step: MessagePart) {
    Row({ space: 10 }) {
      Stack() {
        Column()
          .width(20)
          .height(20)
          .borderRadius(10)
          .backgroundColor(this.getTimelineBackgroundColor())
        if (step.kind === MessagePartKind.REASONING) {
          SymbolGlyph($r('sys.symbol.AI_deep_thinking'))
            .fontSize(13)
            .fontColor([$r('app.color.text_secondary')])
        } else if (this.isSearchToolStepInProgress(step)) {
          this.SearchToolStepPulseIcon()
        } else {
          SymbolGlyph(resolveToolSymbol(step.toolName))
            .fontSize(13)
            .fontColor([$r('app.color.text_secondary')])
        }
      }
      .width(24)
      .height(24)

      Column() {
        if (step.kind === MessagePartKind.REASONING) {
          this.ReasoningStepContent(step)
        } else {
          this.ToolStepContent(step)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ top: 3, bottom: 3 })
    .alignItems(VerticalAlign.Center)
  }

  // reasoning step 内容: 标题行(可点击 toggle) + 正文 (展开时用 Markdown 渲染)
  @Builder
  ReasoningStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        Text(this.buildReasoningStepLabel(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        SymbolGlyph($r('sys.symbol.chevron_down'))
          .fontSize(12)
          .fontColor([$r('app.color.text_secondary')])
          .rotate({ angle: this.isReasoningStepExpanded(step) ? 0 : -90 })
      }
      .width('100%')
      .onClick(() => {
        this.toggleReasoningStep(step)
      })

      if (this.isReasoningStepExpanded(step) && step.text.length > 0) {
        Column() {
          Markdown({
            controller: this.reasoningMarkdownController,
            text: this.getMarkdownRenderText(step.text)
          })
            .constraintSize({ maxWidth: '100%' })
            .backgroundColor(Color.Transparent)
        }
        .width('100%')
        .margin({ top: 6 })
        .transition(TransitionEffect.OPACITY.animation({ duration: 200 }))
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  SearchToolStepPulseIcon() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width(18)
        .height(18)
        .borderRadius(9)
        .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '38' : '29'))
        .opacity(this.searchStepPulseOpacity)
        .scale({
          x: this.searchStepPulseScale,
          y: this.searchStepPulseScale,
          centerX: '50%',
          centerY: '50%'
        })

      SymbolGlyph($r('sys.symbol.international_insurance'))
        .fontSize(12)
        .fontColor([this.themePrimary])
    }
    .width(20)
    .height(20)
  }

  @Builder
  ToolStepStatusIndicator(step: MessagePart) {
    if (step.toolStatus === ToolPartStatus.SUCCEEDED) {
      SymbolGlyph($r('sys.symbol.checkmark_circle'))
        .fontSize(13)
        .fontColor([$r('app.color.status_success')])
    } else if (step.toolStatus === ToolPartStatus.FAILED || step.toolStatus === ToolPartStatus.DENIED) {
      SymbolGlyph($r('sys.symbol.xmark_circle'))
        .fontSize(13)
        .fontColor([$r('app.color.status_error')])
    } else if (step.toolStatus === ToolPartStatus.PENDING) {
      Text('待确认')
        .fontSize(10)
        .fontColor(Color.White)
        .backgroundColor(this.themePrimary)
        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
        .borderRadius(6)
    } else if (step.toolStatus === ToolPartStatus.RUNNING) {
      Column()
        .width(8)
        .height(8)
        .borderRadius(4)
        .backgroundColor(this.themePrimary)
    }
  }

  @Builder
  HostedWebSearchRequestDetails(step: MessagePart) {
    Column({ space: 6 }) {
      ForEach(this.buildHostedWebSearchDetailItems(step), (item: HostedWebSearchDetailItem, index: number) => {
        Row({ space: 8 }) {
          Text(item.label)
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
            .width(54)
          Text(item.value)
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
            .layoutWeight(1)
            .maxLines(item.label === 'queries' ? 5 : 2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
      }, (item: HostedWebSearchDetailItem, index: number) => `${item.label}_${index}_${item.value.length}`)
    }
    .width('100%')
    .padding(10)
    .borderRadius(10)
    .backgroundColor(withColorAlpha(this.themePrimary, this.isDarkMode ? '14' : '0D'))
  }

  // tool step 内容: 状态徽标在左, 标题中间(允许换行), 右侧 chevron 暗示可点
  @Builder
  ToolStepContent(step: MessagePart) {
    if (isAskUserFunctionName(step.toolName)) {
      this.AskUserStepContent(step)
    } else if (isMathQuizFunctionName(step.toolName)) {
      this.MathQuizStepContent(step)
    } else if (isMathTeachFunctionName(step.toolName)) {
      this.MathTeachStepContent(step)
    } else if (isEnglishQuizFunctionName(step.toolName)) {
      this.EnglishQuizStepContent(step)
    } else if (isNumberPuzzleFunctionName(step.toolName) || isHuarongdaoFunctionName(step.toolName)) {
      this.NumberPuzzleStepContent(step)
    } else if (isHandwritingPracticeFunctionName(step.toolName)) {
      this.HandwritingStepContent(step)
    } else if (isCategorizationFunctionName(step.toolName)) {
      this.CategorizationStepContent(step)
    } else if (isMazeFunctionName(step.toolName)) {
      this.MazeStepContent(step)
    } else if (isChainFactoryFunctionName(step.toolName)) {
      this.ChainFactoryStepContent(step)
    } else if (isWhackAMoleFunctionName(step.toolName)) {
      this.WhackAMoleStepContent(step)
    } else if (isBubbleShooterFunctionName(step.toolName)) {
      this.BubbleShooterStepContent(step)
    } else if (isRobotCoderFunctionName(step.toolName)) {
      this.RobotCoderStepContent(step)
    } else if (isPlayCartoonFunctionName(step.toolName)) {
      this.CartoonStepContent(step)
    } else if (isSudokuFunctionName(step.toolName)) {
      this.SudokuStepContent(step)
    } else if (isPictureVocabFunctionName(step.toolName)) {
      this.PictureVocabStepContent(step)
    } else if (isListeningQuizFunctionName(step.toolName)) {
      this.ListeningQuizStepContent(step)
    } else if (isPinyinQuizFunctionName(step.toolName)) {
      this.PinyinQuizStepContent(step)
    } else if (isMatchingPairsFunctionName(step.toolName)) {
      this.MatchingPairsStepContent(step)
    } else if (isMemoryMatchFunctionName(step.toolName)) {
      this.MemoryMatchStepContent(step)
    } else if (isSnakeGameFunctionName(step.toolName)) {
      this.SnakeGameStepContent(step)
    } else if (isVerticalMathFunctionName(step.toolName)) {
      this.VerticalMathStepContent(step)
    } else if (isHanziCardFunctionName(step.toolName)) {
      this.HanziCardStepContent(step)
    } else if (isPinyinCardFunctionName(step.toolName)) {
      this.PinyinCardStepContent(step)
    } else if (isPictureTalkFunctionName(step.toolName)) {
      this.PictureTalkStepContent(step)
    } else if (isChineseQuizFunctionName(step.toolName)) {
      this.ChineseQuizStepContent(step)
    } else if (isMapCardFunctionName(step.toolName)) {
      this.MapCardStepContent(step)
    } else if (isMapQuizFunctionName(step.toolName)) {
      this.MapQuizStepContent(step)
    } else if (isMapPuzzleFunctionName(step.toolName)) {
      this.MapPuzzleStepContent(step)
    } else if (isRoomEnglishFunctionName(step.toolName)) {
      this.RoomEnglishStepContent(step)
    } else if (isCityEnglishFunctionName(step.toolName)) {
      this.CityEnglishStepContent(step)
    } else if (isFarmEnglishFunctionName(step.toolName)) {
      this.FarmEnglishStepContent(step)
    } else if (isAirportEnglishFunctionName(step.toolName)) {
      this.AirportEnglishStepContent(step)
    } else if (isConstructionSiteEnglishFunctionName(step.toolName)) {
      this.ConstructionSiteEnglishStepContent(step)
    } else if (isChristmasEnglishFunctionName(step.toolName)) {
      this.ChristmasEnglishStepContent(step)
    } else if (isCozyFarmEnglishFunctionName(step.toolName)) {
      this.CozyFarmEnglishStepContent(step)
    } else if (isNumberBlocksFunctionName(step.toolName)) {
      this.NumberBlocksStepContent(step)
    } else if (isMusicEarFunctionName(step.toolName)) {
      this.MusicEarStepContent(step)
    } else if (isEnglishRoleplayFunctionName(step.toolName)) {
      this.RoleplayStepContent(step)
    } else if (isImageGenerationFunctionName(step.toolName) && this.isToolStepClickable(step)) {
      // 图片生成: 折叠/展开, 在下方直接展示生成结果缩略图
      Column() {
        Row({ space: 6 }) {
          this.ToolStepStatusIndicator(step)

          Text(this.buildToolStepTitle(step))
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .layoutWeight(1)

          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
        .width('100%')
        .onClick(() => {
          this.toggleToolStep(step)
        })

        if (this.isToolStepExpanded(step) && step.toolResult !== '') {
          ImageGenerationToolResult({
            toolResult: step.toolResult,
            onImageClick: (images: Array<string>, index: number): void => {
              this.onImageClick(images, index, [])
            }
          })
            .width('100%')
            .margin({ top: 8 })
            .transition(TransitionEffect.OPACITY.animation({ duration: 200 }))
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    } else if (isMusicGenerationFunctionName(step.toolName) && this.isToolStepClickable(step)) {
      // 音乐生成: 折叠/展开, 在下方直接展示音频播放器
      Column() {
        Row({ space: 6 }) {
          this.ToolStepStatusIndicator(step)

          Text(this.buildToolStepTitle(step))
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .layoutWeight(1)

          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
        .width('100%')
        .onClick(() => {
          this.toggleToolStep(step)
        })

        if (this.isToolStepExpanded(step) && step.toolResult !== '') {
          MusicGenerationToolResult({
            toolResult: step.toolResult
          })
            .width('100%')
            .margin({ top: 8 })
            .transition(TransitionEffect.OPACITY.animation({ duration: 200 }))
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    } else if (isSearchWebFunctionName(step.toolName) && this.isToolStepClickable(step)) {
      // 搜索类: 深度思考同款折叠/展开, 在下方直接展示搜索结果
      Column() {
        Row({ space: 6 }) {
          if (!this.isSearchToolStepInProgress(step)) {
            this.ToolStepStatusIndicator(step)
          }

          Text(this.buildToolStepTitle(step))
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .layoutWeight(1)

          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
        .width('100%')
        .onClick(() => {
          this.toggleToolStep(step)
        })

        if (this.isToolStepExpanded(step)) {
          Column({ space: 6 }) {
            if (this.isHostedOpenAIWebSearchStep(step)) {
              this.HostedWebSearchRequestDetails(step)
            }
            ForEach(this.resolveToolStepSearchReferences(step), (ref: SearchReference, index: number) => {
              Column({ space: 4 }) {
                Row({ space: 6 }) {
                  Text(`${index + 1}`)
                    .fontSize(11)
                    .fontColor(Color.White)
                    .fontWeight(FontWeight.Medium)
                    .width(18)
                    .height(18)
                    .textAlign(TextAlign.Center)
                    .borderRadius(9)
                    .backgroundColor(this.themePrimary)
                  Text(ref.title)
                    .fontSize(13)
                    .fontColor($r('app.color.text_primary'))
                    .fontWeight(FontWeight.Medium)
                    .layoutWeight(1)
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .width('100%')

                if (ref.snippet !== '') {
                  Text(ref.snippet)
                    .fontSize(12)
                    .fontColor($r('app.color.text_secondary'))
                    .maxLines(3)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .margin({ left: 24 })
                }

                Text(ref.url)
                  .fontSize(11)
                  .fontColor($r('app.color.text_tertiary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .margin({ left: 24 })
              }
              .width('100%')
              .padding(10)
              .borderRadius(10)
              .backgroundColor($r('app.color.divider'))
              .onClick(() => {
                this.onOpenLink(ref.title, ref.url)
              })
            }, (ref: SearchReference, index: number) => `${ref.id}_${index}`)
          }
          .width('100%')
          .margin({ top: 8 })
          .transition(TransitionEffect.OPACITY.animation({ duration: 200 }))
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    } else {
      Row({ space: 6 }) {
        if (!this.isSearchToolStepInProgress(step)) {
          this.ToolStepStatusIndicator(step)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: -90 })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })
    }
  }

  @Builder
  AskUserStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (this.isAskUserStepAnswered(step)) {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        Text(this.buildAskUserStepStatusText(step))
          .fontSize(10)
          .fontColor(this.isAskUserStepAnswered(step) ? $r('app.color.status_success') : $r('app.color.text_secondary'))
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .borderRadius(6)
          .backgroundColor($r('app.color.surface'))

        if (this.hasAskUserStepContent(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.hasAskUserStepContent(step)) {
          this.toggleToolStep(step)
        }
      })

      if (this.hasAskUserStepContent(step) && this.isToolStepExpanded(step)) {
        Column({ space: 8 }) {
          ForEach(this.buildAskUserAnswerViews(step), (item: AskUserTimelineAnswer, index: number) => {
            this.AskUserAnswerDetailItem(item, index)
          }, (item: AskUserTimelineAnswer, index: number) => `${item.id}_${index}`)
        }
        .width('100%')
        .padding({ left: 4, right: 4, top: 8, bottom: 2 })
        .transition(TransitionEffect.OPACITY.animation({ duration: 200 }))
      }
    }
    .width('100%')
  }

  // math_quiz 工具步骤: 已完成的数学游戏, 在 timeline 中显示简化的答题结果, 可展开查看详情
  @Builder
  MathQuizStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      // 展开时显示完整的答题卡片
      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        MathQuizCard({
          toolCall: this.buildToolCallFromStep(step),
          isAnswered: true,
          answeredPayload: resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason),
          onAnswer: (_toolCallId: string, _answerJson: string): void => {}
        })
        .margin({ top: 8 })
      }
    }
    .width('100%')
  }

  // math_teach 工具步骤: 已完成的数学讲解板, 在 timeline 中显示简化结果, 可展开回看板面
  @Builder
  MathTeachStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      // 展开时回看讲解板（只读态：板以初始参数渲染、控制区隐藏、「已学会」药丸）
      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        MathTeachCard({
          toolCall: this.buildToolCallFromStep(step),
          isAnswered: true,
          answeredPayload: resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason),
          onAnswer: (_toolCallId: string, _answerJson: string): void => {}
        })
        .margin({ top: 8 })
      }
    }
    .width('100%')
  }

  // hanzi_card 工具步骤: 已完成的汉字小课堂, 在 timeline 中显示简化结果, 可展开回看讲解
  @Builder
  HanziCardStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        HanziCard({
          toolCall: this.buildToolCallFromStep(step),
          isAnswered: true,
          answeredPayload: resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason),
          onAnswer: (_toolCallId: string, _answerJson: string): void => {}
        })
        .margin({ top: 8 })
      }
    }
    .width('100%')
  }

  // pinyin_card 工具步骤: 已完成的拼音小课堂, 在 timeline 中显示简化结果, 可展开回看讲解
  @Builder
  PinyinCardStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        PinyinCard({
          toolCall: this.buildToolCallFromStep(step),
          isAnswered: true,
          answeredPayload: resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason),
          onAnswer: (_toolCallId: string, _answerJson: string): void => {}
        })
        .margin({ top: 8 })
      }
    }
    .width('100%')
  }

  // picture_talk 工具步骤: 已完成的看图说话, 在 timeline 中显示简化结果, 可展开回看
  @Builder
  PictureTalkStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        PictureTalkCard({
          toolCall: this.buildToolCallFromStep(step),
          isAnswered: true,
          answeredPayload: resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason),
          onAnswer: (_toolCallId: string, _answerJson: string): void => {}
        })
        .margin({ top: 8 })
      }
    }
    .width('100%')
  }

  // chinese_quiz 工具步骤: 已完成的语文小练习, 在 timeline 中显示简化结果, 可展开查看详情
  @Builder
  ChineseQuizStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        ChineseQuizCard({
          toolCall: this.buildToolCallFromStep(step),
          isAnswered: true,
          answeredPayload: resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason),
          onAnswer: (_toolCallId: string, _answerJson: string): void => {}
        })
        .margin({ top: 8 })
      }
    }
    .width('100%')
  }

  // room_english 工具步骤: 已完成的客餐厅 3D 探索, 在 timeline 中显示收集到的单词
  @Builder
  RoomEnglishStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        this.RoomEnglishStepSummary(step)
      }
    }
    .width('100%')
  }

  @Builder
  RoomEnglishStepSummary(step: MessagePart) {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(readRoomEnglishWords(resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason)), (word: string) => {
        Text(word)
          .fontSize(12)
          .fontColor(this.themePrimary)
          .backgroundColor(withColorAlpha(this.themePrimary, '14'))
          .borderRadius(10)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .margin({ right: 6, bottom: 6 })
      }, (word: string) => 'room_step_word_' + word)
    }
    .width('100%')
    .margin({ top: 8 })
  }

  // city_english 工具步骤: 已完成的小词城 3D 探索, 在 timeline 中显示点开的单词
  @Builder
  CityEnglishStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        this.CityEnglishStepSummary(step)
      }
    }
    .width('100%')
  }

  @Builder
  CityEnglishStepSummary(step: MessagePart) {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(readCityEnglishWords(resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason)), (word: string) => {
        Text(word)
          .fontSize(12)
          .fontColor(this.themePrimary)
          .backgroundColor(withColorAlpha(this.themePrimary, '14'))
          .borderRadius(10)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .margin({ right: 6, bottom: 6 })
      }, (word: string) => 'city_step_word_' + word)
    }
    .width('100%')
    .margin({ top: 8 })
  }

  // farm_english 工具步骤: 已完成的阳光农场 3D 探索, 在 timeline 中显示点开的单词
  @Builder
  FarmEnglishStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        this.FarmEnglishStepSummary(step)
      }
    }
    .width('100%')
  }

  @Builder
  FarmEnglishStepSummary(step: MessagePart) {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(readFarmEnglishWords(resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason)), (word: string) => {
        Text(word)
          .fontSize(12)
          .fontColor(this.themePrimary)
          .backgroundColor(withColorAlpha(this.themePrimary, '14'))
          .borderRadius(10)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .margin({ right: 6, bottom: 6 })
      }, (word: string) => 'farm_step_word_' + word)
    }
    .width('100%')
    .margin({ top: 8 })
  }


  // airport_english 工具步骤: 已完成的 3D 机场探索, 在 timeline 中显示点开的单词
  @Builder
  AirportEnglishStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        this.AirportEnglishStepSummary(step)
      }
    }
    .width('100%')
  }

  @Builder
  AirportEnglishStepSummary(step: MessagePart) {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(readAirportEnglishWords(resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason)), (word: string) => {
        Text(word)
          .fontSize(12)
          .fontColor(this.themePrimary)
          .backgroundColor(withColorAlpha(this.themePrimary, '14'))
          .borderRadius(10)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .margin({ right: 6, bottom: 6 })
      }, (word: string) => 'airport_step_word_' + word)
    }
    .width('100%')
    .margin({ top: 8 })
  }

  // construction_site_english 工具步骤: 已完成的 3D 工地探索, 在 timeline 中显示点开的单词
  @Builder
  ConstructionSiteEnglishStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        this.ConstructionSiteEnglishStepSummary(step)
      }
    }
    .width('100%')
  }

  @Builder
  ConstructionSiteEnglishStepSummary(step: MessagePart) {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(readConstructionSiteEnglishWords(resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason)), (word: string) => {
        Text(word)
          .fontSize(12)
          .fontColor(this.themePrimary)
          .backgroundColor(withColorAlpha(this.themePrimary, '14'))
          .borderRadius(10)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .margin({ right: 6, bottom: 6 })
      }, (word: string) => 'construction_site_step_word_' + word)
    }
    .width('100%')
    .margin({ top: 8 })
  }

  // christmas_english 工具步骤: 已完成的 3D 圣诞村探索, 在 timeline 中显示点开的单词
  @Builder
  ChristmasEnglishStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        this.ChristmasEnglishStepSummary(step)
      }
    }
    .width('100%')
  }

  @Builder
  ChristmasEnglishStepSummary(step: MessagePart) {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(readChristmasEnglishWords(resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason)), (word: string) => {
        Text(word)
          .fontSize(12)
          .fontColor(this.themePrimary)
          .backgroundColor(withColorAlpha(this.themePrimary, '14'))
          .borderRadius(10)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .margin({ right: 6, bottom: 6 })
      }, (word: string) => 'christmas_step_word_' + word)
    }
    .width('100%')
    .margin({ top: 8 })
  }

  // cozy_farm_english 工具步骤: 已完成的 3D 暖阳农场探索, 在 timeline 中显示点开的单词
  @Builder
  CozyFarmEnglishStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        this.CozyFarmEnglishStepSummary(step)
      }
    }
    .width('100%')
  }

  @Builder
  CozyFarmEnglishStepSummary(step: MessagePart) {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(readCozyFarmEnglishWords(resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason)), (word: string) => {
        Text(word)
          .fontSize(12)
          .fontColor(this.themePrimary)
          .backgroundColor(withColorAlpha(this.themePrimary, '14'))
          .borderRadius(10)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .margin({ right: 6, bottom: 6 })
      }, (word: string) => 'cozy_farm_step_word_' + word)
    }
    .width('100%')
    .margin({ top: 8 })
  }

  // number_blocks 工具步骤: 已完成的数字乐园, 在 timeline 中显示这次看过的数字
  @Builder
  NumberBlocksStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        this.NumberBlocksStepSummary(step)
      }
    }
    .width('100%')
  }

  private numberBlocksStepNumbers(step: MessagePart): number[] {
    return readNumberBlocksNumbers(resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason))
  }

  @Builder
  NumberBlocksStepSummary(step: MessagePart) {
    Column() {
      Text(`已认识 ${this.numberBlocksStepNumbers(step).length} / 20`)
        .fontSize(12)
        .fontColor($r('app.color.text_secondary'))
        .margin({ bottom: 6 })

      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.numberBlocksStepNumbers(step), (n: number) => {
          Text(String(n))
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themePrimary)
            .backgroundColor(withColorAlpha(this.themePrimary, '14'))
            .borderRadius(10)
            .width(26)
            .height(26)
            .textAlign(TextAlign.Center)
            .margin({ right: 6, bottom: 6 })
        }, (n: number) => 'number_blocks_step_num_' + n.toString())
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .margin({ top: 8 })
  }

  // music_ear 工具步骤: 已完成的音符小耳朵, 在 timeline 中显示这一轮成绩
  @Builder
  MusicEarStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        Text(this.musicEarResultText(step))
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .margin({ top: 8 })
      }
    }
    .width('100%')
  }

  private musicEarResultText(step: MessagePart): string {
    const payload = resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason)
    try {
      const parsed = JSON.parse(payload) as Record<string, Object>
      if ((parsed['completed'] as boolean) !== true) {
        return '这一轮没听完'
      }
      const first = (parsed['first_try_correct'] as number) ?? 0
      const total = (parsed['total'] as number) ?? 5
      const stars = (parsed['stars'] as number) ?? 0
      let starText = ''
      for (let i = 0; i < stars; i++) {
        starText += '⭐'
      }
      return `首答正确 ${first} / ${total} · ${starText}`
    } catch (_e) {
      return ''
    }
  }

  @Builder
  RoleplayStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        Text(this.roleplayResultText(step))
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .margin({ top: 8 })
      }
    }
    .width('100%')
  }

  private roleplayResultText(step: MessagePart): string {
    const payload = resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason)
    try {
      const parsed = JSON.parse(payload) as Record<string, Object>
      if ((parsed['completed'] as boolean) !== true) {
        return '小剧场提前结束，下次再来和 NPC 说英语吧'
      }
      const title = (parsed['scenario_title'] as string) ?? '英语小剧场'
      const first = (parsed['first_try_correct'] as number) ?? 0
      const total = (parsed['rounds_total'] as number) ?? 4
      const hints = (parsed['hints_used'] as number) ?? 0
      const stars = (parsed['stars'] as number) ?? 0
      let starText = ''
      for (let i = 0; i < stars; i++) {
        starText += '⭐'
      }
      return `${title} · 首答正确 ${first} / ${total} · 提示 ${hints} 次 · ${starText}`
    } catch (_e) {
      return ''
    }
  }

  // map_card 工具步骤: 已完成的中国地图小课堂, 在 timeline 中显示简化结果, 可展开回看讲解
  @Builder
  MapCardStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        MapCard({
          toolCall: this.buildToolCallFromStep(step),
          isAnswered: true,
          answeredPayload: resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason),
          onAnswer: (_toolCallId: string, _answerJson: string): void => {}
        })
        .margin({ top: 8 })
      }
    }
    .width('100%')
  }

  // map_puzzle 工具步骤: 已完成的中国地图拼图, 在 timeline 中显示成绩, 可展开回看棋盘
  @Builder
  MapPuzzleStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        MapPuzzleCard({
          toolCall: this.buildToolCallFromStep(step),
          isAnswered: true,
          answeredPayload: resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason),
          onAnswer: (_toolCallId: string, _answerJson: string): void => {}
        })
        .margin({ top: 8 })
      }
    }
    .width('100%')
  }

  // map_quiz 工具步骤: 已完成的中国地图出题, 在 timeline 中显示简化结果, 可展开回看答题详情
  @Builder
  MapQuizStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        MapQuizCard({
          toolCall: this.buildToolCallFromStep(step),
          isAnswered: true,
          answeredPayload: resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason),
          onAnswer: (_toolCallId: string, _answerJson: string): void => {}
        })
        .margin({ top: 8 })
      }
    }
    .width('100%')
  }

  // english_quiz 工具步骤: 已完成的英语看图说话, 在 timeline 中显示简化的答题结果, 可展开查看详情
  @Builder
  EnglishQuizStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      // 展开时显示完整的答题卡片
      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        EnglishQuizCard({
          toolCall: this.buildToolCallFromStep(step),
          isAnswered: true,
          answeredPayload: resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason),
          onAnswer: (_toolCallId: string, _answerJson: string): void => {}
        })
        .margin({ top: 8 })
      }
    }
    .width('100%')
  }

  // number_puzzle (含 legacy huarongdao) 工具步骤: 已完成的数字华容道, 在 timeline 中显示简化的答题结果, 可展开查看详情
  @Builder
  NumberPuzzleStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      // 展开时显示完整的答题卡片
      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        NumberPuzzleCard({
          toolCall: this.buildToolCallFromStep(step),
          isAnswered: true,
          answeredPayload: resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason),
          onAnswer: (_toolCallId: string, _answerJson: string): void => {}
        })
        .margin({ top: 8 })
      }
    }
    .width('100%')
  }

  // handwriting_practice 工具步骤: 已完成的书写练习, 在 timeline 中显示简化结果, 可展开查看详情
  @Builder
  HandwritingStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        HandwritingCard({
          toolCall: this.buildToolCallFromStep(step),
          isAnswered: true,
          answeredPayload: resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason),
          onAnswer: (_toolCallId: string, _answerJson: string): void => {}
        })
        .margin({ top: 8 })
      }
    }
    .width('100%')
  }

  // categorization 工具步骤: 已完成的分类小管家, 在 timeline 中显示简化结果, 可展开查看详情
  @Builder
  CategorizationStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        CategorizationCard({
          toolCall: this.buildToolCallFromStep(step),
          isAnswered: true,
          answeredPayload: resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason),
          largeSize: false,
          onAnswer: (_toolCallId: string, _answerJson: string): void => {}
        })
        .margin({ top: 8 })
      }
    }
    .width('100%')
  }

  // chain_factory 工具步骤: 已完成的工厂局, 在 timeline 中显示一句话结果, 可展开查看详情
  @Builder
  ChainFactoryStepContent(step: MessagePart) {
    Column({ space: 6 }) {
      Text('连锁反应工厂')
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
      Text(this.describeChainFactoryResult(step))
        .fontSize(12)
        .fontColor($r('app.color.text_secondary'))
        .lineHeight(18)
    }
    .width('100%')
    .padding(10)
    .backgroundColor($r('app.color.surface'))
    .borderRadius(10)
    .alignItems(HorizontalAlign.Start)
  }

  /** 把回执翻译成一句人话，给时间线步骤详情用 */
  private describeChainFactoryResult(step: MessagePart): string {
    try {
      const raw: string = step.toolResult !== undefined ? step.toolResult : ''
      if (raw.trim() === '') {
        return '这一局没有留下结果。'
      }
      const parsed: Record<string, Object> = JSON.parse(raw) as Record<string, Object>
      const completed: boolean = parsed['completed'] === true
      const star: number = (parsed['star'] as number) ?? 0
      const fails: number = (parsed['fails'] as number) ?? 0
      const gaps: number = (parsed['gaps_total'] as number) ?? 0
      if (!completed) {
        return '这一局没跑完，' + gaps.toString() + ' 个缺口还没补对。'
      }
      if (fails === 0) {
        return '一次就对了，' + star.toString() + ' 颗星。'
      }
      return '撞了 ' + fails.toString() + ' 次门，最后跑通了，' + star.toString() + ' 颗星。'
    } catch (_e) {
      return '这一局的结果没能读出来。'
    }
  }

  // whack_a_mole 工具步骤: 已完成的一局打地鼠, 在 timeline 中显示一句话结果, 可展开回看详情
  @Builder
  WhackAMoleStepContent(step: MessagePart) {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }
        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)
        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      Text(this.describeWhackAMoleResult(step))
        .fontSize(12)
        .fontColor($r('app.color.text_secondary'))
        .lineHeight(18)
      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        WhackAMoleCard({
          toolCall: this.buildToolCallFromStep(step),
          isAnswered: true,
          answeredPayload: resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason),
          onAnswer: (_toolCallId: string, _answerJson: string): void => {}
        })
          .margin({ top: 4 })
      }
    }
    .width('100%')
  }

  /** 把回执翻译成一句人话，给时间线步骤详情用 */
  private describeWhackAMoleResult(step: MessagePart): string {
    try {
      const raw: string = step.toolResult !== undefined ? step.toolResult : ''
      if (raw.trim() === '') {
        return '这一局没有留下结果。'
      }
      const parsed: Record<string, Object> = JSON.parse(raw) as Record<string, Object>
      const completed: boolean = parsed['completed'] === true
      const score: number = (parsed['score'] as number) ?? 0
      const hits: number = (parsed['hits'] as number) ?? 0
      const stars: number = (parsed['stars'] as number) ?? 0
      const rounds: number = (parsed['rounds'] as number) ?? 1
      if (!completed) {
        return '这一局没打完。'
      }
      if (rounds > 1) {
        return '玩了 ' + rounds.toString() + ' 局，最好成绩 ' + score.toString() + ' 分，' + stars.toString() + ' 颗星。'
      }
      return '打了 ' + hits.toString() + ' 只地鼠，得了 ' + score.toString() + ' 分，' + stars.toString() + ' 颗星。'
    } catch (_e) {
      return '这一局的结果没能读出来。'
    }
  }

  // bubble_shooter 工具步骤: 已完成的 session, 在 timeline 中显示一句话结果, 可展开查看详情
  @Builder
  BubbleShooterStepContent(step: MessagePart) {
    Column({ space: 6 }) {
      Text('泡泡龙')
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
      Text(this.describeBubbleShooterResult(step))
        .fontSize(12)
        .fontColor($r('app.color.text_secondary'))
        .lineHeight(18)
    }
    .width('100%')
    .padding(10)
    .backgroundColor($r('app.color.surface'))
    .borderRadius(10)
    .alignItems(HorizontalAlign.Start)
  }

  /** 把泡泡龙 session 回执翻译成一句人话 */
  private describeBubbleShooterResult(step: MessagePart): string {
    try {
      const raw: string = step.toolResult !== undefined ? step.toolResult : ''
      if (raw.trim() === '') {
        return '这次没有留下结果。'
      }
      const parsed: Record<string, Object> = JSON.parse(raw) as Record<string, Object>
      const completed: boolean = parsed['completed'] === true
      const star: number = (parsed['star'] as number) ?? 0
      const roundsWon: number = (parsed['rounds_won'] as number) ?? 0
      const roundsPlayed: number = (parsed['rounds_played'] as number) ?? 0
      if (!completed) {
        return '这次玩了 ' + roundsPlayed.toString() + ' 局，还没通关。下次再来！'
      }
      const nextDifficulty: number = (parsed['next_difficulty'] as number) ?? 0
      const stickerUnlocked: boolean = parsed['sticker_unlocked'] === true
      const sticker: string = (parsed['sticker'] as string) ?? ''
      const stickerText: string = stickerUnlocked && sticker !== '' ? '解锁新贴纸：' + sticker + '。' : ''
      if (nextDifficulty > 0) {
        return '通过 ' + roundsWon.toString() + ' 关（共玩 ' + roundsPlayed.toString() + ' 局），获得 ' +
          star.toString() + ' 颗星；下一次从难度 ' + nextDifficulty.toString() + ' 开始。' + stickerText
      }
      return '通过 ' + roundsWon.toString() + ' 关（共玩 ' + roundsPlayed.toString() + ' 局），获得 ' +
        star.toString() + ' 颗星。' + stickerText
    } catch (_e) {
      return '这次的泡泡龙结果没能读出来。'
    }
  }

  @Builder
  RobotCoderStepContent(step: MessagePart) {
    Column({ space: 6 }) {
      Text('机器人编程')
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
      Text(this.describeRobotCoderResult(step))
        .fontSize(12)
        .fontColor($r('app.color.text_secondary'))
        .lineHeight(18)
    }
    .width('100%')
    .padding(10)
    .backgroundColor($r('app.color.surface'))
    .borderRadius(10)
    .alignItems(HorizontalAlign.Start)
  }

  /** 把机器人编程 session 回执翻译成一句人话 */
  private describeRobotCoderResult(step: MessagePart): string {
    try {
      const raw: string = resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason)
      if (raw.trim() === '') {
        return '这次没有留下结果。'
      }
      const parsed: Record<string, Object> = JSON.parse(raw) as Record<string, Object>
      const completed: boolean = parsed['completed'] === true
      const levelsCleared: number = (parsed['levels_cleared'] as number) ?? 0
      const levelsPlayed: number = (parsed['levels_played'] as number) ?? 0
      const starsTotal: number = (parsed['stars_total'] as number) ?? 0
      if (!completed) {
        return '这次玩了 ' + levelsPlayed.toString() + ' 关，还没通关。下次再来！'
      }
      const difficulty: number = (parsed['difficulty'] as number) ?? 1
      const suggestNext: number = (parsed['suggest_next_difficulty'] as number) ?? difficulty
      let text: string = '通过 ' + levelsCleared.toString() + ' 关（共玩 ' +
        levelsPlayed.toString() + ' 关），获得 ' + starsTotal.toString() + ' 颗星。'
      if (suggestNext > difficulty) {
        text += '下次可以试试难度 ' + suggestNext.toString() + '。'
      }
      return text
    } catch (_e) {
      return '这次的机器人编程结果没能读出来。'
    }
  }

  @Builder
  MazeStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        MazeCard({
          toolCall: this.buildToolCallFromStep(step),
          isAnswered: true,
          answeredPayload: resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason),
          largeSize: false,
          onAnswer: (_toolCallId: string, _answerJson: string): void => {}
        })
          .margin({ top: 8 })
      }
    }
    .width('100%')
  }

  // play_cartoon 工具步骤: 已看完/关掉的动画片, 展开显示一行观看摘要
  @Builder
  CartoonStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        CartoonCard({
          toolCall: this.buildToolCallFromStep(step),
          isAnswered: true,
          answeredPayload: resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason),
          onOpen: (_tc: ToolCall): void => {}
        })
          .margin({ top: 6 })
      }
    }
    .width('100%')
  }

  // sudoku 工具步骤: 已完成的数独, 在 timeline 中显示简化结果, 可展开查看详情
  @Builder
  SudokuStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        SudokuCard({
          toolCall: this.buildToolCallFromStep(step),
          isAnswered: true,
          answeredPayload: resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason),
          largeSize: false,
          onAnswer: (_toolCallId: string, _answerJson: string): void => {}
        })
          .margin({ top: 8 })
      }
    }
    .width('100%')
  }

  // picture_vocab 工具步骤: 已完成的看图识词, 在 timeline 中显示简化结果, 可展开查看详情
  @Builder
  PictureVocabStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        PictureVocabCard({
          toolCall: this.buildToolCallFromStep(step),
          isAnswered: true,
          answeredPayload: resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason),
          onAnswer: (_toolCallId: string, _answerJson: string): void => {}
        })
          .margin({ top: 8 })
      }
    }
    .width('100%')
  }

  // listening_quiz 工具步骤: 已完成的听力题, 在 timeline 中显示简化的答题结果, 可展开查看详情
  @Builder
  ListeningQuizStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        ListeningQuizCard({
          toolCall: this.buildToolCallFromStep(step),
          isAnswered: true,
          answeredPayload: resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason),
          onAnswer: (_toolCallId: string, _answerJson: string): void => {}
        })
          .margin({ top: 8 })
      }
    }
    .width('100%')
  }

  // pinyin_quiz 工具步骤: 已完成的拼音题, 在 timeline 中显示简化结果, 可展开查看详情
  @Builder
  PinyinQuizStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        PinyinQuizCard({
          toolCall: this.buildToolCallFromStep(step),
          isAnswered: true,
          answeredPayload: resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason),
          onAnswer: (_toolCallId: string, _answerJson: string): void => {}
        })
          .margin({ top: 8 })
      }
    }
    .width('100%')
  }

  // matching_pairs 工具步骤: 已完成的连一连, 在 timeline 中显示简化结果, 可展开查看详情
  @Builder
  MatchingPairsStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        MatchingPairsCard({
          toolCall: this.buildToolCallFromStep(step),
          isAnswered: true,
          answeredPayload: resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason),
          onAnswer: (_toolCallId: string, _answerJson: string): void => {}
        })
          .margin({ top: 8 })
      }
    }
    .width('100%')
  }

  // memory_match 工具步骤: 已完成的记忆翻牌, 在 timeline 中显示简化结果, 可展开查看详情
  @Builder
  MemoryMatchStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        MemoryMatchCard({
          toolCall: this.buildToolCallFromStep(step),
          isAnswered: true,
          answeredPayload: resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason),
          onAnswer: (_toolCallId: string, _answerJson: string): void => {}
        })
          .margin({ top: 8 })
      }
    }
    .width('100%')
  }

  // snake_game 工具步骤: 已完成的贪吃蛇对局, 在 timeline 中显示简化结果, 可展开查看详情
  @Builder
  SnakeGameStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        SnakeCard({
          toolCall: this.buildToolCallFromStep(step),
          isAnswered: true,
          answeredPayload: resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason),
          onAnswer: (_toolCallId: string, _answerJson: string): void => {}
        })
          .margin({ top: 8 })
      }
    }
    .width('100%')
  }

  // vertical_math 工具步骤: 已完成的竖式计算, 在 timeline 中显示简化结果, 可展开查看详情
  @Builder
  VerticalMathStepContent(step: MessagePart) {
    Column() {
      Row({ space: 6 }) {
        if (step.toolStatus === 'succeeded') {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_success')])
        } else if (step.toolStatus === 'failed' || step.toolStatus === 'denied') {
          SymbolGlyph($r('sys.symbol.xmark_circle'))
            .fontSize(13)
            .fontColor([$r('app.color.status_error')])
        } else {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.themePrimary)
        }

        Text(this.buildToolStepTitle(step))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)

        if (this.isToolStepClickable(step)) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([$r('app.color.text_tertiary')])
            .rotate({ angle: this.isToolStepExpanded(step) ? 0 : -90 })
            .animation({ duration: 200, curve: Curve.EaseOut })
        }
      }
      .width('100%')
      .onClick(() => {
        if (this.isToolStepClickable(step)) {
          this.handleToolStepClick(step)
        }
      })

      if (this.isToolStepExpanded(step) && step.toolResult !== '') {
        VerticalMathCard({
          toolCall: this.buildToolCallFromStep(step),
          isAnswered: true,
          answeredPayload: resolveStepAnswerPayload(step.toolResult, step.toolApprovalReason),
          largeSize: false,
          onAnswer: (_toolCallId: string, _answerJson: string): void => {}
        })
        .margin({ top: 8 })
      }
    }
    .width('100%')
  }

  private buildToolCallFromStep(step: MessagePart): ToolCall {
    const toolCall = new ToolCall()
    toolCall.id = step.toolCallId
    toolCall.functionName = step.toolName
    toolCall.displayName = step.toolDisplayName
    toolCall.arguments = step.toolArguments
    return toolCall
  }

  @Builder
  AskUserAnswerDetailItem(item: AskUserTimelineAnswer, index: number) {
    Column({ space: 6 }) {
      Text(item.question !== '' ? item.question : `问题 ${index + 1}`)
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .width('100%')

      Text(item.answer !== '' ? item.answer : (item.skipped ? '已跳过' : '等待回答'))
        .fontSize(12)
        .fontColor(item.answer !== '' ? $r('app.color.text_secondary') : $r('app.color.text_tertiary'))
        .lineHeight(18)
        .width('100%')
    }
    .width('100%')
    .padding({ left: 10, right: 10, top: 8, bottom: 8 })
    .borderRadius(8)
    .backgroundColor($r('app.color.surface'))
  }

  private async saveLatexPixelMap(): Promise<void> {
    if (this.latexPreviewPixelMap === null) {
      return
    }
    try {
      const packer = image.createImagePacker()
      let data: ArrayBuffer
      try {
        data = await packer.packToData(this.latexPreviewPixelMap, { format: 'image/png', quality: 100 })
      } finally {
        packer.release()
      }
      const context = this.getUIContext().getHostContext()!
      const tempPath = `${context.tempDir}/latex_${Date.now()}.png`
      const file = fileIo.openSync(tempPath, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY)
      fileIo.writeSync(file.fd, data)
      fileIo.closeSync(file)
      const config: photoAccessHelper.PhotoCreationConfig = {
        title: `LaTeX_${Date.now()}`,
        fileNameExtension: 'png',
        photoType: photoAccessHelper.PhotoType.IMAGE,
        subtype: photoAccessHelper.PhotoSubtype.DEFAULT
      }
      const phHelper = photoAccessHelper.getPhotoAccessHelper(context)
      const srcUri = fileUri.getUriFromPath(tempPath)
      const destUris = await phHelper.showAssetsCreationDialog([srcUri], [config])
      if (destUris.length > 0) {
        const src = fileIo.openSync(tempPath, fileIo.OpenMode.READ_ONLY)
        const dest = fileIo.openSync(destUris[0], fileIo.OpenMode.WRITE_ONLY)
        fileIo.copyFileSync(src.fd, dest.fd)
        fileIo.closeSync(src)
        fileIo.closeSync(dest)
        showToast(this.getUIContext(), pickLocalizedText('已保存', 'Saved'))
      }
      fileIo.unlinkSync(tempPath)
    } catch (error) {
      console.error('MessageBubble', `Failed to save LaTeX image: ${JSON.stringify(error)}`)
      showToast(this.getUIContext(), pickLocalizedText('保存失败', 'Save failed'))
    }
  }

  @Builder
  LatexPreviewSheetBuilder() {
    Column() {
      if (this.latexPreviewPixelMap !== null) {
        Stack() {
          Image(this.latexPreviewPixelMap)
            .objectFit(ImageFit.Contain)
            .width('100%')
            .height('100%')
        }
        .width('100%')
        .layoutWeight(1)
        .clip(true)
        .scale({ x: this.latexPreviewScale, y: this.latexPreviewScale })
        .translate({ x: this.latexPreviewOffsetX, y: this.latexPreviewOffsetY })
        .parallelGesture(
          PinchGesture({ fingers: 2 })
            .onActionUpdate((event: GestureEvent) => {
              this.latexPreviewScale = this.latexPreviewLastScale * event.scale
              if (this.latexPreviewScale < 0.5) {
                this.latexPreviewScale = 0.5
              }
              if (this.latexPreviewScale > 5) {
                this.latexPreviewScale = 5
              }
            })
            .onActionEnd(() => {
              this.latexPreviewLastScale = this.latexPreviewScale
            })
        )
        .gesture(
          PanGesture()
            .onActionUpdate((event: GestureEvent) => {
              this.latexPreviewOffsetX = this.latexPreviewLastOffsetX + event.offsetX
              this.latexPreviewOffsetY = this.latexPreviewLastOffsetY + event.offsetY
            })
            .onActionEnd(() => {
              this.latexPreviewLastOffsetX = this.latexPreviewOffsetX
              this.latexPreviewLastOffsetY = this.latexPreviewOffsetY
            })
        )

        Row({ space: 12 }) {
          Button(pickLocalizedText('保存图片', 'Save'))
            .height(36)
            .fontSize(13)
            .type(ButtonType.Capsule)
            .backgroundColor(this.themePrimary)
            .fontColor(Color.White)
            .onClick(() => {
              this.saveLatexPixelMap()
            })
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .padding({ top: 8, bottom: 8 })
      }
    }
    .width('100%')
    .height('100%')
    .padding(16)
    .backgroundColor(getAppUiState().themeBackground)
  }

  private buildToolStepTitle(part: MessagePart): string {
    if (this.isHostedOpenAIWebSearchStep(part)) {
      return 'OpenAI Web Search'
    }
    if (part.toolDisplayName.trim() !== '' && part.toolDisplayName !== part.toolName) {
      return part.toolDisplayName
    }
    // 复用 ToolTitleBuilder 的派发: 构造一个最小 ToolCall 对象传给 buildToolTitle
    const toolCall = new ToolCall(
      part.toolCallId,
      part.toolName,
      part.toolArguments,
      '',
      part.toolDisplayName,
      part.toolSourceType,
      part.toolSourceLabel,
      part.toolPermissionLevel
    )
    return buildToolTitle(toolCall)
  }

  /**
   * 将 Markdown 任务列表语法转换为只读字符
   * 避免 lv-markdown-in 渲染出可交互的 checkbox
   * - [ ] → - ☐ (空心方框)
   * - [x] 或 - [X] → - ☑ (勾选方框)
   */
  private convertTaskListToReadonly(content: string): string {
    if (content.length === 0) {
      return content
    }
    // 替换未完成任务: - [ ] 或 * [ ]
    let result = content.replace(/^(\s*[-*])\s*\[ \]/gm, '$1 ☐')
    // 替换已完成任务: - [x] 或 - [X] 或 * [x] 或 * [X]
    result = result.replace(/^(\s*[-*])\s*\[[xX]\]/gm, '$1 ☑')
    // 转换 LaTeX 分隔符: \[...\] -> $$...$$ , \(...\) -> $...$
    // 部分模型(如 OpenAI 系列)使用 \[...\] 和 \(...\) 格式，lv-markdown-in 只识别 $/$$ 格式
    result = this.normalizeLatexDelimiters(result)
    result = this.convertHeadingsWithLatex(result)
    return result
  }

  /**
   * lv-markdown-in 不渲染 Markdown 标题(##)内嵌的 LaTeX 公式，也不渲染加粗(**)内的 LaTeX。
   * 将含 LaTeX 的标题拆分：纯文本部分保留为标题，LaTeX 及后续内容移至下方独立段落渲染。
   */
  private convertHeadingsWithLatex(content: string): string {
    const codeBlocks: string[] = []
    let result = content.replace(/```[\s\S]*?```/g, (m: string): string => {
      codeBlocks.push(m)
      return `\u0000HCB${(codeBlocks.length - 1).toString()}\u0000`
    })

    result = result.replace(
      /^(#{1,6})\s+(.+)$/gm,
      (match: string, hashes: string, text: string): string => {
        if (!/\$.+?\$/.test(text)) {
          return match
        }
        const firstDollar = text.indexOf('$')
        const headingText = text.substring(0, firstDollar).trimEnd()
        const latexAndRest = text.substring(firstDollar)

        if (headingText.length > 0) {
          return `${hashes} ${headingText}\n\n${latexAndRest}`
        }
        return latexAndRest
      }
    )

    result = result.replace(/\u0000HCB(\d+)\u0000/g, (_m: string, idx: string): string => {
      return codeBlocks[parseInt(idx)]
    })
    return result
  }

  private normalizeLatexDelimiters(content: string): string {
    // 先保护代码块内容，避免误转换
    const codeBlocks: string[] = []
    let protected_ = content.replace(/```[\s\S]*?```|`[^`\n]+`/g, (match: string): string => {
      codeBlocks.push(match)
      return `\u0000CODE${(codeBlocks.length - 1).toString()}\u0000`
    })

    // 块级公式: \[...\] -> $$...$$
    protected_ = protected_.replace(/\\\[([\s\S]*?)\\\]/g, (_match: string, p1: string): string => {
      return `$$${p1}$$`
    })
    // 行内公式: \(...\) -> $...$
    protected_ = protected_.replace(/\\\(([\s\S]*?)\\\)/g, (_match: string, p1: string): string => {
      return `$${p1}$`
    })

    // 恢复代码块
    protected_ = protected_.replace(/\u0000CODE(\d+)\u0000/g, (_match: string, idx: string): string => {
      return codeBlocks[parseInt(idx)]
    })
    return protected_
  }

  private shouldHideToolCallCard(toolCall: ToolCall): boolean {
    return this.message.hasSearchReferences() && this.isWebSearchToolCall(toolCall)
  }

  private isWebSearchToolCall(toolCall: ToolCall): boolean {
    if (isSearchToolId(toolCall.toolId)) {
      return true
    }
    return this.isWebSearchFunctionName(toolCall.functionName)
  }

  private isWebSearchFunctionName(functionName: string): boolean {
    return isSearchToolFunctionName(functionName)
  }


  private getSearchingIndicatorText(): string {
    const engine = this.message.searchEngine.trim()
    if (this.message.searchQuery !== '') {
      if (engine !== '') {
        return `我将为你通过${engine}查询：${this.message.searchQuery}`
      }
      return `我将为你查询：${this.message.searchQuery}`
    }
    if (engine !== '') {
      return `正在通过${engine}查询...`
    }
    return '正在查询...'
  }

  private handleCopy() {
    try {
      const copyContent = this.message.content
      const pasteboardData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, copyContent)
      const systemPasteboard = pasteboard.getSystemPasteboard()
      systemPasteboard.setData(pasteboardData)
      showToast(this.getUIContext(), $r('app.string.copy_success'))
    } catch (error) {
      hilog.error(DOMAIN, TAG, `Copy message failed: ${JSON.stringify(error)}`)
    }
  }

  // 复制指定文本到剪贴板（用于代码块复制）
  private copyToClipboard(text: string) {
    try {
      const pasteboardData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text)
      const systemPasteboard = pasteboard.getSystemPasteboard()
      systemPasteboard.setData(pasteboardData)
      showToast(this.getUIContext(), $r('app.string.copy_success'))
    } catch (error) {
      hilog.error(DOMAIN, TAG, `Copy code failed: ${JSON.stringify(error)}`)
    }
  }
}
