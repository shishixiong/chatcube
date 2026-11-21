// entry/src/main/ets/components/farm/FarmEnglishCard.ets
/**
 * FarmEnglishCard - 阳光农场 3D 英语探索（farm_english 工具，讲解型）
 *
 * 渲染层：Web 容器加载 rawfile/farm3d/index.html（three.js r128 本地内置，离线可用）。
 * 原型来自 open-design 的 sunny-farm：140m × 110m 低多边形农场——环形土路串起农舍区、
 * 田地区、牧场区、果园池塘，50 个可点击对象（地点 10 / 动物 14 / 农作物 10 / 农机 8 /
 * 自然 5 / 人物 3），拖拉机、农民、小朋友与小狗沿路移动，风车转动、作物轻摆、
 * 动物 idle、池塘波纹、蜜蜂悬停；5 个分区镜头（全农场 / 农舍区 / 田地区 / 牧场区 /
 * 果园池塘）；单词卡（英文 / 音标 / 中文 / 儿童解释 / 例句）、英文标签、词汇表与收集护照。
 *
 * 原生职责：
 *  - TTS 发音（ArkWeb 没有 speechSynthesis，走 FarmNativeBridge.speak → ServiceRegistry.tts；
 *    点击物品即自动朗读，单词卡「听发音」按钮保留作重播；语速 0.8 略慢便于跟读）
 *  - 原生标题栏（词汇表 / 黄昏 / 我学会了）与进度统计（桥上报 onProgress）
 * 讲解型工具不授星（与 map_card / room_english / city_english 一致），星星由后续 english_quiz 给。
 *
 * 会话态 vs 累计收集：Web 的 farm.discovered.v1 会跨会话累计，onReady 后立即上报全部历史 id。
 * 因此本卡维护两个集合——sessionIds（本次 sheet 会话点开，决定「我学会了」门槛与回执）与
 * discoveredIds（历史累计，只用于 Header 的「农场收集 N/50」）。
 */

import { UIContext } from '@kit.ArkUI'
import { webview } from '@kit.ArkWeb'
import { ToolCall } from '../../models/ChatModels'
import { LearningItem } from '../../models/LearningLedgerModels'
import { PreferenceKeys } from '../../services/PreferencesService'
import { ServiceRegistry } from '../../services/ServiceRegistry'
import { getAppUiState } from '../../state/AppUiState'
import { withColorAlpha } from '../../utils/ColorAlphaUtils'
import {
  buildFamiliarityMap,
  pickSceneWord,
  resolveSceneOpeningCandidates
} from '../../utils/SceneWordPicker'
import {
  FARM_WORD_IDS,
  FarmEnglishValidationResult,
  resolveFarmEnglishView,
  resolveFarmTimeOfDay,
  resolveFarmWeather,
  validateFarmEnglishArgs
} from '../../utils/FarmEnglishValidation'

// 与 mermaid / document-parser / room3d / city3d 同法：rawfile 里的本地页面用 resource:// 加载，
// 页面内相对路径（assets/three.min.js 等）由 ArkWeb 按同源解析。
const FARM_ENGLISH_PAGE_URL: string = 'resource://rawfile/farm3d/index.html'
// 与 rawfile/farm3d/assets/farm-data.js 的单词表保持一致；按可增长表长度动态计算
const FARM_WORD_TOTAL: number = FARM_WORD_IDS.length
// 学习台账读取上限：覆盖英语词库（≈120 本地词 + 3D 场景词）
const OPENING_WORD_LEDGER_LIMIT: number = 500

/** 单词朗读语速：三个引擎（system/minimax/stepfun）通用范围 [0.5, 2]，0.8 略慢便于孩子跟读 */
const FARM_WORD_TTS_SPEED: number = 0.8

/** Web 页就绪看门狗：页面 begin 后超过该时限仍未收到桥 onReady（资源缺失 / 脚本报错）
 *  就切到原生错误面板，避免无限「正在播种阳光农场…」。 */
