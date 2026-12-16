import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../audio/game_audio.dart';
import '../config/game_settings.dart';

/// 播放 Demo 讲解语音，语音播完（或跳过）后回调 [onDone]。
///
/// - [voiceRef] 为空或 [GameSettings.demoVoiceEnabled] 为 false 时同步回调；
/// - 回调前用 [isCurrent] 过滤取消/销毁后的过期完成；
/// - 资源缺失时底层 Future 立即完成，直接进入演示动画。
void playDemoNarration({
  required GameAudio audio,
  required GameSettings settings,
  required String voiceRef,
  required bool Function() isCurrent,
  required VoidCallback onDone,
}) {
  if (voiceRef.isEmpty || !settings.demoVoiceEnabled) {
    onDone();
    return;
  }
  unawaited(
    audio.playVoice(voiceRef, queue: false, interrupt: true).then((_) {
      if (!isCurrent()) return;
      onDone();
    }),
  );
}
