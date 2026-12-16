import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/features/games/core/config/g2_config.dart';
import 'package:ai4asd/features/games/core/data/game_progress.dart';
import 'package:ai4asd/features/games/core/games_providers.dart';
import 'package:ai4asd/features/games/core/lifecycle/game_lifecycle.dart';
import 'package:ai4asd/features/games/core/stage/game_stage.dart';
import 'package:ai4asd/features/games/g2/g2_controller.dart';
import 'package:ai4asd/features/games/g2/g2_screen.dart';

import '../support/game_test_support.dart';

void main() {
  testWidgets('g2 屏幕：显示物品/篮子/灰灰且不显示指令文字，点选正确进入 S3', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final config = await env.loadConfig('g2') as G2Config;
    final controller = G2Controller(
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
          child: G2Screen(
            controller: controller,
            phase: GamePhase.trial,
          ),
        ),
      ),
    ));
    controller.startTrial();
    await flush();
    await tester.pump();
    expect(controller.state, G2State.s2);
    expect(find.byKey(const ValueKey('g2-instruction-text')), findsNothing);
    expect(find.byKey(const ValueKey('g2-basket')), findsOneWidget);
    expect(find.byKey(const ValueKey('g2-huihui')), findsOneWidget);
    final target = controller.prompt!.targetIds.first;
    await tester.tap(find.byKey(ValueKey('g2-item-$target')));
    await tester.pump();
    expect(controller.state, G2State.s3);
    expect(env.todayEvents.length, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('g2 屏幕：L2 拖拽物品到目标区命中', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final config = await env.loadConfig('g2') as G2Config;
    final controller = G2Controller(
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
          child: G2Screen(
            controller: controller,
            phase: GamePhase.trial,
          ),
        ),
      ),
    ));
    controller.startTrial();
    await flush();
    await tester.pump();
    final prompt = controller.prompt!;
    final target = prompt.targetIds.first;
    final zoneKey = prompt.zone == 'basket'
        ? const ValueKey('g2-basket')
        : const ValueKey('g2-huihui');
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(ValueKey('g2-item-$target'))),
    );
    await gesture.moveTo(tester.getCenter(find.byKey(zoneKey)));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(controller.state, G2State.s3);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('g2 演示：drag 关卡幽灵手指从目标物品移到目标区域', (tester) async {
    tester.view.physicalSize = const Size(1920, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final config = await env.loadConfig('g2') as G2Config;
    final controller = G2Controller(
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
          child: G2Screen(
            controller: controller,
            phase: GamePhase.demo,
          ),
        ),
      ),
    ));
    controller.startDemo(() {});
    await flush();
    await tester.pump();
    expect(find.byKey(const ValueKey('g2-demo-ghost')), findsNothing);

    env.audio.completeNextVoice();
    await flush();
    await tester.pump();
    expect(find.byKey(const ValueKey('g2-demo-ghost')), findsNothing);

    env.audio.completeNextVoice();
    await flush();
    await tester.pump();
    final prompt = controller.displayPrompt!;
    final items = controller.displayItems;
    final rects = G2Layout.itemRects(items.length);
    final targetIndex =
        items.indexWhere((e) => e.id == prompt.targetIds.first);
    final start = rects[targetIndex].center;
    final end = prompt.zone == 'basket'
        ? G2Layout.basketRect.center
        : G2Layout.huihuiRect.center;
    final ghost = find.byKey(const ValueKey('g2-demo-ghost'));
    expect(ghost, findsOneWidget);
    expect((tester.getCenter(ghost) - start).distance, lessThan(1));

    await tester.pump(const Duration(milliseconds: 900));
    final mid = tester.getCenter(ghost);
    expect((mid - start).distance, greaterThan(10));
    expect((end - mid).distance, lessThan((end - start).distance));

    await tester.pump(const Duration(milliseconds: 900));
    expect((tester.getCenter(ghost) - end).distance, lessThan(1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('g2 演示：点选关卡幽灵手指停在目标物品中心', (tester) async {
    tester.view.physicalSize = const Size(1920, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final config = await env.loadConfig('g2') as G2Config;
    final controller = G2Controller(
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
          child: G2Screen(
            controller: controller,
            phase: GamePhase.demo,
          ),
        ),
      ),
    ));
    controller.startDemo(() {});
    await flush();
    await tester.pump();
    env.audio.completeNextVoice();
    await flush();
    await tester.pump();
    expect(find.byKey(const ValueKey('g2-demo-ghost')), findsNothing);
    env.audio.completeNextVoice();
    await flush();
    await tester.pump();
    final prompt = controller.displayPrompt!;
    final items = controller.displayItems;
    final rects = G2Layout.itemRects(items.length);
    final targetIndex =
        items.indexWhere((e) => e.id == prompt.targetIds.first);
    final ghost = find.byKey(const ValueKey('g2-demo-ghost'));
    expect(ghost, findsOneWidget);
    expect(
      (tester.getCenter(ghost) - rects[targetIndex].center).distance,
      lessThan(1),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(
      (tester.getCenter(ghost) - rects[targetIndex].center).distance,
      lessThan(1),
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('g2 演示：L4 顺序题幽灵手指先后指向两件目标物品', (tester) async {
    tester.view.physicalSize = const Size(1920, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final config = await env.loadConfig('g2') as G2Config;
    final controller = G2Controller(
      config: config,
      level: config.levelById('L4'),
      initialProgress: const GameProgress(levelId: 'L4'),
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
          child: G2Screen(
            controller: controller,
            phase: GamePhase.demo,
          ),
        ),
      ),
    ));
    controller.startDemo(() {});
    await flush();
    await tester.pump();
    env.audio.completeNextVoice();
    await flush();
    await tester.pump();
    expect(find.byKey(const ValueKey('g2-demo-ghost')), findsNothing);
    env.audio.completeNextVoice();
    await flush();
    await tester.pump();
    final prompt = controller.displayPrompt!;
    final items = controller.displayItems;
    final rects = G2Layout.itemRects(items.length);
    final index1 = items.indexWhere((e) => e.id == prompt.targetIds[0]);
    final index2 = items.indexWhere((e) => e.id == prompt.targetIds[1]);
    final ghost = find.byKey(const ValueKey('g2-demo-ghost'));
    expect(ghost, findsOneWidget);
    expect(
      (tester.getCenter(ghost) - rects[index1].center).distance,
      lessThan(1),
    );
    env.scheduler.advance(const Duration(milliseconds: 2000));
    await tester.pump();
    expect(ghost, findsOneWidget);
    expect(
      (tester.getCenter(ghost) - rects[index2].center).distance,
      lessThan(1),
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('g2 屏幕：3 物品命中区重叠时取中心最近者', (tester) async {
    tester.view.physicalSize = const Size(1920, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final config = await env.loadConfig('g2') as G2Config;
    final controller = G2Controller(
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
          child: G2Screen(
            controller: controller,
            phase: GamePhase.trial,
          ),
        ),
      ),
    ));
    controller.startTrial();
    await flush();
    await tester.pump();
    expect(controller.state, G2State.s2);
    final items = controller.displayItems;
    expect(items.length, 3);
    final rects = G2Layout.itemRects(3);
    // 位于左卡与中卡命中区重叠处，但更靠近中卡中心。
    final point = Offset(rects[1].left + 8, rects[1].center.dy);
    expect(inflateByPercent(rects[0], 0.15).contains(point), isTrue);
    expect(inflateByPercent(rects[1], 0.15).contains(point), isTrue);
    expect(
      (point - rects[1].center).distance,
      lessThan((point - rects[0].center).distance),
    );
    final expectedId = items[1].id;
    final isTarget = controller.prompt!.targetIds.contains(expectedId);
    await tester.tapAt(point);
    await tester.pump();
    if (isTarget) {
      expect(controller.state, G2State.s3);
    } else {
      expect(controller.state, G2State.s3b);
      expect(controller.wrongCount, 1);
    }
    await tester.pumpWidget(const SizedBox());
  });
}
