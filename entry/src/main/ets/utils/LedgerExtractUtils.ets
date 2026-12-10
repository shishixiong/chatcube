/**
 * LedgerExtractUtils - 台账写入侧的目标项提取与归一化 (纯函数)
 *
 * 设计: docs/superpowers/specs/2026-09-30-vocab-repetition-control-design.md §3/§6.2 (v1.1 已核对校验器字段名)
 * - normalizeItemKey 是全项目唯一的 key 归一化实现, 写入侧与门禁侧共用
 * - extractLedgerItemsFromTool: 从工具 arguments 提取目标学习项 (v1.1 校正的字段名见各分支注释)
 * - extractLedgerAnswerItems: 作答对账——quiz 型看顶层 correct; completed 型 (handwriting/matching_pairs)
 *   completed=false 跳过; 讲解型 (hanzi_card/pinyin_card/picture_talk) 恒返回 []
 * - mode 命名: compositeMode = toolId (无内部 mode) 或 `${toolId}.${modeValue}`,
 *   保证跨工具不同题型不互相误伤冷却
 * - 地理 (2026-10-27): subject=geo / itemType=place / key=`geo:place:<省简称>`,
 *   三个地图工具共用同一行 (认名、认位置、拼图都是「这个省」的掌握度);
 *   大区 → 省份展开靠调用方注入 GeoLedgerResolver (本文件仍不碰地图数据, 保持纯函数)
 */
import {
  LEDGER_DIM_LISTEN,
  LEDGER_DIM_READ,
  LEDGER_DIM_RECOGNIZE,
  LEDGER_DIM_WRITE,
  LEDGER_ITEM_TYPE_PLACE,
  LEDGER_SKILL_GEO_PLACE,
  LEDGER_SUBJECT_GEO,
  LedgerAnswerItem,
  LedgerItemSeed,
  LedgerToolItem
} from '../models/LearningLedgerModels'
import { LessonPlan } from '../models/LessonPlanModels'

/**
 * 地理台账的省份解析器。地图数据由调用方注入 (ToolExecutionService 用缓存数据构造,
 * 单测注入假表), 提取函数本身不加载 rawfile, 因此仍是纯函数、可 hypium 直测。
 */
export interface GeoLedgerResolver {
  /** 名称/简称/id → 规范简称; 解析不到返回 '' */
  resolveProvince: (ref: string) => string
  /** 大区名 (华北/东北/…) → 该区全部省份简称 */
  provincesInRegion: (region: string) => string[]
}

/** 声调映射: 带调字母 → 基字母+调号 (spec §3.1, ü→v) */
const TONE_MAP: Record<string, string> = {
  'ā': 'a1', 'á': 'a2', 'ǎ': 'a3', 'à': 'a4',
  'ē': 'e1', 'é': 'e2', 'ě': 'e3', 'è': 'e4',
  'ī': 'i1', 'í': 'i2', 'ǐ': 'i3', 'ì': 'i4',
  'ō': 'o1', 'ó': 'o2', 'ǒ': 'o3', 'ò': 'o4',
  'ū': 'u1', 'ú': 'u2', 'ǔ': 'u3', 'ù': 'u4',
  'ǖ': 'v1', 'ǘ': 'v2', 'ǚ': 'v3', 'ǜ': 'v4',
  'ü': 'v'
}

export function normalizePinyinSyllable(syllable: string): string {
  const lowered = syllable.trim().toLowerCase()
  let out = ''
  let toneDigit = ''
  for (let i = 0; i < lowered.length; i++) {
    const ch = lowered.charAt(i)
    const mapped = TONE_MAP[ch]
    if (mapped !== undefined) {
      // 带调字母: 取基字母原位保留, 调号拆出统一追加到音节末尾 (spec §3.1: shān→shan1)
      out += mapped.charAt(0)
      if (mapped.length > 1) {
        toneDigit = mapped.charAt(1)
      }
    } else {
      out += ch
    }
  }
  out = out.replace(/\s+/g, '')
  return toneDigit === '' ? out : out + toneDigit
}

