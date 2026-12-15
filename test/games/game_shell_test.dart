import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/features/games/core/config/game_config_repository.dart';
import 'package:ai4asd/features/games/core/config/game_settings.dart';
import 'package:ai4asd/features/games/core/lifecycle/game_shell_screen.dart';
import 'package:ai4asd/features/games/home/parent_lock.dart';

import '../support/game_test_support.dart';

class _ThrowingConfigRepository extends GameConfigRepository {
  _ThrowingConfigRepository(Directory dir) : super(gamesDir: dir);

  @override
  Future<GameConfig> load(String gameId) async {
    throw StateError('bootstrap boom');
  }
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
      initialLocation: '/games/g1',
      gamesDir: env.gamesDir,
      scheduler: env.scheduler,
      audio: env.audio,
      assetLoader: (key) async => File(key).readAsStringSync(),
    );
    // Welcome 3 秒兜底（autoCompleteVoice 立即完成视为缺失）→ g1 L1 demo=false → Trial
    env.scheduler.advance(const Duration(seconds: 3));
    await flush();
    await tester.pump();
    await flush();
    await tester.pump();
    expect(find.byKey(const ValueKey('game-welcome')), findsNothing);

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
    env.scheduler.advance(const Duration(seconds: 3));
    await tester.pump();
    env.scheduler.advance(const Duration(milliseconds: 500));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('games-home-stub'), findsOneWidget);
    expect(env.todayEvents.length, 4);
    final progress =
        await env.progressStore.load('g1', defaultLevelId: 'L1');
    expect(progress.levelId, 'L2');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('装配异常：写 game_error.log 并回 /games 不二次抛出', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final router = await pumpGameShell(
      tester,
      initialLocation: '/games/g1',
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

  testWidgets('g3 内页暂停 × 家长锁 × 前后台：恢复权不被他人抢占', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    await pumpGameShell(
      tester,
      initialLocation: '/games/g3',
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

    // 场景 A：g3 已暂停时打开/关闭家长锁面板，不应恢复调度器或音频。
    // 长按热区依赖游戏时钟（暂停时冻结），此处直接触发解锁回调覆盖恢复语义。
    final gate = tester.widget<ParentGateHotspot>(
      find.byKey(const ValueKey('parent-gate-hotspot')),
    );
    gate.onUnlocked();
    await tester.pump();
    expect(find.text('家长操作'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('parent-close')));
    await tester.pump();
    expect(find.text('家长操作'), findsNothing);
    expect(env.scheduler.isPaused, isTrue);
    expect(find.byKey(const ValueKey('g3-continue')), findsOneWidget);
    expect(env.audio.pauseAllCalls, pauseCallsAfterG3);
    expect(env.audio.resumeAllCalls, 0);

    // 场景 B：g3 已暂停时切后台再回前台，不应恢复调度器或音频。
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(env.scheduler.isPaused, isTrue);
    expect(find.byKey(const ValueKey('g3-continue')), findsOneWidget);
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
      initialLocation: '/games/unknown',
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

  testWidgets('游戏页系统返回键被拦截', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final router = await pumpGameShell(
      tester,
      initialLocation: '/games/g1',
      gamesDir: env.gamesDir,
      scheduler: env.scheduler,
      audio: env.audio,
      assetLoader: (key) async => File(key).readAsStringSync(),
    );
    expect(find.byType(GameShellScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(router.routerDelegate.currentConfiguration.uri.path, '/games/g1');
    expect(find.byType(GameShellScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
