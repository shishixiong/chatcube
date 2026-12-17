/**
 * BubbleShooterValidation - bubble_shooter 参数校验
 *
 * 出题类工具的参数在渲染前预校验，坏参数以 should_retry 回传 LLM 自行修正。
 * 与 ChainFactoryValidation 同构（纯函数，可单测）。
 *
 * 现在有 20 个难度：difficulty 缺省/0 = 按存档进度自动开始；1-20 = 手动指定。
 * 超出 0-20 时 clamp 而不拦截；真正非法的 JSON / 类型错误才 should_retry。
 */

import { BUBBLE_SHOOTER_MAX_DIFFICULTY } from './BubbleShooterLevels'
import { isBubbleLearnMode, normalizeBubbleLearnMode } from './BubbleShooterLearn'

export interface BubbleShooterArgsShape {
  difficulty?: number
  learn_mode?: string
}

export interface BubbleShooterArgsValidation {
  ok: boolean
  difficulty: number
  learnMode: string
  error: string
}

function fail(message: string): BubbleShooterArgsValidation {
  return { ok: false, difficulty: 0, learnMode: 'off', error: message }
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
  let learnMode: string = 'off'
  const rawLearnMode: string | undefined = raw.learn_mode
  if (rawLearnMode !== undefined) {
    if (typeof rawLearnMode !== 'string') {
      return fail('learn_mode 必须是字符串')
    }
    if (!isBubbleLearnMode(rawLearnMode)) {
      return fail('learn_mode 必须是 off/colors/shapes/numbers/letters')
    }
    learnMode = normalizeBubbleLearnMode(rawLearnMode)
  }
  if (difficulty === undefined) {
    // 缺省 = 按存档进度自动开始
    return { ok: true, difficulty: 0, learnMode: learnMode, error: '' }
  }
  if (typeof difficulty !== 'number' || !Number.isInteger(difficulty)) {
    return fail('difficulty 必须是整数')
  }
  if (difficulty < 0) {
    return { ok: true, difficulty: 0, learnMode: learnMode, error: '' }
  }
  if (difficulty > BUBBLE_SHOOTER_MAX_DIFFICULTY) {
    return { ok: true, difficulty: BUBBLE_SHOOTER_MAX_DIFFICULTY, learnMode: learnMode, error: '' }
  }
  return { ok: true, difficulty: difficulty, learnMode: learnMode, error: '' }
}

/** 难度 → 入口横幅文案；0 表示自动按进度 */
export function bubbleShooterDifficultyLabel(difficulty: number): string {
  if (difficulty <= 0) {
    return '按进度继续'
  }
  if (difficulty > BUBBLE_SHOOTER_MAX_DIFFICULTY) {
    return '难度 ' + BUBBLE_SHOOTER_MAX_DIFFICULTY.toString()
  }
  return '难度 ' + difficulty.toString()
}

/** 难度 → 简短名字（按钮/调试用）；0 表示自动进度 */
export function bubbleShooterDifficultyName(difficulty: number): string {
  if (difficulty <= 0) {
    return '自动进度'
  }
  if (difficulty > BUBBLE_SHOOTER_MAX_DIFFICULTY) {
    return '难度 ' + BUBBLE_SHOOTER_MAX_DIFFICULTY.toString()
  }
  return '难度 ' + difficulty.toString()
}
