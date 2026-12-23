/**
 * 「我的这一年」全屏成长动画覆盖层（Index 根节点 bindContentCover 的宿主内容）。
 *
 * - Web 容器加载 rawfile/yearbook/index.html（纯 Canvas 2D，完全离线）
 * - javaScriptProxy 注入 YearbookNativeBridge：数据下发 / 旁白 TTS / 静音 / 关闭
 * - 背景音乐由原生 YearbookAudioService（AVPlayer 循环）播放，TT 朗读期间自动压低
 * - 任何音频 / TTS 失败都不阻塞动画播放
 */

import { webview } from '@kit.ArkWeb'
import { common } from '@kit.AbilityKit'
import { UIContext } from '@kit.ArkUI'
import { ServiceRegistry } from '../services/ServiceRegistry'
import { getYearbookAudioService } from '../services/YearbookAudioService'

const YEARBOOK_PAGE_URL: string = 'resource://rawfile/yearbook/index.html'
const YEARBOOK_TTS_SPEED: number = 0.85
const YEARBOOK_BG_COLOR: string = '#FFF8EF'

/**
 * ArkWeb javaScriptProxy 注入对象（Web 侧 window.YearbookNativeBridge）。
 * 返回值统一用字符串：ArkWeb 代理方法对返回类型最宽容。
 */
class YearbookNativeBridge {
  getDataHandler: () => string = (): string => ''
  closeHandler: () => void = (): void => {}
  speakHandler: (text: string) => string = (): string => ''
  stopSpeakHandler: () => void = (): void => {}
  muteHandler: (muted: string) => void = (): void => {}

  getData(): string {
    return this.getDataHandler()
  }

  close(): string {
    this.closeHandler()
    return 'true'
  }

  /** 返回本次朗读序号（空串表示没有开始朗读），Web 侧靠它匹配完成回调 */
  speak(text: string): string {
    return this.speakHandler(text)
  }

  stopSpeak(): string {
    this.stopSpeakHandler()
    return 'true'
  }

  /** '1' = 静音，'0' = 取消静音 */
  setMuted(muted: string): string {
    this.muteHandler(muted)
    return 'true'
  }
}

@ComponentV2
export struct YearbookPlayerCover {
  @Param payloadJson: string = ''
  @Event onClose: () => void = () => {}

  private controller: webview.WebviewController = new webview.WebviewController()
  private bridge: YearbookNativeBridge = new YearbookNativeBridge()
  // Web 代理回调可能不在 UI 线程；状态写回统一 runScopedTask 到 UI 上下文。
  private uiContext: UIContext | null = null
  private disposed: boolean = false
  private speakSeq: number = 0
  private finishedSeq: number = 0

  aboutToAppear(): void {
    this.uiContext = this.getUIContext()
    this.bridge.getDataHandler = (): string => this.payloadJson
    this.bridge.closeHandler = (): void => {
      this.runOnUi((): void => {
        this.stopNarration()
        this.onClose()
      })
    }
    this.bridge.speakHandler = (text: string): string => this.speakNarration(text)
    this.bridge.stopSpeakHandler = (): void => {
      this.stopNarration()
    }
    this.bridge.muteHandler = (muted: string): void => {
      getYearbookAudioService().setMuted(muted === '1')
    }
    getYearbookAudioService().start(getContext(this) as common.UIAbilityContext).catch((error: Error): void => {
      console.warn('YearbookPlayerCover', `bgm start failed: ${error.message}`)
    })
  }

  aboutToDisappear(): void {
    this.disposed = true
    this.stopNarration()
    getYearbookAudioService().release()
  }

  private runOnUi(task: () => void): void {
    const ctx: UIContext | null = this.uiContext
    if (ctx === null) {
      task()
      return
    }
    ctx.runScopedTask((): void => {
      task()
    })
  }

  private duckOff(): void {
    getYearbookAudioService().duck(false)
  }

  private runWeb(script: string): void {
    try {
      this.controller.runJavaScript(script).catch((error: Error): void => {
        console.warn('YearbookPlayerCover', `runJavaScript failed: ${error.message}`)
      })
    } catch (error) {
      console.warn('YearbookPlayerCover', `runJavaScript failed: ${JSON.stringify(error)}`)
    }
  }

  /** 朗读结束（完成 / 出错）：通知 Web 侧解除「等旁白读完再翻页」的等待 */
  private finishNarration(seq: number): void {
    if (seq !== this.speakSeq || seq === this.finishedSeq) {
      return
    }
    this.finishedSeq = seq
    this.duckOff()
    this.runOnUi((): void => {
      this.runWeb('(function(){try{if(window.__yearbookSpeechDone){window.__yearbookSpeechDone(\'' +
        seq + '\');}}catch(e){}})();')
    })
  }

  private speakNarration(text: string): string {
    if (this.disposed || text === '') {
      return ''
    }
    this.speakSeq += 1
    const seq: number = this.speakSeq
    try {
      ServiceRegistry.tts().stop()
      getYearbookAudioService().duck(true)
      ServiceRegistry.tts().speak(text, {
        onStart: (): void => {},
        onComplete: (): void => {
          this.finishNarration(seq)
        },
        onError: (error: string): void => {
          console.warn('YearbookPlayerCover', `tts error: ${error}`)
          this.finishNarration(seq)
        }
      }, YEARBOOK_TTS_SPEED).catch((error: Error): void => {
        console.warn('YearbookPlayerCover', `tts speak failed: ${error.message}`)
        this.finishNarration(seq)
      })
    } catch (error) {
      console.warn('YearbookPlayerCover', `speakNarration failed: ${JSON.stringify(error)}`)
      this.finishNarration(seq)
    }
    return `${seq}`
  }

  private stopNarration(): void {
    // 作废在途朗读的回调（避免旧朗读完成后误发通知）
    this.speakSeq += 1
    try {
      ServiceRegistry.tts().stop()
    } catch (_error) {
      // ignore
    }
    this.duckOff()
  }

  build() {
    Web({ src: YEARBOOK_PAGE_URL, controller: this.controller })
      .width('100%')
      .height('100%')
      .javaScriptAccess(true)
      .zoomAccess(false)
      .horizontalScrollBarAccess(false)
      .verticalScrollBarAccess(false)
      .backgroundColor(YEARBOOK_BG_COLOR)
      .javaScriptProxy({
        object: this.bridge,
        name: 'YearbookNativeBridge',
        methodList: ['getData', 'close', 'speak', 'stopSpeak', 'setMuted'],
        controller: this.controller
      })
  }
}
