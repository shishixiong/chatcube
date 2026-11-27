/**
 * ConstructionSiteEnglishValidation - construction_site_english 参数预校验纯逻辑层（2026-11-26）
 *
 * 在 ToolExecutionService.handleConstructionSiteEnglish 进入 pending 态之前调用。
 * 失败时 handler 返回 error ToolResult (should_retry: true)，AI 据此自行修正。
 *
 * 设计参考 utils/AirportEnglishValidation.ets（预校验 + should_retry 范式），
 * 没有 time_of_day / weather（工地 v1 不做昼夜/天气）。
 *
 * 校验规则（对照 config/BuiltinTools.ets 的 construction_site_english schema）：
 *  - skill_key 必须恰为 english_vocab
 *  - focus 可选，枚举 overview / crane_zone / dig_zone / truck_zone / cabin_zone，
 *    兼容别名 all（归一化为 overview）
 *  - words 可选，最多 8 个，且必须命中工地词表
 */

export interface ConstructionSiteEnglishValidationResult {
  ok: boolean
  error: string
  focus: string
  words: string[]
}

/** 工地里可点击单词的 id，与 rawfile/construction3d/assets/construction-data.js 一一对应
 *  （机械 17 + 工地 11 + 人物 5 + 工具材料 13 + 地面 4 = 50）。 */
export const CONSTRUCTION_SITE_WORD_IDS: string[] = [
  // machines（17）
  'excavator',
  'mini_excavator',
  'bulldozer',
  'wheel_loader',
  'backhoe_loader',
  'dump_truck',
  'dumper',
  'mixer_truck',
  'concrete_pump',
  'lorry',
  'telehandler',
  'road_roller',
  'trencher',
  'crane',
  'tower_crane',
  'cherry_picker',
  'scissor_lift',
  // site（11）
  'site_cabin',
  'scaffolding',
  'steel_frame',
  'floor',
  'trench',
  'tunnel',
  'portable_toilet',
  'hoarding',
  'fence',
  'wheel_wash',
  'light_tower',
  // people（5）
  'banksman',
  'groundworker',
  'site_manager',
  'steel_erector',
  'surveyor',
  // tools（13）
  'traffic_cone',
  'traffic_light',
  'barrier',
  'sign',
  'arrow_sign',
  'toolbox',
  'generator',
  'cement_mixer',
  'pallet',
  'skip',
  'rebar',
  'steel_plate',
  'soil_pile',
  // ground（4）
  'mud',
  'concrete',
  'gravel',
  'road'
]

/** 镜头分区：overview 全工地 + 4 个分区。顺序即页面分区标签的顺序。 */
export const CONSTRUCTION_SITE_FOCUS_VALUES: string[] = [
  'overview', 'crane_zone', 'dig_zone', 'truck_zone', 'cabin_zone'
]

const FOCUS_HINT: string = 'overview / crane_zone / dig_zone / truck_zone / cabin_zone'
const MAX_WORDS: number = 8

/** focus → 页面视图：all 与缺省都打开全工地，未知值不抛错而是退回全景。 */
export function resolveConstructionSiteEnglishView(focus: string): string {
  const value: string = focus ? focus.trim() : ''
  if (value === 'crane_zone' || value === 'dig_zone' || value === 'truck_zone' ||
    value === 'cabin_zone') {
    return value
  }
  return 'overview'
}

function fail(msg: string): ConstructionSiteEnglishValidationResult {
  const r: ConstructionSiteEnglishValidationResult = {
    ok: false,
    error: msg,
    focus: 'overview',
    words: []
  }
  return r
}

export function validateConstructionSiteEnglishArgs(args: string): ConstructionSiteEnglishValidationResult {
  let parsedAny: Object
  try {
    parsedAny = JSON.parse(args) as Object
  } catch (_e) {
    return fail('construction_site_english 参数不是合法 JSON, 请检查后重新开课')
  }
  // JSON.parse('null'/'[]'/'123') 不抛错，必须挡住非对象文档，否则读字段时抛 TypeError 绕过 should_retry。
  if (parsedAny === null || typeof parsedAny !== 'object' || Array.isArray(parsedAny)) {
    return fail('construction_site_english 参数必须是 JSON 对象, 例如 {"skill_key":"english_vocab"}')
  }
  const parsed = parsedAny as Record<string, Object>

  const skillRaw = parsed['skill_key']
  if (typeof skillRaw !== 'string') {
    return fail('construction_site_english 的 skill_key 必须固定传 english_vocab（英语词汇）')
  }
  const skillKey = (skillRaw as string).trim()
  if (skillKey !== 'english_vocab') {
    return fail(`construction_site_english 的 skill_key 必须固定传 english_vocab（英语词汇），收到「${skillKey}」`)
  }

  let focus = 'overview'
  const focusRaw = parsed['focus']
  if (focusRaw !== undefined && focusRaw !== null) {
    if (typeof focusRaw !== 'string') {
      return fail(`construction_site_english 的 focus 必须是字符串：${FOCUS_HINT}`)
    }
    focus = (focusRaw as string).trim()
    if (focus === 'all' || focus === '') {
      focus = 'overview'
    }
    if (CONSTRUCTION_SITE_FOCUS_VALUES.indexOf(focus) < 0) {
      return fail(`construction_site_english 的 focus「${focus}」无效，只能是 ${FOCUS_HINT}`)
    }
  }

  const words: string[] = []
  const wordsRaw = parsed['words']
  if (wordsRaw !== undefined && wordsRaw !== null) {
    if (!Array.isArray(wordsRaw)) {
      return fail('construction_site_english 的 words 必须是字符串数组，例如 ["excavator","crane","traffic_cone"]')
    }
    const list = wordsRaw as Object[]
    if (list.length > MAX_WORDS) {
      return fail(`construction_site_english 一次最多重点讲 ${MAX_WORDS} 个单词，收到 ${list.length} 个`)
    }
    for (let i = 0; i < list.length; i++) {
      const item = list[i]
      if (typeof item !== 'string') {
        return fail('construction_site_english 的 words 数组里只能放字符串 id')
      }
      const id = (item as string).trim()
      if (id === '') {
        continue
      }
      if (CONSTRUCTION_SITE_WORD_IDS.indexOf(id) < 0) {
        return fail(`construction_site_english 的 words 里「${id}」不是工地里的单词 id，合法 id：${CONSTRUCTION_SITE_WORD_IDS.join(' ')}`)
      }
      if (words.indexOf(id) < 0) {
        words.push(id)
      }
    }
  }

  const result: ConstructionSiteEnglishValidationResult = {
    ok: true,
    error: '',
    focus: focus,
    words: words
  }
  return result
}
