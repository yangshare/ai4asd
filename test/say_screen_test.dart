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
import 'package:ai4asd/core/speech/prompt_level.dart';
import 'package:ai4asd/core/speech/speech_judge.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/features/say/say_screen.dart';
import 'package:ai4asd/features/today/today_controller.dart';
import 'package:ai4asd/features/training/engine/round_engine.dart';
import 'package:ai4asd/features/training/engine/round_engine_state.dart';

import 'support/test_data.dart';

Future<ProviderContainer> _pumpSay(
  WidgetTester tester, {
  required InMemoryRecordStore store,
  SpeechJudge? judge,
  AudioService? audio,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    recordStoreProvider.overrideWithValue(store),
    wordBankRepositoryProvider.overrideWithValue(const FakeWordBankRepository()),
    audioServiceProvider.overrideWithValue(audio ?? SilentAudioService()),
    nowProvider.overrideWithValue(() => DateTime(2026, 12, 12, 9)),
    speechJudgeProvider.overrideWithValue(judge ?? const ManualSpeechJudge()),
  ]);
  addTearDown(container.dispose);

  // 先完成引导，生成今日计划。
  await container.read(todayProvider.future);
  await container.read(todayProvider.notifier).completeOnboarding({});

  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: const MaterialApp(home: SayScreen()),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  return container;
}

void main() {
  testWidgets('认一认：判定记录落盘、游标推进、8 词后完成', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpSay(tester, store: store);

    final total = container.read(todayProvider).value!.sayWordCount;
    for (var i = 0; i < total; i++) {
      expect(find.text('说对了'), findsOneWidget);
      await tester.tap(find.text('说对了'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2300));
    }

    expect(find.text('认一认完成！'), findsOneWidget);
    expect(store.events.where((e) => e.taskType == 'say').length, total);
    expect(
      store.events.every((e) => e.promptLevel.code == 'P'),
      isTrue,
    );
    expect(container.read(todayProvider).value!.say.done, isTrue);
  });

  testWidgets('中途退出后从下一词续做', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpSay(tester, store: store);

    // 判定 3 个词。
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('说对了'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2300));
    }
    expect(container.read(todayProvider).value!.say.cursor, 3);

    // 重新进入（模拟退出后返回）：直接重建页面。
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: SayScreen()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('第 4/8 词'), findsOneWidget);
  });

  testWidgets('SpeechJudge 返回 P 时自动判定（二期 ASR 省点击）', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpSay(
      tester,
      store: store,
      judge: const _AutoPJudge(),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(store.events.length, 1);
    expect(store.events.single.promptLevel.code, 'P');
    expect(container.read(todayProvider).value!.say.cursor, 1);
  });

  testWidgets('直接卸载（系统返回）停引擎：旧 feedback 计时器不推进回合', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpSay(tester, store: store);

    await tester.tap(find.text('说对了'));
    await tester.pump();
    expect(container.read(roundEngineProvider).answerLocked, isTrue);
    expect(container.read(roundEngineProvider).roundIndex, 0);

    // 判定后 0.9s 内直接卸载页面（模拟系统返回/路由替换，不经过 AppBar 的 _exit）。
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));

    // 旧会话的 900ms feedback 计时器必须随 dispose 取消：回合不得前进。
    final state = container.read(roundEngineProvider);
    expect(state.phase, RoundPhase.roundActive);
    expect(state.roundIndex, 0);
    expect(store.events.length, 1);
    expect(container.read(todayProvider).value!.say.cursor, 1);
  });

  testWidgets('1.5 秒内连续判定两个词：每词一条记录、游标与回合一致', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpSay(tester, store: store);

    // 第一次判定后 0.9s 引擎自动进入下一词（轻反馈），1.5s 时点第二个词——
    // 距上次判定不足 2 秒，但新回合 guard 已 reset，必须被接受且只落一条记录。
    await tester.tap(find.text('说对了'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1500));
    expect(find.text('第 2/8 词'), findsOneWidget);

    await tester.tap(find.text('说对了'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1500));

    expect(store.events.length, 2);
    expect(container.read(todayProvider).value!.say.cursor, 2);
    expect(container.read(roundEngineProvider).roundIndex, 2);
  });

  testWidgets('正确反馈窗口内连点第二次：不落第二条记录', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpSay(tester, store: store);

    await tester.tap(find.text('说对了'));
    await tester.pump();
    // 第一次作答被接受后引擎进入 900ms 锁定，本页 IgnorePointer 会吞掉锁定期间
    // 的真实触点（命中测试阶段即丢弃），真实 tap 到不了记录钩子。为观测
    // 「锁定内的第二次提交不得落盘」这条不变量，这里直驱按钮回调绕过 UI 门禁：
    // 400ms > 模板 300ms 冷却，调用会经 _RecordingEngine → _submitPrompt 到达引擎。
    await tester.pump(const Duration(milliseconds: 400));
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '说对了'),
    );
    button.onPressed!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));

    expect(store.events.length, 1);
    expect(container.read(todayProvider).value!.say.cursor, 1);
  });

  testWidgets('给提示播当前词的词音', (tester) async {
    final audio = _FakeAudio();
    await _pumpSay(tester, store: InMemoryRecordStore(), audio: audio);

    await tester.tap(find.text('给提示'));
    await tester.pump();

    expect(audio.questions, isNotEmpty);
    expect(audio.questions.last.first, startsWith('assets/audio/words/'));
  });
}

class _AutoPJudge implements SpeechJudge {
  const _AutoPJudge();

  @override
  Future<PromptLevel?> judge({
    required String targetWord,
    required List<String> aliases,
  }) async =>
      PromptLevel.p;
}

/// 记录音频调用的假实现（断言题干音 / 词音 / 正误音）。
class _FakeAudio implements AudioService {
  final List<List<String?>> questions = [];
  int correct = 0;
  int incorrect = 0;
  int praise = 0;

  @override
  Future<void> playQuestion(List<String?> assetPaths) async =>
      questions.add(assetPaths);
  @override
  Future<void> playCorrect(String? assetPath) async => correct++;
  @override
  Future<void> playIncorrect(String? assetPath) async => incorrect++;
  @override
  Future<void> playPraise(List<String?> assetPaths) async => praise++;
  @override
  Future<void> playBgm(String? assetPath) async {}
  @override
  Future<void> stopBgm() async {}
  @override
  Future<void> stopQuestion() async {}
  @override
  Future<void> playApplause(String? assetPath) async {}
  @override
  Future<void> playClick(String? assetPath) async {}
  @override
  Future<void> pauseAll() async {}
  @override
  Future<void> resumeAll() async {}
  @override
  Future<void> disposeAll() async {}
}
