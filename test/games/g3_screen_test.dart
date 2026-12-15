import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/features/games/core/config/g3_config.dart';
import 'package:ai4asd/features/games/core/data/game_progress.dart';
import 'package:ai4asd/features/games/core/games_providers.dart';
import 'package:ai4asd/features/games/core/lifecycle/game_lifecycle.dart';
import 'package:ai4asd/features/games/core/stage/game_stage.dart';
import 'package:ai4asd/features/games/g3/g3_controller.dart';
import 'package:ai4asd/features/games/g3/g3_screen.dart';

import '../support/game_test_support.dart';

void main() {
  testWidgets('g3 屏幕：头像/计数条/泡泡渲染，点泡泡爆裂，暂停显示继续',
      (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final config = await env.loadConfig('g3') as G3Config;
    final controller = G3Controller(
      config: config,
      level: config.levelById('L1'),
      initialProgress: const GameProgress(levelId: 'L1'),
      scheduler: env.scheduler,
      audio: env.audio,
      dataStore: env.dataStore,
      progressStore: env.progressStore,
      settings: env.settings,
      random: Random(3),
      onRoundFinished: () {},
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        gameAssetResolverProvider.overrideWithValue(env.resolver),
        gameSchedulerProvider.overrideWithValue(env.scheduler),
        gameAudioProvider.overrideWithValue(env.audio),
      ],
      child: MaterialApp(
        home: GameStage(
          child: G3Screen(
            controller: controller,
            phase: GamePhase.trial,
          ),
        ),
      ),
    ));
    controller.startTrial();
    env.scheduler.advance(const Duration(milliseconds: 700));
    await tester.pump();
    expect(find.byKey(const ValueKey('g3-avatar-宝宝')), findsOneWidget);
    expect(find.byKey(const ValueKey('g3-count-bar')), findsOneWidget);
    expect(find.byKey(const ValueKey('g3-bubble')), findsOneWidget);
    expect(controller.state, G3State.stable);

    await tester.tapAt(tester.getCenter(find.byKey(const ValueKey('g3-bubble'))));
    await tester.pump();
    expect(controller.state, G3State.popping);
    expect(env.todayEvents.length, 1);

    env.scheduler.advance(const Duration(milliseconds: 300));
    await tester.pump();
    expect(controller.state, G3State.spawning);

    controller.pause();
    await tester.pump();
    expect(find.byKey(const ValueKey('g3-continue')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('g3-continue')));
    await tester.pump();
    expect(controller.paused, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
