import {
  AttachmentType,
  MessageAttachment,
  ModelInfo,
  ModelProvider,
  OutputMode,
  ToolConfig,
  ToolDefinition,
  ToolFunction,
  ToolParameterProperty,
  ToolParameters,
  ToolPermissionLevel,
  ToolSourceType
} from '../models/ChatModels'
import { ToolExecutor, RegisteredTool, getToolRegistry } from '../services/ToolRegistry'
import { getLocalVocabPromptHint, getLocalVocabBilingualPromptHint } from '../utils/LocalVocabCatalog'
import { getWebSearchService, SearchResult, WebSearchResult } from '../services/WebSearchService'
import {
  ASK_USER_TOOL_ID,
  GET_TIME_INFO_TOOL_ID,
  IMAGE_GENERATION_TOOL_ID,
  MUSIC_GENERATION_TOOL_ID,
  LEGACY_WEB_SEARCH_TOOL_ID,
  SCRAPE_WEB_TOOL_ID,
  SEARCH_WEB_TOOL_ID,
  CHILD_PROFILE_TOOL_ID,
  MATH_VERIFY_TOOL_ID,
  MATH_QUIZ_TOOL_ID,
  MATH_TEACH_TOOL_ID,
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
  PLAY_CARTOON_TOOL_ID,
  GRANT_STAR_TOOL_ID,
  HANZI_CARD_TOOL_ID,
  PINYIN_CARD_TOOL_ID,
  PICTURE_TALK_TOOL_ID,
  CHINESE_QUIZ_TOOL_ID,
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
  CHAIN_FACTORY_TOOL_ID,
  WHACK_A_MOLE_TOOL_ID,
  BUBBLE_SHOOTER_TOOL_ID,
  ROBOT_CODER_TOOL_ID,
  ENGLISH_ROLEPLAY_TOOL_ID
} from '../utils/SearchToolIdentityUtils'
import { validateRobotCoderArgs, RobotCoderArgsValidation } from '../utils/RobotCoderValidation'
import { getPinyinCharsJoined } from './PinyinData'
import { getXieziCharsJoined } from './StrokeOrderData'
import { i18n } from '@kit.LocalizationKit'
import {
  GeneratedMedia,
  GeneratedMediaType,
  ImageAspectRatio,
  ImageGenerationItem,
  ImageGenerationQuality,
  ImageGenerationRequest
} from '../models/ImageGenerationModels'
import { getImageGenerationService } from '../services/ImageGenerationService'
import { getMusicGenerationService, hexToBase64 } from '../services/MusicGenerationService'
import {
  MusicGenerationAudioSetting,
  MusicGenerationBitrate,
  MusicGenerationChannel,
  MusicGenerationOutputFormat,
  MusicGenerationRequest,
  MusicGenerationSampleRate,
  resolveAudioExtension
} from '../models/MusicGenerationModels'
import { getAttachmentStorageService } from '../services/AttachmentStorageService'
import { getGeneratedMediaRepository } from '../services/GeneratedMediaRepository'
import { getAppSettingsState } from '../state/AppSettingsState'
import { getEffectiveOutputMode } from '../utils/ModelCapabilityDeriver'
import { getChildProfileService, ChildProfileService, ChildKnowledgeProfile } from '../services/ChildProfileService'
import { getMathQuizHistoryService } from '../services/MathQuizHistoryService'
import { ChildProfileMathProgress } from '../models/MathQuizProgressionModels'
import { evaluateMathExpression } from '../utils/MathExpressionParser'


// search_web 工具参数接口
interface SearchWebArgs {
  query: string
}

// scrape_web 工具参数接口
interface ScrapeWebArgs {
  url?: string
  query?: string
}

// 搜索结果项接口（用于格式化输出）
class SearchResultItem {
  index: number = 0
  id: string = ''
  title: string = ''
  url: string = ''
  snippet: string = ''

  constructor(index: number, id: string, title: string, url: string, snippet: string) {
    this.index = index
    this.id = id
    this.title = title
    this.url = url
    this.snippet = snippet
  }
}


// 搜索结果输出接口
class SearchResultOutput {
  query: string = ''
  searchEngine: string = ''
  results: SearchResultItem[] = []
  summary: string = ''

  constructor(query: string, searchEngine: string, results: SearchResultItem[], summary: string) {
    this.query = query
    this.searchEngine = searchEngine
    this.results = results
    this.summary = summary
  }
}

// 错误输出接口
class ErrorOutput {
  error: string = ''

  constructor(error: string) {
    this.error = error
  }
}

class WebSearchResultFormatter {
  buildSnippet(content: string): string {
    const trimmed = content.replace(/\s+/g, ' ').trim()
    if (trimmed.length <= 200) {
      return trimmed
    }
    return trimmed.substring(0, 200) + '...'
  }

  formatWebResult(result: WebSearchResult): string {
    if (!result.success) {
      return JSON.stringify(new ErrorOutput(result.errorMessage))
    }

    const output = new SearchResultOutput(
      result.url,
      result.sourceName !== '' ? result.sourceName : 'URL抓取',
      [new SearchResultItem(
        1,
        `ref_${Date.now()}`,
        result.title,
        result.url,
        this.buildSnippet(result.content)
      )],
      `标题: ${result.title}\n来源: ${result.url}\n\n${result.content}`
    )
    return JSON.stringify(output)
  }

  formatResult(result: SearchResult): string {
    if (!result.success) {
      return JSON.stringify(new ErrorOutput(result.errorMessage))
    }

    // 返回结构化的搜索结果（包含 index 和 id）
    const formattedResults: SearchResultItem[] = []
    for (let i = 0; i < result.references.length; i++) {
      const ref = result.references[i]
      formattedResults.push(new SearchResultItem(
        i + 1,  // index 从 1 开始
        ref.id,
        ref.title,
        ref.url,
        ref.snippet
      ))
    }

    const output = new SearchResultOutput(
      result.query,
      result.searchEngine,
      formattedResults,
      result.contentForAI
    )
    return JSON.stringify(output)
  }
}

// search_web 执行器
class SearchWebExecutor implements ToolExecutor {
  private formatter: WebSearchResultFormatter = new WebSearchResultFormatter()

  async execute(args: string): Promise<string> {
    try {
      const params = JSON.parse(args) as SearchWebArgs
      if (params.query === undefined || params.query.trim() === '') {
        return JSON.stringify(new ErrorOutput('搜索关键词不能为空'))
      }

      const query = params.query.trim()
      console.info('SearchWebExecutor', `Executing web search: ${query}`)
      const searchResult = await getWebSearchService().search(query)
      return this.formatter.formatResult(searchResult)
    } catch (error) {
      console.error('SearchWebExecutor', `Search error: ${JSON.stringify(error)}`)
      return JSON.stringify(new ErrorOutput(`搜索失败: ${JSON.stringify(error)}`))
    }
  }
}

// scrape_web 执行器
class ScrapeWebExecutor implements ToolExecutor {
  private formatter: WebSearchResultFormatter = new WebSearchResultFormatter()

  async execute(args: string): Promise<string> {
    try {
      const params = JSON.parse(args) as ScrapeWebArgs
      const rawUrl = params.url !== undefined ? params.url : (params.query !== undefined ? params.query : '')
      if (rawUrl === undefined || rawUrl.trim() === '') {
        return JSON.stringify(new ErrorOutput('网页 URL 不能为空'))
      }

      const url = rawUrl.trim()
      console.info('ScrapeWebExecutor', `Executing web scrape: ${url}`)
      const webResult = await getWebSearchService().fetchUrlContent(url)
      return this.formatter.formatWebResult(webResult)
    } catch (error) {
      console.error('ScrapeWebExecutor', `Scrape error: ${JSON.stringify(error)}`)
      return JSON.stringify(new ErrorOutput(`网页读取失败: ${JSON.stringify(error)}`))
    }
  }
}

// 兼容旧 web_search：历史调用和旧 provider 输出仍可执行，但新请求不再注入该工具。
class LegacyWebSearchExecutor implements ToolExecutor {
  private formatter: WebSearchResultFormatter = new WebSearchResultFormatter()

  async execute(args: string): Promise<string> {
    try {
      const params = JSON.parse(args) as SearchWebArgs
      if (params.query === undefined || params.query.trim() === '') {
        return JSON.stringify(new ErrorOutput('搜索关键词不能为空'))
      }

      const query = params.query.trim()
      const webSearchService = getWebSearchService()
      const extractedUrl = webSearchService.extractUrl(query)
      const isPureUrl = extractedUrl !== null && extractedUrl === query
      if (isPureUrl && extractedUrl !== null) {
        console.info('LegacyWebSearchExecutor', `Executing web scrape: ${extractedUrl}`)
        const webResult = await webSearchService.fetchUrlContent(extractedUrl)
        return this.formatter.formatWebResult(webResult)
      }

      console.info('LegacyWebSearchExecutor', `Executing web search: ${query}`)
      const searchResult = await webSearchService.search(query)
      return this.formatter.formatResult(searchResult)
    } catch (error) {
      console.error('LegacyWebSearchExecutor', `Search error: ${JSON.stringify(error)}`)
      return JSON.stringify(new ErrorOutput(`搜索失败: ${JSON.stringify(error)}`))
    }
  }
}

function createSearchWebToolDefinition(): ToolDefinition {
  const parameters = new ToolParameters()
  parameters.addProperty('query', new ToolParameterProperty(
    'string',
    '聚焦搜索关键词。用于搜索外部实时、特定或需要验证的信息，不要传入整段用户问题。'
  ))
  parameters.addRequired('query')

  const func = new ToolFunction(
    SEARCH_WEB_TOOL_ID,
    'Search the web for up-to-date, specific, or verifiable information. First decide whether web access is truly needed; use your own knowledge for common stable facts and pure generation tasks. Each search has real cost, so generate focused keywords and run multiple searches only when more evidence is needed. Cite used sources as standard Markdown links like [title](url), not bare [1] or [2] numbers.',
    parameters
  )

  return new ToolDefinition(func)
}

function createScrapeWebToolDefinition(): ToolDefinition {
  const parameters = new ToolParameters()
  parameters.addProperty('url', new ToolParameterProperty(
    'string',
    '要读取的网页 URL。用户给出 URL 或要求总结、分析某个网页时，原样传入 URL。'
  ))
  parameters.addRequired('url')

  const func = new ToolFunction(
    SCRAPE_WEB_TOOL_ID,
    'Scrape a URL for detailed page content. Use this when the user provides a specific URL, asks to read or summarize a page, or search snippets are insufficient. Avoid using it for common questions unless the user asks.',
    parameters
  )

  return new ToolDefinition(func)
}

function createLegacyWebSearchToolDefinition(): ToolDefinition {
  const parameters = new ToolParameters()
  parameters.addProperty('query', new ToolParameterProperty(
    'string',
    '聚焦搜索关键词或网页 URL。'
  ))
  parameters.addRequired('query')

  const func = new ToolFunction(
    LEGACY_WEB_SEARCH_TOOL_ID,
    '兼容旧版联网搜索工具。新请求会使用 search_web 或 scrape_web。',
    parameters
  )

  return new ToolDefinition(func)
}

function createSearchToolConfig(id: string, name: string, description: string): ToolConfig {
  return new ToolConfig(
    id,
    name,
    description,
    null,
    false,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    id,
    '内置工具',
    ToolPermissionLevel.READ
  )
}

// ===== ask_user 工具 =====
// ask_user 是"人机交互工具"(human-in-the-loop): 模型提出问题, UI 展示 AskUserCard,
// 用户填完答案提交后, 答案 JSON 作为 tool_result 回传给模型。
// 这里只注册定义, 执行器是占位; 真正的等待/回收答案逻辑在 ToolExecutionService.handleAskUser
// 里拦截 ask_user 函数名并走 answerCallback 完成。

// 占位执行器: 不应被实际调用, 一旦被调用说明 ToolExecutionService 的分流失效
class AskUserExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    return JSON.stringify(new ErrorOutput('ask_user should be resolved by the user, not executed by the tool runtime'))
  }
}

