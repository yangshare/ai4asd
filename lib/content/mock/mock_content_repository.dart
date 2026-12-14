import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../content_repository.dart';
import '../models/course_models.dart';
import '../models/course_round_set.dart';
import '../models/training_round.dart';

/// 样例课（`assets/content/courses/<courseId>.json`）数据形状。
class MockCourseData {
  const MockCourseData({
    required this.courseId,
    required this.categoryId,
    required this.name,
    required this.words,
    required this.roundTemplates,
    required this.questionPattern,
  });

  final String courseId;
  final String categoryId;
  final String name;
  final List<String> words;
  final List<String> roundTemplates;
  final String questionPattern;

  factory MockCourseData.fromJson(Map<String, dynamic> json) => MockCourseData(
        courseId: json['courseId']?.toString() ?? '',
        categoryId: json['categoryId']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        words: (json['words'] as List<dynamic>? ?? const [])
            .map((w) => w.toString())
            .toList(),
        roundTemplates: (json['roundTemplates'] as List<dynamic>? ?? const [])
            .map((t) => t.toString())
            .toList(),
        questionPattern:
            json['questionPattern']?.toString() ?? '哪个是{word}？',
      );
}

/// 由词表生成「与 getroundres 响应同形」的回合 map。
///
/// 关键约定：产出的是**原始 map**，走与远端实现完全相同的
/// TrainingRound.fromJson 解析路径——保证 mock/remote 同构性
/// 与解析代码覆盖率。
class MockRoundFactory {
  MockRoundFactory._();

  static const int dragGroupSize = 3;

  /// 为每个单词生成一个回合（每种模板一组），候选卡带全词表干扰项，
  /// 最终候选数由 SessionAssembler 按 cardCount 采样。
  static List<Map<String, dynamic>> generateRounds(MockCourseData course) {
    final rounds = <Map<String, dynamic>>[];
    final words = course.words;
    if (words.isEmpty) return rounds;

    for (final template in course.roundTemplates) {
      switch (template) {
        case 'tapSelect':
        case 'listenTap':
          for (final word in words) {
            rounds.add(_choiceRound(course, word, template, words));
          }
          break;
        case 'dragDrop':
          for (var i = 0; i + dragGroupSize <= words.length;
              i += dragGroupSize) {
            final group = words.sublist(i, i + dragGroupSize);
            rounds.add(_dragRound(group));
          }
          break;
        default:
          // 未识别模板：跳过。
          break;
      }
    }
    return rounds;
  }

  /// 点选/听音点图回合 map：题干 + 全词表候选卡（正确卡标记 isCorrect）。
  static Map<String, dynamic> _choiceRound(
      MockCourseData course, String word, String template, List<String> words) {
    final isListen = template == 'listenTap';
    return <String, dynamic>{
      'templateKey': template,
      'contentKey': word,
      'questionString': course.questionPattern.replaceAll('{word}', word),
      // 听音点图：题干语音 = 该词（音频素材未到位 → null → 静默降级）。
      'questionAudio': isListen ? null : word,
      'questionCards': [
        for (final w in words)
          {
            'label': w,
            'isCorrect': w == word,
            // 卡面图/音未到位：置空走占位与静默降级。
            'url': null,
            'audio': null,
          },
      ],
      'answerString': word,
      'answerType': 'stringEqual',
    };
  }

  /// 拖拽配对回合 map：3 张拖卡对 3 个命名目标槽（label 相等判定）。
  static Map<String, dynamic> _dragRound(List<String> group) {
    return <String, dynamic>{
      'templateKey': 'dragDrop',
      'contentKey': group.join('|'),
      'questionString': '把下面的蔬菜拖到对应的篮子里',
      'questionAudio': null,
      'questionCards': [
        for (final w in group)
          {'label': w, 'isCorrect': true, 'url': null, 'audio': null},
      ],
      'destCards': [
        for (final w in group)
          {'label': w, 'isCorrect': true, 'url': null, 'audio': null},
      ],
      'answerType': 'region',
    };
  }
}

/// Mock 内容仓库：读 assets 打包 JSON。
///
/// 服务端就位后切换 remote 实现只改 main.dart 的 override 一处。
class MockContentRepository implements ContentRepository {
  const MockContentRepository();

  @override
  Future<CatalogBundle> loadCatalog() async {
    final raw = await rootBundle.loadString('assets/content/catalog.json');
    return CatalogBundle.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  @override
  Future<CourseRoundSet> loadCourse(String courseId) async {
    final raw =
        await rootBundle.loadString('assets/content/courses/$courseId.json');
    final course =
        MockCourseData.fromJson(jsonDecode(raw) as Map<String, dynamic>);

    // 产出与 getroundres 响应同形的 map → 与远端共用同一条解析路径。
    final roundMaps = MockRoundFactory.generateRounds(course);
    final rounds =
        roundMaps.map(TrainingRound.fromJson).toList();

    return CourseRoundSet(
      courseId: course.courseId,
      categoryId: course.categoryId,
      schemaVersion: 1,
      roundPool: rounds,
      extra: {'source': 'mock', 'courseName': course.name},
    );
  }

  @override
  Future<SceneResource?> loadScene(String categoryId, String courseId) async =>
      null;
}
