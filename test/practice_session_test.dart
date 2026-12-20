import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/app/router.dart';
import 'package:ai4asd/content/course_catalog_repository.dart';
import 'package:ai4asd/content/models/card_info.dart';
import 'package:ai4asd/content/models/practice_course.dart';
import 'package:ai4asd/content/models/training_mode.dart';
import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/content/models/word.dart';
import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/core/audio/audio_service.dart';
import 'package:ai4asd/core/audio/silent_audio_service.dart';
import 'package:ai4asd/core/clock.dart';
import 'package:ai4asd/core/eval/eval_store.dart';
import 'package:ai4asd/core/record/record_store.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/features/practice/practice_scaffold.dart';
import 'package:ai4asd/features/practice/practice_select_screen.dart';
import 'package:ai4asd/features/training/engine/round_engine.dart';

import 'support/fake_audio.dart';
import 'support/test_data.dart';

const List<String> _allFoodIds = ['food_0', 'food_1', 'food_2', 'food_3'];
const List<String> _sixFoodIds = [
  'food_0',
  'food_1',
  'food_2',
  'food_3',
  'food_4',
  'food_5',
];

/// 练习会话测试容器：**故意不 override recordStoreProvider**，
/// 练习链路无记录依赖——一旦误接记录层，本文件大多数用例会崩。
Future<ProviderContainer> _pumpSession(
  WidgetTester tester, {
  required String location,
  PracticeStartConfig? start,
  Map<String, Object> prefsValues = const {},
  AudioService? audio,
  WordBank? bank,
  CourseCatalogRepository catalogRepository =
      const FakeCourseCatalogRepository(),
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
    courseCatalogRepositoryProvider.overrideWithValue(catalogRepository),
    audioServiceProvider.overrideWithValue(audio ?? SilentAudioService()),
  ]);
  addTearDown(container.dispose);

  // 先定位再挂载：首帧直接进练习路由，不构建今日计划。
  appRouter.go(location, extra: start);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(routerConfig: appRouter),
  ));
  await tester.pumpAndSettle();
  return container;
}

/// 测试夹具的领域主题：1/2/3 走 fake 课程，6 仍走词库类别 food。
String _topic(int domainId) => switch (domainId) {
      1 => '10101',
      2 => '20101',
      3 => '30101',
      6 => 'food',
      _ => 'food',
    };

/// 构造 [PracticeStartConfig] 的小助手：默认认知训练课程 10101 / 泛化 4 词 / 3 张。
PracticeStartConfig _start({
  int domainId = 1,
  String? categoryId,
  List<String> wordIds = _allFoodIds,
  TrainingMode mode = TrainingMode.general,
  int cardCount = 3,
}) =>
    PracticeStartConfig(
      domainId: domainId,
      categoryId: categoryId ?? _topic(domainId),
      wordIds: wordIds,
      mode: mode,
      cardCount: cardCount,
    );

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

