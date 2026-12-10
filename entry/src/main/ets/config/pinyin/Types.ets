// 拼音字典类型定义
// 分片文件（Shard*.ets）只依赖本文件，避免循环引用。

/**
 * 单字拼音条目。
 * char     — 汉字
 * readings — 全读音，readings[0] 为主读音（低年级教材优先读音），其余为多音字读音。
 *            用数组而非单值，是为了让「长/行/重/了」这类多音字不再被误判成错题。
 */
export interface PinyinEntry {
  char: string
  readings: string[]
}
