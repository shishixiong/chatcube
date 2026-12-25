/**
 * RobotCoderThemes - 机器人编程的三套视觉主题（纯数据，无 ArkUI 依赖）
 */

export type RobotCoderThemeId = 'space' | 'farm' | 'kitchen'

export interface RobotCoderThemeSpec {
  id: RobotCoderThemeId
  label: string
  wallEmoji: string
  gemEmoji: string
  goalEmoji: string
  robotEmoji: string
  goalLineWithGems: string
  goalLineNoGems: string
  backgroundLight: string
  backgroundDark: string
  cellLight: string
  cellDark: string
  accent: string
}

export const ROBOT_CODER_ROBOT_EMOJI: string = '🤖'

export const ROBOT_CODER_THEMES: RobotCoderThemeSpec[] = [
  {
    id: 'space',
    label: '太空站',
    wallEmoji: '🧱',
    gemEmoji: '💎',
    goalEmoji: '⭐',
    robotEmoji: ROBOT_CODER_ROBOT_EMOJI,
    goalLineWithGems: '帮机器人收集宝石，走到星星那里',
    goalLineNoGems: '帮机器人走到星星那里',
    backgroundLight: '#EAF1FF',
    backgroundDark: '#101A33',
    cellLight: '#FFFFFF',
    cellDark: '#1E2A4A',
    accent: '#4E8FE0'
  },
  {
    id: 'farm',
    label: '阳光农场',
    wallEmoji: '🌳',
    gemEmoji: '🥕',
    goalEmoji: '🌻',
    robotEmoji: ROBOT_CODER_ROBOT_EMOJI,
    goalLineWithGems: '帮机器人收集宝石，走到星星那里',
    goalLineNoGems: '帮机器人走到星星那里',
    backgroundLight: '#F0FAE8',
    backgroundDark: '#142417',
    cellLight: '#FFFFFF',
    cellDark: '#1F3524',
    accent: '#35A98A'
  },
  {
    id: 'kitchen',
    label: '小厨房',
    wallEmoji: '🧱',
    gemEmoji: '🍓',
    goalEmoji: '🍰',
    robotEmoji: ROBOT_CODER_ROBOT_EMOJI,
    goalLineWithGems: '帮机器人收集宝石，走到星星那里',
    goalLineNoGems: '帮机器人走到星星那里',
    backgroundLight: '#FFF7EC',
    backgroundDark: '#2A1F18',
    cellLight: '#FFFFFF',
    cellDark: '#3A2C22',
    accent: '#F59E0B'
  }
]

export function isRobotCoderThemeId(raw: string): boolean {
  for (let i = 0; i < ROBOT_CODER_THEMES.length; i++) {
    if (ROBOT_CODER_THEMES[i].id === raw) {
      return true
    }
  }
  return false
}

export function resolveRobotCoderTheme(raw: string): RobotCoderThemeSpec {
  for (let i = 0; i < ROBOT_CODER_THEMES.length; i++) {
    if (ROBOT_CODER_THEMES[i].id === raw) {
      return ROBOT_CODER_THEMES[i]
    }
  }
  return ROBOT_CODER_THEMES[0]
}
