import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/assets/game_asset_image.dart';
import '../core/assets/huihui_player.dart';
import '../core/audio/game_audio.dart';
import '../core/config/g4_config.dart';
import '../core/config/game_settings.dart';
import '../core/data/game_data_store.dart';
import '../core/data/game_progress.dart';
import '../core/data/game_progress_store.dart';
import '../core/lifecycle/game_lifecycle.dart';
import '../core/lifecycle/game_scheduler.dart';
import '../core/stage/game_scene.dart';
import '../core/stage/game_stage.dart';
import 'g4_controller.dart';

class G4Runtime implements GameRuntime {
  G4Runtime({
    required G4Config config,
    required G4LevelConfig level,
    required GameProgress initialProgress,
    required GameScheduler scheduler,
    required GameAudio audio,
    required GameDataStore dataStore,
    required GameProgressStore progressStore,
    required GameSettings settings,
    required math.Random random,
    required VoidCallback onRoundFinished,
  }) : controller = G4Controller(
          config: config,
          level: level,
          initialProgress: initialProgress,
          scheduler: scheduler,
          audio: audio,
          dataStore: dataStore,
          progressStore: progressStore,
          settings: settings,
          random: random,
          onRoundFinished: onRoundFinished,
        );

  final G4Controller controller;

  @override
  Widget buildScene(BuildContext context, GamePhase phase) =>
      G4Screen(controller: controller, phase: phase);

  @override
  void startDemo(VoidCallback onDone) => controller.startDemo(onDone);

  @override
  void cancelDemo() => controller.cancelDemo();

  @override
  void startTrial() => controller.startTrial();

  @override
  void dispose() => controller.dispose();
}

class G4Screen extends StatefulWidget {
  const G4Screen({
    super.key,
    required this.controller,
    required this.phase,
  });

  final G4Controller controller;
  final GamePhase phase;

  @override
  State<G4Screen> createState() => _G4ScreenState();
}

class _G4ScreenState extends State<G4Screen> {
  Offset _potDragDelta = Offset.zero;
  Offset? _potReboundFrom;
  Offset _feedDragDelta = Offset.zero;
  Offset? _feedReboundFrom;

