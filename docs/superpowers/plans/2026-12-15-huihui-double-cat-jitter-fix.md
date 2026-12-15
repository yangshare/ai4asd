# 灰灰双猫与动画抖动修复 实现计划

> **面向 AI 代理的工作者：** 必需子技能：使用 superpowers:subagent-driven-development（推荐）或 superpowers:executing-plans 逐任务实现此计划。步骤使用复选框（`- [ ]`）语法来跟踪进度。

**目标：** 修复 g1 S6 奖励画面出现两只灰灰，以及灰灰序列帧播放的换帧闪烁与 idle 待机 6Hz 抽搐。

**架构：** 在 `GameAssetResolver` 集中定义灰灰帧时长（idle 1 秒/帧，其余 12fps）；`HuihuiPlayer` 去掉逐帧 `ValueKey`、开启 `gaplessPlayback`、按显示尺寸解码并预解码当前动画全部帧；`G1Screen` 的 S6 只保留顶部常驻灰灰，用现有 `afterAnimId` 机制在 `happy` 播完后接 `dance` 循环，`_rewardOverlay` 只保留礼花。

**技术栈：** Flutter / Dart 3.14 / material_ui / flutter_test / Riverpod

**规格：** `docs/superpowers/specs/2026-12-15-huihui-double-cat-jitter-fix-design.md`

---

## 文件结构

- 修改 `lib/features/games/core/assets/game_asset_resolver.dart`：新增 `huihuiDefaultFrameDuration`、`huihuiIdleFrameDuration` 常量与 `huihuiFrameDuration(animId)`。
- 修改 `lib/features/games/core/assets/game_asset_image.dart`：新增 `gaplessPlayback`、`cacheWidth` 可选参数并透传给 `Image.asset`。
- 修改 `lib/features/games/core/assets/huihui_player.dart`：`_onTick` 改用 `huihuiFrameDuration`；去掉逐帧 `ValueKey`；传 `gaplessPlayback: true` 与 `cacheWidth`；初始依赖就绪和 `_switchAnim` 时预解码当前动画全部帧。
- 修改 `lib/features/games/g1/g1_screen.dart`：S6 常驻灰灰传 `afterAnimId: inReward ? 'dance' : null`；`_rewardOverlay()` 只保留 `GameCelebration`。
- 修改 `test/games/game_asset_resolver_test.dart`：新增帧时长、idle 节奏、非 idle 12fps、渲染参数测试；`didUpdateWidget` 测试改用 `GameAssetImage.assetRef` 断言。
- 修改 `test/games/g1_screen_test.dart`：新增 S6 单只灰灰与 `happy` → `dance` 测试。
- 不改：g2–g5、游戏 Home、统一壳 Welcome/Reward/Bye 覆盖层、`GameCelebration`、音频/事件/进度逻辑。

---

### 任务 1：灰灰帧时长与 idle 节奏

**文件：**
- 修改：`lib/features/games/core/assets/game_asset_resolver.dart:26-37`
- 修改：`lib/features/games/core/assets/huihui_player.dart:10`、`huihui_player.dart:67-94`
- 测试：`test/games/game_asset_resolver_test.dart`

- [ ] **步骤 1：编写失败的测试**

在 `test/games/game_asset_resolver_test.dart` 顶部 import 之后、`void main()` 之前新增辅助函数：

```dart
String _currentRef(WidgetTester tester) =>
    tester.widget<GameAssetImage>(find.byType(GameAssetImage)).assetRef;
```

在 `main()` 内 `huihuiFrames 帧数与命名` 测试之后新增 resolver 测试：

```dart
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
```

在 `main()` 末尾（`HuihuiPlayer didUpdateWidget 响应 afterAnimId 变化` 测试之后）新增两个 widget 测试：

```dart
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
```

- [ ] **步骤 2：运行测试验证失败**

运行：`flutter test test/games/game_asset_resolver_test.dart`

预期：FAIL（编译错误：`GameAssetResolver.huihuiFrameDuration`、`huihuiDefaultFrameDuration`、`huihuiIdleFrameDuration` 未定义）。

- [ ] **步骤 3：在 resolver 中新增帧时长常量与方法**

在 `lib/features/games/core/assets/game_asset_resolver.dart` 的 `huihuiLooping` 映射之后、`/// 配置引用 → 相对 assets/ 根的 key` 注释之前插入：

