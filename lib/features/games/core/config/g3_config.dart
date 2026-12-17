import 'game_settings.dart';

class G3Player {
  const G3Player({
    required this.name,
    this.photo,
    this.turnVoice,
  });

  final String name;
  final String? photo;
  final String? turnVoice;
}

class G3Avatars {
  const G3Avatars({required this.frame, required this.players});

  final String frame;
  final List<G3Player> players;
}

class G3Bubbles {
  const G3Bubbles({required this.full, required this.pop});

  final String full;
  final String pop;
}

class G3ModeConfig {
  const G3ModeConfig({
    required this.id,
    required this.label,
    required this.cardImage,
    this.voice = '',
    required this.speed,
    required this.cue,
    required this.waitTurn,
    required this.avatars,
    required this.sway,
    this.demoVoice = '',
  });

  final String id;
  final String label;
  final String cardImage;
  final String voice;
  final int speed;
  final String cue;
  final int waitTurn;
  final int avatars;
  final int sway;
  final String demoVoice;

  static G3ModeConfig fromJson(
    Map<String, dynamic> json, {
    List<String>? issues,
    String prefix = '',
  }) {
    final r = ConfigReader(json, issues: issues, prefix: prefix);
    return G3ModeConfig(
      id: r.string('id', 'turn'),
      label: r.string('label', '模式'),
      cardImage: r.string('cardImage', ''),
      voice: r.string('voice', ''),
      speed: r.integer('speed', 120, min: 1),
      cue: r.optionalString('cue', 'avatar+voice'),
      waitTurn: r.optionalInt('waitTurn', 0, min: 0),
      avatars: r.optionalInt('avatars', 2, min: 1),
      sway: r.optionalInt('sway', 40, min: 0),
      demoVoice: r.optionalString('demoVoice', ''),
    );
  }
}

const _defaultG3Players = <G3Player>[
  G3Player(name: '宝宝'),
  G3Player(
    name: '妈妈',
    photo: 'g3/avatars/g3_avatar_mama_normal@2x.png',
    turnVoice: 'voice_g3_turn_mama.wav',
  ),
  G3Player(
    name: '爸爸',
    photo: 'g3/avatars/g3_avatar_baba_normal@2x.png',
    turnVoice: 'voice_g3_turn_baba.wav',
  ),
  G3Player(
    name: '奶奶',
    photo: 'g3/avatars/g3_avatar_nainai_normal@2x.png',
    turnVoice: 'voice_g3_turn_nainai.wav',
  ),
];

const _defaultG3NoteSfx = <String>[
  'sfx_bubble_note_01.wav',
  'sfx_bubble_note_02.wav',
  'sfx_bubble_note_03.wav',
  'sfx_bubble_note_04.wav',
  'sfx_bubble_note_05.wav',
];

class G3Config implements GameConfig {
  const G3Config({
    required this.gameId,
    required this.title,
    required this.bubblesPerRound,
    required this.waitSongVoice,
    required this.waitSongSeconds,
    required this.bg,
    required this.avatars,
    required this.bubbles,
    required this.noteSfx,
    required this.celebrationSfx,
    required this.modes,
  });

  @override
  final String gameId;
  @override
  final String title;
  final int bubblesPerRound;
  final String waitSongVoice;
  final int waitSongSeconds;
  final String bg;
  final G3Avatars avatars;
  final G3Bubbles bubbles;
  final List<String> noteSfx;
  final String celebrationSfx;
  final List<G3ModeConfig> modes;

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

  G3ModeConfig firstMode() => modes.first;

  G3ModeConfig modeById(String? id) {
    for (final mode in modes) {
      if (mode.id == id) return mode;
    }
    return modes.first;
  }

  static G3Config fallback() => const G3Config(
        gameId: 'g3',
        title: '泡泡轮流站',
        bubblesPerRound: 10,
        waitSongVoice: 'voice_g3_song.wav',
        waitSongSeconds: 5,
        bg: 'g3/bg_fallback_sky.jpg',
        avatars: G3Avatars(
          frame: 'g3/avatars/g3_avatar_frame@2x.png',
          players: _defaultG3Players,
        ),
        bubbles: G3Bubbles(
          full: 'g3/bubbles/g3_bubble_full@2x.png',
          pop: 'g3/bubbles/g3_bubble_pop@2x.png',
        ),
        noteSfx: _defaultG3NoteSfx,
        celebrationSfx: 'sfx_firework.wav',
        modes: [
          G3ModeConfig(
            id: 'turn',
            label: '轮流戳泡泡',
            cardImage: 'ui_mode_g3_turn@2x.png',
            voice: 'voice_mode_turn.wav',
            speed: 200,
            cue: 'avatar+voice',
            waitTurn: 0,
            avatars: 2,
            sway: 60,
            demoVoice: 'voice_g3_demo_turn.wav',
          ),
        ],
      );

