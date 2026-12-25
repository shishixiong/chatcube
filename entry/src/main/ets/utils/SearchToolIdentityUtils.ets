export const LEGACY_WEB_SEARCH_TOOL_ID: string = 'web_search'
export const SEARCH_WEB_TOOL_ID: string = 'search_web'
export const SCRAPE_WEB_TOOL_ID: string = 'scrape_web'
export const ASK_USER_TOOL_ID: string = 'ask_user'
export const GET_TIME_INFO_TOOL_ID: string = 'get_time_info'
export const IMAGE_GENERATION_TOOL_ID: string = 'image_generation'
export const MUSIC_GENERATION_TOOL_ID: string = 'music_generation'
export const CHILD_PROFILE_TOOL_ID: string = 'child_profile'
export const MATH_VERIFY_TOOL_ID: string = 'math_verify'
export const MATH_QUIZ_TOOL_ID: string = 'math_quiz'
export const MATH_TEACH_TOOL_ID: string = 'math_teach'
export const ENGLISH_QUIZ_TOOL_ID: string = 'english_quiz'
// 旧版数字华容道工具名。已规范化为 NUMBER_PUZZLE_TOOL_ID, 但历史会话消息里
// 持久化的 functionName 永远是 huarongdao, 渲染/分发守卫必须保留此 legacy 常量。
export const HUARONGDAO_TOOL_ID: string = 'huarongdao'
export const NUMBER_PUZZLE_TOOL_ID: string = 'number_puzzle'
export const HANDWRITING_PRACTICE_TOOL_ID: string = 'handwriting_practice'
export const CATEGORIZATION_TOOL_ID: string = 'categorization'
export const VERTICAL_MATH_TOOL_ID: string = 'vertical_math'
export const GRANT_STAR_TOOL_ID: string = 'grant_star'
export const MAZE_TOOL_ID: string = 'maze'
export const SUDOKU_TOOL_ID: string = 'sudoku'
export const PICTURE_VOCAB_TOOL_ID: string = 'picture_vocab'
export const LISTENING_QUIZ_TOOL_ID: string = 'listening_quiz'
export const PINYIN_QUIZ_TOOL_ID: string = 'pinyin_quiz'
export const MATCHING_PAIRS_TOOL_ID: string = 'matching_pairs'
// 记忆翻牌（2026-10-05）：宝石主题翻牌配对小游戏, kids_games 专属（镜像 math_teach 先例）。
export const MEMORY_MATCH_TOOL_ID: string = 'memory_match'
// 贪吃蛇（2026-10-06）：经典贪吃蛇小游戏, 参考 docs/tanshishe_game.html 原型。
// 16×16 网格, 红苹果 + 金色星星限时奖励 + 连击系统, kids_games 专属（镜像 memory_match 先例）。
export const SNAKE_GAME_TOOL_ID: string = 'snake_game'
// 音符小耳朵（2026-11-07）：听觉训练小游戏, kids_games 专属。
export const MUSIC_EAR_TOOL_ID: string = 'music_ear'
// 语文 v2（2026-09-29）：讲解型 hanzi_card / pinyin_card + 表达型 picture_talk
// + 练习路由器 chinese_quiz（word_build / sentence_order / lookalike / antonym 四 mode）。
export const HANZI_CARD_TOOL_ID: string = 'hanzi_card'
export const PINYIN_CARD_TOOL_ID: string = 'pinyin_card'
export const PICTURE_TALK_TOOL_ID: string = 'picture_talk'
export const CHINESE_QUIZ_TOOL_ID: string = 'chinese_quiz'
// 中国地图教学工具（2026-10-21）：讲解型 map_card + 练习型 map_quiz（choice/locate/write 三 mode）
// + 拼图型 map_puzzle（2026-10-26：拖拽/点击把省份碎片拼回地图，按错误次数授星）。
export const MAP_CARD_TOOL_ID: string = 'map_card'
export const MAP_QUIZ_TOOL_ID: string = 'map_quiz'
export const MAP_PUZZLE_TOOL_ID: string = 'map_puzzle'
// 客餐厅 3D 英语探索（2026-10-24）：讲解型房间工具。37 件可点击物品（客厅 15 + 餐厅 10 + 厨房 12）
// + 单词卡 + TTS 发音, 参考 open-design 原型 kid-room-3d-english（11.8m × 6m 低多边形客餐厅 + 开放厨房）。
export const ROOM_ENGLISH_TOOL_ID: string = 'room_english'
// 小词城 3D 英语探索（2026-11-01）：讲解型城市工具。50 个可点击单词（地点/交通/街道/人物/自然/动物）
// + 5 个分区镜头 + 单词卡 + TTS 发音，参考 open-design 原型 word-city（120m × 90m 低多边形城市）。
export const CITY_ENGLISH_TOOL_ID: string = 'city_english'
// 阳光农场 3D 英语探索（2026-11-06）：讲解型农场工具。50 个可点击单词（地点/动物/农作物/农机/自然/人物）
// + 5 个分区镜头 + 单词卡 + TTS 发音，参考 open-design 原型 sunny-farm（140m × 110m 低多边形农场）。
export const FARM_ENGLISH_TOOL_ID: string = 'farm_english'
// 3D 机场英语探索（2026-11-20）：讲解型机场工具。50 个可点击单词（地点/飞机/车辆/人物/设施）
// + 5 个分区镜头 + 单词卡 + TTS 发音，模型取自 polyfork Airport kit。
export const AIRPORT_ENGLISH_TOOL_ID: string = 'airport_english'
// 3D 圣诞村英语探索（2026-11-21）：讲解型圣诞村工具。33 个可点击单词（地点/人物/动物/礼物/
// 雪地玩乐/圣诞树/装饰）+ 5 个分区镜头 + 6 组近义词，模型取自 polyfork Christmas Village kit。
export const CHRISTMAS_ENGLISH_TOOL_ID: string = 'christmas_english'
// 暖阳农场 3D 英语探索（2026-11-20）：讲解型农场工具。55 个可点击单词（地点 16 / 动物 7 / 作物 8 / 工具 12 / 自然 11 / 人物 1）
// + 5 个分区镜头 + 单词卡 + TTS 发音，场景取自 polyfork Cozy Farm kit 官方 617 位布局。
export const COZY_FARM_ENGLISH_TOOL_ID: string = 'cozy_farm_english'
// 3D 工地英语探索（2026-11-26）：讲解型工地工具。50 个可点击单词（机械 17 / 工地 11 / 人物 5 /
// 工具材料 13 / 地面 4）+ 5 个分区镜头 + 单词卡 + TTS 发音，模型取自 polyfork Construction Site kit。
export const CONSTRUCTION_SITE_ENGLISH_TOOL_ID: string = 'construction_site_english'
// 本地动画片播放（2026-11-10）：只给 kids_games。全屏横屏播放，
// 单次连续 20 分钟 / 每天 60 分钟硬闸，不授星。
export const PLAY_CARTOON_TOOL_ID: string = 'play_cartoon'
// 认数字 Numberblocks（2026-11-14）：讲解型数字认识工具。20 个 CSS 3D 方块小人，
// 5×4 缩略长廊自选 + 放大舞台 + 原生 TTS 中英文朗读，不判对错、不授星。
export const NUMBER_BLOCKS_TOOL_ID: string = 'number_blocks'
// 连锁反应工厂（2026-11-25）：因果推理小游戏, kids_games 专属。
// 工厂预置大半机关链, 孩子只补 2-4 个缺口; 按下开始看球按他想的路线跑完。
// 离散格子确定性递推（非物理引擎）—— 5-8 岁建立因果模型需要「同一摆法永远同一结果」。
export const CHAIN_FACTORY_TOOL_ID: string = 'chain_factory'
// 开心打地鼠（2026-12-15）：专注力 / 反应力小游戏, kids_games 专属。
// 3×3 洞 40-50 秒限时, 打中得分 + 连击奖励 + 彩虹地鼠触发欢乐时间; 小刺猬不能点。
// 参考 ~/mygame/dishu/打地鼠.html 的机制, UI 为 5-8 岁重新设计。
export const WHACK_A_MOLE_TOOL_ID: string = 'whack_a_mole'
// 泡泡龙（2026-12-17）：泡泡射击小游戏，kids_games 专属。
// 拖一拖瞄准 + 虚线落点 + 小提示；三连消除，悬空掉落；难度 1-4 对应 5-9 岁。
export const BUBBLE_SHOOTER_TOOL_ID: string = 'bubble_shooter'
// 机器人编程启蒙（2026-12-24）：图形化编程迷宫小游戏（顺序 + 循环思维），
// 默认助手 + kids_games 可调用；4 档难度 × 8 关内置关卡。
export const ROBOT_CODER_TOOL_ID: string = 'robot_coder'
// 英语小剧场（2026-12-21）：2D 绘本情景 NPC 对话任务，6-8 岁预置剧本库。
// 每课 4 轮「点选句子 / 词块排句」对话，完成授 1-3 星（镜像 listening_quiz 的挂起等待模式）。
export const ENGLISH_ROLEPLAY_TOOL_ID: string = 'english_roleplay'


