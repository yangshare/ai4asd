import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/features/games/core/stage/game_scene.dart';
import 'package:ai4asd/features/games/core/stage/game_stage.dart';

Future<void> _pumpStage(
  WidgetTester tester,
  Size size, {
  Widget? veil,
  Widget? overlay,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: GameStage(
        child: GameScene(
          background: const ColoredBox(
            key: ValueKey('scene-bg'),
            color: Color(0xFF000000),
          ),
          veil: veil,
          overlay: overlay,
          child: const SizedBox.expand(key: ValueKey('scene-content')),
        ),
      ),
    ),
  ));
  await tester.pump();
}

void _expectRect(WidgetTester tester, String key, Rect expected) {
  final rect = tester.getRect(find.byKey(ValueKey(key)));
  expect(rect.left, moreOrLessEquals(expected.left, epsilon: 0.01));
  expect(rect.top, moreOrLessEquals(expected.top, epsilon: 0.01));
  expect(rect.width, moreOrLessEquals(expected.width, epsilon: 0.01));
  expect(rect.height, moreOrLessEquals(expected.height, epsilon: 0.01));
}

void main() {
  testWidgets('16:9：背景铺满，1920×1200 安全区按高度缩放并水平居中',
      (tester) async {
    await _pumpStage(tester, const Size(1280, 720));
    expect(tester.takeException(), isNull);
    _expectRect(tester, 'scene-bg', const Rect.fromLTWH(0, 0, 1280, 720));
    _expectRect(tester, 'scene-content', const Rect.fromLTWH(64, 0, 1152, 720));
  });

  testWidgets('16:10：背景与安全区均铺满屏幕', (tester) async {
    await _pumpStage(tester, const Size(1280, 800));
    expect(tester.takeException(), isNull);
    _expectRect(tester, 'scene-bg', const Rect.fromLTWH(0, 0, 1280, 800));
    _expectRect(tester, 'scene-content', const Rect.fromLTWH(0, 0, 1280, 800));
  });

  testWidgets('4:3：背景铺满，安全区等比缩小居中且无溢出', (tester) async {
    await _pumpStage(tester, const Size(1024, 768));
    expect(tester.takeException(), isNull);
    _expectRect(tester, 'scene-bg', const Rect.fromLTWH(0, 0, 1024, 768));
    _expectRect(tester, 'scene-content', const Rect.fromLTWH(0, 64, 1024, 640));
  });

  testWidgets('veil 铺满舞台，overlay 与安全区共用居中缩放坐标系', (tester) async {
    await _pumpStage(
      tester,
      const Size(1280, 720),
      veil: const ColoredBox(
        key: ValueKey('scene-veil'),
        color: Color(0xAA000000),
      ),
      overlay: const Center(
        child: SizedBox(
          key: ValueKey('scene-overlay'),
          width: 100,
          height: 100,
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    _expectRect(tester, 'scene-veil', const Rect.fromLTWH(0, 0, 1280, 720));
    _expectRect(tester, 'scene-overlay', const Rect.fromLTWH(610, 330, 60, 60));
  });
}
