import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/app/app.dart';
import 'package:ai4asd/app/router.dart';
import 'package:ai4asd/content/mock/mock_content_repository.dart';
import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/core/audio/silent_audio_service.dart';
import 'package:ai4asd/core/clock.dart';
import 'package:ai4asd/core/eval/eval_store.dart';
import 'package:ai4asd/core/record/record_store.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/features/training/training_screen.dart';

import 'support/test_data.dart';

Future<InMemoryRecordStore> _pumpApp(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final store = InMemoryRecordStore();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        contentRepositoryProvider.overrideWithValue(MockContentRepository()),
        evalStoreProvider.overrideWithValue(InMemoryEvalStore()),
        recordStoreProvider.overrideWithValue(store),
        wordBankRepositoryProvider.overrideWithValue(
          const FakeWordBankRepository(),
        ),
        audioServiceProvider.overrideWithValue(SilentAudioService()),
        nowProvider.overrideWithValue(() => DateTime(2026, 12, 12, 9)),
      ],
      child: const Ai4asdApp(),
    ),
  );
  await tester.pumpAndSettle();
  // appRouter 是全局单例：上一个用例可能停在别的页面，强制回首页。
  appRouter.go('/');
  await tester.pumpAndSettle();
  return store;
}

void main() {
  testWidgets('今日计划 → 认一认 → 要哪个 → 听指令 → 结算页', (tester) async {
    final store = await _pumpApp(tester);

    // 首次使用：不勾任何词，直接开始。
    expect(find.text('第一次使用'), findsOneWidget);
    await tester.tap(find.text('开始今天的训练'));
    await tester.pumpAndSettle();

    expect(find.text('认一认'), findsOneWidget);
    expect(find.text('要哪个'), findsOneWidget);
    expect(find.text('听指令'), findsOneWidget);

    // 认一认：8 次「说对了」（默认 8 个新词）。
    await tester.tap(find.text('认一认'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 8; i++) {
      expect(find.text('说对了'), findsOneWidget);
      await tester.tap(find.text('说对了'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2300));
    }
    expect(find.text('认一认完成！'), findsOneWidget);
    expect(store.events.where((e) => e.taskType == 'say').length, 8);
    await tester.tap(find.text('返回今日计划'));
    await tester.pumpAndSettle();

    // 要哪个：计划已预选 3 样，直接开始 → 8 轮主动说出。
    await tester.tap(find.text('要哪个'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始'));
    await tester.pump();
    for (var i = 0; i < 8; i++) {
      expect(find.text('主动说出'), findsOneWidget);
      await tester.tap(find.text('主动说出'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1600));
    }
    expect(find.text('要哪个完成！'), findsOneWidget);
    expect(store.events.where((e) => e.taskType == 'mand').length, 8);
    await tester.tap(find.text('返回今日计划'));
    await tester.pumpAndSettle();

    // 听指令：未勾选已会词 → 词池为空，进入即完成。
    await tester.tap(find.text('听指令'));
    await tester.pumpAndSettle();
    expect(find.text('听指令完成！'), findsOneWidget);
    await tester.tap(find.text('返回今日计划'));
    await tester.pumpAndSettle();

    // 结算页：三个任务都打勾，不提供再来一轮。
    expect(find.text('今天完成啦！'), findsOneWidget);
    expect(find.textContaining('主动说出 8 次'), findsOneWidget);
    expect(find.text('再来一轮'), findsNothing);
  });

  testWidgets('认一认中途退出 → 今日计划显示进行中 → 从第 4 词续做', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.text('开始今天的训练'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('认一认'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('说对了'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2300));
    }

    // 返回今日计划。
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.textContaining('进行中 3/8'), findsOneWidget);

    // 再进入：从第 4 词开始。
    await tester.tap(find.text('认一认'));
    await tester.pumpAndSettle();
    expect(find.text('第 4/8 词'), findsOneWidget);
  });

  testWidgets('完成 → 重置今日计划 → 再完成一遍，记录不叠加', (tester) async {
    final store = await _pumpApp(tester);
    await tester.tap(find.text('开始今天的训练'));
    await tester.pumpAndSettle();

    Future<void> runSay() async {
      await tester.tap(find.text('认一认'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 8; i++) {
        expect(find.text('说对了'), findsOneWidget);
        await tester.tap(find.text('说对了'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 2300));
      }
      expect(find.text('认一认完成！'), findsOneWidget);
      await tester.tap(find.text('返回今日计划'));
      await tester.pumpAndSettle();
    }

    Future<void> runMand() async {
      await tester.tap(find.text('要哪个'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('开始'));
      await tester.pump();
      for (var i = 0; i < 8; i++) {
        expect(find.text('主动说出'), findsOneWidget);
        await tester.tap(find.text('主动说出'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1600));
      }
      expect(find.text('要哪个完成！'), findsOneWidget);
      await tester.tap(find.text('返回今日计划'));
      await tester.pumpAndSettle();
    }

    Future<void> runInstruction() async {
      await tester.tap(find.text('听指令'));
      await tester.pumpAndSettle();
      expect(find.text('听指令完成！'), findsOneWidget);
      await tester.tap(find.text('返回今日计划'));
      await tester.pumpAndSettle();
    }

    // 第一遍：做完三件事 → 结算页，今天落盘 8 + 8 条。
    await runSay();
    await runMand();
    await runInstruction();
    expect(find.text('今天完成啦！'), findsOneWidget);
    expect(store.events.where((e) => e.taskType == 'say').length, 8);
    expect(store.events.where((e) => e.taskType == 'mand').length, 8);

    // 结算页共用同一个 AppBar：从 ⋮ 重置。
    await tester.tap(find.byTooltip('更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重置今日计划'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认重置'));
    await tester.pumpAndSettle();

    expect(find.text('今日计划已重置'), findsOneWidget);
    expect(find.text('今天完成啦！'), findsNothing);
    expect(find.text('认一认'), findsOneWidget);
    expect(find.text('要哪个'), findsOneWidget);
    expect(find.text('听指令'), findsOneWidget);
    expect(store.events, isEmpty, reason: '今天的记录被清空');

    // 等 SnackBar 自动消失，避免遮挡后续点击。
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // 第二遍：同样的词、同样的流程再做一次。
    await runSay();
    await runMand();
    await runInstruction();
    expect(find.text('今天完成啦！'), findsOneWidget);
    expect(store.events.where((e) => e.taskType == 'say').length, 8);
    expect(store.events.where((e) => e.taskType == 'mand').length, 8);
    expect(store.events.length, 16, reason: '重做不翻倍');
  });
}