const FARM_SCENE_READY_TIMEOUT_MS: number = 10000

/** 完成回执：写进 toolCall.approvalReason，随 ToolResult 回给 AI。 */
export interface FarmEnglishAnswerPayload {
  completed: boolean
  explored_count: number
  words: string[]
  focus: string
  skill_key: string
  cancelled: boolean
  time_of_day: string
  weather: string
}

export interface FarmEnglishArgsView {
  valid: boolean
  focus: string
  words: string[]
  timeOfDay: string
  weather: string
}

function createArgsView(): FarmEnglishArgsView {
  const view: FarmEnglishArgsView = { valid: false, focus: 'overview', words: [], timeOfDay: '', weather: '' }
  return view
}

export function parseFarmEnglishArgs(raw: string): FarmEnglishArgsView {
  const result: FarmEnglishValidationResult = validateFarmEnglishArgs(raw)
  const view: FarmEnglishArgsView = createArgsView()
  view.valid = result.ok
  view.focus = result.focus
  view.words = result.words
  view.timeOfDay = result.timeOfDay
  view.weather = result.weather
  return view
}

/**
 * ArkWeb javaScriptProxy 注入对象。Web 侧通过 window.FarmNativeBridge.xxx() 调用，
 * 见 rawfile/farm3d/assets/farm-app.js 里的 bridgeCall。
 */
class FarmNativeBridge {
  speakHandler: (text: string, zh: string) => boolean = (): boolean => false
  stopHandler: () => void = (): void => {}
  readyHandler: () => void = (): void => {}
  errorHandler: (reason: string) => void = (): void => {}
  selectHandler: (id: string, word: string) => void = (): void => {}
  progressHandler: (idsJson: string) => void = (): void => {}

  // 返回值统一用字符串：ArkWeb 代理方法对返回类型最宽容，且 Web 侧只判断真值。
  // zh 为物品的中文意思（可空）：原生先读中文、再读英文单词。
  speak(text: string, zh: string): string {
    const meaning: string = zh ? zh : ''
    return this.speakHandler(text, meaning) ? 'true' : 'false'
  }

  stopSpeak(): string {
    this.stopHandler()
    return 'true'
  }

  onReady(): string {
    this.readyHandler()
    return 'true'
  }

  // 页面侧启动失败（数据缺失 / WebGL 不可用）走这里，原生切错误面板。
  onError(reason: string): string {
    this.errorHandler(reason ? reason : 'unknown')
    return 'true'
  }

  onSelect(id: string, word: string): string {
    this.selectHandler(id, word)
    return 'true'
  }

  onProgress(idsJson: string): string {
    this.progressHandler(idsJson)
    return 'true'
  }
}

@ComponentV2
export struct FarmEnglishCard {
  @Param toolCall: ToolCall = new ToolCall()
  @Param isAnswered: boolean = false
  @Param answeredPayload: string = ''
  @Param largeSize: boolean = false
  @Event onAnswer: (toolCallId: string, answerJson: string) => void = () => {}
  @Event onRequestClose: () => void = () => {}
  // 宿主（ChatPage）在 sheet 被下拉收起时调用这个 provider，拿到「此刻收起 = 完成本课」的回执：
  // 已经点开的单词不会丢，也不会被当成「工具调用已取消」。
  @Event onRegisterDismissPayload: (provider: () => string) => void = () => {}

  @Local argsView: FarmEnglishArgsView = createArgsView()
  /** 本次会话点开的 id（「我学会了」门槛 / 回执 / 完成页 chips） */
  @Local sessionIds: string[] = []
  /** 历史累计收集的 id（只用于 Header「农场收集 N/50」） */
  @Local discoveredIds: string[] = []
  @Local lookup: Map<string, string> = new Map<string, string>()
  @Local pageReady: boolean = false
  @Local sceneFailed: boolean = false
  @Local speaking: boolean = false
  @Local hasCompleted: boolean = false
  @Local nightOn: boolean = false
  @Local weatherOn: boolean = false

