/// 词条（规格 §7.1）。
class Word {
  const Word({
    required this.wordId,
    required this.name,
    required this.categoryId,
    this.aliases = const [],
    this.image,
    this.audio,
    this.tier = 2,
    this.disabled = false,
  });

  final String wordId;
  final String name;
  final String categoryId;

  /// 孩子的说法（如「饼饼」），二期 ASR 匹配用。
  final List<String> aliases;

  /// 图卡资源（assets 路径或 cards/ 相对路径，缺省走占位图）。
  final String? image;

  /// 词音（一期静默降级，二期接家长录音 / TTS）。
  final String? audio;

  /// 档位：1 单词萌芽 / 2 单词扩展 / 3 短句。
  final int tier;

  /// 临时停用标记（规格 §12：不删数据）。
  final bool disabled;

  factory Word.fromJson(
    Map<String, dynamic> json, {
    required String categoryId,
  }) {
    return Word(
      wordId: json['wordId']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      categoryId: json['categoryId']?.toString() ?? categoryId,
      aliases: (json['aliases'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      image: _str(json['image']),
      audio: _str(json['audio']),
      tier: (json['tier'] as num?)?.toInt() ?? 2,
      disabled: json['disabled'] == true,
    );
  }

  static String? _str(Object? v) {
    final s = v?.toString().trim();
    return (s == null || s.isEmpty) ? null : s;
  }
}

class WordCategory {
  const WordCategory({
    required this.categoryId,
    required this.name,
    required this.words,
  });

  final String categoryId;
  final String name;
  final List<Word> words;

  factory WordCategory.fromJson(Map<String, dynamic> json) {
    final categoryId = json['categoryId']?.toString() ?? '';
    return WordCategory(
      categoryId: categoryId,
      name: json['name']?.toString() ?? categoryId,
      words: (json['words'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map((w) => Word.fromJson(w, categoryId: categoryId))
          .toList(),
    );
  }
}

/// 全部词库（按语义类别分组）。
class WordBank {
  const WordBank(this.categories);

  final List<WordCategory> categories;

  List<Word> get words => [for (final c in categories) ...c.words];

  Word? byId(String wordId) {
    for (final w in words) {
      if (w.wordId == wordId) return w;
    }
    return null;
  }

  List<Word> ofTier(int tier) =>
      words.where((w) => w.tier == tier && !w.disabled).toList();

  List<Word> ofCategory(String categoryId) {
    for (final c in categories) {
      if (c.categoryId == categoryId) return c.words;
    }
    return const [];
  }
}
