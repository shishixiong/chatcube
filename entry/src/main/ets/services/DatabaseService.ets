import { relationalStore } from '@kit.ArkData'
import { Context } from '@kit.AbilityKit'
import { BusinessError } from '@kit.BasicServicesKit'
import {
  ChatMessage,
  ChatSession,
  MessageRole,
  ModelProvider,
  MessageAttachment,
  AttachmentType,
  SearchReference,
  ReasoningLevel
} from '../models/ChatModels'
import { Assistant, DEFAULT_ASSISTANT_ID, createDefaultAssistant, createKidsSubjectAssistants, getBuiltInAssistantSpec, KidsSubjectAssistantSpec, DEFAULT_ASSISTANT_SYSTEM_PROMPT, DEFAULT_ASSISTANT_LOCKED_TOOL_IDS } from '../models/AssistantModels'
import { GeneratedMedia } from '../models/ImageGenerationModels'
import { StarEventInsert, StarEventRow } from '../models/StarEventModels'
import { GiftItem, GiftRedemptionRow, BUILTIN_GIFTS, builtinGiftId, GIFT_STATUS_PICKED } from '../models/GiftModels'
import { DailyLessonPlanRow, PreparedMediaRow, PlannerStats } from '../models/LessonPlanModels'
import { TeachingStyleAdjustmentRow, WeeklyTrendRow } from '../models/TeachingReflectionModels'
import { ImageIndexRow } from '../models/ImageIndexModels'
import { LearningItem, LedgerEventInsert, RepeatStat } from '../models/LearningLedgerModels'
import { MathQuizProgressRow, MathQuizRecordInsert, MathQuizRecordRow } from '../models/MathQuizProgressionModels'
import { deserializeMessageParts, serializeMessageParts } from '../models/MessageParts'
import { ensureMessageParts, buildMessagePartsFromLegacy } from '../utils/ChatMessagePartsHelper'
import { formatYMD } from '../utils/DateFormatUtils'
import { DEFAULT_PRIMARY_COLOR } from '../config/ThemeDefaults'
import { generateDefaultTextIcon } from '../utils/IconGeneratorUtils'
import { isPresetProvider, getPresetProviderById } from '../config/PresetProviders'
import { AppError, AppErrorCode, toErrorDetail } from '../models/AppError'
import { AppStorageKeys } from '../config/AppStorageKeys'
import { setAppUiStateValue } from '../state/AppUiState'
import { getPreferencesService } from './PreferencesService'

// 数据库配置
const DB_CONFIG: relationalStore.StoreConfig = {
  name: 'chatbox.db',
  securityLevel: relationalStore.SecurityLevel.S1
}

// =================== image_index 迁移辅助类型 ===================

/**
 * 老 EnglishQuizImageIndex Preferences JSON 的单条 entry 结构。
 * 旧实现是 `Record<key, entry>` 持久化（详见 services/EnglishQuizImageIndex.ets:232-247）。
 * 注意：旧结构没有 modelId/modelName/providerId/providerName 字段，迁移时这些列留空。
 */
interface QuizIndexEntryShape {
  word: string
  sentence: string
  prompt: string
  filePath: string
  mimeType: string
  createdAt: number
}

/**
 * 解析老的 EnglishQuizImageIndex JSON。
 * 返回 null 表示 JSON 格式不可识别（非 Record 或 entry 缺关键字段）。
 */
function parseQuizIndexJson(json: string): QuizIndexStoreShape | null {
  try {
    const parsed = JSON.parse(json) as Object
    const record = parsed as Record<string, Object>
    if (record === null || typeof record !== 'object' || Array.isArray(record)) {
      return null
    }
    const entries: QuizIndexEntryShape[] = []
    const keys = Object.keys(record)
    for (let i = 0; i < keys.length; i++) {
      const key = keys[i]
      const entryObj = record[key] as Record<string, Object>
      if (entryObj === null || typeof entryObj !== 'object') {
        continue
      }
      const entry: QuizIndexEntryShape = {
        word: (entryObj['word'] as string) ?? '',
        sentence: (entryObj['sentence'] as string) ?? '',
        prompt: (entryObj['prompt'] as string) ?? '',
        filePath: (entryObj['filePath'] as string) ?? '',
        mimeType: (entryObj['mimeType'] as string) ?? 'image/png',
        createdAt: (entryObj['createdAt'] as number) ?? 0
      }
      entries.push(entry)
    }
    return { entries }
  } catch (e) {
    console.warn('DatabaseService', `parseQuizIndexJson failed: ${JSON.stringify(e)}`)
    return null
  }
}

interface QuizIndexStoreShape {
  entries: QuizIndexEntryShape[]
}

/** runImageIndexMigration 返回值。明确命名类型避免 ArkTS 10605040。 */
interface ImageIndexMigrationResult {
  source: number
  quiz: number
  deleted: boolean
}

/** image_index 迁移的空结果常量（避免多处重复内联对象字面量触发 10605038）。 */
const EMPTY_MIGRATION_RESULT: ImageIndexMigrationResult = { source: 0, quiz: 0, deleted: false }

// 表名常量
export class TableNames {
  static readonly SESSIONS: string = 'chat_sessions'
  static readonly MESSAGES: string = 'messages'
	  static readonly PROVIDERS: string = 'providers'
	  static readonly ATTACHMENTS: string = 'message_attachments'
	  static readonly TOOL_EVENTS: string = 'tool_events'
	  static readonly ASSISTANTS: string = 'assistants'
  static readonly GENERATED_MEDIA: string = 'generated_media'
  static readonly PUZZLE_RECORDS: string = 'puzzle_records'
  static readonly STAR_EVENTS: string = 'star_events'
  static readonly DAILY_LESSON_PLANS: string = 'daily_lesson_plans'
  static readonly PREPARED_MEDIA: string = 'prepared_media'
  static readonly IMAGE_INDEX: string = 'image_index'
  // 教学反思层（评估老师 + 备课老师）新增
  static readonly TEACHING_STYLE_ADJUSTMENTS: string = 'teaching_style_adjustments'
  static readonly WEEKLY_TRENDS: string = 'weekly_trends'
  // 词汇台账（重复控制）新增
  static readonly LEARNING_ITEMS: string = 'learning_items'
  static readonly LEARNING_ITEM_EVENTS: string = 'learning_item_events'
  // 星星礼物商城（spec 2026-10-19）
  static readonly GIFTS: string = 'gifts'
  static readonly GIFT_REDEMPTIONS: string = 'gift_redemptions'
  // math_quiz 难度渐进（spec 2026-11-05）
  static readonly MATH_QUIZ_RECORDS: string = 'math_quiz_records'
  static readonly MATH_QUIZ_PROGRESS: string = 'math_quiz_progress'
	}

// 拼图记录数据接口
export interface PuzzleRecord {
  id: number
  sessionId: string
  difficulty: number
  timeSeconds: number
  moveCount: number
  completed: number
  createdAt: number
}

/** math_quiz_records 按轨道聚合的一行（看板用，2026-12-04） */
export interface MathQuizTrackStatRow {
  track: string
  questions: number
  correct: number
  firstTry: number
}

// 模型数据接口（用于 JSON 序列化，兼容扩展格式）
interface ModelJsonData {
  id: string
  name: string
  contextLength: number
  isEnabled: boolean
  isRecommended: boolean
  // 扩展字段（可选，用于向后兼容）
  modelType?: string
  inputMode?: string
  outputMode?: string
  capabilities?: CapabilitiesJsonData
  capabilitiesUserModified?: boolean
}

// 能力配置 JSON 数据
interface CapabilitiesJsonData {
  supportsTools: boolean
  supportsReasoning: boolean
  supportsWebSearch: boolean
  supportsVision: boolean
  supportsStreaming: boolean
  supportsMusicGeneration: boolean
  supportsVideoGeneration: boolean
}

// 参数配置 JSON 数据(已废弃,2026/05 后所有采样参数已移到助手层,新写入不再带 parameters 字段)

// 搜索引用 JSON 数据接口（用于序列化）
interface SearchReferenceJsonData {
  id: string
  title: string
  url: string
  snippet: string
  timestamp: number
}

interface DraftAttachmentJsonData {
  id: string
  type: string
  name: string
  filePath: string
  mimeType: string
  size: number
  processState?: string
  parseEngine?: string
  parsedText?: string
  parseError?: string
}

// 数据库服务 - 单例模式
export class DatabaseService {
  private static instance: DatabaseService | null = null
  private rdbStore: relationalStore.RdbStore | null = null
  private isInitialized: boolean = false
  private initPromise: Promise<void> | null = null
  private legacySummaryRepairPromise: Promise<void> | null = null
  private pendingLegacySummaryRepairIds: string[] = []

  private constructor() {
  }

  static getInstance(): DatabaseService {
    if (DatabaseService.instance === null) {
      DatabaseService.instance = new DatabaseService()
    }
    return DatabaseService.instance
  }

  async initialize(context: Context): Promise<void> {
    if (this.isInitialized) {
      return
    }
    if (this.initPromise !== null) {
      await this.initPromise
      return
    }
    this.initPromise = this.doInitialize(context)
    try {
      await this.initPromise
    } finally {
      this.initPromise = null
    }
  }

  private async doInitialize(context: Context): Promise<void> {
    try {
      this.rdbStore = await relationalStore.getRdbStore(context, DB_CONFIG)
      await this.createTables()
      this.isInitialized = true
      // 一次性迁移 prepared_media + EnglishQuizImageIndex Preferences → image_index。
      // fire-and-forget：失败兜底由 runImageIndexMigration 内部 try/catch 兜住，
      // 不阻塞数据库初始化本身。
      this.runImageIndexMigration().catch((e: Object) => {
        console.error('DatabaseService', `runImageIndexMigration crashed: ${JSON.stringify(e)}`)
      })
    } catch (error) {
      console.error('DatabaseService', `Failed to initialize database: ${JSON.stringify(error)}`)
      throw new AppError(
        AppErrorCode.DATABASE_INIT_FAILED,
        '数据库初始化失败',
        toErrorDetail(error as Object),
        false
      )
    }
  }

  private async waitForInitialization(): Promise<void> {
    // 如果已经初始化完成，直接返回
    if (this.isInitialized) {
      return
    }
    // 如果正在初始化，等待初始化完成
    if (this.initPromise !== null) {
      await this.initPromise
      return
    }
    // 如果 initPromise 为 null 但 isInitialized 为 false，说明初始化还未开始
    // 使用轮询等待机制，最长等待 5 秒
    const maxWaitTime = 5000
    const pollInterval = 50
    let waited = 0
    while (!this.isInitialized && waited < maxWaitTime) {
      await new Promise<void>((resolve) => setTimeout(resolve, pollInterval))
      waited += pollInterval
      // 如果初始化已经开始，直接等待其完成
      if (this.initPromise !== null) {
        await this.initPromise
        return
      }
    }
    if (!this.isInitialized) {
      console.warn('DatabaseService', '等待数据库初始化超时，数据加载可能失败')
    }
  }

  private async createTables(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }

    // 创建会话表
    const createSessionsTable = `
      CREATE TABLE IF NOT EXISTS ${TableNames.SESSIONS} (
        id TEXT PRIMARY KEY,
	        title TEXT,
	        model_id TEXT,
	        provider_id TEXT,
	        assistant_id TEXT DEFAULT 'default',
	        created_at INTEGER,
        updated_at INTEGER,
        is_favorite INTEGER DEFAULT 0,
        last_message_preview TEXT DEFAULT '',
        message_count INTEGER DEFAULT 0,
        draft_text TEXT DEFAULT '',
        draft_attachments_json TEXT DEFAULT '',
        sync_version INTEGER DEFAULT 0,
        last_modified INTEGER DEFAULT 0,
        sync_status TEXT DEFAULT 'synced',
        device_id TEXT DEFAULT ''
	      )
	    `

	    const createAssistantsTable = `
	      CREATE TABLE IF NOT EXISTS ${TableNames.ASSISTANTS} (
	        id TEXT PRIMARY KEY,
	        name TEXT,
	        avatar_symbol TEXT,
	        color TEXT,
	        system_prompt TEXT,
	        default_provider_id TEXT,
	        default_model_id TEXT,
	        default_model_name TEXT,
	        temperature_enabled INTEGER DEFAULT 0,
	        temperature REAL DEFAULT 0.7,
	        top_p_enabled INTEGER DEFAULT 0,
	        top_p REAL DEFAULT 1.0,
	        presence_penalty_enabled INTEGER DEFAULT 0,
	        presence_penalty REAL DEFAULT 0,
	        frequency_penalty_enabled INTEGER DEFAULT 0,
	        frequency_penalty REAL DEFAULT 0,
	        reasoning_level_preference TEXT DEFAULT '',
	        enabled_tool_ids_json TEXT DEFAULT '',
	        is_default INTEGER DEFAULT 0,
	        is_preset INTEGER DEFAULT 0,
	        created_at INTEGER,
	        updated_at INTEGER,
	        sort_order INTEGER DEFAULT 0
	      )
	    `

    // 创建消息表
    const createMessagesTable = `
      CREATE TABLE IF NOT EXISTS ${TableNames.MESSAGES} (
        id TEXT PRIMARY KEY,
        session_id TEXT,
        role TEXT,
        content TEXT,
        model_name TEXT,
        timestamp INTEGER,
        reasoning_content TEXT,
        reasoning_signature_blob TEXT DEFAULT '',
        parts_json TEXT DEFAULT '',
        FOREIGN KEY (session_id) REFERENCES ${TableNames.SESSIONS}(id)
      )
    `

    // 创建服务商配置表
    const createProvidersTable = `
      CREATE TABLE IF NOT EXISTS ${TableNames.PROVIDERS} (
        id TEXT PRIMARY KEY,
        name TEXT,
        type TEXT,
        api_style TEXT,
        openai_transport TEXT DEFAULT 'chat_completions',
        api_key TEXT,
        requires_api_key INTEGER DEFAULT 1,
        base_url TEXT,
        is_enabled INTEGER,
        models_json TEXT,
        icon_symbol TEXT,
        brand_color TEXT,
        sort_order INTEGER DEFAULT 0,
        is_preset INTEGER DEFAULT 0,
        icon_path TEXT DEFAULT '',
        custom_headers_json TEXT DEFAULT ''
      )
    `

    // 创建附件表
    const createAttachmentsTable = `
      CREATE TABLE IF NOT EXISTS ${TableNames.ATTACHMENTS} (
        id TEXT PRIMARY KEY,
        message_id TEXT,
        type TEXT,
        name TEXT,
        file_path TEXT,
        mime_type TEXT,
        size INTEGER,
        process_state TEXT DEFAULT 'idle',
        parse_engine TEXT DEFAULT '',
        parsed_text TEXT DEFAULT '',
        parse_error TEXT DEFAULT '',
        FOREIGN KEY (message_id) REFERENCES ${TableNames.MESSAGES}(id)
      )
    `

    // 创建工具事件表
    const createToolEventsTable = `
      CREATE TABLE IF NOT EXISTS ${TableNames.TOOL_EVENTS} (
        id TEXT PRIMARY KEY,
        session_id TEXT,
        message_id TEXT,
        tool_call_id TEXT,
        tool_name TEXT,
        tool_display_name TEXT DEFAULT '',
        source_label TEXT DEFAULT '',
        source_type TEXT DEFAULT '',
        permission_level TEXT DEFAULT 'read',
        tool_arguments TEXT,
        tool_result TEXT,
        status TEXT DEFAULT 'pending',
        created_at INTEGER,
        completed_at INTEGER,
        FOREIGN KEY (session_id) REFERENCES ${TableNames.SESSIONS}(id),
        FOREIGN KEY (message_id) REFERENCES ${TableNames.MESSAGES}(id)
      )
    `

    const createGeneratedMediaTable = `
      CREATE TABLE IF NOT EXISTS ${TableNames.GENERATED_MEDIA} (
        id TEXT PRIMARY KEY,
        type TEXT,
        prompt TEXT,
        provider_id TEXT,
        provider_name TEXT,
        model_id TEXT,
        model_name TEXT,
        file_path TEXT,
        mime_type TEXT,
        aspect_ratio TEXT,
        source_paths_json TEXT,
        request_options_json TEXT DEFAULT '',
        actual_options_json TEXT DEFAULT '',
        revised_prompt TEXT DEFAULT '',
        created_at INTEGER
      )
    `

    const createPuzzleRecordsTable = `
      CREATE TABLE IF NOT EXISTS ${TableNames.PUZZLE_RECORDS} (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        session_id TEXT NOT NULL,
        difficulty INTEGER NOT NULL,
        time_seconds REAL NOT NULL,
        move_count INTEGER NOT NULL,
        completed INTEGER NOT NULL DEFAULT 1,
        created_at INTEGER NOT NULL
      )
    `

    const createStarEventsTable = `
      CREATE TABLE IF NOT EXISTS ${TableNames.STAR_EVENTS} (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        created_at INTEGER NOT NULL,
        activity_type TEXT NOT NULL,
        stars INTEGER NOT NULL,
        tool_call_id TEXT DEFAULT '',
        session_id TEXT DEFAULT '',
        skill_key TEXT DEFAULT '',
        metadata_json TEXT DEFAULT ''
      )
    `

    // math_quiz 每次出题/作答的历史（难度渐进闸门回查最近 20 条，spec §6.1）
    const createMathQuizRecordsTable = `
      CREATE TABLE IF NOT EXISTS ${TableNames.MATH_QUIZ_RECORDS} (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        created_at INTEGER NOT NULL,
        session_id TEXT DEFAULT '',
        tool_call_id TEXT DEFAULT '',
        quiz_type TEXT NOT NULL,
        track TEXT NOT NULL,
        level INTEGER NOT NULL DEFAULT 0,
        purpose TEXT NOT NULL DEFAULT 'practice',
        skill_key TEXT DEFAULT '',
        expression_key TEXT NOT NULL DEFAULT '',
        expression TEXT DEFAULT '',
        question TEXT DEFAULT '',
        correct INTEGER NOT NULL DEFAULT 0,
        first_try INTEGER NOT NULL DEFAULT 0,
        attempts INTEGER NOT NULL DEFAULT 0,
        child_answer TEXT DEFAULT '',
        correct_answer TEXT DEFAULT '',
        counted INTEGER NOT NULL DEFAULT 0,
        metadata_json TEXT DEFAULT ''
      )
    `

    // 每轨一行进度（spec §6.2）
    const createMathQuizProgressTable = `
      CREATE TABLE IF NOT EXISTS ${TableNames.MATH_QUIZ_PROGRESS} (
        track TEXT PRIMARY KEY,
        current_level INTEGER NOT NULL DEFAULT 1,
        correct_at_level INTEGER NOT NULL DEFAULT 0,
        consecutive_wrong INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL
      )
    `

    // 星星礼物商城：礼物目录（内置幂等种子 + 家长自定义，spec §4.1）
    const createGiftsTable = `
      CREATE TABLE IF NOT EXISTS ${TableNames.GIFTS} (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        category TEXT NOT NULL,
        price_stars INTEGER NOT NULL,
        is_builtin INTEGER NOT NULL DEFAULT 0,
        sort_order INTEGER NOT NULL DEFAULT 0,
        enabled INTEGER NOT NULL DEFAULT 1,
        created_at INTEGER NOT NULL
      )
    `

    // 兑换流水（礼物快照字段 name/category/price 落库，礼物后续被改/删不影响历史，spec §4.2）
    const createGiftRedemptionsTable = `
      CREATE TABLE IF NOT EXISTS ${TableNames.GIFT_REDEMPTIONS} (
        id TEXT PRIMARY KEY,
        gift_id TEXT NOT NULL,
        gift_name TEXT NOT NULL,
        category TEXT NOT NULL,
        price_stars INTEGER NOT NULL,
        redeem_code TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending',
        created_at INTEGER NOT NULL,
        picked_at INTEGER NOT NULL DEFAULT 0
      )
    `

    // 每日教学计划表（备课老师每日生成）
    const createDailyLessonPlansTable = `
      CREATE TABLE IF NOT EXISTS ${TableNames.DAILY_LESSON_PLANS} (
        id TEXT PRIMARY KEY,
        plan_date TEXT NOT NULL,
        plan_json TEXT NOT NULL,
        plan_version INTEGER NOT NULL DEFAULT 1,
        status TEXT NOT NULL DEFAULT 'pending',
        error_message TEXT DEFAULT '',
        planner_provider_id TEXT DEFAULT '',
        planner_model_id TEXT DEFAULT '',
        planner_model_name TEXT DEFAULT '',
        session_ids_json TEXT DEFAULT '[]',
        message_count INTEGER DEFAULT 0,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        completed_at INTEGER DEFAULT 0
      )
    `

    // 预生成图片表（小星老师次日优先消费，减少实时生图延迟）
    const createPreparedMediaTable = `
      CREATE TABLE IF NOT EXISTS ${TableNames.PREPARED_MEDIA} (
        id TEXT PRIMARY KEY,
        plan_id TEXT NOT NULL,
        topic_key TEXT NOT NULL,
        topic_module TEXT NOT NULL,
        prompt TEXT NOT NULL,
        revised_prompt TEXT DEFAULT '',
        provider_id TEXT DEFAULT '',
        provider_name TEXT DEFAULT '',
        model_id TEXT DEFAULT '',
        model_name TEXT DEFAULT '',
        file_path TEXT NOT NULL,
        mime_type TEXT DEFAULT 'image/png',
        aspect_ratio TEXT DEFAULT 'square',
        status TEXT NOT NULL DEFAULT 'ready',
        error_message TEXT DEFAULT '',
        consumed_count INTEGER DEFAULT 0,
        last_consumed_at INTEGER DEFAULT 0,
        created_at INTEGER NOT NULL,
        expires_at INTEGER NOT NULL,
        FOREIGN KEY (plan_id) REFERENCES ${TableNames.DAILY_LESSON_PLANS}(id) ON DELETE CASCADE
      )
    `

    // 统一图片索引表：替代 EnglishQuizImageIndex Preferences + prepared_media
    // 两套并行存储。详见 plan: /Users/mac/.claude/plans/adaptive-stirring-feigenbaum.md
    const createImageIndexTable = `
      CREATE TABLE IF NOT EXISTS ${TableNames.IMAGE_INDEX} (
        id TEXT PRIMARY KEY,
        source TEXT NOT NULL,
        key TEXT NOT NULL,
        file_path TEXT NOT NULL,
        prompt TEXT NOT NULL DEFAULT '',
        revised_prompt TEXT NOT NULL DEFAULT '',
        provider_id TEXT NOT NULL DEFAULT '',
        provider_name TEXT NOT NULL DEFAULT '',
        model_id TEXT NOT NULL DEFAULT '',
        model_name TEXT NOT NULL DEFAULT '',
        mime_type TEXT NOT NULL DEFAULT 'image/png',
        aspect_ratio TEXT NOT NULL DEFAULT 'square',
        status TEXT NOT NULL DEFAULT 'ready',
        error_message TEXT NOT NULL DEFAULT '',
        consumed_count INTEGER NOT NULL DEFAULT 0,
        last_consumed_at INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL,
        expires_at INTEGER NOT NULL DEFAULT 0,
        plan_id TEXT,
        FOREIGN KEY (plan_id) REFERENCES ${TableNames.DAILY_LESSON_PLANS}(id) ON DELETE CASCADE
      )
    `

    // 教学风格调整表（评估老师每日产出，14 天滚动；注入小星老师 systemPrompt 末尾）
    const createTeachingStyleAdjustmentsTable = `
      CREATE TABLE IF NOT EXISTS ${TableNames.TEACHING_STYLE_ADJUSTMENTS} (
        id TEXT PRIMARY KEY,
        effective_date TEXT NOT NULL,
        expires_at INTEGER NOT NULL,
        source_weekly_trend_id TEXT DEFAULT '',
        source_session_count INTEGER DEFAULT 0,

        difficulty_tendency TEXT DEFAULT 'current',
        feedback_tone TEXT DEFAULT 'gentle',
        weak_strong_balance TEXT DEFAULT 'balanced',
        learning_pace TEXT DEFAULT 'standard',

        difficulty_rationale TEXT DEFAULT '',
        feedback_rationale TEXT DEFAULT '',
        balance_rationale TEXT DEFAULT '',
        pace_rationale TEXT DEFAULT '',

        evaluator_provider_id TEXT DEFAULT '',
        evaluator_model_id TEXT DEFAULT '',
        evaluator_model_name TEXT DEFAULT '',
        confidence REAL DEFAULT 0,
        status TEXT DEFAULT 'done',
        created_at INTEGER NOT NULL
      )
    `

    // 周级趋势表（评估老师产出，90 天滚动；4 指标 JSON blob）
    const createWeeklyTrendsTable = `
      CREATE TABLE IF NOT EXISTS ${TableNames.WEEKLY_TRENDS} (
        id TEXT PRIMARY KEY,
        week_start_ymd TEXT NOT NULL,
        week_end_ymd TEXT NOT NULL,
        computed_at INTEGER NOT NULL,
        source_window_days INTEGER NOT NULL DEFAULT 7,
        trend_json TEXT NOT NULL
      )
    `

