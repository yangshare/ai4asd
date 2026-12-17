import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/assets/game_asset_image.dart';
import '../core/assets/huihui_player.dart';
import '../core/audio/game_audio.dart';
import '../core/config/g2_config.dart';
import '../core/config/game_settings.dart';
import '../core/data/game_data_store.dart';
import '../core/data/game_progress.dart';
import '../core/data/game_progress_store.dart';
import '../core/lifecycle/game_lifecycle.dart';
import '../core/lifecycle/game_scheduler.dart';
import '../core/stage/game_scene.dart';
import '../core/stage/game_stage.dart';
import 'g2_controller.dart';
import 'g2_prompt_builder.dart';

class G2Runtime implements GameRuntime {
  G2Runtime({
    required G2Config config,
    required G2LevelConfig level,
    required GameProgress initialProgress,
    required GameScheduler scheduler,
    required GameAudio audio,
    required GameDataStore dataStore,
    required GameProgressStore progressStore,
    required GameSettings settings,
    required Random random,
    required VoidCallback onRoundFinished,
  }) : controller = G2Controller(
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

  final G2Controller controller;

  @override
  Widget buildScene(BuildContext context, GamePhase phase) =>
      G2Screen(controller: controller, phase: phase);

  @override
  void startDemo(VoidCallback onDone) => controller.startDemo(onDone);

  @override
  void cancelDemo() => controller.cancelDemo();

  @override
  void startTrial() => controller.startTrial();

  @override
  void dispose() => controller.dispose();
}

class G2Screen extends StatefulWidget {
  const G2Screen({
    super.key,
    required this.controller,
    required this.phase,
  });

  final G2Controller controller;
  final GamePhase phase;

  @override
  State<G2Screen> createState() => _G2ScreenState();
}

class _G2ScreenState extends State<G2Screen> {
  int? _pointer;
  String? _dragItemId;
  Offset? _dragPosition;
  Offset? _dragStart;
  bool _dragMoved = false;
  String? _reboundItemId;
  Offset? _reboundStart;
  Offset? _reboundEnd;
  int _reboundSeq = 0;

  G2Controller get _c => widget.controller;

  String? _hitItem(Offset position) {
    final items = _c.displayItems;
    final rects = G2Layout.itemRects(items.length);
    String? hit;
    double bestDistance = double.infinity;
    for (var i = 0; i < items.length; i++) {
      if (inflateByPercent(rects[i], 0.15).contains(position)) {
        final distance = (position - rects[i].center).distanceSquared;
        if (distance < bestDistance) {
          bestDistance = distance;
          hit = items[i].id;
        }
      }
    }
    return hit;
  }

  Offset? _originCenter(String itemId) {
    final items = _c.displayItems;
    final rects = G2Layout.itemRects(items.length);
    for (var i = 0; i < items.length; i++) {
      if (items[i].id == itemId) return rects[i].center;
    }
    return null;
  }

  void _onDown(PointerDownEvent event) {
    if (widget.phase != GamePhase.trial || _c.state != G2State.s2) return;
    if (_pointer != null) return;
    final pos = event.localPosition;
    final id = _hitItem(pos);
    if (id == null) return;
    _pointer = event.pointer;
    _dragItemId = id;
    _dragStart = pos;
    _dragPosition = pos;
    _dragMoved = false;
  }

  void _onMove(PointerMoveEvent event) {
    if (_pointer != event.pointer || _dragItemId == null) return;
    final pos = event.localPosition;
    if ((pos - _dragStart!).distance > 12) _dragMoved = true;
    setState(() => _dragPosition = pos);
  }

