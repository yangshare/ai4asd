import 'game_settings.dart';

class G5Animal {
  const G5Animal({
    required this.id,
    required this.label,
    required this.enabled,
    required this.photo,
    required this.callFrame,
    required this.callSound,
  });

  final String id;
  final String label;
  final bool enabled;
  final String photo;
  final String callFrame;
  final String callSound;
}

class G5SongLine {
  const G5SongLine({
    required this.audio,
    required this.text,
    this.gapAfterWord = 0,
    this.hint,
    this.charTimingsMs = const [],
  });

  final String audio;
  final String text;
  final int gapAfterWord;
  final String? hint;
  final List<int> charTimingsMs;
}

class G5Song {
  const G5Song({
    required this.songId,
    required this.title,
    this.note = '',
    required this.lines,
  });

  final String songId;
  final String title;
  final String note;
  final List<G5SongLine> lines;
}

class G5LevelConfig {
  const G5LevelConfig({
    required this.id,
    required this.mode,
    required this.gapPerLine,
    required this.wait,
    this.demoVoice = '',
  });

  final String id;
  final String mode;
  final int gapPerLine;
  final int wait;
  final String demoVoice;

  static G5LevelConfig fromJson(
    Map<String, dynamic> json, {
    List<String>? issues,
    String prefix = '',
  }) {
    final r = ConfigReader(json, issues: issues, prefix: prefix);
    return G5LevelConfig(
      id: r.string('id', 'L1'),
      mode: r.string('mode', 'A'),
      gapPerLine: r.optionalInt('gapPerLine', 0, min: 0),
      wait: r.optionalInt('wait', 3, min: 0),
      demoVoice: r.optionalString('demoVoice', ''),
    );
  }
}

const _defaultG5Animals = <G5Animal>[
  G5Animal(
    id: 'cat',
    label: '小猫',
    enabled: true,
    photo: 'g5/animals/g5_animal_cat_normal@2x.png',
    callFrame: 'g5/animals/g5_animal_cat_call@2x.png',
    callSound: 'g5/animals/sounds/sfx_animal_cat.wav',
  ),
  G5Animal(
    id: 'dog',
    label: '小狗',
    enabled: true,
    photo: 'g5/animals/g5_animal_dog_normal@2x.png',
    callFrame: 'g5/animals/g5_animal_dog_call@2x.png',
    callSound: 'g5/animals/sounds/sfx_animal_dog.wav',
  ),
  G5Animal(
    id: 'duck',
    label: '小鸭',
    enabled: true,
    photo: 'g5/animals/g5_animal_duck_normal@2x.png',
    callFrame: 'g5/animals/g5_animal_duck_call@2x.png',
    callSound: 'g5/animals/sounds/sfx_animal_duck.wav',
  ),
  G5Animal(
    id: 'sheep',
    label: '小羊',
    enabled: true,
    photo: 'g5/animals/g5_animal_sheep_normal@2x.png',
    callFrame: 'g5/animals/g5_animal_sheep_call@2x.png',
    callSound: 'g5/animals/sounds/sfx_animal_sheep.wav',
  ),
];

const _defaultG5GapPositions = <int, List<int>>{
  1: [4],
  2: [2, 4],
  3: [2, 4, 5],
};

class G5Config implements GameConfig {
  const G5Config({
    required this.gameId,
    required this.bg,
    required this.yesVoice,
    required this.waitSeconds,
    required this.timeoutSeconds,
    required this.praiseSfx,
    required this.animals,
    required this.songs,
    required this.gapPositions,
    required this.levels,
  });

  @override
  final String gameId;
  final String bg;
  final String yesVoice;
  final int waitSeconds;
  final int timeoutSeconds;
  final String praiseSfx;
  final List<G5Animal> animals;
  final List<G5Song> songs;
  final Map<int, List<int>> gapPositions;
  final List<G5LevelConfig> levels;

  @override
  List<String> get levelIds => levels.map((l) => l.id).toList();

  G5LevelConfig firstLevel() => levels.first;

  G5LevelConfig levelById(String? id) {
    for (final level in levels) {
      if (level.id == id) return level;
    }
    return levels.first;
  }

  List<int> gapPositionsFor(int gapPerLine) =>
      gapPositions[gapPerLine] ?? const [];

  static G5Config fallback() => const G5Config(
        gameId: 'g5',
        bg: 'g5/bg/g5_bg_stage.jpg',
        yesVoice: 'voice_g5_yes_01.wav',
        waitSeconds: 3,
        timeoutSeconds: 10,
        praiseSfx: 'sfx_correct.wav',
        animals: _defaultG5Animals,
        songs: [],
        gapPositions: _defaultG5GapPositions,
        levels: [
          G5LevelConfig(
            id: 'L1',
            mode: 'A',
            gapPerLine: 1,
            wait: 6,
            demoVoice: 'voice_g5_demo_animals.wav',
          ),
        ],
      );

