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

/// 含 `contents` 的逻辑课目录：20119 方位 8 题 / 5 个子内容
/// （c1 前后 2 题、c2 左右 2 题、c3 上下 2 题、c4 里外 2 题、c5 单题）。
CourseCatalog logicCatalogWithContents() {
  final rounds = [
    for (var i = 1; i <= 8; i++)
      TrainingRound.fromJson({
        'templateKey': 'logicChoice',
        'contentKey': '20119-0$i',
        'questionString': '它在哪里？',
        'questionCards': [
          {
            'label': '苹果',
            'url': 'assets/content/cards/fruit_0.png',
            'isCorrect': true,
          },
          {
            'label': '香蕉',
            'url': 'assets/content/cards/fruit_1.png',
          },
        ],
      }),
  ];
  return CourseCatalog(
    coursesByDomain: const {
      2: [
        PracticeCourse(
          courseId: '20119',
          domainId: 2,
          name: '方位',
          icon: 'assets/content/cards/fruit_0.png',
          wordIds: [],
          template: 'logicChoice',
        ),
      ],
    },
    words: const {},
    logicRounds: {'20119': rounds},
    logicContents: const {
      '20119': [
        LogicContent(
          id: '20119-c1',
          label: '前后',
          roundKeys: ['20119-01', '20119-02'],
        ),
        LogicContent(
          id: '20119-c2',
          label: '左右',
          roundKeys: ['20119-03', '20119-04'],
        ),
        LogicContent(
          id: '20119-c3',
          label: '上下',
          roundKeys: ['20119-05', '20119-06'],
        ),
        LogicContent(
          id: '20119-c4',
          label: '里外',
          roundKeys: ['20119-07', '20119-08'],
        ),
        LogicContent(
          id: '20119-c5',
          label: '单题',
          roundKeys: ['20119-08'],
        ),
      ],
    },
  );
}

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  String location = '/practice/2/20119',
  CourseCatalogRepository catalogRepository =
      const FakeCourseCatalogRepository(),
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(
    overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      wordBankRepositoryProvider.overrideWithValue(
        const FakeWordBankRepository(),
      ),
      courseCatalogRepositoryProvider.overrideWithValue(catalogRepository),
      audioServiceProvider.overrideWithValue(SilentAudioService()),
    ],
  );
  addTearDown(container.dispose);

  appRouter.go(location);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: appRouter),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Finder _pill(String id) => find.byKey(ValueKey('logic-content-$id'));

Finder _check(String id) => find.byKey(ValueKey('logic-content-check-$id'));

Future<void> _dragPlace(WidgetTester tester, String item, String zone) async {
  final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(ValueKey('logic-place-item-$item'))));
  await tester.pump(const Duration(milliseconds: 100));
  await gesture.moveTo(
      tester.getCenter(find.byKey(ValueKey('logic-place-zone-$zone'))));
  await tester.pump();
  await gesture.up();
  await tester.pump();
}