  static G3Config fromJson(
    Map<String, dynamic> json, {
    List<String>? issues,
  }) {
    final out = issues ?? <String>[];
    final r = ConfigReader(json, issues: out);
    var avatars = const G3Avatars(
      frame: 'g3/avatars/g3_avatar_frame@2x.png',
      players: _defaultG3Players,
    );
    final avRaw = json['avatars'];
    if (avRaw is Map<String, dynamic>) {
      final ar = ConfigReader(avRaw, issues: out, prefix: 'avatars.');
      final frame =
          ar.string('frame', 'g3/avatars/g3_avatar_frame@2x.png');
      final playersRaw = ar.list('players', const []);
      final players = <G3Player>[];
      for (var i = 0; i < playersRaw.length; i++) {
        final v = playersRaw[i];
        if (v is! Map<String, dynamic>) {
          ar.issue('players[$i] 类型不符，已忽略');
          continue;
        }
        final pr =
            ConfigReader(v, issues: out, prefix: 'avatars.players[$i].');
        players.add(G3Player(
          name: pr.string('name', '玩家$i'),
          photo: pr.nullableString('photo'),
          turnVoice: pr.nullableString('turnVoice'),
        ));
      }
      if (players.isEmpty) ar.issue('players 为空，使用默认值');
      avatars = G3Avatars(
        frame: frame,
        players: players.isEmpty ? _defaultG3Players : players,
      );
    } else {
      r.issue('avatars 缺失，使用默认值');
    }
    var bubbles = const G3Bubbles(
      full: 'g3/bubbles/g3_bubble_full@2x.png',
      pop: 'g3/bubbles/g3_bubble_pop@2x.png',
    );
    final bRaw = json['bubbles'];
    if (bRaw is Map<String, dynamic>) {
      final br = ConfigReader(bRaw, issues: out, prefix: 'bubbles.');
      bubbles = G3Bubbles(
        full: br.string('full', 'g3/bubbles/g3_bubble_full@2x.png'),
        pop: br.string('pop', 'g3/bubbles/g3_bubble_pop@2x.png'),
      );
    } else {
      r.issue('bubbles 缺失，使用默认值');
    }
    final notesRaw = r.list('noteSfx', _defaultG3NoteSfx);
    final noteSfx = notesRaw
        .whereType<String>()
        .where((s) => s.isNotEmpty)
        .toList();
    final modesRaw = r.list('modes', const []);
    final modes = <G3ModeConfig>[];
    for (var i = 0; i < modesRaw.length; i++) {
      final v = modesRaw[i];
      if (v is! Map<String, dynamic>) {
        r.issue('modes[$i] 类型不符，已忽略');
        continue;
      }
      modes.add(
        G3ModeConfig.fromJson(v, issues: out, prefix: 'modes[$i].'),
      );
    }
    if (modes.isEmpty) r.issue('modes 为空，使用默认 turn');
    return G3Config(
      gameId: r.optionalString('gameId', 'g3'),
      title: r.string('title', '泡泡轮流站'),
      bubblesPerRound: r.integer('bubblesPerRound', 10, min: 1),
      waitSongVoice: r.string('waitSongVoice', 'voice_g3_song.wav'),
      waitSongSeconds: r.optionalInt('waitSongSeconds', 5, min: 0),
      bg: r.optionalString('bg', 'g3/bg_fallback_sky.jpg'),
      avatars: avatars,
      bubbles: bubbles,
      noteSfx: noteSfx.isEmpty ? _defaultG3NoteSfx : noteSfx,
      celebrationSfx: r.string('celebrationSfx', 'sfx_firework.wav'),
      modes: modes.isEmpty ? [fallback().modes.first] : modes,
    );
  }
}
