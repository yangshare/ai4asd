# 游戏模块全屏自适应舞台与可见返回按钮实现计划

> **面向 AI 代理的工作者：** 必需子技能：使用 superpowers:subagent-driven-development（推荐）或 superpowers:executing-plans 逐任务实现此计划。步骤使用复选框（`- [ ]`）语法来跟踪进度。

**目标：** 游戏模块任意横屏比例铺满屏幕（背景全屏 + 1920×1200 内容安全区居中），游戏主页与五个子游戏常驻可见返回箭头，Demo 阶段右上角显示 180×120 胶囊「跳过」，并移除旧的隐形长按家长面板。

**架构：** `GameStage` 保留设计高度 1200，按可用区域宽高比动态计算舞台宽度并等比缩放到铺满；新增 `GameScene` 把背景层铺满整个舞台、内容与可选 overlay 放进居中的 1920×1200 `FittedBox(scaleDown)` 安全区，可选 `veil` 覆盖全舞台。所有页面（主页、g1–g5）改用 `GameScene`，交互子树留在安全区内，因此 `localPosition` 仍是 1920×1200 设计坐标。统一壳与主页在舞台坐标放常驻 `GameBackButton`，Demo `GameSkipButton` 移到舞台右上角并改为 180×120 胶囊。

**技术栈：** Flutter、`material_ui`、Riverpod、go_router、`flutter_test`。

**规格：** `docs/superpowers/specs/2026-12-16-game-stage-fill-and-back-design.md`

## 全局约束

- 只改 `lib/features/games/` 与 `test/games/`；不改任何游戏控制器、状态机、配置、数据记录口径。
- 舞台设计高度固定 1200；内容安全区固定 1920×1200；交互坐标保持 1920×1200 设计坐标。
- 系统返回键继续由 `PopScope(canPop: false)` 拦截；g3 左下角长按 3 秒暂停与「继续」按钮保持不变。
- 每个任务结束时 `flutter analyze` 无新增问题、相关测试全绿。
- 命令均在仓库根目录 `E:\开源项目\自闭症\ai4asd` 执行。

## 文件结构

| 文件 | 职责 |
|---|---|
| `lib/features/games/core/stage/game_stage.dart`（修改） | 动态宽度舞台：`designWidth=1920`、`designHeight=1200`，按约束比例缩放铺满 |
| `lib/features/games/core/stage/game_scene.dart`（新增） | 背景层（全舞台）+ 1920×1200 内容安全区 + 可选 `veil`（全舞台）/`overlay`（安全区坐标系） |
| `lib/features/games/core/widgets/game_celebration.dart`（修改） | 跟随常量重命名：`GameStage.designWidth` / `designHeight` |
| `lib/features/games/core/widgets/game_back_button.dart`（新增） | 120×120 白色圆底返回按钮，`Icons.reply`，`Semantics(label: '返回')`，复用 `GamePressable` |
| `lib/features/games/core/widgets/game_skip_button.dart`（修改） | 180×120 胶囊样式「跳过」 |
| `lib/features/games/home/games_home_screen.dart`（修改） | 使用 `GameScene` 全屏渐变背景 + 内容安全区；舞台左上角返回按钮；移除 `ParentLockHost` |
| `lib/features/games/core/lifecycle/game_shell_screen.dart`（修改） | 移除 `ParentLockHost` 与 `_parentOpen`；全舞台覆盖层；返回按钮最上层；跳过按钮右上角 |
| `lib/features/games/g1/g1_screen.dart`（修改） | 背景移入 `GameScene.background`；giver 遮罩改为 `veil` + `overlay` |
| `lib/features/games/g2/g2_screen.dart`（修改） | 背景移入 `GameScene.background`，`Listener` 留在内容安全区 |
| `lib/features/games/g3/g3_screen.dart`（修改） | 背景移入 `GameScene.background`，暂停遮罩改为 `veil` + `overlay` |
| `lib/features/games/g4/g4_screen.dart`（修改） | 背景移入 `GameScene.background` |
| `lib/features/games/g5/g5_screen.dart`（修改） | 背景移入 `GameScene.background` |
| `lib/features/games/home/parent_lock.dart`（修改） | 只保留 `ParentGateHotspot`（含 `_RingPainter`） |
| `test/games/game_stage_test.dart`（新增） | 16:9 / 16:10 / 4:3 舞台与安全区几何、veil/overlay 坐标测试 |
| `test/games/parent_lock_sheet_test.dart`（重写） | 游戏主页返回按钮测试（原家长面板测试替换） |
| `test/games/games_home_test.dart`（修改） | 主页显示返回按钮且无家长锁热区 |
| `test/games/game_shell_test.dart`（修改） | 返回按钮全阶段测试、跳过胶囊几何、g3 暂停返回、进度/streak 不变、移除旧面板断言 |

---

### Task 1：动态舞台、`GameScene` 分层、全部页面接入与主页返回按钮

**文件：**
- 修改：`lib/features/games/core/stage/game_stage.dart`
- 创建：`lib/features/games/core/stage/game_scene.dart`
- 修改：`lib/features/games/core/widgets/game_celebration.dart:36`
- 创建：`lib/features/games/core/widgets/game_back_button.dart`
- 修改：`lib/features/games/home/games_home_screen.dart`
- 修改：`lib/features/games/g1/g1_screen.dart`、`g2/g2_screen.dart`、`g3/g3_screen.dart`、`g4/g4_screen.dart`、`g5/g5_screen.dart`
- 测试：`test/games/game_stage_test.dart`（新增）、`test/games/parent_lock_sheet_test.dart`（重写）、`test/games/games_home_test.dart`（修改）

- [ ] **步骤 1：编写失败的舞台几何测试**

创建 `test/games/game_stage_test.dart`，写入以下完整内容：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/features/games/core/stage/game_scene.dart';
import 'package:ai4asd/features/games/core/stage/game_stage.dart';

Future<void> _pumpStage(
  WidgetTester tester,
  Size size, {
  Widget? veil,
  Widget? overlay,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: GameStage(
        child: GameScene(
          background: const ColoredBox(
            key: ValueKey('scene-bg'),
            color: Color(0xFF000000),
          ),
          veil: veil,
          overlay: overlay,
          child: const SizedBox.expand(key: ValueKey('scene-content')),
        ),
      ),
    ),
  ));
  await tester.pump();
}

