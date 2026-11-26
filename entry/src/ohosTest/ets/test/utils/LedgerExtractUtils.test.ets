import { describe, it, expect } from '@ohos/hypium'
import {
  normalizeItemKey,
  normalizePinyinSyllable,
  isCJKText,
  extractLedgerItemsFromTool,
  extractLedgerAnswerItems,
  extractLedgerSeeds,
  GeoLedgerResolver
} from '../../../../main/ets/utils/LedgerExtractUtils'
import { LessonPlan, LessonPlanChineseItem, LessonPlanVocabItem, LessonPlanWritingItem } from '../../../../main/ets/models/LessonPlanModels'

export default function ledgerExtractUtilsTest(): void {
  describe('ledgerExtractUtilsTest', () => {
    it('normalizeItemKey_en_vocab', 0, () => {
      expect(normalizeItemKey('en', 'vocab', '  Apple! ')).assertEqual('en:vocab:apple')
      expect(normalizeItemKey('en', 'vocab', "I'm OK")).assertEqual("en:vocab:i'm ok")
    })

    it('normalizeItemKey_en_sentence', 0, () => {
      expect(normalizeItemKey('en', 'sentence', 'I like apples.')).assertEqual('en:sentence:i|like|apples')
    })

    it('normalizeItemKey_zh_char_phrase', 0, () => {
      expect(normalizeItemKey('zh', 'char', '山')).assertEqual('zh:char:山')
      expect(normalizeItemKey('zh', 'phrase', '火车')).assertEqual('zh:phrase:火车')
    })

    it('normalizeItemKey_zh_pinyin_tone_digits', 0, () => {
      expect(normalizeItemKey('zh', 'pinyin', 'shān')).assertEqual('zh:pinyin:shan1')
      expect(normalizePinyinSyllable('Lǜ')).assertEqual('lv4')
      expect(normalizePinyinSyllable('nǚ')).assertEqual('nv3')
      expect(normalizePinyinSyllable('bá')).assertEqual('ba2')
    })

    it('normalizeItemKey_zh_sentence_strips_punct', 0, () => {
      expect(normalizeItemKey('zh', 'sentence', '我爱妈妈。')).assertEqual('zh:sentence:我爱妈妈')
    })

    it('isCJKText_classifies', 0, () => {
      expect(isCJKText('山')).assertTrue()
      expect(isCJKText('火车')).assertTrue()
      expect(isCJKText('apple')).assertFalse()
      expect(isCJKText('')).assertFalse()
    })

    it('extract_english_quiz_correct_answer', 0, () => {
      const args = '{"mode":"listen_choice","correct_answer":"apple","tts_text":"apple"}'
      const items = extractLedgerItemsFromTool('english_quiz', args)
      expect(items.length).assertEqual(1)
      expect(items[0].subject).assertEqual('en')
      expect(items[0].display).assertEqual('apple')
      expect(items[0].mode).assertEqual('english_quiz.listen_choice')
      expect(items[0].skillKey).assertEqual('english_vocab')
    })

    it('extract_english_quiz_read_aloud_is_sentence', 0, () => {
      const args = '{"mode":"read_aloud","correct_answer":"I like apples","target_text":"I like apples"}'
      const items = extractLedgerItemsFromTool('english_quiz', args)
      expect(items.length).assertEqual(1)
      expect(items[0].itemType).assertEqual('sentence')
      expect(items[0].skillKey).assertEqual('english_sentence')
    })

    it('extract_english_quiz_legacy_question_type', 0, () => {
      const args = '{"question_type":"word_choice","correct_answer":"cat"}'
      const items = extractLedgerItemsFromTool('english_quiz', args)
      expect(items.length).assertEqual(1)
      expect(items[0].mode).assertEqual('english_quiz.word_choice')
    })

    it('extract_picture_vocab_en_and_zh', 0, () => {
      const en = extractLedgerItemsFromTool('picture_vocab', '{"mode":"en","correct_answer":"dog"}')
      expect(en.length).assertEqual(1)
      expect(en[0].subject).assertEqual('en')
      const zh = extractLedgerItemsFromTool('picture_vocab', '{"mode":"zh","correct_answer":"火车"}')
      expect(zh.length).assertEqual(1)
      expect(zh[0].itemType).assertEqual('phrase')
      const zhChar = extractLedgerItemsFromTool('picture_vocab', '{"mode":"zh","correct_answer":"山"}')
      expect(zhChar[0].itemType).assertEqual('char')
    })

    it('extract_listening_quiz_word', 0, () => {
      const items = extractLedgerItemsFromTool('listening_quiz', '{"word":"bag","correct_answer":"bag"}')
      expect(items.length).assertEqual(1)
      expect(items[0].display).assertEqual('bag')
      expect(items[0].skillKey).assertEqual('english_vocab')
    })

    it('extract_pinyin_quiz_uses_correct_answer_as_display', 0, () => {
      const items = extractLedgerItemsFromTool('pinyin_quiz', '{"character":"山","correct_answer":"shān"}')
      expect(items.length).assertEqual(1)
      expect(items[0].itemType).assertEqual('pinyin')
      expect(items[0].display).assertEqual('shān')
      expect(items[0].skillKey).assertEqual('pinyin')
    })

    it('extract_explain_cards_record_served', 0, () => {
      const hanzi = extractLedgerItemsFromTool('hanzi_card', '{"character":"山"}')
      expect(hanzi.length).assertEqual(1)
      expect(hanzi[0].itemType).assertEqual('char')
      expect(hanzi[0].mode).assertEqual('hanzi_card')
      const pinyin = extractLedgerItemsFromTool('pinyin_card', '{"syllable":"bà"}')
      expect(pinyin.length).assertEqual(1)
      expect(pinyin[0].itemType).assertEqual('pinyin')
      const talk = extractLedgerItemsFromTool('picture_talk', '{"scene":"公园里孩子们在放风筝"}')
      expect(talk.length).assertEqual(1)
      expect(talk[0].itemType).assertEqual('sentence')
      expect(talk[0].skillKey).assertEqual('chinese_reading')
    })

    it('extract_chinese_quiz_per_mode', 0, () => {
      const wb = extractLedgerItemsFromTool('chinese_quiz',
        '{"mode":"word_build","character":"山","answer":"火山"}')
      expect(wb.length).assertEqual(2) // zh:char + zh:phrase
      const so = extractLedgerItemsFromTool('chinese_quiz',
        '{"mode":"sentence_order","words":["我","爱","妈妈"],"answer":"我爱妈妈"}')
      expect(so.length).assertEqual(1)
      expect(so[0].itemType).assertEqual('sentence')
      const la = extractLedgerItemsFromTool('chinese_quiz',
        '{"mode":"lookalike","stem":"___ has apples","answer":"山","options":["山","出"]}')
      expect(la[0].itemType).assertEqual('char')
      const ant = extractLedgerItemsFromTool('chinese_quiz',
        '{"mode":"antonym","character":"大","answer":"小"}')
      expect(ant.length).assertEqual(1)
      expect(ant[0].display).assertEqual('大')
    })

    it('extract_matching_pairs_left_items', 0, () => {
      const items = extractLedgerItemsFromTool('matching_pairs',
        '{"difficulty":1,"pairs":[{"left":"apple","right":"苹果"},{"left":"山","right":"mountain"}]}')
      expect(items.length).assertEqual(2)
      expect(items[0].subject).assertEqual('en')
      expect(items[1].itemType).assertEqual('char')
    })

    it('extract_handwriting_skips_numbers', 0, () => {
      const num = extractLedgerItemsFromTool('handwriting_practice', '{"character":"3","type":"number"}')
      expect(num.length).assertEqual(0)
      const zh = extractLedgerItemsFromTool('handwriting_practice', '{"character":"山","type":"chinese"}')
      expect(zh.length).assertEqual(1)
      expect(zh[0].itemType).assertEqual('char')
      const letter = extractLedgerItemsFromTool('handwriting_practice', '{"character":"A","type":"letter"}')
      expect(letter[0].subject).assertEqual('en')
    })

    it('extract_non_ledger_tools_return_empty', 0, () => {
      expect(extractLedgerItemsFromTool('math_quiz', '{"correct_answer":"8"}').length).assertEqual(0)
      expect(extractLedgerItemsFromTool('number_puzzle', '{"difficulty":3}').length).assertEqual(0)
      expect(extractLedgerItemsFromTool('english_quiz', 'not-json').length).assertEqual(0)
      expect(extractLedgerItemsFromTool('english_quiz', '{"mode":"listen_choice"}').length).assertEqual(0) // 无 correct_answer
    })

    it('answerItems_quiz_semantics', 0, () => {
      const args = '{"mode":"listen_choice","correct_answer":"apple"}'
      const right = extractLedgerAnswerItems('english_quiz', args, '{"correct":true}')
      expect(right.length).assertEqual(1)
      expect(right[0].itemKey).assertEqual('en:vocab:apple')
      expect(right[0].isCorrect).assertTrue()
      const wrong = extractLedgerAnswerItems('english_quiz', args, '{"correct":false}')
      expect(wrong[0].isCorrect).assertFalse()
    })

    it('answerItems_explain_cards_never_advance_mastery', 0, () => {
      // 讲解型: 无论 completed 与否, 不产生对账项 (Review Focus #3)
      expect(extractLedgerAnswerItems('hanzi_card', '{"character":"山"}', '{"completed":true}').length).assertEqual(0)
      expect(extractLedgerAnswerItems('pinyin_card', '{"syllable":"bà"}', '{"completed":true}').length).assertEqual(0)
      expect(extractLedgerAnswerItems('picture_talk', '{"scene":"公园"}', '{"completed":true}').length).assertEqual(0)
    })

    it('answerItems_completed_gated_tools', 0, () => {
      // 放弃 (completed=false) → 跳过, 不推进掌握度
      expect(extractLedgerAnswerItems('handwriting_practice', '{"character":"山","type":"chinese"}',
        '{"completed":false}').length).assertEqual(0)
      // 完成且全对 → 全部 left 项 isCorrect=true
      const done = extractLedgerAnswerItems('matching_pairs',
        '{"pairs":[{"left":"apple","right":"苹果"}]}', '{"completed":true,"mistakes":0}')
      expect(done.length).assertEqual(1)
      expect(done[0].isCorrect).assertTrue()
    })

    it('answerItems_malformed_answer_returns_empty', 0, () => {
      expect(extractLedgerAnswerItems('english_quiz', '{"correct_answer":"apple"}', 'not-json').length).assertEqual(0)
    })

    it('extractLedgerSeeds_vocab_and_writing', 0, () => {
      const plan: LessonPlan = new LessonPlan()
      // LessonPlan.vocab / writing 为普通类数组属性 (已核对 models/LessonPlanModels.ets), 直接 push
      expect(extractLedgerSeeds(plan).length).assertEqual(0) // 空 plan → 空 seeds
      const vocabItem: LessonPlanVocabItem = new LessonPlanVocabItem()
      vocabItem.word = 'Apple'
      plan.vocab.push(vocabItem)
      const writingItem: LessonPlanWritingItem = new LessonPlanWritingItem()
      writingItem.characterOrWord = '山'
      plan.writing.push(writingItem)
      const seeds = extractLedgerSeeds(plan)
      expect(seeds.length).assertEqual(2)
      expect(seeds[0].display).assertEqual('Apple')
      expect(normalizeItemKey(seeds[0].subject, seeds[0].itemType, seeds[0].display)).assertEqual('en:vocab:apple')
      expect(normalizeItemKey(seeds[1].subject, seeds[1].itemType, seeds[1].display)).assertEqual('zh:char:山')
    })

    it('chinese 三维度 → zh:pinyin / zh:char|phrase / zh:sentence 种子', 0, () => {
      const plan = new LessonPlan()
      const p1 = new LessonPlanChineseItem()
      p1.topicKey = 'chinese.pinyin.shan'
      p1.dimension = 'pinyin'
      p1.character = 'shān'
      plan.chinese.push(p1)
      const c1 = new LessonPlanChineseItem()
      c1.topicKey = 'chinese.chinese_vocab.shan'
      c1.dimension = 'chinese_vocab'
      c1.character = '山'
      plan.chinese.push(c1)
      const c2 = new LessonPlanChineseItem()
      c2.topicKey = 'chinese.chinese_vocab.gao_shan'
      c2.dimension = 'chinese_vocab'
      c2.character = '高山'
      plan.chinese.push(c2)
      const r1 = new LessonPlanChineseItem()
      r1.topicKey = 'chinese.chinese_reading.hello'
      r1.dimension = 'chinese_reading'
      r1.character = '你好呀'
      plan.chinese.push(r1)
      const seeds = extractLedgerSeeds(plan)
      const keys: string[] = []
      for (let i = 0; i < seeds.length; i++) {
        keys.push(normalizeItemKey(seeds[i].subject, seeds[i].itemType, seeds[i].display))
      }
      expect(keys.indexOf('zh:pinyin:shan1') >= 0).assertTrue()
      expect(keys.indexOf('zh:char:山') >= 0).assertTrue()
      expect(keys.indexOf('zh:phrase:高山') >= 0).assertTrue()
      expect(keys.indexOf('zh:sentence:你好呀') >= 0).assertTrue()
    })
    it('chinese 脏数据: dimension 未知但 CJK → 按 chinese_vocab 归类; 非中文且非 pinyin → 跳过 (Review Focus #3)', 0, () => {
      const plan = new LessonPlan()
      const bad1 = new LessonPlanChineseItem()
      bad1.topicKey = 'chinese.unknown.x'
      bad1.dimension = ''
      bad1.character = '水'
      plan.chinese.push(bad1)
      const bad2 = new LessonPlanChineseItem()
      bad2.topicKey = 'chinese.unknown.y'
      bad2.dimension = ''
      bad2.character = 'abc'
      plan.chinese.push(bad2)
      const seeds = extractLedgerSeeds(plan)
      const keys: string[] = []
      for (let i = 0; i < seeds.length; i++) {
        keys.push(normalizeItemKey(seeds[i].subject, seeds[i].itemType, seeds[i].display))
      }
      expect(keys.indexOf('zh:char:水') >= 0).assertTrue()
      expect(keys.length).assertEqual(1)
    })

    // ===== 地理 (2026-10-27) =====

    it('normalizeItemKey_geo_place', 0, () => {
      expect(normalizeItemKey('geo', 'place', ' 山西 ')).assertEqual('geo:place:山西')
      expect(normalizeItemKey('geo', 'place', '内蒙古')).assertEqual('geo:place:内蒙古')
    })

    it('map_quiz_served_uses_resolved_short_name_and_mode_tag', 0, () => {
      const args = '{"mode":"locate","province":"140000","skill_key":"general_social"}'
      const items = extractLedgerItemsFromTool('map_quiz', args, FAKE_GEO)
      expect(items.length).assertEqual(1)
      expect(items[0].subject).assertEqual('geo')
      expect(items[0].itemType).assertEqual('place')
      expect(items[0].display).assertEqual('山西')
      expect(items[0].mode).assertEqual('map_quiz.locate')
      expect(items[0].skillKey).assertEqual('geo_place')
    })

    it('map_card_without_focus_records_nothing', 0, () => {
      expect(extractLedgerItemsFromTool('map_card', '{"skill_key":"general_social"}', FAKE_GEO).length)
        .assertEqual(0)
      const focused = extractLedgerItemsFromTool('map_card', '{"focus_province":"山西省"}', FAKE_GEO)
      expect(focused.length).assertEqual(1)
      expect(focused[0].display).assertEqual('山西')
      expect(focused[0].mode).assertEqual('map_card')
    })

    it('map_puzzle_district_expands_region_to_provinces', 0, () => {
      const args = '{"mode":"district","region":"华北","skill_key":"general_social"}'
      const items = extractLedgerItemsFromTool('map_puzzle', args, FAKE_GEO)
      expect(items.length).assertEqual(5)
      expect(items[0].display).assertEqual('北京')
      expect(items[0].mode).assertEqual('map_puzzle.district')
    })

    it('map_puzzle_custom_resolves_each_ref_without_duplicates', 0, () => {
      const args = '{"mode":"custom","provinces":["山西","140000","河北"],"skill_key":"general_social"}'
      const items = extractLedgerItemsFromTool('map_puzzle', args, FAKE_GEO)
      expect(items.length).assertEqual(2)
      expect(items[0].display).assertEqual('山西')
      expect(items[1].display).assertEqual('河北')
    })

    it('geo_extraction_without_resolver_records_nothing', 0, () => {
      expect(extractLedgerItemsFromTool('map_quiz', '{"mode":"choice","province":"山西"}').length)
        .assertEqual(0)
      expect(extractLedgerItemsFromTool('map_puzzle',
        '{"mode":"district","region":"华北"}').length).assertEqual(0)
    })

    it('map_quiz_answer_marks_correct_and_wrong', 0, () => {
      const args = '{"mode":"choice","province":"山西"}'
      const right = extractLedgerAnswerItems('map_quiz', args, '{"correct":true}', FAKE_GEO)
      expect(right.length).assertEqual(1)
      expect(right[0].itemKey).assertEqual('geo:place:山西')
      expect(right[0].isCorrect).assertTrue()
      const wrong = extractLedgerAnswerItems('map_quiz', args, '{"correct":false}', FAKE_GEO)
      expect(wrong[0].isCorrect).assertFalse()
    })

    it('map_puzzle_answer_reconciles_per_province', 0, () => {
      const args = '{"mode":"district","region":"华北"}'
      const answer = '{"completed":true,"provinces":["北京","天津","河北","山西","内蒙古"],' +
        '"wrong_provinces":["河北"]}'
      const answers = extractLedgerAnswerItems('map_puzzle', args, answer, FAKE_GEO)
      expect(answers.length).assertEqual(5)
      let hebeiCorrect = true
      let shanxiCorrect = false
      for (let i = 0; i < answers.length; i++) {
        if (answers[i].itemKey === 'geo:place:河北') {
          hebeiCorrect = answers[i].isCorrect
        }
        if (answers[i].itemKey === 'geo:place:山西') {
          shanxiCorrect = answers[i].isCorrect
        }
      }
      expect(hebeiCorrect).assertFalse()
      expect(shanxiCorrect).assertTrue()
    })

    it('map_puzzle_abandoned_round_does_not_move_mastery', 0, () => {
      const args = '{"mode":"district","region":"华北"}'
      const answer = '{"completed":false,"cancelled":true,"provinces":["北京"],"wrong_provinces":[]}'
      expect(extractLedgerAnswerItems('map_puzzle', args, answer, FAKE_GEO).length).assertEqual(0)
    })

    it('map_card_answer_never_moves_mastery', 0, () => {
      const args = '{"focus_province":"山西"}'
      expect(extractLedgerAnswerItems('map_card', args, '{"completed":true}', FAKE_GEO).length)
        .assertEqual(0)
    })

    it('spell_word_extracts_word_and_maps_to_write_dimension', 0, () => {
      const args = '{"mode":"spell_word","correct_answer":"apple","target_zh":"苹果","question":"听一听"}'
      const items = extractLedgerItemsFromTool('english_quiz', args)
      expect(items.length).assertEqual(1)
      expect(items[0].display).assertEqual('apple')
      expect(items[0].mode).assertEqual('english_quiz.spell_word')
      const answers = extractLedgerAnswerItems('english_quiz', args, '{"correct":true}')
      expect(answers.length).assertEqual(1)
      expect(answers[0].itemKey).assertEqual('en:vocab:apple')
      expect(answers[0].isCorrect).assertTrue()
      expect(answers[0].dimension).assertEqual('write')
    })

    it('english_quiz_modes_map_to_four_dimensions', 0, () => {
      const readArgs = '{"mode":"read_aloud","correct_answer":"apple","target_text":"apple"}'
      const readAnswers = extractLedgerAnswerItems('english_quiz', readArgs, '{"correct":true}')
      expect(readAnswers[0].dimension).assertEqual('read')

      const listenArgs = '{"mode":"listen_choice","correct_answer":"apple","tts_text":"apple"}'
      const listenAnswers = extractLedgerAnswerItems('english_quiz', listenArgs, '{"correct":false}')
      expect(listenAnswers[0].dimension).assertEqual('listen')

      const picArgs = '{"mode":"picture_word","correct_answer":"apple","image_prompt":"an apple"}'
      const picAnswers = extractLedgerAnswerItems('english_quiz', picArgs, '{"correct":true}')
      expect(picAnswers[0].dimension).assertEqual('recognize')
    })

    it('room_english_extracts_steps_and_words_deduped', 0, () => {
      const args = '{"words":["sofa","coffee_table","sofa"],' +
        '"lesson":{"steps":[{"id":"sofa","word":"sofa","zh":"沙发"},' +
        '{"id":"coffee_table","word":"coffee table","zh":"茶几"}]}}'
      const items = extractLedgerItemsFromTool('room_english', args)
      expect(items.length).assertEqual(2)
      expect(items[0].display).assertEqual('sofa')
      expect(items[0].subject).assertEqual('en')
      expect(items[0].skillKey).assertEqual('english_vocab')
      expect(items[1].display).assertEqual('coffee table')
    })

    it('room_english_words_only_humanizes_ids', 0, () => {
      const items = extractLedgerItemsFromTool('room_english', '{"words":["coffee_table","fridge"]}')
      expect(items.length).assertEqual(2)
      expect(items[0].display).assertEqual('coffee table')
      expect(items[1].display).assertEqual('fridge')
    })

    it('city_english_extracts_words', 0, () => {
      const items = extractLedgerItemsFromTool('city_english', '{"words":["traffic_light","hospital"]}')
      expect(items.length).assertEqual(2)
      expect(items[0].display).assertEqual('traffic light')
      expect(items[1].display).assertEqual('hospital')
      expect(items[0].mode).assertEqual('city_english')
    })

    it('construction_site_english_extracts_words_deduped', 0, () => {
      const args = '{"words":["tower_crane","traffic_cone","tower_crane"]}'
      const items = extractLedgerItemsFromTool('construction_site_english', args)
      expect(items.length).assertEqual(2)
      expect(items[0].display).assertEqual('tower crane')
      expect(items[1].display).assertEqual('traffic cone')
      expect(items[0].subject).assertEqual('en')
      expect(items[0].mode).assertEqual('construction_site_english')
      expect(items[0].skillKey).assertEqual('english_vocab')
    })

    it('construction_site_english_receipt_never_moves_mastery', 0, () => {
      const args = '{"words":["excavator"]}'
      const answers = extractLedgerAnswerItems('construction_site_english', args,
        '{"completed":true,"explored_count":1,"words":["excavator"]}')
      expect(answers.length).assertEqual(0)
    })

    it('exploration_receipt_never_moves_mastery', 0, () => {
      const roomArgs = '{"words":["sofa"]}'
      expect(extractLedgerAnswerItems('room_english', roomArgs, '{"completed":true,"explored_count":1}')
        .length).assertEqual(0)
      const cityArgs = '{"words":["hospital"]}'
      expect(extractLedgerAnswerItems('city_english', cityArgs, '{"completed":true,"explored_count":1}')
        .length).assertEqual(0)
    })
  })
}

/** 假的地图数据解析器：只认三个省 + 华北 5 省，模拟 ToolExecutionService 注入的真实解析器 */
const FAKE_GEO: GeoLedgerResolver = {
  resolveProvince: (ref: string): string => {
    if (ref === '140000' || ref === '山西' || ref === '山西省') {
      return '山西'
    }
    if (ref === '河北' || ref === '130000') {
      return '河北'
    }
    if (ref === '北京' || ref === '110000') {
      return '北京'
    }
    return ''
  },
  provincesInRegion: (region: string): string[] => {
    return region === '华北' ? ['北京', '天津', '河北', '山西', '内蒙古'] : []
  }
}
