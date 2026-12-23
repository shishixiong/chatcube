/**
 * 「我的这一年」BGM 播放的纯状态策略（脱离 AVPlayer / 文件系统，便于单测）：
 * - muted / ducked / wantPlaying 状态与目标音量
 * - generation token：start() 异步等待期间若发生 release()，旧 token 失效，
 *   防止迟到的 AVPlayer 覆盖/污染新会话
 * - markReleased() 重置 muted（静音不跨覆盖层会话泄漏）
 */

const BGM_VOLUME: number = 0.3
// TTS 朗读期间只轻微压低，保持中等音量（0.3 → 0.22）
const BGM_DUCK_VOLUME: number = 0.22

export class YearbookAudioPolicy {
  muted: boolean = false
  ducked: boolean = false
  wantPlaying: boolean = false
  generation: number = 0

  /** start() 入口：记录播放意图；静音时返回 -1 表示本次不启动 */
  beginStart(): number {
    this.wantPlaying = true
    if (this.muted) {
      return -1
    }
    return this.generation
  }

  /** await 之后校验 token 是否仍有效（期间 release() 会让旧 token 失效） */
  isTokenCurrent(token: number): boolean {
    return token >= 0 && token === this.generation
  }

  /** 覆盖层关闭 / 释放：停播意图、清 duck、重置静音、作废所有 in-flight start */
  markReleased(): void {
    this.wantPlaying = false
    this.ducked = false
    this.muted = false
    this.generation += 1
  }

  targetVolume(): number {
    if (this.muted) {
      return 0
    }
    return this.ducked ? BGM_DUCK_VOLUME : BGM_VOLUME
  }
}
