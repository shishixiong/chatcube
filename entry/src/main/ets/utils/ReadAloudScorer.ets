/**
 * ReadAloudScorer - english_quiz read_aloud 音素级模糊评分
 *
 * 背景：鸿蒙 CoreSpeechKit 的 speechRecognizer 只有中文普通话模型，
 * 孩子读英文时 ASR 会把近音词转错（cat→cap、ship→sheep、three→tree）。
 * 这里不再做字符串全等/子串比较，而是把两边都映射到 ARPAbet 音素序列，
 * 用加权编辑距离给每个词打分，再做词级对齐 + 功能词加权覆盖。
 *
 * 纯函数层：词典由调用方传入（Map<word, phonemes>），不读 rawfile，便于单测。
 * 设计见 docs/superpowers/specs/2026-11-21-read-aloud-phoneme-scoring-design.md。
 */

import { normalizeEnglishText } from './ReadAloudMatcher'

/** 词级命中阈值：单个目标词与听到词的音素相似度达到此值才算命中 */
const WORD_MATCH_THRESHOLD: number = 0.75
/** 多词整句的加权覆盖通过线 */
const SENTENCE_PASS: number = 0.72
/** 单词目标的通过线 */
const SINGLE_WORD_PASS: number = 0.75
/** 词级对齐的增删代价 */
const WORD_GAP_COST: number = 0.8
/** 音素对齐的增删代价（容忍 ASR 吞词尾） */
const PHONE_INDEL_COST: number = 0.7
/** 元音↔元音替换代价 */
const PHONE_VOWEL_SUB: number = 0.4
/** 同族辅音替换代价 */
const PHONE_SAME_CLASS_SUB: number = 0.5
/** 已知混淆对替换代价 */
const PHONE_CONFUSION_SUB: number = 0.5
/** 其它替换代价 */
const PHONE_OTHER_SUB: number = 1.0
/** 近似未通过提示线 */
const NEAR_MISS_SCORE: number = 0.5
/** OOV 拼写兜底：长度 >= 4 且差一个字符时的相似度 */
const OOV_NEAR_SCORE: number = 0.8
/** 一个目标词最多可对齐到几个连续听到词（ASR 把 beehive 拆成 be high） */
const MAX_SPAN_WORDS: number = 3

const VOWELS: string[] = [
  'AA', 'AE', 'AH', 'AO', 'AW', 'AY', 'EH', 'ER', 'EY',
  'IH', 'IY', 'OW', 'OY', 'UH', 'UW'
]
const PLOSIVES: string[] = ['P', 'B', 'T', 'D', 'K', 'G']
const FRICATIVES: string[] = ['F', 'V', 'TH', 'DH', 'S', 'Z', 'SH', 'ZH', 'HH']
const AFFRICATES: string[] = ['CH', 'JH']
const NASALS: string[] = ['M', 'N', 'NG']
const LIQUIDS: string[] = ['L', 'R']
const GLIDES: string[] = ['W', 'J']

/** 已知的中英文 ASR 常见混淆对，双向登记 */
const CONFUSION_PAIRS: string[] = [
  'T|TH', 'TH|T', 'D|DH', 'DH|D', 'S|TH', 'TH|S', 'Z|DH', 'DH|Z',
  'F|TH', 'TH|F', 'V|DH', 'DH|V', 'L|R', 'R|L', 'W|V', 'V|W',
  'B|V', 'V|B', 'P|F', 'F|P', 'M|N', 'N|M', 'N|NG', 'NG|N',
  'SH|CH', 'CH|SH', 'JH|ZH', 'ZH|JH', 'S|SH', 'SH|S', 'Z|ZH', 'ZH|Z',
  'P|B', 'B|P', 'T|D', 'D|T', 'K|G', 'G|K', 'F|V', 'V|F', 'S|Z', 'Z|S'
]

/**
 * 功能词表：冠词/代词/介词/连词/助动词/be 动词。
 * 这些词漏读或 ASR 吞掉时不应重罚；实词（含 not/no）仍按 1.0 计权。
 */
