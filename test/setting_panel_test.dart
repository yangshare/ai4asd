import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/content/content_repository.dart';
import 'package:ai4asd/content/models/course_models.dart';
import 'package:ai4asd/content/models/course_round_set.dart';
import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/features/training/setting_panel.dart';
import 'package:ai4asd/features/training/training_screen.dart';

/// 固定回合池的假仓库：只需要 contentKey 供设置面板列出内容 chips。
class _FakeContentRepository implements ContentRepository {
  const _FakeContentRepository();

  @override
  Future<CatalogBundle> loadCatalog() async => throw UnimplementedError();

  @override
  Future<CourseRoundSet> loadCourse(String courseId) async => CourseRoundSet(
    courseId: courseId,
    categoryId: 'vegetable',
    roundPool: const [
      TrainingRound(contentKey: '土豆'),
      TrainingRound(contentKey: '白菜'),
      TrainingRound(contentKey: '胡萝卜'),
    ],
  );

  @override
  Future<SceneResource?> loadScene(String categoryId, String courseId) async =>
      null;
}

Future<void> _pumpSetting(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(
    overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      contentRepositoryProvider.overrideWithValue(
        const _FakeContentRepository(),
      ),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Scaffold(
          appBar: AppBar(title: const Text('蔬菜')),
          body: const SettingPanel(courseId: 'veg', courseName: '蔬菜'),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('矮窗口下训练设置页可滚动，不溢出', (tester) async {
    // 与截图同场景：窗口高度不足，固定项把「开始」挤出屏幕。
    tester.view.physicalSize = const Size(640, 300);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _pumpSetting(tester);

    expect(find.text('开始'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('常规窗口下设置页保持原布局，开始按钮仍撑到底部', (tester) async {
    await _pumpSetting(tester);

    expect(tester.takeException(), isNull);
    final startButton = tester.getRect(find.text('开始'));
    expect(startButton.bottom, lessThanOrEqualTo(600));
    // 内容区（chips）吸收富余高度，「开始」贴近底部而非紧跟 chips。
    expect(startButton.top, greaterThan(500));
  });
}
