import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../audio/game_audio.dart';
import '../config/game_settings.dart';
import 'game_scheduler.dart';

enum GamePhase { welcome, demo, trial, reward, bye, done }

extension GamePhasePresentation on GamePhase {
  /// Welcome / Reward / Bye 由统一壳覆盖层渲染居中的灰灰；
  /// 这些阶段隐藏游戏场景内的灰灰，避免全舞台同时出现两只。
  bool get showsSceneHuihui =>
      this != GamePhase.welcome &&
      this != GamePhase.reward &&
      this != GamePhase.bye;
}

/// 每个游戏的场景/试次适配器（由 gN_screen.dart 实现）。
abstract class GameRuntime {
  Widget buildScene(BuildContext context, GamePhase phase);
  void startDemo(VoidCallback onDone);
  void cancelDemo();
  void startTrial();
  void dispose();
}

/// 五阶段生命周期控制器：Welcome →（Demo）→ Trial → Reward → Bye。
///
/// - Welcome/Bye 语音播完进入下一阶段；语音缺失（Future 立即完成）时按
///   固定 3 秒兜底计时。
/// - Reward 固定 10 秒，不可跳过；g1 传 skipReward=true 不走 Reward。
class GameLifecycleController extends ChangeNotifier {
  GameLifecycleController({
    required this.scheduler,
    required this.audio,
    required this.settings,
    required this.hasDemo,
    required this.skipReward,
    required this.byeVoice,
    this.welcomeVoice = 'voice_com_hello.wav',
    this.rewardSfx = 'sfx_reward_jingle.wav',
    this.welcomeFallback = const Duration(seconds: 3),
    this.byeFallback = const Duration(seconds: 3),
    this.rewardDuration = const Duration(seconds: 10),
    this.byeFadeDuration = const Duration(milliseconds: 500),
    required this.onStartDemo,
    required this.onCancelDemo,
    required this.onStartTrial,
    required this.onFinished,
  });

  final GameScheduler scheduler;
  final GameAudio audio;
  final GameSettings settings;
  final bool hasDemo;
  final bool skipReward;
  final String byeVoice;
  final String welcomeVoice;
  final String rewardSfx;
  final Duration welcomeFallback;
  final Duration byeFallback;
  final Duration rewardDuration;
  final Duration byeFadeDuration;
  final void Function(VoidCallback done) onStartDemo;
  final VoidCallback onCancelDemo;
  final VoidCallback onStartTrial;
  final VoidCallback onFinished;

  GamePhase _phase = GamePhase.welcome;
  bool _started = false;
  bool _disposed = false;
  bool _byeFading = false;

  GamePhase get phase => _phase;
  bool get byeFading => _byeFading;

  void start() {
    if (_started || _disposed) return;
    _started = true;
    _phase = GamePhase.welcome;
    notifyListeners();
    _awaitVoiceWithFallback(welcomeVoice, welcomeFallback, _afterWelcome);
  }

  void _afterWelcome() {
    if (_disposed) return;
    if (hasDemo) {
      _phase = GamePhase.demo;
      notifyListeners();
      onStartDemo(_finishDemo);
    } else {
      _enterTrial();
    }
  }

  void _finishDemo() {
    if (_disposed || _phase != GamePhase.demo) return;
    onCancelDemo();
    _enterTrial();
  }

  /// 跳过 Demo：仅 demo 阶段有效。
  void skipDemo() {
    if (_disposed || _phase != GamePhase.demo) return;
    onCancelDemo();
    _enterTrial();
  }

  void _enterTrial() {
    _phase = GamePhase.trial;
    notifyListeners();
    onStartTrial();
  }

  /// 游戏控制器在 Trial 全部题目结束时调用。
  void roundFinished({bool skipReward = false}) {
    if (_disposed || _phase != GamePhase.trial) return;
    if (skipReward || this.skipReward) {
      _enterBye();
      return;
    }
    _phase = GamePhase.reward;
    notifyListeners();
    unawaited(audio.playReward(rewardSfx));
    scheduler.schedule(rewardDuration, () {
      if (_disposed) return;
      _enterBye();
    });
  }

  void _enterBye() {
    _phase = GamePhase.bye;
    _byeFading = false;
    notifyListeners();
    _awaitVoiceWithFallback(byeVoice, byeFallback, () {
      if (_disposed) return;
      _byeFading = true;
      notifyListeners();
      scheduler.schedule(byeFadeDuration, () {
        if (_disposed) return;
        _phase = GamePhase.done;
        notifyListeners();
        onFinished();
      });
    });
  }

  void _awaitVoiceWithFallback(
    String ref,
    Duration fallback,
    VoidCallback next,
  ) {
    final started = scheduler.now();
    var fired = false;
    GameTimer? timer;
    void fire() {
      if (fired || _disposed) return;
      fired = true;
      timer?.cancel();
      next();
    }

    timer = scheduler.schedule(fallback, fire);
    unawaited(audio.playVoice(ref, queue: false, interrupt: true).then((_) {
      if (fired || _disposed) return;
      final elapsed = scheduler.now().difference(started);
      if (elapsed < const Duration(milliseconds: 50)) {
        // 立即完成视为资源缺失：保持 fallback 计时到固定时长。
        return;
      }
      fire();
    }));
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
