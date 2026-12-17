import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/features/games/core/config/g3_config.dart';
import 'package:ai4asd/features/games/core/assets/huihui_player.dart';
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

  testWidgets('g3 场景年糕在计数条左侧、暂停热区上方，不遮挡进度',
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
    await tester.pump();

    final catRect = tester.getRect(find.byType(HuihuiPlayer));
    final barRect = tester.getRect(find.byKey(const ValueKey('g3-count-bar')));
    final hotspotRect =
        tester.getRect(find.byKey(const ValueKey('g3-pause-hotspot')));
    expect(catRect.overlaps(barRect), isFalse,
        reason: '年糕不能趴在计数条上挡住进度格');
    expect(catRect.overlaps(hotspotRect), isFalse,
        reason: '年糕不能盖住家长暂停热区');
    expect(catRect.left, greaterThanOrEqualTo(0));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('g3 Demo：幽灵手指指尖落在泡泡可见圆内，泡泡爆裂后手指消失',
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
            phase: GamePhase.demo,
          ),
        ),
      ),
    ));
    controller.startDemo(() {});
    await flush();
    env.scheduler.advance(const Duration(seconds: 1));
    await tester.pump();
    expect(controller.demoGhost, isTrue);
    expect(controller.demoPopped, isFalse);

    // MaterialIcons touch_app 的指尖圆环中心：140px 下实测 (66.5, 43.5)。
    const fingertipRatio = Offset(0.475, 0.311);
    // g3_bubble_full@2x.png：640px 图内可见圆直径 506px（alpha 包围盒 67..573）。
    const visibleDiameterRatio = 506 / 640;
    final bubbleRect = tester.getRect(find.byKey(const ValueKey('g3-bubble')));
    final iconRect =
        tester.getRect(find.byKey(const ValueKey('g3-demo-ghost')));
    final fingertip = iconRect.topLeft +
        Offset(iconRect.width * fingertipRatio.dx,
            iconRect.height * fingertipRatio.dy);
    final visibleRadius = bubbleRect.width * visibleDiameterRatio / 2;
    expect(
      (fingertip - bubbleRect.center).distance,
      lessThanOrEqualTo(visibleRadius),
      reason: '指尖必须落在泡泡可见圆内，否则会误导孩子去点空白处',
    );

    // 泡泡爆裂后手指不应继续指着空气。
    env.scheduler.advance(const Duration(milliseconds: 800));
    await tester.pump();
    expect(controller.demoPopped, isTrue);
    expect(find.byKey(const ValueKey('g3-bubble')), findsOneWidget);
    expect(find.byKey(const ValueKey('g3-demo-ghost')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
