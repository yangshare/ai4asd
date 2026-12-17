import 'game_settings.dart';

class G4FlowIcon {
  const G4FlowIcon({required this.step, required this.icon});

  final int step;
  final String icon;
}

class G4Food {
  const G4Food({
    required this.id,
    required this.label,
    required this.photo,
    required this.cut,
  });

  final String id;
  final String label;
  final String photo;
  final String cut;
}

class G4Tools {
  const G4Tools({required this.pot, required this.stove});

  final String pot;
  final String stove;
}

class G4ProgressRefs {
  const G4ProgressRefs({
    required this.barTrack,
    required this.barFill,
    required this.ringTrack,
    required this.ringFill,
  });

  final String barTrack;
  final String barFill;
  final String ringTrack;
  final String ringFill;
}

class G4ModeConfig {
  const G4ModeConfig({
    required this.id,
    required this.label,
    required this.cardImage,
    this.voice = '',
    required this.kind,
    required this.flowChart,
    required this.step1Cue,
    this.demoVoice = '',
  });

  final String id;
  final String label;
  final String cardImage;
  final String voice;
  final String kind;
  final String flowChart;
  final bool step1Cue;
  final String demoVoice;

  static G4ModeConfig fromJson(
    Map<String, dynamic> json, {
    List<String>? issues,
    String prefix = '',
  }) {
    final r = ConfigReader(json, issues: issues, prefix: prefix);
    return G4ModeConfig(
      id: r.string('id', 'click'),
      label: r.string('label', '模式'),
      cardImage: r.string('cardImage', ''),
      voice: r.string('voice', ''),
      kind: r.string('kind', 'full_input'),
      flowChart: r.optionalString('flowChart', 'on'),
      step1Cue: r.optionalBool('step1Cue', true),
      demoVoice: r.optionalString('demoVoice', ''),
    );
  }
}

const _defaultG4Foods = <G4Food>[
  G4Food(
    id: 'fish',
    label: '小鱼',
    photo: 'g4/foods/g4_food_fish_normal@2x.png',
    cut: 'g4/foods/g4_food_fish_cut@2x.png',
  ),
  G4Food(
    id: 'carrot',
    label: '胡萝卜',
    photo: 'g4/foods/g4_food_carrot_normal@2x.png',
    cut: 'g4/foods/g4_food_carrot_cut@2x.png',
  ),
  G4Food(
    id: 'strawberry',
    label: '草莓',
    photo: 'g4/foods/g4_food_strawberry_normal@2x.png',
    cut: 'g4/foods/g4_food_strawberry_cut@2x.png',
  ),
  G4Food(
    id: 'corn',
    label: '玉米',
    photo: 'g4/foods/g4_food_corn_normal@2x.png',
    cut: 'g4/foods/g4_food_corn_cut@2x.png',
  ),
];

const _defaultG4Sfx = <String, String>{
  'select': 'sfx_ding.wav',
  'cut': 'sfx_cut.wav',
  'boil': 'sfx_boil.wav',
  'blow': 'sfx_blow.wav',
  'feed': 'sfx_chomp.wav',
  'purr': 'sfx_purr.wav',
  'heartBubble': 'sfx_heart.wav',
};

const _defaultG4FlowIcons = <G4FlowIcon>[
  G4FlowIcon(step: 1, icon: 'ui_flow_select@2x.png'),
  G4FlowIcon(step: 2, icon: 'ui_flow_cut@2x.png'),
  G4FlowIcon(step: 3, icon: 'ui_flow_cook@2x.png'),
  G4FlowIcon(step: 4, icon: 'ui_flow_blow@2x.png'),
  G4FlowIcon(step: 5, icon: 'ui_flow_feed@2x.png'),
];

class G4Config implements GameConfig {
  const G4Config({
    required this.gameId,
    required this.title,
    required this.bg,
    required this.boilSeconds,
    required this.blowHoldMs,
    required this.endVoice,
    required this.flowIcons,
    required this.foods,
    required this.tools,
    required this.sfx,
    required this.progress,
    required this.modes,
  });

  @override
  final String gameId;
  @override
  final String title;
  final String bg;
  final int boilSeconds;
  final int blowHoldMs;
  final String endVoice;
  final List<G4FlowIcon> flowIcons;
  final List<G4Food> foods;
  final G4Tools tools;
  final Map<String, String> sfx;
  final G4ProgressRefs progress;
  final List<G4ModeConfig> modes;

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

  G4ModeConfig firstMode() => modes.first;

  G4ModeConfig modeById(String? id) {
    for (final mode in modes) {
      if (mode.id == id) return mode;
    }
    return modes.first;
  }

  G4Food? foodById(String id) {
    for (final food in foods) {
      if (food.id == id) return food;
    }
    return null;
  }

