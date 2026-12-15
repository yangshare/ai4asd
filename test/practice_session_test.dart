import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/app/router.dart';
import 'package:ai4asd/content/models/card_info.dart';
import 'package:ai4asd/content/models/word.dart';
import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/core/audio/audio_service.dart';
import 'package:ai4asd/core/audio/silent_audio_service.dart';
import 'package:ai4asd/core/clock.dart';
import 'package:ai4asd/core/eval/eval_store.dart';
import 'package:ai4asd/core/record/record_store.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/features/training/engine/round_engine.dart';

import 'support/fake_audio.dart';
import 'support/test_data.dart';

/// 补练会话测试容器：**故意不 override recordStoreProvider**，
/// 补练链路无记录依赖（规格 §6.3）——一旦误接记录层，本文件全部用例会崩。
Future<ProviderContainer> _pumpSession(
  WidgetTester tester, {
  String location = '/practice/food/sayWord',
  Map<String, Object> prefsValues = const {},
  AudioService? audio,
  WordBank? bank,
}) async {
  SharedPreferences.setMockInitialValues(prefsValues);
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    wordBankRepositoryProvider.overrideWithValue(
      bank == null
          ? const FakeWordBankRepository()
          : FixedWordBankRepository(bank),
    ),
    audioServiceProvider.overrideWithValue(audio ?? SilentAudioService()),
  ]);
  addTearDown(container.dispose);

  // 先定位再挂载：首帧直接进补练路由，不构建今日计划。
  appRouter.go(location);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(routerConfig: appRouter),
  ));
  await tester.pumpAndSettle();
  return container;
}

/// 从今日计划首屏（首次使用引导）进入：补练 → 食物 → 认一认 → 完成 4 题。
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

Future<void> _enterSayWordFromToday(WidgetTester tester) async {
  await tester.tap(find.byTooltip('补练'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('食物'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('认一认'));
  await tester.pumpAndSettle();
  await _finishSayWord(tester);
}

/// 6 词食物类：dragDrop 拆成 2 组（3 + 3）。
WordBank _sixWordFoodBank() => WordBank([
      WordCategory(categoryId: 'food', name: '食物', words: [
        for (var i = 0; i < 6; i++)
          Word(
            wordId: 'food_$i',
            name: '食$i',
            categoryId: 'food',
            image: 'assets/content/cards/food_$i.png',
            audio: 'assets/audio/words/food_$i.mp3',
          ),
      ]),
    ]);

/// 完成 4 个 sayWord 回合（food 类 4 个启用词）。
Future<void> _finishSayWord(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    expect(find.text('说对了'), findsOneWidget);
    await tester.tap(find.text('说对了'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));
  }
}

/// 完成一回合 dragDrop：按目标区顺序把对应拖卡拖到第 i 个目标区。
Future<void> _finishDragRound(
  WidgetTester tester,
  ProviderContainer container,
) async {
  final round = container.read(roundEngineProvider).currentRound!;
  for (var i = 0; i < round.destCards.length; i++) {
    final label = round.destCards[i].label;
    final gesture = await tester.startGesture(
      tester.getCenter(find.text(label).last),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.moveTo(
      tester.getCenter(find.byType(DragTarget<CardInfo>).at(i)),
    );
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
  }
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 1000));
}

/// 完成 [rounds] 个点选类回合：每回合点正确卡。
Future<void> _finishChoiceRounds(
  WidgetTester tester,
  ProviderContainer container,
  int rounds,
) async {
  for (var i = 0; i < rounds; i++) {
    final round = container.read(roundEngineProvider).currentRound!;
    final correctLabel =
        round.questionCards.firstWhere((c) => c.isCorrect).label;
    await tester.tap(find.text(correctLabel).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));
  }
}

