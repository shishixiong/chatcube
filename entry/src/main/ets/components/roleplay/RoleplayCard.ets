/**
 * RoleplayCard - 英语小剧场（english_roleplay）互动卡片
 *
 * 2D 绘本情景 + 预置剧本库 + NPC 对话（6-8 岁，M0）：
 * - 每课 4 轮：孩子点选完整句子，或把词块排成句子
 * - NPC 台词 / 重述 / 成功反馈均由原生 TTS 朗读（可重听、可慢速）
 * - 答错不扣分：NPC 用 recast 重述正确说法，允许无限重试
 * - 三级提示：看图 → 关键词 → 完整示范（朗读给孩子听）
 * - 完成授 1-3 星（computeRoleplayStars 与 StarRewardService 共用）
 *
 * 提交策略（镜像 MusicEarCard）：
 * - 完成结算时提交 completed=true；中途关闭 sheet 由 aboutToDisappear 兜底提交 cancelled=true
 * - submitted 保证 onAnswer 只调用一次
 *
 * 参考 ListeningQuizCard / MusicEarCard 模式：@ComponentV2 + @Param/@Event
 */

import { ToolCall } from '../../models/ChatModels'
import { getAppUiState } from '../../state/AppUiState'
import { withColorAlpha } from '../../utils/ColorAlphaUtils'
import { ServiceRegistry } from '../../services/ServiceRegistry'
import { findRoleplayScenario, ROLEPLAY_SCENARIOS } from '../../config/RoleplayScripts'
import {
  RoleplayAnswerPayload,
  RoleplayOption,
  RoleplayRound,
  RoleplayScenario
} from '../../models/RoleplayModels'
import {
  areRoleplayTokensInOrder,
  computeRoleplayStars,
  roleplaySentenceFromTokens
} from '../../utils/RoleplayValidation'

@ComponentV2
export struct RoleplayCard {
  @Param toolCall: ToolCall = new ToolCall()
  @Param isAnswered: boolean = false
  @Param answeredPayload: string = ''
  @Param largeSize: boolean = false
  @Event onAnswer: (toolCallId: string, answerJson: string) => void = () => {}
  @Event onRequestClose: () => void = () => {}

  @Local scenario: RoleplayScenario = ROLEPLAY_SCENARIOS[0]
  @Local page: string = 'play'
  @Local roundIndex: number = 0
  @Local bubbleEn: string = ''
  @Local bubbleZh: string = ''
  @Local bubbleKind: string = 'npc'
  @Local selectedOptionId: string = ''
  @Local pickedIndexes: number[] = []
  @Local showingSuccess: boolean = false
  @Local attemptsThisRound: number = 0
  @Local hintCountThisRound: number = 0
  @Local hintsShownTotal: number = 0
  @Local visibleHints: string[] = []
  @Local firstTryCount: number = 0
  @Local completedSentences: string[] = []
  @Local lastSentence: string = ''
  @Local finishedStars: number = 0
  @Local finishedFirstTry: number = 0
  @Local finishedHints: number = 0
  @Local finishedSentences: string[] = []
  @Local ttsFailed: boolean = false

  private submitted: boolean = false

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get inkPrimary(): string {
    return this.isDarkMode ? '#F2EDE4' : '#3B342C'
  }

  private get inkSecondary(): string {
    return this.isDarkMode ? '#B9B2A6' : '#746E64'
  }

  private get cardColor(): string {
    return this.isDarkMode ? '#2A2723' : '#FFF7EA'
  }

  private get successColor(): string {
    return this.isDarkMode ? '#7BD88F' : '#2E7D32'
  }

  aboutToAppear(): void {
    this.parseScenario()
    if (this.isAnswered && this.answeredPayload !== '') {
      this.restoreFromPayload()
      return
    }
    if (this.page === 'play') {
      this.beginRound()
    }
  }

  aboutToDisappear(): void {
    if (!this.submitted) {
      this.submit(false)
    }
    try {
      ServiceRegistry.tts().stop()
    } catch (_e) {
    }
  }

