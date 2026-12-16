/**
 * WhackAMoleLogic - 开心打地鼠的纯逻辑层
 *
 * 参考 ~/mygame/dishu/打地鼠.html 的机制（3×3 洞、时限计分、连击奖励、
 * 黄金/钻石/盲盒地鼠、踩到扣分物），按 5-8 岁儿童重新做了难度与安全性裁剪：
 * - 参考里的「地雷」改为「小刺猬」：不爆炸、不吓人，只是不能点（点错 -10 分 + 连击清零）
 * - 新增「彩虹地鼠」作为欢乐元素：打中触发「欢乐时间」——限时双倍得分 + 加时 3 秒 + 彩带
 * - 难度 3 档（1=慢慢来 5-6 岁，2=正常打 6-7 岁，3=眼疾手快 7-8 岁）
 * - 星星按得分分档：只要完整玩完一局保底 1 星，得分越高 1-3 星
 *
 * 全部纯函数 / 纯数据，无 UI 依赖，可单测（镜像 MusicEarLogic / ChainFactoryLogic）。
 */

/** 洞里可能冒出来的东西；'none' 表示空 */
export type WamHoleKind = 'none' | 'mole' | 'golden' | 'diamond' | 'mystery' | 'rainbow' | 'hedgehog'

export interface WamWeights {
  mole: number
  golden: number
  diamond: number
  mystery: number
  rainbow: number
  hedgehog: number
}

export interface WamLevel {
  difficulty: number
  name: string
  ageLabel: string
  /** 单局时长（毫秒） */
  gameTimeMs: number
  /** 普通地鼠停留时长（毫秒），稀有地鼠按比例缩短 */
  moleDurationMs: number
  /** 相邻两次冒头的最短/最长间隔（毫秒） */
  minIntervalMs: number
  maxIntervalMs: number
  /** 场上最多同时冒头几只（不含已打中的） */
  maxActive: number
  /** 冒头种类的权重（总和 1） */
  weights: WamWeights
  /** 拿 2 星 / 3 星所需得分 */
  starTwo: number
  starThree: number
}

export const WAM_HOLE_COUNT: number = 9
export const WAM_MOLE_SCORE: number = 10
export const WAM_GOLDEN_SCORE: number = 30
export const WAM_DIAMOND_SCORE: number = 50
export const WAM_RAINBOW_SCORE: number = 20
export const WAM_HEDGEHOG_PENALTY: number = 10
export const WAM_COMBO_TARGET: number = 5

/** 欢乐时间：彩虹地鼠触发，持续 6 秒双倍得分 + 立即加时 3 秒 */
export const WAM_HAPPY_TIME_MS: number = 6000
export const WAM_HAPPY_TIME_BONUS_MS: number = 3000
export const WAM_HAPPY_MULTIPLIER: number = 2

/** 盲盒地鼠分池：10 / 40 / 80 三档（比例 3:4:2，与原原型 3:4:2 同构） */
export const WAM_MYSTERY_SCORES: number[] = [10, 10, 10, 40, 40, 40, 40, 80, 80]

/** 稀有地鼠停留时长系数（相对普通地鼠） */
const KIND_DURATION_FACTOR: WamWeights = {
  mole: 1,
  golden: 0.72,
  diamond: 0.58,
  mystery: 0.75,
  rainbow: 0.66,
  hedgehog: 0.9
}

export const WAM_LEVELS: WamLevel[] = [
  {
    difficulty: 1,
    name: '慢慢来',
    ageLabel: '5-6 岁',
    gameTimeMs: 40000,
    moleDurationMs: 1800,
    minIntervalMs: 900,
    maxIntervalMs: 1600,
    maxActive: 2,
    weights: { mole: 0.60, golden: 0.13, diamond: 0.07, mystery: 0.08, rainbow: 0.08, hedgehog: 0.04 },
    starTwo: 400,
    starThree: 850
  },
  {
    difficulty: 2,
    name: '正常打',
    ageLabel: '6-7 岁',
    gameTimeMs: 45000,
    moleDurationMs: 1450,
    minIntervalMs: 750,
    maxIntervalMs: 1350,
    maxActive: 3,
    weights: { mole: 0.56, golden: 0.14, diamond: 0.08, mystery: 0.08, rainbow: 0.07, hedgehog: 0.07 },
    starTwo: 600,
    starThree: 1250
  },
  {
    difficulty: 3,
    name: '眼疾手快',
    ageLabel: '7-8 岁',
    gameTimeMs: 50000,
    moleDurationMs: 1100,
    minIntervalMs: 600,
    maxIntervalMs: 1100,
    maxActive: 3,
    weights: { mole: 0.52, golden: 0.15, diamond: 0.09, mystery: 0.08, rainbow: 0.07, hedgehog: 0.09 },
    starTwo: 800,
    starThree: 1700
  }
]

