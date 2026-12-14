import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

/// 需要连线的下标对：相邻两个非 null 点相连，null 只表示该日无点、不打断
/// 时间轴（规格 §3.3「折线连接相邻有效点」）。
///
/// 例：`[0.2, null, 0.8]` → `[(0, 2)]`；`[null, 0.5, null]` → `[]`；
/// `[0.1, 0.2, null, 0.4]` → `[(0, 1), (1, 3)]`。
List<(int, int)> lineSegments(List<double?> values) {
  final segments = <(int, int)>[];
  int? previous;
  for (var i = 0; i < values.length; i++) {
    if (values[i] == null) continue;
    final prev = previous;
    if (prev != null) segments.add((prev, i));
    previous = i;
  }
  return segments;
}

/// y 轴最大值标签：百分比图输出 `NN%`，计数图为整数（必要时保留一位小数）。
String lineChartYMaxLabel(double value, {required bool percent}) {
  if (percent) return '${(value * 100).round()}%';
  return value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toStringAsFixed(1);
}

/// 折线图数据系列。[values] 与 [LineChart.labels] 按下标对齐，null 表示该日无点。
class LineSeries {
  const LineSeries({
    required this.name,
    required this.color,
    required this.values,
  });

  final String name;
  final Color color;
  final List<double?> values;
}

/// 轻量折线图（自绘，无第三方图表依赖）。
///
/// 所有系列的可见点（非 null）总数不足 2 时只显示占位文案「数据还不够」。
class LineChart extends StatelessWidget {
  const LineChart({
    super.key,
    required this.labels,
    required this.series,
    this.maxY,
    this.percent = false,
    this.height = 160,
  });

  /// x 轴标签（如 `MM-DD`），长度与各 series 的 values 一致。
  final List<String> labels;
  final List<LineSeries> series;

  /// y 轴最大值；默认取 1.0 与所有非 null 值的较大者。比率图调用方传 1.0。
  final double? maxY;

  /// y 轴标签是否按百分比展示。只影响标签，不影响坐标换算——
  /// 计数图的最大值恰好为 1 时也不会被标成 100%。
  final bool percent;

  final double height;

  @override
  Widget build(BuildContext context) {
    var pointCount = 0;
    var valueMax = 1.0;
    for (final s in series) {
      for (final v in s.values) {
        if (v != null) {
          pointCount++;
          if (v > valueMax) valueMax = v;
        }
      }
    }
    if (pointCount < 2) {
      return const Center(child: Text('数据还不够'));
    }

    // 显式传入的 maxY 也至少覆盖实际最大值，避免曲线被裁到画布外。
    final effectiveMax = math.max(maxY ?? 1.0, valueMax);
    return SizedBox(
      width: double.infinity,
      height: height,
      child: CustomPaint(
        painter: _LineChartPainter(
          labels: labels,
          series: series,
          maxY: effectiveMax,
          percent: percent,
        ),
      ),
    );
  }
}

class _LineChartPainter extends CustomPainter {
  _LineChartPainter({
    required this.labels,
    required this.series,
    required this.maxY,
    required this.percent,
  });

  final List<String> labels;
  final List<LineSeries> series;
  final double maxY;
  final bool percent;

  static const Color _gridColor = Color(0x5563B8FF); // 与雷达图网格一致
  static const double _leftPad = 38;
  static const double _rightPad = 14;
  static const double _topPad = 18;
  static const double _bottomPad = 24;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= _leftPad + _rightPad ||
        size.height <= _topPad + _bottomPad) {
      return;
    }
    final chart = Rect.fromLTRB(
      _leftPad,
      _topPad,
      size.width - _rightPad,
      size.height - _bottomPad,
    );

    _paintGrid(canvas, chart);
    _paintYMaxLabel(canvas, chart);
    _paintSeries(canvas, chart);
    _paintXLabels(canvas, chart);
  }

  /// 3 条水平网格线：0 / 50% / 100%。
  void _paintGrid(Canvas canvas, Rect chart) {
    final gridPaint = Paint()
      ..color = _gridColor
      ..strokeWidth = 1;
    for (final fraction in const [0.0, 0.5, 1.0]) {
      final y = chart.bottom - chart.height * fraction;
      canvas.drawLine(Offset(chart.left, y), Offset(chart.right, y), gridPaint);
    }
  }

  /// y 轴最大值标签：由 [LineChart.percent] 决定百分比还是计数口径。
  void _paintYMaxLabel(Canvas canvas, Rect chart) {
    final text = lineChartYMaxLabel(maxY, percent: percent);
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(fontSize: 11, color: Colors.black54),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset(chart.left - tp.width - 4, chart.top - tp.height / 2),
    );
  }

  void _paintSeries(Canvas canvas, Rect chart) {
    for (final s in series) {
      final linePaint = Paint()
        ..color = s.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      final pointPaint = Paint()
        ..color = s.color
        ..style = PaintingStyle.fill;

      // 跨过 null 连接相邻非 null 点：无数据的日子只是没有点，不断线。
      for (final (from, to) in lineSegments(s.values)) {
        canvas.drawLine(
          _pointFor(from, s.values[from]!, chart),
          _pointFor(to, s.values[to]!, chart),
          linePaint,
        );
      }

      for (var i = 0; i < s.values.length; i++) {
        final v = s.values[i];
        if (v == null) continue;
        canvas.drawCircle(_pointFor(i, v, chart), 3, pointPaint);
      }
    }
  }

  Offset _pointFor(int i, double value, Rect chart) {
    final ratio = (value / maxY).clamp(0.0, 1.0);
    return Offset(_xFor(i, chart), chart.bottom - chart.height * ratio);
  }

  double _xFor(int i, Rect chart) {
    final n = labels.length;
    if (n <= 1) return chart.center.dx;
    final index = i.clamp(0, n - 1);
    return chart.left + chart.width * index / (n - 1);
  }

  /// x 轴只标第一、中间、最后一个标签（下标去重，避免 2 个标签时重复）。
  void _paintXLabels(Canvas canvas, Rect chart) {
    final n = labels.length;
    if (n == 0) return;
    for (final i in <int>{0, n ~/ 2, n - 1}) {
      final tp = TextPainter(
        text: TextSpan(
          text: labels[i],
          style: const TextStyle(fontSize: 11, color: Colors.black54),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = _xFor(i, chart);
      final dx = i == 0 ? x : (i == n - 1 ? x - tp.width : x - tp.width / 2);
      tp.paint(canvas, Offset(dx, chart.bottom + 6));
    }
  }

  @override
  bool shouldRepaint(covariant _LineChartPainter old) =>
      !listEquals(old.labels, labels) ||
      !_seriesEquals(old.series, series) ||
      old.maxY != maxY ||
      old.percent != percent;
}

/// 系列按内容比较：父级重建会新建列表与 LineSeries，引用比较恒为不同。
bool _seriesEquals(List<LineSeries> a, List<LineSeries> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].name != b[i].name ||
        a[i].color != b[i].color ||
        !listEquals(a[i].values, b[i].values)) {
      return false;
    }
  }
  return true;
}