function createAskUserToolDefinition(): ToolDefinition {
  const parameters = new ToolParameters()
  // questions[] 是对象数组 + enum, ToolParameters.addProperty 不足以表达,
  // 通过 JSON 字符串反序列化成 Object 再 setRawSchema, 避开 ArkTS "无类型对象字面量" 限制。
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "questions": {
        "type": "array",
        "description": "1-3 question prompts to clarify the user's intent. Each item must include id, question, selection_type; include options[] when selection_type is single or multi.",
        "minItems": 1,
        "maxItems": 3,
        "items": {
          "type": "object",
          "properties": {
            "id": {
              "type": "string",
              "description": "Unique identifier used to key the answer in the returned JSON, e.g. 'q1' or 'format'."
            },
            "question": {
              "type": "string",
              "description": "Concise question text shown to the user, 10-60 Chinese characters or ~100 English characters."
            },
            "selection_type": {
              "type": "string",
              "enum": ["single", "multi", "text"],
              "description": "single=user must pick one from options; multi=user may pick multiple from options; text=free-form input."
            },
            "options": {
              "type": "array",
              "description": "Required when selection_type is single or multi; optional hints when selection_type is text.",
              "items": { "type": "string" }
            }
          },
          "required": ["id", "question", "selection_type"]
        }
      }
    },
    "required": ["questions"]
  }`
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    ASK_USER_TOOL_ID,
    'Present an interactive question card on screen for the user (typically a child) to answer. Use this INSTEAD of writing questions in plain text and then answering them yourself — plain-text questions cannot capture the user\'s answer, only this tool can. selection_type=single (one answer from options, with optional custom answer), multi (multiple answers from options), text (free-form input + optional chip hints). Batch 1-3 related questions in a single call to avoid multiple back-and-forth rounds. Each question needs a unique id, concise question text, selection_type, and options[] when selection_type is single or multi. The tool result will be a JSON object of the user answers keyed by question id; use those answers to continue your reply.',
    parameters
  )

  return new ToolDefinition(func)
}

function createAskUserToolConfig(): ToolConfig {
  // permissionLevel 用 READ: ask_user 不是"写外部状态", 是"等用户答复",
  // 让 ToolExecutionService 早期 isAskUserFunctionName 分流直接走 handleAskUser,
  // 不走通用 write 审批 sheet, 避免两个弹窗争抢用户注意力。
  //
  // enabled 默认 true: 零配置即可用, 用户在"设置 > 工具服务 > 内置工具"里可显式关闭,
  // 关闭后 ChatPage.rebuildAvailableChatTools 会把它过滤出 availableChatTools,
  // AI 便感知不到该工具, 不会再发起调用。
  return new ToolConfig(
    ASK_USER_TOOL_ID,
    '向用户提问',
    '模型需要澄清时向你发起的提问, 你的答复会作为工具结果回给模型继续生成。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    ASK_USER_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}

// ===== get_time_info 工具 =====
// 给模型提供"当前设备本地时间"的能力。无参数, 调用后返回 year/month/day/weekday/datetime/timezone 等字段。
// 与 rikkahub LocalTools.kt 的 timeTool 对齐, 但用 ArkTS 标准 Date + @kit.LocalizationKit 实现。

class TimeInfoOutput {
  year: number = 0
  month: number = 0
  day: number = 0
  weekday: string = ''
  weekday_en: string = ''
  weekday_index: number = 0
  date: string = ''
  time: string = ''
  datetime: string = ''
  timezone: string = ''
  utc_offset: string = ''
  timestamp_ms: number = 0
}

const WEEKDAY_NAMES_ZH: string[] = ['星期日', '星期一', '星期二', '星期三', '星期四', '星期五', '星期六']
const WEEKDAY_NAMES_EN: string[] = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday']

function pad2(n: number): string {
  return n < 10 ? `0${n}` : `${n}`
}

function buildUtcOffset(now: Date): string {
  // getTimezoneOffset 返回 UTC - local 的分钟数, 东八区为 -480, 这里取反得到 +480
  const offsetMinutes = -now.getTimezoneOffset()
  const sign = offsetMinutes >= 0 ? '+' : '-'
  const abs = Math.abs(offsetMinutes)
  return `${sign}${pad2(Math.floor(abs / 60))}:${pad2(abs % 60)}`
}

function resolveTimezoneId(): string {
  try {
    return i18n.getTimeZone().getID()
  } catch (e) {
    return ''
  }
}

class GetTimeInfoExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    const now = new Date()
    const output = new TimeInfoOutput()
    output.year = now.getFullYear()
    output.month = now.getMonth() + 1
    output.day = now.getDate()
    const weekdayJs = now.getDay() // 0=Sunday ... 6=Saturday
    output.weekday = WEEKDAY_NAMES_ZH[weekdayJs]
    output.weekday_en = WEEKDAY_NAMES_EN[weekdayJs]
    // ISO 8601: 1=Monday ... 7=Sunday
    output.weekday_index = weekdayJs === 0 ? 7 : weekdayJs
    output.date = `${output.year}-${pad2(output.month)}-${pad2(output.day)}`
    output.time = `${pad2(now.getHours())}:${pad2(now.getMinutes())}:${pad2(now.getSeconds())}`
    output.utc_offset = buildUtcOffset(now)
    output.datetime = `${output.date}T${output.time}${output.utc_offset}`
    const tzId = resolveTimezoneId()
    output.timezone = tzId !== '' ? tzId : `UTC${output.utc_offset}`
    output.timestamp_ms = now.getTime()
    return JSON.stringify(output)
  }
}

function createGetTimeInfoToolDefinition(): ToolDefinition {
  const parameters = new ToolParameters()
  // 无参数, 但保留显式 type=object 结构, 避免某些 provider 校验空 schema 抱怨
  parameters.setRawSchema(JSON.parse('{"type":"object","properties":{}}') as Object)

  const func = new ToolFunction(
    GET_TIME_INFO_TOOL_ID,
    'Get the current local date and time from the device. Returns year/month/day, weekday, ISO date/time strings, timezone, UTC offset, and millisecond timestamp. Call this whenever the user asks "what time is it", needs to compute relative dates, or schedules anything tied to "today"/"now".',
    parameters
  )

  return new ToolDefinition(func)
}

function createGetTimeInfoToolConfig(): ToolConfig {
  // 纯读 + 无副作用, READ 权限即可, 不需要审批; 默认 enabled=true, 仍由助手白名单决定 AI 是否能看到。
  return new ToolConfig(
    GET_TIME_INFO_TOOL_ID,
    '获取当前时间',
    '返回设备当前本地日期、时间、时区、时间戳等信息, 供模型回答与时间相关的问题。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    GET_TIME_INFO_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}

// ===== image_generation 工具 =====
// 让 AI 对话模型调用图片生成能力, 使用用户已配置的图片生成模型(默认 MiniMax)。
// 执行器调用现有的 ImageGenerationService, 生成结果保存到本地文件并在聊天中显示缩略图。

interface ImageGenerationArgs {
  prompt: string
  aspect_ratio?: string
  number_of_images?: number
  quality?: string
  style?: string
}

class ImageGenerationOutputItem {
  filePath: string = ''
  mimeType: string = ''
  prompt: string = ''
  revisedPrompt: string = ''

  constructor(filePath: string, mimeType: string, prompt: string, revisedPrompt: string) {
    this.filePath = filePath
    this.mimeType = mimeType
    this.prompt = prompt
    this.revisedPrompt = revisedPrompt
  }
}

class ImageGenerationOutput {
  images: ImageGenerationOutputItem[] = []

  constructor(images: ImageGenerationOutputItem[]) {
    this.images = images
  }
}

class ImageGenErrorOutput {
  error: string = ''

  constructor(error: string) {
    this.error = error
  }
}

// ===== 音乐生成参数/输出 =====

interface MusicGenerationArgs {
  prompt?: string
  lyrics?: string
  audio_format?: string
  sample_rate?: number
  bitrate?: number
  channel?: number
}

class MusicGenerationOutputItem {
  filePath: string = ''
  mimeType: string = ''
  prompt: string = ''
  audioLengthMs: number = 0

  constructor(filePath: string, mimeType: string, prompt: string, audioLengthMs: number) {
    this.filePath = filePath
    this.mimeType = mimeType
    this.prompt = prompt
    this.audioLengthMs = audioLengthMs
  }
}

class MusicGenerationOutput {
  audio: MusicGenerationOutputItem[] = []

  constructor(audio: MusicGenerationOutputItem[]) {
    this.audio = audio
  }
}

class MusicGenErrorOutput {
  error: string = ''

  constructor(error: string) {
    this.error = error
  }
}

function resolveExtension(mimeType: string): string {
  if (mimeType === 'image/jpeg') {
    return '.jpg'
  }
  if (mimeType === 'image/webp') {
    return '.webp'
  }
  return '.png'
}

class ImageGenerationExecutor implements ToolExecutor {
  async execute(args: string): Promise<string> {
    try {
      const params = JSON.parse(args) as ImageGenerationArgs
      if (params.prompt === undefined || params.prompt.trim() === '') {
        return JSON.stringify(new ImageGenErrorOutput('图片描述不能为空'))
      }

      const prompt = params.prompt.trim()
      const numberOfImages = Math.min(Math.max(params.number_of_images !== undefined ? params.number_of_images : 1, 1), 4)

      // 解析宽高比
      let aspectRatio = ImageAspectRatio.SQUARE
      const ratioStr = (params.aspect_ratio !== undefined ? params.aspect_ratio : '1:1').trim()
      if (ratioStr === '16:9') {
        aspectRatio = ImageAspectRatio.LANDSCAPE
      } else if (ratioStr === '9:16') {
        aspectRatio = ImageAspectRatio.PORTRAIT
      }

      // 解析图片生成 provider/model
      const state = getAppSettingsState()
      const defaultImage = state.defaultImageModel
      let provider: ModelProvider | null = null
      let model: ModelInfo | null = null

      // 从默认图片模型配置中查找
      if (defaultImage.providerId !== '' && defaultImage.modelId !== '') {
        for (let i = 0; i < state.providers.length; i++) {
          const p = state.providers[i]
          if (p.id === defaultImage.providerId) {
            for (let j = 0; j < p.models.length; j++) {
              const m = p.models[j]
              if (m.id === defaultImage.modelId && getEffectiveOutputMode(m) === OutputMode.IMAGE) {
                provider = p
                model = m
                break
              }
            }
            break
          }
        }
      }

      // 回退: 扫描所有 provider 找到第一个可用的图片模型
      if (provider === null || model === null) {
        for (let i = 0; i < state.providers.length; i++) {
          const p = state.providers[i]
          for (let j = 0; j < p.models.length; j++) {
            const m = p.models[j]
            if (m.isEnabled && getEffectiveOutputMode(m) === OutputMode.IMAGE) {
              provider = p
              model = m
              break
            }
          }
          if (provider !== null) {
            break
          }
        }
      }

      if (provider === null || model === null) {
        return JSON.stringify(new ImageGenErrorOutput('未找到可用的图片生成模型, 请先在设置中配置图片生成服务商'))
      }

      console.info('ImageGenerationExecutor',
        `Generating: prompt="${prompt}", provider=${provider.id}, model=${model.id}, n=${numberOfImages}, ratio=${aspectRatio}`)

      // 构建请求 & 调用服务
      const request = new ImageGenerationRequest()
      request.providerId = provider.id
      request.modelId = model.id
      request.prompt = prompt
      request.numberOfImages = numberOfImages
      request.aspectRatio = aspectRatio
      if (params.quality !== undefined && params.quality.trim() !== '') {
        request.quality = params.quality.trim() as ImageGenerationQuality
      }
      if (params.style !== undefined && params.style.trim() !== '') {
        request.styleType = params.style.trim()
      }

      const result = await getImageGenerationService().generateImage(provider, model, request)
      const outputItems: ImageGenerationOutputItem[] = []
      const attachmentService = getAttachmentStorageService()
      const repository = getGeneratedMediaRepository()
      const itemPrompt = request.prompt

      for (let i = 0; i < result.items.length; i++) {
        const item: ImageGenerationItem = result.items[i]
        const id = `gen_${Date.now()}_${i}_${Math.floor(Math.random() * 100000)}`
        const attachment = new MessageAttachment(
          id,
          AttachmentType.IMAGE,
          `${id}${resolveExtension(item.mimeType)}`,
          '',
          item.mimeType,
          0
        )
        attachment.base64Data = item.base64Data
        const filePath = await attachmentService.saveAttachment(attachment)
        attachment.base64Data = ''
        if (filePath === '') {
          console.error('ImageGenerationExecutor', `Failed to save image ${i}`)
          continue
        }

        // 持久化到图库
        const media = new GeneratedMedia()
        media.id = id
        media.type = GeneratedMediaType.IMAGE_GENERATION
        media.prompt = itemPrompt
        media.providerId = provider!.id
        media.providerName = provider!.name
        media.modelId = model!.id
        media.modelName = model!.name !== '' ? model!.name : model!.id
        media.filePath = filePath
        media.mimeType = item.mimeType
        media.aspectRatio = aspectRatio
        media.revisedPrompt = item.revisedPrompt
        media.createdAt = Date.now()
        await repository.insert(media)

        outputItems.push(new ImageGenerationOutputItem(
          filePath,
          item.mimeType,
          itemPrompt,
          item.revisedPrompt
        ))
      }

      if (outputItems.length === 0) {
        return JSON.stringify(new ImageGenErrorOutput('图片生成失败, 所有图片保存出错'))
      }

      return JSON.stringify(new ImageGenerationOutput(outputItems))
    } catch (error) {
      const err = error as BusinessError
      const detail = err.message !== undefined && err.message !== '' ? err.message : String(error)
      console.error('ImageGenerationExecutor', `Image generation error: ${detail}`)
      return JSON.stringify(new ImageGenErrorOutput(`图片生成失败: ${detail}`))
    }
  }
}

function createImageGenerationToolDefinition(): ToolDefinition {
  const parameters = new ToolParameters()
  parameters.addProperty('prompt', new ToolParameterProperty(
    'string',
    'Detailed description of the image to generate, in the user\'s language. Include style, subject, composition, colors, and mood. ~20-200 characters.'
  ))
  parameters.addProperty('aspect_ratio', new ToolParameterProperty(
    'string',
    'Image aspect ratio. "1:1" for square, "16:9" for widescreen landscape, "9:16" for portrait/vertical.'
  ))
  parameters.addProperty('number_of_images', new ToolParameterProperty(
    'integer',
    'Number of images to generate, between 1 and 4. Default 1.'
  ))
  parameters.addProperty('quality', new ToolParameterProperty(
    'string',
    'Image quality: "auto", "low", "medium", or "high". Leave as default "auto" unless the user specifically requests a quality level.'
  ))
  parameters.addProperty('style', new ToolParameterProperty(
    'string',
    'Optional image style. Must be one of the MiniMax-supported Chinese values: 漫画, 元气, 中世纪, 水彩. If omitted or unknown, the image is generated without a style hint.'
  ))
  parameters.addRequired('prompt')

  const func = new ToolFunction(
    IMAGE_GENERATION_TOOL_ID,
    'Generate images from text descriptions. Use this when the user asks you to draw, create, or generate an image, picture, illustration, or artwork. The generated images will be displayed directly in the chat. Describe the desired image in detail including subject, style, composition, colors, and mood.',
    parameters
  )

  return new ToolDefinition(func)
}

function createImageGenerationToolConfig(): ToolConfig {
  return new ToolConfig(
    IMAGE_GENERATION_TOOL_ID,
    '生成图片',
    '根据文本描述生成图片, 结果直接展示在对话中。使用已配置的图片生成服务商(如 MiniMax)。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    IMAGE_GENERATION_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}

// ===== 音乐生成 Executor =====
// 与图片生成执行器同构:
// 1. 解析 args, 校验 prompt 非空
// 2. 从默认音乐生成配置中查找 provider/model, 否则扫描所有 provider 兜底
// 3. 调用 MusicGenerationService.generateMusic
// 4. hex → base64 → AttachmentStorageService.saveAttachment
// 5. 返回 MusicGenerationOutput (含文件路径) 或 MusicGenErrorOutput

class MusicGenerationExecutor implements ToolExecutor {
  async execute(args: string): Promise<string> {
    try {
      const params = this.parseArgs(args)
      if (params.prompt === undefined || params.prompt.trim() === '') {
        return JSON.stringify(new MusicGenErrorOutput('音乐描述不能为空'))
      }

      const prompt = params.prompt.trim()
      const lyrics = params.lyrics !== undefined ? params.lyrics : ''

      // 解析音频参数
      const audioFormat = this.parseAudioFormat(params.audio_format)
      const audioSetting = new MusicGenerationAudioSetting()
      audioSetting.format = audioFormat
      const parsedSampleRate = this.parseSampleRate(params.sample_rate)
      if (parsedSampleRate !== null) {
        audioSetting.sampleRate = parsedSampleRate
      }
      const parsedBitrate = this.parseBitrate(params.bitrate)
      if (parsedBitrate !== null) {
        audioSetting.bitrate = parsedBitrate
      }
      const parsedChannel = this.parseChannel(params.channel)
      if (parsedChannel !== null) {
        audioSetting.channel = parsedChannel
      }

      // 解析音乐生成 provider/model
      const state = getAppSettingsState()
      const defaultMusic = state.defaultMusicModel
      let provider: ModelProvider | null = null
      let model: ModelInfo | null = null

      if (defaultMusic.providerId !== '' && defaultMusic.modelId !== '') {
        for (let i = 0; i < state.providers.length; i++) {
          const p = state.providers[i]
          if (p.id === defaultMusic.providerId) {
            for (let j = 0; j < p.models.length; j++) {
              const m = p.models[j]
              if (m.id === defaultMusic.modelId && getEffectiveOutputMode(m) === OutputMode.MUSIC) {
                provider = p
                model = m
                break
              }
            }
            break
          }
        }
      }

      // 回退: 扫描所有 provider 找到第一个可用的音乐模型
      if (provider === null || model === null) {
        for (let i = 0; i < state.providers.length; i++) {
          const p = state.providers[i]
          for (let j = 0; j < p.models.length; j++) {
            const m = p.models[j]
            if (m.isEnabled && getEffectiveOutputMode(m) === OutputMode.MUSIC) {
              provider = p
              model = m
              break
            }
          }
          if (provider !== null) {
            break
          }
        }
      }

      if (provider === null || model === null) {
        return JSON.stringify(new MusicGenErrorOutput('未找到可用的音乐生成模型, 请先在设置中配置音乐生成服务商'))
      }

      console.info('MusicGenerationExecutor',
        `Generating: provider=${provider.id}, model=${model.id}, lyricsLen=${lyrics.length}, format=${audioFormat}`)

      const request = new MusicGenerationRequest()
      request.providerId = provider.id
      request.modelId = model.id
      request.prompt = prompt
      if (lyrics.trim() !== '') {
        request.lyrics = lyrics
      }
      request.audioSetting = audioSetting

      const result = await getMusicGenerationService().generateMusic(provider, model, request)
      const outputItems: MusicGenerationOutputItem[] = []
      const attachmentService = getAttachmentStorageService()
      const itemPrompt = request.prompt

      for (let i = 0; i < result.items.length; i++) {
        const item = result.items[i]
        const id = `music_${Date.now()}_${i}_${Math.floor(Math.random() * 100000)}`
        const ext = resolveAudioExtension(item.audioFormat)
        const fileName = `${id}${ext}`
        let base64Data = ''
        try {
          base64Data = hexToBase64(item.hexData)
        } catch (error) {
          console.error('MusicGenerationExecutor', `Failed to decode audio hex: ${JSON.stringify(error)}`)
          continue
        }
        const attachment = new MessageAttachment(
          id,
          AttachmentType.FILE,
          fileName,
          '',
          item.mimeType,
          0
        )
        attachment.base64Data = base64Data
        const filePath = await attachmentService.saveAttachment(attachment)
        attachment.base64Data = ''
        if (filePath === '') {
          console.error('MusicGenerationExecutor', `Failed to save audio ${i}`)
          continue
        }

        outputItems.push(new MusicGenerationOutputItem(
          filePath,
          item.mimeType,
          itemPrompt,
          item.audioLengthMs
        ))
      }

      if (outputItems.length === 0) {
        return JSON.stringify(new MusicGenErrorOutput('音乐生成失败, 所有音频保存出错'))
      }

      return JSON.stringify(new MusicGenerationOutput(outputItems))
    } catch (error) {
      console.error('MusicGenerationExecutor', `Music generation error: ${JSON.stringify(error)}`)
      return JSON.stringify(new MusicGenErrorOutput(`音乐生成失败: ${JSON.stringify(error)}`))
    }
  }

  private parseArgs(args: string): MusicGenerationArgs {
    const parsed = JSON.parse(args) as MusicGenerationArgs
    return parsed
  }

  private parseAudioFormat(raw: string | undefined): MusicGenerationOutputFormat {
    if (raw === undefined) {
      return MusicGenerationOutputFormat.MP3
    }
    const lower = raw.toLowerCase().trim()
    if (lower === 'wav') {
      return MusicGenerationOutputFormat.WAV
    }
    if (lower === 'flac') {
      return MusicGenerationOutputFormat.FLAC
    }
    if (lower === 'pcm') {
      return MusicGenerationOutputFormat.PCM
    }
    return MusicGenerationOutputFormat.MP3
  }

  private parseSampleRate(raw: number | undefined): MusicGenerationSampleRate | null {
    if (raw === undefined) {
      return null
    }
    if (raw === 16000) {
      return MusicGenerationSampleRate.RATE_16000
    }
    if (raw === 24000) {
      return MusicGenerationSampleRate.RATE_24000
    }
    if (raw === 44100) {
      return MusicGenerationSampleRate.RATE_44100
    }
    return MusicGenerationSampleRate.RATE_32000
  }

  private parseBitrate(raw: number | undefined): MusicGenerationBitrate | null {
    if (raw === undefined) {
      return null
    }
    if (raw === 64000) {
      return MusicGenerationBitrate.BITRATE_64000
    }
    if (raw === 96000) {
      return MusicGenerationBitrate.BITRATE_96000
    }
    if (raw === 192000) {
      return MusicGenerationBitrate.BITRATE_192000
    }
    if (raw === 256000) {
      return MusicGenerationBitrate.BITRATE_256000
    }
    if (raw === 320000) {
      return MusicGenerationBitrate.BITRATE_320000
    }
    return MusicGenerationBitrate.BITRATE_128000
  }

  private parseChannel(raw: number | undefined): MusicGenerationChannel | null {
    if (raw === undefined) {
      return null
    }
    if (raw === 2) {
      return MusicGenerationChannel.STEREO
    }
    if (raw === 1) {
      return MusicGenerationChannel.MONO
    }
    return null
  }
}

function createMusicGenerationToolDefinition(): ToolDefinition {
  const parameters = new ToolParameters()
  parameters.addProperty('prompt', new ToolParameterProperty(
    'string',
    'Detailed description of the music to generate, in the user\'s language. Include style, mood, tempo, instruments, and scene. 20-200 characters.'
  ))
  parameters.addProperty('lyrics', new ToolParameterProperty(
    'string',
    'Optional song lyrics, with lines separated by \\n. Only used by music-2.6 (ignored by instrumental models like music-cover).'
  ))
  parameters.addProperty('audio_format', new ToolParameterProperty(
    'string',
    'Output audio format: "mp3", "pcm", "wav", or "flac". Default "mp3".'
  ))
  parameters.addProperty('sample_rate', new ToolParameterProperty(
    'integer',
    'Audio sample rate in Hz: 16000, 24000, 32000, or 44100. Default 32000.'
  ))
  parameters.addProperty('bitrate', new ToolParameterProperty(
    'integer',
    'Audio bitrate in bps: 64000, 96000, 128000, 192000, 256000, or 320000. Default 128000.'
  ))
  parameters.addProperty('channel', new ToolParameterProperty(
    'integer',
    'Audio channel count: 1 for mono, 2 for stereo. Default 1.'
  ))
  parameters.addRequired('prompt')

  const func = new ToolFunction(
    MUSIC_GENERATION_TOOL_ID,
    'Generate original music (instrumental or with lyrics) from a text prompt. Use this when the user asks you to compose, generate, or create music, songs, background music, or jingles. The generated audio will be saved as a file in the chat. Describe the desired music in detail including style, mood, tempo, instruments, and scene. Do NOT use this for sound effects, voice synthesis, or audio editing.',
    parameters
  )

  return new ToolDefinition(func)
}

function createMusicGenerationToolConfig(): ToolConfig {
  return new ToolConfig(
    MUSIC_GENERATION_TOOL_ID,
    '生成音乐',
    '根据文本描述生成音乐/歌曲, 结果作为音频文件保存到对话中。使用已配置的音乐生成服务商(如 MiniMax)。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    MUSIC_GENERATION_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}

// ===== child_profile 工具 =====
// 儿童学习画像工具：让小星老师等教育类助手可以读取和更新小朋友的知识画像，实现因材施教。
// 画像通过 ChildProfileService 持久化到 PreferencesService JSON，跨会话保留。

class ChildProfileSkillSummary {
  key: string = ''
  label: string = ''
  level: number = 0
  lastAssessed: number = 0
  notes: string = ''

  constructor(key: string, label: string, level: number, lastAssessed: number, notes: string) {
    this.key = key
    this.label = label
    this.level = level
    this.lastAssessed = lastAssessed
    this.notes = notes
  }
}

class ChildProfileSummary {
  childName: string = ''
  ageYears: number = 0
  overallNote: string = ''
  sessionCount: number = 0
  lastInteraction: number = 0
  strengths: string[] = []
  weakAreas: string[] = []
  skills: ChildProfileSkillSummary[] = []
  mathProgress: ChildProfileMathProgress[] = []

  constructor(
    childName: string, ageYears: number, overallNote: string,
    sessionCount: number, lastInteraction: number,
    strengths: string[], weakAreas: string[],
    skills: ChildProfileSkillSummary[],
    mathProgress: ChildProfileMathProgress[]
  ) {
    this.childName = childName
    this.ageYears = ageYears
    this.overallNote = overallNote
    this.sessionCount = sessionCount
    this.lastInteraction = lastInteraction
    this.strengths = strengths
    this.weakAreas = weakAreas
    this.skills = skills
    this.mathProgress = mathProgress
  }
}

interface ChildProfileArgs {
  action: string
  child_name?: string
  age_years?: number
  skill_updates?: Object[]
  overall_note?: string
  strengths?: string[]
  weak_areas?: string[]
}

interface SkillUpdateItem {
  key: string
  level: number
  notes?: string
}

class ChildProfileExecutor implements ToolExecutor {
  async execute(args: string): Promise<string> {
    try {
      const params = JSON.parse(args) as ChildProfileArgs
      const action = (params.action ?? '').trim()
      const service = getChildProfileService()

      if (action === 'read') {
        const profile = await service.getProfile()
        const mathProgress = await this.loadMathProgress()
        return JSON.stringify(this.formatProfileForAI(profile, mathProgress))
      } else if (action === 'update') {
        return await this.handleUpdate(params, service)
      } else {
        return JSON.stringify(new ErrorOutput(`Unknown action: '${action}'. Use 'read' or 'update'.`))
      }
    } catch (error) {
      console.error('ChildProfileExecutor', `Error: ${JSON.stringify(error)}`)
      return JSON.stringify(new ErrorOutput(`child_profile error: ${JSON.stringify(error)}`))
    }
  }

  private async handleUpdate(params: ChildProfileArgs, service: ChildProfileService): Promise<string> {
    const profile = await service.getProfile()

    if (params.child_name !== undefined && params.child_name.trim() !== '') {
      profile.childName = params.child_name.trim()
    }
    if (params.age_years !== undefined && params.age_years > 0) {
      profile.ageYears = params.age_years
    }
    if (params.overall_note !== undefined) {
      profile.overallNote = params.overall_note
    }

    // 更新技能维度
    if (params.skill_updates !== undefined && Array.isArray(params.skill_updates)) {
      const now = Date.now()
      for (let i = 0; i < params.skill_updates.length; i++) {
        const item = params.skill_updates[i] as Record<string, Object>
        const key = (item['key'] as string) ?? ''
        if (key === '' || profile.skills[key] === undefined) {
          continue
        }
        const level = (item['level'] as number) ?? profile.skills[key].level
        const notes = (item['notes'] as string) ?? ''
        const clampedLevel = Math.max(0, Math.min(5, level))
        profile.skills[key].level = clampedLevel
        profile.skills[key].lastAssessed = now
        if (notes !== '') {
          profile.skills[key].notes = notes
        }
        const strategyVal: Object | undefined = item['strategy']
        if (typeof strategyVal === 'string' && (strategyVal as string) !== '') {
          profile.skills[key].strategy = strategyVal as string
        }
        const miscVal: Object | undefined = item['misconceptions']
        if (typeof miscVal === 'string' && (miscVal as string) !== '') {
          profile.skills[key].misconceptions = miscVal as string
        }
      }
    }

    if (params.strengths !== undefined && Array.isArray(params.strengths)) {
      profile.strengths = []
      for (let i = 0; i < params.strengths.length; i++) {
        if (typeof params.strengths[i] === 'string') {
          profile.strengths.push(params.strengths[i] as string)
        }
      }
    }
    if (params.weak_areas !== undefined && Array.isArray(params.weak_areas)) {
      profile.weakAreas = []
      for (let i = 0; i < params.weak_areas.length; i++) {
        if (typeof params.weak_areas[i] === 'string') {
          profile.weakAreas.push(params.weak_areas[i] as string)
        }
      }
    }

    profile.lastInteraction = Date.now()
    await service.saveProfile(profile)
    const mathProgress = await this.loadMathProgress()
    return JSON.stringify(this.formatProfileForAI(profile, mathProgress))
  }

  private async loadMathProgress(): Promise<ChildProfileMathProgress[]> {
    try {
      return await getMathQuizHistoryService().getProgressSummary()
    } catch (error) {
      console.warn('ChildProfileExecutor', `Failed to load math progress: ${String(error)}`)
      return []
    }
  }

  private formatProfileForAI(profile: ChildKnowledgeProfile,
    mathProgress: ChildProfileMathProgress[]): Object {
    const skillsArray: ChildProfileSkillSummary[] = []
    const keys = Object.keys(profile.skills)
    for (let i = 0; i < keys.length; i++) {
      const dim = profile.skills[keys[i]]
      skillsArray.push(new ChildProfileSkillSummary(
        dim.key, dim.label, dim.level, dim.lastAssessed, dim.notes
      ))
    }
    return new ChildProfileSummary(
      profile.childName, profile.ageYears, profile.overallNote,
      profile.sessionCount, profile.lastInteraction,
      profile.strengths, profile.weakAreas, skillsArray, mathProgress
    )
  }
}

function createChildProfileToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "action": {
        "type": "string",
        "enum": ["read", "update"],
        "description": "Action to perform. 'read' to get the child's current learning profile. 'update' to save new assessment data."
      },
      "child_name": {
        "type": "string",
        "description": "Child's name. Only include when updating."
      },
      "age_years": {
        "type": "number",
        "description": "Child's age in years. Only include when updating."
      },
      "skill_updates": {
        "type": "array",
        "description": "Array of skill assessments to update. Each item: {key, level (0-5), notes}. Only include for skills where you observed the child's actual performance.",
        "items": {
          "type": "object",
          "properties": {
            "key": {
              "type": "string",
              "description": "Skill dimension key: math_counting, math_number_sense, math_addition, math_subtraction, math_multiply, math_divide, math_shapes, math_fractions, math_comparison, math_time, math_word_problem, english_alphabet, english_vocab, english_sentence, english_phonics, english_reading, general_nature, general_social, general_life, logic_thinking, observation, spatial_reasoning, fine_motor, english_writing, chinese_writing, pinyin, chinese_vocab, chinese_reading, categorization"
            },
            "level": {
              "type": "number",
              "description": "Assessed level 0-5. 0=unassessed, 1=beginner, 2=basic, 3=intermediate, 4=good, 5=mastery. Base on actual demonstrated ability."
            },
            "notes": {
              "type": "string",
              "description": "Brief observation note, e.g. 'Correctly solved 3+5 and 7+2 without counting on fingers'"
            },
            "strategy": {
              "type": "string",
              "description": "孩子解题用的方法，如「凑十」「数数」「掰手指」。没有新证据时不要传此字段，避免覆盖历史记录"
            },
            "misconceptions": {
              "type": "string",
              "description": "孩子常错点，如「忘记进位」「方向反」「数位没对齐」。没有新证据时不要传此字段"
            }
          },
          "required": ["key", "level"]
        }
      },
      "overall_note": {
        "type": "string",
        "description": "Overall observation or summary note about the child."
      },
      "strengths": {
        "type": "array",
        "items": { "type": "string" },
        "description": "Tags for the child's strengths, e.g. ['quick learner', 'good memory']."
      },
      "weak_areas": {
        "type": "array",
        "items": { "type": "string" },
        "description": "Tags for areas that need more practice, e.g. ['subtraction', 'English sentences']."
      }
    },
    "required": ["action"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    CHILD_PROFILE_TOOL_ID,
    'Read or update the child\'s learning profile. Call \'read\' at the START of each conversation to understand the child\'s current level across math, English, general knowledge, and cognitive dimensions. Call \'update\' after observing the child\'s actual performance on a topic to track their progress. Levels are 0-5 (0=unassessed, 5=mastery). Always update based on demonstrated ability, not guesses. Available skill keys: math_counting, math_number_sense, math_addition, math_subtraction, math_multiply, math_divide, math_shapes, math_fractions, math_comparison, math_time, math_word_problem, english_alphabet, english_vocab, english_sentence, english_phonics, english_reading, general_nature, general_social, general_life, logic_thinking, observation, spatial_reasoning, fine_motor, english_writing, chinese_writing, pinyin, chinese_vocab, chinese_reading, categorization.',
    parameters
  )

  return new ToolDefinition(func)
}

function createChildProfileToolConfig(): ToolConfig {
  return new ToolConfig(
    CHILD_PROFILE_TOOL_ID,
    '学习画像',
    '读取或更新小朋友的学习画像(知识水平评估), 用于教育类助手因材施教。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    CHILD_PROFILE_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}

// ===== math_verify 工具 =====
// 数学验证工具：让小星老师在出完数学题后，通过程序化计算验证小朋友的答案是否正确。

interface MathVerifyArgs {
  expression: string
  child_answer: number
}

class MathVerifyResult {
  correct: boolean = false
  correct_answer: number = 0
  expression: string = ''
  child_answer: number = 0

  constructor(correct: boolean, correctAnswer: number, expression: string, childAnswer: number) {
    this.correct = correct
    this.correct_answer = correctAnswer
    this.expression = expression
    this.child_answer = childAnswer
  }
}

class MathVerifyExecutor implements ToolExecutor {
  async execute(args: string): Promise<string> {
    try {
      const params = JSON.parse(args) as MathVerifyArgs
      const expression = (params.expression ?? '').trim()
      const childAnswer = params.child_answer ?? 0

      if (expression === '') {
        return JSON.stringify(new ErrorOutput('expression is required'))
      }

      const correctAnswer = evaluateMathExpression(expression)
      const isCorrect = Math.abs(correctAnswer - childAnswer) < 0.001

      return JSON.stringify(new MathVerifyResult(isCorrect, correctAnswer, expression, childAnswer))
    } catch (error) {
      console.error('MathVerifyExecutor', `Error: ${JSON.stringify(error)}`)
      return JSON.stringify(new ErrorOutput(`math_verify error: ${JSON.stringify(error)}`))
    }
  }
}

function createMathVerifyToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "expression": {
        "type": "string",
        "description": "The arithmetic expression to evaluate, e.g. '3 + 5', '12 / 4', '(8 - 3) * 2'. Only numbers, +, -, *, /, parentheses, and decimals."
      },
      "child_answer": {
        "type": "number",
        "description": "The answer the child gave."
      }
    },
    "required": ["expression", "child_answer"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    MATH_VERIFY_TOOL_ID,
    'Verify the child\'s answer to a math problem. Submit the arithmetic expression and the child\'s answer. Returns whether the answer is correct and the correct answer. Use this INSTEAD of computing math answers yourself in plain text — this tool returns a structured correctness signal that the child profile updater reads; computing in plain text leaves skill levels stale. Use this AFTER the child answers a math_quiz question or a verbal math question.',
    parameters
  )

  return new ToolDefinition(func)
}

function createMathVerifyToolConfig(): ToolConfig {
  return new ToolConfig(
    MATH_VERIFY_TOOL_ID,
    '数学验证',
    '验证小朋友的数学答案是否正确, 通过程序计算算术表达式。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    MATH_VERIFY_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}

// ===== math_quiz 工具 =====
// 数学游戏工具：让小星老师以互动卡片形式出数学题, 小朋友在屏幕上点选答案。

interface MathQuizArgs {
  type?: 'arithmetic' | 'shape' | 'comparison' | 'time' | 'elapsed_time' | 'fraction'
  question: string
  expression?: string
  correct_answer: string | number
  options: Array<string | number>
  skill_key?: string
  // 出题目的: practice=正式练习(默认, 计入掌握进度); warm_up / review=热身/复习(低于目标难度, 不计入)
  purpose?: 'practice' | 'warm_up' | 'review'
  // arithmetic 专用; true = 应用题模式 (隐藏算式, 只显示 question 场景描述)
  word_problem?: boolean
  // comparison 专用
  left_value?: number
  right_value?: number
  operator_options?: string[]
  // time 专用
  clock_hour?: number
  clock_minute?: number
  // elapsed_time 专用
  start_hour?: number
  start_minute?: number
  end_hour?: number
  end_minute?: number
  // shape 专用: name 认名 / sides 数边 / corners 数角
  shape_ask?: 'name' | 'sides' | 'corners'
  shape?: string
  // fraction 专用
  fraction_ask?: 'identify' | 'compare'
  frac_form?: 'pizza' | 'bar'
  frac_parts?: number
  frac_shaded?: number
  frac_shaded2?: number
}

class MathQuizResult {
  answered: boolean = false
  child_answer: number = 0
  child_answer_valid: boolean = false
  correct: boolean = false
  correct_answer: string | number = 0
  expression: string = ''

  constructor(answered: boolean, childAnswer: number, childAnswerValid: boolean,
    correct: boolean, correctAnswer: string | number, expression: string) {
    this.answered = answered
    this.child_answer = childAnswer
    this.child_answer_valid = childAnswerValid
    this.correct = correct
    this.correct_answer = correctAnswer
    this.expression = expression
  }
}

class MathQuizExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // math_quiz 工具的执行由前端 MathQuizCard 组件处理交互。
    // 后端只需要返回参数解析成功即可, 实际答案由前端 onAnswer 回调提交。
    // 如果工具被直接调用(没有前端交互), 返回提示信息。
    try {
      const params = JSON.parse(_args) as MathQuizArgs
      // arithmetic 类型 correct_answer 期望 number; 其他 type 期望 string 或数字（shape 数边角用数字）.
      // 后端只透传, 真实答案由前端 onAnswer 提交, 不做语义校验。
      const isArithmetic = (params.type ?? 'arithmetic') === 'arithmetic'
      const correct: string | number =
        isArithmetic ? Number(params.correct_answer ?? 0) : String(params.correct_answer ?? '')
      return JSON.stringify(new MathQuizResult(
        false, 0, false, false, correct, params.expression ?? ''
      ))
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`math_quiz error: ${JSON.stringify(error)}`))
    }
  }
}

function createMathQuizToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "type": {
        "type": "string",
        "enum": ["arithmetic", "shape", "comparison", "time", "elapsed_time", "fraction"],
        "description": "题目类型. arithmetic=算术(add/sub/mul/div/counting/word_problem), shape=图形认知(认名/数边/数角, 由 shape_ask 决定), comparison=大小比较, time=时间认知-读时间 (必须同时传 clock_hour 和 clock_minute), elapsed_time=时间认知-计时经过 (必须同时传 start_hour/start_minute/end_hour/end_minute, correct_answer 是时长字符串 e.g. 「1 小时 30 分」), fraction=分数初步认识(看图选分数/同分母比大小, 由 fraction_ask 决定). 缺省视为 arithmetic."
      },
      "question": {
        "type": "string",
        "description": "The quiz question in natural spoken language, e.g. 「桌上有 3 个苹果, 再放 2 个, 一共几个呀」."
      },
      "expression": {
        "type": "string",
        "description": "arithmetic 专用: 算式字符串, e.g. 「3 + 2」 或多步连加连减链式 「47 + 28 - 15」. 显示为 「47 + 28 - 15 = ?」. 链式最多 3 个运算符, 中间过程与最终结果都不能为负数. 应用题 (word_problem=true) 也必须填隐藏算式 (如 「3 + 2」), 卡片只显示 question, 不会把算式显示给孩子. 其他 type 不用填."
      },
      "word_problem": {
        "type": "boolean",
        "description": "arithmetic 专用: true=应用题模式, 只渲染 question 场景描述 (如「桌上有 3 个苹果又放 2 个」), 隐藏算式. 小朋友需要把语言翻译成算式再点答案. 缺省 false=普通算式题."
      },
      "clock_hour": {
        "type": "integer",
        "minimum": 1,
        "maximum": 12,
        "description": "time 专用: 钟面上的小时数 (1-12 整数, 12 小时制). 整 1 点填 1, 整 12 点填 12. 不要填 0 也不要填 13 以上."
      },
      "clock_minute": {
        "type": "integer",
        "minimum": 0,
        "maximum": 55,
        "multipleOf": 5,
        "description": "time 专用: 钟面上的分钟数 (5 分钟步长, 只能填 0/5/10/15/20/25/30/35/40/45/50/55). 整点填 0, 半点填 30."
      },
      "start_hour": {
        "type": "integer",
        "minimum": 1,
        "maximum": 12,
        "description": "elapsed_time 专用: 开始钟面的小时数 (1-12 整数, 12 小时制). 必须与 start_minute 配合, 不能单独使用."
      },
      "start_minute": {
        "type": "integer",
        "minimum": 0,
        "maximum": 55,
        "multipleOf": 5,
        "description": "elapsed_time 专用: 开始钟面的分钟数 (5 分钟步长, 0/5/10/15/20/25/30/35/40/45/50/55)."
      },
      "end_hour": {
        "type": "integer",
        "minimum": 1,
        "maximum": 12,
        "description": "elapsed_time 专用: 结束钟面的小时数 (1-12 整数, 12 小时制). 必须与 end_minute 配合, 不能单独使用."
      },
      "end_minute": {
        "type": "integer",
        "minimum": 0,
        "maximum": 55,
        "multipleOf": 5,
        "description": "elapsed_time 专用: 结束钟面的分钟数 (5 分钟步长, 0/5/10/15/20/25/30/35/40/45/50/55)."
      },
      "shape_ask": {
        "type": "string",
        "enum": ["name", "sides", "corners"],
        "description": "shape 专用: name=认名字(缺省, 7 种图形 7 选 1), sides=数边(correct_answer 是数字, options 是数字选项), corners=数角(同上). sides/corners 必须再传 shape."
      },
      "shape": {
        "type": "string",
        "enum": ["triangle", "square", "rectangle", "pentagon"],
        "description": "shape 的 sides/corners 专用: 目标图形. 只数直边图形(⚠️ 严禁 circle/star/heart, 圆没有直的边, 星形心形边角数不清). name 认名时忽略本字段, 7 种图形都在 options 里."
      },
      "fraction_ask": {
        "type": "string",
        "enum": ["identify", "compare"],
        "description": "fraction 专用: identify=看图选分数(缺省, correct_answer/options 是分数字符串如「3/4」), compare=同分母分数比大小(correct_answer 是运算符, 用 operator_options)."
      },
      "frac_form": {
        "type": "string",
        "enum": ["pizza", "bar"],
        "description": "fraction 专用: 图形载体 pizza=披萨扇形(缺省) / bar=分数条(等分长条)."
      },
      "frac_parts": {
        "type": "integer",
        "minimum": 2,
        "maximum": 8,
        "description": "fraction 专用: 平均分的份数(分母), 2-8 整数. compare 时两边同分母."
      },
      "frac_shaded": {
        "type": "integer",
        "minimum": 1,
        "maximum": 7,
        "description": "fraction 专用: 涂色份数(分子), 1 到 frac_parts−1 的整数. compare 时是左边分子. ⚠️ 严禁 frac_shaded ≥ frac_parts(取满是整体 1, 不是本课范围)."
      },
      "frac_shaded2": {
        "type": "integer",
        "minimum": 1,
        "maximum": 7,
        "description": "fraction 的 compare 专用: 右边分子, 1 到 frac_parts−1 的整数. 与 frac_shaded 相等时正确答案是「=」(同样多)."
      },
      "correct_answer": {
        "type": ["string", "number"],
        "description": "正确答案. arithmetic=数字 e.g. 5. shape(认名)=英文形状名 e.g. circle / square / triangle; shape_ask=sides/corners=数字(边数/角数). comparison=比较运算符 e.g. 「>」. time=数字时钟字符串 e.g. 「3:30」 或 「12:00」, 必须与 clock_hour/clock_minute 一致, 5 分钟步长. elapsed_time=时长字符串 e.g. 「1 小时 30 分」 或 「30 分」, 必须与 start_hour/start_minute/end_hour/end_minute 计算结果一致. fraction(identify)=分数字符串 e.g. 「3/4」, 必须等于 frac_shaded/frac_parts; fraction(compare)=运算符, 必须使 左分子 ○ 右分子 成立."
      },
      "options": {
        "type": "array",
        "items": { "type": ["string", "number"] },
        "description": "3-4 个选项. arithmetic 用数字; shape(认名) 用英文形状名; shape_ask=sides/corners 用数字(3-6); time 用数字时钟字符串 (H:MM, 5 分钟步长); elapsed_time 用时长字符串 (X 小时 Y 分 格式); fraction(identify) 用分数字符串(如「1/4」「3/4」, 建议干扰项同分母). comparison 一般留空, 用 operator_options 替代; fraction(compare) 留空, 用 operator_options. 必须包含正确答案, 打乱顺序."
      },
      "skill_key": {
        "type": "string",
        "description": "强烈建议填写; 决定难度轨与画像维度; 优先用 math_addition / math_subtraction / math_multiply / math_divide / math_comparison / math_time / math_word_problem / math_counting / math_number_sense / math_shapes / math_fractions. shape 题配 math_shapes, fraction 题配 math_fractions. 历史短名 (addition / subtraction / multiply / divide / shapes / fractions / comparison / time / counting / number_sense / word_problem) 会被自动归一; 未知值按空处理并由算式推断."
      },
      "purpose": {
        "type": "string",
        "enum": ["practice", "warm_up", "review"],
        "description": "practice=正式练习（默认，必须匹配当前目标难度，计入掌握进度）；warm_up=热身（可低于当前难度，不计入进度，每会话最多 5 题）；review=复习（可低于当前难度，不计入进度，每会话最多 3 题）。"
      },
      "left_value": {
        "type": "number",
        "description": "comparison 专用: 左侧数字, e.g. 5."
      },
      "right_value": {
        "type": "number",
        "description": "comparison 专用: 右侧数字, e.g. 3."
      },
      "operator_options": {
        "type": "array",
        "items": { "type": "string" },
        "description": "comparison 专用: 提供的运算符按钮, e.g. [>,<,=]. 缺省给三个全选."
      }
    },
    "required": ["question", "options"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    MATH_QUIZ_TOOL_ID,
    'Present a math quiz to the child as an interactive game card on screen. Use this INSTEAD of writing math problems in plain text. Set the type field: arithmetic=加减乘除算术题 (含应用题), shape=图形认知 (认名/数边/数角, 由 shape_ask 决定), comparison=大小比较, time=时间认知-读时间, elapsed_time=时间认知-计时经过, fraction=分数初步认识 (看图选分数/同分母比大小, 由 fraction_ask 决定). Provide 3-4 options including the correct answer. For comparison, fill left_value/right_value and operator_options, leave options empty. For time questions, also fill clock_hour (1-12) and clock_minute (5-minute step: 0/5/.../55) so the card can render an analog clock face. For arithmetic word problems, set word_problem=true and write the scenario in question (e.g. 「桌上有 3 个苹果, 再放 2 个, 一共几个呀」) and also fill the hidden expression. For elapsed_time questions, set type=elapsed_time and fill start_hour (1-12), start_minute (5-min step), end_hour (1-12), end_minute (5-min step). The correct_answer and options are duration strings like 「1 小时 30 分」,「30 分」,「2 小时」. For shape sides/corners questions, set shape_ask=sides/corners plus shape (triangle/square/rectangle/pentagon), correct_answer and options are numbers. For fraction identify questions, fill frac_parts (2-8), frac_shaded (1..parts-1) and frac_form (pizza/bar), correct_answer and options are fraction strings like 「3/4」. For fraction compare questions, also fill frac_shaded2 and use operator_options (大于 / 小于 / 等于 三个符号). Set purpose (default practice) and skill_key; practice questions must match the child current target level returned by child_profile.mathProgress or the difficulty_gate retry payload.',
    parameters
  )

  return new ToolDefinition(func)
}

function createMathQuizToolConfig(): ToolConfig {
  return new ToolConfig(
    MATH_QUIZ_TOOL_ID,
    '数学游戏',
    '以互动卡片形式给小朋友出数学题, 小朋友可以在屏幕上点选答案。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    MATH_QUIZ_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}

// ===== math_teach 工具 =====
// 数学讲解板：先摆一摆再讲算理的交互教具, 九种 mode 九选一。
// 真实交互在 ToolExecutionService.handleMathTeach 特殊路径, 由前端讲解板卡片处理。

class MathTeachExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // math_teach 真实交互在 ToolExecutionService.handleMathTeach 特殊路径；
    // 此 executor 仅注册兜底（正常不会走到）。
    return '{"mode":"","skill_key":"","stage":"presentation","completed":false,"interactions":0}'
  }
}

function createMathTeachToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "mode": {"type": "string", "enum": ["number_bond","ten_frame","break_ten","place_value","number_line","balance","clock","shape_props","fraction_intro"], "description": "讲解板类型九选一。number_bond 数的分与合（skill_key 配 math_number_sense）/ ten_frame 十格阵凑十（math_addition）/ break_ten 破十减法（math_subtraction）/ place_value 小棒与数位（math_counting）/ number_line 数轴跳一跳（op=add 配 math_addition，op=sub 配 math_subtraction）/ balance 天平比大小（math_comparison）/ clock 时钟拨一拨认读（math_time）/ shape_props 图形特征数边数角（math_shapes，必须给 shape：triangle/square/rectangle/pentagon）/ fraction_intro 分数初步认识（math_fractions，必须给 parts/shaded/form）"},
      "stage": {"type": "string", "enum": ["warm_up","presentation","practice","production","review"], "description": "五步课当前环节标签，缺省 presentation。只影响卡片头部显示，不影响玩法"},
      "difficulty": {"type": "number", "description": "难度 1-5 整数，须与画像等级偏差不超过 1；画像该维度 level 为 0（未评估）时可自选"},
      "concept": {"type": "string", "description": "给孩子看的一句话知识点标题，如「凑十法：先凑成 10 再加」"},
      "skill_key": {"type": "string", "description": "对应画像维度，与 mode 的映射见 mode 描述。用于难度校验与画像更新提示"},
      "total": {"type": "number", "description": "number_bond 专用：分成两部分的合数，2-99 整数。两步演示课自动推荐最佳分法：11-99 按整十+剩余拆（28→20 和 8），6-10 按 5 锚定（9→5 和 4）"},
      "a": {"type": "number", "description": "ten_frame：十格阵里已有的个数，5-9 整数；break_ten：被减数，11-18 整数（十几）"},
      "b": {"type": "number", "description": "ten_frame：框外散点个数，1-10 整数，a+b 必须大于 10 且不超过 20（⚠️ 严禁 a+b 不超过 10 时使用 ten_frame）；break_ten：减数，2-9 整数且必须大于 a 的个位（⚠️ 严禁不退位的减法如 15−3 使用 break_ten）"},
      "tens": {"type": "number", "description": "place_value 专用：十位捆数。action=bundle 时 0-8 整数（捆完不超过 9 捆，不引入百位）；action=unbundle 时 1-9 整数（⚠️ 严禁 tens=0，没有捆可拆）"},
      "ones": {"type": "number", "description": "place_value 专用：个位散棒数。action=bundle 时 1-9 整数（至少 1 根才有添满十可演）；action=unbundle 时 0-9 整数"},
      "action": {"type": "string", "enum": ["bundle","unbundle"], "description": "place_value 专用：bundle 捆扎课（添棒满十捆一捆，讲竖式进位「进 1」的算理）/ unbundle 拆捆课（拆一捆变十根总数不变，讲竖式退位「借 1 当 10」的算理）"},
      "start": {"type": "number", "description": "number_line 专用：起跳点。op=add 时 6-9 整数；op=sub 时 11-18 整数（十几）"},
      "step": {"type": "number", "description": "number_line 专用：跳的总量（加数/减数）。op=add 时 1-10 整数且 start+step 必须大于 10 且不超过 20；op=sub 时 2-9 整数且必须大于 start 的个位（⚠️ 严禁跳不过 10 的减法用破十跳）"},
      "op": {"type": "string", "enum": ["add","sub"], "description": "number_line 专用：方向，缺省 add。add 凑十跳（先跳到 10 再跳余数，skill_key 配 math_addition）/ sub 破十跳（先跳回 10 再跳回余数，skill_key 配 math_subtraction）"},
      "left": {"type": "number", "description": "balance 专用：天平左盘数，1-99999 整数（万位以内，可教万以内数的大小比较）"},
      "right": {"type": "number", "description": "balance 专用：天平右盘数，1-99999 整数（万位以内，可教万以内数的大小比较）"},
      "hour": {"type": "number", "description": "clock 专用：时针位置，1-12 整数"},
      "minute": {"type": "number", "description": "clock 专用：分针位置，0-55 且为 5 的倍数（0=整点，30=半点，其余指 5 分钟刻度）"},
      "shape": {"type": "string", "enum": ["triangle","square","rectangle","pentagon"], "description": "shape_props 专用：要数边角的目标图形。只数直边图形（⚠️ 严禁 circle/star/heart，圆没有直的边，星形心形边角数不清）；边数和角数由卡片自动算出，不用填"},
      "parts": {"type": "number", "description": "fraction_intro 专用：平均分成几份（分母），2-8 整数"},
      "shaded": {"type": "number", "description": "fraction_intro 专用：取几份（分子），1 到 parts−1 的整数（⚠️ 严禁 shaded 不小于 parts，取满全部份数是整体 1，不是本课范围）"},
      "form": {"type": "string", "enum": ["pizza","bar"], "description": "fraction_intro 专用：载体形式，pizza 披萨扇形（缺省）/ bar 分数条"}
    },
    "required": ["mode", "difficulty", "concept", "skill_key"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    MATH_TEACH_TOOL_ID,
    '数学讲解板：先摆一摆再讲算理的交互教具。孩子先在讲解板上动手操作看懂算理，之后你再出操练题。九种 mode 九选一，每种 mode 有专属参数。调用前必须先 child_profile(action:read) 读画像，difficulty 与对应 skill_key 的画像等级偏差不超过 1 级。讲解完成后孩子会按「我学会了」回传 {mode, skill_key, stage, completed, interactions}，收到回执后按五步课协议继续出操练题（math_quiz）。⚠️ 严禁连续出题不讲解；⚠️ 严禁讲解参数与算理矛盾（声明凑十却出不用凑十的题）；⚠️ 严禁在 ten_frame 里讲不进位加法（和必须大于 10 才用这块板）；⚠️ 严禁不需要退位的减法（减数不大于被减数个位，如 15−3）使用 break_ten；⚠️ 严禁 number_line op=sub 时 step 不大于 start 的个位（跳不过 10 就不需要破十）；⚠️ 严禁 place_value action=unbundle 时 tens=0（没有捆可拆）；⚠️ 严禁 circle/star/heart 使用 shape_props（圆没有直的边，星形心形边角数不清）；⚠️ 严禁 fraction_intro 的 shaded 不小于 parts（取满全部份数是整体 1，不是本课范围）；⚠️ 严禁用分数描述不是平均分的东西（份数必须同样大）。',
    parameters
  )

  return new ToolDefinition(func)
}

function createMathTeachToolConfig(): ToolConfig {
  return new ToolConfig(
    MATH_TEACH_TOOL_ID,
    '数学讲解板',
    '数学讲解板：先摆一摆再讲算理的交互教具, 小朋友在讲解板上动手操作（含图形特征与分数初步认识）。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    MATH_TEACH_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}

// ===== english_quiz 工具 =====
// 英语趣味题工具（v2）：mode 七选一（listen_choice / picture_word / phonics_blend /
// sentence_fill / read_aloud / letter_trace / spell_word），同时兼容历史 question_type 三题型（word /
// sentence / phonics_choice）。图片优先从本地缓存加载（ImageIndexService 统一数据访问层：
// ENGLISH_QUIZ + LESSON_PLAN 双源），缓存未命中时调用图片生成 API。
// 交互由前端 components/english/EnglishQuizCard 组件处理（按 mode 路由到各 body），与 math_quiz 模式类似。

interface EnglishQuizArgs {
  question: string
  mode?: string               // v2 七 mode; 缺省时走 legacy question_type 兼容路径
  image_prompt: string
  correct_answer: string
  question_type: string
  difficulty: number
  skill_key: string
  letter_options?: string[]   // 仅 phonics_choice 用: 3-4 个字母选项 (含 correct_answer)
  sound_text?: string          // 仅 phonics_choice 用: TTS 朗读的自然拼读音 (如 "kuh")
}

class EnglishQuizExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // english_quiz 工具的交互由前端 EnglishQuizCard 组件处理。
    // 后台由 ToolExecutionService.handleEnglishQuiz 拦截处理图片生成/缓存逻辑。
    // 如果工具被直接调用（没有前端交互），返回提示信息。
    try {
      const params = JSON.parse(_args) as EnglishQuizArgs
      const questionType = (params.question_type ?? 'word').trim()
      const answer = params.correct_answer ?? ''
      let word = ''
      let sentence = ''
      let letter = ''
      if (questionType === 'sentence') {
        sentence = answer
      } else if (questionType === 'phonics_choice') {
        letter = answer
      } else {
        word = answer
      }
      return JSON.stringify({
        answered: false,
        correct_answer: params.correct_answer ?? '',
        word: word,
        sentence: sentence,
        letter: letter,
        letter_options: params.letter_options ?? [],
        sound_text: params.sound_text ?? ''
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`english_quiz error: ${JSON.stringify(error)}`))
    }
  }
}

function createEnglishQuizToolDefinition(): ToolDefinition {
  const localVocabHint: string = getLocalVocabPromptHint()
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "mode": {
        "type": "string",
        "enum": ["listen_choice", "picture_word", "phonics_blend", "sentence_fill", "read_aloud", "letter_trace", "spell_word"],
        "description": "Quiz mode, exactly one of seven. listen_choice: child hears a word via TTS and picks it from 4 options (tts_text REQUIRED). picture_word: child sees an image and picks the matching word (image_prompt REQUIRED). phonics_blend: pick the word matching phonics_rule from 4 same-rule options (phonics_rule REQUIRED). sentence_fill: fill the one blank in pattern by picking from 4 options (pattern REQUIRED). read_aloud: child reads target_text aloud, card auto-scores via speech recognition (target_text REQUIRED). letter_trace: trace a single letter (letter and case REQUIRED). spell_word: 单词默写——孩子听发音、看中文意思, 用字母键把整词拼出来 (correct_answer 是要默写的英文单词, target_zh REQUIRED). phonics_blend 的 4 个选项都符合 phonics_rule, 孩子只能靠听音作答——question 要写成「听一听, 选出你听到的词」这类听音指令. listen_choice / picture_word / phonics_blend / sentence_fill 的 correct_answer 和 4 个 options 只能从内置本地词库选词; 词库外的词会被校验拒绝并要求重出, picture_word 命中本地词时图片直接读取本地资源、不再生成。read_aloud / letter_trace / spell_word 是朗读/书写练习, 不按本地词库限制——spell_word 优先默写孩子学过的词。本地词库（主题: 词）—— ${localVocabHint}。"
      },
      "question": {
        "type": "string",
        "description": "Chinese instruction shown to the child, e.g. 「听一听, 选出你听到的单词」 / 「看图选出对应的英文」 / 「跟我读下面这句话」."
      },
      "correct_answer": {
        "type": "string",
        "description": "The correct English answer for this mode: the heard word (listen_choice), the pictured word (picture_word), the rule-matching word (phonics_blend), the blank word (sentence_fill), the target sentence itself (read_aloud), the letter (letter_trace), or the single English word to spell (spell_word, 2-20 letters, no spaces/hyphens/apostrophes)."
      },
      "difficulty": {
        "type": "number",
        "description": "Difficulty level 1-5 based on the child's english_* profile levels."
      },
      "skill_key": {
        "type": "string",
        "description": "Child profile skill dimension this quiz targets: english_alphabet / english_vocab / english_phonics / english_sentence / english_reading / english_writing. Optional — a sensible default is applied per mode if omitted."
      },
      "stage": {
        "type": "string",
        "enum": ["warm_up", "presentation", "practice", "production", "review"],
        "description": "Optional lesson stage tag for the five-step English lesson. Informational only."
      },
      "theme": {
        "type": "string",
        "description": "Optional theme of this quiz: 颜色/动物/食物/家庭/数字/身体/学校/天气. All 4 options must belong to the same theme."
      },
      "options": {
        "type": "array",
        "items": { "type": "string" },
        "description": "REQUIRED for listen_choice / picture_word / phonics_blend / sentence_fill: EXACTLY 4 distinct English words including correct_answer. 严禁跨主题混词 (apple/bus/red 是坏题); 严禁重复项; 严禁 3 个或 5 个选项."
      },
      "image_prompt": {
        "type": "string",
        "description": "REQUIRED only for picture_word. English image-generation prompt with a single clearly recognizable subject, child illustration style. Keep it even when correct_answer is in the local word bank (the app prefers the bundled local image; the prompt stays as fallback). Other modes must omit it."
      },
      "phonics_rule": {
        "type": "string",
        "description": "REQUIRED only for phonics_blend, e.g. 「short a」. All 4 options must fully satisfy the rule AND come from the bundled local bank; choose a short-vowel rule, because the local bank only provides CVC sets. Local CVC sets (use ONLY these): a: cat/bat/map/bag/van; e: bed/red/pen/hen/ten/net; i: pig/pin/six/bin; o: dog/fox/box/pot/log; u: bus/cup/mug/nut/bug. 严禁混入违反规则的词 (r-controlled 的 car, 长元音的 cake) 或词库外的词."
      },
      "pattern": {
        "type": "string",
        "description": "REQUIRED only for sentence_fill, e.g. 「I like ___.」. Must contain EXACTLY ONE ___ blank. 严禁 0 个或 2 个以上空格."
      },
      "tts_text": {
        "type": "string",
        "description": "REQUIRED only for listen_choice: the English word TTS will read aloud. Must be plain TTS-readable English (not IPA, not letter names). Optional for spell_word: the word to dictate; omit to read correct_answer."
      },
      "target_text": {
        "type": "string",
        "description": "REQUIRED only for read_aloud: the sentence the child reads aloud. Max 8 words; level 0-1 → max 3 words, 2-3 → max 5, 4-5 → max 8. Use english_sentence level from child_profile."
      },
      "target_zh": {
        "type": "string",
        "description": "Optional for read_aloud: Chinese meaning of target_text, e.g. target_text='I see a cat' → '我看见一只猫', target_text='apple' → '苹果'. The card reads it aloud after the English demo so the child learns the meaning. 单词题也可省略——app 会查内置词库兜底. REQUIRED for spell_word: 这个单词的中文意思 (如 '苹果'), 孩子要靠它知道要默写什么."
      },
      "phonetic_hint": {
        "type": "string",
        "description": "Optional for read_aloud: tricky-sound hint, e.g. 「th → this」."
      },
      "letter": {
        "type": "string",
        "description": "REQUIRED only for letter_trace: a single English letter (a-z or A-Z)."
      },
      "case": {
        "type": "string",
        "enum": ["upper", "lower"],
        "description": "REQUIRED only for letter_trace: letter case to practice."
      },
      "question_type": {
        "type": "string",
        "enum": ["word", "sentence", "phonics_choice"],
        "description": "DEPRECATED legacy field for historical sessions only. New calls must use mode instead; sending question_type alone renders the legacy free-input card."
      },
      "letter_options": {
        "type": "array",
        "items": { "type": "string", "minLength": 1, "maxLength": 3 },
        "description": "仅 legacy phonics_choice 用: 3-4 个字母选项 (含 correct_answer), distractor 选同类或相近音字母 (k/c/g, b/d/p/q, m/n)。新调用不要发此字段."
      },
      "sound_text": {
        "type": "string",
        "description": "仅 legacy phonics_choice 用: TTS 可读的字母音拼写 (如 /k/ 写作「kuh」)。新调用不要发此字段."
      },
      "purpose": {"type": "string", "enum": ["new", "review"], "description": "出题目的。new=考新词或常规巩固(默认);review=显式复习近期学过的词,可绕过同题型冷却但仍受会话间隔限制。复现旧词时必须传 review,缺省视为 new"}
    },
    "required": ["question", "mode", "correct_answer"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    ENGLISH_QUIZ_TOOL_ID,
    'Present an English quiz to the child as an interactive card. Seven modes cover the five-step English lesson: listen_choice (hear and pick), picture_word (see image and pick), phonics_blend (same-rule word pick), sentence_fill (fill one blank), read_aloud (read aloud, auto-scored), letter_trace (trace a letter), spell_word (听发音+看中文意思, 用字母键默写整词; correct_answer 是目标单词, target_zh 必填). VOCABULARY BANK ONLY: for listen_choice / picture_word / phonics_blend / sentence_fill, correct_answer and all 4 options MUST come from the bundled local word bank — the validator rejects out-of-bank words and asks you to retry. Choice modes need EXACTLY 4 distinct words including correct_answer, all from the SAME theme. spell_word is exempt from the word-bank limit: prefer words the child has already learned (see the learning ledger section), then listen/read, and finally spell to close the 听→读→写 loop. Use this INSTEAD of writing English questions in plain text — only this tool can grade answers and record stars. Pick mode and difficulty from the child_profile english_* levels. 严禁在文字里直接出英语题, 严禁跨主题混选项, 严禁 phonics_blend 里混入违反 phonics_rule 的词.',
    parameters
  )

  return new ToolDefinition(func)
}

function createEnglishQuizToolConfig(): ToolConfig {
  return new ToolConfig(
    ENGLISH_QUIZ_TOOL_ID,
    '英语趣味题',
    '英语听说读写互动题: 听音选词/看图选词/自然拼读/句型填空/跟读/字母描红/单词默写, 答对自动记星。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    ENGLISH_QUIZ_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}


// ===== number_puzzle 工具 =====
// 数字华容道游戏工具：让小星老师以互动卡片形式给小朋友出数字滑块谜题。
// 小朋友通过拖动/点击数字方块将乱序数字排列成正确顺序。
// 交互由前端 NumberPuzzleCard 组件处理（卡片按 difficulty 自行洗牌），与 math_quiz/english_quiz 模式类似。
// 历史会话里的 legacy 工具名是 huarongdao, 由 ToolExecutionService 分发层兼容。

interface NumberPuzzleArgs {
  difficulty: number
}

class NumberPuzzleExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // number_puzzle 工具的交互由前端 NumberPuzzleCard 组件处理。
    // 后端由 ToolExecutionService.handleNumberPuzzle 拦截处理。
    // 如果工具被直接调用（没有前端交互），返回提示信息。
    try {
      const params = JSON.parse(_args) as NumberPuzzleArgs
      const difficulty = Math.max(1, Math.min(5, params.difficulty ?? 1))
      // 简单预校验:返回提示让 AI 引导用户使用前端卡片
      return JSON.stringify({
        difficulty: difficulty,
        grid_size: difficulty === 1 ? '3×3' : `${difficulty}×${difficulty}`,
        answered: false,
        hint: '谜题已生成,请小朋友在卡片里拖动数字方块复原顺序。'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`number_puzzle error: ${JSON.stringify(error)}`))
    }
  }
}

function createNumberPuzzleToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "difficulty": {
        "type": "number",
        "description": "难度等级 2-5 推荐使用(1 为兜底,实际映射到 3×3)。2 = 幼儿 · 2×2(3 数字), 3 = 简单 · 3×3(8 数字), 4 = 进阶 · 4×4(15 数字), 5 = 挑战 · 5×5(24 数字)。根据 child_profile 中 logic_thinking 和 observation 的 level 选择合适难度。",
        "enum": [1, 2, 3, 4, 5]
      }
    },
    "required": ["difficulty"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    NUMBER_PUZZLE_TOOL_ID,
    'Present a number sliding puzzle (数字华容道) to the child as an interactive game. A grid of numbered tiles is shuffled, and the child slides tiles into the empty space to arrange them in order. Difficulty directly maps to grid size: 1=3×3 (fallback, 8 numbers), 2=2×2 (toddler, 3 numbers), 3=3×3 (easy, 8 numbers), 4=4×4 (intermediate, 15 numbers), 5=5×5 (challenging, 24 numbers). Prefer difficulty 2-5 based on the child\'s logic_thinking and observation levels from child_profile. After completion or giving up, you receive result (moves, time, completed). Then call child_profile update to record logic_thinking, observation, and spatial_reasoning based on performance.',
    parameters
  )

  return new ToolDefinition(func)
}

function createNumberPuzzleToolConfig(): ToolConfig {
  return new ToolConfig(
    NUMBER_PUZZLE_TOOL_ID,
    '数字华容道',
    '以互动卡片形式给小朋友出数字滑块谜题, 小朋友拖动数字方块将乱序数字排列成正确顺序。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    NUMBER_PUZZLE_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}


// ===== maze 工具 =====
// 走迷宫互动工具：让孩子在网格迷宫里点击相邻格子走出，锻炼方向感 + 路径规划 + 死胡同识别。
// 交互由前端 MazeCard 组件处理，与 number_puzzle/categorization 模式类似。
// 后端由 ToolExecutionService.handleMaze 拦截处理迷宫生成逻辑。

interface MazeArgs {
  difficulty: number
}

class MazeExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // maze 工具的交互由前端 MazeCard 组件处理。
    // 后端由 ToolExecutionService.handleMaze 拦截处理迷宫生成逻辑。
    // 如果工具被直接调用（没有前端交互），返回提示信息。
    try {
      const params = JSON.parse(_args) as MazeArgs
      const difficulty = Math.max(1, Math.min(4, params.difficulty ?? 1))
      // 简单预校验:返回提示让 AI 引导用户使用前端卡片
      const gridLabel: string = difficulty === 1 ? '9×9'
        : (difficulty === 2 ? '11×11' : (difficulty === 3 ? '13×13' : '15×15'))
      return JSON.stringify({
        difficulty: difficulty,
        grid_size: gridLabel,
        answered: false,
        hint: '迷宫已生成,请小朋友在卡片里点击相邻格子走出。'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`maze error: ${JSON.stringify(error)}`))
    }
  }
}

function createMazeToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "difficulty": {
        "type": "integer",
        "description": "难度级别:1 = 简单 9×9(适合 5 岁,81 格,3 根胡萝卜,2 个道具+1 个宝箱),2 = 进阶 11×11(适合 6-7 岁,121 格,4 根胡萝卜,3 个道具+2 个宝箱),3 = 挑战 13×13(适合 7-8 岁,169 格,5 根胡萝卜,4 个道具+2 个宝箱+一对传送门),4 = 大师 15×15(适合 8 岁以上,225 格,6 根胡萝卜,5 个道具+3 个宝箱+一对传送门)。道具越大的迷宫越多。建议初次使用从 1 开始,根据 child_profile 中 spatial_reasoning 的 level 选择。",
        "enum": [1, 2, 3, 4]
      }
    },
    "required": ["difficulty"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    MAZE_TOOL_ID,
    'Present a maze (走迷宫) to the child as an interactive game. A grid maze is generated with paths and walls; the child taps adjacent cells or swipes to move a rabbit from the start (top-left) to a house (bottom-right). Difficulty maps to grid size: 1=9×9 (easy, 81 cells), 2=11×11 (intermediate, 121 cells), 3=13×13 (challenging, 169 cells), 4=15×15 (master, 225 cells). Power-ups (❄ freeze timer / 🧭 show correct path) and treasure chests scale with difficulty, from 2 power-ups + 1 chest at easy up to 5 power-ups + 3 chests at master; hidden stars sit in dead-ends, and difficulties 3-4 also have a pair of portals that teleport the player. Prefer difficulty 1-4 based on the child\'s spatial_reasoning level from child_profile. After completion or giving up, you receive result (moves, time, stars collected, rating 1-3, completed). Then call child_profile update to record spatial_reasoning based on performance.',
    parameters
  )

  return new ToolDefinition(func)
}

function createMazeToolConfig(): ToolConfig {
  return new ToolConfig(
    MAZE_TOOL_ID,
    '走迷宫',
    '以互动卡片形式给小朋友出网格迷宫,孩子点击相邻格子走出迷宫,锻炼方向感 + 路径规划 + 死胡同识别。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    MAZE_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}

// ===== play_cartoon 工具 =====
// 本地动画片播放：仅 kids_games 可用，家长在「动画片管理」配置片源。
// 交互由 CartoonCard / CartoonPlayerCover 处理, 后端由 ToolExecutionService.handlePlayCartoon 拦截。

interface PlayCartoonArgs {
  video_id: string
}

class PlayCartoonExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    try {
      const params = JSON.parse(_args) as PlayCartoonArgs
      return JSON.stringify({
        video_id: params.video_id !== undefined ? params.video_id : '',
        answered: false,
        hint: '请在卡片里点播放。'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`play_cartoon error: ${JSON.stringify(error)}`))
    }
  }
}

function createPlayCartoonToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "video_id": {
        "type": "string",
        "description": "动画片 id，必须精确取自 system prompt 末尾「本地动画片库」段（形如 ct_xxx）。不要自己编。"
      }
    },
    "required": ["video_id"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    PLAY_CARTOON_TOOL_ID,
    '播放本地动画片库中的一集给孩子看。仅当孩子明确说想看动画片或点名想看某部动画时调用；不要主动建议看动画。一次只播一集，播完后等孩子说「还想看」再调用下一集。video_id 必须精确取自 system prompt 末尾「本地动画片库」段。',
    parameters
  )

  return new ToolDefinition(func)
}

function createPlayCartoonToolConfig(): ToolConfig {
  return new ToolConfig(
    PLAY_CARTOON_TOOL_ID,
    '看动画片',
    '播放本地动画片库中的一集，仅孩子主动提出时使用；单次 20 分钟 / 每天 60 分钟硬闸。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    PLAY_CARTOON_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}

// ===== sudoku 工具 =====
// 数独互动工具: 让孩子在 4×4 / 6×6 / 9×9 网格里填数字, 锻炼逻辑推理 + 空间规则意识。
// 交互由前端 SudokuCard 组件处理, 与 number_puzzle/categorization/maze 模式类似。
// 后端由 ToolExecutionService.handleSudoku 拦截, 在 pending 状态下让卡片显示「生成中」,
// 后台异步调用 utils/SudokuGenerator 生成盘面后注入 toolCall.arguments。

interface SudokuArgs {
  difficulty: number
}

class SudokuExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // sudoku 工具的交互由前端 SudokuCard 组件处理。
    // 后端由 ToolExecutionService.handleSudoku 拦截处理生成逻辑。
    // 如果工具被直接调用 (没有前端交互), 返回提示信息。
    try {
      const params = JSON.parse(_args) as SudokuArgs
      const difficulty = Math.max(1, Math.min(5, params.difficulty ?? 1))
      return JSON.stringify({
        difficulty: difficulty,
        grid_size: difficulty === 1 ? '4×4' : (difficulty === 2 ? '6×6' : '9×9'),
        answered: false,
        hint: '数独已生成,请小朋友在卡片里填满数字。'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`sudoku error: ${JSON.stringify(error)}`))
    }
  }
}

function createSudokuToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "difficulty": {
        "type": "integer",
        "description": "难度级别:1 = 4×4 (2×2 盒, 适合 5 岁, 6-8 个已知),2 = 6×6 (2×3 盒, 适合 6 岁, 18-22 个已知),3 = 9×9 简单 (3×3 盒, 适合 7 岁+, 40-45 个已知),4 = 9×9 中等 (30-34 个已知),5 = 9×9 挑战 (24-28 个已知, 适合数独熟练的孩子)。按 child_profile 中 logic_thinking / spatial_reasoning 的 level 选难度。",
        "enum": [1, 2, 3, 4, 5]
      }
    },
    "required": ["difficulty"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    SUDOKU_TOOL_ID,
    'Present a Sudoku (数独) puzzle to the child as an interactive game. A grid of size 4×4 / 6×6 / 9×9 is generated with sub-boxes (2×2 / 2×3 / 3×3) and some cells pre-filled. The child taps an empty cell then a digit on the number pad to fill it. Soft live validation highlights row/column/box conflicts in red (rule-level, never revealing the hidden solution). Difficulty 1=4×4 (5y), 2=6×6 (6y), 3=9×9 easy (7y+), 4=9×9 medium, 5=9×9 hard. Pick by the child\'s logic_thinking / spatial_reasoning level from child_profile. After completion or giving up, you receive result (time, mistakes, completed). Then call child_profile update to record logic_thinking / spatial_reasoning based on performance.',
    parameters
  )

  return new ToolDefinition(func)
}

function createSudokuToolConfig(): ToolConfig {
  return new ToolConfig(
    SUDOKU_TOOL_ID,
    '数独',
    '以互动卡片形式给小朋友出数独,孩子在网格里填数字,每行/列/盒内数字不重复,锻炼逻辑推理 + 空间规则意识。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    SUDOKU_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}

// ===== handwriting_practice 工具 =====
// 学写字互动工具：教小朋友写英文字母、数字、基础汉字，通过 Canvas 自由书写，AI 评价。

interface HandwritingPracticeArgs {
  character: string
  type: string
  strokes?: HandwritingPracticeStroke[]
}

interface HandwritingPracticePoint {
  x: number
  y: number
}

interface HandwritingPracticeStroke {
  points: HandwritingPracticePoint[]
  label: string
}

class HandwritingPracticeExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    try {
      const params = JSON.parse(_args) as HandwritingPracticeArgs
      return JSON.stringify({
        character: params.character ?? 'A',
        type: params.type ?? 'letter',
        completed: false,
        stroke_count: 0
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`handwriting_practice error: ${JSON.stringify(error)}`))
    }
  }
}

function createHandwritingPracticeToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "character": {
        "type": "string",
        "description": "The character to practice. For letters use 'A', 'a' etc. For numbers use '5'. For Chinese characters use the single character like 人, 大."
      },
      "type": {
        "type": "string",
        "description": "The type of character: letter for English letters, number for digits, chinese for Chinese characters.",
        "enum": ["letter", "number", "chinese"]
      },
      "strokes": {
        "type": "array",
        "description": "Optional. Stroke order data as array of objects. Each stroke has a points array (ordered polyline of x,y pairs in relative 0-1 coordinates; 2 points for straight strokes, 4-8 sample points for curves, 1 point for dots) and a label string (stroke direction symbol like slash, backslash, dash, pipe, arc, or dot). If omitted, the built-in stroke library will be used for common characters.",
        "items": {
          "type": "object",
          "properties": {
            "points": {
              "type": "array",
              "items": {
                "type": "object",
                "properties": {
                  "x": { "type": "number" },
                  "y": { "type": "number" }
                }
              }
            },
            "label": { "type": "string" }
          }
        }
      }
    },
    "required": ["character", "type"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    HANDWRITING_PRACTICE_TOOL_ID,
    "Launch a handwriting practice activity for the child. The child watches a stroke order demonstration of a character (letter, number, or simple Chinese character), then practices writing it on a blank canvas. After submission, AI vision evaluates the handwriting and gives encouraging feedback. Choose characters appropriate to the child's age and skill level. Start with simple letters (A, B, C) or numbers (1, 2, 3) for beginners.",
    parameters
  )

  return new ToolDefinition(func)
}

function createHandwritingPracticeToolConfig(): ToolConfig {
  return new ToolConfig(
    HANDWRITING_PRACTICE_TOOL_ID,
    '学写字',
    '学写字互动工具, 观看笔顺示范后在 Canvas 上自由书写, AI 识别评价书写成果。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    HANDWRITING_PRACTICE_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}

// ===== categorization 工具 =====
// 分类小管家工具：让小星老师发起分类归纳互动游戏，孩子把物品拖拽/点击到对应的分类桶里，训练分类归纳能力。
// 交互由前端 CategorizationCard 组件处理，后端 ToolExecutionService.handleCategorization 拦截处理记录保存。

interface CategorizationArgs {
  theme: string
  instruction?: string
  difficulty?: number
  bins: Object[]
  items: Object[]
}

class CategorizationExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    try {
      const params = JSON.parse(_args) as CategorizationArgs
      return JSON.stringify({
        theme: params.theme ?? '',
        instruction: params.instruction ?? '',
        difficulty: params.difficulty ?? 0,
        bins: params.bins ?? [],
        items: params.items ?? [],
        completed: false,
        correct_count: 0,
        total_count: 0
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`categorization error: ${JSON.stringify(error)}`))
    }
  }
}

function createCategorizationToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "theme": {
        "type": "string",
        "description": "主题名称，2-12 字。从工具 description 的「主题库」6 大类（动物/食物/自然/生活/认知/学习）里选一个具体主题，避免连续重复同一主题。"
      },
      "instruction": {
        "type": "string",
        "description": "可选，给孩子的开场白，如「帮小动物回家吧！」"
      },
      "why": {
        "type": "string",
        "description": "可选，完成后给孩子的「为什么这样分」讲解，一句话不超过 40 字。如「小鱼住在水里，小鸟在天上飞」。"
      },
      "difficulty": {
        "type": "integer",
        "enum": [1, 2, 3],
        "description": "难度：1=4件2桶，2=6件3桶，3=9件3桶"
      },
      "bins": {
        "type": "array",
        "minItems": 2,
        "maxItems": 3,
        "items": {
          "type": "object",
          "properties": {
            "name": { "type": "string", "description": "桶名（中文）" },
            "emoji": { "type": "string", "description": "桶标识 emoji，可选" }
          },
          "required": ["name"]
        }
      },
      "items": {
        "type": "array",
        "minItems": 4,
        "maxItems": 9,
        "items": {
          "type": "object",
          "properties": {
            "name": { "type": "string" },
            "emoji": { "type": "string" },
            "bin_index": { "type": "integer", "description": "所属桶的索引（从 0 开始）" }
          },
          "required": ["name", "bin_index"]
        }
      }
    },
    "required": ["theme", "bins", "items"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    CATEGORIZATION_TOOL_ID,
    'Present an interactive categorization game to the child. Use this INSTEAD of describing sorting exercises in plain text — plain-text sorting cannot grade answers or update the child\'s categorization skill level, only this tool can.\n\nDISTRIBUTION RULES (CRITICAL — violating these forces a retry and wastes the child\'s turn):\n- difficulty 1: EXACTLY 4 items, 2 bins, distribution MUST be 2/2 (each bin gets 2 items)\n- difficulty 2: EXACTLY 6 items, 3 bins, distribution MUST be 2/2/2 (each bin gets 2 items)\n- difficulty 3: EXACTLY 9 items, 3 bins, distribution MUST be 3/3/3 (each bin gets 3 items)\n- Every bin MUST receive at least 2 items. NEVER assign 0 or 1 items to any bin.\n- Every item.bin_index MUST be in [0, bins.length) and match the bin the item belongs to.\n\nWorked example (difficulty 2, 3 bins, 6 items, 2/2/2 distribution):\nbins: [{"name":"水果"},{"name":"蔬菜"},{"name":"主食"}]\nitems: [\n  {"name":"苹果","bin_index":0},{"name":"香蕉","bin_index":0},\n  {"name":"白菜","bin_index":1},{"name":"萝卜","bin_index":1},\n  {"name":"米饭","bin_index":2},{"name":"面条","bin_index":2}\n]\n\nTheme library — 50 ready-made themes across 6 categories. STRONGLY prefer these themes with the EXACT bin names and item labels listed (exact labels unlock picture icons in the game UI); you may swap 1-2 items for a same-category substitute to fit the child\'s level (labels outside the library simply fall back to emoji/text):\n动物 (Animals):\n- 动物的家: 陆地(大象/狮子/长颈鹿/熊猫/兔子/马) 水里(小鱼/海豚/螃蟹/章鱼/海龟) 天空(小鸟/蝴蝶/蜜蜂)\n- 宠物和野兽: 宠物(小狗/小猫/兔子/小鸟) 野生动物(老虎/狮子/大象/熊猫/猴子/长颈鹿)\n- 大动物和小动物: 大动物(大象/长颈鹿/狮子/老虎/马) 小动物(兔子/小猫/小狗/小鱼/蜜蜂/蝴蝶)\n- 会飞、会游、会跑: 会飞(小鸟/蝴蝶/蜜蜂) 会游(小鱼/海豚/螃蟹/章鱼/海龟) 会跑(小狗/小猫/兔子/大象/狮子/马)\n- 农场动物: 家畜(奶牛/山羊/绵羊/小猪/马) 家禽(公鸡/鸭子/白鹅/小鸡)\n- 森林里的小动物: 森林里(小熊/狼/狐狸/松鼠/小鹿/刺猬/蝙蝠/猫头鹰) 水边(青蛙/蝌蚪/蜗牛/鸭子/海龟/蛇)\n- 海洋动物: 海洋大动物(鲸鱼/鲨鱼/海豚/海龟/海豹) 海洋小动物(章鱼/水母/海星/螃蟹/虾/龙虾/海马/小鱼/金鱼/鳄鱼)\n- 各种各样的鸟: 猛禽(老鹰/猫头鹰) 漂亮的鸟(鹦鹉/孔雀/天鹅/鸵鸟/小鸟)\n- 昆虫小世界: 会飞的虫(蝴蝶/蜜蜂/瓢虫/蜻蜓/萤火虫) 会爬的虫(蚂蚁/蜘蛛/蜗牛/蚯蚓/螳螂)\n- 极地和草原: 极地(企鹅/海豹/鲸鱼) 草原(斑马/长颈鹿/骆驼/犀牛/河马/袋鼠/考拉)\n食物 (Food):\n- 水果和蔬菜: 水果(苹果/香蕉/葡萄/西瓜/草莓/橙子) 蔬菜(白菜/胡萝卜/黄瓜/茄子/玉米/蘑菇)\n- 健康的和零食: 健康食物(苹果/牛奶/鸡蛋/胡萝卜/白菜/蜂蜜) 零食(蛋糕/糖果/冰淇淋/巧克力/饼干/棒棒糖/甜甜圈/布丁/果冻/爆米花)\n- 甜甜的和酸酸的: 甜甜的(西瓜/草莓/葡萄/蛋糕/糖果/冰淇淋) 酸酸的(柠檬/橙子)\n- 主食和配菜: 主食(米饭/面条/面包/玉米) 配菜(白菜/胡萝卜/黄瓜/茄子/蘑菇/鸡蛋)\n- 圆圆的和长长的: 圆圆的(苹果/橙子/西瓜/葡萄/柠檬) 长长的(香蕉/黄瓜/胡萝卜/玉米)\n- 喝的饮料: 凉凉的饮料(牛奶/果汁/可乐/水/酸奶) 热热的饮料(咖啡/茶/汤)\n- 蔬菜大集合: 叶菜(白菜/菠菜/生菜/芹菜/豌豆/海带) 果实和根茎(西红柿/辣椒/胡萝卜/土豆/红薯/洋葱/大蒜/莲藕)\n- 水果大集合: 圆圆的水果(苹果/橙子/西瓜/葡萄/桃子/樱桃) 其他水果(香蕉/菠萝/芒果/猕猴桃/石榴/火龙果/椰子/梨) 坚果(花生/核桃)\n- 早餐和正餐: 早餐(牛奶/鸡蛋/面包/粥/包子) 正餐(米饭/面条/饺子/汤/西兰花)\n- 中餐和西餐: 中餐(饺子/包子/米饭/面条/豆腐/莲藕) 西餐(汉堡/披萨/薯条/热狗/三明治/沙拉/奶酪/黄油/火腿/香肠)\n自然 (Nature):\n- 白天和夜晚: 白天(太阳/云朵/彩虹/风筝/花朵) 夜晚(月亮/星星)\n- 晴天和雨天: 晴天(太阳/太阳镜/帽子/风筝/彩虹) 雨天(雨伞/雨滴/云朵)\n- 冷天和热天: 冷冷的(雪花/雪人/围巾/手套) 暖暖的(太阳/冰淇淋/西瓜/帽子)\n- 春天的和冬天的: 春天(花朵/树叶/彩虹/蝴蝶) 冬天(雪花/雪人/围巾/手套)\n- 天上的和地上的: 天上的(太阳/月亮/星星/云朵/彩虹) 地上的(大树/花朵/树叶/大山)\n- 地球家园: 陆地(大山/森林/沙漠/草地/火山/石头/沙子) 江河湖海(河流/湖泊/大海/海浪) 天空(太阳/月亮/地球/星球/日出/日落)\n- 天气怎么样: 好天气(太阳/云朵/彩虹/风筝) 坏天气(雨滴/闪电/雾/风) 寒冷(雪花/冰块/露水)\n- 植物朋友: 树木(大树/松树/竹子/枫叶) 花草(花朵/树叶/嫩芽/仙人掌/种子)\n生活 (Daily life):\n- 交通工具: 陆地(汽车/公交车/自行车/火车) 水上(轮船/帆船) 天空(飞机/火箭/风筝)\n- 文具和餐具: 文具(铅笔/书本/尺子/橡皮/书包) 餐具(碗/勺子/筷子/杯子)\n- 配饰和衣物: 配饰(帽子/围巾/手套/太阳镜) 衣物(上衣/裙子/裤子/鞋子/袜子)\n- 圆圆的和方方的: 圆圆的(皮球/太阳/西瓜/月亮/苹果) 方方的(书本/尺子/橡皮/面包/书包)\n- 家具和家居: 家具(沙发/椅子/床/桌子/台灯) 小物件(门/窗户/时钟/镜子/扫帚/垃圾桶/钥匙/钱包/手表/项链/戒指)\n- 家用电器: 厨房电器(冰箱/微波炉/水壶/电风扇) 客厅电器(电视/洗衣机/空调/电脑/手机/相机)\n- 乐器: 弹的和拉的(钢琴/吉他/小提琴) 吹的和敲的(笛子/喇叭/鼓)\n- 运动: 球类(足球/篮球/排球/乒乓球/羽毛球/网球) 其他运动(跳绳/滑板/游泳圈)\n- 职业: 保护我们的(医生/护士/警察/消防员) 教我们本领的(老师/厨师/司机/农民/工程师/画家)\n- 更多交通工具: 陆上(出租车/卡车/拖拉机/地铁) 紧急车辆(救护车/消防车/警车) 天上(直升机/热气球)\n- 厨房用品: 锅碗(锅/平底锅/碗/杯子/水壶) 刀叉勺(刀/叉子/勺子/筷子)\n- 玩具: 玩具(泰迪熊/积木/气球/皮球) 户外玩具(风筝/滑板/游泳圈/跳绳)\n认知 (Concepts):\n- 颜色分一分: 红色(苹果/草莓/太阳/彩虹) 黄色(香蕉/玉米/柠檬/蛋糕) 绿色(白菜/黄瓜/树叶/蘑菇)\n- 单数和双数: 单数(1/3/5/7) 双数(2/4/6/8) — item names are the digit characters themselves\n- 软软的硬硬的: 软软的(面包/云朵/围巾) 硬硬的(书本/尺子/铅笔/碗)\n- 大大小小: 大大的(大象/鲸鱼/长颈鹿/犀牛/河马/骆驼) 小小的(老鼠/蚂蚁/蜜蜂/瓢虫/蜗牛/小鸡)\n- 快和慢: 快(兔子/马/小狗/蜻蜓/老鹰) 慢(蜗牛/海龟/考拉/蚯蚓)\n学习 (Academic):\n- 拼音首字母 m p b: m(帽子 m/面条 m/蘑菇 m/米饭 m) p(苹果 p/葡萄 p/皮球 p) b(白菜 b/杯子 b/冰淇淋 b) — keep the trailing letter in every item name\n- 英文首字母 A B C: A(apple 苹果/ant 蚂蚁) B(banana 香蕉/bike 自行车/butterfly 蝴蝶/book 书本) C(car 汽车/cake 蛋糕/cat 小猫/cloud 云朵) — keep the English word prefix in every item name\n- 拼音首字母 d t n l: d(大象 d/蛋糕 d/鸡蛋 d) t(兔子 t/太阳 t/糖果 t) n(奶牛 n/南瓜 n/柠檬 n) l(老虎 l/小鹿 l/骆驼 l) — keep the trailing letter in every item name\n- 英文首字母 D E F: D(duck 鸭子/dog 小狗/deer 小鹿) E(egg 鸡蛋/eagle 老鹰/elephant 大象) F(fish 小鱼/fox 狐狸/frog 青蛙/flower 花朵) — keep the English word prefix in every item name\n- 高和矮: 高高的(长颈鹿/大树/竹子/骆驼) 矮矮的(兔子/蘑菇/小狗/小鸡)\n\nFor EVERY question also set why: ONE warm sentence (max 40 chars) telling the child why the items sort this way, e.g. 「小鱼住在水里，小鸟在天上飞」.\n\nGuidance: pick a fresh theme each round, match difficulty to child_profile.categorization level (level 1-2 = difficulty 1, level 3-4 = difficulty 2, level 5 = difficulty 3), and prefer concrete recognizable items with emoji over abstract concepts.',
    parameters
  )

  return new ToolDefinition(func)
}

function createCategorizationToolConfig(): ToolConfig {
  return new ToolConfig(
    CATEGORIZATION_TOOL_ID,
    '分类小管家',
    '分类归纳互动游戏, 让孩子把物品拖拽或点击到对应的分类桶里, 训练分类与归纳能力。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    CATEGORIZATION_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}


// ===== vertical_math 工具 =====
// 小学竖式闯关工具：两种模式——demo（AI 给出操作数，孩子跟着黑板棋盘逐步走竖式）与
// practice（按运算类型 + 难度出 1–10 道练习题，孩子作答后回传对错计数）。
// 交互由前端 VerticalMathCard 组件处理，后端 ToolExecutionService.handleVerticalMath 拦截处理记录保存。

interface VerticalMathPracticeArgs {
  operation?: string
  difficulty?: number
  count?: number
}

interface VerticalMathPracticeEcho {
  operation: string
  difficulty: number
  count: number
}

interface VerticalMathEchoOutput {
  mode: string
  operation: string
  operand_a: number | null
  operand_b: number | null
  practice: VerticalMathPracticeEcho | null
  completed: boolean
  correct: boolean
}

interface VerticalMathArgs {
  mode?: string
  operation?: string
  operand_a?: number
  operand_b?: number
  practice?: VerticalMathPracticeArgs
}

class VerticalMathExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    try {
      const params = JSON.parse(_args) as VerticalMathArgs
      let practiceEcho: VerticalMathPracticeEcho | null = null
      if (params.practice !== undefined) {
        const echo: VerticalMathPracticeEcho = {
          operation: params.practice.operation ?? 'add',
          difficulty: params.practice.difficulty ?? 1,
          count: params.practice.count ?? 5
        }
        practiceEcho = echo
      }
      const output: VerticalMathEchoOutput = {
        mode: params.mode ?? 'demo',
        operation: params.operation ?? '',
        operand_a: params.operand_a ?? null,
        operand_b: params.operand_b ?? null,
        practice: practiceEcho,
        completed: false,
        correct: false
      }
      return JSON.stringify(output)
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`vertical_math error: ${JSON.stringify(error)}`))
    }
  }
}

function createVerticalMathToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "mode": {
        "type": "string",
        "enum": ["demo", "practice"],
        "description": "卡片模式：demo=竖式演示（逐步走一遍给定的竖式，默认）；practice=竖式练习（出多道题让孩子自己算，答对得星星）。"
      },
      "operation": {
        "type": "string",
        "enum": ["add", "subtract", "multiply", "divide"],
        "description": "运算类型：add=加法、subtract=减法、multiply=乘法、divide=除法。demo 模式必填；practice 模式改用 practice.operation。"
      },
      "operand_a": {
        "type": "integer",
        "minimum": 0,
        "maximum": 99999,
        "description": "第一个数（被加数/被减数/被乘数/被除数），0–99999（万位以内）。demo 模式使用；减法须 a≥b。允许省略让孩子自行填入。"
      },
      "operand_b": {
        "type": "integer",
        "minimum": 0,
        "maximum": 99999,
        "description": "第二个数（加数/减数/乘数/除数），0–99999。乘法乘数须一位数（0–9）、除法除数须一位数（1–9），加减 0–99999。demo 模式使用。允许省略。"
      },
      "practice": {
        "type": "object",
        "properties": {
          "operation": {
            "type": "string",
            "enum": ["add", "subtract", "multiply", "divide"],
            "description": "练习运算类型，默认 add。"
          },
          "difficulty": {
            "type": "integer",
            "minimum": 1,
            "maximum": 3,
            "description": "难度：1=入门（1 位）、2=进阶（2 位）、3=挑战（2–3 位）；乘法出题固定一位数乘数、除法固定一位数除数（全部整除）。默认 1。"
          },
          "count": {
            "type": "integer",
            "minimum": 1,
            "maximum": 10,
            "description": "练习题数量 1–10，默认 5。"
          }
        },
        "description": "practice 模式的出题配置。除法练习全部整除。"
      }
    },
    "required": [],
    "additionalProperties": false
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    VERTICAL_MATH_TOOL_ID,
    '「小学竖式闯关」：竖式计算互动卡片，分两种模式。demo 模式（默认）：给出 operation 和两个操作数（加减 0–99999 且减法 a≥b；乘数须一位数 0–9；除数须一位数 1–9），孩子在黑板棋盘上跟着步骤逐位走完竖式（乘法按"每一位相乘"展开部分积后相加，除法为厂字形长除）。practice 模式：传 mode=「practice」和 practice 配置（operation、difficulty 1–3、count 1–10），卡片自动出多道题让孩子独立计算并统计对错。孩子练习竖式算术时用本工具，INSTEAD of 在纯文本里出竖式题。',
    parameters
  )

  return new ToolDefinition(func)
}

function createVerticalMathToolConfig(): ToolConfig {
  return new ToolConfig(
    VERTICAL_MATH_TOOL_ID,
    '竖式闯关',
    '小学竖式计算互动游戏, 让孩子按位填写加减乘除竖式的每一步计算过程。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    VERTICAL_MATH_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}


// ===== grant_star 工具 =====
// 聊天授星工具：让小星老师在孩子通过聊天答对了问题时（不走 quiz 卡片的领域）主动授予 1 星奖励。
// 纯后端即时执行器，不需要交互卡片或 pending answer。
// 星星记录由 ToolExecutionService 的 post-hook 调用 StarRewardService.recordEvent 完成
// （因为 executor 内部没有 toolCall.id 和 sessionId 上下文）。

interface GrantStarArgs {
  reason: string
}

class GrantStarExecutor implements ToolExecutor {
  async execute(args: string): Promise<string> {
    try {
      const params = JSON.parse(args) as GrantStarArgs
      const reason = (params.reason ?? '').trim()
      if (reason !== 'chat_correct') {
        return JSON.stringify({ stars: 0, error: 'reason must be chat_correct' })
      }
      return JSON.stringify({ stars: 1, reason: reason })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`grant_star error: ${String(error)}`))
    }
  }
}

function createGrantStarToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "reason": {
        "type": "string",
        "description": "授予理由,目前仅支持 chat_correct 表示孩子在聊天中答对了问题"
      }
    },
    "required": ["reason"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    GRANT_STAR_TOOL_ID,
    'Grant a star reward when the child correctly answers a question in casual chat (not via quiz cards). Use this INSTEAD of writing 「给你一颗星」 in plain text — plain-text star grants are fake and do not update the child\'s star total; only this tool can actually record a star. Call this ONLY when the child genuinely answered correctly — for example, they correctly identified an animal, solved a riddle you posed in text, or gave the right answer to a general knowledge question. The reason must be chat_correct. NEVER call this when the child merely asks for stars, begs, whines, or says please — stars are earned by answering correctly, not by asking. Also do NOT use this when the child simply says hi, agrees, or gives a trivially short response.',
    parameters
  )

  return new ToolDefinition(func)
}

function createGrantStarToolConfig(): ToolConfig {
  return new ToolConfig(
    GRANT_STAR_TOOL_ID,
    '聊天授星',
    '孩子在聊天中答对了问题时授予星星奖励, 用于不走互动卡片的教学领域。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    GRANT_STAR_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}


// ===== picture_vocab 工具 =====
// 看图识词工具：出示一张图片让小朋友从 4 个选项中选出对应的英文单词或汉字。
// 图片由 AI 先调 image_generation 生成后传入 image 字段（base64 或 file_path），
// 也可只传 image_prompt 由 handler 调图片生成 API 兜底。
// 交互由前端 PictureVocabCard 组件处理，与 english_quiz 模式类似。

interface PictureVocabArgs {
  mode: string
  image_prompt: string
  correct_answer: string
  options: string[]
  question?: string
  difficulty: number
  skill_key: string
  image?: string
}

class PictureVocabExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // picture_vocab 工具的交互由前端 PictureVocabCard 组件处理。
    // 后台由 ToolExecutionService.handlePictureVocab 拦截处理图片生成/缓存逻辑。
    try {
      const params = JSON.parse(_args) as PictureVocabArgs
      return JSON.stringify({
        answered: false,
        mode: params.mode ?? 'en',
        correct_answer: params.correct_answer ?? '',
        options: params.options ?? [],
        question: params.question ?? '',
        difficulty: params.difficulty ?? 0,
        skill_key: params.skill_key ?? '',
        image: params.image ?? '',
        image_prompt: params.image_prompt ?? ''
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`picture_vocab error: ${JSON.stringify(error)}`))
    }
  }
}

function createPictureVocabToolDefinition(): ToolDefinition {
  const localVocabHint: string = getLocalVocabBilingualPromptHint()
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "mode": {
        "type": "string",
        "enum": ["en", "zh"],
        "description": "识词模式：en=看图选英文单词（options 为英文单词），zh=看图选中文词（options 为完整中文词，如 苹果）。根据教学目标选择，英语课用 en，识字课用 zh。只能从内置本地词库选词（correct_answer 与 4 个选项都必须命中词库），命中时图片直接读本地、无需生成。"
      },
      "image_prompt": {
        "type": "string",
        "description": "Detailed English prompt for generating the image. Should be child-friendly, colorful, and clearly depict a single recognizable object/concept. Required even when the word is in the local bank (the app then prefers the bundled image); it is the fallback for non-local words."
      },
      "image": {
        "type": "string",
        "description": "可选：非本地词可先调 image_generation 并把返回的 base64/file_path 传进来；本地词库命中的词不要调 image_generation，应用会直接使用内置图。未传时 handler 会用 image_prompt 兜底生成。"
      },
      "correct_answer": {
        "type": "string",
        "description": "正确答案。mode=en 时为英文单词（如 apple），mode=zh 时为对应的完整中文词（如 苹果，不要只写单字）。必须使用内置本地词库（命中时图片直接读本地，不生成）—— ${localVocabHint}。必须出现在 options 中，且 4 个选项也必须全部来自本地词库。"
      },
      "options": {
        "type": "array",
        "items": { "type": "string", "minLength": 1 },
        "minItems": 4,
        "maxItems": 4,
        "description": "恰好 4 个选项字符串，必须包含 correct_answer。mode=en 时为 4 个英文单词，mode=zh 时为 4 个完整中文词（如 苹果、香蕉）。distractor 也必须来自本地词库，选取同类或形近词，避免过于明显。"
      },
      "question": {
        "type": "string",
        "description": "可选：给孩子的题目提示语。未传时默认 mode=en 用「What is this?」、mode=zh 用「这是什么？」。"
      },
      "difficulty": {
        "type": "number",
        "description": "Difficulty level 1-5. 1=very easy (common objects like apple/cat), 5=harder (less common or abstract). Base on child profile."
      },
      "skill_key": {
        "type": "string",
        "description": "The child profile skill dimension: mode=en 用 english_vocab，mode=zh 用 chinese_writing。"
      },
      "purpose": {"type": "string", "enum": ["new", "review"], "description": "出题目的。new=考新词或常规巩固(默认);review=显式复习近期学过的词,可绕过同题型冷却但仍受会话间隔限制。复现旧词时必须传 review,缺省视为 new"}
    },
    "required": ["mode", "image_prompt", "correct_answer", "options", "difficulty", "skill_key"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    PICTURE_VOCAB_TOOL_ID,
    'Present a picture vocabulary quiz: show an image and let the child choose the correct English word or Chinese word from 4 options. Use this INSTEAD of plain-text vocabulary questions — plain-text questions cannot grade answers or record stars/skill progress, only this tool can. LOCAL BANK ONLY: correct_answer and all 4 options MUST come from the bundled local word bank — the validator rejects out-of-bank words and asks you to retry. For bank words, do NOT call image_generation; the app reads the bundled image directly (en matches the English word, zh matches the full Chinese label, e.g. 苹果). Set mode to en for English vocabulary or zh for Chinese word recognition. Provide exactly 4 options including the correct_answer, with plausible distractors from the SAME theme. Set difficulty based on the child\'s english_vocab or chinese_writing level from child_profile.',
    parameters
  )

  return new ToolDefinition(func)
}

function createPictureVocabToolConfig(): ToolConfig {
  return new ToolConfig(
    PICTURE_VOCAB_TOOL_ID,
    '看图识词',
    '出示图片让小朋友从 4 个选项中选出对应的英文单词或汉字, 训练词汇识记能力。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    PICTURE_VOCAB_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}


// ===== listening_quiz 工具 =====
// 听力题工具：TTS 朗读一个英文单词/字母，小朋友从 4 个英文选项中选出听到的那个。
// 无图片管线（与 english_quiz 的区别），卡片自动播放一次 + 重播按钮。
// 交互由前端 ListeningQuizCard 组件处理，与 english_quiz 模式类似。

interface ListeningQuizArgs {
  word: string
  question: string
  correct_answer: string
  options: string[]
  difficulty: number
  skill_key: string
  sound_text?: string
}

class ListeningQuizExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // listening_quiz 工具的交互由前端 ListeningQuizCard 组件处理。
    // 后台由 ToolExecutionService.handleListeningQuiz 拦截处理。
    try {
      const params = JSON.parse(_args) as ListeningQuizArgs
      return JSON.stringify({
        answered: false,
        word: params.word ?? '',
        question: params.question ?? '',
        correct_answer: params.correct_answer ?? '',
        options: params.options ?? [],
        difficulty: params.difficulty ?? 0,
        skill_key: params.skill_key ?? 'english_vocab',
        sound_text: params.sound_text ?? ''
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`listening_quiz error: ${JSON.stringify(error)}`))
    }
  }
}

function createListeningQuizToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "word": {
        "type": "string",
        "description": "要朗读给小朋友听的英文单词或字母（TTS 用）。如 apple、cat、字母 b。"
      },
      "sound_text": {
        "type": "string",
        "description": "可选：TTS 实际朗读的文本。缺省用 word。phonics 场景可传读音提示如「b says buh」。"
      },
      "question": {
        "type": "string",
        "description": "给孩子的题目提示语，如「听一听，是哪个单词？」。"
      },
      "correct_answer": {
        "type": "string",
        "description": "正确答案，必须出现在 options 中，且与 word 一致（听词选词）。"
      },
      "options": {
        "type": "array",
        "items": { "type": "string", "minLength": 1 },
        "minItems": 4,
        "maxItems": 4,
        "description": "恰好 4 个英文单词/字母选项，必须包含 correct_answer。distractor 选发音相近或同类词，如 cat/car/cap/can。"
      },
      "difficulty": {
        "type": "number",
        "description": "Difficulty level 1-5. 1=single letters or very common words, 5=longer or similar-sounding words. Base on child profile."
      },
      "skill_key": {
        "type": "string",
        "description": "The child profile skill dimension: 字母听力用 english_alphabet，单词听力用 english_vocab，phonics 辨音用 english_phonics。"
      },
      "purpose": {"type": "string", "enum": ["new", "review"], "description": "出题目的。new=考新词或常规巩固(默认);review=显式复习近期学过的词,可绕过同题型冷却但仍受会话间隔限制。复现旧词时必须传 review,缺省视为 new"}
    },
    "required": ["word", "question", "correct_answer", "options", "difficulty", "skill_key"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    LISTENING_QUIZ_TOOL_ID,
    'Present a listening quiz: the app speaks an English word or letter aloud (via TTS) and the child picks the one they heard from 4 options. Use this INSTEAD of asking the child to read a word in plain text — listening practice trains different skills than reading. The card auto-plays the audio once and offers a replay button; you do NOT need to call any TTS tool yourself. Provide exactly 4 options including the correct_answer (which must equal word), with similar-sounding distractors (cat/car/cap/can). Set skill_key to english_alphabet for letter sounds, english_vocab for words, or english_phonics for phonics discrimination.',
    parameters
  )

  return new ToolDefinition(func)
}

function createListeningQuizToolConfig(): ToolConfig {
  return new ToolConfig(
    LISTENING_QUIZ_TOOL_ID,
    '听力题',
    'TTS 朗读英文单词或字母, 小朋友从 4 个选项中选出听到的那个, 训练英语听力辨音能力。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    LISTENING_QUIZ_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}

// ===== english_roleplay 工具 =====
// 英语小剧场：2D 绘本情景 NPC 对话任务（预置剧本库，6-8 岁，每课 4 轮）。
// 交互由前端 RoleplayCard 组件处理，后台由 ToolExecutionService.handleEnglishRoleplay 拦截。

interface EnglishRoleplayArgs {
  scenario: string
}

class EnglishRoleplayExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // english_roleplay 工具的交互由前端 RoleplayCard 组件处理。
    // 后台由 ToolExecutionService.handleEnglishRoleplay 拦截处理。
    try {
      const params = JSON.parse(_args) as EnglishRoleplayArgs
      return JSON.stringify({
        opened: true,
        scenario: params.scenario ?? 'bakery_breakfast',
        skill_key: 'english_sentence'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`english_roleplay error: ${JSON.stringify(error)}`))
    }
  }
}

function createEnglishRoleplayToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "scenario": {
        "type": "string",
        "enum": ["bakery_breakfast", "restaurant_order", "zoo_visit"],
        "description": "预置剧本 id。bakery_breakfast=面包店买早餐(bread/egg/milk/please, 句型 I want ...); restaurant_order=餐厅点餐(hamburger/orange juice/please, 句型 I want ...); zoo_visit=去动物园(panda/tiger/monkey/banana, 句型 I want to see ...)。按孩子当前想练的主题选一个。"
      }
    },
    "required": ["scenario"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    ENGLISH_ROLEPLAY_TOOL_ID,
    'Open 英语小剧场 (English Mini Theater): a 2D picture-book role-play with a preset 4-round NPC dialogue for ages 6-8. The child answers each NPC line by tapping a full sentence or arranging word chips into a sentence; the card handles TTS with slow replay, gentle recast retries, 3-tier hints and awards 1-3 stars on completion. Use this INSTEAD of inventing a plain-text dialogue or asking the child to read a sentence in chat when practicing everyday spoken English (ordering food, shopping, asking to see animals, etc.). Pick one scenario id: bakery_breakfast (bread / egg / milk / please, frame 「I want ...」), restaurant_order (hamburger / orange juice / please, frame 「I want ...」), zoo_visit (panda / tiger / monkey / banana, frame 「I want to see ...」). One call runs the whole 4-round scene (about 3-5 minutes) and returns a receipt with completed, first_try_correct, hints_used, stars, sentences and target_words. Do NOT award extra stars for the same scene; after the receipt, follow up with english_quiz read_aloud on 2-3 target words if the child wants more practice.',
    parameters
  )

  return new ToolDefinition(func)
}

function createEnglishRoleplayToolConfig(): ToolConfig {
  return new ToolConfig(
    ENGLISH_ROLEPLAY_TOOL_ID,
    '英语小剧场',
    '2D 绘本情景 NPC 对话任务(6-8 岁): 4 轮点选句子/词块排句, 自带 TTS、重述纠错、三级提示, 完成授 1-3 星。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    ENGLISH_ROLEPLAY_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}


// ===== pinyin_quiz 工具 =====
// 拼音题工具：给小朋友看一个汉字，从 4 个带调拼音中选出正确读音（字→拼音单向）。
// 汉字必须在 PinyinData 字典内（字典是标准答案键），字典外字符预校验直接拒绝。
// 交互由前端 PinyinQuizCard 组件处理。

interface PinyinQuizArgs {
  character: string
  question?: string
  correct_answer: string
  options: string[]
  difficulty: number
  skill_key: string
}

class PinyinQuizExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // pinyin_quiz 工具的交互由前端 PinyinQuizCard 组件处理。
    // 后台由 ToolExecutionService.handlePinyinQuiz 拦截处理。
    try {
      const params = JSON.parse(_args) as PinyinQuizArgs
      return JSON.stringify({
        answered: false,
        character: params.character ?? '',
        question: params.question ?? '',
        correct_answer: params.correct_answer ?? '',
        options: params.options ?? [],
        difficulty: params.difficulty ?? 0,
        skill_key: 'pinyin'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`pinyin_quiz error: ${JSON.stringify(error)}`))
    }
  }
}

function createPinyinQuizToolDefinition(): ToolDefinition {
  const supportedChars = getPinyinCharsJoined()
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "character": {
        "type": "string",
        "description": "要考的汉字，必须是单个汉字且在支持字表内：${supportedChars}。字典外字符会被拒绝。"
      },
      "question": {
        "type": "string",
        "description": "可选：给孩子的题目提示语。缺省用「这个字怎么读？」。"
      },
      "correct_answer": {
        "type": "string",
        "description": "正确拼音（带声调），如「shān」。必须与字典读音一致且出现在 options 中。"
      },
      "options": {
        "type": "array",
        "items": { "type": "string", "minLength": 1 },
        "minItems": 4,
        "maxItems": 4,
        "description": "恰好 4 个带调拼音选项，互不相同，必须包含 correct_answer。distractor 选形近字或韵母相近的读音，如 山 shān 配 shǎn/shàn/sān。"
      },
      "difficulty": {
        "type": "number",
        "description": "Difficulty 1-3. 1=声母韵母差异明显，3=仅声调不同。"
      },
      "skill_key": {
        "type": "string",
        "description": "固定填 pinyin。"
      },
      "purpose": {"type": "string", "enum": ["new", "review"], "description": "出题目的。new=考新词或常规巩固(默认);review=显式复习近期学过的词,可绕过同题型冷却但仍受会话间隔限制。复现旧词时必须传 review,缺省视为 new"}
    },
    "required": ["character", "correct_answer", "options", "difficulty", "skill_key"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    PINYIN_QUIZ_TOOL_ID,
    'Present a Chinese pinyin quiz: show the child a single Chinese character and they pick the correct pinyin reading (with tone marks) from 4 options. Use this INSTEAD of asking the child to read pinyin in plain text. The character MUST come from the supported char list in the character parameter description. distractors should be similar-looking or similar-sounding pinyin. skill_key is always pinyin.',
    parameters
  )

  return new ToolDefinition(func)
}

function createPinyinQuizToolConfig(): ToolConfig {
  return new ToolConfig(
    PINYIN_QUIZ_TOOL_ID,
    '拼音题',
    '给小朋友看一个汉字, 从 4 个带调拼音中选出正确读音, 训练拼音认读能力。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    PINYIN_QUIZ_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}


// ===== matching_pairs 工具 =====
// 连一连配对游戏：左列右列各 4-5 项，孩子先点左边再点右边配对。
// 训练观察力 (observation)。纯点击交互 (无拖拽), 洗牌在卡片端种子化完成。
// 交互由前端 MatchingPairsCard 组件处理。

interface MatchingPairsArgs {
  theme: string
  instruction?: string
  left_label?: string
  right_label?: string
  pairs: MatchingPairsPairArg[]
  difficulty: number
  skill_key: string
}

interface MatchingPairsPairArg {
  left: string
  right: string
  left_emoji?: string
  right_emoji?: string
}

class MatchingPairsExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // matching_pairs 工具的交互由前端 MatchingPairsCard 组件处理。
    // 后台由 ToolExecutionService.handleMatchingPairs 拦截处理。
    try {
      const params = JSON.parse(_args) as MatchingPairsArgs
      return JSON.stringify({
        answered: false,
        theme: params.theme ?? '',
        instruction: params.instruction ?? '',
        left_label: params.left_label ?? '',
        right_label: params.right_label ?? '',
        pairs: params.pairs ?? [],
        difficulty: params.difficulty ?? 0,
        skill_key: 'observation'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`matching_pairs error: ${JSON.stringify(error)}`))
    }
  }
}

function createMatchingPairsToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "theme": {
        "type": "string",
        "description": "配对主题, 如「动物和它的家」「字和拼音」「表情和名字」。"
      },
      "instruction": {
        "type": "string",
        "description": "可选：给孩子的玩法说明。缺省用「把左边和右边配成一对吧！」。"
      },
      "left_label": {
        "type": "string",
        "description": "左列的列头文字, 如「动物」「汉字」。"
      },
      "right_label": {
        "type": "string",
        "description": "右列的列头文字, 如「它的家」「拼音」。"
      },
      "pairs": {
        "type": "array",
        "minItems": 4,
        "maxItems": 5,
        "description": "4-5 个配对对象, 每个 {left, right, left_emoji?, right_emoji?}。left 与 left 之间、right 与 right 之间不能重复 (重复使配对歧义)。emoji 可选, 传了会在按钮上显示。",
        "items": {
          "type": "object",
          "properties": {
            "left": { "type": "string", "minLength": 1 },
            "right": { "type": "string", "minLength": 1 },
            "left_emoji": { "type": "string" },
            "right_emoji": { "type": "string" }
          },
          "required": ["left", "right"]
        }
      },
      "difficulty": {
        "type": "number",
        "description": "Difficulty 1-3. 1=4 对且配对明显, 2=5 对, 3=5 对且语义距离近 (易混淆)。"
      },
      "skill_key": {
        "type": "string",
        "description": "固定填 observation。"
      }
    },
    "required": ["theme", "pairs", "difficulty", "skill_key"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    MATCHING_PAIRS_TOOL_ID,
    'Present a matching pairs game (连一连): show two columns of 4-5 items each and the child taps one item on the left then one on the right to form pairs (e.g. animal to its home, character to its pinyin, emoji to its name). Use this INSTEAD of listing matching pairs in plain text — the child needs interactive practice. Provide 4-5 pairs; left values must be unique among themselves and right values too, otherwise pairing is ambiguous. skill_key is always observation.',
    parameters
  )

  return new ToolDefinition(func)
}

function createMatchingPairsToolConfig(): ToolConfig {
  return new ToolConfig(
    MATCHING_PAIRS_TOOL_ID,
    '连一连',
    '左列右列各 4-5 项, 小朋友先点左边再点右边配对, 训练观察与配对能力。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    MATCHING_PAIRS_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}


// ===== memory_match 工具 =====
// 记忆翻牌（2026-10-05）：宝石主题翻牌配对小游戏, 参考 docs/open-close-game.html 原型。
// 孩子先看短暂预览记住宝石位置, 再两张两张翻开配对; 步数越少评级越高 (1-3 星)。
// 交互由前端 MemoryMatchCard 组件处理, 后端由 ToolExecutionService.handleMemoryMatch 拦截。
// 牌面布局由卡片在 aboutToAppear 内随机生成, 不经 handler 注入（镜像 number_puzzle 模式）。

interface MemoryMatchArgs {
  difficulty: number
}

class MemoryMatchExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // memory_match 工具的交互由前端 MemoryMatchCard 组件处理。
    // 后端由 ToolExecutionService.handleMemoryMatch 拦截处理。
    // 如果工具被直接调用 (没有前端交互), 返回提示信息。
    try {
      const params = JSON.parse(_args) as MemoryMatchArgs
      const difficulty = Math.max(1, Math.min(5, params.difficulty ?? 1))
      return JSON.stringify({
        difficulty: difficulty,
        grid_size: difficulty === 1 ? '3×2' : (difficulty === 2 ? '4×3' : (difficulty === 3 ? '4×4' : (difficulty === 4 ? '5×4' : '6×4'))),
        answered: false,
        hint: '记忆翻牌已生成,请小朋友在卡片里先记住位置,再两张两张配对。'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`memory_match error: ${JSON.stringify(error)}`))
    }
  }
}

function createMemoryMatchToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "difficulty": {
        "type": "integer",
        "description": "难度级别:1 = 见习 3×2(6 张牌 3 对,预览 2.5 秒,适合 5 岁),2 = 学徒 4×3(12 张牌 6 对,预览 2.2 秒),3 = 行家 4×4(16 张牌 8 对,预览 2 秒),4 = 大师 5×4(20 张牌 10 对,预览 1.6 秒),5 = 宗师 6×4(24 张牌 12 对,预览 1.2 秒,适合 7-8 岁)。按 child_profile 中 observation / spatial_reasoning 的 level 选择,初次使用从 1 开始。",
        "enum": [1, 2, 3, 4, 5]
      }
    },
    "required": ["difficulty"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    MEMORY_MATCH_TOOL_ID,
    'Present a memory match game (记忆翻牌) to the child as an interactive game. A grid of face-down cards is dealt; a short preview shows all cards face up first, then they flip back down and the child flips two cards per move to find matching pairs. Card faces are drawn from a random educational theme each round: food / shapes / letters / numbers / colors, to reinforce basic vocabulary and observation. Fewer moves earn a better rating (1-3 stars). Difficulty maps to board size and preview time: 1=3×2 (3 pairs, 2.5s preview, 5y), 2=4×3 (6 pairs, 2.2s), 3=4×4 (8 pairs, 2.0s), 4=5×4 (10 pairs, 1.6s), 5=6×4 (12 pairs, 1.2s, 7-8y). Pick difficulty 1-5 by the child\'s observation / spatial_reasoning level from child_profile. After completion or giving up, you receive result (move_count, time_seconds, rating 1-3, completed). Then call child_profile update to record observation / spatial_reasoning based on performance.',
    parameters
  )

  return new ToolDefinition(func)
}

function createMemoryMatchToolConfig(): ToolConfig {
  return new ToolConfig(
    MEMORY_MATCH_TOOL_ID,
    '记忆翻牌',
    '宝石主题翻牌配对:先看预览记住位置,再两张两张翻开配对,锻炼观察力与短时记忆。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    MEMORY_MATCH_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}


// ===== snake_game 工具 =====
// 贪吃蛇（2026-10-06, 2026-10-22 目标果子制改版）：经典贪吃蛇小游戏, 参考 docs/tanshishe.html 原型。
// 16×16 网格, 方向键/屏幕按钮/手指滑动三种方式控制; 红苹果 +连击分且变长, 金色星星限时出现值
// 5×连击分。硬墙模式: 撞到边界或自己的身体直接结束。难度由老师决定, 每档 = 基础速度 × 目标
// 果子数 (1=慢慢爬·8 颗, 2=正常速·12 颗, 3=飞快·16 颗), 吃满目标果子过关。
// 交互由前端 SnakeCard 组件处理, 后端由 ToolExecutionService.handleSnakeGame 拦截。
// 棋局由卡片内部运行, 不经 handler 注入（镜像 number_puzzle 模式）。

interface SnakeGameArgs {
  difficulty: number
}

class SnakeGameExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // snake_game 工具的交互由前端 SnakeCard 组件处理。
    // 后端由 ToolExecutionService.handleSnakeGame 拦截处理。
    // 如果工具被直接调用 (没有前端交互), 返回提示信息。
    try {
      const params = JSON.parse(_args) as SnakeGameArgs
      const difficulty = Math.max(1, Math.min(3, params.difficulty ?? 1))
      const targetFruits = difficulty === 3 ? 16 : difficulty === 2 ? 12 : 8
      return JSON.stringify({
        difficulty: difficulty,
        grid_size: '16×16',
        target_fruits: targetFruits,
        answered: false,
        hint: '贪吃蛇已生成,请小朋友用方向键/按钮/滑动控制小蛇,吃满目标果子过关,小心别撞墙撞到自己。'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`snake_game error: ${JSON.stringify(error)}`))
    }
  }
}

function createSnakeGameToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "difficulty": {
        "type": "integer",
        "description": "难度级别(由老师决定):1 = 慢慢爬(基础速度慢,吃满 8 颗果子过关,适合 5 岁),2 = 正常速(吃满 12 颗过关,适合 6-7 岁),3 = 飞快(基础速度快,吃满 16 颗过关,适合熟练的孩子)。硬墙模式:撞到四周边界或自己的身体都直接结束。行进速度还会随吃到的果子逐渐加快。按 child_profile 中 logic_thinking / spatial_reasoning 的 level 选择,初次使用从 1 开始。",
        "enum": [1, 2, 3]
      }
    },
    "required": ["difficulty"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    SNAKE_GAME_TOOL_ID,
    'Present the classic snake game (贪吃蛇) to the child as an interactive game. A snake crawls on a 16×16 grid with HARD WALLS: leaving the grid or hitting its own body immediately ends the round. The child steers with on-screen arrow buttons, keyboard arrow keys, or swipes on the board. Eating red apples grows the snake and scores combo points (eating quickly within 2.2 seconds builds a combo multiplier up to ×5); time-limited golden stars are worth 5× combo points. Each difficulty sets BOTH the base speed AND the fruit target the child must reach to win: 1=slow, 8 fruits (5y); 2=normal, 12 fruits (6-7y); 3=fast, 16 fruits. The snake speeds up as fruits are eaten. Pick difficulty 1-3 by the child\'s logic_thinking / spatial_reasoning level from child_profile. After the round (win by reaching the fruit target, or game over) or the child gives up, you receive result (score, apples_eaten, target_fruits, won, gold_stars, best_combo, length, time_seconds, completed). Then call child_profile update to record logic_thinking / spatial_reasoning based on performance.',
    parameters
  )

  return new ToolDefinition(func)
}

function createSnakeGameToolConfig(): ToolConfig {
  return new ToolConfig(
    SNAKE_GAME_TOOL_ID,
    '贪吃蛇',
    '经典贪吃蛇:方向键/按钮/滑动控制小蛇,吃满目标果子过关,硬墙模式。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    SNAKE_GAME_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}


// ===== music_ear 工具 =====
// 音符小耳朵（听觉训练）：自由敲琴热身 + 三种听音练习（听高低 / 复述旋律 / 猜儿歌）。
// 交互由前端 MusicEarCard 组件处理, 后端由 ToolExecutionService.handleMusicEar 拦截。

interface MusicEarArgs {
  drill: string
  difficulty: number
}

class MusicEarExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // music_ear 的交互由前端 MusicEarCard 组件处理。
    // 后端由 ToolExecutionService.handleMusicEar 拦截处理。
    // 如果工具被直接调用 (没有前端交互), 返回提示信息。
    try {
      const params = JSON.parse(_args) as MusicEarArgs
      return JSON.stringify({
        drill: params.drill ?? 'high_low',
        difficulty: params.difficulty ?? 0,
        answered: false,
        hint: '音符小耳朵已准备好,请小朋友先在自由敲琴里按一按,再开始听音练习。'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`music_ear error: ${JSON.stringify(error)}`))
    }
  }
}

function createMusicEarToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "drill": {
        "type": "string",
        "description": "练习类型:high_low = 听两个音判断谁更高(3 级会出现「一样高」);echo = 听 3-5 个音按顺序弹出来;guess_song = 听一小段旋律猜是哪首儿歌。",
        "enum": ["high_low", "echo", "guess_song"]
      },
      "difficulty": {
        "type": "integer",
        "description": "难度:1 = 5 岁(高音程 / 3 音复述 / 3 选 1),2 = 6 岁(2 度音程 / 4 音复述 / 4 选 1),3 = 7 岁(相邻音与同音 / 5 音复述 / 5 选 1)。按 child_profile 的 observation level 选择,初次从 1 开始。",
        "enum": [1, 2, 3]
      }
    },
    "required": ["drill", "difficulty"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    MUSIC_EAR_TOOL_ID,
    'Present an ear-training music game (音符小耳朵) to the child as an interactive card. The card opens on a free-play piano row (six fruit-colored keys) so the child can warm up and learn each key\'s sound. Then the child plays ONE drill of your choosing: high_low = hear two notes and say which is higher (level 3 sometimes plays the SAME note twice); echo = hear 3-5 notes and play them back in order on the keys; guess_song = hear the opening of a nursery rhyme (小星星 / 两只老虎 / 欢乐颂 / 小羊羔 / 划小船 / 小蜜蜂) and pick which song it is. A round is 5 questions; wrong answers get one retry. The child can replay locally without submitting; only 「回消息」 or closing the card reports the best round. Result fields: drill, difficulty, total, correct, first_try_correct, completed, stars (1-3), songs, rounds_played. Pick difficulty 1-3 by the child\'s observation level from child_profile. After completion, call child_profile update to record observation based on performance.',
    parameters
  )

  return new ToolDefinition(func)
}

function createMusicEarToolConfig(): ToolConfig {
  return new ToolConfig(
    MUSIC_EAR_TOOL_ID,
    '音符小耳朵',
    '听音辨高低、复述旋律、猜儿歌,练耳朵的音乐小游戏。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    MUSIC_EAR_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}


// ===== chain_factory 工具 =====
// 连锁反应工厂（因果推理小游戏, kids_games 专属）：
// 工厂预置大半机关链, 孩子只补 2-4 个缺口, 按下开始看球跑完。
// 离散格子确定性递推（非物理引擎）—— 同一摆法永远同一结果, 这是设计要求不是妥协。
// 交互由前端 ChainFactoryCard 组件处理。

interface ChainFactoryArgs {
  difficulty: number
}

class ChainFactoryExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // chain_factory 的交互由前端 ChainFactoryCard 组件处理。
    // 后端由 ToolExecutionService.handleChainFactory 拦截处理。
    // 如果工具被直接调用 (没有前端交互), 返回提示信息。
    try {
      const params = JSON.parse(_args) as ChainFactoryArgs
      return JSON.stringify({
        difficulty: params.difficulty ?? 0,
        answered: false,
        hint: '连锁反应工厂已准备好,请小朋友先看看工厂装好哪些机关,再补上缺口。'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`chain_factory error: ${JSON.stringify(error)}`))
    }
  }
}

function createChainFactoryToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "difficulty": {
        "type": "integer",
        "description": "难度:1 = 5 岁(6×3 棋盘, 1 个缺口, 不限试跑次数, 纯直线或单拐弯),2 = 5-6 岁(2 个缺口, 5 次试跑, 出现「先碰开关门才开」),3 = 6-7 岁(3 个缺口, 3 次试跑, 出现风扇强制转向),4 = 7-8 岁(4 个缺口, 2 次试跑, 风扇+开关+多缺口联合约束)。按 child_profile 的 logic_thinking level 选择,初次从 1 开始。",
        "enum": [1, 2, 3, 4]
      }
    },
    "required": ["difficulty"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    CHAIN_FACTORY_TOOL_ID,
    'Present a chain-reaction puzzle (连锁反应工厂) to the child as an interactive card. The factory already has most of its machine chain built; the child fills only 1-4 empty slots using parts from the tray, then presses start and watches the ball run the whole chain into the basket. This trains cause-and-effect reasoning: the child should predict what happens BEFORE pressing start. Parts include straight track, quarter-turn curve, switch (opens a matching gate when the ball rolls over it), gate (locked until its switch is hit), and fan (always blows the ball in its own arrow direction, ignoring where the ball came from). Difficulty maps to gap count: 1 = 5 years (1 gap, unlimited trials, straight line or one bend), 2 = 5-6 years (2 gaps, 5 trials, introduces switch-then-gate), 3 = 6-7 years (3 gaps, 3 trials, introduces fan), 4 = 7-8 years (4 gaps, 2 trials). The tray always contains a look-alike part that will NOT work, so the child must reason about which shape fits. A preview line shows the already-determined path up to the first unfilled gap. Prefer difficulty 1-4 based on the child logic_thinking level from child_profile. After completion or giving up, you receive result (difficulty, completed, fails, gaps_total, gaps_wrong_first_try, star). Then call child_profile update to record logic_thinking based on performance, with notes about which gaps the child got wrong on the first try.',
    parameters
  )

  return new ToolDefinition(func)
}

function createChainFactoryToolConfig(): ToolConfig {
  return new ToolConfig(
    CHAIN_FACTORY_TOOL_ID,
    '连锁反应工厂',
    '给工厂补上缺口,按下开始看整条机关链跑起来。练因果推理。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    CHAIN_FACTORY_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}

// ===== whack_a_mole 工具 =====
// 开心打地鼠（2026-12-15）：专注力 / 反应力小游戏, kids_games 专属。
// 参考 ~/mygame/dishu/打地鼠.html 的机制：3×3 洞 40-50 秒限时, 打中得分 + 连击奖励 +
// 黄金/钻石/盲盒地鼠 + 彩虹地鼠触发「欢乐时间」（双倍得分 + 加时）; 小刺猬不能点。
// 交互由前端 WhackAMoleCard 组件处理, 后端由 ToolExecutionService.handleWhackAMole 拦截。
// 地鼠刷新完全由卡片内部运行, 不经 handler 注入（镜像 snake_game 模式）。

interface WhackAMoleArgs {
  difficulty: number
}

class WhackAMoleExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // whack_a_mole 的交互由前端 WhackAMoleCard 组件处理。
    // 后端由 ToolExecutionService.handleWhackAMole 拦截处理。
    // 如果工具被直接调用 (没有前端交互), 返回提示信息。
    try {
      const params = JSON.parse(_args) as WhackAMoleArgs
      const difficulty = Math.max(1, Math.min(3, Math.floor(params.difficulty ?? 1)))
      const gameSeconds = difficulty === 1 ? 40 : (difficulty === 2 ? 45 : 50)
      return JSON.stringify({
        difficulty: difficulty,
        game_seconds: gameSeconds,
        max_holes: 9,
        answered: false,
        hint: '打地鼠已准备好,请小朋友看到地鼠冒出来就点它,小刺猬不能点哦。'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`whack_a_mole error: ${JSON.stringify(error)}`))
    }
  }
}

function createWhackAMoleToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "difficulty": {
        "type": "integer",
        "description": "难度级别(由老师决定):1 = 慢慢来(40 秒, 地鼠停留约 1.8 秒, 最多同时 2 只, 适合 5-6 岁),2 = 正常打(45 秒, 停留约 1.45 秒, 最多 3 只, 适合 6-7 岁),3 = 眼疾手快(50 秒, 停留约 1.1 秒, 最多 3 只, 小刺猬更多, 适合 7-8 岁)。点普通地鼠 +10 分, 黄金 +30, 钻石 +50, 盲盒随机 10/40/80, 彩虹 +20 并触发 6 秒欢乐时间(双倍得分+加时 3 秒); 点小刺猬扣 10 分并中断连击; 每连击 5 次额外奖励。完整玩完一局保底 1 星, 得分达到二档 2 星, 三档 3 星。按 child_profile 中 observation / spatial_reasoning 的 level 选择, 初次使用从 1 开始。",
        "enum": [1, 2, 3]
      }
    },
    "required": ["difficulty"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    WHACK_A_MOLE_TOOL_ID,
    'Present a whack-a-mole game (开心打地鼠) to the child as an interactive game. A 3×3 grid of holes pops up cute creatures for 40-50 seconds depending on difficulty: normal moles (+10), golden moles (+30), diamond moles (+50), mystery gift moles (random +10/+40/+80), and rainbow moles (+20 and immediately starts a 6-second HAPPY TIME with double points plus 3 extra seconds). A small hedgehog with red spikes may pop up — it must NOT be tapped (tapping costs 10 points and breaks the combo). Every 5 consecutive hits gives an extra bonus. The child taps the hole to whack; the score shows pops, progress dots show combo. Difficulty: 1=slow for ages 5-6, 2=normal for ages 6-7, 3=fast for ages 7-8. Stars: finishing the round gives at least 1 star, more points give 2 or 3 stars. Pick difficulty 1-3 by the child observation / spatial_reasoning level from child_profile. After the round or if the child gives up, you receive result (difficulty, score, hits, best_combo, hedgehog_hits, happy_times, stars, completed). Then call child_profile update to record observation / spatial_reasoning based on performance.',
    parameters
  )

  return new ToolDefinition(func)
}

function createWhackAMoleToolConfig(): ToolConfig {
  return new ToolConfig(
    WHACK_A_MOLE_TOOL_ID,
    '开心打地鼠',
    '3×3 地鼠洞限时挑战:打地鼠攒连击,彩虹地鼠触发欢乐时间,小刺猬不能点。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    WHACK_A_MOLE_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}

// ===== bubble_shooter 工具 =====
// 泡泡龙（泡泡射击小游戏, kids_games 专属）：
// 7 列蜂窝盘面, 拖盘面瞄准 + 虚线落点 + 小提示; 三连同色消除、悬空掉落;
// 无计时, 20 档难度关卡自动进度; 每通过一关 1 颗星。交互由前端 BubbleShooterCard 组件处理。

interface BubbleShooterArgs {
  difficulty?: number
  learn_mode?: string
}

class BubbleShooterExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // bubble_shooter 的交互由前端 BubbleShooterCard 组件处理。
    // 后端由 ToolExecutionService.handleBubbleShooter 拦截处理。
    try {
      const params = JSON.parse(_args) as BubbleShooterArgs
      return JSON.stringify({
        difficulty: params.difficulty ?? 0,
        learn_mode: params.learn_mode ?? 'off',
        answered: false,
        hint: '泡泡龙已经准备好啦。拖一拖瞄准，按「发射」。'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`bubble_shooter error: ${JSON.stringify(error)}`))
    }
  }
}

function createBubbleShooterToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "difficulty": {
        "type": "integer",
        "description": "可选。正常不要传: 游戏会自动按孩子的存档进度开始。只有家长或老师明确要求直接去某一难度时才传 1-20; 传 0 也等于自动。",
        "minimum": 1,
        "maximum": 20
      },
      "learn_mode": {
        "type": "string",
        "description": "可选。学习模式: off=关闭(默认), colors=颜色, shapes=形状, numbers=数字(1-20), letters=字母(A-Z)。开启后泡泡会显示对应内容，破泡时用语音读出来。",
        "enum": ["off", "colors", "shapes", "numbers", "letters"]
      }
    }
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    BUBBLE_SHOOTER_TOOL_ID,
    'Present a kid-friendly bubble shooter (泡泡龙) as a full-screen interactive game. The child drags on the playfield to aim; a dotted preview line and ghost bubble show exactly where the shot will land. Pressing 发射 fires the bubble, 换泡泡 swaps the current and next bubble, and 小提示 picks a helpful angle. The card also has a music on/off button. There is no timer. The bubble bounces off side walls and sticks in a hexagonal 7-column board. Three or more connected same-color bubbles pop, and bubbles no longer connected to the top fall. Clear all bubbles to win. The board can grow downward; crossing the red danger line or using all bubble shots ends the round. The game has 20 difficulty levels across 4 themed worlds (云朵/森林/海洋/星空), each with 3 fixed levels (60 levels total), and 4 rotating goals: clear all bubbles, rescue 2-3 dragon eggs, clear within the shot budget, or collect 3 star bubbles. Each level has one collectible sticker; the first clear unlocks it and a sticker book is available after a level. World 2 introduces bomb bubbles, world 3 rainbow bubbles, and world 4 ice bubbles: a bomb pops its neighbors when popped, a rainbow clears all bubbles of its color when popped, and an ice bubble must be matched twice (first match breaks the ice). Each level records its clear count and progress persists. A difficulty is completed when all 3 of its levels have been cleared at least once; the next session then starts at the next difficulty. The card normally starts automatically from the saved progress: leave the optional difficulty field out (or pass 0) unless the parent or teacher explicitly asks to jump to a specific difficulty 1-20. Each cleared level awards exactly 1 star; abandoning or failing a level awards 0 stars, so a session with multiple cleared levels awards one star per cleared level. The child can play several rounds in one session; the result arrives when the child presses 玩够了 / 不玩了 or leaves, and includes completed, rounds_won, rounds_played, session_popped, best_stars, shots_left, shots_total, misfires and next_difficulty. Praise a concrete strategy (using the preview line, tapping 小提示, clearing floating bubbles), then update child_profile observation / spatial_reasoning with specific notes.',
    parameters
  )

  return new ToolDefinition(func)
}

function createBubbleShooterToolConfig(): ToolConfig {
  return new ToolConfig(
    BUBBLE_SHOOTER_TOOL_ID,
    '泡泡龙',
    '20 个难度、4 个世界自动进度；清盘/救龙蛋/限发数/收星星四种目标，每关一张贴纸；炸弹、彩虹、冰块逐步出现。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    BUBBLE_SHOOTER_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}

// 机器人编程启蒙（图形化编程迷宫小游戏, 默认助手 + kids_games）：
// 孩子用「前进 / 左转 / 右转 / 重复 N 次」积木拼出程序，让机器人收集宝石走到星星；
// 4 档难度 × 8 关内置关卡，参考解与最优解由单测穷举校验。
// 交互由前端 RobotCoderCard 组件处理，后端由 ToolExecutionService.handleRobotCoder 拦截。

interface RobotCoderArgs {
  difficulty?: number
  theme?: string
}

class RobotCoderExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // robot_coder 的交互由前端 RobotCoderCard 组件处理。
    // 后端由 ToolExecutionService.handleRobotCoder 拦截处理。
    try {
      const validation: RobotCoderArgsValidation = validateRobotCoderArgs(_args)
      if (!validation.ok) {
        return JSON.stringify({
          difficulty: 1,
          theme: 'space',
          answered: false,
          error: validation.error,
          hint: '机器人编程参数无效，请重新调用。'
        })
      }
      return JSON.stringify({
        difficulty: validation.difficulty,
        theme: validation.theme,
        answered: false,
        hint: '机器人编程已准备好，请小朋友拼出指令让机器人走到星星吧。'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`robot_coder error: ${JSON.stringify(error)}`))
    }
  }
}

function createRobotCoderToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "difficulty": {
        "type": "integer",
        "enum": [1, 2, 3, 4],
        "description": "难度:1 = 5 岁(3×3~3×4, 只有前进/转弯, 指令 6 条以内),2 = 5-6 岁(4×4~4×5, 绕墙 + 宝石, 8 条以内),3 = 6-7 岁(4×5~5×5, 开放「重复 N 次」循环),4 = 7-8 岁(5×5~6×6, 预算收紧, 必须用循环)。按 child_profile 的 logic_thinking level 选择, 初次从 1 开始。"
      },
      "theme": {
        "type": "string",
        "enum": ["space", "farm", "kitchen"],
        "description": "视觉主题:space 太空站(默认) / farm 阳光农场 / kitchen 小厨房, 只影响外观不影响题型。"
      }
    },
    "required": ["difficulty"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    ROBOT_CODER_TOOL_ID,
    'Present a kid-friendly robot programming maze (机器人编程) as a full-screen interactive card. The child assembles a program from arrow command tokens: forward, left turn, right turn, and (from difficulty 3) a repeat N times block whose body holds simple commands (no nested loops). Pressing 运行 runs the program step by step; the robot must collect all gems and reach the star. Leaving a wall or the grid shows a gentle hint and resets the robot to the start while keeping the program so the child can debug. The child should debug by themselves: do NOT tell the child the correct program; on failure ask them to observe what went wrong. Difficulty maps to age and concepts: 1 = 5 years (3x3-3x4, forward and turns only, up to 6 command tokens, straight lines and simple turns), 2 = 5-6 years (4x4-4x5, walls and gems, up to 8 tokens), 3 = 6-7 years (4x5-5x5, unlocks the repeat N times loop, straight repeats then loops with turns), 4 = 7-8 years (5x5-6x6, tight budget where a loop is required). Pick difficulty from the child logic_thinking level (considering spatial_reasoning), starting at 1 for a new child. Optional theme is space (default), farm or kitchen and only changes visuals. Each cleared level awards 1-3 stars (3 when solved on the first run with optimal token count, 2 when solved within 2 runs or not optimal, 1 for other clears, 0 when not cleared). The child can play several levels in one session; the result arrives when the child presses 玩够了 or leaves, and includes completed, difficulty, levels_played, levels_cleared, stars_total, best_stars, last_level_id, last_level_stars, last_runs, last_tokens_used, last_optimal_tokens, next_level_id and suggest_next_difficulty. After receiving the result, update child_profile logic_thinking and spatial_reasoning with specific notes, and mention whether to practice loop thinking; if suggest_next_difficulty is higher, suggest moving up.',
    parameters
  )

  return new ToolDefinition(func)
}

function createRobotCoderToolConfig(): ToolConfig {
  return new ToolConfig(
    ROBOT_CODER_TOOL_ID,
    '机器人编程',
    '拼出前进、转弯和重复指令，让机器人收集宝石走到星星，练顺序和循环思维。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    ROBOT_CODER_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}

// ===== hanzi_card 工具 =====
// 汉字小课堂（讲解型）：按六步识字法讲一个汉字——认字→正音→明义→观形（笔顺动画）→组词→练写。
// character 必须在 StrokeOrderData 笔顺字典内（保证米字格笔顺动画可播放）。
// 交互由前端 HanziCard 组件处理。

interface HanziCardArgs {
  character: string
  pinyin: string
  radical: string
  structure: string
  stroke_count: number
  meaning: string
  words: string[]
  sentence: string
  origin?: string
  lookalikes?: HanziCardLookalike[]
  difficulty: number
  skill_key: string
}

interface HanziCardLookalike {
  char: string
  pinyin: string
  note: string
}

class HanziCardExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // hanzi_card 工具的交互由前端 HanziCard 组件处理。
    // 后台由 ToolExecutionService.handleHanziCard 拦截处理。
    try {
      const params = JSON.parse(_args) as HanziCardArgs
      return JSON.stringify({
        answered: false,
        character: params.character ?? '',
        pinyin: params.pinyin ?? '',
        meaning: params.meaning ?? '',
        skill_key: 'chinese_vocab'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`hanzi_card error: ${JSON.stringify(error)}`))
    }
  }
}

function createHanziCardToolDefinition(): ToolDefinition {
  // 用写字表字表而非全量字表：省名用字（冀/皖/赣…）对低年级认字没有教学价值，
  // 放进 schema 只会诱导 AI 挑到孩子用不上的字。
  const supportedChars = getXieziCharsJoined()
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "character": {
        "type": "string",
        "description": "要讲的汉字，必须是单个汉字且在笔顺字表内：${supportedChars}。字典外的字会被拒绝（笔顺动画无法播放）。"
      },
      "pinyin": {
        "type": "string",
        "description": "该字的带调拼音，如「huā」。必须与字典读音一致。"
      },
      "radical": {
        "type": "string",
        "description": "部首，如「艹」。独体字可填「独体字」本身或主要笔画名。"
      },
      "structure": {
        "type": "string",
        "description": "字结构，只能是：独体字 / 上下 / 左右 / 左中右 / 上中下 / 半包围 / 全包围。"
      },
      "stroke_count": {
        "type": "number",
        "description": "笔画数，必须与笔顺字典一致（如「花」是 7 笔）。"
      },
      "meaning": {
        "type": "string",
        "description": "一句话字义，用 6-7 岁孩子能懂的话，如「花是植物开出来的，漂亮又有香味」。"
      },
      "words": {
        "type": "array",
        "items": { "type": "string", "minLength": 1 },
        "minItems": 2,
        "maxItems": 3,
        "description": "2-3 个组词，每个词都必须包含本字，如「花」配「花朵 / 看花 / 花猫」。"
      },
      "sentence": {
        "type": "string",
        "description": "一个例句，必须包含本字，贴近孩子生活，如「春天公园里开满了花」。"
      },
      "origin": {
        "type": "string",
        "description": "可选：字源小故事（象形/会意），1-2 句，如「「木」像一棵树，上面是枝，下面是根」。没有把握就不要填。"
      },
      "lookalikes": {
        "type": "array",
        "items": {
          "type": "object",
          "properties": {
            "char": { "type": "string", "description": "易混字，单个汉字，不能与本字相同。" },
            "pinyin": { "type": "string", "description": "易混字的带调拼音。" },
            "note": { "type": "string", "description": "一句话区分口诀，如「鸟有点，乌没点」。" }
          },
          "required": ["char", "pinyin", "note"]
        },
        "maxItems": 2,
        "description": "可选：易混字对比，最多 2 组（如「午/牛」）。"
      },
      "difficulty": {
        "type": "number",
        "description": "Difficulty 1-3. 1=笔画少笔画少的常见字，3=结构复杂或易混字。"
      },
      "skill_key": {
        "type": "string",
        "description": "固定填 chinese_vocab。"
      }
    },
    "required": ["character", "pinyin", "radical", "structure", "stroke_count", "meaning", "words", "sentence", "difficulty", "skill_key"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    HANZI_CARD_TOOL_ID,
    'Present a hanzi lesson card (汉字小课堂): teach ONE Chinese character with the six-step literacy method — recognize the character, correct pronunciation (pinyin), meaning, stroke-order animation, word-building, and a sample sentence. Use this INSTEAD of explaining a character in plain text — the child needs the interactive card with stroke animation. The character MUST come from the supported char list in the character parameter description. words must all contain the character. skill_key is always chinese_vocab.',
    parameters
  )

  return new ToolDefinition(func)
}

function createHanziCardToolConfig(): ToolConfig {
  return new ToolConfig(
    HANZI_CARD_TOOL_ID,
    '汉字小课堂',
    '按六步识字法讲一个汉字：正音、字义、笔顺动画、组词、例句, 配易混字对比。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    HANZI_CARD_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}


// ===== pinyin_card 工具 =====
// 拼音小课堂（讲解型）：讲一个音节——声母+韵母=音节 拼读公式、四声示范、拼读口诀、易混对比。
// syllable 必须等于 initial+final+调号 的程序拼合结果（防止标调错误）。
// 交互由前端 PinyinCard 组件处理。

interface PinyinCardExample {
  tone: number
  syllable: string
  char: string
  word: string
}

interface PinyinCardContrast {
  a: string
  b: string
  tip: string
}

interface PinyinCardArgs {
  initial: string
  final: string
  tone: number
  syllable: string
  examples: PinyinCardExample[]
  mnemonic: string
  contrast?: PinyinCardContrast[]
  difficulty: number
  skill_key: string
}

class PinyinCardExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // pinyin_card 工具的交互由前端 PinyinCard 组件处理。
    // 后台由 ToolExecutionService.handlePinyinCard 拦截处理。
    try {
      const params = JSON.parse(_args) as PinyinCardArgs
      return JSON.stringify({
        answered: false,
        syllable: params.syllable ?? '',
        mnemonic: params.mnemonic ?? '',
        skill_key: 'pinyin'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`pinyin_card error: ${JSON.stringify(error)}`))
    }
  }
}

function createPinyinCardToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "initial": {
        "type": "string",
        "description": "声母，如「sh」。零声母音节（如「安 ān」）填空字符串。"
      },
      "final": {
        "type": "string",
        "description": "不带调韵母，只用小写字母，如「an」「eng」「iu」。ü 写作 v 或 ü 均可，程序会统一。"
      },
      "tone": {
        "type": "number",
        "description": "声调 0-4：0=轻声，1=一声，2=二声，3=三声，4=四声。"
      },
      "syllable": {
        "type": "string",
        "description": "带调音节，必须等于 声母+带调韵母，如「shān」。调号位置按标调规则（a 优先，其次 o e，iu/ui 标在后）。填错会被拒绝。"
      },
      "examples": {
        "type": "array",
        "items": {
          "type": "object",
          "properties": {
            "tone": { "type": "number", "description": "该示范的声调 0-4。" },
            "syllable": { "type": "string", "description": "该声调下的带调音节，如「shā」。" },
            "char": { "type": "string", "description": "该音节的例字，单个汉字，如「沙」。" },
            "word": { "type": "string", "description": "含例字的常用词，如「沙子」。" }
          },
          "required": ["tone", "syllable", "char", "word"]
        },
        "minItems": 2,
        "maxItems": 5,
        "description": "四声示范，至少 2 条（最好覆盖四个声调），如 shā 沙 / shá 啥 / shǎ 傻 / shà 厦。"
      },
      "mnemonic": {
        "type": "string",
        "description": "拼读或记忆口诀，一句押韵最好，如「sh 加 an，翘舌山山山」。"
      },
      "contrast": {
        "type": "array",
        "items": {
          "type": "object",
          "properties": {
            "a": { "type": "string", "description": "易混音节 A，如「an」。" },
            "b": { "type": "string", "description": "易混音节 B，如「ang」。" },
            "tip": { "type": "string", "description": "一句话区分技巧，如「an 前鼻音，ang 后鼻音，嘴巴张大发 ang」。" }
          },
          "required": ["a", "b", "tip"]
        },
        "maxItems": 2,
        "description": "可选：易混音节对比（an/ang、iu/ui 等），最多 2 组。"
      },
      "difficulty": {
        "type": "number",
        "description": "Difficulty 1-3. 1=单韵母音节，3=复韵母或前后鼻音易混。"
      },
      "skill_key": {
        "type": "string",
        "description": "固定填 pinyin。"
      }
    },
    "required": ["initial", "final", "tone", "syllable", "examples", "mnemonic", "difficulty", "skill_key"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    PINYIN_CARD_TOOL_ID,
    'Present a pinyin lesson card (拼音小课堂): teach ONE syllable with the spelling formula — initial + final = syllable with tone mark, four-tone examples with real characters, a catchy mnemonic, and optional confusable-pairs contrast (an/ang etc). Use this INSTEAD of explaining pinyin in plain text. syllable must equal initial plus toned final exactly. skill_key is always pinyin.',
    parameters
  )

  return new ToolDefinition(func)
}

function createPinyinCardToolConfig(): ToolConfig {
  return new ToolConfig(
    PINYIN_CARD_TOOL_ID,
    '拼音小课堂',
    '讲一个拼音音节: 声母+韵母=音节 拼读公式、四声示范、拼读口诀、易混对比。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    PINYIN_CARD_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}


// ===== picture_talk 工具 =====
// 看图说话（讲解+表达型）：生成一张场景图，孩子看图回答引导问题、用提示词说完整句子。
// 图片经 ImageIndexService 生成缓存（按字面 prompt 键复用）。口语识别走 SpeechRecognitionService。
// 交互由前端 PictureTalkCard 组件处理。

interface PictureTalkQuestion {
  q: string
}

interface PictureTalkArgs {
  image_prompt: string
  scene: string
  questions: PictureTalkQuestion[]
  words: string[]
  sample: string
  difficulty: number
  skill_key: string
}

class PictureTalkExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // picture_talk 工具的交互由前端 PictureTalkCard 组件处理。
    // 后台由 ToolExecutionService.handlePictureTalk 拦截处理。
    try {
      const params = JSON.parse(_args) as PictureTalkArgs
      return JSON.stringify({
        answered: false,
        scene: params.scene ?? '',
        sample: params.sample ?? '',
        skill_key: 'chinese_reading'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`picture_talk error: ${JSON.stringify(error)}`))
    }
  }
}

function createPictureTalkToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "image_prompt": {
        "type": "string",
        "description": "英文单场景图像描述（给图像生成用），如「A little girl feeding a white rabbit in a sunny garden, storybook illustration style」。不超过 500 字符，一个场景不要多个事件。"
      },
      "scene": {
        "type": "string",
        "description": "给孩子看的一句话场景说明（中文），如「看看这幅图：小女孩在花园里」。"
      },
      "questions": {
        "type": "array",
        "items": {
          "type": "object",
          "properties": {
            "q": { "type": "string", "description": "引导问题，围绕 谁 / 在哪里 / 在做什么 / 怎么样，如「图里都有谁呀？」。" }
          },
          "required": ["q"]
        },
        "minItems": 1,
        "maxItems": 3,
        "description": "1-3 个看图引导问题，从简单到开放。"
      },
      "words": {
        "type": "array",
        "items": { "type": "string", "minLength": 1 },
        "minItems": 2,
        "maxItems": 6,
        "description": "3-5 个可用词提示（中文词卡），孩子说句子时可以点选，如「小女孩 / 白兔 / 胡萝卜」。"
      },
      "sample": {
        "type": "string",
        "description": "示范完整句，如「小女孩在花园里喂小白兔吃胡萝卜」。"
      },
      "difficulty": {
        "type": "number",
        "description": "Difficulty 1-3. 1=说一个词，2=说一句完整话，3=说两三句连贯的话。"
      },
      "skill_key": {
        "type": "string",
        "description": "固定填 chinese_reading。"
      }
    },
    "required": ["image_prompt", "scene", "questions", "words", "sample", "difficulty", "skill_key"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    PICTURE_TALK_TOOL_ID,
    'Present a picture-talk card (看图说话): generate ONE scene image, then the child describes it aloud — guided questions (who/where/what/how), word hints they can tap, and a sample sentence. Use this INSTEAD of asking the child to describe a picture in plain text — the child needs the interactive card with voice input. image_prompt must be a single-scene English description. skill_key is always chinese_reading.',
    parameters
  )

  return new ToolDefinition(func)
}

function createPictureTalkToolConfig(): ToolConfig {
  return new ToolConfig(
    PICTURE_TALK_TOOL_ID,
    '看图说话',
    '生成一张场景图, 孩子看图答引导问题、点词卡、开口说完整句。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    PICTURE_TALK_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}


// ===== chinese_quiz 工具 =====
// 语文小练习（练习型路由）：一个工具承载四种 mode——
//   word_build 组词造句（选择题）/ sentence_order 连词成句（词卡排序）/ lookalike 形近字辨析 / antonym 近反义词。
// 设计参考 english_quiz v2 的薄路由模式：mode 解析 → 中文 Card 内分发到各 mode 渲染体。
// 交互由前端 ChineseQuizCard 组件处理。

interface ChineseQuizArgs {
  mode: string
  stem?: string
  character?: string
  words?: string[]
  options?: string[]
  answer: string
  explanation?: string
  difficulty: number
  skill_key: string
}

class ChineseQuizExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // chinese_quiz 工具的交互由前端 ChineseQuizCard 组件处理。
    // 后台由 ToolExecutionService.handleChineseQuiz 拦截处理。
    try {
      const params = JSON.parse(_args) as ChineseQuizArgs
      return JSON.stringify({
        answered: false,
        mode: params.mode ?? '',
        answer: params.answer ?? '',
        skill_key: params.mode === 'sentence_order' ? 'chinese_reading' : 'chinese_vocab'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`chinese_quiz error: ${JSON.stringify(error)}`))
    }
  }
}

function createChineseQuizToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "mode": {
        "type": "string",
        "enum": ["word_build", "sentence_order", "lookalike", "antonym"],
        "description": "题型：word_build=组词造句选择（哪个词能跟本字组词），sentence_order=连词成句（把打乱的词卡排成通顺句），lookalike=形近字辨析（句中空位选正确的字），antonym=近反义词（选出意思相反的词）。"
      },
      "stem": {
        "type": "string",
        "description": "lookalike 必填：含恰好一个 ___ 空位的句子，如「小明中午吃了一___饭」。其他 mode 不填。"
      },
      "character": {
        "type": "string",
        "description": "word_build / antonym 必填：本字，单个汉字，如「花」。lookalike / sentence_order 不填。"
      },
      "words": {
        "type": "array",
        "items": { "type": "string", "minLength": 1 },
        "minItems": 2,
        "maxItems": 6,
        "description": "sentence_order 必填：2-6 个互不相同的打乱词卡（必须是打乱后的顺序，不能就是正确语序），如「花园 / 在 / 里 / 小猫」。其他 mode 不填。"
      },
      "options": {
        "type": "array",
        "items": { "type": "string", "minLength": 1 },
        "minItems": 4,
        "maxItems": 4,
        "description": "word_build / lookalike / antonym 必填：恰好 4 个互不相同的选项，必须包含 answer。lookalike 的选项必须是单个汉字。sentence_order 不填。"
      },
      "answer": {
        "type": "string",
        "description": "正确答案。word_build=能跟本字组词的那个词（必须含本字）；sentence_order=按正确语序拼接的完整句子；lookalike=填入空位的正确单字；antonym=意思相反的词。"
      },
      "explanation": {
        "type": "string",
        "description": "必填：一句给 6-7 岁孩子听的解析（≤40 字），答错后展示。要讲清「为什么是这个」，不是重复答案。例：word_build「花」→「花朵是花开的，'火车'跟花没关系呀」；antonym「大」→「大和小是反过来的，一个多一个少」；lookalike「爬」→「爬山要用脚，'爪'是爪子的爪」。"
      },
      "difficulty": {
        "type": "number",
        "description": "Difficulty 1-3. 1=明显，3=易混。"
      },
      "skill_key": {
        "type": "string",
        "description": "sentence_order 填 chinese_reading，其余填 chinese_vocab。"
      },
      "purpose": {"type": "string", "enum": ["new", "review"], "description": "出题目的。new=考新词或常规巩固(默认);review=显式复习近期学过的词,可绕过同题型冷却但仍受会话间隔限制。复现旧词时必须传 review,缺省视为 new"}
    },
    "required": ["mode", "answer", "explanation", "difficulty", "skill_key"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    CHINESE_QUIZ_TOOL_ID,
    'Present a Chinese practice quiz (语文小练习) in one of four modes: word_build (pick the word that combines with the character), sentence_order (reorder shuffled word cards into a fluent sentence), lookalike (pick the correct single character for the blank in a sentence), antonym (pick the antonym). Use this INSTEAD of asking practice questions in plain text. For sentence_order the words array MUST be shuffled (not the correct order) and answer must be the joined correct sentence. skill_key is chinese_reading for sentence_order, chinese_vocab otherwise.',
    parameters
  )

  return new ToolDefinition(func)
}

function createChineseQuizToolConfig(): ToolConfig {
  return new ToolConfig(
    CHINESE_QUIZ_TOOL_ID,
    '语文小练习',
    '四种语文练习: 组词造句 / 连词成句 / 形近字辨析 / 近反义词。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    CHINESE_QUIZ_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}


// ===== map_card 工具 =====
// 中国地图小课堂（讲解型）：全屏中国地图，孩子点省份看资料卡（名称/简称/行政中心/大区）+ TTS。
// focus_province 可选——本节课围绕某省时传入，地图自动高亮并展示资料。
// 交互由前端 MapCard 组件处理，后台 ToolExecutionService.handleMapCard 拦截。

interface MapCardArgs {
  focus_province?: string
  skill_key: string
}

class MapCardExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // map_card 的交互由前端 MapCard 组件处理。
    // 后台由 ToolExecutionService.handleMapCard 拦截处理。
    try {
      const params = JSON.parse(_args) as MapCardArgs
      return JSON.stringify({
        answered: false,
        focus_province: params.focus_province ?? '',
        skill_key: 'general_social'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`map_card error: ${JSON.stringify(error)}`))
    }
  }
}

function createMapCardToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "focus_province": {
        "type": "string",
        "description": "可选。本次想重点讲的省级行政区常用名，如「山西」。传入后地图自动高亮并展示该省资料。不传则孩子自由探索。"
      },
      "skill_key": {
        "type": "string",
        "enum": ["general_social"],
        "description": "固定传 general_social（地理常识）。"
      }
    },
    "required": ["skill_key"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    MAP_CARD_TOOL_ID,
    'Open the China map lesson card (中国地图小课堂): an interactive map of 34 province-level regions where the child taps provinces to learn names, abbreviations and capitals. Use this INSTEAD of describing geography in plain text. focus_province 是可选参数：当本节课围绕某个省（如讲到家乡、简称、地形）时传入该省常用名。有效省份名列表：北京 天津 河北 山西 内蒙古 辽宁 吉林 黑龙江 上海 江苏 浙江 安徽 福建 江西 山东 河南 湖北 湖南 广东 广西 海南 重庆 四川 贵州 云南 西藏 陕西 甘肃 青海 宁夏 新疆 台湾 香港 澳门。讲解完地图后可用 map_quiz 出题检验。',
    parameters
  )

  return new ToolDefinition(func)
}

function createMapCardToolConfig(): ToolConfig {
  return new ToolConfig(
    MAP_CARD_TOOL_ID,
    '中国地图小课堂',
    '看中国地图认 34 个省级行政区的名字、简称和行政中心，可重点讲一个省。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    MAP_CARD_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}


// ===== map_quiz 工具 =====
// 中国地图出题（练习型）：choice 看高亮省选名称（选项由 App 端生成）/ locate 按名或行政中心点位置 /
// write 手写省名自评。一次调用一道题，AI 控制节奏。
// 交互由前端 MapQuizCard 组件处理，后台 ToolExecutionService.handleMapQuiz 拦截。

interface MapQuizArgs {
  mode: string
  province: string
  clue?: string
  skill_key: string
}

class MapQuizExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // map_quiz 的交互由前端 MapQuizCard 组件处理。
    // 后台由 ToolExecutionService.handleMapQuiz 拦截处理。
    try {
      const params = JSON.parse(_args) as MapQuizArgs
      return JSON.stringify({
        answered: false,
        mode: params.mode ?? '',
        province: params.province ?? '',
        clue: params.clue ?? '',
        skill_key: 'general_social'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`map_quiz error: ${JSON.stringify(error)}`))
    }
  }
}

function createMapQuizToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "mode": {
        "type": "string",
        "enum": ["choice", "locate", "write", "shape", "compare"],
        "description": "题型：choice=看高亮省份选名称（4 个选项，由卡片自动生成，不要自己传选项）；locate=按名称或行政中心在地图上点出该省；write=把高亮省份的名字手写下来（孩子自评）；shape=只给省份轮廓、不给名字，猜是哪个省（练形状记忆）；compare=两省比较（compare 参数决定比面积还是比方位）。"
      },
      "province": {
        "type": "string",
        "description": "目标省份常用名，如「黑龙江」，必须在有效省份列表内。compare 模式下是被比较的第一个省。"
      },
      "province_b": {
        "type": "string",
        "description": "仅 compare 有效：对比的另一个省份常用名，必须与 province 不同。面积题请挑大小差别明显的两个省（卡片会拒绝面积比不到 1.25 的一对），方位题请挑大致正南正北正东正西的相对关系（斜向会被拒绝）。"
      },
      "compare": {
        "type": "string",
        "enum": ["area", "direction"],
        "description": "仅 compare 有效：area=比面积（问「哪个更大」）；direction=比方位（问「X 在 Y 的哪一边」，答案是东南西北之一）。"
      },
      "clue": {
        "type": "string",
        "enum": ["name", "capital"],
        "description": "仅 locate 有效：name=按省名找位置；capital=给行政中心找省份（如「行政中心是哈尔滨的是哪个省」）。其他模式不要传。"
      },
      "skill_key": {
        "type": "string",
        "enum": ["general_social"],
        "description": "固定传 general_social。"
      }
    },
    "required": ["mode", "province", "skill_key"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    MAP_QUIZ_TOOL_ID,
    'Present one China map question (中国地图出题): five modes — choice (pick the highlighted province\'s name from 4 card-generated options), locate (tap the province by name or capital on the map), write (handwrite the province name, child self-judges), shape (guess which province from its bare outline, no name shown), compare (two provinces: compare which is larger, or which side one is on). Use this INSTEAD of asking map questions in plain text. 每次调用只出一道题，由你在对话节奏中选择 mode。choice 的选项由卡片自动生成——严禁在参数中传选项数组。同一省份避免连续重复出同一 mode。compare 需要额外传 province_b 与 compare（area=比面积、direction=比方位）：面积要挑大小差别明显的两个省，方位要挑大致正南正北正东正西的关系，否则卡片会回 should_retry 让你换一对。严禁把答案直接写在题目文字里（locate+capital 模式题干只出现行政中心名）。有效省份名列表：北京 天津 河北 山西 内蒙古 辽宁 吉林 黑龙江 上海 江苏 浙江 安徽 福建 江西 山东 河南 湖北 湖南 广东 广西 海南 重庆 四川 贵州 云南 西藏 陕西 甘肃 青海 宁夏 新疆 台湾 香港 澳门。',
    parameters
  )

  return new ToolDefinition(func)
}

function createMapQuizToolConfig(): ToolConfig {
  return new ToolConfig(
    MAP_QUIZ_TOOL_ID,
    '中国地图出题',
    '出一道中国地图题：看图选名、按名找位置或手写省名。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    MAP_QUIZ_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}


// ===== map_puzzle 工具 =====
// 中国地图拼图（练习型）：一局 3-8 块省份碎片，拖拽或「点碎片再点地图」把省份拼回家。
// mode=district 按大区自动取该区全部省份（华北 5 / 东北 3 / 华东 8 / 华中 3 / 华南 5 / 西南 5 / 西北 5）；
// mode=custom 由 AI 指定 2-8 个省名。棋盘自动聚焦到本局省份的并集区域。
// 交互由前端 MapPuzzleCard 组件处理，后台 ToolExecutionService.handleMapPuzzle 拦截。

interface MapPuzzleArgs {
  mode: string
  region?: string
  provinces?: string[]
  skill_key: string
}

class MapPuzzleExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // map_puzzle 的交互由前端 MapPuzzleCard 组件处理。
    // 后台由 ToolExecutionService.handleMapPuzzle 拦截处理。
    try {
      const params = JSON.parse(_args) as MapPuzzleArgs
      return JSON.stringify({
        answered: false,
        mode: params.mode ?? '',
        region: params.region ?? '',
        provinces: params.provinces ?? [],
        skill_key: 'general_social'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`map_puzzle error: ${JSON.stringify(error)}`))
    }
  }
}

function createMapPuzzleToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "mode": {
        "type": "string",
        "enum": ["district", "custom"],
        "description": "district=按大区开一局（该区全部省份一起拼，块数自动）；custom=自己挑选 2-8 个省开一局（适合复习易错省或做小局）。"
      },
      "region": {
        "type": "string",
        "enum": ["华北", "东北", "华东", "华中", "华南", "西南", "西北"],
        "description": "仅 mode=district 需要：华北 5 块 / 东北 3 块 / 华东 8 块 / 华中 3 块 / 华南 5 块 / 西南 5 块 / 西北 5 块。建议先拼华北、东北、华中（块少、单体大、好上手），再拼华东，西北和西南放最后（新疆、西藏很大，会把同区其他省压得很小）。"
      },
      "provinces": {
        "type": "array",
        "items": { "type": "string" },
        "description": "仅 mode=custom 需要：2-8 个省份常用名，如 [「山西」,「河北」]。不要重复；不要传不属于 34 个省级行政区的名字。"
      },
      "skill_key": {
        "type": "string",
        "enum": ["general_social"],
        "description": "固定传 general_social。"
      }
    },
    "required": ["mode", "skill_key"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    MAP_PUZZLE_TOOL_ID,
    'Start a China map jigsaw (中国地图拼图): the child drags province pieces back onto a blank map, or taps a piece then taps the map. One round = one region (district) or 2-8 chosen provinces (custom). The board auto-zooms to the round\'s provinces. Every correct placement speaks the province name, abbreviation and capital, so this doubles as revision. Use this INSTEAD of asking the child to memorize the map in plain text. 一局结束后再开下一局，不要把同一大区连开两次。拼图不做题目文字描述——地图本身就是题面，严禁在回复里列出答案或省份位置。有效省份名列表：北京 天津 河北 山西 内蒙古 辽宁 吉林 黑龙江 上海 江苏 浙江 安徽 福建 江西 山东 河南 湖北 湖南 广东 广西 海南 重庆 四川 贵州 云南 西藏 陕西 甘肃 青海 宁夏 新疆 台湾 香港 澳门。',
    parameters
  )

  return new ToolDefinition(func)
}

function createMapPuzzleToolConfig(): ToolConfig {
  return new ToolConfig(
    MAP_PUZZLE_TOOL_ID,
    '中国地图拼图',
    '拖动省份碎片拼回地图，按错误次数得 1-3 颗星，拼对时朗读省名/简称/省会。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    MAP_PUZZLE_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}


// ===== room_english 工具 =====
// 3D 英语探索（讲解型）：可 360° 旋转的两层 Open Plan 全屋——厨房、餐厅、客厅、楼梯、主卧、浴室、书房，
// 默认打开全屋户型，55 件家具/物品可点开单词卡（英文 / 音标 / 中文 / 儿童解释 / 例句 / TTS 发音）。
// 参考 open-design 原型 kid-room-3d-english 与 kids-3d-bedrooms-wing。
// 交互由前端 RoomEnglishCard（Web 容器）处理，后台 ToolExecutionService.handleRoomEnglish 拦截。

interface RoomEnglishArgs {
  focus?: string
  words?: string[]
  skill_key: string
}

class RoomEnglishExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // room_english 的交互由前端 RoomEnglishCard 组件处理。
    // 后台由 ToolExecutionService.handleRoomEnglish 拦截处理。
    try {
      const params = JSON.parse(_args) as RoomEnglishArgs
      return JSON.stringify({
        opened: true,
        focus: params.focus ?? 'all',
        words: params.words ?? [],
        skill_key: 'english_vocab'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`room_english error: ${JSON.stringify(error)}`))
    }
  }
}

function createRoomEnglishToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "focus": {
        "type": "string",
        "enum": ["kitchen", "dining", "living", "stairs", "master", "bath", "study", "all"],
        "description": "可选。本次重点探索的区域：kitchen=厨房（13 件物品），dining=餐厅（4 件），living=客厅（14 件），stairs=楼梯与过道（4 件），master=主卧（9 件），bath=浴室（7 件），study=书房（4 件），all=全屋都能逛。传具体分区时卡片会把镜头对准该房间；传 all 或缺省时打开全屋户型。默认 all。"
      },
      "words": {
        "type": "array",
        "items": { "type": "string" },
        "description": "可选。自由探索时本次想重点教的单词 id，最多 8 个（共 55 个），传了会在房间里自动高亮并打开第一个词的单词卡；传 lesson 时必须省略，或与 steps[].id 的集合完全一致（顺序可不同）。合法 id：厨房 bin counter cupboard dishwasher fridge hob hood kitchen_island oven shelf sink stool wall_cabinet；餐厅 dining_chair dining_table plates sideboard；客厅 armchair basket blanket bookcase coffee_table curtain cushion floor_lamp plant rug side_table sofa tv tv_stand；楼梯 pendant_light picture railing stairs；主卧 bed carpet door drawers laundry_basket mirror nightstand table_lamp wardrobe；浴室 bathtub mirror_cabinet radiator shower toilet towel_rail washbasin；书房 cabinet chair computer desk。"
      },
      "lesson": {
        "type": "object",
        "description": "可选。引导式小课脚本：先带逛 3-5 个词，再出一个听词找物任务。不传时保持自由探索。",
        "properties": {
          "steps": {
            "type": "array",
            "minItems": 3,
            "maxItems": 5,
            "description": "3-5 个带逛步骤，顺序即带逛顺序。",
            "items": {
              "type": "object",
              "properties": {
                "id": { "type": "string", "description": "房间物品 id，必须与 words 使用同一套 55 个 id。" },
                "word": { "type": "string", "description": "英文词，非空，最多 32 字，如 sofa / coffee table。" },
                "zh": { "type": "string", "description": "中文，非空，最多 16 字，如 沙发。" },
                "say": { "type": "string", "description": "英文引导句，最多 120 字；缺省用 Look! This is a/an {word}." },
                "say_zh": { "type": "string", "description": "中文引导句，最多 120 字；有则先读中文再读英文。" }
              },
              "required": ["id", "word", "zh"]
            }
          },
          "task": {
            "type": "object",
            "properties": {
              "type": { "type": "string", "enum": ["listen_find"], "description": "任务类型，v1 只支持听词找物。" },
              "targets": {
                "type": "array",
                "items": { "type": "string" },
                "minItems": 3,
                "maxItems": 5,
                "description": "3-5 个目标物品 id，必须是 steps 的子集。"
              },
              "max_attempts": { "type": "integer", "minimum": 1, "maximum": 2, "description": "每个目标允许点错的次数，默认 2。" }
            },
            "required": ["type", "targets"]
          }
        },
        "required": ["steps", "task"]
      },
      "skill_key": {
        "type": "string",
        "enum": ["english_vocab"],
        "description": "固定传 english_vocab（英语词汇）。"
      }
    },
    "required": ["skill_key"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    ROOM_ENGLISH_TOOL_ID,
    'Open the 3D word home (3D Open Plan 全屋英语探索): one rotatable two-storey low-poly house with 55 tappable objects — kitchen (13), dining room (4), living room (14), stairs & hall (4), master bedroom (9), bathroom (7) and study (4), with an all-home overview tab that opens by default and one tab per zone. Tapping an object opens a kid-friendly word card with the English word, phonetic, Chinese meaning, a one-line kid definition, an example sentence and a TTS pronunciation button. Use this INSTEAD of describing furniture in plain text when teaching home/room/furniture vocabulary. Pass words (max 8 ids) for free exploration; when using lesson, omit words or make them exactly the step ids. Pass focus (kitchen, dining, living, stairs, master, bath, study or all) to choose which zone the scene opens on, or to teach one single room. The master bedroom and bathroom are on the second floor; the other rooms are on the ground floor. Pass focus master/bath to open the upper floor. Use lesson for a guided mini-lesson (3-5 words + listen_find task); after the receipt, follow up with english_quiz read_aloud to check and award stars.',
    parameters
  )

  return new ToolDefinition(func)
}

function createRoomEnglishToolConfig(): ToolConfig {
  return new ToolConfig(
    ROOM_ENGLISH_TOOL_ID,
    '3D 房间英语探索',
    '走进 Open Plan 两层全屋——厨房、餐厅、客厅、楼梯、主卧、浴室和书房，点家具听英文发音、看单词卡，认识 55 个家居单词。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    ROOM_ENGLISH_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}


// ===== city_english 工具 =====
// 3D 小城市英语探索（讲解型）：120m × 90m 的低多边形城市——一条东西向主街、四个街区、河流与中央广场，
// 50 个可点击对象（地点 12 / 交通 10 / 街道 9 / 人物 8 / 自然 8 / 动物 3）可点开单词卡
// （英文 / 音标 / 中文 / 儿童解释 / 例句 / TTS 发音），支持 5 个分区镜头。
// 参考 open-design 原型 word-city。
// 交互由前端 CityEnglishCard（Web 容器）处理，后台 ToolExecutionService.handleCityEnglish 拦截。

interface CityEnglishArgs {
  focus?: string
  words?: string[]
  skill_key: string
}

class CityEnglishExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // city_english 的交互由前端 CityEnglishCard 组件处理。
    // 后台由 ToolExecutionService.handleCityEnglish 拦截处理。
    try {
      const params = JSON.parse(_args) as CityEnglishArgs
      return JSON.stringify({
        opened: true,
        focus: params.focus ?? 'overview',
        words: params.words ?? [],
        skill_key: 'english_vocab'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`city_english error: ${JSON.stringify(error)}`))
    }
  }
}

function createCityEnglishToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "focus": {
        "type": "string",
        "enum": ["overview", "main_street", "school_zone", "park_zone", "hospital_zone"],
        "description": "可选。本次重点探索的区域：overview=全城 3/4 全景（默认），main_street=商业街（超市 / 面包店 / 咖啡馆 / 邮局 / 电影院 / 公交站），school_zone=学校区（学校 / 图书馆 / 校门斑马线），park_zone=公园区（公园 / 池塘 / 游乐场 / 小桥），hospital_zone=医院区（医院 / 消防站 / 救护车）。"
      },
      "words": {
        "type": "array",
        "items": { "type": "string" },
        "description": "可选。本次想重点教的单词 id，最多 8 个，传了会在城市里自动高亮并打开第一个词的单词卡。合法 id：地点 hospital school park supermarket bus_stop police_station fire_station library bakery cafe post_office cinema；交通 bus car taxi bicycle ambulance fire_truck school_bus truck scooter boat；街道 road crosswalk traffic_light streetlight bench trash_can mailbox bridge fountain；人物 teacher doctor nurse police_officer firefighter driver baker student；自然 tree flower grass pond swing slide seesaw kite；动物 duck dog bird。"
      },
      "skill_key": {
        "type": "string",
        "enum": ["english_vocab"],
        "description": "固定传 english_vocab（英语词汇）。"
      }
    },
    "required": ["skill_key"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    CITY_ENGLISH_TOOL_ID,
    'Open the 3D word city (3D 小城市英语探索): a rotatable low-poly miniature city with a main street, four districts, a river and a central plaza, containing 50 tappable objects in total — places (hospital, school, park, supermarket, bus stop, police station, fire station, library, bakery, cafe, post office, cinema), transport (bus, car, taxi, bicycle, ambulance, fire truck, school bus, truck, scooter, boat), street items (road, crosswalk, traffic light, streetlight, bench, trash can, mailbox, bridge, fountain), people (teacher, doctor, nurse, police officer, firefighter, driver, baker, student), nature (tree, flower, grass, pond, swing, slide, seesaw, kite) and animals (duck, dog, bird). It has 5 camera zones and live traffic with cars, pedestrians and traffic lights. Tapping an object opens a kid-friendly word card with the English word, phonetic, Chinese meaning, a one-line kid definition, an example sentence and a TTS pronunciation button. Use this INSTEAD of describing a city or street scene in plain text when teaching city/street/transport/community vocabulary. Pass words (max 8 ids) to highlight specific words; pass focus (overview, main_street, school_zone, park_zone or hospital_zone) to open on a district. After the receipt, follow up with english_quiz read_aloud to check and award stars.',
    parameters
  )

  return new ToolDefinition(func)
}

function createCityEnglishToolConfig(): ToolConfig {
  return new ToolConfig(
    CITY_ENGLISH_TOOL_ID,
    '3D 小城市英语探索',
    '逛一座会动的小城市：医院、学校、公园、超市、公交车、行人、红绿灯，点一点听英文发音、看单词卡，认识 50 个城市单词。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    CITY_ENGLISH_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}


// ===== farm_english 工具 =====
// 3D 阳光农场英语探索（讲解型）：140m × 110m 的低多边形农场——环形土路串起农舍区、田地区、牧场区、
// 果园池塘，50+ 个可点击对象（地点 11 / 动物 15 / 农作物 10 / 农机 8 / 自然 5 / 人物 3，含 3 只小鸡和 1 个羊圈；表可增长）可点开单词卡
// （英文 / 音标 / 中文 / 儿童解释 / 例句 / TTS 发音），支持 5 个分区镜头。
// 参考 open-design 原型 sunny-farm。
// 交互由前端 FarmEnglishCard（Web 容器）处理，后台 ToolExecutionService.handleFarmEnglish 拦截。

interface FarmEnglishArgs {
  focus?: string
  words?: string[]
  time_of_day?: string
  weather?: string
  skill_key: string
}

class FarmEnglishExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // farm_english 的交互由前端 FarmEnglishCard 组件处理。
    // 后台由 ToolExecutionService.handleFarmEnglish 拦截处理。
    try {
      const params = JSON.parse(_args) as FarmEnglishArgs
      return JSON.stringify({
        opened: true,
        focus: params.focus ?? 'overview',
        words: params.words ?? [],
        time_of_day: params.time_of_day ?? '',
        weather: params.weather ?? '',
        skill_key: 'english_vocab'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`farm_english error: ${JSON.stringify(error)}`))
    }
  }
}

function createFarmEnglishToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "time_of_day": {
        "type": "string",
        "enum": ["day", "night"],
        "description": "可选。这次农场是什么时间：day=白天，night=晚上。老师应先调用 get_time_info，按本地小时判断（06:00–17:59 传 day，其余传 night）。不传时卡片按设备当前时间自动判断。"
      },
      "weather": {
        "type": "string",
        "enum": ["sunny", "rainy"],
        "description": "可选。这次农场的天气：sunny=晴天（默认），rainy=雨天。只在孩子明确提到天气（「今天下雨了」「外面是晴天」）或课堂需要对比时才传 rainy；不知道就留空，不要编造真实天气。"
      },
      "focus": {
        "type": "string",
        "enum": ["overview", "farmyard_zone", "field_zone", "pasture_zone", "orchard_pond_zone"],
        "description": "可选。本次重点探索的区域：overview=全农场（默认），farmyard_zone=农舍区（农舍 / 谷仓 / 鸡舍 / 马厩 / 筒仓 / 风车 / 水井 / 拖拉机），field_zone=田地区（小麦 / 玉米 / 土豆 / 胡萝卜 / 向日葵 / 温室），pasture_zone=牧场区（奶牛 / 绵羊 / 马 / 山羊 / 小山），orchard_pond_zone=果园池塘（苹果 / 草莓 / 池塘 / 鸭子 / 花）。"
      },
      "words": {
        "type": "array",
        "items": { "type": "string" },
        "description": "可选。本次想重点教的单词 id，最多 8 个，传了会直接选中第一个词的单词卡。合法 id：地点 farmhouse barn chicken_coop sheep_pen stable silo windmill greenhouse well gate fence；动物 cow pig sheep horse goat chicken rooster chick duck goose rabbit cat dog bee bird；农作物 wheat corn potato carrot tomato pumpkin apple strawberry sunflower hay；农机 tractor trailer plow harvester wheelbarrow watering_can shovel pitchfork；自然 tree grass flower pond hill；人物 farmer child grandma。"
      },
      "skill_key": {
        "type": "string",
        "enum": ["english_vocab"],
        "description": "固定传 english_vocab（英语词汇）。"
      }
    },
    "required": ["skill_key"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    FARM_ENGLISH_TOOL_ID,
    'Open the 3D sunny farm (阳光农场 3D 英语探索): a rotatable low-poly farm with a ring road, five camera zones (overview, farmyard, field, pasture, orchard pond) and farm life in motion — a tractor pulling a trailer, a farmer, a child and a dog walking the road, windmill blades turning, crops swaying, animals idling, pond ripples and bees hovering. It contains 50+ tappable objects (the word table grows over time) — places (farmhouse, barn, chicken coop, sheep pen, stable, silo, windmill, greenhouse, well, gate, fence), animals (cow, pig, sheep, horse, goat, chicken, rooster, chick, duck, goose, rabbit, cat, dog, bee, bird), crops (wheat, corn, potato, carrot, tomato, pumpkin, apple, strawberry, sunflower, hay), machines (tractor, trailer, plow, harvester, wheelbarrow, watering can, shovel, pitchfork), nature (tree, grass, flower, pond, hill) and people (farmer, child, grandma). Tapping an object opens a kid-friendly word card with the English word, phonetic, Chinese meaning, a one-line kid definition, an example sentence and a TTS pronunciation button. Use this INSTEAD of describing a farm scene in plain text when teaching farm, animal, crop, machine or nature vocabulary. Pass words (max 8 ids) to open a specific word card; pass focus (overview, farmyard_zone, field_zone, pasture_zone or orchard_pond_zone) to fly to a zone. After the receipt, follow up with english_quiz read_aloud to check 2-3 target words and award stars — farm_english itself awards no stars. You may pass time_of_day (day/night) and weather (sunny/rainy) to match the lesson context; night lights up the farm and sends the hens to the coop, rain brings rain streaks and sheltering animals. These affect the scene only — no extra words and no stars.',
    parameters
  )

  return new ToolDefinition(func)
}

function createFarmEnglishToolConfig(): ToolConfig {
  return new ToolConfig(
    FARM_ENGLISH_TOOL_ID,
    '阳光农场 3D 英语探索',
    '走进会动的 3D 农场：农舍、谷仓、奶牛、小鸡、小麦、拖拉机、池塘，点一点听英文发音、看单词卡，认识 50+ 个农场单词。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    FARM_ENGLISH_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}



// ===== airport_english 工具 =====
// 3D 机场英语探索（讲解型）：polyfork Airport kit 的 50 个可点击实体（地点 14 / 飞机 6 / 车辆 12 /
// 人物 5 / 设施 13），5 个分区镜头（全机场 / 航站楼 / 停机坪 / 跑道 / 机库维修），
// 点实体开单词卡并朗读（先中文后英文）。交互由前端 AirportEnglishCard（Web 容器）处理，
// 后台 ToolExecutionService.handleAirportEnglish 拦截。讲解型工具不授星。

interface AirportEnglishArgs {
  focus?: string
  words?: string[]
  skill_key: string
}

class AirportEnglishExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // airport_english 的交互由前端 AirportEnglishCard 组件处理。
    // 后台由 ToolExecutionService.handleAirportEnglish 拦截处理。
    try {
      const params = JSON.parse(_args) as AirportEnglishArgs
      return JSON.stringify({
        opened: true,
        focus: params.focus ?? 'overview',
        words: params.words ?? [],
        skill_key: 'english_vocab'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`airport_english error: ${JSON.stringify(error)}`))
    }
  }
}

function createAirportEnglishToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "focus": {
        "type": "string",
        "enum": ["overview", "terminal_zone", "apron_zone", "runway_zone", "hangar_zone"],
        "description": "可选。本次重点探索的区域：overview=全机场（默认），terminal_zone=航站楼（值机 / 安检 / 登机口 / 行李转盘），apron_zone=停机坪（飞机 / 登机桥 / 地勤车），runway_zone=跑道（塔台 / 跑道灯 / 风向袋 / 雷达），hangar_zone=机库维修（机库 / 货运棚 / 消防站 / 油罐）。"
      },
      "words": {
        "type": "array",
        "items": { "type": "string" },
        "description": "可选。本次想重点教的单词 id，最多 8 个，传了会选中第一个词的单词卡。合法 id：地点 terminal control_tower runway taxiway apron hangar cargo_shed fire_station airport_hotel car_park jet_bridge gate check_in baggage_carousel；飞机 airplane jet turboprop private_jet cargo_plane helicopter；车辆 pushback_tug baggage_tug baggage_cart container_loader belt_loader fuel_truck catering_truck airstairs_truck airport_bus follow_me_car fire_truck sweeper；人物 pilot flight_attendant traveller security_officer baggage_handler；设施 windsock radar beacon runway_lights papi sign fuel_tank floodlight passport_control x_ray departures_board moving_walkway escalator。"
      },
      "skill_key": {
        "type": "string",
        "enum": ["english_vocab"],
        "description": "固定传 english_vocab（英语词汇）。"
      }
    },
    "required": ["skill_key"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    AIRPORT_ENGLISH_TOOL_ID,
    'Open the 3D airport (3D 机场英语探索): a rotatable low-poly airport with five camera zones (overview, terminal, apron, runway, hangar) and 50 tappable objects — places (terminal, control tower, runway, taxiway, apron, hangar, cargo shed, fire station, airport hotel, car park, jet bridge, gate, check-in desk, baggage carousel), aircraft (airplane, jet, turboprop, private jet, cargo plane, helicopter), ground vehicles (pushback tug, baggage tug, baggage cart, container loader, belt loader, fuel truck, catering truck, airstairs truck, airport bus, follow-me car, fire truck, sweeper), people (pilot, flight attendant, traveller, security officer, baggage handler) and facilities (windsock, radar, beacon, runway lights, PAPI, sign, fuel tank, floodlight, passport control, X-ray machine, departures board, moving walkway, escalator). Tapping an object opens a kid-friendly word card with the English word, phonetic, Chinese meaning, a one-line kid definition, an example sentence and a TTS pronunciation button. Use this INSTEAD of describing an airport in plain text when teaching airport, aircraft, ground vehicle, airport people or facility vocabulary. Pass words (max 8 ids) to open a specific word card; pass focus (overview, terminal_zone, apron_zone, runway_zone or hangar_zone) to fly to a zone. After the receipt, follow up with english_quiz read_aloud to check 2-3 target words and award stars — airport_english itself awards no stars.',
    parameters
  )

  return new ToolDefinition(func)
}

function createAirportEnglishToolConfig(): ToolConfig {
  return new ToolConfig(
    AIRPORT_ENGLISH_TOOL_ID,
    '3D 机场英语探索',
    '走进 3D 机场：航站楼、塔台、跑道、停机坪、机库，点飞机、地勤车和房子听英文发音、看单词卡，认识 50 个机场单词。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    AIRPORT_ENGLISH_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}



// ===== christmas_english 工具 =====
// 3D 圣诞村英语探索（讲解型）：polyfork Christmas Village kit 的 33 个可点击实体
// （地点 7 / 人物 7 / 动物 2 / 礼物 5 / 雪地玩乐 3 / 圣诞树 4 / 装饰 5），5 个分区镜头
// （全村庄 / 圣诞广场 / 圣诞树集市 / 雪地乐园 / 灯光小径），点实体开单词卡并朗读
// （先中文后英文），6 组近义词可在卡内切换。交互由前端 ChristmasEnglishCard（Web 容器）处理，
// 后台 ToolExecutionService.handleChristmasEnglish 拦截。讲解型工具不授星。

interface ChristmasEnglishArgs {
  focus?: string
  words?: string[]
  skill_key: string
}

class ChristmasEnglishExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // christmas_english 的交互由前端 ChristmasEnglishCard 组件处理。
    // 后台由 ToolExecutionService.handleChristmasEnglish 拦截处理。
    try {
      const params = JSON.parse(_args) as ChristmasEnglishArgs
      return JSON.stringify({
        opened: true,
        focus: params.focus ?? 'overview',
        words: params.words ?? [],
        skill_key: 'english_vocab'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`christmas_english error: ${JSON.stringify(error)}`))
    }
  }
}

function createChristmasEnglishToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "focus": {
        "type": "string",
        "enum": ["overview", "plaza_zone", "tree_lot_zone", "snow_play_zone", "lights_zone"],
        "description": "可选。本次重点探索的区域：overview=全村庄（默认），plaza_zone=圣诞广场（姜饼屋 / 拐杖糖拱门 / 圣诞老人 / 热可可摊 / 礼物），tree_lot_zone=圣诞树集市（圣诞树 / 树架 / 抱树的家长），snow_play_zone=雪地乐园（雪堡 / 雪人 / 雪橇 / 雪铲），lights_zone=灯光小径（花环路灯 / 灯串 / 信箱 / 发光驯鹿灯）。"
      },
      "words": {
        "type": "array",
        "items": { "type": "string" },
        "description": "可选。本次想重点教的单词 id，最多 8 个。合法 id：地点 gingerbread_house candy_cane_arch hot_cocoa_stand north_pole_sign treat_table wrapping_table snow_fort；人物 santa mrs_claus elf_toymaker elf_with_presents caroler kid parent；动物 reindeer light_reindeer；礼物 present present_pile sack_of_toys sleigh toboggan；雪地玩乐 sled snowman snow_shovel；圣诞树 christmas_tree potted_tree tree_rack tree_bundle；装饰 lamp_post string_lights mailbox ornament_ball candy_cane_markers。"
      },
      "skill_key": {
        "type": "string",
        "enum": ["english_vocab"],
        "description": "固定传 english_vocab（英语词汇）。"
      }
    },
    "required": ["skill_key"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    CHRISTMAS_ENGLISH_TOOL_ID,
    'Open the 3D Christmas village (3D 圣诞村英语探索): a rotatable snowy low-poly village with five camera zones (overview, plaza_zone, tree_lot_zone, snow_play_zone, lights_zone) and 33 tappable objects — places (gingerbread house, candy cane arch, hot cocoa stand, North Pole sign, treat table, wrapping table, snow fort), people (Santa, Mrs Claus, elf toymaker, elf carrying presents, caroler, kid, parent), animals (reindeer, light-up reindeer), gifts (present, present pile, sack of toys, sleigh, toboggan), snow play (sled, snowman, snow shovel), trees (Christmas tree, potted tree, tree rack, tree bundle) and decorations (lamp post, string lights, mailbox, ornament ball, candy cane markers). Tapping an object opens a kid-friendly word card with the English word, phonetic, Chinese meaning, a one-line kid definition, an example sentence and a TTS pronunciation button; synonym groups (sled / toboggan / sleigh, reindeer / light-up reindeer, and others) can be switched inside the card. Use this INSTEAD of describing Christmas village vocabulary in plain text when teaching Christmas, Santa, reindeer, present, snowman or sled words. Pass words (max 8 ids) to open a specific word card; pass focus (overview, plaza_zone, tree_lot_zone, snow_play_zone or lights_zone) to fly to a zone. After the receipt, follow up with english_quiz read_aloud to check 2-3 target words and award stars — christmas_english itself awards no stars.',
    parameters
  )

  return new ToolDefinition(func)
}

function createChristmasEnglishToolConfig(): ToolConfig {
  return new ToolConfig(
    CHRISTMAS_ENGLISH_TOOL_ID,
    '3D 圣诞村英语探索',
    '走进 3D 圣诞村：姜饼屋、圣诞广场、圣诞树集市、雪地乐园和灯光小径，点房子、人物和礼物听英文发音、看单词卡，认识 33 个圣诞单词。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    CHRISTMAS_ENGLISH_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}



// ===== cozy_farm_english 工具 =====
// 暖阳农场 3D 英语探索（讲解型）：polyfork Cozy Farm kit 官方 617 位布局 + 55 个可点击单词
// （地点 16 / 动物 7 / 作物 8 / 工具 12 / 自然 11 / 人物 1），5 个分区镜头
// （全农场 / 农舍 / 谷仓 / 田地 / 菜园），点实体开单词卡并朗读（先中文后英文）。
// 交互由前端 CozyFarmEnglishCard（Web 容器）处理，后台 ToolExecutionService.handleCozyFarmEnglish 拦截。
// 讲解型工具不授星。与 farm_english（阳光农场）分工：阳光农场有昼夜/天气/动物走动，
// 暖阳农场是官方 Cozy Farm 布局与独有物件（蜂箱、稻草人、风车泵、奶桶、晾衣绳、堆肥堆）。

interface CozyFarmEnglishArgs {
  focus?: string
  words?: string[]
  skill_key: string
}

class CozyFarmEnglishExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // cozy_farm_english 的交互由前端 CozyFarmEnglishCard 组件处理。
    // 后台由 ToolExecutionService.handleCozyFarmEnglish 拦截处理。
    try {
      const params = JSON.parse(_args) as CozyFarmEnglishArgs
      return JSON.stringify({
        opened: true,
        focus: params.focus ?? 'overview',
        words: params.words ?? [],
        skill_key: 'english_vocab'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`cozy_farm_english error: ${JSON.stringify(error)}`))
    }
  }
}

function createCozyFarmEnglishToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "focus": {
        "type": "string",
        "enum": ["overview", "farmhouse_zone", "barn_zone", "field_zone", "garden_zone"],
        "description": "可选。本次重点探索的区域：overview=全农场（默认），farmhouse_zone=农舍（农舍/水井/晾衣绳/蜂箱/工具棚），barn_zone=谷仓（红谷仓/筒仓/风车泵/拖拉机/鸡舍），field_zone=田地（小麦/玉米/南瓜/稻草人/堆肥），garden_zone=菜园（温室/路边摊/果树/蜂箱）。"
      },
      "words": {
        "type": "array",
        "items": { "type": "string" },
        "description": "可选。本次想重点教的单词 id，最多 8 个，传了会选中第一个词的单词卡。合法 id：地点 farmhouse barn chicken_coop stable tool_shed greenhouse silo windpump well farm_stand fence gate signpost beehive clothes_line lantern；动物 cow pig sheep goat chicken duck dog；作物 wheat corn turnip strawberry tomato pumpkin hay seedling；工具 tractor trailer wheelbarrow watering_can hoe milk_churn crate feed_sack water_trough hand_pump potting_bench basket；自然 apple_tree plum_tree berry_bush sunflower flower mushroom rock stump firewood compost scarecrow；人物 farmer。"
      },
      "skill_key": {
        "type": "string",
        "enum": ["english_vocab"],
        "description": "固定传 english_vocab（英语词汇）。"
      }
    },
    "required": ["skill_key"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    COZY_FARM_ENGLISH_TOOL_ID,
    'Open the cozy 3D farm (3D 暖阳农场英语探索): polyfork Cozy Farm kit built from its official 617-placement layout, 60 low-poly parts and five camera zones (overview, farmhouse, barn, field, garden), with 55 tappable words — places (farmhouse, barn, chicken coop, stable, tool shed, greenhouse, silo, windpump, well, farm stand, fence, gate, signpost, beehive, clothes line, lantern), animals (cow, pig, sheep, goat, chicken, duck, dog), crops (wheat, corn, turnip, strawberry, tomato, pumpkin, hay, seedling), tools (tractor, trailer, wheelbarrow, watering can, hoe, milk churn, crate, feed sack, water trough, hand pump, potting bench, basket), nature (apple tree, plum tree, berry bush, sunflower, flower, mushroom, rock, stump, firewood, compost, scarecrow) and people (farmer). Tapping an object opens a kid-friendly word card with the English word, phonetic, Chinese meaning, a one-line kid definition, an example sentence and a TTS pronunciation button. Use this INSTEAD of describing a farm in plain text when teaching cozy-farm vocabulary, especially its signature objects: beehive, scarecrow, windpump, milk churn, clothes line, compost, seedling and farm stand. This farm is static: for day/night, weather or walking animals use farm_english instead; choose this one for the official Cozy Farm layout and the objects above. Pass words (max 8 ids) to open a specific word card; pass focus (overview, farmhouse_zone, barn_zone, field_zone or garden_zone) to fly to a zone. ⚠️ This tool accepts NO time_of_day and NO weather parameter — never send them; if the lesson needs them, call farm_english. After the receipt, follow up with english_quiz read_aloud to check 2-3 target words and award stars — cozy_farm_english itself awards no stars.',
    parameters
  )

  return new ToolDefinition(func)
}

function createCozyFarmEnglishToolConfig(): ToolConfig {
  return new ToolConfig(
    COZY_FARM_ENGLISH_TOOL_ID,
    '3D 暖阳农场英语探索',
    '走进官方 Cozy Farm 布局的 3D 农场：农舍、红谷仓、温室、路边摊和整片田地，点蜂箱、稻草人、风车泵和奶桶听英文发音、看单词卡，认识 55 个农场单词。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    COZY_FARM_ENGLISH_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}

// ===== construction_site_english 工具 =====
// 3D 工地英语探索（讲解型）：polyfork Construction Site kit 的 50 个可点击实体
// （机械 17 / 工地 11 / 人物 5 / 工具材料 13 / 地面 4），5 个分区镜头
// （全工地 / 塔吊高楼 / 挖土区 / 卡车运输区 / 工地临建区），
// 点实体开单词卡并朗读（先中文后英文）。交互由前端 ConstructionSiteEnglishCard（Web 容器）处理，
// 后台 ToolExecutionService.handleConstructionSiteEnglish 拦截。讲解型工具不授星。

interface ConstructionSiteEnglishArgs {
  focus?: string
  words?: string[]
  skill_key: string
}

class ConstructionSiteEnglishExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // construction_site_english 的交互由前端 ConstructionSiteEnglishCard 组件处理。
    // 后台由 ToolExecutionService.handleConstructionSiteEnglish 拦截处理。
    try {
      const params = JSON.parse(_args) as ConstructionSiteEnglishArgs
      return JSON.stringify({
        opened: true,
        focus: params.focus ?? 'overview',
        words: params.words ?? [],
        skill_key: 'english_vocab'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`construction_site_english error: ${JSON.stringify(error)}`))
    }
  }
}

function createConstructionSiteEnglishToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "focus": {
        "type": "string",
        "enum": ["overview", "crane_zone", "dig_zone", "truck_zone", "cabin_zone"],
        "description": "可选。本次重点探索的区域：overview=全工地（默认），crane_zone=塔吊高楼（塔吊 / 吊车 / 在建高楼的脚手架与钢架 / 钢筋 / 高空作业车），dig_zone=挖土区（挖掘机 / 小挖掘机 / 推土机 / 沟槽 / 土堆 / 开沟机 / 压路机），truck_zone=卡车运输区（自卸卡车 / 搅拌车 / 泵车 / 货车 / 装载机 / 洗轮池 / 红绿灯），cabin_zone=工地临建区（板房 / 移动厕所 / 工具柜 / 发电机 / 围挡 / 路锥 / 告示牌）。"
      },
      "words": {
        "type": "array",
        "items": { "type": "string" },
        "description": "可选。本次想重点教的单词 id，最多 8 个，传了会选中第一个词的单词卡。合法 id：机械 excavator mini_excavator bulldozer wheel_loader backhoe_loader dump_truck dumper mixer_truck concrete_pump lorry telehandler road_roller trencher crane tower_crane cherry_picker scissor_lift；工地 site_cabin scaffolding steel_frame floor trench tunnel portable_toilet hoarding fence wheel_wash light_tower；人物 banksman groundworker site_manager steel_erector surveyor；工具材料 traffic_cone traffic_light barrier sign arrow_sign toolbox generator cement_mixer pallet skip rebar steel_plate soil_pile；地面 mud concrete gravel road。"
      },
      "skill_key": {
        "type": "string",
        "enum": ["english_vocab"],
        "description": "固定传 english_vocab（英语词汇）。"
      }
    },
    "required": ["skill_key"]
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    CONSTRUCTION_SITE_ENGLISH_TOOL_ID,
    'Open the 3D construction site (3D 工地英语探索): a rotatable low-poly building site with five camera zones (overview, crane, dig, truck, cabin) and 50 tappable objects — machines (excavator, mini excavator, bulldozer, wheel loader, backhoe loader, dump truck, dumper, mixer truck, concrete pump, lorry, telehandler, road roller, trencher, crane, tower crane, cherry picker, scissor lift), site structures (site cabin, scaffolding, steel frame, floor, trench, tunnel, portable toilet, hoarding, fence, wheel wash, light tower), people (banksman, groundworker, site manager, steel erector, surveyor), tools and materials (traffic cone, traffic light, barrier, sign, arrow sign, toolbox, generator, cement mixer, pallet, skip, rebar, steel plate, soil pile) and ground (mud, concrete, gravel, road). The site is alive: the excavator digs, the tower crane swings, trucks roll along the haul road and the mixer drum turns. Tapping an object opens a kid-friendly word card with the English word, phonetic, Chinese meaning, a one-line kid definition, an example sentence and a TTS pronunciation button. Use this INSTEAD of describing a building site in plain text when teaching construction, building-site, digger or crane vocabulary — especially excavator, bulldozer, crane, tower crane, dump truck, traffic cone and mud. Pass words (max 8 ids) to open a specific word card; pass focus (overview, crane_zone, dig_zone, truck_zone or cabin_zone) to fly to a zone. After the receipt, follow up with english_quiz read_aloud to check 2-3 target words and award stars — construction_site_english itself awards no stars.',
    parameters
  )

  return new ToolDefinition(func)
}

function createConstructionSiteEnglishToolConfig(): ToolConfig {
  return new ToolConfig(
    CONSTRUCTION_SITE_ENGLISH_TOOL_ID,
    '3D 工地英语探索',
    '走进 3D 建筑工地：塔吊、在建高楼、挖掘机和来来往往的工程车，点机械、工人和工具听英文发音、看单词卡，认识 50 个工地单词。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    CONSTRUCTION_SITE_ENGLISH_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}

interface NumberBlocksArgs {
  numbers?: number[]
  focus?: number
  mode?: string
}

class NumberBlocksExecutor implements ToolExecutor {
  async execute(_args: string): Promise<string> {
    // number_blocks 的交互由前端 NumberBlocksCard 组件处理。
    // 后台由 ToolExecutionService.handleNumberBlocks 拦截处理。
    try {
      const params = JSON.parse(_args) as NumberBlocksArgs
      return JSON.stringify({
        opened: true,
        numbers: params.numbers ?? [],
        focus: params.focus ?? 1,
        mode: params.mode ?? 'display',
        skill_key: 'math_counting'
      })
    } catch (error) {
      return JSON.stringify(new ErrorOutput(`number_blocks error: ${JSON.stringify(error)}`))
    }
  }
}

function createNumberBlocksToolDefinition(): ToolDefinition {
  const rawSchemaJson: string = `{
    "type": "object",
    "properties": {
      "numbers": {
        "type": "array",
        "items": { "type": "integer", "minimum": 1, "maximum": 20 },
        "description": "今天重点认识的数字, 1-20。长廊永远展示全部 20 个, 这些数字额外挂重点标记, 自动巡游只走这些; 不填 = 全部。"
      },
      "focus": {
        "type": "integer",
        "minimum": 1,
        "maximum": 20,
        "description": "打开时长廊里高亮一次的格子, 不自动进舞台; 不填 = numbers 第一个。"
      },
      "mode": {
        "type": "string",
        "enum": ["display"],
        "description": "v1 固定 display（认数字）。不要传其它值。"
      }
    }
  }`

  const parameters = new ToolParameters()
  parameters.setRawSchema(JSON.parse(rawSchemaJson) as Object)

  const func = new ToolFunction(
    NUMBER_BLOCKS_TOOL_ID,
    'Open the Numberblocks number playground (数字乐园): twenty cheerful characters from 1 to 20, each built out of colorful 3D cubes — a tall tower for 5, a dice face for 6, a rainbow column for 7, an octopus for 8. The child sees a twenty-cell thumbnail gallery and picks whichever number they want; the chosen character steps onto a big stage where it can be dragged to rotate, bobs and blinks, and the number is read aloud in Chinese then English. Use this INSTEAD of describing numbers in plain text when the child is learning to recognize numbers, counting to 20, or asks what a number looks like. Pass numbers (integers 1-20) to mark today focus numbers — the gallery always shows all 20; pass focus to highlight one cell when the page opens. This is a teaching card: it grades nothing and awards no stars. Follow up with math_quiz or picture_vocab to check recognition and award stars.',
    parameters
  )

  return new ToolDefinition(func)
}

function createNumberBlocksToolConfig(): ToolConfig {
  return new ToolConfig(
    NUMBER_BLOCKS_TOOL_ID,
    '认数字 Numberblocks',
    '看看 20 个数字方块小人长什么样，点一点听数字，认识 1-20。',
    null,
    true,
    false,
    ToolSourceType.BUILTIN,
    'builtin',
    NUMBER_BLOCKS_TOOL_ID,
    '内置工具',
    ToolPermissionLevel.READ
  )
}


// 注册所有内置工具
export function registerBuiltinTools(): void {
  const registry = getToolRegistry()
  let registeredNow = 0

  if (!registry.isToolRegistered(LEGACY_WEB_SEARCH_TOOL_ID)) {
    const webSearchTool = new RegisteredTool(
      LEGACY_WEB_SEARCH_TOOL_ID,
      createSearchToolConfig(LEGACY_WEB_SEARCH_TOOL_ID, '联网搜索', '兼容旧版联网搜索调用'),
      createLegacyWebSearchToolDefinition(),
      new LegacyWebSearchExecutor()
    )
    registry.registerTool(webSearchTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(SEARCH_WEB_TOOL_ID)) {
    const webSearchTool = new RegisteredTool(
      SEARCH_WEB_TOOL_ID,
      createSearchToolConfig(SEARCH_WEB_TOOL_ID, '联网搜索', '搜索互联网获取最新信息'),
      createSearchWebToolDefinition(),
      new SearchWebExecutor()
    )
    registry.registerTool(webSearchTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(SCRAPE_WEB_TOOL_ID)) {
    const scrapeWebTool = new RegisteredTool(
      SCRAPE_WEB_TOOL_ID,
      createSearchToolConfig(SCRAPE_WEB_TOOL_ID, '网页读取', '读取指定网页 URL 内容'),
      createScrapeWebToolDefinition(),
      new ScrapeWebExecutor()
    )
    registry.registerTool(scrapeWebTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(ASK_USER_TOOL_ID)) {
    const askUserTool = new RegisteredTool(
      ASK_USER_TOOL_ID,
      createAskUserToolConfig(),
      createAskUserToolDefinition(),
      new AskUserExecutor()
    )
    registry.registerTool(askUserTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(GET_TIME_INFO_TOOL_ID)) {
    const getTimeInfoTool = new RegisteredTool(
      GET_TIME_INFO_TOOL_ID,
      createGetTimeInfoToolConfig(),
      createGetTimeInfoToolDefinition(),
      new GetTimeInfoExecutor()
    )
    registry.registerTool(getTimeInfoTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(IMAGE_GENERATION_TOOL_ID)) {
    const imageGenTool = new RegisteredTool(
      IMAGE_GENERATION_TOOL_ID,
      createImageGenerationToolConfig(),
      createImageGenerationToolDefinition(),
      new ImageGenerationExecutor()
    )
    registry.registerTool(imageGenTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(MUSIC_GENERATION_TOOL_ID)) {
    const musicGenTool = new RegisteredTool(
      MUSIC_GENERATION_TOOL_ID,
      createMusicGenerationToolConfig(),
      createMusicGenerationToolDefinition(),
      new MusicGenerationExecutor()
    )
    registry.registerTool(musicGenTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(CHILD_PROFILE_TOOL_ID)) {
    const childProfileTool = new RegisteredTool(
      CHILD_PROFILE_TOOL_ID,
      createChildProfileToolConfig(),
      createChildProfileToolDefinition(),
      new ChildProfileExecutor()
    )
    registry.registerTool(childProfileTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(MATH_VERIFY_TOOL_ID)) {
    const mathVerifyTool = new RegisteredTool(
      MATH_VERIFY_TOOL_ID,
      createMathVerifyToolConfig(),
      createMathVerifyToolDefinition(),
      new MathVerifyExecutor()
    )
    registry.registerTool(mathVerifyTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(MATH_QUIZ_TOOL_ID)) {
    const mathQuizTool = new RegisteredTool(
      MATH_QUIZ_TOOL_ID,
      createMathQuizToolConfig(),
      createMathQuizToolDefinition(),
      new MathQuizExecutor()
    )
    registry.registerTool(mathQuizTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(MATH_TEACH_TOOL_ID)) {
    const mathTeachTool = new RegisteredTool(
      MATH_TEACH_TOOL_ID,
      createMathTeachToolConfig(),
      createMathTeachToolDefinition(),
      new MathTeachExecutor()
    )
    registry.registerTool(mathTeachTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(ENGLISH_QUIZ_TOOL_ID)) {
    const englishQuizTool = new RegisteredTool(
      ENGLISH_QUIZ_TOOL_ID,
      createEnglishQuizToolConfig(),
      createEnglishQuizToolDefinition(),
      new EnglishQuizExecutor()
    )
    registry.registerTool(englishQuizTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(NUMBER_PUZZLE_TOOL_ID)) {
    const numberPuzzleTool = new RegisteredTool(
      NUMBER_PUZZLE_TOOL_ID,
      createNumberPuzzleToolConfig(),
      createNumberPuzzleToolDefinition(),
      new NumberPuzzleExecutor()
    )
    registry.registerTool(numberPuzzleTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(MAZE_TOOL_ID)) {
    const mazeTool = new RegisteredTool(
      MAZE_TOOL_ID,
      createMazeToolConfig(),
      createMazeToolDefinition(),
      new MazeExecutor()
    )
    registry.registerTool(mazeTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(WHACK_A_MOLE_TOOL_ID)) {
    const whackAMoleTool = new RegisteredTool(
      WHACK_A_MOLE_TOOL_ID,
      createWhackAMoleToolConfig(),
      createWhackAMoleToolDefinition(),
      new WhackAMoleExecutor()
    )
    registry.registerTool(whackAMoleTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(PLAY_CARTOON_TOOL_ID)) {
    const playCartoonTool = new RegisteredTool(
      PLAY_CARTOON_TOOL_ID,
      createPlayCartoonToolConfig(),
      createPlayCartoonToolDefinition(),
      new PlayCartoonExecutor()
    )
    registry.registerTool(playCartoonTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(SUDOKU_TOOL_ID)) {
    const sudokuTool = new RegisteredTool(
      SUDOKU_TOOL_ID,
      createSudokuToolConfig(),
      createSudokuToolDefinition(),
      new SudokuExecutor()
    )
    registry.registerTool(sudokuTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(HANDWRITING_PRACTICE_TOOL_ID)) {
    const handwritingTool = new RegisteredTool(
      HANDWRITING_PRACTICE_TOOL_ID,
      createHandwritingPracticeToolConfig(),
      createHandwritingPracticeToolDefinition(),
      new HandwritingPracticeExecutor()
    )
    registry.registerTool(handwritingTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(CATEGORIZATION_TOOL_ID)) {
    const categorizationTool = new RegisteredTool(
      CATEGORIZATION_TOOL_ID,
      createCategorizationToolConfig(),
      createCategorizationToolDefinition(),
      new CategorizationExecutor()
    )
    registry.registerTool(categorizationTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(VERTICAL_MATH_TOOL_ID)) {
    const verticalMathTool = new RegisteredTool(
      VERTICAL_MATH_TOOL_ID,
      createVerticalMathToolConfig(),
      createVerticalMathToolDefinition(),
      new VerticalMathExecutor()
    )
    registry.registerTool(verticalMathTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(GRANT_STAR_TOOL_ID)) {
    const grantStarTool = new RegisteredTool(
      GRANT_STAR_TOOL_ID,
      createGrantStarToolConfig(),
      createGrantStarToolDefinition(),
      new GrantStarExecutor()
    )
    registry.registerTool(grantStarTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(PICTURE_VOCAB_TOOL_ID)) {
    const pictureVocabTool = new RegisteredTool(
      PICTURE_VOCAB_TOOL_ID,
      createPictureVocabToolConfig(),
      createPictureVocabToolDefinition(),
      new PictureVocabExecutor()
    )
    registry.registerTool(pictureVocabTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(LISTENING_QUIZ_TOOL_ID)) {
    const listeningQuizTool = new RegisteredTool(
      LISTENING_QUIZ_TOOL_ID,
      createListeningQuizToolConfig(),
      createListeningQuizToolDefinition(),
      new ListeningQuizExecutor()
    )
    registry.registerTool(listeningQuizTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(PINYIN_QUIZ_TOOL_ID)) {
    const pinyinQuizTool = new RegisteredTool(
      PINYIN_QUIZ_TOOL_ID,
      createPinyinQuizToolConfig(),
      createPinyinQuizToolDefinition(),
      new PinyinQuizExecutor()
    )
    registry.registerTool(pinyinQuizTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(MATCHING_PAIRS_TOOL_ID)) {
    const matchingPairsTool = new RegisteredTool(
      MATCHING_PAIRS_TOOL_ID,
      createMatchingPairsToolConfig(),
      createMatchingPairsToolDefinition(),
      new MatchingPairsExecutor()
    )
    registry.registerTool(matchingPairsTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(MEMORY_MATCH_TOOL_ID)) {
    const memoryMatchTool = new RegisteredTool(
      MEMORY_MATCH_TOOL_ID,
      createMemoryMatchToolConfig(),
      createMemoryMatchToolDefinition(),
      new MemoryMatchExecutor()
    )
    registry.registerTool(memoryMatchTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(SNAKE_GAME_TOOL_ID)) {
    const snakeGameTool = new RegisteredTool(
      SNAKE_GAME_TOOL_ID,
      createSnakeGameToolConfig(),
      createSnakeGameToolDefinition(),
      new SnakeGameExecutor()
    )
    registry.registerTool(snakeGameTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(MUSIC_EAR_TOOL_ID)) {
    const musicEarTool = new RegisteredTool(
      MUSIC_EAR_TOOL_ID,
      createMusicEarToolConfig(),
      createMusicEarToolDefinition(),
      new MusicEarExecutor()
    )
    registry.registerTool(musicEarTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(HANZI_CARD_TOOL_ID)) {
    const hanziCardTool = new RegisteredTool(
      HANZI_CARD_TOOL_ID,
      createHanziCardToolConfig(),
      createHanziCardToolDefinition(),
      new HanziCardExecutor()
    )
    registry.registerTool(hanziCardTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(PINYIN_CARD_TOOL_ID)) {
    const pinyinCardTool = new RegisteredTool(
      PINYIN_CARD_TOOL_ID,
      createPinyinCardToolConfig(),
      createPinyinCardToolDefinition(),
      new PinyinCardExecutor()
    )
    registry.registerTool(pinyinCardTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(PICTURE_TALK_TOOL_ID)) {
    const pictureTalkTool = new RegisteredTool(
      PICTURE_TALK_TOOL_ID,
      createPictureTalkToolConfig(),
      createPictureTalkToolDefinition(),
      new PictureTalkExecutor()
    )
    registry.registerTool(pictureTalkTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(CHINESE_QUIZ_TOOL_ID)) {
    const chineseQuizTool = new RegisteredTool(
      CHINESE_QUIZ_TOOL_ID,
      createChineseQuizToolConfig(),
      createChineseQuizToolDefinition(),
      new ChineseQuizExecutor()
    )
    registry.registerTool(chineseQuizTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(MAP_CARD_TOOL_ID)) {
    const mapCardTool = new RegisteredTool(
      MAP_CARD_TOOL_ID,
      createMapCardToolConfig(),
      createMapCardToolDefinition(),
      new MapCardExecutor()
    )
    registry.registerTool(mapCardTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(MAP_QUIZ_TOOL_ID)) {
    const mapQuizTool = new RegisteredTool(
      MAP_QUIZ_TOOL_ID,
      createMapQuizToolConfig(),
      createMapQuizToolDefinition(),
      new MapQuizExecutor()
    )
    registry.registerTool(mapQuizTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(MAP_PUZZLE_TOOL_ID)) {
    const mapPuzzleTool = new RegisteredTool(
      MAP_PUZZLE_TOOL_ID,
      createMapPuzzleToolConfig(),
      createMapPuzzleToolDefinition(),
      new MapPuzzleExecutor()
    )
    registry.registerTool(mapPuzzleTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(ROOM_ENGLISH_TOOL_ID)) {
    const roomEnglishTool = new RegisteredTool(
      ROOM_ENGLISH_TOOL_ID,
      createRoomEnglishToolConfig(),
      createRoomEnglishToolDefinition(),
      new RoomEnglishExecutor()
    )
    registry.registerTool(roomEnglishTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(CITY_ENGLISH_TOOL_ID)) {
    const cityEnglishTool = new RegisteredTool(
      CITY_ENGLISH_TOOL_ID,
      createCityEnglishToolConfig(),
      createCityEnglishToolDefinition(),
      new CityEnglishExecutor()
    )
    registry.registerTool(cityEnglishTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(FARM_ENGLISH_TOOL_ID)) {
    const farmEnglishTool = new RegisteredTool(
      FARM_ENGLISH_TOOL_ID,
      createFarmEnglishToolConfig(),
      createFarmEnglishToolDefinition(),
      new FarmEnglishExecutor()
    )
    registry.registerTool(farmEnglishTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(AIRPORT_ENGLISH_TOOL_ID)) {
    const airportEnglishTool = new RegisteredTool(
      AIRPORT_ENGLISH_TOOL_ID,
      createAirportEnglishToolConfig(),
      createAirportEnglishToolDefinition(),
      new AirportEnglishExecutor()
    )
    registry.registerTool(airportEnglishTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(CHRISTMAS_ENGLISH_TOOL_ID)) {
    const christmasEnglishTool = new RegisteredTool(
      CHRISTMAS_ENGLISH_TOOL_ID,
      createChristmasEnglishToolConfig(),
      createChristmasEnglishToolDefinition(),
      new ChristmasEnglishExecutor()
    )
    registry.registerTool(christmasEnglishTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(COZY_FARM_ENGLISH_TOOL_ID)) {
    const cozyFarmEnglishTool = new RegisteredTool(
      COZY_FARM_ENGLISH_TOOL_ID,
      createCozyFarmEnglishToolConfig(),
      createCozyFarmEnglishToolDefinition(),
      new CozyFarmEnglishExecutor()
    )
    registry.registerTool(cozyFarmEnglishTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(CONSTRUCTION_SITE_ENGLISH_TOOL_ID)) {
    const constructionSiteEnglishTool = new RegisteredTool(
      CONSTRUCTION_SITE_ENGLISH_TOOL_ID,
      createConstructionSiteEnglishToolConfig(),
      createConstructionSiteEnglishToolDefinition(),
      new ConstructionSiteEnglishExecutor()
    )
    registry.registerTool(constructionSiteEnglishTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(NUMBER_BLOCKS_TOOL_ID)) {
    const numberBlocksTool = new RegisteredTool(
      NUMBER_BLOCKS_TOOL_ID,
      createNumberBlocksToolConfig(),
      createNumberBlocksToolDefinition(),
      new NumberBlocksExecutor()
    )
    registry.registerTool(numberBlocksTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(CHAIN_FACTORY_TOOL_ID)) {
    const chainFactoryTool = new RegisteredTool(
      CHAIN_FACTORY_TOOL_ID,
      createChainFactoryToolConfig(),
      createChainFactoryToolDefinition(),
      new ChainFactoryExecutor()
    )
    registry.registerTool(chainFactoryTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(BUBBLE_SHOOTER_TOOL_ID)) {
    const bubbleShooterTool = new RegisteredTool(
      BUBBLE_SHOOTER_TOOL_ID,
      createBubbleShooterToolConfig(),
      createBubbleShooterToolDefinition(),
      new BubbleShooterExecutor()
    )
    registry.registerTool(bubbleShooterTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(ROBOT_CODER_TOOL_ID)) {
    const robotCoderTool = new RegisteredTool(
      ROBOT_CODER_TOOL_ID,
      createRobotCoderToolConfig(),
      createRobotCoderToolDefinition(),
      new RobotCoderExecutor()
    )
    registry.registerTool(robotCoderTool)
    registeredNow += 1
  }

  if (!registry.isToolRegistered(ENGLISH_ROLEPLAY_TOOL_ID)) {
    const englishRoleplayTool = new RegisteredTool(
      ENGLISH_ROLEPLAY_TOOL_ID,
      createEnglishRoleplayToolConfig(),
      createEnglishRoleplayToolDefinition(),
      new EnglishRoleplayExecutor()
    )
    registry.registerTool(englishRoleplayTool)
    registeredNow += 1
  }

  console.info(
    'BuiltinTools',
    `Builtin tools ready: total=${registry.getToolCount()}, newlyRegistered=${registeredNow}`
  )
}

// 获取所有内置工具 ID
export function getBuiltinToolIds(): string[] {
  return [LEGACY_WEB_SEARCH_TOOL_ID, SEARCH_WEB_TOOL_ID, SCRAPE_WEB_TOOL_ID, ASK_USER_TOOL_ID, GET_TIME_INFO_TOOL_ID, IMAGE_GENERATION_TOOL_ID, CHILD_PROFILE_TOOL_ID, MATH_VERIFY_TOOL_ID, MATH_QUIZ_TOOL_ID, MATH_TEACH_TOOL_ID, ENGLISH_QUIZ_TOOL_ID, NUMBER_PUZZLE_TOOL_ID, HANDWRITING_PRACTICE_TOOL_ID, CATEGORIZATION_TOOL_ID, VERTICAL_MATH_TOOL_ID, MAZE_TOOL_ID, SUDOKU_TOOL_ID, PICTURE_VOCAB_TOOL_ID, LISTENING_QUIZ_TOOL_ID, PINYIN_QUIZ_TOOL_ID, MATCHING_PAIRS_TOOL_ID, MEMORY_MATCH_TOOL_ID, SNAKE_GAME_TOOL_ID, MUSIC_EAR_TOOL_ID, GRANT_STAR_TOOL_ID, HANZI_CARD_TOOL_ID, PINYIN_CARD_TOOL_ID, PICTURE_TALK_TOOL_ID, CHINESE_QUIZ_TOOL_ID, MAP_CARD_TOOL_ID, MAP_QUIZ_TOOL_ID, MAP_PUZZLE_TOOL_ID, ROOM_ENGLISH_TOOL_ID, CITY_ENGLISH_TOOL_ID, FARM_ENGLISH_TOOL_ID, AIRPORT_ENGLISH_TOOL_ID, CHRISTMAS_ENGLISH_TOOL_ID, COZY_FARM_ENGLISH_TOOL_ID, CONSTRUCTION_SITE_ENGLISH_TOOL_ID, NUMBER_BLOCKS_TOOL_ID, PLAY_CARTOON_TOOL_ID, CHAIN_FACTORY_TOOL_ID, WHACK_A_MOLE_TOOL_ID, BUBBLE_SHOOTER_TOOL_ID, ROBOT_CODER_TOOL_ID, ENGLISH_ROLEPLAY_TOOL_ID]
}
