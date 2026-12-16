import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/features/games/core/games_providers.dart';
import 'package:ai4asd/features/games/home/games_home_screen.dart';

import '../support/fake_audio.dart';
import '../support/game_test_support.dart';

void main() {
  testWidgets('Home 顶部返回按钮：轻点回训练首页并停游戏音频；无家长锁热区',
      (tester) async {
    tester.view.physicalSize = const Size(1920, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final dir = Directory.systemTemp.createTempSync('ai4asd_home_back_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final scheduler = ManualGameScheduler();
    final gameAudio = FakeGameAudio();
    final trainingAudio = FakeAudio();
    late GoRouter router;
    router = GoRouter(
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
        gameAudioProvider.overrideWithValue(gameAudio),
        audioServiceProvider.overrideWithValue(trainingAudio),
      ],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(trainingAudio.stopQuestionCalls, 1);

    final back = find.byKey(const ValueKey('game-back-button'));
    expect(back, findsOneWidget);
    expect(tester.getRect(back), const Rect.fromLTWH(24, 24, 120, 120));
    expect(find.byKey(const ValueKey('parent-gate-hotspot')), findsNothing);
    expect(find.text('家长操作'), findsNothing);
    expect(find.byKey(const ValueKey('parent-exit-home')), findsNothing);

    await tester.tap(back);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('training-home'), findsOneWidget);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/');
    expect(gameAudio.stopAllCalls, greaterThanOrEqualTo(1));
    await tester.pumpWidget(const SizedBox());
  });
}