function stripEnPunctuation(value: string): string {
  return value.toLowerCase().replace(/[^a-z0-9\s']/g, ' ').replace(/\s+/g, ' ').trim()
}

/** 全部字符都是 CJK 基本区汉字 (至少 1 个字符) */
export function isCJKText(value: string): boolean {
  const trimmed = value.trim()
  if (trimmed.length === 0) {
    return false
  }
  let allCjk = true
  for (let i = 0; i < trimmed.length; i++) {
    const code = trimmed.charCodeAt(i)
    if (!(code >= 0x4E00 && code <= 0x9FFF)) {
      allCjk = false
    }
  }
  return allCjk
}

/**
 * 唯一的 item_key 归一化实现 (spec §3.1)。
 * en:vocab 小写去标点; en:sentence 分词竖线连接; zh:char/phrase 原样;
 * zh:pinyin 声调数字化; zh:sentence 去标点空白。
 */
export function normalizeItemKey(subject: string, itemType: string, display: string): string {
  const raw = display.trim()
  if (subject === LEDGER_SUBJECT_GEO) {
    // 省级行政区: 一行一个省, 名称/位置/拼图三种玩法共用 (itemType 固定 place)
    return `geo:place:${raw}`
  }
  if (subject === 'en') {
    if (itemType === 'sentence') {
      const words = raw.toLowerCase().split(/[^a-z0-9']+/)
      const kept: string[] = []
      for (let i = 0; i < words.length; i++) {
        if (words[i] !== '') {
          kept.push(words[i])
        }
      }
      return `en:sentence:${kept.join('|')}`
    }
    return `en:vocab:${stripEnPunctuation(raw)}`
  }
  if (itemType === 'pinyin') {
    return `zh:pinyin:${normalizePinyinSyllable(raw)}`
  }
  if (itemType === 'sentence') {
    return `zh:sentence:${raw.replace(/[\s，。！？、,.!?;；:：「」『』()（）]/g, '')}`
  }
  if (itemType === 'phrase') {
    return `zh:phrase:${raw}`
  }
  return `zh:char:${raw}`
}

function toolItem(subject: string, itemType: string, display: string, mode: string,
  skillKey: string): LedgerToolItem {
  const item: LedgerToolItem = {
    subject: subject,
    itemType: itemType,
    display: display,
    mode: mode,
    skillKey: skillKey
  }
  return item
}

function emptyItems(): LedgerToolItem[] {
  const items: LedgerToolItem[] = []
  return items
}

function compositeMode(toolId: string, mode: string): string {
  return mode === '' ? toolId : `${toolId}.${mode}`
}

function argString(parsed: Record<string, Object>, key: string): string {
  const v = parsed[key]
  return typeof v === 'string' ? (v as string).trim() : ''
}

/** 分类混排项 (matching_pairs 左列 / handwriting character): CJK 单字→zh:char, CJK 多字→zh:phrase, 其余→en:vocab */
function classifyMixedItem(text: string, mode: string): LedgerToolItem {
  if (isCJKText(text)) {
    if (text.length === 1) {
      return toolItem('zh', 'char', text, mode, 'chinese_vocab')
    }
    return toolItem('zh', 'phrase', text, mode, 'chinese_vocab')
  }
  return toolItem('en', 'vocab', text, mode, 'english_vocab')
}

function singleOf(item: LedgerToolItem): LedgerToolItem[] {
  const items: LedgerToolItem[] = [item]
  return items
}

/**
 * 工具+mode → 四维掌握度维度 (2026-11-03, 语文 2026-11-28)。
 * mode 用的是台账里存的 composite 形式 (compositeMode(toolId, mode)), 与
 * extractLedgerItemsFromTool 写入的 mode 完全一致。
 *
 * 四维语义在两个学科上都成立，只是动作不同：
 *   认 — 英语看图认词 / 语文见字认形、看拼音选字
 *   听 — 英语听音选词 / 语文听音选字
 *   读 — 英语跟读 / 语文朗读注音字词
 *   写 — 英语默写拼写 / 语文写字、笔顺、看字写拼音
 *
 * 返回 '' = 不推进维度 (讲解型工具无法判断对错；地理与未映射题型也走这里)。
 */
export function skillDimensionFor(toolId: string, mode: string, subject: string): string {
  if (subject === 'zh') {
    return chineseSkillDimension(toolId, mode)
  }
  if (subject !== 'en') {
    return ''
  }
  if (toolId === 'english_quiz') {
    if (mode === 'english_quiz.spell_word') {
      return LEDGER_DIM_WRITE
    }
    if (mode === 'english_quiz.read_aloud') {
      return LEDGER_DIM_READ
    }
    if (mode === 'english_quiz.listen_choice' || mode === 'english_quiz.phonics_blend' ||
      mode === 'english_quiz.phonics_choice') {
      return LEDGER_DIM_LISTEN
    }
    if (mode === 'english_quiz.picture_word' || mode === 'english_quiz.sentence_fill') {
      return LEDGER_DIM_RECOGNIZE
    }
    // legacy: word / sentence 都是键盘敲整词 → 写
    if (mode === 'english_quiz.word' || mode === 'english_quiz.sentence') {
      return LEDGER_DIM_WRITE
    }
    return ''
  }
  if (toolId === 'picture_vocab') {
    // picture_vocab.en / picture_vocab(无 mode) → 认; picture_vocab.zh 是语文, subject 已拦截
    return LEDGER_DIM_RECOGNIZE
  }
  if (toolId === 'listening_quiz') {
    return LEDGER_DIM_LISTEN
  }
  if (toolId === 'matching_pairs') {
    return LEDGER_DIM_RECOGNIZE
  }
  if (toolId === 'handwriting_practice') {
    return LEDGER_DIM_WRITE
  }
  return ''
}

/** 3D 探索工具的词 id 是下划线形式 (coffee_table), 展示前转成 "coffee table" */
function humanizeExplorationWord(raw: string): string {
  return raw.trim().replace(/_/g, ' ').replace(/\s+/g, ' ').trim()
}

/**
 * 语文四维分派 (2026-11-28)。此前 subject !== 'en' 一律返回 ''，
 * 语文的作答全进了台账却不累计任何维度，家长端「认/听/读/写」恒为 0。
 *
 * hanzi_card / pinyin_card / picture_talk 是讲解型，extractLedgerAnswerItems
 * 恒返回 []，压根走不到这里；即便走到也返回 ''（看了不等于会了）。
 */
function chineseSkillDimension(toolId: string, mode: string): string {
  if (toolId === 'pinyin_quiz') {
    // 看汉字选带调拼音 —— 考的是读音，但孩子要先把字形认出来才可能读对
    return LEDGER_DIM_RECOGNIZE
  }
  if (toolId === 'handwriting_practice') {
    // 跟写 / 描红，书写维度
    return LEDGER_DIM_WRITE
  }
  if (toolId === 'picture_vocab') {
    // mode=zh 看图选中文词，是「认」
    return LEDGER_DIM_RECOGNIZE
  }
  if (toolId === 'chinese_quiz') {
    if (mode === 'chinese_quiz.sentence_order') {
      // 连词成句读的是句子，归「读」
      return LEDGER_DIM_READ
    }
    if (mode === 'chinese_quiz.word_build') {
      // 组词造句：先在词里认出这个字，再判断能不能成词
      return LEDGER_DIM_RECOGNIZE
    }
    // lookalike 形近字辨析、antonym 近反义词，都是辨识题
    return LEDGER_DIM_RECOGNIZE
  }
  return ''
}

function asRecord(value: Object | undefined): Record<string, Object> | null {
  if (value === undefined || value === null || typeof value !== 'object') {
    return null
  }
  if (Array.isArray(value)) {
    return null
  }
  return value as Record<string, Object>
}

/**
 * room_english 教学曝光词: lesson.steps[].word (人可读的英文词) 优先,
 * words[] 里没有步骤词的 id 回退成下划线转空格。按归一化 key 去重。
 */
function roomEnglishItems(parsed: Record<string, Object>): LedgerToolItem[] {
  const items: LedgerToolItem[] = []
  const seen: string[] = []
  const displayById: Map<string, string> = new Map()
  const modeTag = compositeMode('room_english', '')
  const lesson = asRecord(parsed['lesson'])
  if (lesson !== null) {
    const stepsRaw = lesson['steps']
    if (Array.isArray(stepsRaw)) {
      const steps = stepsRaw as Object[]
      for (let i = 0; i < steps.length; i++) {
        const step = asRecord(steps[i])
        if (step === null) {
          continue
        }
        const id = argString(step, 'id')
        const word = argString(step, 'word')
        if (id === '') {
          continue
        }
        const display = word !== '' ? word : humanizeExplorationWord(id)
        displayById.set(id, display)
        pushExplorationItem(items, seen, display, modeTag)
      }
    }
  }
  const wordsRaw = parsed['words']
  if (Array.isArray(wordsRaw)) {
    const words = wordsRaw as Object[]
    for (let i = 0; i < words.length; i++) {
      const raw = words[i]
      if (typeof raw !== 'string') {
        continue
      }
      const id = (raw as string).trim()
      if (id === '') {
        continue
      }
      const planted = displayById.get(id)
      const display = planted !== undefined ? planted : humanizeExplorationWord(id)
      pushExplorationItem(items, seen, display, modeTag)
    }
  }
  return items
}

/** city_english 教学曝光词: words[] 里的 id 下划线转空格后逐项入账 */
function cityEnglishItems(parsed: Record<string, Object>): LedgerToolItem[] {
  const items: LedgerToolItem[] = []
  const seen: string[] = []
  const modeTag = compositeMode('city_english', '')
  const wordsRaw = parsed['words']
  if (!Array.isArray(wordsRaw)) {
    return items
  }
  const words = wordsRaw as Object[]
  for (let i = 0; i < words.length; i++) {
    const raw = words[i]
    if (typeof raw !== 'string') {
      continue
    }
    const id = (raw as string).trim()
    if (id === '') {
      continue
    }
    pushExplorationItem(items, seen, humanizeExplorationWord(id), modeTag)
  }
  return items
}

/** airport_english 教学曝光词: words[] 里的 id 下划线转空格后逐项入账 */
function airportEnglishItems(parsed: Record<string, Object>): LedgerToolItem[] {
  const items: LedgerToolItem[] = []
  const seen: string[] = []
  const modeTag = compositeMode('airport_english', '')
  const wordsRaw = parsed['words']
  if (!Array.isArray(wordsRaw)) {
    return items
  }
  const words = wordsRaw as Object[]
  for (let i = 0; i < words.length; i++) {
    const raw = words[i]
    if (typeof raw !== 'string') {
      continue
    }
    const id = (raw as string).trim()
    if (id === '') {
      continue
    }
    pushExplorationItem(items, seen, humanizeExplorationWord(id), modeTag)
  }
  return items
}

/** character_english 教学曝光词: words[] 里的单词 id 逐项入账 */
function characterEnglishItems(parsed: Record<string, Object>): LedgerToolItem[] {
  const items: LedgerToolItem[] = []
  const seen: string[] = []
  const modeTag = compositeMode('character_english', '')
  const wordsRaw = parsed['words']
  if (!Array.isArray(wordsRaw)) {
    return items
  }
  const words = wordsRaw as Object[]
  for (let i = 0; i < words.length; i++) {
    const raw = words[i]
    if (typeof raw !== 'string') {
      continue
    }
    const id = (raw as string).trim()
    if (id === '') {
      continue
    }
    pushExplorationItem(items, seen, humanizeExplorationWord(id), modeTag)
  }
  return items
}

/** christmas_english 教学曝光词: words[] 里的 id 下划线转空格后逐项入账 */
function christmasEnglishItems(parsed: Record<string, Object>): LedgerToolItem[] {
  const items: LedgerToolItem[] = []
  const seen: string[] = []
  const modeTag = compositeMode('christmas_english', '')
  const wordsRaw = parsed['words']
  if (!Array.isArray(wordsRaw)) {
    return items
  }
  const words = wordsRaw as Object[]
  for (let i = 0; i < words.length; i++) {
    const raw = words[i]
    if (typeof raw !== 'string') {
      continue
    }
    const id = (raw as string).trim()
    if (id === '') {
      continue
    }
    pushExplorationItem(items, seen, humanizeExplorationWord(id), modeTag)
  }
  return items
}

/** cozy_farm_english 教学曝光词: words[] 里的 id 下划线转空格后逐项入账 */
function cozyFarmEnglishItems(parsed: Record<string, Object>): LedgerToolItem[] {
  const items: LedgerToolItem[] = []
  const seen: string[] = []
  const modeTag = compositeMode('cozy_farm_english', '')
  const wordsRaw = parsed['words']
  if (!Array.isArray(wordsRaw)) {
    return items
  }
  const words = wordsRaw as Object[]
  for (let i = 0; i < words.length; i++) {
    const raw = words[i]
    if (typeof raw !== 'string') {
      continue
    }
    const id = (raw as string).trim()
    if (id === '') {
      continue
    }
    pushExplorationItem(items, seen, humanizeExplorationWord(id), modeTag)
  }
  return items
}

/** farm_english 教学曝光词: words[] 里的 id 下划线转空格后逐项入账 */
function farmEnglishItems(parsed: Record<string, Object>): LedgerToolItem[] {
  const items: LedgerToolItem[] = []
  const seen: string[] = []
  const modeTag = compositeMode('farm_english', '')
  const wordsRaw = parsed['words']
  if (!Array.isArray(wordsRaw)) {
    return items
  }
  const words = wordsRaw as Object[]
  for (let i = 0; i < words.length; i++) {
    const raw = words[i]
    if (typeof raw !== 'string') {
      continue
    }
    const id = (raw as string).trim()
    if (id === '') {
      continue
    }
    pushExplorationItem(items, seen, humanizeExplorationWord(id), modeTag)
  }
  return items
}

/** construction_site_english 教学曝光词: words[] 里的 id 下划线转空格后逐项入账 */
function constructionSiteEnglishItems(parsed: Record<string, Object>): LedgerToolItem[] {
  const items: LedgerToolItem[] = []
  const seen: string[] = []
  const modeTag = compositeMode('construction_site_english', '')
  const wordsRaw = parsed['words']
  if (!Array.isArray(wordsRaw)) {
    return items
  }
  const words = wordsRaw as Object[]
  for (let i = 0; i < words.length; i++) {
    const raw = words[i]
    if (typeof raw !== 'string') {
      continue
    }
    const id = (raw as string).trim()
    if (id === '') {
      continue
    }
    pushExplorationItem(items, seen, humanizeExplorationWord(id), modeTag)
  }
  return items
}

function pushExplorationItem(items: LedgerToolItem[], seen: string[], display: string, mode: string): void {
  if (display === '') {
    return
  }
  const key = normalizeItemKey('en', 'vocab', display)
  if (key === '' || seen.indexOf(key) >= 0) {
    return
  }
  seen.push(key)
  items.push(toolItem('en', 'vocab', display, mode, 'english_vocab'))
}

/**
 * 从工具 arguments 提取目标学习项。字段名严格对照 v1.1 校正:
 * - english_quiz: correct_answer (六 mode 统一; read_aloud 空时回退 target_text);
 *   mode 空/legacy 时回退 question_type; read_aloud → en:sentence
 * - picture_vocab: correct_answer; mode=en→en:vocab, mode=zh→zh:char|zh:phrase
 * - listening_quiz: word (被朗读项; 单个拉丁字母 skill=english_alphabet)
 * - pinyin_quiz: correct_answer (带调拼音) 为 display, item=zh:pinyin (被考字本身不单独建行)
 * - hanzi_card: character → zh:char (讲解计曝光); pinyin_card: syllable;
 *   picture_talk: scene → zh:sentence
 * - chinese_quiz: word_build→[character zh:char + answer zh:phrase]; sentence_order→answer zh:sentence;
 *   lookalike→answer zh:char; antonym→character zh:char
 * - matching_pairs: pairs[].left 逐项分类; handwriting_practice: character+type (number 跳过)
 * - room_english / city_english (2026-11-03): 教学曝光词; lesson.steps[].word 优先,
 *   其余 id 下划线转空格 (coffee_table → coffee table)
 */
export function extractLedgerItemsFromTool(toolId: string, argsJson: string,
  geo: GeoLedgerResolver | null = null): LedgerToolItem[] {
  let parsed: Record<string, Object>
  try {
    parsed = JSON.parse(argsJson) as Record<string, Object>
  } catch (_e) {
    return emptyItems()
  }
  if (toolId === 'english_quiz') {
    const mode = argString(parsed, 'mode')
    const legacyType = argString(parsed, 'question_type')
    const effectiveMode = mode !== '' ? mode : legacyType
    let target = argString(parsed, 'correct_answer')
    if (target === '' && effectiveMode === 'read_aloud') {
      target = argString(parsed, 'target_text')
    }
    if (target === '') {
      return emptyItems()
    }
    const isSentence = effectiveMode === 'read_aloud'
    return singleOf(toolItem('en', isSentence ? 'sentence' : 'vocab', target,
      compositeMode(toolId, effectiveMode), isSentence ? 'english_sentence' : 'english_vocab'))
  }
  if (toolId === 'picture_vocab') {
    const target = argString(parsed, 'correct_answer')
    if (target === '') {
      return emptyItems()
    }
    const mode = argString(parsed, 'mode')
    if (mode === 'zh') {
      return singleOf(toolItem('zh', target.length === 1 ? 'char' : 'phrase', target,
        compositeMode(toolId, mode), 'chinese_vocab'))
    }
    return singleOf(toolItem('en', 'vocab', target, compositeMode(toolId, mode), 'english_vocab'))
  }
  if (toolId === 'listening_quiz') {
    const word = argString(parsed, 'word')
    if (word === '') {
      return emptyItems()
    }
    const isSingleLetter = /^[a-z]$/i.test(word)
    return singleOf(toolItem('en', 'vocab', word, compositeMode(toolId, ''),
      isSingleLetter ? 'english_alphabet' : 'english_vocab'))
  }
  if (toolId === 'pinyin_quiz') {
    const answer = argString(parsed, 'correct_answer')
    if (answer === '') {
      return emptyItems()
    }
    return singleOf(toolItem('zh', 'pinyin', answer, compositeMode(toolId, ''), 'pinyin'))
  }
  if (toolId === 'hanzi_card') {
    const character = argString(parsed, 'character')
    if (character === '') {
      return emptyItems()
    }
    return singleOf(toolItem('zh', 'char', character, compositeMode(toolId, ''), 'chinese_vocab'))
  }
  if (toolId === 'pinyin_card') {
    const syllable = argString(parsed, 'syllable')
    if (syllable === '') {
      return emptyItems()
    }
    return singleOf(toolItem('zh', 'pinyin', syllable, compositeMode(toolId, ''), 'pinyin'))
  }
  if (toolId === 'picture_talk') {
    const scene = argString(parsed, 'scene')
    if (scene === '') {
      return emptyItems()
    }
    return singleOf(toolItem('zh', 'sentence', scene, compositeMode(toolId, ''), 'chinese_reading'))
  }
  if (toolId === 'chinese_quiz') {
    const mode = argString(parsed, 'mode')
    const modeTag = compositeMode(toolId, mode)
    const items: LedgerToolItem[] = []
    if (mode === 'word_build') {
      const character = argString(parsed, 'character')
      const answer = argString(parsed, 'answer')
      if (character !== '') {
        items.push(toolItem('zh', 'char', character, modeTag, 'chinese_vocab'))
      }
      if (answer !== '') {
        items.push(toolItem('zh', 'phrase', answer, modeTag, 'chinese_vocab'))
      }
    } else if (mode === 'sentence_order') {
      const answer = argString(parsed, 'answer')
      if (answer !== '') {
        items.push(toolItem('zh', 'sentence', answer, modeTag, 'chinese_reading'))
      }
    } else if (mode === 'lookalike') {
      const answer = argString(parsed, 'answer')
      if (answer !== '') {
        items.push(toolItem('zh', 'char', answer, modeTag, 'chinese_vocab'))
      }
    } else {
      const character = argString(parsed, 'character')
      if (character !== '') {
        items.push(toolItem('zh', 'char', character, modeTag, 'chinese_vocab'))
      }
    }
    return items
  }
  if (toolId === 'matching_pairs') {
    const pairsRaw = parsed['pairs']
    if (!Array.isArray(pairsRaw)) {
      return emptyItems()
    }
    const arr = pairsRaw as Object[]
    const items: LedgerToolItem[] = []
    for (let i = 0; i < arr.length; i++) {
      const pair = arr[i] as Record<string, Object>
      const left = argString(pair, 'left')
      if (left !== '') {
        items.push(classifyMixedItem(left, compositeMode(toolId, '')))
      }
    }
    return items
  }
  if (toolId === 'handwriting_practice') {
    const character = argString(parsed, 'character')
    if (character === '' || argString(parsed, 'type') === 'number') {
      return emptyItems()
    }
    return singleOf(classifyMixedItem(character, compositeMode(toolId, '')))
  }
  if (toolId === 'map_quiz') {
    // 一题一个省: province 是名称/简称/id 三口径的 ref, 统一解析成简称。
    // compare 题型一次比两个省, 两个省都算「被考过」(对错按整题记, 见 extractLedgerAnswerItems)
    const mode = argString(parsed, 'mode')
    const modeTag = compositeMode(toolId, mode)
    const short = resolveGeoProvince(argString(parsed, 'province'), geo)
    if (short === '') {
      return emptyItems()
    }
    const items: LedgerToolItem[] = [geoItem(short, modeTag)]
    if (mode === 'compare') {
      const other = resolveGeoProvince(argString(parsed, 'province_b'), geo)
      if (other !== '' && other !== short && items.length < 2) {
        items.push(geoItem(other, modeTag))
      }
    }
    return items
  }
  if (toolId === 'map_card') {
    // 讲解型: 只有点名 focus_province 时记曝光; 泛泛浏览不入账 (没有可枚举的目标)
    const short = resolveGeoProvince(argString(parsed, 'focus_province'), geo)
    if (short === '') {
      return emptyItems()
    }
    return singleOf(geoItem(short, compositeMode(toolId, '')))
  }
  if (toolId === 'map_puzzle') {
    const names = puzzleProvinceNames(parsed, geo)
    const items: LedgerToolItem[] = []
    const modeTag = compositeMode(toolId, argString(parsed, 'mode'))
    for (let i = 0; i < names.length; i++) {
      items.push(geoItem(names[i], modeTag))
    }
    return items
  }
  if (toolId === 'room_english') {
    return roomEnglishItems(parsed)
  }
  if (toolId === 'city_english') {
    return cityEnglishItems(parsed)
  }
  if (toolId === 'farm_english') {
    return farmEnglishItems(parsed)
  }
  if (toolId === 'airport_english') {
    return airportEnglishItems(parsed)
  }
  if (toolId === 'character_english') {
    return characterEnglishItems(parsed)
  }
  if (toolId === 'christmas_english') {
    return christmasEnglishItems(parsed)
  }
  if (toolId === 'cozy_farm_english') {
    return cozyFarmEnglishItems(parsed)
  }
  if (toolId === 'construction_site_english') {
    return constructionSiteEnglishItems(parsed)
  }
  return emptyItems()
}

/** 省级行政区台账项: subject=geo, itemType=place, skillKey=geo_place */
function geoItem(shortName: string, mode: string): LedgerToolItem {
  return toolItem(LEDGER_SUBJECT_GEO, LEDGER_ITEM_TYPE_PLACE, shortName, mode, LEDGER_SKILL_GEO_PLACE)
}

function resolveGeoProvince(ref: string, geo: GeoLedgerResolver | null): string {
  if (geo === null || ref === '') {
    return ''
  }
  return geo.resolveProvince(ref)
}

/**
 * 拼图本局省份: custom → args.provinces 逐个解析; district → 大区展开成该区全部省份。
 * 解析器缺失 (地图数据未就绪) 时返回 [], 宁可不记账也不写脏 key。
 */
function puzzleProvinceNames(parsed: Record<string, Object>,
  geo: GeoLedgerResolver | null): string[] {
  const names: string[] = []
  if (geo === null) {
    return names
  }
  if (argString(parsed, 'mode') === 'custom') {
    const raw = parsed['provinces']
    if (!Array.isArray(raw)) {
      return names
    }
    const arr = raw as Object[]
    for (let i = 0; i < arr.length; i++) {
      const value = arr[i]
      if (typeof value !== 'string') {
        continue
      }
      const short = geo.resolveProvince(value as string)
      if (short !== '' && names.indexOf(short) < 0) {
        names.push(short)
      }
    }
    return names
  }
  const region = argString(parsed, 'region')
  if (region === '') {
    return names
  }
  const listed = geo.provincesInRegion(region)
  for (let i = 0; i < listed.length; i++) {
    if (names.indexOf(listed[i]) < 0) {
      names.push(listed[i])
    }
  }
  return names
}

/**
 * 作答对账。语义:
 * - english_quiz/picture_vocab/listening_quiz/pinyin_quiz/chinese_quiz: 全部 served 项 isCorrect = (payload.correct === true)
 * - handwriting_practice / matching_pairs: completed !== true → [] (放弃/中途关闭不推进掌握度);
 *   completed === true → 全部项 isCorrect=true
 * - hanzi_card/pinyin_card/picture_talk: 恒 [] (讲解型, 曝光已在 recordServed 记, 掌握度不因讲解推进)
 * - answerJson 非法 JSON → []
 */
export function extractLedgerAnswerItems(toolId: string, argsJson: string,
  answerJson: string, geo: GeoLedgerResolver | null = null): LedgerAnswerItem[] {
  const served = extractLedgerItemsFromTool(toolId, argsJson, geo)
  const answers: LedgerAnswerItem[] = []
  if (served.length === 0) {
    return answers
  }
  let parsed: Record<string, Object>
  try {
    parsed = JSON.parse(answerJson) as Record<string, Object>
  } catch (_e) {
    return answers
  }
  if (toolId === 'hanzi_card' || toolId === 'pinyin_card' || toolId === 'picture_talk' ||
    toolId === 'map_card' || toolId === 'room_english' || toolId === 'city_english' ||
    toolId === 'farm_english' || toolId === 'airport_english' || toolId === 'christmas_english' || toolId === 'cozy_farm_english' ||
    toolId === 'construction_site_english' || toolId === 'character_english') {
    // 讲解型: 曝光已记, 掌握度不因「看了」推进
    return answers
  }
  if (toolId === 'map_puzzle') {
    // 拼图: 一局多省, 对账要按省分开——payload.provinces 是本局省份简称,
    // wrong_provinces 是错放过的省份; 中途关掉 (completed!==true) 不推进掌握度
    if (parsed['completed'] !== true) {
      return answers
    }
    const names = stringArrayOf(parsed, 'provinces')
    const wrong = stringArrayOf(parsed, 'wrong_provinces')
    for (let i = 0; i < names.length; i++) {
      const answer: LedgerAnswerItem = {
        itemKey: normalizeItemKey(LEDGER_SUBJECT_GEO, LEDGER_ITEM_TYPE_PLACE, names[i]),
        isCorrect: wrong.indexOf(names[i]) < 0,
        dimension: ''
      }
      answers.push(answer)
    }
    return answers
  }
  let isCorrect = false
  if (toolId === 'handwriting_practice' || toolId === 'matching_pairs') {
    if (parsed['completed'] !== true) {
      return answers
    }
    isCorrect = true
  } else {
    isCorrect = parsed['correct'] === true
  }
  for (let i = 0; i < served.length; i++) {
    const servedItem = served[i]
    const answer: LedgerAnswerItem = {
      itemKey: normalizeItemKey(servedItem.subject, servedItem.itemType, servedItem.display),
      isCorrect: isCorrect,
      dimension: skillDimensionFor(toolId, servedItem.mode, servedItem.subject)
    }
    answers.push(answer)
  }
  return answers
}

/**
 * 备课计划 → 台账种子 (spec §6.1): plan.vocab[].word → en:vocab;
 * plan.writing[].characterOrWord 按 CJK 判定 zh:char|zh:phrase|en:vocab;
 * plan.chinese[].character 按 dimension 映射 zh:pinyin / zh:char|phrase / zh:sentence。按 key 去重。只建行不改掌握度。
 */
export function extractLedgerSeeds(plan: LessonPlan): LedgerItemSeed[] {
  const seeds: LedgerItemSeed[] = []
  const seen: string[] = []
  const vocabItems = plan.vocab
  for (let i = 0; i < vocabItems.length; i++) {
    const word = vocabItems[i].word.trim()
    if (word !== '') {
      pushSeed(seeds, seen, 'en', 'vocab', word, 'english_vocab')
    }
  }
  const writingItems = plan.writing
  for (let i = 0; i < writingItems.length; i++) {
    const text = writingItems[i].characterOrWord.trim()
    if (text === '') {
      continue
    }
    if (isCJKText(text)) {
      if (text.length === 1) {
        pushSeed(seeds, seen, 'zh', 'char', text, 'chinese_vocab')
      } else {
        pushSeed(seeds, seen, 'zh', 'phrase', text, 'chinese_vocab')
      }
    } else {
      pushSeed(seeds, seen, 'en', 'vocab', text, 'english_vocab')
    }
  }
  const chineseItems = plan.chinese
  for (let i = 0; i < chineseItems.length; i++) {
    const item = chineseItems[i]
    const text = item.character.trim()
    if (text === '') {
      continue
    }
    if (item.dimension === 'pinyin') {
      pushSeed(seeds, seen, 'zh', 'pinyin', text, 'pinyin')
    } else if (item.dimension === 'chinese_reading') {
      pushSeed(seeds, seen, 'zh', 'sentence', text, 'chinese_reading')
    } else if (isCJKText(text)) {
      // chinese_vocab 与未知 dimension 的 CJK 内容按字/词归类 (防御性默认)
      if (text.length === 1) {
        pushSeed(seeds, seen, 'zh', 'char', text, 'chinese_vocab')
      } else {
        pushSeed(seeds, seen, 'zh', 'phrase', text, 'chinese_vocab')
      }
    }
    // 非 pinyin/reading 且非 CJK (脏数据) → 跳过
  }
  return seeds
}

function pushSeed(seeds: LedgerItemSeed[], seen: string[], subject: string, itemType: string,
  display: string, skillKey: string): void {
  const key = normalizeItemKey(subject, itemType, display)
  if (key === '' || seen.indexOf(key) >= 0) {
    return
  }
  seen.push(key)
  const seed: LedgerItemSeed = {
    subject: subject,
    itemType: itemType,
    display: display,
    skillKey: skillKey
  }
  seeds.push(seed)
}

/** 取 JSON 里的字符串数组 (非数组/非字符串项一律跳过) */
function stringArrayOf(parsed: Record<string, Object>, key: string): string[] {
  const out: string[] = []
  const raw = parsed[key]
  if (!Array.isArray(raw)) {
    return out
  }
  const arr = raw as Object[]
  for (let i = 0; i < arr.length; i++) {
    const value = arr[i]
    if (typeof value === 'string' && (value as string).trim() !== '') {
      out.push((value as string).trim())
    }
  }
  return out
}
