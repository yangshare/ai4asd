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
import 'package:ai4asd/core/record/skip_day_log.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/core/storage/storage_keys.dart';
import 'package:ai4asd/features/today/today_controller.dart';
import 'package:ai4asd/features/today/today_hints.dart';
import 'package:ai4asd/features/today/today_screen.dart';

import 'support/test_data.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('复评到期显示提示，关闭后当天消失', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = PrefsService(await SharedPreferences.getInstance());
    final evalStore = InMemoryEvalStore()
      ..results.add(EvalResult(
        ts: '2026-11-15T10:00:00.000',
        day: '2026-11-15',
        ageBand: '3岁（25~36月）',
        values: List.filled(6, 0.5),
        answers: const {},
      ));
    final container = ProviderContainer(overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      evalStoreProvider.overrideWithValue(evalStore),
      recordStoreProvider.overrideWithValue(InMemoryRecordStore()),
      wordBankRepositoryProvider.overrideWithValue(const FakeWordBankRepository()),
      nowProvider.overrideWithValue(() => DateTime(2026, 12, 13, 9)),
    ]);
    addTearDown(container.dispose);
    await container.read(todayProvider.future);
    await container.read(todayProvider.notifier).completeOnboarding({});

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: TodayScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('该复评了'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();
    expect(find.textContaining('该复评了'), findsNothing);
    expect(prefs.getString(StorageKeys.hintsReevalDismissed), '2026-12-13');
  });

  testWidgets('跨零点后关闭复评提示，按当前时钟日记录', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = PrefsService(await SharedPreferences.getInstance());
    var now = DateTime(2026, 12, 13, 9);
    final evalStore = InMemoryEvalStore()
      ..results.add(EvalResult(
        ts: '2026-11-15T10:00:00.000',
        day: '2026-11-15',
        ageBand: '3岁（25~36月）',
        values: List.filled(6, 0.5),
        answers: const {},
      ));
    final container = ProviderContainer(overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      evalStoreProvider.overrideWithValue(evalStore),
      recordStoreProvider.overrideWithValue(InMemoryRecordStore()),
      wordBankRepositoryProvider.overrideWithValue(const FakeWordBankRepository()),
      nowProvider.overrideWithValue(() => now),
    ]);
    addTearDown(container.dispose);
    await container.read(todayProvider.future);
    await container.read(todayProvider.notifier).completeOnboarding({});

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: TodayScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('该复评了'), findsOneWidget);

    // 跨零点：今日状态还停在 12-13 的计划，但时钟已到 12-14。
    // 关闭必须写 12-14，否则 provider 重算（today=12-14）后提示会复活。
    now = DateTime(2026, 12, 14, 0, 5);
    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();
    expect(prefs.getString(StorageKeys.hintsReevalDismissed), '2026-12-14');
    expect(find.textContaining('该复评了'), findsNothing);
  });

  testWidgets('连续使用强化物显示饱和提示', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = PrefsService(await SharedPreferences.getInstance());
    final store = InMemoryRecordStore()
      ..events.addAll([
        for (final day in ['2026-12-11', '2026-12-12', '2026-12-13'])
          PracticeEvent(
            ts: '${day}T10:00:00.000',
            day: day,
            taskType: 'mand',
            targetId: 'r_biscuit',
            promptLevel: PromptLevel.p,
            reinforcerId: 'r_biscuit',
          ),
      ]);
    final container = ProviderContainer(overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      evalStoreProvider.overrideWithValue(InMemoryEvalStore()),
      recordStoreProvider.overrideWithValue(store),
      wordBankRepositoryProvider.overrideWithValue(const FakeWordBankRepository()),
      nowProvider.overrideWithValue(() => DateTime(2026, 12, 13, 9)),
    ]);
    addTearDown(container.dispose);
    await container.read(todayProvider.future);
    await container.read(todayProvider.notifier).completeOnboarding({});
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: TodayScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('「饼干」已连续 3 天使用'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();
    expect(find.textContaining('「饼干」已连续 3 天使用'), findsNothing);
    expect(prefs.getString(StorageKeys.hintsSaturationDismissed), '2026-12-13');
  });

  test('跳过当期后饱和提示重算出现（provider 刷新钩子）', () async {
    // 昨天、前天已跳过，今天尚未跳过：首次求值没有饱和提示。
    SharedPreferences.setMockInitialValues({
      StorageKeys.mandSkipDays: encodeSkipDays(['2026-12-11', '2026-12-12']),
    });
    final prefs = PrefsService(await SharedPreferences.getInstance());
    final container = ProviderContainer(overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      evalStoreProvider.overrideWithValue(InMemoryEvalStore()),
      recordStoreProvider.overrideWithValue(InMemoryRecordStore()),
      wordBankRepositoryProvider.overrideWithValue(const FakeWordBankRepository()),
      nowProvider.overrideWithValue(() => DateTime(2026, 12, 13, 9)),
    ]);
    addTearDown(container.dispose);
    await container.read(todayProvider.future);
    await container.read(todayProvider.notifier).completeOnboarding({});

    final before = await container.read(todayHintsProvider.future);
    expect(
      before.where((h) => h.kind == TodayHintKind.saturation),
      isEmpty,
      reason: '今天还没跳过，不构成连续 3 天',
    );

    // 走正常任务卡路径跳过提要求：今日状态变化必须让提示重新求值。
    await container.read(todayProvider.notifier).skipMand();

    final after = await container.read(todayHintsProvider.future);
    expect(
      after.map((h) => h.message),
      contains('提要求已连续跳过 3 天，换个强化物或先准备实物'),
    );
  });
}