void main() {
  testWidgets('进入 sayWord：引擎启动并渲染家长判定条', (tester) async {
    await _pumpSession(tester);

    expect(find.text('食物 · 认一认'), findsOneWidget);
    expect(find.text('第 1/4 题'), findsOneWidget);
    expect(find.text('这是什么？'), findsOneWidget);
    expect(find.text('说对了'), findsOneWidget);
    expect(find.text('提示后说对'), findsOneWidget);
    expect(find.text('没说'), findsOneWidget);
  });

  testWidgets('完成全部回合 → 结算页三个按钮', (tester) async {
    await _pumpSession(tester);
    await _finishSayWord(tester);

    expect(find.text('练完啦！'), findsOneWidget);
    expect(find.text('本次 4 题'), findsOneWidget);
    expect(find.text('一次都没错，太棒了！'), findsOneWidget);
    expect(find.text('再练一次'), findsOneWidget);
    expect(find.text('换个题型'), findsOneWidget);
    expect(find.text('返回类别'), findsOneWidget);
  });

  testWidgets('再练一次：同题型重新开始，回合数不变', (tester) async {
    await _pumpSession(tester);
    await _finishSayWord(tester);

    await tester.tap(find.text('再练一次'));
    await tester.pump();

    expect(find.text('练完啦！'), findsNothing);
    expect(find.text('第 1/4 题'), findsOneWidget);
    expect(find.text('说对了'), findsOneWidget);
  });

  testWidgets('换个题型：回到选择页并自动打开该类别弹层', (tester) async {
    await _pumpSession(tester);
    await _finishSayWord(tester);

    await tester.tap(find.text('换个题型'));
    await tester.pumpAndSettle();

    expect(find.text('食物 · 选一种练法'), findsOneWidget);
  });

  testWidgets('返回类别：回到选择页', (tester) async {
    await _pumpSession(tester);
    await _finishSayWord(tester);

    await tester.tap(find.text('返回类别'));
    await tester.pumpAndSettle();

    expect(find.text('选一类，陪孩子多练几轮'), findsOneWidget);
  });

  testWidgets('中途返回：停引擎（停音）并回选择页', (tester) async {
    final audio = FakeAudio();
    await _pumpSession(tester, audio: audio);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.text('选一类，陪孩子多练几轮'), findsOneWidget);
    expect(audio.stopQuestionCalls, greaterThanOrEqualTo(1));
  });

  testWidgets('类别可用词 < 2：提示并返回', (tester) async {
    await _pumpSession(
      tester,
      prefsValues: {
        'words.disabled': ['food_1', 'food_2', 'food_3'],
      },
    );

    expect(find.text('这个类别暂时没有足够的词'), findsOneWidget);
    await tester.tap(find.text('返回'));
    await tester.pumpAndSettle();
    expect(find.text('选一类，陪孩子多练几轮'), findsOneWidget);
  });

  testWidgets('非法题型：回退选择页', (tester) async {
    await _pumpSession(tester, location: '/practice/food/bogus');
    expect(find.text('选一类，陪孩子多练几轮'), findsOneWidget);
  });

  testWidgets('listenTap：题干音由引擎只播一次', (tester) async {
    final audio = FakeAudio();
    await _pumpSession(
      tester,
      location: '/practice/food/listenTap',
      audio: audio,
    );

    expect(audio.questions.length, 1);
    expect(audio.questions.single.single, startsWith('assets/audio/words/'));
  });

  testWidgets('dragDrop：4 词合成一组，图图配对目标区可渲染', (tester) async {
    await _pumpSession(tester, location: '/practice/food/dragDrop');

    expect(find.text('食物 · 拖一拖'), findsOneWidget);
    expect(find.text('第 1/1 题'), findsOneWidget);
    expect(find.byType(DragTarget<CardInfo>), findsNWidgets(4));
  });

  testWidgets('dragDrop：6 词 2 组跨回合不丢拖卡', (tester) async {
    final container = await _pumpSession(
      tester,
      location: '/practice/food/dragDrop',
      bank: _sixWordFoodBank(),
    );

    expect(find.text('第 1/2 题'), findsOneWidget);
    expect(find.byType(Draggable<CardInfo>), findsNWidgets(3));

    await _finishDragRound(tester, container);

    expect(find.text('第 2/2 题'), findsOneWidget);
    expect(find.byType(Draggable<CardInfo>), findsNWidgets(3));

    await _finishDragRound(tester, container);

    expect(find.text('练完啦！'), findsOneWidget);
    expect(find.text('本次 2 题'), findsOneWidget);
  });

  testWidgets('dragDrop：再练一次回到第 1 题，拖卡池重建', (tester) async {
    final container = await _pumpSession(
      tester,
      location: '/practice/food/dragDrop',
      bank: _sixWordFoodBank(),
    );

    await _finishDragRound(tester, container);
    await _finishDragRound(tester, container);
    expect(find.text('练完啦！'), findsOneWidget);

    await tester.tap(find.text('再练一次'));
    await tester.pump();

    expect(find.text('第 1/2 题'), findsOneWidget);
    expect(find.byType(Draggable<CardInfo>), findsNWidgets(3));
  });

  testWidgets('tapSelect：完成全部 4 回合进入结算', (tester) async {
    final container = await _pumpSession(
      tester,
      location: '/practice/food/tapSelect',
    );
    await _finishChoiceRounds(tester, container, 4);

    expect(find.text('练完啦！'), findsOneWidget);
    expect(find.text('本次 4 题'), findsOneWidget);
  });

  testWidgets('listenTap：完成全部 4 回合进入结算', (tester) async {
    final container = await _pumpSession(
      tester,
      location: '/practice/food/listenTap',
    );
    await _finishChoiceRounds(tester, container, 4);

    expect(find.text('练完啦！'), findsOneWidget);
    expect(find.text('本次 4 题'), findsOneWidget);
  });

  testWidgets('从今日页进入：返回类别回到补练页，再返回保留今日页', (tester) async {
    await _pumpFromToday(tester);
    await _enterSayWordFromToday(tester);

    await tester.tap(find.text('返回类别'));
    await tester.pumpAndSettle();
    expect(find.text('选一类，陪孩子多练几轮'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('第一次使用'), findsOneWidget);
  });

  testWidgets('从今日页进入：换个题型 pop 回补练页并重开弹层，保留今日页', (tester) async {
    await _pumpFromToday(tester);
    await _enterSayWordFromToday(tester);

    await tester.tap(find.text('换个题型'));
    await tester.pumpAndSettle();
    expect(find.text('食物 · 选一种练法'), findsOneWidget);
    expect(find.text('练完啦！'), findsNothing);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('第一次使用'), findsOneWidget);
  });
}
