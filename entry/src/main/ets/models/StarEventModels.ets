/**
 * 星星事件数据模型
 *
 * 用于星星奖励系统的核心数据契约。
 * - 写入: StarRewardService.recordEvent
 * - 存储: SQLite 表 star_events
 * - 读取: ChatPage 标题栏菜单项 / TodayStarDetailSheet
 */

export type StarActivityType = 'math_quiz' | 'english_quiz' | 'number_puzzle' | 'handwriting_practice' | 'categorization' | 'maze' | 'sudoku' | 'picture_vocab' | 'listening_quiz' | 'pinyin_quiz' | 'matching_pairs' | 'memory_match' | 'snake_game' | 'music_ear' | 'chat_correct' | 'hanzi_card' | 'pinyin_card' | 'picture_talk' | 'chinese_quiz' | 'map_card' | 'map_quiz' | 'map_puzzle' | 'vertical_math' | 'chain_factory' | 'whack_a_mole' | 'bubble_shooter' | 'robot_coder' | 'english_roleplay'

export interface StarEventInsert {
  createdAt: number
  activityType: StarActivityType
  stars: number
  toolCallId: string
  sessionId: string
  skillKey: string
  metadataJson: string
}

export interface StarEventRow {
  id: number
  createdAt: number
  activityType: string
  stars: number
  toolCallId: string
  sessionId: string
  skillKey: string
  metadataJson: string
}

export interface StarTypeBucket {
  count: number
  stars: number
}

export interface TodayStarSummaryByType {
  math_quiz: StarTypeBucket
  english_quiz: StarTypeBucket
  number_puzzle: StarTypeBucket
  handwriting_practice: StarTypeBucket
  categorization: StarTypeBucket
  maze: StarTypeBucket
  sudoku: StarTypeBucket
  picture_vocab: StarTypeBucket
  listening_quiz: StarTypeBucket
  pinyin_quiz: StarTypeBucket
  matching_pairs: StarTypeBucket
  memory_match: StarTypeBucket
  snake_game: StarTypeBucket
  music_ear: StarTypeBucket
  chat_correct: StarTypeBucket
  hanzi_card: StarTypeBucket
  pinyin_card: StarTypeBucket
  picture_talk: StarTypeBucket
  chinese_quiz: StarTypeBucket
  map_card: StarTypeBucket
  map_quiz: StarTypeBucket
  map_puzzle: StarTypeBucket
  vertical_math: StarTypeBucket
  chain_factory: StarTypeBucket
  whack_a_mole: StarTypeBucket
  bubble_shooter: StarTypeBucket
  robot_coder: StarTypeBucket
  english_roleplay: StarTypeBucket
}

export interface TodayStarSummary {
  total: number
  byType: TodayStarSummaryByType
}

export interface LastStarGrant {
  stars: number
  activityType: StarActivityType
  createdAt: number
}

export interface RecordStarEventResult {
  stars: number
}

export function createEmptyBucket(): StarTypeBucket {
  return { count: 0, stars: 0 }
}

export function createEmptyTodayStarSummary(): TodayStarSummary {
  const byType: TodayStarSummaryByType = {
    math_quiz: createEmptyBucket(),
    english_quiz: createEmptyBucket(),
    number_puzzle: createEmptyBucket(),
    handwriting_practice: createEmptyBucket(),
    categorization: createEmptyBucket(),
    maze: createEmptyBucket(),
    sudoku: createEmptyBucket(),
    picture_vocab: createEmptyBucket(),
    listening_quiz: createEmptyBucket(),
    pinyin_quiz: createEmptyBucket(),
    matching_pairs: createEmptyBucket(),
    memory_match: createEmptyBucket(),
    snake_game: createEmptyBucket(),
    music_ear: createEmptyBucket(),
    chat_correct: createEmptyBucket(),
    hanzi_card: createEmptyBucket(),
    pinyin_card: createEmptyBucket(),
    picture_talk: createEmptyBucket(),
    chinese_quiz: createEmptyBucket(),
    map_card: createEmptyBucket(),
    map_quiz: createEmptyBucket(),
    map_puzzle: createEmptyBucket(),
    vertical_math: createEmptyBucket(),
    chain_factory: createEmptyBucket(),
    whack_a_mole: createEmptyBucket(),
    bubble_shooter: createEmptyBucket(),
    robot_coder: createEmptyBucket(),
    english_roleplay: createEmptyBucket()
  }
  return { total: 0, byType: byType }
}

