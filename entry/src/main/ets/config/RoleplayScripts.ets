import {
  RoleplayInput,
  RoleplayOption,
  RoleplayRound,
  RoleplayScenario,
  RoleplaySpeech
} from '../models/RoleplayModels'

/**
 * 英语小剧场 · 预置剧本库（M0）
 *
 * 设计约束（6-8 岁）：
 * - 每课 4 轮、3-5 分钟；每轮孩子必须输出一次（选句子或排词块）。
 * - NPC 每句 ≤ 10 词，目标词在整课重复出现；每轮只教 1 个新表达。
 * - 答错不扣分：NPC 用 recast（重述）把正确说法说回来，允许无限重试。
 * - 三级提示：看图 → 关键词 → 完整示范（读给孩子听）。
 * - 图片资源复用 rawfile/kids/vocab/*.svg；场景与 NPC 立绘在 rawfile/roleplay/。
 *
 * ⚠️ 新增剧本时必须同步：
 *   1. 本文件的 rounds/options/answerTokens 保持自洽（测试会校验）；
 *   2. src/utils/RoleplayValidation.ets 的 scenario id 白名单来自本文件；
 *   3. BuiltinTools.ets 的 english_roleplay 描述里列出可用场景。
 */

function speech(en: string, zh: string): RoleplaySpeech {
  return { en: en, zh: zh }
}

function option(id: string, text: string, zh: string, icon: string): RoleplayOption {
  return { id: id, text: text, zh: zh, icon: icon }
}

function choiceInput(prompt: string, options: RoleplayOption[], answerId: string): RoleplayInput {
  return {
    kind: 'choice',
    prompt: prompt,
    options: options,
    answerId: answerId,
    chips: [],
    answerTokens: []
  }
}

function orderInput(prompt: string, chips: string[], answerTokens: string[]): RoleplayInput {
  return {
    kind: 'order',
    prompt: prompt,
    options: [],
    answerId: '',
    chips: chips,
    answerTokens: answerTokens
  }
}

function roundOf(
  id: string,
  npc: RoleplaySpeech,
  input: RoleplayInput,
  success: RoleplaySpeech,
  retry: RoleplaySpeech,
  hints: string[]
): RoleplayRound {
  return {
    id: id,
    npc: npc,
    input: input,
    success: success,
    retry: retry,
    hints: hints
  }
}

/** 剧本 1：面包店买早餐（bread / egg / milk / please / thank you） */
const BAKERY_BREAKFAST: RoleplayScenario = {
  id: 'bakery_breakfast',
  title: '面包店买早餐',
  titleEn: 'At the Bakery',
  mission: '帮奶奶买早餐：一个面包、两个鸡蛋和一杯牛奶。',
  missionEn: 'Buy breakfast for Grandma.',
  npcName: 'Mr. Baker',
  npcRole: '面包店老板',
  npcIcon: 'roleplay/npc_baker.svg',
  scene: 'roleplay/bakery.svg',
  targetWords: ['bread', 'egg', 'milk', 'please', 'thank you'],
  rounds: [
    roundOf(
      'b1',
      speech('Good morning! What do you want?', '早上好！你想要什么？'),
      choiceInput('读一读，选出你想说的句子。', [
        option('a', 'I want bread, please.', '我想要面包。', 'kids/vocab/bread.svg'),
        option('b', 'I want eggs, please.', '我想要鸡蛋。', 'kids/vocab/egg.svg'),
        option('c', 'I want milk, please.', '我想要牛奶。', 'kids/vocab/milk.svg')
      ], 'a'),
      speech('Here you are. Bread is yummy!', '给你。面包真好吃！'),
      speech('You want bread, right? Try: I want bread, please.', '你想要面包，对吧？试试：I want bread, please.'),
      ['看看图片，哪个是面包？', '选有 bread 的那句话。', '听我读：I want bread, please.']
    ),
    roundOf(
      'b2',
      speech('How many eggs?', '要几个鸡蛋？'),
      orderInput('把词块排成一句话。', ['eggs.', 'I', 'two', 'want'], ['I', 'want', 'two', 'eggs.']),
      speech('Two eggs. Good counting!', '两个鸡蛋。数得真好！'),
      speech('Almost! We say: I want two eggs.', '差一点！这样说：I want two eggs.'),
      ['先说 I want，再说数量。', '数量是 two，最后是 eggs。', '听我读：I want two eggs.']
    ),
    roundOf(
      'b3',
      speech('Anything to drink?', '要喝点什么吗？'),
      choiceInput('你想喝什么？选一选。', [
        option('a', 'Milk, please.', '请给我牛奶。', 'kids/vocab/milk.svg'),
        option('b', 'Apple, please.', '请给我苹果。', 'kids/vocab/apple.svg'),
        option('c', 'Thank you.', '谢谢你。', 'kids/vocab/star.svg')
      ], 'a'),
      speech('Milk! Good choice.', '牛奶！好选择。'),
      speech('You want milk? Say: Milk, please.', '你想要牛奶？说：Milk, please.'),
      ['看看图片，牛奶在哪里？', '选有 milk 的那句话。', '听我读：Milk, please.']
    ),
    roundOf(
      'b4',
      speech("That's five dollars. Thank you!", '五美元，谢谢你！'),
      orderInput('把钱给老板，该怎么说？', ['are.', 'Here', 'you'], ['Here', 'you', 'are.']),
      speech('Thank you! Have a nice day!', '谢谢你！祝你今天开心！'),
      speech('When you give money, say: Here you are.', '给别人钱时，说：Here you are.'),
      ['第一个词是 Here。', '第二个词是 you。', '听我读：Here you are.']
    )
  ],
  outro: speech('Great job! You bought breakfast for Grandma.', '太棒了！你帮奶奶买好了早餐。')
}