const FUNCTION_WORDS: string[] = [
  'a', 'an', 'the',
  'i', 'you', 'he', 'she', 'it', 'we', 'they',
  'me', 'him', 'her', 'us', 'them',
  'my', 'your', 'his', 'its', 'our', 'their',
  'mine', 'yours', 'hers', 'ours', 'theirs',
  'this', 'that', 'these', 'those',
  'am', 'is', 'are', 'was', 'were', 'be', 'been', 'being',
  'do', 'does', 'did', 'done',
  'have', 'has', 'had', 'having',
  'can', 'could', 'will', 'would', 'shall', 'should',
  'may', 'might', 'must',
  'and', 'or', 'but', 'so', 'because', 'if', 'than', 'then', 'as',
  'in', 'on', 'at', 'to', 'of', 'for', 'with', 'by', 'from',
  'up', 'down', 'out', 'off', 'over', 'under', 'into', 'onto',
  'about', 'after', 'before', 'between', 'near', 'behind', 'next',
  'around', 'through', 'across', 'along', 'above', 'below',
  'during', 'without', 'within', 'there', 'here'
]

export interface ReadAloudScore {
  /** 是否通过 */
  correct: boolean
  /** 加权词覆盖分 0..1；单词目标时为该词的最佳音素相似度 */
  wordScore: number
  /** 命中的目标词数 */
  matchedWords: number
  /** 目标词总数 */
  totalWords: number
  /** 目标词与任意听到词的最高相似度 */
  bestWordScore: number
  /** 未通过但已经很接近 */
  nearMiss: boolean
}

interface WordAlignment {
  matchedPairs: number
  matchedWeight: number
  totalWeight: number
}

/** 解析 rawfile 词典：每行 `word<TAB>PH1 PH2 ...`，重复词保留首条 */
export function parsePronunciationDictionary(raw: string): Map<string, string[]> {
  const dict = new Map<string, string[]>()
  const lines: string[] = raw.split('\n')
  for (let i = 0; i < lines.length; i++) {
    const line: string = lines[i].trim()
    if (line === '' || line.startsWith('#')) {
      continue
    }
    const tab: number = line.indexOf('\t')
    if (tab <= 0) {
      continue
    }
    const key: string = normalizeWordKey(line.substring(0, tab))
    if (key === '') {
      continue
    }
    const rest: string = line.substring(tab + 1).trim()
    if (rest === '') {
      continue
    }
    const phones: string[] = rest.split(/\s+/)
    if (phones.length === 0) {
      continue
    }
    if (!dict.has(key)) {
      dict.set(key, phones)
    }
  }
  return dict
}

/** 查词 key：小写 + 去掉撇号/连字符等非字母字符 */
export function normalizeWordKey(word: string): string {
  return word.toLowerCase().replace(/[^a-z]/g, '')
}

/** 查音素；查不到返回 null */
function lookupPhones(word: string, dict: Map<string, string[]>): string[] | null {
  const key: string = normalizeWordKey(word)
  if (key === '') {
    return null
  }
  const hit: string[] | undefined = dict.get(key)
  if (hit === undefined) {
    return null
  }
  return hit
}

function isVowel(phone: string): boolean {
  return VOWELS.indexOf(phone) >= 0
}

function phoneClass(phone: string): string {
  if (isVowel(phone)) {
    return 'vowel'
  }
  if (PLOSIVES.indexOf(phone) >= 0) {
    return 'plosive'
  }
  if (FRICATIVES.indexOf(phone) >= 0) {
    return 'fricative'
  }
  if (AFFRICATES.indexOf(phone) >= 0) {
    return 'affricate'
  }
  if (NASALS.indexOf(phone) >= 0) {
    return 'nasal'
  }
  if (LIQUIDS.indexOf(phone) >= 0) {
    return 'liquid'
  }
  if (GLIDES.indexOf(phone) >= 0) {
    return 'glide'
  }
  return 'other'
}

function isConfusionPair(a: string, b: string): boolean {
  return CONFUSION_PAIRS.indexOf(`${a}|${b}`) >= 0
}

