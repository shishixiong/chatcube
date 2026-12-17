/**
 * BubbleShooterAudioService - 泡泡龙背景音乐 + 反馈音
 *
 * 素材：rawfile/bubble/*.wav（纯合成的原创 WAV，见 tools/bubble-audio）。
 * 播放：SoundPool（低延迟、可多个反馈音并发、BGM 可循环）。
 *
 * 设计取舍：
 * - STREAM_USAGE_MUSIC（不是 GAME）：SoundPool 文档说明 MUSIC 走混音模式，
 *   尽量不打断老师正在播放的语音；BGM 音量也压在较低水平。
 * - BGM 与反馈音共用一个 SoundPool；默认开启，卡片提供「♪ 开/关」按钮。
 * - 所有初始化/播放失败都静默降级；没有音频设备也不影响游戏。
 * - 每个卡片一个实例，卡片销毁时 release，避免 BGM 残留。
 */

import { audio } from '@kit.AudioKit'
import { media } from '@kit.MediaKit'
import { common } from '@kit.AbilityKit'

interface BubbleSoundAsset {
  key: string
  file: string
}

const BGM_KEY: string = 'bgm'
const BGM_VOLUME: number = 0.30
const MAX_STREAMS: number = 12

const SOUND_ASSETS: BubbleSoundAsset[] = [
  { key: BGM_KEY, file: 'bubble/bgm_bubble_loop.wav' },
  { key: 'fire', file: 'bubble/sfx_fire.wav' },
  { key: 'bounce', file: 'bubble/sfx_bounce.wav' },
  { key: 'pop', file: 'bubble/sfx_pop.wav' },
  { key: 'drop', file: 'bubble/sfx_drop.wav' },
  { key: 'stick', file: 'bubble/sfx_stick.wav' },
  { key: 'swap', file: 'bubble/sfx_swap.wav' },
  { key: 'hint', file: 'bubble/sfx_hint.wav' },
  { key: 'win', file: 'bubble/sfx_win.wav' },
  { key: 'lose', file: 'bubble/sfx_lose.wav' }
]

const SFX_VOLUME: Record<string, number> = {
  'fire': 0.62,
  'bounce': 0.42,
  'pop': 0.72,
  'drop': 0.55,
  'stick': 0.45,
  'swap': 0.50,
  'hint': 0.55,
  'win': 0.70,
  'lose': 0.55
}

export class BubbleShooterAudioService {
  private pool: media.SoundPool | null = null
  private soundIds: Map<string, number> = new Map<string, number>()
  private bgmStreamId: number = -1
  private bgmWanted: boolean = false
  private bgmStarting: boolean = false
  private soundOn: boolean = true
  private appInBackground: boolean = false
  private disposed: boolean = false
  private loading: Promise<boolean> | null = null

  /** 初始化并加载全部素材。重复调用幂等；失败返回 false，不抛给 UI。 */
  init(context: common.UIAbilityContext): Promise<boolean> {
    if (this.pool !== null) {
      if (this.soundOn) {
        this.startBgm()
      }
      return Promise.resolve(true)
    }
    if (this.loading !== null) {
      return this.loading
    }
    this.loading = this.loadAll(context)
    return this.loading
  }

  private async loadAll(context: common.UIAbilityContext): Promise<boolean> {
    let pool: media.SoundPool | null = null
    try {
      const rendererInfo: audio.AudioRendererInfo = {
        usage: audio.StreamUsage.STREAM_USAGE_MUSIC,
        rendererFlags: 1
      }
      pool = await media.createSoundPool(MAX_STREAMS, rendererInfo)
      if (this.disposed) {
        await this.releasePool(pool)
        this.loading = null
        return false
      }
      for (let i = 0; i < SOUND_ASSETS.length; i++) {
        if (this.disposed) {
          break
        }
        const asset: BubbleSoundAsset = SOUND_ASSETS[i]
        try {
          const rawFd = context.resourceManager.getRawFdSync(asset.file)
          let soundId: number = -1
          try {
            soundId = await pool.load(rawFd.fd, rawFd.offset, rawFd.length)
          } finally {
            try {
              context.resourceManager.closeRawFdSync(asset.file)
            } catch (_closeError) {
              // 关闭 fd 失败不影响已经读入的素材
            }
          }
          if (soundId > 0) {
            this.soundIds.set(asset.key, soundId)
          }
        } catch (error) {
          console.warn('BubbleShooterAudioService', `load ${asset.file} failed: ${String(error)}`)
        }
      }
      if (this.disposed) {
        await this.releasePool(pool)
        this.loading = null
        return false
      }
      this.pool = pool
      this.loading = null
      if (this.soundOn) {
        this.startBgm()
      }
      return true
    } catch (error) {
      console.warn('BubbleShooterAudioService', `init failed: ${String(error)}`)
      if (pool !== null) {
        await this.releasePool(pool)
      }
      this.loading = null
      return false
    }
  }

