import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/games_providers.dart';
import '../core/lifecycle/game_scheduler.dart';

/// 长按 3 秒热区：按下启动环形进度，松手/取消中断并归零，满时长触发一次。
class ParentGateHotspot extends ConsumerStatefulWidget {
  const ParentGateHotspot({
    super.key,
    required this.onUnlocked,
    this.rect = const Rect.fromLTWH(1680, 0, 240, 240),
    this.ringRadius = 110,
    this.holdDuration = const Duration(milliseconds: 3000),
  });

  final VoidCallback onUnlocked;
  final Rect rect;
  final double ringRadius;
  final Duration holdDuration;

  @override
  ConsumerState<ParentGateHotspot> createState() =>
      _ParentGateHotspotState();
}

class _ParentGateHotspotState extends ConsumerState<ParentGateHotspot> {
  int? _pointerId;
  DateTime? _startedAt;
  double _progress = 0;
  GameTimer? _tick;
  bool _fired = false;

  void _onDown(PointerDownEvent event) {
    if (_pointerId != null) return;
    _pointerId = event.pointer;
    _fired = false;
    _startedAt = ref.read(gameSchedulerProvider).now();
    setState(() => _progress = 0);
    _scheduleTick();
  }

  void _onUp(int pointer) {
    if (_pointerId != pointer) return;
    _cancelPress();
  }

  void _cancelPress() {
    _tick?.cancel();
    _tick = null;
    _pointerId = null;
    _startedAt = null;
    _fired = false;
    if (mounted) setState(() => _progress = 0);
  }

  void _scheduleTick() {
    _tick?.cancel();
    final scheduler = ref.read(gameSchedulerProvider);
    _tick = scheduler.schedule(const Duration(milliseconds: 50), () {
      if (!mounted || _pointerId == null || _startedAt == null) return;
      final elapsed =
          ref.read(gameSchedulerProvider).now().difference(_startedAt!);
      final totalMs = widget.holdDuration.inMilliseconds;
      final progress = totalMs <= 0
          ? 1.0
          : (elapsed.inMilliseconds / totalMs).clamp(0.0, 1.0).toDouble();
      if (progress >= 1.0) {
        final shouldFire = !_fired;
        _fired = true;
        _tick?.cancel();
        _tick = null;
        _pointerId = null;
        _startedAt = null;
        if (mounted) setState(() => _progress = 0);
        if (shouldFire) widget.onUnlocked();
        return;
      }
      setState(() => _progress = progress);
      _scheduleTick();
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fromRect(
      rect: widget.rect,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _onDown,
        onPointerUp: (e) => _onUp(e.pointer),
        onPointerCancel: (e) => _onUp(e.pointer),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_pointerId != null || _progress > 0)
              CustomPaint(
                key: const ValueKey('parent-gate-ring'),
                painter: _RingPainter(_progress, widget.ringRadius),
              ),
          ],
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.progress, this.radius);

  final double progress;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 16
      ..color = Colors.white24;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 16
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFFFC107);
    canvas.drawCircle(center, radius, track);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      arc,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.radius != radius;
}
