import 'game_settings.dart';

class G2Container {
  const G2Container({
    required this.id,
    required this.label,
    required this.photo,
  });

  final String id;
  final String label;
  final String photo;
}

class G2HuihuiTarget {
  const G2HuihuiTarget({required this.label, required this.useCharacter});

  final String label;
  final bool useCharacter;
}

class G2Item {
  const G2Item({
    required this.id,
    required this.label,
    required this.photo,
    this.color = '',
    this.category = '',
    this.voiceKey = '',
    this.colorKey,
  });

  final String id;
  final String label;
  final String color;
  final String category;
  final String photo;
  final String voiceKey;
  final String? colorKey;
}

class G2ModeConfig {
  const G2ModeConfig({
    required this.id,
    required this.label,
    required this.cardImage,
    this.voice = '',
    required this.template,
    required this.choices,
    required this.drag,
    this.demoVoice = '',
  });

  final String id;
  final String label;
  final String cardImage;
  final String voice;
  final String template;
  final int choices;
  final bool drag;
  final String demoVoice;

  static G2ModeConfig fromJson(
    Map<String, dynamic> json, {
    List<String>? issues,
    String prefix = '',
  }) {
    final r = ConfigReader(json, issues: issues, prefix: prefix);
    return G2ModeConfig(
      id: r.string('id', 'tap'),
      label: r.string('label', '模式'),
      cardImage: r.string('cardImage', ''),
      voice: r.string('voice', ''),
      template: r.string('template', 'tap'),
      choices: r.integer('choices', 2, min: 1),
      drag: r.boolean('drag', false),
      demoVoice: r.optionalString('demoVoice', ''),
    );
  }
}

const _defaultG2Items = <G2Item>[
  G2Item(
    id: 'apple_red',
    label: '苹果',
    color: '红色',
    category: 'eat',
    photo: 'g2/items/g2_item_apple_red_normal@2x.png',
    voiceKey: 'apple',
    colorKey: 'red',
  ),
  G2Item(
    id: 'apple_green',
    label: '苹果',
    color: '绿色',
    category: 'eat',
    photo: 'g2/items/g2_item_apple_green_normal@2x.png',
    voiceKey: 'apple',
    colorKey: 'green',
  ),
  G2Item(
    id: 'banana_yellow',
    label: '香蕉',
    color: '黄色',
    category: 'eat',
    photo: 'g2/items/g2_item_banana_yellow_normal@2x.png',
    voiceKey: 'banana',
    colorKey: 'yellow',
  ),
  G2Item(
    id: 'car_blue',
    label: '小汽车',
    color: '蓝色',
    category: 'toy',
    photo: 'g2/items/g2_item_car_blue_normal@2x.png',
    voiceKey: 'car',
    colorKey: 'blue',
  ),
  G2Item(
    id: 'ball_red',
    label: '皮球',
    color: '红色',
    category: 'toy',
    photo: 'g2/items/g2_item_ball_red_normal@2x.png',
    voiceKey: 'ball',
    colorKey: 'red',
  ),
  G2Item(
    id: 'block_colorful',
    label: '积木',
    color: '彩色',
    category: 'toy',
    photo: 'g2/items/g2_item_block_colorful_normal@2x.png',
    voiceKey: 'block',
    colorKey: 'colorful',
  ),
];

const _defaultG2AskVoices = <String, String>{
  'tap_apple': 'voice_g2_ask_tap_apple.wav',
  'tap_banana': 'voice_g2_ask_tap_banana.wav',
};

const _defaultG2AskTexts = <String, String>{
  'tap_apple': '点苹果',
  'tap_banana': '点香蕉',
};

class G2Config implements GameConfig {
  const G2Config({
    required this.gameId,
    required this.title,
    required this.trialsPerRound,
    required this.retryVoice,
    required this.bg,
    required this.containers,
    required this.huihuiTarget,
    required this.items,
    required this.askVoices,
    required this.askTexts,
    required this.modes,
  });

  @override
  final String gameId;
  @override
  final String title;
  final int trialsPerRound;
  final String retryVoice;
  final String bg;
  final List<G2Container> containers;
  final G2HuihuiTarget huihuiTarget;
  final List<G2Item> items;
  final Map<String, String> askVoices;
  final Map<String, String> askTexts;
  final List<G2ModeConfig> modes;

  @override
  List<GameModeCard> get modeCards => [
        for (final mode in modes)
          GameModeCard(
            id: mode.id,
            label: mode.label,
            image: mode.cardImage,
            voice: mode.voice,
          ),
      ];

  G2ModeConfig firstMode() => modes.first;

  G2ModeConfig modeById(String? id) {
    for (final mode in modes) {
      if (mode.id == id) return mode;
    }
    return modes.first;
  }

