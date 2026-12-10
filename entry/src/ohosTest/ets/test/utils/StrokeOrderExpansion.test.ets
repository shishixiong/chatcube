import { describe, it, expect } from '@ohos/hypium'
import {
  getStrokeOrder,
  hasStrokeOrder,
  getStrokeOrderChars,
  getXieziChars,
  isHanziWithStrokeOrder,
  getStrokeOrderStats
} from '../../../../main/ets/config/StrokeOrderData'

/**
 * StrokeOrderData 扩容测试（2026-11-28）
 *
 * 背景：笔顺从 221 字（其中 78 个是地图省名用字）扩到
 * 统编版一二年级写字表 799 字，笔画名改用 cnchar-order 的权威数据
 * （之前是「横/竖/折/撇/捺点」粗分类 + 「笔画N」兜底）。
 *
 * 运行: DevEco Studio → 右键该文件 → Run 'hypium test'
 */

/** 合法笔画名白名单（cnchar-order 的 28 个规范名） */
const VALID_LABELS: string[] = [
  '横', '竖', '撇', '捺', '点', '提', '横折', '横钩', '横撇', '横折钩', '横折提',
  '横折弯', '横折折', '横折折撇', '横折折折', '横折折折钩', '竖钩', '竖提', '竖折',
  '竖折撇', '竖折折', '竖折折钩', '竖弯', '竖弯钩', '撇折', '撇点', '弯钩', '斜钩',
  '卧钩', '横撇弯钩', '横斜钩'
]

export default function strokeOrderExpansionTest() {
  describe('StrokeOrderData - 扩容规模', () => {
    it('写字表至少 799 字', 0, () => {
      const stats = getStrokeOrderStats()
      expect(stats.xieziCount >= 799).assertTrue()
    })

    it('地图省名用字保留下来 (地图拼图仍依赖)', 0, () => {
      const stats = getStrokeOrderStats()
      expect(stats.manualHanziCount >= 70).assertTrue()
    })

    it('拉丁字母描红条目保留', 0, () => {
      const stats = getStrokeOrderStats()
      expect(stats.latinCount).assertEqual(52)
      expect(hasStrokeOrder('a')).assertTrue()
      expect(hasStrokeOrder('Z')).assertTrue()
    })

    it('写字表字表无重复', 0, () => {
      const chars = getXieziChars()
      const set = new Set<string>(chars)
      expect(set.size).assertEqual(chars.length)
    })
  })

  describe('StrokeOrderData - 一年级写字表命中', () => {
    it('旧字典缺失的一年级写字表生字已补齐', 0, () => {
      // 这些字在扩容前没有笔顺数据
      const mustHave: string[] = ['书', '刀', '尺', '本', '林', '土', '力', '心', '中',
        '五', '立', '正', '在', '后', '我', '好', '长', '比', '巴', '把', '个', '雨',
        '们', '问', '有', '半', '从', '才', '明', '同', '学', '自', '己', '衣', '白',
        '的', '又', '和', '船', '地', '住', '妈', '发', '年']
      let missing: string = ''
      for (let i = 0; i < mustHave.length; i++) {
        if (!isHanziWithStrokeOrder(mustHave[i])) {
          missing += mustHave[i]
        }
      }
      expect(missing).assertEqual('')
    })
  })

  describe('StrokeOrderData - 笔画名正确性', () => {
    it('所有笔画的 label 都在规范名白名单内', 0, () => {
      const chars = getStrokeOrderChars()
      let bad: string = ''
      for (let i = 0; i < chars.length; i++) {
        const strokes = getStrokeOrder(chars[i])
        if (strokes === null) {
          continue
        }
        for (let j = 0; j < strokes.length; j++) {
          if (VALID_LABELS.indexOf(strokes[j].label) < 0) {
            bad += chars[i]
            break
          }
        }
      }
      expect(bad).assertEqual('')
    })

    it('不再有「笔画N」兜底名', 0, () => {
      const chars = getStrokeOrderChars()
      let bad: string = ''
      for (let i = 0; i < chars.length; i++) {
        const strokes = getStrokeOrder(chars[i])
        if (strokes === null) {
          continue
        }
        for (let j = 0; j < strokes.length; j++) {
          if (strokes[j].label.indexOf('笔画') === 0) {
            bad += chars[i]
            break
          }
        }
      }
      expect(bad).assertEqual('')
    })

    it('不再有「点2」内部代号', 0, () => {
      const chars = getStrokeOrderChars()
      let bad: string = ''
      for (let i = 0; i < chars.length; i++) {
        const strokes = getStrokeOrder(chars[i])
        if (strokes === null) {
          continue
        }
        for (let j = 0; j < strokes.length; j++) {
          if (strokes[j].label === '点2') {
            bad += chars[i]
            break
          }
        }
      }
      expect(bad).assertEqual('')
    })

    it('「人」是撇捺', 0, () => {
      const strokes = getStrokeOrder('人')
      expect(strokes !== null).assertTrue()
      expect(strokes![0].label).assertEqual('撇')
      expect(strokes![1].label).assertEqual('捺')
    })

    it('「心」的卧钩被正确识别 (不是斜钩)', 0, () => {
      const strokes = getStrokeOrder('心')
      expect(strokes !== null).assertTrue()
      expect(strokes![1].label).assertEqual('卧钩')
    })

    it('「我」的斜钩被正确识别 (不是卧钩)', 0, () => {
      const strokes = getStrokeOrder('我')
      expect(strokes !== null).assertTrue()
      expect(strokes![4].label).assertEqual('斜钩')
    })

    it('「写」的横钩被正确识别 (不是横撇)', 0, () => {
      const strokes = getStrokeOrder('写')
      expect(strokes !== null).assertTrue()
      expect(strokes![1].label).assertEqual('横钩')
    })

    it('「又」的横撇被正确识别 (不是横钩)', 0, () => {
      const strokes = getStrokeOrder('又')
      expect(strokes !== null).assertTrue()
      expect(strokes![0].label).assertEqual('横撇')
    })
  })

  describe('StrokeOrderData - 结构一致性', () => {
    it('每字笔画数在 1-40 之间', 0, () => {
      const chars = getStrokeOrderChars()
      let bad: string = ''
      for (let i = 0; i < chars.length; i++) {
        const strokes = getStrokeOrder(chars[i])
        if (strokes === null || strokes.length < 1 || strokes.length > 40) {
          bad += chars[i]
        }
      }
      expect(bad).assertEqual('')
    })

    it('每笔都有非空 path', 0, () => {
      const chars = getStrokeOrderChars()
      let bad: string = ''
      for (let i = 0; i < chars.length; i++) {
        const strokes = getStrokeOrder(chars[i])
        if (strokes === null) {
          continue
        }
        for (let j = 0; j < strokes.length; j++) {
          if (strokes[j].path === undefined || strokes[j].path.length < 10) {
            bad += chars[i]
            break
          }
        }
      }
      expect(bad).assertEqual('')
    })

    it('字典外字符返回 null', 0, () => {
      expect(hasStrokeOrder('龘')).assertFalse()
      expect(getStrokeOrder('龘')).assertNull()
    })

    it('多字字符串返回 null (不是单字)', 0, () => {
      expect(getStrokeOrder('山水')).assertNull()
    })
  })
}
