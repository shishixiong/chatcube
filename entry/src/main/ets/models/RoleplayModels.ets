/**
 * 英语小剧场（english_roleplay）数据模型
 *
 * M0 形态：2D 绘本情景 + 预置剧本库 + 6-8 岁（点选句子 / 词块排句两种输入）。
 * 剧本数据全部预置在 config/RoleplayScripts.ets，播放阶段不调用 LLM、不依赖网络。
 */

/** NPC / 孩子的一句台词（英文 + 中文提示） */
export interface RoleplaySpeech {
  en: string
  zh: string
}

/** 点选句子的一个选项 */
export interface RoleplayOption {
  id: string
  /** 孩子要选的英文句子 */
  text: string
  /** 对应的中文意思（小字提示） */
  zh: string
  /** rawfile 下的图片路径，如 kids/vocab/bread.svg */
  icon: string
}

/**
 * 一轮输入。
 * kind = 'choice'：从 options 里选出 answerId 对应的句子。
 * kind = 'order'：把打乱顺序的 chips 按 answerTokens 的顺序排成句子。
 */
export interface RoleplayInput {
  kind: string
  prompt: string
  options: RoleplayOption[]
  answerId: string
  chips: string[]
  answerTokens: string[]
}

/** 一轮对话 */
export interface RoleplayRound {
  id: string
  npc: RoleplaySpeech
  input: RoleplayInput
  success: RoleplaySpeech
  retry: RoleplaySpeech
  /** 三级提示（由浅到深） */
  hints: string[]
}

/** 一个预置剧本 */
export interface RoleplayScenario {
  id: string
  title: string
  titleEn: string
  mission: string
  missionEn: string
  npcName: string
  npcRole: string
  /** rawfile 下的 NPC 立绘路径 */
  npcIcon: string
  /** rawfile 下的场景插画路径 */
  scene: string
  targetWords: string[]
  rounds: RoleplayRound[]
  outro: RoleplaySpeech
}

/** 卡片提交给 ToolExecutionService / AI 的结算回执 */
export interface RoleplayAnswerPayload {
  answered: boolean
  completed: boolean
  cancelled: boolean
  scenario: string
  scenario_title: string
  rounds_completed: number
  rounds_total: number
  first_try_correct: number
  hints_used: number
  stars: number
  sentences: string[]
  target_words: string[]
  skill_key: string
}

/** 参数校验结果 */
export interface RoleplayArgsValidation {
  ok: boolean
  scenario: string
  error: string
}
