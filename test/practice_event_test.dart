import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/core/record/practice_event.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';

void main() {
  test('toJson/fromJson 往返一致', () {
    const e = PracticeEvent(
      ts: '2026-12-12T10:31:00.000',
      day: '2026-12-12',
      taskType: 'say',
      targetId: 'food_binggan',
      promptLevel: PromptLevel.e,
      attempts: 2,
      durationMs: 8400,
    );
    final back = PracticeEvent.fromJson(e.toJson());
    expect(back.ts, e.ts);
    expect(back.day, e.day);
    expect(back.taskType, 'say');
    expect(back.targetId, 'food_binggan');
    expect(back.promptLevel, PromptLevel.e);
    expect(back.attempts, 2);
    expect(back.durationMs, 8400);
    expect(back.reinforcerId, isNull);
    expect(back.skipped, isFalse);
  });

  test('未知提示等级按 F 兜底（不虚增掌握）', () {
    final e = PracticeEvent.fromJson(const {'promptLevel': 'X', 'attempts': '3'});
    expect(e.promptLevel, PromptLevel.f);
    expect(e.attempts, 3);
  });

  test('P/E/F 编码与解析', () {
    expect(PromptLevel.p.code, 'P');
    expect(PromptLevel.e.code, 'E');
    expect(PromptLevel.f.code, 'F');
    expect(PromptLevel.tryParse('e'), PromptLevel.e);
    expect(PromptLevel.tryParse('F'), PromptLevel.f);
    expect(PromptLevel.tryParse(null), isNull);
    expect(PromptLevel.p.isCompleted, isTrue);
    expect(PromptLevel.e.isCompleted, isTrue);
    expect(PromptLevel.f.isCompleted, isFalse);
  });
}
