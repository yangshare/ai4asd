import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/features/games/core/lifecycle/game_scheduler.dart';

import '../support/game_test_support.dart';

void main() {
  test('ManualGameScheduler 按到期时间顺序触发并支持取消', () {
    final scheduler = ManualGameScheduler();
    final events = <String>[];
    scheduler.schedule(const Duration(milliseconds: 500), () => events.add('b'));
    final cancelled =
        scheduler.schedule(const Duration(milliseconds: 200), () => events.add('x'));
    scheduler.schedule(const Duration(milliseconds: 300), () => events.add('a'));
    scheduler.advance(const Duration(milliseconds: 150));
    expect(events, isEmpty);
    cancelled.cancel();
    scheduler.advance(const Duration(milliseconds: 150));
    expect(events, ['a']);
    scheduler.advance(const Duration(milliseconds: 200));
    expect(events, ['a', 'b']);
  });

  test('ManualGameScheduler 暂停期间不推进时间与定时器', () {
    final scheduler = ManualGameScheduler();
    var fired = 0;
    scheduler.schedule(const Duration(seconds: 1), () => fired++);
    expect(scheduler.isPaused, isFalse);
    scheduler.pause();
    expect(scheduler.isPaused, isTrue);
    final before = scheduler.now();
    scheduler.advance(const Duration(seconds: 5));
    expect(fired, 0);
    expect(scheduler.now(), before);
    scheduler.resume();
    expect(scheduler.isPaused, isFalse);
    scheduler.advance(const Duration(seconds: 1));
    expect(fired, 1);
  });

  testWidgets('TimerGameScheduler 定时触发与暂停恢复', (tester) async {
    var now = DateTime(2026, 12, 20, 15, 30, 21);
    final scheduler = TimerGameScheduler(now: () => now);
    addTearDown(scheduler.dispose);
    var fired = 0;
    scheduler.schedule(const Duration(seconds: 1), () => fired++);
    now = now.add(const Duration(milliseconds: 999));
    await tester.pump(const Duration(milliseconds: 999));
    expect(fired, 0);
    now = now.add(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 1));
    expect(fired, 1);

    expect(scheduler.isPaused, isFalse);
    scheduler.pause();
    expect(scheduler.isPaused, isTrue);
    var resumed = 0;
    scheduler.schedule(const Duration(seconds: 2), () => resumed++);
    now = now.add(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 5));
    expect(resumed, 0);
    scheduler.resume();
    expect(scheduler.isPaused, isFalse);
    now = now.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(resumed, 0);
    now = now.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(resumed, 1);
  });

  testWidgets('TimerGameScheduler 取消后条目移除且不触发', (tester) async {
    var now = DateTime(2026, 12, 20, 15, 30, 21);
    final scheduler = TimerGameScheduler(now: () => now);
    addTearDown(scheduler.dispose);
    var fired = 0;
    final timer = scheduler.schedule(
      const Duration(seconds: 1),
      () => fired++,
    );
    expect(scheduler.pendingTimerCount, 1);
    timer.cancel();
    expect(timer.isActive, isFalse);
    expect(scheduler.pendingTimerCount, 0);
    timer.cancel();
    expect(scheduler.pendingTimerCount, 0);
    now = now.add(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 2));
    expect(fired, 0);
    scheduler.pause();
    scheduler.resume();
    now = now.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(fired, 0);
  });
}