/// 完成 [rounds] 个认一认回合：每回合点「说对了」。
Future<void> _finishSayWord(WidgetTester tester, {int rounds = 10}) async {
  for (var i = 0; i < rounds; i++) {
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

Finder _checkIn(String wordId) => find.descendant(
      of: find.byKey(ValueKey('select-word-$wordId')),
      matching: find.byIcon(Icons.check),
    );

/// 逻辑题池：默认 2 道 logicChoice 题（contentKey 唯一）。
List<TrainingRound> _logicChoiceRounds({
  String courseId = '20117',
  int count = 2,
}) =>
    [
      for (var i = 1; i <= count; i++)
        TrainingRound.fromJson({
          'templateKey': 'logicChoice',
          'contentKey': '$courseId-0$i',
          'questionString': '哪个不是水果？',
          'questionAudio': 'assets/audio/courses/logic_x.mp3',
          'questionCards': [
            {'label': '苹果', 'url': 'a.png', 'isCorrect': true},
            {'label': '汽车', 'url': 'b.png'},
            {'label': '香蕉', 'url': 'c.png'},
          ],
        }),
    ];

/// 逻辑课程目录：领域 2 单门课 + 题池（[rounds] 为 null 时题池缺省）。
CourseCatalog _logicCatalog({
  String courseId = '20117',
  String name = '找不一类',
  String template = 'logicChoice',
  List<TrainingRound>? rounds,
}) =>
    CourseCatalog(
      coursesByDomain: {
        2: [
          PracticeCourse(
            courseId: courseId,
            domainId: 2,
            name: name,
            icon: 'assets/content/cards/fruit_0.png',
            wordIds: const [],
            template: template,
          ),
        ],
      },
      words: const {},
      logicRounds: {
        courseId: ?rounds,
      },
    );

void main() {
  testWidgets('泛化 tapSelect：顶栏 + 10 题', (tester) async {
    final container = await _pumpSession(
      tester,
      location: '/practice/1/10101/session',
      start: _start(),
    );

    expect(find.text('蔬菜 · 找一找'), findsOneWidget);
    expect(find.textContaining('泛化：'), findsOneWidget);
    expect(find.text('第 1/10 题'), findsOneWidget);
    expect(
      container.read(roundEngineProvider).session!.rounds.length,
      10,
    );
    expect(find.byKey(const ValueKey('card-count-3')), findsOneWidget);
  });

  testWidgets('泛化 sayWord：顶栏「泛化：这是什么？」且模板不重复题干', (tester) async {
    await _pumpSession(
      tester,
      location: '/practice/3/30101/session',
      start: _start(domainId: 3),
    );

    expect(find.text('泛化：这是什么？'), findsOneWidget);
    expect(find.text('这是什么？'), findsNothing);
    expect(find.text('说对了'), findsOneWidget);
  });

  testWidgets('教学(初) 示范卡：先卡后题，1500ms', (tester) async {
    await _pumpSession(
      tester,
      location: '/practice/1/10101/session',
      start: _start(wordIds: const ['food_0'], mode: TrainingMode.teachEasy),
    );

    expect(find.byKey(const ValueKey('teach-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('answer-card-饼干')), findsNothing);
    expect(find.text('教学：哪个是饼干？'), findsOneWidget);
    expect(find.text('第 1/10 题'), findsOneWidget);

    await tester.pump(PracticeScaffold.teachCardDuration);

    expect(find.byKey(const ValueKey('teach-card')), findsNothing);
    expect(find.byKey(const ValueKey('answer-card-饼干')), findsOneWidget);
  });

  testWidgets('教学(初) 示范卡期间点击不提交答案', (tester) async {
    final container = await _pumpSession(
      tester,
      location: '/practice/1/10101/session',
      start: _start(wordIds: const ['food_0'], mode: TrainingMode.teachEasy),
    );

    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey('teach-card'))),
    );
    await tester.pump();

    final state = container.read(roundEngineProvider);
    expect(state.lastVerdict, isNull);
    expect(state.answerLocked, isFalse);
    expect(state.roundIndex, 0);
    expect(find.byKey(const ValueKey('answer-card-饼干')), findsNothing);

    await tester.pump(PracticeScaffold.teachCardDuration);
    expect(find.byKey(const ValueKey('answer-card-饼干')), findsOneWidget);
  });

  testWidgets('教学(高) 直接出题', (tester) async {
    await _pumpSession(
      tester,
      location: '/practice/1/10101/session',
      start: _start(wordIds: const ['food_0'], mode: TrainingMode.teachHard),
    );

    expect(find.byKey(const ValueKey('teach-card')), findsNothing);
    expect(find.byKey(const ValueKey('answer-card-饼干')), findsOneWidget);
    expect(find.text('教学：哪个是饼干？'), findsOneWidget);
  });

  testWidgets('卡片数切换：2张 当前题不动、下一题起 2 张', (tester) async {
    final container = await _pumpSession(
      tester,
      location: '/practice/1/10101/session',
      start: _start(),
    );

    final state0 = container.read(roundEngineProvider);
    final currentBefore = state0.currentRound!;
    expect(currentBefore.questionCards.length, 3);

    await tester.tap(find.byKey(const ValueKey('card-count-2')));
    await tester.pump();

    final state1 = container.read(roundEngineProvider);
    expect(state1.cardCount, 2);
    expect(identical(state1.currentRound, currentBefore), isTrue);
    expect(state1.session!.rounds[1].questionCards.length, 2);

    final correctLabel =
        state1.currentRound!.questionCards.firstWhere((c) => c.isCorrect).label;
    await tester.tap(find.byKey(ValueKey('answer-card-$correctLabel')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));

    final state2 = container.read(roundEngineProvider);
    expect(state2.roundIndex, 1);
    expect(state2.currentRound!.questionCards.length, 2);
    expect(
      state2.currentRound!.questionCards.where((c) => c.isCorrect).length,
      1,
    );
  });

  testWidgets('认一认不显示卡片数切换', (tester) async {
    await _pumpSession(
      tester,
      location: '/practice/3/30101/session',
      start: _start(domainId: 3),
    );

    expect(find.byKey(const ValueKey('card-count-2')), findsNothing);
  });

  testWidgets('sayWord 完成 10 回合 → 结算三按钮', (tester) async {
    await _pumpSession(
      tester,
      location: '/practice/3/30101/session',
      start: _start(domainId: 3),
    );

    await _finishSayWord(tester);

    expect(find.text('练完啦！'), findsOneWidget);
    expect(find.text('本次 10 题'), findsOneWidget);
    expect(find.text('一次都没错，太棒了！'), findsOneWidget);
    expect(find.text('再练一次'), findsOneWidget);
    expect(find.text('换内容'), findsOneWidget);
    expect(find.text('返回练习'), findsOneWidget);
  });

  testWidgets('tapSelect / listenTap 完成 10 回合 → 结算', (tester) async {
    final tapContainer = await _pumpSession(
      tester,
      location: '/practice/1/10101/session',
      start: _start(),
    );
    await _finishChoiceRounds(tester, tapContainer, 10);
    expect(find.text('练完啦！'), findsOneWidget);
    expect(find.text('本次 10 题'), findsOneWidget);

    // 卸载旧树后再挂载新容器，避免同路由模板复用上一会话的页面 State。
    await tester.pumpWidget(const SizedBox.shrink());
    final listenContainer = await _pumpSession(
      tester,
      location: '/practice/6/food/session',
      start: _start(domainId: 6),
    );
    await _finishChoiceRounds(tester, listenContainer, 10);
    expect(find.text('练完啦！'), findsOneWidget);
    expect(find.text('本次 10 题'), findsOneWidget);
  });

  testWidgets('dragDrop：6 词 2 组跨回合不丢拖卡', (tester) async {
    final container = await _pumpSession(
      tester,
      location: '/practice/2/20101/session',
      start: _start(domainId: 2, wordIds: _sixFoodIds),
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

  testWidgets('dragDrop 教学：单字 1 回合 1 对', (tester) async {
    await _pumpSession(
      tester,
      location: '/practice/2/20101/session',
      start: _start(
        domainId: 2,
        wordIds: const ['food_1'],
        mode: TrainingMode.teachEasy,
      ),
    );

    expect(find.text('第 1/1 题'), findsOneWidget);
    expect(find.byType(DragTarget<CardInfo>), findsOneWidget);
    expect(find.byType(Draggable<CardInfo>), findsOneWidget);
  });

  testWidgets('再练一次：从头开始、沿用当前卡片数、错误清零', (tester) async {
    final container = await _pumpSession(
      tester,
      location: '/practice/1/10101/session',
      start: _start(),
    );

    await tester.tap(find.byKey(const ValueKey('card-count-2')));
    await tester.pump();
    await _finishChoiceRounds(tester, container, 10);
    expect(find.text('练完啦！'), findsOneWidget);

    await tester.tap(find.text('再练一次'));
    await tester.pump();

    final state = container.read(roundEngineProvider);
    expect(find.text('第 1/10 题'), findsOneWidget);
    expect(state.cardCount, 2);
    expect(state.roundIndex, 0);
    expect(state.totalMistakes, 0);
    expect(state.currentRound!.questionCards.length, 2);
  });

  testWidgets('换内容 → 选词页；返回练习 → 首页', (tester) async {
    await _pumpSession(
      tester,
      location: '/practice/3/30101/session',
      start: _start(domainId: 3),
    );
    await _finishSayWord(tester);
    expect(find.text('练完啦！'), findsOneWidget);

    await tester.tap(find.text('换内容'));
    await tester.pumpAndSettle();
    expect(find.text('请选择训练内容'), findsOneWidget);

    await _pumpSession(
      tester,
      location: '/practice/3/30101/session',
      start: _start(domainId: 3),
    );
    await _finishSayWord(tester);
    expect(find.text('练完啦！'), findsOneWidget);

    await tester.tap(find.text('返回练习'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('practice-domain-tab-1')),
      findsOneWidget,
    );
  });

  testWidgets('会话左上返回 → 练习首页并停引擎', (tester) async {
    final audio = FakeAudio();
    await _pumpSession(
      tester,
      location: '/practice/1/10101/session',
      start: _start(),
      audio: audio,
    );

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('practice-domain-tab-1')),
      findsOneWidget,
    );
    expect(audio.stopQuestionCalls, greaterThanOrEqualTo(1));
  });

  testWidgets('齿轮 → 回选词页（状态保留）', (tester) async {
    await _pumpSession(tester, location: '/practice/1/10101');

    await tester.tap(find.byKey(const ValueKey('select-word-food_2')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('select-word-food_3')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('select-start')));
    await tester.pumpAndSettle();

    expect(find.text('第 1/10 题'), findsOneWidget);
    expect(find.textContaining('泛化：'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('practice-reselect')));
    await tester.pumpAndSettle();

    expect(find.text('请选择训练内容'), findsOneWidget);
    expect(_checkIn('food_2'), findsNothing);
    expect(_checkIn('food_3'), findsNothing);
    expect(_checkIn('food_0'), findsOneWidget);
    expect(_checkIn('food_1'), findsOneWidget);
  });

  testWidgets('选内容页改选后开始 → 回合只含所选词', (tester) async {
    final container = await _pumpSession(tester, location: '/practice/1/10101');

    Set<String> contentKeys() => container
        .read(roundEngineProvider)
        .session!
        .rounds
        .map((r) => r.contentKey)
        .toSet();

    // 首次按默认全选（4 词泛化）开始。
    await tester.tap(find.byKey(const ValueKey('select-start')));
    await tester.pumpAndSettle();
    expect(find.text('第 1/10 题'), findsOneWidget);
    expect(contentKeys(), {'food_0', 'food_1', 'food_2', 'food_3'});

    // 齿轮回选词页（同一引擎 exitSession 后再开始），改选只留 food_0 / food_1。
    await tester.tap(find.byKey(const ValueKey('practice-reselect')));
    await tester.pumpAndSettle();
    expect(find.text('请选择训练内容'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('select-word-food_2')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('select-word-food_3')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('select-start')));
    await tester.pumpAndSettle();

    expect(find.text('第 1/10 题'), findsOneWidget);
    expect(contentKeys(), {'food_0', 'food_1'});

    // 再次回选词页切教学模式(初) → 新会话用教学展示与单字回合。
    await tester.tap(find.byKey(const ValueKey('practice-reselect')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('select-mode-teachEasy')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('select-start')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('teach-card')), findsOneWidget);
    expect(find.text('教学：哪个是饼干？'), findsOneWidget);
    expect(find.text('第 1/10 题'), findsOneWidget);
    final rounds = container.read(roundEngineProvider).session!.rounds;
    expect(rounds.length, 10);
    expect(rounds.every((r) => r.contentKey == 'food_0'), isTrue);

    await tester.pump(PracticeScaffold.teachCardDuration);
    expect(find.byKey(const ValueKey('answer-card-饼干')), findsOneWidget);
  });

  testWidgets('教学模式开始 → 示范卡 + 10 题同一词', (tester) async {
    final container = await _pumpSession(tester, location: '/practice/1/10101');

    await tester.tap(find.byKey(const ValueKey('select-mode-teachEasy')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('select-start')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('teach-card')), findsOneWidget);
    expect(find.text('第 1/10 题'), findsOneWidget);
    expect(find.text('教学：哪个是饼干？'), findsOneWidget);

    await tester.pump(PracticeScaffold.teachCardDuration);

    expect(find.byKey(const ValueKey('answer-card-饼干')), findsOneWidget);
    final rounds = container.read(roundEngineProvider).session!.rounds;
    expect(rounds.every((r) => r.contentKey == 'food_0'), isTrue);
  });

  testWidgets('失效配置回退选词页', (tester) async {
    // 泛化只选 1 个词：不合法，回退选词页。
    await _pumpSession(
      tester,
      location: '/practice/1/10101/session',
      start: _start(wordIds: const ['food_0']),
    );
    expect(find.text('请选择训练内容'), findsOneWidget);

    // 所选词被停用后类别可用词不足 2：提示词不足。
    await _pumpSession(
      tester,
      location: '/practice/1/10101/session',
      start: _start(wordIds: const ['food_0', 'food_1']),
      prefsValues: const {
        'words.disabled': ['food_1', 'food_2', 'food_3'],
      },
    );
    expect(find.text('这个类别暂时没有足够的词'), findsOneWidget);

    // 缺 extra：回退选词页。
    await _pumpSession(tester, location: '/practice/1/10101/session');
    expect(find.text('请选择训练内容'), findsOneWidget);

    // 非法领域：回退首页（默认 tab 1）。
    await _pumpSession(
      tester,
      location: '/practice/99/food/session',
      start: _start(domainId: 99),
    );
    expect(
      find.byKey(const ValueKey('practice-domain-tab-1')),
      findsOneWidget,
    );
  });

  testWidgets('从今日页进入：tooltip 练习 → 首页 → 蔬菜 → 开始 → 完成 10 题', (tester) async {
    final container = await _pumpFromToday(tester);

    await tester.tap(find.byTooltip('练习'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('蔬菜'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('select-start')));
    await tester.pumpAndSettle();

    expect(find.text('第 1/10 题'), findsOneWidget);

    await _finishChoiceRounds(tester, container, 10);

    expect(find.text('练完啦！'), findsOneWidget);
    expect(find.text('本次 10 题'), findsOneWidget);
  });

  testWidgets('领域 3 课程 sayWord：顶栏显示课程名与练法', (tester) async {
    await _pumpSession(
      tester,
      location: '/practice/3/30101/session',
      start: _start(domainId: 3),
    );

    expect(find.text('食物 · 认一认'), findsOneWidget);
    expect(find.text('说对了'), findsOneWidget);
  });

  testWidgets('领域 2 课程 dragDrop：顶栏显示课程名与练法', (tester) async {
    await _pumpSession(
      tester,
      location: '/practice/2/20101/session',
      start: _start(domainId: 2, wordIds: const ['food_0', 'food_1']),
    );

    expect(find.text('衣物 · 拖一拖'), findsOneWidget);
    expect(find.byType(DragTarget<CardInfo>), findsNWidgets(2));
  });

  testWidgets('缺 extra 回退到课程选内容页', (tester) async {
    await _pumpSession(tester, location: '/practice/1/10101/session');

    expect(find.text('请选择训练内容'), findsOneWidget);
    expect(find.byKey(const ValueKey('select-word-food_0')), findsOneWidget);
  });

  testWidgets('4 词课程切 4 张：下一题 4 张互不重复且正确卡唯一', (tester) async {
    final container = await _pumpSession(
      tester,
      location: '/practice/1/10101/session',
      start: _start(),
    );

    await tester.tap(find.byKey(const ValueKey('card-count-4')));
    await tester.pump();

    final next = container.read(roundEngineProvider).session!.rounds[1];
    expect(next.questionCards.length, 4);
    expect(next.questionCards.map((c) => c.label).toSet().length, 4);
    expect(next.questionCards.where((c) => c.isCorrect).length, 1);
  });

  testWidgets('领域 2 逻辑课程：无 extra 直达会话、无模式前缀、结算无换内容', (tester) async {
    final container = await _pumpSession(
      tester,
      location: '/practice/2/20117/session',
      catalogRepository: FixedCourseCatalogRepository(
        _logicCatalog(rounds: _logicChoiceRounds()),
      ),
    );

    expect(find.text('找不一类 · 选一选'), findsOneWidget);
    expect(find.text('哪个不是水果？'), findsOneWidget);
    expect(find.textContaining('泛化：'), findsNothing);
    expect(find.text('第 1/2 题'), findsOneWidget);
    expect(find.byKey(const ValueKey('card-count-2')), findsNothing);

    await _finishChoiceRounds(tester, container, 2);

    expect(find.text('练完啦！'), findsOneWidget);
    expect(find.text('再练一次'), findsOneWidget);
    expect(find.text('换内容'), findsNothing);
    expect(find.text('返回练习'), findsOneWidget);
  });

  testWidgets('领域 2 逻辑会话：深链直达时齿轮回练习首页（不落选内容页）', (tester) async {
    await _pumpSession(
      tester,
      location: '/practice/2/20117/session',
      catalogRepository: FixedCourseCatalogRepository(
        _logicCatalog(rounds: _logicChoiceRounds()),
      ),
    );

    expect(find.text('找不一类 · 选一选'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('practice-reselect')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('practice-domain-tab-2')), findsOneWidget);
    expect(find.text('找不一类'), findsOneWidget);
    expect(find.text('请选择训练内容'), findsNothing);
  });

  testWidgets('领域 2 未知课程深链 → 内容准备中，返回回练习首页', (tester) async {
    await _pumpSession(tester, location: '/practice/2/29999/session');

    expect(find.text('内容准备中'), findsOneWidget);
    expect(find.text('返回'), findsOneWidget);

    await tester.tap(find.text('返回'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('practice-domain-tab-2')), findsOneWidget);
  });

  testWidgets('领域 2 模板非法或题池为空 → 内容准备中', (tester) async {
    await _pumpSession(
      tester,
      location: '/practice/2/20117/session',
      catalogRepository: FixedCourseCatalogRepository(
        _logicCatalog(
          template: 'unknownTemplate',
          rounds: _logicChoiceRounds(),
        ),
      ),
    );
    expect(find.text('内容准备中'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await _pumpSession(
      tester,
      location: '/practice/2/20117/session',
      catalogRepository: FixedCourseCatalogRepository(_logicCatalog()),
    );
    expect(find.text('内容准备中'), findsOneWidget);
  });

  testWidgets('课程词条含未知 id 且仅 1 个可解析：词不足', (tester) async {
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
    await _pumpSession(
      tester,
      location: '/practice/1/10101',
      catalogRepository: const FixedCourseCatalogRepository(catalog),
    );
    expect(find.text('这个类别暂时没有足够的词'), findsOneWidget);
  });
}
