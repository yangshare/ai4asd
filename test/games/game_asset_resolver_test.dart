import 'dart:io';

import 'package:flutter/painting.dart' show ResizeImage;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/features/games/core/assets/game_asset_image.dart';
import 'package:ai4asd/features/games/core/assets/game_asset_resolver.dart';
import 'package:ai4asd/features/games/core/assets/huihui_player.dart';
import 'package:ai4asd/features/games/core/games_providers.dart';
import 'package:ai4asd/features/games/core/widgets/game_placeholder.dart';

String _currentRef(WidgetTester tester) =>
    tester.widget<GameAssetImage>(find.byType(GameAssetImage)).assetRef;

void main() {
  test('resolve 路径规则', () {
    final dir = Directory.systemTemp.createTempSync('ai4asd_resolve_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final resolver = GameAssetResolver(gamesDir: dir);
    expect(resolver.resolve('g1/bg/g1_bg_home.jpg'),
        'assets/games/g1/bg/g1_bg_home.jpg');
    expect(resolver.resolve('g3/bg_fallback_sky.jpg'),
        'assets/games/g3/bg_fallback_sky.jpg');
    expect(resolver.resolve('voice_g1_ask_01.wav'),
        'assets/games/common/voice/voice_g1_ask_01.wav');
    expect(resolver.resolve('sfx_correct.wav'),
        'assets/games/common/sfx/sfx_correct.wav');
    expect(resolver.resolve('ui_hourglass@2x.png'),
        'assets/games/common/ui/ui_hourglass@2x.png');
    expect(resolver.resolve('assets/games/g1/bg/g1_bg_home.jpg'),
        'assets/games/g1/bg/g1_bg_home.jpg');
    expect(resolver.resolve('other.wav'), 'assets/games/other.wav');
    expect(resolver.assetKey('voice_g1_ask_01.wav'),
        'games/common/voice/voice_g1_ask_01.wav');
  });

  test('huihuiFrames 帧数与命名', () {
    final dir = Directory.systemTemp.createTempSync('ai4asd_frames_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final resolver = GameAssetResolver(gamesDir: dir);
    const counts = {
      'idle': 2,
      'walk': 8,
      'happy': 8,
      'encourage': 6,
      'clap': 6,
      'eat': 10,
      'sleepy': 8,
      'dance': 12,
    };
    counts.forEach((name, count) {
      final frames = resolver.huihuiFrames('huihui_$name');
      expect(frames.length, count);
      expect(frames.first,
          'assets/games/common/huihui/huihui_$name/huihui_${name}_0001.png');
      expect(frames.last,
          'assets/games/common/huihui/huihui_$name/huihui_${name}_${count.toString().padLeft(4, '0')}.png');
    });
    expect(GameAssetResolver.isHuihuiLoop('idle'), isTrue);
    expect(GameAssetResolver.isHuihuiLoop('huihui_dance'), isTrue);
    expect(GameAssetResolver.isHuihuiLoop('walk'), isFalse);
    expect(resolver.huihuiFrames('unknown'), isEmpty);
  });

  test('huihuiFrameDuration：idle 1 秒/帧，其余 12fps', () {
    expect(GameAssetResolver.huihuiDefaultFrameDuration,
        const Duration(microseconds: 83333));
    expect(GameAssetResolver.huihuiIdleFrameDuration,
        const Duration(seconds: 1));
    expect(GameAssetResolver.huihuiFrameDuration('idle'),
        const Duration(seconds: 1));
    expect(GameAssetResolver.huihuiFrameDuration('huihui_idle'),
        const Duration(seconds: 1));
    expect(GameAssetResolver.huihuiFrameDuration('happy'),
        const Duration(microseconds: 83333));
    expect(GameAssetResolver.huihuiFrameDuration('dance'),
        const Duration(microseconds: 83333));
  });

  test('reportMissing 去重写日志且可跨实例去重', () {
    final dir = Directory.systemTemp.createTempSync('ai4asd_missing_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final resolver = GameAssetResolver(gamesDir: dir);
    resolver.reportMissing('missing_a.png');
    resolver.reportMissing('missing_a.png');
    resolver.reportMissing('missing_b.png');
    final log = File('${dir.path}/manifest_missing.log');
    expect(log.readAsLinesSync(),
        ['缺失素材: missing_a.png', '缺失素材: missing_b.png']);
    final second = GameAssetResolver(gamesDir: dir);
    second.reportMissing('missing_a.png');
    expect(log.readAsLinesSync().length, 2);
  });

  testWidgets('GameAssetImage 缺图显示占位并写日志', (tester) async {
    final dir = Directory.systemTemp.createTempSync('ai4asd_image_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final resolver = GameAssetResolver(gamesDir: dir);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        gameAssetResolverProvider.overrideWithValue(resolver),
      ],
      child: const MaterialApp(
        home: Center(
          child: GameAssetImage(
            ref: 'ui_not_exist@2x.png',
            width: 200,
            height: 200,
          ),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(GamePlaceholder), findsOneWidget);
    expect(find.text('ui_not_exist@2x.png'), findsOneWidget);
    final log = File('${dir.path}/manifest_missing.log');
    expect(log.existsSync(), isTrue);
    expect(log.readAsStringSync(), contains('缺失素材: ui_not_exist@2x.png'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('HuihuiPlayer 空帧表停止 ticker 不再调度帧', (tester) async {
    final dir = Directory.systemTemp.createTempSync('ai4asd_huihui_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final resolver = GameAssetResolver(gamesDir: dir);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        gameAssetResolverProvider.overrideWithValue(resolver),
      ],
      child: const MaterialApp(
        home: Center(child: HuihuiPlayer(animId: 'unknown', size: 100)),
      ),
    ));
    await tester.pump();
    expect(find.byType(GamePlaceholder), findsOneWidget);
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('HuihuiPlayer didUpdateWidget 响应 afterAnimId 变化', (tester) async {
    final dir = Directory.systemTemp.createTempSync('ai4asd_huihui2_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final resolver = GameAssetResolver(gamesDir: dir);
    Widget build({String? after}) => ProviderScope(
          overrides: [
            gameAssetResolverProvider.overrideWithValue(resolver),
          ],
          child: MaterialApp(
            home: Center(
              child: HuihuiPlayer(
                animId: 'clap',
                size: 100,
                afterAnimId: after,
              ),
            ),
          ),
        );
    await tester.pumpWidget(build());
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(
      _currentRef(tester),
      'assets/games/common/huihui/huihui_clap/huihui_clap_0006.png',
    );
    await tester.pumpWidget(build(after: 'idle'));
    await tester.pump();
    expect(
      _currentRef(tester),
      'assets/games/common/huihui/huihui_idle/huihui_idle_0001.png',
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('HuihuiPlayer idle 按 1 秒/帧循环', (tester) async {
    final dir = Directory.systemTemp.createTempSync('ai4asd_huihui_idle_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final resolver = GameAssetResolver(gamesDir: dir);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        gameAssetResolverProvider.overrideWithValue(resolver),
      ],
      child: const MaterialApp(
        home: Center(child: HuihuiPlayer(animId: 'idle', size: 100)),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 900));
    expect(
      _currentRef(tester),
      'assets/games/common/huihui/huihui_idle/huihui_idle_0001.png',
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      _currentRef(tester),
      'assets/games/common/huihui/huihui_idle/huihui_idle_0002.png',
    );
    await tester.pump(const Duration(milliseconds: 1000));
    expect(
      _currentRef(tester),
      'assets/games/common/huihui/huihui_idle/huihui_idle_0001.png',
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('HuihuiPlayer 非 idle 仍按 12fps', (tester) async {
    final dir = Directory.systemTemp.createTempSync('ai4asd_huihui_clap_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final resolver = GameAssetResolver(gamesDir: dir);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        gameAssetResolverProvider.overrideWithValue(resolver),
      ],
      child: const MaterialApp(
        home: Center(child: HuihuiPlayer(animId: 'clap', size: 100)),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(
      _currentRef(tester),
      'assets/games/common/huihui/huihui_clap/huihui_clap_0006.png',
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('HuihuiPlayer 渲染参数：gapless 与按尺寸解码', (tester) async {
    final dir = Directory.systemTemp.createTempSync('ai4asd_huihui_render_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final resolver = GameAssetResolver(gamesDir: dir);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        gameAssetResolverProvider.overrideWithValue(resolver),
      ],
      child: const MaterialApp(
        home: Center(child: HuihuiPlayer(animId: 'idle', size: 300)),
      ),
    ));
    await tester.pump();
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.gaplessPlayback, isTrue);
    expect(image.image, isA<ResizeImage>());
    expect((image.image as ResizeImage).width, 450);
    await tester.pumpWidget(const SizedBox());
  });
}