    try {
      await this.rdbStore.executeSql(createSessionsTable)
	      await this.rdbStore.executeSql(createMessagesTable)
	      await this.rdbStore.executeSql(createAssistantsTable)
      await this.rdbStore.executeSql(createProvidersTable)
      await this.rdbStore.executeSql(createAttachmentsTable)
      await this.rdbStore.executeSql(createToolEventsTable)
      await this.rdbStore.executeSql(createGeneratedMediaTable)
      await this.rdbStore.executeSql(createPuzzleRecordsTable)
      await this.rdbStore.executeSql(createStarEventsTable)
      await this.rdbStore.executeSql(createMathQuizRecordsTable)
      await this.rdbStore.executeSql(createMathQuizProgressTable)
      await this.rdbStore.executeSql(createGiftsTable)
      await this.rdbStore.executeSql(createGiftRedemptionsTable)
      await this.rdbStore.executeSql(createDailyLessonPlansTable)
      await this.rdbStore.executeSql(createPreparedMediaTable)
      await this.rdbStore.executeSql(createImageIndexTable)
      await this.rdbStore.executeSql(createTeachingStyleAdjustmentsTable)
      await this.rdbStore.executeSql(createWeeklyTrendsTable)
      // 词汇台账表（重复控制）：events 表冗余 display 列，高频词聚合免 JOIN 主表；
      // FK 为逻辑关联，SQLite 端不启用外键
      const createLearningItemsSql = `CREATE TABLE IF NOT EXISTS learning_items (
      item_key            TEXT PRIMARY KEY,
      subject             TEXT NOT NULL,
      item_type           TEXT NOT NULL,
      display             TEXT NOT NULL,
      skill_key           TEXT DEFAULT '',
      first_taught_at     INTEGER NOT NULL,
      last_seen_at        INTEGER NOT NULL,
      exposure_count      INTEGER NOT NULL DEFAULT 0,
      correct_count       INTEGER NOT NULL DEFAULT 0,
      wrong_count         INTEGER NOT NULL DEFAULT 0,
      mastery             INTEGER NOT NULL DEFAULT 0,
      consecutive_correct  INTEGER NOT NULL DEFAULT 0,
      modes_seen_json     TEXT DEFAULT '[]',
      last_mode           TEXT DEFAULT '',
      last_session_id     TEXT DEFAULT '',
      next_review_at      INTEGER NOT NULL DEFAULT 0,
      mastered_at         INTEGER NOT NULL DEFAULT 0,
      source              TEXT DEFAULT 'session',
      created_at          INTEGER NOT NULL,
      updated_at          INTEGER NOT NULL,
      recognize_tries     INTEGER NOT NULL DEFAULT 0,
      recognize_ok        INTEGER NOT NULL DEFAULT 0,
      listen_tries        INTEGER NOT NULL DEFAULT 0,
      listen_ok           INTEGER NOT NULL DEFAULT 0,
      read_tries          INTEGER NOT NULL DEFAULT 0,
      read_ok             INTEGER NOT NULL DEFAULT 0,
      write_tries         INTEGER NOT NULL DEFAULT 0,
      write_ok            INTEGER NOT NULL DEFAULT 0
    )`
      const createLearningItemEventsSql = `CREATE TABLE IF NOT EXISTS learning_item_events (
      id           TEXT PRIMARY KEY,
      item_key     TEXT NOT NULL,
      session_id   TEXT DEFAULT '',
      mode         TEXT DEFAULT '',
      tool_id      TEXT DEFAULT '',
      served_at    INTEGER NOT NULL,
      answered_at  INTEGER DEFAULT 0,
      is_correct   INTEGER DEFAULT -1,
      display      TEXT DEFAULT ''
    )`
      await this.rdbStore.executeSql(createLearningItemsSql)
      await this.rdbStore.executeSql(createLearningItemEventsSql)
      const createIdxLiSubjectSql = `CREATE INDEX IF NOT EXISTS idx_li_subject ON learning_items(subject)`
      const createIdxLiNextRevSql = `CREATE INDEX IF NOT EXISTS idx_li_next_rev ON learning_items(next_review_at)`
      const createIdxLiMasterySql = `CREATE INDEX IF NOT EXISTS idx_li_mastery ON learning_items(mastery)`
      const createIdxLiLastSeenSql = `CREATE INDEX IF NOT EXISTS idx_li_last_seen ON learning_items(last_seen_at DESC)`
      const createIdxLieItemSql = `CREATE INDEX IF NOT EXISTS idx_lie_item ON learning_item_events(item_key, served_at DESC)`
      const createIdxLieServedSql = `CREATE INDEX IF NOT EXISTS idx_lie_served ON learning_item_events(served_at DESC)`
      const createIdxLieSessionSql = `CREATE INDEX IF NOT EXISTS idx_lie_session ON learning_item_events(session_id)`
      await this.rdbStore.executeSql(createIdxLiSubjectSql)
      await this.rdbStore.executeSql(createIdxLiNextRevSql)
      await this.rdbStore.executeSql(createIdxLiMasterySql)
      await this.rdbStore.executeSql(createIdxLiLastSeenSql)
      await this.rdbStore.executeSql(createIdxLieItemSql)
      await this.rdbStore.executeSql(createIdxLieServedSql)
      await this.rdbStore.executeSql(createIdxLieSessionSql)
      await this.rdbStore.executeSql(
        `CREATE INDEX IF NOT EXISTS idx_generated_media_created_at ON ${TableNames.GENERATED_MEDIA}(created_at DESC)`
      )
      await this.rdbStore.executeSql(
        `CREATE INDEX IF NOT EXISTS idx_star_events_created_at ON ${TableNames.STAR_EVENTS}(created_at)`
      )
      await this.rdbStore.executeSql(
        `CREATE INDEX IF NOT EXISTS idx_math_quiz_records_track_time ON ${TableNames.MATH_QUIZ_RECORDS}(track, created_at DESC)`
      )
      await this.rdbStore.executeSql(
        `CREATE INDEX IF NOT EXISTS idx_math_quiz_records_session_purpose ON ${TableNames.MATH_QUIZ_RECORDS}(session_id, purpose)`
      )
      await this.rdbStore.executeSql(
        `CREATE INDEX IF NOT EXISTS idx_gift_redemptions_created_at ON ${TableNames.GIFT_REDEMPTIONS}(created_at)`
      )
      await this.rdbStore.executeSql(
        `CREATE INDEX IF NOT EXISTS idx_daily_lesson_plans_plan_date ON ${TableNames.DAILY_LESSON_PLANS}(plan_date DESC)`
      )
      await this.rdbStore.executeSql(
        `CREATE UNIQUE INDEX IF NOT EXISTS idx_daily_lesson_plans_plan_date_unique ON ${TableNames.DAILY_LESSON_PLANS}(plan_date)`
      )
      await this.rdbStore.executeSql(
        `CREATE INDEX IF NOT EXISTS idx_prepared_media_topic_key ON ${TableNames.PREPARED_MEDIA}(topic_key)`
      )
      await this.rdbStore.executeSql(
        `CREATE INDEX IF NOT EXISTS idx_prepared_media_status ON ${TableNames.PREPARED_MEDIA}(status)`
      )
      await this.rdbStore.executeSql(
        `CREATE INDEX IF NOT EXISTS idx_prepared_media_expires_at ON ${TableNames.PREPARED_MEDIA}(expires_at)`
      )
      await this.rdbStore.executeSql(
        `CREATE UNIQUE INDEX IF NOT EXISTS idx_image_index_source_key ON ${TableNames.IMAGE_INDEX}(source, key)`
      )
      await this.rdbStore.executeSql(
        `CREATE INDEX IF NOT EXISTS idx_image_index_expires_at ON ${TableNames.IMAGE_INDEX}(expires_at)`
      )
      await this.rdbStore.executeSql(
        `CREATE INDEX IF NOT EXISTS idx_image_index_status ON ${TableNames.IMAGE_INDEX}(status)`
      )
      await this.rdbStore.executeSql(
        `CREATE INDEX IF NOT EXISTS idx_tsa_effective_date ON ${TableNames.TEACHING_STYLE_ADJUSTMENTS}(effective_date DESC)`
      )
      await this.rdbStore.executeSql(
        `CREATE INDEX IF NOT EXISTS idx_tsa_expires_at ON ${TableNames.TEACHING_STYLE_ADJUSTMENTS}(expires_at)`
      )
      await this.rdbStore.executeSql(
        `CREATE INDEX IF NOT EXISTS idx_wt_week_start ON ${TableNames.WEEKLY_TRENDS}(week_start_ymd DESC)`
      )
      // 尝试添加 sort_order 字段（如果表已存在但没有该字段）
      await this.addSortOrderColumnIfNeeded()
      // 尝试添加 reasoning_content 字段（用于推理模型）
      await this.addReasoningContentColumnIfNeeded()
      // 尝试添加 reasoning_signature_blob 字段(用于 OpenAI Responses 跨轮保持推理状态)
      await this.addReasoningSignatureBlobColumnIfNeeded()
      // 尝试添加 parts_json 字段(消息的有序 parts 持久化)
      await this.addMessagePartsJsonColumnIfNeeded()
      // 尝试添加 is_preset 和 icon_path 字段（用于供应商图标管理）
      await this.addProviderIconColumnsIfNeeded()
      await this.addApiPathColumnIfNeeded()
      // 尝试添加 status 字段（教学风格调整表：区分 done/failed 行，便于 failed 行 30min 后重试）
      await this.addTeachingStyleAdjustmentStatusColumnIfNeeded()
      await this.addOpenAITransportColumnIfNeeded()
      await this.addProviderCustomHeadersColumnIfNeeded()
      await this.addProviderRequiresApiKeyColumnIfNeeded()
      await this.addGeneratedMediaOptionColumnsIfNeeded()
      // generated_media 加列：关联 prepared_media 命中率统计
      await this.addGeneratedMediaConsumedColumnsIfNeeded()
      await this.addAttachmentParseColumnsIfNeeded()
      // 尝试添加同步相关字段（为 WebDAV 同步预留）
      await this.addSyncColumnsIfNeeded()
      // 尝试添加会话元信息字段（用于会话列表增强）
      await this.addSessionMetaColumnsIfNeeded()
	      // 尝试添加草稿字段（用于会话级草稿恢复）
	      await this.addSessionDraftColumnsIfNeeded()
	      await this.addSessionAssistantColumnIfNeeded()
	      // 尝试添加搜索引用相关字段（用于联网搜索）
	      await this.addSearchColumnsIfNeeded()
      // 尝试添加工具事件元数据字段（用于通用 tools/MCP）
      await this.addToolEventMetaColumnsIfNeeded()
      // 尝试添加消息 model_id 字段（用于图标匹配）
      await this.addMessageModelIdColumnIfNeeded()
      // 尝试添加助手采样参数列(top_p / presence_penalty / frequency_penalty)
      await this.addAssistantSamplingColumnsIfNeeded()
      // 尝试添加助手预设标记列
      await this.addAssistantPresetColumnIfNeeded()
      // 词汇台账四维掌握度计数列 (2026-11-03, 老库升级)
      await this.addLearningItemSkillColumnsIfNeeded()
	      // 迁移现有供应商数据
	      await this.migrateExistingProviders()
	      await this.ensureDefaultAssistant()
	      await this.ensureKidsSubjectAssistants()
      // 内置礼物幂等种子（spec §4.1，紧随助手种子之后）
      await this.ensureBuiltinGifts()
      // 迁移历史消息: 为 parts_json 为空的助手消息填充 parts
      await this.migrateMessagePartsIfNeeded()
    } catch (error) {
      console.error('DatabaseService', `Failed to create tables: ${JSON.stringify(error)}`)
      throw new AppError(
        AppErrorCode.DATABASE_SCHEMA_INIT_FAILED,
        '数据库表结构初始化失败',
        toErrorDetail(error as Object),
        false
      )
    }
  }

  // 添加 status 字段到 teaching_style_adjustments 表（区分 done/failed 行，便于 failed 行 30min 后重试）
  private async addTeachingStyleAdjustmentStatusColumnIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(
        `ALTER TABLE ${TableNames.TEACHING_STYLE_ADJUSTMENTS} ADD COLUMN status TEXT DEFAULT 'done'`
      )
    } catch (error) {
      // 如果字段已存在，会抛出错误，忽略即可
      console.info('DatabaseService', 'teaching_style_adjustments.status column may already exist')
    }
  }

  // 添加 sort_order 字段（用于数据库升级）
  private async addSortOrderColumnIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.PROVIDERS} ADD COLUMN sort_order INTEGER DEFAULT 0`)
    } catch (error) {
      // 如果字段已存在，会抛出错误，忽略即可
      console.info('DatabaseService', 'sort_order column may already exist')
    }
  }

  // 添加 reasoning_content 字段（用于推理模型）
  private async addReasoningContentColumnIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.MESSAGES} ADD COLUMN reasoning_content TEXT DEFAULT ''`)
    } catch (error) {
      // 如果字段已存在，会抛出错误，忽略即可
      console.info('DatabaseService', 'reasoning_content column may already exist')
    }
  }

  // 添加 reasoning_signature_blob 字段(用于 OpenAI Responses 跨轮保持推理状态)
  private async addReasoningSignatureBlobColumnIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.MESSAGES} ADD COLUMN reasoning_signature_blob TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'reasoning_signature_blob column may already exist')
    }
  }

  // 添加 parts_json 字段(消息有序 parts 的 JSON 持久化)
  private async addMessagePartsJsonColumnIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.MESSAGES} ADD COLUMN parts_json TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'parts_json column may already exist')
    }
  }

  private async addGeneratedMediaOptionColumnsIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.GENERATED_MEDIA} ADD COLUMN request_options_json TEXT DEFAULT ''`)
    } catch (_error) {
      console.info('DatabaseService', 'request_options_json column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.GENERATED_MEDIA} ADD COLUMN actual_options_json TEXT DEFAULT ''`)
    } catch (_error) {
      console.info('DatabaseService', 'actual_options_json column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.GENERATED_MEDIA} ADD COLUMN revised_prompt TEXT DEFAULT ''`)
    } catch (_error) {
      console.info('DatabaseService', 'revised_prompt column may already exist')
    }
  }

  // 给 generated_media 加 prepared_media 关联列（用于预生成图命中率统计）
  private async addGeneratedMediaConsumedColumnsIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.GENERATED_MEDIA} ADD COLUMN prepared_media_id TEXT DEFAULT ''`)
    } catch (_error) {
      console.info('DatabaseService', 'prepared_media_id column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.GENERATED_MEDIA} ADD COLUMN topic_key TEXT DEFAULT ''`)
    } catch (_error) {
      console.info('DatabaseService', 'topic_key column may already exist')
    }
  }

  // 迁移历史消息: 为 parts_json 为空的助手消息从旧字段合成 parts 并持久化
  private async migrateMessagePartsIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      const predicates = new relationalStore.RdbPredicates(TableNames.MESSAGES)
      predicates.equalTo('role', 'assistant')
      predicates.equalTo('parts_json', '')
      const resultSet = await this.rdbStore.query(predicates)
      let count = 0
      try {
        while (resultSet.goToNextRow()) {
          const message = this.buildChatMessageFromResultSet(resultSet)
          if (message.content.trim() === '' && message.reasoningContent.trim() === '' &&
            message.searchReferences.length === 0) {
            continue
          }
          const parts = buildMessagePartsFromLegacy(message)
          if (parts.length === 0) {
            continue
          }
          const partsJson = serializeMessageParts(parts)
          const updateBucket: relationalStore.ValuesBucket = { parts_json: partsJson }
          const updatePredicates = new relationalStore.RdbPredicates(TableNames.MESSAGES)
          updatePredicates.equalTo('id', message.id)
          await this.rdbStore.update(updateBucket, updatePredicates)
          count++
        }
      } finally {
        resultSet.close()
      }
      if (count > 0) {
        console.info('DatabaseService', `Migrated parts for ${count} messages`)
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to migrate message parts: ${JSON.stringify(error)}`)
    }
  }

  // 添加 is_preset 和 icon_path 字段（用于供应商图标管理）
  private async addProviderIconColumnsIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.PROVIDERS} ADD COLUMN is_preset INTEGER DEFAULT 0`)
    } catch (error) {
      console.info('DatabaseService', 'is_preset column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.PROVIDERS} ADD COLUMN icon_path TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'icon_path column may already exist')
    }
    // 添加图标类型相关字段
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.PROVIDERS} ADD COLUMN icon_type TEXT DEFAULT 'svg'`)
    } catch (error) {
      console.info('DatabaseService', 'icon_type column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.PROVIDERS} ADD COLUMN text_icon TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'text_icon column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.PROVIDERS} ADD COLUMN text_icon_bg_color TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'text_icon_bg_color column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.PROVIDERS} ADD COLUMN custom_image_path TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'custom_image_path column may already exist')
    }
  }

  // 迁移现有供应商数据（为图标类型字段设置默认值）
  private async migrateExistingProviders(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      // 查询所有供应商
      const predicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
      const resultSet = await this.rdbStore.query(predicates)

      while (resultSet.goToNextRow()) {
        const id = resultSet.getString(resultSet.getColumnIndex('id'))
        const type = resultSet.getString(resultSet.getColumnIndex('type'))
        let iconType = ''
        try {
          iconType = resultSet.getString(resultSet.getColumnIndex('icon_type'))
        } catch (e) {
          iconType = ''
        }
        let requiresApiKey = true
        try {
          requiresApiKey = resultSet.getLong(resultSet.getColumnIndex('requires_api_key')) === 1
        } catch (e) {
          requiresApiKey = true
        }

        if ((id === 'ollama' || type === 'ollama' || type === 'lmstudio') && requiresApiKey) {
          const updatePredicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
          updatePredicates.equalTo('id', id)
          const valueBucket: relationalStore.ValuesBucket = {
            'requires_api_key': 0
          }
          await this.rdbStore.update(valueBucket, updatePredicates)
          requiresApiKey = false
        }

        // 预设供应商：强制迁移为 TEXT 类型
        if (isPresetProvider(id)) {
          const preset = getPresetProviderById(id)
          if (preset !== null && (iconType === '' || iconType === 'svg')) {
            const updatePredicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
            updatePredicates.equalTo('id', id)
            const valueBucket: relationalStore.ValuesBucket = {
              'icon_type': 'text',
              'icon_path': '',
              'text_icon': preset.textIcon,
              'text_icon_bg_color': preset.textIconBgColor
            }
            await this.rdbStore.update(valueBucket, updatePredicates)
          }
          continue
        }

        // 非预设供应商：保持原有逻辑
        if (iconType === '' || iconType === 'svg') {
          const iconPath = resultSet.getString(resultSet.getColumnIndex('icon_path'))
          const name = resultSet.getString(resultSet.getColumnIndex('name'))

          if (iconPath !== '' && iconPath !== null) {
            const updatePredicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
            updatePredicates.equalTo('id', id)
            const valueBucket: relationalStore.ValuesBucket = {
              'icon_type': 'svg'
            }
            await this.rdbStore.update(valueBucket, updatePredicates)
          } else {
            const config = generateDefaultTextIcon(name)
            const updatePredicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
            updatePredicates.equalTo('id', id)
            const valueBucket: relationalStore.ValuesBucket = {
              'icon_type': 'text',
              'text_icon': config.text,
              'text_icon_bg_color': config.bgColor
            }
            await this.rdbStore.update(valueBucket, updatePredicates)
          }
        }
      }

      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to migrate providers: ${JSON.stringify(error)}`)
    }
  }

  // 添加 api_path 字段（用于自定义 API 路径）
  private async addApiPathColumnIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.PROVIDERS} ADD COLUMN api_path TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'api_path column may already exist')
    }
  }

  private async addProviderRequiresApiKeyColumnIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.PROVIDERS} ADD COLUMN requires_api_key INTEGER DEFAULT 1`)
    } catch (error) {
      console.info('DatabaseService', 'requires_api_key column may already exist')
    }
  }

  // 添加同步相关字段（为 WebDAV 同步预留）
  private async addSyncColumnsIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN sync_version INTEGER DEFAULT 0`)
    } catch (error) {
      console.info('DatabaseService', 'sync_version column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN last_modified INTEGER DEFAULT 0`)
    } catch (error) {
      console.info('DatabaseService', 'last_modified column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN sync_status TEXT DEFAULT 'synced'`)
    } catch (error) {
      console.info('DatabaseService', 'sync_status column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN device_id TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'device_id column may already exist')
    }
  }

  // 添加会话元信息字段（用于会话列表增强）
  private async addSessionMetaColumnsIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN is_favorite INTEGER DEFAULT 0`)
    } catch (error) {
      console.info('DatabaseService', 'is_favorite column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN last_message_preview TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'last_message_preview column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN message_count INTEGER DEFAULT 0`)
    } catch (error) {
      console.info('DatabaseService', 'message_count column may already exist')
    }
  }

	  private async addSessionDraftColumnsIfNeeded(): Promise<void> {
	    if (this.rdbStore === null) {
	      return
	    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN draft_text TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'draft_text column may already exist')
    }
    try {
      await this.rdbStore.executeSql(
        `ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN draft_attachments_json TEXT DEFAULT ''`
      )
    } catch (error) {
      console.info('DatabaseService', 'draft_attachments_json column may already exist')
	    }
	  }

	  private async addSessionAssistantColumnIfNeeded(): Promise<void> {
	    if (this.rdbStore === null) {
	      return
	    }
	    try {
	      await this.rdbStore.executeSql(
	        `ALTER TABLE ${TableNames.SESSIONS} ADD COLUMN assistant_id TEXT DEFAULT '${DEFAULT_ASSISTANT_ID}'`
	      )
	    } catch (error) {
	      console.info('DatabaseService', 'assistant_id column may already exist')
	    }
	    try {
	      await this.rdbStore.executeSql(
	        `UPDATE ${TableNames.SESSIONS} SET assistant_id = '${DEFAULT_ASSISTANT_ID}' WHERE assistant_id IS NULL OR assistant_id = ''`
	      )
	    } catch (error) {
	      console.info('DatabaseService', 'assistant_id backfill skipped')
	    }
	  }

  private async addAttachmentParseColumnsIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.ATTACHMENTS} ADD COLUMN process_state TEXT DEFAULT 'idle'`)
    } catch (error) {
      console.info('DatabaseService', 'process_state column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.ATTACHMENTS} ADD COLUMN parse_engine TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'parse_engine column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.ATTACHMENTS} ADD COLUMN parsed_text TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'parsed_text column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.ATTACHMENTS} ADD COLUMN parse_error TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'parse_error column may already exist')
    }
  }

  // 把 DB 里读出的字符串规范化为 ReasoningLevel 枚举。空串/未知值回落到 OFF。
  // 与 AssistantService.normalizeReasoningLevelString 行为一致; 放 DB 层独立维护,
  // 避免反向依赖 services 包。
  private normalizeReasoningLevelString(value: string): ReasoningLevel {
    const lower = value.trim().toLowerCase()
    if (lower === ReasoningLevel.AUTO) {
      return ReasoningLevel.AUTO
    }
    if (lower === ReasoningLevel.LOW) {
      return ReasoningLevel.LOW
    }
    if (lower === ReasoningLevel.MEDIUM) {
      return ReasoningLevel.MEDIUM
    }
    if (lower === ReasoningLevel.HIGH) {
      return ReasoningLevel.HIGH
    }
    if (lower === ReasoningLevel.XHIGH) {
      return ReasoningLevel.XHIGH
    }
    return ReasoningLevel.OFF
  }

	  private assistantToValueBucket(assistant: Assistant, includeId: boolean = true): relationalStore.ValuesBucket {
	    const now = Date.now()
	    if (assistant.updatedAt <= 0) {
	      assistant.updatedAt = now
	    }
	    if (assistant.createdAt <= 0) {
	      assistant.createdAt = now
	    }
	    const valueBucket: relationalStore.ValuesBucket = {
	      name: assistant.name,
	      avatar_symbol: assistant.avatarSymbol,
	      color: assistant.color,
	      system_prompt: assistant.systemPrompt,
	      default_provider_id: assistant.defaultProviderId,
	      default_model_id: assistant.defaultModelId,
	      default_model_name: assistant.defaultModelName,
	      temperature_enabled: assistant.temperatureEnabled ? 1 : 0,
	      temperature: assistant.temperature,
	      top_p_enabled: assistant.topPEnabled ? 1 : 0,
	      top_p: assistant.topP,
	      presence_penalty_enabled: assistant.presencePenaltyEnabled ? 1 : 0,
	      presence_penalty: assistant.presencePenalty,
	      frequency_penalty_enabled: assistant.frequencyPenaltyEnabled ? 1 : 0,
	      frequency_penalty: assistant.frequencyPenalty,
	      reasoning_level_preference: assistant.reasoningLevel,
	      enabled_tool_ids_json: JSON.stringify(assistant.enabledToolIds || []),
	      context_message_count: assistant.contextMessageCount || 0,
	      max_output_tokens: assistant.maxOutputTokens || 0,
	      is_default: assistant.isDefault ? 1 : 0,
	      is_preset: assistant.isPreset ? 1 : 0,
	      created_at: assistant.createdAt,
	      updated_at: assistant.updatedAt,
	      sort_order: assistant.sortOrder
	    }
	    if (includeId) {
	      valueBucket.id = assistant.id
	    }
	    return valueBucket
	  }

	  private buildAssistantFromResultSet(resultSet: relationalStore.ResultSet): Assistant {
	    const assistant = new Assistant(
	      this.safeGetString(resultSet, 'id'),
	      this.safeGetString(resultSet, 'name')
	    )
	    assistant.avatarSymbol = this.safeGetString(resultSet, 'avatar_symbol', 'AI')
	    assistant.color = this.safeGetString(resultSet, 'color', DEFAULT_PRIMARY_COLOR)
	    assistant.systemPrompt = this.safeGetString(resultSet, 'system_prompt')
	    assistant.defaultProviderId = this.safeGetString(resultSet, 'default_provider_id')
	    assistant.defaultModelId = this.safeGetString(resultSet, 'default_model_id')
	    assistant.defaultModelName = this.safeGetString(resultSet, 'default_model_name')
	    try {
	      assistant.temperatureEnabled = resultSet.getLong(resultSet.getColumnIndex('temperature_enabled')) === 1
	    } catch (error) {
	      assistant.temperatureEnabled = false
	    }
	    try {
	      assistant.temperature = resultSet.getDouble(resultSet.getColumnIndex('temperature'))
	    } catch (error) {
	      assistant.temperature = 0.7
	    }
	    try {
	      assistant.topPEnabled = resultSet.getLong(resultSet.getColumnIndex('top_p_enabled')) === 1
	    } catch (error) {
	      assistant.topPEnabled = false
	    }
	    try {
	      assistant.topP = resultSet.getDouble(resultSet.getColumnIndex('top_p'))
	    } catch (error) {
	      assistant.topP = 1.0
	    }
	    try {
	      assistant.presencePenaltyEnabled = resultSet.getLong(resultSet.getColumnIndex('presence_penalty_enabled')) === 1
	    } catch (error) {
	      assistant.presencePenaltyEnabled = false
	    }
	    try {
	      assistant.presencePenalty = resultSet.getDouble(resultSet.getColumnIndex('presence_penalty'))
	    } catch (error) {
	      assistant.presencePenalty = 0
	    }
	    try {
	      assistant.frequencyPenaltyEnabled = resultSet.getLong(resultSet.getColumnIndex('frequency_penalty_enabled')) === 1
	    } catch (error) {
	      assistant.frequencyPenaltyEnabled = false
	    }
	    try {
	      assistant.frequencyPenalty = resultSet.getDouble(resultSet.getColumnIndex('frequency_penalty'))
	    } catch (error) {
	      assistant.frequencyPenalty = 0
	    }
	    try {
	      const raw = this.safeGetString(resultSet, 'enabled_tool_ids_json')
	      if (raw.length > 0) {
	        const parsed = JSON.parse(raw) as string[]
	        assistant.enabledToolIds = Array.isArray(parsed) ? parsed : []
	      } else {
	        assistant.enabledToolIds = []
	      }
	    } catch (error) {
	      assistant.enabledToolIds = []
	    }
	    try {
	      // 旧库可能没有 reasoning_level_preference 列(老版本未迁移), 容错回 OFF。
	      const rawLevel = this.safeGetString(resultSet, 'reasoning_level_preference')
	      assistant.reasoningLevel = this.normalizeReasoningLevelString(rawLevel)
	    } catch (error) {
	      assistant.reasoningLevel = ReasoningLevel.OFF
	    }
	    try {
	      assistant.contextMessageCount = resultSet.getLong(resultSet.getColumnIndex('context_message_count'))
	    } catch (error) {
	      assistant.contextMessageCount = 0
	    }
	    try {
	      assistant.maxOutputTokens = resultSet.getLong(resultSet.getColumnIndex('max_output_tokens'))
	    } catch (error) {
	      assistant.maxOutputTokens = 0
	    }
	    try {
	      assistant.isDefault = resultSet.getLong(resultSet.getColumnIndex('is_default')) === 1
	    } catch (error) {
	      assistant.isDefault = assistant.id === DEFAULT_ASSISTANT_ID
	    }
	    try {
	      assistant.isPreset = resultSet.getLong(resultSet.getColumnIndex('is_preset')) === 1
	    } catch (error) {
	      assistant.isPreset = false
	    }
	    try {
	      assistant.createdAt = resultSet.getLong(resultSet.getColumnIndex('created_at'))
	    } catch (error) {
	      assistant.createdAt = Date.now()
	    }
	    try {
	      assistant.updatedAt = resultSet.getLong(resultSet.getColumnIndex('updated_at'))
	    } catch (error) {
	      assistant.updatedAt = assistant.createdAt
	    }
	    try {
	      assistant.sortOrder = resultSet.getLong(resultSet.getColumnIndex('sort_order'))
	    } catch (error) {
	      assistant.sortOrder = assistant.isDefault ? 0 : assistant.createdAt
	    }
	    if (assistant.id === DEFAULT_ASSISTANT_ID) {
	      assistant.isDefault = true
	    }
	    return assistant
	  }

	  private async ensureDefaultAssistant(): Promise<void> {
	    if (this.rdbStore === null) {
	      return
	    }
	    const existing = await this.queryAssistantByIdNoWait(DEFAULT_ASSISTANT_ID)
	    if (existing !== null) {
	      let needUpdate = false
	      if (!existing.isDefault) {
	        existing.isDefault = true
	        needUpdate = true
	      }
	      // 迁移旧名称：将"默认助手"更新为"小星老师"
	      if (existing.name === '默认助手') {
	        existing.name = '小星老师'
	        existing.avatarSymbol = '⭐'
	        existing.color = '#FF9F43'
	        needUpdate = true
	      }
	      // 迁移系统提示词：为空或旧版内容的默认助手统一更新为锁定版本
	      if (existing.systemPrompt !== DEFAULT_ASSISTANT_SYSTEM_PROMPT) {
	        existing.systemPrompt = DEFAULT_ASSISTANT_SYSTEM_PROMPT
	        needUpdate = true
	      }
	      // 迁移工具白名单：为空或旧版内容的默认助手统一更新为锁定版本
	      const existingToolIdsSorted = [...existing.enabledToolIds].sort()
	      const lockedToolIdsSorted = [...DEFAULT_ASSISTANT_LOCKED_TOOL_IDS].sort()
	      if (JSON.stringify(existingToolIdsSorted) !== JSON.stringify(lockedToolIdsSorted)) {
	        existing.enabledToolIds = [...DEFAULT_ASSISTANT_LOCKED_TOOL_IDS]
	        needUpdate = true
	      }
	      if (needUpdate) {
	        const predicates = new relationalStore.RdbPredicates(TableNames.ASSISTANTS)
	        predicates.equalTo('id', DEFAULT_ASSISTANT_ID)
	        try {
	          await this.rdbStore.update(this.assistantToValueBucket(existing, false), predicates)
	        } catch (error) {
	          console.error('DatabaseService', `Failed to update default assistant: ${JSON.stringify(error)}`)
	        }
	      }
	      return
	    }
	    try {
	      await this.rdbStore.insert(TableNames.ASSISTANTS, this.assistantToValueBucket(createDefaultAssistant()))
	    } catch (error) {
	      console.error('DatabaseService', `Failed to create default assistant: ${JSON.stringify(error)}`)
	    }
	  }

	  /**
	   * 确保 4 个儿童学科助手存在（spec 2026-09-15 §3.3）。
	   * 幂等：老用户升级后启动自动补建；已存在则与内置规范对账——
	   * normalizeAssistant 只覆盖写路径（create/save），加载路径不规范化，
	   * 因此版本升级修订 systemPrompt/锁定工具/元数据后，DB 旧值靠这里对齐。
	   * 全部字段一致时跳过写入（每次启动都跑，必须便宜且幂等）。
	   */
	  private async ensureKidsSubjectAssistants(): Promise<void> {
	    if (this.rdbStore === null) {
	      return
	    }
	    const subjectAssistants: Assistant[] = createKidsSubjectAssistants()
	    for (let i = 0; i < subjectAssistants.length; i++) {
	      const assistant: Assistant = subjectAssistants[i]
	      const existing = await this.queryAssistantByIdNoWait(assistant.id)
	      if (existing !== null) {
	        await this.reconcileKidsSubjectAssistant(existing)
	        continue
	      }
	      try {
	        await this.rdbStore.insert(TableNames.ASSISTANTS, this.assistantToValueBucket(assistant))
	      } catch (error) {
	        console.error('DatabaseService',
	          `Failed to create kids subject assistant ${assistant.id}: ${JSON.stringify(error)}`)
	      }
	    }
	  }

	  /**
	   * 内置礼物幂等种子（spec §4.1）：INSERT OR IGNORE，升级不重复、不覆盖用户态。
	   * 调用时机: createTables 流程内、ensureKidsSubjectAssistants() 之后。
	   */
	  private async ensureBuiltinGifts(): Promise<void> {
	    if (this.rdbStore === null) {
	      return
	    }
	    for (let i = 0; i < BUILTIN_GIFTS.length; i++) {
	      const spec = BUILTIN_GIFTS[i]
	      const bucket: relationalStore.ValuesBucket = {
	        id: builtinGiftId(i),
	        name: spec.name,
	        category: spec.category,
	        price_stars: spec.priceStars,
	        is_builtin: 1,
	        sort_order: i + 1,
	        enabled: 1,
	        created_at: Date.now()
	      }
	      try {
	        await this.rdbStore.insert(TableNames.GIFTS, bucket, relationalStore.ConflictResolution.ON_CONFLICT_IGNORE)
	      } catch (error) {
	        console.error('DatabaseService', `Failed to seed builtin gift ${i}: ${JSON.stringify(error)}`)
	      }
	    }
	  }

	  /**
	   * 已存在的学科助手与 getBuiltInAssistantSpec 对账：name/avatarSymbol/color/
	   * systemPrompt/sortOrder/enabledToolIds（排序 join 比较，ArkTS 无数组深比较）
	   * 任一不同则以规范值更新（保留 id/createdAt，updatedAt = now）；一致则不写。
	   */
	  private async reconcileKidsSubjectAssistant(existing: Assistant): Promise<void> {
	    const spec: KidsSubjectAssistantSpec | null = getBuiltInAssistantSpec(existing.id)
	    if (spec === null) {
	      return
	    }
	    const existingToolIdsKey: string = [...existing.enabledToolIds].sort().join(',')
	    const specToolIdsKey: string = [...spec.lockedToolIds].sort().join(',')
	    const needUpdate: boolean = existing.name !== spec.name ||
	      existing.avatarSymbol !== spec.avatarSymbol ||
	      existing.color !== spec.color ||
	      existing.systemPrompt !== spec.systemPrompt ||
	      existing.sortOrder !== spec.sortOrder ||
	      existingToolIdsKey !== specToolIdsKey
	    if (!needUpdate || this.rdbStore === null) {
	      return
	    }
	    existing.name = spec.name
	    existing.avatarSymbol = spec.avatarSymbol
	    existing.color = spec.color
	    existing.systemPrompt = spec.systemPrompt
	    existing.sortOrder = spec.sortOrder
	    existing.enabledToolIds = [...spec.lockedToolIds]
	    existing.updatedAt = Date.now()
	    const predicates = new relationalStore.RdbPredicates(TableNames.ASSISTANTS)
	    predicates.equalTo('id', existing.id)
	    try {
	      await this.rdbStore.update(this.assistantToValueBucket(existing, false), predicates)
	    } catch (error) {
	      console.error('DatabaseService',
	        `Failed to reconcile kids subject assistant ${existing.id}: ${(error as BusinessError).message ?? String(error)}`)
	    }
	  }

  // 添加搜索引用相关字段（用于联网搜索）
  private async addSearchColumnsIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.MESSAGES} ADD COLUMN search_query TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'search_query column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.MESSAGES} ADD COLUMN search_engine TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'search_engine column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.MESSAGES} ADD COLUMN search_source TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'search_source column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.MESSAGES} ADD COLUMN search_references TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'search_references column may already exist')
    }
  }

  // 添加 model_id 字段到消息表（用于图标匹配）
  private async addMessageModelIdColumnIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.MESSAGES} ADD COLUMN model_id TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'messages model_id column may already exist')
    }
  }

  // 添加助手采样参数列(温度之外的 top_p / presence_penalty / frequency_penalty)
  // 旧库初始只有 temperature_enabled / temperature,这里把另外三对开关 + 数值列补齐。
  private async addAssistantSamplingColumnsIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    const columns: string[] = [
      `top_p_enabled INTEGER DEFAULT 0`,
      `top_p REAL DEFAULT 1.0`,
      `presence_penalty_enabled INTEGER DEFAULT 0`,
      `presence_penalty REAL DEFAULT 0`,
      `frequency_penalty_enabled INTEGER DEFAULT 0`,
      `frequency_penalty REAL DEFAULT 0`,
      `reasoning_level_preference TEXT DEFAULT ''`,
      `enabled_tool_ids_json TEXT DEFAULT ''`,
      `context_message_count INTEGER DEFAULT 0`,
      `max_output_tokens INTEGER DEFAULT 0`
    ]
    for (const def of columns) {
      try {
        await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.ASSISTANTS} ADD COLUMN ${def}`)
      } catch (error) {
        // 列已存在会抛错,忽略
      }
    }
  }

  private async addAssistantPresetColumnIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.ASSISTANTS} ADD COLUMN is_preset INTEGER DEFAULT 0`)
    } catch (error) {
      console.info('DatabaseService', 'is_preset column may already exist')
    }
  }

  /** 词汇台账四维掌握度计数列 (2026-11-03): 老库逐列 ALTER, 已存在会抛错并忽略 */
  private async addLearningItemSkillColumnsIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    const columns: string[] = [
      'recognize_tries', 'recognize_ok', 'listen_tries', 'listen_ok',
      'read_tries', 'read_ok', 'write_tries', 'write_ok'
    ]
    for (let i = 0; i < columns.length; i++) {
      try {
        await this.rdbStore.executeSql(
          `ALTER TABLE ${TableNames.LEARNING_ITEMS} ADD COLUMN ${columns[i]} INTEGER NOT NULL DEFAULT 0`)
      } catch (error) {
        // 列已存在会抛错, 忽略
      }
    }
  }

  private normalizePreview(content: string): string {
    if (content === '') {
      return ''
    }
    const normalized = content.replace(/\s+/g, ' ').trim()
    if (normalized.length === 0) {
      return ''
    }
    if (normalized.length <= 48) {
      return normalized
    }
    return normalized.substring(0, 48) + '...'
  }

  private buildDraftTitle(content: string): string {
    const normalized = content.replace(/\s+/g, ' ').trim()
    if (normalized.length === 0) {
      return '新对话'
    }
    if (normalized.length <= 20) {
      return normalized
    }
    return normalized.substring(0, 20) + '...'
  }

  private buildDraftPreview(content: string, attachments: MessageAttachment[]): string {
    const preview = this.normalizePreview(content)
    if (preview !== '') {
      return preview
    }
    if (attachments.length === 0) {
      return ''
    }
    return attachments[0].name !== '' ? attachments[0].name : ''
  }

  private serializeDraftAttachments(attachments: MessageAttachment[]): string {
    if (attachments.length === 0) {
      return ''
    }
    const serialized: DraftAttachmentJsonData[] = []
    for (let i = 0; i < attachments.length; i++) {
      serialized.push({
        id: attachments[i].id,
        type: attachments[i].type,
        name: attachments[i].name,
        filePath: attachments[i].filePath,
        mimeType: attachments[i].mimeType,
        size: attachments[i].size,
        processState: attachments[i].processState,
        parseEngine: attachments[i].parseEngine,
        parsedText: attachments[i].parsedText,
        parseError: attachments[i].parseError
      })
    }
    return JSON.stringify(serialized)
  }

  private parseDraftAttachments(raw: string): MessageAttachment[] {
    if (raw === '') {
      return []
    }
    try {
      const parsed = JSON.parse(raw) as DraftAttachmentJsonData[]
      const attachments: MessageAttachment[] = []
      for (let i = 0; i < parsed.length; i++) {
        const attachment = new MessageAttachment(
          parsed[i].id,
          parsed[i].type === AttachmentType.IMAGE ? AttachmentType.IMAGE : AttachmentType.FILE,
          parsed[i].name,
          parsed[i].filePath,
          parsed[i].mimeType,
          parsed[i].size
        )
        attachment.processState = parsed[i].processState ?? attachment.processState
        attachment.parseEngine = parsed[i].parseEngine ?? ''
        attachment.parsedText = parsed[i].parsedText ?? ''
        attachment.parseError = parsed[i].parseError ?? ''
        attachments.push(attachment)
      }
      return attachments
    } catch (error) {
      console.error('DatabaseService', `Failed to parse draft attachments: ${JSON.stringify(error)}`)
      return []
    }
  }

  private async getMessageSessionId(messageId: string): Promise<string> {
    if (this.rdbStore === null) {
      return ''
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.MESSAGES)
    predicates.equalTo('id', messageId)
    try {
      const resultSet = await this.rdbStore.query(predicates)
      if (resultSet.goToNextRow()) {
        const sessionId = resultSet.getString(resultSet.getColumnIndex('session_id'))
        resultSet.close()
        return sessionId
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to get message session id: ${JSON.stringify(error)}`)
    }
    return ''
  }

  private async refreshSessionSummary(sessionId: string, notifyListRefresh: boolean = true): Promise<void> {
    if (this.rdbStore === null || sessionId === '') {
      return
    }

    let messageCount = 0
    let latestTimestamp = 0
    let latestPreview = ''

    const predicates = new relationalStore.RdbPredicates(TableNames.MESSAGES)
    predicates.equalTo('session_id', sessionId)
    predicates.orderByDesc('timestamp')
    try {
      const resultSet = await this.rdbStore.query(predicates)
      while (resultSet.goToNextRow()) {
        messageCount = messageCount + 1
        if (messageCount === 1) {
          latestTimestamp = resultSet.getLong(resultSet.getColumnIndex('timestamp'))
          latestPreview = this.normalizePreview(resultSet.getString(resultSet.getColumnIndex('content')) || '')
        }
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to refresh session summary: ${JSON.stringify(error)}`)
      return
    }

    let valueBucket: relationalStore.ValuesBucket
    if (latestTimestamp > 0) {
      valueBucket = {
        message_count: messageCount,
        last_message_preview: latestPreview,
        updated_at: latestTimestamp
      }
    } else {
      valueBucket = {
        message_count: messageCount,
        last_message_preview: latestPreview
      }
    }
    const updatePredicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
    updatePredicates.equalTo('id', sessionId)
    try {
      await this.rdbStore.update(valueBucket, updatePredicates)
      if (notifyListRefresh) {
        setAppUiStateValue(AppStorageKeys.SESSION_LIST_REFRESH_AT, Date.now())
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to update session summary: ${JSON.stringify(error)}`)
    }
  }

  private scheduleLegacySummaryRepair(sessionIds: string[]): void {
    for (let i = 0; i < sessionIds.length; i++) {
      this.addUniqueSessionId(this.pendingLegacySummaryRepairIds, sessionIds[i])
    }
    if (this.pendingLegacySummaryRepairIds.length === 0 || this.legacySummaryRepairPromise !== null) {
      return
    }
    this.legacySummaryRepairPromise = this.runLegacySummaryRepairQueue()
    this.legacySummaryRepairPromise.finally(() => {
      this.legacySummaryRepairPromise = null
      if (this.pendingLegacySummaryRepairIds.length > 0) {
        this.scheduleLegacySummaryRepair([])
      }
    })
  }

  private async runLegacySummaryRepairQueue(): Promise<void> {
    let repaired = false
    while (this.pendingLegacySummaryRepairIds.length > 0) {
      const sessionId = this.pendingLegacySummaryRepairIds[0]
      this.pendingLegacySummaryRepairIds.splice(0, 1)
      if (sessionId === undefined || sessionId === '') {
        continue
      }
      await this.refreshSessionSummary(sessionId, false)
      repaired = true
    }
    if (repaired) {
      setAppUiStateValue(AppStorageKeys.SESSION_LIST_REFRESH_AT, Date.now())
    }
  }

	  private addUniqueSessionId(list: string[], sessionId: string): void {
	    if (sessionId === '') {
	      return
    }
    for (let i = 0; i < list.length; i++) {
      if (list[i] === sessionId) {
        return
      }
    }
	    list.push(sessionId)
	  }

	  // ============ 助手操作 ============

	  private async queryAssistantByIdNoWait(assistantId: string): Promise<Assistant | null> {
	    if (this.rdbStore === null || assistantId === '') {
	      return null
	    }
	    const predicates = new relationalStore.RdbPredicates(TableNames.ASSISTANTS)
	    predicates.equalTo('id', assistantId)
	    try {
	      const resultSet = await this.rdbStore.query(predicates)
	      if (resultSet.goToNextRow()) {
	        const assistant = this.buildAssistantFromResultSet(resultSet)
	        resultSet.close()
	        return assistant
	      }
	      resultSet.close()
	    } catch (error) {
	      console.error('DatabaseService', `Failed to get assistant: ${JSON.stringify(error)}`)
	    }
	    return null
	  }

	  private async getNextAssistantSortOrder(): Promise<number> {
	    if (this.rdbStore === null) {
	      return 1
	    }
	    const predicates = new relationalStore.RdbPredicates(TableNames.ASSISTANTS)
	    predicates.orderByDesc('sort_order')
	    try {
	      const resultSet = await this.rdbStore.query(predicates)
	      let nextSortOrder = 1
	      if (resultSet.goToNextRow()) {
	        nextSortOrder = resultSet.getLong(resultSet.getColumnIndex('sort_order')) + 1
	      }
	      resultSet.close()
	      return nextSortOrder <= 0 ? 1 : nextSortOrder
	    } catch (error) {
	      console.error('DatabaseService', `Failed to get next assistant sort order: ${JSON.stringify(error)}`)
	      return 1
	    }
	  }

	  async getAllAssistants(): Promise<Assistant[]> {
	    await this.waitForInitialization()
	    if (this.rdbStore === null) {
	      return []
	    }
	    const assistants: Assistant[] = []
	    const predicates = new relationalStore.RdbPredicates(TableNames.ASSISTANTS)
	    predicates.orderByAsc('sort_order')
	    try {
	      const resultSet = await this.rdbStore.query(predicates)
	      while (resultSet.goToNextRow()) {
	        assistants.push(this.buildAssistantFromResultSet(resultSet))
	      }
	      resultSet.close()
	    } catch (error) {
	      console.error('DatabaseService', `Failed to get assistants: ${JSON.stringify(error)}`)
	    }
	    if (assistants.length === 0) {
	      const fallback = createDefaultAssistant()
	      await this.createAssistant(fallback)
	      assistants.push(fallback)
	    }
	    return assistants
	  }

	  async getAssistant(assistantId: string): Promise<Assistant | null> {
	    await this.waitForInitialization()
	    return await this.queryAssistantByIdNoWait(assistantId)
	  }

	  async createAssistant(assistant: Assistant): Promise<void> {
	    await this.waitForInitialization()
	    if (this.rdbStore === null) {
	      return
	    }
	    if (assistant.id === '') {
	      assistant.id = Date.now().toString() + Math.random().toString(36).substring(2, 9)
	    }
	    if (assistant.id === DEFAULT_ASSISTANT_ID) {
	      assistant.isDefault = true
	    } else if (assistant.sortOrder <= 0) {
	      assistant.sortOrder = await this.getNextAssistantSortOrder()
	    }
	    const now = Date.now()
	    if (assistant.createdAt <= 0) {
	      assistant.createdAt = now
	    }
	    assistant.updatedAt = now
	    try {
	      await this.rdbStore.insert(TableNames.ASSISTANTS, this.assistantToValueBucket(assistant))
	    } catch (error) {
	      console.error('DatabaseService', `Failed to create assistant: ${JSON.stringify(error)}`)
	    }
	  }

	  async saveAssistant(assistant: Assistant): Promise<void> {
	    await this.waitForInitialization()
	    if (this.rdbStore === null || assistant.id === '') {
	      return
	    }
	    if (assistant.id === DEFAULT_ASSISTANT_ID) {
	      assistant.isDefault = true
	    }
	    assistant.updatedAt = Date.now()
	    const predicates = new relationalStore.RdbPredicates(TableNames.ASSISTANTS)
	    predicates.equalTo('id', assistant.id)
	    try {
	      const existing = await this.queryAssistantByIdNoWait(assistant.id)
	      if (existing === null) {
	        await this.rdbStore.insert(TableNames.ASSISTANTS, this.assistantToValueBucket(assistant))
	      } else {
	        await this.rdbStore.update(this.assistantToValueBucket(assistant, false), predicates)
	      }
	    } catch (error) {
	      console.error('DatabaseService', `Failed to save assistant: ${JSON.stringify(error)}`)
	    }
	  }

	  async deleteAssistant(assistantId: string): Promise<boolean> {
	    await this.waitForInitialization()
	    if (this.rdbStore === null || assistantId === '' || assistantId === DEFAULT_ASSISTANT_ID) {
	      return false
	    }
	    try {
	      const sessionValueBucket: relationalStore.ValuesBucket = {
	        assistant_id: DEFAULT_ASSISTANT_ID
	      }
	      const sessionPredicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
	      sessionPredicates.equalTo('assistant_id', assistantId)
	      await this.rdbStore.update(sessionValueBucket, sessionPredicates)

	      const predicates = new relationalStore.RdbPredicates(TableNames.ASSISTANTS)
	      predicates.equalTo('id', assistantId)
	      await this.rdbStore.delete(predicates)
	      setAppUiStateValue(AppStorageKeys.SESSION_LIST_REFRESH_AT, Date.now())
	      return true
	    } catch (error) {
	      console.error('DatabaseService', `Failed to delete assistant: ${JSON.stringify(error)}`)
	      return false
	    }
	  }

	  async getAssistantSessionCount(assistantId: string): Promise<number> {
	    await this.waitForInitialization()
	    if (this.rdbStore === null || assistantId === '') {
	      return 0
	    }
	    const predicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
	    predicates.equalTo('assistant_id', assistantId)
	    try {
	      const resultSet = await this.rdbStore.query(predicates)
	      let count = 0
	      while (resultSet.goToNextRow()) {
	        count++
	      }
	      resultSet.close()
	      return count
	    } catch (error) {
	      console.error('DatabaseService', `Failed to count assistant sessions: ${JSON.stringify(error)}`)
	      return 0
	    }
	  }

	  async saveAssistantSortOrders(assistants: Assistant[]): Promise<void> {
	    await this.waitForInitialization()
	    if (this.rdbStore === null) {
	      return
	    }
	    for (let i = 0; i < assistants.length; i++) {
	      const assistant = assistants[i]
	      const sortOrder = i
	      assistant.sortOrder = sortOrder
	      const predicates = new relationalStore.RdbPredicates(TableNames.ASSISTANTS)
	      predicates.equalTo('id', assistant.id)
	      const valueBucket: relationalStore.ValuesBucket = {
	        sort_order: sortOrder
	      }
	      try {
	        await this.rdbStore.update(valueBucket, predicates)
	      } catch (error) {
	        console.error('DatabaseService', `Failed to save assistant order: ${JSON.stringify(error)}`)
	      }
	    }
	    setAppUiStateValue(AppStorageKeys.SESSION_LIST_REFRESH_AT, Date.now())
	  }

	  // ============ 会话操作 ============

  // 创建新会话
  async createSession(session: ChatSession): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = {
      id: session.id,
	      title: session.title,
	      model_id: session.modelId,
	      provider_id: session.providerId,  // 使用会话的 providerId 字段
	      assistant_id: session.assistantId !== '' ? session.assistantId : DEFAULT_ASSISTANT_ID,
	      created_at: session.createdAt,
      updated_at: session.updatedAt,
      is_favorite: session.isFavorite ? 1 : 0,
      last_message_preview: session.lastMessagePreview,
      message_count: session.messageCount,
      draft_text: session.draftText,
      draft_attachments_json: this.serializeDraftAttachments(session.draftAttachments)
    }
    try {
      await this.rdbStore.insert(TableNames.SESSIONS, valueBucket)
    } catch (error) {
      console.error('DatabaseService', `Failed to create session: ${JSON.stringify(error)}`)
    }
  }

  // 更新会话
  async updateSession(session: ChatSession): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = {
	      title: session.title,
	      model_id: session.modelId,
	      provider_id: session.providerId,
	      assistant_id: session.assistantId !== '' ? session.assistantId : DEFAULT_ASSISTANT_ID,
	      updated_at: Date.now()
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
    predicates.equalTo('id', session.id)
    try {
      await this.rdbStore.update(valueBucket, predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to update session: ${JSON.stringify(error)}`)
    }
  }

  private async addOpenAITransportColumnIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(
        `ALTER TABLE ${TableNames.PROVIDERS} ADD COLUMN openai_transport TEXT DEFAULT 'chat_completions'`
      )
    } catch (error) {
      console.info('DatabaseService', 'openai_transport column may already exist')
    }
  }

  private async addProviderCustomHeadersColumnIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.PROVIDERS} ADD COLUMN custom_headers_json TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'custom_headers_json column may already exist')
    }
  }

  private async addToolEventMetaColumnsIfNeeded(): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.TOOL_EVENTS} ADD COLUMN tool_display_name TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'tool_display_name column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.TOOL_EVENTS} ADD COLUMN source_label TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'source_label column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.TOOL_EVENTS} ADD COLUMN source_type TEXT DEFAULT ''`)
    } catch (error) {
      console.info('DatabaseService', 'source_type column may already exist')
    }
    try {
      await this.rdbStore.executeSql(`ALTER TABLE ${TableNames.TOOL_EVENTS} ADD COLUMN permission_level TEXT DEFAULT 'read'`)
    } catch (error) {
      console.info('DatabaseService', 'permission_level column may already exist')
    }
  }

  // 仅更新会话当前模型选择（不修改 updated_at，避免切模型时打乱会话排序）
  async updateSessionModelSelection(sessionId: string, modelId: string, providerId: string): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null || sessionId === '') {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = {
      model_id: modelId,
      provider_id: providerId
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
    predicates.equalTo('id', sessionId)
    try {
      await this.rdbStore.update(valueBucket, predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to update session model selection: ${JSON.stringify(error)}`)
    }
  }

  // 仅更新会话标题（不修改 updated_at，避免改变会话时间排序）
  async updateSessionTitle(sessionId: string, title: string): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = {
      title: title
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
    predicates.equalTo('id', sessionId)
    try {
      await this.rdbStore.update(valueBucket, predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to update session title: ${JSON.stringify(error)}`)
    }
  }

  async updateSessionDraft(sessionId: string, draftText: string, draftAttachments: MessageAttachment[]): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null || sessionId === '') {
      return
    }

    let messageCount = 0
    const queryPredicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
    queryPredicates.equalTo('id', sessionId)
    try {
      const resultSet = await this.rdbStore.query(queryPredicates)
      if (resultSet.goToNextRow()) {
        try {
          messageCount = resultSet.getLong(resultSet.getColumnIndex('message_count'))
        } catch (e) {
          messageCount = 0
        }
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to query session draft meta: ${JSON.stringify(error)}`)
      return
    }

    const valueBucket: relationalStore.ValuesBucket = {
      draft_text: draftText,
      draft_attachments_json: this.serializeDraftAttachments(draftAttachments)
    }
    if (messageCount === 0) {
      valueBucket.title = this.buildDraftTitle(draftText)
      valueBucket.last_message_preview = this.buildDraftPreview(draftText, draftAttachments)
      valueBucket.updated_at = Date.now()
    }

    const updatePredicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
    updatePredicates.equalTo('id', sessionId)
    try {
      await this.rdbStore.update(valueBucket, updatePredicates)
      setAppUiStateValue(AppStorageKeys.SESSION_LIST_REFRESH_AT, Date.now())
    } catch (error) {
      console.error('DatabaseService', `Failed to update session draft: ${JSON.stringify(error)}`)
    }
  }
  async toggleSessionFavorite(sessionId: string): Promise<boolean> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return false
    }

    const predicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
    predicates.equalTo('id', sessionId)
    try {
      const resultSet = await this.rdbStore.query(predicates)
      if (!resultSet.goToNextRow()) {
        resultSet.close()
        return false
      }
      let currentValue = false
      try {
        currentValue = resultSet.getLong(resultSet.getColumnIndex('is_favorite')) === 1
      } catch (e) {
        currentValue = false
      }
      resultSet.close()

      const nextValue = !currentValue
      const valueBucket: relationalStore.ValuesBucket = {
        is_favorite: nextValue ? 1 : 0
      }
      await this.rdbStore.update(valueBucket, predicates)
      return nextValue
    } catch (error) {
      console.error('DatabaseService', `Failed to toggle session favorite: ${JSON.stringify(error)}`)
      return false
    }
  }

  // 更新会话时间戳（用于导入时恢复原始时间）
  async updateSessionTimestamps(sessionId: string, createdAt: number, updatedAt: number): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = {
      created_at: createdAt,
      updated_at: updatedAt
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
    predicates.equalTo('id', sessionId)
    try {
      await this.rdbStore.update(valueBucket, predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to update session timestamps: ${JSON.stringify(error)}`)
    }
  }

  // 删除会话及其消息
  async deleteSession(sessionId: string): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    try {
      // 删除消息
      const messagePredicates = new relationalStore.RdbPredicates(TableNames.MESSAGES)
      messagePredicates.equalTo('session_id', sessionId)
      await this.rdbStore.delete(messagePredicates)

      // 删除会话
      const sessionPredicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
      sessionPredicates.equalTo('id', sessionId)
      await this.rdbStore.delete(sessionPredicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to delete session: ${JSON.stringify(error)}`)
    }
  }

  // 获取所有会话
  async getAllSessions(repairLegacySummary: boolean = true): Promise<ChatSession[]> {
    try {
      await this.waitForInitialization()
    } catch (error) {
      console.error('DatabaseService', `Failed to wait for database initialization: ${JSON.stringify(error)}`)
      return []
    }
    if (this.rdbStore === null) {
      return []
    }
    const sessions: ChatSession[] = []
    const legacySummaryRepairIds: string[] = []
    const predicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
    predicates.orderByDesc('updated_at')
    try {
      const resultSet = await this.rdbStore.query(predicates)
      while (resultSet.goToNextRow()) {
        // 获取 provider_id 列索引，兼容旧数据库（可能不存在该列）
	        let providerId = ''
	        try {
	          const providerIdIndex = resultSet.getColumnIndex('provider_id')
	          if (providerIdIndex >= 0) {
	            providerId = resultSet.getString(providerIdIndex)
	          }
	        } catch (e) {
	          // 列不存在，使用默认值
	        }
	        const assistantId = this.safeGetString(resultSet, 'assistant_id', DEFAULT_ASSISTANT_ID)

	        const session = new ChatSession(
	          resultSet.getString(resultSet.getColumnIndex('id')),
	          resultSet.getString(resultSet.getColumnIndex('title')),
	          resultSet.getString(resultSet.getColumnIndex('model_id')),
	          providerId,
	          assistantId !== '' ? assistantId : DEFAULT_ASSISTANT_ID
	        )
        session.createdAt = resultSet.getLong(resultSet.getColumnIndex('created_at'))
        session.updatedAt = resultSet.getLong(resultSet.getColumnIndex('updated_at'))
        try {
          session.isFavorite = resultSet.getLong(resultSet.getColumnIndex('is_favorite')) === 1
        } catch (e) {
          session.isFavorite = false
        }
        try {
          session.lastMessagePreview = resultSet.getString(resultSet.getColumnIndex('last_message_preview')) || ''
        } catch (e) {
          session.lastMessagePreview = ''
        }
        try {
          session.messageCount = resultSet.getLong(resultSet.getColumnIndex('message_count'))
        } catch (e) {
          session.messageCount = 0
        }
        try {
          session.draftText = resultSet.getString(resultSet.getColumnIndex('draft_text')) || ''
        } catch (e) {
          session.draftText = ''
        }
        try {
          session.draftAttachments = this.parseDraftAttachments(
            resultSet.getString(resultSet.getColumnIndex('draft_attachments_json')) || ''
          )
        } catch (e) {
          session.draftAttachments = []
        }
        sessions.push(session)
      }
      resultSet.close()

      if (repairLegacySummary) {
        // 兼容旧数据：回填放到后台队列里，避免首页首屏被历史修复任务卡住
        for (let i = 0; i < sessions.length; i++) {
          if (sessions[i].messageCount === 0 &&
            sessions[i].lastMessagePreview === '' &&
            sessions[i].updatedAt > sessions[i].createdAt) {
            this.addUniqueSessionId(legacySummaryRepairIds, sessions[i].id)
          }
        }
        this.scheduleLegacySummaryRepair(legacySummaryRepairIds)
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to get sessions: ${JSON.stringify(error)}`)
    }
    return sessions
  }

  /**
   * 备课老师专用：按 assistant_id + 时间范围查询轻量级 session 列表（仅 id/title/createdAt/updatedAt/messageCount）
   * 不触发 legacy 修复、不加载 draft 字段，避免和 getAllSessions 抢主线程。
   */
  async getSessionsByAssistantAndDate(
    assistantId: string,
    rangeStartMs: number,
    rangeEndMs: number
  ): Promise<ChatSession[]> {
    const result: ChatSession[] = []
    try {
      await this.waitForInitialization()
    } catch (error) {
      console.error('DatabaseService', `Failed to wait for database init: ${JSON.stringify(error)}`)
      return result
    }
    if (this.rdbStore === null || assistantId === '') {
      return result
    }
    try {
      const predicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
      predicates.equalTo('assistant_id', assistantId)
      predicates.greaterThanOrEqualTo('updated_at', rangeStartMs)
      predicates.lessThan('updated_at', rangeEndMs)
      predicates.orderByAsc('updated_at')
      const resultSet = await this.rdbStore.query(predicates)
      try {
        while (resultSet.goToNextRow()) {
          const session = new ChatSession(
            resultSet.getString(resultSet.getColumnIndex('id')),
            resultSet.getString(resultSet.getColumnIndex('title')),
            resultSet.getString(resultSet.getColumnIndex('model_id')),
            this.safeGetString(resultSet, 'provider_id'),
            assistantId
          )
          session.createdAt = resultSet.getLong(resultSet.getColumnIndex('created_at'))
          session.updatedAt = resultSet.getLong(resultSet.getColumnIndex('updated_at'))
          try {
            session.messageCount = resultSet.getLong(resultSet.getColumnIndex('message_count'))
          } catch (_e) {
            session.messageCount = 0
          }
          result.push(session)
        }
      } finally {
        resultSet.close()
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to get sessions by assistant and date: ${JSON.stringify(error)}`)
    }
    return result
  }

  // 获取单个会话
  async getSession(sessionId: string): Promise<ChatSession | null> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return null
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.SESSIONS)
    predicates.equalTo('id', sessionId)
    try {
      const resultSet = await this.rdbStore.query(predicates)
      if (resultSet.goToNextRow()) {
        // 获取 provider_id 列索引，兼容旧数据库（可能不存在该列）
	        let providerId = ''
	        try {
	          const providerIdIndex = resultSet.getColumnIndex('provider_id')
	          if (providerIdIndex >= 0) {
	            providerId = resultSet.getString(providerIdIndex)
	          }
	        } catch (e) {
	          // 列不存在，使用默认值
	        }
	        const assistantId = this.safeGetString(resultSet, 'assistant_id', DEFAULT_ASSISTANT_ID)

	        const session = new ChatSession(
	          resultSet.getString(resultSet.getColumnIndex('id')),
	          resultSet.getString(resultSet.getColumnIndex('title')),
	          resultSet.getString(resultSet.getColumnIndex('model_id')),
	          providerId,
	          assistantId !== '' ? assistantId : DEFAULT_ASSISTANT_ID
	        )
        session.createdAt = resultSet.getLong(resultSet.getColumnIndex('created_at'))
        session.updatedAt = resultSet.getLong(resultSet.getColumnIndex('updated_at'))
        try {
          session.isFavorite = resultSet.getLong(resultSet.getColumnIndex('is_favorite')) === 1
        } catch (e) {
          session.isFavorite = false
        }
        try {
          session.lastMessagePreview = resultSet.getString(resultSet.getColumnIndex('last_message_preview')) || ''
        } catch (e) {
          session.lastMessagePreview = ''
        }
        try {
          session.messageCount = resultSet.getLong(resultSet.getColumnIndex('message_count'))
        } catch (e) {
          session.messageCount = 0
        }
        try {
          session.draftText = resultSet.getString(resultSet.getColumnIndex('draft_text')) || ''
        } catch (e) {
          session.draftText = ''
        }
        try {
          session.draftAttachments = this.parseDraftAttachments(
            resultSet.getString(resultSet.getColumnIndex('draft_attachments_json')) || ''
          )
        } catch (e) {
          session.draftAttachments = []
        }
        resultSet.close()
        return session
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to get session: ${JSON.stringify(error)}`)
    }
    return null
  }

  // ============ 消息操作 ============

  // 添加消息
  async addMessage(sessionId: string, message: ChatMessage, refreshSummary: boolean = true): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    ensureMessageParts(message)

    // 将 searchReferences 数组序列化为 JSON 字符串
    let searchReferencesJson = ''
    if (message.searchReferences.length > 0) {
      const refsArray: SearchReferenceJsonData[] = []
      for (let i = 0; i < message.searchReferences.length; i++) {
        const ref = message.searchReferences[i]
        refsArray.push({
          id: ref.id,
          title: ref.title,
          url: ref.url,
          snippet: ref.snippet,
          timestamp: ref.timestamp
        })
      }
      searchReferencesJson = JSON.stringify(refsArray)
    }

    const valueBucket: relationalStore.ValuesBucket = {
      id: message.id,
      session_id: sessionId,
      role: message.role,
      content: message.content,
      model_name: message.modelName,
      model_id: message.modelId || '',
      timestamp: message.timestamp,
      reasoning_content: message.reasoningContent,
      reasoning_signature_blob: message.reasoningSignatureBlob || '',
      parts_json: serializeMessageParts(message.parts),
      // 保存搜索引用数据
      search_query: message.searchQuery || '',
      search_engine: message.searchEngine || '',
      search_source: message.searchSource || '',
      search_references: searchReferencesJson
    }
    try {
      await this.rdbStore.insert(TableNames.MESSAGES, valueBucket)

      // 保存附件
      if (message.attachments.length > 0) {
        for (let i = 0; i < message.attachments.length; i++) {
          const attachment = message.attachments[i]
          await this.addAttachment(message.id, attachment)
        }
      }

      // 同步会话摘要、计数和更新时间
      if (refreshSummary) {
        await this.refreshSessionSummary(sessionId)
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to add message: ${JSON.stringify(error)}`)
    }
  }

  async updateMessageParts(messageId: string, partsJson: string): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null || partsJson.trim() === '') {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = {
      parts_json: partsJson
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.MESSAGES)
    predicates.equalTo('id', messageId)
    try {
      await this.rdbStore.update(valueBucket, predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to update message parts: ${JSON.stringify(error)}`)
    }
  }

  async refreshSessionSummaryForSession(sessionId: string): Promise<void> {
    await this.waitForInitialization()
    await this.refreshSessionSummary(sessionId)
  }

  private buildAttachmentValueBucket(messageId: string, attachment: MessageAttachment): relationalStore.ValuesBucket {
    const valueBucket: relationalStore.ValuesBucket = {
      id: attachment.id,
      message_id: messageId,
      type: attachment.type,
      name: attachment.name,
      file_path: attachment.filePath,
      mime_type: attachment.mimeType,
      size: attachment.size,
      process_state: attachment.processState,
      parse_engine: attachment.parseEngine,
      parsed_text: attachment.parsedText,
      parse_error: attachment.parseError
    }
    return valueBucket
  }

  // 添加附件
  private async addAttachment(messageId: string, attachment: MessageAttachment): Promise<void> {
    if (this.rdbStore === null) {
      return
    }
    const valueBucket = this.buildAttachmentValueBucket(messageId, attachment)
    try {
      await this.rdbStore.insert(TableNames.ATTACHMENTS, valueBucket)
    } catch (error) {
      console.error('DatabaseService', `Failed to add attachment: ${JSON.stringify(error)}`)
    }
  }

  // 获取消息的附件
  private async getAttachments(messageId: string): Promise<MessageAttachment[]> {
    if (this.rdbStore === null) {
      return []
    }
    const attachments: MessageAttachment[] = []
    const predicates = new relationalStore.RdbPredicates(TableNames.ATTACHMENTS)
    predicates.equalTo('message_id', messageId)
    try {
      const resultSet = await this.rdbStore.query(predicates)
      while (resultSet.goToNextRow()) {
        const typeStr = resultSet.getString(resultSet.getColumnIndex('type'))
        const attachmentType = typeStr === 'image' ? AttachmentType.IMAGE : AttachmentType.FILE
        const attachment = new MessageAttachment(
          resultSet.getString(resultSet.getColumnIndex('id')),
          attachmentType,
          resultSet.getString(resultSet.getColumnIndex('name')),
          resultSet.getString(resultSet.getColumnIndex('file_path')),
          resultSet.getString(resultSet.getColumnIndex('mime_type')),
          resultSet.getLong(resultSet.getColumnIndex('size'))
        )
        this.applyAttachmentParseFields(resultSet, attachment)
        attachments.push(attachment)
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to get attachments: ${JSON.stringify(error)}`)
    }
    return attachments
  }

  private async getAttachmentsByMessageIds(messageIds: string[]): Promise<Map<string, MessageAttachment[]>> {
    const attachmentsMap = new Map<string, MessageAttachment[]>()
    if (this.rdbStore === null || messageIds.length === 0) {
      return attachmentsMap
    }

    const chunkSize = 200
    for (let start = 0; start < messageIds.length; start += chunkSize) {
      const chunk = messageIds.slice(start, start + chunkSize)
      const predicates = new relationalStore.RdbPredicates(TableNames.ATTACHMENTS)
      predicates.in('message_id', chunk)

      try {
        const resultSet = await this.rdbStore.query(predicates)
        while (resultSet.goToNextRow()) {
          const typeStr = resultSet.getString(resultSet.getColumnIndex('type'))
          const attachmentType = typeStr === 'image' ? AttachmentType.IMAGE : AttachmentType.FILE
          const messageId = resultSet.getString(resultSet.getColumnIndex('message_id'))
          const attachment = new MessageAttachment(
            resultSet.getString(resultSet.getColumnIndex('id')),
            attachmentType,
            resultSet.getString(resultSet.getColumnIndex('name')),
            resultSet.getString(resultSet.getColumnIndex('file_path')),
            resultSet.getString(resultSet.getColumnIndex('mime_type')),
            resultSet.getLong(resultSet.getColumnIndex('size'))
          )
          this.applyAttachmentParseFields(resultSet, attachment)
          const existing = attachmentsMap.get(messageId)
          if (existing !== undefined) {
            existing.push(attachment)
          } else {
            attachmentsMap.set(messageId, [attachment])
          }
        }
        resultSet.close()
      } catch (error) {
        console.error('DatabaseService', `Failed to batch get attachments: ${JSON.stringify(error)}`)
      }
    }

    return attachmentsMap
  }

  private buildChatMessageFromResultSet(resultSet: relationalStore.ResultSet): ChatMessage {
    const roleStr = this.safeGetString(resultSet, 'role')
    let role: MessageRole = MessageRole.USER
    if (roleStr === 'assistant') {
      role = MessageRole.ASSISTANT
    } else if (roleStr === 'system') {
      role = MessageRole.SYSTEM
    }
    const message = new ChatMessage(
      this.safeGetString(resultSet, 'id'),
      role,
      this.safeGetString(resultSet, 'content'),
      this.safeGetString(resultSet, 'model_name')
    )
    message.modelId = this.safeGetString(resultSet, 'model_id')
    message.timestamp = this.safeGetLong(resultSet, 'timestamp')
    message.reasoningContent = this.safeGetString(resultSet, 'reasoning_content')
    message.reasoningSignatureBlob = this.safeGetString(resultSet, 'reasoning_signature_blob')
    message.parts = deserializeMessageParts(this.safeGetString(resultSet, 'parts_json'))
    message.searchQuery = this.safeGetString(resultSet, 'search_query')
    message.searchEngine = this.safeGetString(resultSet, 'search_engine')
    message.searchSource = this.safeGetString(resultSet, 'search_source')

    try {
      const searchReferencesJson = this.safeGetString(resultSet, 'search_references')
      if (searchReferencesJson.length > 0) {
        const refsArray = JSON.parse(searchReferencesJson) as SearchReferenceJsonData[]
        for (let i = 0; i < refsArray.length; i++) {
          const refData = refsArray[i]
          const ref = new SearchReference(
            refData.id,
            refData.title,
            refData.url,
            refData.snippet
          )
          ref.timestamp = refData.timestamp
          message.searchReferences.push(ref)
        }
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to parse search references: ${JSON.stringify(error)}`)
    }
    return message
  }

  private async populateAttachmentsForMessages(messages: ChatMessage[]): Promise<void> {
    if (messages.length === 0) {
      return
    }
    const messageIds: string[] = []
    for (let i = 0; i < messages.length; i++) {
      messageIds.push(messages[i].id)
    }
    const attachmentsMap = await this.getAttachmentsByMessageIds(messageIds)
    for (let i = 0; i < messages.length; i++) {
      const attachments = attachmentsMap.get(messages[i].id)
      messages[i].attachments = attachments !== undefined ? attachments : []
    }
  }

  private async queryMessagesByPredicates(
    predicates: relationalStore.RdbPredicates,
    limit: number = 0
  ): Promise<ChatMessage[]> {
    const messages: ChatMessage[] = []
    if (this.rdbStore === null) {
      return messages
    }
    try {
      const resultSet = await this.rdbStore.query(predicates)
      try {
        while (resultSet.goToNextRow()) {
          if (limit > 0 && messages.length >= limit) {
            break
          }
          messages.push(this.buildChatMessageFromResultSet(resultSet))
        }
      } finally {
        resultSet.close()
      }
      await this.populateAttachmentsForMessages(messages)
    } catch (error) {
      console.error('DatabaseService', `Failed to query messages: ${JSON.stringify(error)}`)
    }
    return messages
  }

  // 获取会话的所有消息
  async getMessages(sessionId: string): Promise<ChatMessage[]> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return []
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.MESSAGES)
    predicates.equalTo('session_id', sessionId)
    predicates.orderByAsc('timestamp')
    return await this.queryMessagesByPredicates(predicates)
  }

  // 删除消息
  async deleteMessage(messageId: string): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    const sessionId = await this.getMessageSessionId(messageId)
    try {
      // 先删除附件记录（不删除文件，可能被重新生成复用）
      const attachmentPredicates = new relationalStore.RdbPredicates(TableNames.ATTACHMENTS)
      attachmentPredicates.equalTo('message_id', messageId)
      await this.rdbStore.delete(attachmentPredicates)

      const predicates = new relationalStore.RdbPredicates(TableNames.MESSAGES)
      predicates.equalTo('id', messageId)
      await this.rdbStore.delete(predicates)

      if (sessionId !== '') {
        await this.refreshSessionSummary(sessionId)
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to delete message: ${JSON.stringify(error)}`)
    }
  }

  // 批量删除消息
  async deleteMessagesByIds(messageIds: string[]): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    if (messageIds.length === 0) {
      return
    }
    try {
      const touchedSessionIds: string[] = []
      for (let i = 0; i < messageIds.length; i++) {
        const sessionId = await this.getMessageSessionId(messageIds[i])
        this.addUniqueSessionId(touchedSessionIds, sessionId)

        // 先删除附件记录（不删除文件，可能被重新生成复用）
        const attachmentPredicates = new relationalStore.RdbPredicates(TableNames.ATTACHMENTS)
        attachmentPredicates.equalTo('message_id', messageIds[i])
        await this.rdbStore.delete(attachmentPredicates)

        const predicates = new relationalStore.RdbPredicates(TableNames.MESSAGES)
        predicates.equalTo('id', messageIds[i])
        await this.rdbStore.delete(predicates)
      }
      for (let i = 0; i < touchedSessionIds.length; i++) {
        await this.refreshSessionSummary(touchedSessionIds[i])
      }
      console.info('DatabaseService', `Deleted ${messageIds.length} messages with attachments`)
    } catch (error) {
      console.error('DatabaseService', `Failed to delete messages: ${JSON.stringify(error)}`)
    }
  }

  // 更新消息内容
  async updateMessageContent(messageId: string, content: string): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = {
      content: content
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.MESSAGES)
    predicates.equalTo('id', messageId)
    try {
      await this.rdbStore.update(valueBucket, predicates)

      const sessionId = await this.getMessageSessionId(messageId)
      if (sessionId !== '') {
        await this.refreshSessionSummary(sessionId)
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to update message: ${JSON.stringify(error)}`)
    }
  }

  // 更新消息附件
  async updateMessageAttachments(messageId: string, attachments: MessageAttachment[]): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    try {
      // 1. 先删除该消息的所有附件
      const deletePredicates = new relationalStore.RdbPredicates(TableNames.ATTACHMENTS)
      deletePredicates.equalTo('message_id', messageId)
      await this.rdbStore.delete(deletePredicates)

      // 2. 插入新的附件
      for (let i = 0; i < attachments.length; i++) {
        const attachment = attachments[i]
        const valueBucket = this.buildAttachmentValueBucket(messageId, attachment)
        await this.rdbStore.insert(TableNames.ATTACHMENTS, valueBucket)
      }
      console.info('DatabaseService', `Updated attachments for message ${messageId}: ${attachments.length} attachments`)
    } catch (error) {
      console.error('DatabaseService', `Failed to update message attachments: ${JSON.stringify(error)}`)
    }
  }

  // ============ 生成图片图库 ============

  async insertGeneratedMedia(media: GeneratedMedia): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = {
      id: media.id,
      type: media.type,
      prompt: media.prompt,
      provider_id: media.providerId,
      provider_name: media.providerName,
      model_id: media.modelId,
      model_name: media.modelName,
      file_path: media.filePath,
      mime_type: media.mimeType,
      aspect_ratio: media.aspectRatio,
      source_paths_json: media.sourcePathsJson,
      request_options_json: media.requestOptionsJson,
      actual_options_json: media.actualOptionsJson,
      revised_prompt: media.revisedPrompt,
      prepared_media_id: media.preparedMediaId,
      topic_key: media.topicKey,
      created_at: media.createdAt
    }
    try {
      const predicates = new relationalStore.RdbPredicates(TableNames.GENERATED_MEDIA)
      predicates.equalTo('id', media.id)
      const resultSet = await this.rdbStore.query(predicates)
      const exists = resultSet.goToNextRow()
      resultSet.close()
      if (exists) {
        await this.rdbStore.update(valueBucket, predicates)
      } else {
        await this.rdbStore.insert(TableNames.GENERATED_MEDIA, valueBucket)
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to insert generated media: ${JSON.stringify(error)}`)
    }
  }

  async getGeneratedMediaList(limit: number = 200): Promise<GeneratedMedia[]> {
    await this.waitForInitialization()
    const result: GeneratedMedia[] = []
    if (this.rdbStore === null) {
      return result
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.GENERATED_MEDIA)
    predicates.orderByDesc('created_at')
    if (limit > 0) {
      predicates.limitAs(limit)
    }
    try {
      const resultSet = await this.rdbStore.query(predicates)
      while (resultSet.goToNextRow()) {
        result.push(this.buildGeneratedMediaFromResultSet(resultSet))
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to get generated media: ${JSON.stringify(error)}`)
    }
    return result
  }

  async deleteGeneratedMedia(id: string): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null || id === '') {
      return
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.GENERATED_MEDIA)
    predicates.equalTo('id', id)
    try {
      await this.rdbStore.delete(predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to delete generated media: ${JSON.stringify(error)}`)
    }
  }

  private buildGeneratedMediaFromResultSet(resultSet: relationalStore.ResultSet): GeneratedMedia {
    const media = new GeneratedMedia()
    media.id = this.safeGetString(resultSet, 'id')
    media.type = this.safeGetString(resultSet, 'type')
    media.prompt = this.safeGetString(resultSet, 'prompt')
    media.providerId = this.safeGetString(resultSet, 'provider_id')
    media.providerName = this.safeGetString(resultSet, 'provider_name')
    media.modelId = this.safeGetString(resultSet, 'model_id')
    media.modelName = this.safeGetString(resultSet, 'model_name')
    media.filePath = this.safeGetString(resultSet, 'file_path')
    media.mimeType = this.safeGetString(resultSet, 'mime_type', 'image/png')
    media.aspectRatio = this.safeGetString(resultSet, 'aspect_ratio')
    media.sourcePathsJson = this.safeGetString(resultSet, 'source_paths_json')
    media.requestOptionsJson = this.safeGetString(resultSet, 'request_options_json')
    media.actualOptionsJson = this.safeGetString(resultSet, 'actual_options_json')
    media.revisedPrompt = this.safeGetString(resultSet, 'revised_prompt')
    media.preparedMediaId = this.safeGetString(resultSet, 'prepared_media_id')
    media.topicKey = this.safeGetString(resultSet, 'topic_key')
    try {
      media.createdAt = resultSet.getLong(resultSet.getColumnIndex('created_at'))
    } catch (_error) {
      media.createdAt = 0
    }
    return media
  }

  // ============ 服务商操作 ============

  // 保存服务商配置
  async saveProvider(provider: ModelProvider, insertAtFront: boolean = false): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }

    // 将 models 数组转换为 JSON 字符串（使用扩展格式）
    const modelsArray: ModelJsonData[] = []
    for (let i = 0; i < provider.models.length; i++) {
      const model = provider.models[i]

      // 构建能力配置对象
      const capabilitiesData: CapabilitiesJsonData = {
        supportsTools: model.capabilities.supportsTools,
        supportsReasoning: model.capabilities.supportsReasoning,
        supportsWebSearch: model.capabilities.supportsWebSearch,
        supportsVision: model.capabilities.supportsVision,
        supportsStreaming: model.capabilities.supportsStreaming,
        supportsMusicGeneration: model.capabilities.supportsMusicGeneration,
        supportsVideoGeneration: model.capabilities.supportsVideoGeneration
      }

      // 构建模型数据对象
      const modelObj: ModelJsonData = {
        id: model.id,
        name: model.name,
        contextLength: model.contextLength,
        isEnabled: model.isEnabled,
        isRecommended: model.isRecommended,
        modelType: model.modelType,
        inputMode: model.inputMode,
        outputMode: model.outputMode,
        capabilities: capabilitiesData,
        capabilitiesUserModified: model.capabilitiesUserModified
      }
      modelsArray.push(modelObj)
    }
    const modelsJson = JSON.stringify(modelsArray)

    const valueBucket: relationalStore.ValuesBucket = {
      id: provider.id,
      name: provider.name,
      type: provider.type,
      api_style: provider.apiStyle,
      openai_transport: provider.openaiTransport,
      api_key: provider.apiKey,
      requires_api_key: provider.requiresApiKey ? 1 : 0,
      base_url: provider.baseUrl,
      is_enabled: provider.isConnected ? 1 : 0,
      models_json: modelsJson,
      icon_symbol: provider.iconSymbol,
      brand_color: '',
      is_preset: provider.isPreset ? 1 : 0,
      icon_path: provider.iconPath,
      api_path: provider.apiPath,
      custom_headers_json: provider.customHeadersJson,
      icon_type: provider.iconType,
      text_icon: provider.textIcon,
      text_icon_bg_color: provider.textIconBgColor,
      custom_image_path: provider.customImagePath
    }

    try {
      // 先检查是否存在
      const predicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
      predicates.equalTo('id', provider.id)
      const resultSet = await this.rdbStore.query(predicates)
      const exists = resultSet.goToNextRow()
      resultSet.close()

      if (exists) {
        await this.rdbStore.update(valueBucket, predicates)
      } else {
        valueBucket.sort_order = insertAtFront ? 0 : await this.getNextProviderSortOrder()
        if (insertAtFront) {
          await this.rdbStore.executeSql(`UPDATE ${TableNames.PROVIDERS} SET sort_order = sort_order + 1`)
        }
        await this.rdbStore.insert(TableNames.PROVIDERS, valueBucket)
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to save provider: ${JSON.stringify(error)}`)
    }
  }

  private async getNextProviderSortOrder(): Promise<number> {
    if (this.rdbStore === null) {
      return 0
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
    predicates.orderByDesc('sort_order')
    try {
      const resultSet = await this.rdbStore.query(predicates)
      let nextSortOrder = 0
      if (resultSet.goToNextRow()) {
        nextSortOrder = resultSet.getLong(resultSet.getColumnIndex('sort_order')) + 1
      }
      resultSet.close()
      return nextSortOrder
    } catch (error) {
      console.error('DatabaseService', `Failed to get next provider sort order: ${JSON.stringify(error)}`)
      return 0
    }
  }

  // 获取所有服务商配置
  async getAllProviders(): Promise<ProviderConfig[]> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return []
    }
    const providers: ProviderConfig[] = []
    const predicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
    predicates.orderByAsc('sort_order')
    try {
      const resultSet = await this.rdbStore.query(predicates)
      while (resultSet.goToNextRow()) {
        // 安全读取 is_preset 字段
        let isPreset = false
        try {
          isPreset = resultSet.getLong(resultSet.getColumnIndex('is_preset')) === 1
        } catch (e) {
          isPreset = false
        }
        // 安全读取 icon_path 字段
        let iconPath = ''
        try {
          iconPath = resultSet.getString(resultSet.getColumnIndex('icon_path'))
        } catch (e) {
          iconPath = ''
        }
        // 安全读取 api_path 字段
        let apiPath = ''
        try {
          apiPath = resultSet.getString(resultSet.getColumnIndex('api_path'))
        } catch (e) {
          apiPath = ''
        }
        let openaiTransport = 'chat_completions'
        try {
          openaiTransport = resultSet.getString(resultSet.getColumnIndex('openai_transport'))
        } catch (e) {
          openaiTransport = 'chat_completions'
        }
        // 安全读取图标类型相关字段
        let iconType = 'svg'
        try {
          iconType = resultSet.getString(resultSet.getColumnIndex('icon_type'))
        } catch (e) {
          iconType = 'svg'
        }
        let textIcon = ''
        try {
          textIcon = resultSet.getString(resultSet.getColumnIndex('text_icon'))
        } catch (e) {
          textIcon = ''
        }
        let textIconBgColor = ''
        try {
          textIconBgColor = resultSet.getString(resultSet.getColumnIndex('text_icon_bg_color'))
        } catch (e) {
          textIconBgColor = ''
        }
        let customImagePath = ''
        try {
          customImagePath = resultSet.getString(resultSet.getColumnIndex('custom_image_path'))
        } catch (e) {
          customImagePath = ''
        }
        let customHeadersJson = ''
        try {
          customHeadersJson = resultSet.getString(resultSet.getColumnIndex('custom_headers_json'))
        } catch (e) {
          customHeadersJson = ''
        }
        let requiresApiKey = true
        try {
          requiresApiKey = resultSet.getLong(resultSet.getColumnIndex('requires_api_key')) === 1
        } catch (e) {
          requiresApiKey = true
        }

        const config: ProviderConfig = {
          id: resultSet.getString(resultSet.getColumnIndex('id')),
          name: resultSet.getString(resultSet.getColumnIndex('name')),
          type: resultSet.getString(resultSet.getColumnIndex('type')),
          apiStyle: resultSet.getString(resultSet.getColumnIndex('api_style')),
          openaiTransport: openaiTransport,
          apiKey: resultSet.getString(resultSet.getColumnIndex('api_key')),
          requiresApiKey: requiresApiKey,
          baseUrl: resultSet.getString(resultSet.getColumnIndex('base_url')),
          isEnabled: resultSet.getLong(resultSet.getColumnIndex('is_enabled')) === 1,
          modelsJson: resultSet.getString(resultSet.getColumnIndex('models_json')),
          iconSymbol: resultSet.getString(resultSet.getColumnIndex('icon_symbol')),
          sortOrder: resultSet.getLong(resultSet.getColumnIndex('sort_order')),
          isPreset: isPreset,
          iconPath: iconPath,
          apiPath: apiPath,
          customHeadersJson: customHeadersJson,
          iconType: iconType,
          textIcon: textIcon,
          textIconBgColor: textIconBgColor,
          customImagePath: customImagePath
        }
        providers.push(config)
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to get providers: ${JSON.stringify(error)}`)
    }
    return providers
  }

  // 删除服务商配置
  async deleteProvider(providerId: string): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
    predicates.equalTo('id', providerId)
    try {
      await this.rdbStore.delete(predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to delete provider: ${JSON.stringify(error)}`)
    }
  }

  // 更新服务商启用状态
  async updateProviderEnabled(providerId: string, isEnabled: boolean): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = {
      is_enabled: isEnabled ? 1 : 0
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
    predicates.equalTo('id', providerId)
    try {
      await this.rdbStore.update(valueBucket, predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to update provider enabled status: ${JSON.stringify(error)}`)
    }
  }

  // 更新服务商 baseUrl
  async updateProviderBaseUrl(providerId: string, baseUrl: string): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = {
      base_url: baseUrl
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
    predicates.equalTo('id', providerId)
    try {
      await this.rdbStore.update(valueBucket, predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to update provider baseUrl: ${JSON.stringify(error)}`)
    }
  }

  // 获取单个服务商的 API Key
  async getProviderApiKey(providerId: string): Promise<string> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return ''
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
    predicates.equalTo('id', providerId)
    try {
      const resultSet = await this.rdbStore.query(predicates)
      if (resultSet.goToNextRow()) {
        const apiKey = resultSet.getString(resultSet.getColumnIndex('api_key'))
        resultSet.close()
        return apiKey
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to get API key: ${JSON.stringify(error)}`)
    }
    return ''
  }

  // 更新供应商排序顺序
  async updateProviderSortOrder(providerId: string, sortOrder: number): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    const valueBucket: relationalStore.ValuesBucket = {
      sort_order: sortOrder
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
    predicates.equalTo('id', providerId)
    try {
      await this.rdbStore.update(valueBucket, predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to update provider sort order: ${JSON.stringify(error)}`)
    }
  }

  // 批量更新供应商排序顺序
  async updateProvidersOrder(providerIds: string[]): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    try {
      for (let i = 0; i < providerIds.length; i++) {
        const valueBucket: relationalStore.ValuesBucket = {
          sort_order: i
        }
        const predicates = new relationalStore.RdbPredicates(TableNames.PROVIDERS)
        predicates.equalTo('id', providerIds[i])
        await this.rdbStore.update(valueBucket, predicates)
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to update providers order: ${JSON.stringify(error)}`)
    }
  }

  // ============ 拼图记录操作 ============

  // 插入拼图记录
  async insertPuzzleRecord(
    sessionId: string,
    difficulty: number,
    timeSeconds: number,
    moveCount: number,
    completed: boolean
  ): Promise<number> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return -1
    }
    const now = Date.now()
    const valueBucket: relationalStore.ValuesBucket = {
      session_id: sessionId,
      difficulty: difficulty,
      time_seconds: timeSeconds,
      move_count: moveCount,
      completed: completed ? 1 : 0,
      created_at: now
    }
    try {
      const rowId = await this.rdbStore.insert(TableNames.PUZZLE_RECORDS, valueBucket)
      console.info('DatabaseService', `Puzzle record saved: rowId=${rowId}`)
      return rowId
    } catch (error) {
      console.error('DatabaseService', `Failed to insert puzzle record: ${JSON.stringify(error)}`)
      return -1
    }
  }

  // 获取会话的拼图记录
  async getPuzzleRecordsBySession(sessionId: string): Promise<PuzzleRecord[]> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return []
    }
    const records: PuzzleRecord[] = []
    const predicates = new relationalStore.RdbPredicates(TableNames.PUZZLE_RECORDS)
    predicates.equalTo('session_id', sessionId)
    predicates.orderByDesc('created_at')
    try {
      const resultSet = await this.rdbStore.query(predicates)
      while (resultSet.goToNextRow()) {
        records.push({
          id: resultSet.getLong(resultSet.getColumnIndex('id')),
          sessionId: resultSet.getString(resultSet.getColumnIndex('session_id')),
          difficulty: resultSet.getLong(resultSet.getColumnIndex('difficulty')),
          timeSeconds: resultSet.getDouble(resultSet.getColumnIndex('time_seconds')),
          moveCount: resultSet.getLong(resultSet.getColumnIndex('move_count')),
          completed: resultSet.getLong(resultSet.getColumnIndex('completed')),
          createdAt: resultSet.getLong(resultSet.getColumnIndex('created_at'))
        })
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to query puzzle records: ${JSON.stringify(error)}`)
    }
    return records
  }

  // 获取所有拼图记录
  async getAllPuzzleRecords(): Promise<PuzzleRecord[]> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return []
    }
    const records: PuzzleRecord[] = []
    const predicates = new relationalStore.RdbPredicates(TableNames.PUZZLE_RECORDS)
    predicates.orderByDesc('created_at')
    try {
      const resultSet = await this.rdbStore.query(predicates)
      while (resultSet.goToNextRow()) {
        records.push({
          id: resultSet.getLong(resultSet.getColumnIndex('id')),
          sessionId: resultSet.getString(resultSet.getColumnIndex('session_id')),
          difficulty: resultSet.getLong(resultSet.getColumnIndex('difficulty')),
          timeSeconds: resultSet.getDouble(resultSet.getColumnIndex('time_seconds')),
          moveCount: resultSet.getLong(resultSet.getColumnIndex('move_count')),
          completed: resultSet.getLong(resultSet.getColumnIndex('completed')),
          createdAt: resultSet.getLong(resultSet.getColumnIndex('created_at'))
        })
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to query all puzzle records: ${JSON.stringify(error)}`)
    }
    return records
  }

  // ============ 星星事件操作 ============

  async insertStarEvent(event: StarEventInsert): Promise<number> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return -1
    }
    const valueBucket: relationalStore.ValuesBucket = {
      created_at: event.createdAt,
      activity_type: event.activityType,
      stars: event.stars,
      tool_call_id: event.toolCallId,
      session_id: event.sessionId,
      skill_key: event.skillKey,
      metadata_json: event.metadataJson
    }
    try {
      const rowId = await this.rdbStore.insert(TableNames.STAR_EVENTS, valueBucket)
      console.info('DatabaseService', `Star event saved: rowId=${rowId}, type=${event.activityType}, stars=${event.stars}`)
      return rowId
    } catch (error) {
      console.error('DatabaseService', `Failed to insert star event: ${JSON.stringify(error)}`)
      return -1
    }
  }

  async getStarEventsSince(startMs: number): Promise<StarEventRow[]> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return []
    }
    const events: StarEventRow[] = []
    const predicates = new relationalStore.RdbPredicates(TableNames.STAR_EVENTS)
    predicates.greaterThanOrEqualTo('created_at', startMs)
    predicates.orderByAsc('created_at')
    try {
      const resultSet = await this.rdbStore.query(predicates)
      while (resultSet.goToNextRow()) {
        events.push(this.readStarEventRow(resultSet))
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to query star events since ${startMs}: ${JSON.stringify(error)}`)
    }
    return events
  }

  // ============ math_quiz 难度渐进 ============

  private readMathQuizRecordRow(resultSet: relationalStore.ResultSet): MathQuizRecordRow {
    const row: MathQuizRecordRow = {
      id: resultSet.getLong(resultSet.getColumnIndex('id')),
      createdAt: resultSet.getLong(resultSet.getColumnIndex('created_at')),
      sessionId: resultSet.getString(resultSet.getColumnIndex('session_id')),
      toolCallId: resultSet.getString(resultSet.getColumnIndex('tool_call_id')),
      quizType: resultSet.getString(resultSet.getColumnIndex('quiz_type')),
      track: resultSet.getString(resultSet.getColumnIndex('track')),
      level: resultSet.getLong(resultSet.getColumnIndex('level')),
      purpose: resultSet.getString(resultSet.getColumnIndex('purpose')),
      skillKey: resultSet.getString(resultSet.getColumnIndex('skill_key')),
      expressionKey: resultSet.getString(resultSet.getColumnIndex('expression_key')),
      expression: resultSet.getString(resultSet.getColumnIndex('expression')),
      question: resultSet.getString(resultSet.getColumnIndex('question')),
      correct: resultSet.getLong(resultSet.getColumnIndex('correct')) === 1,
      firstTry: resultSet.getLong(resultSet.getColumnIndex('first_try')) === 1,
      attempts: resultSet.getLong(resultSet.getColumnIndex('attempts')),
      childAnswer: resultSet.getString(resultSet.getColumnIndex('child_answer')),
      correctAnswer: resultSet.getString(resultSet.getColumnIndex('correct_answer')),
      counted: resultSet.getLong(resultSet.getColumnIndex('counted')) === 1,
      metadataJson: resultSet.getString(resultSet.getColumnIndex('metadata_json'))
    }
    return row
  }

  async insertMathQuizRecord(record: MathQuizRecordInsert): Promise<number> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return -1
    }
    const valueBucket: relationalStore.ValuesBucket = {
      created_at: record.createdAt,
      session_id: record.sessionId,
      tool_call_id: record.toolCallId,
      quiz_type: record.quizType,
      track: record.track,
      level: record.level,
      purpose: record.purpose,
      skill_key: record.skillKey,
      expression_key: record.expressionKey,
      expression: record.expression,
      question: record.question,
      correct: record.correct ? 1 : 0,
      first_try: record.firstTry ? 1 : 0,
      attempts: record.attempts,
      child_answer: record.childAnswer,
      correct_answer: record.correctAnswer,
      counted: record.counted ? 1 : 0,
      metadata_json: record.metadataJson
    }
    try {
      return await this.rdbStore.insert(TableNames.MATH_QUIZ_RECORDS, valueBucket)
    } catch (error) {
      console.error('DatabaseService', `Failed to insert math quiz record: ${JSON.stringify(error)}`)
      return -1
    }
  }

  async getRecentMathQuizRecords(track: string, limit: number): Promise<MathQuizRecordRow[]> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return []
    }
    const records: MathQuizRecordRow[] = []
    const predicates = new relationalStore.RdbPredicates(TableNames.MATH_QUIZ_RECORDS)
    predicates.equalTo('track', track)
    predicates.orderByDesc('created_at')
    predicates.orderByDesc('id')
    predicates.limitAs(limit)
    try {
      const resultSet = await this.rdbStore.query(predicates)
      while (resultSet.goToNextRow()) {
        records.push(this.readMathQuizRecordRow(resultSet))
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to query math quiz records: ${JSON.stringify(error)}`)
    }
    return records
  }

  /**
   * 按轨道汇总 math_quiz_records（看板「这条轨道真的练过几题」用，2026-12-04）。
   *
   * 存在的理由：math_quiz_progress.current_level 可能是「画像推导的起点」而非练出来的。
   * 真实数据里 muldiv 是 Lv.10 但只有 1 道题。看板必须能说出「练过几题」，
   * 否则会把推导等级当成真实水平展示。
   */
  async getMathQuizTrackStats(): Promise<MathQuizTrackStatRow[]> {
    await this.waitForInitialization()
    const rows: MathQuizTrackStatRow[] = []
    if (this.rdbStore === null) {
      return rows
    }
    try {
      const sql = `SELECT track, COUNT(*) AS questions, SUM(correct) AS correct,
        SUM(first_try) AS first_try FROM math_quiz_records GROUP BY track`
      const rs = await this.rdbStore.querySql(sql)
      while (rs.goToNextRow()) {
        rows.push({
          track: rs.getString(rs.getColumnIndex('track')),
          questions: rs.getLong(rs.getColumnIndex('questions')),
          correct: rs.getLong(rs.getColumnIndex('correct')),
          firstTry: rs.getLong(rs.getColumnIndex('first_try'))
        })
      }
      rs.close()
    } catch (error) {
      console.warn('DatabaseService', `getMathQuizTrackStats failed: ${String(error)}`)
    }
    return rows
  }

  async countMathQuizPurposeInSession(sessionId: string, purpose: string): Promise<number> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return 0
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.MATH_QUIZ_RECORDS)
    predicates.equalTo('session_id', sessionId)
    predicates.equalTo('purpose', purpose)
    predicates.greaterThan('level', 0)
    try {
      const resultSet = await this.rdbStore.query(predicates)
      const count: number = resultSet.rowCount
      resultSet.close()
      return count
    } catch (error) {
      console.error('DatabaseService', `Failed to count math quiz purpose: ${JSON.stringify(error)}`)
      return 0
    }
  }

  async getMathQuizProgress(track: string): Promise<MathQuizProgressRow | null> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return null
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.MATH_QUIZ_PROGRESS)
    predicates.equalTo('track', track)
    predicates.limitAs(1)
    try {
      const resultSet = await this.rdbStore.query(predicates)
      if (!resultSet.goToNextRow()) {
        resultSet.close()
        return null
      }
      const row: MathQuizProgressRow = {
        track: resultSet.getString(resultSet.getColumnIndex('track')),
        currentLevel: resultSet.getLong(resultSet.getColumnIndex('current_level')),
        correctAtLevel: resultSet.getLong(resultSet.getColumnIndex('correct_at_level')),
        consecutiveWrong: resultSet.getLong(resultSet.getColumnIndex('consecutive_wrong')),
        updatedAt: resultSet.getLong(resultSet.getColumnIndex('updated_at'))
      }
      resultSet.close()
      return row
    } catch (error) {
      console.error('DatabaseService', `Failed to query math quiz progress: ${JSON.stringify(error)}`)
      return null
    }
  }

  async upsertMathQuizProgress(row: MathQuizProgressRow): Promise<boolean> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return false
    }
    const valueBucket: relationalStore.ValuesBucket = {
      track: row.track,
      current_level: row.currentLevel,
      correct_at_level: row.correctAtLevel,
      consecutive_wrong: row.consecutiveWrong,
      updated_at: row.updatedAt
    }
    try {
      await this.rdbStore.insert(TableNames.MATH_QUIZ_PROGRESS, valueBucket,
        relationalStore.ConflictResolution.ON_CONFLICT_REPLACE)
      return true
    } catch (error) {
      console.error('DatabaseService', `Failed to upsert math quiz progress: ${JSON.stringify(error)}`)
      return false
    }
  }

  async recordMathQuizAnswer(record: MathQuizRecordInsert,
                             progress: MathQuizProgressRow | null): Promise<number> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return -1
    }
    try {
      this.rdbStore.beginTransaction()
      const rowId: number = await this.insertMathQuizRecord(record)
      if (rowId < 0) {
        this.rdbStore.rollBack()
        return -1
      }
      if (progress !== null) {
        const ok: boolean = await this.upsertMathQuizProgress(progress)
        if (!ok) {
          this.rdbStore.rollBack()
          return -1
        }
      }
      this.rdbStore.commit()
      return rowId
    } catch (error) {
      try {
        this.rdbStore.rollBack()
      } catch (_rollbackError) {
        // 事务可能已经结束, 忽略回滚失败
      }
      console.error('DatabaseService', `Failed to record math quiz answer: ${JSON.stringify(error)}`)
      return -1
    }
  }

  /**
   * 取指定时间区间内的星事件 (含 startMs, 不含 endMs),按 created_at 升序
   * - 用于日历视图按月分页, 避免 getStarEventsSince(0) 拉整表
   * - 走 idx_star_events_created_at 索引
   */
  async getStarEventsInRange(startMs: number, endMs: number): Promise<StarEventRow[]> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return []
    }
    const events: StarEventRow[] = []
    const predicates = new relationalStore.RdbPredicates(TableNames.STAR_EVENTS)
    predicates.greaterThanOrEqualTo('created_at', startMs)
    predicates.lessThan('created_at', endMs)
    predicates.orderByAsc('created_at')
    try {
      const resultSet = await this.rdbStore.query(predicates)
      while (resultSet.goToNextRow()) {
        events.push(this.readStarEventRow(resultSet))
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to query star events in range [${startMs}, ${endMs}): ${JSON.stringify(error)}`)
    }
    return events
  }

  /**
   * 按会话聚合累计星星数（儿童模式主屏会话卡片徽章用）。
   * - 复用 getStarEventsSince(0) client-side 聚合, 与 StarRewardService.getAllTimeStarTotal 的 MVP 策略一致
   * - session_id 为空的事件跳过; 查询失败时 getStarEventsSince 内部已吞错返回 [], 本方法随之返回空 Map
   *   → UI 层优雅降级为不显示徽章
   */
  async getStarTotalsBySession(): Promise<Map<string, number>> {
    const totals: Map<string, number> = new Map()
    const events: StarEventRow[] = await this.getStarEventsSince(0)
    for (let i = 0; i < events.length; i++) {
      const sessionId: string = events[i].sessionId
      if (sessionId === '') {
        continue
      }
      const previous: number = totals.get(sessionId) ?? 0
      totals.set(sessionId, previous + events[i].stars)
    }
    return totals
  }

  /**
   * 按本地自然日聚合星星总数（儿童主屏学习乐园天卡头部「⭐ +N」用）。
   * - 按事件 createdAt 归日（非会话时间），与 hero「今日 +N」同源同口径
   * - client-side 聚合（对齐 getStarTotalsBySession 的 MVP 策略），走
   *   getStarEventsSince(sinceMs) 的 createdAt 索引，sinceMs = 最早显示天的 0 点
   * - 查询失败时 getStarEventsSince 内部已吞错返回 []，本方法随之返回空 Map
   */
  async getStarTotalsByDay(sinceMs: number): Promise<Map<string, number>> {
    const totals: Map<string, number> = new Map()
    const events: StarEventRow[] = await this.getStarEventsSince(sinceMs)
    for (let i = 0; i < events.length; i++) {
      const dayKey: string = formatYMD(events[i].createdAt)
      totals.set(dayKey, (totals.get(dayKey) ?? 0) + events[i].stars)
    }
    return totals
  }

  // ============ 星星礼物商城（spec 2026-10-19）============

  private readGiftRow(resultSet: relationalStore.ResultSet): GiftItem {
    const gift: GiftItem = {
      id: resultSet.getString(resultSet.getColumnIndex('id')),
      name: resultSet.getString(resultSet.getColumnIndex('name')),
      category: resultSet.getString(resultSet.getColumnIndex('category')),
      priceStars: resultSet.getLong(resultSet.getColumnIndex('price_stars')),
      isBuiltin: resultSet.getLong(resultSet.getColumnIndex('is_builtin')) === 1,
      enabled: resultSet.getLong(resultSet.getColumnIndex('enabled')) === 1,
      sortOrder: resultSet.getLong(resultSet.getColumnIndex('sort_order'))
    }
    return gift
  }

  private readGiftRedemptionRow(resultSet: relationalStore.ResultSet): GiftRedemptionRow {
    const row: GiftRedemptionRow = {
      id: resultSet.getString(resultSet.getColumnIndex('id')),
      giftId: resultSet.getString(resultSet.getColumnIndex('gift_id')),
      giftName: resultSet.getString(resultSet.getColumnIndex('gift_name')),
      category: resultSet.getString(resultSet.getColumnIndex('category')),
      priceStars: resultSet.getLong(resultSet.getColumnIndex('price_stars')),
      redeemCode: resultSet.getString(resultSet.getColumnIndex('redeem_code')),
      status: resultSet.getString(resultSet.getColumnIndex('status')),
      createdAt: resultSet.getLong(resultSet.getColumnIndex('created_at')),
      pickedAt: resultSet.getLong(resultSet.getColumnIndex('picked_at'))
    }
    return row
  }

  /** 全量礼物（含 enabled=0，管理页需要看到；商城侧在服务层过滤） */
  async getGifts(): Promise<GiftItem[]> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return []
    }
    const gifts: GiftItem[] = []
    const predicates = new relationalStore.RdbPredicates(TableNames.GIFTS)
    predicates.orderByAsc('sort_order')
    try {
      const resultSet = await this.rdbStore.query(predicates)
      while (resultSet.goToNextRow()) {
        gifts.push(this.readGiftRow(resultSet))
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to query gifts: ${JSON.stringify(error)}`)
    }
    return gifts
  }

  async insertGift(gift: GiftItem): Promise<boolean> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return false
    }
    const bucket: relationalStore.ValuesBucket = {
      id: gift.id,
      name: gift.name,
      category: gift.category,
      price_stars: gift.priceStars,
      is_builtin: gift.isBuiltin ? 1 : 0,
      sort_order: gift.sortOrder,
      enabled: gift.enabled ? 1 : 0,
      created_at: Date.now()
    }
    try {
      await this.rdbStore.insert(TableNames.GIFTS, bucket)
      return true
    } catch (error) {
      console.error('DatabaseService', `Failed to insert gift: ${JSON.stringify(error)}`)
      return false
    }
  }

  /** 编辑后整行覆盖（is_builtin 由服务层守卫，此处不重复校验） */
  async updateGift(gift: GiftItem): Promise<boolean> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return false
    }
    const bucket: relationalStore.ValuesBucket = {
      name: gift.name,
      category: gift.category,
      price_stars: gift.priceStars,
      enabled: gift.enabled ? 1 : 0,
      sort_order: gift.sortOrder
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.GIFTS)
    predicates.equalTo('id', gift.id)
    try {
      const rows = await this.rdbStore.update(bucket, predicates)
      return rows > 0
    } catch (error) {
      console.error('DatabaseService', `Failed to update gift: ${JSON.stringify(error)}`)
      return false
    }
  }

  async deleteGift(id: string): Promise<boolean> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return false
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.GIFTS)
    predicates.equalTo('id', id)
    try {
      const rows = await this.rdbStore.delete(predicates)
      return rows > 0
    } catch (error) {
      console.error('DatabaseService', `Failed to delete gift: ${JSON.stringify(error)}`)
      return false
    }
  }

  async insertGiftRedemption(redemption: GiftRedemptionRow): Promise<boolean> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return false
    }
    const bucket: relationalStore.ValuesBucket = {
      id: redemption.id,
      gift_id: redemption.giftId,
      gift_name: redemption.giftName,
      category: redemption.category,
      price_stars: redemption.priceStars,
      redeem_code: redemption.redeemCode,
      status: redemption.status,
      created_at: redemption.createdAt,
      picked_at: redemption.pickedAt
    }
    try {
      await this.rdbStore.insert(TableNames.GIFT_REDEMPTIONS, bucket)
      return true
    } catch (error) {
      console.error('DatabaseService', `Failed to insert gift redemption: ${JSON.stringify(error)}`)
      return false
    }
  }

  /** 兑换流水，created_at 降序（记录页直接展示） */
  async getGiftRedemptions(): Promise<GiftRedemptionRow[]> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return []
    }
    const rows: GiftRedemptionRow[] = []
    const predicates = new relationalStore.RdbPredicates(TableNames.GIFT_REDEMPTIONS)
    predicates.orderByDesc('created_at')
    try {
      const resultSet = await this.rdbStore.query(predicates)
      while (resultSet.goToNextRow()) {
        rows.push(this.readGiftRedemptionRow(resultSet))
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to query gift redemptions: ${JSON.stringify(error)}`)
    }
    return rows
  }

  /** 已兑换星星总额（余额 = 累计获得 − 本值，spec §4.3）。client-side 聚合，对齐 MVP 策略 */
  async getRedeemedStarsTotal(): Promise<number> {
    const rows: GiftRedemptionRow[] = await this.getGiftRedemptions()
    let total = 0
    for (let i = 0; i < rows.length; i++) {
      total += rows[i].priceStars
    }
    return total
  }

  async markRedemptionPicked(id: string, pickedAtMs: number): Promise<boolean> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return false
    }
    const bucket: relationalStore.ValuesBucket = {
      status: GIFT_STATUS_PICKED,
      picked_at: pickedAtMs
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.GIFT_REDEMPTIONS)
    predicates.equalTo('id', id)
    try {
      const rows = await this.rdbStore.update(bucket, predicates)
      return rows > 0
    } catch (error) {
      console.error('DatabaseService', `Failed to mark redemption picked: ${JSON.stringify(error)}`)
      return false
    }
  }

  // ============ 词汇台账操作（learning_items + learning_item_events）============

  private learningItemFromResultSet(rs: relationalStore.ResultSet): LearningItem {
    const item = new LearningItem()
    item.itemKey = rs.getString(rs.getColumnIndex('item_key'))
    item.subject = rs.getString(rs.getColumnIndex('subject'))
    item.itemType = rs.getString(rs.getColumnIndex('item_type'))
    item.display = rs.getString(rs.getColumnIndex('display'))
    item.skillKey = rs.getString(rs.getColumnIndex('skill_key'))
    item.firstTaughtAt = rs.getLong(rs.getColumnIndex('first_taught_at'))
    item.lastSeenAt = rs.getLong(rs.getColumnIndex('last_seen_at'))
    item.exposureCount = rs.getLong(rs.getColumnIndex('exposure_count'))
    item.correctCount = rs.getLong(rs.getColumnIndex('correct_count'))
    item.wrongCount = rs.getLong(rs.getColumnIndex('wrong_count'))
    item.mastery = rs.getLong(rs.getColumnIndex('mastery'))
    item.consecutiveCorrect = rs.getLong(rs.getColumnIndex('consecutive_correct'))
    try {
      const modesJson = rs.getString(rs.getColumnIndex('modes_seen_json'))
      const parsed = JSON.parse(modesJson) as Object
      if (Array.isArray(parsed)) {
        const arr = parsed as Object[]
        for (let i = 0; i < arr.length; i++) {
          if (typeof arr[i] === 'string') {
            item.modesSeen.push(arr[i] as string)
          }
        }
      }
    } catch (_e) {
      item.modesSeen = []
    }
    item.lastMode = rs.getString(rs.getColumnIndex('last_mode'))
    item.lastSessionId = rs.getString(rs.getColumnIndex('last_session_id'))
    item.nextReviewAt = rs.getLong(rs.getColumnIndex('next_review_at'))
    item.masteredAt = rs.getLong(rs.getColumnIndex('mastered_at'))
    item.source = rs.getString(rs.getColumnIndex('source'))
    item.createdAt = rs.getLong(rs.getColumnIndex('created_at'))
    item.updatedAt = rs.getLong(rs.getColumnIndex('updated_at'))
    item.recognizeTries = rs.getLong(rs.getColumnIndex('recognize_tries'))
    item.recognizeOk = rs.getLong(rs.getColumnIndex('recognize_ok'))
    item.listenTries = rs.getLong(rs.getColumnIndex('listen_tries'))
    item.listenOk = rs.getLong(rs.getColumnIndex('listen_ok'))
    item.readTries = rs.getLong(rs.getColumnIndex('read_tries'))
    item.readOk = rs.getLong(rs.getColumnIndex('read_ok'))
    item.writeTries = rs.getLong(rs.getColumnIndex('write_tries'))
    item.writeOk = rs.getLong(rs.getColumnIndex('write_ok'))
    return item
  }

  private learningItemToBucket(item: LearningItem): relationalStore.ValuesBucket {
    const bucket: relationalStore.ValuesBucket = {
      'item_key': item.itemKey,
      'subject': item.subject,
      'item_type': item.itemType,
      'display': item.display,
      'skill_key': item.skillKey,
      'first_taught_at': item.firstTaughtAt,
      'last_seen_at': item.lastSeenAt,
      'exposure_count': item.exposureCount,
      'correct_count': item.correctCount,
      'wrong_count': item.wrongCount,
      'mastery': item.mastery,
      'consecutive_correct': item.consecutiveCorrect,
      'modes_seen_json': JSON.stringify(item.modesSeen),
      'last_mode': item.lastMode,
      'last_session_id': item.lastSessionId,
      'next_review_at': item.nextReviewAt,
      'mastered_at': item.masteredAt,
      'source': item.source,
      'created_at': item.createdAt,
      'updated_at': item.updatedAt,
      'recognize_tries': item.recognizeTries,
      'recognize_ok': item.recognizeOk,
      'listen_tries': item.listenTries,
      'listen_ok': item.listenOk,
      'read_tries': item.readTries,
      'read_ok': item.readOk,
      'write_tries': item.writeTries,
      'write_ok': item.writeOk
    }
    return bucket
  }

  async findLearningItemByKey(itemKey: string): Promise<LearningItem | null> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return null
    }
    try {
      const predicates = new relationalStore.RdbPredicates(TableNames.LEARNING_ITEMS)
      predicates.equalTo('item_key', itemKey).limitAs(1)
      const rs = await this.rdbStore.query(predicates)
      let item: LearningItem | null = null
      if (rs.goToFirstRow()) {
        item = this.learningItemFromResultSet(rs)
      }
      rs.close()
      return item
    } catch (error) {
      console.warn('DatabaseService', `findLearningItemByKey failed: ${String(error)}`)
      return null
    }
  }

  async insertLearningItem(item: LearningItem): Promise<boolean> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return false
    }
    try {
      const rowId = await this.rdbStore.insert(TableNames.LEARNING_ITEMS, this.learningItemToBucket(item))
      return rowId >= 0
    } catch (error) {
      console.warn('DatabaseService', `insertLearningItem failed: ${String(error)}`)
      return false
    }
  }

  /** update-first: 命中 0 行再 insert (codebase 无 CONFLICT_RESOLUTION 用法, 与既有 upsert 语义一致) */
  async upsertLearningItem(item: LearningItem): Promise<boolean> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return false
    }
    try {
      const predicates = new relationalStore.RdbPredicates(TableNames.LEARNING_ITEMS)
      predicates.equalTo('item_key', item.itemKey)
      const rows = await this.rdbStore.update(this.learningItemToBucket(item), predicates)
      if (rows > 0) {
        return true
      }
      return await this.insertLearningItem(item)
    } catch (error) {
      console.warn('DatabaseService', `upsertLearningItem failed: ${String(error)}`)
      return false
    }
  }

  private async queryLedgerItems(predicates: relationalStore.RdbPredicates): Promise<LearningItem[]> {
    const items: LearningItem[] = []
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return items
    }
    try {
      const rs = await this.rdbStore.query(predicates)
      while (rs.goToNextRow()) {
        items.push(this.learningItemFromResultSet(rs))
      }
      rs.close()
    } catch (error) {
      console.warn('DatabaseService', `queryLedgerItems failed: ${String(error)}`)
    }
    return items
  }

  async queryLedgerNewPool(subject: string, limit: number): Promise<LearningItem[]> {
    const predicates = new relationalStore.RdbPredicates(TableNames.LEARNING_ITEMS)
    predicates.equalTo('subject', subject).lessThanOrEqualTo('mastery', 1)
      .orderByDesc('last_seen_at').limitAs(limit)
    return await this.queryLedgerItems(predicates)
  }

  async queryLedgerDueReview(subject: string, now: number, limit: number): Promise<LearningItem[]> {
    const predicates = new relationalStore.RdbPredicates(TableNames.LEARNING_ITEMS)
    predicates.equalTo('subject', subject).between('mastery', 2, 4)
      .lessThanOrEqualTo('next_review_at', now)
      .orderByAsc('next_review_at').limitAs(limit)
    return await this.queryLedgerItems(predicates)
  }

  async queryLedgerMastered(subject: string, limit: number): Promise<LearningItem[]> {
    const predicates = new relationalStore.RdbPredicates(TableNames.LEARNING_ITEMS)
    predicates.equalTo('subject', subject).equalTo('mastery', 5)
      .orderByDesc('last_seen_at').limitAs(limit)
    return await this.queryLedgerItems(predicates)
  }

  async queryLedgerCooling(subject: string, sinceMs: number, limit: number): Promise<LearningItem[]> {
    const predicates = new relationalStore.RdbPredicates(TableNames.LEARNING_ITEMS)
    predicates.equalTo('subject', subject).greaterThanOrEqualTo('last_seen_at', sinceMs)
      .orderByDesc('last_seen_at').limitAs(limit)
    return await this.queryLedgerItems(predicates)
  }

  /** 单词库页 (2026-11-03): 按 subject + item_type 取全部词, 最近教学时间倒序 */
  async queryLedgerWords(subject: string, itemType: string, limit: number): Promise<LearningItem[]> {
    const predicates = new relationalStore.RdbPredicates(TableNames.LEARNING_ITEMS)
    predicates.equalTo('subject', subject).equalTo('item_type', itemType)
      .orderByDesc('last_seen_at').limitAs(limit)
    return await this.queryLedgerItems(predicates)
  }

  /**
   * 生词本页多类型版 (2026-11-28)：语文的条目分散在 char / phrase / pinyin / sentence
   * 四类 item_type 里，单一 item_type 取不全，故按学科整体取。
   */
  async queryLedgerItemsBySubject(subject: string, limit: number): Promise<LearningItem[]> {
    const predicates = new relationalStore.RdbPredicates(TableNames.LEARNING_ITEMS)
    predicates.equalTo('subject', subject)
      .orderByDesc('last_seen_at').limitAs(limit)
    return await this.queryLedgerItems(predicates)
  }

  async insertLearningItemEvent(event: LedgerEventInsert): Promise<boolean> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return false
    }
    try {
      const bucket: relationalStore.ValuesBucket = {
        'id': event.id,
        'item_key': event.itemKey,
        'session_id': event.sessionId,
        'mode': event.mode,
        'tool_id': event.toolId,
        'served_at': event.servedAt,
        'answered_at': 0,
        'is_correct': -1,
        'display': event.display
      }
      const rowId = await this.rdbStore.insert(TableNames.LEARNING_ITEM_EVENTS, bucket)
      return rowId >= 0
    } catch (error) {
      console.warn('DatabaseService', `insertLearningItemEvent failed: ${String(error)}`)
      return false
    }
  }

  async updateLatestOpenLedgerEvent(itemKey: string, answeredAt: number, isCorrect: boolean): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }
    try {
      const sql = `UPDATE learning_item_events SET answered_at = ?, is_correct = ?
        WHERE id = (SELECT id FROM learning_item_events
          WHERE item_key = ? AND answered_at = 0 ORDER BY served_at DESC LIMIT 1)`
      await this.rdbStore.executeSql(sql, [answeredAt, isCorrect ? 1 : 0, itemKey])
    } catch (error) {
      console.warn('DatabaseService', `updateLatestOpenLedgerEvent failed: ${String(error)}`)
    }
  }

  async getTopRepeatedEvents(subjectPrefix: string, sinceMs: number, limit: number): Promise<RepeatStat[]> {
    const stats: RepeatStat[] = []
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return stats
    }
    try {
      const sql = `SELECT display, COUNT(*) AS cnt FROM learning_item_events
        WHERE item_key LIKE ? AND served_at >= ?
        GROUP BY display ORDER BY cnt DESC LIMIT ?`
      const rs = await this.rdbStore.querySql(sql, [subjectPrefix, sinceMs, limit])
      while (rs.goToNextRow()) {
        const stat = new RepeatStat()
        stat.display = rs.getString(rs.getColumnIndex('display'))
        stat.count = rs.getLong(rs.getColumnIndex('cnt'))
        stats.push(stat)
      }
      rs.close()
    } catch (error) {
      console.warn('DatabaseService', `getTopRepeatedEvents failed: ${String(error)}`)
    }
    return stats
  }

  async deleteLedgerEventsBefore(cutoffMs: number): Promise<number> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return 0
    }
    try {
      const predicates = new relationalStore.RdbPredicates(TableNames.LEARNING_ITEM_EVENTS)
      predicates.lessThan('served_at', cutoffMs)
      return await this.rdbStore.delete(predicates)
    } catch (error) {
      console.warn('DatabaseService', `deleteLedgerEventsBefore failed: ${String(error)}`)
      return 0
    }
  }

  /**
   * 某学科台账行数（看板「学了多少条目」用，2026-12-04）。
   * 与 countLedgerMastered 同源同口径，只是不带 mastery 过滤。
   */
  async countLedgerItemsBySubject(subject: string): Promise<number> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return 0
    }
    try {
      const sql = `SELECT COUNT(*) AS cnt FROM learning_items WHERE subject = ?`
      const rs = await this.rdbStore.querySql(sql, [subject])
      let count = 0
      if (rs.goToFirstRow()) {
        count = rs.getLong(rs.getColumnIndex('cnt'))
      }
      rs.close()
      return count
    } catch (error) {
      console.warn('DatabaseService', `countLedgerItemsBySubject failed: ${String(error)}`)
      return 0
    }
  }

  /**
   * 某学科「真正被考过」的条目数：任一维度 tries > 0。
   *
   * 与 countLedgerItemsBySubject 的区别很关键：台账里大量条目只是曝光
   * （3D 场景讲过、计划种子），从没被出题考过。真实数据里 280 条台账
   * 只有约 20 条有作答 —— 家长端若把 280 当「学了 280 个词」会严重失真。
   */
  async countLedgerPracticedBySubject(subject: string): Promise<number> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return 0
    }
    try {
      const sql = `SELECT COUNT(*) AS cnt FROM learning_items WHERE subject = ? AND
        (recognize_tries > 0 OR listen_tries > 0 OR read_tries > 0 OR write_tries > 0)`
      const rs = await this.rdbStore.querySql(sql, [subject])
      let count = 0
      if (rs.goToFirstRow()) {
        count = rs.getLong(rs.getColumnIndex('cnt'))
      }
      rs.close()
      return count
    } catch (error) {
      console.warn('DatabaseService', `countLedgerPracticedBySubject failed: ${String(error)}`)
      return 0
    }
  }

  async countLedgerMastered(subject: string): Promise<number> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return 0
    }
    try {
      const sql = `SELECT COUNT(*) AS cnt FROM learning_items WHERE subject = ? AND mastery = 5`
      const rs = await this.rdbStore.querySql(sql, [subject])
      let count = 0
      if (rs.goToFirstRow()) {
        count = rs.getLong(rs.getColumnIndex('cnt'))
      }
      rs.close()
      return count
    } catch (error) {
      console.warn('DatabaseService', `countLedgerMastered failed: ${String(error)}`)
      return 0
    }
  }

  async deleteStarEventsOlderThan(cutoffMs: number): Promise<number> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return 0
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.STAR_EVENTS)
    predicates.lessThan('created_at', cutoffMs)
    try {
      const deleted = await this.rdbStore.delete(predicates)
      console.info('DatabaseService', `Deleted ${deleted} star events older than ${cutoffMs}`)
      return deleted
    } catch (error) {
      console.error('DatabaseService', `Failed to delete old star events: ${JSON.stringify(error)}`)
      return 0
    }
  }

  private readStarEventRow(resultSet: relationalStore.ResultSet): StarEventRow {
    return {
      id: resultSet.getLong(resultSet.getColumnIndex('id')),
      createdAt: resultSet.getLong(resultSet.getColumnIndex('created_at')),
      activityType: resultSet.getString(resultSet.getColumnIndex('activity_type')),
      stars: resultSet.getLong(resultSet.getColumnIndex('stars')),
      toolCallId: resultSet.getString(resultSet.getColumnIndex('tool_call_id')),
      sessionId: resultSet.getString(resultSet.getColumnIndex('session_id')),
      skillKey: resultSet.getString(resultSet.getColumnIndex('skill_key')),
      metadataJson: resultSet.getString(resultSet.getColumnIndex('metadata_json'))
    }
  }

  // ============ 工具事件操作 ============

  // 保存工具事件
  async saveToolEvent(
    sessionId: string,
    messageId: string,
    toolCallId: string,
    toolName: string,
    toolDisplayName: string,
    sourceLabel: string,
    sourceType: string,
    permissionLevel: string,
    toolArguments: string,
    toolResult: string,
    status: string
  ): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }

    const eventId = `${toolCallId}_${Date.now()}`
    const now = Date.now()

    const valueBucket: relationalStore.ValuesBucket = {
      id: eventId,
      session_id: sessionId,
      message_id: messageId,
      tool_call_id: toolCallId,
      tool_name: toolName,
      tool_display_name: toolDisplayName,
      source_label: sourceLabel,
      source_type: sourceType,
      permission_level: permissionLevel,
      tool_arguments: toolArguments,
      tool_result: toolResult,
      status: status,
      created_at: now,
      completed_at: status === 'pending' ? 0 : now
    }

    try {
      await this.rdbStore.insert(TableNames.TOOL_EVENTS, valueBucket)
      console.info('DatabaseService', `Tool event saved: ${eventId}`)
    } catch (error) {
      console.error('DatabaseService', `Failed to save tool event: ${JSON.stringify(error)}`)
    }
  }

  // 获取消息相关的工具事件
  async getToolEvents(messageId: string): Promise<ToolEventData[]> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return []
    }

    const events: ToolEventData[] = []
    const predicates = new relationalStore.RdbPredicates(TableNames.TOOL_EVENTS)
    predicates.equalTo('message_id', messageId)
    predicates.orderByAsc('created_at')

    try {
      const resultSet = await this.rdbStore.query(predicates)
      while (resultSet.goToNextRow()) {
        const eventData: ToolEventData = {
          id: resultSet.getString(resultSet.getColumnIndex('id')),
          sessionId: resultSet.getString(resultSet.getColumnIndex('session_id')),
          messageId: resultSet.getString(resultSet.getColumnIndex('message_id')),
          toolCallId: resultSet.getString(resultSet.getColumnIndex('tool_call_id')),
          toolName: resultSet.getString(resultSet.getColumnIndex('tool_name')),
          toolDisplayName: this.safeGetString(resultSet, 'tool_display_name'),
          sourceLabel: this.safeGetString(resultSet, 'source_label'),
          sourceType: this.safeGetString(resultSet, 'source_type'),
          permissionLevel: this.safeGetString(resultSet, 'permission_level', 'read'),
          toolArguments: resultSet.getString(resultSet.getColumnIndex('tool_arguments')),
          toolResult: resultSet.getString(resultSet.getColumnIndex('tool_result')),
          status: resultSet.getString(resultSet.getColumnIndex('status')),
          createdAt: resultSet.getLong(resultSet.getColumnIndex('created_at')),
          completedAt: resultSet.getLong(resultSet.getColumnIndex('completed_at'))
        }
        events.push(eventData)
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to get tool events: ${JSON.stringify(error)}`)
    }

    return events
  }

  // 获取会话的所有工具事件
  async getToolEventsBySession(sessionId: string): Promise<ToolEventData[]> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return []
    }

    const events: ToolEventData[] = []
    const predicates = new relationalStore.RdbPredicates(TableNames.TOOL_EVENTS)
    predicates.equalTo('session_id', sessionId)
    predicates.orderByAsc('created_at')

    try {
      const resultSet = await this.rdbStore.query(predicates)
      while (resultSet.goToNextRow()) {
        const eventData: ToolEventData = {
          id: resultSet.getString(resultSet.getColumnIndex('id')),
          sessionId: resultSet.getString(resultSet.getColumnIndex('session_id')),
          messageId: resultSet.getString(resultSet.getColumnIndex('message_id')),
          toolCallId: resultSet.getString(resultSet.getColumnIndex('tool_call_id')),
          toolName: resultSet.getString(resultSet.getColumnIndex('tool_name')),
          toolDisplayName: this.safeGetString(resultSet, 'tool_display_name'),
          sourceLabel: this.safeGetString(resultSet, 'source_label'),
          sourceType: this.safeGetString(resultSet, 'source_type'),
          permissionLevel: this.safeGetString(resultSet, 'permission_level', 'read'),
          toolArguments: resultSet.getString(resultSet.getColumnIndex('tool_arguments')),
          toolResult: resultSet.getString(resultSet.getColumnIndex('tool_result')),
          status: resultSet.getString(resultSet.getColumnIndex('status')),
          createdAt: resultSet.getLong(resultSet.getColumnIndex('created_at')),
          completedAt: resultSet.getLong(resultSet.getColumnIndex('completed_at'))
        }
        events.push(eventData)
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to get tool events by session: ${JSON.stringify(error)}`)
    }

    return events
  }

  // 获取最近的工具事件（按时间倒序）
  async getRecentToolEvents(limit: number = 20): Promise<ToolEventData[]> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return []
    }

    const events: ToolEventData[] = []
    const predicates = new relationalStore.RdbPredicates(TableNames.TOOL_EVENTS)
    predicates.orderByDesc('created_at')

    try {
      const resultSet = await this.rdbStore.query(predicates)
      let count = 0
      while (resultSet.goToNextRow()) {
        if (count >= limit) {
          break
        }
        const eventData: ToolEventData = {
          id: resultSet.getString(resultSet.getColumnIndex('id')),
          sessionId: resultSet.getString(resultSet.getColumnIndex('session_id')),
          messageId: resultSet.getString(resultSet.getColumnIndex('message_id')),
          toolCallId: resultSet.getString(resultSet.getColumnIndex('tool_call_id')),
          toolName: resultSet.getString(resultSet.getColumnIndex('tool_name')),
          toolDisplayName: this.safeGetString(resultSet, 'tool_display_name'),
          sourceLabel: this.safeGetString(resultSet, 'source_label'),
          sourceType: this.safeGetString(resultSet, 'source_type'),
          permissionLevel: this.safeGetString(resultSet, 'permission_level', 'read'),
          toolArguments: resultSet.getString(resultSet.getColumnIndex('tool_arguments')),
          toolResult: resultSet.getString(resultSet.getColumnIndex('tool_result')),
          status: resultSet.getString(resultSet.getColumnIndex('status')),
          createdAt: resultSet.getLong(resultSet.getColumnIndex('created_at')),
          completedAt: resultSet.getLong(resultSet.getColumnIndex('completed_at'))
        }
        events.push(eventData)
        count = count + 1
      }
      resultSet.close()
    } catch (error) {
      console.error('DatabaseService', `Failed to get recent tool events: ${JSON.stringify(error)}`)
    }

    return events
  }

  // 删除消息相关的工具事件
  async deleteToolEvents(messageId: string): Promise<void> {
    await this.waitForInitialization()
    if (this.rdbStore === null) {
      return
    }

    const predicates = new relationalStore.RdbPredicates(TableNames.TOOL_EVENTS)
    predicates.equalTo('message_id', messageId)

    try {
      await this.rdbStore.delete(predicates)
      console.info('DatabaseService', `Tool events deleted for message: ${messageId}`)
    } catch (error) {
      console.error('DatabaseService', `Failed to delete tool events: ${JSON.stringify(error)}`)
    }
  }

  private safeGetString(resultSet: relationalStore.ResultSet, columnName: string, defaultValue: string = ''): string {
    try {
      return resultSet.getString(resultSet.getColumnIndex(columnName))
    } catch (_error) {
      return defaultValue
    }
  }

  private safeGetLong(resultSet: relationalStore.ResultSet, columnName: string, defaultValue: number = 0): number {
    try {
      return resultSet.getLong(resultSet.getColumnIndex(columnName))
    } catch (_error) {
      return defaultValue
    }
  }

  private safeGetDouble(resultSet: relationalStore.ResultSet, columnName: string, defaultValue: number = 0): number {
    try {
      return resultSet.getDouble(resultSet.getColumnIndex(columnName))
    } catch (_error) {
      return defaultValue
    }
  }

  private applyAttachmentParseFields(resultSet: relationalStore.ResultSet, attachment: MessageAttachment): void {
    attachment.processState = this.safeGetString(resultSet, 'process_state', attachment.processState)
    attachment.parseEngine = this.safeGetString(resultSet, 'parse_engine')
    attachment.parsedText = this.safeGetString(resultSet, 'parsed_text')
    attachment.parseError = this.safeGetString(resultSet, 'parse_error')
  }

  // ==================== 使用统计聚合查询 ====================

  private applyUsageRange(
    predicates: relationalStore.RdbPredicates,
    field: string,
    rangeStartMs: number
  ): void {
    if (rangeStartMs > 0) {
      predicates.greaterThanOrEqualTo(field, rangeStartMs)
    }
  }

  private async countRows(
    tableName: string,
    rangeField: string,
    rangeStartMs: number
  ): Promise<number> {
    if (this.rdbStore === null) {
      return 0
    }
    const predicates = new relationalStore.RdbPredicates(tableName)
    this.applyUsageRange(predicates, rangeField, rangeStartMs)
    let resultSet: relationalStore.ResultSet
    try {
      resultSet = await this.rdbStore.query(predicates, ['id'])
    } catch (error) {
      console.error('DatabaseService', `Failed to count rows: ${JSON.stringify(error)}`)
      return 0
    }
    try {
      let count = 0
      try {
        while (resultSet.goToNextRow()) {
          count += 1
        }
      } catch (error) {
        console.error('DatabaseService', `Failed to iterate row count: ${JSON.stringify(error)}`)
        return 0
      }
      return count
    } finally {
      try {
        resultSet.close()
      } catch (error) {
        console.error('DatabaseService', `Failed to close row count result set: ${JSON.stringify(error)}`)
      }
    }
  }

  private isValidUsageModelName(modelName: string): boolean {
    const normalized = modelName.trim()
    return normalized !== '' && normalized !== '未知模型' && normalized !== 'Unknown Model'
  }

  private buildLocalDayKey(timestamp: number): string {
    const date = new Date(timestamp)
    const year = date.getFullYear().toString()
    const month = (date.getMonth() + 1).toString().padStart(2, '0')
    const day = date.getDate().toString().padStart(2, '0')
    return `${year}-${month}-${day}`
  }

  private async collectMessageUsageRows(rangeStartMs: number): Promise<UsageMessageRow[]> {
    const rows: UsageMessageRow[] = []
    if (this.rdbStore === null) {
      return rows
    }
    const predicates = new relationalStore.RdbPredicates(TableNames.MESSAGES)
    this.applyUsageRange(predicates, 'timestamp', rangeStartMs)
    let resultSet: relationalStore.ResultSet
    try {
      resultSet = await this.rdbStore.query(predicates, ['role', 'model_name', 'model_id', 'timestamp'])
    } catch (error) {
      console.error('DatabaseService', `Failed to collect message usage rows: ${JSON.stringify(error)}`)
      return rows
    }
    try {
      try {
        while (resultSet.goToNextRow()) {
          rows.push({
            role: this.safeGetString(resultSet, 'role'),
            modelName: this.safeGetString(resultSet, 'model_name'),
            modelId: this.safeGetString(resultSet, 'model_id'),
            timestamp: this.safeGetLong(resultSet, 'timestamp')
          })
        }
      } catch (error) {
        console.error('DatabaseService', `Failed to iterate message usage rows: ${JSON.stringify(error)}`)
      }
    } finally {
      try {
        resultSet.close()
      } catch (error) {
        console.error('DatabaseService', `Failed to close message usage result set: ${JSON.stringify(error)}`)
      }
    }
    return rows
  }

  private buildModelUsageRankingFromRows(rows: UsageMessageRow[], limit: number): ModelUsageRankingItem[] {
    const stats = new Map<string, ModelUsageRankingItem>()
    for (let i = 0; i < rows.length; i++) {
      const row = rows[i]
      if (row.role !== MessageRole.ASSISTANT || !this.isValidUsageModelName(row.modelName)) {
        continue
      }
      const modelName = row.modelName.trim()
      const existing = stats.get(modelName)
      if (existing !== undefined) {
        existing.count += 1
        if (existing.modelId === '' && row.modelId.trim() !== '') {
          existing.modelId = row.modelId.trim()
        }
      } else {
        stats.set(modelName, {
          modelName: modelName,
          modelId: row.modelId.trim(),
          count: 1
        })
      }
    }
    const items = Array.from(stats.values())
    items.sort((a: ModelUsageRankingItem, b: ModelUsageRankingItem): number => {
      if (b.count !== a.count) {
        return b.count - a.count
      }
      return a.modelName.localeCompare(b.modelName)
    })
    const safeLimit = limit > 0 ? limit : 10
    return items.slice(0, safeLimit)
  }

  // 获取总览统计数据(总会话/总消息/独立模型数/活跃天数)
  // rangeStartMs: 0 表示全部时间;>0 表示从该时间戳开始统计
  async getUsageOverview(rangeStartMs: number = 0): Promise<UsageOverviewStats> {
    await this.waitForInitialization()
    const result: UsageOverviewStats = {
      sessionCount: 0,
      messageCount: 0,
      distinctModelCount: 0,
      activeDayCount: 0
    }
    if (this.rdbStore === null) {
      return result
    }
    try {
      const rows = await this.collectMessageUsageRows(rangeStartMs)
      const modelNames = new Map<string, boolean>()
      const activeDays = new Map<string, boolean>()
      result.messageCount = rows.length
      for (let i = 0; i < rows.length; i++) {
        const row = rows[i]
        if (row.role === MessageRole.ASSISTANT && this.isValidUsageModelName(row.modelName)) {
          modelNames.set(row.modelName.trim(), true)
        }
        if (row.timestamp > 0) {
          activeDays.set(this.buildLocalDayKey(row.timestamp), true)
        }
      }
      result.distinctModelCount = modelNames.size
      result.activeDayCount = activeDays.size
    } catch (error) {
      console.error('DatabaseService', `Failed to get usage overview: ${JSON.stringify(error)}`)
    }
    try {
      result.sessionCount = await this.countRows(TableNames.SESSIONS, 'updated_at', rangeStartMs)
    } catch (error) {
      console.error('DatabaseService', `Failed to count usage sessions: ${JSON.stringify(error)}`)
    }
    return result
  }

  // 获取模型调用排行
  // 仅统计 role='assistant' 且 model_name 有效的消息;按 model_name 分组(同名模型在不同 provider 视为同一项)
  async getModelUsageRanking(rangeStartMs: number = 0, limit: number = 10): Promise<ModelUsageRankingItem[]> {
    await this.waitForInitialization()
    const items: ModelUsageRankingItem[] = []
    if (this.rdbStore === null) {
      return items
    }
    const safeLimit = limit > 0 ? limit : 10
    try {
      const ranking = this.buildModelUsageRankingFromRows(await this.collectMessageUsageRows(rangeStartMs), safeLimit)
      for (let i = 0; i < ranking.length; i++) {
        items.push(ranking[i])
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to get model usage ranking: ${JSON.stringify(error)}`)
    }
    return items
  }

  // ==================== 每日教学计划 CRUD ====================

  /** 插入或更新今日教学计划（按 plan_date 唯一索引去重） */
  async upsertDailyLessonPlan(row: DailyLessonPlanRow): Promise<boolean> {
    if (this.rdbStore === null) {
      return false
    }
    try {
      const valueBucket: relationalStore.ValuesBucket = {
        id: row.id,
        plan_date: row.planDate,
        plan_json: row.planJson,
        plan_version: row.planVersion,
        status: row.status,
        error_message: row.errorMessage,
        planner_provider_id: row.plannerProviderId,
        planner_model_id: row.plannerModelId,
        planner_model_name: row.plannerModelName,
        session_ids_json: row.sessionIdsJson,
        message_count: row.messageCount,
        created_at: row.createdAt,
        updated_at: row.updatedAt,
        completed_at: row.completedAt
      }
      const predicates = new relationalStore.RdbPredicates(TableNames.DAILY_LESSON_PLANS)
      predicates.equalTo('id', row.id)
      const updated = await this.rdbStore.update(valueBucket, predicates)
      if (updated === 0) {
        await this.rdbStore.insert(TableNames.DAILY_LESSON_PLANS, valueBucket)
      }
      return true
    } catch (error) {
      console.error('DatabaseService', `Failed to upsert daily lesson plan: ${JSON.stringify(error)}`)
      return false
    }
  }

  /** 按 plan_date 查找教学计划 */
  async getDailyLessonPlanByDate(planDate: string): Promise<DailyLessonPlanRow | null> {
    if (this.rdbStore === null) {
      return null
    }
    try {
      const predicates = new relationalStore.RdbPredicates(TableNames.DAILY_LESSON_PLANS)
      predicates.equalTo('plan_date', planDate)
      const resultSet = await this.rdbStore.query(predicates)
      try {
        if (resultSet.goToFirstRow()) {
          return this.buildDailyLessonPlanRowFromResultSet(resultSet)
        }
      } finally {
        resultSet.close()
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to get daily lesson plan by date: ${JSON.stringify(error)}`)
    }
    return null
  }

  /** 按 plan_date 查找最近 N 天的教学计划（按日期倒序） */
  async getRecentDailyLessonPlans(limit: number): Promise<DailyLessonPlanRow[]> {
    const result: DailyLessonPlanRow[] = []
    if (this.rdbStore === null) {
      return result
    }
    const safeLimit = limit > 0 ? limit : 7
    try {
      const predicates = new relationalStore.RdbPredicates(TableNames.DAILY_LESSON_PLANS)
      predicates.orderByDesc('plan_date')
      predicates.limitAs(safeLimit)
      const resultSet = await this.rdbStore.query(predicates)
      try {
        while (resultSet.goToNextRow()) {
          result.push(this.buildDailyLessonPlanRowFromResultSet(resultSet))
        }
      } finally {
        resultSet.close()
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to get recent daily lesson plans: ${JSON.stringify(error)}`)
    }
    return result
  }

  private buildDailyLessonPlanRowFromResultSet(rs: relationalStore.ResultSet): DailyLessonPlanRow {
    const row = new DailyLessonPlanRow()
    row.id = this.safeGetString(rs, 'id')
    row.planDate = this.safeGetString(rs, 'plan_date')
    row.planJson = this.safeGetString(rs, 'plan_json')
    row.planVersion = this.safeGetLong(rs, 'plan_version', 1)
    row.status = this.safeGetString(rs, 'status', 'pending')
    row.errorMessage = this.safeGetString(rs, 'error_message')
    row.plannerProviderId = this.safeGetString(rs, 'planner_provider_id')
    row.plannerModelId = this.safeGetString(rs, 'planner_model_id')
    row.plannerModelName = this.safeGetString(rs, 'planner_model_name')
    row.sessionIdsJson = this.safeGetString(rs, 'session_ids_json', '[]')
    row.messageCount = this.safeGetLong(rs, 'message_count', 0)
    row.createdAt = this.safeGetLong(rs, 'created_at', 0)
    row.updatedAt = this.safeGetLong(rs, 'updated_at', 0)
    row.completedAt = this.safeGetLong(rs, 'completed_at', 0)
    return row
  }

  // ==================== 预生成图片 CRUD ====================

  /** 插入或更新预生成图片行 */
  async upsertPreparedMedia(row: PreparedMediaRow): Promise<boolean> {
    if (this.rdbStore === null) {
      return false
    }
    try {
      const valueBucket: relationalStore.ValuesBucket = {
        id: row.id,
        plan_id: row.planId,
        topic_key: row.topicKey,
        topic_module: row.topicModule,
        prompt: row.prompt,
        revised_prompt: row.revisedPrompt,
        provider_id: row.providerId,
        provider_name: row.providerName,
        model_id: row.modelId,
        model_name: row.modelName,
        file_path: row.filePath,
        mime_type: row.mimeType,
        aspect_ratio: row.aspectRatio,
        status: row.status,
        error_message: row.errorMessage,
        consumed_count: row.consumedCount,
        last_consumed_at: row.lastConsumedAt,
        created_at: row.createdAt,
        expires_at: row.expiresAt
      }
      const predicates = new relationalStore.RdbPredicates(TableNames.PREPARED_MEDIA)
      predicates.equalTo('id', row.id)
      const updated = await this.rdbStore.update(valueBucket, predicates)
      if (updated === 0) {
        await this.rdbStore.insert(TableNames.PREPARED_MEDIA, valueBucket)
      }
      return true
    } catch (error) {
      console.error('DatabaseService', `Failed to upsert prepared media: ${JSON.stringify(error)}`)
      return false
    }
  }

  /** 按 topicKey 查找最近一张未过期的 ready 预生成图 */
  async findReadyPreparedMediaByTopicKey(topicKey: string, nowMs: number): Promise<PreparedMediaRow | null> {
    if (this.rdbStore === null || topicKey === '') {
      return null
    }
    try {
      const predicates = new relationalStore.RdbPredicates(TableNames.PREPARED_MEDIA)
      predicates.equalTo('topic_key', topicKey)
      predicates.equalTo('status', 'ready')
      predicates.greaterThan('expires_at', nowMs)
      predicates.orderByDesc('created_at')
      predicates.limitAs(1)
      const resultSet = await this.rdbStore.query(predicates)
      try {
        if (resultSet.goToFirstRow()) {
          return this.buildPreparedMediaRowFromResultSet(resultSet)
        }
      } finally {
        resultSet.close()
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to find prepared media by topic key: ${JSON.stringify(error)}`)
    }
    return null
  }

  /** 命中一次预生成图：递增 consumed_count + 更新 last_consumed_at */
  async markPreparedMediaConsumed(id: string, nowMs: number): Promise<void> {
    if (this.rdbStore === null || id === '') {
      return
    }
    try {
      const predicates = new relationalStore.RdbPredicates(TableNames.PREPARED_MEDIA)
      predicates.equalTo('id', id)
      const current = await this.findPreparedMediaById(id)
      const nextCount = (current?.consumedCount ?? 0) + 1
      const valueBucket: relationalStore.ValuesBucket = {
        consumed_count: nextCount,
        last_consumed_at: nowMs
      }
      await this.rdbStore.update(valueBucket, predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to mark prepared media consumed: ${JSON.stringify(error)}`)
    }
  }

  private async findPreparedMediaById(id: string): Promise<PreparedMediaRow | null> {
    if (this.rdbStore === null) {
      return null
    }
    try {
      const predicates = new relationalStore.RdbPredicates(TableNames.PREPARED_MEDIA)
      predicates.equalTo('id', id)
      const resultSet = await this.rdbStore.query(predicates)
      try {
        if (resultSet.goToFirstRow()) {
          return this.buildPreparedMediaRowFromResultSet(resultSet)
        }
      } finally {
        resultSet.close()
      }
    } catch (_e) {
      return null
    }
    return null
  }

  /** 删除某 plan 关联的全部 prepared_media（级联清理） */
  async deletePreparedMediaByPlanId(planId: string): Promise<number> {
    if (this.rdbStore === null || planId === '') {
      return 0
    }
    try {
      const predicates = new relationalStore.RdbPredicates(TableNames.PREPARED_MEDIA)
      predicates.equalTo('plan_id', planId)
      return await this.rdbStore.delete(predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to delete prepared media by plan id: ${JSON.stringify(error)}`)
      return 0
    }
  }

  /** 列出已过期的预生成图（按 expires_at < nowMs），调用方可先删文件再调 deleteExpiredPreparedMedia 删行 */
  async listExpiredPreparedMedia(nowMs: number): Promise<PreparedMediaRow[]> {
    const result: PreparedMediaRow[] = []
    if (this.rdbStore === null) {
      return result
    }
    try {
      const predicates = new relationalStore.RdbPredicates(TableNames.PREPARED_MEDIA)
      predicates.lessThan('expires_at', nowMs)
      const resultSet = await this.rdbStore.query(predicates)
      try {
        while (resultSet.goToNextRow()) {
          result.push(this.buildPreparedMediaRowFromResultSet(resultSet))
        }
      } finally {
        resultSet.close()
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to list expired prepared media: ${JSON.stringify(error)}`)
    }
    return result
  }

  /** 删除已过期的预生成图（按 expires_at < nowMs） */
  async deleteExpiredPreparedMedia(nowMs: number): Promise<number> {
    if (this.rdbStore === null) {
      return 0
    }
    try {
      const predicates = new relationalStore.RdbPredicates(TableNames.PREPARED_MEDIA)
      predicates.lessThan('expires_at', nowMs)
      return await this.rdbStore.delete(predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to delete expired prepared media: ${JSON.stringify(error)}`)
      return 0
    }
  }

  /**
   * 备课老师运行时统计：plan 总数、明日 plan 状态、预生成图数量/命中次数/命中率、最近成功时间。
   * - preparedCount: status='ready' AND expires_at>nowMs
   * - consumedCount: 上述范围内的 sum(consumed_count)
   * - hitRate: consumedCount / max(preparedCount, 1)
   *
   * 单次调用 4 个独立查询（沿用 RdbPredicates，无聚合 SQL），全部 best-effort。
   */
  async getPlannerStats(nowMs: number, tomorrowYMD: string): Promise<PlannerStats> {
    const stats = new PlannerStats()
    if (this.rdbStore === null) {
      return stats
    }
    try {
      // 1) totalPlans: COUNT(*) from daily_lesson_plans
      const allPlansPred = new relationalStore.RdbPredicates(TableNames.DAILY_LESSON_PLANS)
      const allPlansRs = await this.rdbStore.query(allPlansPred, ['id'])
      try {
        let count = 0
        while (allPlansRs.goToNextRow()) {
          count += 1
        }
        stats.totalPlans = count
      } finally {
        allPlansRs.close()
      }

      // 2) todayPlanStatus: 明日 plan row
      const todayRow = await this.getDailyLessonPlanByDate(tomorrowYMD)
      stats.todayPlanStatus = todayRow === null ? 'none' : todayRow.status

      // 3) preparedCount: status='ready' AND expires_at>nowMs
      const readyPred = new relationalStore.RdbPredicates(TableNames.PREPARED_MEDIA)
      readyPred.equalTo('status', 'ready')
      readyPred.greaterThan('expires_at', nowMs)
      const readyRs = await this.rdbStore.query(readyPred, ['consumed_count'])
      let totalConsumed = 0
      try {
        let readyCount = 0
        while (readyRs.goToNextRow()) {
          readyCount += 1
          totalConsumed += this.safeGetLong(readyRs, 'consumed_count', 0)
        }
        stats.preparedCount = readyCount
        stats.consumedCount = totalConsumed
      } finally {
        readyRs.close()
      }

      // 4) lastPlanAt: MAX(completed_at) WHERE status='done'
      const donePred = new relationalStore.RdbPredicates(TableNames.DAILY_LESSON_PLANS)
      donePred.equalTo('status', 'done')
      const doneRs = await this.rdbStore.query(donePred, ['completed_at'])
      try {
        let maxCompleted = 0
        while (doneRs.goToNextRow()) {
          const ts = this.safeGetLong(doneRs, 'completed_at', 0)
          if (ts > maxCompleted) {
            maxCompleted = ts
          }
        }
        stats.lastPlanAt = maxCompleted
      } finally {
        doneRs.close()
      }

      // 5) hitRate
      stats.hitRate = stats.preparedCount > 0
        ? stats.consumedCount / stats.preparedCount
        : 0
    } catch (error) {
      console.error('DatabaseService', `getPlannerStats failed: ${JSON.stringify(error)}`)
    }
    return stats
  }

  /** 列出某 plan 的全部预生成图（含 failed） */
  async listPreparedMediaByPlanId(planId: string): Promise<PreparedMediaRow[]> {
    const result: PreparedMediaRow[] = []
    if (this.rdbStore === null || planId === '') {
      return result
    }
    try {
      const predicates = new relationalStore.RdbPredicates(TableNames.PREPARED_MEDIA)
      predicates.equalTo('plan_id', planId)
      const resultSet = await this.rdbStore.query(predicates)
      try {
        while (resultSet.goToNextRow()) {
          result.push(this.buildPreparedMediaRowFromResultSet(resultSet))
        }
      } finally {
        resultSet.close()
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to list prepared media by plan id: ${JSON.stringify(error)}`)
    }
    return result
  }

  /** 按 topic_module 列出所有就绪且未过期的预生成图（按 created_at DESC） */
  async listReadyPreparedMediaByModule(topicModule: string, limit: number,
    nowMs: number): Promise<PreparedMediaRow[]> {
    const result: PreparedMediaRow[] = []
    if (this.rdbStore === null || topicModule === '' || limit <= 0) {
      return result
    }
    const safeLimit: number = Math.max(1, Math.min(limit, 500))
    try {
      const predicates = new relationalStore.RdbPredicates(TableNames.PREPARED_MEDIA)
      predicates.equalTo('topic_module', topicModule)
      predicates.equalTo('status', 'ready')
      predicates.greaterThan('expires_at', nowMs)
      predicates.orderByDesc('created_at')
      predicates.limitAs(safeLimit)
      const resultSet = await this.rdbStore.query(predicates)
      try {
        while (resultSet.goToNextRow()) {
          result.push(this.buildPreparedMediaRowFromResultSet(resultSet))
        }
      } finally {
        resultSet.close()
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to list ready prepared media by module: ${JSON.stringify(error)}`)
    }
    return result
  }

  private buildPreparedMediaRowFromResultSet(rs: relationalStore.ResultSet): PreparedMediaRow {
    const row = new PreparedMediaRow()
    row.id = this.safeGetString(rs, 'id')
    row.planId = this.safeGetString(rs, 'plan_id')
    row.topicKey = this.safeGetString(rs, 'topic_key')
    row.topicModule = this.safeGetString(rs, 'topic_module')
    row.prompt = this.safeGetString(rs, 'prompt')
    row.revisedPrompt = this.safeGetString(rs, 'revised_prompt')
    row.providerId = this.safeGetString(rs, 'provider_id')
    row.providerName = this.safeGetString(rs, 'provider_name')
    row.modelId = this.safeGetString(rs, 'model_id')
    row.modelName = this.safeGetString(rs, 'model_name')
    row.filePath = this.safeGetString(rs, 'file_path')
    row.mimeType = this.safeGetString(rs, 'mime_type', 'image/png')
    row.aspectRatio = this.safeGetString(rs, 'aspect_ratio', 'square')
    row.status = this.safeGetString(rs, 'status', 'ready')
    row.errorMessage = this.safeGetString(rs, 'error_message')
    row.consumedCount = this.safeGetLong(rs, 'consumed_count', 0)
    row.lastConsumedAt = this.safeGetLong(rs, 'last_consumed_at', 0)
    row.createdAt = this.safeGetLong(rs, 'created_at', 0)
    row.expiresAt = this.safeGetLong(rs, 'expires_at', 0)
    return row
  }

  // =================== image_index CRUD ===================
  //
  // 统一图片索引：替代 EnglishQuizImageIndex Preferences 缓存 + prepared_media 表的双轨存储。
  // 详见 plan: /Users/mac/.claude/plans/adaptive-stirring-feigenbaum.md

  /**
   * 插入或更新 image_index 行。
   * 唯一约束：(source, key) — 命中已有行时 update，不存在时 insert。
   * 返回 false 表示写失败或参数非法。
   */
  async upsertImageIndex(row: ImageIndexRow): Promise<boolean> {
    if (this.rdbStore === null) {
      return false
    }
    try {
      const valueBucket: relationalStore.ValuesBucket = {
        id: row.id,
        source: row.source,
        key: row.key,
        file_path: row.filePath,
        prompt: row.prompt,
        revised_prompt: row.revisedPrompt,
        provider_id: row.providerId,
        provider_name: row.providerName,
        model_id: row.modelId,
        model_name: row.modelName,
        mime_type: row.mimeType,
        aspect_ratio: row.aspectRatio,
        status: row.status,
        error_message: row.errorMessage,
        consumed_count: row.consumedCount,
        last_consumed_at: row.lastConsumedAt,
        created_at: row.createdAt,
        expires_at: row.expiresAt,
        plan_id: row.planId
      }
      const predicates = new relationalStore.RdbPredicates(TableNames.IMAGE_INDEX)
      predicates.equalTo('id', row.id)
      const updated = await this.rdbStore.update(valueBucket, predicates)
      if (updated === 0) {
        await this.rdbStore.insert(TableNames.IMAGE_INDEX, valueBucket)
      }
      return true
    } catch (error) {
      console.error('DatabaseService', `Failed to upsert image index: ${JSON.stringify(error)}`)
      return false
    }
  }

  /**
   * 按 (source, key) 查找最近一张未过期的 ready 行。
   * 匹配规则：status='ready' AND (expires_at=0 OR expires_at>nowMs)，按 created_at DESC 取最近一条。
   * 未命中返回 null。
   */
  async findImageIndexByKey(source: string, key: string, nowMs: number): Promise<ImageIndexRow | null> {
    if (this.rdbStore === null || source === '' || key === '') {
      return null
    }
    try {
      // RdbPredicates 不直接支持 OR 拆解；用两条分查，内存合并取最近一条
      // 路径 A：expires_at = 0 永不过期
      const predA = new relationalStore.RdbPredicates(TableNames.IMAGE_INDEX)
      predA.equalTo('source', source)
      predA.equalTo('key', key)
      predA.equalTo('status', 'ready')
      predA.equalTo('expires_at', 0)
      predA.orderByDesc('created_at')
      predA.limitAs(1)
      const rsA = await this.rdbStore.query(predA)
      try {
        if (rsA.goToFirstRow()) {
          return this.buildImageIndexRowFromResultSet(rsA)
        }
      } finally {
        rsA.close()
      }

      // 路径 B：expires_at > nowMs 仍有效
      const predB = new relationalStore.RdbPredicates(TableNames.IMAGE_INDEX)
      predB.equalTo('source', source)
      predB.equalTo('key', key)
      predB.equalTo('status', 'ready')
      predB.greaterThan('expires_at', nowMs)
      predB.orderByDesc('created_at')
      predB.limitAs(1)
      const rsB = await this.rdbStore.query(predB)
      try {
        if (rsB.goToFirstRow()) {
          return this.buildImageIndexRowFromResultSet(rsB)
        }
      } finally {
        rsB.close()
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to find image index by key: ${JSON.stringify(error)}`)
    }
    return null
  }

  /**
   * 命中一次 image_index 行：递增 consumed_count + 更新 last_consumed_at。
   * 行不存在时静默返回（best-effort）。
   */
  async markImageIndexConsumed(id: string, nowMs: number): Promise<void> {
    if (this.rdbStore === null || id === '') {
      return
    }
    try {
      const predicates = new relationalStore.RdbPredicates(TableNames.IMAGE_INDEX)
      predicates.equalTo('id', id)
      const current = await this.findImageIndexById(id)
      const nextCount = (current?.consumedCount ?? 0) + 1
      const valueBucket: relationalStore.ValuesBucket = {
        consumed_count: nextCount,
        last_consumed_at: nowMs
      }
      await this.rdbStore.update(valueBucket, predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to mark image index consumed: ${JSON.stringify(error)}`)
    }
  }

  private async findImageIndexById(id: string): Promise<ImageIndexRow | null> {
    if (this.rdbStore === null) {
      return null
    }
    try {
      const predicates = new relationalStore.RdbPredicates(TableNames.IMAGE_INDEX)
      predicates.equalTo('id', id)
      const resultSet = await this.rdbStore.query(predicates)
      try {
        if (resultSet.goToFirstRow()) {
          return this.buildImageIndexRowFromResultSet(resultSet)
        }
      } finally {
        resultSet.close()
      }
    } catch (_e) {
      return null
    }
    return null
  }

  /**
   * 列出已过期的 image_index 行（expires_at > 0 AND expires_at < nowMs），
   * 调用方可先删文件再调 deleteExpiredImageIndex 删行。
   */
  async listExpiredImageIndex(nowMs: number): Promise<ImageIndexRow[]> {
    const result: ImageIndexRow[] = []
    if (this.rdbStore === null) {
      return result
    }
    try {
      const predicates = new relationalStore.RdbPredicates(TableNames.IMAGE_INDEX)
      predicates.greaterThan('expires_at', 0)
      predicates.lessThan('expires_at', nowMs)
      const resultSet = await this.rdbStore.query(predicates)
      try {
        while (resultSet.goToNextRow()) {
          result.push(this.buildImageIndexRowFromResultSet(resultSet))
        }
      } finally {
        resultSet.close()
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to list expired image index: ${JSON.stringify(error)}`)
    }
    return result
  }

  /** 删除已过期的 image_index 行（expires_at > 0 AND expires_at < nowMs）。返回删除条数。 */
  async deleteExpiredImageIndex(nowMs: number): Promise<number> {
    if (this.rdbStore === null) {
      return 0
    }
    try {
      const predicates = new relationalStore.RdbPredicates(TableNames.IMAGE_INDEX)
      predicates.greaterThan('expires_at', 0)
      predicates.lessThan('expires_at', nowMs)
      return await this.rdbStore.delete(predicates)
    } catch (error) {
      console.error('DatabaseService', `Failed to delete expired image index: ${JSON.stringify(error)}`)
      return 0
    }
  }

  /** 按 source 列出最近的 image_index 行（按 created_at DESC），limit 截断。 */
  async listImageIndexBySource(source: string, limit: number): Promise<ImageIndexRow[]> {
    const result: ImageIndexRow[] = []
    if (this.rdbStore === null || source === '') {
      return result
    }
    try {
      const predicates = new relationalStore.RdbPredicates(TableNames.IMAGE_INDEX)
      predicates.equalTo('source', source)
      predicates.orderByDesc('created_at')
      predicates.limitAs(limit)
      const resultSet = await this.rdbStore.query(predicates)
      try {
        while (resultSet.goToNextRow()) {
          result.push(this.buildImageIndexRowFromResultSet(resultSet))
        }
      } finally {
        resultSet.close()
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to list image index by source: ${JSON.stringify(error)}`)
    }
    return result
  }

  /** 按 (source, key) 删除 image_index 行。返回是否删除了至少一条。 */
  async deleteImageIndexByKey(source: string, key: string): Promise<boolean> {
    if (this.rdbStore === null || source === '' || key === '') {
      return false
    }
    try {
      const predicates = new relationalStore.RdbPredicates(TableNames.IMAGE_INDEX)
      predicates.equalTo('source', source)
      predicates.equalTo('key', key)
      const deleted = await this.rdbStore.delete(predicates)
      return deleted > 0
    } catch (error) {
      console.error('DatabaseService', `Failed to delete image index by key: ${JSON.stringify(error)}`)
      return false
    }
  }

  // ==================== 教学风格调整 CRUD ====================

  /**
   * 插入或更新教学风格调整行。
   * id 相同则覆盖（评估老师每日重跑 → 覆盖当日行）。
   */
  async upsertTeachingStyleAdjustment(row: TeachingStyleAdjustmentRow): Promise<boolean> {
    if (this.rdbStore === null || row.id === '') {
      return false
    }
    try {
      const valueBucket: relationalStore.ValuesBucket = {
        id: row.id,
        effective_date: row.effective_date,
        expires_at: row.expires_at,
        source_weekly_trend_id: row.source_weekly_trend_id,
        source_session_count: row.source_session_count,
        difficulty_tendency: row.difficulty_tendency,
        feedback_tone: row.feedback_tone,
        weak_strong_balance: row.weak_strong_balance,
        learning_pace: row.learning_pace,
        difficulty_rationale: row.difficulty_rationale,
        feedback_rationale: row.feedback_rationale,
        balance_rationale: row.balance_rationale,
        pace_rationale: row.pace_rationale,
        evaluator_provider_id: row.evaluator_provider_id,
        evaluator_model_id: row.evaluator_model_id,
        evaluator_model_name: row.evaluator_model_name,
        confidence: row.confidence,
        status: row.status,
        created_at: row.created_at
      }
      const predicates = new relationalStore.RdbPredicates(TableNames.TEACHING_STYLE_ADJUSTMENTS)
      predicates.equalTo('id', row.id)
      const updated = await this.rdbStore.update(valueBucket, predicates)
      if (updated === 0) {
        await this.rdbStore.insert(TableNames.TEACHING_STYLE_ADJUSTMENTS, valueBucket)
      }
      return true
    } catch (error) {
      console.error('DatabaseService', `Failed to upsert teaching style adjustment: ${JSON.stringify(error)}`)
      return false
    }
  }

  /**
   * 取当前生效的教学风格调整。
   * 语义：effective_date <= asOfYMD AND expires_at > nowMs 中 effective_date 最近的一行。
   * - asOfYMD: 'YYYY-MM-DD'（评估当天），空字符串时取今天
   * - 返回 null 表示无当前调整（首日 / 评估未跑 / 全部过期）
   */
  async getCurrentTeachingStyleAdjustment(asOfYMD: string, nowMs: number): Promise<TeachingStyleAdjustmentRow | null> {
    if (this.rdbStore === null) {
      return null
    }
    const targetYMD = asOfYMD === '' ? '' : asOfYMD
    try {
      const predicates = new relationalStore.RdbPredicates(TableNames.TEACHING_STYLE_ADJUSTMENTS)
      if (targetYMD !== '') {
        predicates.lessThanOrEqualTo('effective_date', targetYMD)
      }
      predicates.greaterThan('expires_at', nowMs)
      predicates.orderByDesc('effective_date')
      predicates.limitAs(1)
      const resultSet = await this.rdbStore.query(predicates)
      try {
        if (resultSet.goToFirstRow()) {
          return this.buildTeachingStyleAdjustmentRowFromResultSet(resultSet)
        }
      } finally {
        resultSet.close()
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to get current teaching style adjustment: ${JSON.stringify(error)}`)
    }
    return null
  }

  /** 清理过期教学风格调整行（expires_at <= nowMs）。返回删除条数。 */
  async cleanupExpiredTeachingStyleAdjustments(nowMs: number): Promise<number> {
    if (this.rdbStore === null) {
      return 0
    }
    try {
      const predicates = new relationalStore.RdbPredicates(TableNames.TEACHING_STYLE_ADJUSTMENTS)
      predicates.lessThanOrEqualTo('expires_at', nowMs)
      const deleted = await this.rdbStore.delete(predicates)
      return deleted
    } catch (error) {
      console.error('DatabaseService', `Failed to cleanup expired teaching style adjustments: ${JSON.stringify(error)}`)
      return 0
    }
  }

  private buildTeachingStyleAdjustmentRowFromResultSet(rs: relationalStore.ResultSet): TeachingStyleAdjustmentRow {
    const row = new TeachingStyleAdjustmentRow()
    row.id = this.safeGetString(rs, 'id')
    row.effective_date = this.safeGetString(rs, 'effective_date')
    row.expires_at = this.safeGetLong(rs, 'expires_at', 0)
    row.source_weekly_trend_id = this.safeGetString(rs, 'source_weekly_trend_id')
    row.source_session_count = this.safeGetLong(rs, 'source_session_count', 0)
    row.difficulty_tendency = this.safeGetString(rs, 'difficulty_tendency', 'current')
    row.feedback_tone = this.safeGetString(rs, 'feedback_tone', 'gentle')
    row.weak_strong_balance = this.safeGetString(rs, 'weak_strong_balance', 'balanced')
    row.learning_pace = this.safeGetString(rs, 'learning_pace', 'standard')
    row.difficulty_rationale = this.safeGetString(rs, 'difficulty_rationale')
    row.feedback_rationale = this.safeGetString(rs, 'feedback_rationale')
    row.balance_rationale = this.safeGetString(rs, 'balance_rationale')
    row.pace_rationale = this.safeGetString(rs, 'pace_rationale')
    row.evaluator_provider_id = this.safeGetString(rs, 'evaluator_provider_id')
    row.evaluator_model_id = this.safeGetString(rs, 'evaluator_model_id')
    row.evaluator_model_name = this.safeGetString(rs, 'evaluator_model_name')
    row.confidence = this.safeGetDouble(rs, 'confidence', 0)
    row.status = this.safeGetString(rs, 'status', 'done')
    row.created_at = this.safeGetLong(rs, 'created_at', 0)
    return row
  }

  // ==================== 周级趋势 CRUD ====================

  /**
   * 插入或更新周级趋势行。
   * id 格式 'wt_YYYYMMDD'，由调用方生成；相同 weekStartYMD 的行会被覆盖。
   */
  async upsertWeeklyTrend(row: WeeklyTrendRow): Promise<boolean> {
    if (this.rdbStore === null || row.id === '') {
      return false
    }
    try {
      const valueBucket: relationalStore.ValuesBucket = {
        id: row.id,
        week_start_ymd: row.week_start_ymd,
        week_end_ymd: row.week_end_ymd,
        computed_at: row.computed_at,
        source_window_days: row.source_window_days,
        trend_json: row.trend_json
      }
      const predicates = new relationalStore.RdbPredicates(TableNames.WEEKLY_TRENDS)
      predicates.equalTo('id', row.id)
      const updated = await this.rdbStore.update(valueBucket, predicates)
      if (updated === 0) {
        await this.rdbStore.insert(TableNames.WEEKLY_TRENDS, valueBucket)
      }
      return true
    } catch (error) {
      console.error('DatabaseService', `Failed to upsert weekly trend: ${JSON.stringify(error)}`)
      return false
    }
  }

  /** 取最近一周的周级趋势行（按 computed_at DESC） */
  async getLatestWeeklyTrend(): Promise<WeeklyTrendRow | null> {
    if (this.rdbStore === null) {
      return null
    }
    try {
      const predicates = new relationalStore.RdbPredicates(TableNames.WEEKLY_TRENDS)
      predicates.orderByDesc('computed_at')
      predicates.limitAs(1)
      const resultSet = await this.rdbStore.query(predicates)
      try {
        if (resultSet.goToFirstRow()) {
          return this.buildWeeklyTrendRowFromResultSet(resultSet)
        }
      } finally {
        resultSet.close()
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to get latest weekly trend: ${JSON.stringify(error)}`)
    }
    return null
  }

  /** 按 weekStartYMD 查找周级趋势行 */
  async getWeeklyTrendByWeekStart(weekStartYMD: string): Promise<WeeklyTrendRow | null> {
    if (this.rdbStore === null || weekStartYMD === '') {
      return null
    }
    try {
      const predicates = new relationalStore.RdbPredicates(TableNames.WEEKLY_TRENDS)
      predicates.equalTo('week_start_ymd', weekStartYMD)
      predicates.orderByDesc('computed_at')
      predicates.limitAs(1)
      const resultSet = await this.rdbStore.query(predicates)
      try {
        if (resultSet.goToFirstRow()) {
          return this.buildWeeklyTrendRowFromResultSet(resultSet)
        }
      } finally {
        resultSet.close()
      }
    } catch (error) {
      console.error('DatabaseService', `Failed to get weekly trend by week start: ${JSON.stringify(error)}`)
    }
    return null
  }

  private buildWeeklyTrendRowFromResultSet(rs: relationalStore.ResultSet): WeeklyTrendRow {
    const row = new WeeklyTrendRow()
    row.id = this.safeGetString(rs, 'id')
    row.week_start_ymd = this.safeGetString(rs, 'week_start_ymd')
    row.week_end_ymd = this.safeGetString(rs, 'week_end_ymd')
    row.computed_at = this.safeGetLong(rs, 'computed_at', 0)
    row.source_window_days = this.safeGetLong(rs, 'source_window_days', 7)
    row.trend_json = this.safeGetString(rs, 'trend_json')
    return row
  }

  /**
   * 一次性迁移：将老 prepared_media 表 + EnglishQuizImageIndex Preferences
   * 合并到新的 image_index 表。详见 plan。
   *
   * 触发位置：DatabaseService.doInitialize 末尾（fire-and-forget）。
   * 幂等：依赖 Preferences 标志 IMAGE_INDEX_MIGRATION_DONE。
   * 失败兜底：单行失败不阻塞后续；最终写标志避免反复重试。
   */
  async runImageIndexMigration(): Promise<ImageIndexMigrationResult> {
    if (this.rdbStore === null) {
      return EMPTY_MIGRATION_RESULT
    }
    // PreferencesService 不依赖 DatabaseService（无循环引用），可直接 import
    const preferencesService = getPreferencesService()

    const doneKey = 'IMAGE_INDEX_MIGRATION_DONE'
    const quizKey = 'ENGLISH_QUIZ_IMAGE_INDEX_JSON'
    try {
      const alreadyDone: boolean = await preferencesService.getBoolean(doneKey, false)
      if (alreadyDone) {
        return EMPTY_MIGRATION_RESULT
      }
    } catch (_e) {
      // 取不到视为未做，继续尝试
    }

    let sourceCount = 0
    let quizCount = 0

    // 1) prepared_media → image_index (source='lesson_plan', key=topic_key)
    try {
      const preparedRows: PreparedMediaRow[] = []
      const predA = new relationalStore.RdbPredicates(TableNames.PREPARED_MEDIA)
      predA.orderByDesc('created_at')
      const rsA = await this.rdbStore.query(predA)
      try {
        while (rsA.goToNextRow()) {
          preparedRows.push(this.buildPreparedMediaRowFromResultSet(rsA))
        }
      } finally {
        rsA.close()
      }
      for (const r of preparedRows) {
        if (r.topicKey === '' || r.filePath === '') {
          continue
        }
        const newRow = new ImageIndexRow()
        newRow.id = r.id  // 沿用 prepared_media 的 id（格式 pm_xxx）
        newRow.source = 'lesson_plan'
        newRow.key = r.topicKey
        newRow.filePath = r.filePath
        newRow.prompt = r.prompt
        newRow.revisedPrompt = r.revisedPrompt
        newRow.providerId = r.providerId
        newRow.providerName = r.providerName
        newRow.modelId = r.modelId
        newRow.modelName = r.modelName
        newRow.mimeType = r.mimeType
        newRow.aspectRatio = r.aspectRatio
        newRow.status = r.status
        newRow.errorMessage = r.errorMessage
        newRow.consumedCount = r.consumedCount
        newRow.lastConsumedAt = r.lastConsumedAt
        newRow.createdAt = r.createdAt
        newRow.expiresAt = r.expiresAt
        newRow.planId = r.planId
        try {
          await this.upsertImageIndex(newRow)
          sourceCount += 1
        } catch (e) {
          console.warn('DatabaseService', `migration: skip prepared row ${r.id}: ${JSON.stringify(e)}`)
        }
      }
    } catch (e) {
      console.error('DatabaseService', `runImageIndexMigration prepared phase failed: ${JSON.stringify(e)}`)
    }

    // 2) EnglishQuizImageIndex Preferences JSON → image_index (source='english_quiz', key=entry.key)
    try {
      const jsonStr: string = await preferencesService.getString(quizKey, '')
      if (jsonStr !== '') {
        // 老 JSON 是 Record<key, entry> 格式；parseQuizIndexJson 把它展平成 entries 数组
        // （每条 entry 缺 modelId/modelName/providerId/providerName，留空）
        const parsed: QuizIndexStoreShape | null = parseQuizIndexJson(jsonStr)
        if (parsed !== null && Array.isArray(parsed.entries) && parsed.entries.length > 0) {
          const record = JSON.parse(jsonStr) as Record<string, Object>
          const oldKeys = Object.keys(record)
          for (let i = 0; i < oldKeys.length; i++) {
            const oldKey = oldKeys[i]
            const e = parsed.entries[i]
            if (e.filePath === '' || e.createdAt === 0) {
              continue
            }
            const newRow = new ImageIndexRow()
            // 生成新 id（eq_<createdAt>_<key>），保证唯一且与 lesson_plan 命名空间不冲突
            const safeKey = oldKey.replace(/[^a-z0-9_]/gi, '_').substring(0, 60)
            newRow.id = `eq_${e.createdAt}_${safeKey}`
            newRow.source = 'english_quiz'
            newRow.key = oldKey
            newRow.filePath = e.filePath
            newRow.prompt = e.prompt
            newRow.mimeType = e.mimeType
            // e.word / e.sentence 仅供调试参考，不写入 image_index（key 已含 w:/s: 前缀）
            newRow.status = 'ready'
            newRow.createdAt = e.createdAt
            newRow.expiresAt = 0  // 永不过期
            try {
              await this.upsertImageIndex(newRow)
              quizCount += 1
            } catch (innerE) {
              console.warn('DatabaseService', `migration: skip quiz entry ${oldKey}: ${JSON.stringify(innerE)}`)
            }
          }
        }
      }
    } catch (e) {
      console.error('DatabaseService', `runImageIndexMigration quiz phase failed: ${JSON.stringify(e)}`)
    }

    // 3) 写迁移完成标志
    try {
      await preferencesService.setBoolean(doneKey, true)
    } catch (e) {
      console.error('DatabaseService', `runImageIndexMigration: failed to set done flag: ${JSON.stringify(e)}`)
    }

    // 4) 删除老的 Preferences JSON（节省空间；与新表重复了）
    let deleted = false
    try {
      await preferencesService.remove(quizKey)
      deleted = true
    } catch (e) {
      console.warn('DatabaseService', `runImageIndexMigration: failed to remove quiz pref: ${JSON.stringify(e)}`)
    }

    console.info('DatabaseService',
      `runImageIndexMigration done: lesson_plan=${sourceCount}, english_quiz=${quizCount}, prefRemoved=${deleted}`)
    const result: ImageIndexMigrationResult = {
      source: sourceCount,
      quiz: quizCount,
      deleted
    }
    return result
  }

  private buildImageIndexRowFromResultSet(rs: relationalStore.ResultSet): ImageIndexRow {
    const row = new ImageIndexRow()
    row.id = this.safeGetString(rs, 'id')
    row.source = this.safeGetString(rs, 'source', 'english_quiz')
    row.key = this.safeGetString(rs, 'key')
    row.filePath = this.safeGetString(rs, 'file_path')
    row.prompt = this.safeGetString(rs, 'prompt')
    row.revisedPrompt = this.safeGetString(rs, 'revised_prompt')
    row.providerId = this.safeGetString(rs, 'provider_id')
    row.providerName = this.safeGetString(rs, 'provider_name')
    row.modelId = this.safeGetString(rs, 'model_id')
    row.modelName = this.safeGetString(rs, 'model_name')
    row.mimeType = this.safeGetString(rs, 'mime_type', 'image/png')
    row.aspectRatio = this.safeGetString(rs, 'aspect_ratio', 'square')
    row.status = this.safeGetString(rs, 'status', 'ready')
    row.errorMessage = this.safeGetString(rs, 'error_message')
    row.consumedCount = this.safeGetLong(rs, 'consumed_count', 0)
    row.lastConsumedAt = this.safeGetLong(rs, 'last_consumed_at', 0)
    row.createdAt = this.safeGetLong(rs, 'created_at', 0)
    row.expiresAt = this.safeGetLong(rs, 'expires_at', 0)
    row.planId = this.safeGetString(rs, 'plan_id')
    return row
  }
}

