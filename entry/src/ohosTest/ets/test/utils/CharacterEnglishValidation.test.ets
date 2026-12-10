import { describe, it, expect } from '@ohos/hypium'
import {
  CHARACTER_WORD_IDS,
  resolveCharacterEnglishMode,
  validateCharacterEnglishArgs
} from '../../../../main/ets/utils/CharacterEnglishValidation'

/**
 * CharacterEnglishValidation 单元测试（character_english 3D 人物英语, 2026-12-10）
 *
 * 纯逻辑层不依赖 rawfile / Web 容器，可直接跑。
 */

export default function characterEnglishValidationTest() {
  describe('validateCharacterEnglishArgs', () => {
    it('accepts body words', 0, () => {
      const r = validateCharacterEnglishArgs('{"skill_key":"english_vocab","mode":"body","words":["nose","eye","hand"]}')
      expect(r.ok).assertTrue()
      expect(r.mode).assertEqual('body')
      expect(r.words.length).assertEqual(3)
      expect(r.words[0]).assertEqual('nose')
    })

    it('accepts action and expression words', 0, () => {
      const a = validateCharacterEnglishArgs('{"skill_key":"english_vocab","mode":"action","words":["run","walk","sit","stand"]}')
      expect(a.ok).assertTrue()
      const e = validateCharacterEnglishArgs('{"skill_key":"english_vocab","mode":"expression","words":["laugh","cry","angry"]}')
      expect(e.ok).assertTrue()
    })

    it('accepts args without words', 0, () => {
      const r = validateCharacterEnglishArgs('{"skill_key":"english_vocab","mode":"body"}')
      expect(r.ok).assertTrue()
      expect(r.words.length).assertEqual(0)
    })

    it('normalizes and dedupes words', 0, () => {
      const r = validateCharacterEnglishArgs('{"skill_key":"english_vocab","mode":"body","words":[" NOSE ","eye","eye"]}')
      expect(r.ok).assertTrue()
      expect(r.words.length).assertEqual(2)
      expect(r.words[0]).assertEqual('nose')
      expect(r.words[1]).assertEqual('eye')
    })

    it('rejects a word from another mode', 0, () => {
      const r = validateCharacterEnglishArgs('{"skill_key":"english_vocab","mode":"body","words":["run"]}')
      expect(r.ok).assertFalse()
      expect(r.error.indexOf('run') >= 0).assertTrue()
    })

    it('rejects an unknown word id', 0, () => {
      const r = validateCharacterEnglishArgs('{"skill_key":"english_vocab","mode":"body","words":["dog"]}')
      expect(r.ok).assertFalse()
      expect(r.error.indexOf('dog') >= 0).assertTrue()
    })

    it('rejects missing or invalid mode', 0, () => {
      const missing = validateCharacterEnglishArgs('{"skill_key":"english_vocab"}')
      expect(missing.ok).assertFalse()
      const bad = validateCharacterEnglishArgs('{"skill_key":"english_vocab","mode":"face"}')
      expect(bad.ok).assertFalse()
    })

    it('rejects more than 8 words', 0, () => {
      const r = validateCharacterEnglishArgs(
        '{"skill_key":"english_vocab","mode":"body","words":["nose","eye","hand","head","hair","ear","mouth","arm","leg"]}')
      expect(r.ok).assertFalse()
    })

    it('rejects non-string words', 0, () => {
      const r = validateCharacterEnglishArgs('{"skill_key":"english_vocab","mode":"body","words":[1,2]}')
      expect(r.ok).assertFalse()
    })

    it('rejects non-object JSON documents', 0, () => {
      expect(validateCharacterEnglishArgs('null').ok).assertFalse()
      expect(validateCharacterEnglishArgs('["body"]').ok).assertFalse()
      expect(validateCharacterEnglishArgs('{bad').ok).assertFalse()
    })

    it('rejects a different skill_key', 0, () => {
      const r = validateCharacterEnglishArgs('{"skill_key":"math_counting","mode":"body"}')
      expect(r.ok).assertFalse()
    })

    it('keeps the 31-word catalog unique', 0, () => {
      expect(CHARACTER_WORD_IDS.length).assertEqual(31)
      const seen: string[] = []
      for (let i = 0; i < CHARACTER_WORD_IDS.length; i++) {
        const id = CHARACTER_WORD_IDS[i]
        expect(seen.indexOf(id) < 0).assertTrue()
        seen.push(id)
      }
    })

    it('resolves modes', 0, () => {
      expect(resolveCharacterEnglishMode('action')).assertEqual('action')
      expect(resolveCharacterEnglishMode('expression')).assertEqual('expression')
      expect(resolveCharacterEnglishMode('')).assertEqual('body')
      expect(resolveCharacterEnglishMode('nonsense')).assertEqual('body')
    })
  })
}
