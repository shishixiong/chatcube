/**
 * 台账 Prompt Section 渲染工具
 *
 * 从原 LessonPlanPromptUtils 拆出 —— 备课计划下线后，仅保留【词汇台账】与【地理台账】
 * 两段注入小星老师 system prompt（renderVocabLedgerSection / renderGeoLedgerSection）。
 * 全部为纯函数,不持有状态。
 */

import { LedgerSummary, DueReviewHint, dimensionLabel } from '../models/LearningLedgerModels'

function ledgerSectionHasContent(summary: LedgerSummary): boolean {
  return summary.newPool.length > 0 || summary.dueReview.length > 0
    || summary.mastered.length > 0 || summary.cooling.length > 0
}

function appendLedgerSubjectLines(lines: string[], label: string, summary: LedgerSummary): void {
  if (summary.mastered.length > 0) {
    lines.push(`- ${label}已掌握(勿当新词考, 只在复习轮抽检): ${summary.mastered.join(', ')}`)
  }
  if (summary.newPool.length > 0) {
    lines.push(`- ${label}今日新词: ${summary.newPool.join(', ')}`)
  }
  if (summary.dueReview.length > 0) {
    const parts: string[] = []
    for (let i = 0; i < summary.dueReview.length; i++) {
      parts.push(dueReviewLine(summary.dueReview[i]))
    }
    lines.push(`- ${label}待复习(请换题型巩固): ${parts.join(' / ')}`)
  }
  if (summary.cooling.length > 0) {
    lines.push(`- ${label}冷却中(本轮勿出): ${summary.cooling.join(', ')}`)
  }
}

/** 单词库四维弱项标签 (2026-11-03): 有弱项才追加, 老数据 (无维度计数) 显示为空白 */
function dueReviewLine(hint: DueReviewHint): string {
  const weak: string[] = []
  for (let i = 0; i < hint.weakDimensions.length; i++) {
    weak.push(dimensionLabel(hint.weakDimensions[i]))
  }
  let line = hint.display
  if (hint.lastMode !== '') {
    line = `${line}(上次 ${hint.lastMode})`
  }
  if (weak.length > 0) {
    line = `${line}, 弱项: ${weak.join('/')}`
  }
  return line
}

/**
 * 小星老师 prompt 的【地理台账】段 (2026-10-27)。
 * 与词汇台账同构但独立成节：地理是按「省」记账的单科，混进【词汇台账】会破坏那段的出题规则。
 * 四名单全空时返回 '' (调用方整段省略)。
 */
export function renderGeoLedgerSection(geo: LedgerSummary | null): string {
  if (geo === null || !ledgerSectionHasContent(geo)) {
    return ''
  }
  const lines: string[] = []
  lines.push('【地理台账】')
  appendLedgerSubjectLines(lines, '地理', geo)
  lines.push('出题规则: 待复习的省份必须换一种玩法(认名 map_quiz.choice/write ↔ 认位置 map_quiz.locate ' +
    '↔ 拼图 map_puzzle); 已认识的省份不必再考; 新省份一次最多带 5 个, 优先把同一个大区拼完。')
  return lines.join('\n')
}

/**
 * 小星老师 prompt 的【词汇台账】段 (spec §8.1)。
 * 两科摘要都为 null 或四名单全空时返回 '' (调用方整段省略, 避免 prompt 出现空节)。
 */
export function renderVocabLedgerSection(en: LedgerSummary | null, zh: LedgerSummary | null): string {
  if (en === null && zh === null) {
    return ''
  }
  const hasEn = en !== null && ledgerSectionHasContent(en)
  const hasZh = zh !== null && ledgerSectionHasContent(zh)
  if (!hasEn && !hasZh) {
    return ''
  }
  const lines: string[] = []
  lines.push('【词汇台账】')
  if (en !== null && ledgerSectionHasContent(en)) {
    appendLedgerSubjectLines(lines, '英语', en)
  }
  if (zh !== null && ledgerSectionHasContent(zh)) {
    appendLedgerSubjectLines(lines, '语文', zh)
  }
  lines.push('出题规则: 新词优先; 复习词必须换一种题型复现, 不要同一题型连出同一词; ' +
    '同一词一节课最多出现 2 次(不同题型), 不要连续 5 题内重复。')
  lines.push('维度对应题型: 认=picture_word / picture_vocab(en) / matching_pairs; ' +
    '听=listen_choice / phonics_blend / listening_quiz; 读=read_aloud; 写=spell_word / letter_trace。' +
    '复习时优先用该词的弱项维度出题——弱项是「写」就默写, 是「读」就跟读, 是「认」就选词。')
  return lines.join('\n')
}
