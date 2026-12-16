/**
 * WhackAMoleValidation - whack_a_mole 参数校验
 *
 * 与 MusicEarValidation / ChainFactoryValidation 同构（纯函数，可单测）。
 * 难度越界一律 clamp 而不是报错：孩子已经等着玩了，不值得因为模型多给了个 4 就拦下来。
 */

export interface WhackAMoleArgsShape {
  difficulty?: number
}

export interface WhackAMoleArgsValidation {
  ok: boolean
  difficulty: number
  error: string
}

function fail(message: string): WhackAMoleArgsValidation {
  return { ok: false, difficulty: 0, error: message }
}

export function validateWhackAMoleArgs(argsJson: string): WhackAMoleArgsValidation {
  let raw: WhackAMoleArgsShape
  try {
    raw = JSON.parse(argsJson) as WhackAMoleArgsShape
  } catch (_err) {
    return fail('参数不是合法 JSON')
  }
  if (raw === null || raw === undefined) {
    return fail('参数为空')
  }
  const difficulty: number | undefined = raw.difficulty
  if (difficulty === undefined || difficulty === null) {
    return { ok: true, difficulty: 1, error: '' }
  }
  if (typeof difficulty !== 'number' || !Number.isFinite(difficulty) || !Number.isInteger(difficulty)) {
    return fail('difficulty 必须是整数')
  }
  if (difficulty < 1) {
    return { ok: true, difficulty: 1, error: '' }
  }
  if (difficulty > 3) {
    return { ok: true, difficulty: 3, error: '' }
  }
  return { ok: true, difficulty: difficulty, error: '' }
}

/** 难度 → 档位说明，用于入口横幅 / 卡片副标题 */
export function whackAMoleDifficultyLabel(difficulty: number): string {
  const d = Math.floor(difficulty)
  if (d >= 3) {
    return '眼疾手快 · 7-8 岁'
  }
  if (d === 2) {
    return '正常打 · 6-7 岁'
  }
  return '慢慢来 · 5-6 岁'
}