  private controller: webview.WebviewController = new webview.WebviewController()
  private bridge: FarmNativeBridge = new FarmNativeBridge()
  private submitted: boolean = false
  private focusApplied: boolean = false
  private watchdogTimer: number = -1
  // Web 代理回调可能不在 UI 线程；状态写回统一 runScopedTask 到 UI 上下文。
  private uiContext: UIContext | null = null

  private get themePrimary(): string {
    return getAppUiState().themePrimary
  }

  private get isDarkMode(): boolean {
    return getAppUiState().isDarkMode
  }

  private get exploredCount(): number {
    return this.sessionIds.length
  }

  private get discoveredCount(): number {
    return this.discoveredIds.length
  }

  /** 本次会话点开的 id → 英文单词（历史 id 退回 id）。 */
  private get exploredWords(): string[] {
    const out: string[] = []
    for (let i = 0; i < this.sessionIds.length; i++) {
      const id = this.sessionIds[i]
      const word = this.lookup.get(id)
      out.push(word !== undefined ? word : id)
    }
    return out
  }

  aboutToAppear(): void {
    this.uiContext = this.getUIContext()
    this.argsView = parseFarmEnglishArgs(this.toolCall.arguments)
    this.nightOn = resolveFarmTimeOfDay(this.argsView.timeOfDay, new Date().getHours()) === 'night'
    this.weatherOn = resolveFarmWeather(this.argsView.weather) === 'rainy'
    this.onRegisterDismissPayload((): string => this.buildDismissJson())
    this.bridge.speakHandler = (text: string, zh: string): boolean => this.speakWord(text, zh)
    this.bridge.stopHandler = (): void => this.stopSpeak()
    this.bridge.readyHandler = (): void => {
      this.runOnUi((): void => {
        this.clearSceneWatchdog()
        this.sceneFailed = false
        this.pageReady = true
        this.applySceneMode()
        this.applyFocusWords().catch((e: Error) => {
          console.error('FarmEnglishCard', `apply focus words failed: ${e.message}`)
        })
      })
    }
    this.bridge.errorHandler = (reason: string): void => {
      this.runOnUi((): void => {
        this.handleSceneError(reason)
      })
    }
    this.bridge.selectHandler = (id: string, word: string): void => {
      this.runOnUi((): void => {
        this.noteSelected(id, word)
      })
    }
    this.bridge.progressHandler = (idsJson: string): void => {
      this.runOnUi((): void => {
        this.applyProgress(idsJson)
      })
    }
    if (this.isAnswered) {
      this.readAnsweredPayload()
    }
  }

  aboutToDisappear(): void {
    this.clearSceneWatchdog()
    this.stopSpeak()
  }

  // ====== 就绪 / 失败 ======

  private armSceneWatchdog(): void {
    this.clearSceneWatchdog()
    this.watchdogTimer = setTimeout((): void => {
      this.watchdogTimer = -1
      if (!this.pageReady && !this.isAnswered) {
        this.sceneFailed = true
      }
    }, FARM_SCENE_READY_TIMEOUT_MS)
  }

  private clearSceneWatchdog(): void {
    if (this.watchdogTimer >= 0) {
      clearTimeout(this.watchdogTimer)
      this.watchdogTimer = -1
    }
  }

  /** 页面自报失败（数据缺失 / WebGL 不可用）或主资源加载失败 → 原生错误面板。 */
  private handleSceneError(reason: string): void {
    this.clearSceneWatchdog()
    this.pageReady = false
    this.sceneFailed = true
    console.error('FarmEnglishCard', `scene failed: ${reason}`)
  }

  private runOnUi(task: () => void): void {
    const ctx = this.uiContext
    if (ctx !== null) {
      try {
        ctx.runScopedTask(task)
        return
      } catch (_e) {
        // 退回到直接执行
      }
    }
    task()
  }

