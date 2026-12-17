import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/features/games/core/assets/huihui_player.dart';
import 'package:ai4asd/features/games/core/config/game_config_repository.dart';
import 'package:ai4asd/features/games/core/config/game_settings.dart';
import 'package:ai4asd/features/games/core/lifecycle/game_shell_screen.dart';

import '../support/game_test_support.dart';

class _ThrowingConfigRepository extends GameConfigRepository {
  _ThrowingConfigRepository(Directory dir) : super(gamesDir: dir);

  @override
  Future<GameConfig> load(String gameId) async {
    throw StateError('bootstrap boom');
  }
}

/// 模拟生产 AudioplayersGameAudio：stopVoice/stopAll 会同步完成挂起的语音 Future。
class _CompletingStopAudio extends FakeGameAudio {
  @override
  void stopVoice() {
    super.stopVoice();
    completeAllVoices();
  }

  @override
  void stopAll() {
    super.stopAll();
    completeAllVoices();
  }
}

typedef _ShellHarness = ({GameTestEnv env, GoRouter router});

Future<_ShellHarness> _pumpShell(WidgetTester tester, String location) async {
  final env = GameTestEnv();
  addTearDown(env.dispose);
  env.audio.autoCompleteVoice = true;
  final router = await pumpGameShell(
    tester,
    initialLocation: location,
    gamesDir: env.gamesDir,
    scheduler: env.scheduler,
    audio: env.audio,
    assetLoader: (key) async => File(key).readAsStringSync(),
  );
  return (env: env, router: router);
}

Future<void> _advanceToDemo(WidgetTester tester, GameTestEnv env) async {
  env.scheduler.advance(const Duration(seconds: 3));
  await flush();
  await tester.pump();
  await flush();
  await tester.pump();
}

