import { RoleplayArgsValidation } from '../models/RoleplayModels'
import { findRoleplayScenario, getRoleplayScenarioIds } from '../config/RoleplayScripts'

/**
 * english_roleplay 参数校验 + 纯逻辑（可单测，无 ArkUI / rawfile 依赖）
 *
 * 与 FarmEnglishValidation / WhackAMoleValidation 同构：预校验失败回
 * validation_failed + should_retry，让 LLM 按 message 自纠。
 */

const ROLEPLAY_SCENARIO_ALIASES: Record<string, string> = {
  'bakery': 'bakery_breakfast',
  'breakfast': 'bakery_breakfast',
  'restaurant': 'restaurant_order',
  'order_food': 'restaurant_order',
  'zoo': 'zoo_visit',
  'animals': 'zoo_visit'
}

interface EnglishRoleplayArgsShape {
  scenario?: string
}

function fail(message: string): RoleplayArgsValidation {
  return { ok: false, scenario: '', error: message }
}

export function validateEnglishRoleplayArgs(argsJson: string): RoleplayArgsValidation {
  let parsed: EnglishRoleplayArgsShape
  try {
    parsed = JSON.parse(argsJson) as EnglishRoleplayArgsShape
  } catch (_err) {
    return fail('参数不是合法 JSON')
  }
  if (parsed === null || parsed === undefined) {
    return fail('参数为空')
  }

  const scenarioValue = parsed.scenario
  if (typeof scenarioValue !== 'string') {
    return fail('缺少 scenario，可选：' + getRoleplayScenarioIds().join(' / '))
  }
  let scenario: string = (scenarioValue as string).trim().toLowerCase()
  if (scenario === '') {
    return fail('scenario 不能为空，可选：' + getRoleplayScenarioIds().join(' / '))
  }
  const alias = ROLEPLAY_SCENARIO_ALIASES[scenario]
  if (alias !== undefined) {
    scenario = alias
  }
  if (findRoleplayScenario(scenario) === null) {
    return fail('未知的 scenario「' + scenario + '」，可选：' + getRoleplayScenarioIds().join(' / '))
  }
  return { ok: true, scenario: scenario, error: '' }
}

/**
 * 小剧场星级（1-3 星）：
 * - 完成即 1 星（不出现 0 星，避免打击开口意愿）
 * - 首答正确 ≥ 3/4 → 2 星
 * - 全部首答正确且没用提示 → 3 星
 */
export function computeRoleplayStars(roundsTotal: number, firstTryCorrect: number, hintsUsed: number): number {
  if (roundsTotal <= 0) {
    return 0
  }
  if (firstTryCorrect >= roundsTotal && hintsUsed === 0) {
    return 3
  }
  if (firstTryCorrect * 4 >= roundsTotal * 3) {
    return 2
  }
  return 1
}

/** 词块比较时的归一化：小写 + 去掉首尾空白 + 去掉标点 */
export function normalizeRoleplayToken(token: string): string {
  return (token ?? '').trim().toLowerCase().replace(/[.,!?;:'"]/g, '')
}

/** 孩子拼出的词块顺序是否与答案一致 */
export function areRoleplayTokensInOrder(picked: string[], answerTokens: string[]): boolean {
  if (picked.length !== answerTokens.length || answerTokens.length === 0) {
    return false
  }
  for (let i = 0; i < picked.length; i++) {
    if (normalizeRoleplayToken(picked[i]) !== normalizeRoleplayToken(answerTokens[i])) {
      return false
    }
  }
  return true
}

/** 把正确顺序的词块拼成展示用的句子 */
export function roleplaySentenceFromTokens(tokens: string[]): string {
  return tokens.join(' ')
}
