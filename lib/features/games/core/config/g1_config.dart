import 'game_settings.dart';

class G1Giver {
  const G1Giver({
    required this.name,
    required this.photo,
    required this.voice,
  });

  final String name;
  final String photo;
  final String voice;
}

class G1Item {
  const G1Item({
    required this.id,
    required this.label,
    required this.photo,
    this.voice = '',
  });

  final String id;
  final String label;
  final String photo;
  final String voice;
}

class G1ModeConfig {
  const G1ModeConfig({
    required this.id,
    required this.label,
    required this.cardImage,
    this.voice = '',
    required this.choices,
    required this.demo,
    required this.wait,
    required this.special,
    this.hourglass = 'ui_hourglass@2x.png',
    this.demoVoice = '',
  });

  final String id;
  final String label;
  final String cardImage;
  final String voice;
  final int choices;
  final bool demo;
  final int wait;
  final String special;
  final String hourglass;
  final String demoVoice;

  static G1ModeConfig fromJson(
    Map<String, dynamic> json, {
    List<String>? issues,
    String prefix = '',
  }) {
    final r = ConfigReader(json, issues: issues, prefix: prefix);
    return G1ModeConfig(
      id: r.string('id', 'pick'),
      label: r.string('label', '模式'),
      cardImage: r.string('cardImage', ''),
      voice: r.string('voice', ''),
      choices: r.integer('choices', 2, min: 1),
      demo: r.boolean('demo', false),
      wait: r.integer('wait', 0, min: 0),
      special: r.string('special', 'none'),
      hourglass: r.optionalString('hourglass', 'ui_hourglass@2x.png'),
      demoVoice: r.optionalString('demoVoice', ''),
    );
  }
}

const _defaultG1Givers = <G1Giver>[
  G1Giver(
    name: '妈妈',
    photo: 'g1/givers/g1_giver_mama_normal@2x.png',
    voice: 'voice_g1_give_mama.wav',
  ),
  G1Giver(
    name: '爸爸',
    photo: 'g1/givers/g1_giver_baba_normal@2x.png',
    voice: 'voice_g1_give_baba.wav',
  ),
  G1Giver(
    name: '奶奶',
    photo: 'g1/givers/g1_giver_nainai_normal@2x.png',
    voice: 'voice_g1_give_nainai.wav',
  ),
];

const _defaultG1Items = <G1Item>[
  G1Item(
    id: 'bubble',
    label: '泡泡水',
    photo: 'g1/items/g1_item_bubble_normal@2x.png',
    voice: 'voice_g1_want_bubble.wav',
  ),
  G1Item(
    id: 'yogurt',
    label: '酸奶',
    photo: 'g1/items/g1_item_yogurt_normal@2x.png',
    voice: 'voice_g1_want_yogurt.wav',
  ),
  G1Item(
    id: 'cookie',
    label: '饼干',
    photo: 'g1/items/g1_item_cookie_normal@2x.png',
    voice: 'voice_g1_want_cookie.wav',
  ),
];

const _defaultG1NoCard = G1Item(
  id: 'no',
  label: '不要',
  photo: 'g1/items/g1_item_no_normal@2x.png',
);

class G1Config implements GameConfig {
  const G1Config({
    required this.gameId,
    required this.title,
    required this.trialsPerRound,
    required this.waitSeconds,
    required this.vocalConfirmButton,
    required this.bg,
    required this.askVoice,
    required this.praiseVoice,
    required this.waitVoice,
    required this.noVoice,
    required this.rewardSfx,
    required this.givers,
    required this.items,
    required this.noCard,
    required this.modes,
  });

  @override
  final String gameId;
  @override
  final String title;
  final int trialsPerRound;
  final int waitSeconds;
  final bool vocalConfirmButton;
  final String bg;
  final String askVoice;
  final String praiseVoice;
  final String waitVoice;
  final String noVoice;
  final String rewardSfx;
  final List<G1Giver> givers;
  final List<G1Item> items;
  final G1Item noCard;
  final List<G1ModeConfig> modes;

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

  G1ModeConfig firstMode() => modes.first;

  G1ModeConfig modeById(String? id) {
    for (final mode in modes) {
      if (mode.id == id) return mode;
    }
    return modes.first;
  }