export interface StarActivityMeta {
  emoji: string
  shortLabel: string
  longLabel: string
  grantedHint: string
  unit: string
}

export interface StarActivityMetaMap {
  math_quiz: StarActivityMeta
  english_quiz: StarActivityMeta
  number_puzzle: StarActivityMeta
  handwriting_practice: StarActivityMeta
  categorization: StarActivityMeta
  maze: StarActivityMeta
  sudoku: StarActivityMeta
  picture_vocab: StarActivityMeta
  listening_quiz: StarActivityMeta
  pinyin_quiz: StarActivityMeta
  matching_pairs: StarActivityMeta
  memory_match: StarActivityMeta
  snake_game: StarActivityMeta
  music_ear: StarActivityMeta
  chat_correct: StarActivityMeta
  hanzi_card: StarActivityMeta
  pinyin_card: StarActivityMeta
  picture_talk: StarActivityMeta
  chinese_quiz: StarActivityMeta
  map_card: StarActivityMeta
  map_quiz: StarActivityMeta
  map_puzzle: StarActivityMeta
  vertical_math: StarActivityMeta
  chain_factory: StarActivityMeta
  whack_a_mole: StarActivityMeta
  bubble_shooter: StarActivityMeta
  robot_coder: StarActivityMeta
  english_roleplay: StarActivityMeta
}

const META_MATH: StarActivityMeta = {
  emoji: '🧮',
  shortLabel: '数学',
  longLabel: '数学题',
  grantedHint: '数学题答对',
  unit: '题'
}
const META_ENGLISH: StarActivityMeta = {
  emoji: '📚',
  shortLabel: '英语',
  longLabel: '英语题',
  grantedHint: '英语题答对',
  unit: '题'
}
const META_PUZZLE: StarActivityMeta = {
  emoji: '🎮',
  shortLabel: '华容道',
  longLabel: '数字华容道',
  grantedHint: '数字华容道完成',
  unit: '局'
}
const META_HANDWRITING: StarActivityMeta = {
  emoji: '✏️',
  shortLabel: '写字',
  longLabel: '学写字',
  grantedHint: '学写字完成',
  unit: '字'
}
const META_CATEGORIZATION: StarActivityMeta = {
  emoji: '📦',
  shortLabel: '分类',
  longLabel: '分类小管家',
  grantedHint: '分类小管家完成',
  unit: '局'
}
const META_MAZE: StarActivityMeta = {
  emoji: '🧭',
  shortLabel: '迷宫',
  longLabel: '走迷宫',
  grantedHint: '走出迷宫',
  unit: '局'
}
const META_SUDOKU: StarActivityMeta = {
  emoji: '🔢',
  shortLabel: '数独',
  longLabel: '数独',
  grantedHint: '数独完成',
  unit: '局'
}
const META_LISTENING: StarActivityMeta = {
  emoji: '👂',
  shortLabel: '听力',
  longLabel: '英语听力',
  grantedHint: '听力答对',
  unit: '题'
}
const META_PINYIN: StarActivityMeta = {
  emoji: '🔤',
  shortLabel: '拼音',
  longLabel: '拼音认读',
  grantedHint: '拼音答对',
  unit: '题'
}
const META_MATCHING: StarActivityMeta = {
  emoji: '🔗',
  shortLabel: '连一连',
  longLabel: '观察配对',
  grantedHint: '配对完成',
  unit: '局'
}
const META_MEMORY_MATCH: StarActivityMeta = {
  emoji: '🎴',
  shortLabel: '记忆',
  longLabel: '记忆翻牌',
  grantedHint: '记忆翻牌完成',
  unit: '局'
}
const META_SNAKE_GAME: StarActivityMeta = {
  emoji: '🐍',
  shortLabel: '贪吃蛇',
  longLabel: '贪吃蛇',
  grantedHint: '贪吃蛇完成',
  unit: '局'
}
const META_MUSIC: StarActivityMeta = {
  emoji: '🎵',
  shortLabel: '音乐',
  longLabel: '音符小耳朵',
  grantedHint: '音符小耳朵完成',
  unit: '局'
}
const META_CHAT_CORRECT: StarActivityMeta = {
  emoji: '💬',
  shortLabel: '聊天',
  longLabel: '聊天答对',
  grantedHint: '聊天答对',
  unit: '次'
}
const META_PICTURE_VOCAB: StarActivityMeta = {
  emoji: '🖼️',
  shortLabel: '识词',
  longLabel: '看图识词',
  grantedHint: '看图识词答对',
  unit: '题'
}
const META_HANZI_CARD: StarActivityMeta = {
  emoji: '🈶',
  shortLabel: '识字',
  longLabel: '汉字小课堂',
  grantedHint: '汉字小课堂学完',
  unit: '字'
}
const META_PINYIN_CARD: StarActivityMeta = {
  emoji: '🅰️',
  shortLabel: '拼读',
  longLabel: '拼音小课堂',
  grantedHint: '拼音小课堂学完',
  unit: '课'
}
const META_PICTURE_TALK: StarActivityMeta = {
  emoji: '🗣️',
  shortLabel: '说话',
  longLabel: '看图说话',
  grantedHint: '看图说话完成',
  unit: '次'
}
const META_CHINESE_QUIZ: StarActivityMeta = {
  emoji: '📖',
  shortLabel: '语文',
  longLabel: '语文小练习',
  grantedHint: '语文题答对',
  unit: '题'
}
const META_MAP_CARD: StarActivityMeta = {
  emoji: '🗺️',
  shortLabel: '地图',
  longLabel: '中国地图小课堂',
  grantedHint: '地图课学完',
  unit: '次'
}
const META_MAP_QUIZ: StarActivityMeta = {
  emoji: '🧭',
  shortLabel: '地图题',
  longLabel: '中国地图出题',
  grantedHint: '地图题答对',
  unit: '题'
}
const META_MAP_PUZZLE: StarActivityMeta = {
  emoji: '🧩',
  shortLabel: '拼图',
  longLabel: '中国地图拼图',
  grantedHint: '拼完地图',
  unit: '局'
}
const META_CHAIN_FACTORY: StarActivityMeta = {
  emoji: '🏭',
  shortLabel: '工厂',
  longLabel: '连锁反应工厂',
  grantedHint: '工厂跑通了',
  unit: '局'
}
const META_WHACK_A_MOLE: StarActivityMeta = {
  emoji: '🐹',
  shortLabel: '打地鼠',
  longLabel: '开心打地鼠',
  grantedHint: '打完一局打地鼠',
  unit: '局'
}
const META_BUBBLE_SHOOTER: StarActivityMeta = {
  emoji: '🫧',
  shortLabel: '泡泡龙',
  longLabel: '泡泡龙',
  grantedHint: '泡泡消完啦',
  unit: '局'
}
const META_ROBOT_CODER: StarActivityMeta = {
  emoji: '🤖',
  shortLabel: '机器人',
  longLabel: '机器人编程',
  grantedHint: '机器人走到星星啦',
  unit: '局'
}
const META_VERTICAL_MATH: StarActivityMeta = {
  emoji: '📐',
  shortLabel: '竖式',
  longLabel: '竖式练习',
  grantedHint: '竖式练习答对',
  unit: '题'
}
const META_ENGLISH_ROLEPLAY: StarActivityMeta = {
  emoji: '🎭',
  shortLabel: '小剧场',
  longLabel: '英语小剧场',
  grantedHint: '英语小剧场完成',
  unit: '课'
}

