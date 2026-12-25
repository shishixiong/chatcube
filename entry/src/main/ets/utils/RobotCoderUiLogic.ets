/**
 * RobotCoderUiLogic - RobotCoderCard 的纯展示/交互文案逻辑（无 ArkUI 依赖，可单测）
 */

import { RobotDirection } from './RobotCoderEngine'

export interface RobotCoderQuitDialogCopy {
  title: string
  message: string
  keepLabel: string
  quitLabel: string
}

export function robotCoderQuitDialogCopy(): RobotCoderQuitDialogCopy {
  const copy: RobotCoderQuitDialogCopy = {
    title: '真的不玩了吗？',
    message: '确定要结束机器人编程吗？已经获得的星星会保留哦',
    keepLabel: '继续玩',
    quitLabel: '退出'
  }
  return copy
}

export function formatRobotCoderHeadBadge(
  bestStars: number,
  tokensUsed: number,
  maxTokens: number
): string {
  const budget: string = '指令 ' + tokensUsed.toString() + '/' + maxTokens.toString()
  if (bestStars > 0) {
    const safe: number = bestStars > 3 ? 3 : bestStars
    return '最佳 ⭐' + safe.toString() + ' · ' + budget
  }
  return budget
}

export function robotArrowForDirection(dir: RobotDirection): string {
  if (dir === 'N') {
    return '↑'
  }
  if (dir === 'E') {
    return '→'
  }
  if (dir === 'S') {
    return '↓'
  }
  return '←'
}

/** 静态格子 key：只由位置与格子内容决定，机器人移动不会重建网格。 */
export function robotCellKey(row: number, col: number, emoji: string): string {
  return 'rcell_' + row.toString() + '_' + col.toString() + '_' + emoji
}

export function robotCellOffsetX(col: number, cellSize: number, gap: number): number {
  return col * (cellSize + gap)
}

export function robotCellOffsetY(row: number, cellSize: number, gap: number): number {
  return row * (cellSize + gap)
}

export function robotFailureText(
  reason: string,
  wallEmoji: string,
  onGoalWithoutAllGems: boolean
): string {
  if (reason === 'hit_wall' || reason === 'out_of_bounds') {
    return '撞到墙啦 ' + wallEmoji + ' 看看是哪一步走错了？'
  }
  if (reason === 'max_ops') {
    return '程序太长了，试试用循环吧'
  }
  if (reason === 'incomplete') {
    return onGoalWithoutAllGems ? '还有宝石没收集到哦' : '机器人停下来了，还没走到星星那里'
  }
  return ''
}

export function robotEditErrorText(error: string, maxRepeat: number): string {
  if (error === 'budget_exhausted') {
    return '指令用完啦，可以删掉一条再试试'
  }
  if (error === 'loop_body_full') {
    return '循环里最多 4 条指令哦'
  }
  if (error === 'loop_disabled') {
    return '这一关还不用循环哦'
  }
  if (error === 'invalid_count') {
    return '重复次数要在 2 到 ' + maxRepeat.toString() + ' 之间哦'
  }
  return '这个操作现在不行哦'
}

export function robotClearedHintText(
  runs: number,
  tokensUsed: number,
  optimalTokens: number
): string {
  if (tokensUsed > optimalTokens) {
    return '你用了 ' + tokensUsed.toString() + ' 条指令，最少只要 ' +
      optimalTokens.toString() + ' 条哦'
  }
  if (runs > 1) {
    return '用了最短的 ' + tokensUsed.toString() + ' 条指令！下次争取一次就跑对'
  }
  return '一次就找到最短程序！'
}
