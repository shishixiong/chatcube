/**
 * CharacterEnglishValidation - character_english 参数预校验纯逻辑层（2026-12-10）
 *
 * 在 ToolExecutionService.handleCharacterEnglish 进入 pending 态之前调用。
 * 失败时 handler 返回 error ToolResult (should_retry: true)，AI 据此自行修正。
 *
 * 设计参考 utils/AirportEnglishValidation.ets（预校验 + should_retry 范式）。
 *
 * 校验规则（对照 config/BuiltinTools.ets 的 character_english schema）：
 *  - skill_key 必须恰为 english_vocab
 *  - mode 必填，枚举 body / action / expression
 *  - words 可选，最多 8 个，必须命中词表且属于本次的 mode（表可增长）
 */

export interface CharacterEnglishValidationResult {
  ok: boolean
  error: string
  mode: string
  words: string[]
}

/** 身体部位（16）：与 rawfile/character3d/assets/character-data.js 的 body 一一对应。 */
export const CHARACTER_BODY_WORD_IDS: string[] = [
  'head',
  'hair',
  'eye',
  'eyebrow',
  'ear',
  'nose',
  'mouth',
  'cheek',
  'arm',
  'hand',
  'leg',
  'foot',
  'shirt',
  'shorts',
  'hat',
  'glasses'
]

/** 动作（7）。 */
export const CHARACTER_ACTION_WORD_IDS: string[] = [
  'stand',
  'walk',
  'run',
  'jump',
  'sit',
  'lie',
  'wave'
]

/** 表情（8）。 */
export const CHARACTER_EXPRESSION_WORD_IDS: string[] = [
  'laugh',
  'smile',
  'cry',
  'angry',
  'surprised',
  'sleepy',
  'wink',
  'love'
]

/** 全部单词 id（身体 16 + 动作 7 + 表情 8 = 31）。 */
export const CHARACTER_WORD_IDS: string[] =
  CHARACTER_BODY_WORD_IDS.concat(CHARACTER_ACTION_WORD_IDS).concat(CHARACTER_EXPRESSION_WORD_IDS)

const MODE_IDS: string[] = ['body', 'action', 'expression']
const MODE_HINT: string = 'body / action / expression'
const MAX_WORDS: number = 8

/** mode → 该类别的合法单词 id。 */
export function characterWordsOfMode(mode: string): string[] {
  if (mode === 'action') {
    return CHARACTER_ACTION_WORD_IDS
  }
  if (mode === 'expression') {
    return CHARACTER_EXPRESSION_WORD_IDS
  }
  return CHARACTER_BODY_WORD_IDS
}

/** mode 归一化：未知值一律回到 body。 */
export function resolveCharacterEnglishMode(mode: string): string {
  const value: string = mode ? mode.trim() : ''
  return MODE_IDS.indexOf(value) >= 0 ? value : 'body'
}

function fail(msg: string): CharacterEnglishValidationResult {
  const r: CharacterEnglishValidationResult = {
    ok: false,
    error: msg,
    mode: 'body',
    words: []
  }
  return r
}

export function validateCharacterEnglishArgs(args: string): CharacterEnglishValidationResult {
  let parsedAny: Object
  try {
    parsedAny = JSON.parse(args) as Object
  } catch (_e) {
    return fail('character_english 参数不是合法 JSON, 请检查后重新开课')
  }
  // JSON.parse('null'/'[]'/'123') 不抛错，必须挡住非对象文档，否则读字段时抛 TypeError 绕过 should_retry。
  if (parsedAny === null || typeof parsedAny !== 'object' || Array.isArray(parsedAny)) {
    return fail('character_english 参数必须是 JSON 对象, 例如 {"skill_key":"english_vocab","mode":"body"}')
  }
  const parsed = parsedAny as Record<string, Object>

  const skillRaw = parsed['skill_key']
  if (typeof skillRaw !== 'string') {
    return fail('character_english 的 skill_key 必须固定传 english_vocab（英语词汇）')
  }
  const skillKey = (skillRaw as string).trim()
  if (skillKey !== 'english_vocab') {
    return fail(`character_english 的 skill_key 必须固定传 english_vocab（英语词汇），收到「${skillKey}」`)
  }

  const modeRaw = parsed['mode']
  if (typeof modeRaw !== 'string') {
    return fail(`character_english 的 mode 必填，只能是 ${MODE_HINT}（body=身体部位，action=动作，expression=表情）`)
  }
  const mode = (modeRaw as string).trim()
  if (MODE_IDS.indexOf(mode) < 0) {
    return fail(`character_english 的 mode「${mode}」无效，只能是 ${MODE_HINT}`)
  }
  const allowed = characterWordsOfMode(mode)

  const words: string[] = []
  const wordsRaw = parsed['words']
  if (wordsRaw !== undefined && wordsRaw !== null) {
    if (!Array.isArray(wordsRaw)) {
      return fail('character_english 的 words 必须是字符串数组，例如 ["nose","eye","hand"]')
    }
    const list = wordsRaw as Object[]
    if (list.length > MAX_WORDS) {
      return fail(`character_english 一次最多重点讲 ${MAX_WORDS} 个单词，收到 ${list.length} 个`)
    }
    for (let i = 0; i < list.length; i++) {
      const item = list[i]
      if (typeof item !== 'string') {
        return fail('character_english 的 words 数组里只能放字符串 id')
      }
      const id = (item as string).trim().toLowerCase()
      if (id === '') {
        continue
      }
      if (allowed.indexOf(id) < 0) {
        return fail(`character_english 的 words 里「${id}」不属于 mode=${mode}，合法单词：${allowed.join(' ')}`)
      }
      if (words.indexOf(id) < 0) {
        words.push(id)
      }
    }
  }

  const result: CharacterEnglishValidationResult = {
    ok: true,
    error: '',
    mode: mode,
    words: words
  }
  return result
}
