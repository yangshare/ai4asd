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
import 'package:ai4asd/core/storage/prefs_service.dart';

import 'support/test_data.dart';

/// 选内容页测试容器：不依赖今日计划 / 记录仓库。
Future<ProviderContainer> _pump(
  WidgetTester tester, {
  String location = '/practice/1/10101',
  Map<String, Object> prefsValues = const {},
  WordBankRepository repository = const FakeWordBankRepository(),
  CourseCatalogRepository catalogRepository =
      const FakeCourseCatalogRepository(),
}) async {
  SharedPreferences.setMockInitialValues(prefsValues);
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(
    overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      wordBankRepositoryProvider.overrideWithValue(repository),
      courseCatalogRepositoryProvider.overrideWithValue(catalogRepository),
      audioServiceProvider.overrideWithValue(SilentAudioService()),
    ],
  );
  addTearDown(container.dispose);

  // 先定位再挂载：首帧直接进练习路由，不构建今日计划。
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

Finder _chip(String wordId) => find.byKey(ValueKey('select-word-$wordId'));

Finder _checkIn(String wordId) =>
    find.descendant(of: _chip(wordId), matching: find.byIcon(Icons.check));

void _expectChecked(WidgetTester tester, Set<String> checked) {
  for (var i = 0; i < 4; i++) {
    final id = 'food_$i';
    expect(
      _checkIn(id),
      checked.contains(id) ? findsOneWidget : findsNothing,
      reason: id,
    );
  }
}

void main() {
  testWidgets('初始：默认泛化 + 全选 + 说明文案 + 按钮', (tester) async {
    await _pump(tester);

    expect(find.text('请选择训练内容'), findsOneWidget);
    expect(find.text('泛化模式'), findsOneWidget);
    expect(find.text('教学模式(初)'), findsOneWidget);
    expect(find.text('教学模式(高)'), findsOneWidget);
    expect(find.textContaining('教学模式：选择某1个内容强化训练'), findsOneWidget);
    expect(find.text('全选'), findsOneWidget);
    expect(find.text('取消全选'), findsOneWidget);
    expect(find.text('开始'), findsOneWidget);
    for (final name in ['饼干', '酸奶', '面条', '米饭']) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    _expectChecked(tester, {'food_0', 'food_1', 'food_2', 'food_3'});
  });

  testWidgets('点词卡切换选中', (tester) async {
    await _pump(tester);

    await tester.tap(_chip('food_1'));
    await tester.pump();
    expect(_checkIn('food_1'), findsNothing);
    expect(_checkIn('food_0'), findsOneWidget);

    await tester.tap(_chip('food_1'));
    await tester.pump();
    expect(_checkIn('food_1'), findsOneWidget);
  });

  testWidgets('取消全选 / 全选', (tester) async {
    await _pump(tester);

    await tester.tap(find.byKey(const ValueKey('select-none')));
    await tester.pump();
    _expectChecked(tester, {});

    await tester.tap(find.byKey(const ValueKey('select-all')));
    await tester.pump();
    _expectChecked(tester, {'food_0', 'food_1', 'food_2', 'food_3'});
  });

  testWidgets('切教学模式(初)：自动只留第一个词；点另一词单选替换；全选禁用', (tester) async {
    await _pump(tester);

    await tester.tap(find.byKey(const ValueKey('select-mode-teachEasy')));
    await tester.pump();
    _expectChecked(tester, {'food_0'});

    final selectAll = tester.widget<OutlinedButton>(
      find.byKey(const ValueKey('select-all')),
    );
    expect(selectAll.onPressed, isNull);
    await tester.tap(find.byKey(const ValueKey('select-all')));
    await tester.pump();
    _expectChecked(tester, {'food_0'});

    await tester.tap(_chip('food_1'));
    await tester.pump();
    _expectChecked(tester, {'food_1'});

    await tester.tap(find.byKey(const ValueKey('select-mode-general')));
    await tester.pump();
    _expectChecked(tester, {'food_1'});
  });

  testWidgets('开始校验（泛化 <2）', (tester) async {
    await _pump(tester);

    await tester.tap(find.byKey(const ValueKey('select-none')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('select-start')));
    await tester.pump();

    expect(find.text('最少选择两个哦！'), findsOneWidget);
    expect(find.text('请选择训练内容'), findsOneWidget);
    // 等 toast 自动消失，避免测试结束时还有挂起的计时器。
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('开始校验（教学 0）', (tester) async {
    await _pump(tester);

    await tester.tap(find.byKey(const ValueKey('select-mode-teachEasy')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('select-none')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('select-start')));
    await tester.pump();

    expect(find.text('请选择一个哦！'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('异常：非法/空领域回退首页', (tester) async {
    await _pump(tester, location: '/practice/99/food');
    expect(find.byKey(const ValueKey('practice-domain-tab-1')), findsOneWidget);

    await _pump(tester, location: '/practice/4/food');
    expect(find.byKey(const ValueKey('practice-domain-tab-1')), findsOneWidget);
  });

  testWidgets('异常：课程不存在或可用词 <2', (tester) async {
    await _pump(tester, location: '/practice/1/19999');
    expect(find.text('这个类别暂时没有足够的词'), findsOneWidget);
    expect(find.text('返回'), findsOneWidget);

    await _pump(
      tester,
      location: '/practice/1/10101',
      prefsValues: {
        'words.disabled': ['food_1', 'food_2', 'food_3'],
      },
    );
    expect(find.text('这个类别暂时没有足够的词'), findsOneWidget);
    expect(find.text('返回'), findsOneWidget);
  });

  testWidgets('异常：课程词条仅 1 个可解析 → 词不足', (tester) async {
    const catalog = CourseCatalog(
      coursesByDomain: {
        1: [
          PracticeCourse(
            courseId: '10101',
            domainId: 1,
            name: '蔬菜',
            icon: '',
            wordIds: ['food_0', 'missing_id'],
          ),
        ],
      },
      words: {},
    );
    await _pump(
      tester,
      catalogRepository: const FixedCourseCatalogRepository(catalog),
    );
    expect(find.text('这个类别暂时没有足够的词'), findsOneWidget);
    expect(find.text('返回'), findsOneWidget);
  });

  testWidgets('从首页点课程进入选内容页', (tester) async {
    await _pump(tester, location: '/practice');
    await tester.tap(find.text('蔬菜'));
    await tester.pumpAndSettle();
    expect(find.text('请选择训练内容'), findsOneWidget);
    expect(_chip('food_0'), findsOneWidget);
  });

  testWidgets('领域 2 选内容页直接访问重定向到逻辑会话', (tester) async {
    await _pump(tester, location: '/practice/2/20117');

    expect(find.text('请选择训练内容'), findsNothing);
    expect(find.text('找不一类 · 选一选'), findsOneWidget);
    expect(find.text('哪个不是水果？'), findsOneWidget);
    expect(find.byKey(const ValueKey('logic-option-苹果')), findsOneWidget);
    expect(find.text('第 1/2 题'), findsOneWidget);
    expect(
      appRouter.routerDelegate.currentConfiguration.uri.path,
      '/practice/2/20117/session',
    );
  });
}
