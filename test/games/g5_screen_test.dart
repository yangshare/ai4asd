import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/features/games/core/config/g5_config.dart';
import 'package:ai4asd/features/games/core/data/game_progress.dart';
import 'package:ai4asd/features/games/core/games_providers.dart';
import 'package:ai4asd/features/games/core/lifecycle/game_lifecycle.dart';
import 'package:ai4asd/features/games/core/stage/game_stage.dart';
import 'package:ai4asd/features/games/g5/g5_controller.dart';
import 'package:ai4asd/features/games/g5/g5_screen.dart';

import '../support/game_test_support.dart';

void main() {
  testWidgets('g5 屏幕 A 模式：动物卡渲染，点选→确认→记录事件', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final config = await env.loadConfig('g5') as G5Config;
    final controller = G5Controller(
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
          child: G5Screen(
            controller: controller,
            phase: GamePhase.trial,
          ),
        ),
      ),
    ));
    controller.startTrial();
    await tester.pump();
    expect(find.byKey(const ValueKey('g5-animal-cat')), findsOneWidget);
    expect(find.byKey(const ValueKey('g5-animal-sheep')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('g5-animal-cat')));
    await flush();
    env.scheduler.advance(const Duration(milliseconds: 1200));
    await flush();
    await tester.pump();
    expect(controller.state, G5State.a3);
    expect(find.byKey(const ValueKey('g5-praise-button')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('g5-praise-button')));
    await tester.pump();
    expect(controller.state, G5State.a4);
    env.scheduler.advance(const Duration(seconds: 2));
    await flush();
    await tester.pump();
    expect(env.todayEvents.length, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('g5 屏幕 B 模式：歌词/提示图显示，暂停点确认', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final config = await env.loadConfig('g5') as G5Config;
    final controller = G5Controller(
      config: config,
      level: config.levelById('L3'),
      initialProgress: const GameProgress(levelId: 'L3'),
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
          child: G5Screen(
            controller: controller,
            phase: GamePhase.trial,
          ),
        ),
      ),
    ));
    controller.startTrial();
    await tester.pump();
    expect(find.byKey(const ValueKey('g5-lyrics')), findsOneWidget);
    env.audio.completeNextSegment();
    await flush();
    await tester.pump();
    expect(controller.state, G5State.bPaused);
    expect(find.byKey(const ValueKey('g5-hint')), findsOneWidget);
    expect(find.byKey(const ValueKey('g5-praise-button')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('g5-praise-button')));
    await tester.pump();
    expect(controller.state, G5State.bPlaying);
    expect(env.todayEvents.length, 1);
    await tester.pumpWidget(const SizedBox());
  });
}