```dart
  static const Duration huihuiDefaultFrameDuration =
      Duration(microseconds: 83333); // 12fps
  static const Duration huihuiIdleFrameDuration = Duration(seconds: 1);

  /// 灰灰动画帧间隔：idle 两帧呼吸循环为 1 秒/帧，其余动画 12fps。
  static Duration huihuiFrameDuration(String animId) =>
      normalizeAnimId(animId) == 'idle'
          ? huihuiIdleFrameDuration
          : huihuiDefaultFrameDuration;
```

- [ ] **步骤 4：运行测试验证部分通过、idle 节奏仍失败**

运行：`flutter test test/games/game_asset_resolver_test.dart`

预期：resolver 时长测试通过；`HuihuiPlayer 非 idle 仍按 12fps` 通过；`HuihuiPlayer idle 按 1 秒/帧循环` FAIL（2100ms 时当前为 `huihui_idle_0002.png`，期望 `huihui_idle_0001.png`）。

- [ ] **步骤 5：让 HuihuiPlayer 使用帧时长**

修改 `lib/features/games/core/assets/huihui_player.dart` 第 10 行类注释为：

```dart
/// 灰灰序列帧播放器：默认 12fps（idle 1 秒/帧）；循环动画（idle/dance）循环，
/// 其余播完停末帧。
```

修改 `_onTick` 开头（原第 72 行）：

原代码：

```dart
    final rawIndex = (elapsed.inMicroseconds / (1000000 / 12)).floor();
```

替换为：

```dart
    final frameMicros =
        GameAssetResolver.huihuiFrameDuration(_anim).inMicroseconds;
    final rawIndex = (elapsed.inMicroseconds / frameMicros).floor();
```

- [ ] **步骤 6：运行测试验证通过**

运行：`flutter test test/games/game_asset_resolver_test.dart`

预期：PASS（该文件全部测试通过）。

- [ ] **步骤 7：Commit**

```powershell
git add lib/features/games/core/assets/game_asset_resolver.dart lib/features/games/core/assets/huihui_player.dart test/games/game_asset_resolver_test.dart
git commit -m "fix(games): 灰灰 idle 待机改为 1 秒/帧" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### 任务 2：灰灰序列帧播放稳定化

**文件：**
- 修改：`lib/features/games/core/assets/game_asset_image.dart:8-45`
- 修改：`lib/features/games/core/assets/huihui_player.dart`（整文件）
- 测试：`test/games/game_asset_resolver_test.dart`

- [ ] **步骤 1：更新测试断言方式并新增渲染参数测试**

在 `test/games/game_asset_resolver_test.dart` 顶部新增 import：

```dart
import 'package:flutter/painting.dart' show ResizeImage;
```

将 `HuihuiPlayer didUpdateWidget 响应 afterAnimId 变化` 测试整体替换为：

```dart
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
```

在 `main()` 末尾（`HuihuiPlayer 非 idle 仍按 12fps` 测试之后）新增：

```dart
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
```

- [ ] **步骤 2：运行测试验证失败**

运行：`flutter test test/games/game_asset_resolver_test.dart`

预期：`HuihuiPlayer 渲染参数：gapless 与按尺寸解码` FAIL（当前 `gaplessPlayback` 为 false，provider 为 `AssetImage` 而非 `ResizeImage`）；其余测试通过。

- [ ] **步骤 3：为 GameAssetImage 增加 gaplessPlayback 与 cacheWidth**

将 `lib/features/games/core/assets/game_asset_image.dart` 整体改为：

```dart
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../games_providers.dart';
import '../widgets/game_placeholder.dart';

/// 图片加载：正常 `Image.asset`；缺图/解码失败渲染占位并记日志。
class GameAssetImage extends StatelessWidget {
  const GameAssetImage({
    super.key,
    required String ref,
    required this.width,
    required this.height,
    this.fit = BoxFit.contain,
    this.gaplessPlayback = false,
    this.cacheWidth,
  }) : assetRef = ref;

  final String assetRef;
  final double width;
  final double height;
  final BoxFit fit;
  final bool gaplessPlayback;
  final int? cacheWidth;

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, _) {
        final resolver = ref.watch(gameAssetResolverProvider);
        final path = resolver.resolve(assetRef);
        return Image.asset(
          path,
          width: width,
          height: height,
          fit: fit,
          gaplessPlayback: gaplessPlayback,
          cacheWidth: cacheWidth,
          errorBuilder: (_, _, _) {
            resolver.reportMissing(assetRef);
            return GamePlaceholder(
              ref: assetRef,
              width: width,
              height: height,
            );
          },
        );
      },
    );
  }
}
```

- [ ] **步骤 4：稳定 Image 元素、开启 gapless、按尺寸解码并预解码**

将 `lib/features/games/core/assets/huihui_player.dart` 整体改为：

```dart
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/painting.dart' show ResizeImage;
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../games_providers.dart';
import '../widgets/game_placeholder.dart';
import 'game_asset_image.dart';
import 'game_asset_resolver.dart';