void _expectRect(WidgetTester tester, String key, Rect expected) {
  final rect = tester.getRect(find.byKey(ValueKey(key)));
  expect(rect.left, moreOrLessEquals(expected.left, epsilon: 0.01));
  expect(rect.top, moreOrLessEquals(expected.top, epsilon: 0.01));
  expect(rect.width, moreOrLessEquals(expected.width, epsilon: 0.01));
  expect(rect.height, moreOrLessEquals(expected.height, epsilon: 0.01));
}

void main() {
  testWidgets('16:9：背景铺满，1920×1200 安全区按高度缩放并水平居中',
      (tester) async {
    await _pumpStage(tester, const Size(1280, 720));
    expect(tester.takeException(), isNull);
    _expectRect(tester, 'scene-bg', const Rect.fromLTWH(0, 0, 1280, 720));
    _expectRect(tester, 'scene-content', const Rect.fromLTWH(64, 0, 1152, 720));
  });

  testWidgets('16:10：背景与安全区均铺满屏幕', (tester) async {
    await _pumpStage(tester, const Size(1280, 800));
    expect(tester.takeException(), isNull);
    _expectRect(tester, 'scene-bg', const Rect.fromLTWH(0, 0, 1280, 800));
    _expectRect(tester, 'scene-content', const Rect.fromLTWH(0, 0, 1280, 800));
  });

  testWidgets('4:3：背景铺满，安全区等比缩小居中且无溢出', (tester) async {
    await _pumpStage(tester, const Size(1024, 768));
    expect(tester.takeException(), isNull);
    _expectRect(tester, 'scene-bg', const Rect.fromLTWH(0, 0, 1024, 768));
    _expectRect(tester, 'scene-content', const Rect.fromLTWH(0, 64, 1024, 640));
  });

  testWidgets('veil 铺满舞台，overlay 与安全区共用居中缩放坐标系', (tester) async {
    await _pumpStage(
      tester,
      const Size(1280, 720),
      veil: const ColoredBox(
        key: ValueKey('scene-veil'),
        color: Color(0xAA000000),
      ),
      overlay: const Center(
        child: SizedBox(
          key: ValueKey('scene-overlay'),
          width: 100,
          height: 100,
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    _expectRect(tester, 'scene-veil', const Rect.fromLTWH(0, 0, 1280, 720));
    _expectRect(tester, 'scene-overlay', const Rect.fromLTWH(610, 330, 60, 60));
  });
}
```

- [ ] **步骤 2：运行测试确认失败**

运行：`flutter test test/games/game_stage_test.dart`

预期：FAIL —— 编译错误，`game_scene.dart` 不存在 / `GameScene` 未定义，`GameStage.designWidth` 与 `designHeight` 不存在。

- [ ] **步骤 3：实现 `GameStage`、`GameScene` 与常量引用更新**

将 `lib/features/games/core/stage/game_stage.dart` 整文件替换为：

```dart
import 'package:material_ui/material_ui.dart';

/// 按矩形宽高的百分比向四周外扩（15%/20% 命中区判定共用）。
Rect inflateByPercent(Rect rect, double percent) {
  final dx = rect.width * percent;
  final dy = rect.height * percent;
  return Rect.fromLTRB(
    rect.left - dx,
    rect.top - dy,
    rect.right + dx,
    rect.bottom + dy,
  );
}

/// 动态宽度舞台：设计高度固定 1200，宽度按可用区域比例计算并等比铺满；
/// 舞台坐标空间为 `stageWidth × 1200`。
class GameStage extends StatelessWidget {
  const GameStage({super.key, required this.child});

  final Widget child;

  /// 内容安全区宽度与既有 1920 坐标基准。
  static const double designWidth = 1920;
  static const double designHeight = 1200;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final hasSize = constraints.hasBoundedWidth &&
            constraints.hasBoundedHeight &&
            constraints.maxWidth > 0 &&
            constraints.maxHeight > 0;
        final stageWidth = hasSize
            ? designHeight * constraints.maxWidth / constraints.maxHeight
            : designWidth;
        return FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: stageWidth,
            height: designHeight,
            child: child,
          ),
        );
      },
    );
  }
}
```

创建 `lib/features/games/core/stage/game_scene.dart`：

```dart
import 'package:material_ui/material_ui.dart';

import 'game_stage.dart';

/// 游戏场景分层：背景铺满整个舞台，内容位于居中的 1920×1200 安全区；
/// 可选 veil 覆盖整个舞台，overlay 与安全区共用同一缩放坐标系。
class GameScene extends StatelessWidget {
  const GameScene({
    super.key,
    required this.background,
    required this.child,
    this.veil,
    this.overlay,
  });

  final Widget background;
  final Widget child;
  final Widget? veil;
  final Widget? overlay;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(child: background),
        Positioned.fill(child: _ContentSafeArea(child: child)),
        if (veil != null) Positioned.fill(child: veil!),
        if (overlay != null)
          Positioned.fill(child: _ContentSafeArea(child: overlay!)),
      ],
    );
  }
}

class _ContentSafeArea extends StatelessWidget {
  const _ContentSafeArea({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: GameStage.designWidth,
          height: GameStage.designHeight,
          child: child,
        ),
      ),
    );
  }
}
```

修改 `lib/features/games/core/widgets/game_celebration.dart` 第 36 行：

```dart
          size: const Size(GameStage.designWidth, GameStage.designHeight),
```

- [ ] **步骤 4：运行舞台测试确认通过**

运行：`flutter test test/games/game_stage_test.dart`

预期：PASS —— 4 个用例全绿。

- [ ] **步骤 5：编写主页返回按钮的失败测试**

将 `test/games/parent_lock_sheet_test.dart` 整文件替换为：

```dart
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/features/games/core/games_providers.dart';
import 'package:ai4asd/features/games/home/games_home_screen.dart';

import '../support/fake_audio.dart';
import '../support/game_test_support.dart';

