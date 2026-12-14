import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/clock.dart';
import '../../core/eval/eval_models.dart';
import '../../core/eval/eval_store.dart';
import '../../core/plan/day_utils.dart';
import '../../core/plan/reinforcers.dart';
import '../../core/record/record_store.dart';
import '../../core/record/reinforcer_saturation.dart';
import '../../core/record/skip_day_log.dart';
import '../../core/storage/prefs_service.dart';
import '../../core/storage/storage_keys.dart';

/// 今日页轻提示类型（规格 step3 §4）：复评到期 / 强化物饱和。
enum TodayHintKind { reeval, saturation }

/// 一条今日页提示；[message] 直接展示在横幅里。
class TodayHint {
  const TodayHint({required this.kind, required this.message});

  final TodayHintKind kind;
  final String message;
}

/// 今日页提示（顺序：复评在前、饱和在后，饱和最多一条）。
///
/// 关闭是「按天」的：当天关掉后当天不再出现，次日重新评估是否提示。
/// 读取失败时上层按空列表兜底，提示永不阻塞任务卡片。
final todayHintsProvider = FutureProvider<List<TodayHint>>((ref) async {
  final prefs = ref.watch(sharedPrefsProvider);
  final today = dayString(ref.watch(nowProvider)());
  final hints = <TodayHint>[];

  // 复评到期（与进步页/评估页同一口径：<= 今天的历史中取最大可解析日）。
  final history = await ref.watch(evalStoreProvider).loadAll();
  if (isEvalDue(today: today, history: history) &&
      prefs.getString(StorageKeys.hintsReevalDismissed) != today) {
    final days = _daysSinceLatestEval(today, history);
    if (days != null) {
      hints.add(TodayHint(
        kind: TodayHintKind.reeval,
        message: '该复评了：距上次评估已 $days 天',
      ));
    }
  }

  // 饱和判断（近 7 天记录足够覆盖「连续 3 天」窗口）。
  final events = await ref.watch(recordStoreProvider).loadRange(
        fromDay: shiftDay(today, -7),
        toDay: today,
      );
  final advice = detectSaturation(
    today: today,
    events: events,
    skipDays: decodeSkipDays(prefs.getString(StorageKeys.mandSkipDays)),
    reinforcers: defaultReinforcers,
  );
  if (advice != null &&
      prefs.getString(StorageKeys.hintsSaturationDismissed) != today) {
    hints.add(TodayHint(
      kind: TodayHintKind.saturation,
      message: advice.message,
    ));
  }

  return hints;
});

/// 按天关闭某类提示：写入当天日期，次日自然失效。
Future<void> dismissTodayHint(
  PrefsService prefs,
  TodayHintKind kind,
  String day,
) {
  final key = switch (kind) {
    TodayHintKind.reeval => StorageKeys.hintsReevalDismissed,
    TodayHintKind.saturation => StorageKeys.hintsSaturationDismissed,
  };
  return prefs.setString(key, day);
}

/// 距最近一次可解析评估的天数；损坏日期跳过（与 [isEvalDue] 口径一致）。
int? _daysSinceLatestEval(String today, List<EvalResult> history) {
  final todayDate = _tryParseDay(today);
  if (todayDate == null) return null;
  DateTime? latest;
  for (final result in history) {
    final day = _tryParseDay(result.day);
    if (day == null) continue;
    if (latest == null || day.isAfter(latest)) latest = day;
  }
  if (latest == null) return null;
  return todayDate.difference(latest).inDays;
}

DateTime? _tryParseDay(String day) {
  final parts = day.split('-');
  if (parts.length != 3) return null;
  try {
    return parseDay(day);
  } on FormatException {
    return null;
  }
}
