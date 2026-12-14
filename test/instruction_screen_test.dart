import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/core/audio/audio_service.dart';
import 'package:ai4asd/core/audio/silent_audio_service.dart';
import 'package:ai4asd/core/clock.dart';
import 'package:ai4asd/core/record/record_store.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/core/storage/storage_keys.dart';
import 'package:ai4asd/features/instruction/instruction_screen.dart';
import 'package:ai4asd/features/today/today_controller.dart';
import 'package:ai4asd/features/training/engine/round_engine.dart';

import 'support/fake_audio.dart';
import 'support/test_data.dart';

Future<ProviderContainer> _pumpInstruction(
  WidgetTester tester, {
  required InMemoryRecordStore store,
  AudioService? audio,
  Map<String, Object> prefsValues = const {},
}) async {
  SharedPreferences.setMockInitialValues(prefsValues);
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    recordStoreProvider.overrideWithValue(store),
    wordBankRepositoryProvider.overrideWithValue(const FakeWordBankRepository()),
    audioServiceProvider.overrideWithValue(audio ?? SilentAudioService()),
    nowProvider.overrideWithValue(() => DateTime(2026, 12, 12, 9)),
  ]);
  addTearDown(container.dispose);

  // 全部勾为已会：听指令词池非空（20 词 → 5 条目标）。
  await container.read(todayProvider.future);
  await container.read(todayProvider.notifier).completeOnboarding(
        {for (final w in testWordBank().words) w.wordId},
      );

  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: const MaterialApp(home: InstructionScreen()),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  return container;
}

String _targetName(ProviderContainer container, int index) {
  final today = container.read(todayProvider).value!;
  final id = today.instructionItemIds[index];
  return today.bank.byId(id)!.name;
}

/// 点一张候选卡。
///
/// 缺图时卡面走 [PlaceholderImage]（显示标签首字），单字词会出现两个
/// 同名 Text（占位图 30 号 + 卡面标签 20 号）——两者都在同一张卡的
/// GestureDetector 内，取第一个即可，点击效果相同。
Future<void> _tapCard(WidgetTester tester, String label) =>
    tester.tap(find.text(label).first);

