/**
 * BubbleShooterValidation - bubble_shooter 参数校验
 *
 * 出题类工具的参数在渲染前预校验，坏参数以 should_retry 回传 LLM 自行修正。
 * 与 ChainFactoryValidation 同构（纯函数，可单测）。
 *
 * difficulty 超出 1-4 时 clamp 而不拦截：孩子已经在等着玩，模型给了 5 就把卡拦下来
 * 不值得。真正非法的 JSON / 类型错误才 should_retry。
 */

export interface BubbleShooterArgsShape {
  difficulty?: number
}

export interface BubbleShooterArgsValidation {
  ok: boolean
  difficulty: number
  error: string
}

function fail(message: string): BubbleShooterArgsValidation {
  return { ok: false, difficulty: 0, error: message }
}

export function validateBubbleShooterArgs(argsJson: string): BubbleShooterArgsValidation {
  let raw: BubbleShooterArgsShape
  try {
    raw = JSON.parse(argsJson) as BubbleShooterArgsShape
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
  if (typeof difficulty !== 'number' || !Number.isInteger(difficulty)) {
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

/** 难度 → 档位说明，用于卡片副标题 / 入口横幅 */
export function bubbleShooterDifficultyLabel(difficulty: number): string {
  if (difficulty >= 4) {
    return '挑战 · 8-9 岁'
  }
  if (difficulty === 3) {
    return '进阶 · 7-8 岁'
  }
  if (difficulty === 2) {
    return '简单 · 5-6 岁'
  }
  return '入门 · 5 岁'
}

/** 难度 → 简短名字（用于按钮/结果文案，避免太长的年龄后缀） */
export function bubbleShooterDifficultyName(difficulty: number): string {
  if (difficulty >= 4) {
    return '泡泡大师'
  }
  if (difficulty === 3) {
    return '泡泡高手'
  }
  if (difficulty === 2) {
    return '泡泡新星'
  }
  return '小小泡泡'
}
