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
  testWidgets('Home 家长锁：长按 3 秒出两按钮面板；关闭恢复；退出回首页并停音频',
      (tester) async {
    final dir = Directory.systemTemp.createTempSync('ai4asd_home_lock_');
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

    final hotspot = find.byKey(const ValueKey('parent-gate-hotspot'));
    final center = tester.getCenter(hotspot);
    final gesture = await tester.startGesture(center);
    await tester.pump();
    scheduler.advance(const Duration(milliseconds: 3000));
    await tester.pump();
    await gesture.up();
    await tester.pump();

    expect(find.text('家长操作'), findsOneWidget);
    expect(find.text('退出回 ai4asd 训练首页'), findsOneWidget);
    expect(find.text('关闭'), findsOneWidget);
    expect(find.byKey(const ValueKey('parent-exit-home')), findsOneWidget);
    expect(find.byKey(const ValueKey('parent-close')), findsOneWidget);
    expect(gameAudio.pauseAllCalls, 1);

    await tester.tap(find.byKey(const ValueKey('parent-close')));
    await tester.pump();
    expect(find.text('家长操作'), findsNothing);
    expect(gameAudio.resumeAllCalls, 1);

    final second = await tester.startGesture(center);
    await tester.pump();
    scheduler.advance(const Duration(milliseconds: 3000));
    await tester.pump();
    await second.up();
    await tester.pump();
    expect(find.text('家长操作'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('parent-exit-home')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('training-home'), findsOneWidget);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/');
    expect(gameAudio.stopAllCalls, greaterThanOrEqualTo(1));
    await tester.pumpWidget(const SizedBox());
  });
}