export function normalizeToolFunctionName(raw: string): string {
  const value = raw as string | null | undefined
  if (value === undefined || value === null) {
    return ''
  }
  return value.trim().toLowerCase().replace(/[\s\-]+/g, '_')
}

export function isSearchToolId(toolId: string): boolean {
  const normalized = normalizeToolFunctionName(toolId)
  return normalized === LEGACY_WEB_SEARCH_TOOL_ID ||
    normalized === SEARCH_WEB_TOOL_ID ||
    normalized === SCRAPE_WEB_TOOL_ID
}

export function isScrapeWebFunctionName(functionName: string): boolean {
  return normalizeToolFunctionName(functionName) === SCRAPE_WEB_TOOL_ID
}

export function isSearchWebFunctionName(functionName: string): boolean {
  const normalized = normalizeToolFunctionName(functionName)
  return normalized === LEGACY_WEB_SEARCH_TOOL_ID ||
    normalized === SEARCH_WEB_TOOL_ID ||
    normalized === 'exa_search' ||
    normalized === 'websearch' ||
    normalized === 'internet_search' ||
    normalized === 'web_search_exa'
}

export function isSearchToolFunctionName(functionName: string): boolean {
  return isSearchWebFunctionName(functionName) || isScrapeWebFunctionName(functionName)
}

