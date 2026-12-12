import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/app/app.dart';
import 'package:ai4asd/content/mock/mock_content_repository.dart';
import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/record/record_store.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/features/training/training_screen.dart';

import 'support/test_data.dart';

void main() {
  testWidgets('App 启动冒烟：今日计划（首次使用引导）渲染', (tester) async {
    // 没有这一行，widget 测试里 SharedPreferences.getInstance() 永远挂起。
    SharedPreferences.setMockInitialValues({});
    final prefs = PrefsService(await SharedPreferences.getInstance());
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        contentRepositoryProvider.overrideWithValue(MockContentRepository()),
        recordStoreProvider.overrideWithValue(InMemoryRecordStore()),
        wordBankRepositoryProvider
            .overrideWithValue(const FakeWordBankRepository()),
      ],
      child: const Ai4asdApp(),
    ));
    await tester.pumpAndSettle(const Duration(seconds: 2));

    expect(find.text('第一次使用'), findsOneWidget);
  });
}
