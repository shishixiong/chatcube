import { preferences } from '@kit.ArkData'
import { Context } from '@kit.AbilityKit'
import { AppError, AppErrorCode, toErrorDetail } from '../models/AppError'

// 偏好设置键名常量
export class PreferenceKeys {
  static readonly CURRENT_MODEL_ID: string = 'current_model_id'
  static readonly CURRENT_MODEL_NAME: string = 'current_model_name'
  static readonly CURRENT_PROVIDER_ID: string = 'current_provider_id'
  static readonly CURRENT_ASSISTANT_ID: string = 'current_assistant_id'
  static readonly THEME_MODE: string = 'theme_mode'
  static readonly SYSTEM_DARK_MODE: string = 'system_dark_mode'
  static readonly LANGUAGE: string = 'language'
  static readonly PROVIDERS_CONFIG: string = 'providers_config'
  static readonly PROVIDER_MIGRATION_VERSION: string = 'provider_migration_version'

  // 默认模型配置
  static readonly DEFAULT_CHAT_MODEL_ID: string = 'default_chat_model_id'
  static readonly DEFAULT_CHAT_PROVIDER_ID: string = 'default_chat_provider_id'
  static readonly DEFAULT_CHAT_MODEL_NAME: string = 'default_chat_model_name'
  static readonly DEFAULT_CHAT_PROVIDER_NAME: string = 'default_chat_provider_name'
  static readonly DEFAULT_TITLE_MODEL_ID: string = 'default_title_model_id'
  static readonly DEFAULT_TITLE_PROVIDER_ID: string = 'default_title_provider_id'
  static readonly DEFAULT_TITLE_MODEL_NAME: string = 'default_title_model_name'
  static readonly DEFAULT_TITLE_PROVIDER_NAME: string = 'default_title_provider_name'
  static readonly DEFAULT_TRANSLATE_MODEL_ID: string = 'default_translate_model_id'
  static readonly DEFAULT_TRANSLATE_PROVIDER_ID: string = 'default_translate_provider_id'
  static readonly DEFAULT_TRANSLATE_MODEL_NAME: string = 'default_translate_model_name'
  static readonly DEFAULT_TRANSLATE_PROVIDER_NAME: string = 'default_translate_provider_name'
  static readonly DEFAULT_IMAGE_MODEL_ID: string = 'default_image_model_id'
  static readonly DEFAULT_IMAGE_PROVIDER_ID: string = 'default_image_provider_id'
  static readonly DEFAULT_IMAGE_MODEL_NAME: string = 'default_image_model_name'
  static readonly DEFAULT_IMAGE_PROVIDER_NAME: string = 'default_image_provider_name'
  static readonly DEFAULT_MUSIC_MODEL_ID: string = 'default_music_model_id'
  static readonly DEFAULT_MUSIC_PROVIDER_ID: string = 'default_music_model_provider_id'
  static readonly DEFAULT_MUSIC_MODEL_NAME: string = 'default_music_model_name'
  static readonly DEFAULT_MUSIC_PROVIDER_NAME: string = 'default_music_model_provider_name'
  static readonly DEFAULT_VIDEO_MODEL_ID: string = 'default_video_model_id'
  static readonly DEFAULT_VIDEO_PROVIDER_ID: string = 'default_video_model_provider_id'
  static readonly DEFAULT_VIDEO_MODEL_NAME: string = 'default_video_model_name'
  static readonly DEFAULT_VIDEO_PROVIDER_NAME: string = 'default_video_model_provider_name'

  // 图像生成提示词库
  static readonly IMAGE_PROMPT_TEMPLATES_JSON: string = 'image_prompt_templates_json'
  static readonly IMAGE_PROMPT_TEMPLATES_VERSION: string = 'image_prompt_templates_version'
  static readonly IMAGE_PROMPT_TEMPLATE_RECOMMENDATIONS_VISIBLE: string = 'image_prompt_template_recommendations_visible'

