import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/app/router.dart';
import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/core/audio/silent_audio_service.dart';
import 'package:ai4asd/core/clock.dart';
import 'package:ai4asd/core/eval/eval_store.dart';
import 'package:ai4asd/core/record/record_store.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/core/ui/placeholder_image.dart';

import 'support/test_data.dart';

/// 练习首页测试容器：不依赖今日计划 / 记录仓库。
Future<ProviderContainer> _pumpHome(
  WidgetTester tester, {
  String location = '/practice',
  Map<String, Object> prefsValues = const {},
  WordBankRepository repository = const FakeWordBankRepository(),
}) async {
  SharedPreferences.setMockInitialValues(prefsValues);
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    wordBankRepositoryProvider.overrideWithValue(repository),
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

/// 宽屏 4 列 × 2 行：8 个类别卡片全部在视口内（GridView.builder 懒构建）。
void _wideViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// 横屏平板 845×480：4 列 × 2 行铺满一屏，不滚动。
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
  testWidgets('默认 1 认知训练：7 个页签 + 8 类类别卡', (tester) async {
    _wideViewport(tester);
    await _pumpHome(tester);

    for (var id = 1; id <= 7; id++) {
      expect(find.byKey(ValueKey('practice-domain-tab-$id')), findsOneWidget);
    }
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
    expect(find.text('4 个词'), findsNWidgets(2));
    expect(find.text('2 个词'), findsNWidgets(6));

    expect(_numberText('1'), findsOneWidget);
    for (final ch in ['认', '知', '训', '练']) {
      expect(_nameText(ch), findsOneWidget, reason: ch);
    }
  });

  testWidgets('点页签切换领域：竖排名/编号与内容变化', (tester) async {
    _wideViewport(tester);
    await _pumpHome(tester);

    // 默认选中 1：页签自身 Material 高亮色 0xFFFFE7B8，未选为透明。
    expect(_tabMaterial(tester, 1).color, const Color(0xFFFFE7B8));
    expect(_tabMaterial(tester, 2).color, Colors.transparent);

    await tester.tap(find.byKey(const ValueKey('practice-domain-tab-2')));
    await tester.pump();
    expect(_numberText('2'), findsOneWidget);
    expect(_nameText('逻'), findsOneWidget);
    expect(find.text('食物'), findsOneWidget);
    expect(_tabMaterial(tester, 2).color, const Color(0xFFFFE7B8));
    expect(_tabMaterial(tester, 1).color, Colors.transparent);

    await tester.tap(find.byKey(const ValueKey('practice-domain-tab-4')));
    await tester.pump();
    expect(_numberText('4'), findsOneWidget);
    expect(find.text('内容准备中'), findsOneWidget);
    expect(find.text('这一类的词卡和词音还在准备中'), findsOneWidget);
    expect(find.text('食物'), findsNothing);
    expect(_tabMaterial(tester, 4).color, const Color(0xFFFFE7B8));
    expect(_tabMaterial(tester, 2).color, Colors.transparent);

    await tester.tap(find.byKey(const ValueKey('practice-domain-tab-6')));
    await tester.pump();
    expect(find.text('内容准备中'), findsNothing);
    expect(find.text('食物'), findsOneWidget);
    expect(_tabMaterial(tester, 6).color, const Color(0xFFFFE7B8));
    expect(_tabMaterial(tester, 4).color, Colors.transparent);
  });

  testWidgets('?domain=6 初始选中听觉训练', (tester) async {
    _wideViewport(tester);
    await _pumpHome(tester, location: '/practice?domain=6');

    expect(_numberText('6'), findsOneWidget);
    for (final ch in ['听', '觉', '训', '练']) {
      expect(_nameText(ch), findsOneWidget, reason: ch);
    }
    expect(find.text('食物'), findsOneWidget);
  });

  testWidgets('非法 domain（非数字）回退认知训练', (tester) async {
    _wideViewport(tester);
    await _pumpHome(tester, location: '/practice?domain=abc');

    expect(_numberText('1'), findsOneWidget);
  });

  testWidgets('非法 domain（越界）回退认知训练', (tester) async {
    _wideViewport(tester);
    await _pumpHome(tester, location: '/practice?domain=99');

    expect(_numberText('1'), findsOneWidget);
  });

  testWidgets('封面取首个启用词图片', (tester) async {
    _wideViewport(tester);
    await _pumpHome(tester);

    expect(
      find.byWidgetPredicate((w) =>
          w is CardImage && w.url == 'assets/content/cards/food_0.png'),
      findsOneWidget,
    );
  });

  testWidgets('首个词停用后封面顺延到下一个启用词', (tester) async {
    _wideViewport(tester);
    await _pumpHome(tester, prefsValues: {
      'words.disabled': ['food_0'],
    });

    expect(
      find.byWidgetPredicate((w) =>
          w is CardImage && w.url == 'assets/content/cards/food_1.png'),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate((w) =>
          w is CardImage && w.url == 'assets/content/cards/food_0.png'),
      findsNothing,
    );
    expect(find.text('3 个词'), findsOneWidget);
  });

  testWidgets('全部词停用：0 个词 + 图标占位', (tester) async {
    _wideViewport(tester);
    await _pumpHome(tester, prefsValues: {
      'words.disabled': ['food_0', 'food_1', 'food_2', 'food_3'],
    });

    expect(find.text('0 个词'), findsOneWidget);
    expect(find.byIcon(Icons.image), findsOneWidget);
  });

  testWidgets('可用词 < 2：点击 toast 提示且不跳转', (tester) async {
    _wideViewport(tester);
    await _pumpHome(tester, prefsValues: {
      'words.disabled': ['food_1', 'food_2', 'food_3'],
    });

    await tester.tap(find.text('食物'));
    await tester.pump();

    expect(find.text('可用词不足（至少 2 个）'), findsOneWidget);
    expect(find.text('请选择训练内容'), findsNothing);
    // 等 toast 自动消失，避免测试结束时还有挂起的计时器。
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('845×480 横屏：4 列 × 2 行铺满不滚动', (tester) async {
    _landscapeTabletViewport(tester);
    await _pumpHome(tester);

    expect(tester.takeException(), isNull);
    final cardFinder = find.byType(Card);
    expect(cardFinder, findsNWidgets(8));

    // 每张卡片的整卡底边都不超过 480（而不是仅文字底边）。
    for (var i = 0; i < 8; i++) {
      final rect = tester.getRect(cardFinder.at(i));
      expect(rect.bottom, lessThanOrEqualTo(480), reason: 'card $i');
      expect(rect.top, greaterThanOrEqualTo(0), reason: 'card $i');
      expect(rect.left, greaterThanOrEqualTo(0), reason: 'card $i');
      expect(rect.right, lessThanOrEqualTo(845), reason: 'card $i');
    }

    // 4 列 × 2 行：前 4 类同一行，后 4 类在同一行的更下方。
    final firstRowTop = tester.getTopLeft(find.text('食物')).dy;
    for (final name in ['水果', '日常用品', '动物']) {
      expect(
        tester.getTopLeft(find.text(name)).dy,
        closeTo(firstRowTop, 0.5),
        reason: name,
      );
    }
    final secondRowTop = tester.getTopLeft(find.text('身体部位')).dy;
    expect(secondRowTop, greaterThan(firstRowTop));
    for (final name in ['衣物', '交通工具', '动作词']) {
      expect(
        tester.getTopLeft(find.text(name)).dy,
        closeTo(secondRowTop, 0.5),
        reason: name,
      );
    }

    final grid = tester.widget<GridView>(find.byType(GridView));
    expect(grid.physics, isA<NeverScrollableScrollPhysics>());
    expect(grid.padding, const EdgeInsets.only(bottom: 4));
  });

  testWidgets('窄屏 320×640 + 字体 1.5：不溢出', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await _pumpHome(tester);

    expect(tester.takeException(), isNull);
    for (var id = 1; id <= 7; id++) {
      expect(find.byKey(ValueKey('practice-domain-tab-$id')), findsOneWidget);
    }
    expect(find.text('食物'), findsOneWidget);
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

  testWidgets('窄屏 360×640：可滚动不溢出', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _pumpHome(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('食物'), findsOneWidget);
    final grid = tester.widget<GridView>(find.byType(GridView));
    expect(grid.physics, isNot(isA<NeverScrollableScrollPhysics>()));
  });

  testWidgets('卡片视觉规格：暖白、圆角 18、无外边距、大封面', (tester) async {
    _landscapeTabletViewport(tester);
    await _pumpHome(tester);

    final cards = tester.widgetList<Card>(find.byType(Card)).toList();
    expect(cards, hasLength(8));
    expect(cards.every((c) => c.margin == EdgeInsets.zero), isTrue);
    expect(
      cards.every((c) => c.color == const Color(0xFFFFFDF9)),
      isTrue,
    );
    final shape = cards.first.shape as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.circular(18));

    final nameText = tester.widget<Text>(find.text('食物'));
    expect(nameText.style?.fontSize, 19);
    expect(nameText.style?.fontWeight, FontWeight.bold);

    final countText = tester.widget<Text>(find.text('4 个词').first);
    expect(countText.style?.fontSize, 13);
    expect(countText.style?.color, const Color(0xFF8D6E63));

    final cover = tester.widgetList<CardImage>(find.byType(CardImage)).first;
    expect(cover.size, inInclusiveRange(90, 105));
  });

  testWidgets('今日页 tooltip「练习」进入练习首页', (tester) async {
    await _pumpFromToday(tester);

    await tester.tap(find.byTooltip('练习'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('practice-domain-tab-1')),
      findsOneWidget,
    );
  });
}