  G4Controller get c => widget.controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: c,
      builder: (context, _) => _buildScene(context),
    );
  }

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
          if (widget.phase.showsSceneHuihui)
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

  List<Widget> _demoScene() {
    return [
      ..._foodCards(
        pulseId: c.demoFoodPulse && c.config.foods.isNotEmpty
            ? c.config.foods.first.id
            : null,
        onTap: null,
      ),
    ];
  }

  List<Widget> _stepScene() {
    switch (c.step) {
      case G4Step.select:
        return _selectScene();
      case G4Step.cut:
        return _cutScene();
      case G4Step.cook:
        return _cookScene();
      case G4Step.blow:
        return _blowScene();
      case G4Step.feed:
        return _feedScene();
      case G4Step.done:
        return const [];
    }
  }

  List<Widget> _foodCards({
    required String? pulseId,
    required void Function(String foodId)? onTap,
  }) {
    final foods = c.config.foods;
    if (foods.isEmpty) return const [];
    const size = 360.0;
    const gap = 60.0;
    final total = foods.length * size + (foods.length - 1) * gap;
    final left = (1920 - total) / 2;
    final targetId = c.step1CueVisible ? c.targetFoodId : null;
    return [
      for (var i = 0; i < foods.length; i++)
        Positioned(
          left: left + i * (size + gap),
          top: 360,
          width: size,
          height: size,
          child: _Shake(
            token: targetId == foods[i].id ? c.wobbleTargetToken : 0,
            child: AnimatedScale(
              scale: pulseId == foods[i].id ||
                      (targetId == foods[i].id && c.step == G4Step.select)
                  ? 1.1
                  : 1.0,
              duration: const Duration(milliseconds: 200),
              child: GestureDetector(
                key: ValueKey('g4-food-${foods[i].id}'),
                onTap: onTap == null ? null : () => onTap(foods[i].id),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: targetId == foods[i].id
                        ? const [
                            BoxShadow(
                              color: Color(0x88FFC107),
                              blurRadius: 48,
                              spreadRadius: 12,
                            ),
                          ]
                        : const [],
                  ),
                  child: GameAssetImage(
                    ref: foods[i].photo,
                    width: size,
                    height: size,
                  ),
                ),
              ),
            ),
          ),
        ),
    ];
  }

  List<Widget> _selectScene() {
    final target = c.step1CueVisible && c.targetFoodId != null
        ? c.config.foodById(c.targetFoodId!)
        : null;
    return [
      ..._foodCards(
        pulseId: null,
        onTap: (id) => c.selectFood(id),
      ),
      if (target != null)
        Positioned(
          left: 560,
          top: 250,
          width: 800,
          height: 100,
          child: Center(
            child: Text(
              '选${target.label}',
              key: const ValueKey('g4-step1-text'),
              style: const TextStyle(
                fontSize: 64,
                fontWeight: FontWeight.bold,
                color: Color(0xFF5D4037),
              ),
            ),
          ),
        ),
    ];
  }

  List<Widget> _cutScene() {
    final food = c.selectedFood ??
        (c.config.foods.isEmpty ? null : c.config.foods.first);
    if (food == null) return const [];
    final l1 = c.level.mode == 'single_click_all';
    return [
      Positioned.fromRect(
        rect: G4Layout.foodCardRect,
        child: GameAssetImage(
          ref: food.photo,
          width: G4Layout.foodCardRect.width,
          height: G4Layout.foodCardRect.height,
        ),
      ),
      if (!l1)
        Positioned.fromRect(
          rect: G4Layout.foodCardRect.inflate(60),
          child: CustomPaint(
            key: const ValueKey('g4-cut-line'),
            painter: _DashedLinePainter(
              y: 240,
              left: 96,
              right: 384,
            ),
          ),
        ),
      Positioned.fill(
        child: GestureDetector(
          key: const ValueKey('g4-cut-area'),
          behavior: HitTestBehavior.opaque,
          onTap: l1 ? c.singleTapStep : null,
          onPanStart: l1 ? null : (d) => c.beginCutDrag(d.localPosition),
          onPanUpdate: l1 ? null : (d) => c.updateCutDrag(d.localPosition),
          onPanEnd: l1 ? null : (_) => c.endCutDrag(),
          onPanCancel: l1 ? null : c.endCutDrag,
        ),
      ),
    ];
  }

  List<Widget> _cookScene() {
    final l1 = c.level.mode == 'single_click_all';
    final snapped = c.potSnapped || c.cooking;
    final potTopLeft = snapped
        ? Offset(
            G4Layout.stoveRect.center.dx - 150,
            G4Layout.stoveRect.center.dy - 150,
          )
        : G4Layout.potStartRect.topLeft + _potDragDelta;
    Widget pot = Listener(
      onPointerCancel: l1
          ? null
          : (_) {
              setState(() {
                _potDragDelta = Offset.zero;
                _potReboundFrom = null;
              });
            },
      child: GestureDetector(
        key: const ValueKey('g4-pot'),
        onPanStart: l1
            ? null
            : (_) {
                setState(() {
                  _potReboundFrom = null;
                });
              },
        onPanUpdate: l1
            ? null
            : (d) => setState(() => _potDragDelta += d.delta),
        onPanEnd: l1
            ? null
            : (_) {
                final center = G4Layout.potStartRect.center + _potDragDelta;
                final delta = _potDragDelta;
                final before = c.reboundToken;
                setState(() {
                  _potDragDelta = Offset.zero;
                });
                c.endPotDrop(center);
                if (c.reboundToken != before) {
                  setState(() => _potReboundFrom = delta);
                }
              },
        onPanCancel: l1
            ? null
            : () {
                setState(() {
                  _potDragDelta = Offset.zero;
                  _potReboundFrom = null;
                });
              },
        child: GameAssetImage(
          ref: c.config.tools.pot,
          width: 300,
          height: 300,
        ),
      ),
    );
    if (_potReboundFrom != null) {
      pot = TweenAnimationBuilder<Offset>(
        key: ValueKey('pot-rebound-${c.reboundToken}'),
        tween: Tween(begin: _potReboundFrom, end: Offset.zero),
        duration: const Duration(milliseconds: 300),
        onEnd: () {
          if (mounted) setState(() => _potReboundFrom = null);
        },
        builder: (_, delta, child) =>
            Transform.translate(offset: delta, child: child),
        child: pot,
      );
    }
    return [
      Positioned.fromRect(
        rect: G4Layout.stoveRect,
        child: GameAssetImage(
          key: const ValueKey('g4-stove'),
          ref: c.config.tools.stove,
          width: G4Layout.stoveRect.width,
          height: G4Layout.stoveRect.height,
        ),
      ),
      if (!snapped)
        Positioned(
          left: potTopLeft.dx,
          top: potTopLeft.dy,
          child: pot,
        )
      else
        Positioned(
          left: G4Layout.stoveRect.center.dx - 150,
          top: G4Layout.stoveRect.center.dy - 150,
          child: GameAssetImage(
            key: const ValueKey('g4-pot'),
            ref: c.config.tools.pot,
            width: 300,
            height: 300,
          ),
        ),
      if (c.cooking)
        Positioned(
          left: 720,
          top: 920,
          width: 480,
          height: 64,
          child: Stack(
            key: const ValueKey('g4-boil-progress'),
            fit: StackFit.expand,
            children: [
              GameAssetImage(
                ref: c.config.progress.barTrack,
                width: 480,
                height: 64,
              ),
              ClipRect(
                child: Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: c.boilProgress,
                  child: GameAssetImage(
                    ref: c.config.progress.barFill,
                    width: 480,
                    height: 64,
                  ),
                ),
              ),
            ],
          ),
        ),
      if (l1)
        Positioned.fill(
          child: GestureDetector(
            key: const ValueKey('g4-cook-area'),
            behavior: HitTestBehavior.opaque,
            onTap: c.singleTapStep,
          ),
        ),
    ];
  }

  List<Widget> _blowScene() {
    final l1 = c.level.mode == 'single_click_all';
    return [
      if (c.selectedFood != null)
        Positioned.fromRect(
          rect: G4Layout.foodCardRect,
          child: GameAssetImage(
            ref: c.selectedFood!.cut,
            width: G4Layout.foodCardRect.width,
            height: G4Layout.foodCardRect.height,
          ),
        ),
      Positioned(
        left: 1000,
        top: 420,
        child: SizedBox(
          key: const ValueKey('g4-blow-progress'),
          width: 400,
          height: 400,
          child: Stack(
            fit: StackFit.expand,
            children: [
              GameAssetImage(
                ref: c.config.progress.ringTrack,
                width: 400,
                height: 400,
              ),
              ClipPath(
                clipper: _ArcClipper(c.blowProgress),
                child: GameAssetImage(
                  ref: c.config.progress.ringFill,
                  width: 400,
                  height: 400,
                ),
              ),
            ],
          ),
        ),
      ),
      if (l1)
        Positioned.fill(
          child: GestureDetector(
            key: const ValueKey('g4-blow-area'),
            behavior: HitTestBehavior.opaque,
            onTap: c.singleTapStep,
          ),
        )
      else
        Positioned(
          left: 1000,
          top: 420,
          width: 400,
          height: 400,
          child: Listener(
            key: const ValueKey('g4-blow-area'),
            behavior: HitTestBehavior.opaque,
            onPointerDown: (_) => c.startBlowHold(),
            onPointerUp: (_) => c.stopBlowHold(),
            onPointerCancel: (_) => c.stopBlowHold(),
            child: const SizedBox.expand(),
          ),
        ),
    ];
  }

  List<Widget> _feedScene() {
    final l1 = c.level.mode == 'single_click_all';
    final food = c.selectedFood;
    final photo = food?.photo ?? '';
    final topLeft = G4Layout.foodCardRect.topLeft + _feedDragDelta;
    Widget item = Listener(
      onPointerCancel: l1
          ? null
          : (_) {
              setState(() {
                _feedDragDelta = Offset.zero;
                _feedReboundFrom = null;
              });
            },
      child: GestureDetector(
        key: const ValueKey('g4-feed-item'),
        onPanStart: l1
            ? null
            : (_) {
                setState(() {
                  _feedReboundFrom = null;
                });
              },
        onPanUpdate: l1
            ? null
            : (d) => setState(() => _feedDragDelta += d.delta),
        onPanEnd: l1
            ? null
            : (_) {
                final center = G4Layout.foodCardRect.center + _feedDragDelta;
                final delta = _feedDragDelta;
                final before = c.reboundToken;
                setState(() {
                  _feedDragDelta = Offset.zero;
                });
                c.endFeedDrop(center);
                if (c.reboundToken != before) {
                  setState(() => _feedReboundFrom = delta);
                }
              },
        onPanCancel: l1
            ? null
            : () {
                setState(() {
                  _feedDragDelta = Offset.zero;
                  _feedReboundFrom = null;
                });
              },
        child: GameAssetImage(
          ref: photo,
          width: 360,
          height: 360,
        ),
      ),
    );
    if (_feedReboundFrom != null) {
      item = TweenAnimationBuilder<Offset>(
        key: ValueKey('feed-rebound-${c.reboundToken}'),
        tween: Tween(begin: _feedReboundFrom, end: Offset.zero),
        duration: const Duration(milliseconds: 300),
        onEnd: () {
          if (mounted) setState(() => _feedReboundFrom = null);
        },
        builder: (_, delta, child) =>
            Transform.translate(offset: delta, child: child),
        child: item,
      );
    }
    return [
      Positioned(left: topLeft.dx, top: topLeft.dy, child: item),
      if (l1)
        Positioned.fill(
          child: GestureDetector(
            key: const ValueKey('g4-feed-area'),
            behavior: HitTestBehavior.opaque,
            onTap: c.singleTapStep,
          ),
        ),
    ];
  }
}

