/**
 * BubbleShooterLevels - 泡泡龙关卡表
 *
 * 20 个难度、每档 3 个关卡、共 60 关。同一个 seed 永远得到同一张盘面与同一串
 * 待发射颜色：孩子可以重玩同一关，把上一次没想明白的地方再试一次。
 *
 * 难度按「盘面行数 / 颜色数 / 泡泡弹」递增：
 *   1-2   2 行 3 色 18 / 17 发
 *   3-4   3 行 3 色 20 / 19 发
 *   5-6   3 行 4 色 22 / 21 发
 *   7-8   4 行 4 色 24 / 23 发
 *   9-10  4 行 5 色 27 / 26 发
 *   11-12 5 行 5 色 30 / 29 发
 *   13-14 5 行 6 色 34 / 33 发
 *   15-16 5 行 7 色 38 / 37 发
 *   17-18 6 行 7 色 44 / 43 发
 *   19-20 5 行 8 色 44 / 43 发
 *
 * 每个 seed 都经过离线验证：
 *   1) 初始盘面不存在「已经连成 3 个」的同色块（孩子不会问「为什么它们不消」）；
 *   2) 用卡片里的「小提示」策略能在泡泡弹预算内达到本关目标（清盘/限发数清盘/
 *      救龙蛋/收星星；目标类允许提前完成，盘面可以剩泡泡）。
 *   3-4 色的低 8 档额外保证每种颜色都有一个可打的同色对；5 色以上只保证颜色候选
 *   仍从场上「还剩至少 2 个」的颜色里抽取，不强行保证每种颜色初始就有相邻对。
 *
 * 目标按 4 类循环：clear / rescue / limited / stars；rescue 2-3 个龙蛋，stars 3 个，
 * 目标泡泡落在最下面两行（有特殊泡泡后会避开它们）。
 * 贴纸按关卡顺序由 BubbleShooterStickers 派生，每关一张、共 60 张。
 * 特殊泡泡按世界逐步引入：云朵 0；森林 1 炸弹；海洋 1 炸弹+1 彩虹；星空 1 冰块+1 炸弹+1 彩虹。
 *
 * 进度规则：每档 3 关都至少通关一次，算这一难度完成；下次自动从下一难度开始。
 * queueSeed 固定为 boardSeed + 99，与离线验证保持一致。
 */

export const BUBBLE_SHOOTER_MAX_DIFFICULTY: number = 20

export interface BubbleLevelSpec {
  id: string
  difficulty: number
  name: string
  /** 初始行数；棋盘之后可以向下生长，超出危险线判负 */
  rows: number
  /** 本关使用前 N 种颜色 */
  colors: number
  /** 关卡目标：clear / limited / rescue / stars */
  goal: string
  /** 目标泡泡数量（rescue/stars 用；clear/limited 为 0） */
  goalCount: number
  /** 特殊泡泡数量（世界 2 炸弹、世界 3 炸弹+彩虹、世界 4 冰块+炸弹+彩虹） */
  iceCount: number
  bombCount: number
  rainbowCount: number
  /** 特殊泡泡选位种子；0 = 使用 boardSeed + 911 */
  specialSeed: number
  /** 本关泡泡弹总数 */
  shots: number
  boardSeed: number
  queueSeed: number
}

