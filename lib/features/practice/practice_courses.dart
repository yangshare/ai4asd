import '../../content/models/practice_course.dart';
import '../../content/models/word.dart';
import 'practice_domain.dart';

/// 课程 + 词库 + 课程专属词 → WordCategory（规格 2026-12-19-practice-courses-design §4.3）。
///
/// 按 `course.wordIds` 顺序解析（现有词库优先，其次课程专属词），未知 wordId 跳过；
/// `categoryId = courseId`、`name = 课程名`；停用覆盖复用 [applyDisabled] 归一化。
WordCategory resolvePracticeCourse({
  required PracticeCourse course,
  required CourseCatalog catalog,
  required WordBank bank,
  required Set<String> disabledIds,
}) {
  final words = <Word>[];
  for (final wordId in course.wordIds) {
    final source = bank.byId(wordId) ?? catalog.wordById(wordId);
    if (source == null) continue;
    words.add(Word(
      wordId: source.wordId,
      name: source.name,
      categoryId: course.courseId,
      aliases: source.aliases,
      confusables: source.confusables,
      image: source.image,
      audio: source.audio,
      tier: source.tier,
      disabled: source.disabled,
    ));
  }
  final category = WordCategory(
    categoryId: course.courseId,
    name: course.name,
    words: words,
  );
  return applyDisabled(WordBank([category]), disabledIds).categories.first;
}

/// 统一解析当前练习主题：领域 1/2/3 走课程目录，领域 6 走词库类别；
/// 非法 / 不存在返回 null。
WordCategory? resolvePracticeTopic({
  required PracticeDomain domain,
  required String topicId,
  required WordBank bank,
  required CourseCatalog? catalog,
  required Set<String> disabledIds,
}) {
  if (domain.usesCourses) {
    if (catalog == null) return null;
    final course = catalog.findCourse(domain.id, topicId);
    if (course == null) return null;
    return resolvePracticeCourse(
      course: course,
      catalog: catalog,
      bank: bank,
      disabledIds: disabledIds,
    );
  }
  final applied = applyDisabled(bank, disabledIds);
  for (final category in applied.categories) {
    if (category.categoryId == topicId) return category;
  }
  return null;
}
