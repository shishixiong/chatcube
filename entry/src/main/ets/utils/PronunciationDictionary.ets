/**
 * PronunciationDictionary - read_aloud 音素评分词典的 rawfile 懒加载
 *
 * rawfile/pronunciation/cmudict.txt 约 730 KB / 39.7k 词条，首次评分时同步读取并
 * 解析一次，之后走内存缓存。加载失败返回 null，调用方回退旧的字符串匹配器。
 */

import common from '@ohos.app.ability.common'
import util from '@ohos.util'
import { parsePronunciationDictionary } from './ReadAloudScorer'

const RAWFILE_PATH: string = 'pronunciation/cmudict.txt'

let cached: Map<string, string[]> | null = null

export function loadPronunciationDictionary(
  context: common.Context): Map<string, string[]> | null {
  if (cached !== null) {
    return cached
  }
  try {
    const bytes: Uint8Array = context.resourceManager.getRawFileContentSync(RAWFILE_PATH)
    const text: string = new util.TextDecoder('utf-8').decodeToString(bytes)
    const dict: Map<string, string[]> = parsePronunciationDictionary(text)
    if (dict.size === 0) {
      return null
    }
    cached = dict
    return cached
  } catch (error) {
    console.error('PronunciationDictionary', `Failed to load: ${JSON.stringify(error)}`)
    return null
  }
}

export function getLoadedPronunciationDictionary(): Map<string, string[]> | null {
  return cached
}
