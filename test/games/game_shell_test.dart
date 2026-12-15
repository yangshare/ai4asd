import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/features/games/core/lifecycle/game_shell_screen.dart';

import '../support/game_test_support.dart';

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