  // Prompt 配置
  static readonly TITLE_PROMPT_TEMPLATE: string = 'title_prompt_template'
  static readonly TRANSLATE_PROMPT_TEMPLATE: string = 'translate_prompt_template'
  static readonly TRANSLATE_TARGET_LANGUAGE: string = 'translate_target_language'
  static readonly CUSTOM_SYSTEM_PROMPT: string = 'custom_system_prompt'
  static readonly SYSTEM_PROMPT_ENABLED: string = 'system_prompt_enabled'

  // 儿童学习画像
  static readonly CHILD_PROFILE_JSON: string = 'child_profile_json'
  // 「我的这一年」预留数据：身高体重 / 去过城市 / 地铁公交次数（家长补录，JSON）
  static readonly YEARBOOK_EXTRAS_JSON: string = 'yearbook_extras_json'

  // 儿童动画片片库（CartoonEntry[] JSON，家长端「动画片管理」）
  static readonly CARTOON_LIBRARY_JSON: string = 'cartoon_library_json'

  // 儿童动画片观看额度（单次 20 分钟 / 每天 60 分钟 / 闲置 30 分钟重置）
  static readonly CARTOON_WATCH_DAY: string = 'cartoon_watch_day'
  static readonly CARTOON_WATCH_DAY_MS: string = 'cartoon_watch_day_ms'
  static readonly CARTOON_WATCH_SESSION_MS: string = 'cartoon_watch_session_ms'
  static readonly CARTOON_WATCH_LAST_ACTIVITY_MS: string = 'cartoon_watch_last_activity_ms'

  // 英语出题工具图片缓存索引
  static readonly ENGLISH_QUIZ_IMAGE_INDEX_JSON: string = 'english_quiz_image_index_json'

  // 3D 场景开场单词（农场 / 暖阳农场 / 圣诞村）最近一次选中的单词 id
  static readonly SCENE_OPENING_WORD_FARM_ENGLISH: string = 'scene_opening_word_farm_english'
  static readonly SCENE_OPENING_WORD_COZY_FARM_ENGLISH: string = 'scene_opening_word_cozy_farm_english'
  static readonly SCENE_OPENING_WORD_CHRISTMAS_ENGLISH: string = 'scene_opening_word_christmas_english'
  static readonly SCENE_OPENING_WORD_CONSTRUCTION_SITE_ENGLISH: string = 'scene_opening_word_construction_site_english'

  // 数字华容道最佳成绩 (按难度区分: number_puzzle_best_time_2/3/4/5, number_puzzle_best_moves_2/3/4/5)
  static readonly NUMBER_PUZZLE_BEST_TIME_PREFIX: string = 'number_puzzle_best_time_'
  static readonly NUMBER_PUZZLE_BEST_MOVES_PREFIX: string = 'number_puzzle_best_moves_'

  // 走迷宫最佳成绩 (按难度区分: maze_best_time_1/2/3/4, maze_best_moves_1/2/3/4, maze_best_stars_1/2/3/4)
  static readonly MAZE_BEST_TIME_PREFIX: string = 'maze_best_time_'
  static readonly MAZE_BEST_MOVES_PREFIX: string = 'maze_best_moves_'
  static readonly MAZE_BEST_STARS_PREFIX: string = 'maze_best_stars_'
  static readonly MAZE_BEST_RATING_PREFIX: string = 'maze_best_rating_'

  // 数独最佳成绩 (按难度区分: sudoku_best_time_1..5, sudoku_best_mistakes_1..5)
  static readonly SUDOKU_BEST_TIME_PREFIX: string = 'sudoku_best_time_'
  static readonly SUDOKU_BEST_MISTAKES_PREFIX: string = 'sudoku_best_mistakes_'

  // 记忆翻牌最佳成绩 (按难度区分: memory_match_best_moves_1..5, memory_match_best_time_1..5, memory_match_best_rating_1..5)
  static readonly MEMORY_MATCH_BEST_MOVES_PREFIX: string = 'memory_match_best_moves_'
  static readonly MEMORY_MATCH_BEST_TIME_PREFIX: string = 'memory_match_best_time_'
  static readonly MEMORY_MATCH_BEST_RATING_PREFIX: string = 'memory_match_best_rating_'