  static G5Config fromJson(
    Map<String, dynamic> json, {
    List<String>? issues,
  }) {
    final out = issues ?? <String>[];
    final r = ConfigReader(json, issues: out);
    final animalsRaw = r.list('animals', const []);
    final animals = <G5Animal>[];
    for (var i = 0; i < animalsRaw.length; i++) {
      final v = animalsRaw[i];
      if (v is! Map<String, dynamic>) {
        r.issue('animals[$i] 类型不符，已忽略');
        continue;
      }
      final cr = ConfigReader(v, issues: out, prefix: 'animals[$i].');
      animals.add(G5Animal(
        id: cr.string('id', 'animal$i'),
        label: cr.string('label', '动物'),
        enabled: cr.optionalBool('enabled', true),
        photo: cr.string('photo', ''),
        callFrame: cr.string('callFrame', ''),
        callSound: cr.string('callSound', ''),
      ));
    }
    final songsRaw = r.list('songs', const []);
    final songs = <G5Song>[];
    for (var i = 0; i < songsRaw.length; i++) {
      final v = songsRaw[i];
      if (v is! Map<String, dynamic>) {
        r.issue('songs[$i] 类型不符，已忽略');
        continue;
      }
      final sr = ConfigReader(v, issues: out, prefix: 'songs[$i].');
      final linesRaw = sr.list('lines', const []);
      final lines = <G5SongLine>[];
      for (var j = 0; j < linesRaw.length; j++) {
        final lv = linesRaw[j];
        if (lv is! Map<String, dynamic>) {
          sr.issue('lines[$j] 类型不符，已忽略');
          continue;
        }
        final lr =
            ConfigReader(lv, issues: out, prefix: 'songs[$i].lines[$j].');
        lines.add(G5SongLine(
          audio: lr.string('audio', ''),
          text: lr.string('text', ''),
          gapAfterWord: lr.optionalInt('gapAfterWord', 0),
          hint: lr.nullableString('hint'),
          charTimingsMs: lr.optionalIntList('charTimingsMs'),
        ));
      }
      songs.add(G5Song(
        songId: sr.string('songId', 'song$i'),
        title: sr.string('title', '歌曲'),
        note: sr.optionalString('note', ''),
        lines: lines,
      ));
    }
    final gapPositions = <int, List<int>>{..._defaultG5GapPositions};
    final gapRaw = json['gapPositions'];
    if (gapRaw is Map) {
      gapPositions.clear();
      gapRaw.forEach((key, value) {
        final index = int.tryParse(key.toString());
        if (index == null || value is! List) {
          r.issue('gapPositions.$key 类型不符，已忽略');
          return;
        }
        final values = <int>[];
        for (final item in value) {
          if (item is num) {
            values.add(item.toInt());
          } else {
            r.issue('gapPositions.$key 含非数字项，已忽略');
            values.clear();
            break;
          }
        }
        if (values.isNotEmpty) {
          values.sort();
          gapPositions[index] = values;
        }
      });
    } else {
      r.issue('gapPositions 缺失，使用默认值');
    }
    final levelsRaw = r.list('levels', const []);
    final levels = <G5LevelConfig>[];
    for (var i = 0; i < levelsRaw.length; i++) {
      final v = levelsRaw[i];
      if (v is! Map<String, dynamic>) {
        r.issue('levels[$i] 类型不符，已忽略');
        continue;
      }
      levels.add(
        G5LevelConfig.fromJson(v, issues: out, prefix: 'levels[$i].'),
      );
    }
    if (animals.isEmpty) r.issue('animals 为空，使用默认值');
    if (levels.isEmpty) r.issue('levels 为空，使用默认 L1');
    return G5Config(
      gameId: r.optionalString('gameId', 'g5'),
      bg: r.string('bg', 'g5/bg/g5_bg_stage.jpg'),
      yesVoice: r.string('yesVoice', 'voice_g5_yes_01.wav'),
      waitSeconds: r.optionalInt('waitSeconds', 3, min: 0),
      timeoutSeconds: r.optionalInt('timeoutSeconds', 10, min: 1),
      praiseSfx: r.optionalString('praiseSfx', 'sfx_correct.wav'),
      animals: animals.isEmpty ? _defaultG5Animals : animals,
      songs: songs,
      gapPositions:
          gapPositions.isEmpty ? _defaultG5GapPositions : gapPositions,
      levels: levels.isEmpty ? [fallback().levels.first] : levels,
    );
  }
}