/** 剧本 2：快乐餐厅点餐（hamburger / orange juice / please / thank you） */
const RESTAURANT_ORDER: RoleplayScenario = {
  id: 'restaurant_order',
  title: '快乐餐厅点餐',
  titleEn: 'At the Restaurant',
  mission: '帮爸爸点午餐：一个汉堡和一杯橙汁。',
  missionEn: 'Order lunch for Dad: a hamburger and orange juice.',
  npcName: 'Miss Lily',
  npcRole: '餐厅服务员',
  npcIcon: 'roleplay/npc_waiter.svg',
  scene: 'roleplay/restaurant.svg',
  targetWords: ['hamburger', 'orange juice', 'please', 'thank you', 'Here you are'],
  rounds: [
    roundOf(
      'r1',
      speech('Welcome! What do you want?', '欢迎光临！你想要什么？'),
      choiceInput('读一读，选出你想点的餐。', [
        option('a', 'I want a hamburger, please.', '我想要一个汉堡。', 'kids/vocab/hamburger.svg'),
        option('b', 'I want a pizza, please.', '我想要一个披萨。', 'kids/vocab/pizza.svg'),
        option('c', 'I want noodles, please.', '我想要面条。', 'kids/vocab/noodle.svg')
      ], 'a'),
      speech('One hamburger! Good choice.', '一个汉堡！好选择。'),
      speech('You want a hamburger. Say: I want a hamburger, please.', '你想要汉堡。说：I want a hamburger, please.'),
      ['看看图片，哪个是汉堡？', '选有 hamburger 的那句话。', '听我读：I want a hamburger, please.']
    ),
    roundOf(
      'r2',
      speech('Anything to drink?', '要喝点什么吗？'),
      orderInput('把词块排成一句话。', ['juice,', 'orange', 'I', 'please.', 'want'], ['I', 'want', 'orange', 'juice,', 'please.']),
      speech('Orange juice! Coming right up.', '橙汁！马上就来。'),
      speech('Almost! We say: I want orange juice, please.', '差一点！这样说：I want orange juice, please.'),
      ['先排 I want。', '再说 orange juice，最后是 please。', '听我读：I want orange juice, please.']
    ),
    roundOf(
      'r3',
      speech('Here is your hamburger. Enjoy!', '这是你的汉堡。请慢用！'),
      choiceInput('服务员给你东西，你要说什么？', [
        option('a', 'Thank you!', '谢谢你！', 'kids/vocab/star.svg'),
        option('b', 'Good morning!', '早上好！', 'kids/vocab/sun.svg'),
        option('c', 'Good night!', '晚安！', 'kids/vocab/moon.svg')
      ], 'a'),
      speech("You're welcome!", '不客气！'),
      speech('When someone gives you food, say: Thank you!', '别人给你食物时，说：Thank you!'),
      ['别人给你东西，要说谢谢。', '选有 thank 的那句话。', '听我读：Thank you!']
    ),
    roundOf(
      'r4',
      speech("That's ten dollars, please.", '一共十美元。'),
      orderInput('把钱递给服务员，该怎么说？', ['are.', 'Here', 'you'], ['Here', 'you', 'are.']),
      speech('Thank you! Enjoy your meal.', '谢谢！祝你们用餐愉快。'),
      speech('When you give money, say: Here you are.', '给别人钱时，说：Here you are.'),
      ['第一个词是 Here。', '第二个词是 you。', '听我读：Here you are.']
    )
  ],
  outro: speech('Well done! You ordered lunch for Dad.', '做得好！你帮爸爸点好了午餐。')
}

