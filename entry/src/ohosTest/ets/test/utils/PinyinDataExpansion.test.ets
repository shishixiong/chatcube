import { describe, it, expect } from '@ohos/hypium'
import {
  getPinyin,
  getPinyinReadings,
  isPinyinOf,
  isPolyphonic,
  hasPinyin,
  getPinyinChars,
  getPinyinDataStats
} from '../../../../main/ets/config/PinyinData'

/**
 * PinyinData 扩容与多音字测试（2026-11-28）
 *
 * 背景：字典从 111 字（单读音）扩到 700 字（统编版一年级识字表），
 * 并支持多音字。之前「长/行/重/了/着」只能按单一读音处理，出题会误判。
 *
 * 运行: DevEco Studio → 右键该文件 → Run 'hypium test'
 */

const PINYIN_PATTERN = /^[a-züāáǎàēéěèīíǐìōóǒòūúǔùǖǘǚǜ]+$/

export default function pinyinDataExpansionTest() {
  describe('PinyinData - 扩容规模', () => {
    it('字典至少覆盖一年级识字表 700 字', 0, () => {
      const stats = getPinyinDataStats()
      expect(stats.charCount >= 700).assertTrue()
    })

    it('多音字数量合理 (141 个左右)', 0, () => {
      const stats = getPinyinDataStats()
      expect(stats.polyphonicCount > 100).assertTrue()
      expect(stats.polyphonicCount < 250).assertTrue()
    })

    it('字表无重复', 0, () => {
      const chars = getPinyinChars()
      const set = new Set<string>(chars)
      expect(set.size).assertEqual(chars.length)
    })
  })

  describe('PinyinData - 一年级高频字必须收录', () => {
    // 这些字在旧字典（111 字）里全部缺失，是本轮扩容的直接目标
    it('一二年级写字表高频字已收录', 0, () => {
      const mustHave: string[] = ['早', '秋', '气', '叶', '少', '果', '左', '右', '红', '绿',
        '黄', '黑', '短', '高', '前', '后', '里', '外', '来', '去', '树', '春', '夏', '冬',
        '男', '老', '爷', '哥', '姐', '弟']
      let missing: string = ''
      for (let i = 0; i < mustHave.length; i++) {
        if (!hasPinyin(mustHave[i])) {
          missing += mustHave[i]
        }
      }
      expect(missing).assertEqual('')
    })
  })

  describe('PinyinData - 多音字', () => {
    it('「长」有 cháng 和 zhǎng 两个读音', 0, () => {
      const readings = getPinyinReadings('长')
      expect(readings.indexOf('cháng') >= 0).assertTrue()
      expect(readings.indexOf('zhǎng') >= 0).assertTrue()
    })

    it('「长」两个读音都判为合法', 0, () => {
      expect(isPinyinOf('长', 'cháng')).assertTrue()
      expect(isPinyinOf('长', 'zhǎng')).assertTrue()
    })

    it('「长」的非读音被判非法', 0, () => {
      expect(isPinyinOf('长', 'chāng')).assertFalse()
    })

    it('「行」「重」「了」「着」都是多音字', 0, () => {
      expect(isPolyphonic('行')).assertTrue()
      expect(isPolyphonic('重')).assertTrue()
      expect(isPolyphonic('了')).assertTrue()
      expect(isPolyphonic('着')).assertTrue()
    })

    it('单音字不算多音字', 0, () => {
      expect(isPolyphonic('山')).assertFalse()
      expect(isPolyphonic('水')).assertFalse()
    })

    it('getPinyin 返回主读音', 0, () => {
      // 「长」在一年级教材里优先教 cháng（长短）
      expect(getPinyin('长')).assertEqual('cháng')
      // 「了」教材里是轻声 le（走了）
      expect(getPinyin('了')).assertEqual('le')
    })

    it('字典外字符 isPinyinOf 返回 false', 0, () => {
      expect(isPinyinOf('龘', 'dá')).assertFalse()
    })
  })

  describe('PinyinData - 读音格式', () => {
    it('每个字的首读音都符合拼音格式', 0, () => {
      const chars = getPinyinChars()
      let bad: string = ''
      for (let i = 0; i < chars.length; i++) {
        const p = getPinyin(chars[i])
        if (p === null) {
          bad += chars[i]
          continue
        }
        const m = p.match(PINYIN_PATTERN)
        if (m === null) {
          bad += chars[i]
        }
      }
      expect(bad).assertEqual('')
    })

    it('每个读音都带声调（多音字亦然）', 0, () => {
      const chars = getPinyinChars()
      let bad: string = ''
      for (let i = 0; i < chars.length; i++) {
        const readings = getPinyinReadings(chars[i])
        for (let j = 0; j < readings.length; j++) {
          if (readings[j].match(PINYIN_PATTERN) === null) {
            bad += chars[i]
            break
          }
        }
      }
      expect(bad).assertEqual('')
    })
  })
}
