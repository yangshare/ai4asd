import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/app/router.dart';
import 'package:ai4asd/content/course_catalog_repository.dart';
import 'package:ai4asd/content/models/practice_course.dart';
import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/core/audio/silent_audio_service.dart';
import 'package:ai4asd/core/clock.dart';
import 'package:ai4asd/core/eval/eval_store.dart';
import 'package:ai4asd/core/record/record_store.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/core/ui/placeholder_image.dart';

import 'support/test_data.dart';

class _ThrowingCourseCatalogRepository implements CourseCatalogRepository {
  const _ThrowingCourseCatalogRepository();

  @override
  Future<CourseCatalog> load() async => throw StateError('catalog boom');
}

/// 练习首页测试容器：不依赖今日计划 / 记录仓库。
Future<ProviderContainer> _pumpHome(
  WidgetTester tester, {
  String location = '/practice',
  Map<String, Object> prefsValues = const {},
  WordBankRepository repository = const FakeWordBankRepository(),
  CourseCatalogRepository catalogRepository =
      const FakeCourseCatalogRepository(),
}) async {
  SharedPreferences.setMockInitialValues(prefsValues);
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    wordBankRepositoryProvider.overrideWithValue(repository),
    courseCatalogRepositoryProvider.overrideWithValue(catalogRepository),
    audioServiceProvider.overrideWithValue(SilentAudioService()),
  ]);
  addTearDown(container.dispose);

  // 先定位再挂载：首帧直接进练习路由，不构建今日计划。
  appRouter.go(location);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(routerConfig: appRouter),
  ));
  await tester.pumpAndSettle();
  return container;
}

/// 从今日计划首屏进入：今日页依赖记录层，按旧测试同款 override。
Future<ProviderContainer> _pumpFromToday(WidgetTester tester) async {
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
    recordStoreProvider.overrideWithValue(InMemoryRecordStore()),
    evalStoreProvider.overrideWithValue(InMemoryEvalStore()),
    nowProvider.overrideWithValue(() => DateTime(2026, 12, 12, 9)),
  ]);
  addTearDown(container.dispose);

  appRouter.go('/');
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(routerConfig: appRouter),
  ));
  await tester.pumpAndSettle();
  return container;
}

CourseCatalog _manyCourseCatalog() => CourseCatalog(
      coursesByDomain: {
        1: [
          for (var i = 1; i <= 12; i++)
            PracticeCourse(
              courseId: '101${i.toString().padLeft(2, '0')}',
              domainId: 1,
              name: '课程$i',
              icon: 'assets/content/cards/food_0.png',
              wordIds: const ['food_0', 'food_1'],
            ),
        ],
      },
      words: const {},
    );

CourseCatalog _longNameCatalog() => const CourseCatalog(
      coursesByDomain: {
        1: [
          PracticeCourse(
            courseId: '21001',
            domainId: 1,
            name: '食物推理(初阶)',
            icon: 'assets/content/cards/food_0.png',
            wordIds: ['food_0', 'food_1', 'food_2', 'food_3'],
          ),
        ],
      },
      words: {},
    );

void _wideViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// 横屏平板 845×480：课程网格 5 列可滚动。
void _landscapeTabletViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(845, 480);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Finder _numberText(String text) => find.descendant(
      of: find.byKey(const ValueKey('practice-domain-number')),
      matching: find.text(text),
    );

Finder _nameText(String text) => find.descendant(
      of: find.byKey(const ValueKey('practice-domain-name')),
      matching: find.text(text),
    );

/// 页签自身的 Material（最近祖先）：选中底色画在这一层。
Material _tabMaterial(WidgetTester tester, int id) => tester.widget<Material>(
      find
          .ancestor(
            of: find.byKey(ValueKey('practice-domain-tab-$id')),
            matching: find.byType(Material),
          )
          .first,
    );

