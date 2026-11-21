import { describe, it, expect } from '@ohos/hypium'
import {
  parsePronunciationDictionary,
  wordSimilarity,
  scoreReadAloud,
  isReadAloudMatchV2
} from '../../../../main/ets/utils/ReadAloudScorer'

/**
 * ReadAloudScorer 音素级模糊评分单元测试
 * 运行: DevEco Studio → 右键该文件 → Run 'hypium test'
 * 纯逻辑也可用 .superpowers/harness/run-test.sh 在 Node 下跑。
 */
function makeDict(): Map<string, string[]> {
  const dict = new Map<string, string[]>()
  dict.set('cat', ['K', 'AE', 'T'])
  dict.set('cap', ['K', 'AE', 'P'])
  dict.set('bat', ['B', 'AE', 'T'])
  dict.set('cut', ['K', 'AH', 'T'])
  dict.set('cot', ['K', 'AA', 'T'])
  dict.set('hat', ['HH', 'AE', 'T'])
  dict.set('cup', ['K', 'AH', 'P'])
  dict.set('pet', ['P', 'EH', 'T'])
  dict.set('dog', ['D', 'AO', 'G'])
  dict.set('ship', ['SH', 'IH', 'P'])
  dict.set('sheep', ['SH', 'IY', 'P'])
  dict.set('three', ['TH', 'R', 'IY'])
  dict.set('tree', ['T', 'R', 'IY'])
  dict.set('apple', ['AE', 'P', 'AH', 'L'])
  dict.set('apples', ['AE', 'P', 'AH', 'L', 'Z'])
  dict.set('i', ['AY'])
  dict.set('like', ['L', 'AY', 'K'])
  dict.set('see', ['S', 'IY'])
  dict.set('the', ['DH', 'AH'])
  dict.set('a', ['AH'])
  dict.set('red', ['R', 'EH', 'D'])
  dict.set('bus', ['B', 'AH', 'S'])
  dict.set('caterpillar', ['K', 'AE', 'T', 'ER', 'P', 'IH', 'L', 'ER'])
  dict.set('windsock', ['W', 'IH', 'N', 'D', 'S', 'AA', 'K'])
  dict.set('dont', ['D', 'OW', 'N', 'T'])
  dict.set('beehive', ['B', 'IY', 'HH', 'AY', 'V'])
  dict.set('be', ['B', 'IY'])
  dict.set('high', ['HH', 'AY'])
  dict.set('ice', ['AY', 'S'])
  dict.set('cream', ['K', 'R', 'IY', 'M'])
  return dict
}

