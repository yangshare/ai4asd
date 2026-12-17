import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/features/games/core/assets/game_asset_image.dart';
import 'package:ai4asd/features/games/core/config/g2_config.dart';
import 'package:ai4asd/features/games/core/data/game_progress.dart';
import 'package:ai4asd/features/games/core/games_providers.dart';
import 'package:ai4asd/features/games/core/lifecycle/game_lifecycle.dart';
import 'package:ai4asd/features/games/core/stage/game_stage.dart';
import 'package:ai4asd/features/games/g2/g2_controller.dart';
import 'package:ai4asd/features/games/g2/g2_prompt_builder.dart';
import 'package:ai4asd/features/games/g2/g2_screen.dart';

import '../support/game_test_support.dart';

/// 返回位于 [point] 的全部 GameAssetImage 资源引用。
List<String> _assetRefsAt(WidgetTester tester, Offset point) {
  final refs = <String>[];
  for (final element in find.byType(GameAssetImage).evaluate()) {
    final widget = element.widget as GameAssetImage;
    final box = element.renderObject;
    if (box is! RenderBox || !box.hasSize) continue;
    final center = box.localToGlobal(box.size.center(Offset.zero));
    if ((center - point).distance < 5) refs.add(widget.assetRef);
  }
  return refs;
}

Finder _assetImage(String ref) => find.byWidgetPredicate(
      (w) => w is GameAssetImage && w.assetRef == ref,
    );

/// 将 G2 设计坐标换算为测试窗口的全局坐标（按年糕矩形反推舞台缩放）。
Offset _designToGlobal(WidgetTester tester, Offset point) {
  final huihuiRect =
      tester.getRect(find.byKey(const ValueKey('g2-huihui')));
  final scale = huihuiRect.width / G2Layout.huihuiRect.width;
  return huihuiRect.topLeft +
      Offset(
        (point.dx - G2Layout.huihuiRect.left) * scale,
        (point.dy - G2Layout.huihuiRect.top) * scale,
      );
}

/// 找一个 L5 类别题：至少 2 个正确目标（targetIds.first 之外还有可选正确项）。
({int seed, G2Prompt prompt}) _findCategoryPrompt(G2Config config) {
  final level = config.levelById('L5');
  for (var seed = 0; seed < 200; seed++) {
    final prompt = G2PromptBuilder(config: config, random: Random(seed))
        .build(level);
    if (prompt != null &&
        prompt.action == 'category' &&
        prompt.targetIds.length >= 2) {
      return (seed: seed, prompt: prompt);
    }
  }
  throw StateError('未找到含多个正确目标的 L5 类别题');
}

Future<G2Controller> _pumpG2Screen(
  WidgetTester tester,
  GameTestEnv env,
  G2Config config, {
  required String levelId,
  required int seed,
}) async {
  final controller = G2Controller(
    config: config,
    level: config.levelById(levelId),
    initialProgress: GameProgress(levelId: levelId),
    scheduler: env.scheduler,
    audio: env.audio,
    dataStore: env.dataStore,
    progressStore: env.progressStore,
    settings: env.settings,
    random: Random(seed),
    onRoundFinished: () {},
  );
  addTearDown(controller.dispose);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      gameAssetResolverProvider.overrideWithValue(env.resolver),
    ],
    child: MaterialApp(
      home: GameStage(
        child: G2Screen(controller: controller, phase: GamePhase.trial),
      ),
    ),
  ));
  controller.startTrial();
  await flush();
  await tester.pump();
  return controller;
}

