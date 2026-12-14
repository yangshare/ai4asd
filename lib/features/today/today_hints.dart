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
import 'today_controller.dart';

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
  // 今日状态里的提要求进度变化（每轮判定 / 跳过 / 重置）时重算提示。
  // FutureProvider 会一直缓存首次结果：若不在这里绑定，常规任务卡流程
  // 走完提要求后饱和提示永远不会出现（只有提示横幅自身的点击/关闭
  // 才会触发 invalidate）。select 只取这两个值，认一认与听指令的进度
  // 变化不会带来多余重算。
  ref.watch(todayProvider.select((s) {
    final v = s.value;
    return (v?.mandLog.length ?? 0, v?.mand.skipped ?? false);
  }));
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
