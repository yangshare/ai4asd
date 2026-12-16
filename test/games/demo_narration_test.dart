import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/features/games/core/config/game_settings.dart';
import 'package:ai4asd/features/games/core/lifecycle/demo_narration.dart';

import '../support/game_test_support.dart';

void main() {
  test('讲解关闭或 voiceRef 为空时立即回调且不播音', () {
    final audio = FakeGameAudio();
    var called = 0;
    playDemoNarration(
      audio: audio,
      settings: const GameSettings(demoVoiceEnabled: false),
      voiceRef: 'voice_demo.wav',
      isCurrent: () => true,
      onDone: () => called++,
    );
    playDemoNarration(
      audio: audio,
      settings: const GameSettings(),
      voiceRef: '',
      isCurrent: () => true,
      onDone: () => called++,
    );
    expect(called, 2);
    expect(audio.voiceLog, isEmpty);
  });

  test('讲解播完才回调；isCurrent 为 false 时丢弃过期完成', () async {
    final audio = FakeGameAudio();
    var current = true;
    var called = 0;
    playDemoNarration(
      audio: audio,
      settings: const GameSettings(),
      voiceRef: 'voice_demo.wav',
      isCurrent: () => current,
      onDone: () => called++,
    );
    expect(audio.voiceLog, ['voice_demo.wav']);
    expect(called, 0);
    audio.completeNextVoice();
    await flush();
    expect(called, 1);

    var cancelledCalls = 0;
    playDemoNarration(
      audio: audio,
      settings: const GameSettings(),
      voiceRef: 'voice_demo2.wav',
      isCurrent: () => current,
      onDone: () => cancelledCalls++,
    );
    current = false;
    audio.completeNextVoice();
    await flush();
    expect(cancelledCalls, 0);
  });

  test('资源缺失立即完成时仍回调进入动画', () async {
    final audio = FakeGameAudio()..autoCompleteVoice = true;
    var called = 0;
    playDemoNarration(
      audio: audio,
      settings: const GameSettings(),
      voiceRef: 'voice_missing.wav',
      isCurrent: () => true,
      onDone: () => called++,
    );
    expect(called, 0);
    await flush();
    expect(called, 1);
  });
}