export default function readAloudScorerTest() {
  describe('parsePronunciationDictionary', () => {
    it('解析 word<TAB>音素, 跳过空行/注释/坏行, 重复词取首条', 0, () => {
      const raw = 'cat\tK AE T\n\n# comment\nbadline\ndog\tD AO G\ncat\tK AE P\n'
      const dict = parsePronunciationDictionary(raw)
      expect(dict.size).assertEqual(2)
      const cat = dict.get('cat')
      expect(cat !== undefined).assertTrue()
      if (cat !== undefined) {
        expect(cat.length).assertEqual(3)
        expect(cat[2]).assertEqual('T')
      }
    })
  })

  describe('wordSimilarity', () => {
    it('近音词 cat/cap 高分', 0, () => {
      expect(wordSimilarity('cap', 'cat', makeDict()) >= 0.8).assertTrue()
    })
    it('元音近音 ship/sheep 高分', 0, () => {
      expect(wordSimilarity('sheep', 'ship', makeDict()) >= 0.8).assertTrue()
    })
    it('th/t 混淆 three/tree 高分', 0, () => {
      expect(wordSimilarity('tree', 'three', makeDict()) >= 0.8).assertTrue()
    })
    it('单复数 apple/apples 高分', 0, () => {
      expect(wordSimilarity('apple', 'apples', makeDict()) >= 0.8).assertTrue()
    })
    it('不同实词 cat/dog 低分', 0, () => {
      expect(wordSimilarity('dog', 'cat', makeDict()) < 0.6).assertTrue()
    })
    it('词首辅音错 (bat/cat) 判低分', 0, () => {
      expect(wordSimilarity('bat', 'cat', makeDict()) < 0.75).assertTrue()
    })
    it('词尾辅音近音 (cap/cat) 判高分', 0, () => {
      expect(wordSimilarity('cap', 'cat', makeDict()) >= 0.75).assertTrue()
    })
    it('词典外的词走拼写兜底 (差一个字符)', 0, () => {
      expect(wordSimilarity('windsocks', 'windsock', makeDict()) >= 0.75).assertTrue()
    })
  })

  describe('scoreReadAloud', () => {
    it('完全一致通过', 0, () => {
      expect(scoreReadAloud('I like apples', 'I like apples.', makeDict()).correct).assertTrue()
    })
    it('大小写标点差异通过', 0, () => {
      expect(scoreReadAloud('I LIKE APPLES!', 'I like apples', makeDict()).correct).assertTrue()
    })
    it('前后粘词通过 (目标词序列包含)', 0, () => {
      expect(scoreReadAloud('Well, I like apples very much', 'I like apples', makeDict()).correct)
        .assertTrue()
    })
    it('cat 不被 caterpillar 子串误判', 0, () => {
      expect(scoreReadAloud('caterpillar', 'cat', makeDict()).correct).assertFalse()
    })
    it('单词近音 cap/cat 通过', 0, () => {
      expect(scoreReadAloud('cap', 'cat', makeDict()).correct).assertTrue()
    })
    it('整句里的单复数差异通过', 0, () => {
      expect(scoreReadAloud('I like apple', 'I like apples', makeDict()).correct).assertTrue()
    })
    it('冠词差异通过 (功能词低权重)', 0, () => {
      expect(scoreReadAloud('I see a cat', 'I see the cat', makeDict()).correct).assertTrue()
    })
    it('词尾近音 cap 在句子里通过', 0, () => {
      expect(scoreReadAloud('I see a cap', 'I see a cat', makeDict()).correct).assertTrue()
    })
    it('词首语音不同的 bat 在句子里判错', 0, () => {
      expect(scoreReadAloud('I see a bat', 'I see a cat', makeDict()).correct).assertFalse()
    })
    it('实词说错必须判错', 0, () => {
      expect(scoreReadAloud('I see the dog', 'I see the cat', makeDict()).correct).assertFalse()
    })
    it('漏读实词判错', 0, () => {
      expect(scoreReadAloud('I like', 'I like apples', makeDict()).correct).assertFalse()
    })
    it('完全不同判错', 0, () => {
      expect(scoreReadAloud('red bus', 'I like apples', makeDict()).correct).assertFalse()
    })
    it('空串判错', 0, () => {
      expect(scoreReadAloud('', 'I like apples', makeDict()).correct).assertFalse()
      expect(scoreReadAloud('I like apples', '', makeDict()).correct).assertFalse()
    })
    it('纯中文转写判错 (无英文音素可比)', 0, () => {
      expect(scoreReadAloud('苹果', 'apple', makeDict()).correct).assertFalse()
    })
    it('近似失败标记 nearMiss', 0, () => {
      expect(scoreReadAloud('I like', 'I like apples', makeDict()).nearMiss).assertTrue()
    })
    it('命中时 nearMiss 为 false', 0, () => {
      expect(scoreReadAloud('I like apples', 'I like apples', makeDict()).nearMiss).assertFalse()
    })
    it('isReadAloudMatchV2 便捷入口', 0, () => {
      expect(isReadAloudMatchV2('cap', 'cat', makeDict())).assertTrue()
      expect(isReadAloudMatchV2('dog', 'cat', makeDict())).assertFalse()
    })
  })

  describe('跨词拆分与合并', () => {
    it('ASR 把一个词拆成两个词 be high → beehive 通过', 0, () => {
      expect(scoreReadAloud('be high', 'beehive', makeDict()).correct).assertTrue()
    })
    it('句子里的 be high → beehive 通过', 0, () => {
      expect(scoreReadAloud('the be high', 'the beehive', makeDict()).correct).assertTrue()
    })
    it('长句里的拆分词通过', 0, () => {
      expect(scoreReadAloud('be high is small', 'the beehive is small', makeDict()).correct).assertTrue()
    })
    it('听到词不在词典时按拼接拼写兜底', 0, () => {
      const dict = makeDict()
      dict.delete('beehive')
      expect(scoreReadAloud('beehive', 'bee hive', dict).correct).assertTrue()
    })
    it('ASR 把两个词合成一个词 icecream → ice cream 通过', 0, () => {
      expect(scoreReadAloud('icecream', 'ice cream', makeDict()).correct).assertTrue()
    })
    it('拆开的词顺序颠倒仍判错', 0, () => {
      expect(scoreReadAloud('high bee', 'beehive', makeDict()).correct).assertFalse()
    })
    it('跨词拆分不放松无关词 (bee line vs beehive)', 0, () => {
      expect(scoreReadAloud('bee line', 'beehive', makeDict()).correct).assertFalse()
    })
  })
}
