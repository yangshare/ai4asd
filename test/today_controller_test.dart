import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/core/clock.dart';
import 'package:ai4asd/core/plan/plan_models.dart';
import 'package:ai4asd/core/record/mand_round_log.dart';
import 'package:ai4asd/core/record/mastery_evaluator.dart';
import 'package:ai4asd/core/record/practice_event.dart';
import 'package:ai4asd/core/record/record_store.dart';
import 'package:ai4asd/core/record/skip_day_log.dart';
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
  final container = ProviderContainer(
    overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      recordStoreProvider.overrideWithValue(store ?? InMemoryRecordStore()),
      wordBankRepositoryProvider.overrideWithValue(
        const FakeWordBankRepository(),
      ),
      nowProvider.overrideWithValue(clock ?? () => DateTime(2026, 12, 12, 9)),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

/// 读回 today.completions（与 _writeCompletion 落盘格式一致）。
Map<String, DayCompletion> readCompletions(ProviderContainer container) {
  final raw = container
      .read(sharedPrefsProvider)
      .getString(StorageKeys.todayCompletions);
  final json = jsonDecode(raw) as Map<String, dynamic>;
  return {
    for (final e in json.entries)
      e.key: DayCompletion.fromJson(e.value as Map<String, dynamic>),
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('首次使用：进入引导，不生成计划', () async {
    final container = await makeContainer();
    final state = await container.read(todayProvider.future);
    expect(state.onboarding, isTrue);
    expect(state.plan, isNull);
    expect(state.bank.words.length, 20);
  });

  test('完成引导：写入首日与已会词，生成三件事计划', () async {
    final container = await makeContainer();
    await container.read(todayProvider.future);
    await container.read(todayProvider.notifier).completeOnboarding({'food_0'});

    final state = container.read(todayProvider).value!;
    expect(state.onboarding, isFalse);
    expect(state.dayIndex, 1);
    expect(state.plan, isNotNull);
    expect(state.plan!.tasks.length, 3);
    expect(
      state.plan!.taskOf(TaskType.say)!.items.length,
      greaterThanOrEqualTo(1),
    );
    expect(state.plan!.taskOf(TaskType.mand)!.roundTarget, 8);
    expect(state.plan!.taskOf(TaskType.instruction), isNotNull);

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
      log.add(
        MandRoundLog(
          level: PromptLevel.p,
          reinforcerId: 'r_biscuit',
          ts: '2026-12-12T10:0$i:00.000',
        ),
      );
      await container.read(todayProvider.notifier).recordMandRound(
        List.of(log),
        const ['r_biscuit', 'r_bubble'],
      );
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

  test('听指令：逐条推进，走完即完成；跳过也算结束', () async {
    final container = await makeContainer();
    await container.read(todayProvider.future);
    await container.read(todayProvider.notifier).completeOnboarding({
      for (final w in testWordBank().words) w.wordId,
    });

    final total = container.read(todayProvider).value!.instructionItemCount;
    expect(total, 5);
    for (var i = 0; i < total; i++) {
      await container.read(todayProvider.notifier).advanceInstruction();
    }
    var state = container.read(todayProvider).value!;
    expect(state.instruction.cursor, total);
    expect(state.instruction.done, isTrue);

    final container2 = await makeContainer();
    await container2.read(todayProvider.future);
    await container2.read(todayProvider.notifier).completeOnboarding({
      for (final w in testWordBank().words) w.wordId,
    });
    await container2.read(todayProvider.notifier).skipInstruction();
    state = container2.read(todayProvider).value!;
    expect(state.instruction.skipped, isTrue);
    expect(state.instruction.finished, isTrue);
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
    expect(
      prefs.getString(StorageKeys.todayCompletions),
      contains('2026-12-12'),
    );
  });

  test('重置今日计划：清进度与今天记录，词不变，词状态按剩余记录重推', () async {
    final store = InMemoryRecordStore();
    final container = await makeContainer(store: store);
    await container.read(todayProvider.future);
    await container.read(todayProvider.notifier).completeOnboarding({});

    final sayIds = container
        .read(todayProvider)
        .value!
        .plan!
        .taskOf(TaskType.say)!
        .items;
    final first = sayIds.first;

    // 昨天 1 次 P（词已进入学习中）+ 今天每个词 2 次 P（推成已掌握）。
    await store.append(
      PracticeEvent(
        ts: '2026-12-11T10:00:00.000',
        day: '2026-12-11',
        taskType: 'say',
        targetId: first,
        promptLevel: PromptLevel.p,
      ),
    );
    for (final id in sayIds) {
      for (var i = 0; i < 2; i++) {
        await store.append(
          PracticeEvent(
            ts: '2026-12-12T10:0$i:00.000',
            day: '2026-12-12',
            taskType: 'say',
            targetId: id,
            promptLevel: PromptLevel.p,
          ),
        );
      }
    }

    // 重载：让 wordStatus / recentEvents 反映刚写入的记录
    //（认一认页正是边判边落盘，重进任务时重新加载）。
    container.invalidate(todayProvider);
    var state = await container.read(todayProvider.future);
    expect(state.wordStatus[first], WordStatus.mastered);
    expect(
      state.plan!.taskOf(TaskType.say)!.items,
      sayIds,
      reason: '命中的是今天已存的 today.plan，不重排',
    );

    // 做完三件事：认一认走满 + 要哪个 8 轮 + 听指令完成。
    for (var i = 0; i < state.sayWordCount; i++) {
      await container.read(todayProvider.notifier).advanceSay();
    }
    final log = <MandRoundLog>[];
    for (var i = 0; i < state.mandRoundTarget; i++) {
      log.add(
        MandRoundLog(level: PromptLevel.p, ts: '2026-12-12T11:00:0$i.000'),
      );
      await container
          .read(todayProvider.notifier)
          .recordMandRound(List.of(log), const []);
    }
    await container.read(todayProvider.notifier).completeInstruction();
    expect(container.read(todayProvider).value!.isComplete, isTrue);
    expect(readCompletions(container)['2026-12-12']!.done, 3);

    // 主场景之一：家长点了「跳过顺延」后才重置。
    await container.read(todayProvider.notifier).setMandReinforcers(const [
      'food_0',
    ]);
    await container.read(todayProvider.notifier).skipMand();
    final before = container.read(todayProvider).value!;
    expect(before.mand.skipped, isTrue);
    expect(before.mandReinforcers, isNotEmpty);

    await container.read(todayProvider.notifier).resetToday();
    state = container.read(todayProvider).value!;

    // 清掉的：进度、今天的记录、今天的完成数。
    expect(state.say.cursor, 0);
    expect(state.say.done, isFalse);
    expect(state.mand.done, isFalse);
    expect(state.mand.skipped, isFalse);
    expect(state.mandLog, isEmpty);
    expect(state.mandReinforcers, isEmpty);
    expect(state.instruction.done, isFalse);
    expect(state.instruction.skipped, isFalse);
    expect(state.instruction.cursor, 0);
    expect(state.isComplete, isFalse, reason: '三件事重新可做');
    expect(store.events.map((e) => e.day), [
      '2026-12-11',
    ], reason: '今天记录清空，昨天保留');
    expect(state.recentEvents.map((e) => e.day), ['2026-12-11']);
    expect(readCompletions(container)['2026-12-12']!.done, 0);
    expect(readCompletions(container)['2026-12-12']!.total, 3);

    // 保留的：同一批词、同一个 dayIndex、身份与偏好。
    expect(state.day, '2026-12-12');
    expect(state.dayIndex, 1);
    expect(
      state.plan!.taskOf(TaskType.say)!.items,
      sayIds,
      reason: '同一批词，顺序不变',
    );
    expect(
      container
          .read(sharedPrefsProvider)
          .getString(StorageKeys.profileFirstDay),
      '2026-12-12',
    );

    // 词状态按剩余记录重推：今天刚被推成已掌握的词退回学习中/未学。
    expect(state.wordStatus[first], WordStatus.learning);
    expect(state.wordStatus[sayIds.last], WordStatus.unlearned);
  });

  test('重置幂等：首次引导（无计划）时空操作，连按两次结果相同', () async {
    final container = await makeContainer();
    await container.read(todayProvider.future);

    // 引导期 plan == null：空操作，不抛异常。
    await container.read(todayProvider.notifier).resetToday();
    expect(container.read(todayProvider).value!.onboarding, isTrue);

    await container.read(todayProvider.notifier).completeOnboarding({});
    await container.read(todayProvider.notifier).resetToday();
    final once = container.read(todayProvider).value!;
    await container.read(todayProvider.notifier).resetToday();
    final twice = container.read(todayProvider).value!;

    expect(twice.say.cursor, 0);
    expect(twice.isComplete, isFalse);
    expect(
      twice.plan!.taskOf(TaskType.say)!.items,
      once.plan!.taskOf(TaskType.say)!.items,
    );
  });

  test('停用词不进入今日计划，词库状态可见', () async {
    final container = await makeContainer(
      prefsValues: {
        StorageKeys.wordsDisabled: ['food_0'],
      },
    );
    await container.read(todayProvider.future);
    await container.read(todayProvider.notifier).completeOnboarding({});

    final state = container.read(todayProvider).value!;
    expect(state.bank.byId('food_0')!.disabled, isTrue);
    expect(state.plan!.taskOf(TaskType.say)!.items, isNot(contains('food_0')));
  });

  test('生成计划时计算并持久化听指令步数', () async {
    final store = InMemoryRecordStore();
    for (final day in ['2026-12-09', '2026-12-10', '2026-12-11']) {
      await store.append(
        PracticeEvent(
          ts: '${day}T10:00:00.000',
          day: day,
          taskType: 'instruction',
          targetId: 'food_0',
          promptLevel: PromptLevel.p,
        ),
      );
    }
    final container = await makeContainer(store: store);
    await container.read(todayProvider.future);
    await container.read(todayProvider.notifier).completeOnboarding({
      for (final w in testWordBank().words) w.wordId,
    });

    final plan = container.read(todayProvider).value!.plan!;
    expect(plan.taskOf(TaskType.instruction)!.steps, 2);
    expect(
      container
          .read(sharedPrefsProvider)
          .getInt(StorageKeys.settingsInstructionSteps),
      2,
    );
  });

  test('跳过提要求写入 skipDays，重置移除当天', () async {
    final container = await makeContainer();
    await container.read(todayProvider.future);
    await container.read(todayProvider.notifier).completeOnboarding({});
    await container.read(todayProvider.notifier).skipMand();

    final prefs = container.read(sharedPrefsProvider);
    expect(
      decodeSkipDays(prefs.getString(StorageKeys.mandSkipDays)),
      contains('2026-12-12'),
    );

    await container.read(todayProvider.notifier).resetToday();
    expect(
      decodeSkipDays(prefs.getString(StorageKeys.mandSkipDays)),
      isNot(contains('2026-12-12')),
    );
  });

  test('跨零点重置：仍按计划日移除跳过记录', () async {
    var now = DateTime(2026, 12, 12, 9);
    final container = await makeContainer(clock: () => now);
    await container.read(todayProvider.future);
    await container.read(todayProvider.notifier).completeOnboarding({});
    await container.read(todayProvider.notifier).skipMand();

    final prefs = container.read(sharedPrefsProvider);
    expect(
      decodeSkipDays(prefs.getString(StorageKeys.mandSkipDays)),
      contains('2026-12-12'),
    );

    // App 未重载，跨零点后直接点「重置今日计划」。
    now = DateTime(2026, 12, 13, 0, 30);
    await container.read(todayProvider.notifier).resetToday();
    expect(
      decodeSkipDays(prefs.getString(StorageKeys.mandSkipDays)),
      isNot(contains('2026-12-12')),
      reason: '按计划日（2026-12-12）清理，而不是按时钟日',
    );
  });

  test('跨零点跳过：记录时钟日，重置同时清理计划日与时钟日', () async {
    var now = DateTime(2026, 12, 12, 23, 59);
    final container = await makeContainer(clock: () => now);
    await container.read(todayProvider.future);
    await container.read(todayProvider.notifier).completeOnboarding({});

    // 计划仍停在 12-12（未重载），时钟已到 12-13。
    now = DateTime(2026, 12, 13, 0, 5);
    await container.read(todayProvider.notifier).skipMand();

    final prefs = container.read(sharedPrefsProvider);
    final skipDays = decodeSkipDays(prefs.getString(StorageKeys.mandSkipDays));
    expect(skipDays, contains('2026-12-13'), reason: '跳过日按饱和判断的时钟日记录');
    expect(skipDays, isNot(contains('2026-12-12')));

    await container.read(todayProvider.notifier).resetToday();
    expect(
      decodeSkipDays(prefs.getString(StorageKeys.mandSkipDays)),
      isNot(contains('2026-12-13')),
    );
  });

  test('引导完成合并已有已会词，不覆盖', () async {
    final container = await makeContainer(
      prefsValues: {
        StorageKeys.seedMasteredWords: ['food_0'],
      },
    );
    await container.read(todayProvider.future);
    await container.read(todayProvider.notifier).completeOnboarding({'food_1'});

    final prefs = container.read(sharedPrefsProvider);
    final seeded = prefs.getStringList(StorageKeys.seedMasteredWords).toSet();
    expect(seeded, {'food_0', 'food_1'});

    final state = container.read(todayProvider).value!;
    expect(state.wordStatus['food_0'], WordStatus.mastered);
    expect(state.wordStatus['food_1'], WordStatus.mastered);
  });
}