void main() {
  testWidgets('GameShell g1 完整一轮：Welcome→Trial→S6→Bye→/games 并落盘',
      (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    env.audio.autoCompleteSegments = true;
    await pumpGameShell(
      tester,
      initialLocation: '/games/g1/pick',
      gamesDir: env.gamesDir,
      scheduler: env.scheduler,
      audio: env.audio,
      assetLoader: (key) async => File(key).readAsStringSync(),
    );
    expect(find.byKey(const ValueKey('game-welcome')), findsOneWidget);
    expect(find.byKey(const ValueKey('game-back-button')), findsOneWidget);
    // Welcome 3 秒兜底（autoCompleteVoice 立即完成视为缺失）→ g1 pick 进入 Demo
    env.scheduler.advance(const Duration(seconds: 3));
    await flush();
    await tester.pump();
    await flush();
    await tester.pump();
    expect(find.byKey(const ValueKey('game-welcome')), findsNothing);
    expect(find.byKey(const ValueKey('game-back-button')), findsOneWidget);
    // 点跳过 Demo 进入 Trial
    expect(find.byKey(const ValueKey('game-skip-button')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('game-skip-button')));
    await tester.pump();
    await flush();
    await tester.pump();

    Finder optionFinder() => find.byWidgetPredicate((w) {
          final key = w.key;
          return key is ValueKey<String> &&
              key.value.startsWith('g1-option-');
        });

    for (var trial = 0; trial < 4; trial++) {
      await flush();
      await tester.pump();
      expect(optionFinder(), findsWidgets, reason: 'trial ${trial + 1}');
      await tester.tap(optionFinder().first);
      await flush();
      await tester.pump();
      expect(find.byKey(const ValueKey('g1-continue')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('g1-continue')));
      await flush();
      await tester.pump();
      env.scheduler.advance(const Duration(seconds: 10));
      await flush();
      await tester.pump();
    }
    // 最后一题 S6 结束 → g1 直接 Bye；bye 语音缺失 3 秒兜底 + 500ms 渐暗
    expect(find.byKey(const ValueKey('game-bye')), findsOneWidget);
    expect(find.byKey(const ValueKey('game-back-button')), findsOneWidget);
    env.scheduler.advance(const Duration(seconds: 3));
    await tester.pump();
    env.scheduler.advance(const Duration(milliseconds: 500));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('games-home-stub'), findsOneWidget);
    expect(env.todayEvents.length, 4);
    expect(File('${env.gamesDir.path}/progress.json').existsSync(), isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('装配异常：写 game_error.log 并回 /games 不二次抛出', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final router = await pumpGameShell(
      tester,
      initialLocation: '/games/g1/pick',
      gamesDir: env.gamesDir,
      scheduler: env.scheduler,
      audio: env.audio,
      assetLoader: (key) async => File(key).readAsStringSync(),
      configRepository: _ThrowingConfigRepository(env.gamesDir),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/games');
    expect(find.text('games-home-stub'), findsOneWidget);
    final log = File('${env.gamesDir.path}/game_error.log');
    expect(log.existsSync(), isTrue);
    expect(log.readAsStringSync(), contains('bootstrap boom'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('g3 内页暂停 × 前后台：恢复权不被抢占', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    await pumpGameShell(
      tester,
      initialLocation: '/games/g3/turn',
      gamesDir: env.gamesDir,
      scheduler: env.scheduler,
      audio: env.audio,
      assetLoader: (key) async => File(key).readAsStringSync(),
    );
    // Welcome 3 秒兜底 → Demo → 跳过 Demo → Trial
    env.scheduler.advance(const Duration(seconds: 3));
    await flush();
    await tester.pump();
    await flush();
    await tester.pump();
    expect(find.byKey(const ValueKey('game-skip-button')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('game-skip-button')));
    await tester.pump();
    await flush();
    env.scheduler.advance(const Duration(milliseconds: 700));
    await tester.pump();
    expect(env.scheduler.isPaused, isFalse);

    // g3 内页暂停：长按左下角热区 3 秒
    final pauseCenter = tester.getCenter(
      find.byKey(const ValueKey('g3-pause-hotspot')),
    );
    final pauseGesture = await tester.startGesture(pauseCenter);
    await tester.pump();
    env.scheduler.advance(const Duration(milliseconds: 2999));
    await tester.pump();
    env.scheduler.advance(const Duration(milliseconds: 1));
    await tester.pump();
    await pauseGesture.up();
    await tester.pump();
    expect(env.scheduler.isPaused, isTrue);
    expect(find.byKey(const ValueKey('g3-continue')), findsOneWidget);
    final pauseCallsAfterG3 = env.audio.pauseAllCalls;

    // g3 已暂停时切后台再回前台，不应恢复调度器或音频。
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(env.scheduler.isPaused, isTrue);
    expect(find.byKey(const ValueKey('g3-continue')), findsOneWidget);
    expect(env.audio.pauseAllCalls, pauseCallsAfterG3);
    expect(env.audio.resumeAllCalls, 0);

    // 仅 g3 自己的“继续”恢复调度器与音频。
    await tester.tap(find.byKey(const ValueKey('g3-continue')));
    await tester.pump();
    expect(env.scheduler.isPaused, isFalse);
    expect(env.audio.resumeAllCalls, 1);
    expect(find.byKey(const ValueKey('g3-continue')), findsNothing);

    // 未暂停时前后台切换仍能正常暂停/恢复。
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(env.scheduler.isPaused, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(env.scheduler.isPaused, isFalse);
    expect(env.audio.resumeAllCalls, 2);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('未知 gameId 回 /games 不显示错误页', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final router = await pumpGameShell(
      tester,
      initialLocation: '/games/unknown/pick',
      gamesDir: env.gamesDir,
      scheduler: env.scheduler,
      audio: env.audio,
      assetLoader: (key) async => File(key).readAsStringSync(),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('games-home-stub'), findsOneWidget);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/games');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('按 modeId 进入对应模式', (tester) async {
    final animalsEnv = GameTestEnv();
    addTearDown(animalsEnv.dispose);
    animalsEnv.audio.autoCompleteVoice = true;
    await pumpGameShell(
      tester,
      initialLocation: '/games/g5/animals',
      gamesDir: animalsEnv.gamesDir,
      scheduler: animalsEnv.scheduler,
      audio: animalsEnv.audio,
      assetLoader: (key) async => File(key).readAsStringSync(),
    );
    await _advanceToDemo(tester, animalsEnv);
    await tester.tap(find.byKey(const ValueKey('game-skip-button')));
    await tester.pump();
    await flush();
    await tester.pump();
    expect(find.byKey(const ValueKey('g5-animal-cat')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    final songEnv = GameTestEnv();
    addTearDown(songEnv.dispose);
    songEnv.audio.autoCompleteVoice = true;
    await pumpGameShell(
      tester,
      initialLocation: '/games/g5/song',
      gamesDir: songEnv.gamesDir,
      scheduler: songEnv.scheduler,
      audio: songEnv.audio,
      assetLoader: (key) async => File(key).readAsStringSync(),
    );
    await _advanceToDemo(tester, songEnv);
    await tester.tap(find.byKey(const ValueKey('game-skip-button')));
    await tester.pump();
    await flush();
    await tester.pump();
    expect(find.byKey(const ValueKey('g5-lyrics')), findsOneWidget);
    expect(find.textContaining('一闪一闪亮晶晶'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('无效 modeId 回退首模式', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    await pumpGameShell(
      tester,
      initialLocation: '/games/g5/not-a-mode',
      gamesDir: env.gamesDir,
      scheduler: env.scheduler,
      audio: env.audio,
      assetLoader: (key) async => File(key).readAsStringSync(),
    );
    await _advanceToDemo(tester, env);
    await tester.tap(find.byKey(const ValueKey('game-skip-button')));
    await tester.pump();
    await flush();
    await tester.pump();
    expect(find.byKey(const ValueKey('g5-animal-cat')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('游戏页系统返回键被拦截', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final router = await pumpGameShell(
      tester,
      initialLocation: '/games/g1/pick',
      gamesDir: env.gamesDir,
      scheduler: env.scheduler,
      audio: env.audio,
      assetLoader: (key) async => File(key).readAsStringSync(),
    );
    expect(find.byType(GameShellScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(router.routerDelegate.currentConfiguration.uri.path,
        '/games/g1/pick');
    expect(find.byType(GameShellScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('五个游戏 id 均显示返回按钮', (tester) async {
    for (final location in const [
      '/games/g1/pick',
      '/games/g2/tap',
      '/games/g3/turn',
      '/games/g4/click',
      '/games/g5/animals',
    ]) {
      await _pumpShell(tester, location);
      expect(
        find.byKey(const ValueKey('game-back-button')),
        findsOneWidget,
        reason: location,
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('Welcome 阶段返回按钮可点：停音频并回 /games', (tester) async {
    final h = await _pumpShell(tester, '/games/g4/click');
    expect(find.byKey(const ValueKey('game-welcome')), findsOneWidget);
    expect(find.byKey(const ValueKey('game-back-button')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('game-back-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(h.router.routerDelegate.currentConfiguration.uri.path, '/games');
    expect(find.text('games-home-stub'), findsOneWidget);
    expect(h.env.audio.stopAllCalls, greaterThanOrEqualTo(1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Demo 阶段：跳过胶囊右上角 180×120，返回按钮左上角 120×120',
      (tester) async {
    tester.view.physicalSize = const Size(1920, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final h = await _pumpShell(tester, '/games/g4/click');
    await _advanceToDemo(tester, h.env);
    expect(find.byKey(const ValueKey('game-skip-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('game-back-button')), findsOneWidget);
    expect(
      tester.getRect(find.byKey(const ValueKey('game-back-button'))),
      const Rect.fromLTWH(24, 24, 120, 120),
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('game-skip-button'))),
      const Rect.fromLTWH(1716, 24, 180, 120),
    );
    await tester.tap(find.byKey(const ValueKey('game-back-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(h.router.routerDelegate.currentConfiguration.uri.path, '/games');
    expect(h.env.audio.stopAllCalls, greaterThanOrEqualTo(1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Trial 中途返回：停音频回 /games、事件保留',
      (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final router = await pumpGameShell(
      tester,
      initialLocation: '/games/g1/pick',
      gamesDir: env.gamesDir,
      scheduler: env.scheduler,
      audio: env.audio,
      assetLoader: (key) async => File(key).readAsStringSync(),
    );
    env.scheduler.advance(const Duration(seconds: 3));
    await flush();
    await tester.pump();
    await flush();
    await tester.pump();
    // g1 pick 现在有 Demo：先点跳过进入 Trial
    await tester.tap(find.byKey(const ValueKey('game-skip-button')));
    await tester.pump();
    await flush();
    await tester.pump();
    final optionFinder = find.byWidgetPredicate((w) {
      final key = w.key;
      return key is ValueKey<String> && key.value.startsWith('g1-option-');
    });
    expect(optionFinder, findsWidgets);
    await tester.tap(optionFinder.first);
    await flush();
    await tester.pump();
    expect(find.byKey(const ValueKey('g1-continue')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('g1-continue')));
    await flush();
    await tester.pump();
    expect(env.todayEvents.length, 1);
    expect(find.byKey(const ValueKey('game-back-button')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('game-back-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(router.routerDelegate.currentConfiguration.uri.path, '/games');
    expect(env.audio.stopAllCalls, greaterThanOrEqualTo(1));
    expect(env.todayEvents.length, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Demo 讲解中返回：迟到语音完成不启动动画、不播任务音', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final audio = _CompletingStopAudio();
    final router = await pumpGameShell(
      tester,
      initialLocation: '/games/g1/pick',
      gamesDir: env.gamesDir,
      scheduler: env.scheduler,
      audio: audio,
      assetLoader: (key) async => File(key).readAsStringSync(),
    );
    // Welcome 语音未完成：3 秒兜底 → 进入 Demo，讲解语音挂起
    env.scheduler.advance(const Duration(seconds: 3));
    await flush();
    await tester.pump();
    expect(find.byKey(const ValueKey('game-skip-button')), findsOneWidget);
    expect(audio.voiceLog.last, 'voice_g1_demo_pick.wav');

    // 返回：stopAll 同步完成挂起的讲解语音，迟到完成不得启动 Demo 动画
    await tester.tap(find.byKey(const ValueKey('game-back-button')));
    await tester.pump();
    await flush();
    await tester.pump(const Duration(milliseconds: 50));
    expect(router.routerDelegate.currentConfiguration.uri.path, '/games');
    expect(find.text('games-home-stub'), findsOneWidget);
    expect(audio.voiceLog, isNot(contains('voice_g1_ask_01.wav')));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reward 阶段返回按钮可点：停音频并回 /games', (tester) async {
    final h = await _pumpShell(tester, '/games/g4/click');
    await _advanceToDemo(tester, h.env);
    await tester.tap(find.byKey(const ValueKey('game-skip-button')));
    await tester.pump();
    await flush();
    await tester.pump();
    expect(find.byKey(const ValueKey('g4-food-fish')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('g4-food-fish')));
    await tester.pump();
    h.env.scheduler.advance(const Duration(milliseconds: 400));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('g4-cut-area')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('g4-cook-area')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('g4-blow-area')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('g4-feed-area')));
    await flush();
    await tester.pump();

    expect(find.byKey(const ValueKey('game-reward')), findsOneWidget);
    expect(find.byKey(const ValueKey('game-back-button')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('game-back-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(h.router.routerDelegate.currentConfiguration.uri.path, '/games');
    expect(h.env.audio.stopAllCalls, greaterThanOrEqualTo(1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Shell 覆盖层阶段全舞台仅一只灰灰（场景灰灰在覆盖层下隐藏）',
      (tester) async {
    // Welcome：五个游戏都只有覆盖层那一只灰灰。
    for (final location in const [
      '/games/g1/pick',
      '/games/g2/tap',
      '/games/g3/turn',
      '/games/g4/click',
      '/games/g5/animals',
    ]) {
      await _pumpShell(tester, location);
      expect(find.byType(HuihuiPlayer), findsOneWidget, reason: '$location welcome');
      await tester.pumpWidget(const SizedBox());
    }

    // g4 Reward：只有覆盖层 dance 灰灰；随后 Bye 只有 sleepy 灰灰。
    final h = await _pumpShell(tester, '/games/g4/click');
    await _advanceToDemo(tester, h.env);
    await tester.tap(find.byKey(const ValueKey('game-skip-button')));
    await tester.pump();
    await flush();
    await tester.pump();
    expect(find.byType(HuihuiPlayer), findsOneWidget, reason: 'g4 trial');
    await tester.tap(find.byKey(const ValueKey('g4-food-fish')));
    await tester.pump();
    h.env.scheduler.advance(const Duration(milliseconds: 400));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('g4-cut-area')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('g4-cook-area')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('g4-blow-area')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('g4-feed-area')));
    await flush();
    await tester.pump();
    expect(find.byKey(const ValueKey('game-reward')), findsOneWidget);
    expect(find.byType(HuihuiPlayer), findsOneWidget, reason: 'g4 reward');

    h.env.scheduler.advance(const Duration(seconds: 10));
    await tester.pump();
    expect(find.byKey(const ValueKey('game-bye')), findsOneWidget);
    expect(find.byType(HuihuiPlayer), findsOneWidget, reason: 'g4 bye');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('g3 暂停遮罩下返回按钮可点：恢复调度器、停音频并回 /games',
      (tester) async {
    final h = await _pumpShell(tester, '/games/g3/turn');
    await _advanceToDemo(tester, h.env);
    expect(find.byKey(const ValueKey('game-skip-button')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('game-skip-button')));
    await tester.pump();
    await flush();
    h.env.scheduler.advance(const Duration(milliseconds: 700));
    await tester.pump();

    final pauseCenter = tester.getCenter(
      find.byKey(const ValueKey('g3-pause-hotspot')),
    );
    final pauseGesture = await tester.startGesture(pauseCenter);
    await tester.pump();
    h.env.scheduler.advance(const Duration(milliseconds: 3000));
    await tester.pump();
    await pauseGesture.up();
    await tester.pump();
    expect(h.env.scheduler.isPaused, isTrue);
    expect(find.byKey(const ValueKey('g3-continue')), findsOneWidget);
    expect(find.byKey(const ValueKey('game-back-button')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('game-back-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(h.router.routerDelegate.currentConfiguration.uri.path, '/games');
    // GoRouter 页面切换动画（300ms）结束后旧游戏页才卸载。
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('g3-continue')), findsNothing);
    expect(h.env.scheduler.isPaused, isFalse);
    expect(h.env.audio.stopAllCalls, greaterThanOrEqualTo(1));
    await tester.pumpWidget(const SizedBox());
  });
}
