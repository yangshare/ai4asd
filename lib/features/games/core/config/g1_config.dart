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

class G1Pass {
  const G1Pass({required this.type, this.count = 1});

  final String type;
  final int count;

  static G1Pass fromJson(
    Map<String, dynamic> json, {
    List<String>? issues,
    String prefix = '',
  }) {
    final r = ConfigReader(json, issues: issues, prefix: prefix);
    return G1Pass(
      type: r.optionalString('type', 'parent_judge'),
      count: r.optionalInt('count', 1, min: 1),
    );
  }
}

class G1Level {
  const G1Level({
    required this.id,
    required this.choices,
    required this.demo,
    required this.wait,
    required this.special,
    required this.pass,
    this.hourglass = 'ui_hourglass@2x.png',
    this.demoVoice = '',
  });

  final String id;
  final int choices;
  final bool demo;
  final int wait;
  final String special;
  final String hourglass;
  final String demoVoice;
  final G1Pass pass;

  static G1Level fromJson(
    Map<String, dynamic> json, {
    List<String>? issues,
    String prefix = '',
  }) {
    final out = issues ?? <String>[];
    final r = ConfigReader(json, issues: out, prefix: prefix);
    final passRaw = json['pass'];
    G1Pass pass = const G1Pass(type: 'parent_judge', count: 1);
    if (passRaw is Map<String, dynamic>) {
      pass = G1Pass.fromJson(passRaw, issues: out, prefix: '${prefix}pass.');
    } else {
      r.issue('pass 缺失，使用默认 parent_judge');
    }
    return G1Level(
      id: r.string('id', 'L1'),
      choices: r.integer('choices', 2, min: 1),
      demo: r.boolean('demo', false),
      wait: r.integer('wait', 0, min: 0),
      special: r.string('special', 'none'),
      hourglass: r.optionalString('hourglass', 'ui_hourglass@2x.png'),
      demoVoice: r.optionalString('demoVoice', ''),
      pass: pass,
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
    required this.levels,
  });

  @override
  final String gameId;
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
  final List<G1Level> levels;

  @override
  List<String> get levelIds => levels.map((l) => l.id).toList();

  G1Level firstLevel() => levels.first;

  G1Level levelById(String? id) {
    for (final level in levels) {
      if (level.id == id) return level;
    }
    return levels.first;
  }

  static G1Config fallback() => G1Config(
        gameId: 'g1',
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
        levels: const [
          G1Level(
            id: 'L1',
            choices: 2,
            demo: true,
            wait: 0,
            special: 'none',
            demoVoice: 'voice_g1_demo_pick.wav',
            pass: G1Pass(type: 'streak', count: 3),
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
    final levelsRaw = r.list('levels', const []);
    final levels = <G1Level>[];
    for (var i = 0; i < levelsRaw.length; i++) {
      final v = levelsRaw[i];
      if (v is! Map<String, dynamic>) {
        r.issue('levels[$i] 类型不符，已忽略');
        continue;
      }
      levels.add(G1Level.fromJson(v, issues: out, prefix: 'levels[$i].'));
    }
    if (givers.isEmpty) r.issue('givers 为空，使用默认值');
    if (items.isEmpty) r.issue('items 为空，使用默认值');
    if (levels.isEmpty) r.issue('levels 为空，使用默认 L1');
    return G1Config(
      gameId: r.optionalString('gameId', 'g1'),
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
      levels: levels.isEmpty
          ? [fallback().levels.first]
          : levels,
    );
  }
}
