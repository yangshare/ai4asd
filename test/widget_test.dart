import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ai4asd/app/app.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/features/training/training_screen.dart';
import 'package:ai4asd/content/mock/mock_content_repository.dart';

void main() {
  testWidgets('App 启动冒烟：主界面渲染（课程目录加载后）', (tester) async {
    // 没有这一行，widget 测试里 SharedPreferences.getInstance() 永远挂起。
    SharedPreferences.setMockInitialValues({});
    final prefs = PrefsService(await SharedPreferences.getInstance());
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        contentRepositoryProvider.overrideWithValue(MockContentRepository()),
      ],
      child: const Ai4asdApp(),
    ));
    await tester.pumpAndSettle(const Duration(seconds: 2));

    // 主界面顶栏文案。
    expect(find.text('ai4asd 自闭症训练'), findsOneWidget);
  });
}
