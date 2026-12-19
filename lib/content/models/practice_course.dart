import 'training_round.dart';
import 'word.dart';

/// 练习课程（领域 1/2/3 的课程网格项，规格 2026-12-19-practice-courses-design §4.2）。
///
/// `wordIds` 按显示顺序引用现有词库或课程专属词条；
/// `icon` 为课程图标资产路径（取本课程某张卡片图）。
class PracticeCourse {
  const PracticeCourse({
    required this.courseId,
    required this.domainId,
    required this.name,
    required this.icon,
    required this.wordIds,
    this.template = '',
  });

  final String courseId;
  final int domainId;
  final String name;
  final String icon;
  final List<String> wordIds;

  /// 逻辑题课程模板键（词汇课程缺省空串）。
  final String template;

  factory PracticeCourse.fromJson(
    Map<String, dynamic> json, {
    required int domainId,
  }) {
    return PracticeCourse(
      courseId: json['courseId']?.toString() ?? '',
      domainId: (json['domainId'] as num?)?.toInt() ?? domainId,
      name: json['name']?.toString() ?? '',
      icon: json['icon']?.toString() ?? '',
      template: json['template']?.toString() ?? '',
      wordIds: (json['wordIds'] as List<dynamic>? ?? const [])
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList(),
    );
  }
}

/// 课程目录：按领域分组的课程 + 课程专属新词字典。
class CourseCatalog {
  const CourseCatalog({
    required this.coursesByDomain,
    required this.words,
    this.logicRounds = const {},
  });

  final Map<int, List<PracticeCourse>> coursesByDomain;

  /// 课程专属词条（现有 8 类词库之外的词）。
  final Map<String, Word> words;

  /// 逻辑题池：courseId → 训练回合列表（logic.json，可缺省）。
  final Map<String, List<TrainingRound>> logicRounds;

  List<TrainingRound> logicRoundsOf(String courseId) =>
      logicRounds[courseId] ?? const [];

  List<PracticeCourse> ofDomain(int domainId) =>
      coursesByDomain[domainId] ?? const [];

  PracticeCourse? findCourse(int domainId, String courseId) {
    for (final course in ofDomain(domainId)) {
      if (course.courseId == courseId) return course;
    }
    return null;
  }

  Word? wordById(String wordId) => words[wordId];
}
