import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'game_asset_image.dart';
import 'huihui_rig.dart';

/// 灰灰绑定视图：按姿态把各图层套 Transform 叠放，并叠加程序特效。
class HuihuiRigView extends StatelessWidget {
  const HuihuiRigView({
    super.key,
    required this.clip,
    required this.elapsed,
    required this.size,
    this.effectsVisible = true,
  });

  final HuihuiClip clip;
  final Duration elapsed;
  final double size;
  final bool effectsVisible;

  static const double canvasSize = 960;

  static int decodeWidth(double size) =>
      ((size * 1.5).round().clamp(256, 960)).toInt();

  @override
  Widget build(BuildContext context) {
    final pose = clip.poseAt(elapsed);
    final decodePx = decodeWidth(size);
    final root = _localMatrix(HuihuiRigPivots.root, pose.root, size);

    Matrix4 world(HuihuiPart part, HuihuiPartPose p) {
      final local = _localMatrix(HuihuiRigPivots.of(part), p, size);
      final parent = HuihuiRigPivots.parentOf(part);
      if (parent == null) return _mul(root, local);
      return _mul(world(parent, pose.part(parent)), local);
    }

    const order = [
      HuihuiPart.tail,
      HuihuiPart.body,
      HuihuiPart.footLeft,
      HuihuiPart.footRight,
      HuihuiPart.head,
      HuihuiPart.armLeft,
      HuihuiPart.armRight,
      HuihuiPart.spoon,
    ];
    final children = <Widget>[];
    for (final part in order) {
      final p = pose.part(part);
      if (p.opacity <= 0) continue;
      children.add(Transform(
        key: ValueKey('huihui-part-${part.name}'),
        transform: world(part, p),
        alignment: Alignment.topLeft,
        child: Opacity(
          opacity: p.opacity.clamp(0.0, 1.0).toDouble(),
          child: GameAssetImage(
            ref: HuihuiRigAssets.refFor(part, pose.face),
            width: size,
            height: size,
            gaplessPlayback: true,
            cacheWidth: decodePx,
          ),
        ),
      ));
    }
    if (effectsVisible && clip.effects.isNotEmpty) {
      children.add(Positioned.fill(
        child: IgnorePointer(
          child: CustomPaint(
            painter: HuihuiRigEffectPainter(
              clip: clip,
              elapsed: elapsed,
              finished: !clip.loop && elapsed >= clip.duration,
            ),
          ),
        ),
      ));
    }
    return RepaintBoundary(
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(clipBehavior: Clip.none, children: children),
      ),
    );
  }
}

Matrix4 _localMatrix(HuihuiPoint pivot, HuihuiPartPose p, double size) {
  final px = pivot.x * size;
  final py = pivot.y * size;
  return Matrix4.identity()
    ..translateByDouble(px + p.dx * size, py + p.dy * size, 0, 1)
    ..rotateZ(p.rotation)
    ..scaleByDouble(p.scaleX, p.scaleY, 1, 1)
    ..translateByDouble(-px, -py, 0, 1);
}

Matrix4 _mul(Matrix4 a, Matrix4 b) => a.clone()..multiply(b);

/// 灰灰程序特效：星星、闪光、拍手爆闪、爱心、Zzz、音符。坐标按 960 画布绘制。
class HuihuiRigEffectPainter extends CustomPainter {
  const HuihuiRigEffectPainter({
    required this.clip,
    required this.elapsed,
    required this.finished,
  });

  final HuihuiClip clip;
  final Duration elapsed;
  final bool finished;

  static const Color _yellow = Color(0xFFFFD166);
  static const Color _blue = Color(0xFF7EB2E4);
  static const Color _pink = Color(0xFFF78296);
  static const double _twoPi = math.pi * 2;

  @override
  void paint(Canvas canvas, Size size) {
    if (finished || clip.effects.isEmpty) return;
    final scale = size.width / HuihuiRigView.canvasSize;
    canvas.save();
    canvas.scale(scale);
    final t = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    for (final effect in clip.effects) {
      switch (effect) {
        case HuihuiEffectKind.stars:
          _paintStars(canvas, t);
        case HuihuiEffectKind.sparkles:
          _paintSparkles(canvas, t);
        case HuihuiEffectKind.flash:
          _paintFlash(canvas, t);
        case HuihuiEffectKind.hearts:
          _paintHearts(canvas, t);
        case HuihuiEffectKind.zzz:
          _paintZzz(canvas, t);
        case HuihuiEffectKind.notes:
          _paintNotes(canvas, t);
      }
    }
    canvas.restore();
  }

  Paint _fill(Color color, double alpha) =>
      Paint()..color = color.withValues(alpha: alpha.clamp(0.0, 1.0).toDouble());

  double _clamp01(double v) => v.clamp(0.0, 1.0).toDouble();

  void _paintStars(Canvas canvas, double t) {
    final p = _clamp01((t - 0.25) / 0.7);
    final alpha = math.sin(math.pi * p);
    if (alpha <= 0.01) return;
    final paint = _fill(_yellow, alpha * 0.95);
    final rise = 40 * p;
    _drawStar(canvas, Offset(285, 300 - rise), 34, paint);
    _drawStar(canvas, Offset(675, 250 - rise), 28, paint);
    _drawStar(canvas, Offset(705, 400 - rise), 20, paint);
  }

