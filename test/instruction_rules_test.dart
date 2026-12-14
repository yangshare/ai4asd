import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/core/plan/instruction_rules.dart';
import 'package:ai4asd/core/record/practice_event.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';

PracticeEvent _event(String day, PromptLevel level) => PracticeEvent(
      ts: '${day}T10:00:00.000',
      day: day,
      taskType: 'instruction',
      targetId: 'food_0',
      promptLevel: level,
    );

List<PracticeEvent> _threeDays(PromptLevel level) => [
      for (final day in ['2026-12-09', '2026-12-10', '2026-12-11'])
        _event(day, level),
    ];

void main() {
  test('空历史保持 1', () {
    expect(
      nextInstructionSteps(current: 1, recent: const [], day: '2026-12-12'),
      1,
    );
  });

  test('连续 3 天全 P → 升两步', () {
    expect(
      nextInstructionSteps(
        current: 1,
        recent: _threeDays(PromptLevel.p),
        day: '2026-12-12',
      ),
      2,
    );
  });

  test('E 中断升级', () {
    expect(
      nextInstructionSteps(
        current: 1,
        recent: _threeDays(PromptLevel.p)
          ..add(_event('2026-12-11', PromptLevel.e)),
        day: '2026-12-12',
      ),
      1,
    );
  });

  test('F 中断升级', () {
    expect(
      nextInstructionSteps(
        current: 1,
        recent: _threeDays(PromptLevel.p)
          ..add(_event('2026-12-10', PromptLevel.f)),
        day: '2026-12-12',
      ),
      1,
    );
  });

  test('断档（中间缺一天）不升级', () {
    expect(
      nextInstructionSteps(
        current: 1,
        recent: [
          _event('2026-12-09', PromptLevel.p),
          _event('2026-12-11', PromptLevel.p),
        ],
        day: '2026-12-12',
      ),
      1,
    );
  });

  test('当天记录不影响升级判定（只看昨天往前 3 天）', () {
    expect(
      nextInstructionSteps(
        current: 1,
        recent: [
          ..._threeDays(PromptLevel.p),
          _event('2026-12-12', PromptLevel.f),
        ],
        day: '2026-12-12',
      ),
      2,
    );
  });

  test('两步后连续 3 天每天有 F → 回退一步', () {
    expect(
      nextInstructionSteps(
        current: 2,
        recent: [
          _event('2026-12-09', PromptLevel.p),
          _event('2026-12-09', PromptLevel.f),
          _event('2026-12-10', PromptLevel.p),
          _event('2026-12-10', PromptLevel.f),
          _event('2026-12-11', PromptLevel.f),
        ],
        day: '2026-12-12',
      ),
      1,
    );
  });

  test('两步且无 F 时不被降级', () {
    expect(
      nextInstructionSteps(
        current: 2,
        recent: _threeDays(PromptLevel.p),
        day: '2026-12-12',
      ),
      2,
    );
  });

  test('只有 say 记录不触发变化', () {
    final events = [
      for (final day in ['2026-12-09', '2026-12-10', '2026-12-11'])
        PracticeEvent(
          ts: '${day}T10:00:00.000',
          day: day,
          taskType: 'say',
          targetId: 'food_0',
          promptLevel: PromptLevel.p,
        ),
    ];
    expect(
      nextInstructionSteps(current: 1, recent: events, day: '2026-12-12'),
      1,
    );
  });
}
