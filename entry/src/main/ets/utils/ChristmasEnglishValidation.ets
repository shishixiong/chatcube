/**
 * ChristmasEnglishValidation - christmas_english 参数预校验纯逻辑层（2026-11-21）
 *
 * 在 ToolExecutionService.handleChristmasEnglish 进入 pending 态之前调用。
 * 失败时 handler 返回 error ToolResult (should_retry: true)，AI 据此自行修正。
 *
 * 设计参考 utils/AirportEnglishValidation.ets（预校验 + should_retry 范式），
 * 场景为 polyfork Christmas Village kit 的 33 个可点词（地形不占词）。
 *
 * 校验规则（对照 config/BuiltinTools.ets 的 christmas_english schema）：
 *  - skill_key 必须恰为 english_vocab
 *  - focus 可选，枚举 overview / plaza_zone / tree_lot_zone / snow_play_zone / lights_zone，
 *    兼容别名 all（归一化为 overview）
 *  - words 可选，最多 8 个，且必须命中圣诞村词表
 */

export interface ChristmasEnglishValidationResult {
  ok: boolean
  error: string
  focus: string
  words: string[]
}

/** 圣诞村里可点击单词的 id，与 rawfile/christmas3d/assets/christmas-data.js 一一对应
 *  （地点 7 + 人物 7 + 动物 2 + 礼物 5 + 雪地玩乐 3 + 圣诞树 4 + 装饰 5 = 33）。 */
export const CHRISTMAS_WORD_IDS: string[] = [
  // places（7）
  'gingerbread_house',
  'candy_cane_arch',
  'hot_cocoa_stand',
  'north_pole_sign',
  'treat_table',
  'wrapping_table',
  'snow_fort',
  // people（7）
  'santa',
  'mrs_claus',
  'elf_toymaker',
  'elf_with_presents',
  'caroler',
  'kid',
  'parent',
  // animals（2）
  'reindeer',
  'light_reindeer',
  // gifts（5）
  'present',
  'present_pile',
  'sack_of_toys',
  'sleigh',
  'toboggan',
  // snow_play（3）
  'sled',
  'snowman',
  'snow_shovel',
  // trees（4）
  'christmas_tree',
  'potted_tree',
  'tree_rack',
  'tree_bundle',
  // decorations（5）
  'lamp_post',
  'string_lights',
  'mailbox',
  'ornament_ball',
  'candy_cane_markers'
]

const FOCUS_MODES: string[] = ['overview', 'plaza_zone', 'tree_lot_zone', 'snow_play_zone', 'lights_zone']
const FOCUS_HINT: string = 'overview / plaza_zone / tree_lot_zone / snow_play_zone / lights_zone'
const MAX_WORDS: number = 8

/** focus → 页面视图：all 与缺省都打开全村庄。 */
export function resolveChristmasEnglishView(focus: string): string {
  const value: string = focus ? focus.trim() : ''
  if (value === 'plaza_zone' || value === 'tree_lot_zone' || value === 'snow_play_zone' ||
    value === 'lights_zone') {
    return value
  }
  return 'overview'
}

function fail(msg: string): ChristmasEnglishValidationResult {
  const r: ChristmasEnglishValidationResult = {
    ok: false,
    error: msg,
    focus: 'overview',
    words: []
  }
  return r
}

export function validateChristmasEnglishArgs(args: string): ChristmasEnglishValidationResult {
  let parsedAny: Object
  try {
    parsedAny = JSON.parse(args) as Object
  } catch (_e) {
    return fail('christmas_english 参数不是合法 JSON, 请检查后重新开课')
  }
  // JSON.parse('null'/'[]'/'123') 不抛错，必须挡住非对象文档，否则读字段时抛 TypeError 绕过 should_retry。
  if (parsedAny === null || typeof parsedAny !== 'object' || Array.isArray(parsedAny)) {
    return fail('christmas_english 参数必须是 JSON 对象, 例如 {"skill_key":"english_vocab"}')
  }
  const parsed = parsedAny as Record<string, Object>

  const skillRaw = parsed['skill_key']
  if (typeof skillRaw !== 'string') {
    return fail('christmas_english 的 skill_key 必须固定传 english_vocab（英语词汇）')
  }
  const skillKey = (skillRaw as string).trim()
  if (skillKey !== 'english_vocab') {
    return fail(`christmas_english 的 skill_key 必须固定传 english_vocab（英语词汇），收到「${skillKey}」`)
  }

  let focus = 'overview'
  const focusRaw = parsed['focus']
  if (focusRaw !== undefined && focusRaw !== null) {
    if (typeof focusRaw !== 'string') {
      return fail(`christmas_english 的 focus 必须是字符串：${FOCUS_HINT}`)
    }
    focus = (focusRaw as string).trim()
    if (focus === 'all' || focus === '') {
      focus = 'overview'
    }
    if (FOCUS_MODES.indexOf(focus) < 0) {
      return fail(`christmas_english 的 focus「${focus}」无效，只能是 ${FOCUS_HINT}`)
    }
  }

  const words: string[] = []
  const wordsRaw = parsed['words']
  if (wordsRaw !== undefined && wordsRaw !== null) {
    if (!Array.isArray(wordsRaw)) {
      return fail('christmas_english 的 words 必须是字符串数组，例如 ["santa","reindeer","present"]')
    }
    const list = wordsRaw as Object[]
    if (list.length > MAX_WORDS) {
      return fail(`christmas_english 一次最多重点讲 ${MAX_WORDS} 个单词，收到 ${list.length} 个`)
    }
    for (let i = 0; i < list.length; i++) {
      const item = list[i]
      if (typeof item !== 'string') {
        return fail('christmas_english 的 words 数组里只能放字符串 id')
      }
      const id = (item as string).trim()
      if (id === '') {
        continue
      }
      if (CHRISTMAS_WORD_IDS.indexOf(id) < 0) {
        return fail(`christmas_english 的 words 里「${id}」不是圣诞村里的单词 id，合法 id：${CHRISTMAS_WORD_IDS.join(' ')}`)
      }
      if (words.indexOf(id) < 0) {
        words.push(id)
      }
    }
  }

  const result: ChristmasEnglishValidationResult = {
    ok: true,
    error: '',
    focus: focus,
    words: words
  }
  return result
}