void main() {
  testWidgets('一次点对 → P；进回合播指令音', (tester) async {
    final store = InMemoryRecordStore();
    final audio = FakeAudio();
    final container = await _pumpInstruction(tester, store: store, audio: audio);

    expect(find.text('第 1/5 条'), findsOneWidget);
    expect(audio.questions, isNotEmpty);
    expect(
      audio.questions.last.single,
      AudioAssets.instruction(
        container.read(todayProvider).value!.instructionItemIds.first,
        1,
      ),
    );

    await _tapCard(tester, _targetName(container, 0));
    await tester.pump();
    expect(audio.correct, 1);
    expect(audio.praise, 1);
    await tester.pump(const Duration(milliseconds: 1000));

    expect(store.events.length, 1);
    final event = store.events.single;
    expect(event.taskType, 'instruction');
    expect(event.promptLevel.code, 'P');
    expect(event.attempts, 1);
    expect(container.read(todayProvider).value!.instruction.cursor, 1);
  });

  testWidgets('点错后点对 → E，attempts=2', (tester) async {
    final store = InMemoryRecordStore();
    final audio = FakeAudio();
    final container =
        await _pumpInstruction(tester, store: store, audio: audio);

    final round = container.read(roundEngineProvider).currentRound!;
    final wrong = round.questionCards.firstWhere((c) => !c.isCorrect).label;
    final right = round.questionCards.firstWhere((c) => c.isCorrect).label;

    await _tapCard(tester, wrong);
    await tester.pump();
    expect(audio.incorrect, 1);
    expect(store.events, isEmpty, reason: '点错不落记录');
    // 答错反馈 700ms + 2 秒防抖窗口（AnswerGuard 用真实时钟，pump 只推进
    // 假计时器；这里用 runAsync 真等 2.1 秒才越过防抖窗口）。
    await tester.pump(const Duration(milliseconds: 2200));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2100)),
    );

    await _tapCard(tester, right);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));

    expect(store.events.single.promptLevel.code, 'E');
    expect(store.events.single.attempts, 2);
  });

  testWidgets('给提示后点对 → E', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpInstruction(tester, store: store);

    await tester.tap(find.text('给提示'));
    await tester.pump();
    await _tapCard(tester, _targetName(container, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));

    expect(store.events.single.promptLevel.code, 'E');
  });

  testWidgets('同一会话跨回合再次给提示：不抛多 ticker 异常且能继续推进', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpInstruction(tester, store: store);

    // 第 1 回合给提示（首次创建 blink ticker）。
    await tester.tap(find.text('给提示'));
    await tester.pump();
    expect(tester.takeException(), isNull);

    await _tapCard(tester, _targetName(container, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.text('第 2/5 条'), findsOneWidget);
    final fadesBefore = find.byType(FadeTransition).evaluate().length;

    // 第 2 回合再给提示：_TapSelectViewState 跨回合复用，若 mixin 只允许
    // 单 ticker 会抛「multiple tickers were created」并破坏渲染树。
    await tester.tap(find.text('给提示'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(
      find.byType(FadeTransition).evaluate().length,
      fadesBefore + 1,
      reason: '高亮卡闪烁生效',
    );

    await _tapCard(tester, _targetName(container, 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.text('第 3/5 条'), findsOneWidget);
    expect(store.events.length, 2);
    expect(store.events.last.promptLevel.code, 'E');
  });

  testWidgets('「没说」→ F 并跳下一条', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpInstruction(tester, store: store);

    await tester.tap(find.text('没说'));
    await tester.pump();

    expect(store.events.single.promptLevel.code, 'F');
    expect(store.events.single.skipped, isTrue);
    expect(container.read(todayProvider).value!.instruction.cursor, 1);
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('第 2/5 条'), findsOneWidget);
  });

  testWidgets('反馈窗口内点『没说』：锁定分支不落第二条记录', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpInstruction(tester, store: store);

    await _tapCard(tester, _targetName(container, 0));
    await tester.pump();
    expect(container.read(roundEngineProvider).answerLocked, isTrue);
    // 正确反馈窗口内（取窗口一半，随 feedbackWindow 同步伸缩）：卡片被
    // IgnorePointer 挡住，但家长条在忽略区之外——点「没说」是用户真实可达
    // 的路径，必须走到 _submitAnswer 的锁定分支（引擎直接拒绝，不落第二条
    // 记录）。若实现被回退成「先落盘再提交」，这里会多出一条 F 记录。
    await tester.pump(
      Duration(
        milliseconds: RoundEngine.feedbackWindow.inMilliseconds ~/ 2,
      ),
    );
    await tester.tap(find.text('没说'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));

    expect(store.events.length, 1);
  });

  testWidgets('中途退出再进从下一条续做', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpInstruction(tester, store: store);

    for (var i = 0; i < 2; i++) {
      await _tapCard(tester, _targetName(container, i));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1000));
    }
    expect(container.read(todayProvider).value!.instruction.cursor, 2);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: InstructionScreen()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('第 3/5 条'), findsOneWidget);
  });

  testWidgets('今天跳过：记 skipped，不写记录，任务算结束', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpInstruction(tester, store: store);

    await tester.tap(find.text('今天跳过'));
    await tester.pump();

    expect(find.text('今天先跳过，明天再试'), findsOneWidget);
    final state = container.read(todayProvider).value!;
    expect(state.instruction.skipped, isTrue);
    expect(state.instruction.finished, isTrue);
    expect(store.events, isEmpty);
  });

  testWidgets('全部 5 条走完 → 完成页', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpInstruction(tester, store: store);

    for (var i = 0; i < 5; i++) {
      await _tapCard(tester, _targetName(container, i));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1000));
    }

    expect(find.text('听指令完成！'), findsOneWidget);
    expect(store.events.length, 5);
    expect(container.read(todayProvider).value!.instruction.done, isTrue);
  });

  testWidgets('两步：点物品再点妈妈 → P', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpInstruction(
      tester,
      store: store,
      prefsValues: {StorageKeys.settingsInstructionSteps: 2},
    );

    final round = container.read(roundEngineProvider).currentRound!;
    expect(round.templateKey, 'sequenceTap');
    final targetId =
        container.read(todayProvider).value!.instructionItemIds.first;
    final right = round.questionCards.firstWhere((c) => c.isCorrect).label;

    await _tapCard(tester, right);
    await tester.pump();
    expect(find.text('拿起来了'), findsOneWidget);

    await tester.tap(find.text('妈妈'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));

    expect(store.events.single.promptLevel.code, 'P');
    expect(store.events.single.targetId, targetId);
    expect(store.events.single.attempts, 1);
  });

  testWidgets('两步：先点妈妈判错，再按序点对 → E', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpInstruction(
      tester,
      store: store,
      prefsValues: {StorageKeys.settingsInstructionSteps: 2},
    );

    await tester.tap(find.text('妈妈'));
    await tester.pump();
    expect(store.events, isEmpty, reason: '顺序错不落记录');
    await tester.pump(const Duration(milliseconds: 2200));
    // 同「点错后点对」用例：AnswerGuard 用真实时钟，pump 只推进假计时器，
    // 需真等 2.1 秒才越过 2 秒防抖窗口。
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2100)),
    );

    final round = container.read(roundEngineProvider).currentRound!;
    final right = round.questionCards.firstWhere((c) => c.isCorrect).label;
    await _tapCard(tester, right);
    await tester.pump();
    await tester.tap(find.text('妈妈'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));

    expect(store.events.single.promptLevel.code, 'E');
    expect(store.events.single.attempts, 2);
  });

  testWidgets('两步：进回合播 _2 指令音', (tester) async {
    final audio = FakeAudio();
    final container = await _pumpInstruction(
      tester,
      store: InMemoryRecordStore(),
      audio: audio,
      prefsValues: {StorageKeys.settingsInstructionSteps: 2},
    );
    final targetId =
        container.read(todayProvider).value!.instructionItemIds.first;
    expect(audio.questions.last.single, AudioAssets.instruction(targetId, 2));
  });
}