// 使用统计 - 总览数据
export interface UsageOverviewStats {
  sessionCount: number
  messageCount: number
  distinctModelCount: number
  activeDayCount: number
}

// 使用统计 - 模型排行单项
export interface ModelUsageRankingItem {
  modelName: string
  modelId: string
  count: number
}

interface UsageMessageRow {
  role: string
  modelName: string
  modelId: string
  timestamp: number
}

// 工具事件数据接口
export interface ToolEventData {
  id: string
  sessionId: string
  messageId: string
  toolCallId: string
  toolName: string
  toolDisplayName: string
  sourceLabel: string
  sourceType: string
  permissionLevel: string
  toolArguments: string
  toolResult: string
  status: string
  createdAt: number
  completedAt: number
}

// 服务商配置接口
export interface ProviderConfig {
  id: string
  name: string
  type: string
  apiStyle: string
  openaiTransport: string
  apiKey: string
  requiresApiKey: boolean
  baseUrl: string
  isEnabled: boolean
  modelsJson: string
  iconSymbol: string
  sortOrder: number
  isPreset: boolean   // 是否为预设供应商
  iconPath: string    // 图标文件路径
  apiPath: string     // API 路径（可选）
  customHeadersJson: string  // 自定义请求头 JSON
  iconType: string    // 图标类型
  textIcon: string    // 文字图标内容
  textIconBgColor: string  // 文字图标背景色
  customImagePath: string  // 自定义图片路径
}

// 导出单例实例获取方法
export function getDatabaseService(): DatabaseService {
  return DatabaseService.getInstance()
}
