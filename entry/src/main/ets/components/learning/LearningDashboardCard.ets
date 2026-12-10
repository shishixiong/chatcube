/**
 * LearningDashboardCard - 学习看板（家长端）
 *
 * 放在 LearningProfilePage 顶部。回答家长一个问题：「我家孩子三科到底什么水平？」
 *
 * 布局（自上而下，先结论后细节）：
 *   1. 窗口切换 + 活跃天数
 *   2. 概览条 — 窗口内总练习数 / 总正确率 / 连续天数 / 最后练习时间
 *   3. 三科卡片 — 数学 / 英语 / 语文，各带练习量、正确率、真练过的条目
 *   4. 练习节奏柱状图 — 近 N 天
 *   5. 英语四维雷达 + 覆盖面提示
 *   6. 语文双维条（不画雷达）
 *   7. 数学轨道进度 — 8 条轨道，标出哪些是真练出来的
 *
 * 数据真实性纪律（每条都有真实数据库支撑，改这里之前先看 .workbuddy/memory/2026-12-04.md）：
 *   - accuracy = -1 → 「暂无」，绝不显示 0%（那是「练了全错」不是「没练」）
 *   - level = -1 →「未上线」；tries = 0 →「未测」；与「0 分」视觉可分
 *   - 台账 itemCount 是「曝光条目」，practicedCount 才是「真考过的」——
 *     真实数据 176 个英语词只有 7 个真考过认。只报前者是撒谎。
 *   - mastery=5 真实数据恒为 0（Leitner 需连续多轮），不能把「掌握数」当主指标，
 *     否则家长看到「掌握 0」以为全白学了。
 *   - 数学轨道等级可能来自画像推导（真实数据 muldiv Lv.10 但只有 1 道题），
 *     必须用 practicedQuestions 标出「真练过几题」。
 *   - 最后练习时间可能早于窗口（真实数据最后一次是 11-28），必须单独提示。
 */

import { getAppUiState } from '../../state/AppUiState'
import {
  DailyPractice,
  DASH_SUBJECT_CHINESE,
  DASH_SUBJECT_ENGLISH,
  DASH_SUBJECT_MATH,
  DimensionAxis,
  LearningDashboard,
  MathTrackProgress,
  SubjectCapability,
  dashSubjectLabel,
  dimensionCoverageRatio,
  levelPercent,
  ratioPercent,
  DAY_MS
} from '../../models/LearningDashboardModels'
import { RadarChart } from './RadarChart'

/** 学科配色（与 KidsBrandTokens 三科色一致，家长端沿用同一套视觉语言） */
const MATH_ACCENT: string = '#1D64BE'
const ENGLISH_ACCENT: string = '#22735D'
const CHINESE_ACCENT: string = '#B53917'

function accentOf(subject: string): string {
  if (subject === DASH_SUBJECT_MATH) {
    return MATH_ACCENT
  }
  if (subject === DASH_SUBJECT_ENGLISH) {
    return ENGLISH_ACCENT
  }
  if (subject === DASH_SUBJECT_CHINESE) {
    return CHINESE_ACCENT
  }
  return '#6F6A60'
}

function iconOf(subject: string): Resource {
  if (subject === DASH_SUBJECT_MATH) {
    return $r('sys.symbol.plus')
  }
  if (subject === DASH_SUBJECT_ENGLISH) {
    return $r('sys.symbol.text_alignleft')
  }
  return $r('sys.symbol.character_textbox')
}

@ComponentV2
export struct LearningDashboardCard {
  @Param dashboard: LearningDashboard = new LearningDashboard()
  @Param isLoading: boolean = false
  /** 切换统计窗口（7 / 30 / 90 天） */
  @Event onWindowChange: (days: number) => void = () => {}

  private get themeSurface(): string {
    return getAppUiState().themeSurface
  }

  private get themeBackground(): string {
    return getAppUiState().themeBackground
  }

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isDark(): boolean {
    return getAppUiState().isDarkMode
  }

  private get textPrimary(): ResourceStr {
    return $r('app.color.text_primary')
  }

  private get textSecondary(): ResourceStr {
    return $r('app.color.text_secondary')
  }

