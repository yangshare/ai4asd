import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/features/games/core/games_providers.dart';
import 'package:ai4asd/features/games/home/parent_lock.dart';

import '../support/game_test_support.dart';

Future<void> _pumpHotspot(
  WidgetTester tester,
  ManualGameScheduler scheduler,
  VoidCallback onUnlocked,
) async {
  tester.view.physicalSize = const Size(1920, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  await tester.pumpWidget(ProviderScope(
    overrides: [gameSchedulerProvider.overrideWithValue(scheduler)],
    child: MaterialApp(
      home: Scaffold(
        body: Stack(
          children: [
            ParentGateHotspot(
              key: const ValueKey('hotspot'),
              onUnlocked: onUnlocked,
            ),
          ],
        ),
      ),
    ),
  ));
  await tester.pump();
}

void main() {
  testWidgets('长按不足 3000ms 不解锁，满 3000ms 触发一次', (tester) async {
    final scheduler = ManualGameScheduler();
    var unlocked = 0;
    await _pumpHotspot(tester, scheduler, () => unlocked++);

    final gesture = await tester.startGesture(const Offset(1800, 120));
    await tester.pump();
    expect(find.byKey(const ValueKey('parent-gate-ring')), findsOneWidget);
    scheduler.advance(const Duration(milliseconds: 2999));
    await tester.pump();
    expect(unlocked, 0);
    await gesture.up();
    await tester.pump();
    expect(find.byKey(const ValueKey('parent-gate-ring')), findsNothing);
    expect(unlocked, 0);

    final second = await tester.startGesture(const Offset(1800, 120));
    await tester.pump();
    scheduler.advance(const Duration(milliseconds: 3000));
    await tester.pump();
    expect(unlocked, 1);
    scheduler.advance(const Duration(seconds: 5));
    await tester.pump();
    expect(unlocked, 1);
    await second.up();
    await tester.pump();
  });

  testWidgets('松手后进度重置，重新计时满 3000ms 才解锁', (tester) async {
    final scheduler = ManualGameScheduler();
    var unlocked = 0;
    await _pumpHotspot(tester, scheduler, () => unlocked++);

    final first = await tester.startGesture(const Offset(1800, 120));
    await tester.pump();
    scheduler.advance(const Duration(milliseconds: 1500));
    await tester.pump();
    await first.up();
    await tester.pump();

    final second = await tester.startGesture(const Offset(1800, 120));
    await tester.pump();
    scheduler.advance(const Duration(milliseconds: 1500));
    await tester.pump();
    expect(unlocked, 0);
    scheduler.advance(const Duration(milliseconds: 1499));
    await tester.pump();
    expect(unlocked, 0);
    scheduler.advance(const Duration(milliseconds: 1));
    await tester.pump();
    expect(unlocked, 1);
    await second.up();
    await tester.pump();
  });
}
