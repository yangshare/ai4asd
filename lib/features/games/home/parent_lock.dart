import 'dart:async';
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

/// 最小家长面板：仅两个按钮。
class ParentPanel extends StatelessWidget {
  const ParentPanel({
    super.key,
    required this.onExitHome,
    required this.onClose,
  });

  final VoidCallback onExitHome;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xE6101418),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              '家长操作',
              style: TextStyle(
                color: Colors.white,
                fontSize: 56,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 64),
            _AdultButton(
              key: const ValueKey('parent-exit-home'),
              label: '退出回 ai4asd 训练首页',
              onTap: onExitHome,
            ),
            const SizedBox(height: 32),
            _AdultButton(
              key: const ValueKey('parent-close'),
              label: '关闭',
              onTap: onClose,
            ),
          ],
        ),
      ),
    );
  }
}

class _AdultButton extends StatelessWidget {
  const _AdultButton({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 720,
        height: 140,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFF263238),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white38, width: 4),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 48,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}

/// 宿主：包裹页面内容 + 右上角热区 + 面板；打开面板时暂停调度器/音频/动画。
class ParentLockHost extends ConsumerStatefulWidget {
  const ParentLockHost({
    super.key,
    required this.child,
    required this.onExitHome,
    this.onPanelChanged,
  });

  final Widget child;
  final VoidCallback onExitHome;
  final ValueChanged<bool>? onPanelChanged;

  @override
  ConsumerState<ParentLockHost> createState() => _ParentLockHostState();
}

class _ParentLockHostState extends ConsumerState<ParentLockHost> {
  bool _open = false;
  bool _pausedScheduler = false;

  void _openPanel() {
    if (_open || !mounted) return;
    setState(() => _open = true);
    final scheduler = ref.read(gameSchedulerProvider);
    if (!scheduler.isPaused) {
      scheduler.pause();
      _pausedScheduler = true;
      unawaited(ref.read(gameAudioProvider).pauseAll());
    } else {
      // 调度器已被 g3 内页暂停/前后台暂停持有：不抢占恢复权。
      _pausedScheduler = false;
    }
    widget.onPanelChanged?.call(true);
  }

  void _closePanel() {
    if (!_open || !mounted) return;
    setState(() => _open = false);
    if (_pausedScheduler) {
      _pausedScheduler = false;
      ref.read(gameSchedulerProvider).resume();
      unawaited(ref.read(gameAudioProvider).resumeAll());
    }
    widget.onPanelChanged?.call(false);
  }

  void _exitHome() {
    final scheduler = ref.read(gameSchedulerProvider);
    final audio = ref.read(gameAudioProvider);
    _pausedScheduler = false;
    scheduler.resume();
    audio.stopAll();
    widget.onPanelChanged?.call(false);
    widget.onExitHome();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: TickerMode(
            enabled: !_open,
            child: IgnorePointer(ignoring: _open, child: widget.child),
          ),
        ),
        if (!_open)
          ParentGateHotspot(
            key: const ValueKey('parent-gate-hotspot'),
            onUnlocked: _openPanel,
          ),
        if (_open)
          Positioned.fill(
            child: ParentPanel(
              onExitHome: _exitHome,
              onClose: _closePanel,
            ),
          ),
      ],
    );
  }
}