const metaRecord: StarActivityMetaMap = {
  math_quiz: META_MATH,
  english_quiz: META_ENGLISH,
  number_puzzle: META_PUZZLE,
  handwriting_practice: META_HANDWRITING,
  categorization: META_CATEGORIZATION,
  maze: META_MAZE,
  sudoku: META_SUDOKU,
  picture_vocab: META_PICTURE_VOCAB,
  listening_quiz: META_LISTENING,
  pinyin_quiz: META_PINYIN,
  matching_pairs: META_MATCHING,
  memory_match: META_MEMORY_MATCH,
  snake_game: META_SNAKE_GAME,
  music_ear: META_MUSIC,
  chat_correct: META_CHAT_CORRECT,
  hanzi_card: META_HANZI_CARD,
  pinyin_card: META_PINYIN_CARD,
  picture_talk: META_PICTURE_TALK,
  chinese_quiz: META_CHINESE_QUIZ,
  map_card: META_MAP_CARD,
  map_quiz: META_MAP_QUIZ,
  map_puzzle: META_MAP_PUZZLE,
  vertical_math: META_VERTICAL_MATH,
  chain_factory: META_CHAIN_FACTORY,
  whack_a_mole: META_WHACK_A_MOLE,
  bubble_shooter: META_BUBBLE_SHOOTER,
  robot_coder: META_ROBOT_CODER,
  english_roleplay: META_ENGLISH_ROLEPLAY
}
export const STAR_ACTIVITY_META: StarActivityMetaMap = metaRecord