  // 贪吃蛇最佳得分 (按难度区分: snake_best_score_1..3)
  static readonly SNAKE_BEST_SCORE_PREFIX: string = 'snake_best_score_'
  // 泡泡龙逐关通关次数（JSON：{ version, clears: { levelId: count } }）
  static readonly BUBBLE_SHOOTER_PROGRESS_JSON: string = 'bubble_shooter_progress_json'
  // 机器人编程逐关最佳星数（JSON：{ version, bestStars: { levelId: stars } }）
  static readonly ROBOT_CODER_PROGRESS_JSON: string = 'robot_coder_progress_json'

  // 开心打地鼠最佳得分 (按难度区分: whack_a_mole_best_score_1..3)
  static readonly WHACK_A_MOLE_BEST_SCORE_PREFIX: string = 'whack_a_mole_best_score_'
  // 开心打地鼠排行榜 (JSON 数组: {name,score,difficulty,maxCombo,date,createdAt}, 每难度前 5)
  static readonly WHACK_A_MOLE_LEADERBOARD: string = 'whack_a_mole_leaderboard'

  // 速度王: 任意完成的最快用时; 全对王: correct===total 时的最快用时
  static readonly CATEGORIZATION_BEST_TIME_PREFIX: string = 'categorization_best_time_'
  static readonly CATEGORIZATION_BEST_PERFECT_PREFIX: string = 'categorization_best_perfect_'

  // 数学小游戏连胜 (按 skill_key 区分: math_quiz_streak_current_<skill_key>, math_quiz_streak_best_<skill_key>)
  static readonly MATH_QUIZ_STREAK_CURRENT_PREFIX: string = 'math_quiz_streak_current_'
  static readonly MATH_QUIZ_STREAK_BEST_PREFIX: string = 'math_quiz_streak_best_'

  // 分类小管家引导已观看标记 (true = 已看过, false 或无值 = 首次玩, 显示引导气泡)
  static readonly CATEGORIZATION_TUTORIAL_SEEN: string = 'categorization_tutorial_seen'

  // 儿童模式开关 (true = 冷启动直达儿童主屏, 成人壳收进算术题家长门后)
  static readonly KIDS_MODE_ENABLED: string = 'kids_mode_enabled'

  // 搜索服务配置
  static readonly SEARCH_SERVICE_ENABLED: string = 'search_service_enabled'
  static readonly SEARCH_CONVERSATION_ENABLED: string = 'search_conversation_enabled'
  static readonly SEARCH_ENGINE: string = 'search_engine'
  // 联网搜索模式: 'external_engine' (默认) | 'openai_builtin' (走 OpenAI Responses hosted web_search)
  // 与 SEARCH_ENGINE 解耦, 后者只表示外部引擎选择, 不受影响。
  static readonly SEARCH_MODE: string = 'search_mode'
  static readonly SEARCH_ENABLED_ENGINE_IDS_JSON: string = 'search_enabled_engine_ids_json'
  static readonly SEARCH_MAX_RESULTS: string = 'search_max_results'
  static readonly SEARCH_BRAVE_API_KEY: string = 'search_brave_api_key'
  static readonly SEARCH_TAVILY_API_KEY: string = 'search_tavily_api_key'
  static readonly SEARCH_TAVILY_BASE_URL: string = 'search_tavily_base_url'
  static readonly SEARCH_EXA_API_KEY: string = 'search_exa_api_key'
  static readonly SEARCH_EXA_BASE_URL: string = 'search_exa_base_url'
  static readonly SEARCH_METASO_API_KEY: string = 'search_metaso_api_key'
  static readonly SEARCH_FIRECRAWL_API_KEY: string = 'search_firecrawl_api_key'
  static readonly SEARCH_FIRECRAWL_BASE_URL: string = 'search_firecrawl_base_url'
  static readonly MCP_SERVER_CONFIGS_JSON: string = 'mcp_server_configs_json'
  static readonly CHAT_SELECTED_TOOL_IDS_JSON: string = 'chat_selected_tool_ids_json'
  static readonly CHAT_REASONING_LEVEL: string = 'chat_reasoning_level'
  static readonly CHAT_BUILTIN_IMAGE_GEN_ENABLED: string = 'chat_builtin_image_gen_enabled'

