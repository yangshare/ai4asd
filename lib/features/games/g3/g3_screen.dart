import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/assets/game_asset_image.dart';
import '../core/assets/huihui_player.dart';
import '../core/audio/game_audio.dart';
import '../core/config/g3_config.dart';
import '../core/config/game_settings.dart';
import '../core/data/game_data_store.dart';
import '../core/data/game_progress.dart';
import '../core/data/game_progress_store.dart';
import '../core/lifecycle/game_lifecycle.dart';
import '../core/lifecycle/game_scheduler.dart';
import '../core/stage/game_scene.dart';
import '../core/stage/game_stage.dart';
import '../core/widgets/game_praise_button.dart';
import '../home/parent_lock.dart';
import 'g3_controller.dart';

class G3Runtime implements GameRuntime {
  G3Runtime({
    required G3Config config,
    required G3LevelConfig level,
    required GameProgress initialProgress,
    required GameScheduler scheduler,
    required GameAudio audio,
    required GameDataStore dataStore,
    required GameProgressStore progressStore,
    required GameSettings settings,
    required Random random,
    required VoidCallback onRoundFinished,
  }) : controller = G3Controller(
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

  final G3Controller controller;

  @override
  Widget buildScene(BuildContext context, GamePhase phase) =>
      G3Screen(controller: controller, phase: phase);

  @override
  void startDemo(VoidCallback onDone) => controller.startDemo(onDone);

  @override
  void cancelDemo() => controller.cancelDemo();

  @override
  void startTrial() => controller.startTrial();

  @override
  void dispose() => controller.dispose();
}

class G3Screen extends StatelessWidget {
  const G3Screen({
    super.key,
    required this.controller,
    required this.phase,
  });

  final G3Controller controller;
  final GamePhase phase;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => _build(context),
    );
  }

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
              // 泡泡爆裂后手指必须跟着消失：留在原地会指着空气误导孩子。
              if (demo && c.demoGhost && !showPop)
                Positioned(
                  left: bubbleCenter!.dx -
                      G3Layout.ghostSize * G3Layout.ghostFingertipRatio.dx,
                  top: bubbleCenter.dy -
                      G3Layout.ghostSize * G3Layout.ghostFingertipRatio.dy,
                  child: const Icon(
                    Icons.touch_app,
                    key: ValueKey('g3-demo-ghost'),
                    size: G3Layout.ghostSize,
                    color: Color(0xCC5D4037),
                  ),
                ),
              Positioned(
                left: G3Layout.countBarLeft,
                right: G3Layout.countBarRight,
                bottom: G3Layout.countBarBottom,
                height: G3Layout.countBarHeight,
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
              if (phase.showsSceneHuihui)
                Positioned.fromRect(
                  rect: G3Layout.huihuiRect,
                  child: GestureDetector(
                    key: const ValueKey('g3-huihui'),
                    onTap: c.replayCurrentVoice,
                    child: const HuihuiPlayer(
                      animId: 'idle',
                      size: G3Layout.huihuiSize,
                    ),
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
}

class _Avatar extends StatelessWidget {
  const _Avatar({
    super.key,
    required this.player,
    required this.frame,
    required this.active,
    required this.cueArrow,
  });

  final G3Player player;
  final String frame;
  final bool active;
  final bool cueArrow;

  @override
  Widget build(BuildContext context) {
    final size = active ? 200.0 : 160.0;
    final photo = player.photo;
    final Widget content;
    if (photo != null && photo.isNotEmpty) {
      content = ClipOval(
        child: GameAssetImage(
          ref: photo,
          width: size,
          height: size,
          fit: BoxFit.cover,
        ),
      );
    } else {
      content = Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: Color(0xFF90CAF9),
        ),
        child: Text(
          player.name,
          style: const TextStyle(
            fontSize: 34,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
      );
    }
    return AnimatedScale(
      scale: active ? 1.12 : 1.0,
      duration: const Duration(milliseconds: 200),
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          content,
          GameAssetImage(ref: frame, width: size + 16, height: size + 16),
          if (active && cueArrow)
            Positioned(
              bottom: -16,
              child: CustomPaint(
                key: const ValueKey('g3-arrow'),
                size: const Size(52, 40),
                painter: _ArrowPainter(),
              ),
            ),
        ],
      ),
    );
  }
}

class _ArrowPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFFFFA000);
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
