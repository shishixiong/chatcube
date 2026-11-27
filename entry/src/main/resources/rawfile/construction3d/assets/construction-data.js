(function (global) {
  'use strict';

  // 50 个可点击单词。category: machines / site / people / tools / ground
  // zone: overview / crane_zone / dig_zone / truck_zone / cabin_zone
  // 顺序必须与 utils/ConstructionSiteEnglishValidation.ets 的 CONSTRUCTION_SITE_WORD_IDS 一致
  // （tools/construction-assets/verify_data.mjs 构建期交叉校验）。
  var objects = [
    { id: 'excavator', word: 'excavator', phonetic: '/ˈekskəveɪtər/', zh: '挖掘机', kidDefinition: '有大铲斗、会挖土的大机器', example: 'The excavator digs the mud.', category: 'machines', zone: 'dig_zone' },
    { id: 'mini_excavator', word: 'mini excavator', phonetic: '/ˈmɪni ˈekskəveɪtər/', zh: '小型挖掘机', kidDefinition: '小小的挖掘机，能钻进窄窄的地方', example: 'The mini excavator is small.', category: 'machines', zone: 'dig_zone' },
    { id: 'bulldozer', word: 'bulldozer', phonetic: '/ˈbʊldoʊzər/', zh: '推土机', kidDefinition: '前面有一块大铁板，能把土推平', example: 'The bulldozer pushes the soil.', category: 'machines', zone: 'dig_zone' },
    { id: 'wheel_loader', word: 'wheel loader', phonetic: '/ˈwiːl ˈloʊdər/', zh: '轮式装载机', kidDefinition: '前面有大铲斗、用轮子走的装土车', example: 'The wheel loader lifts the soil.', category: 'machines', zone: 'truck_zone' },
    { id: 'backhoe_loader', word: 'backhoe loader', phonetic: '/ˈbækhoʊ ˈloʊdər/', zh: '挖掘装载机', kidDefinition: '前面是铲斗、后面是挖斗的「两头忙」', example: 'The backhoe loader digs and lifts.', category: 'machines', zone: 'truck_zone' },
    { id: 'dump_truck', word: 'dump truck', phonetic: '/ˈdʌmp trʌk/', zh: '自卸卡车', kidDefinition: '车斗能翘起来、把土倒掉的大卡车', example: 'The dump truck carries soil.', category: 'machines', zone: 'truck_zone' },
    { id: 'dumper', word: 'dumper', phonetic: '/ˈdʌmpər/', zh: '翻斗车', kidDefinition: '小小的翻斗车，前面的斗会翻下来', example: 'The dumper tips the soil.', category: 'machines', zone: 'dig_zone' },
    { id: 'mixer_truck', word: 'mixer truck', phonetic: '/ˈmɪksər trʌk/', zh: '搅拌车', kidDefinition: '背着大圆桶、一边走一边搅水泥的卡车', example: 'The mixer truck turns.', category: 'machines', zone: 'truck_zone' },
    { id: 'concrete_pump', word: 'concrete pump', phonetic: '/ˈkɑːŋkriːt pʌmp/', zh: '混凝土泵车', kidDefinition: '长着大长臂、能把水泥送到高处的车', example: 'The concrete pump has a long arm.', category: 'machines', zone: 'truck_zone' },
    { id: 'lorry', word: 'lorry', phonetic: '/ˈlɔːri/', zh: '平板货车', kidDefinition: '运货的大卡车', example: 'The lorry brings bricks.', category: 'machines', zone: 'truck_zone' },
    { id: 'telehandler', word: 'telehandler', phonetic: '/ˈtelihændlər/', zh: '伸缩臂叉装机', kidDefinition: '手臂能伸长、把托盘举高的车', example: 'The telehandler lifts the pallet.', category: 'machines', zone: 'truck_zone' },
    { id: 'road_roller', word: 'road roller', phonetic: '/ˈroʊd ˈroʊlər/', zh: '压路机', kidDefinition: '用大圆滚子把路压平的车', example: 'The road roller flattens the road.', category: 'machines', zone: 'truck_zone' },
    { id: 'trencher', word: 'trencher', phonetic: '/ˈtrentʃər/', zh: '开沟机', kidDefinition: '能在地上挖出长沟的机器', example: 'The trencher digs a trench.', category: 'machines', zone: 'dig_zone' },
    { id: 'crane', word: 'crane', phonetic: '/kreɪn/', zh: '吊车', kidDefinition: '长着长手臂、能把重东西吊起来的大车', example: 'The crane lifts the steel.', category: 'machines', zone: 'crane_zone' },
    { id: 'tower_crane', word: 'tower crane', phonetic: '/ˈtaʊər kreɪn/', zh: '塔吊', kidDefinition: '像高塔一样、长手臂能转来转去的大吊车', example: 'The tower crane swings around.', category: 'machines', zone: 'crane_zone' },
    { id: 'cherry_picker', word: 'cherry picker', phonetic: '/ˈtʃeri ˈpɪkər/', zh: '高空作业车', kidDefinition: '能把人举到高处的车', example: 'The cherry picker goes up.', category: 'machines', zone: 'crane_zone' },
    { id: 'scissor_lift', word: 'scissor lift', phonetic: '/ˈsɪzər lɪft/', zh: '剪叉式升降车', kidDefinition: '像剪刀一样张开、把人升上去的升降台', example: 'The scissor lift goes up and down.', category: 'machines', zone: 'crane_zone' },

    { id: 'site_cabin', word: 'site cabin', phonetic: '/saɪt ˈkæbɪn/', zh: '工地板房', kidDefinition: '工地上给工人办公、休息的小房子', example: 'The site cabin is an office.', category: 'site', zone: 'cabin_zone' },
    { id: 'scaffolding', word: 'scaffolding', phonetic: '/ˈskæfəldɪŋ/', zh: '脚手架', kidDefinition: '大楼外面搭起来的一层层架子', example: 'The scaffolding is tall.', category: 'site', zone: 'crane_zone' },
    { id: 'steel_frame', word: 'steel frame', phonetic: '/stiːl freɪm/', zh: '钢架', kidDefinition: '用钢梁钢柱搭起来的大楼骨架', example: 'The steel frame is strong.', category: 'site', zone: 'crane_zone' },
    { id: 'floor', word: 'floor', phonetic: '/flɔːr/', zh: '楼板', kidDefinition: '大楼一层一层的地板', example: 'The floor is made of steel.', category: 'site', zone: 'crane_zone' },
    { id: 'trench', word: 'trench', phonetic: '/trentʃ/', zh: '沟槽', kidDefinition: '在地上挖出来的长长深沟', example: 'The trench is deep.', category: 'site', zone: 'dig_zone' },
    { id: 'tunnel', word: 'tunnel', phonetic: '/ˈtʌnl/', zh: '带顶通道', kidDefinition: '有顶的人行通道，像小隧道', example: 'We walk through the tunnel.', category: 'site', zone: 'cabin_zone' },
    { id: 'portable_toilet', word: 'portable toilet', phonetic: '/ˈpɔːrtəbl ˈtɔɪlət/', zh: '移动厕所', kidDefinition: '可以搬来搬去的小厕所', example: 'The portable toilet is green.', category: 'site', zone: 'cabin_zone' },
    { id: 'hoarding', word: 'hoarding', phonetic: '/ˈhɔːrdɪŋ/', zh: '工地围挡', kidDefinition: '把工地围起来、不让人随便进的围墙', example: 'The hoarding is around the site.', category: 'site', zone: 'cabin_zone' },
    { id: 'fence', word: 'fence', phonetic: '/fens/', zh: '铁丝网围栏', kidDefinition: '用铁丝网做的栅栏', example: 'The fence keeps us out.', category: 'site', zone: 'cabin_zone' },
    { id: 'wheel_wash', word: 'wheel wash', phonetic: '/wiːl wɑːʃ/', zh: '洗轮池', kidDefinition: '卡车开出去前把轮子洗干净的地方', example: 'The truck uses the wheel wash.', category: 'site', zone: 'truck_zone' },
    { id: 'light_tower', word: 'light tower', phonetic: '/laɪt ˈtaʊər/', zh: '照明灯塔', kidDefinition: '晚上把工地照亮的高灯', example: 'The light tower shines at night.', category: 'site', zone: 'cabin_zone' },

    { id: 'banksman', word: 'banksman', phonetic: '/ˈbænksmən/', zh: '吊装信号员', kidDefinition: '用手势告诉吊车怎么吊的工人', example: 'The banksman waves his arms.', category: 'people', zone: 'crane_zone' },
    { id: 'groundworker', word: 'groundworker', phonetic: '/ˈɡraʊndwɜːrkər/', zh: '土建工人', kidDefinition: '平整土地、修路挖沟的工人', example: 'The groundworker works on the road.', category: 'people', zone: 'dig_zone' },
    { id: 'site_manager', word: 'site manager', phonetic: '/saɪt ˈmænɪdʒər/', zh: '工地负责人', kidDefinition: '管着整个工地的负责人', example: 'The site manager checks the plan.', category: 'people', zone: 'cabin_zone' },
    { id: 'steel_erector', word: 'steel erector', phonetic: '/ˈstiːl ɪˈrektər/', zh: '钢结构安装工', kidDefinition: '把钢梁一根一根装起来的工人', example: 'The steel erector fixes the beams.', category: 'people', zone: 'crane_zone' },
    { id: 'surveyor', word: 'surveyor', phonetic: '/sərˈveɪər/', zh: '测量员', kidDefinition: '量土地、量大楼尺寸的人', example: 'The surveyor measures the ground.', category: 'people', zone: 'cabin_zone' },

    { id: 'traffic_cone', word: 'traffic cone', phonetic: '/ˈtræfɪk koʊn/', zh: '锥形路标', kidDefinition: '橙色的尖尖小筒，提醒大家绕开', example: 'The traffic cone is orange.', category: 'tools', zone: 'truck_zone' },
    { id: 'traffic_light', word: 'traffic light', phonetic: '/ˈtræfɪk laɪt/', zh: '红绿灯', kidDefinition: '红色停、绿色走的灯', example: 'The traffic light turns red.', category: 'tools', zone: 'truck_zone' },
    { id: 'barrier', word: 'barrier', phonetic: '/ˈbæriər/', zh: '路障', kidDefinition: '拦住汽车、不让它开过来的拦板', example: 'The barrier blocks the road.', category: 'tools', zone: 'truck_zone' },
    { id: 'sign', word: 'sign', phonetic: '/saɪn/', zh: '告示牌', kidDefinition: '写着工地规则的牌子', example: 'The sign tells us to be safe.', category: 'tools', zone: 'cabin_zone' },
    { id: 'arrow_sign', word: 'arrow sign', phonetic: '/ˈæroʊ saɪn/', zh: '箭头指示牌', kidDefinition: '亮着箭头、告诉车往哪边走的牌子', example: 'The arrow sign points left.', category: 'tools', zone: 'truck_zone' },
    { id: 'toolbox', word: 'toolbox', phonetic: '/ˈtuːlbɑːks/', zh: '工具柜', kidDefinition: '装工具的大铁箱子', example: 'The drill is in the toolbox.', category: 'tools', zone: 'cabin_zone' },
    { id: 'generator', word: 'generator', phonetic: '/ˈdʒenəreɪtər/', zh: '发电机', kidDefinition: '给工地发电的机器', example: 'The generator makes electricity.', category: 'tools', zone: 'cabin_zone' },
    { id: 'cement_mixer', word: 'cement mixer', phonetic: '/sɪˈment ˈmɪksər/', zh: '水泥搅拌机', kidDefinition: '转着大圆桶搅水泥的机器', example: 'The cement mixer stirs.', category: 'tools', zone: 'cabin_zone' },
    { id: 'pallet', word: 'pallet', phonetic: '/ˈpælət/', zh: '托盘', kidDefinition: '垫在砖块下面、方便叉车搬运的木板', example: 'The bricks sit on a pallet.', category: 'tools', zone: 'cabin_zone' },
    { id: 'skip', word: 'skip', phonetic: '/skɪp/', zh: '垃圾斗', kidDefinition: '装建筑垃圾的大铁斗', example: 'The skip is full of rubbish.', category: 'tools', zone: 'cabin_zone' },
    { id: 'rebar', word: 'rebar', phonetic: '/ˈriːbɑːr/', zh: '钢筋', kidDefinition: '一捆一捆的钢筋，让水泥更结实', example: 'The rebar is in bundles.', category: 'tools', zone: 'crane_zone' },
    { id: 'steel_plate', word: 'steel plate', phonetic: '/stiːl pleɪt/', zh: '钢板', kidDefinition: '盖在沟上、让车能开过去的铁板', example: 'The steel plate covers the trench.', category: 'tools', zone: 'dig_zone' },
    { id: 'soil_pile', word: 'soil pile', phonetic: '/sɔɪl paɪl/', zh: '土堆', kidDefinition: '挖出来的土堆成的小山', example: 'The soil pile is big.', category: 'tools', zone: 'dig_zone' },

    { id: 'mud', word: 'mud', phonetic: '/mʌd/', zh: '泥地', kidDefinition: '湿湿软软的泥巴地', example: 'The truck drives through mud.', category: 'ground', zone: 'dig_zone' },
    { id: 'concrete', word: 'concrete', phonetic: '/ˈkɑːŋkriːt/', zh: '混凝土', kidDefinition: '新铺好的灰色水泥地面', example: 'The concrete is flat.', category: 'ground', zone: 'crane_zone' },
    { id: 'gravel', word: 'gravel', phonetic: '/ˈɡrævl/', zh: '碎石', kidDefinition: '小石子铺成的路', example: 'The road is made of gravel.', category: 'ground', zone: 'truck_zone' },
    { id: 'road', word: 'road', phonetic: '/roʊd/', zh: '马路', kidDefinition: '工地门口的马路', example: 'The lorry drives on the road.', category: 'ground', zone: 'truck_zone' }
  ];

  var byId = {};
  for (var i = 0; i < objects.length; i++) {
    byId[objects[i].id] = objects[i];
  }

  global.ConstructionData = { objects: objects, byId: byId };
})(typeof window !== 'undefined' ? window : globalThis);
