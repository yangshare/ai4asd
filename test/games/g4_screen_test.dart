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

  testWidgets('g4 屏幕 L2：拖锅/拖食物手势取消后偏移归零', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final config = await env.loadConfig('g4') as G4Config;
    final controller = G4Controller(
      config: config,
      level: config.levelById('L2'),
      initialProgress: const GameProgress(levelId: 'L2'),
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
    controller.selectFood('fish');
    env.scheduler.advance(const Duration(milliseconds: 400));
    await tester.pump();
    expect(controller.step, G4Step.cut);
    final cutCenter = G4Layout.foodCardRect.center;
    controller.beginCutDrag(Offset(cutCenter.dx - 144, cutCenter.dy));
    controller.updateCutDrag(Offset(cutCenter.dx + 144, cutCenter.dy));
    controller.endCutDrag();
    await tester.pump();
    expect(controller.step, G4Step.cook);

    final pot = find.byKey(const ValueKey('g4-pot'));
    final potBefore = tester.getTopLeft(pot);
    final potGesture = await tester.startGesture(tester.getCenter(pot));
    await potGesture.moveBy(const Offset(40, 0));
    await tester.pump();
    await potGesture.moveBy(const Offset(60, 50));
    await tester.pump();
    expect(tester.getTopLeft(pot).dx, greaterThan(potBefore.dx));
    await potGesture.cancel();
    await tester.pump();
    expect(tester.getTopLeft(pot), potBefore);

    controller.endPotDrop(G4Layout.stoveRect.center);
    env.scheduler.advance(const Duration(seconds: 3));
    await tester.pump();
    expect(controller.step, G4Step.blow);
    controller.startBlowHold();
    env.scheduler.advance(const Duration(milliseconds: 1500));
    await tester.pump();
    expect(controller.step, G4Step.feed);

    final feed = find.byKey(const ValueKey('g4-feed-item'));
    final feedBefore = tester.getTopLeft(feed);
    final feedGesture = await tester.startGesture(tester.getCenter(feed));
    await feedGesture.moveBy(const Offset(-40, 0));
    await tester.pump();
    await feedGesture.moveBy(const Offset(-40, 40));
    await tester.pump();
    expect(tester.getTopLeft(feed).dx, lessThan(feedBefore.dx));
    await feedGesture.cancel();
    await tester.pump();
    expect(tester.getTopLeft(feed), feedBefore);
    await tester.pumpWidget(const SizedBox());
  });
}
