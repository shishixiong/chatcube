/**
 * RobotCoderProgressService - 机器人编程逐关进度的持久化门面
 *
 * 真正的进度数据与规则在 utils/RobotCoderProgress（纯函数，可单测）；
 * 这里只负责 PreferencesService 的读写与串行保存。
 */

import { getPreferencesService, PreferenceKeys } from './PreferencesService'
import {
  RobotCoderProgressData,
  createEmptyRobotCoderProgress,
  firstUnclearedRobotLevelId,
  isRobotDifficultyComplete,
  nextRobotLevelIdInTier,
  parseRobotCoderProgress,
  recordRobotLevelStars,
  robotLevelBestStars,
  serializeRobotCoderProgress
} from '../utils/RobotCoderProgress'

export class RobotCoderProgressService {
  private static instance: RobotCoderProgressService | null = null

  static getInstance(): RobotCoderProgressService {
    if (RobotCoderProgressService.instance === null) {
      RobotCoderProgressService.instance = new RobotCoderProgressService()
    }
    return RobotCoderProgressService.instance
  }

  private data: RobotCoderProgressData = createEmptyRobotCoderProgress()
  private loaded: boolean = false
  private loading: Promise<void> | null = null
  private saveChain: Promise<void> = Promise.resolve()

  /** 首次打开卡片时加载；并发调用共用同一个 Promise。 */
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
        PreferenceKeys.ROBOT_CODER_PROGRESS_JSON,
        ''
      )
      this.data = parseRobotCoderProgress(raw)
    } catch (_error) {
      this.data = createEmptyRobotCoderProgress()
    }
    this.loaded = true
  }

  /** 记录某关最佳星数（取 max）。必须在 ensureLoaded 之后调用。 */
  recordStars(levelId: string, stars: number): void {
    if (!this.loaded) {
      return
    }
    recordRobotLevelStars(this.data, levelId, stars)
    this.queueSave()
  }

  private queueSave(): void {
    const json: string = serializeRobotCoderProgress(this.data)
    this.saveChain = this.saveChain.then(() => {
      return getPreferencesService().setString(PreferenceKeys.ROBOT_CODER_PROGRESS_JSON, json)
    }).catch((_error: Object) => {
      // 写失败不阻塞游戏：下一次通关会再写
    })
  }

  getBestStars(levelId: string): number {
    return robotLevelBestStars(this.data, levelId)
  }

  getFirstUnclearedLevelId(difficulty: number): string {
    return firstUnclearedRobotLevelId(difficulty, this.data)
  }

  isDifficultyComplete(difficulty: number): boolean {
    return isRobotDifficultyComplete(difficulty, this.data)
  }

  nextLevelIdInTier(difficulty: number, currentIndex: number, clearedInSession: string[]): string {
    return nextRobotLevelIdInTier(difficulty, currentIndex, clearedInSession)
  }
}

let robotCoderProgressServiceInstance: RobotCoderProgressService | null = null

export function getRobotCoderProgressService(): RobotCoderProgressService {
  if (robotCoderProgressServiceInstance === null) {
    robotCoderProgressServiceInstance = RobotCoderProgressService.getInstance()
  }
  return robotCoderProgressServiceInstance
}
