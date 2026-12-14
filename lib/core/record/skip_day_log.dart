import 'dart:convert';

import '../plan/day_utils.dart';

/// 提要求跳过日记录（`mand.skipDays`）。
///
/// 内容为日期字符串（YYYY-MM-DD）的 JSON 数组，只保留近 30 天。
/// 该键只服务「连续跳过」饱和判断，不进入 [PracticeEvent]，
/// 不改变提要求整任务跳过不写事件的语义（规格 step3 §4）。

/// 解析跳过日列表：空串或 JSON 解析失败返回 `const []`，过滤非字符串项。
List<String> decodeSkipDays(String raw) {
  if (raw.isEmpty) return const [];
  try {
    final json = jsonDecode(raw);
    if (json is! List) return const [];
    return json.whereType<String>().toList();
  } catch (_) {
    return const [];
  }
}

String encodeSkipDays(Iterable<String> days) => jsonEncode(days.toList());

/// 追加一天：先去重，再只保留 [day] 往前 `keepDays` 天（含当天），升序排序。
List<String> addSkipDay(List<String> days, String day, {int keepDays = 30}) {
  final cutoff = shiftDay(day, -(keepDays - 1));
  final next = removeSkipDay(days, day)..add(day);
  final kept = next.where((d) => d.compareTo(cutoff) >= 0).toList()..sort();
  return kept;
}

List<String> removeSkipDay(List<String> days, String day) =>
    days.where((d) => d != day).toList();
