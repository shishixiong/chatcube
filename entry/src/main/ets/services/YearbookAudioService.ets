/**
 * 「我的这一年」背景音乐播放服务（单例）。
 *
 * - BGM 素材：rawfile/yearbook/assets/bgm.mp3（CC0 1.0，见 rawfile/yearbook/CREDITS.txt）
 * - 首次 start() 时复制到 cacheDir，再用 AVPlayer + fd:// 循环播放（loop = true）
 * - 提供 setMuted / duck（TTS 朗读期间压低音量）；release() 在覆盖层消失时释放
 * - 状态策略（muted/ducked/generation token）抽在 utils/YearbookAudioPolicy.ets 纯函数类
 * - 任何音频失败都静默吞掉，不影响动画播放
 */

import { media } from '@kit.MediaKit'
import { fileIo } from '@kit.CoreFileKit'
import { common } from '@kit.AbilityKit'
import { BusinessError } from '@kit.BasicServicesKit'
import { YearbookAudioPolicy } from '../utils/YearbookAudioPolicy'

const BGM_RAWFILE: string = 'yearbook/assets/bgm.mp3'
const BGM_CACHE_NAME: string = 'yearbook_bgm.mp3'

export class YearbookAudioService {
  private static instance: YearbookAudioService | null = null

  private policy: YearbookAudioPolicy = new YearbookAudioPolicy()
  private player: media.AVPlayer | null = null
  private currentFd: number = -1
  private starting: boolean = false
  private startingToken: number = -1
  private lastContext: common.UIAbilityContext | null = null

  static getInstance(): YearbookAudioService {
    if (YearbookAudioService.instance === null) {
      YearbookAudioService.instance = new YearbookAudioService()
    }
    return YearbookAudioService.instance
  }

  /** 把 rawfile 里的 BGM 复制到 cacheDir（已存在则跳过），返回缓存路径；失败返回 '' */
  private ensureCacheFile(context: common.UIAbilityContext): string {
    const cachePath: string = `${context.cacheDir}/${BGM_CACHE_NAME}`
    try {
      if (fileIo.accessSync(cachePath)) {
        return cachePath
      }
      const content: Uint8Array = context.resourceManager.getRawFileContentSync(BGM_RAWFILE)
      const outFile: fileIo.File = fileIo.openSync(cachePath,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC)
      try {
        fileIo.writeSync(outFile.fd, content.buffer)
      } finally {
        fileIo.closeSync(outFile.fd)
      }
      return cachePath
    } catch (error) {
      console.warn('YearbookAudioService', `ensureCacheFile failed: ${JSON.stringify(error)}`)
      return ''
    }
  }

  private finishStarting(token: number): void {
    if (this.startingToken === token) {
      this.starting = false
      this.startingToken = -1
    }
  }

  async start(context: common.UIAbilityContext): Promise<void> {
    this.lastContext = context
    const token: number = this.policy.beginStart()
    if (token < 0 || this.starting || this.player !== null) {
      return
    }
    this.starting = true
    this.startingToken = token
    try {
      const cachePath: string = this.ensureCacheFile(context)
      if (cachePath === '' || !this.policy.isTokenCurrent(token)) {
        this.finishStarting(token)
        return
      }
      const file: fileIo.File = fileIo.openSync(cachePath, fileIo.OpenMode.READ_ONLY)
      this.currentFd = file.fd
      const player: media.AVPlayer = await media.createAVPlayer()
      if (!this.policy.isTokenCurrent(token)) {
        // await 期间 release() 已发生：只清理本地实例，不污染服务状态
        try {
          player.release()
        } catch (_error) {
          // ignore
        }
        this.finishStarting(token)
        return
      }
      this.player = player
      player.on('stateChange', (state: string): void => {
        this.handleStateChange(state, player)
      })
      player.on('error', (err: BusinessError): void => {
        console.warn('YearbookAudioService', `AVPlayer error: ${err.code}, ${err.message}`)
      })
      player.url = `fd://${this.currentFd}`
      this.finishStarting(token)
    } catch (error) {
      console.warn('YearbookAudioService', `start failed: ${JSON.stringify(error)}`)
      this.finishStarting(token)
      if (this.policy.isTokenCurrent(token)) {
        this.releasePlayerAndFd()
      }
    }
  }

  private handleStateChange(state: string, player: media.AVPlayer): void {
    if (this.player !== player) {
      return
    }
    try {
      if (state === 'initialized') {
        player.prepare()
      } else if (state === 'prepared') {
        player.loop = true
        try {
          player.setVolume(this.policy.targetVolume())
        } catch (error) {
          console.warn('YearbookAudioService', `setVolume failed: ${JSON.stringify(error)}`)
        }
        if (this.policy.wantPlaying && !this.policy.muted) {
          player.play()
        }
      }
    } catch (error) {
      console.warn('YearbookAudioService', `stateChange ${state} failed: ${JSON.stringify(error)}`)
    }
  }

  private applyVolume(): void {
    if (this.player === null) {
      return
    }
    try {
      this.player.setVolume(this.policy.targetVolume())
    } catch (error) {
      console.warn('YearbookAudioService', `setVolume failed: ${JSON.stringify(error)}`)
    }
  }

  setMuted(muted: boolean): void {
    this.policy.muted = muted
    if (this.player !== null) {
      this.applyVolume()
    } else if (!muted && this.policy.wantPlaying && this.lastContext !== null) {
      void this.start(this.lastContext)
    }
  }

  /** TTS 朗读期间压低 BGM 音量 */
  duck(on: boolean): void {
    this.policy.ducked = on
    this.applyVolume()
  }

  stop(): void {
    this.policy.wantPlaying = false
    if (this.player === null) {
      return
    }
    try {
      if (this.player.state === 'playing') {
        this.player.pause()
      }
    } catch (error) {
      console.warn('YearbookAudioService', `stop failed: ${JSON.stringify(error)}`)
    }
  }

  private releasePlayerAndFd(): void {
    if (this.player !== null) {
      try {
        this.player.off('stateChange')
        this.player.off('error')
      } catch (_error) {
        // ignore
      }
      try {
        this.player.stop()
      } catch (_error) {
        // ignore
      }
      try {
        this.player.reset()
      } catch (_error) {
        // ignore
      }
      try {
        this.player.release()
      } catch (_error) {
        // ignore
      }
      this.player = null
    }
    if (this.currentFd >= 0) {
      try {
        fileIo.closeSync(this.currentFd)
      } catch (_error) {
        // ignore
      }
      this.currentFd = -1
    }
  }

  release(): void {
    this.policy.markReleased()
    this.starting = false
    this.startingToken = -1
    this.releasePlayerAndFd()
    this.lastContext = null
  }
}

export function getYearbookAudioService(): YearbookAudioService {
  return YearbookAudioService.getInstance()
}
