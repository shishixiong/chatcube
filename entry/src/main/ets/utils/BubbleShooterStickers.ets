/**
 * BubbleShooterStickers - 60 关的 60 张收集贴纸
 *
 * 贴纸按关卡顺序排列，每 15 关对应一个世界；关卡首次通关即解锁。
 * 解锁状态不单独存储：读取该关的通关次数（>0）即可，和进度天然一致。
 */

import { BUBBLE_SHOOTER_LEVELS } from './BubbleShooterLevels'

export interface BubbleStickerSpec {
  index: number
  levelId: string
  emoji: string
  name: string
  worldId: number
}

const STICKER_EMOJIS: string[] = [
  '☁️', '🌤️', '🌈', '🎈', '🪁', '🦋', '🐝', '🐦', '🌙', '⭐', '❄️', '🍭', '🍬', '🎀', '🧸',
  '🌳', '🌲', '🍄', '🦊', '🐼', '🐰', '🦌', '🐿️', '🦔', '🐸', '🍓', '🍎', '🌻', '🍁', '🍀',
  '🌊', '🐠', '🐟', '🐡', '🐙', '🐳', '🐬', '🦀', '🦐', '🐚', '🪼', '🐢', '🦈', '🐧', '🏖️',
  '🚀', '🛸', '🪐', '🌟', '✨', '☄️', '🌌', '👽', '🤖', '🛰️', '🔭', '🌠', '🌕', '🧑‍🚀', '🐉'
]

const STICKER_NAMES: string[] = [
  '云朵', '太阳', '彩虹', '气球', '风筝', '蝴蝶', '小蜜蜂', '小鸟', '月亮', '星星', '雪花', '棒棒糖', '糖果', '蝴蝶结', '玩具熊',
  '大树', '松树', '蘑菇', '狐狸', '熊猫', '兔子', '小鹿', '松鼠', '刺猬', '青蛙', '草莓', '苹果', '向日葵', '枫叶', '四叶草',
  '海浪', '小鱼', '鱼', '河豚', '章鱼', '鲸鱼', '海豚', '螃蟹', '小虾', '贝壳', '水母', '海龟', '鲨鱼', '企鹅', '沙滩',
  '火箭', '飞碟', '行星', '闪亮星', '小闪光', '彗星', '银河', '外星人', '机器人', '卫星', '望远镜', '流星', '满月', '宇航员', '泡泡龙'
]

function buildStickers(): BubbleStickerSpec[] {
  const out: BubbleStickerSpec[] = []
  for (let i = 0; i < BUBBLE_SHOOTER_LEVELS.length && i < STICKER_EMOJIS.length; i++) {
    out.push({
      index: i,
      levelId: BUBBLE_SHOOTER_LEVELS[i].id,
      emoji: STICKER_EMOJIS[i],
      name: STICKER_NAMES[i],
      worldId: Math.floor(i / 15) + 1
    })
  }
  return out
}

export const BUBBLE_STICKERS: BubbleStickerSpec[] = buildStickers()

export function bubbleStickerForLevelIndex(index: number): BubbleStickerSpec {
  if (index < 0 || index >= BUBBLE_STICKERS.length) {
    return BUBBLE_STICKERS[0]
  }
  return BUBBLE_STICKERS[index]
}

export function bubbleStickerCount(): number {
  return BUBBLE_STICKERS.length
}
