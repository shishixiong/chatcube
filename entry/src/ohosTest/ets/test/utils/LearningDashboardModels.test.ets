import { describe, it, expect } from '@ohos/hypium'
import {
  DASH_SUBJECT_CHINESE,
  DASH_SUBJECT_ENGLISH,
  DASH_SUBJECT_MATH,
  DailyPractice,
  LearningDashboard,
  buildDailyPractice,
  buildDimensionAxes,
  buildSubjectCapabilities,
  computeStreakDays,
  computeTotalAccuracy,
  createEmptyDashboard,
  dashSubjectLabel,
  dashSubjectOfActivity,
  dimensionCoverageRatio,
  isScoredActivity,
  levelPercent,
  ratioPercent,
  startOfDayMs,
  ymdOf,
  DAY_MS
} from '../../../../main/ets/models/LearningDashboardModels'
import { LearningItem, LEDGER_DIM_LISTEN, LEDGER_DIM_READ, LEDGER_DIM_RECOGNIZE,
  LEDGER_DIM_WRITE } from '../../../../main/ets/models/LearningLedgerModels'
import { StarEventRow } from '../../../../main/ets/models/StarEventModels'

/**
 * 学习看板聚合逻辑测试（2026-12-04）
 *
 * 重点覆盖三类「最容易骗到家长」的情形：
 * 1. 无样本必须与 0 分区分（accuracy = -1 vs 0，level = -1 vs 0，tries = 0）
 * 2. 未考察的维度（语文的听/读）不能算成弱项
 * 3. 三科归属口径（map_* 不算语文、小游戏不算任何学科）
 */

/** 构造一条星星事件；ts 默认 0，由用例按需覆盖 */
function starEvent(activityType: string, stars: number, createdAt: number): StarEventRow {
  const row: StarEventRow = {
    id: 0,
    createdAt: createdAt,
    activityType: activityType,
    stars: stars,
    toolCallId: '',
    sessionId: '',
    skillKey: '',
    metadataJson: ''
  }
  return row
}

/** 构造一条台账行；四维计数默认全 0 */
function ledgerItem(subject: string, display: string, recognizeOk: number, recognizeTries: number,
  writeOk: number, writeTries: number): LearningItem {
  const item = new LearningItem()
  item.subject = subject
  item.display = display
  item.recognizeOk = recognizeOk
  item.recognizeTries = recognizeTries
  item.writeOk = writeOk
  item.writeTries = writeTries
  return item
}

function emptyLedgerMaps(): Map<string, number>[] {
  const counts: Map<string, number> = new Map()
  const mastered: Map<string, number> = new Map()
  const maps: Map<string, number>[] = [counts, mastered]
  return maps
}

/** 固定「现在」为 2026-12-04 14:00 本地时间，避免用例随运行时刻漂移 */
const NOW_BASE: number = new Date(2026, 11, 4, 14, 0, 0, 0).getTime()

