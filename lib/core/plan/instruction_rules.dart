import '../record/practice_event.dart';
import '../speech/prompt_level.dart';
import 'day_utils.dart';
import 'plan_models.dart';

/// 听指令升级/回退（规格 §6.5）：纯函数、无 IO。
///
/// - 升级：current == 1，且从昨天往前连续 3 个自然日每天都有听指令记录、
///   且每天全部为 P → 返回 2；
/// - 回退：current == 2，且同样连续 3 个自然日每天都有记录、且每天至少
///   出现 1 个 F → 返回 1；
/// - 其余情况（无记录、断档、混入 E/F 等）返回 [current]。
int nextInstructionSteps({
  required int current,
  required List<PracticeEvent> recent,
  required String day,
}) {
  final days = [
    shiftDay(day, -1),
    shiftDay(day, -2),
    shiftDay(day, -3),
  ];
  final byDay = <String, List<PracticeEvent>>{};
  for (final event in recent) {
    if (event.taskType != TaskType.instruction.name) continue;
    byDay.putIfAbsent(event.day, () => []).add(event);
  }
  // 断档（任一天没有听指令记录）不触发变化。
  if (days.any((d) => (byDay[d] ?? const []).isEmpty)) return current;

  if (current == 1) {
    final allP = days.every(
      (d) => byDay[d]!.every((e) => e.promptLevel == PromptLevel.p),
    );
    return allP ? 2 : 1;
  }
  if (current == 2) {
    final allDaysHaveF = days.every(
      (d) => byDay[d]!.any((e) => e.promptLevel == PromptLevel.f),
    );
    return allDaysHaveF ? 1 : 2;
  }
  return current;
}
