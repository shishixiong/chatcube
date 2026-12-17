/**
 * BubbleShooterWorlds - 泡泡龙的 4 个世界
 *
 * 20 个难度按每 5 档一个世界分组；世界决定背景主题、贴纸分组与“特殊泡泡”的
 * 引入节奏（特殊泡泡在关卡表的 ice/bomb/rainbow 字段里配置）。
 */

export interface BubbleWorldSpec {
  id: number
  name: string
  subtitle: string
  skyTop: string
  skyBottom: string
  accent: string
  /** 该世界的难度范围（含首尾） */
  difficultyStart: number
  difficultyEnd: number
}

export const BUBBLE_WORLDS: BubbleWorldSpec[] = [
  {
    id: 1,
    name: '云朵世界',
    subtitle: '慢慢来，先看清颜色',
    skyTop: '#DFF4FF',
    skyBottom: '#F7FDFF',
    accent: '#3B82E0',
    difficultyStart: 1,
    difficultyEnd: 5
  },
  {
    id: 2,
    name: '森林世界',
    subtitle: '小炸弹出现啦，点一点试试',
    skyTop: '#E4F6E0',
    skyBottom: '#F7FDF3',
    accent: '#3E9E5F',
    difficultyStart: 6,
    difficultyEnd: 10
  },
  {
    id: 3,
    name: '海洋世界',
    subtitle: '彩虹泡泡来帮忙',
    skyTop: '#DCF6F4',
    skyBottom: '#F4FEFD',
    accent: '#168F92',
    difficultyStart: 11,
    difficultyEnd: 15
  },
  {
    id: 4,
    name: '星空世界',
    subtitle: '冰块、炸弹和彩虹一起上',
    skyTop: '#ECE6FF',
    skyBottom: '#FAF8FF',
    accent: '#6D5BD0',
    difficultyStart: 16,
    difficultyEnd: 20
  }
]

export function bubbleWorldForDifficulty(difficulty: number): BubbleWorldSpec {
  const safe: number = Math.max(1, Math.min(20, difficulty))
  for (let i = 0; i < BUBBLE_WORLDS.length; i++) {
    const world: BubbleWorldSpec = BUBBLE_WORLDS[i]
    if (safe >= world.difficultyStart && safe <= world.difficultyEnd) {
      return world
    }
  }
  return BUBBLE_WORLDS[0]
}

export function bubbleWorldIdForDifficulty(difficulty: number): number {
  return bubbleWorldForDifficulty(difficulty).id
}
