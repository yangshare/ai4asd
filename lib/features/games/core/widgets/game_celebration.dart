import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../stage/game_stage.dart';

/// 程序粒子（泡泡雨/礼花）：24 个彩色圆点循环上升飘落。
class GameCelebration extends StatefulWidget {
  const GameCelebration({super.key, this.particleCount = 24});

  final int particleCount;

  @override
  State<GameCelebration> createState() => _GameCelebrationState();
}

class _GameCelebrationState extends State<GameCelebration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (_, _) => CustomPaint(
          size: const Size(GameStage.designWidth, GameStage.designHeight),
          painter: _CelebrationPainter(
            _controller.value,
            widget.particleCount,
          ),
        ),
      ),
    );
  }
}

class _CelebrationPainter extends CustomPainter {
  _CelebrationPainter(this.t, this.count);

  final double t;
  final int count;

  static const List<Color> _colors = [
    Color(0xFFFFD54F),
    Color(0xFFFF8A65),
    Color(0xFF4FC3F7),
    Color(0xFF81C784),
    Color(0xFFBA68C8),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (var i = 0; i < count; i++) {
      final phase = (t + i / count) % 1.0;
      final seed = (i * 37 % 100) / 100.0;
      final x = size.width * (0.05 + 0.9 * seed) +
          40 * math.sin(phase * 6.28 + i);
      final y = size.height * (1.05 - 1.1 * phase);
      final radius = 14.0 + (i % 5) * 6.0;
      paint.color = _colors[i % _colors.length]
          .withValues(alpha: (1.0 - phase).clamp(0.0, 1.0).toDouble() * 0.9);
      canvas.drawCircle(Offset(x, y), radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CelebrationPainter oldDelegate) =>
      oldDelegate.t != t || oldDelegate.count != count;
}
