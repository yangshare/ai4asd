import '../plan/day_utils.dart';
import '../plan/reinforcers.dart';
import 'practice_event.dart';

/// 饱和提示类型（规格 step3 §4）。
enum SaturationKind { skipped, overused }

/// 一条饱和提示；连续跳过时 [reinforcer] 为 null。
class SaturationAdvice {
  const SaturationAdvice({required this.kind, this.reinforcer});

  final SaturationKind kind;
  final Reinforcer? reinforcer;

  String get message {
    switch (kind) {
      case SaturationKind.skipped:
        return '提要求已连续跳过 3 天，换个强化物或先准备实物';
      case SaturationKind.overused:
        final name = reinforcer?.name ?? '强化物';
        return '「$name」已连续 3 天使用，换一个试试';
    }
  }
}

/// 判断最近 3 个自然日（今天、昨天、前天）是否出现饱和。
///
/// 优先级：连续跳过 > 连续使用；同一天最多返回一条。
/// 只计 `day <= today` 的事件与跳过日。
SaturationAdvice? detectSaturation({
  required String today,
  required List<PracticeEvent> events,
  required List<String> skipDays,
  required List<Reinforcer> reinforcers,
}) {
  final recentDays = [
    today,
    shiftDay(today, -1),
    shiftDay(today, -2),
  ];
  final skipSet = skipDays
      .where((d) => d.compareTo(today) <= 0)
      .toSet();
  if (recentDays.every(skipSet.contains)) {
    return const SaturationAdvice(kind: SaturationKind.skipped);
  }

  final mandEvents = events.where(
    (e) => e.day.compareTo(today) <= 0 && e.taskType == 'mand',
  );
  for (final reinforcer in reinforcers) {
    final usedEveryDay = recentDays.every(
      (day) => mandEvents.any(
        (e) => e.day == day && e.targetId == reinforcer.id,
      ),
    );
    if (usedEveryDay) {
      return SaturationAdvice(
        kind: SaturationKind.overused,
        reinforcer: reinforcer,
      );
    }
  }
  return null;
}
