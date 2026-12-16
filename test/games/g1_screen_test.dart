import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/features/games/core/assets/game_asset_image.dart';
import 'package:ai4asd/features/games/core/assets/huihui_player.dart';
import 'package:ai4asd/features/games/core/config/g1_config.dart';
import 'package:ai4asd/features/games/core/data/game_progress.dart';
import 'package:ai4asd/features/games/core/games_providers.dart';
import 'package:ai4asd/features/games/core/lifecycle/game_lifecycle.dart';
import 'package:ai4asd/features/games/core/stage/game_stage.dart';
import 'package:ai4asd/features/games/core/widgets/game_celebration.dart';
import 'package:ai4asd/features/games/g1/g1_controller.dart';
import 'package:ai4asd/features/games/g1/g1_screen.dart';

import '../support/game_test_support.dart';

String _huihuiFrameRef(WidgetTester tester) {
  final image = tester.widget<GameAssetImage>(
    find.descendant(
      of: find.byType(HuihuiPlayer),
      matching: find.byType(GameAssetImage),
    ),
  );
  return image.assetRef;
}

void main() {
  testWidgets('g1 屏幕：点物品 → 示范文字 → 继续写事件', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final config = await env.loadConfig('g1') as G1Config;
    final controller = G1Controller(
      config: config,
      level: config.levelById('L1'),
      initialProgress: const GameProgress(levelId: 'L1'),
      scheduler: env.scheduler,
      audio: env.audio,
      dataStore: env.dataStore,
      progressStore: env.progressStore,
      settings: env.settings,
      random: Random(1),
      onRoundFinished: () {},
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        gameAssetResolverProvider.overrideWithValue(env.resolver),
      ],
      child: MaterialApp(
        home: GameStage(
          child: G1Screen(
            controller: controller,
            phase: GamePhase.trial,
          ),
        ),
      ),
    ));
    controller.startTrial();
    env.audio.completeNextVoice();
    await flush();
    await tester.pump();
    expect(controller.state, G1State.s2);
    final option = controller.options.firstWhere((o) => !o.isNo);
    await tester.tap(find.byKey(ValueKey('g1-option-${option.item.id}')));
    await tester.pump();
    expect(controller.state, G1State.s3);
    expect(find.byKey(const ValueKey('g1-want-text')), findsOneWidget);
    env.audio.completeNextVoice();
    await flush();
    await tester.pump();
    expect(controller.state, G1State.s5);
    expect(find.byKey(const ValueKey('g1-continue')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('g1-continue')));
    await tester.pump();
    expect(controller.state, G1State.s6);
    expect(env.todayEvents.length, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('g1 屏幕：S6 只有一只灰灰，happy 后切 dance', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final config = await env.loadConfig('g1') as G1Config;
    final controller = G1Controller(
      config: config,
      level: config.levelById('L1'),
      initialProgress: const GameProgress(levelId: 'L1'),
      scheduler: env.scheduler,
      audio: env.audio,
      dataStore: env.dataStore,
      progressStore: env.progressStore,
      settings: env.settings,
      random: Random(1),
      onRoundFinished: () {},
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        gameAssetResolverProvider.overrideWithValue(env.resolver),
      ],
      child: MaterialApp(
        home: GameStage(
          child: G1Screen(
            controller: controller,
            phase: GamePhase.trial,
          ),
        ),
      ),
    ));
    controller.startTrial();
    env.audio.completeNextVoice();
    await flush();
    await tester.pump();
    final option = controller.options.firstWhere((o) => !o.isNo);
    await tester.tap(find.byKey(ValueKey('g1-option-${option.item.id}')));
    await tester.pump();
    env.audio.completeNextVoice();
    await flush();
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('g1-continue')));
    await tester.pump();
    expect(controller.state, G1State.s6);

    expect(find.byType(HuihuiPlayer), findsOneWidget);
    final player = tester.widget<HuihuiPlayer>(find.byType(HuihuiPlayer));
    expect(player.animId, 'happy');
    expect(player.afterAnimId, 'dance');
    expect(find.byType(GameCelebration), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump();
    expect(
      _huihuiFrameRef(tester),
      'assets/games/common/huihui/huihui_dance/huihui_dance_0001.png',
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      _huihuiFrameRef(tester),
      'assets/games/common/huihui/huihui_dance/huihui_dance_0002.png',
    );
    await tester.pumpWidget(const SizedBox());
  });
}