function phoneSubCost(a: string, b: string, aIndex: number, aLen: number,
  bIndex: number, bLen: number): number {
  if (a === b) {
    return 0
  }
  if (isVowel(a) && isVowel(b)) {
    return PHONE_VOWEL_SUB
  }
  if (isConfusionPair(a, b)) {
    return PHONE_CONFUSION_SUB
  }
  const aInitial: boolean = aIndex === 0
  const bInitial: boolean = bIndex === 0
  if (aInitial && bInitial) {
    // 词首辅音错 = 可能是另一个词，保持严格（cat vs bat）
    return PHONE_OTHER_SUB
  }
  const aFinal: boolean = aIndex === aLen - 1
  const bFinal: boolean = bIndex === bLen - 1
  if (aFinal && bFinal) {
    // 词尾辅音差异宽容（ASR 常吞尾/近音，cat vs cap）
    return PHONE_SAME_CLASS_SUB
  }
  const classA: string = phoneClass(a)
  const classB: string = phoneClass(b)
  if (classA !== 'other' && classA === classB) {
    return PHONE_SAME_CLASS_SUB
  }
  return PHONE_OTHER_SUB
}

/** 加权音素编辑距离 */
export function phonemeDistance(a: string[], b: string[]): number {
  const n: number = a.length
  const m: number = b.length
  if (n === 0) {
    return m * PHONE_INDEL_COST
  }
  if (m === 0) {
    return n * PHONE_INDEL_COST
  }
  let prev: number[] = new Array<number>(m + 1).fill(0)
  let curr: number[] = new Array<number>(m + 1).fill(0)
  for (let j = 0; j <= m; j++) {
    prev[j] = j * PHONE_INDEL_COST
  }
  for (let i = 1; i <= n; i++) {
    curr[0] = i * PHONE_INDEL_COST
    for (let j = 1; j <= m; j++) {
      const sub: number = prev[j - 1] +
        phoneSubCost(a[i - 1], b[j - 1], i - 1, n, j - 1, m)
      const del: number = prev[j] + PHONE_INDEL_COST
      const ins: number = curr[j - 1] + PHONE_INDEL_COST
      let best: number = sub
      if (del < best) {
        best = del
      }
      if (ins < best) {
        best = ins
      }
      curr[j] = best
    }
    const swap: number[] = prev
    prev = curr
    curr = swap
  }
  return prev[m]
}

/** 音素相似度 0..1 */
export function phonemeSimilarity(a: string[], b: string[]): number {
  const maxLen: number = Math.max(a.length, b.length)
  if (maxLen === 0) {
    return 0
  }
  const dist: number = phonemeDistance(a, b)
  let sim: number = 1 - dist / maxLen
  if (sim < 0) {
    sim = 0
  }
  if (sim > 1) {
    sim = 1
  }
  return sim
}

function charDistance(a: string, b: string): number {
  const n: number = a.length
  const m: number = b.length
  if (n === 0) {
    return m
  }
  if (m === 0) {
    return n
  }
  let prev: number[] = new Array<number>(m + 1).fill(0)
  let curr: number[] = new Array<number>(m + 1).fill(0)
  for (let j = 0; j <= m; j++) {
    prev[j] = j
  }
  for (let i = 1; i <= n; i++) {
    curr[0] = i
    for (let j = 1; j <= m; j++) {
      const cost: number = a.charAt(i - 1) === b.charAt(j - 1) ? 0 : 1
      const sub: number = prev[j - 1] + cost
      const del: number = prev[j] + 1
      const ins: number = curr[j - 1] + 1
      let best: number = sub
      if (del < best) {
        best = del
      }
      if (ins < best) {
        best = ins
      }
      curr[j] = best
    }
    const swap: number[] = prev
    prev = curr
    curr = swap
  }
  return prev[m]
}

