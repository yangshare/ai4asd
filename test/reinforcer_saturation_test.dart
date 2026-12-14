import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/core/plan/reinforcers.dart';
import 'package:ai4asd/core/record/practice_event.dart';
import 'package:ai4asd/core/record/reinforcer_saturation.dart';
import 'package:ai4asd/core/record/skip_day_log.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';

PracticeEvent _mand(String day, String id) => PracticeEvent(
      ts: '${day}T10:00:00.000',
      day: day,
      taskType: 'mand',
      targetId: id,
      promptLevel: PromptLevel.p,
      reinforcerId: id,
    );

void main() {
  test('同一强化物连续 3 天使用 → 建议更换', () {
    final advice = detectSaturation(
      today: '2026-12-13',
      events: [
        _mand('2026-12-11', 'r_biscuit'),
        _mand('2026-12-12', 'r_biscuit'),
        _mand('2026-12-13', 'r_biscuit'),
      ],
      skipDays: const [],
      reinforcers: defaultReinforcers,
    );
    expect(advice?.kind, SaturationKind.overused);
    expect(advice?.message, '「饼干」已连续 3 天使用，换一个试试');
  });

  test('断一天不算连续', () {
    final advice = detectSaturation(
      today: '2026-12-13',
      events: [
        _mand('2026-12-11', 'r_biscuit'),
        _mand('2026-12-13', 'r_biscuit'),
      ],
      skipDays: const [],
      reinforcers: defaultReinforcers,
    );
    expect(advice, isNull);
  });

  test('连续跳过优先于连续使用', () {
    final advice = detectSaturation(
      today: '2026-12-13',
      events: [
        _mand('2026-12-11', 'r_biscuit'),
        _mand('2026-12-12', 'r_biscuit'),
        _mand('2026-12-13', 'r_biscuit'),
      ],
      skipDays: const ['2026-12-11', '2026-12-12', '2026-12-13'],
      reinforcers: defaultReinforcers,
    );
    expect(advice?.kind, SaturationKind.skipped);
    expect(advice?.message, '提要求已连续跳过 3 天，换个强化物或先准备实物');
  });

  test('addSkipDay 去重并只保留近 30 天', () {
    final days = addSkipDay(['2026-10-01', '2026-12-12'], '2026-12-12');
    expect(days.where((d) => d == '2026-12-12').length, 1);
    expect(days, isNot(contains('2026-10-01')));
  });
}
