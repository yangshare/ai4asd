import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/core/plan/plan_models.dart';

void main() {
  test('完成度编解码往返', () {
    const values = [DayCompletion(day: '2026-12-12', done: 2, total: 3)];
    final raw = encodeDayCompletions(values);
    final back = decodeDayCompletions(raw);
    expect(back.single.day, '2026-12-12');
    expect(back.single.done, 2);
    expect(back.single.total, 3);
  });

  test('损坏完成度返回空列表', () {
    expect(decodeDayCompletions('not json'), isEmpty);
  });

  test('空串与合法但非对象的 JSON 都返回空列表', () {
    expect(decodeDayCompletions(''), isEmpty);
    expect(decodeDayCompletions('[]'), isEmpty);
    expect(decodeDayCompletions('"text"'), isEmpty);
  });

  test('外层 key 与内层 day 不一致时以外层 key 为准', () {
    final back = decodeDayCompletions(
      '{"2026-12-13":{"day":"2026-12-12","done":2,"total":3}}',
    );
    expect(back.single.day, '2026-12-13');
    expect(back.single.done, 2);
    expect(back.single.total, 3);
  });

  test('忽略值不是对象的条目', () {
    final back = decodeDayCompletions(
      '{"2026-12-12":{"day":"2026-12-12","done":2,"total":3},'
      '"2026-12-13":"坏数据"}',
    );
    expect(back.single.day, '2026-12-12');
  });
}