  // 主题配色
  static readonly COLOR_THEME: string = 'color_theme'

  // 通知配置
  static readonly NOTIFY_ENABLED: string = 'notify_enabled'
  static readonly NOTIFY_ON_COMPLETE: string = 'notify_on_complete'
  static readonly NOTIFY_ON_FAILED: string = 'notify_on_failed'

  // 握姿自适应配置
  static readonly HAND_ADAPTIVE_ENABLED: string = 'hand_adaptive_enabled'
  static readonly HAND_ADAPTIVE_NEW_CHAT: string = 'hand_adaptive_new_chat'

  // models.dev 能力匹配配置
  static readonly MODELS_DEV_BASE_URL: string = 'models_dev_base_url'
  static readonly MODELS_DEV_ENABLED: string = 'models_dev_enabled'
  static readonly MODEL_LOGO_INDEX_JSON: string = 'model_logo_index_json'

  // 聊天字体大小
  static readonly CHAT_FONT_SIZE: string = 'chat_font_size'

  // 聊天输入设置
  static readonly CHAT_INPUT_ENTER_KEY_SEND: string = 'chat_input_enter_key_send'

  // 平板聊天分栏
  static readonly CHAT_SPLIT_LIST_PANE_WIDTH: string = 'chat_split_list_pane_width'

  // 材质效果
  static readonly MATERIAL_TYPE: string = 'material_type'
  static readonly MATERIAL_LEVEL: string = 'material_level'
  static readonly LIGHT_COLOR_MODE: string = 'light_color_mode'

  // WebDAV 同步配置
  static readonly WEBDAV_SERVER_URL: string = 'webdav_server_url'
  static readonly WEBDAV_USERNAME: string = 'webdav_username'
  static readonly WEBDAV_PASSWORD: string = 'webdav_password'
  static readonly WEBDAV_REMOTE_DIR: string = 'webdav_remote_dir'
  static readonly WEBDAV_REMOTE_FILE_NAME: string = 'webdav_remote_file_name'
  static readonly WEBDAV_LAST_SYNC_TIME: string = 'webdav_last_sync_time'
  static readonly WEBDAV_LAST_BACKUP_SIZE: string = 'webdav_last_backup_size'

  // 首次启动引导
  static readonly ONBOARDING_COMPLETED: string = 'onboarding_completed'

  // 备课老师（每日动态教学）配置
  // 总开关：关闭后 notifySessionEnd 是 no-op，WorkScheduler 取消注册
  static readonly PLANNER_ENABLED: string = 'planner_enabled'
  // 触发时间（HH:MM 24h 本地时区），默认 21:00
  static readonly PLANNER_TRIGGER_TIME: string = 'planner_trigger_time'
  // 备课老师失败计数前缀（按 YYYYMMDD 区分），用于同日重试上限 3 次
  static readonly PLANNER_FAIL_COUNT_PREFIX: string = 'planner_fail_count_'

  // 评估老师（每日 23:00 教学风格评估）配置
  // 总开关：关闭后 WorkScheduler 取消注册，setInterval 降级也跳过
  static readonly EVALUATOR_ENABLED: string = 'evaluator_enabled'
  // 评估老师失败计数前缀（按 YYYYMMDD 区分），同日重试上限 3 次
  static readonly EVALUATOR_FAIL_COUNT_PREFIX: string = 'evaluator_fail_count_'
  // 评估老师最后运行日期（YYYYMMDD），用于 setInterval 降级去重
  static readonly EVALUATOR_LAST_RUN_DATE: string = 'evaluator_last_run_date'
  // 评估老师当日最后失败时间戳（毫秒，按 YYYYMMDD 区分），用于 failed 行 30min 重试窗口判断
  static readonly EVALUATOR_LAST_FAILED_AT_PREFIX: string = 'evaluator_last_failed_at_'
}

// models.dev 默认基址，PreferenceKeys.MODELS_DEV_BASE_URL 未配置时使用
export const DEFAULT_MODELS_DEV_BASE_URL: string = 'https://models.dev'

// 主题模式枚举
export enum ThemeMode {
  SYSTEM = 'system',
  LIGHT = 'light',
  DARK = 'dark'
}