export function clampWamDifficulty(raw: number): number {
  let d = Math.floor(raw)
  if (!Number.isFinite(d)) {
    d = 1
  }
  if (d < 1) {
    return 1
  }
  if (d > 3) {
    return 3
  }
  return d
}

export function getWamLevel(difficulty: number): WamLevel {
  return WAM_LEVELS[clampWamDifficulty(difficulty) - 1]
}

/** 按权重随机抽一个冒头种类；r ∈ [0,1) */
export function pickWamKind(weights: WamWeights, r: number): WamHoleKind {
  let x = r
  if (x < 0) {
    x = 0
  }
  if (x >= 1) {
    x = 0.9999
  }
  let acc = weights.mole
  if (x < acc) {
    return 'mole'
  }
  acc += weights.golden
  if (x < acc) {
    return 'golden'
  }
  acc += weights.diamond
  if (x < acc) {
    return 'diamond'
  }
  acc += weights.mystery
  if (x < acc) {
    return 'mystery'
  }
  acc += weights.rainbow
  if (x < acc) {
    return 'rainbow'
  }
  return 'hedgehog'
}

/** 盲盒地鼠开奖；r ∈ [0,1) */
export function wamMysteryScore(r: number): number {
  let x = r
  if (x < 0) {
    x = 0
  }
  if (x >= 1) {
    x = 0.9999
  }
  const idx = Math.floor(x * WAM_MYSTERY_SCORES.length)
  return WAM_MYSTERY_SCORES[idx]
}

/** 某种地鼠的停留时长（毫秒），带 480ms 下限防止难度 3 的钻石鼠快到看不清 */
export function wamKindDurationMs(level: WamLevel, kind: WamHoleKind): number {
  let factor = 1
  if (kind === 'golden') {
    factor = KIND_DURATION_FACTOR.golden
  } else if (kind === 'diamond') {
    factor = KIND_DURATION_FACTOR.diamond
  } else if (kind === 'mystery') {
    factor = KIND_DURATION_FACTOR.mystery
  } else if (kind === 'rainbow') {
    factor = KIND_DURATION_FACTOR.rainbow
  } else if (kind === 'hedgehog') {
    factor = KIND_DURATION_FACTOR.hedgehog
  }
  return Math.max(480, Math.round(level.moleDurationMs * factor))
}

/**
 * 飘落云朵：参考页的 +5s 云朵，每局最多 3 朵，从左飘到右（8 秒），
 * 点中立即加时 5 秒。与彩虹地鼠的「欢乐时间」是两条独立的加时线：
 * 彩虹地鼠是「打中才触发双倍+加时」，云朵是「看到就能点、只加时间」。
 */
function clamp01(v: number): number {
  if (v < 0) {
    return 0
  }
  if (v > 1) {
    return 1
  }
  return v
}

export const WAM_CLOUD_BONUS_MS: number = 5000
export const WAM_CLOUD_MAX_PER_ROUND: number = 3
export const WAM_CLOUD_DRIFT_MS: number = 8000

/** 第一朵云在开局后 3.5-5.5 秒出现（r ∈ [0,1)，给孩子先熟悉 9 个洞的时间） */
export function wamCloudFirstDelayMs(r: number): number {
  return Math.round(3500 + clamp01(r) * 2000)
}

/** 两朵云之间的间隔 4.5-8 秒（r ∈ [0,1)） */
export function wamCloudGapMs(r: number): number {
  return Math.round(4500 + clamp01(r) * 3500)
}

/**
 * 星星：完整玩完一局（completed=true 由调用方判断）保底 1 星，
 * 得分达到二档 2 星、达到三档 3 星。未玩完返回 0。
 * 与 StarRewardService.computeStars('whack_a_mole') 同源，避免两处漂移。
 */
export function computeWhackAMoleStars(difficulty: number, score: number): number {
  const level = getWamLevel(difficulty)
  const s = score > 0 ? score : 0
  if (s >= level.starThree) {
    return 3
  }
  if (s >= level.starTwo) {
    return 2
  }
  return 1
}

/** 连击奖励：每打满 WAM_COMBO_TARGET 连击，额外奖励 (combo / 5) * 10 分 */
export function comboBonusFor(combo: number): number {
  if (combo <= 0 || combo % WAM_COMBO_TARGET !== 0) {
    return 0
  }
  return Math.floor(combo / WAM_COMBO_TARGET) * 10
}
