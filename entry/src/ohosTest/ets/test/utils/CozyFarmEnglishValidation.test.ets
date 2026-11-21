import { describe, it, expect } from '@ohos/hypium'
import { COZY_FARM_WORD_IDS, resolveCozyFarmEnglishView, validateCozyFarmEnglishArgs } from '../../../../main/ets/utils/CozyFarmEnglishValidation'

/**
 * CozyFarmEnglishValidation 单元测试（cozy_farm_english 暖阳农场 3D 英语探索, 2026-11-20）
 *
 * 纯逻辑层不依赖 rawfile / Web 容器，可直接跑。
 * CLI: .superpowers/harness/run-test.sh <this file> entry/src/main/ets/utils/CozyFarmEnglishValidation.ets
 */

export default function cozyFarmEnglishValidationTest() {
  describe('validateCozyFarmEnglishArgs', () => {
    it('accepts minimal valid args', 0, () => {
      const r = validateCozyFarmEnglishArgs('{"skill_key":"english_vocab"}')
      expect(r.ok).assertTrue()
      expect(r.focus).assertEqual('overview')
      expect(r.words.length).assertEqual(0)
    })

    it('normalizes focus all to overview', 0, () => {
      const r = validateCozyFarmEnglishArgs('{"skill_key":"english_vocab","focus":"all"}')
      expect(r.ok).assertTrue()
      expect(r.focus).assertEqual('overview')
    })

    it('accepts every zone focus', 0, () => {
      expect(validateCozyFarmEnglishArgs('{"skill_key":"english_vocab","focus":"farmhouse_zone"}').ok).assertTrue()
      expect(validateCozyFarmEnglishArgs('{"skill_key":"english_vocab","focus":"barn_zone"}').ok).assertTrue()
      expect(validateCozyFarmEnglishArgs('{"skill_key":"english_vocab","focus":"field_zone"}').ok).assertTrue()
      expect(validateCozyFarmEnglishArgs('{"skill_key":"english_vocab","focus":"garden_zone"}').ok).assertTrue()
    })

    it('rejects invalid focus', 0, () => {
      const r = validateCozyFarmEnglishArgs('{"skill_key":"english_vocab","focus":"orchard_pond_zone"}')
      expect(r.ok).assertFalse()
      expect(r.error.length > 0).assertTrue()
    })

    it('dedupes repeated words', 0, () => {
      const r = validateCozyFarmEnglishArgs('{"skill_key":"english_vocab","words":["beehive","beehive","scarecrow"]}')
      expect(r.ok).assertTrue()
      expect(r.words.length).assertEqual(2)
      expect(r.words[0]).assertEqual('beehive')
      expect(r.words[1]).assertEqual('scarecrow')
    })

    it('rejects more than 8 words', 0, () => {
      const r = validateCozyFarmEnglishArgs(
        '{"skill_key":"english_vocab","words":["beehive","scarecrow","windpump","milk_churn","clothes_line","compost","barn","greenhouse","farm_stand"]}')
      expect(r.ok).assertFalse()
    })

    it('rejects a word that belongs to the sunny farm only', 0, () => {
      const r = validateCozyFarmEnglishArgs('{"skill_key":"english_vocab","words":["horse"]}')
      expect(r.ok).assertFalse()
      expect(r.error.indexOf('horse') >= 0).assertTrue()
    })

    it('rejects non-object JSON documents', 0, () => {
      expect(validateCozyFarmEnglishArgs('null').ok).assertFalse()
      expect(validateCozyFarmEnglishArgs('[]').ok).assertFalse()
      expect(validateCozyFarmEnglishArgs('123').ok).assertFalse()
    })

    it('trims skill_key and rejects a different dimension', 0, () => {
      const ok = validateCozyFarmEnglishArgs('{"skill_key":" english_vocab "}')
      expect(ok.ok).assertTrue()
      const bad = validateCozyFarmEnglishArgs('{"skill_key":"math_counting"}')
      expect(bad.ok).assertFalse()
    })

    it('keeps the 55-word catalog unique', 0, () => {
      expect(COZY_FARM_WORD_IDS.length).assertEqual(55)
      const seen: string[] = []
      for (let i = 0; i < COZY_FARM_WORD_IDS.length; i++) {
        const id = COZY_FARM_WORD_IDS[i]
        expect(seen.indexOf(id) < 0).assertTrue()
        seen.push(id)
      }
    })

    it('resolves camera views', 0, () => {
      expect(resolveCozyFarmEnglishView('barn_zone')).assertEqual('barn_zone')
      expect(resolveCozyFarmEnglishView('garden_zone')).assertEqual('garden_zone')
      expect(resolveCozyFarmEnglishView('')).assertEqual('overview')
      expect(resolveCozyFarmEnglishView('all')).assertEqual('overview')
      expect(resolveCozyFarmEnglishView('nonsense')).assertEqual('overview')
    })
  })
}
