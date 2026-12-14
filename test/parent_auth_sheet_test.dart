import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/app/app.dart';
import 'package:ai4asd/app/router.dart';
import 'package:ai4asd/content/mock/mock_content_repository.dart';
import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/core/audio/silent_audio_service.dart';
import 'package:ai4asd/core/clock.dart';
import 'package:ai4asd/core/record/record_store.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/features/training/training_screen.dart';

import 'support/test_data.dart';

Future<void> _pumpApp(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        contentRepositoryProvider.overrideWithValue(
          const MockContentRepository(),
        ),
        recordStoreProvider.overrideWithValue(InMemoryRecordStore()),
        wordBankRepositoryProvider.overrideWithValue(
          const FakeWordBankRepository(),
        ),
        audioServiceProvider.overrideWithValue(SilentAudioService()),
        nowProvider.overrideWithValue(() => DateTime(2026, 12, 12, 9)),
      ],
      child: const Ai4asdApp(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('矮窗口下家长验证面板不溢出', (tester) async {
    await _pumpApp(tester);

    // 窗口拉矮后再进门禁：底部面板默认高度装不下数字键盘。
    tester.view.physicalSize = const Size(640, 320);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pump();

    appRouter.go('/profile');
    await tester.pumpAndSettle();

    expect(find.text('家长验证'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 内容超长时靠滚动而不是溢出：上滑后「确认」被带入可视区。
    final confirmBefore = tester.getRect(find.text('确认'));
    await tester.drag(find.textContaining('请计算'), const Offset(0, -150));
    await tester.pumpAndSettle();
    final confirmAfter = tester.getRect(find.text('确认'));
    expect(confirmAfter.top, lessThan(confirmBefore.top));
  });
}