/** OOV 词的拼写兜底：完全相同 1；差一个字符且长度 >= 4 → 0.8；否则 0 */
function spellingSimilarity(a: string, b: string): number {
  if (a === '' || b === '') {
    return 0
  }
  if (a === b) {
    return 1
  }
  const maxLen: number = Math.max(a.length, b.length)
  const dist: number = charDistance(a, b)
  if (maxLen >= 4 && dist === 1) {
    return OOV_NEAR_SCORE
  }
  return 0
}

/** 两个词的相似度：优先音素，词典查不到时退回拼写 */
export function wordSimilarity(heard: string, expected: string, dict: Map<string, string[]>): number {
  const h: string = normalizeEnglishText(heard)
  const e: string = normalizeEnglishText(expected)
  if (h === '' || e === '') {
    return 0
  }
  if (h === e) {
    return 1
  }
  const heardPhones: string[] | null = lookupPhones(h, dict)
  const wantPhones: string[] | null = lookupPhones(e, dict)
  if (heardPhones !== null && wantPhones !== null) {
    return phonemeSimilarity(heardPhones, wantPhones)
  }
  return spellingSimilarity(normalizeWordKey(h), normalizeWordKey(e))
}

function splitWords(normalized: string): string[] {
  if (normalized === '') {
    return []
  }
  return normalized.split(' ')
}

function joinNormalizedWords(words: string[]): string {
  let text: string = ''
  for (let i = 0; i < words.length; i++) {
    if (i > 0) {
      text += ' '
    }
    text += words[i]
  }
  return normalizeEnglishText(text)
}

/** 连续词片段的音素拼接；任一词查不到音素则返回 null */
function concatPhones(words: string[], dict: Map<string, string[]>): string[] | null {
  const phones: string[] = []
  for (let i = 0; i < words.length; i++) {
    const part: string[] | null = lookupPhones(words[i], dict)
    if (part === null) {
      return null
    }
    for (let k = 0; k < part.length; k++) {
      phones.push(part[k])
    }
  }
  return phones
}

function concatWordKeys(words: string[]): string {
  let key: string = ''
  for (let i = 0; i < words.length; i++) {
    key += normalizeWordKey(words[i])
  }
  return key
}

/**
 * 连续词片段之间的相似度（区间左闭右开）。
 * 单对单仍走 wordSimilarity；多词片段优先拼接音素，任一侧查不到音素时
 * 退回拼接拼写——这样 ASR 把 beehive 拆成 be high 时仍有东西可比。
 */
export function wordSpanSimilarity(heardWords: string[], heardStart: number, heardEnd: number,
  targetWords: string[], targetStart: number, targetEnd: number,
  dict: Map<string, string[]>): number {
  if (heardEnd <= heardStart || targetEnd <= targetStart) {
    return 0
  }
  if (heardEnd - heardStart === 1 && targetEnd - targetStart === 1) {
    return wordSimilarity(heardWords[heardStart], targetWords[targetStart], dict)
  }
  const heardSegment: string[] = heardWords.slice(heardStart, heardEnd)
  const targetSegment: string[] = targetWords.slice(targetStart, targetEnd)
  const heardText: string = joinNormalizedWords(heardSegment)
  const targetText: string = joinNormalizedWords(targetSegment)
  if (heardText === '' || targetText === '') {
    return 0
  }
  if (heardText === targetText) {
    return 1
  }
  const heardPhones: string[] | null = concatPhones(heardSegment, dict)
  const targetPhones: string[] | null = concatPhones(targetSegment, dict)
  if (heardPhones !== null && targetPhones !== null) {
    return phonemeSimilarity(heardPhones, targetPhones)
  }
  return spellingSimilarity(concatWordKeys(heardSegment), concatWordKeys(targetSegment))
}

/** 目标词序列是否作为连续词子序列出现在转写里（按词边界，避免 caterpillar 含 cat） */
function containsTokenSequence(heard: string[], target: string[]): boolean {
  if (target.length === 0 || heard.length < target.length) {
    return false
  }
  for (let start = 0; start <= heard.length - target.length; start++) {
    let ok: boolean = true
    for (let k = 0; k < target.length; k++) {
      if (heard[start + k] !== target[k]) {
        ok = false
        break
      }
    }
    if (ok) {
      return true
    }
  }
  return false
}

