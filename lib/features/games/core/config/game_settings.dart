/// 游戏配置公共接口。
abstract class GameConfig {
  String get gameId;
  String get title;
  List<GameModeCard> get modeCards;
}

/// 模式选择页卡片数据。
class GameModeCard {
  const GameModeCard({
    required this.id,
    required this.label,
    required this.image,
    this.voice = '',
  });

  final String id;
  final String label;
  final String image;
  final String voice;
}

/// 表 5 家长设置默认模型（本期只读，无 UI）。
class GameSettings {
  const GameSettings({
    this.dailyLimitMinutes = 20,
    this.roundLimitMinutes = 8,
    this.voiceVolume = 70,
    this.sfxEnabled = true,
    this.animalSoundsEnabled = true,
    this.demoVoiceEnabled = true,
    this.vocalConfirmButton = false,
    this.flowChartEnabled = true,
    this.givers = const [],
    this.reinforcers = const [],
    this.songGap = const {},
    this.resetData = false,
  });

  final int dailyLimitMinutes;
  final int roundLimitMinutes;
  final int voiceVolume;
  final bool sfxEnabled;
  final bool animalSoundsEnabled;
  final bool demoVoiceEnabled;
  final bool vocalConfirmButton;
  final bool flowChartEnabled;
  final List<String> givers;
  final List<String> reinforcers;
  final Map<String, Object?> songGap;
  final bool resetData;
}

/// 宽松读取 JSON 字段：缺失/类型不符时记入 [issues] 并返回默认值。
class ConfigReader {
  ConfigReader(this.json, {List<String>? issues, this.prefix = ''})
      : issues = issues ?? [];

  final Map<String, dynamic> json;
  final List<String> issues;
  final String prefix;

  void issue(String message) => issues.add('$prefix$message');

  String string(String key, String fallback) {
    final v = json[key];
    if (v is String) return v;
    if (!json.containsKey(key) || v == null) {
      issue('$key 缺失，使用默认值');
    } else {
      issue('$key 类型不符，使用默认值');
    }
    return fallback;
  }

  String optionalString(String key, String fallback) {
    final v = json[key];
    if (!json.containsKey(key) || v == null) return fallback;
    if (v is String) return v;
    issue('$key 类型不符，使用默认值');
    return fallback;
  }

  String? nullableString(String key) {
    final v = json[key];
    if (!json.containsKey(key) || v == null) return null;
    if (v is String) return v;
    issue('$key 类型不符，按 null 处理');
    return null;
  }

  int integer(String key, int fallback, {int? min, int? max}) {
    final v = json[key];
    if (v is num) {
      var result = v.toInt();
      if (min != null && result < min) result = min;
      if (max != null && result > max) result = max;
      return result;
    }
    if (!json.containsKey(key) || v == null) {
      issue('$key 缺失，使用默认值');
    } else {
      issue('$key 类型不符，使用默认值');
    }
    return fallback;
  }

  int optionalInt(String key, int fallback, {int? min, int? max}) {
    final v = json[key];
    if (v == null) return fallback;
    if (v is num) {
      var result = v.toInt();
      if (min != null && result < min) result = min;
      if (max != null && result > max) result = max;
      return result;
    }
    issue('$key 类型不符，使用默认值');
    return fallback;
  }

  bool boolean(String key, bool fallback) {
    final v = json[key];
    if (v is bool) return v;
    if (!json.containsKey(key) || v == null) {
      issue('$key 缺失，使用默认值');
    } else {
      issue('$key 类型不符，使用默认值');
    }
    return fallback;
  }

  bool optionalBool(String key, bool fallback) {
    final v = json[key];
    if (v == null) return fallback;
    if (v is bool) return v;
    issue('$key 类型不符，使用默认值');
    return fallback;
  }

  List<dynamic> list(String key, List<dynamic> fallback) {
    final v = json[key];
    if (v is List) return v;
    if (!json.containsKey(key) || v == null) {
      issue('$key 缺失，使用默认值');
    } else {
      issue('$key 类型不符，使用默认值');
    }
    return fallback;
  }

  Map<String, String> stringMap(String key) {
    final v = json[key];
    if (v is Map) {
      final out = <String, String>{};
      v.forEach((k, value) {
        if (k is String && value is String && value.isNotEmpty) {
          out[k] = value;
        } else {
          issue('$key.$k 类型不符，已忽略');
        }
      });
      return out;
    }
    issue('$key 缺失或类型不符，使用空映射');
    return const {};
  }

  Map<String, dynamic> optionalMap(
    String key,
    Map<String, dynamic> fallback,
  ) {
    final v = json[key];
    if (v is Map<String, dynamic>) return v;
    if (v is Map) return v.map((k, value) => MapEntry(k.toString(), value));
    if (!json.containsKey(key) || v == null) {
      issue('$key 缺失，使用默认值');
    } else {
      issue('$key 类型不符，使用默认值');
    }
    return fallback;
  }

  List<int> optionalIntList(String key) {
    final v = json[key];
    if (v == null) return const [];
    if (v is List) {
      final out = <int>[];
      for (final item in v) {
        if (item is num) {
          out.add(item.toInt());
        } else {
          issue('$key 含非数字项，按空列表处理');
          return const [];
        }
      }
      return out;
    }
    issue('$key 类型不符，按空列表处理');
    return const [];
  }
}
