import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/g1_config.dart';
import '../config/g2_config.dart';
import '../config/g3_config.dart';
import '../config/g4_config.dart';
import '../config/g5_config.dart';
import '../../g1/g1_screen.dart';
import '../../g2/g2_screen.dart';
import '../../g3/g3_screen.dart';
import '../../g4/g4_screen.dart';
import '../../g5/g5_screen.dart';
import '../stage/game_stage.dart';
import '../widgets/game_back_button.dart';
import '../widgets/game_celebration.dart';
import '../widgets/game_skip_button.dart';
import '../assets/huihui_player.dart';
import '../audio/game_audio.dart';
import '../games_providers.dart';
import 'game_lifecycle.dart';
import 'game_scheduler.dart';

/// 五个游戏的统一壳：加载配置/进度、装配 Runtime 与生命周期、
/// 阶段覆盖层、返回/跳过按钮、前后台暂停与系统返回拦截。
class GameShellScreen extends ConsumerStatefulWidget {
  const GameShellScreen({super.key, required this.gameId});

  final String gameId;

  @override
  ConsumerState<GameShellScreen> createState() => _GameShellScreenState();
}

class _GameShellScreenState extends ConsumerState<GameShellScreen>
    with WidgetsBindingObserver {
  static const Set<String> _knownGames = {'g1', 'g2', 'g3', 'g4', 'g5'};

  bool _loading = true;
  bool _invalid = false;
  GameRuntime? _runtime;
  GameLifecycleController? _lifecycle;
  bool _appPaused = false;
  GameScheduler? _scheduler;
  GameAudio? _audio;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!_knownGames.contains(widget.gameId)) {
      _invalid = true;
      _loading = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go('/games');
      });
      return;
    }
    _scheduler = ref.read(gameSchedulerProvider);
    _audio = ref.read(gameAudioProvider);
    unawaited(_bootstrap());
  }

  Future<void> _bootstrap() async {
    try {
      final repo = ref.read(gameConfigRepositoryProvider);
      final progressStore = ref.read(gameProgressStoreProvider);
      final config = await repo.load(widget.gameId);
      final progress = await progressStore.load(
        widget.gameId,
        defaultLevelId: config.levelIds.isNotEmpty
            ? config.levelIds.first
            : 'L1',
      );
      if (!mounted) return;
      final settings = ref.read(gameSettingsProvider);
      final dataStore = ref.read(gameDataStoreProvider);
      final random = ref.read(gameRandomProvider);
      final scheduler = _scheduler!;
      final audio = _audio!;
      late GameRuntime runtime;
      late GameLifecycleController lifecycle;
      late bool hasDemo;
      late bool skipReward;
      late String byeVoice;

      GameLifecycleController buildLifecycle() {
        return GameLifecycleController(
          scheduler: scheduler,
          audio: audio,
          settings: settings,
          hasDemo: hasDemo,
          skipReward: skipReward,
          byeVoice: byeVoice,
          onStartDemo: (done) => runtime.startDemo(done),
          onCancelDemo: () => runtime.cancelDemo(),
          onStartTrial: () => runtime.startTrial(),
          onFinished: () {
            if (mounted) context.go('/games');
          },
        );
      }

      switch (config) {
        case G1Config c:
          final level1 = c.levelById(progress.levelId);
          hasDemo = level1.demo;
          skipReward = true;
          byeVoice = 'voice_com_bye.wav';
          lifecycle = buildLifecycle();
          runtime = G1Runtime(
            config: c,
            level: level1,
            initialProgress: progress,
            scheduler: scheduler,
            audio: audio,
            dataStore: dataStore,
            progressStore: progressStore,
            settings: settings,
            random: random,
            onRoundFinished: () => lifecycle.roundFinished(skipReward: true),
          );
          break;
        case G2Config c:
          final level2 = c.levelById(progress.levelId);
          hasDemo = true;
          skipReward = false;
          byeVoice = 'voice_com_bye.wav';
          lifecycle = buildLifecycle();
          runtime = G2Runtime(
            config: c,
            level: level2,
            initialProgress: progress,
            scheduler: scheduler,
            audio: audio,
            dataStore: dataStore,
            progressStore: progressStore,
            settings: settings,
            random: random,
            onRoundFinished: () => lifecycle.roundFinished(),
          );
          break;
        case G3Config c:
          final level3 = c.levelById(progress.levelId);
          hasDemo = true;
          skipReward = false;
          byeVoice = 'voice_com_bye.wav';
          lifecycle = buildLifecycle();
          runtime = G3Runtime(
            config: c,
            level: level3,
            initialProgress: progress,
            scheduler: scheduler,
            audio: audio,
            dataStore: dataStore,
            progressStore: progressStore,
            settings: settings,
            random: random,
            onRoundFinished: () => lifecycle.roundFinished(),
          );
          break;
        case G4Config c:
          final level4 = c.levelById(progress.levelId);
          hasDemo = true;
          skipReward = false;
          byeVoice = c.endVoice.isNotEmpty
              ? c.endVoice
              : 'voice_com_bye.wav';
          lifecycle = buildLifecycle();
          runtime = G4Runtime(
            config: c,
            level: level4,
            initialProgress: progress,
            scheduler: scheduler,
            audio: audio,
            dataStore: dataStore,
            progressStore: progressStore,
            settings: settings,
            random: random,
            onRoundFinished: () => lifecycle.roundFinished(),
          );
          break;
        case G5Config c:
          final level5 = c.levelById(progress.levelId);
          hasDemo = true;
          skipReward = false;
          byeVoice = 'voice_com_bye.wav';
          lifecycle = buildLifecycle();
          runtime = G5Runtime(
            config: c,
            level: level5,
            initialProgress: progress,
            scheduler: scheduler,
            audio: audio,
            dataStore: dataStore,
            progressStore: progressStore,
            settings: settings,
            random: random,
            onRoundFinished: () => lifecycle.roundFinished(),
          );
          break;
        default:
          throw StateError('未知配置类型: ${config.runtimeType}');
      }

      _lifecycle = lifecycle;
      _runtime = runtime;
      if (!mounted) return;
      setState(() => _loading = false);
      lifecycle.start();
    } catch (e) {
      debugPrint('游戏装配失败(${widget.gameId}): $e');
      try {
        ref
            .read(gameDataStoreProvider)
            .logError('游戏装配失败(${widget.gameId}): $e');
      } catch (_) {
        // 数据目录不可用等情况下不再二次抛出。
      }
      if (!mounted) return;
      setState(() {
        _loading = false;
        _invalid = true;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go('/games');
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_lifecycle == null) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      final scheduler = _scheduler;
      if (scheduler == null || scheduler.isPaused) return;
      _appPaused = true;
      scheduler.pause();
      final audio = _audio;
      if (audio != null) unawaited(audio.pauseAll());
    } else if (state == AppLifecycleState.resumed) {
      if (!_appPaused) return;
      _appPaused = false;
      _scheduler?.resume();
      final audio = _audio;
      if (audio != null) unawaited(audio.resumeAll());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _runtime?.dispose();
    _lifecycle?.dispose();
    _scheduler?.resume();
    _audio?.stopAll();
    super.dispose();
  }

  void _exitToGames() {
    _runtime?.cancelDemo();
    _audio?.stopAll();
    _scheduler?.resume();
    if (mounted) context.go('/games');
  }

  @override
  Widget build(BuildContext context) {
    final lifecycle = _lifecycle;
    final runtime = _runtime;
    if (_invalid || _loading || lifecycle == null || runtime == null) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (_, _) {},
        child: const Scaffold(
          backgroundColor: Colors.black,
          body: SizedBox.expand(),
        ),
      );
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (_, _) {},
      child: Scaffold(
        backgroundColor: Colors.black,
        body: GameStage(
          child: AnimatedBuilder(
            animation: lifecycle,
            builder: (context, _) {
              final phase = lifecycle.phase;
              return Stack(
                children: [
                  Positioned.fill(
                    child: runtime.buildScene(context, phase),
                  ),
                  if (phase == GamePhase.welcome) const _WelcomeOverlay(),
                  if (phase == GamePhase.demo)
                    Positioned(
                      right: 24,
                      top: 24,
                      child: GameSkipButton(
                        key: const ValueKey('game-skip-button'),
                        onTap: lifecycle.skipDemo,
                      ),
                    ),
                  if (phase == GamePhase.reward) const _RewardOverlay(),
                  if (phase == GamePhase.bye)
                    _ByeOverlay(fading: lifecycle.byeFading),
                  Positioned(
                    left: 24,
                    top: 24,
                    child: GameBackButton(
                      key: const ValueKey('game-back-button'),
                      onTap: _exitToGames,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _WelcomeOverlay extends StatelessWidget {
  const _WelcomeOverlay();

  @override
  Widget build(BuildContext context) {
    return const Positioned.fill(
      child: ColoredBox(
        color: Color(0x66000000),
        child: Center(
          child: HuihuiPlayer(
            key: ValueKey('game-welcome'),
            animId: 'walk',
            size: 480,
            afterAnimId: 'idle',
          ),
        ),
      ),
    );
  }
}

class _RewardOverlay extends StatelessWidget {
  const _RewardOverlay();

  @override
  Widget build(BuildContext context) {
    return const Positioned.fill(
      child: ColoredBox(
        color: Color(0x88000000),
        child: Stack(
          key: ValueKey('game-reward'),
          children: [
            Positioned.fill(child: GameCelebration()),
            Center(child: HuihuiPlayer(animId: 'dance', size: 520)),
          ],
        ),
      ),
    );
  }
}

class _ByeOverlay extends StatelessWidget {
  const _ByeOverlay({required this.fading});

  final bool fading;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Stack(
        key: const ValueKey('game-bye'),
        children: [
          const Positioned.fill(
            child: ColoredBox(color: Color(0x88000000)),
          ),
          const Center(child: HuihuiPlayer(animId: 'sleepy', size: 480)),
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: fading ? 1 : 0,
                duration: const Duration(milliseconds: 500),
                child: const ColoredBox(color: Colors.black),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