  private parseScenario(): void {
    try {
      const parsed = JSON.parse(this.toolCall.arguments) as Record<string, Object>
      const id = (parsed['scenario'] as string) ?? ''
      const found = findRoleplayScenario(id)
      if (found !== null) {
        this.scenario = found
      }
    } catch (_e) {
      // 参数异常时退回第一个预置剧本，卡片仍可用
    }
  }

  private restoreFromPayload(): void {
    try {
      const payload = JSON.parse(this.answeredPayload) as RoleplayAnswerPayload
      const found = findRoleplayScenario(payload.scenario ?? '')
      if (found !== null) {
        this.scenario = found
      }
      this.finishedStars = payload.stars ?? 0
      this.finishedFirstTry = payload.first_try_correct ?? 0
      this.finishedHints = payload.hints_used ?? 0
      if (payload.sentences !== undefined) {
        this.finishedSentences = payload.sentences
      }
      this.submitted = true
      this.page = 'summary'
    } catch (_e) {
      this.submitted = true
      this.page = 'summary'
    }
  }

  private currentRound(): RoleplayRound {
    const rounds = this.scenario.rounds
    if (rounds.length === 0) {
      return {
        id: '',
        npc: { en: '', zh: '' },
        input: { kind: 'choice', prompt: '', options: [], answerId: '', chips: [], answerTokens: [] },
        success: { en: '', zh: '' },
        retry: { en: '', zh: '' },
        hints: []
      }
    }
    const index = this.roundIndex < 0 ? 0 : (this.roundIndex >= rounds.length ? rounds.length - 1 : this.roundIndex)
    return rounds[index]
  }

  // ---- 语音 ----

  private speakEn(text: string, slow: boolean): void {
    if (text.trim() === '') {
      return
    }
    try {
      ServiceRegistry.tts().stop()
    } catch (_e) {
    }
    this.ttsFailed = false
    ServiceRegistry.tts().speak(text, {
      onStart: () => {},
      onComplete: () => {},
      onError: (_error: string) => {
        this.ttsFailed = true
      }
    }, slow ? 0.72 : 0.95).catch((_e: Error) => {
      this.ttsFailed = true
    })
  }

  // ---- 对话流程 ----

  private beginRound(): void {
    const round = this.currentRound()
    this.bubbleEn = round.npc.en
    this.bubbleZh = round.npc.zh
    this.bubbleKind = 'npc'
    this.selectedOptionId = ''
    this.pickedIndexes = []
    this.showingSuccess = false
    this.attemptsThisRound = 0
    this.hintCountThisRound = 0
    this.visibleHints = []
    this.lastSentence = ''
    this.speakEn(round.npc.en, false)
  }

  private chooseOption(option: RoleplayOption): void {
    if (this.showingSuccess || this.isAnswered) {
      return
    }
    this.selectedOptionId = option.id
    if (option.id === this.currentRound().input.answerId) {
      this.handleCorrect(option.text)
    } else {
      this.handleWrong()
    }
  }

  private isChipPicked(index: number): boolean {
    for (let i = 0; i < this.pickedIndexes.length; i++) {
      if (this.pickedIndexes[i] === index) {
        return true
      }
    }
    return false
  }

  private pickChip(index: number): void {
    if (this.showingSuccess || this.isAnswered || this.isChipPicked(index)) {
      return
    }
    this.pickedIndexes = this.pickedIndexes.concat([index])
  }

  private unpickLast(): void {
    if (this.showingSuccess || this.pickedIndexes.length === 0) {
      return
    }
    this.pickedIndexes = this.pickedIndexes.slice(0, this.pickedIndexes.length - 1)
  }

  private clearOrder(): void {
    if (this.showingSuccess) {
      return
    }
    this.pickedIndexes = []
  }