  private async releasePool(pool: media.SoundPool): Promise<void> {
    try {
      await pool.release()
    } catch (_error) {
      // 已释放/服务退出时忽略
    }
  }

  /** 播放反馈音；键不存在、未加载、静音或已释放时静默返回 */
  playSfx(key: string): void {
    if (this.disposed || !this.soundOn || this.appInBackground || this.pool === null) {
      return
    }
    const soundId: number | undefined = this.soundIds.get(key)
    if (soundId === undefined) {
      return
    }
    const volume: number = SFX_VOLUME[key] ?? 0.55
    const params: media.PlayParameters = {
      loop: 0,
      rate: 0,
      leftVolume: volume,
      rightVolume: volume
    }
    const pool: media.SoundPool = this.pool
    pool.play(soundId, params).catch((_error: Object) => {
      // 反馈音失败不影响游戏
    })
  }

  /** 开始循环 BGM；已在播放/启动中则不重复 */
  startBgm(): void {
    if (this.disposed || !this.soundOn || this.appInBackground || this.pool === null) {
      return
    }
    const soundId: number | undefined = this.soundIds.get(BGM_KEY)
    if (soundId === undefined) {
      return
    }
    this.bgmWanted = true
    if (this.bgmStarting || this.bgmStreamId >= 0) {
      return
    }
    this.bgmStarting = true
    const params: media.PlayParameters = {
      loop: -1,
      rate: 0,
      leftVolume: BGM_VOLUME,
      rightVolume: BGM_VOLUME
    }
    const pool: media.SoundPool = this.pool
    pool.play(soundId, params).then((streamId: number) => {
      this.bgmStarting = false
      if (this.disposed || !this.soundOn || !this.bgmWanted) {
        if (!this.disposed && this.pool !== null) {
          this.pool.stop(streamId).catch((_error: Object) => {
          })
        }
        return
      }
      this.bgmStreamId = streamId
    }).catch((_error: Object) => {
      this.bgmStarting = false
    })
  }

  /** 应用切到后台：停 BGM 且暂停后续反馈音，直到回前台后的下一次交互 */
  pauseForBackground(): void {
    this.appInBackground = true
    this.stopBgm()
  }

  /** 回到前台后的下一次交互：清后台标记并在需要时续播 BGM */
  resumeAfterBackground(): void {
    this.appInBackground = false
    if (this.soundOn) {
      this.startBgm()
    }
  }

  stopBgm(): void {
    this.bgmWanted = false
    const streamId: number = this.bgmStreamId
    this.bgmStreamId = -1
    if (this.pool !== null && streamId >= 0) {
      this.pool.stop(streamId).catch((_error: Object) => {
        // 已自然停止/已释放时忽略
      })
    }
  }

  /** 卡片上的「♪ 开/关」 */
  setSoundOn(on: boolean): void {
    this.soundOn = on
    if (on) {
      if (this.pool !== null) {
        this.startBgm()
      }
    } else {
      this.stopBgm()
    }
  }

  /** 卡片销毁 / sheet 关闭时调用，必须彻底停止 BGM 并释放 SoundPool */
  release(): void {
    this.disposed = true
    this.bgmWanted = false
    const pool: media.SoundPool | null = this.pool
    const streamId: number = this.bgmStreamId
    this.pool = null
    this.bgmStreamId = -1
    this.bgmStarting = false
    this.soundIds.clear()
    if (pool === null) {
      return
    }
    if (streamId >= 0) {
      pool.stop(streamId).then(() => {
        this.releasePool(pool)
      }).catch((_error: Object) => {
        this.releasePool(pool)
      })
    } else {
      this.releasePool(pool)
    }
  }
}
