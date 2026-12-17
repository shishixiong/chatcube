/**
 * BubbleShooterLevels - 泡泡龙关卡表
 *
 * 关卡是「预生成 + 固定种子」的：同一个 seed 永远得到同一张初始盘面与同一串
 * 待发射颜色。这让 5-9 岁的孩子可以重玩同一关、把上一次没想明白的地方再试一次，
 * 也让老师能针对某一关讲策略。
 *
 * 盘面参数按年龄递增：
 *   1 入门 · 5 岁      2 行 3 色 16 发
 *   2 简单 · 5-6 岁    3 行 3 色 20 发
 *   3 进阶 · 7-8 岁    4 行 4 色 28 发
 *   4 挑战 · 8-9 岁    5 行 4 色 34 发
 *
 * 每个 seed 都经过离线验证：
 *   1) 初始盘面不存在「已经连成 3 个」的同色块（否则孩子会问「为什么它们不消」）；
 *   2) 每种颜色至少有一个可打的同色对；
 *   3) 用卡片里的「小提示」策略（72 个候选角度里选当枪最优）能在泡泡弹用完前清盘。
 * queueSeed 固定为 boardSeed + 99，与离线验证保持一致。
 */

export interface BubbleLevelSpec {
  id: string
  difficulty: number
  name: string
  /** 初始行数；棋盘之后可以向下生长，超出危险线判负 */
  rows: number
  /** 本关使用前 N 种颜色 */
  colors: number
  /** 本关泡泡弹总数 */
  shots: number
  boardSeed: number
  queueSeed: number
}

export const BUBBLE_SHOOTER_LEVELS: BubbleLevelSpec[] = [
  // ── 1 入门 · 5 岁 ──────────────────────────────────────────────
  { id: 'bs_1_1', difficulty: 1, name: '小小云朵', rows: 2, colors: 3, shots: 16, boardSeed: 54, queueSeed: 153 },
  { id: 'bs_1_2', difficulty: 1, name: '彩色糖果', rows: 2, colors: 3, shots: 16, boardSeed: 99, queueSeed: 198 },
  { id: 'bs_1_3', difficulty: 1, name: '泡泡小船', rows: 2, colors: 3, shots: 16, boardSeed: 130, queueSeed: 229 },

  // ── 2 简单 · 5-6 岁 ────────────────────────────────────────────
  { id: 'bs_2_1', difficulty: 2, name: '彩虹小路', rows: 3, colors: 3, shots: 20, boardSeed: 12695, queueSeed: 12794 },
  { id: 'bs_2_2', difficulty: 2, name: '云朵小山', rows: 3, colors: 3, shots: 20, boardSeed: 14372, queueSeed: 14471 },
  { id: 'bs_2_3', difficulty: 2, name: '星星池塘', rows: 3, colors: 3, shots: 20, boardSeed: 18802, queueSeed: 18901 },

  // ── 3 进阶 · 7-8 岁 ────────────────────────────────────────────
  { id: 'bs_3_1', difficulty: 3, name: '四色花园', rows: 4, colors: 4, shots: 28, boardSeed: 1468, queueSeed: 1567 },
  { id: 'bs_3_2', difficulty: 3, name: '叠叠高塔', rows: 4, colors: 4, shots: 28, boardSeed: 3565, queueSeed: 3664 },
  { id: 'bs_3_3', difficulty: 3, name: '泡泡城堡', rows: 4, colors: 4, shots: 28, boardSeed: 6358, queueSeed: 6457 },

  // ── 4 挑战 · 8-9 岁 ────────────────────────────────────────────
  { id: 'bs_4_1', difficulty: 4, name: '泡泡大山', rows: 5, colors: 4, shots: 34, boardSeed: 14999, queueSeed: 15098 },
  { id: 'bs_4_2', difficulty: 4, name: '彩虹迷宫', rows: 5, colors: 4, shots: 34, boardSeed: 39626, queueSeed: 39725 },
  { id: 'bs_4_3', difficulty: 4, name: '云上王国', rows: 5, colors: 4, shots: 34, boardSeed: 56188, queueSeed: 56287 }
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