  private pickedSentence(): string {
    const chips = this.currentRound().input.chips
    const tokens: string[] = []
    for (let i = 0; i < this.pickedIndexes.length; i++) {
      const chipIndex = this.pickedIndexes[i]
      if (chipIndex >= 0 && chipIndex < chips.length) {
        tokens.push(chips[chipIndex])
      }
    }
    return tokens.join(' ')
  }

  private handleOrderCheck(): void {
    if (this.showingSuccess) {
      return
    }
    const round = this.currentRound()
    const input = round.input
    if (this.pickedIndexes.length !== input.chips.length || input.chips.length === 0) {
      return
    }
    const picked: string[] = []
    for (let i = 0; i < this.pickedIndexes.length; i++) {
      picked.push(input.chips[this.pickedIndexes[i]])
    }
    if (areRoleplayTokensInOrder(picked, input.answerTokens)) {
      this.handleCorrect(roleplaySentenceFromTokens(input.answerTokens))
    } else {
      this.handleWrong()
    }
  }

  private currentAnswerSentence(): string {
    const input = this.currentRound().input
    if (input.kind === 'choice') {
      for (let i = 0; i < input.options.length; i++) {
        if (input.options[i].id === input.answerId) {
          return input.options[i].text
        }
      }
      return ''
    }
    return roleplaySentenceFromTokens(input.answerTokens)
  }

  private handleCorrect(childSentence: string): void {
    const round = this.currentRound()
    if (this.attemptsThisRound === 0 && this.hintCountThisRound === 0) {
      this.firstTryCount = this.firstTryCount + 1
    }
    this.completedSentences = this.completedSentences.concat([childSentence])
    this.lastSentence = childSentence
    this.showingSuccess = true
    this.bubbleEn = round.success.en
    this.bubbleZh = round.success.zh
    this.bubbleKind = 'success'
    this.selectedOptionId = ''
    this.pickedIndexes = []
    this.speakEn(round.success.en, false)
  }

  private handleWrong(): void {
    const round = this.currentRound()
    this.attemptsThisRound = this.attemptsThisRound + 1
    this.bubbleEn = round.retry.en
    this.bubbleZh = round.retry.zh
    this.bubbleKind = 'retry'
    this.selectedOptionId = ''
    this.pickedIndexes = []
    this.speakEn(round.retry.en, false)
  }

  private revealHint(): void {
    if (this.showingSuccess || this.isAnswered) {
      return
    }
    const round = this.currentRound()
    if (this.hintCountThisRound >= round.hints.length) {
      return
    }
    const hintIndex = this.hintCountThisRound
    this.hintCountThisRound = this.hintCountThisRound + 1
    this.hintsShownTotal = this.hintsShownTotal + 1
    this.visibleHints = this.visibleHints.concat([round.hints[hintIndex]])
    if (this.hintCountThisRound >= round.hints.length) {
      const answer = this.currentAnswerSentence()
      if (answer !== '') {
        this.speakEn(answer, true)
      }
    }
  }

  private advanceRound(): void {
    if (!this.showingSuccess) {
      return
    }
    if (this.roundIndex + 1 >= this.scenario.rounds.length) {
      this.finishSession()
      return
    }
    this.roundIndex = this.roundIndex + 1
    this.beginRound()
  }

  private finishSession(): void {
    const total = this.scenario.rounds.length
    this.finishedFirstTry = this.firstTryCount
    this.finishedHints = this.hintsShownTotal
    this.finishedStars = computeRoleplayStars(total, this.firstTryCount, this.hintsShownTotal)
    this.finishedSentences = this.completedSentences
    this.page = 'summary'
    this.bubbleEn = this.scenario.outro.en
    this.bubbleZh = this.scenario.outro.zh
    this.bubbleKind = 'success'
    this.speakEn(this.scenario.outro.en, false)
    this.submit(true)
  }

