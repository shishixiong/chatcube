(function (global) {
  'use strict';

  // 33 个可点击单词。category: places / people / animals / gifts / snow_play / trees / decorations
  // zone: overview / plaza_zone / tree_lot_zone / snow_play_zone / lights_zone
  // group: 可选，指向 groups 里的近义词组
  var objects = [
    { id: 'gingerbread_house', word: 'gingerbread house', phonetic: '/ˈdʒɪndʒərbred haʊs/', zh: '姜饼屋', kidDefinition: '用饼干和糖做的小房子', example: 'The gingerbread house smells sweet.', category: 'places', zone: 'plaza_zone' },
    { id: 'candy_cane_arch', word: 'candy cane arch', phonetic: '/ˈkændi keɪn ɑːrtʃ/', zh: '拐杖糖拱门', kidDefinition: '红白条纹糖做的门', example: 'We walk under the arch.', category: 'places', zone: 'plaza_zone', group: 'candy_cane' },
    { id: 'hot_cocoa_stand', word: 'hot cocoa stand', phonetic: '/hɑːt ˈkoʊkoʊ stænd/', zh: '热可可摊', kidDefinition: '卖热巧克力的小摊', example: 'Hot cocoa warms my hands.', category: 'places', zone: 'plaza_zone' },
    { id: 'north_pole_sign', word: 'North Pole sign', phonetic: '/nɔːrθ poʊl saɪn/', zh: '北极路牌', kidDefinition: '指着北极方向的牌子', example: 'The sign says North Pole.', category: 'places', zone: 'plaza_zone' },
    { id: 'treat_table', word: 'treat table', phonetic: '/triːt ˈteɪbl/', zh: '点心桌', kidDefinition: '摆满节日点心的小桌子', example: 'Cookies are on the treat table.', category: 'places', zone: 'plaza_zone' },
    { id: 'wrapping_table', word: 'wrapping table', phonetic: '/ˈræpɪŋ ˈteɪbl/', zh: '包装台', kidDefinition: '包礼物用的工作台', example: 'Elves wrap gifts at the table.', category: 'places', zone: 'plaza_zone' },
    { id: 'snow_fort', word: 'snow fort', phonetic: '/snoʊ fɔːrt/', zh: '雪堡', kidDefinition: '用雪堆成的堡垒', example: 'We build a snow fort.', category: 'places', zone: 'snow_play_zone' },

    { id: 'santa', word: 'Santa', phonetic: '/ˈsæntə/', zh: '圣诞老人', kidDefinition: '夜里送礼物的人', example: 'Santa carries a big sack.', category: 'people', zone: 'plaza_zone' },
    { id: 'mrs_claus', word: 'Mrs Claus', phonetic: '/ˈmɪsɪz klɔːz/', zh: '圣诞婆婆', kidDefinition: '圣诞老人的妻子', example: 'Mrs Claus bakes cookies.', category: 'people', zone: 'plaza_zone' },
    { id: 'elf_toymaker', word: 'elf toymaker', phonetic: '/elf ˈtɔɪmeɪkər/', zh: '精灵玩具匠', kidDefinition: '做玩具的小精灵', example: 'The elf makes a toy.', category: 'people', zone: 'plaza_zone', group: 'elves' },
    { id: 'elf_with_presents', word: 'elf', phonetic: '/elf/', zh: '抱礼物的精灵', kidDefinition: '抱着礼物的精灵', example: 'The elf carries presents.', category: 'people', zone: 'plaza_zone', group: 'elves' },
    { id: 'caroler', word: 'caroler', phonetic: '/ˈkærələr/', zh: '唱颂歌的人', kidDefinition: '唱圣诞歌的人', example: 'The caroler sings a song.', category: 'people', zone: 'plaza_zone' },
    { id: 'kid', word: 'kid', phonetic: '/kɪd/', zh: '穿羽绒服的孩子', kidDefinition: '穿厚外套的小孩', example: 'The kid wears a puffy coat.', category: 'people', zone: 'snow_play_zone' },
    { id: 'parent', word: 'parent', phonetic: '/ˈperənt/', zh: '抱圣诞树的家长', kidDefinition: '抱着圣诞树的大人', example: 'My parent carries the tree.', category: 'people', zone: 'tree_lot_zone' },

    { id: 'reindeer', word: 'reindeer', phonetic: '/ˈreɪndɪr/', zh: '驯鹿', kidDefinition: '拉雪橇的鹿', example: 'The reindeer pulls the sleigh.', category: 'animals', zone: 'plaza_zone', group: 'reindeer' },
    { id: 'light_reindeer', word: 'light-up reindeer', phonetic: '/laɪt ʌp ˈreɪndɪr/', zh: '发光驯鹿灯', kidDefinition: '会发光的驯鹿灯', example: 'The light-up reindeer glows.', category: 'animals', zone: 'lights_zone', group: 'reindeer' },

    { id: 'present', word: 'present', phonetic: '/ˈpreznt/', zh: '大礼物盒', kidDefinition: '包着彩纸的礼物', example: 'I open the big present.', category: 'gifts', zone: 'plaza_zone', group: 'gifts' },
    { id: 'present_pile', word: 'present pile', phonetic: '/ˈpreznt paɪl/', zh: '礼物堆', kidDefinition: '堆在一起的好多礼物', example: 'Presents sit in a pile.', category: 'gifts', zone: 'plaza_zone', group: 'gifts' },
    { id: 'sack_of_toys', word: 'sack of toys', phonetic: '/sæk əv tɔɪz/', zh: '玩具袋', kidDefinition: '装满玩具的大袋子', example: 'The sack is full of toys.', category: 'gifts', zone: 'plaza_zone', group: 'gifts' },
    { id: 'sleigh', word: 'sleigh', phonetic: '/sleɪ/', zh: '圣诞雪橇', kidDefinition: '圣诞老人坐的雪橇', example: 'Santa rides in his sleigh.', category: 'gifts', zone: 'plaza_zone', group: 'sleds' },
    { id: 'toboggan', word: 'toboggan', phonetic: '/təˈbɑːɡən/', zh: '双人雪橇', kidDefinition: '两个人一起滑的雪橇', example: 'We slide on the toboggan.', category: 'gifts', zone: 'snow_play_zone', group: 'sleds' },

    { id: 'sled', word: 'sled', phonetic: '/sled/', zh: '木雪橇', kidDefinition: '从雪坡滑下的小车', example: 'I ride my sled downhill.', category: 'snow_play', zone: 'snow_play_zone', group: 'sleds' },
    { id: 'snowman', word: 'snowman', phonetic: '/ˈsnoʊmæn/', zh: '雪人', kidDefinition: '用雪堆的圆人', example: 'The snowman has a hat.', category: 'snow_play', zone: 'snow_play_zone' },
    { id: 'snow_shovel', word: 'snow shovel', phonetic: '/snoʊ ˈʃʌvl/', zh: '雪铲', kidDefinition: '铲雪用的大铲子', example: 'I dig with the snow shovel.', category: 'snow_play', zone: 'snow_play_zone' },

    { id: 'christmas_tree', word: 'Christmas tree', phonetic: '/ˈkrɪsməs triː/', zh: '圣诞树', kidDefinition: '挂满灯和礼物的小树', example: 'We decorate the Christmas tree.', category: 'trees', zone: 'tree_lot_zone', group: 'trees' },
    { id: 'potted_tree', word: 'potted tree', phonetic: '/ˈpɑːtɪd triː/', zh: '桶装圣诞树', kidDefinition: '放在桶里的小树', example: 'The potted tree sits here.', category: 'trees', zone: 'tree_lot_zone', group: 'trees' },
    { id: 'tree_rack', word: 'tree rack', phonetic: '/triː ræk/', zh: '树架', kidDefinition: '放圣诞树的木架子', example: 'Trees stand in the rack.', category: 'trees', zone: 'tree_lot_zone', group: 'trees' },
    { id: 'tree_bundle', word: 'tree bundle', phonetic: '/triː ˈbʌndl/', zh: '捆好的圣诞树', kidDefinition: '用网包好的树', example: 'This tree is tied up.', category: 'trees', zone: 'tree_lot_zone', group: 'trees' },

    { id: 'lamp_post', word: 'lamp post', phonetic: '/læmp poʊst/', zh: '花环路灯', kidDefinition: '挂花环的路灯', example: 'The lamp post glows warm.', category: 'decorations', zone: 'lights_zone' },
    { id: 'string_lights', word: 'string lights', phonetic: '/strɪŋ laɪts/', zh: '灯串', kidDefinition: '一串连起来的小灯', example: 'String lights shine at night.', category: 'decorations', zone: 'lights_zone' },
    { id: 'mailbox', word: 'letters to Santa mailbox', phonetic: '/ˈletərz tə ˈsæntə ˈmeɪlbɑːks/', zh: '给圣诞老人的信箱', kidDefinition: '给圣诞老人寄信', example: 'I send a letter to Santa.', category: 'decorations', zone: 'lights_zone' },
    { id: 'ornament_ball', word: 'ornament ball', phonetic: '/ˈɔːrnəmənt bɔːl/', zh: '巨型装饰球', kidDefinition: '大大的节日装饰球', example: 'A big ornament ball shines.', category: 'decorations', zone: 'lights_zone' },
    { id: 'candy_cane_markers', word: 'candy cane markers', phonetic: '/ˈkændi keɪn ˈmɑːrkərz/', zh: '拐杖糖路标', kidDefinition: '指路用的拐杖糖', example: 'Candy canes mark the path.', category: 'decorations', zone: 'plaza_zone', group: 'candy_cane' }
  ];

  var groups = {
    sleds: { label: '雪橇家族', ids: ['sled', 'toboggan', 'sleigh'] },
    reindeer: { label: '驯鹿和它的灯', ids: ['reindeer', 'light_reindeer'] },
    elves: { label: '小精灵', ids: ['elf_toymaker', 'elf_with_presents'] },
    trees: { label: '圣诞树家族', ids: ['christmas_tree', 'potted_tree', 'tree_bundle', 'tree_rack'] },
    candy_cane: { label: '拐杖糖', ids: ['candy_cane_arch', 'candy_cane_markers'] },
    gifts: { label: '礼物', ids: ['present', 'present_pile', 'sack_of_toys'] }
  };

  var byId = {};
  for (var i = 0; i < objects.length; i++) {
    byId[objects[i].id] = objects[i];
  }

  global.ChristmasData = { objects: objects, byId: byId, groups: groups };
})(typeof window !== 'undefined' ? window : globalThis);
