import '../../content/models/word.dart';
import '../plan/day_utils.dart';
import '../plan/plan_models.dart';
import '../record/mastery_evaluator.dart';
import '../record/practice_event.dart';
import '../speech/prompt_level.dart';
import 'progress_models.dart';

/// 进步数据聚合（纯函数，规格 §3）。
///
/// 口径：
/// - 日期一律本地 `YYYY-MM-DD`；
/// - 统计只使用 `day <= today` 的事件，未来日期不参与；
/// - 停用词不参与统计，但仍出现在 [wordProgress] 中并标记 `disabled`；
/// - 引导期勾选的「已会」词以已掌握为初值。
class ProgressAggregator {
  ProgressAggregator._();

  /// 一次聚合进步页所需的全部数据。
  static ProgressSnapshot snapshot({
    required String today,
    required WordBank bank,
    required List<PracticeEvent> events,
    required List<DayCompletion> completions,
    required Set<String> seededWordIds,
    required Set<String> disabledWordIds,
  }) {
    final newlyMastered = newlyMasteredWords(
      today: today,
      bank: bank,
      events: events,
      seededWordIds: seededWordIds,
      disabledWordIds: disabledWordIds,
    );
    final words = wordProgress(
      today: today,
      bank: bank,
      events: events,
      seededWordIds: seededWordIds,
      disabledWordIds: disabledWordIds,
    );
    return ProgressSnapshot(
      today: today,
      summary: weeklySummary(
        today: today,
        bank: bank,
        events: events,
        completions: completions,
        seededWordIds: seededWordIds,
        disabledWordIds: disabledWordIds,
        newlyMasteredOverride: newlyMastered,
      ),
      sayRateSeries: sayRateSeries(today: today, events: events),
      masterySeries: masterySeries(
        today: today,
        bank: bank,
        events: events,
        seededWordIds: seededWordIds,
        disabledWordIds: disabledWordIds,
      ),
      words: words,
      newlyMasteredWords: newlyMastered,
      stuckWords: stuckWords(
        today: today,
        bank: bank,
        events: events,
        seededWordIds: seededWordIds,
        disabledWordIds: disabledWordIds,
        progressOverride: words,
      ),
    );
  }

  /// 本周三个数字：滚动窗口 `[today-6, today]`。
  static WeeklySummary weeklySummary({
    required String today,
    required WordBank bank,
    required List<PracticeEvent> events,
    required List<DayCompletion> completions,
    required Set<String> seededWordIds,
    required Set<String> disabledWordIds,
    List<Word>? newlyMasteredOverride,
  }) {
    final start = shiftDay(today, -6);
    final visible = _visible(events, today);
    final inWindow = visible.where((e) => _inWindow(e.day, start, today));
    final spontaneousCount = inWindow
        .where((e) => e.taskType == 'mand' && e.promptLevel == PromptLevel.p)
        .length;
    final completedDays = completions
        .where((c) => _inWindow(c.day, start, today) && c.isComplete)
        .length;
    return WeeklySummary(
      // snapshot 已算过一份，传入时直接复用，避免重复计算。
      newlyMastered: (newlyMasteredOverride ??
              newlyMasteredWords(
                today: today,
                bank: bank,
                events: events,
                seededWordIds: seededWordIds,
                disabledWordIds: disabledWordIds,
              ))
          .length,
      spontaneousCount: spontaneousCount,
      completedDays: completedDays,
    );
  }

  /// 主动说出率（近 [days] 天）：逐日 `P 数 / mand 总数`。
  ///
  /// 没有 mand 事件的日子不产生点（规格 §3.3）。
  static List<DailyPoint> sayRateSeries({
    required String today,
    required List<PracticeEvent> events,
    int days = 30,
  }) {
    if (days <= 0) return const [];
    final dayList = _days(today, days);
    final start = dayList.first;
    final byDay = <String, List<PracticeEvent>>{};
    for (final e in events) {
      if (e.taskType != 'mand') continue;
      if (e.day.compareTo(start) < 0 || e.day.compareTo(today) > 0) continue;
      byDay.putIfAbsent(e.day, () => []).add(e);
    }
    final points = <DailyPoint>[];
    for (final day in dayList) {
      final list = byDay[day];
      if (list == null || list.isEmpty) continue;
      final pCount = list.where((e) => e.promptLevel == PromptLevel.p).length;
      points.add(DailyPoint(day: day, value: pCount / list.length));
    }
    return points;
  }

  /// 累计掌握词数（近 [days] 天）：每天用「该日及以前」的事件推导状态，
  /// 统计未停用词中 mastered 的数量；总是返回 [days] 个点。
  static List<DailyPoint> masterySeries({
    required String today,
    required WordBank bank,
    required List<PracticeEvent> events,
    required Set<String> seededWordIds,
    required Set<String> disabledWordIds,
    int days = 30,
  }) {
    if (days <= 0) return const [];
    final words = _activeWords(bank, disabledWordIds);
    final visible = _visible(events, today);
    final points = <DailyPoint>[];
    for (final day in _days(today, days)) {
      final upTo = visible.where((e) => e.day.compareTo(day) <= 0).toList();
      final statuses = MasteryEvaluator.evaluateAll(words, upTo, seededWordIds);
      final mastered = statuses.values
          .where((s) => s == WordStatus.mastered)
          .length;
      points.add(DailyPoint(day: day, value: mastered.toDouble()));
    }
    return points;
  }

