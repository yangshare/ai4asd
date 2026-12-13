import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/clock.dart';
import 'package:ai4asd/core/record/record_store.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/features/mand/mand_controller.dart';
import 'package:ai4asd/features/mand/mand_screen.dart';
import 'package:ai4asd/features/today/today_controller.dart';

import 'support/test_data.dart';

Future<ProviderContainer> _pumpMand(
  WidgetTester tester, {
  required InMemoryRecordStore store,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    recordStoreProvider.overrideWithValue(store),
    wordBankRepositoryProvider.overrideWithValue(const FakeWordBankRepository()),
    nowProvider.overrideWithValue(() => DateTime(2026, 12, 12, 9)),
  ]);
  addTearDown(container.dispose);

  await container.read(todayProvider.future);
  await container.read(todayProvider.notifier).completeOnboarding({});

  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: const MaterialApp(home: MandScreen()),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  return container;
}

void main() {
  testWidgets('选 2~3 样强化物 → 5 秒等待 → 主动说出记 P', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpMand(tester, store: store);

    // 计划预选 3 样，可直接开始。
    expect(find.text('要哪个'), findsWidgets);
    await tester.tap(find.text('开始'));
    await tester.pump();

    expect(find.text('别急着给，等他开口'), findsOneWidget);
    await tester.tap(find.text('主动说出'));
    await tester.pump();
    expect(find.text('马上给他！'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1600));
    expect(container.read(todayProvider).value!.mandLog.length, 1);
    expect(store.events.single.taskType, 'mand');
    expect(store.events.single.promptLevel.code, 'P');
  });

  testWidgets('判定后的反馈期仍显示本轮轮次，不提前跳到下一轮', (tester) async {
    final store = InMemoryRecordStore();
    await _pumpMand(tester, store: store);
    await tester.tap(find.text('开始'));
    await tester.pump();

    expect(find.text('第 1/8 轮'), findsOneWidget);
    await tester.tap(find.text('主动说出'));
    await tester.pump();

    // 反馈期「马上给他！」仍属于第 1 轮，轮次不应提前显示 2/8。
    expect(find.text('马上给他！'), findsOneWidget);
    expect(find.text('第 1/8 轮'), findsOneWidget);
    expect(find.text('第 2/8 轮'), findsNothing);
  });

  testWidgets('第 8 轮判定后的反馈期显示 8/8，不出现 9/8', (tester) async {
    final store = InMemoryRecordStore();
    await _pumpMand(tester, store: store);
    await tester.tap(find.text('开始'));
    await tester.pump();

    for (var i = 0; i < 8; i++) {
      await tester.tap(find.text('主动说出'));
      await tester.pump();
      if (i < 7) await tester.pump(const Duration(milliseconds: 1600));
    }

    // 第 8 轮判定后的 1.5 秒反馈窗口内：轮次上限就是 8/8。
    expect(find.text('第 8/8 轮'), findsOneWidget);
    expect(find.text('第 9/8 轮'), findsNothing);

    await tester.pump(const Duration(milliseconds: 1600));
    expect(find.text('要哪个完成！'), findsOneWidget);
  });

  testWidgets('中途退出后按日志续做，跳过 setup', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpMand(tester, store: store);
    await tester.tap(find.text('开始'));
    await tester.pump();

    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('主动说出'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1600));
    }
    expect(container.read(todayProvider).value!.mandLog.length, 3);

    // 重新进入（模拟退出后返回）：直接进入第 4 轮，不再出现 setup。
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: MandScreen()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('第 4/8 轮'), findsOneWidget);
    expect(find.text('开始'), findsNothing);
  });

  testWidgets('轮次页卡片内容在页面上水平居中', (tester) async {
    final store = InMemoryRecordStore();
    await _pumpMand(tester, store: store);
    await tester.tap(find.text('开始'));
    await tester.pump();

    final pageCenterX = tester.view.physicalSize.width /
        tester.view.devicePixelRatio /
        2;
    expect(
      tester.getRect(find.textContaining('强化物：')).center.dx,
      pageCenterX,
    );
    expect(
      tester.getRect(find.text('别急着给，等他开口')).center.dx,
      pageCenterX,
    );
  });

  testWidgets('矮窗口下轮次页内容可滚动，不溢出', (tester) async {
    // 桌面端窗口被拉矮后的典型尺寸：固定倒计时区会挤压底部按钮行。
    tester.view.physicalSize = const Size(640, 320);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final store = InMemoryRecordStore();
    await _pumpMand(tester, store: store);
    await tester.tap(find.text('开始'));
    await tester.pump();

    expect(find.text('别急着给，等他开口'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('5 秒没说出 → 提示建议出现', (tester) async {
    final store = InMemoryRecordStore();
    await _pumpMand(tester, store: store);
    await tester.tap(find.text('开始'));
    await tester.pump();

    await tester.pump(const Duration(seconds: 6));
    expect(find.textContaining('手势指一下'), findsOneWidget);
  });

  testWidgets('5 分钟到点自动结束（停在提示不判定也不无限延长）', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpMand(tester, store: store);
    await tester.tap(find.text('开始'));
    await tester.pump();
    expect(container.read(mandProvider).phase, MandPhase.waiting);

    await tester.pump(const Duration(minutes: 5));

    expect(container.read(mandProvider).phase, MandPhase.finished);
    expect(container.read(todayProvider).value!.mand.done, isTrue);
    // 计时结束不产生判定事件。
    expect(store.events, isEmpty);
    expect(find.text('要哪个完成！'), findsOneWidget);
  });

  testWidgets('续做时重新起算 5 分钟，到点结束', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpMand(tester, store: store);
    await tester.tap(find.text('开始'));
    await tester.pump();
    await tester.tap(find.text('主动说出'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1600));
    expect(container.read(todayProvider).value!.mandLog.length, 1);

    // 重新进入（带历史日志续做）。
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: MandScreen()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('第 2/8 轮'), findsOneWidget);

    await tester.pump(const Duration(minutes: 5));

    expect(container.read(mandProvider).phase, MandPhase.finished);
    expect(container.read(todayProvider).value!.mand.done, isTrue);
    expect(find.text('要哪个完成！'), findsOneWidget);
  });

  testWidgets('中途离开不后台结算：6 分钟后仍未完成', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpMand(tester, store: store);
    await tester.tap(find.text('开始'));
    await tester.pump();
    // 先判 1 轮（才 1/8），然后直接卸载页面（模拟系统返回/路由替换）。
    await tester.tap(find.text('主动说出'));
    await tester.pump();
    expect(container.read(todayProvider).value!.mandLog.length, 1);
    expect(store.events.length, 1);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pump(const Duration(minutes: 6));

    // 离开页面 = 会话终止：后台计时器不得把任务静默标成完成。
    expect(container.read(todayProvider).value!.mand.done, isFalse);
    expect(container.read(mandProvider).phase, isNot(MandPhase.finished));
    expect(store.events.length, 1);
  });

  testWidgets('8 轮后完成；跳过顺延不计失败', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpMand(tester, store: store);
    await tester.tap(find.text('开始'));
    await tester.pump();

    for (var i = 0; i < 8; i++) {
      await tester.tap(find.text('主动说出'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1600));
    }
    expect(find.text('要哪个完成！'), findsOneWidget);
    expect(container.read(todayProvider).value!.mand.done, isTrue);

    // 另一容器验证跳过。
    final store2 = InMemoryRecordStore();
    final container2 = await _pumpMand(tester, store: store2);
    await tester.tap(find.text('跳过顺延'));
    await tester.pump();
    expect(container2.read(todayProvider).value!.mand.skipped, isTrue);
  });
}
