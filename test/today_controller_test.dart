import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/core/clock.dart';
import 'package:ai4asd/core/plan/plan_models.dart';
import 'package:ai4asd/core/record/mand_round_log.dart';
import 'package:ai4asd/core/record/record_store.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/core/storage/storage_keys.dart';
import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/features/today/today_controller.dart';

import 'support/test_data.dart';

Future<ProviderContainer> makeContainer({
  Map<String, Object> prefsValues = const {},
  DateTime Function()? clock,
  InMemoryRecordStore? store,
}) async {
  SharedPreferences.setMockInitialValues(prefsValues);
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    recordStoreProvider.overrideWithValue(store ?? InMemoryRecordStore()),
    wordBankRepositoryProvider.overrideWithValue(const FakeWordBankRepository()),
    nowProvider.overrideWithValue(clock ?? () => DateTime(2026, 12, 12, 9)),
  ]);
  addTearDown(container.dispose);
  return container;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('首次使用：进入引导，不生成计划', () async {
    final container = await makeContainer();
    final state = await container.read(todayProvider.future);
    expect(state.onboarding, isTrue);
    expect(state.plan, isNull);
    expect(state.bank.words.length, 8);
  });

  test('完成引导：写入首日与已会词，生成两件事计划', () async {
    final container = await makeContainer();
    await container.read(todayProvider.future);
    await container.read(todayProvider.notifier).completeOnboarding({'food_0'});

    final state = container.read(todayProvider).value!;
    expect(state.onboarding, isFalse);
    expect(state.dayIndex, 1);
    expect(state.plan, isNotNull);
    expect(state.plan!.tasks.length, 2);
    expect(state.plan!.taskOf(TaskType.say)!.items.length, greaterThanOrEqualTo(1));
    expect(state.plan!.taskOf(TaskType.mand)!.roundTarget, 8);

    final prefs = container.read(sharedPrefsProvider);
    expect(prefs.getString(StorageKeys.profileFirstDay), '2026-12-12');
    expect(prefs.getStringList(StorageKeys.seedMasteredWords), ['food_0']);
  });

  test('认一认：逐词推进，走完即完成', () async {
    final container = await makeContainer();
    await container.read(todayProvider.future);
    await container.read(todayProvider.notifier).completeOnboarding({});

    final total = container.read(todayProvider).value!.sayWordCount;
    for (var i = 0; i < total; i++) {
      await container.read(todayProvider.notifier).advanceSay();
    }
    final state = container.read(todayProvider).value!;
    expect(state.say.cursor, total);
    expect(state.say.done, isTrue);
    expect(state.isComplete, isFalse); // mand 还没做
  });

  test('要哪个：写满 8 轮即完成；跳过也算完成', () async {
    final container = await makeContainer();
    await container.read(todayProvider.future);
    await container.read(todayProvider.notifier).completeOnboarding({});

    final total = container.read(todayProvider).value!.mandRoundTarget;
    final log = <MandRoundLog>[];
    for (var i = 0; i < total; i++) {
      log.add(MandRoundLog(
        level: PromptLevel.p,
        reinforcerId: 'r_biscuit',
        ts: '2026-12-12T10:0$i:00.000',
      ));
      await container
          .read(todayProvider.notifier)
          .recordMandRound(List.of(log), const ['r_biscuit', 'r_bubble']);
    }
    var state = container.read(todayProvider).value!;
    expect(state.mand.done, isTrue);
    expect(state.spontaneousCount, 8);

    final container2 = await makeContainer();
    await container2.read(todayProvider.future);
    await container2.read(todayProvider.notifier).completeOnboarding({});
    await container2.read(todayProvider.notifier).skipMand();
    state = container2.read(todayProvider).value!;
    expect(state.mand.skipped, isTrue);
    expect(state.mand.finished, isTrue);
  });

  test('跨天：重新生成计划，dayIndex+1，旧完成记录留档', () async {
    var now = DateTime(2026, 12, 12, 9);
    final container = await makeContainer(clock: () => now);
    await container.read(todayProvider.future);
    await container.read(todayProvider.notifier).completeOnboarding({});

    now = DateTime(2026, 12, 13, 9);
    container.invalidate(todayProvider);
    final state = await container.read(todayProvider.future);
    expect(state.day, '2026-12-13');
    expect(state.dayIndex, 2);
    expect(state.say.cursor, 0);
    expect(state.say.done, isFalse);

    final prefs = container.read(sharedPrefsProvider);
    expect(prefs.getString(StorageKeys.todayCompletions), contains('2026-12-12'));
  });
}