  /// 每个词的当前状态与卡住标记；停用词也返回，仅标记 `disabled`，
  /// 且不计为卡住（停用词不参与统计）。
  static List<WordProgress> wordProgress({
    required String today,
    required WordBank bank,
    required List<PracticeEvent> events,
    required Set<String> seededWordIds,
    required Set<String> disabledWordIds,
  }) {
    final activeBank = applyDisabled(bank, disabledWordIds);
    final visible = _visible(events, today);
    final statuses = MasteryEvaluator.evaluateAll(
      activeBank.words,
      visible,
      seededWordIds,
    );
    final categoryNames = <String, String>{
      for (final category in activeBank.categories)
        for (final word in category.words) word.wordId: category.name,
    };
    final sayByWord = <String, List<PracticeEvent>>{};
    for (final e in visible) {
      if (e.taskType != 'say') continue;
      sayByWord.putIfAbsent(e.targetId, () => []).add(e);
    }
    return [
      for (final word in activeBank.words)
        WordProgress(
          word: word,
          categoryName: categoryNames[word.wordId] ?? word.categoryId,
          status: statuses[word.wordId] ?? WordStatus.unlearned,
          stuck:
              !word.disabled &&
              _isStuck(
                statuses[word.wordId] ?? WordStatus.unlearned,
                sayByWord[word.wordId],
              ),
          disabled: word.disabled,
        ),
    ];
  }

  /// 本周新掌握的词，按词库类别顺序输出，只含未停用词。
  static List<Word> newlyMasteredWords({
    required String today,
    required WordBank bank,
    required List<PracticeEvent> events,
    required Set<String> seededWordIds,
    required Set<String> disabledWordIds,
  }) {
    final start = shiftDay(today, -6);
    final visible = _visible(events, today);
    final beforeStart = visible
        .where((e) => e.day.compareTo(start) < 0)
        .toList();
    final activeBank = applyDisabled(bank, disabledWordIds);
    final result = <Word>[];
    for (final category in activeBank.categories) {
      for (final word in category.words) {
        if (word.disabled) continue;
        final seeded = seededWordIds.contains(word.wordId);
        final beforeStatus = MasteryEvaluator.evaluate(
          word.wordId,
          beforeStart,
          seeded: seeded,
        );
        final endStatus = MasteryEvaluator.evaluate(
          word.wordId,
          visible,
          seeded: seeded,
        );
        if (beforeStatus != WordStatus.mastered &&
            endStatus == WordStatus.mastered) {
          result.add(word);
        }
      }
    }
    return result;
  }

  /// 卡住词：`wordProgress` 中 `stuck` 的词，按最近一条非 P 事件的 ts 降序；
  /// ts 解析失败按 0。
  static List<Word> stuckWords({
    required String today,
    required WordBank bank,
    required List<PracticeEvent> events,
    required Set<String> seededWordIds,
    required Set<String> disabledWordIds,
    List<WordProgress>? progressOverride,
  }) {
    // snapshot 已算过一份 wordProgress，传入时直接复用。
    final progress =
        progressOverride ??
        wordProgress(
          today: today,
          bank: bank,
          events: events,
          seededWordIds: seededWordIds,
          disabledWordIds: disabledWordIds,
        );
    final index = <String, int>{
      for (var i = 0; i < progress.length; i++) progress[i].word.wordId: i,
    };
    final lastNonP = <String, int>{};
    for (final e in events) {
      if (e.taskType != 'say' || e.promptLevel == PromptLevel.p) continue;
      if (e.day.compareTo(today) > 0) continue;
      final epoch = _epoch(e.ts);
      final prev = lastNonP[e.targetId];
      if (prev == null || epoch > prev) lastNonP[e.targetId] = epoch;
    }
    final stuck = progress.where((p) => p.stuck).toList()
      ..sort((a, b) {
        final byTs = (lastNonP[b.word.wordId] ?? 0).compareTo(
          lastNonP[a.word.wordId] ?? 0,
        );
        if (byTs != 0) return byTs;
        return (index[a.word.wordId] ?? 0).compareTo(index[b.word.wordId] ?? 0);
      });
    return [for (final p in stuck) p.word];
  }

  static List<PracticeEvent> _visible(
    List<PracticeEvent> events,
    String today,
  ) => events.where((e) => e.day.compareTo(today) <= 0).toList();

  static bool _inWindow(String day, String start, String end) =>
      day.compareTo(start) >= 0 && day.compareTo(end) <= 0;

  /// `[today-(days-1), today]` 的日期串，升序。
  static List<String> _days(String today, int days) {
    final start = parseDay(shiftDay(today, -(days - 1)));
    return [
      for (var i = 0; i < days; i++) dayString(start.add(Duration(days: i))),
    ];
  }

  static List<Word> _activeWords(WordBank bank, Set<String> disabledWordIds) =>
      applyDisabled(
        bank,
        disabledWordIds,
      ).words.where((w) => !w.disabled).toList();

  static bool _isStuck(WordStatus status, List<PracticeEvent>? sayEvents) {
    if (status != WordStatus.learning) return false;
    if (sayEvents == null || sayEvents.length < 3) return false;
    final sorted = [...sayEvents]
      ..sort((a, b) => _epoch(a.ts).compareTo(_epoch(b.ts)));
    return sorted
        .skip(sorted.length - 3)
        .every((e) => e.promptLevel != PromptLevel.p);
  }

  static int _epoch(String ts) =>
      DateTime.tryParse(ts)?.microsecondsSinceEpoch ?? 0;
}
