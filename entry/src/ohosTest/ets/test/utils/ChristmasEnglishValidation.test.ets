import { describe, it, expect } from '@ohos/hypium'
import { CHRISTMAS_WORD_IDS, resolveChristmasEnglishView, validateChristmasEnglishArgs } from '../../../../main/ets/utils/ChristmasEnglishValidation'

/**
 * ChristmasEnglishValidation 单元测试（christmas_english 3D 圣诞村英语探索, 2026-11-21）
 *
 * 纯逻辑层不依赖 rawfile / Web 容器，可直接跑。
 * CLI: .superpowers/harness/run-test.sh <this file> entry/src/main/ets/utils/ChristmasEnglishValidation.ets
 */

export default function christmasEnglishValidationTest() {
  describe('validateChristmasEnglishArgs', () => {
    it('accepts minimal valid args', 0, () => {
      const r = validateChristmasEnglishArgs('{"skill_key":"english_vocab"}')
      expect(r.ok).assertTrue()
      expect(r.focus).assertEqual('overview')
      expect(r.words.length).assertEqual(0)
    })

    it('normalizes focus all to overview', 0, () => {
      const r = validateChristmasEnglishArgs('{"skill_key":"english_vocab","focus":"all"}')
      expect(r.ok).assertTrue()
      expect(r.focus).assertEqual('overview')
    })

    it('rejects invalid focus and names the legal values', 0, () => {
      const r = validateChristmasEnglishArgs('{"skill_key":"english_vocab","focus":"north_pole_zone"}')
      expect(r.ok).assertFalse()
      expect(r.error.indexOf('lights_zone') >= 0).assertTrue()
    })

    it('dedupes repeated words', 0, () => {
      const r = validateChristmasEnglishArgs('{"skill_key":"english_vocab","words":["santa","santa","reindeer"]}')
      expect(r.ok).assertTrue()
      expect(r.words.length).assertEqual(2)
      expect(r.words[0]).assertEqual('santa')
      expect(r.words[1]).assertEqual('reindeer')
    })

    it('rejects more than 8 words', 0, () => {
      const r = validateChristmasEnglishArgs(
        '{"skill_key":"english_vocab","words":["santa","reindeer","present","sleigh","sled","snowman","christmas_tree","lamp_post","mailbox"]}')
      expect(r.ok).assertFalse()
    })

    it('rejects an unknown word id', 0, () => {
      const r = validateChristmasEnglishArgs('{"skill_key":"english_vocab","words":["unicorn"]}')
      expect(r.ok).assertFalse()
      expect(r.error.indexOf('unicorn') >= 0).assertTrue()
    })

    it('rejects non-object JSON documents', 0, () => {
      const r = validateChristmasEnglishArgs('null')
      expect(r.ok).assertFalse()
    })

    it('trims skill_key and rejects a different dimension', 0, () => {
      const ok = validateChristmasEnglishArgs('{"skill_key":" english_vocab "}')
      expect(ok.ok).assertTrue()
      const bad = validateChristmasEnglishArgs('{"skill_key":"math_counting"}')
      expect(bad.ok).assertFalse()
    })

    it('keeps the 33-word catalog unique', 0, () => {
      expect(CHRISTMAS_WORD_IDS.length).assertEqual(33)
      const seen: string[] = []
      for (let i = 0; i < CHRISTMAS_WORD_IDS.length; i++) {
        const id = CHRISTMAS_WORD_IDS[i]
        expect(seen.indexOf(id) < 0).assertTrue()
        seen.push(id)
      }
    })

    it('resolves camera views', 0, () => {
      expect(resolveChristmasEnglishView('lights_zone')).assertEqual('lights_zone')
      expect(resolveChristmasEnglishView('plaza_zone')).assertEqual('plaza_zone')
      expect(resolveChristmasEnglishView('tree_lot_zone')).assertEqual('tree_lot_zone')
      expect(resolveChristmasEnglishView('snow_play_zone')).assertEqual('snow_play_zone')
      expect(resolveChristmasEnglishView('')).assertEqual('overview')
      expect(resolveChristmasEnglishView('all')).assertEqual('overview')
      expect(resolveChristmasEnglishView('nonsense')).assertEqual('overview')
    })
  })
}