  void _onUp(PointerUpEvent event) {
    if (_pointer != event.pointer) return;
    final id = _dragItemId;
    final moved = _dragMoved;
    final pos = _dragPosition ?? _dragStart!;
    final canDrag = _c.displayPrompt?.drag ?? false;
    _pointer = null;
    _dragItemId = null;
    _dragPosition = null;
    _dragStart = null;
    _dragMoved = false;
    if (id == null) {
      if (mounted) setState(() {});
      return;
    }
    if (!moved || !canDrag) {
      if (mounted) setState(() {});
      _c.tapItem(id);
      return;
    }
    final result = _c.dropItem(id, pos);
    if (mounted) {
      setState(() {
        if (result == G2DropResult.rebound ||
            result == G2DropResult.wrong) {
          _reboundItemId = id;
          _reboundStart = pos;
          _reboundEnd = _originCenter(id) ?? pos;
          _reboundSeq++;
        }
      });
    }
  }

  void _onCancel(PointerCancelEvent event) {
    if (_pointer != event.pointer) return;
    _pointer = null;
    _dragItemId = null;
    _dragPosition = null;
    _dragStart = null;
    _dragMoved = false;
    if (mounted) setState(() {});
  }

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

  Widget _buildScene(BuildContext context) {
    final c = _c;
    final demo = widget.phase == GamePhase.demo && c.demoActive;
    final prompt = c.displayPrompt;
    final items = c.displayItems;
    final rects = G2Layout.itemRects(items.length);
    final targetIds = prompt?.targetIds ?? const <String>[];
    final step = c.demoGhostStep
        .clamp(0, targetIds.isEmpty ? 0 : targetIds.length - 1)
        .toInt();
    final demoPulseId =
        demo && targetIds.isNotEmpty ? targetIds[step] : null;
    final placedIds = prompt?.action == 'seq'
        ? prompt!.targetIds.take(c.seqStep).toSet()
        : const <String>{};
    // S3 正确后物品已移到目标处展示：原槽位隐藏，避免同一物品出现两次或看起来飞回原位。
    final flyingId = c.state == G2State.s3 && prompt != null
        ? c.flyingItemId ??
            (prompt.targetIds.isEmpty ? null : prompt.targetIds.first)
        : null;
    final basketPhoto = c.config.containers.isEmpty
        ? 'g2/containers/g2_container_basket@2x.png'
        : c.config.containers.first.photo;
    return Stack(
      children: [
        Positioned.fromRect(
          rect: G2Layout.basketRect,
          child: GameAssetImage(
            key: const ValueKey('g2-basket'),
            ref: basketPhoto,
            width: G2Layout.basketRect.width,
            height: G2Layout.basketRect.height,
          ),
        ),
        if (widget.phase.showsSceneHuihui)
          Positioned.fromRect(
            rect: G2Layout.huihuiRect,
            child: GestureDetector(
              key: const ValueKey('g2-huihui'),
              onTap: c.replayPrompt,
              child: HuihuiPlayer(
                animId: c.state == G2State.s3 ? 'clap' : 'idle',
                size: 420,
              ),
            ),
          ),
        for (var i = 0; i < items.length; i++)
          if (!(_dragMoved && _dragItemId == items[i].id) &&
              items[i].id != flyingId)
            Positioned.fromRect(
              rect: rects[i],
              child: _ItemCard(
                key: ValueKey('g2-item-${items[i].id}'),
                item: items[i],
                glow: c.inGlow &&
                    c.state == G2State.s2 &&
                    c.isTargetOption(items[i].id),
                shakeToken:
                    c.state == G2State.s3b && c.isTargetOption(items[i].id)
                        ? c.shakeToken
                        : 0,
                pulse: demoPulseId == items[i].id,
                dimmed: placedIds.contains(items[i].id),
              ),
            ),
        Positioned(
          left: 1380,
          top: 1000,
          right: 40,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              for (var i = 0; i < c.config.trialsPerRound; i++)
                Container(
                  width: 36,
                  height: 36,
                  margin: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i < c.trial - 1
                        ? const Color(0xFFFF8A65)
                        : const Color(0x33FFFFFF),
                  ),
                ),
            ],
          ),
        ),
        if (demo && c.demoShowGhost)
          Positioned.fill(
            child: IgnorePointer(
              child: _demoGhostOverlay(c, prompt, items, rects),
            ),
          ),
        if (_dragItemId != null && _dragMoved && _dragPosition != null)
          _floatingCard(_dragItemId!, _dragPosition!),
        if (_reboundItemId != null &&
            _reboundStart != null &&
            _reboundEnd != null)
          TweenAnimationBuilder<Offset>(
            key: ValueKey('rebound-$_reboundSeq'),
            tween: Tween(begin: _reboundStart, end: _reboundEnd),
            duration: const Duration(milliseconds: 300),
            onEnd: () {
              if (mounted) {
                setState(() => _reboundItemId = null);
              }
            },
            builder: (_, position, _) =>
                _floatingCard(_reboundItemId!, position),
          ),
        if (!demo && c.state == G2State.s3 && prompt != null)
          _flyingItem(
            prompt,
            items,
            rects,
            flyingId,
            byDrag: c.correctByDrag,
            dropPosition: c.dropPosition,
          ),
      ],
    );
  }

  /// Demo 演示：drag 关卡幽灵手指把目标物品拖到目标区域；
  /// 点选关卡幽灵手指在目标物品上轻点两下。
  Widget _demoGhostOverlay(
    G2Controller c,
    G2Prompt? prompt,
    List<G2Item> items,
    List<Rect> rects,
  ) {
    if (prompt == null) return const SizedBox.shrink();
    if (prompt.targetIds.isEmpty) return const SizedBox.shrink();
    final targetId = prompt.targetIds[
        c.demoGhostStep.clamp(0, prompt.targetIds.length - 1).toInt()];
    final index = items.indexWhere((e) => e.id == targetId);
    if (index < 0) return const SizedBox.shrink();
    final target = items[index];
    final start = rects[index].center;
    final end = switch (prompt.zone) {
      'basket' => G2Layout.basketRect.center,
      'huihui' => G2Layout.huihuiRect.center,
      _ => start,
    };
    if (prompt.drag) {
      return TweenAnimationBuilder<double>(
        key: ValueKey('g2-demo-ghost-${c.demoGhostToken}'),
        tween: Tween(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 1800),
        curve: Curves.easeInOut,
        builder: (_, t, _) {
          final position = Offset.lerp(start, end, t)!;
          return Stack(
            children: [
              Positioned(
                left: position.dx - G2Layout.itemSize / 2,
                top: position.dy - G2Layout.itemSize / 2,
                child: Opacity(
                  opacity: 0.9,
                  child: Transform.scale(
                    scale: 1.1,
                    child: GameAssetImage(
                      ref: target.photo,
                      width: G2Layout.itemSize,
                      height: G2Layout.itemSize,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: position.dx - 70,
                top: position.dy - 70,
                child: const Icon(
                  Icons.touch_app,
                  key: ValueKey('g2-demo-ghost'),
                  size: 140,
                  color: Color(0xCC5D4037),
                ),
              ),
            ],
          );
        },
      );
    }
    return TweenAnimationBuilder<double>(
      key: ValueKey('g2-demo-ghost-${c.demoGhostToken}'),
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 1200),
      builder: (_, t, _) {
        final tap = sin(t * 2 * pi).abs();
        return Stack(
          children: [
            Positioned(
              left: start.dx - 70,
              top: start.dy - 70,
              child: Transform.scale(
                scale: 1.0 - 0.25 * tap,
                child: const Icon(
                  Icons.touch_app,
                  key: ValueKey('g2-demo-ghost'),
                  size: 140,
                  color: Color(0xCC5D4037),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _floatingCard(String itemId, Offset center) {
    final item = _c.config.itemById(itemId);
    if (item == null) return const SizedBox.shrink();
    return Positioned(
      left: center.dx - G2Layout.itemSize / 2,
      top: center.dy - G2Layout.itemSize / 2,
      child: Transform.scale(
        scale: 1.1,
        child: GameAssetImage(
          ref: item.photo,
          width: G2Layout.itemSize,
          height: G2Layout.itemSize,
        ),
      ),
    );
  }

  /// S3 正确后物品落位：点选时从原位 200ms 飞入；拖拽命中时从松手处直接
  /// 缩小落位，不再从原位重播一遍飞入。给年糕的物品缩小并停在年糕下半身，
  /// 避免挡住年糕的表情。
  Widget _flyingItem(
    G2Prompt prompt,
    List<G2Item> items,
    List<Rect> rects,
    String? targetId, {
    required bool byDrag,
    required Offset? dropPosition,
  }) {
    if (targetId == null) return const SizedBox.shrink();
    final index = items.indexWhere((e) => e.id == targetId);
    if (index < 0) return const SizedBox.shrink();
    final item = items[index];
    final origin = rects[index].center;
    final (endCenter, endSize) = switch (prompt.zone) {
      'basket' => (G2Layout.basketRect.center, G2Layout.itemSize * 1.1),
      'huihui' => (G2Layout.huihuiItemCenter, G2Layout.huihuiItemSize),
      _ => (origin, G2Layout.itemSize * 1.1),
    };
    final startCenter = byDrag ? (dropPosition ?? endCenter) : origin;
    final startSize = G2Layout.itemSize * 1.1;
    return TweenAnimationBuilder<double>(
      key: ValueKey(
        'g2-fly-${prompt.key}-$targetId-${byDrag ? 'drop' : 'tap'}',
      ),
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      builder: (_, t, _) {
        final center = Offset.lerp(startCenter, endCenter, t)!;
        final size = startSize + (endSize - startSize) * t;
        return _itemAt(item.id, center, size);
      },
    );
  }

  Widget _itemAt(String itemId, Offset center, double size) {
    final item = _c.config.itemById(itemId);
    if (item == null) return const SizedBox.shrink();
    return Positioned(
      left: center.dx - size / 2,
      top: center.dy - size / 2,
      width: size,
      height: size,
      child: GameAssetImage(ref: item.photo, width: size, height: size),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({
    super.key,
    required this.item,
    required this.glow,
    required this.shakeToken,
    this.pulse = false,
    this.dimmed = false,
  });

  final G2Item item;
  final bool glow;
  final int shakeToken;
  final bool pulse;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    Widget card = Opacity(
      opacity: dimmed ? 0.35 : 1.0,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          boxShadow: glow
              ? const [
                  BoxShadow(
                    color: Color(0x88FFC107),
                    blurRadius: 56,
                    spreadRadius: 16,
                  ),
                ]
              : const [],
        ),
        child: GameAssetImage(
          ref: item.photo,
          width: G2Layout.itemSize,
          height: G2Layout.itemSize,
        ),
      ),
    );
    if (pulse) card = _DemoPulse(child: card);
    if (shakeToken > 0) {
      card = TweenAnimationBuilder<double>(
        key: ValueKey('shake-$shakeToken-${item.id}'),
        tween: Tween(begin: 0.0, end: 1.0),
        duration: const Duration(seconds: 3),
        builder: (_, t, child) => Transform.translate(
          offset: Offset(14 * sin(t * 6 * pi), 0),
          child: child,
        ),
        child: card,
      );
    }
    return card;
  }
}

/// 演示阶段目标物品卡的呼吸脉冲。
class _DemoPulse extends StatefulWidget {
  const _DemoPulse({required this.child});

  final Widget child;

  @override
  State<_DemoPulse> createState() => _DemoPulseState();
}

class _DemoPulseState extends State<_DemoPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  )..repeat(reverse: true);
  late final Animation<double> _scale = Tween<double>(begin: 1.0, end: 1.12)
      .animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _scale,
      builder: (_, child) => Transform.scale(
        scale: _scale.value,
        child: child,
      ),
      child: widget.child,
    );
  }
}
