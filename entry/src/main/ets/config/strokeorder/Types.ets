// 笔顺数据类型定义
// 分片文件（Shard*.ets / Legacy.ets）只依赖本文件，避免循环引用。

/**
 * 单笔画。
 * path  — hanzi-writer-data 的 SVG 轮廓（filled outline，1024×1024，Y-up）
 * label — 规范笔画名（横 / 竖弯钩 / 横折钩 …）
 */
export interface HandwritingStroke {
  path: string
  label: string
}
