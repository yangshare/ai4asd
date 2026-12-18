import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/features/games/core/assets/game_asset_image.dart';
import 'package:ai4asd/features/games/core/config/g5_config.dart';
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
      mode: config.modeById('animals'),
      scheduler: env.scheduler,
      audio: env.audio,
      dataStore: env.dataStore,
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
      mode: config.modeById('song'),
      scheduler: env.scheduler,
      audio: env.audio,
      dataStore: env.dataStore,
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

  testWidgets('g5 屏幕 A 模式：5 只动物布局不溢出屏幕', (tester) async {
    tester.view.physicalSize = const Size(1920, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final raw = jsonDecode(File('assets/games/config/g5.json').readAsStringSync())
        as Map<String, dynamic>;
    final animals = raw['animals'] as List;
    final extra =
        Map<String, dynamic>.from(animals.first as Map<String, dynamic>);
    extra['id'] = 'bird';
    extra['label'] = '小鸟';
    animals.add(extra);
    final config = await env.loadConfig('g5', overrideText: jsonEncode(raw))
        as G5Config;
    final controller = G5Controller(
      config: config,
      mode: config.modeById('animals'),
      scheduler: env.scheduler,
      audio: env.audio,
      dataStore: env.dataStore,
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
    expect(controller.activeAnimals.length, 5);
    final cards = find.byWidgetPredicate((w) {
      final key = w.key;
      return key is ValueKey<String> && key.value.startsWith('g5-animal-');
    });
    expect(cards, findsNWidgets(5));
    for (var i = 0; i < 5; i++) {
      final rect = tester.getRect(cards.at(i));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(1920));
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('g5 屏幕 B 模式演示：显示提示图与答对了按钮', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final config = await env.loadConfig('g5') as G5Config;
    final controller = G5Controller(
      config: config,
      mode: config.modeById('song'),
      scheduler: env.scheduler,
      audio: env.audio,
      dataStore: env.dataStore,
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
            phase: GamePhase.demo,
          ),
        ),
      ),
    ));
    controller.startDemo(() {});
    await tester.pump();
    expect(find.byKey(const ValueKey('g5-praise-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('g5-hint')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('g5-praise-button')));
    await tester.pump();
    expect(controller.state, G5State.idle);
    expect(env.todayEvents, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('g5 屏幕 A 模式：A3 点当前动物触发重听，点其它动物无效', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final config = await env.loadConfig('g5') as G5Config;
    final controller = G5Controller(
      config: config,
      mode: config.modeById('animals'),
      scheduler: env.scheduler,
      audio: env.audio,
      dataStore: env.dataStore,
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
          child: G5Screen(controller: controller, phase: GamePhase.trial),
        ),
      ),
    ));
    controller.startTrial();
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('g5-animal-cat')));
    await flush();
    env.scheduler.advance(const Duration(milliseconds: 500));
    env.audio.completeNextVoice();
    await flush();
    await tester.pump();
    expect(controller.state, G5State.a3);
    final cat = controller.currentAnimal!;
    final callsBefore = env.audio.voiceLog.length;

    await tester.tap(find.byKey(const ValueKey('g5-animal-dog')));
    await tester.pump();
    expect(controller.isReplayingCall, isFalse);
    expect(env.audio.voiceLog.length, callsBefore);

    await tester.tap(find.byKey(const ValueKey('g5-animal-cat')));
    await tester.pump();
    expect(controller.isReplayingCall, isTrue);
    expect(env.audio.voiceLog.length, callsBefore + 1);
    expect(env.audio.voiceLog.last, cat.callSound);
    env.scheduler.advance(const Duration(milliseconds: 250));
    await tester.pump();
    expect(controller.showCallFrame, isTrue);
    expect(
      find.byWidgetPredicate(
        (w) => w is GameAssetImage && w.assetRef == cat.callFrame,
      ),
      findsOneWidget,
    );
    env.scheduler.advance(const Duration(milliseconds: 500));
    env.audio.completeNextVoice();
    await flush();
    await tester.pump();
    expect(controller.isReplayingCall, isFalse);
    expect(
      find.byWidgetPredicate(
        (w) => w is GameAssetImage && w.assetRef == cat.callFrame,
      ),
      findsNothing,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('g5 屏幕 A 模式：A2 期间点动物不触发重听', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final config = await env.loadConfig('g5') as G5Config;
    final controller = G5Controller(
      config: config,
      mode: config.modeById('animals'),
      scheduler: env.scheduler,
      audio: env.audio,
      dataStore: env.dataStore,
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
          child: G5Screen(controller: controller, phase: GamePhase.trial),
        ),
      ),
    ));
    controller.startTrial();
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('g5-animal-cat')));
    await tester.pump();
    expect(controller.state, G5State.a2);
    await tester.tap(find.byKey(const ValueKey('g5-animal-cat')));
    await tester.pump();
    expect(controller.isReplayingCall, isFalse);
    expect(env.audio.voiceLog.length, 1);
    await tester.pumpWidget(const SizedBox());
  });
}
