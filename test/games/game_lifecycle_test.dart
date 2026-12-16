import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/features/games/core/config/game_settings.dart';
import 'package:ai4asd/features/games/core/lifecycle/game_lifecycle.dart';

import '../support/game_test_support.dart';

GameLifecycleController _controller({
  required ManualGameScheduler scheduler,
  required FakeGameAudio audio,
  bool hasDemo = true,
  bool skipReward = false,
  String byeVoice = 'voice_com_bye.wav',
  required void Function(VoidCallback done) onStartDemo,
  VoidCallback? onCancelDemo,
  VoidCallback? onStartTrial,
  VoidCallback? onFinished,
}) {
  return GameLifecycleController(
    scheduler: scheduler,
    audio: audio,
    settings: const GameSettings(),
    hasDemo: hasDemo,
    skipReward: skipReward,
    byeVoice: byeVoice,
    onStartDemo: onStartDemo,
    onCancelDemo: onCancelDemo ?? () {},
    onStartTrial: onStartTrial ?? () {},
    onFinished: onFinished ?? () {},
  );
}

void main() {
  test('Welcome → Demo 跳过 → Trial → Reward 10 秒 → Bye → Home', () async {
    final scheduler = ManualGameScheduler();
    final audio = FakeGameAudio();
    var demos = 0;
    var cancels = 0;
    var trials = 0;
    var finished = 0;
    late VoidCallback demoDone;
    final lc = _controller(
      scheduler: scheduler,
      audio: audio,
      onStartDemo: (done) {
        demos++;
        demoDone = done;
      },
      onCancelDemo: () => cancels++,
      onStartTrial: () => trials++,
      onFinished: () => finished++,
    );
    addTearDown(lc.dispose);
    lc.start();
    expect(lc.phase, GamePhase.welcome);
    expect(audio.voiceLog, ['voice_com_hello.wav']);

    scheduler.advance(const Duration(seconds: 1));
    audio.completeNextVoice();
    await flush();
    expect(lc.phase, GamePhase.demo);
    expect(demos, 1);

    lc.skipDemo();
    expect(lc.phase, GamePhase.trial);
    expect(cancels, 1);
    expect(trials, 1);
    expect(demoDone, isNotNull);

    lc.roundFinished();
    expect(lc.phase, GamePhase.reward);
    expect(audio.rewardLog, ['sfx_reward_jingle.wav']);
    scheduler.advance(const Duration(seconds: 9));
    expect(lc.phase, GamePhase.reward);
    scheduler.advance(const Duration(seconds: 1));
    expect(lc.phase, GamePhase.bye);
    expect(audio.voiceLog.last, 'voice_com_bye.wav');

    scheduler.advance(const Duration(seconds: 1));
    audio.completeNextVoice();
    await flush();
    expect(lc.byeFading, isTrue);
    scheduler.advance(const Duration(milliseconds: 500));
    expect(lc.phase, GamePhase.done);
    expect(finished, 1);
  });

  test('Welcome 语音缺失时按固定 3 秒兜底', () async {
    final scheduler = ManualGameScheduler();
    final audio = FakeGameAudio()..autoCompleteVoice = true;
    final lc = _controller(
      scheduler: scheduler,
      audio: audio,
      hasDemo: false,
      onStartDemo: (_) {},
    );
    addTearDown(lc.dispose);
    lc.start();
    await flush();
    scheduler.advance(const Duration(milliseconds: 2999));
    expect(lc.phase, GamePhase.welcome);
    scheduler.advance(const Duration(milliseconds: 1));
    expect(lc.phase, GamePhase.trial);
  });

  test('g1 demo=false 直接进入 Trial；Demo 自动结束进入 Trial', () async {
    final scheduler = ManualGameScheduler();
    final audio = FakeGameAudio()..autoCompleteVoice = true;
    var cancels = 0;
    var trials = 0;
    late VoidCallback demoDone;
    final noDemo = _controller(
      scheduler: scheduler,
      audio: audio,
      hasDemo: false,
      onStartDemo: (_) {},
      onCancelDemo: () => cancels++,
      onStartTrial: () => trials++,
    );
    addTearDown(noDemo.dispose);
    noDemo.start();
    await flush();
    scheduler.advance(const Duration(seconds: 3));
    expect(noDemo.phase, GamePhase.trial);
    expect(trials, 1);
    expect(cancels, 0);

    final scheduler2 = ManualGameScheduler();
    final audio2 = FakeGameAudio()..autoCompleteVoice = true;
    final withDemo = _controller(
      scheduler: scheduler2,
      audio: audio2,
      onStartDemo: (done) => demoDone = done,
      onCancelDemo: () => cancels++,
    );
    addTearDown(withDemo.dispose);
    withDemo.start();
    await flush();
    scheduler2.advance(const Duration(seconds: 3));
    expect(withDemo.phase, GamePhase.demo);
    demoDone();
    expect(withDemo.phase, GamePhase.trial);
    expect(cancels, 1);
  });

  test('Bye 语音可覆盖（g4）且 skipReward 直接进 Bye', () async {
    final scheduler = ManualGameScheduler();
    final audio = FakeGameAudio();
    final lc = _controller(
      scheduler: scheduler,
      audio: audio,
      hasDemo: false,
      skipReward: true,
      byeVoice: 'voice_g4_end_01.wav',
      onStartDemo: (_) {},
    );
    addTearDown(lc.dispose);
    lc.start();
    scheduler.advance(const Duration(seconds: 1));
    audio.completeNextVoice();
    await flush();
    expect(lc.phase, GamePhase.trial);

    lc.roundFinished();
    expect(lc.phase, GamePhase.bye);
    expect(audio.rewardLog, isEmpty);
    expect(audio.voiceLog.last, 'voice_g4_end_01.wav');
  });

  test('Trial 阶段外 roundFinished 不生效', () async {
    final scheduler = ManualGameScheduler();
    final audio = FakeGameAudio();
    final lc = _controller(
      scheduler: scheduler,
      audio: audio,
      onStartDemo: (_) {},
    );
    addTearDown(lc.dispose);
    lc.roundFinished();
    expect(lc.phase, GamePhase.welcome);
  });
}