/// 灰灰序列帧播放器：默认 12fps（idle 1 秒/帧）；循环动画（idle/dance）循环，
/// 其余播完停末帧。
class HuihuiPlayer extends ConsumerStatefulWidget {
  const HuihuiPlayer({
    super.key,
    required this.animId,
    required this.size,
    this.afterAnimId,
  });

  final String animId;
  final double size;
  final String? afterAnimId;

  @override
  ConsumerState<HuihuiPlayer> createState() => _HuihuiPlayerState();
}

class _HuihuiPlayerState extends ConsumerState<HuihuiPlayer>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  late String _anim;
  late List<String> _frames;
  int _frameIndex = 0;
  bool _finished = false;

  int get _decodePx =>
      ((widget.size * 1.5).round().clamp(256, 960)).toInt();

  @override
  void initState() {
    super.initState();
    _anim = widget.animId;
    _frames = ref.read(gameAssetResolverProvider).huihuiFrames(_anim);
    _ticker = createTicker(_onTick);
    if (_frames.isNotEmpty) _ticker.start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _precacheFrames();
  }

  @override
  void didUpdateWidget(covariant HuihuiPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animId != widget.animId) {
      _switchAnim(widget.animId);
    } else if (oldWidget.afterAnimId != widget.afterAnimId &&
        _finished &&
        widget.afterAnimId != null &&
        widget.afterAnimId!.isNotEmpty) {
      _switchAnim(widget.afterAnimId!);
    }
  }

  void _precacheFrames() {
    if (!mounted || _frames.isEmpty) return;
    final decodePx = _decodePx;
    for (final frame in _frames) {
      unawaited(
        precacheImage(
          ResizeImage(AssetImage(frame), width: decodePx),
          context,
          onError: (_, _) {},
        ),
      );
    }
  }

  void _switchAnim(String animId) {
    _anim = animId;
    _frames = ref.read(gameAssetResolverProvider).huihuiFrames(animId);
    _frameIndex = 0;
    _finished = false;
    _ticker.stop();
    if (_frames.isNotEmpty) _ticker.start();
    _precacheFrames();
    if (mounted) setState(() {});
  }

  void _onTick(Duration elapsed) {
    if (_frames.isEmpty) {
      _ticker.stop();
      return;
    }
    final frameMicros =
        GameAssetResolver.huihuiFrameDuration(_anim).inMicroseconds;
    final rawIndex = (elapsed.inMicroseconds / frameMicros).floor();
    final loop = GameAssetResolver.isHuihuiLoop(_anim);
    if (!loop && rawIndex >= _frames.length) {
      if (_finished) return;
      _finished = true;
      final after = widget.afterAnimId;
      if (after != null && after.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _switchAnim(after);
        });
      } else {
        _ticker.stop();
        if (_frameIndex != _frames.length - 1) {
          setState(() => _frameIndex = _frames.length - 1);
        }
      }
      return;
    }
    final next = loop ? rawIndex % _frames.length : rawIndex;
    if (next != _frameIndex) {
      setState(() => _frameIndex = next);
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_frames.isEmpty) {
      return GamePlaceholder(
        ref: 'huihui_$_anim',
        width: widget.size,
        height: widget.size,
      );
    }
    final index = _frameIndex.clamp(0, _frames.length - 1).toInt();
    return GameAssetImage(
      ref: _frames[index],
      width: widget.size,
      height: widget.size,
      gaplessPlayback: true,
      cacheWidth: _decodePx,
    );
  }
}
```

说明：`ResizeImage` 未由 `material_ui` 导出，必须从 `package:flutter/painting.dart` 显式引入；`precacheImage` 的 `ResizeImage(AssetImage(path), width: _decodePx)` 与 `Image.asset(cacheWidth: _decodePx)` 生成的 provider 使用同一缓存 key。

- [ ] **步骤 5：运行测试验证通过**

运行：`flutter test test/games/game_asset_resolver_test.dart`

预期：PASS（该文件全部测试通过）。

- [ ] **步骤 6：Commit**

```powershell
git add lib/features/games/core/assets/game_asset_image.dart lib/features/games/core/assets/huihui_player.dart test/games/game_asset_resolver_test.dart
git commit -m "fix(games): 灰灰序列帧换帧无闪烁并按尺寸解码" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### 任务 3：g1 S6 只保留一只灰灰并接续 dance