  // ====== 桥回调 ======

  private noteSelected(id: string, word: string): void {
    if (id === '') {
      return
    }
    if (word !== '') {
      this.lookup.set(id, word)
    }
    this.sessionIds = appendUnique(this.sessionIds, id)
    this.discoveredIds = appendUnique(this.discoveredIds, id)
  }

  /** onProgress 只覆盖历史累计集合，绝不影响「我学会了」门槛。 */
  private applyProgress(idsJson: string): void {
    try {
      const parsed = JSON.parse(idsJson) as Object[]
      const next: string[] = []
      if (Array.isArray(parsed)) {
        for (let i = 0; i < parsed.length; i++) {
          const item = parsed[i]
          if (typeof item === 'string') {
            next.push(item as string)
          }
        }
      }
      this.discoveredIds = next
    } catch (_e) {
      // 解析失败保留现状，不影响浏览
    }
  }

  private speakWord(text: string, zh: string): boolean {
    try {
      ServiceRegistry.tts().stop()
      this.runOnUi((): void => {
        this.speaking = true
      })
      const speakEnglish: () => void = (): void => {
        this.runOnUi((): void => {
          this.speaking = true
        })
        ServiceRegistry.tts().speak(text, {
          onStart: (): void => {
            this.runOnUi((): void => {
              this.speaking = true
            })
          },
          onComplete: (): void => {
            this.runOnUi((): void => {
              this.speaking = false
            })
          },
          onError: (error: string): void => {
            this.runOnUi((): void => {
              this.speaking = false
            })
            console.error('FarmEnglishCard', `tts error: ${error}`)
          }
        }, FARM_WORD_TTS_SPEED).catch((e: Error) => {
          this.runOnUi((): void => {
            this.speaking = false
          })
          console.error('FarmEnglishCard', `tts speak failed: ${e.message}`)
        })
      }

      if (zh === '') {
        speakEnglish()
        return true
      }

      // 先念中文意思（“奶牛”），念完接着念英文单词（“cow”）
      ServiceRegistry.tts().speak(zh, {
        onStart: (): void => {
          this.runOnUi((): void => {
            this.speaking = true
          })
        },
        onComplete: (): void => {
          speakEnglish()
        },
        onError: (error: string): void => {
          console.error('FarmEnglishCard', `tts zh error: ${error}`)
          speakEnglish()
        }
      }, FARM_WORD_TTS_SPEED).catch((e: Error) => {
        this.runOnUi((): void => {
          this.speaking = false
        })
        console.error('FarmEnglishCard', `tts zh speak failed: ${e.message}`)
        speakEnglish()
      })
      return true
    } catch (e) {
      this.runOnUi((): void => {
        this.speaking = false
      })
      return false
    }
  }

  private stopSpeak(): void {
    this.speaking = false
    try {
      ServiceRegistry.tts().stop()
    } catch (_e) {
    }
  }

  // ====== 已答态（时间线回看） ======

  private readAnsweredPayload(): void {
    try {
      const prev = JSON.parse(this.answeredPayload) as Record<string, Object>
      this.hasCompleted = prev['completed'] === true
      const words = prev['words'] as Object[]
      if (words !== undefined && words !== null && Array.isArray(words)) {
        const next: string[] = []
        for (let i = 0; i < words.length; i++) {
          const item = words[i]
          if (typeof item === 'string') {
            next.push(item as string)
          }
        }
        this.sessionIds = next
      }
    } catch (_e) {
      this.hasCompleted = false
    }
  }

  // ====== Web 控制 ======

  private runWeb(script: string): Promise<string> {
    try {
      return this.controller.runJavaScript(script)
    } catch (e) {
      return Promise.reject(e)
    }
  }

