/**
 * ChainFactoryValidation - chain_factory 参数校验
 *
 * 出题类工具的参数在渲染前预校验，坏参数以 should_retry 回传 LLM 自行修正。
 * 与 MusicEarValidation 同构（纯函数，可单测）。
 */

export interface ChainFactoryArgsShape {
  difficulty?: number
}

export interface ChainFactoryArgsValidation {
  ok: boolean
  difficulty: number
  error: string
}

function fail(message: string): ChainFactoryArgsValidation {
  return { ok: false, difficulty: 0, error: message }
}

/**
 * 校验难度参数。
 * 超出 1-4 不直接报错，而是 clamp —— 孩子已经等着玩了，
 * 因为模型给了个 5 就把卡片拦下来不值得。
 */
export function validateChainFactoryArgs(argsJson: string): ChainFactoryArgsValidation {
  let raw: ChainFactoryArgsShape
  try {
    raw = JSON.parse(argsJson) as ChainFactoryArgsShape
  } catch (err) {
    return fail('参数不是合法 JSON')
  }
  if (raw === null || raw === undefined) {
    return fail('参数为空')
  }
  const difficulty: number | undefined = raw.difficulty
  if (difficulty === undefined) {
    // 缺省按最容易的一档，不拦
    return { ok: true, difficulty: 1, error: '' }
  }
  if (!Number.isInteger(difficulty)) {
    return fail('difficulty 必须是整数')
  }
  if (difficulty < 1) {
    return { ok: true, difficulty: 1, error: '' }
  }
  if (difficulty > 4) {
    return { ok: true, difficulty: 4, error: '' }
  }
  return { ok: true, difficulty: difficulty, error: '' }
}

/** 难度 → 档位说明，用于卡片副标题 */
export function chainFactoryDifficultyLabel(difficulty: number): string {
  if (difficulty >= 4) {
    return '挑战 · 7-8 岁'
  }
  if (difficulty === 3) {
    return '进阶 · 6-7 岁'
  }
  if (difficulty === 2) {
    return '简单 · 5-6 岁'
  }
  return '入门 · 5 岁'
}
