/**
 * CozyFarmEnglishValidation - cozy_farm_english 参数预校验纯逻辑层（2026-11-20）
 *
 * 在 ToolExecutionService.handleCozyFarmEnglish 进入 pending 态之前调用。
 * 失败时 handler 返回 error ToolResult (should_retry: true)，AI 据此自行修正。
 *
 * 设计参考 utils/AirportEnglishValidation.ets（预校验 + should_retry 范式），
 * 且没有 time_of_day / weather（暖阳农场 v1 不做昼夜/天气）。
 *
 * 校验规则（对照 config/BuiltinTools.ets 的 cozy_farm_english schema）：
 *  - skill_key 必须恰为 english_vocab
 *  - focus 可选，枚举 overview / farmhouse_zone / barn_zone / field_zone / garden_zone，
 *    兼容别名 all（归一化为 overview）
 *  - words 可选，最多 8 个，且必须命中暖阳农场 55 词表
 */

export interface CozyFarmEnglishValidationResult {
  ok: boolean
  error: string
  focus: string
  words: string[]
}

/** 暖阳农场可点击单词的 id，与 rawfile/cozyfarm3d/assets/cozy-data.js 一一对应
 *  （60 个部件去掉 5 种地面砖 = 55 词）。 */
export const COZY_FARM_WORD_IDS: string[] = [
  // places（16）
  'farmhouse',
  'barn',
  'chicken_coop',
  'stable',
  'tool_shed',
  'greenhouse',
  'silo',
  'windpump',
  'well',
  'farm_stand',
  'fence',
  'gate',
  'signpost',
  'beehive',
  'clothes_line',
  'lantern',
  // animals（7）
  'cow',
  'pig',
  'sheep',
  'goat',
  'chicken',
  'duck',
  'dog',
  // crops（8）
  'wheat',
  'corn',
  'turnip',
  'strawberry',
  'tomato',
  'pumpkin',
  'hay',
  'seedling',
  // machines（12）
  'tractor',
  'trailer',
  'wheelbarrow',
  'watering_can',
  'hoe',
  'milk_churn',
  'crate',
  'feed_sack',
  'water_trough',
  'hand_pump',
  'potting_bench',
  'basket',
  // nature（11）
  'apple_tree',
  'plum_tree',
  'berry_bush',
  'sunflower',
  'flower',
  'mushroom',
  'rock',
  'stump',
  'firewood',
  'compost',
  'scarecrow',
  // people（1）
  'farmer'
]

export const COZY_FARM_FOCUS_IDS: string[] = [
  'overview',
  'farmhouse_zone',
  'barn_zone',
  'field_zone',
  'garden_zone'
]

const FOCUS_HINT: string = 'overview / farmhouse_zone / barn_zone / field_zone / garden_zone'
const MAX_WORDS: number = 8

/** focus → 页面视图：all 与缺省都打开全农场。 */
export function resolveCozyFarmEnglishView(focus: string): string {
  const value: string = focus ? focus.trim() : ''
  if (COZY_FARM_FOCUS_IDS.indexOf(value) >= 0) {
    return value
  }
  return 'overview'
}

function fail(msg: string): CozyFarmEnglishValidationResult {
  const r: CozyFarmEnglishValidationResult = {
    ok: false,
    error: msg,
    focus: 'overview',
    words: []
  }
  return r
}

export function validateCozyFarmEnglishArgs(args: string): CozyFarmEnglishValidationResult {
  let parsedAny: Object
  try {
    parsedAny = JSON.parse(args) as Object
  } catch (_e) {
    return fail('cozy_farm_english 参数不是合法 JSON, 请检查后重新开课')
  }
  // JSON.parse('null'/'[]'/'123') 不抛错，必须挡住非对象文档，否则读字段时抛 TypeError 绕过 should_retry。
  if (parsedAny === null || typeof parsedAny !== 'object' || Array.isArray(parsedAny)) {
    return fail('cozy_farm_english 参数必须是 JSON 对象, 例如 {"skill_key":"english_vocab"}')
  }
  const parsed = parsedAny as Record<string, Object>

  const skillRaw = parsed['skill_key']
  if (typeof skillRaw !== 'string') {
    return fail('cozy_farm_english 的 skill_key 必须固定传 english_vocab（英语词汇）')
  }
  const skillKey = (skillRaw as string).trim()
  if (skillKey !== 'english_vocab') {
    return fail(`cozy_farm_english 的 skill_key 必须固定传 english_vocab（英语词汇），收到「${skillKey}」`)
  }

  let focus = 'overview'
  const focusRaw = parsed['focus']
  if (focusRaw !== undefined && focusRaw !== null) {
    if (typeof focusRaw !== 'string') {
      return fail(`cozy_farm_english 的 focus 必须是字符串：${FOCUS_HINT}`)
    }
    focus = (focusRaw as string).trim()
    if (focus === 'all' || focus === '') {
      focus = 'overview'
    }
    if (COZY_FARM_FOCUS_IDS.indexOf(focus) < 0) {
      return fail(`cozy_farm_english 的 focus「${focus}」无效，只能是 ${FOCUS_HINT}`)
    }
  }

  const words: string[] = []
  const wordsRaw = parsed['words']
  if (wordsRaw !== undefined && wordsRaw !== null) {
    if (!Array.isArray(wordsRaw)) {
      return fail('cozy_farm_english 的 words 必须是字符串数组，例如 ["beehive","scarecrow","barn"]')
    }
    const list = wordsRaw as Object[]
    if (list.length > MAX_WORDS) {
      return fail(`cozy_farm_english 一次最多重点讲 ${MAX_WORDS} 个单词，收到 ${list.length} 个`)
    }
    for (let i = 0; i < list.length; i++) {
      const item = list[i]
      if (typeof item !== 'string') {
        return fail('cozy_farm_english 的 words 数组里只能放字符串 id')
      }
      const id = (item as string).trim()
      if (id === '') {
        continue
      }
      if (COZY_FARM_WORD_IDS.indexOf(id) < 0) {
        return fail(`cozy_farm_english 的 words 里「${id}」不是暖阳农场里的单词 id，合法 id：${COZY_FARM_WORD_IDS.join(' ')}`)
      }
      if (words.indexOf(id) < 0) {
        words.push(id)
      }
    }
  }

  const result: CozyFarmEnglishValidationResult = {
    ok: true,
    error: '',
    focus: focus,
    words: words
  }
  return result
}
