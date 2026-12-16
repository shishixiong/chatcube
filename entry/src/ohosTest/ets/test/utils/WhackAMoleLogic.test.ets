import { describe, it, expect } from '@ohos/hypium'
import {
  WAM_HOLE_COUNT,
  WAM_HEDGEHOG_PENALTY,
  WAM_MYSTERY_SCORES,
  WAM_HAPPY_MULTIPLIER,
  WAM_LEVELS,
  WamWeights,
  clampWamDifficulty,
  comboBonusFor,
  computeWhackAMoleStars,
  getWamLevel,
  pickWamKind,
  wamKindDurationMs,
  wamMysteryScore
} from '../../../../main/ets/utils/WhackAMoleLogic'
import {
  validateWhackAMoleArgs,
  whackAMoleDifficultyLabel
} from '../../../../main/ets/utils/WhackAMoleValidation'
import { getActivityMeta, getBucketFromSummary, createEmptyTodayStarSummary } from '../../../../main/ets/models/StarEventModels'
import { buildWhackAMoleOpeningSpeech, buildWhackAMoleIntroSpeech } from '../../../../main/ets/utils/WhackAMoleSpeech'
import {
  WAM_CLOUD_BONUS_MS,
  WAM_CLOUD_MAX_PER_ROUND,
  WAM_CLOUD_DRIFT_MS,
  wamCloudFirstDelayMs,
  wamCloudGapMs
} from '../../../../main/ets/utils/WhackAMoleLogic'
import {
  WAM_LEADERBOARD_MAX_PER_DIFFICULTY,
  WamLeaderboardEntry,
  parseWhackAMoleLeaderboard,
  recordWhackAMoleScore,
  topWhackAMoleLeaderboard,
  highestScoreOf,
  whackAMoleMedal,
  filterWhackAMoleLeaderboardByDifficulty
} from '../../../../main/ets/utils/WhackAMoleLeaderboard'

function makeLeaderboardEntry(score: number, difficulty: number, createdAt: number,
  name: string = '小勇士', maxCombo: number = 0): WamLeaderboardEntry {
  return {
    name: name,
    score: score,
    difficulty: difficulty,
    maxCombo: maxCombo,
    date: '2026-12-15',
    createdAt: createdAt
  }
}