export function isAskUserFunctionName(functionName: string): boolean {
  const normalized = normalizeToolFunctionName(functionName)
  return normalized === ASK_USER_TOOL_ID ||
    normalized === 'user_input' ||
    normalized === 'ask'
}

export function isImageGenerationFunctionName(functionName: string): boolean {
  const normalized = normalizeToolFunctionName(functionName)
  return normalized === IMAGE_GENERATION_TOOL_ID ||
    normalized === 'generate_image' ||
    normalized === 'text_to_image'
}

export function isMusicGenerationFunctionName(functionName: string): boolean {
  const normalized = normalizeToolFunctionName(functionName)
  return normalized === MUSIC_GENERATION_TOOL_ID ||
    normalized === 'generate_music' ||
    normalized === 'text_to_music' ||
    normalized === 'compose_music'
}

export function isChildProfileFunctionName(functionName: string): boolean {
  const normalized = normalizeToolFunctionName(functionName)
  return normalized === CHILD_PROFILE_TOOL_ID
}

export function isMathVerifyFunctionName(functionName: string): boolean {
  return normalizeToolFunctionName(functionName) === MATH_VERIFY_TOOL_ID
}

export function isMathQuizFunctionName(functionName: string): boolean {
  return normalizeToolFunctionName(functionName) === MATH_QUIZ_TOOL_ID
}

export function isMathTeachFunctionName(functionName: string): boolean {
  return normalizeToolFunctionName(functionName) === MATH_TEACH_TOOL_ID
}

export function isEnglishQuizFunctionName(functionName: string): boolean {
  return normalizeToolFunctionName(functionName) === ENGLISH_QUIZ_TOOL_ID
}

export function isPictureVocabFunctionName(functionName: string): boolean {
  const normalized = normalizeToolFunctionName(functionName)
  return normalized === PICTURE_VOCAB_TOOL_ID ||
    normalized === 'picture_vocabulary' ||
    normalized === 'image_vocab' ||
    normalized === 'look_and_choose'
}

export function isListeningQuizFunctionName(functionName: string): boolean {
  const normalized = normalizeToolFunctionName(functionName)
  return normalized === LISTENING_QUIZ_TOOL_ID ||
    normalized === 'listen_and_choose'
}

export function isPinyinQuizFunctionName(functionName: string): boolean {
  const normalized = normalizeToolFunctionName(functionName)
  return normalized === PINYIN_QUIZ_TOOL_ID ||
    normalized === 'pinyin_game'
}

export function isMatchingPairsFunctionName(functionName: string): boolean {
  const normalized = normalizeToolFunctionName(functionName)
  return normalized === MATCHING_PAIRS_TOOL_ID ||
    normalized === 'match_pairs'
}

export function isMemoryMatchFunctionName(functionName: string): boolean {
  const normalized = normalizeToolFunctionName(functionName)
  return normalized === MEMORY_MATCH_TOOL_ID ||
    normalized === 'memory_game' ||
    normalized === 'memory_flip'
}