const activityTypes: StarActivityType[] = ['math_quiz', 'english_quiz', 'number_puzzle', 'handwriting_practice', 'categorization', 'maze', 'sudoku', 'picture_vocab', 'listening_quiz', 'pinyin_quiz', 'matching_pairs', 'memory_match', 'snake_game', 'music_ear', 'chat_correct', 'hanzi_card', 'pinyin_card', 'picture_talk', 'chinese_quiz', 'map_card', 'map_quiz', 'map_puzzle', 'vertical_math', 'chain_factory', 'whack_a_mole', 'bubble_shooter', 'robot_coder', 'english_roleplay']
export const STAR_ACTIVITY_TYPES: StarActivityType[] = activityTypes

export function getBucketFromSummary(summary: TodayStarSummary, type: StarActivityType): StarTypeBucket {
  const byType: TodayStarSummaryByType = summary.byType
  if (type === 'math_quiz') {
    return byType.math_quiz
  }
  if (type === 'english_quiz') {
    return byType.english_quiz
  }
  if (type === 'handwriting_practice') {
    return byType.handwriting_practice
  }
  if (type === 'categorization') {
    return byType.categorization
  }
  if (type === 'maze') {
    return byType.maze
  }
  if (type === 'sudoku') {
    return byType.sudoku
  }
  if (type === 'music_ear') {
    return byType.music_ear
  }
  if (type === 'chat_correct') {
    return byType.chat_correct
  }
  if (type === 'picture_vocab') {
    return byType.picture_vocab
  }
  if (type === 'listening_quiz') {
    return byType.listening_quiz
  }
  if (type === 'pinyin_quiz') {
    return byType.pinyin_quiz
  }
  if (type === 'matching_pairs') {
    return byType.matching_pairs
  }
  if (type === 'memory_match') {
    return byType.memory_match
  }
  if (type === 'snake_game') {
    return byType.snake_game
  }
  if (type === 'hanzi_card') {
    return byType.hanzi_card
  }
  if (type === 'pinyin_card') {
    return byType.pinyin_card
  }
  if (type === 'picture_talk') {
    return byType.picture_talk
  }
  if (type === 'chinese_quiz') {
    return byType.chinese_quiz
  }
  if (type === 'map_card') {
    return byType.map_card
  }
  if (type === 'map_quiz') {
    return byType.map_quiz
  }
  if (type === 'map_puzzle') {
    return byType.map_puzzle
  }
  if (type === 'vertical_math') {
    return byType.vertical_math
  }
  if (type === 'chain_factory') {
    return byType.chain_factory
  }
  if (type === 'whack_a_mole') {
    return byType.whack_a_mole
  }
  if (type === 'bubble_shooter') {
    return byType.bubble_shooter
  }
  if (type === 'robot_coder') {
    return byType.robot_coder
  }
  if (type === 'english_roleplay') {
    return byType.english_roleplay
  }
  return byType.number_puzzle
}

export function getActivityMeta(type: StarActivityType): StarActivityMeta {
  if (type === 'math_quiz') {
    return META_MATH
  }
  if (type === 'english_quiz') {
    return META_ENGLISH
  }
  if (type === 'handwriting_practice') {
    return META_HANDWRITING
  }
  if (type === 'categorization') {
    return META_CATEGORIZATION
  }
  if (type === 'maze') {
    return META_MAZE
  }
  if (type === 'sudoku') {
    return META_SUDOKU
  }
  if (type === 'music_ear') {
    return META_MUSIC
  }
  if (type === 'chat_correct') {
    return META_CHAT_CORRECT
  }
  if (type === 'picture_vocab') {
    return META_PICTURE_VOCAB
  }
  if (type === 'listening_quiz') {
    return META_LISTENING
  }
  if (type === 'pinyin_quiz') {
    return META_PINYIN
  }
  if (type === 'matching_pairs') {
    return META_MATCHING
  }
  if (type === 'memory_match') {
    return META_MEMORY_MATCH
  }
  if (type === 'snake_game') {
    return META_SNAKE_GAME
  }
  if (type === 'hanzi_card') {
    return META_HANZI_CARD
  }
  if (type === 'pinyin_card') {
    return META_PINYIN_CARD
  }
  if (type === 'picture_talk') {
    return META_PICTURE_TALK
  }
  if (type === 'chinese_quiz') {
    return META_CHINESE_QUIZ
  }
  if (type === 'map_card') {
    return META_MAP_CARD
  }
  if (type === 'map_quiz') {
    return META_MAP_QUIZ
  }
  if (type === 'map_puzzle') {
    return META_MAP_PUZZLE
  }
  if (type === 'vertical_math') {
    return META_VERTICAL_MATH
  }
  if (type === 'chain_factory') {
    return META_CHAIN_FACTORY
  }
  if (type === 'whack_a_mole') {
    return META_WHACK_A_MOLE
  }
  if (type === 'bubble_shooter') {
    return META_BUBBLE_SHOOTER
  }
  if (type === 'robot_coder') {
    return META_ROBOT_CODER
  }
  if (type === 'english_roleplay') {
    return META_ENGLISH_ROLEPLAY
  }
  return META_PUZZLE
}

