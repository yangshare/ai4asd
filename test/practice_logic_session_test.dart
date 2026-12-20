import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/app/router.dart';
import 'package:ai4asd/content/course_catalog_repository.dart';
import 'package:ai4asd/content/models/practice_course.dart';
import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/core/audio/silent_audio_service.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/features/training/engine/round_engine.dart';

import 'support/test_data.dart';

/// 领域 2 逻辑会话端到端容器：直接 `go('/practice/2/<id>/session')`（不带
/// extra，覆盖深链）；仅注入词库/课程目录 fake 与静音音频。
/// **故意不注入 `recordStoreProvider`**（规格 §6.3：练习全程不写训练记录）。
Future<ProviderContainer> _pumpLogicSession(
  WidgetTester tester,
  String courseId, {
  CourseCatalogRepository catalogRepository =
      const FakeCourseCatalogRepository(),
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    wordBankRepositoryProvider.overrideWithValue(
      const FakeWordBankRepository(),
    ),
    courseCatalogRepositoryProvider.overrideWithValue(catalogRepository),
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

  testWidgets('20101 配一配：会话内点 card-count-2 后当前题不变、下一题变为 2 张',
      (tester) async {
    final catalog = (await tester.runAsync(
      () => const AssetCourseCatalogRepository().load(),
    ))!;
    final container = await _pumpLogicSession(
      tester,
      '20101',
      catalogRepository: FixedCourseCatalogRepository(catalog),
    );
    expect(find.text('相同配对 · 配一配'), findsOneWidget);
    expect(find.byKey(const ValueKey('card-count-2')), findsOneWidget);

    final state0 = container.read(roundEngineProvider);
    expect(state0.currentRound!.questionCards.length, 3);
    final correctLabel = state0.currentRound!.questionCards
        .firstWhere((c) => c.isCorrect)
        .label;

    await tester.tap(find.byKey(const ValueKey('card-count-2')));
    await tester.pump();

    final state1 = container.read(roundEngineProvider);
    expect(state1.cardCount, 2);
    expect(identical(state1.currentRound, state0.currentRound), isTrue,
        reason: '当前题不动');
    expect(state1.session!.rounds[1].questionCards.length, 2,
        reason: '下一题起按 2 张重采样');

    await tester.tap(find.byKey(ValueKey('logic-option-$correctLabel')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));

    expect(find.text('第 2/10 题'), findsOneWidget);
    final next = container.read(roundEngineProvider).currentRound!;
    expect(next.questionCards.length, 2);
    expect(next.questionCards.where((c) => c.isCorrect).length, 1);
    final optionFinder = find.byWidgetPredicate((w) {
      final key = w.key;
      if (key is! ValueKey<String>) return false;
      final value = key.value;
      return value.startsWith('logic-option-') &&
          !value.startsWith('logic-option-hint-');
    });
    expect(optionFinder, findsNWidgets(2));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('长题干（真实 20130-06 共 35 字）在 845×480 顶栏完整显示且不溢出',
      (tester) async {
    tester.view.physicalSize = const Size(845, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final catalog = (await tester.runAsync(
      () => const AssetCourseCatalogRepository().load(),
    ))!;
    final longRound = catalog
        .logicRoundsOf('20130')
        .firstWhere((r) => r.contentKey == '20130-06');
    const expectedQuestion = '用2个三角形可以拼成1个正方形，用4个这样的三角形可以拼成几个正方形？';
    expect(longRound.questionString, expectedQuestion);
    expect(expectedQuestion.length, 35);

    TrainingRound longRoundWithKey(String key) => TrainingRound.fromJson({
          'templateKey': 'logicChoice',
          'contentKey': key,
          'questionString': longRound.questionString,
          'questionCards': [
            {
              'label': '苹果',
              'url': 'assets/content/cards/fruit_pingguo.png',
              'isCorrect': true,
            },
            {
              'label': '香蕉',
              'url': 'assets/content/cards/fruit_xiangjiao.png',
            },
          ],
        });
    final sourceCourse = catalog.findCourse(2, '20130')!;
    final fixed = CourseCatalog(
      coursesByDomain: {
        2: [
          PracticeCourse(
            courseId: '20130',
            domainId: 2,
            name: sourceCourse.name,
            icon: sourceCourse.icon,
            wordIds: const [],
            template: 'logicChoice',
          ),
        ],
      },
      words: const {},
      logicRounds: {
        '20130': [
          longRoundWithKey('20130-06'),
          longRoundWithKey('20130-07'),
        ],
      },
    );

    await _pumpLogicSession(
      tester,
      '20130',
      catalogRepository: FixedCourseCatalogRepository(fixed),
    );
    expect(tester.takeException(), isNull, reason: '长题干不溢出');

    final questionFinder = find.byKey(const ValueKey('practice-question'));
    expect(questionFinder, findsOneWidget);
    final paragraph = tester.renderObject<RenderParagraph>(questionFinder);
    expect(paragraph.didExceedMaxLines, isFalse, reason: '35 字题干完整显示不被截断');

    final rect = tester.getRect(questionFinder);
    const viewport = Rect.fromLTWH(0, 0, 845, 480);
    expect(viewport.contains(rect.topLeft), isTrue);
    expect(
      viewport.contains(rect.bottomRight - const Offset(0.01, 0.01)),
      isTrue,
    );
    expect(find.byKey(const ValueKey('logic-option-苹果')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
