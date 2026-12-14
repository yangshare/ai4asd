import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/features/training/engine/judging.dart';
import 'package:ai4asd/features/training/widgets/verdict_badge.dart';

void main() {
  group('VerdictBadge', () {
    testWidgets('correct：显示绿色 ✓（size 120、IgnorePointer）', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: Center(child: VerdictBadge(kind: VerdictKind.correct)),
        ),
      ));

      final iconFinder = find.byIcon(Icons.check_circle);
      expect(iconFinder, findsOneWidget);
      final icon = tester.widget<Icon>(iconFinder);
      expect(icon.size, 120);
      expect(icon.color, const Color(0xAA4CAF50));
      expect(find.byIcon(Icons.cancel), findsNothing);
      expect(
        find.descendant(
          of: find.byType(VerdictBadge),
          matching: find.byType(IgnorePointer),
        ),
        findsOneWidget,
      );
    });

    testWidgets('incorrect：显示红色 ✗（size 120、IgnorePointer）', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: Center(child: VerdictBadge(kind: VerdictKind.incorrect)),
        ),
      ));

      final iconFinder = find.byIcon(Icons.cancel);
      expect(iconFinder, findsOneWidget);
      final icon = tester.widget<Icon>(iconFinder);
      expect(icon.size, 120);
      expect(icon.color, const Color(0x99E53935));
      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(
        find.descendant(
          of: find.byType(VerdictBadge),
          matching: find.byType(IgnorePointer),
        ),
        findsOneWidget,
      );
    });

    testWidgets('skipped：不渲染任何图标', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: Center(child: VerdictBadge(kind: VerdictKind.skipped)),
        ),
      ));

      expect(find.byType(Icon), findsNothing);
    });
  });
}