  /** 页面就绪后：切宿主模式（隐藏网页顶栏）、打开 focus 指定区域或熟悉度加权随机选出的开场词。
   *  有开场词时不再先 setView——FarmApp.select(id) 内部会按物体所属分区切镜头，
   *  而 setView 会在 960ms 后 openFocus 打开该区第一个重点词，覆盖刚选的词。
   *  focusApplied 必须在第一个 await 之前置位，避免 onReady 重入选两次。 */
  private async applyFocusWords(): Promise<void> {
    if (this.focusApplied || !this.pageReady) {
      return
    }
    this.focusApplied = true
    const view = resolveFarmEnglishView(this.argsView.focus)
    const chosen = await this.chooseOpeningWord()
    const first = chosen !== '' ? `'${chosen}'` : 'null'
    const script = `(function(){try{var app=window.FarmApp;if(!app){return;}app.setHostMode(true);` +
      `if(${first}){app.select(${first});}else{app.setView('${view}');}}catch(e){}})();`
    try {
      await this.controller.runJavaScript(script)
    } catch (e) {
      console.error('FarmEnglishCard', `apply focus words failed: ${(e as Error).message}`)
    }
  }

  /**
   * 开场词候选：
   * - AI 给 ≥2 个 words → 只在这几个词里换；
   * - AI 只给 1 个 words → 保留该词（尊重老师目标）；
   * - 没 words + 具体 focus → 返回 ''，保留分区镜头行为；
   * - 没 words + overview → 整个场景词表。
   * 台账 / preferences 读取失败都退化为纯随机，不阻塞场景。
   */
  private async chooseOpeningWord(): Promise<string> {
    const candidates = resolveSceneOpeningCandidates(this.argsView.words, FARM_WORD_IDS,
      this.argsView.focus, resolveFarmEnglishView(this.argsView.focus) === 'overview')
    if (candidates.length === 0) {
      return ''
    }
    let items: LearningItem[] = []
    try {
      items = await ServiceRegistry.learningLedger().listWords('en', 'vocab', OPENING_WORD_LEDGER_LIMIT)
    } catch (_e) {
      items = []
    }
    let lastPicked: string = ''
    try {
      lastPicked = await ServiceRegistry.preferences()
        .getString(PreferenceKeys.SCENE_OPENING_WORD_FARM_ENGLISH, '')
    } catch (_e) {
      lastPicked = ''
    }
    const chosen = pickSceneWord(candidates, buildFamiliarityMap(items), lastPicked,
      Math.random(), Date.now())
    if (chosen !== '') {
      ServiceRegistry.preferences()
        .setString(PreferenceKeys.SCENE_OPENING_WORD_FARM_ENGLISH, chosen)
        .catch((_e: Error) => {})
    }
    return chosen
  }

  private openVocab(): void {
    this.runWeb('(function(){try{var app=window.FarmApp;if(app){app.openVocab();}}catch(e){}})();')
      .catch((e: Error): void => {
        console.error('FarmEnglishCard', 'open vocab failed: ' + e.message)
      })
  }

  private applySceneMode(): void {
    const night = this.nightOn ? 'true' : 'false'
    const rain = this.weatherOn ? 'true' : 'false'
    const script = `(function(){try{var app=window.FarmApp;if(!app){return;}` +
      `app.setNight(${night},true);app.setWeather(${rain},true);}catch(e){}})();`
    this.controller.runJavaScript(script).catch((e: Error): void => {
      console.error('FarmEnglishCard', `apply scene mode failed: ${e.message}`)
    })
  }

  private toggleNight(): void {
    this.nightOn = !this.nightOn
    const on = this.nightOn ? 'true' : 'false'
    this.runWeb(`(function(){try{var app=window.FarmApp;if(app){app.setNight(${on});}}catch(e){}})();`)
      .catch((e: Error): void => {
        console.error('FarmEnglishCard', 'set night failed: ' + e.message)
      })
  }

  private toggleWeather(): void {
    this.weatherOn = !this.weatherOn
    const on = this.weatherOn ? 'true' : 'false'
    this.runWeb(`(function(){try{var app=window.FarmApp;if(app){app.setWeather(${on});}}catch(e){}})();`)
      .catch((e: Error): void => {
        console.error('FarmEnglishCard', 'set weather failed: ' + e.message)
      })
  }