  void _paintSparkles(Canvas canvas, double t) {
    for (var i = 0; i < 2; i++) {
      final phase = ((t / 0.6) + i * 0.5) % 1.0;
      final alpha = math.sin(math.pi * phase);
      if (alpha <= 0.02) continue;
      final center = i == 0 ? const Offset(300, 260) : const Offset(660, 240);
      final r = 22.0 + 10 * alpha;
      final paint = Paint()
        ..color = _yellow.withValues(alpha: alpha * 0.9)
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(center - Offset(r, 0), center + Offset(r, 0), paint);
      canvas.drawLine(center - Offset(0, r), center + Offset(0, r), paint);
    }
  }

  void _paintFlash(Canvas canvas, double t) {
    for (var k = 0; k < 3; k++) {
      final peak = 1.1 * (k + 0.5) / 3;
      final dt = t - peak;
      if (dt < 0 || dt > 0.16) continue;
      final p = dt / 0.16;
      final alpha = 1 - p;
      final paint = Paint()
        ..color = _yellow.withValues(alpha: alpha * 0.95)
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round;
      const center = Offset(480, 560);
      final r = 36 + 34 * p;
      for (var i = 0; i < 6; i++) {
        final a = math.pi / 3 * i + 0.26;
        canvas.drawLine(
          center + Offset(math.cos(a) * r * 0.4, math.sin(a) * r * 0.4),
          center + Offset(math.cos(a) * r, math.sin(a) * r),
          paint,
        );
      }
    }
  }

  void _paintHearts(Canvas canvas, double t) {
    const starts = [0.8, 1.3];
    for (var i = 0; i < starts.length; i++) {
      final p = (t - starts[i]) / 0.45;
      if (p < 0 || p > 1) continue;
      final alpha = math.sin(math.pi * p);
      final paint = _fill(_pink, alpha * 0.9);
      final x = 560 + 40 * math.sin(math.pi * p) + i * 30;
      final y = 420 - 70 * p - i * 24;
      _drawHeart(canvas, Offset(x, y), 20 + 4 * math.sin(math.pi * p), paint);
    }
  }

  void _paintZzz(Canvas canvas, double t) {
    if (t < 0.5) return;
    for (var i = 0; i < 2; i++) {
      final p = ((t - 0.5) / 1.0 + i * 0.5) % 1.0;
      final alpha = math.sin(math.pi * p) * 0.85;
      if (alpha <= 0.02) continue;
      final s = 26.0 + 14 * p;
      final x = 610 + 60 * p + i * 40;
      final y = 360 - 120 * p + i * 30;
      final paint = Paint()
        ..color = _blue.withValues(alpha: alpha)
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(x - s, y - s), Offset(x + s, y - s), paint);
      canvas.drawLine(Offset(x + s, y - s), Offset(x - s, y + s), paint);
      canvas.drawLine(Offset(x - s, y + s), Offset(x + s, y + s), paint);
    }
  }

  void _paintNotes(Canvas canvas, double t) {
    final durationSeconds = clip.duration.inMicroseconds / 1e6;
    final u = durationSeconds <= 0 ? 0.0 : (t / durationSeconds) % 1.0;
    const baseX = [300.0, 480.0, 660.0];
    for (var i = 0; i < 3; i++) {
      final p = (u + i / 3) % 1.0;
      final alpha = math.sin(math.pi * p) * 0.85;
      if (alpha <= 0.02) continue;
      final paint = _fill(_blue, alpha);
      final x = baseX[i] + 30 * math.sin(_twoPi * p + i);
      final y = 420 - 170 * p - i * 20;
      _drawNote(canvas, Offset(x, y), paint);
    }
  }

  void _drawStar(Canvas canvas, Offset c, double r, Paint paint) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final radius = i.isEven ? r : r * 0.45;
      final a = -math.pi / 2 + i * math.pi / 5;
      final p =
          Offset(c.dx + radius * math.cos(a), c.dy + radius * math.sin(a));
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  void _drawHeart(Canvas canvas, Offset c, double r, Paint paint) {
    final path = Path()
      ..moveTo(c.dx, c.dy + r)
      ..cubicTo(c.dx - r * 1.6, c.dy - r * 0.2, c.dx - r * 0.9, c.dy - r * 1.1,
          c.dx, c.dy - r * 0.35)
      ..cubicTo(c.dx + r * 0.9, c.dy - r * 1.1, c.dx + r * 1.6, c.dy - r * 0.2,
          c.dx, c.dy + r)
      ..close();
    canvas.drawPath(path, paint);
  }

  void _drawNote(Canvas canvas, Offset c, Paint paint) {
    canvas.drawOval(Rect.fromCenter(center: c, width: 34, height: 24), paint);
    final stem = Paint()
      ..color = paint.color
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(c + const Offset(15, -4), c + const Offset(15, -64), stem);
    final flag = Path()
      ..moveTo(c.dx + 15, c.dy - 64)
      ..quadraticBezierTo(c.dx + 46, c.dy - 52, c.dx + 36, c.dy - 26)
      ..quadraticBezierTo(c.dx + 36, c.dy - 44, c.dx + 15, c.dy - 48)
      ..close();
    canvas.drawPath(flag, paint);
  }

  @override
  bool shouldRepaint(covariant HuihuiRigEffectPainter oldDelegate) =>
      oldDelegate.elapsed != elapsed ||
      oldDelegate.clip != clip ||
      oldDelegate.finished != finished;
}