**文件：**
- 修改：`lib/features/games/g1/g1_screen.dart:82-126`、`g1_screen.dart:273-280`
- 测试：`test/games/g1_screen_test.dart`

- [ ] **步骤 1：编写失败的测试**

在 `test/games/g1_screen_test.dart` 的 import 区新增：

```dart
import 'package:ai4asd/features/games/core/assets/game_asset_image.dart';
import 'package:ai4asd/features/games/core/assets/huihui_player.dart';
import 'package:ai4asd/features/games/core/widgets/game_celebration.dart';
```

在 `void main()` 之前新增辅助函数：

```dart
String _huihuiFrameRef(WidgetTester tester) {
  final image = tester.widget<GameAssetImage>(
    find.descendant(
      of: find.byType(HuihuiPlayer),
      matching: find.byType(GameAssetImage),
    ),
  );
  return image.assetRef;
}
```

在 `main()` 末尾（现有 g1 屏幕测试之后）新增：

```dart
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
```

- [ ] **步骤 2：运行测试验证失败**

运行：`flutter test test/games/g1_screen_test.dart`

预期：FAIL，`find.byType(HuihuiPlayer)` 断言失败（当前 S6 同时渲染顶部常驻灰灰与 `_rewardOverlay` 中的第二只灰灰，找到 2 个）。

- [ ] **步骤 3：修改 G1Screen**

修改 `lib/features/games/g1/g1_screen.dart` 的 `_build` 方法开头与灰灰区：

```dart
  Widget _build(BuildContext context) {
    final c = controller;
    final demo = phase == GamePhase.demo && c.demoActive;
    final inReward =
        phase == GamePhase.trial && !demo && c.state == G1State.s6;
    return Stack(
      children: [
        Positioned.fill(
          child: GameAssetImage(
            ref: c.config.bg,
            width: 1920,
            height: 1200,
            fit: BoxFit.cover,
          ),
        ),
        Positioned(
          left: 760,
          top: 10,
          width: 400,
          height: 300,
          child: GestureDetector(
            key: const ValueKey('g1-huihui'),
            onTap: c.replayPrompt,
            child: HuihuiPlayer(
              animId: c.vocal || c.state == G1State.s6 ? 'happy' : 'idle',
              afterAnimId: inReward ? 'dance' : null,
              size: 300,
            ),
          ),
        ),
        if (demo) ..._demoSlides(c) else ..._optionCards(c),
        if (!demo && c.state == G1State.s2w) _hourglass(c),
        if (!demo && c.state == G1State.s3) _wantText(c),
        if (!demo && c.state == G1State.s4 && c.config.vocalConfirmButton)
          Positioned(
            right: 80,
            bottom: 80,
            child: GamePraiseButton(
              key: const ValueKey('g1-vocal-confirm'),
              label: '听到啦',
              onTap: c.confirmVocal,
            ),
          ),
        if (!demo && c.state == G1State.s5) _giverOverlay(c),
        if (inReward) ..._rewardOverlay(),
      ],
    );
  }
```

说明：g1 的 S6 在 `GamePhase.trial` 内进行（`skipReward = true`）；进入 Bye 时 `phase` 变为 `GamePhase.bye`，`inReward` 变 false，使 `afterAnimId` 回到 `null`，同时隐藏 S6 礼花覆盖层。

将 `_rewardOverlay()` 整体替换为：

```dart
  List<Widget> _rewardOverlay() => const [
        Positioned.fill(child: GameCelebration()),
      ];
```

- [ ] **步骤 4：运行测试验证通过**

运行：`flutter test test/games/g1_screen_test.dart`

预期：PASS（该文件全部测试通过）。

- [ ] **步骤 5：全量回归**

运行：`flutter analyze`

预期：`No issues found!`

运行：`flutter test --concurrency=1`

预期：全部测试通过（原 484 个 + 本次新增 5 个，全绿）。

- [ ] **步骤 6：Commit**

```powershell
git add lib/features/games/g1/g1_screen.dart test/games/g1_screen_test.dart
git commit -m "fix(games): g1 S6 奖励只保留一只灰灰并接续 dance" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```