export function isSnakeGameFunctionName(functionName: string): boolean {
  const normalized = normalizeToolFunctionName(functionName)
  return normalized === SNAKE_GAME_TOOL_ID ||
    normalized === 'snake' ||
    normalized === 'greedy_snake'
}

export function isMusicEarFunctionName(functionName: string): boolean {
  const normalized = normalizeToolFunctionName(functionName)
  return normalized === MUSIC_EAR_TOOL_ID ||
    normalized === 'ear_training'
}

export function isEnglishRoleplayFunctionName(functionName: string): boolean {
  const normalized = normalizeToolFunctionName(functionName)
  return normalized === ENGLISH_ROLEPLAY_TOOL_ID ||
    normalized === 'roleplay_english' ||
    normalized === 'roleplay_scene'
}

export function isHanziCardFunctionName(functionName: string): boolean {
  return normalizeToolFunctionName(functionName) === HANZI_CARD_TOOL_ID
}

export function isPinyinCardFunctionName(functionName: string): boolean {
  return normalizeToolFunctionName(functionName) === PINYIN_CARD_TOOL_ID
}

export function isPictureTalkFunctionName(functionName: string): boolean {
  const normalized = normalizeToolFunctionName(functionName)
  return normalized === PICTURE_TALK_TOOL_ID ||
    normalized === 'look_and_say' ||
    normalized === 'picture_description'
}

export function isChineseQuizFunctionName(functionName: string): boolean {
  const normalized = normalizeToolFunctionName(functionName)
  return normalized === CHINESE_QUIZ_TOOL_ID ||
    normalized === 'chinese_practice'
}

export function isMapCardFunctionName(functionName: string): boolean {
  return normalizeToolFunctionName(functionName) === MAP_CARD_TOOL_ID
}

export function isMapQuizFunctionName(functionName: string): boolean {
  return normalizeToolFunctionName(functionName) === MAP_QUIZ_TOOL_ID
}

export function isMapPuzzleFunctionName(functionName: string): boolean {
  return normalizeToolFunctionName(functionName) === MAP_PUZZLE_TOOL_ID
}

export function isRoomEnglishFunctionName(functionName: string): boolean {
  return normalizeToolFunctionName(functionName) === ROOM_ENGLISH_TOOL_ID
}

export function isCityEnglishFunctionName(functionName: string): boolean {
  return normalizeToolFunctionName(functionName) === CITY_ENGLISH_TOOL_ID
}

export function isFarmEnglishFunctionName(functionName: string): boolean {
  return normalizeToolFunctionName(functionName) === FARM_ENGLISH_TOOL_ID
}

export function isAirportEnglishFunctionName(functionName: string): boolean {
  return normalizeToolFunctionName(functionName) === AIRPORT_ENGLISH_TOOL_ID
}

export function isChristmasEnglishFunctionName(functionName: string): boolean {
  return normalizeToolFunctionName(functionName) === CHRISTMAS_ENGLISH_TOOL_ID
}

export function isCozyFarmEnglishFunctionName(functionName: string): boolean {
  return normalizeToolFunctionName(functionName) === COZY_FARM_ENGLISH_TOOL_ID
}

export function isConstructionSiteEnglishFunctionName(functionName: string): boolean {
  return normalizeToolFunctionName(functionName) === CONSTRUCTION_SITE_ENGLISH_TOOL_ID
}

export function isPlayCartoonFunctionName(functionName: string): boolean {
  return normalizeToolFunctionName(functionName) === PLAY_CARTOON_TOOL_ID
}

export function isNumberBlocksFunctionName(functionName: string): boolean {
  return normalizeToolFunctionName(functionName) === NUMBER_BLOCKS_TOOL_ID
}

export function isChainFactoryFunctionName(functionName: string): boolean {
  return normalizeToolFunctionName(functionName) === CHAIN_FACTORY_TOOL_ID
}

export function isWhackAMoleFunctionName(functionName: string): boolean {
  const normalized = normalizeToolFunctionName(functionName)
  return normalized === WHACK_A_MOLE_TOOL_ID ||
    normalized === 'whack_a_mole_game' ||
    normalized === 'whackamole' ||
    normalized === 'mole_game'
}

export function isBubbleShooterFunctionName(functionName: string): boolean {
  return normalizeToolFunctionName(functionName) === BUBBLE_SHOOTER_TOOL_ID
}

export function isRobotCoderFunctionName(functionName: string): boolean {
  return normalizeToolFunctionName(functionName) === ROBOT_CODER_TOOL_ID
}