/** 剧本 3：去动物园（panda / tiger / monkey / banana / I want to see） */
const ZOO_VISIT: RoleplayScenario = {
  id: 'zoo_visit',
  title: '去动物园',
  titleEn: 'At the Zoo',
  mission: '带妹妹逛动物园：看熊猫、老虎和猴子。',
  missionEn: 'Visit the zoo with your sister.',
  npcName: 'Ranger Tom',
  npcRole: '动物园向导',
  npcIcon: 'roleplay/npc_ranger.svg',
  scene: 'roleplay/zoo.svg',
  targetWords: ['panda', 'tiger', 'monkey', 'banana', 'I want to see'],
  rounds: [
    roundOf(
      'z1',
      speech('Welcome to the zoo! What do you want to see?', '欢迎来到动物园！你想看什么？'),
      choiceInput('读一读，选出你想看的动物。', [
        option('a', 'I want to see the pandas.', '我想看熊猫。', 'kids/vocab/panda.svg'),
        option('b', 'I want to see the tigers.', '我想看老虎。', 'kids/vocab/tiger.svg'),
        option('c', 'I want to see the monkeys.', '我想看猴子。', 'kids/vocab/monkey.svg')
      ], 'a'),
      speech('The pandas are over there. Look!', '熊猫在那边。看！'),
      speech('You want to see the pandas. Say: I want to see the pandas.', '你想看熊猫。说：I want to see the pandas.'),
      ['看看图片，哪个是熊猫？', '选有 pandas 的那句话。', '听我读：I want to see the pandas.']
    ),
    roundOf(
      'z2',
      speech('Look at the big cat! What is it?', '看那只大猫！它是什么？'),
      choiceInput('大猫在哪儿？选一选。', [
        option('a', 'It is a tiger.', '它是一只老虎。', 'kids/vocab/tiger.svg'),
        option('b', 'It is a panda.', '它是一只熊猫。', 'kids/vocab/panda.svg'),
        option('c', 'It is a monkey.', '它是一只猴子。', 'kids/vocab/monkey.svg')
      ], 'a'),
      speech('Yes! It is a tiger. It can run fast!', '对！它是一只老虎。它跑得很快！'),
      speech('A big cat with stripes is a tiger. Say: It is a tiger.', '身上有条纹的大猫是老虎。说：It is a tiger.'),
      ['它有大大的条纹和尖尖的牙。', '选有 tiger 的那句话。', '听我读：It is a tiger.']
    ),
    roundOf(
      'z3',
      speech('The monkey is hungry. What do monkeys like?', '猴子饿了。猴子喜欢吃什么？'),
      choiceInput('小猴子喜欢吃什么？', [
        option('a', 'Bananas!', '香蕉！', 'kids/vocab/banana.svg'),
        option('b', 'Bread!', '面包！', 'kids/vocab/bread.svg'),
        option('c', 'Milk!', '牛奶！', 'kids/vocab/milk.svg')
      ], 'a'),
      speech('Bananas! Monkeys love bananas.', '香蕉！猴子最爱吃香蕉。'),
      speech('Monkeys love bananas. Say: Bananas!', '猴子爱吃香蕉。说：Bananas!'),
      ['猴子最爱的水果是黄色的、弯弯的。', '选有 banana 的那句话。', '听我读：Bananas!']
    ),
    roundOf(
      'z4',
      speech('What a fun day! What do you say?', '多开心的一天！你想说什么？'),
      orderInput('把词块排成一句话。', ['zoo.', 'I', 'the', 'love'], ['I', 'love', 'the', 'zoo.']),
      speech('I love the zoo, too. Bye-bye!', '我也爱动物园。再见！'),
      speech('Say: I love the zoo.', '说：I love the zoo.'),
      ['第一个词是 I。', '第二个词是 love，最后是 the zoo。', '听我读：I love the zoo.']
    )
  ],
  outro: speech('Great job! You had a fun day at the zoo.', '太棒了！你在动物园度过了开心的一天。')
}

export const ROLEPLAY_SCENARIOS: RoleplayScenario[] = [
  BAKERY_BREAKFAST,
  RESTAURANT_ORDER,
  ZOO_VISIT
]

export function getRoleplayScenarioIds(): string[] {
  const ids: string[] = []
  for (let i = 0; i < ROLEPLAY_SCENARIOS.length; i++) {
    ids.push(ROLEPLAY_SCENARIOS[i].id)
  }
  return ids
}

export function findRoleplayScenario(id: string): RoleplayScenario | null {
  const normalized: string = (id ?? '').trim().toLowerCase()
  for (let i = 0; i < ROLEPLAY_SCENARIOS.length; i++) {
    if (ROLEPLAY_SCENARIOS[i].id === normalized) {
      return ROLEPLAY_SCENARIOS[i]
    }
  }
  return null
}
