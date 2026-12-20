import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/app/router.dart';
import 'package:ai4asd/content/course_catalog_repository.dart';
import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/core/audio/silent_audio_service.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';

import 'support/test_data.dart';

/// 领域 2 逻辑会话端到端容器：直接 `go('/practice/2/<id>/session')`（不带
/// extra，覆盖深链）；仅注入词库/课程目录 fake 与静音音频。
/// **故意不注入 `recordStoreProvider`**（规格 §6.3：练习全程不写训练记录）。
Future<ProviderContainer> _pumpLogicSession(
  WidgetTester tester,
  String courseId,
) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    wordBankRepositoryProvider.overrideWithValue(
      const FakeWordBankRepository(),
    ),
    courseCatalogRepositoryProvider.overrideWithValue(
      const FakeCourseCatalogRepository(),
    ),
    audioServiceProvider.overrideWithValue(SilentAudioService()),
  ]);
  addTearDown(container.dispose);

  appRouter.go('/practice/2/$courseId/session');
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(routerConfig: appRouter),
  ));
  await tester.pumpAndSettle();
  return container;
}

Future<void> _tapOption(WidgetTester tester, String label) async {
  await tester.tap(find.byKey(ValueKey('logic-option-$label')));
  await tester.pump();
}

Future<void> _dragItemToBin(
  WidgetTester tester,
  String itemLabel,
  String binLabel,
) async {
  final gesture = await tester.startGesture(
    tester.getCenter(find.byKey(ValueKey('logic-item-$itemLabel'))),
  );
  await tester.pump(const Duration(milliseconds: 100));
  await gesture.moveTo(
    tester.getCenter(find.byKey(ValueKey('logic-bin-$binLabel'))),
  );
  await tester.pump();
  await gesture.up();
  await tester.pumpAndSettle();
}

void _expectFinished() {
  expect(find.text('练完啦！'), findsOneWidget);
  expect(find.text('本次 2 题'), findsOneWidget);
  expect(find.text('再练一次'), findsOneWidget);
  expect(find.text('返回练习'), findsOneWidget);
  expect(find.text('换内容'), findsNothing);
}

void main() {
  testWidgets('20101 配一配：顶栏/题干/进度 → 两题结算（无换内容）', (tester) async {
    await _pumpLogicSession(tester, '20101');

    expect(find.text('相同配对 · 配一配'), findsOneWidget);
    expect(find.text('哪一张和它一样？'), findsOneWidget);
    expect(find.textContaining('泛化：'), findsNothing);
    expect(find.text('第 1/2 题'), findsOneWidget);

    await _tapOption(tester, '苹果');
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('第 2/2 题'), findsOneWidget);

    await _tapOption(tester, '苹果');
    await tester.pump(const Duration(milliseconds: 900));

    _expectFinished();
  });

  testWidgets('20117 选一选：深链直达会话并完成 2 题结算', (tester) async {
    await _pumpLogicSession(tester, '20117');

    expect(find.text('找不一类 · 选一选'), findsOneWidget);
    expect(find.text('哪个不是水果？'), findsOneWidget);
    expect(find.textContaining('泛化：'), findsNothing);
    expect(find.text('第 1/2 题'), findsOneWidget);
    expect(find.byKey(const ValueKey('logic-option-苹果')), findsOneWidget);

    await _tapOption(tester, '苹果');
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('第 2/2 题'), findsOneWidget);

    await _tapOption(tester, '苹果');
    await tester.pump(const Duration(milliseconds: 900));

    _expectFinished();
  });

  testWidgets('20104 分一分：拖物品入筐完成 2 题结算', (tester) async {
    await _pumpLogicSession(tester, '20104');

    expect(find.text('分类 · 分一分'), findsOneWidget);
    expect(find.text('把卡片分一分'), findsOneWidget);
    expect(find.textContaining('泛化：'), findsNothing);
    expect(find.text('第 1/2 题'), findsOneWidget);

    for (var round = 0; round < 2; round++) {
      await _dragItemToBin(tester, '苹果', '水果');
      await _dragItemToBin(tester, '白菜', '蔬菜');
      await tester.pump(const Duration(milliseconds: 900));
      if (round == 0) {
        expect(find.text('第 2/2 题'), findsOneWidget);
      }
    }

    _expectFinished();
  });

  testWidgets('20106 排一排：点卡入槽完成 2 题结算', (tester) async {
    await _pumpLogicSession(tester, '20106');

    expect(find.text('排序 · 排一排'), findsOneWidget);
    expect(find.text('按顺序排一排'), findsOneWidget);
    expect(find.textContaining('泛化：'), findsNothing);
    expect(find.text('第 1/2 题'), findsOneWidget);

    for (var round = 0; round < 2; round++) {
      await tester.tap(find.byKey(const ValueKey('logic-item-一')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('logic-item-二')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));
      if (round == 0) {
        expect(find.text('第 2/2 题'), findsOneWidget);
      }
    }

    _expectFinished();
  });

  testWidgets('20118 记一记：记住阶段后点选项完成 2 题结算', (tester) async {
    await _pumpLogicSession(tester, '20118');

    expect(find.text('什么不见了 · 记一记'), findsOneWidget);
    expect(find.text('什么不见了？'), findsOneWidget);
    expect(find.textContaining('泛化：'), findsNothing);
    expect(find.text('第 1/2 题'), findsOneWidget);
    expect(find.text('记住它们哦'), findsOneWidget);
    expect(find.byKey(const ValueKey('logic-option-苹果')), findsNothing);

    await tester.pump(const Duration(milliseconds: 2000));
    await _tapOption(tester, '苹果');
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('第 2/2 题'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 2000));
    await _tapOption(tester, '苹果');
    await tester.pump(const Duration(milliseconds: 900));

    _expectFinished();
  });

  testWidgets('逻辑会话齿轮回练习首页领域 2', (tester) async {
    await _pumpLogicSession(tester, '20101');

    await tester.tap(find.byKey(const ValueKey('practice-reselect')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('practice-domain-tab-2')), findsOneWidget);
    expect(find.text('相同配对'), findsOneWidget);
    expect(find.text('相同配对 · 配一配'), findsNothing);
    expect(appRouter.routerDelegate.currentConfiguration.uri.path, '/practice');
    expect(
      appRouter.routerDelegate.currentConfiguration.uri.queryParameters['domain'],
      '2',
    );
  });

  testWidgets('逻辑会话左上返回回练习首页领域 2', (tester) async {
    await _pumpLogicSession(tester, '20117');

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('practice-domain-tab-2')), findsOneWidget);
    expect(find.text('找不一类'), findsOneWidget);
    expect(find.text('找不一类 · 选一选'), findsNothing);
    expect(appRouter.routerDelegate.currentConfiguration.uri.path, '/practice');
    expect(
      appRouter.routerDelegate.currentConfiguration.uri.queryParameters['domain'],
      '2',
    );
  });
}
