import { describe, it, expect } from '@ohos/hypium'
import { LearningItem } from '../../../../main/ets/models/LearningLedgerModels'
import {
  familiarityKey,
  buildFamiliarityMap,
  resolveSceneOpeningCandidates,
  pickSceneWord
} from '../../../../main/ets/utils/SceneWordPicker'

/**
 * SceneWordPicker 纯逻辑单测
 * 运行: DevEco Studio → 右键该文件 → Run 'hypium test'
 * 纯逻辑也可用 .superpowers/harness/run-test.sh 在 Node 下跑。
 */
function item(display: string, mastery: number, nextReviewAt: number = 0): LearningItem {
  const row = new LearningItem()
  row.display = display
  row.mastery = mastery
  row.nextReviewAt = nextReviewAt
  return row
}

export default function sceneWordPickerTest() {
  const NOW = 1000000
  const DAY = 24 * 60 * 60 * 1000

  describe('familiarityKey', () => {
    it('场景 id 下划线转空格并小写', 0, () => {
      expect(familiarityKey('apple_tree')).assertEqual('apple tree')
    })
  })

  describe('buildFamiliarityMap', () => {
    it('按 display 小写建索引', 0, () => {
      const map = buildFamiliarityMap([item('Apple Tree', 3)])
      const hit = map.get('apple tree')
      expect(hit !== undefined).assertTrue()
      if (hit !== undefined) {
        expect(hit.mastery).assertEqual(3)
      }
    })
  })

  describe('resolveSceneOpeningCandidates', () => {
    it('AI 给 2 个以上词时只用这些词', 0, () => {
      const got = resolveSceneOpeningCandidates(['cow', 'pig'], ['cow', 'pig', 'bee'], '', true)
      expect(got.length).assertEqual(2)
      expect(got[0]).assertEqual('cow')
    })
    it('AI 只给 1 个词时保留它', 0, () => {
      const got = resolveSceneOpeningCandidates(['cow'], ['cow', 'pig'], '', true)
      expect(got.length).assertEqual(1)
      expect(got[0]).assertEqual('cow')
    })
    it('没 words、focus 默认时用整个场景词表', 0, () => {
      const got = resolveSceneOpeningCandidates([], ['cow', 'pig'], '', true)
      expect(got.length).assertEqual(2)
    })
    it('没 words、focus 是具体分区时不选词', 0, () => {
      const got = resolveSceneOpeningCandidates([], ['cow', 'pig'], 'pasture_zone', false)
      expect(got.length).assertEqual(0)
    })
  })

  describe('pickSceneWord', () => {
    it('没出现过的词优先于已掌握词', 0, () => {
      const map = buildFamiliarityMap([item('cow', 5), item('pig', 5)])
      map.delete('pig')
      expect(pickSceneWord(['cow', 'pig'], map, '', 0.5, NOW)).assertEqual('pig')
    })
    it('到期复习词优先', 0, () => {
      const map = buildFamiliarityMap([
        item('cow', 5, NOW - 1),
        item('pig', 0, NOW + DAY)
      ])
      expect(pickSceneWord(['cow', 'pig'], map, '', 0.5, NOW)).assertEqual('cow')
    })
    it('薄弱词优先于已掌握词', 0, () => {
      const map = buildFamiliarityMap([item('cow', 1), item('pig', 4)])
      expect(pickSceneWord(['cow', 'pig'], map, '', 0.5, NOW)).assertEqual('cow')
    })
    it('同一层内按 randomValue 取不同词', 0, () => {
      const map = buildFamiliarityMap([])
      const a = pickSceneWord(['a', 'b', 'c'], map, '', 0, NOW)
      const b = pickSceneWord(['a', 'b', 'c'], map, '', 0.5, NOW)
      const c = pickSceneWord(['a', 'b', 'c'], map, '', 0.99, NOW)
      expect(a).assertEqual('a')
      expect(b).assertEqual('b')
      expect(c).assertEqual('c')
    })
    it('避开上次打开的词', 0, () => {
      const map = buildFamiliarityMap([])
      expect(pickSceneWord(['a', 'b'], map, 'a', 0, NOW)).assertEqual('b')
    })
    it('上次词已不在候选池时忽略它', 0, () => {
      const map = buildFamiliarityMap([])
      expect(pickSceneWord(['a', 'b'], map, 'stale_id', 0, NOW)).assertEqual('a')
    })
    it('只剩上次那个词时仍然返回它', 0, () => {
      const map = buildFamiliarityMap([])
      expect(pickSceneWord(['a'], map, 'a', 0, NOW)).assertEqual('a')
    })
    it('空候选返回空串', 0, () => {
      expect(pickSceneWord([], buildFamiliarityMap([]), '', 0.5, NOW)).assertEqual('')
    })
    it('下划线 id 能命中台账里的空格 display', 0, () => {
      const map = buildFamiliarityMap([item('apple tree', 1)])
      // apple_tree 命中台账 → tier 1；cow 没出现 → tier 0 优先。
      // 若 key 匹配失败，apple_tree 也会是 tier 0，randomValue=0 会返回 apple_tree。
      expect(pickSceneWord(['apple_tree', 'cow'], map, '', 0, NOW)).assertEqual('cow')
    })
  })
}