class _Shake extends StatelessWidget {
  const _Shake({required this.token, required this.child});

  final int token;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (token <= 0) return child;
    return TweenAnimationBuilder<double>(
      key: ValueKey('g4-shake-$token'),
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 400),
      builder: (_, t, c) => Transform.translate(
        offset: Offset(16 * math.sin(t * 4 * math.pi), 0),
        child: c,
      ),
      child: child,
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  _DashedLinePainter({
    required this.y,
    required this.left,
    required this.right,
  });

  final double y;
  final double left;
  final double right;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFFF6F00)
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    const dash = 18.0;
    const gap = 12.0;
    var x = left;
    while (x < right) {
      final end = math.min(x + dash, right);
      canvas.drawLine(Offset(x, y), Offset(end, y), paint);
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedLinePainter oldDelegate) =>
      oldDelegate.y != y ||
      oldDelegate.left != left ||
      oldDelegate.right != right;
}

class _ArcClipper extends CustomClipper<Path> {
  _ArcClipper(this.progress);

  final double progress;

  @override
  Path getClip(Size size) {
    if (progress <= 0) return Path();
    if (progress >= 1) return Path()..addRect(Offset.zero & size);
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.max(size.width, size.height);
    return Path()
      ..moveTo(center.dx, center.dy)
      ..arcTo(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress,
        false,
      )
      ..close();
  }

  @override
  bool shouldReclip(covariant _ArcClipper oldClipper) =>
      oldClipper.progress != progress;
}
