/**
 * BubbleShooterLearn - 泡泡龙学习模式的纯映射（可单测）
 *
 * 学习模式不改匹配规则，只改泡泡上显示/破泡时朗读的内容：
 * - colors: 泡泡显示「红/黄/蓝…」，破泡读「红色」
 * - shapes: 保留形状图标，破泡读「爱心/星星…」
 * - numbers: 8 种颜色按关卡轮换映射到 1-20，破泡读「数字 N」
 * - letters: 8 种颜色按关卡轮换映射到 A-Z，破泡读「字母 A」
 *
 * 数字/字母在每个关卡内按颜色固定（同色一定同号/同字母），孩子仍可按颜色配对；
 * 跨关卡轮换，覆盖 1-20 与 A-Z。
 */

export const BUBBLE_LEARN_MODES: string[] = ['off', 'colors', 'shapes', 'numbers', 'letters']

const COLOR_SHORT: string[] = ['红', '黄', '蓝', '绿', '紫', '橙', '粉', '青']
const COLOR_FULL: string[] = ['红色', '黄色', '蓝色', '绿色', '紫色', '橙色', '粉色', '青色']
const SHAPE_NAMES: string[] = ['爱心', '星星', '水滴', '四叶草', '菱形', '三角形', '花朵', '六边形']

export function isBubbleLearnMode(mode: string): boolean {
  for (let i = 0; i < BUBBLE_LEARN_MODES.length; i++) {
    if (BUBBLE_LEARN_MODES[i] === mode) {
      return true
    }
  }
  return false
}

/** 缺省/非法值一律回退 off，不让坏参数卡住游戏 */
export function normalizeBubbleLearnMode(mode: string | undefined): string {
  if (mode !== undefined && isBubbleLearnMode(mode)) {
    return mode
  }
  return 'off'
}

export function nextBubbleLearnMode(mode: string): string {
  const current: string = normalizeBubbleLearnMode(mode)
  for (let i = 0; i < BUBBLE_LEARN_MODES.length; i++) {
    if (BUBBLE_LEARN_MODES[i] === current) {
      return BUBBLE_LEARN_MODES[(i + 1) % BUBBLE_LEARN_MODES.length]
    }
  }
  return 'off'
}

export function bubbleLearnModeLabel(mode: string): string {
  if (mode === 'colors') {
    return '颜色'
  }
  if (mode === 'shapes') {
    return '形状'
  }
  if (mode === 'numbers') {
    return '数字'
  }
  if (mode === 'letters') {
    return '字母'
  }
  return '关'
}

export function bubbleColorShortName(colorIndex: number): string {
  if (colorIndex < 0 || colorIndex >= COLOR_SHORT.length) {
    return ''
  }
  return COLOR_SHORT[colorIndex]
}

export function bubbleColorFullName(colorIndex: number): string {
  if (colorIndex < 0 || colorIndex >= COLOR_FULL.length) {
    return ''
  }
  return COLOR_FULL[colorIndex]
}

export function bubbleShapeName(colorIndex: number): string {
  if (colorIndex < 0 || colorIndex >= SHAPE_NAMES.length) {
    return ''
  }
  return SHAPE_NAMES[colorIndex]
}

/** 按关卡轮换的 1-20 数字；同色在本关内一定同号 */
export function bubbleLearnNumberForColor(colorIndex: number, difficulty: number,
  levelIndex: number): number {
  const safeDifficulty: number = Math.max(1, Math.min(20, difficulty))
  const safeLevel: number = Math.max(0, Math.min(2, levelIndex))
  const base: number = ((safeDifficulty - 1) * 3 + safeLevel) % 20
  const safeColor: number = ((colorIndex % 8) + 8) % 8
  return ((base + safeColor) % 20) + 1
}

/** 按关卡轮换的 A-Z 字母；同色在本关内一定同字母 */
export function bubbleLearnLetterForColor(colorIndex: number, difficulty: number,
  levelIndex: number): string {
  const safeDifficulty: number = Math.max(1, Math.min(20, difficulty))
  const safeLevel: number = Math.max(0, Math.min(2, levelIndex))
  const base: number = ((safeDifficulty - 1) * 3 + safeLevel) % 26
  const safeColor: number = ((colorIndex % 8) + 8) % 8
  return String.fromCharCode(65 + ((base + safeColor) % 26))
}

/**
 * 泡泡内部要画的文字；返回 '' 表示沿用原来的形状图标
 * （形状模式/关闭模式保留形状，色觉不同的孩子仍可玩）。
 */
export function bubbleLearnDisplayText(mode: string, colorIndex: number, difficulty: number,
  levelIndex: number): string {
  if (mode === 'colors') {
    return bubbleColorShortName(colorIndex)
  }
  if (mode === 'numbers') {
    return bubbleLearnNumberForColor(colorIndex, difficulty, levelIndex).toString()
  }
  if (mode === 'letters') {
    return bubbleLearnLetterForColor(colorIndex, difficulty, levelIndex)
  }
  return ''
}

/** 破泡时 TTS 要读的文本；关闭模式返回 '' */
export function bubbleLearnSpeakText(mode: string, colorIndex: number, difficulty: number,
  levelIndex: number): string {
  if (mode === 'colors') {
    const full: string = bubbleColorFullName(colorIndex)
    return full !== '' ? full : ''
  }
  if (mode === 'shapes') {
    return bubbleShapeName(colorIndex)
  }
  if (mode === 'numbers') {
    return '数字 ' + bubbleLearnNumberForColor(colorIndex, difficulty, levelIndex).toString()
  }
  if (mode === 'letters') {
    return '字母 ' + bubbleLearnLetterForColor(colorIndex, difficulty, levelIndex)
  }
  return ''
}
