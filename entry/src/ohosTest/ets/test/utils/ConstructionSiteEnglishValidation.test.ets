import { describe, it, expect } from '@ohos/hypium'
import {
  CONSTRUCTION_SITE_FOCUS_VALUES,
  CONSTRUCTION_SITE_WORD_IDS,
  resolveConstructionSiteEnglishView,
  validateConstructionSiteEnglishArgs
} from '../../../../main/ets/utils/ConstructionSiteEnglishValidation'

/**
 * ConstructionSiteEnglishValidation 单元测试（construction_site_english 3D 工地英语探索, 2026-11-26）
 *
 * 纯逻辑层不依赖 rawfile / Web 容器，可直接跑。
 * CLI: .superpowers/harness/run-test.sh <this file> entry/src/main/ets/utils/ConstructionSiteEnglishValidation.ets
 */

const VALID_BASE: string = '{"skill_key":"english_vocab"'

function args(extra: string): string {
  return VALID_BASE + extra + '}'
}

export default function constructionSiteEnglishValidationTest() {
  describe('validateConstructionSiteEnglishArgs', () => {
    it('accepts minimal valid args and opens the whole site', 0, () => {
      const r = validateConstructionSiteEnglishArgs(args(''))
      expect(r.ok).assertTrue()
      expect(r.focus).assertEqual('overview')
      expect(r.words.length).assertEqual(0)
    })

    it('accepts every published camera zone', 0, () => {
      const zones: string[] = CONSTRUCTION_SITE_FOCUS_VALUES.slice()
      for (let i = 0; i < zones.length; i++) {
        const r = validateConstructionSiteEnglishArgs(args(`,"focus":"${zones[i]}"`))
        expect(r.ok).assertTrue()
        expect(r.focus).assertEqual(zones[i])
      }
    })

    it('normalizes all, empty and blank focus to overview', 0, () => {
      expect(validateConstructionSiteEnglishArgs(args(',"focus":"all"')).focus).assertEqual('overview')
      expect(validateConstructionSiteEnglishArgs(args(',"focus":""')).focus).assertEqual('overview')
      expect(validateConstructionSiteEnglishArgs(args(',"focus":"  "')).focus).assertEqual('overview')
    })

    it('rejects a focus from another scene and names it', 0, () => {
      const r = validateConstructionSiteEnglishArgs(args(',"focus":"apron_zone"'))
      expect(r.ok).assertFalse()
      expect(r.error.indexOf('apron_zone') >= 0).assertTrue()
    })

    it('rejects a non-string focus', 0, () => {
      expect(validateConstructionSiteEnglishArgs(args(',"focus":3')).ok).assertFalse()
      expect(validateConstructionSiteEnglishArgs(args(',"focus":["dig_zone"]')).ok).assertFalse()
    })

    it('requires skill_key to be english_vocab', 0, () => {
      expect(validateConstructionSiteEnglishArgs('{"focus":"dig_zone"}').ok).assertFalse()
      expect(validateConstructionSiteEnglishArgs('{"skill_key":"math_counting"}').ok).assertFalse()
      expect(validateConstructionSiteEnglishArgs('{"skill_key":42}').ok).assertFalse()
      expect(validateConstructionSiteEnglishArgs('{"skill_key":" english_vocab "}').ok).assertTrue()
    })

    it('rejects non-object JSON documents', 0, () => {
      expect(validateConstructionSiteEnglishArgs('null').ok).assertFalse()
      expect(validateConstructionSiteEnglishArgs('[]').ok).assertFalse()
      expect(validateConstructionSiteEnglishArgs('123').ok).assertFalse()
      expect(validateConstructionSiteEnglishArgs('{broken').ok).assertFalse()
    })

    it('keeps word order, dedupes repeats and drops blanks', 0, () => {
      const r = validateConstructionSiteEnglishArgs(
        args(',"words":["crane"," ","excavator","crane","mud"]'))
      expect(r.ok).assertTrue()
      expect(r.words.length).assertEqual(3)
      expect(r.words[0]).assertEqual('crane')
      expect(r.words[1]).assertEqual('excavator')
      expect(r.words[2]).assertEqual('mud')
    })

    it('accepts exactly 8 words and rejects the 9th', 0, () => {
      const eight: string[] = CONSTRUCTION_SITE_WORD_IDS.slice(0, 8)
      const nine: string[] = CONSTRUCTION_SITE_WORD_IDS.slice(0, 9)
      expect(validateConstructionSiteEnglishArgs(
        args(`,"words":${JSON.stringify(eight)}`)).ok).assertTrue()
      const r = validateConstructionSiteEnglishArgs(args(`,"words":${JSON.stringify(nine)}`))
      expect(r.ok).assertFalse()
      expect(r.error.indexOf('9') >= 0).assertTrue()
    })

    it('rejects words that is not an array of strings', 0, () => {
      expect(validateConstructionSiteEnglishArgs(args(',"words":"crane"')).ok).assertFalse()
      expect(validateConstructionSiteEnglishArgs(args(',"words":{"0":"crane"}')).ok).assertFalse()
      expect(validateConstructionSiteEnglishArgs(args(',"words":["crane",7]')).ok).assertFalse()
    })

    it('rejects a word id from another scene and names it', 0, () => {
      const r = validateConstructionSiteEnglishArgs(args(',"words":["airplane"]'))
      expect(r.ok).assertFalse()
      expect(r.error.indexOf('airplane') >= 0).assertTrue()
    })

    it('keeps the word catalog unique', 0, () => {
      const seen: string[] = []
      for (let i = 0; i < CONSTRUCTION_SITE_WORD_IDS.length; i++) {
        const id = CONSTRUCTION_SITE_WORD_IDS[i]
        expect(seen.indexOf(id) < 0).assertTrue()
        seen.push(id)
      }
    })

    it('accepts every id in the catalog', 0, () => {
      for (let i = 0; i < CONSTRUCTION_SITE_WORD_IDS.length; i++) {
        const r = validateConstructionSiteEnglishArgs(args(`,"words":["${CONSTRUCTION_SITE_WORD_IDS[i]}"]`))
        expect(r.ok).assertTrue()
        expect(r.words[0]).assertEqual(CONSTRUCTION_SITE_WORD_IDS[i])
      }
    })

    it('resolves camera views, falling back to the whole site', 0, () => {
      expect(resolveConstructionSiteEnglishView('crane_zone')).assertEqual('crane_zone')
      expect(resolveConstructionSiteEnglishView('dig_zone')).assertEqual('dig_zone')
      expect(resolveConstructionSiteEnglishView('truck_zone')).assertEqual('truck_zone')
      expect(resolveConstructionSiteEnglishView('cabin_zone')).assertEqual('cabin_zone')
      expect(resolveConstructionSiteEnglishView('')).assertEqual('overview')
      expect(resolveConstructionSiteEnglishView('all')).assertEqual('overview')
      expect(resolveConstructionSiteEnglishView('nonsense')).assertEqual('overview')
    })
  })
}