  private retryLoad(): void {
    this.sceneFailed = false
    this.pageReady = false
    this.focusApplied = false
    try {
      this.controller.refresh()
    } catch (e) {
      console.error('FarmEnglishCard', `refresh failed: ${String(e)}`)
    }
    this.armSceneWatchdog()
  }

  // ====== 提交 ======

  private buildPayload(completed: boolean, cancelled: boolean): FarmEnglishAnswerPayload {
    const words: string[] = []
    for (let i = 0; i < this.sessionIds.length; i++) {
      words.push(this.sessionIds[i])
    }
    const payload: FarmEnglishAnswerPayload = {
      completed: completed,
      explored_count: words.length,
      words: words,
      focus: this.argsView.focus,
      skill_key: 'english_vocab',
      cancelled: cancelled,
      time_of_day: this.nightOn ? 'night' : 'day',
      weather: this.weatherOn ? 'rainy' : 'sunny'
    }
    return payload
  }

  private canSubmit(): boolean {
    return !this.isAnswered && !this.submitted && this.sessionIds.length > 0
  }

  // 下拉收起 sheet = 本课到此为止（不是「取消」）：带上已经点开的单词正常回执，
  // 老师拿到结果后照常收尾总结；一个词都没点时 completed 为 false，让老师自己起个话头。
  private buildDismissJson(): string {
    return JSON.stringify(this.buildPayload(this.exploredCount > 0, false))
  }

  private submit(): void {
    if (!this.canSubmit()) {
      return
    }
    this.submitted = true
    const payload: FarmEnglishAnswerPayload = this.buildPayload(true, false)
    this.stopSpeak()
    this.onAnswer(this.toolCall.id, JSON.stringify(payload))
  }

  // ====== UI ======

  private get headerSubtitle(): string {
    if (this.sessionIds.length > 0) {
      return `本次 ${this.sessionIds.length} 个 · 农场收集 ${this.discoveredIds.length} / ${FARM_WORD_TOTAL}`
    }
    return `农场收集 ${this.discoveredIds.length} / ${FARM_WORD_TOTAL} · 点一点农场听英文`
  }

  private get headerActionLabel(): string {
    return this.exploredCount > 0 ? '我学会了' : '先探索一下'
  }

  private get headerActionEnabled(): boolean {
    return this.canSubmit()
  }

  private handleHeaderAction(): void {
    this.submit()
  }

  @Builder
  HeaderBar() {
    Row({ space: 8 }) {
      Column({ space: 2 }) {
        Text('阳光农场 3D 英语探索')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
        Text(this.headerSubtitle)
          .fontSize(11)
          .fontColor($r('app.color.text_tertiary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Button({ type: ButtonType.Capsule }) {
        Text('词汇表')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.themePrimary)
      }
      .height(30)
      .padding({ left: 10, right: 10 })
      .backgroundColor(withColorAlpha(this.themePrimary, '14'))
      .onClick(() => {
        this.openVocab()
      })

      Button({ type: ButtonType.Circle }) {
        Text(this.nightOn ? '☀️' : '🌙')
          .fontSize(13)
      }
      .width(30)
      .height(30)
      .backgroundColor(withColorAlpha(this.themePrimary, '14'))
      .onClick(() => {
        this.toggleNight()
      })

      Button({ type: ButtonType.Circle }) {
        Text(this.weatherOn ? '☀️' : '🌧️')
          .fontSize(13)
      }
      .width(30)
      .height(30)
      .backgroundColor(withColorAlpha(this.themePrimary, '14'))
      .onClick(() => {
        this.toggleWeather()
      })

      Button({ type: ButtonType.Capsule }) {
        Text(this.headerActionLabel)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.headerActionEnabled ? Color.White : $r('app.color.text_tertiary'))
      }
      .height(32)
      .padding({ left: 12, right: 12 })
      .backgroundColor(this.headerActionEnabled ? this.themePrimary : withColorAlpha(this.themePrimary, '14'))
      .enabled(this.headerActionEnabled)
      .onClick(() => {
        this.handleHeaderAction()
      })
    }
    .width('100%')
    .padding({ left: 16, right: 44, top: 8, bottom: 8 })
  }