export function isHuarongdaoFunctionName(functionName: string): boolean {
  return normalizeToolFunctionName(functionName) === HUARONGDAO_TOOL_ID
}

// number_puzzle (数字华容道) 的函数名识别; 含历史别名。
// isHuarongdaoFunctionName 保留给历史会话的 legacy 消息渲染/分发。
export function isNumberPuzzleFunctionName(functionName: string): boolean {
  const normalized = normalizeToolFunctionName(functionName)
  return normalized === NUMBER_PUZZLE_TOOL_ID ||
    normalized === 'number_sliding_puzzle'
}

export function isMazeFunctionName(functionName: string): boolean {
  return normalizeToolFunctionName(functionName) === MAZE_TOOL_ID
}

export function isSudokuFunctionName(functionName: string): boolean {
  return normalizeToolFunctionName(functionName) === SUDOKU_TOOL_ID
}

export function isHandwritingPracticeFunctionName(functionName: string): boolean {
  const normalized = normalizeToolFunctionName(functionName)
  return normalized === HANDWRITING_PRACTICE_TOOL_ID ||
    normalized === 'handwriting' ||
    normalized === 'write_practice' ||
    normalized === 'learn_to_write'
}

export function isCategorizationFunctionName(functionName: string): boolean {
  const normalized = normalizeToolFunctionName(functionName)
  return normalized === CATEGORIZATION_TOOL_ID ||
    normalized === 'classify' ||
    normalized === 'categorize'
}

export function isVerticalMathFunctionName(functionName: string): boolean {
  const normalized = normalizeToolFunctionName(functionName)
  return normalized === VERTICAL_MATH_TOOL_ID
}

export function isVerticalMathToolId(toolId: string): boolean {
  const normalized = normalizeToolFunctionName(toolId)
  return normalized === VERTICAL_MATH_TOOL_ID
}

export function isGrantStarFunctionName(functionName: string): boolean {
  return normalizeToolFunctionName(functionName) === GRANT_STAR_TOOL_ID
}

// 互动出题/游戏类工具（渲染卡片并等待孩子作答）。
// ChatViewModel.executeToolCallLoop 用它对单回合出题数设上限, 防止模型不间断连出题。
// 注意: 只包含会挂起等待孩子交互的出题工具; grant_star / child_profile / math_verify
// 等即时返回的后端工具不算, 搜索/生图/音乐也不属于"出题"。
export function isInteractiveQuizFunctionName(functionName: string): boolean {
  return isMathQuizFunctionName(functionName) ||
    isEnglishQuizFunctionName(functionName) ||
    isPictureVocabFunctionName(functionName) ||
    isListeningQuizFunctionName(functionName) ||
    isPinyinQuizFunctionName(functionName) ||
    isMatchingPairsFunctionName(functionName) ||
    isMemoryMatchFunctionName(functionName) ||
    isSnakeGameFunctionName(functionName) ||
    isMusicEarFunctionName(functionName) ||
    isHuarongdaoFunctionName(functionName) ||
    isNumberPuzzleFunctionName(functionName) ||
    isHandwritingPracticeFunctionName(functionName) ||
    isCategorizationFunctionName(functionName) ||
    isVerticalMathFunctionName(functionName) ||
    isMazeFunctionName(functionName) ||
    isSudokuFunctionName(functionName) ||
    isHanziCardFunctionName(functionName) ||
    isPinyinCardFunctionName(functionName) ||
    isPictureTalkFunctionName(functionName) ||
    isChineseQuizFunctionName(functionName) ||
    isMapCardFunctionName(functionName) ||
    isMapQuizFunctionName(functionName) ||
    isMapPuzzleFunctionName(functionName) ||
    isRoomEnglishFunctionName(functionName) ||
    isCityEnglishFunctionName(functionName) ||
    isFarmEnglishFunctionName(functionName) ||
    isAirportEnglishFunctionName(functionName) ||
    isChristmasEnglishFunctionName(functionName) ||
    isCozyFarmEnglishFunctionName(functionName) ||
    isConstructionSiteEnglishFunctionName(functionName) ||
    isNumberBlocksFunctionName(functionName) ||
    isWhackAMoleFunctionName(functionName) ||
    isEnglishRoleplayFunctionName(functionName)
}


export function getSearchToolIds(): string[] {
  return [LEGACY_WEB_SEARCH_TOOL_ID, SEARCH_WEB_TOOL_ID, SCRAPE_WEB_TOOL_ID]
}