  G2Item? itemById(String? id) {
    if (id == null) return null;
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  static G2Config fallback() => G2Config(
        gameId: 'g2',
        title: '听指令小管家',
        trialsPerRound: 4,
        retryVoice: 'voice_g2_retry_01.wav',
        bg: 'g2/bg/g2_bg_room.jpg',
        containers: const [
          G2Container(
            id: 'basket',
            label: '篮子',
            photo: 'g2/containers/g2_container_basket@2x.png',
          ),
        ],
        huihuiTarget: const G2HuihuiTarget(label: '年糕', useCharacter: true),
        items: _defaultG2Items,
        askVoices: _defaultG2AskVoices,
        askTexts: _defaultG2AskTexts,
        modes: const [
          G2ModeConfig(
            id: 'tap',
            label: '点一点',
            cardImage: 'ui_mode_g2_tap@2x.png',
            voice: 'voice_mode_tap.wav',
            template: 'tap',
            choices: 2,
            drag: false,
            demoVoice: 'voice_g2_demo_tap.wav',
          ),
        ],
      );

  static G2Config fromJson(
    Map<String, dynamic> json, {
    List<String>? issues,
  }) {
    final out = issues ?? <String>[];
    final r = ConfigReader(json, issues: out);
    final containersRaw = r.list('containers', const []);
    final containers = <G2Container>[];
    for (var i = 0; i < containersRaw.length; i++) {
      final v = containersRaw[i];
      if (v is! Map<String, dynamic>) {
        r.issue('containers[$i] 类型不符，已忽略');
        continue;
      }
      final cr = ConfigReader(v, issues: out, prefix: 'containers[$i].');
      containers.add(G2Container(
        id: cr.string('id', 'basket'),
        label: cr.string('label', '篮子'),
        photo: cr.string('photo', 'g2/containers/g2_container_basket@2x.png'),
      ));
    }
    var huihuiTarget = const G2HuihuiTarget(label: '年糕', useCharacter: true);
    final hhRaw = json['huihuiTarget'];
    if (hhRaw is Map<String, dynamic>) {
      final cr = ConfigReader(hhRaw, issues: out, prefix: 'huihuiTarget.');
      huihuiTarget = G2HuihuiTarget(
        label: cr.string('label', '年糕'),
        useCharacter: cr.optionalBool('useCharacter', true),
      );
    } else {
      r.issue('huihuiTarget 缺失，使用默认值');
    }
    final itemsRaw = r.list('items', const []);
    final items = <G2Item>[];
    for (var i = 0; i < itemsRaw.length; i++) {
      final v = itemsRaw[i];
      if (v is! Map<String, dynamic>) {
        r.issue('items[$i] 类型不符，已忽略');
        continue;
      }
      final cr = ConfigReader(v, issues: out, prefix: 'items[$i].');
      items.add(G2Item(
        id: cr.string('id', 'item$i'),
        label: cr.string('label', '物品'),
        color: cr.optionalString('color', ''),
        category: cr.optionalString('category', ''),
        photo: cr.string('photo', ''),
        voiceKey: cr.string('voiceKey', ''),
        colorKey: cr.nullableString('colorKey'),
      ));
    }
    final askVoices = r.stringMap('askVoices');
    final askTexts = r.stringMap('askTexts');
    final modesRaw = r.list('modes', const []);
    final modes = <G2ModeConfig>[];
    for (var i = 0; i < modesRaw.length; i++) {
      final v = modesRaw[i];
      if (v is! Map<String, dynamic>) {
        r.issue('modes[$i] 类型不符，已忽略');
        continue;
      }
      modes.add(
        G2ModeConfig.fromJson(v, issues: out, prefix: 'modes[$i].'),
      );
    }
    if (containers.isEmpty) r.issue('containers 为空，使用默认值');
    if (items.isEmpty) r.issue('items 为空，使用默认值');
    if (askVoices.isEmpty) r.issue('askVoices 为空，使用默认抓取指令');
    if (askTexts.isEmpty) r.issue('askTexts 为空，使用默认抓取指令');
    if (modes.isEmpty) r.issue('modes 为空，使用默认 tap');
    return G2Config(
      gameId: r.optionalString('gameId', 'g2'),
      title: r.string('title', '听指令小管家'),
      trialsPerRound: r.integer('trialsPerRound', 4, min: 1),
      retryVoice: r.string('retryVoice', 'voice_g2_retry_01.wav'),
      bg: r.string('bg', 'g2/bg/g2_bg_room.jpg'),
      containers: containers.isEmpty
          ? const [
              G2Container(
                id: 'basket',
                label: '篮子',
                photo: 'g2/containers/g2_container_basket@2x.png',
              ),
            ]
          : containers,
      huihuiTarget: huihuiTarget,
      items: items.isEmpty ? _defaultG2Items : items,
      askVoices: askVoices.isEmpty ? _defaultG2AskVoices : askVoices,
      askTexts: askTexts.isEmpty ? _defaultG2AskTexts : askTexts,
      modes: modes.isEmpty ? [fallback().modes.first] : modes,
    );
  }
}
