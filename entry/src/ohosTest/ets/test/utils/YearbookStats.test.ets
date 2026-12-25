import { describe, it, expect } from '@ohos/hypium'
import {
  isYearbookWindow,
  computeYearbookRange,
  parseYearbookExtras,
  summarizeYearbookExtras,
  buildYearbookPayload,
  levelLabel,
  hasAnyMathSkill,
  buildMathSkill,
  buildSubjectProgress
} from '../../../../main/ets/utils/YearbookStats'
import {
  YearbookEvent, YearbookProfileLike, YearbookSkillLike, YearbookMathSkill,
  YearbookSubjectProgress, emptyLedgerCounts, emptyYearbookExtras
} from '../../../../main/ets/models/YearbookModels'

function ev(createdAt: number, activityType: string, stars: number): YearbookEvent {
  const row: YearbookEvent = {
    createdAt, activityType, stars
  }
  return row
}

function profileOf(skills: Record<string, YearbookSkillLike>, name: string): YearbookProfileLike {
  const p: YearbookProfileLike = { childName: name, skills }
  return p
}

export default function yearbookStatsTest() {
  describe('isYearbookWindow', () => {
    it('false on Dec 14', 0, () => {
      expect(isYearbookWindow(new Date(2026, 11, 14, 23, 59).getTime())).assertFalse()
    })
    it('true on Dec 15', 0, () => {
      expect(isYearbookWindow(new Date(2026, 11, 15, 0, 0).getTime())).assertTrue()
    })
    it('true on Jan 15 next year', 0, () => {
      expect(isYearbookWindow(new Date(2027, 0, 15, 23, 59).getTime())).assertTrue()
    })
    it('false on Jan 16', 0, () => {
      expect(isYearbookWindow(new Date(2027, 0, 16, 0, 0).getTime())).assertFalse()
    })
    it('false in June', 0, () => {
      expect(isYearbookWindow(new Date(2026, 5, 1, 12, 0).getTime())).assertFalse()
    })
  })

  describe('computeYearbookRange', () => {
    it('Dec 2026 view spans Jan..Dec 2026', 0, () => {
      const r = computeYearbookRange(new Date(2026, 11, 21, 10, 0).getTime())
      expect(r.startMs).assertEqual(new Date(2026, 0, 1, 0, 0, 0, 0).getTime())
      expect(r.label).assertEqual('2026.01 — 2026.12')
    })
    it('Jan 2027 view spans Feb 2026..Jan 2027', 0, () => {
      const r = computeYearbookRange(new Date(2027, 0, 5, 8, 0).getTime())
      expect(r.startMs).assertEqual(new Date(2026, 1, 1, 0, 0, 0, 0).getTime())
      expect(r.label).assertEqual('2026.02 — 2027.01')
    })
  })

  describe('extras', () => {
    it('parses empty json to all-empty extras', 0, () => {
      const e = parseYearbookExtras('')
      expect(e.cities.length).assertEqual(0)
      expect(e.heightEndCm).assertEqual(0)
    })
    it('sanitizes negatives, blank and duplicate cities', 0, () => {
      const e = parseYearbookExtras('{"heightStartCm":-1,"cities":[" 杭州 ","","杭州","厦门"],"subwayTrips":-3}')
      expect(e.heightStartCm).assertEqual(0)
      expect(e.subwayTrips).assertEqual(0)
      expect(e.cities.length).assertEqual(2)
    })
    it('parses and sanitizes subwayLines list', 0, () => {
      const e = parseYearbookExtras('{"subwayLines":[" 上海1号线 ","","上海2号线",123,"上海1号线"]}')
      expect(e.subwayLines.length).assertEqual(2)
      expect(e.subwayLines[0]).assertEqual('上海1号线')
      expect(e.subwayLines[1]).assertEqual('上海2号线')
      expect(parseYearbookExtras('{}').subwayLines.length).assertEqual(0)
    })
    it('flags travel on cities only / growth on height pair only', 0, () => {
      const e = emptyYearbookExtras()
      e.cities = ['杭州']
      expect(summarizeYearbookExtras(e).hasTravel).assertTrue()
      expect(summarizeYearbookExtras(e).hasGrowth).assertFalse()
      const g = emptyYearbookExtras()
      g.heightStartCm = 112
      expect(summarizeYearbookExtras(g).hasGrowth).assertFalse()
      g.heightEndCm = 118
      expect(summarizeYearbookExtras(g).hasGrowth).assertTrue()
      expect(summarizeYearbookExtras(g).hasTravel).assertFalse()
    })
  })

  describe('buildYearbookPayload', () => {
    const now: number = new Date(2026, 11, 21, 10, 0).getTime()
    it('empty events -> zeroed 12 buckets', 0, () => {
      const p = buildYearbookPayload('', [], null, emptyYearbookExtras(), now)
      expect(p.learning.learningDays).assertEqual(0)
      expect(p.learning.totalStars).assertEqual(0)
      expect(p.learning.monthly.length).assertEqual(12)
      expect(p.learning.monthly[0].key).assertEqual('2026-01')
      expect(p.learning.monthly[11].key).assertEqual('2026-12')
      expect(p.learning.categories.length).assertEqual(5)
      expect(p.hasTravel).assertFalse()
      expect(p.hasGrowth).assertFalse()
    })
    it('buckets known + legacy + unknown types; picture_vocab only english', 0, () => {
      const events: YearbookEvent[] = [
        ev(new Date(2026, 2, 3, 9, 0).getTime(), 'math_quiz', 1),
        ev(new Date(2026, 2, 3, 9, 5).getTime(), 'shape_quiz', 1),
        ev(new Date(2026, 2, 3, 9, 6).getTime(), 'room3d_english', 1),
        ev(new Date(2026, 2, 4, 9, 0).getTime(), 'pinyin_reading', 1),
        ev(new Date(2026, 2, 4, 9, 1).getTime(), 'picture_vocab', 1),
        ev(new Date(2026, 2, 5, 9, 0).getTime(), 'maze', 2),
        ev(new Date(2026, 2, 5, 9, 1).getTime(), 'chat_correct', 1),
        ev(new Date(2026, 2, 5, 9, 2).getTime(), 'map_quiz', 1),
        ev(new Date(2026, 2, 5, 9, 3).getTime(), 'some_future_type', 0)
      ]
      const p = buildYearbookPayload('小明', events, null, emptyYearbookExtras(), now)
      const byId: Record<string, number> = {}
      for (let i = 0; i < p.learning.categories.length; i++) {
        byId[p.learning.categories[i].id] = p.learning.categories[i].count
      }
      expect(byId['math']).assertEqual(2)
      expect(byId['english']).assertEqual(2)
      expect(byId['chinese']).assertEqual(1)
      expect(byId['games']).assertEqual(1)
      expect(byId['other']).assertEqual(3)
      expect(p.learning.totalStars).assertEqual(9)
      expect(p.learning.learningDays).assertEqual(3)
      expect(p.learning.monthly[2].count).assertEqual(9)
      expect(p.learning.monthly[2].stars).assertEqual(9)
      expect(p.childName).assertEqual('小明')
    })
    it('maps robot_coder to games category', 0, () => {
      const events: YearbookEvent[] = [
        ev(new Date(2026, 2, 5, 9, 0).getTime(), 'robot_coder', 3)
      ]
      const p = buildYearbookPayload('小明', events, null, emptyYearbookExtras(), now)
      const byId: Record<string, number> = {}
      for (let i = 0; i < p.learning.categories.length; i++) {
        byId[p.learning.categories[i].id] = p.learning.categories[i].count
      }
      expect(byId['games']).assertEqual(1)
      expect(byId['other']).assertEqual(0)
      expect(p.learning.totalStars).assertEqual(3)
    })
    it('drops out-of-range events and reconciles monthly sum', 0, () => {
      const events: YearbookEvent[] = [
        ev(new Date(2025, 10, 20, 9, 0).getTime(), 'math_quiz', 1),
        ev(new Date(2026, 0, 1, 0, 0).getTime(), 'math_quiz', 1),
        ev(new Date(2026, 11, 21, 10, 0, 1).getTime(), 'maze', 2)
      ]
      const p = buildYearbookPayload('小明', events, null, emptyYearbookExtras(), now)
      expect(p.learning.totalStars).assertEqual(1)
      let sumStars: number = 0
      for (let i = 0; i < p.learning.monthly.length; i++) {
        sumStars += p.learning.monthly[i].stars
      }
      expect(sumStars).assertEqual(p.learning.totalStars)
    })
    it('masteredSkills = level>=2 sorted desc; assessed = level>0', 0, () => {
      const skills: Record<string, YearbookSkillLike> = {}
      const sAdd: YearbookSkillLike = { label: '加法', level: 4 }
      const sPin: YearbookSkillLike = { label: '拼音认读', level: 2 }
      const sCount: YearbookSkillLike = { label: '数数', level: 5 }
      const sVocab: YearbookSkillLike = { label: '英语词汇', level: 1 }
      skills['math_addition'] = sAdd
      skills['pinyin'] = sPin
      skills['math_counting'] = sCount
      skills['english_vocab'] = sVocab
      const profile = profileOf(skills, '小明')
      const p = buildYearbookPayload('小明', [], profile, emptyYearbookExtras(), now)
      expect(p.learning.masteredSkills.length).assertEqual(3)
      expect(p.learning.masteredSkills[0]).assertEqual('数数')
      expect(p.learning.masteredSkills[1]).assertEqual('加法')
      expect(p.learning.assessedSkillCount).assertEqual(4)
    })
  })
  describe('math skills', () => {
    it('levelLabel maps 0..5', 0, () => {
      expect(levelLabel(0)).assertEqual('未开始')
      expect(levelLabel(1)).assertEqual('入门')
      expect(levelLabel(2)).assertEqual('初步')
      expect(levelLabel(3)).assertEqual('中等')
      expect(levelLabel(4)).assertEqual('良好')
      expect(levelLabel(5)).assertEqual('精通')
      expect(levelLabel(-1)).assertEqual('未开始')
      expect(levelLabel(9)).assertEqual('精通')
    })
    it('buildMathSkill clamps level and progress', 0, () => {
      const s = buildMathSkill('add', '加法', 7, -2, ' 100 以内进位 ', 15, 10, true)
      expect(s.level).assertEqual(5)
      expect(s.levelLabel).assertEqual('精通')
      expect(s.trackLevel).assertEqual(0)
      expect(s.trackLabel).assertEqual('100 以内进位')
      expect(s.correctAtLevel).assertEqual(10)
      expect(s.needed).assertEqual(10)
      expect(s.hasTrackDetail).assertTrue()
    })
    it('hasAnyMathSkill false when all zero and no track detail', 0, () => {
      const a = buildMathSkill('add', '加法', 0, 1, '10 以内一步', 0, 10, false)
      const b = buildMathSkill('sub', '减法', 0, 1, '10 以内一步', 0, 10, false)
      expect(hasAnyMathSkill([a, b])).assertFalse()
      const c = buildMathSkill('clock', '认识时间', 0, 1, '整点', 0, 10, true)
      expect(hasAnyMathSkill([a, b, c])).assertTrue()
      const d = buildMathSkill('shape', '认识形状', 2, 1, '认图形名字', 0, 10, false)
      expect(hasAnyMathSkill([a, d])).assertTrue()
    })
    it('payload carries mathSkills and hasMath', 0, () => {
      const now: number = new Date(2026, 11, 21, 10, 0).getTime()
      const s = buildMathSkill('add', '加法', 4, 5, '100 以内进位/退位', 3, 10, true)
      const p0 = buildYearbookPayload('小明', [], null, emptyYearbookExtras(), now)
      expect(p0.mathSkills.length).assertEqual(0)
      expect(p0.hasMath).assertFalse()
      const p = buildYearbookPayload('小明', [], null, emptyYearbookExtras(), now, [s])
      expect(p.mathSkills.length).assertEqual(1)
      expect(p.mathSkills[0].label).assertEqual('加法')
      expect(p.hasMath).assertTrue()
    })
  })
  describe('subject progress', () => {
    const now: number = new Date(2026, 11, 21, 10, 0).getTime()
    it('splits counts by halves, attaches ledger and skills', 0, () => {
      const events: YearbookEvent[] = [
        ev(new Date(2026, 1, 10, 9, 0).getTime(), 'math_quiz', 1),
        ev(new Date(2026, 2, 10, 9, 0).getTime(), 'english_quiz', 1),
        ev(new Date(2026, 9, 10, 9, 0).getTime(), 'english_quiz', 1),
        ev(new Date(2026, 10, 10, 9, 0).getTime(), 'picture_vocab', 1),
        ev(new Date(2026, 11, 10, 9, 0).getTime(), 'pinyin_quiz', 1)
      ]
      const ledger = emptyLedgerCounts()
      ledger.enItem = 10
      ledger.enPracticed = 6
      ledger.enMastered = 3
      ledger.zhItem = 8
      ledger.zhPracticed = 5
      ledger.zhMastered = 2
      const skills: Record<string, YearbookSkillLike> = {}
      const vocab: YearbookSkillLike = { label: '英语词汇', level: 3 }
      skills['english_vocab'] = vocab
      const profile = profileOf(skills, '小明')
      const list: YearbookSubjectProgress[] = buildSubjectProgress(events, profile, ledger, now)
      expect(list.length).assertEqual(3)
      const math = list[0]
      expect(math.id).assertEqual('math')
      expect(math.activityCount).assertEqual(1)
      expect(math.firstHalfCount).assertEqual(1)
      expect(math.secondHalfCount).assertEqual(0)
      expect(math.delta).assertEqual(-1)
      expect(math.masteredCount).assertEqual(0)
      const en = list[1]
      expect(en.id).assertEqual('english')
      expect(en.activityCount).assertEqual(3)
      expect(en.firstHalfCount).assertEqual(1)
      expect(en.secondHalfCount).assertEqual(2)
      expect(en.delta).assertEqual(1)
      expect(en.masteredCount).assertEqual(3)
      expect(en.practicedCount).assertEqual(6)
      expect(en.itemCount).assertEqual(10)
      expect(en.skills.length).assertEqual(5)
      expect(en.skills[1].label).assertEqual('英语词汇')
      expect(en.skills[1].level).assertEqual(3)
      expect(en.skills[1].levelLabel).assertEqual('中等')
      const zh = list[2]
      expect(zh.id).assertEqual('chinese')
      expect(zh.activityCount).assertEqual(1)
      expect(zh.secondHalfCount).assertEqual(1)
      expect(zh.masteredCount).assertEqual(2)
      expect(zh.itemCount).assertEqual(8)
    })
    it('payload sets hasEnglish / hasChinese from subject data', 0, () => {
      const ledger = emptyLedgerCounts()
      const progress = buildSubjectProgress([], null, ledger, now)
      const p0 = buildYearbookPayload('小明', [], null, emptyYearbookExtras(), now, [], progress)
      expect(p0.hasEnglish).assertFalse()
      expect(p0.hasChinese).assertFalse()
      ledger.enMastered = 4
      const progress2 = buildSubjectProgress([], null, ledger, now)
      const p1 = buildYearbookPayload('小明', [], null, emptyYearbookExtras(), now, [], progress2)
      expect(p1.hasEnglish).assertTrue()
      expect(p1.hasChinese).assertFalse()
    })
  })
}
