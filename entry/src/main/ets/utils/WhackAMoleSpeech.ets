/**
 * WhackAMoleSpeech - 开心打地鼠的语音文案（纯函数，可单测）
 *
 * 两段文案用途不同，刻意不重复同一句话：
 * - buildWhackAMoleIntroSpeech：工具出现时 ChatPage 自动朗读（配合 AI 正文，告诉孩子「来了什么游戏」）
 * - buildWhackAMoleOpeningSpeech：全屏 sheet 打开时卡片朗读的开场提示（告诉孩子这一局怎么玩、有多少秒、
 *   欢乐时间是什么），语音模式下孩子点开横幅就能先听到玩法
 *
 * 无论哪段都不读洞位/地鼠位置（洞位本来就是随机刷新的，没有可泄底文本）。
 */

import { getWamLevel } from './WhackAMoleLogic'

/** 工具出现时的自动朗读引导（ChatPage 语音模式用） */
export function buildWhackAMoleIntroSpeech(difficulty: number): string {
  const lv = getWamLevel(difficulty)
  return '我们来玩开心打地鼠，这次是' + lv.name + '。看到小地鼠就点它，背上长刺的小刺猬不能点哦。'
}

/** 全屏 sheet 打开时的开场提示（卡片在语音模式下朗读，可点 🔊 重听） */
export function buildWhackAMoleOpeningSpeech(difficulty: number): string {
  const lv = getWamLevel(difficulty)
  const seconds = Math.round(lv.gameTimeMs / 1000)
  return '欢迎来到开心打地鼠乐园！这次是' + lv.name + '，一共' + seconds.toString() + '秒。'
    + '看到小地鼠就点它，背上长刺的小刺猬不能点哦。'
    + '打到彩虹地鼠，还会进入欢乐时间，得分翻倍！'
}
