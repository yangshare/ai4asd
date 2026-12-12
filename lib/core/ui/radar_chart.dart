import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// 六维能力雷达图（对应原版 RadarChart）。
///
/// 契约沿用原版：dimensionLabels（维度名）+ 每组数据为 0~1 值串
/// （dataValuesStrings，逗号分隔），如 '0.5,0.9,0.5,0.8,0.5,0.9'。
class RadarChart extends StatelessWidget {
  const RadarChart({
    super.key,
    required this.dimensionLabels,
    required this.series,
    this.size = 260,
    this.maxValue = 1.0,
  });

  final List<String> dimensionLabels;
  final List<RadarSeries> series;
  final double size;
  final double maxValue;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RadarPainter(
          labels: dimensionLabels,
          series: series,
          maxValue: maxValue,
        ),
      ),
    );
  }
}

class RadarSeries {
  const RadarSeries({required this.name, required this.values, this.color});

  final String name;

  /// 0~1 归一化值，长度需与 dimensionLabels 一致。
  final List<double> values;
  final Color? color;
}

class _RadarPainter extends CustomPainter {
  _RadarPainter({
    required this.labels,
    required this.series,
    required this.maxValue,
  });

  final List<String> labels;
  final List<RadarSeries> series;
  final double maxValue;

  static const Color _gridColor = Color(0x5563B8FF); // 原版默认色 63B8FF 的淡化
  static const List<Color> _palette = [
    Color(0xFF63B8FF),
    Color(0xFFFFA726),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2 + 6);
    final radius = math.min(size.width, size.height) / 2 - 34;
    final n = labels.length;
    if (n < 3 || radius <= 0) return;

    Offset point(int i, double ratio) {
      final angle = -math.pi / 2 + 2 * math.pi * i / n;
      return center + Offset(math.cos(angle), math.sin(angle)) * radius * ratio;
    }

    // 网格环（4 档）。
    final gridPaint = Paint()
      ..color = _gridColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final ring in const [0.25, 0.5, 0.75, 1.0]) {
      final path = Path()
        ..moveTo(point(0, ring).dx, point(0, ring).dy);
      for (var i = 1; i < n; i++) {
        path.lineTo(point(i, ring).dx, point(i, ring).dy);
      }
      path.close();
      canvas.drawPath(path, gridPaint);
    }

    // 轴线 + 维度标签。
    final axisPaint = Paint()
      ..color = _gridColor
      ..strokeWidth = 1;
    for (var i = 0; i < n; i++) {
      final p = point(i, 1.0);
      canvas.drawLine(center, p, axisPaint);
      final tp = TextPainter(
        text: TextSpan(
          text: labels[i],
          style: const TextStyle(fontSize: 12, color: Colors.black87),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final labelPos = point(i, 1.18);
      tp.paint(
        canvas,
        labelPos - Offset(tp.width / 2, tp.height / 2),
      );
    }

    // 数据面。
    for (var s = 0; s < series.length; s++) {
      final data = series[s];
      final color = data.color ?? _palette[s % _palette.length];
      final fill = Paint()
        ..color = color.withValues(alpha: 0.25)
        ..style = PaintingStyle.fill;
      final stroke = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      if (data.values.isEmpty) continue;
      final path = Path()
        ..moveTo(point(0, _ratio(data.values[0])).dx,
            point(0, _ratio(data.values[0])).dy);
      for (var i = 1; i < n; i++) {
        final r = _ratio(data.values[i]);
        path.lineTo(point(i, r).dx, point(i, r).dy);
      }
      path.close();
      canvas.drawPath(path, fill);
      canvas.drawPath(path, stroke);
    }
  }

  double _ratio(double v) => (v / maxValue).clamp(0.0, 1.0);

  @override
  bool shouldRepaint(covariant _RadarPainter old) =>
      old.labels != labels ||
      old.series != series ||
      old.maxValue != maxValue;
}