export default function whackAMoleLogicTest() {
  describe('WhackAMoleLogic', () => {
    it('has_perfect_wam_mystery_pool', 0, () => {
      expect(WAM_MYSTERY_SCORES.length).assertEqual(9)
      expect(WAM_MYSTERY_SCORES[0]).assertEqual(10)
      expect(WAM_HOLE_COUNT).assertEqual(9)
      expect(WAM_HAPPY_MULTIPLIER).assertEqual(2)
      expect(WAM_HEDGEHOG_PENALTY).assertEqual(10)
    })

    it('difficulty_clamps_to_1_3', 0, () => {
      expect(clampWamDifficulty(0)).assertEqual(1)
      expect(clampWamDifficulty(-5)).assertEqual(1)
      expect(clampWamDifficulty(1)).assertEqual(1)
      expect(clampWamDifficulty(2)).assertEqual(2)
      expect(clampWamDifficulty(3)).assertEqual(3)
      expect(clampWamDifficulty(9)).assertEqual(3)
      expect(clampWamDifficulty(2.9)).assertEqual(2)
      expect(getWamLevel(99).difficulty).assertEqual(3)
      expect(getWamLevel(0).difficulty).assertEqual(1)
    })

    it('weights_sum_to_one_for_every_level', 0, () => {
      for (let i = 0; i < WAM_LEVELS.length; i++) {
        const w = WAM_LEVELS[i].weights
        const sum = w.mole + w.golden + w.diamond + w.mystery + w.rainbow + w.hedgehog
        expect(Math.abs(sum - 1) < 0.0001).assertTrue()
      }
    })

    it('harder_levels_are_faster_and_higher_star_bar', 0, () => {
      expect(WAM_LEVELS[0].moleDurationMs > WAM_LEVELS[1].moleDurationMs).assertTrue()
      expect(WAM_LEVELS[1].moleDurationMs > WAM_LEVELS[2].moleDurationMs).assertTrue()
      expect(WAM_LEVELS[2].starThree > WAM_LEVELS[1].starThree).assertTrue()
      expect(WAM_LEVELS[1].starThree > WAM_LEVELS[0].starThree).assertTrue()
    })

    it('pick_wam_kind_covers_all_buckets_by_weight', 0, () => {
      const w = weightsOf()
      let mole = 0
      let golden = 0
      let diamond = 0
      let mystery = 0
      let rainbow = 0
      let hedgehog = 0
      const n = 2000
      for (let i = 0; i < n; i++) {
        const k = pickWamKind(w, (i + 0.5) / n)
        if (k === 'mole') {
          mole++
        } else if (k === 'golden') {
          golden++
        } else if (k === 'diamond') {
          diamond++
        } else if (k === 'mystery') {
          mystery++
        } else if (k === 'rainbow') {
          rainbow++
        } else {
          hedgehog++
        }
      }
      expect(mole).assertEqual(Math.round(w.mole * n))
      expect(golden).assertEqual(Math.round(w.golden * n))
      expect(rainbow).assertEqual(Math.round(w.rainbow * n))
      expect(hedgehog).assertEqual(Math.round(w.hedgehog * n))
      expect(diamond > 0 && mystery > 0).assertTrue()
    })

    it('pick_wam_kind_boundaries_are_monotonic', 0, () => {
      const w: WamWeights = { mole: 0.5, golden: 0.2, diamond: 0.1, mystery: 0.1, rainbow: 0.05, hedgehog: 0.05 }
      expect(pickWamKind(w, 0)).assertEqual('mole')
      expect(pickWamKind(w, 0.49)).assertEqual('mole')
      expect(pickWamKind(w, 0.51)).assertEqual('golden')
      expect(pickWamKind(w, 0.71)).assertEqual('diamond')
      expect(pickWamKind(w, 0.81)).assertEqual('mystery')
      expect(pickWamKind(w, 0.91)).assertEqual('rainbow')
      expect(pickWamKind(w, 0.99)).assertEqual('hedgehog')
    })

    it('mystery_score_uses_the_3_4_2_pool', 0, () => {
      let c10 = 0
      let c40 = 0
      let c80 = 0
      for (let i = 0; i < 900; i++) {
        const s = wamMysteryScore((i + 0.5) / 900)
        if (s === 10) {
          c10++
        } else if (s === 40) {
          c40++
        } else if (s === 80) {
          c80++
        }
      }
      expect(c10).assertEqual(300)
      expect(c40).assertEqual(400)
      expect(c80).assertEqual(200)
    })

    it('rare_kinds_shorter_than_normal_and_never_below_480', 0, () => {
      const lv3 = getWamLevel(3)
      expect(wamKindDurationMs(lv3, 'diamond') < wamKindDurationMs(lv3, 'mole')).assertTrue()
      for (let d = 1; d <= 3; d++) {
        const level = getWamLevel(d)
        expect(wamKindDurationMs(level, 'mole') >= 480).assertTrue()
        expect(wamKindDurationMs(level, 'golden') >= 480).assertTrue()
        expect(wamKindDurationMs(level, 'diamond') >= 480).assertTrue()
        expect(wamKindDurationMs(level, 'mystery') >= 480).assertTrue()
        expect(wamKindDurationMs(level, 'rainbow') >= 480).assertTrue()
        expect(wamKindDurationMs(level, 'hedgehog') >= 480).assertTrue()
      }
    })

    it('stars_baseline_1_and_rise_with_score', 0, () => {
      const lv1 = getWamLevel(1)
      expect(computeWhackAMoleStars(1, 0)).assertEqual(1)
      expect(computeWhackAMoleStars(1, lv1.starTwo - 1)).assertEqual(1)
      expect(computeWhackAMoleStars(1, lv1.starTwo)).assertEqual(2)
      expect(computeWhackAMoleStars(1, lv1.starThree - 1)).assertEqual(2)
      expect(computeWhackAMoleStars(1, lv1.starThree)).assertEqual(3)
      expect(computeWhackAMoleStars(1, 99999)).assertEqual(3)
    })

    it('stars_are_scaled_by_difficulty', 0, () => {
      // 同样 500 分：难度 1 是 2 星，难度 3 只有 1 星
      expect(computeWhackAMoleStars(1, 500)).assertEqual(2)
      expect(computeWhackAMoleStars(3, 500)).assertEqual(1)
    })

    it('combo_bonus_only_every_5_hits', 0, () => {
      expect(comboBonusFor(0)).assertEqual(0)
      expect(comboBonusFor(4)).assertEqual(0)
      expect(comboBonusFor(5)).assertEqual(10)
      expect(comboBonusFor(9)).assertEqual(0)
      expect(comboBonusFor(10)).assertEqual(20)
      expect(comboBonusFor(15)).assertEqual(30)
    })
  })

  describe('WhackAMoleValidation', () => {
    it('validates_difficulty_1_to_3', 0, () => {
      expect(validateWhackAMoleArgs('{"difficulty":1}').difficulty).assertEqual(1)
      expect(validateWhackAMoleArgs('{"difficulty":2}').difficulty).assertEqual(2)
      expect(validateWhackAMoleArgs('{"difficulty":3}').difficulty).assertEqual(3)
    })

    it('clamps_out_of_range_instead_of_failing', 0, () => {
      const low = validateWhackAMoleArgs('{"difficulty":0}')
      expect(low.ok).assertTrue()
      expect(low.difficulty).assertEqual(1)
      const high = validateWhackAMoleArgs('{"difficulty":99}')
      expect(high.ok).assertTrue()
      expect(high.difficulty).assertEqual(3)
    })

    it('missing_difficulty_defaults_to_1', 0, () => {
      const r = validateWhackAMoleArgs('{}')
      expect(r.ok).assertTrue()
      expect(r.difficulty).assertEqual(1)
    })

    it('rejects_broken_json_and_non_integer', 0, () => {
      expect(validateWhackAMoleArgs('not-json').ok).assertFalse()
      expect(validateWhackAMoleArgs('{"difficulty":1.5}').ok).assertFalse()
      expect(validateWhackAMoleArgs('{"difficulty":"2"}').ok).assertFalse()
    })

    it('difficulty_label_matches_schema_copy', 0, () => {
      expect(whackAMoleDifficultyLabel(1)).assertEqual('慢慢来 · 5-6 岁')
      expect(whackAMoleDifficultyLabel(2)).assertEqual('正常打 · 6-7 岁')
      expect(whackAMoleDifficultyLabel(3)).assertEqual('眼疾手快 · 7-8 岁')
      expect(whackAMoleDifficultyLabel(99)).assertEqual('眼疾手快 · 7-8 岁')
    })
  })

  describe('WhackAMoleSpeech', () => {
    it('opening_speech_mentions_level_seconds_and_happy_time', 0, () => {
      const s1 = buildWhackAMoleOpeningSpeech(1)
      expect(s1.length > 20).assertTrue()
      expect(s1.includes('慢慢来')).assertTrue()
      expect(s1.includes('40秒')).assertTrue()
      expect(s1.includes('小刺猬')).assertTrue()
      expect(s1.includes('彩虹地鼠')).assertTrue()
      const s3 = buildWhackAMoleOpeningSpeech(3)
      expect(s3.includes('眼疾手快')).assertTrue()
      expect(s3.includes('50秒')).assertTrue()
    })

    it('opening_speech_tracks_difficulty_and_never_empty', 0, () => {
      const outOfRange = buildWhackAMoleOpeningSpeech(99)
      expect(outOfRange.includes('眼疾手快')).assertTrue()
      const neg = buildWhackAMoleOpeningSpeech(-1)
      expect(neg.includes('慢慢来')).assertTrue()
      for (let d = 1; d <= 3; d++) {
        expect(buildWhackAMoleOpeningSpeech(d).trim().length > 0).assertTrue()
      }
    })

    it('intro_speech_is_short_and_names_the_level', 0, () => {
      const intro = buildWhackAMoleIntroSpeech(2)
      expect(intro.includes('开心打地鼠')).assertTrue()
      expect(intro.includes('正常打')).assertTrue()
      expect(intro.includes('小刺猬')).assertTrue()
      // 自动朗读只是引子: 比开场提示短
      expect(intro.length < buildWhackAMoleOpeningSpeech(2).length).assertTrue()
    })

    it('speech_never_leaks_hole_positions', 0, () => {
      // 洞位每局随机，任何语音文案都不该出现「第几行/第几个洞」之类的具体位置
      const all: string[] = [buildWhackAMoleOpeningSpeech(1), buildWhackAMoleIntroSpeech(1)]
      for (let i = 0; i < all.length; i++) {
        expect(all[i].includes('第')).assertFalse()
        expect(all[i].includes('洞')).assertFalse()
      }
    })
  })

  describe('WhackAMoleCloud', () => {
    it('cloud_constants_are_sane', 0, () => {
      expect(WAM_CLOUD_BONUS_MS).assertEqual(5000)
      expect(WAM_CLOUD_MAX_PER_ROUND).assertEqual(3)
      expect(WAM_CLOUD_DRIFT_MS).assertEqual(8000)
    })

    it('cloud_delay_clamps_to_range', 0, () => {
      expect(wamCloudFirstDelayMs(0)).assertEqual(3500)
      expect(wamCloudFirstDelayMs(1)).assertEqual(5500)
      expect(wamCloudFirstDelayMs(-5)).assertEqual(3500)
      expect(wamCloudFirstDelayMs(99)).assertEqual(5500)
      expect(wamCloudGapMs(0)).assertEqual(4500)
      expect(wamCloudGapMs(1)).assertEqual(8000)
      expect(wamCloudGapMs(-1)).assertEqual(4500)
      expect(wamCloudGapMs(2)).assertEqual(8000)
    })
  })

  describe('WhackAMoleLeaderboard', () => {
    it('parse_rejects_dirty_data_without_throwing', 0, () => {
      expect(parseWhackAMoleLeaderboard('').length).assertEqual(0)
      expect(parseWhackAMoleLeaderboard('not-json').length).assertEqual(0)
      expect(parseWhackAMoleLeaderboard('{"a":1}').length).assertEqual(0)
      // 坏条目丢弃，好条目保留
      const list = parseWhackAMoleLeaderboard('[{"score":120,"difficulty":1},{"score":"bad"},null,{"score":-1,"difficulty":1},{"name":"豆豆","score":300,"difficulty":2,"maxCombo":6,"date":"2026-12-15","createdAt":1000}]')
      expect(list.length).assertEqual(2)
      expect(list[0].name).assertEqual('小勇士')
      expect(list[1].name).assertEqual('豆豆')
      expect(list[1].score).assertEqual(300)
    })

    it('records_new_score_and_ranks_correctly', 0, () => {
      let entries: WamLeaderboardEntry[] = []
      let r = recordWhackAMoleScore(entries, makeLeaderboardEntry(400, 1, 1000, '小勇士', 8))
      entries = r.entries
      expect(r.rank).assertEqual(1)
      expect(r.isNewBest).assertTrue()
      r = recordWhackAMoleScore(entries, makeLeaderboardEntry(300, 1, 2000, '小勇士', 5))
      entries = r.entries
      expect(r.rank).assertEqual(2)
      expect(r.isNewBest).assertFalse()
      r = recordWhackAMoleScore(entries, makeLeaderboardEntry(500, 1, 3000, '小勇士', 9))
      entries = r.entries
      expect(r.rank).assertEqual(1)
      expect(r.isNewBest).assertTrue()
      expect(highestScoreOf(entries, 1)).assertEqual(500)
    })

    it('keeps_top_5_per_difficulty_only', 0, () => {
      let entries: WamLeaderboardEntry[] = []
      const scores: number[] = [400, 300, 200, 100, 50, 10]
      for (let i = 0; i < scores.length; i++) {
        entries = recordWhackAMoleScore(entries, makeLeaderboardEntry(scores[i], 1, 1000 + i * 1000)).entries
      }
      const top = topWhackAMoleLeaderboard(entries, 1)
      expect(top.length).assertEqual(WAM_LEADERBOARD_MAX_PER_DIFFICULTY)
      expect(top.length).assertEqual(5)
      expect(top[0].score).assertEqual(400)
      expect(top[4].score).assertEqual(50)
    })

    it('difficulties_are_isolated', 0, () => {
      let entries: WamLeaderboardEntry[] = []
      entries = recordWhackAMoleScore(entries, makeLeaderboardEntry(900, 3, 1000)).entries
      entries = recordWhackAMoleScore(entries, makeLeaderboardEntry(100, 1, 2000)).entries
      expect(topWhackAMoleLeaderboard(entries, 3).length).assertEqual(1)
      expect(topWhackAMoleLeaderboard(entries, 1).length).assertEqual(1)
      expect(topWhackAMoleLeaderboard(entries, 2).length).assertEqual(0)
      expect(filterWhackAMoleLeaderboardByDifficulty(entries, 3)[0].score).assertEqual(900)
    })

    it('duplicate_same_second_is_idempotent', 0, () => {
      let entries: WamLeaderboardEntry[] = []
      entries = recordWhackAMoleScore(entries, makeLeaderboardEntry(500, 1, 1000)).entries
      const before = entries.length
      const r = recordWhackAMoleScore(entries, makeLeaderboardEntry(500, 1, 1500))
      expect(r.entries.length).assertEqual(before)
      expect(r.rank).assertEqual(1)
    })

    it('zero_score_never_enters_leaderboard', 0, () => {
      const r = recordWhackAMoleScore([], makeLeaderboardEntry(0, 1, 1000))
      expect(r.rank).assertEqual(-1)
      expect(r.isNewBest).assertFalse()
      expect(r.entries.length).assertEqual(0)
    })

    it('empty_leaderboard_highest_is_minus_one', 0, () => {
      expect(highestScoreOf([], 2)).assertEqual(-1)
    })

    it('medal_labels_follow_reference_page', 0, () => {
      expect(whackAMoleMedal(1)).assertEqual('🥇')
      expect(whackAMoleMedal(2)).assertEqual('🥈')
      expect(whackAMoleMedal(3)).assertEqual('🥉')
      expect(whackAMoleMedal(4)).assertEqual('4.')
      expect(whackAMoleMedal(0)).assertEqual('-')
    })
  })

  describe('WhackAMoleStarEventMeta', () => {
    it('meta_and_bucket_are_wired_without_fallthrough', 0, () => {
      const meta = getActivityMeta('whack_a_mole')
      expect(meta.longLabel).assertEqual('开心打地鼠')
      expect(meta.unit).assertEqual('局')
      expect(meta.emoji.length > 0).assertTrue()
      const summary = createEmptyTodayStarSummary()
      const bucket = getBucketFromSummary(summary, 'whack_a_mole')
      expect(bucket.count).assertEqual(0)
      expect(bucket.stars).assertEqual(0)
      // 不能与 fallthrough 的 number_puzzle 共用同一个桶（防静默回落）
      expect(bucket === summary.byType.number_puzzle).assertFalse()
    })
  })
}

function weightsOf(): WamWeights {
  return WAM_LEVELS[0].weights
}