// 语言枚举
export enum AppLanguage {
  SYSTEM = 'system',
  ZH_CN = 'zh-CN',
  EN_US = 'en-US'
}

export function normalizeAppLanguageValue(value: string): AppLanguage {
  if (value === '' || value === AppLanguage.SYSTEM || value === 'default') {
    return AppLanguage.SYSTEM
  }

  const normalizedValue = value.replace(/_/g, '-').toLowerCase()
  if (normalizedValue === 'default' || normalizedValue === 'system') {
    return AppLanguage.SYSTEM
  }
  if (normalizedValue.startsWith('zh')) {
    return AppLanguage.ZH_CN
  }
  if (normalizedValue.startsWith('en')) {
    return AppLanguage.EN_US
  }
  return AppLanguage.SYSTEM
}

// 偏好设置服务 - 单例模式
export class PreferencesService {
  private static instance: PreferencesService | null = null
  private dataPreferences: preferences.Preferences | null = null
  private readonly PREFERENCES_NAME: string = 'chatbox_preferences'
  private isInitialized: boolean = false

  private constructor() {
  }

  static getInstance(): PreferencesService {
    if (PreferencesService.instance === null) {
      PreferencesService.instance = new PreferencesService()
    }
    return PreferencesService.instance
  }

  async initialize(context: Context): Promise<void> {
    if (this.isInitialized) {
      return
    }
    try {
      // 获取偏好设置实例
      this.dataPreferences = await preferences.getPreferences(context, this.PREFERENCES_NAME)
      // 标记为已初始化
      this.isInitialized = true
    } catch (error) {
      // 捕获并记录初始化错误
      console.error('PreferencesService', `Failed to initialize preferences: ${JSON.stringify(error)}`)
      throw new AppError(
        AppErrorCode.PREFERENCES_INIT_FAILED,
        '偏好设置初始化失败',
        toErrorDetail(error as Object),
        false
      )
    }
  }

  // 获取字符串值
  async getString(key: string, defaultValue: string = ''): Promise<string> {
    if (this.dataPreferences === null) {
      return defaultValue
    }
    try {
      const value = await this.dataPreferences.get(key, defaultValue)
      return value as string
    } catch (error) {
      console.error('PreferencesService', `Failed to get string: ${JSON.stringify(error)}`)
      return defaultValue
    }
  }

  // 设置字符串值
  async setString(key: string, value: string): Promise<void> {
    if (this.dataPreferences === null) {
      return
    }
    try {
      await this.dataPreferences.put(key, value)
      await this.dataPreferences.flush()
    } catch (error) {
      console.error('PreferencesService', `Failed to set string: ${JSON.stringify(error)}`)
    }
  }

  // 获取数值
  async getNumber(key: string, defaultValue: number = 0): Promise<number> {
    if (this.dataPreferences === null) {
      return defaultValue
    }
    try {
      const value = await this.dataPreferences.get(key, defaultValue)
      return value as number
    } catch (error) {
      console.error('PreferencesService', `Failed to get number: ${JSON.stringify(error)}`)
      return defaultValue
    }
  }

  // 设置数值
  async setNumber(key: string, value: number): Promise<void> {
    if (this.dataPreferences === null) {
      return
    }
    try {
      await this.dataPreferences.put(key, value)
      await this.dataPreferences.flush()
    } catch (error) {
      console.error('PreferencesService', `Failed to set number: ${JSON.stringify(error)}`)
    }
  }

  // 获取布尔值
  async getBoolean(key: string, defaultValue: boolean = false): Promise<boolean> {
    if (this.dataPreferences === null) {
      return defaultValue
    }
    try {
      const value = await this.dataPreferences.get(key, defaultValue)
      return value as boolean
    } catch (error) {
      console.error('PreferencesService', `Failed to get boolean: ${JSON.stringify(error)}`)
      return defaultValue
    }
  }

  // 设置布尔值
  async setBoolean(key: string, value: boolean): Promise<void> {
    if (this.dataPreferences === null) {
      return
    }
    try {
      await this.dataPreferences.put(key, value)
      await this.dataPreferences.flush()
    } catch (error) {
      console.error('PreferencesService', `Failed to set boolean: ${JSON.stringify(error)}`)
    }
  }