  private get textTertiary(): ResourceStr {
    return $r('app.color.text_tertiary')
  }

  private get dividerColor(): ResourceStr {
    return $r('app.color.divider')
  }

  /**
   * 正确率文案。
   * -1 = 窗口内没有「有对错」的练习 → 「暂无」，绝不能写 0%，
   * 也不能拿完成型活动的 100% 冒充正确率（真实数据里语文会因此显示 100%）。
   */
  private accuracyText(cap: SubjectCapability): string {
    if (cap.accuracy < 0) {
      return '暂无'
    }
    return `${Math.round(cap.accuracy * 100)}%`
  }

  /** 正确率的补充说明：样本量 + 完成型活动多少次（避免误读） */
  private accuracyHint(cap: SubjectCapability): string {
    if (cap.scoredCount <= 0) {
      return cap.practiceCount > 0 ? '只有完成型活动' : '无练习'
    }
    return `${cap.scoredCorrectCount}/${cap.scoredCount} 题`
  }

  private practiceText(cap: SubjectCapability): string {
    if (cap.practiceCount <= 0) {
      return '本期未练'
    }
    return `${cap.practiceCount} 次`
  }

  /** 距最后一次练习多少天；-1 = 从无记录 */
  private daysSinceLastActive(): number {
    const last: number = this.dashboard.lastActiveAt
    if (last <= 0) {
      return -1
    }
    return Math.floor((this.dashboard.computedAt - last) / DAY_MS)
  }

  /**
   * 是否有可展示的数据。
   * 不能拿 mathTracks.length 判断：getProgressSummary 对全新孩子也返回
   * 8 条「初始等级」轨道，恒 > 0，空状态永远不出现。
   */
  private hasAnyData(): boolean {
    const caps: SubjectCapability[] = this.dashboard.subjects
    for (let i = 0; i < caps.length; i++) {
      if (caps[i].practicedCount > 0 || caps[i].itemCount > 0) {
        return true
      }
    }
    return this.dashboard.lastActiveAt > 0
  }

  private maxDailyCount(): number {
    let max: number = 0
    const daily: DailyPractice[] = this.dashboard.daily
    for (let i = 0; i < daily.length; i++) {
      if (daily[i].count > max) {
        max = daily[i].count
      }
    }
    return max
  }

  /** 窗口内活跃天数 */
  private activeDayCount(): number {
    let n: number = 0
    const daily: DailyPractice[] = this.dashboard.daily
    for (let i = 0; i < daily.length; i++) {
      if (daily[i].count > 0) {
        n += 1
      }
    }
    return n
  }