Future<void> _dragItemTo(
  WidgetTester tester,
  String itemId,
  Offset target,
) async {
  final gesture = await tester.startGesture(
    tester.getCenter(find.byKey(ValueKey('g2-item-$itemId'))),
  );
  await gesture.moveTo(target);
  await tester.pump();
  await gesture.up();
  await tester.pump();
}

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

  testWidgets('g2 屏幕：L5 类别题拖对物品后留在年糕处缩小、不重播飞入也不飞回',
      (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final config = await env.loadConfig('g2') as G2Config;
    final found = _findCategoryPrompt(config);
    final controller = await _pumpG2Screen(
      tester,
      env,
      config,
      levelId: 'L5',
      seed: found.seed,
    );
    final prompt = controller.prompt!;
    expect(prompt.action, 'category');
    expect(prompt.targetIds.length, greaterThanOrEqualTo(2));
    final draggedId = prompt.targetIds.last;
    final otherId = prompt.targetIds.first;
    expect(draggedId, isNot(otherId));
    final draggedPhoto = config.itemById(draggedId)!.photo;
    final otherPhoto = config.itemById(otherId)!.photo;
    final items = controller.displayItems;
    final origin = G2Layout
        .itemRects(items.length)[items.indexWhere((e) => e.id == draggedId)]
        .center;

    final catCenter =
        tester.getCenter(find.byKey(const ValueKey('g2-huihui')));
    await _dragItemTo(tester, draggedId, catCenter);
    expect(controller.state, G2State.s3);
    expect(controller.correctByDrag, isTrue);
    // 拖拽已把物品放到年糕处：不从原位重播飞入，原槽位也不再显示该物品。
    expect(find.byKey(ValueKey('g2-item-$draggedId')), findsNothing);
    expect(
      _assetRefsAt(tester, _designToGlobal(tester, origin)),
      isNot(contains(draggedPhoto)),
      reason: '拖对后不应再从原位重播飞入动画',
    );

    await tester.pump(const Duration(milliseconds: 250));
    final huihuiRect =
        tester.getRect(find.byKey(const ValueKey('g2-huihui')));
    final scale = huihuiRect.width / G2Layout.huihuiRect.width;
    final restCenter = _designToGlobal(tester, G2Layout.huihuiItemCenter);
    final itemRect = tester.getRect(_assetImage(draggedPhoto));
    expect((itemRect.center - restCenter).distance, lessThan(1));
    expect(itemRect.width, closeTo(G2Layout.huihuiItemSize * scale, 1));
    expect(
      itemRect.top,
      greaterThan(huihuiRect.top + huihuiRect.height * 0.55),
      reason: '物品应缩小落在年糕下半身，不能挡住年糕的表情',
    );
    expect(
      _assetRefsAt(tester, restCenter),
      allOf(contains(draggedPhoto), isNot(contains(otherPhoto))),
    );
    // 稍后仍在年糕处，不飞回原位。
    await tester.pump(const Duration(milliseconds: 600));
    expect(
      (tester.getRect(_assetImage(draggedPhoto)).center - restCenter).distance,
      lessThan(1),
    );
    expect(find.byKey(ValueKey('g2-item-$draggedId')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('g2 屏幕：L5 类别题点选正确物品后飞入年糕下半身并缩小',
      (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final config = await env.loadConfig('g2') as G2Config;
    final found = _findCategoryPrompt(config);
    final controller = await _pumpG2Screen(
      tester,
      env,
      config,
      levelId: 'L5',
      seed: found.seed,
    );
    final prompt = controller.prompt!;
    final tappedId = prompt.targetIds.last;
    final otherId = prompt.targetIds.first;
    final tappedPhoto = config.itemById(tappedId)!.photo;
    final otherPhoto = config.itemById(otherId)!.photo;
    final items = controller.displayItems;
    final origin = G2Layout
        .itemRects(items.length)[items.indexWhere((e) => e.id == tappedId)]
        .center;

    await tester.tap(find.byKey(ValueKey('g2-item-$tappedId')));
    await tester.pump();
    expect(controller.state, G2State.s3);
    expect(controller.correctByDrag, isFalse);
    expect(find.byKey(ValueKey('g2-item-$tappedId')), findsNothing);
    // 点选时仍从原位飞入。
    expect(
      (tester.getRect(_assetImage(tappedPhoto)).center -
              _designToGlobal(tester, origin))
          .distance,
      lessThan(1),
    );

    await tester.pump(const Duration(milliseconds: 250));
    final huihuiRect =
        tester.getRect(find.byKey(const ValueKey('g2-huihui')));
    final scale = huihuiRect.width / G2Layout.huihuiRect.width;
    final restCenter = _designToGlobal(tester, G2Layout.huihuiItemCenter);
    final itemRect = tester.getRect(_assetImage(tappedPhoto));
    expect((itemRect.center - restCenter).distance, lessThan(1));
    expect(itemRect.width, closeTo(G2Layout.huihuiItemSize * scale, 1));
    expect(
      itemRect.top,
      greaterThan(huihuiRect.top + huihuiRect.height * 0.55),
      reason: '物品应缩小落在年糕下半身，不能挡住年糕的表情',
    );
    expect(
      _assetRefsAt(tester, restCenter),
      allOf(contains(tappedPhoto), isNot(contains(otherPhoto))),
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('g2 屏幕：L4 顺序题最后一步拖入篮子后物品留在篮子且不重播飞入',
      (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final config = await env.loadConfig('g2') as G2Config;
    final controller = await _pumpG2Screen(
      tester,
      env,
      config,
      levelId: 'L4',
      seed: 3,
    );
    final prompt = controller.prompt!;
    expect(prompt.action, 'seq');
    final first = prompt.targetIds[0];
    final second = prompt.targetIds[1];
    final basketCenter =
        tester.getCenter(find.byKey(const ValueKey('g2-basket')));

    await _dragItemTo(tester, first, basketCenter);
    expect(controller.state, G2State.s2);
    await _dragItemTo(tester, second, basketCenter);
    expect(controller.state, G2State.s3);
    expect(controller.correctByDrag, isTrue);
    final secondPhoto = config.itemById(second)!.photo;
    final firstPhoto = config.itemById(first)!.photo;
    final items = controller.displayItems;
    final secondOrigin = G2Layout
        .itemRects(items.length)[items.indexWhere((e) => e.id == second)]
        .center;
    // 松手即在篮子处，不从原位重播飞入。
    expect(find.byKey(ValueKey('g2-item-$second')), findsNothing);
    expect(
      _assetRefsAt(tester, _designToGlobal(tester, secondOrigin)),
      isNot(contains(secondPhoto)),
    );
    await tester.pump(const Duration(milliseconds: 250));
    final refs = _assetRefsAt(tester, basketCenter);
    expect(refs, contains(secondPhoto));
    expect(refs, isNot(contains(firstPhoto)));
    await tester.pumpWidget(const SizedBox());
  });
}
