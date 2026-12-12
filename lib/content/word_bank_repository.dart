import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models/word.dart';

/// 词库仓库：assets/content/words/index.json 列出全部类别文件。
abstract class WordBankRepository {
  Future<WordBank> load();
}

class AssetWordBankRepository implements WordBankRepository {
  const AssetWordBankRepository();

  @override
  Future<WordBank> load() async {
    final indexRaw =
        await rootBundle.loadString('assets/content/words/index.json');
    final index = jsonDecode(indexRaw) as Map<String, dynamic>;
    final ids = (index['categoryIds'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList();
    final categories = <WordCategory>[];
    for (final id in ids) {
      final raw = await rootBundle.loadString('assets/content/words/$id.json');
      categories.add(
        WordCategory.fromJson(jsonDecode(raw) as Map<String, dynamic>),
      );
    }
    return WordBank(categories);
  }
}

final wordBankRepositoryProvider = Provider<WordBankRepository>(
  (ref) => const AssetWordBankRepository(),
);

final wordBankProvider = FutureProvider<WordBank>(
  (ref) => ref.watch(wordBankRepositoryProvider).load(),
);