function isFunctionWord(word: string): boolean {
  return FUNCTION_WORDS.indexOf(normalizeWordKey(word)) >= 0
}

function targetWordWeight(word: string): number {
  return isFunctionWord(word) ? 0.5 : 1.0
}

function bestWordSimilarity(heardWords: string[], targetWords: string[],
  dict: Map<string, string[]>): number {
  let best: number = 0
  for (let i = 0; i < targetWords.length; i++) {
    for (let j = 0; j < heardWords.length; j++) {
      const maxSpan: number = Math.min(MAX_SPAN_WORDS, heardWords.length - j)
      for (let s = 1; s <= maxSpan; s++) {
        const sim: number = wordSpanSimilarity(heardWords, j, j + s, targetWords, i, i + 1, dict)
        if (sim > best) {
          best = sim
        }
      }
    }
  }
  return best
}

interface DpOption {
  cost: number
  hitWeight: number
  hitCount: number
}

/** 代价更小优先；代价相同时命中权重更高优先（避免平局丢掉真实命中） */
function pickOption(best: DpOption, cost: number, hitWeight: number, hitCount: number): DpOption {
  if (cost < best.cost - 1e-9) {
    const better: DpOption = { cost: cost, hitWeight: hitWeight, hitCount: hitCount }
    return better
  }
  if (Math.abs(cost - best.cost) <= 1e-9 && hitWeight > best.hitWeight + 1e-9) {
    const better: DpOption = { cost: cost, hitWeight: hitWeight, hitCount: hitCount }
    return better
  }
  return best
}

/**
 * 词级 Needleman-Wunsch 对齐，支持跨词片段：
 *  - 1 个目标词 ↔ 1~3 个连续听到词（ASR 拆词：be high → beehive）
 *  - 1~3 个连续目标词 ↔ 1 个听到词（ASR 合词：icecream → ice cream）
 * 替换代价 = 1 - 片段相似度；增删代价 = WORD_GAP_COST。
 * 只有相似度 >= WORD_MATCH_THRESHOLD 的普通/跨词替换才计为命中；
 * 不达标的跨词片段不参与 DP，避免它挤掉"多一个词 + 正常命中"的更优路径。
 */
