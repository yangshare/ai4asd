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
}
