import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/core/ui/line_chart.dart';

void main() {
  testWidgets('多点折线正常渲染', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LineChart(
            labels: const ['12-01', '12-02', '12-03'],
            series: [
              LineSeries(
                name: '主动说出率',
                color: Colors.blue,
                values: const [0.2, null, 0.8],
              ),
            ],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(CustomPaint), findsWidgets);
  });

  testWidgets('0/1 个点显示占位文案', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LineChart(
            labels: const ['12-01'],
            series: [
              LineSeries(name: 'x', color: Colors.blue, values: const [0.5]),
            ],
          ),
        ),
      ),
    );
    expect(find.text('数据还不够'), findsOneWidget);
  });

  testWidgets('内容相同的重建不需要重绘', (tester) async {
    Widget chart(List<String> labels, List<double?> values) => MaterialApp(
      home: Scaffold(
        body: LineChart(
          labels: labels,
          series: [LineSeries(name: 's', color: Colors.blue, values: values)],
        ),
      ),
    );

    CustomPainter painter() => tester
        .widget<CustomPaint>(
          find.byWidgetPredicate((w) => w is CustomPaint && w.painter != null),
        )
        .painter!;

    await tester.pumpWidget(chart(const ['12-01', '12-02'], const [0.2, 0.8]));
    final first = painter();

    // 父级重建时列表是新实例，但内容相同。
    await tester.pumpWidget(
      chart(List.of(['12-01', '12-02']), List.of([0.2, 0.8])),
    );
    final second = painter();

    expect(second.shouldRepaint(first), isFalse);
  });

  test('lineChartYMaxLabel：百分比图与计数图的 y 轴标签', () {
    expect(lineChartYMaxLabel(1.0, percent: true), '100%');
    expect(lineChartYMaxLabel(0.8, percent: true), '80%');
    expect(lineChartYMaxLabel(1.0, percent: false), '1');
    expect(lineChartYMaxLabel(12.0, percent: false), '12');
    expect(lineChartYMaxLabel(12.5, percent: false), '12.5');
  });

  test('lineSegments 跨 null 连接相邻非 null 点', () {
    expect(lineSegments(const [0.2, null, 0.8]), [(0, 2)]);
    expect(lineSegments(const [null, 0.5, null]), isEmpty);
    expect(lineSegments(const [0.1, 0.2, null, 0.4]), [(0, 1), (1, 3)]);
    expect(lineSegments(const []), isEmpty);
    expect(lineSegments(const [null, null]), isEmpty);
  });
}
