import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/core/clock.dart';
import 'package:ai4asd/core/eval/eval_models.dart';
import 'package:ai4asd/core/eval/eval_store.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/features/eval/eval_screen.dart';

import 'support/test_data.dart';

/// 落盘必失败的仓库：验证保存失败提示（回归测试）。
class _ThrowingEvalStore extends InMemoryEvalStore {
  @override
  Future<void> append(EvalResult result) async {
    throw Exception('模拟写入失败');
  }
}

Future<void> _pumpEvalWithStore(WidgetTester tester, EvalStore store) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        evalStoreProvider.overrideWithValue(store),
        nowProvider.overrideWithValue(() => DateTime(2026, 12, 13, 9)),
      ],
      child: const MaterialApp(home: EvalScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

Future<InMemoryEvalStore> _pumpEval(
  WidgetTester tester, {
  List<EvalResult> history = const [],
}) async {
  final store = InMemoryEvalStore()..results.addAll(history);
  await _pumpEvalWithStore(tester, store);
  return store;
}

/// 选 3 岁 → 24 题全 P → 到达结果页。
Future<void> _completeAssessmentP(WidgetTester tester) async {
  await tester.tap(find.text('3岁（25~36月）'));
  await tester.tap(find.text('开始评估'));
  await tester.pumpAndSettle();

  for (var i = 0; i < 24; i++) {
    expect(find.text('第 ${i + 1}/24 题'), findsOneWidget);
    await tester.tap(find.text('P_无提示完成'));
    await tester.pump();
    await tester.tap(find.text(i == 23 ? '完成评估' : '下一题'));
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets('首次评估：24 题全 P → 保存写入历史', (tester) async {
    final store = await _pumpEval(tester);
    expect(find.text('开始评估'), findsOneWidget);
    await _completeAssessmentP(tester);

    expect(find.text('保存并完成'), findsOneWidget);
    expect(find.textContaining('建议档位 3'), findsOneWidget);
    await tester.tap(find.text('保存并完成'));
    await tester.pumpAndSettle();
    expect(store.results.length, 1);
    expect(store.results.single.values, List.filled(6, 1.0));
  });

  testWidgets('保存失败：提示重试并停留在结果页', (tester) async {
    final store = _ThrowingEvalStore();
    await _pumpEvalWithStore(tester, store);
    await _completeAssessmentP(tester);

    await tester.tap(find.text('保存并完成'));
    await tester.pumpAndSettle();

    expect(find.text('保存失败，请重试'), findsOneWidget);
    expect(find.text('保存并完成'), findsOneWidget);
    expect(store.results, isEmpty);
  });

  testWidgets('有历史：显示首次/本次对比与重新评估', (tester) async {
    await _pumpEval(
      tester,
      history: [
        EvalResult(
          ts: '2026-11-15T10:00:00.000',
          day: '2026-11-15',
          ageBand: '3岁（25~36月）',
          values: List.filled(6, 0.5),
          answers: const {},
        ),
        EvalResult(
          ts: '2026-12-13T10:00:00.000',
          day: '2026-12-13',
          ageBand: '3岁（25~36月）',
          values: List.filled(6, 0.8),
          answers: const {},
        ),
      ],
    );
    expect(find.textContaining('首次评估'), findsOneWidget);
    expect(find.textContaining('本次评估'), findsOneWidget);
    expect(find.text('重新评估'), findsOneWidget);
  });
}
