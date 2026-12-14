import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/app/router.dart';
import 'package:ai4asd/content/models/card_info.dart';
import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/core/audio/audio_service.dart';
import 'package:ai4asd/core/audio/silent_audio_service.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';

import 'support/fake_audio.dart';
import 'support/test_data.dart';

/// 补练会话测试容器：**故意不 override recordStoreProvider**，
/// 补练链路无记录依赖（规格 §6.3）——一旦误接记录层，本文件全部用例会崩。
Future<ProviderContainer> _pumpSession(
  WidgetTester tester, {
  String location = '/practice/food/sayWord',
  Map<String, Object> prefsValues = const {},
  AudioService? audio,
}) async {
  SharedPreferences.setMockInitialValues(prefsValues);
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    wordBankRepositoryProvider.overrideWithValue(
      const FakeWordBankRepository(),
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

/// 完成 4 个 sayWord 回合（food 类 4 个启用词）。
Future<void> _finishSayWord(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    expect(find.text('说对了'), findsOneWidget);
    await tester.tap(find.text('说对了'));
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
}
