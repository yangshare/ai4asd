import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../content/word_bank_repository.dart';
import '../../core/clock.dart';
import '../../core/eval/eval_models.dart';
import '../../core/eval/eval_store.dart';
import '../../core/plan/day_utils.dart';
import '../../core/plan/plan_models.dart';
import '../../core/progress/progress_aggregator.dart';
import '../../core/progress/progress_models.dart';
import '../../core/progress/weekly_report.dart';
import '../../core/record/record_store.dart';
import '../../core/storage/prefs_service.dart';
import '../../core/storage/storage_keys.dart';

/// 进步页一次加载的全部数据（快照 + 周报 + 评估历史）。
class ProgressData {
  const ProgressData({
    required this.snapshot,
    required this.report,
    required this.evalHistory,
    required this.hasRecords,
  });

  final ProgressSnapshot snapshot;

  /// `RuleBasedReportWriter` 生成的一段话（实时生成，不存档）。
  final String report;

  final List<EvalResult> evalHistory;

  /// 是否有任何训练记录（进步页图表空态判断用）。
  final bool hasRecords;
}

/// 进步页数据：按需全量加载记录（规格 §9.2 调整）。
///
/// autoDispose：离开进步页即释放缓存，下次进入重新加载。否则训练记录、
/// 词库停用/已会、评估历史变化后，返回进步页仍会看到离开前的旧快照。
final progressProvider = FutureProvider.autoDispose<ProgressData>((ref) async {
  final now = ref.read(nowProvider)();
  final today = dayString(now);
  final rawBank = await ref.watch(wordBankProvider.future);
  final prefs = ref.read(sharedPrefsProvider);
  final seeded = prefs.getStringList(StorageKeys.seedMasteredWords).toSet();
  final disabled = prefs.getStringList(StorageKeys.wordsDisabled).toSet();
  final events = await ref.read(recordStoreProvider).loadAll();
  final completions = decodeDayCompletions(
    prefs.getString(StorageKeys.todayCompletions),
  );
  final snapshot = ProgressAggregator.snapshot(
    today: today,
    bank: rawBank,
    events: events,
    completions: completions,
    seededWordIds: seeded,
    disabledWordIds: disabled,
  );
  final report = const RuleBasedReportWriter().write(
    buildWeeklyReportInput(
      today: today,
      bank: rawBank,
      snapshot: snapshot,
      events: events,
    ),
  );
  final evals = await ref.read(evalStoreProvider).loadAll();
  return ProgressData(
    snapshot: snapshot,
    report: report,
    evalHistory: evals,
    hasRecords: events.isNotEmpty,
  );
});
