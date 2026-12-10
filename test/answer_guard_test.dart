import 'package:flutter_test/flutter_test.dart';
import 'package:ai4asd/features/training/engine/answer_guard.dart';

void main() {
  group('AnswerGuard（2 秒答题防抖）', () {
    test('首次提交放行', () {
      var t = DateTime(2026, 1, 1, 10, 0, 0);
      final guard = AnswerGuard(now: () => t);
      expect(guard.tryAcquire(), isTrue);
    });

    test('2 秒内二次提交被拒', () {
      var t = DateTime(2026, 1, 1, 10, 0, 0);
      final guard = AnswerGuard(now: () => t);
      guard.tryAcquire();
      t = t.add(const Duration(milliseconds: 1500));
      expect(guard.tryAcquire(), isFalse);
    });

    test('2 秒后恢复放行', () {
      var t = DateTime(2026, 1, 1, 10, 0, 0);
      final guard = AnswerGuard(now: () => t);
      guard.tryAcquire();
      t = t.add(const Duration(seconds: 2, milliseconds: 1));
      expect(guard.tryAcquire(), isTrue);
    });

    test('reset 后立即放行（回合切换）', () {
      var t = DateTime(2026, 1, 1, 10, 0, 0);
      final guard = AnswerGuard(now: () => t);
      guard.tryAcquire();
      guard.reset();
      expect(guard.tryAcquire(), isTrue);
    });
  });
}