export const BUBBLE_SHOOTER_LEVELS: BubbleLevelSpec[] = [
  { id: 'bs_1_1', difficulty: 1, name: '小小云朵', goal: 'clear', goalCount: 0, iceCount: 0, bombCount: 0, rainbowCount: 0, specialSeed: 0, rows: 2, colors: 3, shots: 18, boardSeed: 54, queueSeed: 153 },
  { id: 'bs_1_2', difficulty: 1, name: '彩色糖果', goal: 'rescue', goalCount: 2, iceCount: 0, bombCount: 0, rainbowCount: 0, specialSeed: 0, rows: 2, colors: 3, shots: 18, boardSeed: 99, queueSeed: 198 },
  { id: 'bs_1_3', difficulty: 1, name: '泡泡小船', goal: 'limited', goalCount: 0, iceCount: 0, bombCount: 0, rainbowCount: 0, specialSeed: 0, rows: 2, colors: 3, shots: 18, boardSeed: 130, queueSeed: 229 },
  { id: 'bs_2_1', difficulty: 2, name: '小小云朵', goal: 'stars', goalCount: 3, iceCount: 0, bombCount: 0, rainbowCount: 0, specialSeed: 0, rows: 2, colors: 3, shots: 17, boardSeed: 144, queueSeed: 243 },
  { id: 'bs_2_2', difficulty: 2, name: '彩色糖果', goal: 'clear', goalCount: 0, iceCount: 0, bombCount: 0, rainbowCount: 0, specialSeed: 0, rows: 2, colors: 3, shots: 17, boardSeed: 187, queueSeed: 286 },
  { id: 'bs_2_3', difficulty: 2, name: '泡泡小船', goal: 'rescue', goalCount: 2, iceCount: 0, bombCount: 0, rainbowCount: 0, specialSeed: 0, rows: 2, colors: 3, shots: 17, boardSeed: 193, queueSeed: 292 },

  { id: 'bs_3_1', difficulty: 3, name: '彩虹小路', goal: 'limited', goalCount: 0, iceCount: 0, bombCount: 0, rainbowCount: 0, specialSeed: 0, rows: 3, colors: 3, shots: 20, boardSeed: 7449, queueSeed: 7548 },
  { id: 'bs_3_2', difficulty: 3, name: '云朵小山', goal: 'stars', goalCount: 3, iceCount: 0, bombCount: 0, rainbowCount: 0, specialSeed: 0, rows: 3, colors: 3, shots: 20, boardSeed: 12695, queueSeed: 12794 },
  { id: 'bs_3_3', difficulty: 3, name: '星星池塘', goal: 'clear', goalCount: 0, iceCount: 0, bombCount: 0, rainbowCount: 0, specialSeed: 0, rows: 3, colors: 3, shots: 20, boardSeed: 14372, queueSeed: 14471 },
  { id: 'bs_4_1', difficulty: 4, name: '彩虹小路', goal: 'rescue', goalCount: 2, iceCount: 0, bombCount: 0, rainbowCount: 0, specialSeed: 0, rows: 3, colors: 3, shots: 19, boardSeed: 18802, queueSeed: 18901 },
  { id: 'bs_4_2', difficulty: 4, name: '云朵小山', goal: 'limited', goalCount: 0, iceCount: 0, bombCount: 0, rainbowCount: 0, specialSeed: 0, rows: 3, colors: 3, shots: 19, boardSeed: 20507, queueSeed: 20606 },
  { id: 'bs_4_3', difficulty: 4, name: '星星池塘', goal: 'stars', goalCount: 3, iceCount: 0, bombCount: 0, rainbowCount: 0, specialSeed: 0, rows: 3, colors: 3, shots: 19, boardSeed: 20523, queueSeed: 20622 },

  { id: 'bs_5_1', difficulty: 5, name: '四色花园', goal: 'clear', goalCount: 0, iceCount: 0, bombCount: 0, rainbowCount: 0, specialSeed: 0, rows: 3, colors: 4, shots: 22, boardSeed: 273, queueSeed: 372 },
  { id: 'bs_5_2', difficulty: 5, name: '叠叠高塔', goal: 'rescue', goalCount: 2, iceCount: 0, bombCount: 0, rainbowCount: 0, specialSeed: 0, rows: 3, colors: 4, shots: 22, boardSeed: 334, queueSeed: 433 },
  { id: 'bs_5_3', difficulty: 5, name: '泡泡城堡', goal: 'limited', goalCount: 0, iceCount: 0, bombCount: 0, rainbowCount: 0, specialSeed: 0, rows: 3, colors: 4, shots: 22, boardSeed: 587, queueSeed: 686 },
  { id: 'bs_6_1', difficulty: 6, name: '四色花园', goal: 'stars', goalCount: 3, iceCount: 0, bombCount: 1, rainbowCount: 0, specialSeed: 0, rows: 3, colors: 4, shots: 21, boardSeed: 724, queueSeed: 823 },
  { id: 'bs_6_2', difficulty: 6, name: '叠叠高塔', goal: 'clear', goalCount: 0, iceCount: 0, bombCount: 1, rainbowCount: 0, specialSeed: 0, rows: 3, colors: 4, shots: 21, boardSeed: 732, queueSeed: 831 },
  { id: 'bs_6_3', difficulty: 6, name: '泡泡城堡', goal: 'rescue', goalCount: 2, iceCount: 0, bombCount: 1, rainbowCount: 0, specialSeed: 0, rows: 3, colors: 4, shots: 21, boardSeed: 1069, queueSeed: 1168 },

  { id: 'bs_7_1', difficulty: 7, name: '泡泡大山', goal: 'limited', goalCount: 0, iceCount: 0, bombCount: 1, rainbowCount: 0, specialSeed: 0, rows: 4, colors: 4, shots: 24, boardSeed: 298, queueSeed: 397 },
  { id: 'bs_7_2', difficulty: 7, name: '彩虹迷宫', goal: 'stars', goalCount: 3, iceCount: 0, bombCount: 1, rainbowCount: 0, specialSeed: 0, rows: 4, colors: 4, shots: 24, boardSeed: 1332, queueSeed: 1431 },
  { id: 'bs_7_3', difficulty: 7, name: '云上王国', goal: 'clear', goalCount: 0, iceCount: 0, bombCount: 1, rainbowCount: 0, specialSeed: 0, rows: 4, colors: 4, shots: 24, boardSeed: 1468, queueSeed: 1567 },
  { id: 'bs_8_1', difficulty: 8, name: '泡泡大山', goal: 'rescue', goalCount: 2, iceCount: 0, bombCount: 1, rainbowCount: 0, specialSeed: 0, rows: 4, colors: 4, shots: 23, boardSeed: 3565, queueSeed: 3664 },
  { id: 'bs_8_2', difficulty: 8, name: '彩虹迷宫', goal: 'limited', goalCount: 0, iceCount: 0, bombCount: 1, rainbowCount: 0, specialSeed: 0, rows: 4, colors: 4, shots: 23, boardSeed: 6358, queueSeed: 6457 },
  { id: 'bs_8_3', difficulty: 8, name: '云上王国', goal: 'stars', goalCount: 3, iceCount: 0, bombCount: 1, rainbowCount: 0, specialSeed: 0, rows: 4, colors: 4, shots: 23, boardSeed: 10162, queueSeed: 10261 },

  { id: 'bs_9_1', difficulty: 9, name: '糖果森林', goal: 'clear', goalCount: 0, iceCount: 0, bombCount: 0, rainbowCount: 0, specialSeed: 0, rows: 4, colors: 5, shots: 27, boardSeed: 99, queueSeed: 198 },
  { id: 'bs_9_2', difficulty: 9, name: '云朵滑梯', goal: 'rescue', goalCount: 2, iceCount: 0, bombCount: 1, rainbowCount: 0, specialSeed: 0, rows: 4, colors: 5, shots: 27, boardSeed: 138, queueSeed: 237 },
  { id: 'bs_9_3', difficulty: 9, name: '微风草地', goal: 'limited', goalCount: 0, iceCount: 0, bombCount: 1, rainbowCount: 0, specialSeed: 0, rows: 4, colors: 5, shots: 27, boardSeed: 939, queueSeed: 1038 },
  { id: 'bs_10_1', difficulty: 10, name: '糖果森林', goal: 'stars', goalCount: 3, iceCount: 0, bombCount: 1, rainbowCount: 0, specialSeed: 0, rows: 4, colors: 5, shots: 26, boardSeed: 1087, queueSeed: 1186 },
  { id: 'bs_10_2', difficulty: 10, name: '云朵滑梯', goal: 'clear', goalCount: 0, iceCount: 0, bombCount: 1, rainbowCount: 0, specialSeed: 0, rows: 4, colors: 5, shots: 26, boardSeed: 1111, queueSeed: 1210 },
  { id: 'bs_10_3', difficulty: 10, name: '微风草地', goal: 'rescue', goalCount: 2, iceCount: 0, bombCount: 1, rainbowCount: 0, specialSeed: 0, rows: 4, colors: 5, shots: 26, boardSeed: 1264, queueSeed: 1363 },

  { id: 'bs_11_1', difficulty: 11, name: '星星森林', goal: 'limited', goalCount: 0, iceCount: 0, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 5, colors: 5, shots: 30, boardSeed: 3951, queueSeed: 4050 },
  { id: 'bs_11_2', difficulty: 11, name: '泡泡花园', goal: 'stars', goalCount: 3, iceCount: 0, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 5, colors: 5, shots: 30, boardSeed: 5747, queueSeed: 5846 },
  { id: 'bs_11_3', difficulty: 11, name: '小恐龙蛋', goal: 'clear', goalCount: 0, iceCount: 0, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 5, colors: 5, shots: 30, boardSeed: 6808, queueSeed: 6907 },
  { id: 'bs_12_1', difficulty: 12, name: '星星森林', goal: 'rescue', goalCount: 3, iceCount: 0, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 5, colors: 5, shots: 29, boardSeed: 7082, queueSeed: 7181 },
  { id: 'bs_12_2', difficulty: 12, name: '泡泡花园', goal: 'limited', goalCount: 0, iceCount: 0, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 5, colors: 5, shots: 29, boardSeed: 7327, queueSeed: 7426 },
  { id: 'bs_12_3', difficulty: 12, name: '小恐龙蛋', goal: 'stars', goalCount: 3, iceCount: 0, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 5, colors: 5, shots: 29, boardSeed: 8076, queueSeed: 8175 },

  { id: 'bs_13_1', difficulty: 13, name: '彩虹果园', goal: 'clear', goalCount: 0, iceCount: 0, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 5, colors: 6, shots: 34, boardSeed: 364, queueSeed: 463 },
  { id: 'bs_13_2', difficulty: 13, name: '泡泡小镇', goal: 'rescue', goalCount: 3, iceCount: 0, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 5, colors: 6, shots: 34, boardSeed: 562, queueSeed: 661 },
  { id: 'bs_13_3', difficulty: 13, name: '云朵城堡', goal: 'limited', goalCount: 0, iceCount: 0, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 5, colors: 6, shots: 34, boardSeed: 1077, queueSeed: 1176 },
  { id: 'bs_14_1', difficulty: 14, name: '彩虹果园', goal: 'stars', goalCount: 3, iceCount: 0, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 5, colors: 6, shots: 33, boardSeed: 1441, queueSeed: 1540 },
  { id: 'bs_14_2', difficulty: 14, name: '泡泡小镇', goal: 'clear', goalCount: 0, iceCount: 0, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 5, colors: 6, shots: 33, boardSeed: 1901, queueSeed: 2000 },
  { id: 'bs_14_3', difficulty: 14, name: '云朵城堡', goal: 'rescue', goalCount: 3, iceCount: 0, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 5, colors: 6, shots: 33, boardSeed: 2600, queueSeed: 2699 },

  { id: 'bs_15_1', difficulty: 15, name: '糖果星球', goal: 'limited', goalCount: 0, iceCount: 0, bombCount: 0, rainbowCount: 0, specialSeed: 0, rows: 5, colors: 7, shots: 38, boardSeed: 18, queueSeed: 117 },
  { id: 'bs_15_2', difficulty: 15, name: '泡泡海洋', goal: 'stars', goalCount: 3, iceCount: 0, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 5, colors: 7, shots: 38, boardSeed: 225, queueSeed: 324 },
  { id: 'bs_15_3', difficulty: 15, name: '太阳花田', goal: 'clear', goalCount: 0, iceCount: 0, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 5, colors: 7, shots: 38, boardSeed: 444, queueSeed: 543 },
  { id: 'bs_16_1', difficulty: 16, name: '糖果星球', goal: 'rescue', goalCount: 3, iceCount: 1, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 5, colors: 7, shots: 37, boardSeed: 785, queueSeed: 884 },
  { id: 'bs_16_2', difficulty: 16, name: '泡泡海洋', goal: 'limited', goalCount: 0, iceCount: 1, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 5, colors: 7, shots: 37, boardSeed: 814, queueSeed: 913 },
  { id: 'bs_16_3', difficulty: 16, name: '太阳花田', goal: 'stars', goalCount: 3, iceCount: 1, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 5, colors: 7, shots: 37, boardSeed: 815, queueSeed: 914 },

  { id: 'bs_17_1', difficulty: 17, name: '泡泡银河', goal: 'clear', goalCount: 0, iceCount: 1, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 6, colors: 7, shots: 44, boardSeed: 152, queueSeed: 251 },
  { id: 'bs_17_2', difficulty: 17, name: '魔法云堡', goal: 'rescue', goalCount: 3, iceCount: 1, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 6, colors: 7, shots: 44, boardSeed: 632, queueSeed: 731 },
  { id: 'bs_17_3', difficulty: 17, name: '彩虹天空', goal: 'limited', goalCount: 0, iceCount: 0, bombCount: 0, rainbowCount: 0, specialSeed: 0, rows: 6, colors: 7, shots: 44, boardSeed: 1371, queueSeed: 1470 },
  { id: 'bs_18_1', difficulty: 18, name: '泡泡银河', goal: 'stars', goalCount: 3, iceCount: 1, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 6, colors: 7, shots: 43, boardSeed: 3776, queueSeed: 3875 },
  { id: 'bs_18_2', difficulty: 18, name: '魔法云堡', goal: 'clear', goalCount: 0, iceCount: 1, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 6, colors: 7, shots: 43, boardSeed: 3954, queueSeed: 4053 },
  { id: 'bs_18_3', difficulty: 18, name: '彩虹天空', goal: 'rescue', goalCount: 3, iceCount: 1, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 6, colors: 7, shots: 43, boardSeed: 3984, queueSeed: 4083 },

  { id: 'bs_19_1', difficulty: 19, name: '泡泡终极塔', goal: 'limited', goalCount: 0, iceCount: 1, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 5, colors: 8, shots: 44, boardSeed: 14, queueSeed: 113 },
  { id: 'bs_19_2', difficulty: 19, name: '七彩星空', goal: 'stars', goalCount: 3, iceCount: 1, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 5, colors: 8, shots: 44, boardSeed: 115, queueSeed: 214 },
  { id: 'bs_19_3', difficulty: 19, name: '泡泡大魔王', goal: 'clear', goalCount: 0, iceCount: 1, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 5, colors: 8, shots: 44, boardSeed: 143, queueSeed: 242 },
  { id: 'bs_20_1', difficulty: 20, name: '泡泡终极塔', goal: 'rescue', goalCount: 3, iceCount: 1, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 5, colors: 8, shots: 43, boardSeed: 150, queueSeed: 249 },
  { id: 'bs_20_2', difficulty: 20, name: '七彩星空', goal: 'limited', goalCount: 0, iceCount: 0, bombCount: 0, rainbowCount: 0, specialSeed: 0, rows: 5, colors: 8, shots: 43, boardSeed: 382, queueSeed: 481 },
  { id: 'bs_20_3', difficulty: 20, name: '泡泡大魔王', goal: 'stars', goalCount: 3, iceCount: 1, bombCount: 1, rainbowCount: 1, specialSeed: 0, rows: 5, colors: 8, shots: 43, boardSeed: 531, queueSeed: 630 },
]

/** 某个难度下的全部关卡（永远返回原数组里的题目，不复制大对象） */
export function levelsOfBubbleDifficulty(difficulty: number): BubbleLevelSpec[] {
  const out: BubbleLevelSpec[] = []
  for (let i = 0; i < BUBBLE_SHOOTER_LEVELS.length; i++) {
    if (BUBBLE_SHOOTER_LEVELS[i].difficulty === difficulty) {
      out.push(BUBBLE_SHOOTER_LEVELS[i])
    }
  }
  return out
}

/** 按 id 查关卡；找不到返回 null，由调用方回退到难度第一关 */
export function findBubbleLevel(id: string): BubbleLevelSpec | null {
  for (let i = 0; i < BUBBLE_SHOOTER_LEVELS.length; i++) {
    if (BUBBLE_SHOOTER_LEVELS[i].id === id) {
      return BUBBLE_SHOOTER_LEVELS[i]
    }
  }
  return null
}