/**
 * 取活动的 SymbolGlyph 资源, 用于 v2 视觉升级的 icon well
 * 集中在此处让 TodayStarDetailSheet 复用
 */
export function getActivitySymbol(type: StarActivityType): Resource {
  if (type === 'math_quiz') {
    return $r('sys.symbol.plus')
  }
  if (type === 'english_quiz') {
    return $r('sys.symbol.doc_plaintext')
  }
  if (type === 'handwriting_practice') {
    return $r('sys.symbol.AI_pencil')
  }
  if (type === 'categorization') {
    return $r('sys.symbol.folder')
  }
  if (type === 'maze') {
    return $r('sys.symbol.wand_and_stars')
  }
  if (type === 'sudoku') {
    return $r('sys.symbol.dot_grid_2x2')
  }
  if (type === 'music_ear') {
    return $r('sys.symbol.speaker_wave_2')
  }
  if (type === 'chat_correct') {
    return $r('sys.symbol.message')
  }
  if (type === 'picture_vocab') {
    return $r('sys.symbol.translate')
  }
  if (type === 'listening_quiz') {
    return $r('sys.symbol.speaker_wave_2')
  }
  if (type === 'pinyin_quiz') {
    return $r('sys.symbol.character_textbox')
  }
  if (type === 'matching_pairs') {
    return $r('sys.symbol.link')
  }
  if (type === 'memory_match') {
    return $r('sys.symbol.checkmark_square_on_square')
  }
  if (type === 'snake_game') {
    return $r('sys.symbol.dot_grid_2x2')
  }
  if (type === 'hanzi_card') {
    return $r('sys.symbol.character')
  }
  if (type === 'pinyin_card') {
    return $r('sys.symbol.textformat')
  }
  if (type === 'picture_talk') {
    return $r('sys.symbol.mic')
  }
  if (type === 'chinese_quiz') {
    return $r('sys.symbol.book')
  }
  if (type === 'map_card') {
    return $r('sys.symbol.map')
  }
  if (type === 'map_quiz') {
    return $r('sys.symbol.map')
  }
  if (type === 'map_puzzle') {
    return $r('sys.symbol.puzzle')
  }
  if (type === 'vertical_math') {
    return $r('sys.symbol.plus_circle')
  }
  if (type === 'chain_factory') {
    return $r('sys.symbol.checkmark_square_on_square')
  }
  if (type === 'whack_a_mole') {
    return $r('sys.symbol.dot_grid_2x2')
  }
  if (type === 'bubble_shooter') {
    return $r('sys.symbol.dot_grid_2x2')
  }
  if (type === 'robot_coder') {
    return $r('sys.symbol.dot_grid_2x2')
  }
  if (type === 'english_roleplay') {
    return $r('sys.symbol.message')
  }
  return $r('sys.symbol.lightbulb')
}

/**
 * 顶部"今日小明星"主题的 SymbolGlyph, 集中一处便于统一调整
 */
export function getTodayStarHeaderSymbol(): Resource {
  return $r('sys.symbol.wand_and_stars')
}

// 星星奖励系统专用颜色 token
// STAR_SUCCESS_GREEN: 与 NumberPuzzleCard 私有 SUCCESS_GREEN 同步, 用作"授予星星"的视觉锚点
// STAR_CELEBRATION_GOLD: 与 NumberPuzzleCard 琥珀 tile 起点色一致, 用于首次授星的高光
export const STAR_SUCCESS_GREEN: string = '#22C55E'
export const STAR_CELEBRATION_GOLD: string = '#F59E0B'
