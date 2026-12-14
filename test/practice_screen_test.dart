import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/app/router.dart';
import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/core/audio/silent_audio_service.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/core/ui/placeholder_image.dart';

import 'support/test_data.dart';

/// 补练页测试容器：不依赖今日计划 / 记录仓库。
Future<ProviderContainer> _pumpPractice(
  WidgetTester tester, {
  String location = '/practice',
  Map<String, Object> prefsValues = const {},
}) async {
  SharedPreferences.setMockInitialValues(prefsValues);
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    wordBankRepositoryProvider.overrideWithValue(
      const FakeWordBankRepository(),
    ),
    audioServiceProvider.overrideWithValue(SilentAudioService()),
  ]);
  addTearDown(container.dispose);

  // 先定位再挂载：避免首帧落到 / 构建 TodayScreen（本文件不依赖今日计划）。
  appRouter.go(location);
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

void main() {
  testWidgets('8 个类别卡片：名称与可用词数正确', (tester) async {
    _wideViewport(tester);
    await _pumpPractice(tester);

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
  });

  testWidgets('封面取首个启用词图片', (tester) async {
    _wideViewport(tester);
    await _pumpPractice(tester);

    expect(
      find.byWidgetPredicate((w) =>
          w is CardImage && w.url == 'assets/content/cards/food_0.png'),
      findsOneWidget,
    );
  });

  testWidgets('首个词停用后封面顺延到下一个启用词', (tester) async {
    _wideViewport(tester);
    await _pumpPractice(tester, prefsValues: {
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

  testWidgets('全部词停用：卡片显示 0 个词 + 图标占位', (tester) async {
    _wideViewport(tester);
    await _pumpPractice(tester, prefsValues: {
      'words.disabled': ['food_0', 'food_1', 'food_2', 'food_3'],
    });

    expect(find.text('0 个词'), findsOneWidget);
    expect(find.byIcon(Icons.image), findsOneWidget);
  });

  testWidgets('可用词 < 2 的类别：点击 toast 提示，不打开弹层', (tester) async {
    _wideViewport(tester);
    await _pumpPractice(tester, prefsValues: {
      'words.disabled': ['food_1', 'food_2', 'food_3'],
    });

    await tester.tap(find.text('食物'));
    await tester.pump();

    expect(find.text('可用词不足（至少 2 个）'), findsOneWidget);
    expect(find.textContaining('选一种练法'), findsNothing);
    // 等 toast 自动消失，避免测试结束时还有挂起的计时器。
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('点类别卡片打开题型弹层：4 个选项齐全', (tester) async {
    _wideViewport(tester);
    await _pumpPractice(tester);

    await tester.tap(find.text('食物'));
    await tester.pumpAndSettle();

    expect(find.text('食物 · 选一种练法'), findsOneWidget);
    expect(find.text('认一认'), findsOneWidget);
    expect(find.text('听一听'), findsOneWidget);
    expect(find.text('找一找'), findsOneWidget);
    expect(find.text('拖一拖'), findsOneWidget);
    expect(find.byIcon(Icons.record_voice_over), findsOneWidget);
    expect(find.byIcon(Icons.hearing), findsOneWidget);
    expect(find.byIcon(Icons.search), findsOneWidget);
    expect(find.byIcon(Icons.open_with), findsOneWidget);
  });

  testWidgets('?category=food 进入时自动打开食物弹层', (tester) async {
    _wideViewport(tester);
    await _pumpPractice(tester, location: '/practice?category=food');

    expect(find.text('食物 · 选一种练法'), findsOneWidget);
  });

  testWidgets('可用词 < 2：弹层 4 个选项禁用并提示原因', (tester) async {
    _wideViewport(tester);
    await _pumpPractice(
      tester,
      location: '/practice?category=food',
      prefsValues: {
        'words.disabled': ['food_1', 'food_2', 'food_3'],
      },
    );

    expect(find.text('可用词不足（至少 2 个）'), findsNWidgets(4));
    final tiles = tester.widgetList<ListTile>(find.byType(ListTile)).toList();
    expect(tiles.length, 4);
    expect(tiles.every((t) => t.enabled == false), isTrue);

    // 点击禁用项不导航、弹层仍在。
    await tester.tap(find.text('认一认'));
    await tester.pumpAndSettle();
    expect(find.text('食物 · 选一种练法'), findsOneWidget);
  });

  testWidgets('845×480 横屏：4 列 × 2 行铺满一屏不滚动', (tester) async {
    _landscapeTabletViewport(tester);
    await _pumpPractice(tester);

    expect(tester.takeException(), isNull);
    expect(find.byType(Card), findsNWidgets(8));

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
      final rect = tester.getRect(find.text(name));
      expect(rect.bottom, lessThanOrEqualTo(480), reason: name);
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
    expect(grid.padding, const EdgeInsets.fromLTRB(20, 0, 20, 16));
  });

  testWidgets('卡片与副标题视觉规格：暖白、圆角 18、无外边距、大封面', (tester) async {
    _landscapeTabletViewport(tester);
    await _pumpPractice(tester);

    final cards = tester.widgetList<Card>(find.byType(Card)).toList();
    expect(cards, hasLength(8));
    expect(cards.every((c) => c.margin == EdgeInsets.zero), isTrue);
    expect(cards.first.color, const Color(0xFFFFFDF9));
    final shape = cards.first.shape as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.circular(18));

    final subtitle = tester.widget<Text>(find.text('选一类，陪孩子多练几轮'));
    expect(subtitle.style?.fontSize, 15);

    final nameText = tester.widget<Text>(find.text('食物'));
    expect(nameText.style?.fontSize, 19);

    final countText = tester.widget<Text>(find.text('4 个词').first);
    expect(countText.style?.fontSize, 13);

    final cover = tester.widgetList<CardImage>(find.byType(CardImage)).first;
    expect(cover.size, inInclusiveRange(90, 105));
  });

  testWidgets('窄屏 360x640：页面可滚动且不溢出', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _pumpPractice(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('食物'), findsOneWidget);
    expect(find.text('选一类，陪孩子多练几轮'), findsOneWidget);
  });

  testWidgets('点题型选项进入对应练习会话', (tester) async {
    _wideViewport(tester);
    await _pumpPractice(tester);

    await tester.tap(find.text('食物'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('认一认'));
    await tester.pumpAndSettle();

    expect(find.text('食物 · 认一认'), findsOneWidget);
    expect(find.text('第 1/4 题'), findsOneWidget);
    expect(find.text('说对了'), findsOneWidget);
  });
}
