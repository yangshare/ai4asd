import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/features/games/core/assets/game_asset_image.dart';
import 'package:ai4asd/features/games/core/assets/game_asset_resolver.dart';
import 'package:ai4asd/features/games/core/assets/huihui_rig.dart';
import 'package:ai4asd/features/games/core/assets/huihui_rig_view.dart';
import 'package:ai4asd/features/games/core/assets/huihui_player.dart';
import 'package:ai4asd/features/games/core/games_providers.dart';
import 'package:ai4asd/features/games/core/widgets/game_placeholder.dart';

const _ids = [
  'idle',
  'walk',
  'happy',
  'encourage',
  'clap',
  'eat',
  'sleepy',
  'dance',
];

void _expectPoseClose(HuihuiPartPose a, HuihuiPartPose b,
    {double eps = 1e-6}) {
  expect(a.dx, closeTo(b.dx, eps));
  expect(a.dy, closeTo(b.dy, eps));
  expect(a.rotation, closeTo(b.rotation, eps));
  expect(a.scaleX, closeTo(b.scaleX, eps));
  expect(a.scaleY, closeTo(b.scaleY, eps));
  expect(a.opacity, closeTo(b.opacity, eps));
}

void _expectFinite(HuihuiPartPose p, String label) {
  for (final v in [p.dx, p.dy, p.rotation, p.scaleX, p.scaleY, p.opacity]) {
    expect(v.isFinite, isTrue, reason: '$label 出现非有限值');
  }
}

void _expectSmooth(String label, HuihuiPartPose a, HuihuiPartPose b) {
  expect((b.dx - a.dx).abs(), lessThan(0.02), reason: '$label dx 单帧突跳');
  expect((b.dy - a.dy).abs(), lessThan(0.02), reason: '$label dy 单帧突跳');
  expect((b.rotation - a.rotation).abs(), lessThan(0.3),
      reason: '$label rotation 单帧突跳');
  expect((b.scaleX - a.scaleX).abs(), lessThan(0.03),
      reason: '$label scaleX 单帧突跳');
  expect((b.scaleY - a.scaleY).abs(), lessThan(0.03),
      reason: '$label scaleY 单帧突跳');
  expect((b.opacity - a.opacity).abs(), lessThan(0.1),
      reason: '$label opacity 单帧突跳');
}

Widget _wrap(GameAssetResolver resolver, Widget child) => ProviderScope(
      overrides: [
        gameAssetResolverProvider.overrideWithValue(resolver),
      ],
      child: MaterialApp(home: Center(child: child)),
    );

String _partRef(WidgetTester tester, HuihuiPart part) {
  final image = tester.widget<GameAssetImage>(
    find.descendant(
      of: find.byKey(ValueKey('huihui-part-${part.name}')),
      matching: find.byType(GameAssetImage),
    ),
  );
  return image.assetRef;
}

Future<GameAssetResolver> _pumpPlayer(WidgetTester tester, Widget child) async {
  final dir = Directory.systemTemp.createTempSync('ai4asd_huihui_player_');
  addTearDown(() => dir.deleteSync(recursive: true));
  final resolver = GameAssetResolver(gamesDir: dir);
  await tester.pumpWidget(_wrap(resolver, child));
  return resolver;
}