void main() {
  testWidgets('进入选择页：标题 + 胶囊 + 默认无选中', (tester) async {
    await _pump(
      tester,
      catalogRepository: FixedCourseCatalogRepository(
        logicCatalogWithContents(),
      ),
    );

    expect(find.text('请选择训练内容'), findsOneWidget);
    for (final label in ['前后', '左右', '上下', '里外', '单题']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    for (final id in ['20119-c1', '20119-c2', '20119-c3', '20119-c4']) {
      expect(_check(id), findsNothing, reason: id);
    }
    expect(find.byKey(const ValueKey('logic-start')), findsOneWidget);
  });

  testWidgets('单选：点前后再点左右只保留左右', (tester) async {
    await _pump(
      tester,
      catalogRepository: FixedCourseCatalogRepository(
        logicCatalogWithContents(),
      ),
    );

    await tester.tap(_pill('20119-c1'));
    await tester.pump();
    expect(_check('20119-c1'), findsOneWidget);
    expect(_check('20119-c2'), findsNothing);

    await tester.tap(_pill('20119-c2'));
    await tester.pump();
    expect(_check('20119-c1'), findsNothing);
    expect(_check('20119-c2'), findsOneWidget);
  });

  testWidgets('未选点开始提示「最少选择 1 个哦！」且停留在选择页', (tester) async {
    await _pump(
      tester,
      catalogRepository: FixedCourseCatalogRepository(
        logicCatalogWithContents(),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('logic-start')));
    await tester.pump();

    expect(find.text('最少选择 1 个哦！'), findsOneWidget);
    expect(
      appRouter.routerDelegate.currentConfiguration.uri.path,
      '/practice/2/20119',
    );
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('选中后开始进入会话路由并带 content', (tester) async {
    await _pump(
      tester,
      catalogRepository: FixedCourseCatalogRepository(
        logicCatalogWithContents(),
      ),
    );

    await tester.tap(_pill('20119-c1'));
    await tester.pump();
    expect(_check('20119-c1'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('logic-start')));
    await tester.pumpAndSettle();

    expect(find.text('方位 · 选一选'), findsOneWidget);
    final config = appRouter.routerDelegate.currentConfiguration;
    expect(config.matches.last.matchedLocation, '/practice/2/20119/session');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('?content=20119-c2 进入时预选左右', (tester) async {
    await _pump(
      tester,
      location: '/practice/2/20119?content=20119-c2',
      catalogRepository: FixedCourseCatalogRepository(
        logicCatalogWithContents(),
      ),
    );

    expect(_check('20119-c2'), findsOneWidget);
    expect(_check('20119-c1'), findsNothing);
  });

  testWidgets('返回按钮回练习首页领域 2', (tester) async {
    await _pump(
      tester,
      catalogRepository: FixedCourseCatalogRepository(
        logicCatalogWithContents(),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('logic-select-back')));
    await tester.pumpAndSettle();

    final uri = appRouter.routerDelegate.currentConfiguration.uri;
    expect(uri.path, '/practice');
    expect(uri.queryParameters['domain'], '2');
  });

  testWidgets('选中前后进入会话：只出该组题（第 1/2 题）', (tester) async {
    final container = await _pump(
      tester,
      location: '/practice/2/20119/session?content=20119-c1',
      catalogRepository: FixedCourseCatalogRepository(
        logicCatalogWithContents(),
      ),
    );

    expect(find.text('方位 · 选一选'), findsOneWidget);
    expect(find.text('它在哪里？'), findsOneWidget);
    expect(find.text('第 1/2 题'), findsOneWidget);
    final keys = container
        .read(roundEngineProvider)
        .session!
        .rounds
        .map((r) => r.contentKey)
        .toSet();
    expect(keys, {'20119-01', '20119-02'});
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('单题子内容会话正常开始（第 1/1 题）', (tester) async {
    await _pump(
      tester,
      location: '/practice/2/20119/session?content=20119-c5',
      catalogRepository: FixedCourseCatalogRepository(
        logicCatalogWithContents(),
      ),
    );

    expect(find.text('第 1/1 题'), findsOneWidget);
    expect(find.text('无法开始练习'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('深链无 content 重定向选择页', (tester) async {
    await _pump(
      tester,
      location: '/practice/2/20119/session',
      catalogRepository: FixedCourseCatalogRepository(
        logicCatalogWithContents(),
      ),
    );

    expect(find.text('请选择训练内容'), findsOneWidget);
    expect(
      appRouter.routerDelegate.currentConfiguration.uri.path,
      '/practice/2/20119',
    );
  });

  testWidgets('未知 content 重定向选择页', (tester) async {
    await _pump(
      tester,
      location: '/practice/2/20119/session?content=nope',
      catalogRepository: FixedCourseCatalogRepository(
        logicCatalogWithContents(),
      ),
    );

    expect(find.text('请选择训练内容'), findsOneWidget);
    expect(
      appRouter.routerDelegate.currentConfiguration.uri.path,
      '/practice/2/20119',
    );
  });

  testWidgets('会话齿轮回选择页并保留选中', (tester) async {
    await _pump(
      tester,
      location: '/practice/2/20119/session?content=20119-c2',
      catalogRepository: FixedCourseCatalogRepository(
        logicCatalogWithContents(),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('practice-reselect')));
    await tester.pumpAndSettle();

    expect(find.text('请选择训练内容'), findsOneWidget);
    expect(_check('20119-c2'), findsOneWidget);
    expect(_check('20119-c1'), findsNothing);
    final uri = appRouter.routerDelegate.currentConfiguration.uri;
    expect(uri.path, '/practice/2/20119');
    expect(uri.queryParameters['content'], '20119-c2');
  });

  testWidgets('结算页出现换内容，点击回选择页并保留选中', (tester) async {
    await _pump(
      tester,
      location: '/practice/2/20119/session?content=20119-c1',
      catalogRepository: FixedCourseCatalogRepository(
        logicCatalogWithContents(),
      ),
    );

    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byKey(const ValueKey('logic-option-苹果')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));
    }
    expect(find.text('练完啦！'), findsOneWidget);
    expect(find.text('换内容'), findsOneWidget);

    await tester.tap(find.text('换内容'));
    await tester.pumpAndSettle();

    expect(find.text('请选择训练内容'), findsOneWidget);
    expect(_check('20119-c1'), findsOneWidget);
  });

  testWidgets('再练一次：保持所选子内容的 2 题题池', (tester) async {
    final container = await _pump(
      tester,
      location: '/practice/2/20119/session?content=20119-c1',
      catalogRepository: FixedCourseCatalogRepository(
        logicCatalogWithContents(),
      ),
    );

    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byKey(const ValueKey('logic-option-苹果')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));
    }
    expect(find.text('练完啦！'), findsOneWidget);

    await tester.tap(find.text('再练一次'));
    await tester.pumpAndSettle();

    expect(find.text('第 1/2 题'), findsOneWidget);
    final keys = container
        .read(roundEngineProvider)
        .session!
        .rounds
        .map((r) => r.contentKey)
        .toSet();
    expect(keys, {'20119-01', '20119-02'});
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('真实目录：方位选择页 → 选前后 → 会话只出前后组 10 题', (tester) async {
    final catalog = (await tester.runAsync(
      () => const AssetCourseCatalogRepository().load(),
    ))!;
    expect(
      catalog.logicContentsOf('20119').map((c) => c.label).toList(),
      ['前后', '左右', '上下', '里外'],
    );

    final container = await _pump(
      tester,
      location: '/practice/2/20119',
      catalogRepository: FixedCourseCatalogRepository(catalog),
    );

    expect(find.text('请选择训练内容'), findsOneWidget);
    for (final label in ['前后', '左右', '上下', '里外']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }

    await tester.tap(_pill('20119-c1'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('logic-start')));
    await tester.pumpAndSettle();

    // 会话在泛化模式下会打乱回合顺序（SessionAssembler._generalRounds），
    // 因此首题不固定是 20119-01：按当前回合断言题干，并校验它属于前后组。
    final engine = container.read(roundEngineProvider);
    final first = engine.session!.rounds[engine.roundIndex];
    final frontKeys = catalog.logicContentsOf('20119')[0].roundKeys;
    expect(frontKeys, contains(first.contentKey));
    expect(find.text('方位 · 放一放'), findsOneWidget);
    expect(find.text(first.questionString), findsOneWidget);
    expect(find.text('第 1/10 题'), findsOneWidget);
    expect(
      engine.session!.rounds.map((r) => r.contentKey).toSet(),
      {for (var i = 1; i <= 10; i++) '20119-${i.toString().padLeft(2, '0')}'},
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('真实目录：选左右 → 拖错停留计错，拖对进入第 2/10 题', (tester) async {
    final catalog = (await tester.runAsync(
      () => const AssetCourseCatalogRepository().load(),
    ))!;
    final container = await _pump(
      tester,
      location: '/practice/2/20119/session?content=20119-c2',
      catalogRepository: FixedCourseCatalogRepository(catalog),
    );
    expect(find.text('方位 · 放一放'), findsOneWidget);
    expect(find.text('第 1/10 题'), findsOneWidget);

    final firstRound = container.read(roundEngineProvider).currentRound!;
    final item = firstRound.questionCards.single.label;
    final correct = firstRound.answerString!;
    final wrong = firstRound.destCards
        .map((d) => d.label)
        .firstWhere((l) => l != correct);
    expect(find.text(firstRound.questionString), findsOneWidget);
    expect(find.byKey(ValueKey('logic-place-item-$item')), findsOneWidget);

    // 拖错：停留第 1 题并计 1 次错误。
    await _dragPlace(tester, item, wrong);
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('第 1/10 题'), findsOneWidget);
    expect(container.read(roundEngineProvider).totalMistakes, 1);

    // 答错反馈 700ms + 2 秒防抖窗口（AnswerGuard 用真实时钟，pump 只推进
    // 假计时器；这里用 runAsync 真等 2.1 秒才越过防抖窗口）。
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2100)),
    );

    // 拖对：900ms 后进入第 2/10 题（新回合题干与题号更新）。
    await _dragPlace(tester, item, correct);
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('第 2/10 题'), findsOneWidget);
    final secondRound = container.read(roundEngineProvider).currentRound!;
    expect(secondRound.contentKey, isNot(firstRound.contentKey));
    expect(find.text(secondRound.questionString), findsOneWidget);
    expect(find.text(firstRound.questionString), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('首页：有子内容的课点卡进选择页', (tester) async {
    await _pump(
      tester,
      location: '/practice?domain=2',
      catalogRepository: FixedCourseCatalogRepository(
        logicCatalogWithContents(),
      ),
    );

    await tester.tap(find.text('方位'));
    await tester.pumpAndSettle();

    expect(find.text('请选择训练内容'), findsOneWidget);
    expect(
      appRouter
          .routerDelegate
          .currentConfiguration
          .matches
          .last
          .matchedLocation,
      '/practice/2/20119',
    );
  });

  testWidgets('首页：无 contents 的直达课仍直达会话', (tester) async {
    await _pump(
      tester,
      location: '/practice?domain=2',
      catalogRepository: const FakeCourseCatalogRepository(),
    );

    await tester.tap(find.text('相同配对'));
    await tester.pumpAndSettle();

    expect(find.text('相同配对 · 配一配'), findsOneWidget);
    expect(find.text('请选择训练内容'), findsNothing);
    expect(
      appRouter.routerDelegate.currentConfiguration.matches.last.matchedLocation,
      '/practice/2/20101/session',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
