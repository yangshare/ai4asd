import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/clock.dart';
import 'package:ai4asd/core/eval/eval_store.dart';
import 'package:ai4asd/core/record/mastery_evaluator.dart';
import 'package:ai4asd/core/record/record_store.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/core/storage/storage_keys.dart';
import 'package:ai4asd/features/today/today_controller.dart';
import 'package:ai4asd/features/today/today_screen.dart';

import 'support/test_data.dart';

Future<ProviderContainer> _pumpToday(
  WidgetTester tester, {
  InMemoryRecordStore? store,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(
    overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      evalStoreProvider.overrideWithValue(InMemoryEvalStore()),
      recordStoreProvider.overrideWithValue(store ?? InMemoryRecordStore()),
      wordBankRepositoryProvider.overrideWithValue(
        const FakeWordBankRepository(),
      ),
      nowProvider.overrideWithValue(() => DateTime(2026, 12, 12, 9)),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: TodayScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets('首次使用显示引导，勾选后进入今日计划', (tester) async {
    final container = await _pumpToday(tester);

    expect(find.text('第一次使用'), findsOneWidget);
    expect(find.text('饼干'), findsOneWidget);

    await tester.tap(find.text('饼干'));
    await tester.tap(find.text('开始今天的训练'));
    await tester.pumpAndSettle();

    expect(find.text('第一次使用'), findsNothing);
    expect(find.text('认一认'), findsOneWidget);
    expect(find.text('要哪个'), findsOneWidget);
    expect(find.text('听指令'), findsOneWidget);
    expect(find.textContaining('第 1 天'), findsOneWidget);
    expect(find.byIcon(Icons.insights), findsOneWidget);
    expect(
      container.read(todayProvider).value!.wordStatus['food_0'],
      WordStatus.mastered,
    );
  });

  testWidgets('中途退出后卡片显示进行中', (tester) async {
    final container = await _pumpToday(tester);
    await tester.tap(find.text('开始今天的训练'));
    await tester.pumpAndSettle();

    await container.read(todayProvider.notifier).advanceSay();
    await tester.pumpAndSettle();

    expect(find.textContaining('进行中 1/'), findsOneWidget);
  });

  testWidgets('三件事完成 → 今日完成页', (tester) async {
    final container = await _pumpToday(tester);
    await tester.tap(find.text('开始今天的训练'));
    await tester.pumpAndSettle();

    final total = container.read(todayProvider).value!.sayWordCount;
    for (var i = 0; i < total; i++) {
      await container.read(todayProvider.notifier).advanceSay();
    }
    await container.read(todayProvider.notifier).completeMand();
    await container.read(todayProvider.notifier).completeInstruction();
    await tester.pumpAndSettle();

    expect(find.text('今天完成啦！'), findsOneWidget);
    expect(find.text('明天见。'), findsOneWidget);
    expect(find.text('再来一轮'), findsNothing);
  });

  testWidgets('窄屏 360x640：今日计划不溢出', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await _pumpToday(tester);
    await tester.tap(find.text('开始今天的训练'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('认一认'), findsOneWidget);
    expect(find.text('要哪个'), findsOneWidget);
    // 第三张卡在 360x640 下位于首屏折叠线以下（ListView 懒构建），
    // 默认 finder 跳过视口外子项；这里把 offstage 一并计入。
    expect(find.text('听指令', skipOffstage: false), findsOneWidget);
  });

  testWidgets('宽屏 800x600：右侧图标贴卡片右缘', (tester) async {
    await _pumpToday(tester);
    await tester.tap(find.text('开始今天的训练'));
    await tester.pumpAndSettle();

    // 图标与卡片右缘的间距应为 Card margin 4 + padding 20 = 24；
    // 标题用 Flexible + Spacer 时两者 flex 平分剩余宽度，标题未用尽的
    // 份额不会回流给 Spacer，宽屏下图标会明显偏左。
    final card = find.byType(Card).first;
    final icon = find.byIcon(Icons.play_circle_fill).first;
    final gap = tester.getTopRight(card).dx - tester.getTopRight(icon).dx;
    expect(gap, lessThanOrEqualTo(25));
  });

  testWidgets('完成页 ⋮ → 确认重置 → 回到任务卡视图并提示已重置', (tester) async {
    final container = await _pumpToday(tester);
    await tester.tap(find.text('开始今天的训练'));
    await tester.pumpAndSettle();

    final total = container.read(todayProvider).value!.sayWordCount;
    for (var i = 0; i < total; i++) {
      await container.read(todayProvider.notifier).advanceSay();
    }
    await container.read(todayProvider.notifier).completeMand();
    await container.read(todayProvider.notifier).completeInstruction();
    await tester.pumpAndSettle();
    expect(find.text('今天完成啦！'), findsOneWidget);

    await tester.tap(find.byTooltip('更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重置今日计划'));
    await tester.pumpAndSettle();
    expect(find.text('重置今日计划？'), findsOneWidget);

    await tester.tap(find.text('确认重置'));
    await tester.pumpAndSettle();

    expect(find.text('今日计划已重置'), findsOneWidget);
    expect(find.text('今天完成啦！'), findsNothing);
    expect(find.text('认一认'), findsOneWidget);
    expect(find.text('要哪个'), findsOneWidget);
    final state = container.read(todayProvider).value!;
    expect(state.say.cursor, 0);
    expect(state.say.done, isFalse);
    expect(state.mand.done, isFalse);
  });

  testWidgets('重置确认框点取消：状态不变，仍停在完成页', (tester) async {
    final container = await _pumpToday(tester);
    await tester.tap(find.text('开始今天的训练'));
    await tester.pumpAndSettle();

    final total = container.read(todayProvider).value!.sayWordCount;
    for (var i = 0; i < total; i++) {
      await container.read(todayProvider.notifier).advanceSay();
    }
    await container.read(todayProvider.notifier).completeMand();
    await container.read(todayProvider.notifier).completeInstruction();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重置今日计划'));
    await tester.pumpAndSettle();
    expect(find.text('重置今日计划？'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(find.text('重置今日计划？'), findsNothing);
    expect(find.text('今日计划已重置'), findsNothing);
    expect(find.text('今天完成啦！'), findsOneWidget);
    final state = container.read(todayProvider).value!;
    expect(state.say.done, isTrue);
    expect(state.mand.done, isTrue);
  });

  testWidgets('首次引导不显示 ⋮ 菜单（无计划时无处重置）', (tester) async {
    await _pumpToday(tester);

    expect(find.text('第一次使用'), findsOneWidget);
    expect(find.byTooltip('更多'), findsNothing);
  });

  testWidgets('勾选页按类别分组：这类都会 / 清空本类', (tester) async {
    final container = await _pumpToday(tester);

    expect(find.text('食物'), findsOneWidget);
    expect(find.text('水果'), findsOneWidget);
    expect(find.text('这类都会'), findsNWidgets(8));
    expect(find.text('清空本类'), findsNWidgets(8));

    // 先勾一个别类词（水果/苹果），随后清空食物类不应影响它。
    await tester.tap(find.text('苹果'));
    await tester.pump();

    // 第 1 个「这类都会」= 食物类 4 词；此时选中应为 4 + 1 = 5。
    await tester.tap(find.text('这类都会').first);
    await tester.pump();
    final selectedChips =
        find.byWidgetPredicate((w) => w is FilterChip && w.selected);
    expect(selectedChips, findsNWidgets(5));

    // 第 1 个「清空本类」= 只清食物类：若它是 no-op 或误清全部，此处即失败。
    await tester.tap(find.text('清空本类').first);
    await tester.pump();
    expect(selectedChips, findsOneWidget);
    expect(
      tester.widget<FilterChip>(selectedChips).label,
      isA<Text>().having((t) => t.data, 'data', '苹果'),
    );

    await tester.tap(find.text('开始今天的训练'));
    await tester.pumpAndSettle();

    final seeded = container
        .read(sharedPrefsProvider)
        .getStringList(StorageKeys.seedMasteredWords);
    expect(seeded.toSet(), {testWordBank().ofCategory('fruit').first.wordId});
  });

  testWidgets('听指令卡片显示进行中 N/M', (tester) async {
    final container = await _pumpToday(tester);
    // 只勾食物类 4 词 → 听指令词池 4 个 → 5 条上限取 4。
    await tester.tap(find.text('这类都会').first);
    await tester.pump();
    await tester.tap(find.text('开始今天的训练'));
    await tester.pumpAndSettle();

    await container.read(todayProvider.notifier).advanceInstruction();
    await tester.pumpAndSettle();

    expect(find.textContaining('进行中 1/'), findsOneWidget);
  });
}