void main() {
  test('片段解析：8 套动画、循环标记与时长', () {
    for (final id in _ids) {
      final clip = huihuiClipFor(id);
      expect(clip, isNotNull, reason: id);
      expect(clip!.id, id);
      expect(clip.duration, greaterThan(Duration.zero), reason: id);
      expect(huihuiClipFor('huihui_$id')!.id, id);
      expect(clip.poseAt(Duration.zero).face, clip.face, reason: id);
    }
    expect(huihuiClipFor('idle')!.loop, isTrue);
    expect(huihuiClipFor('dance')!.loop, isTrue);
    for (final id in ['walk', 'happy', 'encourage', 'clap', 'eat', 'sleepy']) {
      expect(huihuiClipFor(id)!.loop, isFalse, reason: id);
    }
    expect(huihuiClipFor('unknown'), isNull);
    expect(normalizeHuihuiAnimId(' huihui_dance '), 'dance');
    expect(normalizeHuihuiAnimId('walk'), 'walk');
  });

  test('循环片段首尾姿态一致', () {
    for (final id in ['idle', 'dance']) {
      final clip = huihuiClipFor(id)!;
      final a = clip.poseAt(Duration.zero);
      final b = clip.poseAt(clip.duration);
      expect(a.face, b.face, reason: id);
      _expectPoseClose(a.root, b.root);
      for (final part in HuihuiPart.values) {
        _expectPoseClose(a.part(part), b.part(part));
      }
    }
  });

  test('所有片段姿态有限且无单帧突跳', () {
    for (final id in _ids) {
      final clip = huihuiClipFor(id)!;
      final total = clip.duration.inMicroseconds;
      var prev = clip.poseAt(Duration.zero);
      _expectFinite(prev.root, '$id root');
      for (final p in HuihuiPart.values) {
        _expectFinite(prev.part(p), '$id ${p.name}');
      }
      for (var us = 16667; us <= total; us += 16667) {
        final cur = clip.poseAt(Duration(microseconds: math.min(us, total)));
        _expectFinite(cur.root, '$id root');
        _expectSmooth('$id root', prev.root, cur.root);
        for (final part in HuihuiPart.values) {
          _expectFinite(cur.part(part), '$id ${part.name}');
          _expectSmooth('$id ${part.name}', prev.part(part), cur.part(part));
        }
        prev = cur;
      }
    }
  });

  test('动作语义：idle 呼吸、表情 normal、小勺隐藏', () {
    final clip = huihuiClipFor('idle')!;
    final start = clip.poseAt(Duration.zero);
    final mid = clip.poseAt(const Duration(milliseconds: 800));
    expect(start.face, HuihuiFace.normal);
    expect(start.part(HuihuiPart.body).scaleY, closeTo(1, 1e-6));
    expect(start.part(HuihuiPart.spoon).opacity, 0);
    expect(mid.part(HuihuiPart.body).scaleY, lessThan(0.995));
    expect(mid.part(HuihuiPart.head).rotation.abs(), greaterThan(0.01));
    expect(mid.part(HuihuiPart.spoon).opacity, 0);
  });

  test('动作语义：walk 左右脚交替抬起、结束回到中性', () {
    final clip = huihuiClipFor('walk')!;
    final leftStep = clip.poseAt(const Duration(milliseconds: 300));
    final rightStep = clip.poseAt(const Duration(milliseconds: 900));
    expect(leftStep.part(HuihuiPart.footLeft).dy, lessThan(-0.01));
    expect(leftStep.part(HuihuiPart.footRight).dy, closeTo(0, 1e-9));
    expect(rightStep.part(HuihuiPart.footRight).dy, lessThan(-0.01));
    expect(rightStep.part(HuihuiPart.footLeft).dy, closeTo(0, 1e-9));
    final end = clip.poseAt(clip.duration);
    _expectPoseClose(end.root, HuihuiPartPose.identity);
    for (final part in HuihuiPart.values) {
      if (part == HuihuiPart.spoon) {
        expect(end.part(part).opacity, 0);
      } else {
        _expectPoseClose(end.part(part), HuihuiPartPose.identity);
      }
    }
  });

  test('动作语义：happy 跳起举臂、表情 happy', () {
    final clip = huihuiClipFor('happy')!;
    final mid = clip.poseAt(const Duration(milliseconds: 500));
    expect(mid.face, HuihuiFace.happy);
    expect(mid.root.dy, lessThan(-0.01));
    expect(mid.part(HuihuiPart.armLeft).rotation, greaterThan(0.5));
    expect(mid.part(HuihuiPart.armRight).rotation, lessThan(-0.5));
    final end = clip.poseAt(clip.duration);
    expect(end.root.dy, closeTo(0, 1e-6));
    expect(end.part(HuihuiPart.armLeft).rotation, greaterThan(1.5));
    expect(end.part(HuihuiPart.armRight).rotation, lessThan(-1.5));
  });

  test('动作语义：encourage 歪头挥臂', () {
    final clip = huihuiClipFor('encourage')!;
    final samples = [
      for (var ms = 200; ms <= 900; ms += 50)
        clip.poseAt(Duration(milliseconds: ms))
            .part(HuihuiPart.armRight)
            .rotation
    ];
    expect(
        samples.reduce((a, b) => math.max(a, b)) -
            samples.reduce((a, b) => math.min(a, b)),
        greaterThan(0.4));
    final mid = clip.poseAt(const Duration(milliseconds: 600));
    expect(mid.face, HuihuiFace.normal);
    expect(mid.part(HuihuiPart.head).rotation, greaterThan(0.05));
    expect(mid.part(HuihuiPart.armRight).rotation, lessThan(-0.5));
    final end = clip.poseAt(clip.duration);
    expect(end.part(HuihuiPart.head).rotation, closeTo(0, 1e-6));
    expect(end.part(HuihuiPart.armRight).rotation, closeTo(0, 1e-6));
  });

  test('动作语义：clap 三次合掌、表情 happy', () {
    final clip = huihuiClipFor('clap')!;
    final peaks = <double>[];
    for (var ms = 0; ms <= clip.duration.inMilliseconds; ms += 5) {
      peaks.add(clip.poseAt(Duration(milliseconds: ms))
          .part(HuihuiPart.armLeft)
          .rotation
          .abs());
    }
    var count = 0;
    for (var i = 1; i < peaks.length - 1; i++) {
      if (peaks[i] > peaks[i - 1] &&
          peaks[i] >= peaks[i + 1] &&
          peaks[i] > 0.25) {
        count++;
      }
    }
    expect(count, 3);
    final meet = clip.poseAt(const Duration(milliseconds: 550));
    expect(meet.face, HuihuiFace.happy);
    expect(meet.part(HuihuiPart.armLeft).rotation, lessThan(-0.25));
    expect(meet.part(HuihuiPart.armRight).rotation, greaterThan(0.25));
  });

  test('动作语义：eat 举勺咀嚼、小勺仅 eat 可见、表情 happy', () {
    final clip = huihuiClipFor('eat')!;
    final mid = clip.poseAt(const Duration(milliseconds: 1000));
    expect(mid.face, HuihuiFace.happy);
    expect(mid.part(HuihuiPart.armRight).rotation, greaterThan(1.0));
    expect(mid.part(HuihuiPart.spoon).opacity, closeTo(1, 1e-6));
    final end = clip.poseAt(clip.duration);
    expect(end.part(HuihuiPart.armRight).rotation, closeTo(0, 1e-6));
    expect(end.part(HuihuiPart.spoon).opacity, closeTo(0, 1e-6));
    for (final id in ['idle', 'walk', 'happy', 'encourage', 'clap', 'sleepy', 'dance']) {
      expect(huihuiClipFor(id)!.poseAt(const Duration(milliseconds: 300))
          .part(HuihuiPart.spoon).opacity, 0, reason: id);
    }
  });

  test('动作语义：sleepy 低头闭眼、身体下沉、尾巴下垂', () {
    final clip = huihuiClipFor('sleepy')!;
    final done = clip.poseAt(clip.duration);
    expect(done.face, HuihuiFace.sleepy);
    expect(done.part(HuihuiPart.head).dy, greaterThan(0.01));
    expect(done.part(HuihuiPart.head).rotation, greaterThan(0.05));
    expect(done.part(HuihuiPart.body).scaleY, lessThan(0.97));
    expect(done.part(HuihuiPart.tail).rotation, greaterThan(0.05));
    expect(done.part(HuihuiPart.spoon).opacity, 0);
  });

  test('动作语义：dance 双臂交替、表情 happy', () {
    final clip = huihuiClipFor('dance')!;
    final q1 = clip.poseAt(const Duration(milliseconds: 300));
    final q3 = clip.poseAt(const Duration(milliseconds: 900));
    expect(q1.face, HuihuiFace.happy);
    expect(q1.part(HuihuiPart.armLeft).rotation.abs(),
        greaterThan(q1.part(HuihuiPart.armRight).rotation.abs()));
    expect(q3.part(HuihuiPart.armRight).rotation.abs(),
        greaterThan(q3.part(HuihuiPart.armLeft).rotation.abs()));
    expect(q1.part(HuihuiPart.armLeft).rotation, greaterThan(0.5));
    expect(q3.part(HuihuiPart.armRight).rotation, lessThan(-0.5));
  });

  testWidgets('HuihuiRigView 渲染图层、按尺寸解码并开启 gapless', (tester) async {
    final dir = Directory.systemTemp.createTempSync('ai4asd_rig_view_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final resolver = GameAssetResolver(gamesDir: dir);
    await tester.pumpWidget(_wrap(
      resolver,
      HuihuiRigView(
        clip: huihuiClipFor('idle')!,
        elapsed: Duration.zero,
        size: 300,
      ),
    ));
    await tester.pump();
    expect(find.byKey(const ValueKey('huihui-part-spoon')), findsNothing);
    expect(_partRef(tester, HuihuiPart.head), HuihuiRigAssets.headNormal);
    final images = tester
        .widgetList<Image>(find.descendant(
          of: find.byType(HuihuiRigView),
          matching: find.byType(Image),
        ))
        .toList();
    expect(images.length, 7);
    for (final image in images) {
      expect(image.gaplessPlayback, isTrue);
      expect(image.image, isA<ResizeImage>());
      expect((image.image as ResizeImage).width, 450);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('HuihuiRigView 按表情/道具渲染并绘制特效', (tester) async {
    final dir = Directory.systemTemp.createTempSync('ai4asd_rig_view2_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final resolver = GameAssetResolver(gamesDir: dir);
    Future<void> pumpClip(String id,
        {Duration elapsed = Duration.zero, bool effectsVisible = true}) async {
      await tester.pumpWidget(_wrap(
        resolver,
        HuihuiRigView(
          clip: huihuiClipFor(id)!,
          elapsed: elapsed,
          size: 200,
          effectsVisible: effectsVisible,
        ),
      ));
      await tester.pump();
    }

    await pumpClip('happy', elapsed: const Duration(milliseconds: 500));
    expect(_partRef(tester, HuihuiPart.head), HuihuiRigAssets.headHappy);
    expect(
      find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is HuihuiRigEffectPainter),
      findsOneWidget,
    );

    await pumpClip('eat', elapsed: const Duration(milliseconds: 1000));
    expect(find.byKey(const ValueKey('huihui-part-spoon')), findsOneWidget);
    expect(_partRef(tester, HuihuiPart.head), HuihuiRigAssets.headHappy);

    await pumpClip('sleepy', elapsed: const Duration(milliseconds: 2000));
    expect(_partRef(tester, HuihuiPart.head), HuihuiRigAssets.headSleepy);

    await pumpClip('idle');
    expect(
      find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is HuihuiRigEffectPainter),
      findsNothing,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('HuihuiPlayer 未知动画显示占位、记缺失并停止 ticker', (tester) async {
    final resolver = await _pumpPlayer(
        tester, const HuihuiPlayer(animId: 'unknown', size: 100));
    await tester.pump();
    expect(find.byType(GamePlaceholder), findsOneWidget);
    expect(tester.binding.transientCallbackCount, 0);
    final log = File('${resolver.gamesDir.path}/manifest_missing.log');
    expect(log.existsSync(), isTrue);
    expect(log.readAsStringSync(), contains('缺失素材: huihui_unknown'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('HuihuiPlayer 一次性播完自动接续 afterAnimId', (tester) async {
    await _pumpPlayer(
      tester,
      const HuihuiPlayer(animId: 'happy', size: 100, afterAnimId: 'dance'),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('huihui-rig-happy')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pump();
    expect(find.byKey(const ValueKey('huihui-rig-dance')), findsOneWidget);
    expect(find.byType(GamePlaceholder), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('HuihuiPlayer didUpdateWidget 响应 afterAnimId 变化', (tester) async {
    final resolver = await _pumpPlayer(
        tester, const HuihuiPlayer(animId: 'clap', size: 100));
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump();
    expect(find.byKey(const ValueKey('huihui-rig-clap')), findsOneWidget);
    await tester.pumpWidget(_wrap(resolver,
        const HuihuiPlayer(animId: 'clap', size: 100, afterAnimId: 'idle')));
    await tester.pump();
    expect(find.byKey(const ValueKey('huihui-rig-idle')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('HuihuiPlayer 一次性播完定格并停止 ticker', (tester) async {
    await _pumpPlayer(tester, const HuihuiPlayer(animId: 'clap', size: 100));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump();
    expect(find.byKey(const ValueKey('huihui-rig-clap')), findsOneWidget);
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('HuihuiPlayer 循环动画连续变化而非换图', (tester) async {
    await _pumpPlayer(tester, const HuihuiPlayer(animId: 'idle', size: 100));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    List<double> body() => tester
        .widget<Transform>(find.byKey(const ValueKey('huihui-part-body')))
        .transform
        .storage
        .toList();
    final before = body();
    await tester.pump(const Duration(milliseconds: 200));
    expect(body(), isNot(equals(before)));
    expect(find.byKey(const ValueKey('huihui-rig-idle')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('HuihuiPlayer 按动画切换头部表情图层', (tester) async {
    final resolver = await _pumpPlayer(
        tester, const HuihuiPlayer(animId: 'idle', size: 100));
    await tester.pump();
    expect(_partRef(tester, HuihuiPart.head), HuihuiRigAssets.headNormal);
    await tester.pumpWidget(
        _wrap(resolver, const HuihuiPlayer(animId: 'happy', size: 100)));
    await tester.pump();
    expect(_partRef(tester, HuihuiPart.head), HuihuiRigAssets.headHappy);
    await tester.pumpWidget(
        _wrap(resolver, const HuihuiPlayer(animId: 'sleepy', size: 100)));
    await tester.pump();
    expect(_partRef(tester, HuihuiPart.head), HuihuiRigAssets.headSleepy);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('HuihuiPlayer 图层按尺寸解码、gapless 且小勺仅 eat 渲染', (tester) async {
    final resolver = await _pumpPlayer(
        tester, const HuihuiPlayer(animId: 'idle', size: 300));
    await tester.pump();
    final images = tester.widgetList<Image>(find.descendant(
      of: find.byType(HuihuiRigView),
      matching: find.byType(Image),
    ));
    expect(images, isNotEmpty);
    for (final image in images) {
      expect(image.gaplessPlayback, isTrue);
      expect(image.image, isA<ResizeImage>());
      expect((image.image as ResizeImage).width, 450);
    }
    expect(find.byKey(const ValueKey('huihui-part-spoon')), findsNothing);
    await tester.pumpWidget(
        _wrap(resolver, const HuihuiPlayer(animId: 'eat', size: 300)));
    await tester.pump();
    expect(find.byKey(const ValueKey('huihui-part-spoon')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