void main() {
  testWidgets('Home 顶部返回按钮：轻点回训练首页并停游戏音频；无家长锁热区',
      (tester) async {
    tester.view.physicalSize = const Size(1920, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final dir = Directory.systemTemp.createTempSync('ai4asd_home_back_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final scheduler = ManualGameScheduler();
    final gameAudio = FakeGameAudio();
    final trainingAudio = FakeAudio();
    late GoRouter router;
    router = GoRouter(
      initialLocation: '/games',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('training-home')),
        ),
        GoRoute(path: '/games', builder: (_, _) => const GamesHomeScreen()),
      ],
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        gameDocumentsDirProvider.overrideWithValue(dir),
        gameSchedulerProvider.overrideWithValue(scheduler),
        gameAudioProvider.overrideWithValue(gameAudio),
        audioServiceProvider.overrideWithValue(trainingAudio),
      ],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(trainingAudio.stopQuestionCalls, 1);

    final back = find.byKey(const ValueKey('game-back-button'));
    expect(back, findsOneWidget);
    expect(tester.getRect(back), const Rect.fromLTWH(24, 24, 120, 120));
    expect(find.byKey(const ValueKey('parent-gate-hotspot')), findsNothing);
    expect(find.text('家长操作'), findsNothing);
    expect(find.byKey(const ValueKey('parent-exit-home')), findsNothing);

    await tester.tap(back);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('training-home'), findsOneWidget);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/');
    expect(gameAudio.stopAllCalls, greaterThanOrEqualTo(1));
    await tester.pumpWidget(const SizedBox());
  });
}
```

在 `test/games/games_home_test.dart` 的第二个用例 `Home 五入口固定渲染...` 中，在 `await tester.pump(const Duration(milliseconds: 50));`（第 89 行）之后、`for (var i = 1; i <= 5; i++)` 之前插入：

```dart
    expect(find.byKey(const ValueKey('game-back-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('parent-gate-hotspot')), findsNothing);
```

- [ ] **步骤 6：运行主页测试确认失败**

运行：`flutter test test/games/parent_lock_sheet_test.dart test/games/games_home_test.dart`

预期：FAIL —— 找不到 `game-back-button`（主页尚未显示返回按钮），且主页仍存在 `parent-gate-hotspot`。

- [ ] **步骤 7：实现 `GameBackButton` 并改造游戏主页**

创建 `lib/features/games/core/widgets/game_back_button.dart`：

```dart
import 'package:material_ui/material_ui.dart';

import 'game_pressable.dart';

/// 常驻可见返回按钮：120×120 白色圆底 + 灰色 reply 图标，轻点返回。
class GameBackButton extends StatelessWidget {
  const GameBackButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '返回',
      child: GamePressable(
        onTap: onTap,
        child: Container(
          width: 120,
          height: 120,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Color(0xE0FFFFFF),
            boxShadow: [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: const Icon(Icons.reply, size: 64, color: Color(0xFF6D6D6D)),
        ),
      ),
    );
  }
}
```

将 `lib/features/games/home/games_home_screen.dart` 整文件替换为：

```dart
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/audio/audio_assets.dart';
import '../core/assets/game_asset_image.dart';
import '../core/assets/huihui_player.dart';
import '../core/games_providers.dart';
import '../core/stage/game_scene.dart';
import '../core/stage/game_stage.dart';
import '../core/widgets/game_back_button.dart';
import '../core/widgets/game_pressable.dart';

/// 游戏模块 Home：暖色背景 + 灰灰待机 + 五个固定入口 + 可见返回按钮。
class GamesHomeScreen extends ConsumerStatefulWidget {
  const GamesHomeScreen({super.key});

  @override
  ConsumerState<GamesHomeScreen> createState() => _GamesHomeScreenState();
}

class _GamesHomeScreenState extends ConsumerState<GamesHomeScreen> {
  @override
  void initState() {
    super.initState();
    final trainingAudio = ref.read(audioServiceProvider);
    unawaited(trainingAudio.stopBgm());
    unawaited(trainingAudio.stopQuestion());
  }

  void _exitToTraining() {
    ref.read(gameAudioProvider).stopAll();
    if (mounted) context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (_, _) {},
      child: Scaffold(
        backgroundColor: Colors.black,
        body: GameStage(
          child: Stack(
            children: [
              Positioned.fill(
                child: GameScene(
                  background: const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFFFFF3E0), Color(0xFFFFE0B2)],
                      ),
                    ),
                  ),
                  child: Stack(
                    children: [
                      const Positioned(
                        left: 750,
                        top: 40,
                        child: HuihuiPlayer(
                          key: ValueKey('home-huihui'),
                          animId: 'idle',
                          size: 420,
                        ),
                      ),
                      for (var i = 0; i < 5; i++)
                        Positioned(
                          left: 40 + i * 380,
                          top: 560,
                          width: 320,
                          height: 320,
                          child: _GameEntry(
                            key: ValueKey('game-entry-g${i + 1}'),
                            gameId: 'g${i + 1}',
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 24,
                top: 24,
                child: GameBackButton(
                  key: const ValueKey('game-back-button'),
                  onTap: _exitToTraining,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GameEntry extends StatelessWidget {
  const _GameEntry({super.key, required this.gameId});

  final String gameId;

  @override
  Widget build(BuildContext context) {
    return GamePressable(
      onTap: () => context.push('/games/$gameId'),
      child: GameAssetImage(
        ref: 'ui_home_icon_$gameId@2x.png',
        width: 320,
        height: 320,
      ),
    );
  }
}
```

- [ ] **步骤 8：运行主页测试确认通过**

运行：`flutter test test/games/parent_lock_sheet_test.dart test/games/games_home_test.dart`

预期：PASS —— 主页返回按钮几何、导航、停音频、无家长锁热区全部通过。

- [ ] **步骤 9：五个子游戏屏幕迁移到 `GameScene`**

**g1：`lib/features/games/g1/g1_screen.dart`**

在 import 区 `../core/lifecycle/game_scheduler.dart` 之后加入：

```dart
import '../core/stage/game_scene.dart';
import '../core/stage/game_stage.dart';
```

将 `_build` 方法整段替换为：

```dart
  Widget _build(BuildContext context) {
    final c = controller;
    final demo = phase == GamePhase.demo && c.demoActive;
    final inReward =
        phase == GamePhase.trial && !demo && c.state == G1State.s6;
    final giverOverlay =
        !demo && c.state == G1State.s5 ? _giverOverlay(c) : null;
    return GameScene(
      background: GameAssetImage(
        ref: c.config.bg,
        width: GameStage.designWidth,
        height: GameStage.designHeight,
        fit: BoxFit.cover,
      ),
      veil: giverOverlay == null
          ? null
          : const ColoredBox(color: Color(0xCCFFFFFF)),
      overlay: giverOverlay,
      child: Stack(
        children: [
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
          if (inReward) ..._rewardOverlay(),
        ],
      ),
    );
  }
```

将 `_giverOverlay` 方法整段替换为：

```dart
  Widget? _giverOverlay(G1Controller c) {
    final giver = c.giver;
    final selected = c.selectedItem;
    if (giver == null) return null;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GameAssetImage(ref: giver.photo, width: 420, height: 420),
          const SizedBox(height: 12),
          Text(
            '拿给${giver.name}吧',
            key: const ValueKey('g1-give-text'),
            style: const TextStyle(
              fontSize: 64,
              fontWeight: FontWeight.bold,
              color: Color(0xFF5D4037),
            ),
          ),
          if (selected != null)
            Text(
              '我想要${selected.label}',
              style: const TextStyle(
                fontSize: 36,
                color: Color(0xFF8D6E63),
              ),
            ),
          const SizedBox(height: 24),
          GamePraiseButton(
            key: const ValueKey('g1-continue'),
            label: '继续',
            onTap: c.continueFromS5,
          ),
        ],
      ),
    );
  }
```

**g2：`lib/features/games/g2/g2_screen.dart`**

在 import 区 `../core/stage/game_stage.dart` 之前加入：

```dart
import '../core/stage/game_scene.dart';
```

将 `build` 方法整段替换为：

```dart
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => GameScene(
        background: GameAssetImage(
          ref: _c.config.bg,
          width: GameStage.designWidth,
          height: GameStage.designHeight,
          fit: BoxFit.cover,
        ),
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _onDown,
          onPointerMove: _onMove,
          onPointerUp: _onUp,
          onPointerCancel: _onCancel,
          child: _buildScene(context),
        ),
      ),
    );
  }
```

在 `_buildScene` 的 `return Stack(children: [` 中删除开头的背景块（保留 `Positioned.fromRect(rect: G2Layout.basketRect, ...)` 起的其余子节点）：

```dart
        Positioned.fill(
          child: GameAssetImage(
            ref: c.config.bg,
            width: 1920,
            height: 1200,
            fit: BoxFit.cover,
          ),
        ),
```

**g3：`lib/features/games/g3/g3_screen.dart`**

在 import 区 `../core/lifecycle/game_scheduler.dart` 之后加入：

```dart
import '../core/stage/game_scene.dart';
import '../core/stage/game_stage.dart';
```

将 `_build` 方法整段替换为：

```dart
  Widget _build(BuildContext context) {
    final c = controller;
    final demo = phase == GamePhase.demo && c.demoActive;
    final players = c.activePlayers;
    final bubbleCenter = demo ? c.demoBubble : c.bubbleCenter;
    final showPop = demo ? c.demoPopped : c.state == G3State.popping;
    final arrow = c.level.cue.contains('arrow');
    return TickerMode(
      enabled: !c.paused,
      child: GameScene(
        background: GameAssetImage(
          ref: c.config.bg,
          width: GameStage.designWidth,
          height: GameStage.designHeight,
          fit: BoxFit.cover,
        ),
        veil: c.paused ? const ColoredBox(color: Color(0xAA000000)) : null,
        overlay: c.paused
            ? Center(
                child: GamePraiseButton(
                  key: const ValueKey('g3-continue'),
                  label: '继续',
                  onTap: c.resumeFromPause,
                ),
              )
            : null,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (event) {
            if (demo || c.paused) return;
            c.tapAt(event.localPosition);
          },
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 20,
                right: 0,
                height: 230,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < players.length; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: _Avatar(
                          key: ValueKey('g3-avatar-${players[i].name}'),
                          player: players[i],
                          frame: c.config.avatars.frame,
                          active: demo ? i == 0 : i == c.playerIndex,
                          cueArrow: arrow,
                        ),
                      ),
                  ],
                ),
              ),
              if (bubbleCenter != null &&
                  (demo ||
                      c.state == G3State.spawning ||
                      c.state == G3State.stable ||
                      c.state == G3State.popping))
                Positioned(
                  left: bubbleCenter.dx - G3Layout.bubbleSize / 2,
                  top: bubbleCenter.dy - G3Layout.bubbleSize / 2,
                  child: showPop
                      ? GameAssetImage(
                          key: const ValueKey('g3-bubble'),
                          ref: c.config.bubbles.pop,
                          width: G3Layout.bubbleSize,
                          height: G3Layout.bubbleSize,
                        )
                      : Opacity(
                          opacity: demo ? 1.0 : c.bubbleOpacity,
                          child: TweenAnimationBuilder<double>(
                            key: ValueKey('wobble-${c.wobbleToken}'),
                            tween: Tween(begin: 0.0, end: 1.0),
                            duration: const Duration(milliseconds: 250),
                            builder: (_, t, child) => Transform.translate(
                              offset: Offset(
                                  20 * sin(c.wobbleToken > 0 ? t * 2 * pi : 0), 0),
                              child: child,
                            ),
                            child: GameAssetImage(
                              key: const ValueKey('g3-bubble'),
                              ref: c.config.bubbles.full,
                              width: G3Layout.bubbleSize,
                              height: G3Layout.bubbleSize,
                            ),
                          ),
                        ),
                ),
              if (demo && c.demoGhost)
                Positioned(
                  left: G3Layout.motionCenterX + 120,
                  top: c.demoBubble.dy - 40,
                  child: const Icon(
                    Icons.touch_app,
                    key: ValueKey('g3-demo-ghost'),
                    size: 130,
                    color: Color(0xCC5D4037),
                  ),
                ),
              Positioned(
                left: 320,
                right: 320,
                bottom: 36,
                height: 72,
                child: Row(
                  key: const ValueKey('g3-count-bar'),
                  children: [
                    for (var i = 0; i < c.config.bubblesPerRound; i++)
                      Expanded(
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 6),
                          decoration: BoxDecoration(
                            color: i < c.count
                                ? const Color(0xFFFF8A65)
                                : Colors.white.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Positioned(
                left: 300,
                top: 950,
                child: GestureDetector(
                  key: const ValueKey('g3-huihui'),
                  onTap: c.replayCurrentVoice,
                  child: const HuihuiPlayer(animId: 'idle', size: 230),
                ),
              ),
              if (!demo)
                ParentGateHotspot(
                  key: const ValueKey('g3-pause-hotspot'),
                  rect: G3Layout.pauseHotspot,
                  ringRadius: 48,
                  onUnlocked: c.pause,
                ),
            ],
          ),
        ),
      ),
    );
  }
```

**g4：`lib/features/games/g4/g4_screen.dart`**

在 import 区 `../core/lifecycle/game_scheduler.dart` 之后加入：

```dart
import '../core/stage/game_scene.dart';
import '../core/stage/game_stage.dart';
```

将 `_buildScene` 方法整段替换为：

```dart
  Widget _buildScene(BuildContext context) {
    final demo = widget.phase == GamePhase.demo && c.demoActive;
    final showFlow = demo || c.showFlowChart;
    return GameScene(
      background: GameAssetImage(
        ref: c.config.bg,
        width: GameStage.designWidth,
        height: GameStage.designHeight,
        fit: BoxFit.cover,
      ),
      child: Stack(
        children: [
          Positioned.fromRect(
            rect: G4Layout.huihuiRect,
            child: GestureDetector(
              key: const ValueKey('g4-huihui'),
              onTap: c.tapHuihui,
              child: HuihuiPlayer(
                animId: c.feedCelebrating ? 'eat' : 'idle',
                size: 480,
              ),
            ),
          ),
          if (showFlow)
            Positioned(
              left: 0,
              top: 0,
              right: 0,
              height: 120,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < c.config.flowIcons.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Opacity(
                        opacity: demo
                            ? (i <= c.demoFlowIndex ? 1.0 : 0.35)
                            : (i <= c.step.index ? 1.0 : 0.35),
                        child: Transform.scale(
                          scale: demo
                              ? (i == c.demoFlowIndex ? 1.15 : 1.0)
                              : (i == c.step.index ? 1.15 : 1.0),
                          child: GameAssetImage(
                            key: ValueKey(
                                'g4-flow-${c.config.flowIcons[i].step}'),
                            ref: c.config.flowIcons[i].icon,
                            width: 96,
                            height: 96,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          if (demo) ..._demoScene() else ..._stepScene(),
        ],
      ),
    );
  }
```

**g5：`lib/features/games/g5/g5_screen.dart`**

在 import 区 `../core/lifecycle/game_scheduler.dart` 之后加入：

```dart
import '../core/stage/game_scene.dart';
import '../core/stage/game_stage.dart';
```

将 `build` 方法整段替换为：

```dart
  @override
  Widget build(BuildContext context) {
    final demo = widget.phase == GamePhase.demo && c.demoActive;
    final showPraise =
        c.praiseEnabled || (demo && c.isAMode && c.demoPraisePulse);
    return GameScene(
      background: GameAssetImage(
        ref: c.config.bg,
        width: GameStage.designWidth,
        height: GameStage.designHeight,
        fit: BoxFit.cover,
      ),
      child: Stack(
        children: [
          if (c.isAMode) ..._buildA(demo) else ..._buildB(demo),
          Positioned(
            left: 40,
            top: 860,
            child: GestureDetector(
              key: const ValueKey('g5-huihui'),
              onTap: c.tapHuihui,
              child: HuihuiPlayer(
                animId: c.state == G5State.a3Timeout ||
                        c.state == G5State.bReplay
                    ? 'encourage'
                    : (c.state == G5State.a4 ? 'happy' : 'idle'),
                size: 280,
              ),
            ),
          ),
          if (_showBurst)
            const Positioned.fill(child: GameCelebration()),
          if (showPraise)
            Positioned(
              right: 80,
              bottom: 80,
              child: GamePraiseButton(
                key: const ValueKey('g5-praise-button'),
                pulse: demo ? c.demoPraisePulse : c.showPraiseHint,
                onTap: demo ? () {} : c.confirmYes,
              ),
            ),
        ],
      ),
    );
  }
```

- [ ] **步骤 10：运行五个子游戏屏幕测试确认坐标/命中不变**

运行：`flutter test test/games/g1_screen_test.dart test/games/g2_screen_test.dart test/games/g3_screen_test.dart test/games/g4_screen_test.dart test/games/g5_screen_test.dart`

预期：PASS —— 五个屏幕测试全绿（默认 800×600 与 1920×1200 下命中/坐标不变）。

- [ ] **步骤 11：运行全部游戏测试与静态分析**

运行：`flutter test test/games`

预期：PASS —— 全部游戏测试通过（包含尚未改动的 `game_shell_test.dart` 与 `parent_lock_test.dart`）。

运行：`flutter analyze`

预期：`No issues found!`

- [ ] **步骤 12：Commit**

```bash
git add lib/features/games/core/stage/game_stage.dart lib/features/games/core/stage/game_scene.dart lib/features/games/core/widgets/game_celebration.dart lib/features/games/core/widgets/game_back_button.dart lib/features/games/home/games_home_screen.dart lib/features/games/g1/g1_screen.dart lib/features/games/g2/g2_screen.dart lib/features/games/g3/g3_screen.dart lib/features/games/g4/g4_screen.dart lib/features/games/g5/g5_screen.dart test/games/game_stage_test.dart test/games/parent_lock_sheet_test.dart test/games/games_home_test.dart
git commit -m "feat(games): 游戏舞台全屏自适应并新增主页返回按钮" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 2：统一壳返回按钮、右上角跳过胶囊与移除家长面板

**文件：**
- 修改：`lib/features/games/core/widgets/game_skip_button.dart`
- 修改：`lib/features/games/core/lifecycle/game_shell_screen.dart`
- 修改：`lib/features/games/home/parent_lock.dart`
- 测试：`test/games/game_shell_test.dart`

- [ ] **步骤 1：更新 `game_shell_test.dart` 的 import 与辅助函数**

在 `test/games/game_shell_test.dart` 顶部：

1. 将 import 块改为（删除 `parent_lock.dart`，加入 `game_progress.dart` 与 `go_router`）：

```dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/features/games/core/config/game_config_repository.dart';
import 'package:ai4asd/features/games/core/config/game_settings.dart';
import 'package:ai4asd/features/games/core/data/game_progress.dart';
import 'package:ai4asd/features/games/core/lifecycle/game_shell_screen.dart';

import '../support/game_test_support.dart';
```

2. 在 `_ThrowingConfigRepository` 类之后、`void main()` 之前加入辅助函数：

```dart
typedef _ShellHarness = ({GameTestEnv env, GoRouter router});

Future<_ShellHarness> _pumpShell(WidgetTester tester, String location) async {
  final env = GameTestEnv();
  addTearDown(env.dispose);
  env.audio.autoCompleteVoice = true;
  final router = await pumpGameShell(
    tester,
    initialLocation: location,
    gamesDir: env.gamesDir,
    scheduler: env.scheduler,
    audio: env.audio,
    assetLoader: (key) async => File(key).readAsStringSync(),
  );
  return (env: env, router: router);
}

Future<void> _advanceToDemo(WidgetTester tester, GameTestEnv env) async {
  env.scheduler.advance(const Duration(seconds: 3));
  await flush();
  await tester.pump();
  await flush();
  await tester.pump();
}
```

- [ ] **步骤 2：调整现有用例断言**

1. 在第一个用例 `GameShell g1 完整一轮...` 中：
   - 在 `await pumpGameShell(...)`（第 29–36 行整段）之后加入：

```dart
    expect(find.byKey(const ValueKey('game-welcome')), findsOneWidget);
    expect(find.byKey(const ValueKey('game-back-button')), findsOneWidget);
```

   - 在 `expect(find.byKey(const ValueKey('game-welcome')), findsNothing);` 之后加入：

```dart
    expect(find.byKey(const ValueKey('game-back-button')), findsOneWidget);
```

   - 在 `expect(find.byKey(const ValueKey('game-bye')), findsOneWidget);` 之后加入：

```dart
    expect(find.byKey(const ValueKey('game-back-button')), findsOneWidget);
```

2. 将第三个用例 `g3 内页暂停 × 家长锁 × 前后台：恢复权不被他人抢占` 整段替换为：

```dart
  testWidgets('g3 内页暂停 × 前后台：恢复权不被抢占', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    await pumpGameShell(
      tester,
      initialLocation: '/games/g3',
      gamesDir: env.gamesDir,
      scheduler: env.scheduler,
      audio: env.audio,
      assetLoader: (key) async => File(key).readAsStringSync(),
    );
    // Welcome 3 秒兜底 → Demo → 跳过 Demo → Trial
    env.scheduler.advance(const Duration(seconds: 3));
    await flush();
    await tester.pump();
    await flush();
    await tester.pump();
    expect(find.byKey(const ValueKey('game-skip-button')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('game-skip-button')));
    await tester.pump();
    await flush();
    env.scheduler.advance(const Duration(milliseconds: 700));
    await tester.pump();
    expect(env.scheduler.isPaused, isFalse);

    // g3 内页暂停：长按左下角热区 3 秒
    final pauseCenter = tester.getCenter(
      find.byKey(const ValueKey('g3-pause-hotspot')),
    );
    final pauseGesture = await tester.startGesture(pauseCenter);
    await tester.pump();
    env.scheduler.advance(const Duration(milliseconds: 2999));
    await tester.pump();
    env.scheduler.advance(const Duration(milliseconds: 1));
    await tester.pump();
    await pauseGesture.up();
    await tester.pump();
    expect(env.scheduler.isPaused, isTrue);
    expect(find.byKey(const ValueKey('g3-continue')), findsOneWidget);
    final pauseCallsAfterG3 = env.audio.pauseAllCalls;

    // g3 已暂停时切后台再回前台，不应恢复调度器或音频。
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(env.scheduler.isPaused, isTrue);
    expect(find.byKey(const ValueKey('g3-continue')), findsOneWidget);
    expect(env.audio.pauseAllCalls, pauseCallsAfterG3);
    expect(env.audio.resumeAllCalls, 0);

    // 仅 g3 自己的“继续”恢复调度器与音频。
    await tester.tap(find.byKey(const ValueKey('g3-continue')));
    await tester.pump();
    expect(env.scheduler.isPaused, isFalse);
    expect(env.audio.resumeAllCalls, 1);
    expect(find.byKey(const ValueKey('g3-continue')), findsNothing);

    // 未暂停时前后台切换仍能正常暂停/恢复。
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(env.scheduler.isPaused, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(env.scheduler.isPaused, isFalse);
    expect(env.audio.resumeAllCalls, 2);
    await tester.pumpWidget(const SizedBox());
  });
```

- [ ] **步骤 3：在 `game_shell_test.dart` 末尾新增返回按钮与跳过胶囊用例**

在 `main()` 的最后一个用例 `游戏页系统返回键被拦截` 的结束 `});` 之后、`main` 的结束 `}` 之前加入：

```dart
  testWidgets('五个游戏 id 均显示返回按钮', (tester) async {
    for (final gameId in const ['g1', 'g2', 'g3', 'g4', 'g5']) {
      await _pumpShell(tester, '/games/$gameId');
      expect(
        find.byKey(const ValueKey('game-back-button')),
        findsOneWidget,
        reason: gameId,
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('Welcome 阶段返回按钮可点：停音频并回 /games', (tester) async {
    final h = await _pumpShell(tester, '/games/g4');
    expect(find.byKey(const ValueKey('game-welcome')), findsOneWidget);
    expect(find.byKey(const ValueKey('game-back-button')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('game-back-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(h.router.routerDelegate.currentConfiguration.uri.path, '/games');
    expect(find.text('games-home-stub'), findsOneWidget);
    expect(h.env.audio.stopAllCalls, greaterThanOrEqualTo(1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Demo 阶段：跳过胶囊右上角 180×120，返回按钮左上角 120×120',
      (tester) async {
    tester.view.physicalSize = const Size(1920, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final h = await _pumpShell(tester, '/games/g4');
    await _advanceToDemo(tester, h.env);
    expect(find.byKey(const ValueKey('game-skip-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('game-back-button')), findsOneWidget);
    expect(
      tester.getRect(find.byKey(const ValueKey('game-back-button'))),
      const Rect.fromLTWH(24, 24, 120, 120),
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('game-skip-button'))),
      const Rect.fromLTWH(1716, 24, 180, 120),
    );
    await tester.tap(find.byKey(const ValueKey('game-back-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(h.router.routerDelegate.currentConfiguration.uri.path, '/games');
    expect(h.env.audio.stopAllCalls, greaterThanOrEqualTo(1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Trial 中途返回：停音频回 /games，进度与 streak 不变、事件保留',
      (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    await env.progressStore.save(
      'g1',
      const GameProgress(levelId: 'L1', streak: 1),
    );
    final router = await pumpGameShell(
      tester,
      initialLocation: '/games/g1',
      gamesDir: env.gamesDir,
      scheduler: env.scheduler,
      audio: env.audio,
      assetLoader: (key) async => File(key).readAsStringSync(),
    );
    env.scheduler.advance(const Duration(seconds: 3));
    await flush();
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
    expect(find.byKey(const ValueKey('game-back-button')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('game-back-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(router.routerDelegate.currentConfiguration.uri.path, '/games');
    expect(env.audio.stopAllCalls, greaterThanOrEqualTo(1));
    final progress = await env.progressStore.load('g1', defaultLevelId: 'L1');
    expect(progress.levelId, 'L1');
    expect(progress.streak, 1);
    expect(env.todayEvents.length, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reward 阶段返回按钮可点：停音频并回 /games', (tester) async {
    final h = await _pumpShell(tester, '/games/g4');
    await _advanceToDemo(tester, h.env);
    await tester.tap(find.byKey(const ValueKey('game-skip-button')));
    await tester.pump();
    await flush();
    await tester.pump();
    expect(find.byKey(const ValueKey('g4-food-fish')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('g4-food-fish')));
    await tester.pump();
    h.env.scheduler.advance(const Duration(milliseconds: 400));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('g4-cut-area')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('g4-cook-area')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('g4-blow-area')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('g4-feed-area')));
    await flush();
    await tester.pump();

    expect(find.byKey(const ValueKey('game-reward')), findsOneWidget);
    expect(find.byKey(const ValueKey('game-back-button')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('game-back-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(h.router.routerDelegate.currentConfiguration.uri.path, '/games');
    expect(h.env.audio.stopAllCalls, greaterThanOrEqualTo(1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('g3 暂停遮罩下返回按钮可点：恢复调度器、停音频并回 /games',
      (tester) async {
    final h = await _pumpShell(tester, '/games/g3');
    await _advanceToDemo(tester, h.env);
    expect(find.byKey(const ValueKey('game-skip-button')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('game-skip-button')));
    await tester.pump();
    await flush();
    h.env.scheduler.advance(const Duration(milliseconds: 700));
    await tester.pump();

    final pauseCenter = tester.getCenter(
      find.byKey(const ValueKey('g3-pause-hotspot')),
    );
    final pauseGesture = await tester.startGesture(pauseCenter);
    await tester.pump();
    h.env.scheduler.advance(const Duration(milliseconds: 3000));
    await tester.pump();
    await pauseGesture.up();
    await tester.pump();
    expect(h.env.scheduler.isPaused, isTrue);
    expect(find.byKey(const ValueKey('g3-continue')), findsOneWidget);
    expect(find.byKey(const ValueKey('game-back-button')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('game-back-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(h.router.routerDelegate.currentConfiguration.uri.path, '/games');
    expect(find.byKey(const ValueKey('g3-continue')), findsNothing);
    expect(h.env.scheduler.isPaused, isFalse);
    expect(h.env.audio.stopAllCalls, greaterThanOrEqualTo(1));
    await tester.pumpWidget(const SizedBox());
  });
```

- [ ] **步骤 4：运行统一壳测试确认失败**

运行：`flutter test test/games/game_shell_test.dart`

预期：FAIL —— 新增用例找不到 `game-back-button` / 跳过按钮尺寸仍是旧的 180×80 且位置在左上角；g1 完整一轮的返回按钮断言失败。旧家长面板断言已不再包含在测试中。

- [ ] **步骤 5：改造跳过按钮为 180×120 胶囊**

将 `lib/features/games/core/widgets/game_skip_button.dart` 整文件替换为：

```dart
import 'package:material_ui/material_ui.dart';

import 'game_pressable.dart';

/// Demo 右上角胶囊「跳过」按钮（180×120，与返回按钮等高）。
class GameSkipButton extends StatelessWidget {
  const GameSkipButton({super.key, required this.onTap, this.label = '跳过'});

  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    return GamePressable(
      onTap: onTap,
      child: Container(
        width: 180,
        height: 120,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xE0FFFFFF),
          borderRadius: BorderRadius.circular(60),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 40,
            fontWeight: FontWeight.bold,
            color: Color(0xFF6D6D6D),
          ),
        ),
      ),
    );
  }
}
```

- [ ] **步骤 6：改造 `GameShellScreen`**

修改 `lib/features/games/core/lifecycle/game_shell_screen.dart`：

1. import 区删除 `import '../../home/parent_lock.dart';`，并在 `../widgets/game_celebration.dart` 之前加入：

```dart
import '../widgets/game_back_button.dart';
```

2. 类注释改为：

```dart
/// 五个游戏的统一壳：加载配置/进度、装配 Runtime 与生命周期、
/// 阶段覆盖层、返回/跳过按钮、前后台暂停与系统返回拦截。
```

3. 删除字段 `bool _parentOpen = false;`。

4. 将 `didChangeAppLifecycleState` 方法整段替换为：

```dart
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_lifecycle == null) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      final scheduler = _scheduler;
      if (scheduler == null || scheduler.isPaused) return;
      _appPaused = true;
      scheduler.pause();
      final audio = _audio;
      if (audio != null) unawaited(audio.pauseAll());
    } else if (state == AppLifecycleState.resumed) {
      if (!_appPaused) return;
      _appPaused = false;
      _scheduler?.resume();
      final audio = _audio;
      if (audio != null) unawaited(audio.resumeAll());
    }
  }
```

5. 在 `dispose()` 方法之后加入：

```dart
  void _exitToGames() {
    _audio?.stopAll();
    _scheduler?.resume();
    if (mounted) context.go('/games');
  }
```

6. 将 `build` 方法整段替换为：

```dart
  @override
  Widget build(BuildContext context) {
    final lifecycle = _lifecycle;
    final runtime = _runtime;
    if (_invalid || _loading || lifecycle == null || runtime == null) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (_, _) {},
        child: const Scaffold(
          backgroundColor: Colors.black,
          body: SizedBox.expand(),
        ),
      );
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (_, _) {},
      child: Scaffold(
        backgroundColor: Colors.black,
        body: GameStage(
          child: AnimatedBuilder(
            animation: lifecycle,
            builder: (context, _) {
              final phase = lifecycle.phase;
              return Stack(
                children: [
                  Positioned.fill(
                    child: runtime.buildScene(context, phase),
                  ),
                  if (phase == GamePhase.welcome) const _WelcomeOverlay(),
                  if (phase == GamePhase.demo)
                    Positioned(
                      right: 24,
                      top: 24,
                      child: GameSkipButton(
                        key: const ValueKey('game-skip-button'),
                        onTap: lifecycle.skipDemo,
                      ),
                    ),
                  if (phase == GamePhase.reward) const _RewardOverlay(),
                  if (phase == GamePhase.bye)
                    _ByeOverlay(fading: lifecycle.byeFading),
                  Positioned(
                    left: 24,
                    top: 24,
                    child: GameBackButton(
                      key: const ValueKey('game-back-button'),
                      onTap: _exitToGames,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
```

- [ ] **步骤 7：精简 `parent_lock.dart` 为仅保留 g3 暂停热区**

修改 `lib/features/games/home/parent_lock.dart`：

1. 删除文件开头 `import 'dart:async';` 及其后的空行（保留 `import 'dart:math' as math;`）。
2. 删除 `/// 最小家长面板：仅两个按钮。`（`ParentPanel`）到文件末尾的所有内容：`ParentPanel`、`_AdultButton`、`ParentLockHost` 与 `_ParentLockHostState`。
3. 保留 `ParentGateHotspot` 与 `_RingPainter` 不变（包括默认 `rect`、长按逻辑与环形进度）。

- [ ] **步骤 8：运行统一壳与家长锁测试确认通过**

运行：`flutter test test/games/game_shell_test.dart test/games/parent_lock_test.dart test/games/games_home_test.dart test/games/parent_lock_sheet_test.dart`

预期：PASS —— 统一壳新用例全绿，`parent_lock_test.dart` 对 `ParentGateHotspot` 的测试不变且通过。

- [ ] **步骤 9：运行全部测试与静态分析**

运行：`flutter test test/games`

预期：PASS —— 全部游戏测试通过，不再有任何 `ParentLockHost` / `ParentPanel` 引用。

运行：`flutter analyze`

预期：`No issues found!`

- [ ] **步骤 10：Commit**

```bash
git add lib/features/games/core/widgets/game_skip_button.dart lib/features/games/core/lifecycle/game_shell_screen.dart lib/features/games/home/parent_lock.dart test/games/game_shell_test.dart
git commit -m "feat(games): 子游戏统一壳加入返回箭头与右上跳过胶囊并移除家长面板" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 3：全量回归与构建验证

**文件：** 无新增改动（如有测试或分析失败，在对应文件修复后重新运行）

- [ ] **步骤 1：静态分析全工程**

运行：`flutter analyze`

预期：`No issues found!`

- [ ] **步骤 2：运行全量测试**

运行：`flutter test`

预期：全部测试通过（`All tests passed!`）。

- [ ] **步骤 3：构建 debug APK**

运行：`flutter build apk --debug`

预期：成功输出 `Built build\app\outputs\flutter-apk\app-debug.apk`。若在中文路径下出现 aapt 读取 APK 清单的 `Illegal byte sequence` 警告，属于已知非致命告警，只需确认最终产物构建成功。

- [ ] **步骤 4：检查工作区状态**

运行：`git status --short`

预期：无未提交改动（任务 1、2 的提交包含全部代码与测试）。

---

### Task 4：真机/模拟器人工验收

**文件：** 无代码改动

> 本任务需在 Android 平板或模拟器安装任务 3 生成的 debug APK 后人工执行，不由自动化测试覆盖。

- [ ] **步骤 1：横屏比例铺满验收**

在 16:9 设备/模拟器进入 `/games` 与五个游戏：画面铺满、左右无黑边、元素无拉伸变形、按钮完整可点；在 16:10 设备同样铺满；在 4:3 设备无黑边且 1920×1200 内容等比缩小居中（上下由背景填充）。

- [ ] **步骤 2：返回入口验收**

游戏主页左上角返回箭头轻点回到训练首页 `/`；子游戏内任意时刻（Welcome、Demo、Trial、Reward、Bye、g3 暂停）轻点返回箭头回到游戏主页 `/games`，游戏音频立即停止；系统返回键仍无反应。

- [ ] **步骤 3：跳过胶囊验收**

Demo 阶段右上角显示 180×120 胶囊「跳过」，与左上角返回箭头等高；轻点跳过 Demo 正常进入 Trial。

- [ ] **步骤 4：g3 暂停与旧面板移除验收**

g3 左下角长按 3 秒暂停/继续仍正常；原右上角长按热区与家长面板不再出现。
