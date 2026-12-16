import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/core/audio/silent_audio_service.dart';
import 'package:ai4asd/core/clock.dart';
import 'package:ai4asd/core/eval/eval_store.dart';
import 'package:ai4asd/core/record/record_store.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/features/games/core/games_providers.dart';
import 'package:ai4asd/features/games/home/games_home_screen.dart';
import 'package:ai4asd/features/today/today_screen.dart';

import '../support/game_test_support.dart';
import '../support/test_data.dart';

void main() {
  testWidgets('今日计划 AppBar 游戏图标进入 /games', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = PrefsService(await SharedPreferences.getInstance());
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(path: '/', builder: (_, _) => const TodayScreen()),
        GoRoute(
          path: '/games',
          builder: (_, _) => const Scaffold(body: Text('games-stub')),
        ),
      ],
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        evalStoreProvider.overrideWithValue(InMemoryEvalStore()),
        recordStoreProvider.overrideWithValue(InMemoryRecordStore()),
        wordBankRepositoryProvider
            .overrideWithValue(const FakeWordBankRepository()),
        nowProvider.overrideWithValue(() => DateTime(2026, 12, 12, 9)),
        audioServiceProvider.overrideWithValue(SilentAudioService()),
      ],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始今天的训练'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('today-games-entry')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('today-games-entry')));
    await tester.pumpAndSettle();
    expect(find.text('games-stub'), findsOneWidget);
  });

  testWidgets('Home 五入口固定渲染，点击进入对应游戏；系统返回被拦截',
      (tester) async {
    final dir = Directory.systemTemp.createTempSync('ai4asd_home_test_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final scheduler = ManualGameScheduler();
    final router = GoRouter(
      initialLocation: '/games',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('training-home')),
        ),
        GoRoute(path: '/games', builder: (_, _) => const GamesHomeScreen()),
        GoRoute(
          path: '/games/:gameId',
          builder: (_, state) => Scaffold(
            body: Text('stub-${state.pathParameters['gameId']}'),
          ),
        ),
      ],
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        gameDocumentsDirProvider.overrideWithValue(dir),
        gameSchedulerProvider.overrideWithValue(scheduler),
        gameAudioProvider.overrideWithValue(FakeGameAudio()),
        audioServiceProvider.overrideWithValue(SilentAudioService()),
      ],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const ValueKey('game-back-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('parent-gate-hotspot')), findsNothing);
    for (var i = 1; i <= 5; i++) {
      expect(find.byKey(ValueKey('game-entry-g$i')), findsOneWidget);
    }
    final centers = [
      for (var i = 1; i <= 5; i++)
        tester.getCenter(find.byKey(ValueKey('game-entry-g$i'))).dx,
    ];
    expect(centers, orderedEquals([...centers]..sort()));

    await tester.tap(find.byKey(const ValueKey('game-entry-g2')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('stub-g2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('/games 页面系统返回键被 PopScope 拦截', (tester) async {
    final dir = Directory.systemTemp.createTempSync('ai4asd_home_back_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final scheduler = ManualGameScheduler();
    final router = GoRouter(
      initialLocation: '/games',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('training-home')),
        ),
        GoRoute(path: '/games', builder: (_, _) => const GamesHomeScreen()),
      ],
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        gameDocumentsDirProvider.overrideWithValue(dir),
        gameSchedulerProvider.overrideWithValue(scheduler),
        gameAudioProvider.overrideWithValue(FakeGameAudio()),
        audioServiceProvider.overrideWithValue(SilentAudioService()),
      ],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(router.routerDelegate.currentConfiguration.uri.path, '/games');
    expect(find.byKey(const ValueKey('game-entry-g1')), findsOneWidget);
    expect(find.text('training-home'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
