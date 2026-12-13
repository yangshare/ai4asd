import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/core/storage/storage_keys.dart';
import 'package:ai4asd/features/settings/word_bank_screen.dart';

import 'support/test_data.dart';

void main() {
  testWidgets('词库管理：停用与已会开关写入 prefs，且可撤销', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = PrefsService(await SharedPreferences.getInstance());
    final container = ProviderContainer(overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      wordBankRepositoryProvider
          .overrideWithValue(const FakeWordBankRepository()),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: WordBankScreen()),
    ));
    await tester.pumpAndSettle();

    expect(find.text('改动在下次生成计划时生效（明天）。今天已生成的计划不变。'),
        findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('disabled_food_0')));
    await tester.pump();
    expect(prefs.getStringList(StorageKeys.wordsDisabled), contains('food_0'));

    await tester.tap(find.byKey(const ValueKey('mastered_food_0')));
    await tester.pump();
    expect(
      prefs.getStringList(StorageKeys.seedMasteredWords),
      contains('food_0'),
    );

    await tester.tap(find.byKey(const ValueKey('disabled_food_0')));
    await tester.pump();
    expect(prefs.getStringList(StorageKeys.wordsDisabled), isEmpty);
  });
}
