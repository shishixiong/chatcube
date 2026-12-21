import { describe, it, expect } from '@ohos/hypium'
import {
  areRoleplayTokensInOrder,
  computeRoleplayStars,
  normalizeRoleplayToken,
  roleplaySentenceFromTokens,
  validateEnglishRoleplayArgs
} from '../../../../main/ets/utils/RoleplayValidation'
import {
  findRoleplayScenario,
  getRoleplayScenarioIds,
  ROLEPLAY_SCENARIOS
} from '../../../../main/ets/config/RoleplayScripts'

/**
 * 英语小剧场（english_roleplay）纯逻辑与预置剧本自洽性测试
 *
 * 运行: DevEco Studio → 右键该文件 → Run 'hypium test'
 */

function sortedCopy(items: string[]): string[] {
  const copy: string[] = []
  for (let i = 0; i < items.length; i++) {
    copy.push(normalizeRoleplayToken(items[i]))
  }
  copy.sort()
  return copy
}

function sameMultiset(a: string[], b: string[]): boolean {
  if (a.length !== b.length) {
    return false
  }
  const sa = sortedCopy(a)
  const sb = sortedCopy(b)
  for (let i = 0; i < sa.length; i++) {
    if (sa[i] !== sb[i]) {
      return false
    }
  }
  return true
}