  // 删除键值
  async remove(key: string): Promise<void> {
    if (this.dataPreferences === null) {
      return
    }
    try {
      await this.dataPreferences.delete(key)
      await this.dataPreferences.flush()
    } catch (error) {
      console.error('PreferencesService', `Failed to remove key: ${JSON.stringify(error)}`)
    }
  }

  // 检查键是否存在
  async has(key: string): Promise<boolean> {
    if (this.dataPreferences === null) {
      return false
    }
    try {
      return await this.dataPreferences.has(key)
    } catch (error) {
      console.error('PreferencesService', `Failed to check key: ${JSON.stringify(error)}`)
      return false
    }
  }

  // 获取所有键值对
  async getAll(): Promise<Map<string, preferences.ValueType>> {
    const result = new Map<string, preferences.ValueType>()
    if (this.dataPreferences === null) {
      return result
    }
    try {
      const allData = await this.dataPreferences.getAll()
      const keys = Object.keys(allData)
      for (let i = 0; i < keys.length; i++) {
        const key = keys[i]
        // 使用 get 方法逐个读取，避免索引访问
        const value = await this.dataPreferences.get(key, '')
        result.set(key, value)
      }
    } catch (error) {
      console.error('PreferencesService', `Failed to get all preferences: ${JSON.stringify(error)}`)
    }
    return result
  }

  // 设置任意类型值（批量导入用）
  async putValue(key: string, value: preferences.ValueType): Promise<void> {
    if (this.dataPreferences === null) {
      return
    }
    try {
      await this.dataPreferences.put(key, value)
      await this.dataPreferences.flush()
    } catch (error) {
      console.error('PreferencesService', `Failed to put value: ${JSON.stringify(error)}`)
    }
  }

  // 清空所有数据
  async clear(): Promise<void> {
    if (this.dataPreferences === null) {
      return
    }
    try {
      await this.dataPreferences.clear()
      await this.dataPreferences.flush()
    } catch (error) {
      console.error('PreferencesService', `Failed to clear preferences: ${JSON.stringify(error)}`)
    }
  }

  // ============ 便捷方法 ============

  // 获取当前选中的模型ID
  async getCurrentModelId(): Promise<string> {
    return await this.getString(PreferenceKeys.CURRENT_MODEL_ID, '')
  }

  // 设置当前选中的模型ID
  async setCurrentModelId(modelId: string): Promise<void> {
    await this.setString(PreferenceKeys.CURRENT_MODEL_ID, modelId)
  }

  // 获取当前选中的模型名称
  async getCurrentModelName(): Promise<string> {
    return await this.getString(PreferenceKeys.CURRENT_MODEL_NAME, '')
  }

  // 设置当前选中的模型名称
  async setCurrentModelName(modelName: string): Promise<void> {
    await this.setString(PreferenceKeys.CURRENT_MODEL_NAME, modelName)
  }

  // 获取当前选中的服务商ID
  async getCurrentProviderId(): Promise<string> {
    return await this.getString(PreferenceKeys.CURRENT_PROVIDER_ID, '')
  }

  // 设置当前选中的服务商ID
  async setCurrentProviderId(providerId: string): Promise<void> {
    await this.setString(PreferenceKeys.CURRENT_PROVIDER_ID, providerId)
  }

  async getCurrentAssistantId(): Promise<string> {
    return await this.getString(PreferenceKeys.CURRENT_ASSISTANT_ID, 'default')
  }

  async setCurrentAssistantId(assistantId: string): Promise<void> {
    await this.setString(PreferenceKeys.CURRENT_ASSISTANT_ID, assistantId !== '' ? assistantId : 'default')
  }

  // 获取主题模式
  async getThemeMode(): Promise<ThemeMode> {
    const mode = await this.getString(PreferenceKeys.THEME_MODE, ThemeMode.SYSTEM)
    return mode as ThemeMode
  }

  // 设置主题模式
  async setThemeMode(mode: ThemeMode): Promise<void> {
    await this.setString(PreferenceKeys.THEME_MODE, mode)
  }