  private submit(completed: boolean): void {
    if (this.submitted) {
      return
    }
    this.submitted = true
    const total = this.scenario.rounds.length
    let roundsCompleted = completed ? total : this.roundIndex
    if (roundsCompleted < 0) {
      roundsCompleted = 0
    }
    const stars = completed ? computeRoleplayStars(total, this.firstTryCount, this.hintsShownTotal) : 0
    const payload: RoleplayAnswerPayload = {
      answered: true,
      completed: completed,
      cancelled: !completed,
      scenario: this.scenario.id,
      scenario_title: this.scenario.title,
      rounds_completed: roundsCompleted,
      rounds_total: total,
      first_try_correct: this.firstTryCount,
      hints_used: this.hintsShownTotal,
      stars: stars,
      sentences: this.completedSentences,
      target_words: this.scenario.targetWords,
      skill_key: 'english_sentence'
    }
    this.onAnswer(this.toolCall.id, JSON.stringify(payload))
  }

  // ---- 展示辅助 ----

  private progressMarks(): number[] {
    const total = this.scenario.rounds.length
    const marks: number[] = []
    for (let i = 0; i < total; i++) {
      if (this.page === 'summary' || i < this.roundIndex) {
        marks.push(1)
      } else if (i === this.roundIndex) {
        marks.push(2)
      } else {
        marks.push(0)
      }
    }
    return marks
  }

  private starsText(): string {
    let text = ''
    for (let i = 0; i < this.finishedStars; i++) {
      text = text + '⭐'
    }
    return text
  }

  private summaryStatsLine(): string {
    return `完成 ${this.scenario.rounds.length} 句对话 · 首答正确 ${this.finishedFirstTry} / ${this.scenario.rounds.length} · 用了 ${this.finishedHints} 次提示`
  }

  private headerSubtitle(): string {
    return `${this.scenario.title} · ${this.scenario.titleEn}`
  }

  // ---- UI ----

