import '../../content/models/word.dart';
import '../plan/day_utils.dart';
import '../record/practice_event.dart';
import '../speech/prompt_level.dart';
import 'progress_models.dart';

/// 一次规则版周报所需的全部事实（与 UI 无关，可测）。
class WeeklyReportInput {
  const WeeklyReportInput({
    required this.hasAnyEvent,
    required this.completedDays,
    required this.newMasteredCount,
    this.topCategoryName,
    required this.topMasteredWordNames,
    required this.mostActiveCategoryName,
    required this.stuckWordNames,
    required this.mandPCount,
    required this.mandTotal,
    this.previousSayRate,
  });

  /// 窗口（today-6 ~ today）内是否有任意记录。
  final bool hasAnyEvent;

  /// 窗口内完成的天数（[ProgressSnapshot.summary] 口径）。
  final int completedDays;

  /// 窗口内新掌握的词数。
  final int newMasteredCount;

  /// 新掌握词最多的类别名；没有新掌握词时为 null。
  final String? topCategoryName;

  /// 新掌握词名（最多 2 个，按词库顺序）。
  final List<String> topMasteredWordNames;

  /// 窗口内 say/instruction 事件最多的类别名。
  final String mostActiveCategoryName;

  /// 卡住词名（最多 2 个，按 [ProgressSnapshot.stuckWords] 顺序）。
  final List<String> stuckWordNames;

  /// 窗口内 mand 事件中主动表达（P）的次数与总数。
  final int mandPCount;
  final int mandTotal;

  /// 前一周（today-13 ~ today-7）的主动说出率；无 mand 事件时为 null。
  final double? previousSayRate;
}

/// 周报生成接口：本期为固定模板，后续可替换为大模型实现。
abstract class ReportWriter {
  String write(WeeklyReportInput input);
}

/// 规则版周报（规格 §3.5）：固定模板、可测。
class RuleBasedReportWriter implements ReportWriter {
  const RuleBasedReportWriter();

  @override
  String write(WeeklyReportInput input) {
    if (!input.hasAnyEvent) {
      return '这周还没有训练记录，先完成一次今日计划吧。';
    }
    final sentences = <String>[
      '这周完成 ${input.completedDays} 天训练，新掌握 ${input.newMasteredCount} 个词。',
    ];
    if (input.newMasteredCount > 0) {
      final names = input.topMasteredWordNames.take(2).join('、');
      // topCategoryName 在 newMasteredCount > 0 时总由 build 提供；
      // 缺失时退回最活跃类别，避免把 null 拼进文案。
      final category = input.topCategoryName ?? input.mostActiveCategoryName;
      sentences.add('进步最快的是$category，$names已不用提示。');
    } else {
      sentences.add('这周还没有新掌握的词，继续在${input.mostActiveCategoryName}上多练。');
    }
    if (input.stuckWordNames.isNotEmpty) {
      final names = input.stuckWordNames.take(2).join('」「');
      sentences.add('「$names」仍依赖提示，建议先示范一次再等待。');
    }
    if (input.mandTotal > 0) {
      final rate = (input.mandPCount * 100 / input.mandTotal).round();
      final buffer = StringBuffer('主动表达 ${input.mandPCount} 次，主动说出率 $rate%');
      final previous = input.previousSayRate;
      if (previous != null) {
        final delta = rate - (previous * 100).round();
        buffer.write('，比前一周${delta >= 0 ? '高' : '低'} ${delta.abs()} 个百分点');
      }
      buffer.write('。');
      sentences.add(buffer.toString());
    }
    return sentences.join(' ');
  }
}

/// 从进度快照与原始事件构造周报输入（规格 §3.5）。
WeeklyReportInput buildWeeklyReportInput({
  required String today,
  required WordBank bank,
  required ProgressSnapshot snapshot,
  required List<PracticeEvent> events,
}) {
  final start = shiftDay(today, -6);
  final window = [
    for (final e in events)
      if (_inWindow(e.day, start, today)) e,
  ];

  var mandPCount = 0;
  var mandTotal = 0;
  for (final e in window) {
    if (e.taskType != 'mand') continue;
    mandTotal++;
    if (e.promptLevel == PromptLevel.p) mandPCount++;
  }

  final prevStart = shiftDay(today, -13);
  final prevEnd = shiftDay(today, -7);
  var prevPCount = 0;
  var prevTotal = 0;
  for (final e in events) {
    if (e.taskType != 'mand') continue;
    if (!_inWindow(e.day, prevStart, prevEnd)) continue;
    prevTotal++;
    if (e.promptLevel == PromptLevel.p) prevPCount++;
  }

  final newlyMastered = snapshot.newlyMasteredWords;
  return WeeklyReportInput(
    hasAnyEvent: window.isNotEmpty,
    completedDays: snapshot.summary.completedDays,
    newMasteredCount: newlyMastered.length,
    topCategoryName: _topCategoryName(newlyMastered, bank),
    topMasteredWordNames: [for (final w in newlyMastered.take(2)) w.name],
    mostActiveCategoryName: _mostActiveCategoryName(window, bank),
    stuckWordNames: [for (final w in snapshot.stuckWords.take(2)) w.name],
    mandPCount: mandPCount,
    mandTotal: mandTotal,
    previousSayRate: prevTotal == 0 ? null : prevPCount / prevTotal,
  );
}

bool _inWindow(String day, String start, String end) =>
    day.compareTo(start) >= 0 && day.compareTo(end) <= 0;

/// 新掌握词按 `categoryId` 分组后数量最多的类别名；并列按词库顺序。
String? _topCategoryName(List<Word> words, WordBank bank) {
  if (words.isEmpty) return null;
  final counts = <String, int>{};
  for (final word in words) {
    counts[word.categoryId] = (counts[word.categoryId] ?? 0) + 1;
  }
  final known = <String>{};
  String? bestId;
  var bestCount = 0;
  for (final category in bank.categories) {
    known.add(category.categoryId);
    final count = counts[category.categoryId] ?? 0;
    if (count > bestCount) {
      bestCount = count;
      bestId = category.categoryId;
    }
  }
  // 词库外的 categoryId 无顺序可依，只在数量严格更多时胜出。
  for (final entry in counts.entries) {
    if (known.contains(entry.key)) continue;
    if (entry.value > bestCount) {
      bestCount = entry.value;
      bestId = entry.key;
    }
  }
  final id = bestId;
  if (id == null) return null;
  for (final category in bank.categories) {
    if (category.categoryId == id) return category.name;
  }
  return id;
}

/// 窗口内 say/instruction 事件目标词所属类别中计数最多者；并列或没有事件时
/// 取词库第一个类别。
String _mostActiveCategoryName(List<PracticeEvent> window, WordBank bank) {
  final categoryOf = <String, String>{
    for (final category in bank.categories)
      for (final word in category.words) word.wordId: category.categoryId,
  };
  final counts = <String, int>{};
  for (final e in window) {
    if (e.taskType != 'say' && e.taskType != 'instruction') continue;
    final categoryId = categoryOf[e.targetId];
    if (categoryId == null) continue;
    counts[categoryId] = (counts[categoryId] ?? 0) + 1;
  }
  String? bestId;
  var bestCount = 0;
  for (final category in bank.categories) {
    final count = counts[category.categoryId] ?? 0;
    if (count > bestCount) {
      bestCount = count;
      bestId = category.categoryId;
    }
  }
  if (bestId == null) {
    return bank.categories.isEmpty ? '' : bank.categories.first.name;
  }
  for (final category in bank.categories) {
    if (category.categoryId == bestId) return category.name;
  }
  return bestId;
}
