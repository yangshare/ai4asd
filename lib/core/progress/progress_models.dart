import '../../content/models/word.dart';
import '../record/mastery_evaluator.dart';

/// 曲线上的一个点：日期（YYYY-MM-DD）+ 数值。
class DailyPoint {
  const DailyPoint({required this.day, required this.value});

  final String day;
  final double value;
}

/// 本周三个数字（滚动 7 天：today-6 ~ today，规格 §3.2）。
class WeeklySummary {
  const WeeklySummary({
    required this.newlyMastered,
    required this.spontaneousCount,
    required this.completedDays,
  });

  /// 窗口内新掌握的词数（窗口开始前不是 mastered、今天结束时是 mastered）。
  final int newlyMastered;

  /// 窗口内主动表达次数（mand 且 P）。
  final int spontaneousCount;

  /// 窗口内完成的天数（DayCompletion.isComplete）。
  final int completedDays;
}

/// 单个词的进步视图（规格 §3.4）。
class WordProgress {
  const WordProgress({
    required this.word,
    required this.categoryName,
    required this.status,
    required this.stuck,
    required this.disabled,
  });

  final Word word;
  final String categoryName;
  final WordStatus status;

  /// 最近 3 条 say 事件全为 E/F 且当前状态为 learning。
  final bool stuck;

  final bool disabled;
}

/// 进步页一次聚合的完整结果。
class ProgressSnapshot {
  const ProgressSnapshot({
    required this.today,
    required this.summary,
    required this.sayRateSeries,
    required this.masterySeries,
    required this.words,
    required this.newlyMasteredWords,
    required this.stuckWords,
  });

  final String today;
  final WeeklySummary summary;
  final List<DailyPoint> sayRateSeries;
  final List<DailyPoint> masterySeries;
  final List<WordProgress> words;
  final List<Word> newlyMasteredWords;
  final List<Word> stuckWords;
}
