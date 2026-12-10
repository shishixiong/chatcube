import {
  isImageGenerationFunctionName,
  isScrapeWebFunctionName,
  isSearchWebFunctionName,
  normalizeToolFunctionName
} from './SearchToolIdentityUtils'

// 常见内置 / MCP 工具的 functionName 前缀归类。仅覆盖主流命名;无法命中的走 fallback 的齿轮。
// 选择 sys.symbol.* 时优先复用仓库里已出现过、能在 HarmonyOS 6 渲染的符号,避免编译期找不到资源。
const MEMORY_KEYWORDS: string[] = [
  'memory', 'add_memory', 'save_memory', 'update_memory', 'delete_memory', 'memory_tool'
]
const CLIPBOARD_KEYWORDS: string[] = [
  'clipboard', 'copy_text', 'clipboard_tool', 'read_clipboard', 'write_clipboard'
]
const TIME_KEYWORDS: string[] = [
  'get_time', 'time', 'current_time', 'now', 'get_time_info'
]
const TTS_KEYWORDS: string[] = [
  'tts', 'text_to_speech', 'speak', 'speech_generate'
]
const ASK_USER_KEYWORDS: string[] = [
  'ask_user', 'user_input', 'ask', 'questionnaire'
]
const SKILL_KEYWORDS: string[] = [
  'use_skill', 'skill', 'invoke_skill'
]
const MATH_KEYWORDS: string[] = [
  'math_verify', 'math_quiz', 'calculator', 'calculate', 'math'
]
const PROFILE_KEYWORDS: string[] = [
  'child_profile', 'profile', 'learning_profile'
]
const ENGLISH_KEYWORDS: string[] = [
  'english_quiz', 'english_vocab', 'english'
]
const HUARONGDAO_KEYWORDS: string[] = [
  'huarongdao', 'sliding_puzzle', 'number_puzzle'
]
const PINYIN_KEYWORDS: string[] = [
  'pinyin_quiz', 'pinyin_game', 'pinyin'
]
const MATCHING_PAIRS_KEYWORDS: string[] = [
  'matching_pairs', 'match_pairs'
]
const MAP_KEYWORDS: string[] = [
  'map_card', 'map_quiz', 'map_puzzle'
]
const ROOM_KEYWORDS: string[] = [
  'room_english'
]
const CITY_KEYWORDS: string[] = [
  'city_english'
]
const FARM_KEYWORDS: string[] = [
  'farm_english'
]
const AIRPORT_KEYWORDS: string[] = [
  'airport_english'
]
const CHARACTER_KEYWORDS: string[] = [
  'character_english'
]
const CHRISTMAS_KEYWORDS: string[] = [
  'christmas_english'
]
const COZY_FARM_KEYWORDS: string[] = [
  'cozy_farm_english'
]
const CONSTRUCTION_SITE_KEYWORDS: string[] = [
  'construction_site_english'
]
const NUMBER_BLOCKS_KEYWORDS: string[] = [
  'number_blocks'
]

function matchesAny(name: string, keywords: string[]): boolean {
  for (let i = 0; i < keywords.length; i++) {
    if (name === keywords[i]) {
      return true
    }
    if (name.startsWith(keywords[i] + '_')) {
      return true
    }
  }
  return false
}

/**
 * 根据工具 functionName 返回最合适的 sys.symbol 资源。
 * 所有传入值会先通过 normalizeToolFunctionName 小写化并统一分隔符。
 */
export function resolveToolSymbol(functionName: string): Resource {
  const raw = functionName as string | null | undefined
  if (raw === undefined || raw === null || raw.trim() === '') {
    return $r('sys.symbol.wrench_and_screwdriver')
  }
  const name = normalizeToolFunctionName(raw)
  if (isSearchWebFunctionName(name)) {
    return $r('sys.symbol.international_insurance')
  }
  if (isScrapeWebFunctionName(name)) {
    return $r('sys.symbol.globe_badge_message')
  }
  if (isImageGenerationFunctionName(name)) {
    return $r('sys.symbol.wand_and_stars')
  }
  if (matchesAny(name, MEMORY_KEYWORDS)) {
    return $r('sys.symbol.square_and_pencil')
  }
  if (matchesAny(name, CLIPBOARD_KEYWORDS)) {
    return $r('sys.symbol.doc_plaintext')
  }
  if (matchesAny(name, TIME_KEYWORDS)) {
    return $r('sys.symbol.clock')
  }
  if (matchesAny(name, TTS_KEYWORDS)) {
    return $r('sys.symbol.speaker_wave_2')
  }
  if (matchesAny(name, ASK_USER_KEYWORDS)) {
    return $r('sys.symbol.message')
  }
  if (matchesAny(name, SKILL_KEYWORDS)) {
    return $r('sys.symbol.wand_and_stars')
  }
  if (matchesAny(name, MATH_KEYWORDS)) {
    return $r('sys.symbol.plus')
  }
  if (matchesAny(name, PROFILE_KEYWORDS)) {
    return $r('sys.symbol.doc')
  }
  if (matchesAny(name, ENGLISH_KEYWORDS)) {
    return $r('sys.symbol.square_and_pencil')
  }
  if (matchesAny(name, HUARONGDAO_KEYWORDS)) {
    return $r('sys.symbol.grid')
  }
  if (matchesAny(name, PINYIN_KEYWORDS)) {
    return $r('sys.symbol.character_textbox')
  }
  if (matchesAny(name, MATCHING_PAIRS_KEYWORDS)) {
    return $r('sys.symbol.link')
  }
  if (matchesAny(name, MAP_KEYWORDS)) {
    return $r('sys.symbol.map')
  }
  if (matchesAny(name, ROOM_KEYWORDS)) {
    return $r('sys.symbol.house')
  }
  if (matchesAny(name, CITY_KEYWORDS)) {
    return $r('sys.symbol.satellite_map')
  }
  if (matchesAny(name, FARM_KEYWORDS)) {
    return $r('sys.symbol.leaf')
  }
  if (matchesAny(name, AIRPORT_KEYWORDS)) {
    return $r('sys.symbol.satellite_map')
  }
  if (matchesAny(name, CHARACTER_KEYWORDS)) {
    return $r('sys.symbol.person')
  }
  if (matchesAny(name, CHRISTMAS_KEYWORDS)) {
    return $r('sys.symbol.gift')
  }
  if (matchesAny(name, COZY_FARM_KEYWORDS)) {
    return $r('sys.symbol.leaf')
  }
  if (matchesAny(name, CONSTRUCTION_SITE_KEYWORDS)) {
    // 扳手 + 螺丝刀: 与 fallback 同一个已验证可渲染的符号, 工地主题正好贴切。
    return $r('sys.symbol.wrench_and_screwdriver')
  }
  if (matchesAny(name, NUMBER_BLOCKS_KEYWORDS)) {
    return $r('sys.symbol.dot_grid_2x2')
  }
  return $r('sys.symbol.wrench_and_screwdriver')
}
