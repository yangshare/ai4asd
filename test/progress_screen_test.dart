import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/clock.dart';
import 'package:ai4asd/core/eval/eval_models.dart';
import 'package:ai4asd/core/eval/eval_store.dart';
import 'package:ai4asd/core/record/practice_event.dart';
import 'package:ai4asd/core/record/record_store.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/core/storage/storage_keys.dart';
import 'package:ai4asd/core/ui/line_chart.dart';
import 'package:ai4asd/features/progress/progress_screen.dart';

import 'support/test_data.dart';

Future<ProviderContainer> _pumpProgress(
  WidgetTester tester, {
  Map<String, Object> initialPrefs = const {
    StorageKeys.todayCompletions:
        '{"2026-12-12":{"day":"2026-12-12","done":2,"total":3}}',
  },
  List<PracticeEvent> events = const [
    PracticeEvent(
      ts: '2026-12-12T10:00:00.000',
      day: '2026-12-12',
      taskType: 'say',
      targetId: 'food_0',
      promptLevel: PromptLevel.p,
    ),
    PracticeEvent(
      ts: '2026-12-12T10:01:00.000',
      day: '2026-12-12',
      taskType: 'say',
      targetId: 'food_0',
      promptLevel: PromptLevel.p,
    ),
    PracticeEvent(
      ts: '2026-12-12T10:02:00.000',
      day: '2026-12-12',
      taskType: 'mand',
      targetId: 'r_biscuit',
      promptLevel: PromptLevel.p,
      reinforcerId: 'r_biscuit',
    ),
  ],
  List<EvalResult> evalHistory = const [],
}) async {
  SharedPreferences.setMockInitialValues(initialPrefs);
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final store = InMemoryRecordStore()..events.addAll(events);
  final evalStore = InMemoryEvalStore()..results.addAll(evalHistory);
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    recordStoreProvider.overrideWithValue(store),
    wordBankRepositoryProvider.overrideWithValue(const FakeWordBankRepository()),
    evalStoreProvider.overrideWithValue(evalStore),
    nowProvider.overrideWithValue(() => DateTime(2026, 12, 12, 9)),
  ]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: const MaterialApp(home: ProgressScreen()),
  ));
  await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets('概览显示三个数、周报与两个 Tab', (tester) async {
    await _pumpProgress(tester);
    expect(find.text('概览'), findsOneWidget);
    expect(find.text('词表'), findsOneWidget);
    expect(find.text('新掌握'), findsOneWidget);
    expect(find.text('主动表达'), findsOneWidget);
    expect(find.text('完成天数'), findsOneWidget);
    expect(find.textContaining('这周完成 1 天训练'), findsOneWidget);
  });

  testWidgets('空数据：三个数为 0，周报空态，两张图都在', (tester) async {
    // 加高视口：两张图表都在首屏内构建，避免 ListView 懒构建影响断言。
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await _pumpProgress(tester, initialPrefs: const {}, events: const []);

    expect(find.text('这周还没有训练记录，先完成一次今日计划吧。'), findsOneWidget);
    expect(find.text('0'), findsNWidgets(3));
    expect(find.byType(LineChart), findsNWidgets(2));
    // 主动说出率没有 mand 事件 → 0 个点 → 占位；累计掌握曲线总有 30 个点。
    expect(find.text('数据还不够'), findsOneWidget);
  });

  testWidgets('评估到期：顶部显示「该复评了」', (tester) async {
    await _pumpProgress(
      tester,
      evalHistory: [
        EvalResult(
          ts: '2026-11-01T10:00:00.000',
          day: '2026-11-01',
          ageBand: '3岁（25~36月）',
          values: List.filled(6, 0.5),
          answers: const {},
        ),
      ],
    );

    expect(find.text('该复评了'), findsOneWidget);
  });

  testWidgets('词表 Tab 显示占位内容', (tester) async {
    await _pumpProgress(tester);
    await tester.tap(find.text('词表'));
    await tester.pumpAndSettle();

    expect(find.text('词表内容'), findsOneWidget);
  });
}
