import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/features/games/core/audio/audioplayers_game_audio.dart';
import 'package:ai4asd/features/games/core/widgets/game_placeholder.dart';

import '../support/game_test_support.dart';

void main() {
  testWidgets('配置引用缺失图片：显示占位并写 manifest_missing.log',
      (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final raw =
        jsonDecode(File('assets/games/config/g1.json').readAsStringSync())
            as Map<String, dynamic>;
    raw['bg'] = 'g1/bg/not_exist_bg.jpg';
    final cfgDir = Directory('${env.gamesDir.path}/config')
      ..createSync(recursive: true);
    File('${cfgDir.path}/g1.json')
        .writeAsStringSync(jsonEncode(raw));
    await pumpGameShell(
      tester,
      initialLocation: '/games/g1/pick',
      gamesDir: env.gamesDir,
      scheduler: env.scheduler,
      audio: env.audio,
      assetLoader: (key) async => File(key).readAsStringSync(),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(GamePlaceholder), findsWidgets);
    expect(tester.takeException(), isNull);
    final log = File('${env.gamesDir.path}/manifest_missing.log');
    expect(log.existsSync(), isTrue);
    expect(log.readAsStringSync(), contains('g1/bg/not_exist_bg.jpg'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('音频全部缺失：流程仍可完成一题并落盘事件', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final backend = FakeGameAudioBackend()..failAll = true;
    final missingAudio = AudioplayersGameAudio(
      resolver: env.resolver,
      scheduler: env.scheduler,
      backend: backend,
    );
    addTearDown(() async => missingAudio.dispose());
    await pumpGameShell(
      tester,
      initialLocation: '/games/g1/pick',
      gamesDir: env.gamesDir,
      scheduler: env.scheduler,
      audio: missingAudio,
      assetLoader: (key) async => File(key).readAsStringSync(),
    );
    env.scheduler.advance(const Duration(seconds: 3));
    await flush();
    await tester.pump();
    await flush();
    await tester.pump();
    // g1 pick 现在有 Demo：先点跳过进入 Trial
    await tester.tap(find.byKey(const ValueKey('game-skip-button')));
    await tester.pump();
    await flush();
    await tester.pump();
    final optionFinder = find.byWidgetPredicate((w) {
      final key = w.key;
      return key is ValueKey<String> && key.value.startsWith('g1-option-');
    });
    expect(optionFinder, findsWidgets);
    await tester.tap(optionFinder.first);
    await flush();
    await tester.pump();
    expect(find.byKey(const ValueKey('g1-continue')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('g1-continue')));
    await flush();
    await tester.pump();
    expect(env.todayEvents.length, 1);
    final log = File('${env.gamesDir.path}/manifest_missing.log');
    expect(log.existsSync(), isTrue);
    final content = log.readAsStringSync();
    expect(content, contains('voice_g1_ask_01.wav'));
    expect(content, contains('sfx_reward_jingle.wav'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('配置损坏：使用内置默认配置进入游戏不白屏', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final router = await pumpGameShell(
      tester,
      initialLocation: '/games/g1/pick',
      gamesDir: env.gamesDir,
      scheduler: env.scheduler,
      audio: env.audio,
      assetLoader: (key) async => '{broken json',
    );
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('game-welcome')), findsOneWidget);
    expect(
      router.routerDelegate.currentConfiguration.uri.path,
      '/games/g1/pick',
    );
    final log = File('${env.gamesDir.path}/game_error.log');
    expect(log.existsSync(), isTrue);
    expect(log.readAsStringSync(), contains('解析失败'));
    await tester.pumpWidget(const SizedBox());
  });
}