export default function learningDashboardModelsTest(): void {
  describe('dashSubjectOfActivity - 三科归属', () => {
    it('math_quiz 归数学', 0, () => {
      expect(dashSubjectOfActivity('math_quiz')).assertEqual(DASH_SUBJECT_MATH)
    })

    it('vertical_math 归数学', 0, () => {
      expect(dashSubjectOfActivity('vertical_math')).assertEqual(DASH_SUBJECT_MATH)
    })

    it('english_quiz 与 listening_quiz 归英语', 0, () => {
      expect(dashSubjectOfActivity('english_quiz')).assertEqual(DASH_SUBJECT_ENGLISH)
      expect(dashSubjectOfActivity('listening_quiz')).assertEqual(DASH_SUBJECT_ENGLISH)
      expect(dashSubjectOfActivity('english_roleplay')).assertEqual(DASH_SUBJECT_ENGLISH)
    })

    it('pinyin_quiz / chinese_quiz 归语文', 0, () => {
      expect(dashSubjectOfActivity('pinyin_quiz')).assertEqual(DASH_SUBJECT_CHINESE)
      expect(dashSubjectOfActivity('chinese_quiz')).assertEqual(DASH_SUBJECT_CHINESE)
    })

    it('map_quiz 不归语文（地理已从语文白名单摘出）', 0, () => {
      expect(dashSubjectOfActivity('map_quiz')).assertEqual('')
    })

    it('小游戏与聊天答对不归任何学科', 0, () => {
      expect(dashSubjectOfActivity('maze')).assertEqual('')
      expect(dashSubjectOfActivity('chat_correct')).assertEqual('')
      expect(dashSubjectOfActivity('snake_game')).assertEqual('')
    })
  })

  describe('buildSubjectCapabilities - 正确率与无样本区分', () => {
    it('无任何事件时 accuracy 为 -1 而非 0', 0, () => {
      const maps = emptyLedgerMaps()
      const caps = buildSubjectCapabilities([], startOfDayMs(NOW_BASE) - 6 * DAY_MS,
        maps[0], maps[1])
      expect(caps.length).assertEqual(3)
      expect(caps[0].accuracy).assertEqual(-1)
      expect(caps[0].practiceCount).assertEqual(0)
    })

    it('练了但全错时 accuracy 为 0（与无样本区分）', 0, () => {
      const maps = emptyLedgerMaps()
      const events: StarEventRow[] = []
      for (let i = 0; i < 3; i++) {
        events.push(starEvent('math_quiz', 0, NOW_BASE - i * 1000))
      }
      const caps = buildSubjectCapabilities(events, startOfDayMs(NOW_BASE) - 6 * DAY_MS,
        maps[0], maps[1])
      expect(caps[0].practiceCount).assertEqual(3)
      expect(caps[0].correctCount).assertEqual(0)
      expect(caps[0].scoredCount).assertEqual(3)
      expect(caps[0].accuracy).assertEqual(0)
    })

    it('完成型活动不算正确率（真实数据里语文 14 次练习会算出 100% 假象）', 0, () => {
      const maps = emptyLedgerMaps()
      // handwriting_practice 练完即授星，没有答错的概念
      const events: StarEventRow[] = [
        starEvent('handwriting_practice', 1, NOW_BASE),
        starEvent('handwriting_practice', 1, NOW_BASE - 1000),
        starEvent('hanzi_card', 1, NOW_BASE - 2000)
      ]
      const caps = buildSubjectCapabilities(events, startOfDayMs(NOW_BASE) - 6 * DAY_MS,
        maps[0], maps[1])
      expect(caps[2].practiceCount).assertEqual(3)
      // 全是完成型 → 没有评分样本 → -1，而不是 100%
      expect(caps[2].scoredCount).assertEqual(0)
      expect(caps[2].accuracy).assertEqual(-1)
    })

    it('同一学科混合完成型与答题型时，分母只算答题型', 0, () => {
      const maps = emptyLedgerMaps()
      const events: StarEventRow[] = [
        starEvent('pinyin_quiz', 1, NOW_BASE),        // 有对错，答对
        starEvent('pinyin_quiz', 0, NOW_BASE - 1000), // 有对错，答错
        starEvent('handwriting_practice', 1, NOW_BASE - 2000), // 完成型
        starEvent('hanzi_card', 1, NOW_BASE - 3000)            // 完成型
      ]
      const caps = buildSubjectCapabilities(events, startOfDayMs(NOW_BASE) - 6 * DAY_MS,
        maps[0], maps[1])
      expect(caps[2].practiceCount).assertEqual(4)
      expect(caps[2].scoredCount).assertEqual(2)
      expect(caps[2].accuracy).assertEqual(0.5)
    })

    it('isScoredActivity 口径：答题型为真，完成型/讲解型为假', 0, () => {
      expect(isScoredActivity('math_quiz')).assertTrue()
      expect(isScoredActivity('english_quiz')).assertTrue()
      expect(isScoredActivity('pinyin_quiz')).assertTrue()
      expect(isScoredActivity('chinese_quiz')).assertTrue()
      expect(isScoredActivity('shape_quiz')).assertTrue()
      expect(isScoredActivity('handwriting_practice')).assertFalse()
      expect(isScoredActivity('hanzi_card')).assertFalse()
      expect(isScoredActivity('pinyin_card')).assertFalse()
      expect(isScoredActivity('picture_talk')).assertFalse()
      expect(isScoredActivity('chat_correct')).assertFalse()
    })

    it('历史 activity_type 也能归到正确学科（真实库里有 20+ 条这类记录）', 0, () => {
      expect(dashSubjectOfActivity('shape_quiz')).assertEqual(DASH_SUBJECT_MATH)
      expect(dashSubjectOfActivity('shape_teach')).assertEqual(DASH_SUBJECT_MATH)
      expect(dashSubjectOfActivity('vertical_arithmetic')).assertEqual(DASH_SUBJECT_MATH)
      expect(dashSubjectOfActivity('math_level_game')).assertEqual(DASH_SUBJECT_MATH)
      expect(dashSubjectOfActivity('pinyin_reading')).assertEqual(DASH_SUBJECT_CHINESE)
      expect(dashSubjectOfActivity('chinese_literacy')).assertEqual(DASH_SUBJECT_CHINESE)
      expect(dashSubjectOfActivity('room3d_english')).assertEqual(DASH_SUBJECT_ENGLISH)
    })

    it('答对率按事件计（3 对 1 错 = 0.75）', 0, () => {
      const maps = emptyLedgerMaps()
      const events: StarEventRow[] = [
        starEvent('math_quiz', 1, NOW_BASE),
        starEvent('math_quiz', 1, NOW_BASE - 1000),
        starEvent('math_quiz', 1, NOW_BASE - 2000),
        starEvent('math_quiz', 0, NOW_BASE - 3000)
      ]
      const caps = buildSubjectCapabilities(events, startOfDayMs(NOW_BASE) - 6 * DAY_MS,
        maps[0], maps[1])
      expect(caps[0].practiceCount).assertEqual(4)
      expect(caps[0].accuracy).assertEqual(0.75)
    })

    it('窗口外的练习不计入练习量/正确率，但仍计入累计星星与最近练习时间', 0, () => {
      const maps = emptyLedgerMaps()
      const windowStart: number = startOfDayMs(NOW_BASE) - 6 * DAY_MS
      const events: StarEventRow[] = [
        starEvent('english_quiz', 1, windowStart - 10 * DAY_MS)
      ]
      const caps = buildSubjectCapabilities(events, windowStart, maps[0], maps[1])
      expect(caps[1].practiceCount).assertEqual(0)
      expect(caps[1].accuracy).assertEqual(-1)
      expect(caps[1].stars).assertEqual(1)
      expect(caps[1].lastPracticedAt).assertEqual(windowStart - 10 * DAY_MS)
    })

    it('台账条目数与掌握数来自入参 Map', 0, () => {
      const counts: Map<string, number> = new Map()
      const mastered: Map<string, number> = new Map()
      counts.set(DASH_SUBJECT_ENGLISH, 42)
      mastered.set(DASH_SUBJECT_ENGLISH, 7)
      const caps = buildSubjectCapabilities([], startOfDayMs(NOW_BASE), counts, mastered)
      expect(caps[1].itemCount).assertEqual(42)
      expect(caps[1].masteredCount).assertEqual(7)
    })
  })

  describe('buildDimensionAxes - 未考察维度不能算弱项', () => {
    it('语文只开认/写两维，听/读 level 为 -1', 0, () => {
      const items: LearningItem[] = [ledgerItem('zh', '山', 3, 4, 5, 5)]
      const axes = buildDimensionAxes(items, 'zh')
      expect(axes.length).assertEqual(4)
      expect(axes[0].dimension).assertEqual(LEDGER_DIM_RECOGNIZE)
      expect(axes[0].level).assertEqual(4)
      expect(axes[1].dimension).assertEqual(LEDGER_DIM_LISTEN)
      expect(axes[1].level).assertEqual(-1)
      expect(axes[2].dimension).assertEqual(LEDGER_DIM_READ)
      expect(axes[2].level).assertEqual(-1)
      expect(axes[3].dimension).assertEqual(LEDGER_DIM_WRITE)
      expect(axes[3].level).assertEqual(5)
    })

    it('语文的听/读标为「功能未上线」而非「未开」，避免家长误会', 0, () => {
      const axes = buildDimensionAxes([], 'zh')
      expect(axes[1].untestedButPlanned).assertTrue()
      expect(axes[2].untestedButPlanned).assertTrue()
      // 认/写是真实考察的维度，不该带这个标记
      expect(axes[0].untestedButPlanned).assertFalse()
      expect(axes[3].untestedButPlanned).assertFalse()
    })

    it('英语四维都不带「未上线」标记（四维齐全）', 0, () => {
      const axes = buildDimensionAxes([], 'en')
      for (let i = 0; i < axes.length; i++) {
        expect(axes[i].untestedButPlanned).assertFalse()
      }
    })

    it('英语四维全开，无数据时 level 为 0 且 tries 为 0', 0, () => {
      const axes = buildDimensionAxes([], 'en')
      expect(axes.length).assertEqual(4)
      for (let i = 0; i < axes.length; i++) {
        expect(axes[i].level).assertEqual(0)
        expect(axes[i].tries).assertEqual(0)
      }
    })

    it('按维度汇总所有条目后算 level（非逐条平均）', 0, () => {
      // 两条目认维合计 5/5 → ratio 1.0 → level 5
      // 若按逐条 level 平均会得到 (5+1)/2 = 3
      const items: LearningItem[] = [
        ledgerItem('en', 'cat', 5, 5, 0, 0),
        ledgerItem('en', 'dog', 0, 0, 0, 0)
      ]
      const axes = buildDimensionAxes(items, 'en')
      expect(axes[0].tries).assertEqual(5)
      expect(axes[0].ok).assertEqual(5)
      expect(axes[0].level).assertEqual(5)
    })

    it('单次答对只给 level 2（样本量门槛，不封顶）', 0, () => {
      const items: LearningItem[] = [ledgerItem('en', 'cat', 1, 1, 0, 0)]
      const axes = buildDimensionAxes(items, 'en')
      expect(axes[0].level).assertEqual(2)
    })
  })

  describe('buildDailyPractice - 每日柱状数据', () => {
    it('生成 windowDays 个连续日期，末位是今天', 0, () => {
      const daily = buildDailyPractice([], 7, NOW_BASE)
      expect(daily.length).assertEqual(7)
      expect(daily[6].ymd).assertEqual(ymdOf(NOW_BASE))
      expect(daily[0].ymd).assertEqual(ymdOf(startOfDayMs(NOW_BASE) - 6 * DAY_MS))
    })

    it('事件按自然日归位，正确数只统计 stars>0', 0, () => {
      const events: StarEventRow[] = [
        starEvent('math_quiz', 1, NOW_BASE),
        starEvent('math_quiz', 0, NOW_BASE),
        starEvent('english_quiz', 1, NOW_BASE - DAY_MS)
      ]
      const daily = buildDailyPractice(events, 7, NOW_BASE)
      expect(daily[6].count).assertEqual(2)
      expect(daily[6].correct).assertEqual(1)
      expect(daily[5].count).assertEqual(1)
      expect(daily[5].correct).assertEqual(1)
    })

    it('小游戏事件不进柱状图', 0, () => {
      const events: StarEventRow[] = [starEvent('maze', 3, NOW_BASE)]
      const daily = buildDailyPractice(events, 7, NOW_BASE)
      expect(daily[6].count).assertEqual(0)
    })

    it('窗口外事件被忽略', 0, () => {
      const events: StarEventRow[] = [starEvent('math_quiz', 1, NOW_BASE - 30 * DAY_MS)]
      const daily = buildDailyPractice(events, 7, NOW_BASE)
      let total: number = 0
      for (let i = 0; i < daily.length; i++) {
        total += daily[i].count
      }
      expect(total).assertEqual(0)
    })
  })

  describe('computeStreakDays - 连续天数', () => {
    it('全部为 0 时连续 0 天', 0, () => {
      const daily = buildDailyPractice([], 7, NOW_BASE)
      expect(computeStreakDays(daily, NOW_BASE)).assertEqual(0)
    })

    it('今天+昨天+前天都有 → 3 天', 0, () => {
      const events: StarEventRow[] = [
        starEvent('math_quiz', 1, NOW_BASE),
        starEvent('math_quiz', 1, NOW_BASE - DAY_MS),
        starEvent('math_quiz', 1, NOW_BASE - 2 * DAY_MS)
      ]
      const daily = buildDailyPractice(events, 7, NOW_BASE)
      expect(computeStreakDays(daily, NOW_BASE)).assertEqual(3)
    })

    it('今天没练但昨天前天练了 → 从昨天起算 2 天（不因今天没开始就清零）', 0, () => {
      const events: StarEventRow[] = [
        starEvent('math_quiz', 1, NOW_BASE - DAY_MS),
        starEvent('math_quiz', 1, NOW_BASE - 2 * DAY_MS)
      ]
      const daily = buildDailyPractice(events, 7, NOW_BASE)
      expect(computeStreakDays(daily, NOW_BASE)).assertEqual(2)
    })

    it('中间断一天则只算到断点', 0, () => {
      const events: StarEventRow[] = [
        starEvent('math_quiz', 1, NOW_BASE),
        starEvent('math_quiz', 1, NOW_BASE - 3 * DAY_MS)
      ]
      const daily = buildDailyPractice(events, 7, NOW_BASE)
      expect(computeStreakDays(daily, NOW_BASE)).assertEqual(1)
    })
  })

  describe('computeTotalAccuracy 与百分比工具', () => {
    it('三科合计正确率按总样本算，不是各科平均', 0, () => {
      const maps = emptyLedgerMaps()
      const events: StarEventRow[] = [
        starEvent('math_quiz', 1, NOW_BASE),
        starEvent('math_quiz', 1, NOW_BASE),
        starEvent('math_quiz', 1, NOW_BASE),
        starEvent('english_quiz', 0, NOW_BASE)
      ]
      const caps = buildSubjectCapabilities(events, startOfDayMs(NOW_BASE), maps[0], maps[1])
      expect(computeTotalAccuracy(caps)).assertEqual(0.75)
    })

    it('无样本合计正确率为 -1', 0, () => {
      const maps = emptyLedgerMaps()
      const caps = buildSubjectCapabilities([], startOfDayMs(NOW_BASE), maps[0], maps[1])
      expect(computeTotalAccuracy(caps)).assertEqual(-1)
    })

    it('合计正确率的分母只算有对错的活动，完成型不进分母', 0, () => {
      const maps = emptyLedgerMaps()
      const events: StarEventRow[] = [
        starEvent('math_quiz', 1, NOW_BASE),
        starEvent('math_quiz', 0, NOW_BASE),
        starEvent('handwriting_practice', 1, NOW_BASE),  // 完成型，不该抬高正确率
        starEvent('hanzi_card', 1, NOW_BASE)
      ]
      const caps = buildSubjectCapabilities(events, startOfDayMs(NOW_BASE), maps[0], maps[1])
      // 若把完成型算进去会得到 3/4=0.75（假象），真值应为 1/2=0.5
      expect(computeTotalAccuracy(caps)).assertEqual(0.5)
    })

    it('维度覆盖度：语文只考过写 → 1/2；英语 write 未测 → 3/4', 0, () => {
      const zhItems: LearningItem[] = [ledgerItem('zh', '山', 0, 0, 1, 1)]
      expect(dimensionCoverageRatio(buildDimensionAxes(zhItems, 'zh'))).assertEqual(0.5)

      const enItems: LearningItem[] = []
      const enItem = ledgerItem('en', 'cat', 1, 1, 0, 0)
      enItem.listenOk = 1
      enItem.listenTries = 1
      enItem.readOk = 1
      enItem.readTries = 1
      enItems.push(enItem)
      // 英语四维全考察，认/听/读 测过、写没测 → 3/4
      expect(dimensionCoverageRatio(buildDimensionAxes(enItems, 'en'))).assertEqual(0.75)
    })

    it('ratioPercent 对 0/负数返回 0，且钳到 100', 0, () => {
      expect(ratioPercent(0, 10)).assertEqual(0)
      expect(ratioPercent(-1, 10)).assertEqual(0)
      expect(ratioPercent(5, 0)).assertEqual(0)
      expect(ratioPercent(15, 10)).assertEqual(100)
      expect(ratioPercent(5, 10)).assertEqual(50)
    })

    it('levelPercent 对 0 级返回 0，满级返回 100', 0, () => {
      expect(levelPercent(0, 15)).assertEqual(0)
      expect(levelPercent(15, 15)).assertEqual(100)
      expect(levelPercent(3, 10)).assertEqual(30)
      expect(levelPercent(3, 0)).assertEqual(0)
    })
  })

  describe('createEmptyDashboard - 空看板骨架', () => {
    it('三个学科槽位齐全且顺序为 数学/英语/语文', 0, () => {
      const dashboard: LearningDashboard = createEmptyDashboard(7, NOW_BASE)
      expect(dashboard.subjects.length).assertEqual(3)
      expect(dashboard.subjects[0].subject).assertEqual(DASH_SUBJECT_MATH)
      expect(dashboard.subjects[1].subject).assertEqual(DASH_SUBJECT_ENGLISH)
      expect(dashboard.subjects[2].subject).assertEqual(DASH_SUBJECT_CHINESE)
    })

    it('窗口起点是 days-1 天前的 0 点', 0, () => {
      const dashboard: LearningDashboard = createEmptyDashboard(7, NOW_BASE)
      expect(dashboard.windowStartMs).assertEqual(startOfDayMs(NOW_BASE) - 6 * DAY_MS)
    })

    it('学科显示名正确', 0, () => {
      expect(dashSubjectLabel(DASH_SUBJECT_MATH)).assertEqual('数学')
      expect(dashSubjectLabel(DASH_SUBJECT_ENGLISH)).assertEqual('英语')
      expect(dashSubjectLabel(DASH_SUBJECT_CHINESE)).assertEqual('语文')
      expect(dashSubjectLabel('other')).assertEqual('other')
    })
  })
}
