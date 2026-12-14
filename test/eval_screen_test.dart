import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/core/clock.dart';
import 'package:ai4asd/core/eval/eval_models.dart';
import 'package:ai4asd/core/eval/eval_store.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/core/storage/storage_keys.dart';
import 'package:ai4asd/features/eval/eval_screen.dart';

import 'support/test_data.dart';

/// 落盘必失败的仓库：验证保存失败提示（回归测试）。
class _ThrowingEvalStore extends InMemoryEvalStore {
  @override
  Future<void> append(EvalResult result) async {
    throw Exception('模拟写入失败');
  }
}

/// 首次读取失败、之后成功的仓库：验证加载错误态与重试。
class _FlakyEvalStore extends InMemoryEvalStore {
  int loadCalls = 0;

  @override
  Future<List<EvalResult>> loadAll() async {
    if (loadCalls++ == 0) throw Exception('模拟读取失败');
    return super.loadAll();
  }
}

Future<void> _pumpEvalWithStore(
  WidgetTester tester,
  EvalStore store, {
  Map<String, Object> initialPrefs = const {},
}) async {
  SharedPreferences.setMockInitialValues(initialPrefs);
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
  Map<String, Object> initialPrefs = const {},
}) async {
  final store = InMemoryEvalStore()..results.addAll(history);
  await _pumpEvalWithStore(tester, store, initialPrefs: initialPrefs);
  return store;
}

/// 当前已进入作答页：24 题全 P → 到达结果页。
Future<void> _answerAllP(WidgetTester tester) async {
  for (var i = 0; i < 24; i++) {
    expect(find.text('第 ${i + 1}/24 题'), findsOneWidget);
    await tester.tap(find.text('P_无提示完成'));
    await tester.pump();
    await tester.tap(find.text(i == 23 ? '完成评估' : '下一题'));
    await tester.pumpAndSettle();
  }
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

  testWidgets('重新评估：先回到年龄段选择，并沿用上次年龄段', (tester) async {
    final store = await _pumpEval(
      tester,
      initialPrefs: {StorageKeys.profileAgeBand: '2岁（13~24月）'},
      history: [
        EvalResult(
          ts: '2026-11-15T10:00:00.000',
          day: '2026-11-15',
          ageBand: '3岁（25~36月）',
          values: List.filled(6, 0.5),
          answers: const {},
        ),
      ],
    );

    await tester.tap(find.text('重新评估'));
    await tester.pumpAndSettle();

    // 规格 §6.3：复评也要先选年龄段（预选上次年龄段）。
    expect(find.text('重新评估'), findsNothing);
    expect(find.text('请选择孩子年龄段'), findsOneWidget);
    expect(find.text('开始评估'), findsOneWidget);

    // 不手动改选：直接开始，验证预选的是上次评估的 3 岁而非档案的 2 岁。
    await tester.tap(find.text('开始评估'));
    await tester.pumpAndSettle();
    await _answerAllP(tester);
    await tester.tap(find.text('保存并完成'));
    await tester.pumpAndSettle();

    expect(store.results, hasLength(2));
    expect(store.results.last.ageBand, '3岁（25~36月）');
  });

  testWidgets('加载历史失败：显示错误态并可重试', (tester) async {
    await _pumpEvalWithStore(tester, _FlakyEvalStore());

    expect(find.textContaining('加载失败'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);

    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('开始评估'), findsOneWidget);
  });

  testWidgets('ts 与 day 顺序不一致时，本次取 day 最近的有效评估', (tester) async {
    await _pumpEval(
      tester,
      history: [
        EvalResult(
          ts: '2026-11-20T10:00:00.000',
          day: '2026-11-20',
          ageBand: '3岁（25~36月）',
          values: List.filled(6, 0.5),
          answers: const {},
        ),
        EvalResult(
          ts: '2026-12-01T10:00:00.000',
          day: '2026-11-15',
          ageBand: '2岁（13~24月）',
          values: List.filled(6, 0.5),
          answers: const {},
        ),
      ],
    );

    expect(find.text('本次 2026-11-20'), findsOneWidget);
    expect(find.text('本次 2026-11-15'), findsNothing);
  });
}