  build() {
    Column() {
      if (this.page === 'summary') {
        this.SummaryPage()
      } else {
        this.PlayPage()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.largeSize ? Color.Transparent : this.cardColor)
  }

  @Builder
  HeaderBar() {
    Row({ space: 10 }) {
      Text('🎭')
        .fontSize(22)
      Column({ space: 2 }) {
        Text('英语小剧场')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.inkPrimary)
        Text(this.headerSubtitle())
          .fontSize(11)
          .fontColor(this.inkSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (this.page === 'play') {
        Column({ space: 4 }) {
          Row({ space: 4 }) {
            ForEach(this.progressMarks(), (mark: number, index: number) => {
              Column()
                .width(8)
                .height(8)
                .borderRadius(4)
                .backgroundColor(mark === 1 ? this.themePrimary :
                  (mark === 2 ? withColorAlpha(this.themePrimary, '99') : withColorAlpha(this.themePrimary, '33')))
            }, (mark: number, index: number) => 'rp_dot_' + index.toString() + '_' + mark.toString())
          }

          Text(`${this.roundIndex + 1} / ${this.scenario.rounds.length}`)
            .fontSize(10)
            .fontColor(this.inkSecondary)
        }
        .alignItems(HorizontalAlign.End)
      }
    }
    .width('100%')
  }

  @Builder
  PlayPage() {
    Scroll() {
      Column({ space: 12 }) {
        this.HeaderBar()

        // 任务条
        Row({ space: 8 }) {
          Text('任务')
            .fontSize(11)
            .fontColor(Color.White)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .backgroundColor(this.themePrimary)
            .borderRadius(10)
          Text(this.scenario.mission)
            .fontSize(12)
            .fontColor(this.inkSecondary)
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        // 2D 绘本舞台
        Stack({ alignContent: Alignment.BottomStart }) {
          Image($rawfile(this.scenario.scene))
            .width('100%')
            .aspectRatio(16 / 9)
            .objectFit(ImageFit.Cover)
            .borderRadius(18)

          Image($rawfile(this.scenario.npcIcon))
            .width(78)
            .height(78)
            .objectFit(ImageFit.Contain)
            .margin({ left: 10, bottom: 8 })
            .borderRadius(39)
            .backgroundColor('#FFF7EA')
            .border({ width: 3, color: this.themePrimary })
        }
        .width('100%')

        // NPC 对话气泡
        Column({ space: 8 }) {
          Row({ space: 6 }) {
            Text(this.scenario.npcName)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.themePrimary)
            Text('· ' + this.scenario.npcRole)
              .fontSize(11)
              .fontColor(this.inkSecondary)
            Text(this.bubbleKind === 'retry' ? '再试一次 💪' : (this.bubbleKind === 'success' ? '✓' : ''))
              .fontSize(11)
              .fontColor(this.bubbleKind === 'retry' ? '#E8695A' : this.successColor)
          }
          .width('100%')

          Text(this.bubbleEn)
            .width('100%')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.inkPrimary)
            .lineHeight(25)

          Text(this.bubbleZh)
            .width('100%')
            .fontSize(12)
            .fontColor(this.inkSecondary)

          Row({ space: 8 }) {
            Button('🔊 再听一遍')
              .type(ButtonType.Capsule)
              .height(30)
              .fontSize(12)
              .fontColor(this.themePrimary)
              .backgroundColor(withColorAlpha(this.themePrimary, '1A'))
              .padding({ left: 12, right: 12 })
              .onClick(() => {
                if (this.bubbleEn !== '') {
                  this.speakEn(this.bubbleEn, false)
                }
              })
            Button('🐢 慢一点')
              .type(ButtonType.Capsule)
              .height(30)
              .fontSize(12)
              .fontColor(this.themePrimary)
              .backgroundColor(withColorAlpha(this.themePrimary, '1A'))
              .padding({ left: 12, right: 12 })
              .onClick(() => {
                if (this.bubbleEn !== '') {
                  this.speakEn(this.bubbleEn, true)
                }
              })
          }
          .width('100%')

          if (this.ttsFailed) {
            Text('没听到声音？点「再听一遍」，或者直接看上面的英文。')
              .width('100%')
              .fontSize(10)
              .fontColor(this.inkSecondary)
          }
        }
        .width('100%')
        .padding(12)
        .backgroundColor(this.cardColor)
        .borderRadius(14)
        .border({ width: 1, color: $r('app.color.divider') })
        .alignItems(HorizontalAlign.Start)

        // 作答区
        if (this.showingSuccess) {
          this.SuccessArea()
        } else {
          this.AnswerArea()
        }

        this.HintArea()
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: 28 })
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  AnswerArea() {
    Column({ space: 10 }) {
      Text(this.currentRound().input.prompt)
        .width('100%')
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.inkPrimary)

      if (this.currentRound().input.kind === 'choice') {
        this.ChoiceArea()
      } else {
        this.OrderArea()
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  ChoiceArea() {
    Column({ space: 8 }) {
      ForEach(this.currentRound().input.options, (option: RoleplayOption, index: number) => {
        Row({ space: 10 }) {
          Image($rawfile(option.icon))
            .width(42)
            .height(42)
            .objectFit(ImageFit.Contain)
          Column({ space: 2 }) {
            Text(option.text)
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.inkPrimary)
            Text(option.zh)
              .fontSize(11)
              .fontColor(this.inkSecondary)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')
        .padding(11)
        .backgroundColor(this.selectedOptionId === option.id ?
          withColorAlpha(this.themePrimary, '1A') : this.cardColor)
        .borderRadius(14)
        .border({
          width: this.selectedOptionId === option.id ? 2 : 1,
          color: this.selectedOptionId === option.id ? this.themePrimary : $r('app.color.divider')
        })
        .onClick(() => {
          this.chooseOption(option)
        })
      }, (option: RoleplayOption, index: number) => 'rp_opt_' + this.roundIndex.toString() + '_' +
        option.id + '_' + index.toString())
    }
    .width('100%')
  }

  @Builder
  OrderArea() {
    Column({ space: 10 }) {
      // 已排好的词块
      Column({ space: 4 }) {
        if (this.pickedIndexes.length === 0) {
          Text('点下面的词块，按顺序排成一句话')
            .width('100%')
            .fontSize(12)
            .fontColor(this.inkSecondary)
            .padding({ top: 10, bottom: 10 })
        } else {
          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
            ForEach(this.pickedIndexes, (chipIndex: number, position: number) => {
              Text(this.currentRound().input.chips[chipIndex] ?? '')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.inkPrimary)
                .padding({ left: 10, right: 10, top: 7, bottom: 7 })
                .margin({ right: 6, bottom: 6 })
                .backgroundColor(withColorAlpha(this.themePrimary, '1A'))
                .borderRadius(10)
                .border({ width: 1, color: withColorAlpha(this.themePrimary, '55') })
            }, (chipIndex: number, position: number) => 'rp_picked_' + this.roundIndex.toString() + '_' +
              position.toString() + '_' + chipIndex.toString())
          }
          .width('100%')
        }
      }
      .width('100%')
      .padding({ left: 10, right: 10, top: 6, bottom: 2 })
      .backgroundColor(this.cardColor)
      .borderRadius(14)
      .border({ width: 1, color: $r('app.color.divider') })

      // 候选词块
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
        ForEach(this.currentRound().input.chips, (chip: string, index: number) => {
          if (!this.isChipPicked(index)) {
            Text(chip)
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.inkPrimary)
              .padding({ left: 12, right: 12, top: 8, bottom: 8 })
              .margin({ right: 8, bottom: 8 })
              .backgroundColor(this.cardColor)
              .borderRadius(12)
              .border({ width: 1, color: withColorAlpha(this.themePrimary, '55') })
              .onClick(() => {
                this.pickChip(index)
              })
          }
        }, (chip: string, index: number) => 'rp_chip_' + this.roundIndex.toString() + '_' +
          index.toString() + '_' + chip)
      }
      .width('100%')

      Row({ space: 8 }) {
        Button('撤销')
          .type(ButtonType.Capsule)
          .height(32)
          .fontSize(12)
          .fontColor(this.inkSecondary)
          .backgroundColor(withColorAlpha(this.themePrimary, '14'))
          .padding({ left: 12, right: 12 })
          .onClick(() => {
            this.unpickLast()
          })
        Button('清空')
          .type(ButtonType.Capsule)
          .height(32)
          .fontSize(12)
          .fontColor(this.inkSecondary)
          .backgroundColor(withColorAlpha(this.themePrimary, '14'))
          .padding({ left: 12, right: 12 })
          .onClick(() => {
            this.clearOrder()
          })
        Button('检查一下 ✓')
          .type(ButtonType.Capsule)
          .height(32)
          .fontSize(12)
          .fontColor(Color.White)
          .backgroundColor(this.themePrimary)
          .opacity(this.pickedIndexes.length === this.currentRound().input.chips.length ? 1 : 0.4)
          .padding({ left: 14, right: 14 })
          .onClick(() => {
            this.handleOrderCheck()
          })
      }
      .width('100%')
    }
    .width('100%')
  }

  @Builder
  SuccessArea() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text('✅')
          .fontSize(22)
        Column({ space: 2 }) {
          Text('说得真好！')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.successColor)
          Text('你的回答：' + this.lastSentence)
            .fontSize(12)
            .fontColor(this.inkSecondary)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')
      .padding(12)
      .backgroundColor(withColorAlpha(this.successColor, '14'))
      .borderRadius(14)

      Button(this.roundIndex + 1 < this.scenario.rounds.length ? '下一句 →' : '完成 🎉')
        .type(ButtonType.Capsule)
        .width('100%')
        .height(46)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(Color.White)
        .backgroundColor(this.themePrimary)
        .onClick(() => {
          this.advanceRound()
        })
    }
    .width('100%')
  }

  @Builder
  HintArea() {
    Column({ space: 8 }) {
      if (this.visibleHints.length > 0) {
        ForEach(this.visibleHints, (hint: string, index: number) => {
          Row({ space: 6 }) {
            Text(index === 0 ? '💡' : '✨')
              .fontSize(13)
            Text(hint)
              .fontSize(12)
              .fontColor(this.inkSecondary)
              .layoutWeight(1)
          }
          .width('100%')
          .padding({ left: 10, right: 10, top: 8, bottom: 8 })
          .backgroundColor(withColorAlpha(this.themePrimary, '0F'))
          .borderRadius(10)
        }, (hint: string, index: number) => 'rp_hint_' + this.roundIndex.toString() + '_' +
          index.toString() + '_' + hint)
      }

      if (!this.showingSuccess && this.hintCountThisRound < this.currentRound().hints.length) {
        Text('💡 需要提示吗？')
          .fontSize(12)
          .fontColor(this.themePrimary)
          .padding({ top: 4, bottom: 4 })
          .onClick(() => {
            this.revealHint()
          })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  SummaryPage() {
    Scroll() {
      Column({ space: 14 }) {
        this.HeaderBar()

        Column({ space: 8 }) {
          Text('🎉')
            .fontSize(40)
          Text('小剧场完成！')
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.inkPrimary)
          Text(this.headerSubtitle())
            .fontSize(13)
            .fontColor(this.inkSecondary)
          Text(this.starsText())
            .fontSize(30)
          Text(this.summaryStatsLine())
            .fontSize(12)
            .fontColor(this.inkSecondary)
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .padding(16)
        .backgroundColor(this.cardColor)
        .borderRadius(18)
        .alignItems(HorizontalAlign.Center)

        // NPC 告别
        Row({ space: 10 }) {
          Image($rawfile(this.scenario.npcIcon))
            .width(56)
            .height(56)
            .objectFit(ImageFit.Contain)
            .borderRadius(28)
            .backgroundColor('#FFF7EA')
            .border({ width: 2, color: this.themePrimary })
          Column({ space: 3 }) {
            Text(this.scenario.npcName)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.themePrimary)
            Text(this.scenario.outro.en)
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.inkPrimary)
            Text(this.scenario.outro.zh)
              .fontSize(11)
              .fontColor(this.inkSecondary)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')
        .padding(12)
        .backgroundColor(this.cardColor)
        .borderRadius(14)
        .border({ width: 1, color: $r('app.color.divider') })
        .onClick(() => {
          this.speakEn(this.scenario.outro.en, false)
        })

        // 说过的句子
        if (this.finishedSentences.length > 0) {
          Column({ space: 8 }) {
            Text('你说过的句子')
              .width('100%')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.inkPrimary)
            ForEach(this.finishedSentences, (sentence: string, index: number) => {
              Row({ space: 8 }) {
                Text('🔊')
                  .fontSize(14)
                Text(sentence)
                  .fontSize(15)
                  .fontColor(this.inkPrimary)
                  .layoutWeight(1)
              }
              .width('100%')
              .padding({ left: 10, right: 10, top: 8, bottom: 8 })
              .backgroundColor(withColorAlpha(this.themePrimary, '0F'))
              .borderRadius(10)
              .onClick(() => {
                this.speakEn(sentence, false)
              })
            }, (sentence: string, index: number) => 'rp_sentence_' + index.toString() + '_' + sentence)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }

        // 目标词
        Column({ space: 6 }) {
          Text('今天的目标词（点一点听发音）')
            .width('100%')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.inkPrimary)
          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
            ForEach(this.scenario.targetWords, (word: string, index: number) => {
              Text(word)
                .fontSize(13)
                .fontColor(this.themePrimary)
                .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                .margin({ right: 6, bottom: 6 })
                .backgroundColor(withColorAlpha(this.themePrimary, '14'))
                .borderRadius(10)
                .onClick(() => {
                  this.speakEn(word, true)
                })
            }, (word: string, index: number) => 'rp_word_' + index.toString() + '_' + word)
          }
          .width('100%')
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Button('回到对话 →')
          .type(ButtonType.Capsule)
          .width('100%')
          .height(46)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
          .backgroundColor(this.themePrimary)
          .onClick(() => {
            this.onRequestClose()
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: 28 })
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }
}
