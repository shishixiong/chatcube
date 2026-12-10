import { describe, it, expect } from '@ohos/hypium'
import {
  skillDimensionLevel,
  weakDimensionsFor,
  ledgerDimensionsForSubject,
  LearningItem,
  LEDGER_DIM_RECOGNIZE,
  LEDGER_DIM_LISTEN,
  LEDGER_DIM_READ,
  LEDGER_DIM_WRITE,
  LEDGER_DIMENSIONS
} from '../../../../main/ets/models/LearningLedgerModels'
import { skillDimensionFor } from '../../../../main/ets/utils/LedgerExtractUtils'

/**
 * 语文四维掌握度测试（2026-11-28）
 *
 * 背景：此前 skillDimensionFor 首行 `if (subject !== 'en') return ''`，
 * 语文的作答全进了台账却不累计任何维度，家长端「认/听/读/写」恒为 0。
 * 本轮让语文按题型分派维度，并把弱项判定按学科收窄
 * （语文没有「听」类工具，若按四维判，每个字都会被永久标成弱项）。
 *
 * 运行: DevEco Studio → 右键该文件 → Run 'hypium test'
 */

function zhItem(recognizeOk: number, recognizeTries: number,
  writeOk: number, writeTries: number): LearningItem {
  const item = new LearningItem()
  item.subject = 'zh'
  item.display = '山'
  item.recognizeOk = recognizeOk
  item.recognizeTries = recognizeTries
  item.writeOk = writeOk
  item.writeTries = writeTries
  return item
}

export default function chineseLedgerDimensionsTest(): void {
  describe('skillDimensionFor - 语文题型分派', () => {
    it('pinyin_quiz 看字选拼音 → 认', 0, () => {
      expect(skillDimensionFor('pinyin_quiz', 'pinyin_quiz', 'zh')).assertEqual(LEDGER_DIM_RECOGNIZE)
    })

    it('handwriting_practice 写字 → 写', 0, () => {
      expect(skillDimensionFor('handwriting_practice', 'handwriting_practice', 'zh')).assertEqual(LEDGER_DIM_WRITE)
    })

    it('picture_vocab(mode=zh) 看图选中文词 → 认', 0, () => {
      expect(skillDimensionFor('picture_vocab', 'picture_vocab.zh', 'zh')).assertEqual(LEDGER_DIM_RECOGNIZE)
    })

    it('chinese_quiz 四种 mode 分派', 0, () => {
      expect(skillDimensionFor('chinese_quiz', 'chinese_quiz.word_build', 'zh')).assertEqual(LEDGER_DIM_RECOGNIZE)
      expect(skillDimensionFor('chinese_quiz', 'chinese_quiz.lookalike', 'zh')).assertEqual(LEDGER_DIM_RECOGNIZE)
      expect(skillDimensionFor('chinese_quiz', 'chinese_quiz.antonym', 'zh')).assertEqual(LEDGER_DIM_RECOGNIZE)
      // 连词成句读的是句子
      expect(skillDimensionFor('chinese_quiz', 'chinese_quiz.sentence_order', 'zh')).assertEqual(LEDGER_DIM_READ)
    })

    it('讲解型工具不推进维度（看了不等于会了）', 0, () => {
      expect(skillDimensionFor('hanzi_card', 'hanzi_card', 'zh')).assertEqual('')
      expect(skillDimensionFor('pinyin_card', 'pinyin_card', 'zh')).assertEqual('')
      expect(skillDimensionFor('picture_talk', 'picture_talk', 'zh')).assertEqual('')
    })

    it('地理仍不推进四维（只有语文/英语有）', 0, () => {
      expect(skillDimensionFor('map_quiz', 'map_quiz.choice', 'geo')).assertEqual('')
      expect(skillDimensionFor('map_puzzle', 'map_puzzle', 'geo')).assertEqual('')
    })

    it('英语映射不受影响（回归）', 0, () => {
      expect(skillDimensionFor('english_quiz', 'english_quiz.spell_word', 'en')).assertEqual(LEDGER_DIM_WRITE)
      expect(skillDimensionFor('english_quiz', 'english_quiz.read_aloud', 'en')).assertEqual(LEDGER_DIM_READ)
    })
  })

  describe('ledgerDimensionsForSubject - 按学科收窄考察维度', () => {
    it('英语考察四维', 0, () => {
      const dims = ledgerDimensionsForSubject('en')
      expect(dims.length).assertEqual(4)
      expect(dims.indexOf(LEDGER_DIM_LISTEN) >= 0).assertTrue()
    })

    it('语文只考察「认/写」（暂无听写与朗读题型）', 0, () => {
      const dims = ledgerDimensionsForSubject('zh')
      expect(dims.length).assertEqual(2)
      expect(dims.indexOf(LEDGER_DIM_RECOGNIZE) >= 0).assertTrue()
      expect(dims.indexOf(LEDGER_DIM_WRITE) >= 0).assertTrue()
      expect(dims.indexOf(LEDGER_DIM_LISTEN) < 0).assertTrue()
    })

    it('未知学科退回四维全量', 0, () => {
      expect(ledgerDimensionsForSubject('geo').length).assertEqual(LEDGER_DIMENSIONS.length)
    })
  })

  describe('weakDimensionsFor - 语文弱项', () => {
    it('全新汉字只报「认/写」两个未测维度，不报「听」', 0, () => {
      const item = zhItem(0, 0, 0, 0)
      const weak = weakDimensionsFor(item)
      expect(weak.length).assertEqual(2)
      expect(weak.indexOf(LEDGER_DIM_LISTEN) < 0).assertTrue()
      expect(weak.indexOf(LEDGER_DIM_RECOGNIZE) >= 0).assertTrue()
      expect(weak.indexOf(LEDGER_DIM_WRITE) >= 0).assertTrue()
    })

    it('认得准但写不出来 → 弱项是「写」', 0, () => {
      const item = zhItem(5, 5, 0, 0)
      const weak = weakDimensionsFor(item)
      expect(weak.length).assertEqual(1)
      expect(weak[0]).assertEqual(LEDGER_DIM_WRITE)
    })

    it('认写都扎实 → 无弱项', 0, () => {
      const item = zhItem(5, 5, 5, 5)
      expect(weakDimensionsFor(item).length).assertEqual(0)
    })

    it('认得出错多 → 弱项是「认」', 0, () => {
      const item = zhItem(1, 4, 5, 5)
      const weak = weakDimensionsFor(item)
      expect(weak.indexOf(LEDGER_DIM_RECOGNIZE) >= 0).assertTrue()
    })

    it('英语全新词仍报四维未测（回归，不受语文收窄影响）', 0, () => {
      const item = new LearningItem()
      item.subject = 'en'
      item.display = 'apple'
      const weak = weakDimensionsFor(item)
      expect(weak.length).assertEqual(2)
      // 英语第一个未测维度是「认」
      expect(weak[0]).assertEqual(LEDGER_DIM_RECOGNIZE)
    })
  })

  describe('维度等级推导（语文同样适用）', () => {
    it('全对 → 5 级', 0, () => {
      expect(skillDimensionLevel(5, 5)).assertEqual(5)
    })

    it('一次都没测 → 0 级', 0, () => {
      expect(skillDimensionLevel(0, 0)).assertEqual(0)
    })

    it('半数以下正确 → 1-2 级', 0, () => {
      const level = skillDimensionLevel(1, 4)
      expect(level <= 2).assertTrue()
    })
  })
}
