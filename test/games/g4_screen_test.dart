import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/features/games/core/config/g4_config.dart';
import 'package:ai4asd/features/games/core/data/game_progress.dart';
import 'package:ai4asd/features/games/core/games_providers.dart';
import 'package:ai4asd/features/games/core/lifecycle/game_lifecycle.dart';
import 'package:ai4asd/features/games/core/stage/game_stage.dart';
import 'package:ai4asd/features/games/g4/g4_controller.dart';
import 'package:ai4asd/features/games/g4/g4_screen.dart';

import '../support/game_test_support.dart';

void main() {
  testWidgets('g4 屏幕 L1：五步单击走通并写 5 条事件', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final config = await env.loadConfig('g4') as G4Config;
    final controller = G4Controller(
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
      ],
      child: MaterialApp(
        home: GameStage(
          child: G4Screen(
            controller: controller,
            phase: GamePhase.trial,
          ),
        ),
      ),
    ));
    controller.startTrial();
    await tester.pump();
    expect(find.byKey(const ValueKey('g4-flow-1')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('g4-food-fish')));
    await tester.pump();
    env.scheduler.advance(const Duration(milliseconds: 400));
    await tester.pump();
    expect(controller.step, G4Step.cut);
    await tester.tap(find.byKey(const ValueKey('g4-cut-area')));
    await tester.pump();
    expect(controller.step, G4Step.cook);
    await tester.tap(find.byKey(const ValueKey('g4-cook-area')));
    await tester.pump();
    expect(controller.step, G4Step.blow);
    await tester.tap(find.byKey(const ValueKey('g4-blow-area')));
    await tester.pump();
    expect(controller.step, G4Step.feed);
    await tester.tap(find.byKey(const ValueKey('g4-feed-area')));
    await tester.pump();
    expect(controller.step, G4Step.done);
    expect(env.todayEvents.length, 5);
    await tester.pumpWidget(const SizedBox());
  });
}