void main() {
  testWidgets('默认 1 认知训练：7 个页签 + fake 课程卡', (tester) async {
    _wideViewport(tester);
    await _pumpHome(tester);

    for (var id = 1; id <= 7; id++) {
      expect(find.byKey(ValueKey('practice-domain-tab-$id')), findsOneWidget);
    }
    expect(find.text('蔬菜'), findsOneWidget);
    expect(find.text('水果'), findsOneWidget);
    expect(find.text('4 个词'), findsNWidgets(2));
    expect(find.text('日常用品'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is CardImage && w.url == 'assets/content/cards/food_0.png',
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is CardImage && w.url == 'assets/content/cards/fruit_0.png',
      ),
      findsOneWidget,
    );

    expect(_numberText('1'), findsOneWidget);
    for (final ch in ['认', '知', '训', '练']) {
      expect(_nameText(ch), findsOneWidget, reason: ch);
    }
  });

  testWidgets('点页签切换领域：1/2/3 课程网格，6 仍是 8 类类别，4 空态', (tester) async {
    _wideViewport(tester);
    await _pumpHome(tester);

    expect(_tabMaterial(tester, 1).color, const Color(0xFFFFE7B8));
    expect(_tabMaterial(tester, 2).color, Colors.transparent);

    await tester.tap(find.byKey(const ValueKey('practice-domain-tab-2')));
    await tester.pump();
    expect(_numberText('2'), findsOneWidget);
    expect(_nameText('逻'), findsOneWidget);
    for (final name in ['相同配对', '分类', '排序', '找不一类', '什么不见了']) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    expect(find.text('2 题'), findsNWidgets(5));
    expect(find.text('蔬菜'), findsNothing);
    expect(_tabMaterial(tester, 2).color, const Color(0xFFFFE7B8));
    expect(_tabMaterial(tester, 1).color, Colors.transparent);

    await tester.tap(find.byKey(const ValueKey('practice-domain-tab-3')));
    await tester.pump();
    expect(find.text('食物'), findsOneWidget);
    expect(find.text('日常用品'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('practice-domain-tab-4')));
    await tester.pump();
    expect(_numberText('4'), findsOneWidget);
    expect(find.text('内容准备中'), findsOneWidget);
    expect(find.text('这一类的词卡和词音还在准备中'), findsOneWidget);
    expect(find.text('食物'), findsNothing);
    expect(_tabMaterial(tester, 4).color, const Color(0xFFFFE7B8));

    await tester.tap(find.byKey(const ValueKey('practice-domain-tab-6')));
    await tester.pump();
    expect(find.text('内容准备中'), findsNothing);
    for (final name in [
      '食物',
      '水果',
      '日常用品',
      '动物',
      '身体部位',
      '衣物',
      '交通工具',
      '动作词',
    ]) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    expect(_tabMaterial(tester, 6).color, const Color(0xFFFFE7B8));
    expect(_tabMaterial(tester, 4).color, Colors.transparent);
  });

  testWidgets('?domain=6 初始选中听觉训练：仍是 8 类类别卡', (tester) async {
    _wideViewport(tester);
    await _pumpHome(tester, location: '/practice?domain=6');

    expect(_numberText('6'), findsOneWidget);
    for (final ch in ['听', '觉', '训', '练']) {
      expect(_nameText(ch), findsOneWidget, reason: ch);
    }
    expect(find.text('日常用品'), findsOneWidget);
    expect(find.text('4 个词'), findsNWidgets(2));
    expect(find.text('2 个词'), findsNWidgets(6));
  });

  testWidgets('非法 domain（非数字 / 越界）回退认知训练', (tester) async {
    _wideViewport(tester);
    await _pumpHome(tester, location: '/practice?domain=abc');
    expect(_numberText('1'), findsOneWidget);
    expect(find.text('蔬菜'), findsOneWidget);

    await _pumpHome(tester, location: '/practice?domain=99');
    expect(_numberText('1'), findsOneWidget);
    expect(find.text('蔬菜'), findsOneWidget);
  });

  testWidgets('课程图标取课程 icon 字段，不随词停用变化', (tester) async {
    _wideViewport(tester);
    await _pumpHome(tester, prefsValues: {
      'words.disabled': ['food_0'],
    });

    expect(find.text('3 个词'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is CardImage && w.url == 'assets/content/cards/food_0.png',
      ),
      findsOneWidget,
    );
  });

  testWidgets('全部词停用：0 个词 + 课程图标仍在', (tester) async {
    _wideViewport(tester);
    await _pumpHome(tester, prefsValues: {
      'words.disabled': ['food_0', 'food_1', 'food_2', 'food_3'],
    });

    expect(find.text('0 个词'), findsOneWidget);
    expect(find.byIcon(Icons.image), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is CardImage && w.url == 'assets/content/cards/food_0.png',
      ),
      findsOneWidget,
    );
  });

  testWidgets('可用词 < 2：点击 toast 提示且不跳转', (tester) async {
    _wideViewport(tester);
    await _pumpHome(tester, prefsValues: {
      'words.disabled': ['food_1', 'food_2', 'food_3'],
    });

    await tester.tap(find.text('蔬菜'));
    await tester.pump();

    expect(find.text('可用词不足（至少 2 个）'), findsOneWidget);
    expect(find.text('请选择训练内容'), findsNothing);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('点课程进入选内容页路由（领域 1）；领域 2 课程直达逻辑会话', (tester) async {
    _wideViewport(tester);
    await _pumpHome(tester);

    await tester.tap(find.text('蔬菜'));
    await tester.pumpAndSettle();
    expect(find.text('请选择训练内容'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await _pumpHome(tester, location: '/practice?domain=2');
    await tester.tap(find.text('相同配对'));
    await tester.pumpAndSettle();
    expect(find.text('相同配对 · 配一配'), findsOneWidget);
    expect(find.text('第 1/2 题'), findsOneWidget);
    expect(find.text('请选择训练内容'), findsNothing);
  });

  testWidgets('领域 2 显示 5 门逻辑课，计数为 2 题且不因停用词变灰', (tester) async {
    _wideViewport(tester);
    await _pumpHome(
      tester,
      location: '/practice?domain=2',
      prefsValues: {
        'words.disabled': ['food_0', 'food_1', 'food_2', 'food_3'],
      },
    );

    for (final name in ['相同配对', '分类', '排序', '找不一类', '什么不见了']) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    expect(find.text('2 题'), findsNWidgets(5));
    final cards = tester.widgetList<Card>(find.byType(Card)).toList();
    expect(cards, hasLength(5));
    expect(
      cards.every((c) => c.color == const Color(0xFFFFFDF9)),
      isTrue,
      reason: '停用词不影响领域 2 逻辑课程卡',
    );
  });

  testWidgets('领域 2 题池为空的课程卡置灰，点击 toast「内容准备中」不跳转',
      (tester) async {
    _wideViewport(tester);
    const catalog = CourseCatalog(
      coursesByDomain: {
        2: [
          PracticeCourse(
            courseId: '20101',
            domainId: 2,
            name: '相同配对',
            icon: 'assets/content/cards/food_0.png',
            wordIds: [],
            template: 'logicMatch',
          ),
        ],
      },
      words: {},
    );
    await _pumpHome(
      tester,
      location: '/practice?domain=2',
      catalogRepository: const FixedCourseCatalogRepository(catalog),
    );

    expect(find.text('0 题'), findsOneWidget);
    final card = tester.widget<Card>(find.byType(Card).first);
    expect(card.color, const Color(0xFFEEEEEE));

    await tester.tap(find.text('相同配对'));
    await tester.pump();

    expect(find.text('内容准备中'), findsOneWidget);
    expect(find.text('相同配对 · 配一配'), findsNothing);
    expect(
      appRouter.routerDelegate.currentConfiguration.uri.path,
      '/practice',
    );
    expect(
      appRouter.routerDelegate.currentConfiguration.uri.queryParameters['domain'],
      '2',
    );
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('845×480 横屏：课程网格 5 列可滚动、无溢出', (tester) async {
    _landscapeTabletViewport(tester);
    await _pumpHome(
      tester,
      catalogRepository: FixedCourseCatalogRepository(_manyCourseCatalog()),
    );

    expect(tester.takeException(), isNull);
    final grid = tester.widget<GridView>(find.byType(GridView));
    final delegate =
        grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 5);
    expect(grid.physics, isNot(isA<NeverScrollableScrollPhysics>()));
    expect(grid.padding, const EdgeInsets.only(bottom: 8));

    final firstRowTop = tester.getTopLeft(find.text('课程1')).dy;
    for (final name in ['课程2', '课程3', '课程4', '课程5']) {
      expect(
        tester.getTopLeft(find.text(name)).dy,
        closeTo(firstRowTop, 0.5),
        reason: name,
      );
    }
    expect(tester.getTopLeft(find.text('课程6')).dy, greaterThan(firstRowTop));

    // 首屏可见前两行卡片都在视口内。
    for (final name in ['课程1', '课程5', '课程6', '课程10']) {
      final rect = tester.getRect(find.ancestor(
        of: find.text(name),
        matching: find.byType(Card),
      ));
      expect(rect.left, greaterThanOrEqualTo(0), reason: name);
      expect(rect.right, lessThanOrEqualTo(845), reason: name);
      expect(rect.top, greaterThanOrEqualTo(0), reason: name);
      expect(rect.bottom, lessThanOrEqualTo(480), reason: name);
    }
  });

  testWidgets('窄屏 320×640 + 字体 1.5：长课程名不溢出', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await _pumpHome(
      tester,
      catalogRepository: FixedCourseCatalogRepository(_longNameCatalog()),
    );

    expect(tester.takeException(), isNull);
    for (var id = 1; id <= 7; id++) {
      expect(find.byKey(ValueKey('practice-domain-tab-$id')), findsOneWidget);
    }
    expect(find.text('食物推理(初阶)'), findsOneWidget);
    final grid = tester.widget<GridView>(find.byType(GridView));
    expect(
      (grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
          .crossAxisCount,
      2,
    );
  });

  testWidgets('700×420 + 字体 1.5：不溢出', (tester) async {
    tester.view.physicalSize = const Size(700, 420);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await _pumpHome(tester);

    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('practice-domain-tab-1')), findsOneWidget);
  });

  testWidgets('窄屏 360×640：课程网格可滚动不溢出', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _pumpHome(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('蔬菜'), findsOneWidget);
    final grid = tester.widget<GridView>(find.byType(GridView));
    expect(grid.physics, isNot(isA<NeverScrollableScrollPhysics>()));
  });

  testWidgets('课程卡视觉规格：暖白、圆角 18、无外边距、名称/词数样式', (tester) async {
    _landscapeTabletViewport(tester);
    await _pumpHome(tester);

    final cards = tester.widgetList<Card>(find.byType(Card)).toList();
    expect(cards, hasLength(2));
    expect(cards.every((c) => c.margin == EdgeInsets.zero), isTrue);
    expect(
      cards.every((c) => c.color == const Color(0xFFFFFDF9)),
      isTrue,
    );
    final shape = cards.first.shape as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.circular(18));

    final nameText = tester.widget<Text>(find.text('蔬菜'));
    expect(nameText.style?.fontSize, 14);
    expect(nameText.style?.fontWeight, FontWeight.bold);

    final countText = tester.widget<Text>(find.text('4 个词').first);
    expect(countText.style?.fontSize, 11);
    expect(countText.style?.color, const Color(0xFF8D6E63));

    final cover = tester.widgetList<CardImage>(find.byType(CardImage)).first;
    expect(cover.size, inInclusiveRange(44, 100));
  });

  testWidgets('课程目录加载失败：错误文案 + 重试；领域 6 不受影响', (tester) async {
    _wideViewport(tester);
    await _pumpHome(
      tester,
      catalogRepository: const _ThrowingCourseCatalogRepository(),
    );

    expect(find.textContaining('加载失败'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('practice-domain-tab-6')));
    await tester.pump();
    expect(find.textContaining('加载失败'), findsNothing);
    expect(find.text('日常用品'), findsOneWidget);
  });

  testWidgets('今日页 tooltip「练习」进入练习首页', (tester) async {
    await _pumpFromToday(tester);

    await tester.tap(find.byTooltip('练习'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('practice-domain-tab-1')),
      findsOneWidget,
    );
    expect(find.text('蔬菜'), findsOneWidget);
  });
}
