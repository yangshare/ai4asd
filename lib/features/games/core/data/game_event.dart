enum GameResult { independent, prompted, incorrect }

/// 本地时间 ISO 8601 到秒（无时区/毫秒）：YYYY-MM-DDTHH:MM:SS。
String formatGameTimestamp(DateTime time) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${time.year.toString().padLeft(4, '0')}-${two(time.month)}-'
      '${two(time.day)}T${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
}

/// 表 8 十二字段事件（字段顺序与 toJson 插入顺序一致）。
class GameEvent {
  const GameEvent({
    required this.ts,
    required this.game,
    required this.level,
    required this.trial,
    required this.stimulus,
    required this.result,
    required this.prompt,
    required this.vocal,
    this.vocalNote = '',
    required this.durationMs,
    this.giver = '',
    this.note = '',
  });

  static const List<String> fieldOrder = [
    'ts',
    'game',
    'level',
    'trial',
    'stimulus',
    'result',
    'prompt',
    'vocal',
    'vocal_note',
    'duration_ms',
    'giver',
    'note',
  ];

  final String ts;
  final String game;
  final String level;
  final int trial;
  final String stimulus;
  final GameResult result;
  final int prompt;
  final bool vocal;
  final String vocalNote;
  final int durationMs;
  final String giver;
  final String note;

  Map<String, dynamic> toJson() => {
        'ts': ts,
        'game': game,
        'level': level,
        'trial': trial,
        'stimulus': stimulus,
        'result': result.name,
        'prompt': prompt,
        'vocal': vocal,
        'vocal_note': vocalNote,
        'duration_ms': durationMs,
        'giver': giver,
        'note': note,
      };

  factory GameEvent.fromJson(Map<String, dynamic> json) {
    return GameEvent(
      ts: json['ts'] is String ? json['ts'] as String : '',
      game: json['game'] is String ? json['game'] as String : '',
      level: json['level'] is String ? json['level'] as String : '',
      trial: json['trial'] is num ? (json['trial'] as num).toInt() : 0,
      stimulus: json['stimulus'] is String ? json['stimulus'] as String : '',
      result: GameResult.values.firstWhere(
        (e) => e.name == json['result'],
        orElse: () => GameResult.incorrect,
      ),
      prompt: json['prompt'] is num ? (json['prompt'] as num).toInt() : 0,
      vocal: json['vocal'] == true,
      vocalNote: json['vocal_note'] is String ? json['vocal_note'] as String : '',
      durationMs:
          json['duration_ms'] is num ? (json['duration_ms'] as num).toInt() : 0,
      giver: json['giver'] is String ? json['giver'] as String : '',
      note: json['note'] is String ? json['note'] as String : '',
    );
  }
}