  static G4Config fallback() => const G4Config(
        gameId: 'g4',
        title: '照顾年糕',
        bg: 'g4/bg/g4_bg_kitchen.jpg',
        boilSeconds: 3,
        blowHoldMs: 1500,
        endVoice: 'voice_g4_end_01.wav',
        flowIcons: _defaultG4FlowIcons,
        foods: _defaultG4Foods,
        tools: G4Tools(
          pot: 'g4/tools/g4_tool_pot@2x.png',
          stove: 'g4/tools/g4_tool_stove@2x.png',
        ),
        sfx: _defaultG4Sfx,
        progress: G4ProgressRefs(
          barTrack: 'ui_progress_track@2x.png',
          barFill: 'ui_progress_fill@2x.png',
          ringTrack: 'ui_progress_ring_track@2x.png',
          ringFill: 'ui_progress_ring_fill@2x.png',
        ),
        modes: [
          G4ModeConfig(
            id: 'click',
            label: '点一点',
            cardImage: 'ui_mode_g4_click@2x.png',
            voice: 'voice_mode_tap.wav',
            kind: 'single_click_all',
            flowChart: 'on',
            step1Cue: true,
            demoVoice: 'voice_g4_demo_click.wav',
          ),
        ],
      );

  static G4Config fromJson(
    Map<String, dynamic> json, {
    List<String>? issues,
  }) {
    final out = issues ?? <String>[];
    final r = ConfigReader(json, issues: out);
    final flowRaw = r.list('flowIcons', const []);
    final flowIcons = <G4FlowIcon>[];
    for (var i = 0; i < flowRaw.length; i++) {
      final v = flowRaw[i];
      if (v is! Map<String, dynamic>) {
        r.issue('flowIcons[$i] 类型不符，已忽略');
        continue;
      }
      final cr = ConfigReader(v, issues: out, prefix: 'flowIcons[$i].');
      flowIcons.add(G4FlowIcon(
        step: cr.integer('step', i + 1, min: 1),
        icon: cr.string('icon', _defaultG4FlowIcons[i % 5].icon),
      ));
    }
    final foodsRaw = r.list('foods', const []);
    final foods = <G4Food>[];
    for (var i = 0; i < foodsRaw.length; i++) {
      final v = foodsRaw[i];
      if (v is! Map<String, dynamic>) {
        r.issue('foods[$i] 类型不符，已忽略');
        continue;
      }
      final cr = ConfigReader(v, issues: out, prefix: 'foods[$i].');
      foods.add(G4Food(
        id: cr.string('id', 'food$i'),
        label: cr.string('label', '食物'),
        photo: cr.string('photo', ''),
        cut: cr.string('cut', ''),
      ));
    }
    var tools = const G4Tools(
      pot: 'g4/tools/g4_tool_pot@2x.png',
      stove: 'g4/tools/g4_tool_stove@2x.png',
    );
    final toolsRaw = r.optionalMap('tools', const {});
    if (toolsRaw.isNotEmpty) {
      final tr = ConfigReader(toolsRaw, issues: out, prefix: 'tools.');
      tools = G4Tools(
        pot: tr.string('pot', tools.pot),
        stove: tr.string('stove', tools.stove),
      );
    }
    final sfxRaw = r.optionalMap('sfx', const {});
    final sfx = <String, String>{..._defaultG4Sfx};
    if (sfxRaw.isNotEmpty) {
      final sr = ConfigReader(sfxRaw, issues: out, prefix: 'sfx.');
      sfxRaw.forEach((key, value) {
        if (value is String && value.isNotEmpty) {
          sfx[key] = value;
        } else {
          sr.issue('$key 类型不符，使用默认值');
        }
      });
    }
    var progress = const G4ProgressRefs(
      barTrack: 'ui_progress_track@2x.png',
      barFill: 'ui_progress_fill@2x.png',
      ringTrack: 'ui_progress_ring_track@2x.png',
      ringFill: 'ui_progress_ring_fill@2x.png',
    );
    final progressRaw = r.optionalMap('progress', const {});
    if (progressRaw.isNotEmpty) {
      final pr = ConfigReader(progressRaw, issues: out, prefix: 'progress.');
      progress = G4ProgressRefs(
        barTrack: pr.string('barTrack', progress.barTrack),
        barFill: pr.string('barFill', progress.barFill),
        ringTrack: pr.string('ringTrack', progress.ringTrack),
        ringFill: pr.string('ringFill', progress.ringFill),
      );
    }
    final modesRaw = r.list('modes', const []);
    final modes = <G4ModeConfig>[];
    for (var i = 0; i < modesRaw.length; i++) {
      final v = modesRaw[i];
      if (v is! Map<String, dynamic>) {
        r.issue('modes[$i] 类型不符，已忽略');
        continue;
      }
      modes.add(
        G4ModeConfig.fromJson(v, issues: out, prefix: 'modes[$i].'),
      );
    }
    if (flowIcons.isEmpty) r.issue('flowIcons 为空，使用默认值');
    if (foods.isEmpty) r.issue('foods 为空，使用默认值');
    if (modes.isEmpty) r.issue('modes 为空，使用默认 click');
    return G4Config(
      gameId: r.optionalString('gameId', 'g4'),
      title: r.string('title', '照顾年糕'),
      bg: r.string('bg', 'g4/bg/g4_bg_kitchen.jpg'),
      boilSeconds: r.integer('boilSeconds', 3, min: 1, max: 8),
      blowHoldMs: r.integer('blowHoldMs', 1500, min: 100),
      endVoice: r.string('endVoice', 'voice_g4_end_01.wav'),
      flowIcons: flowIcons.isEmpty ? _defaultG4FlowIcons : flowIcons,
      foods: foods.isEmpty ? _defaultG4Foods : foods,
      tools: tools,
      sfx: sfx,
      progress: progress,
      modes: modes.isEmpty ? [fallback().modes.first] : modes,
    );
  }
}
