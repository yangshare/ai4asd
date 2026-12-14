import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/features/today/hint_banner.dart';

void main() {
  testWidgets('点击文案区域触发跳转', (tester) async {
    var tapped = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HintBanner(
            message: '该复评了',
            onTap: () => tapped++,
            onDismiss: () {},
          ),
        ),
      ),
    );

    await tester.tap(find.text('该复评了'));
    await tester.pump();
    expect(tapped, 1);
  });

  testWidgets('关闭按钮边缘不触发跳转，关闭按钮可正常关闭', (tester) async {
    var tapped = 0;
    var dismissed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: HintBanner(
              message: '该复评了',
              onTap: () => tapped++,
              onDismiss: () => dismissed++,
            ),
          ),
        ),
      ),
    );

    final rect = tester.getRect(find.byType(HintBanner));
    await tester.tapAt(Offset(rect.right - 2, rect.center.dy));
    await tester.pump();
    expect(tapped, 0, reason: '右边缘属于关闭按钮区域，不应触发跳转');
    expect(dismissed, 0);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
    expect(dismissed, 1);
  });
}