  // 获取语言设置
  async getLanguage(): Promise<AppLanguage> {
    const lang = await this.getString(PreferenceKeys.LANGUAGE, AppLanguage.SYSTEM)
    return normalizeAppLanguageValue(lang)
  }

  // 设置语言
  async setLanguage(lang: AppLanguage): Promise<void> {
    await this.setString(PreferenceKeys.LANGUAGE, lang)
  }

  // 获取通知总开关
  async getNotifyEnabled(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.NOTIFY_ENABLED, true)
  }

  // 设置通知总开关
  async setNotifyEnabled(enabled: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.NOTIFY_ENABLED, enabled)
  }

  // 获取“完成时通知”开关
  async getNotifyOnComplete(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.NOTIFY_ON_COMPLETE, true)
  }

  // 设置“完成时通知”开关
  async setNotifyOnComplete(enabled: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.NOTIFY_ON_COMPLETE, enabled)
  }

  // 获取“失败时通知”开关
  async getNotifyOnFailed(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.NOTIFY_ON_FAILED, true)
  }

  // 设置”失败时通知”开关
  async setNotifyOnFailed(enabled: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.NOTIFY_ON_FAILED, enabled)
  }

  // 获取聊天字体大小
  async getChatFontSize(): Promise<number> {
    return await this.getNumber(PreferenceKeys.CHAT_FONT_SIZE, 15)
  }

  // 设置聊天字体大小
  async setChatFontSize(size: number): Promise<void> {
    await this.setNumber(PreferenceKeys.CHAT_FONT_SIZE, size)
  }

  // 获取聊天输入框回车键是否发送
  async getChatInputEnterKeySend(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.CHAT_INPUT_ENTER_KEY_SEND, false)
  }

  // 设置聊天输入框回车键是否发送
  async setChatInputEnterKeySend(enabled: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.CHAT_INPUT_ENTER_KEY_SEND, enabled)
  }

  // 获取材质类型
  async getMaterialType(): Promise<number> {
    return await this.getNumber(PreferenceKeys.MATERIAL_TYPE, 100) // ADAPTIVE
  }

  // 设置材质类型
  async setMaterialType(materialType: number): Promise<void> {
    await this.setNumber(PreferenceKeys.MATERIAL_TYPE, materialType)
  }

  // 获取材质级别
  async getMaterialLevel(): Promise<number> {
    return await this.getNumber(PreferenceKeys.MATERIAL_LEVEL, 10) // ADAPTIVE
  }

  // 设置材质级别
  async setMaterialLevel(materialLevel: number): Promise<void> {
    await this.setNumber(PreferenceKeys.MATERIAL_LEVEL, materialLevel)
  }

  // 获取光效颜色模式
  async getLightColorMode(): Promise<string> {
    return await this.getString(PreferenceKeys.LIGHT_COLOR_MODE, 'default')
  }

  // 设置光效颜色模式
  async setLightColorMode(mode: string): Promise<void> {
    await this.setString(PreferenceKeys.LIGHT_COLOR_MODE, mode)
  }

  // 获取首次启动引导完成态
  async getOnboardingCompleted(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.ONBOARDING_COMPLETED, false)
  }

  // 设置首次启动引导完成态
  async setOnboardingCompleted(completed: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.ONBOARDING_COMPLETED, completed)
  }

  // 获取分类小管家引导是否已观看
  async getCategorizationTutorialSeen(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.CATEGORIZATION_TUTORIAL_SEEN, false)
  }

  // 设置分类小管家引导已观看
  async setCategorizationTutorialSeen(seen: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.CATEGORIZATION_TUTORIAL_SEEN, seen)
  }

  // 获取儿童模式开关
  async getKidsModeEnabled(): Promise<boolean> {
    return await this.getBoolean(PreferenceKeys.KIDS_MODE_ENABLED, false)
  }

  // 设置儿童模式开关
  async setKidsModeEnabled(enabled: boolean): Promise<void> {
    await this.setBoolean(PreferenceKeys.KIDS_MODE_ENABLED, enabled)
  }
}

// 导出单例实例获取方法
export function getPreferencesService(): PreferencesService {
  return PreferencesService.getInstance()
}