  @Builder
  SummaryView() {
    Column({ space: 10 }) {
      Text(this.hasCompleted ? '阳光农场探索完成' : '这次没有探索完')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
      Text(`一共点开了 ${this.exploredCount} 个单词`)
        .fontSize(13)
        .fontColor($r('app.color.text_secondary'))
      if (this.exploredWords.length > 0) {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.exploredWords, (word: string) => {
            Text(word)
              .fontSize(12)
              .fontColor(this.themePrimary)
              .backgroundColor(withColorAlpha(this.themePrimary, '14'))
              .borderRadius(10)
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .margin({ right: 6, bottom: 6 })
          }, (word: string) => 'farm_word_' + word)
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding(16)
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      if (this.isAnswered) {
        this.SummaryView()
      } else {
        this.HeaderBar()

        Stack({ alignContent: Alignment.Center }) {
          Web({ src: FARM_ENGLISH_PAGE_URL, controller: this.controller })
            .width('100%')
            .height('100%')
            .javaScriptAccess(true)
            .domStorageAccess(true)
            .zoomAccess(false)
            .horizontalScrollBarAccess(false)
            .verticalScrollBarAccess(false)
            .backgroundColor(this.isDarkMode ? '#1A1510' : '#FFF8E7')
            .javaScriptProxy({
              object: this.bridge,
              name: 'FarmNativeBridge',
              methodList: ['speak', 'stopSpeak', 'onReady', 'onError', 'onSelect', 'onProgress'],
              controller: this.controller
            })
            .onPageBegin(() => {
              this.armSceneWatchdog()
            })
            .onErrorReceive(() => {
              this.handleSceneError('load')
            })
            .onConsole((event: OnConsoleEvent): boolean => {
              // 页面会话错误（脚本加载失败 / 场景初始化异常）转进 hilog，便于排查白屏。
              const msg = event.message
              console.info(`FarmEnglishCard web console[${msg.getMessageLevel()}]: ${msg.getMessage()}`)
              return false
            })

          if (!this.pageReady && !this.sceneFailed) {
            Column({ space: 10 }) {
              LoadingProgress()
                .width(36)
                .height(36)
                .color(this.themePrimary)
              Text('正在播种阳光农场…')
                .fontSize(13)
                .fontColor($r('app.color.text_tertiary'))
            }
          }

          if (this.sceneFailed) {
            Column({ space: 12 }) {
              Text('3D 农场没有打开')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
              Text('可以点下面的按钮重新加载，或者先回到对话里。')
                .fontSize(12)
                .fontColor($r('app.color.text_secondary'))
              Button({ type: ButtonType.Capsule }) {
                Text('重新加载')
                  .fontSize(13)
                  .fontColor(Color.White)
              }
              .height(32)
              .padding({ left: 16, right: 16 })
              .backgroundColor(this.themePrimary)
              .onClick(() => {
                this.retryLoad()
              })
            }
            .padding(20)
            .backgroundColor($r('app.color.surface'))
            .borderRadius(16)
          }
        }
        .layoutWeight(1)
        .width('100%')
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.isDarkMode ? '#1A1510' : '#FFF8E7')
  }
}

/** 去重追加：返回新数组（ArkUI @Local 需要整数组替换才会触发刷新）。 */
function appendUnique(current: string[], id: string): string[] {
  if (current.indexOf(id) >= 0) {
    return current
  }
  const next: string[] = []
  for (let i = 0; i < current.length; i++) {
    next.push(current[i])
  }
  next.push(id)
  return next
}