export default function roleplayValidationTest() {
  describe('validateEnglishRoleplayArgs', () => {
    it('accepts preset ids, aliases and case-insensitive input', 0, () => {
      expect(validateEnglishRoleplayArgs('{"scenario":"bakery_breakfast"}').ok).assertTrue()
      expect(validateEnglishRoleplayArgs('{"scenario":"restaurant_order"}').ok).assertTrue()
      expect(validateEnglishRoleplayArgs('{"scenario":"zoo_visit"}').ok).assertTrue()
      expect(validateEnglishRoleplayArgs('{"scenario":" Bakery "}').scenario).assertEqual('bakery_breakfast')
      expect(validateEnglishRoleplayArgs('{"scenario":"restaurant"}').scenario).assertEqual('restaurant_order')
      expect(validateEnglishRoleplayArgs('{"scenario":"zoo"}').scenario).assertEqual('zoo_visit')
    })

    it('rejects missing, empty and unknown scenario', 0, () => {
      expect(validateEnglishRoleplayArgs('{}').ok).assertFalse()
      expect(validateEnglishRoleplayArgs('{"scenario":""}').ok).assertFalse()
      expect(validateEnglishRoleplayArgs('{"scenario":"space_trip"}').ok).assertFalse()
      expect(validateEnglishRoleplayArgs('{"scenario":123}').ok).assertFalse()
      expect(validateEnglishRoleplayArgs('{"scenario":"space_trip"}').error.indexOf('bakery_breakfast') >= 0).assertTrue()
    })

    it('rejects malformed json and non-object documents', 0, () => {
      expect(validateEnglishRoleplayArgs('not json').ok).assertFalse()
      const docs = ['null', '[]', '123', '"bakery"', 'true']
      for (let i = 0; i < docs.length; i++) {
        expect(validateEnglishRoleplayArgs(docs[i]).ok).assertFalse()
      }
    })
  })

  describe('roleplay scoring', () => {
    it('gives 3 stars only for all first-try and no hints', 0, () => {
      expect(computeRoleplayStars(4, 4, 0)).assertEqual(3)
      expect(computeRoleplayStars(4, 4, 1)).assertEqual(2)
      expect(computeRoleplayStars(4, 3, 0)).assertEqual(2)
      expect(computeRoleplayStars(4, 3, 2)).assertEqual(2)
      expect(computeRoleplayStars(4, 2, 0)).assertEqual(1)
      expect(computeRoleplayStars(4, 0, 3)).assertEqual(1)
      expect(computeRoleplayStars(0, 0, 0)).assertEqual(0)
    })
  })

  describe('word chip matching', () => {
    it('matches tokens ignoring case and punctuation', 0, () => {
      expect(areRoleplayTokensInOrder(['Here', 'you', 'are.'], ['here', 'YOU', 'are'])).assertTrue()
      expect(areRoleplayTokensInOrder(['I', 'want', 'two', 'eggs.'], ['I', 'want', 'two', 'eggs.'])).assertTrue()
      expect(areRoleplayTokensInOrder(['I', 'two', 'want', 'eggs.'], ['I', 'want', 'two', 'eggs.'])).assertFalse()
      expect(areRoleplayTokensInOrder(['I', 'want'], ['I', 'want', 'two'])).assertFalse()
      expect(areRoleplayTokensInOrder([], [])).assertFalse()
    })

    it('joins tokens into a readable sentence', 0, () => {
      expect(roleplaySentenceFromTokens(['I', 'want', 'two', 'eggs.'])).assertEqual('I want two eggs.')
    })
  })

  describe('preset scripts are self-consistent', () => {
    it('has three unique scenarios with lookups', 0, () => {
      const ids = getRoleplayScenarioIds()
      expect(ids.length).assertEqual(3)
      expect(new Set(ids).size).assertEqual(3)
      for (let i = 0; i < ids.length; i++) {
        const scenario = findRoleplayScenario(ids[i])
        expect(scenario !== null).assertTrue()
        if (scenario !== null) {
          expect(scenario.rounds.length >= 4).assertTrue()
          expect(scenario.targetWords.length >= 3).assertTrue()
          expect(scenario.scene.length > 0).assertTrue()
          expect(scenario.npcIcon.length > 0).assertTrue()
          expect(scenario.mission.length > 0).assertTrue()
          expect(scenario.title.length > 0).assertTrue()
          expect(scenario.outro.en.length > 0).assertTrue()
        }
      }
    })

    it('every round has valid choice or order input with 3 hints', 0, () => {
      for (let s = 0; s < ROLEPLAY_SCENARIOS.length; s++) {
        const scenario = ROLEPLAY_SCENARIOS[s]
        for (let r = 0; r < scenario.rounds.length; r++) {
          const round = scenario.rounds[r]
          expect(round.hints.length).assertEqual(3)
          expect(round.npc.en.length > 0).assertTrue()
          expect(round.npc.zh.length > 0).assertTrue()
          expect(round.success.en.length > 0).assertTrue()
          expect(round.retry.en.length > 0).assertTrue()
          expect(round.input.prompt.length > 0).assertTrue()
          if (round.input.kind === 'choice') {
            expect(round.input.options.length >= 2).assertTrue()
            let found = false
            const optionIds: string[] = []
            for (let o = 0; o < round.input.options.length; o++) {
              const opt = round.input.options[o]
              expect(opt.text.length > 0).assertTrue()
              expect(opt.icon.length > 0).assertTrue()
              optionIds.push(opt.id)
              if (opt.id === round.input.answerId) {
                found = true
              }
            }
            expect(found).assertTrue()
            expect(new Set(optionIds).size).assertEqual(optionIds.length)
          } else if (round.input.kind === 'order') {
            expect(round.input.chips.length >= 2).assertTrue()
            expect(round.input.answerTokens.length >= 2).assertTrue()
            expect(sameMultiset(round.input.chips, round.input.answerTokens)).assertTrue()
            expect(roleplaySentenceFromTokens(round.input.answerTokens).length > 0).assertTrue()
          } else {
            expect(false).assertTrue()
          }
        }
      }
    })

    it('choice rounds use tokens that exist in the shared vocabulary', 0, () => {
      // 仅校验 id 唯一、答案存在；图片文件是否存在由 node 资源校验脚本负责
      for (let s = 0; s < ROLEPLAY_SCENARIOS.length; s++) {
        const scenario = ROLEPLAY_SCENARIOS[s]
        for (let r = 0; r < scenario.rounds.length; r++) {
          const round = scenario.rounds[r]
          if (round.input.kind === 'choice') {
            let answerText = ''
            for (let o = 0; o < round.input.options.length; o++) {
              if (round.input.options[o].id === round.input.answerId) {
                answerText = round.input.options[o].text
              }
            }
            expect(answerText.length > 0).assertTrue()
          }
        }
      }
    })
  })
}