  static G1Config fallback() => G1Config(
        gameId: 'g1',
        title: '我想要',
        trialsPerRound: 4,
        waitSeconds: 3,
        vocalConfirmButton: false,
        bg: 'g1/bg/g1_bg_home.jpg',
        askVoice: 'voice_g1_ask_01.wav',
        praiseVoice: 'voice_g1_praise_01.wav',
        waitVoice: 'voice_g1_wait_01.wav',
        noVoice: 'voice_g1_no_01.wav',
        rewardSfx: 'sfx_reward_jingle.wav',
        givers: _defaultG1Givers,
        items: _defaultG1Items,
        noCard: _defaultG1NoCard,
        modes: const [
          G1ModeConfig(
            id: 'pick',
            label: '选一选',
            cardImage: 'ui_mode_g1_pick@2x.png',
            voice: 'voice_mode_pick.wav',
            choices: 2,
            demo: true,
            wait: 0,
            special: 'none',
            demoVoice: 'voice_g1_demo_pick.wav',
          ),
        ],
      );

  static G1Config fromJson(
    Map<String, dynamic> json, {
    List<String>? issues,
  }) {
    final out = issues ?? <String>[];
    final r = ConfigReader(json, issues: out);
    final giversRaw = r.list('givers', const []);
    final givers = <G1Giver>[];
    for (var i = 0; i < giversRaw.length; i++) {
      final v = giversRaw[i];
      if (v is! Map<String, dynamic>) {
        r.issue('givers[$i] 类型不符，已忽略');
        continue;
      }
      final cr = ConfigReader(v, issues: out, prefix: 'givers[$i].');
      givers.add(G1Giver(
        name: cr.string('name', '妈妈'),
        photo: cr.string('photo', ''),
        voice: cr.string('voice', ''),
      ));
    }
    final itemsRaw = r.list('items', const []);
    final items = <G1Item>[];
    for (var i = 0; i < itemsRaw.length; i++) {
      final v = itemsRaw[i];
      if (v is! Map<String, dynamic>) {
        r.issue('items[$i] 类型不符，已忽略');
        continue;
      }
      final cr = ConfigReader(v, issues: out, prefix: 'items[$i].');
      items.add(G1Item(
        id: cr.string('id', 'item$i'),
        label: cr.string('label', '物品'),
        photo: cr.string('photo', ''),
        voice: cr.string('voice', ''),
      ));
    }
    var noCard = _defaultG1NoCard;
    final noCardRaw = json['noCard'];
    if (noCardRaw is Map<String, dynamic>) {
      final cr = ConfigReader(noCardRaw, issues: out, prefix: 'noCard.');
      noCard = G1Item(
        id: cr.string('id', 'no'),
        label: cr.string('label', '不要'),
        photo: cr.string('photo', _defaultG1NoCard.photo),
      );
    } else {
      r.issue('noCard 缺失，使用默认值');
    }
    final modesRaw = r.list('modes', const []);
    final modes = <G1ModeConfig>[];
    for (var i = 0; i < modesRaw.length; i++) {
      final v = modesRaw[i];
      if (v is! Map<String, dynamic>) {
        r.issue('modes[$i] 类型不符，已忽略');
        continue;
      }
      modes.add(G1ModeConfig.fromJson(v, issues: out, prefix: 'modes[$i].'));
    }
    if (givers.isEmpty) r.issue('givers 为空，使用默认值');
    if (items.isEmpty) r.issue('items 为空，使用默认值');
    if (modes.isEmpty) r.issue('modes 为空，使用默认 pick');
    return G1Config(
      gameId: r.optionalString('gameId', 'g1'),
      title: r.string('title', '我想要'),
      trialsPerRound: r.integer('trialsPerRound', 4, min: 1),
      waitSeconds: r.integer('waitSeconds', 3, min: 0),
      vocalConfirmButton: r.boolean('vocalConfirmButton', false),
      bg: r.string('bg', 'g1/bg/g1_bg_home.jpg'),
      askVoice: r.string('askVoice', 'voice_g1_ask_01.wav'),
      praiseVoice: r.string('praiseVoice', 'voice_g1_praise_01.wav'),
      waitVoice: r.string('waitVoice', 'voice_g1_wait_01.wav'),
      noVoice: r.string('noVoice', 'voice_g1_no_01.wav'),
      rewardSfx: r.string('rewardSfx', 'sfx_reward_jingle.wav'),
      givers: givers.isEmpty ? _defaultG1Givers : givers,
      items: items.isEmpty ? _defaultG1Items : items,
      noCard: noCard,
      modes: modes.isEmpty ? [fallback().modes.first] : modes,
    );
  }
}