function alignWords(heardWords: string[], targetWords: string[],
  dict: Map<string, string[]>): WordAlignment {
  const n: number = targetWords.length
  const m: number = heardWords.length
  let totalWeight: number = 0
  for (let i = 0; i < n; i++) {
    totalWeight += targetWordWeight(targetWords[i])
  }

  const cost: number[][] = []
  const hitWeight: number[][] = []
  const hitCount: number[][] = []
  for (let i = 0; i <= n; i++) {
    const costRow: number[] = new Array<number>(m + 1).fill(0)
    const weightRow: number[] = new Array<number>(m + 1).fill(0)
    const countRow: number[] = new Array<number>(m + 1).fill(0)
    cost.push(costRow)
    hitWeight.push(weightRow)
    hitCount.push(countRow)
  }
  for (let i = 1; i <= n; i++) {
    cost[i][0] = i * WORD_GAP_COST
  }
  for (let j = 1; j <= m; j++) {
    cost[0][j] = j * WORD_GAP_COST
  }

  for (let i = 1; i <= n; i++) {
    for (let j = 1; j <= m; j++) {
      let best: DpOption = { cost: Number.MAX_VALUE, hitWeight: 0, hitCount: 0 }

      // 1) 一个目标词 ↔ 一个听到词
      const sim1: number = wordSpanSimilarity(heardWords, j - 1, j, targetWords, i - 1, i, dict)
      const w1: number = targetWordWeight(targetWords[i - 1])
      const hit1: boolean = sim1 >= WORD_MATCH_THRESHOLD
      best = pickOption(best,
        cost[i - 1][j - 1] + (1 - sim1),
        hitWeight[i - 1][j - 1] + (hit1 ? w1 : 0),
        hitCount[i - 1][j - 1] + (hit1 ? 1 : 0))

      // 2) 一个目标词 ↔ 连续多个听到词（只接受达标的拆分）
      const heardMax: number = Math.min(MAX_SPAN_WORDS, j)
      for (let s = 2; s <= heardMax; s++) {
        const simH: number = wordSpanSimilarity(heardWords, j - s, j, targetWords, i - 1, i, dict)
        if (simH < WORD_MATCH_THRESHOLD) {
          continue
        }
        best = pickOption(best,
          cost[i - 1][j - s] + (1 - simH),
          hitWeight[i - 1][j - s] + w1,
          hitCount[i - 1][j - s] + 1)
      }

      // 3) 连续多个目标词 ↔ 一个听到词（只接受达标的合词）
      const targetMax: number = Math.min(MAX_SPAN_WORDS, i)
      for (let s = 2; s <= targetMax; s++) {
        const simT: number = wordSpanSimilarity(heardWords, j - 1, j, targetWords, i - s, i, dict)
        if (simT < WORD_MATCH_THRESHOLD) {
          continue
        }
        let spanWeight: number = 0
        for (let k = i - s; k < i; k++) {
          spanWeight += targetWordWeight(targetWords[k])
        }
        best = pickOption(best,
          cost[i - s][j - 1] + (1 - simT),
          hitWeight[i - s][j - 1] + spanWeight,
          hitCount[i - s][j - 1] + s)
      }

      // 4) 目标词缺失 / 听到多余词
      best = pickOption(best, cost[i - 1][j] + WORD_GAP_COST,
        hitWeight[i - 1][j], hitCount[i - 1][j])
      best = pickOption(best, cost[i][j - 1] + WORD_GAP_COST,
        hitWeight[i][j - 1], hitCount[i][j - 1])

      cost[i][j] = best.cost
      hitWeight[i][j] = best.hitWeight
      hitCount[i][j] = best.hitCount
    }
  }

  return { matchedPairs: hitCount[n][m], matchedWeight: hitWeight[n][m], totalWeight }
}

/**
 * 跟读评分入口。
 * - 快速路径：目标词序列按词边界包含在转写里 → 通过
 * - 单词目标：最佳词相似度 >= 0.75
 * - 多词目标：功能词加权覆盖 >= 0.72
 */
export function scoreReadAloud(heardText: string, targetText: string,
  dict: Map<string, string[]>): ReadAloudScore {
  const heardWords: string[] = splitWords(normalizeEnglishText(heardText))
  const targetWords: string[] = splitWords(normalizeEnglishText(targetText))
  const total: number = targetWords.length
  if (heardWords.length === 0 || total === 0) {
    return {
      correct: false, wordScore: 0, matchedWords: 0,
      totalWords: total, bestWordScore: 0, nearMiss: false
    }
  }
  if (containsTokenSequence(heardWords, targetWords)) {
    return {
      correct: true, wordScore: 1, matchedWords: total,
      totalWords: total, bestWordScore: 1, nearMiss: false
    }
  }

  const best: number = bestWordSimilarity(heardWords, targetWords, dict)
  const alignment: WordAlignment = alignWords(heardWords, targetWords, dict)
  let wordScore: number = 0
  if (alignment.totalWeight > 0) {
    wordScore = alignment.matchedWeight / alignment.totalWeight
  }
  if (total === 1) {
    wordScore = best
  }
  const correct: boolean = total === 1 ? best >= SINGLE_WORD_PASS : wordScore >= SENTENCE_PASS
  const nearMiss: boolean = !correct && wordScore >= NEAR_MISS_SCORE
  return {
    correct: correct,
    wordScore: wordScore,
    matchedWords: alignment.matchedPairs,
    totalWords: total,
    bestWordScore: best,
    nearMiss: nearMiss
  }
}

/** 便捷入口：只关心是否通过 */
export function isReadAloudMatchV2(transcript: string, target: string,
  dict: Map<string, string[]>): boolean {
  return scoreReadAloud(transcript, target, dict).correct
}
