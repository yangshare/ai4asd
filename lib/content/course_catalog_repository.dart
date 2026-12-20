import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models/practice_course.dart';
import 'models/training_round.dart';
import 'models/word.dart';

/// 课程目录仓库：assets/content/courses/{index,1,2,3,words}.json。
abstract class CourseCatalogRepository {
  Future<CourseCatalog> load();
}

class AssetCourseCatalogRepository implements CourseCatalogRepository {
  const AssetCourseCatalogRepository();

  @override
  Future<CourseCatalog> load() async {
    final indexRaw =
        await rootBundle.loadString('assets/content/courses/index.json');
    final index = jsonDecode(indexRaw) as Map<String, dynamic>;
    final domainIds = (index['domainIds'] as List<dynamic>? ?? const [])
        .map((e) => int.tryParse(e.toString()) ?? 0)
        .where((id) => id > 0)
        .toList();

    final coursesByDomain = <int, List<PracticeCourse>>{};
    for (final id in domainIds) {
      final raw =
          await rootBundle.loadString('assets/content/courses/$id.json');
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final domainId = (decoded['domainId'] as num?)?.toInt() ?? id;
      coursesByDomain[domainId] =
          (decoded['courses'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map((json) => PracticeCourse.fromJson(json, domainId: domainId))
              .toList();
    }

    final wordsRaw =
        await rootBundle.loadString('assets/content/courses/words.json');
    final decodedWords = jsonDecode(wordsRaw) as Map<String, dynamic>;
    final words = <String, Word>{};
    for (final raw
        in (decodedWords['words'] as List<dynamic>? ?? const [])) {
      if (raw is! Map<String, dynamic>) continue;
      final word = Word.fromJson(raw, categoryId: 'courses');
      if (word.wordId.isNotEmpty) words[word.wordId] = word;
    }
    final logicRounds = <String, List<TrainingRound>>{};
    final logicContents = <String, List<LogicContent>>{};
    try {
      final logicRaw =
          await rootBundle.loadString('assets/content/courses/logic.json');
      final decodedLogic = jsonDecode(logicRaw) as Map<String, dynamic>;
      for (final entry in (decodedLogic['courses'] as List<dynamic>? ?? const [])) {
        if (entry is! Map<String, dynamic>) continue;
        final courseId = entry['courseId']?.toString() ?? '';
        if (courseId.isEmpty) continue;
        logicRounds[courseId] = [
          for (final round in (entry['rounds'] as List<dynamic>? ?? const []))
            if (round is Map<String, dynamic>) TrainingRound.fromJson(round),
        ];
        final contents = <LogicContent>[];
        for (final raw in (entry['contents'] as List<dynamic>? ?? const [])) {
          if (raw is! Map<String, dynamic>) continue;
          final content = LogicContent.fromJson(raw);
          if (content.id.isEmpty || content.label.isEmpty) continue;
          contents.add(content);
        }
        if (contents.isNotEmpty) logicContents[courseId] = contents;
      }
    } catch (_) {
      // logic.json 尚未生成（或读取失败）：逻辑题池为空，不影响词汇课程。
    }
    return CourseCatalog(
      coursesByDomain: coursesByDomain,
      words: words,
      logicRounds: logicRounds,
      logicContents: logicContents,
    );
  }
}

final courseCatalogRepositoryProvider = Provider<CourseCatalogRepository>(
  (ref) => const AssetCourseCatalogRepository(),
);

final courseCatalogProvider = FutureProvider<CourseCatalog>(
  (ref) => ref.watch(courseCatalogRepositoryProvider).load(),
);
