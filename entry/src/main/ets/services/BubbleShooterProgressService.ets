/**
 * BubbleShooterProgressService - 泡泡龙逐关进度的持久化门面
 *
 * 真正的进度数据与规则在 utils/BubbleShooterProgress（纯函数，可单测）；
 * 这里只负责 PreferencesService 的读写与串行保存，避免快速连续通关时
 * 旧快照覆盖新快照。
 */

import { getPreferencesService, PreferenceKeys } from './PreferencesService'
import {
  BubbleShooterProgressData,
  bubbleLevelClearCount,
  clearedBubbleLevelCount,
  createEmptyBubbleProgress,
  firstIncompleteBubbleDifficulty,
  firstUnclearedBubbleLevelIndex,
  incrementBubbleLevelClear,
  isBubbleDifficultyComplete,
  parseBubbleProgress,
  serializeBubbleProgress
} from '../utils/BubbleShooterProgress'

export class BubbleShooterProgressService {
  private static instance: BubbleShooterProgressService | null = null

  static getInstance(): BubbleShooterProgressService {
    if (BubbleShooterProgressService.instance === null) {
      BubbleShooterProgressService.instance = new BubbleShooterProgressService()
    }
    return BubbleShooterProgressService.instance
  }

  private data: BubbleShooterProgressData = createEmptyBubbleProgress()
  private loaded: boolean = false
  private loading: Promise<void> | null = null
  private saveChain: Promise<void> = Promise.resolve()

  /** 首次打开卡片时加载；并发调用共用同一个 Promise */
  async ensureLoaded(): Promise<void> {
    if (this.loaded) {
      return
    }
    if (this.loading !== null) {
      await this.loading
      return
    }
    const loading: Promise<void> = this.load()
    this.loading = loading
    await loading
    this.loading = null
  }

  private async load(): Promise<void> {
    try {
      const raw: string = await getPreferencesService().getString(
        PreferenceKeys.BUBBLE_SHOOTER_PROGRESS_JSON,
        ''
      )
      this.data = parseBubbleProgress(raw)
    } catch (_error) {
      this.data = createEmptyBubbleProgress()
    }
    this.loaded = true
  }

  /** 记录某一关通关一次。必须在 ensureLoaded 之后调用。 */
  recordClear(levelId: string): void {
    if (!this.loaded) {
      return
    }
    incrementBubbleLevelClear(this.data, levelId)
    this.queueSave()
  }

  private queueSave(): void {
    const json: string = serializeBubbleProgress(this.data)
    this.saveChain = this.saveChain.then(() => {
      return getPreferencesService().setString(PreferenceKeys.BUBBLE_SHOOTER_PROGRESS_JSON, json)
    }).catch((_error: Object) => {
      // 写失败不阻塞游戏：下一次通关会再写
    })
  }

  getClearCount(levelId: string): number {
    return bubbleLevelClearCount(this.data, levelId)
  }

  isDifficultyComplete(difficulty: number): boolean {
    return isBubbleDifficultyComplete(this.data, difficulty)
  }

  /** 自动开始难度：第一个还没完成的难度（全完成停在最大难度） */
  getAutoStartDifficulty(): number {
    return firstIncompleteBubbleDifficulty(this.data)
  }

  /** 该难度下第一个还没通关的关卡 index；全通关返回 0 */
  getFirstUnclearedLevelIndex(difficulty: number): number {
    return firstUnclearedBubbleLevelIndex(this.data, difficulty)
  }

  getStickerCount(): number {
    return clearedBubbleLevelCount(this.data)
  }

  getData(): BubbleShooterProgressData {
    return this.data
  }
}

export function getBubbleShooterProgressService(): BubbleShooterProgressService {
  return BubbleShooterProgressService.getInstance()
}