  @Builder
  private SectionHeader(title: string, hint: string) {
    Row() {
      Text(title)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.textPrimary)
        .layoutWeight(1)
      if (hint !== '') {
        Text(hint)
          .fontSize(11)
          .fontColor(this.textTertiary)
      }
    }
    .width('100%')
    .margin({ bottom: 10 })
    .alignItems(VerticalAlign.Center)
  }

  /** 标题 + 窗口切换 */
  @Builder
  private HeaderRow() {
    Row({ space: 6 }) {
      Text('学习看板')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.textPrimary)
      Blank()
      if (this.isLoading) {
        LoadingProgress()
          .width(16)
          .height(16)
          .color(this.textTertiary)
      } else {
        ForEach([7, 30, 90], (days: number) => {
          Text(`${days}天`)
            .fontSize(11)
            .fontColor(this.dashboard.windowDays === days ? Color.White : this.textSecondary)
            .padding({ left: 9, right: 9, top: 3, bottom: 3 })
            .borderRadius(9)
            .backgroundColor(this.dashboard.windowDays === days ? this.themePrimary : this.themeSurface)
            .border({ width: this.dashboard.windowDays === days ? 0 : 1, color: this.dividerColor })
            .onClick(() => {
              if (this.dashboard.windowDays !== days) {
                this.onWindowChange(days)
              }
            })
        }, (days: number) => `win_${days}`)
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  /** 概览：三数字 + 最后练习时间 */
  @Builder
  private OverviewCard() {
    Column({ space: 10 }) {
      Row() {
        this.OverviewCell(`${this.dashboard.totalPractice}`, '次练习',
          `近 ${this.dashboard.windowDays} 天`)
        Divider().vertical(true).height(28).color(this.dividerColor)
        this.OverviewCell(
          this.dashboard.totalAccuracy < 0 ? '—' : `${Math.round(this.dashboard.totalAccuracy * 100)}%`,
          '正确率',
          this.dashboard.totalAccuracy < 0 ? '暂无样本' : '有对错的活动')
        Divider().vertical(true).height(28).color(this.dividerColor)
        this.OverviewCell(`${this.dashboard.streakDays}`, '天连续',
          this.dashboard.streakDays > 0 ? '保持住' : '今天练一次?')
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.daysSinceLastActive() >= 0) {
        Row({ space: 4 }) {
          SymbolGlyph($r('sys.symbol.clock'))
            .fontSize(10)
            .fontColor([this.textTertiary])
          Text(this.lastActiveText())
            .fontSize(10)
            .fontColor(this.textTertiary)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
    }
    .width('100%')
    .padding(14)
    .backgroundColor(this.themeSurface)
    .borderRadius(16)
    .border({ width: 1, color: this.dividerColor })
    .alignItems(HorizontalAlign.Start)
  }

  private lastActiveText(): string {
    const days: number = this.daysSinceLastActive()
    if (days === 0) {
      return '今天练过'
    }
    if (days === 1) {
      return '最后练习：昨天'
    }
    return `最后练习：${days} 天前`
  }

  @Builder
  private OverviewCell(value: string, label: string, hint: string) {
    Column({ space: 2 }) {
      Text(value)
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.textPrimary)
      Text(label)
        .fontSize(11)
        .fontColor(this.textSecondary)
      Text(hint)
        .fontSize(10)
        .fontColor(this.textTertiary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  /** 单科卡片 */
  @Builder
  private SubjectTile(cap: SubjectCapability) {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        SymbolGlyph(iconOf(cap.subject))
          .fontSize(13)
          .fontColor([accentOf(cap.subject)])
        Text(dashSubjectLabel(cap.subject))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textPrimary)
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 4 }) {
        Text(this.accuracyText(cap))
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(cap.accuracy < 0 ? this.textTertiary : accentOf(cap.subject))
        Text('正确率')
          .fontSize(10)
          .fontColor(this.textTertiary)
      }
      .width('100%')
      .alignItems(VerticalAlign.Bottom)

      Text(this.accuracyHint(cap))
        .fontSize(9)
        .fontColor(this.textTertiary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      Text(this.practiceText(cap))
        .fontSize(11)
        .fontColor(this.textSecondary)

      Text(this.subjectFootnote(cap))
        .fontSize(10)
        .fontColor(this.textTertiary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
    }
    .layoutWeight(1)
    .padding(10)
    .backgroundColor(this.themeBackground)
    .borderRadius(12)
    .alignItems(HorizontalAlign.Start)
  }

  /**
   * 学科卡脚注。语英优先报 practicedCount（真考过的条目），
   * 曝光数只在没有实练时才提，且写「学过」而非「掌握」。
   */
  private subjectFootnote(cap: SubjectCapability): string {
    if (cap.subject === DASH_SUBJECT_MATH) {
      return this.mathLevelSummary()
    }
    if (cap.practicedCount > 0) {
      return `练过 ${cap.practicedCount} 条`
    }
    if (cap.itemCount > 0) {
      return `学过 ${cap.itemCount} 条·未考`
    }
    return '还没开始'
  }

  /** 数学：几条轨道真练过（等级高不等于练过，可能是画像推导的起点） */
  private mathLevelSummary(): string {
    const tracks: MathTrackProgress[] = this.dashboard.mathTracks
    if (tracks.length === 0) {
      return '未开始'
    }
    let touched: number = 0
    for (let i = 0; i < tracks.length; i++) {
      if (tracks[i].practicedQuestions > 0) {
        touched += 1
      }
    }
    if (touched === 0) {
      return '未开始做题'
    }
    return `${touched}/${tracks.length} 轨道练过`
  }

  /** 每日柱状图 */
  @Builder
  private DailyCard() {
    Column() {
      this.SectionHeader('练习节奏', `活跃 ${this.activeDayCount()} 天`)
      Row({ space: 2 }) {
        ForEach(this.dashboard.daily, (day: DailyPractice) => {
          Column({ space: 3 }) {
            Column() {
              Column()
                .width('100%')
                .height(`${this.barPercent(day.count)}%`)
                .backgroundColor(day.count > 0 ? accentOf(DASH_SUBJECT_MATH) : 'transparent')
                .borderRadius(2)
            }
            .width('100%')
            .height(52)
            .justifyContent(FlexAlign.End)
            .alignItems(HorizontalAlign.Center)

            // 30/90 天每天都标周几会糊成一团，只在 7 天窗口标
            if (this.dashboard.windowDays <= 7) {
              Text(day.weekdayLabel)
                .fontSize(9)
                .fontColor(this.textTertiary)
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Center)
        }, (day: DailyPractice) => day.ymd)
      }
      .width('100%')
      .alignItems(VerticalAlign.Bottom)

      // 长窗口用起止日期代替逐日标签
      if (this.dashboard.windowDays > 7 && this.dashboard.daily.length > 0) {
        Row() {
          Text(this.shortDate(this.dashboard.daily[0].ymd))
            .fontSize(9)
            .fontColor(this.textTertiary)
          Blank()
          Text(this.shortDate(this.dashboard.daily[this.dashboard.daily.length - 1].ymd))
            .fontSize(9)
            .fontColor(this.textTertiary)
        }
        .width('100%')
        .margin({ top: 4 })
      }
    }
    .width('100%')
    .padding(14)
    .backgroundColor(this.themeSurface)
    .borderRadius(16)
    .border({ width: 1, color: this.dividerColor })
    .alignItems(HorizontalAlign.Start)
  }

  /** '2026-11-28' → '11/28' */
  private shortDate(ymd: string): string {
    if (ymd.length < 10) {
      return ymd
    }
    return `${ymd.substring(5, 7)}/${ymd.substring(8, 10)}`
  }

  private barPercent(count: number): number {
    const max: number = this.maxDailyCount()
    if (max <= 0 || count <= 0) {
      return 0
    }
    const pct: number = ratioPercent(count, max)
    return pct < 8 ? 8 : pct
  }

  /** 英语四维雷达 + 覆盖面 */
  @Builder
  private EnglishCard() {
    Column() {
      this.SectionHeader('英语四维能力', this.coverageText(this.dashboard.englishAxes))
      Row() {
        RadarChart({
          axes: this.dashboard.englishAxes,
          accent: ENGLISH_ACCENT,
          labelColor: this.isDark ? '#B8B2A6' : '#6F6A60',
          gridColor: this.isDark ? '#3A362F' : '#E5E0D6',
          emptyText: '英语还没开始答题'
        })
      }
      .width('100%')
      .height(180)

      this.DimensionLegend(this.dashboard.englishAxes)
      if (this.coverageHint(this.dashboard.englishAxes) !== '') {
        Text(this.coverageHint(this.dashboard.englishAxes))
          .fontSize(10)
          .fontColor(this.textTertiary)
          .margin({ top: 6 })
      }
    }
    .width('100%')
    .padding(14)
    .backgroundColor(this.themeSurface)
    .borderRadius(16)
    .border({ width: 1, color: this.dividerColor })
    .alignItems(HorizontalAlign.Start)
  }

  /** 「3/4 维已测」 */
  private coverageText(axes: DimensionAxis[]): string {
    if (dimensionCoverageRatio(axes) < 0) {
      return ''
    }
    let examined: number = 0
    let tested: number = 0
    for (let i = 0; i < axes.length; i++) {
      if (axes[i].level < 0) {
        continue
      }
      examined += 1
      if (axes[i].tries > 0) {
        tested += 1
      }
    }
    return `${tested}/${examined} 维已测`
  }

  /** 点出哪些维度从没考过 —— 比「平均分」对家长更有用 */
  private coverageHint(axes: DimensionAxis[]): string {
    const missing: string[] = []
    for (let i = 0; i < axes.length; i++) {
      const axis: DimensionAxis = axes[i]
      if (axis.level >= 0 && axis.tries <= 0) {
        missing.push(axis.label)
      }
    }
    if (missing.length === 0) {
      return ''
    }
    return `「${missing.join('」「')}」还没考过，雷达上贴着中心，不代表不会`
  }

  /**
   * 语文双维条（不画雷达）。
   * 两条轴的多边形退化成一条线段，看着像能力归零；横条反而更准确，
   * 也能直白写出「听/读 未上线」。
   */
  @Builder
  private ChineseCard() {
    Column() {
      this.SectionHeader('语文能力', '识字 · 书写')
      ForEach(this.dashboard.chineseAxes, (axis: DimensionAxis) => {
        this.AxisBar(axis, CHINESE_ACCENT)
      }, (axis: DimensionAxis) => axis.dimension)
      Text('「听」「读」暂无对应练习，不计入评价')
        .fontSize(10)
        .fontColor(this.textTertiary)
        .margin({ top: 6 })
    }
    .width('100%')
    .padding(14)
    .backgroundColor(this.themeSurface)
    .borderRadius(16)
    .border({ width: 1, color: this.dividerColor })
    .alignItems(HorizontalAlign.Start)
  }

  /** 单维横条：区分「未上线」（灰）/「未测」（空心）/「已测」（实心） */
  @Builder
  private AxisBar(axis: DimensionAxis, accent: string) {
    Row({ space: 8 }) {
      Text(axis.label)
        .fontSize(12)
        .fontColor(axis.level < 0 ? this.textTertiary : this.textPrimary)
        .width(18)

      Stack({ alignContent: Alignment.Start }) {
        Row()
          .width('100%')
          .height(6)
          .borderRadius(3)
          .backgroundColor(this.themeBackground)
        if (axis.level > 0) {
          Row()
            .width(`${levelPercent(axis.level, 5)}%`)
            .height(6)
            .borderRadius(3)
            .backgroundColor(accent)
        }
      }
      .layoutWeight(1)
      .height(6)

      Text(this.axisValueText(axis))
        .fontSize(11)
        .fontColor(axis.level < 0 ? this.textTertiary : this.textSecondary)
        .width(66)
        .textAlign(TextAlign.End)
    }
    .width('100%')
    .padding({ top: 4, bottom: 4 })
    .alignItems(VerticalAlign.Center)
  }

  private axisValueText(axis: DimensionAxis): string {
    if (axis.level < 0) {
      // 「未上线」而非「未开」：语文听写/朗读功能本身还没做，不是孩子的问题
      return axis.untestedButPlanned ? '未上线' : '未开'
    }
    if (axis.tries <= 0) {
      return '未测'
    }
    return `${axis.level}/5 · ${axis.ok}/${axis.tries}`
  }

  /** 雷达下方小字图例，写明样本量，避免把 1 次作答当定论 */
  @Builder
  private DimensionLegend(axes: DimensionAxis[]) {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(axes, (axis: DimensionAxis) => {
        Text(this.legendText(axis))
          .fontSize(10)
          .fontColor(this.textTertiary)
          .margin({ right: 10, top: 4 })
      }, (axis: DimensionAxis) => `legend_${axis.dimension}`)
    }
    .width('100%')
  }

  private legendText(axis: DimensionAxis): string {
    if (axis.level < 0) {
      return `${axis.label} 未开`
    }
    if (axis.tries <= 0) {
      return `${axis.label} 未测`
    }
    return `${axis.label} ${axis.ok}/${axis.tries}`
  }

  /** 数学 8 轨道 */
  @Builder
  private MathCard() {
    Column() {
      this.SectionHeader('数学进阶', '本级答对 10 题进 1 级')
      ForEach(this.dashboard.mathTracks, (track: MathTrackProgress) => {
        this.TrackRow(track)
      }, (track: MathTrackProgress) => track.track)
      Text('「0 题」的轨道，等级是按孩子画像估的起点，不是真练出来的')
        .fontSize(10)
        .fontColor(this.textTertiary)
        .margin({ top: 6 })
    }
    .width('100%')
    .padding(14)
    .backgroundColor(this.themeSurface)
    .borderRadius(16)
    .border({ width: 1, color: this.dividerColor })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private TrackRow(track: MathTrackProgress) {
    Column({ space: 4 }) {
      Row({ space: 8 }) {
        Text(track.label)
          .fontSize(12)
          .fontColor(track.practicedQuestions > 0 ? this.textPrimary : this.textTertiary)
          .width(52)
        Text(track.practicedQuestions > 0 ? track.levelLabel : '未练·按画像估')
          .fontSize(10)
          .fontColor(this.textTertiary)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`Lv.${track.level}/${track.maxLevel}`)
          .fontSize(10)
          .fontColor(track.practicedQuestions > 0 ? this.textSecondary : this.textTertiary)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 8 }) {
        Stack({ alignContent: Alignment.Start }) {
          Row()
            .width('100%')
            .height(5)
            .borderRadius(3)
            .backgroundColor(this.themeBackground)
          if (track.maxLevel > 0) {
            Row()
              .width(`${levelPercent(track.level, track.maxLevel)}%`)
              .height(5)
              .borderRadius(3)
              // 没练过的轨道用浅色，别让人以为那是练出来的成绩
              .backgroundColor(track.practicedQuestions > 0 ? MATH_ACCENT :
                (this.isDark ? '#4A453C' : '#CFC8BA'))
          }
        }
        .layoutWeight(1)
        .height(5)

        Text(track.practicedQuestions > 0 ? `${track.practicedQuestions} 题` : '0 题')
          .fontSize(10)
          .fontColor(this.textTertiary)
          .width(52)
          .textAlign(TextAlign.End)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ top: 5, bottom: 5 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private EmptyCard() {
    Column({ space: 6 }) {
      SymbolGlyph($r('sys.symbol.dot_grid_2x2'))
        .fontSize(28)
        .fontColor([this.textTertiary])
      Text('还没有学习记录')
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.textSecondary)
      Text('和小星老师做几道题，这里就会长出孩子的能力图谱')
        .fontSize(12)
        .fontColor(this.textTertiary)
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .padding({ top: 20, bottom: 20 })
    .alignItems(HorizontalAlign.Center)
  }

  /**
   * 窗口内 0 次练习但有历史记录。
   * 这是真实数据最常见的状态（最后练习在 6 天前），也最容易被误解成「记录丢了」。
   */
  @Builder
  private NoPracticeInWindowCard() {
    Column({ space: 6 }) {
      SymbolGlyph($r('sys.symbol.clock'))
        .fontSize(24)
        .fontColor([this.textTertiary])
      Text(`近 ${this.dashboard.windowDays} 天没有练习`)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.textSecondary)
      Text(this.lastActiveText() + '，下面的数据来自更早的记录')
        .fontSize(11)
        .fontColor(this.textTertiary)
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .padding({ top: 14, bottom: 14 })
    .alignItems(HorizontalAlign.Center)
  }

  build() {
    Column({ space: 12 }) {
      this.HeaderRow()

      if (this.isLoading) {
        Column() {
          LoadingProgress()
            .width(28)
            .height(28)
            .color(this.textTertiary)
        }
        .width('100%')
        .padding({ top: 24, bottom: 24 })
        .alignItems(HorizontalAlign.Center)
      } else if (!this.hasAnyData()) {
        Column() {
          this.EmptyCard()
        }
        .width('100%')
        .padding(14)
        .backgroundColor(this.themeSurface)
        .borderRadius(16)
        .border({ width: 1, color: this.dividerColor })
        .alignItems(HorizontalAlign.Start)
      } else {
        if (this.dashboard.totalPractice <= 0) {
          Column() {
            this.NoPracticeInWindowCard()
          }
          .width('100%')
          .padding(14)
          .backgroundColor(this.themeSurface)
          .borderRadius(16)
          .border({ width: 1, color: this.dividerColor })
          .alignItems(HorizontalAlign.Start)
        }

        this.OverviewCard()

        Row({ space: 10 }) {
          ForEach(this.dashboard.subjects, (cap: SubjectCapability) => {
            this.SubjectTile(cap)
          }, (cap: SubjectCapability) => cap.subject)
        }
        .width('100%')

        this.DailyCard()
        this.EnglishCard()
        this.ChineseCard()
        this.MathCard()
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
