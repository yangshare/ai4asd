import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/app/router.dart';
import 'package:ai4asd/content/course_catalog_repository.dart';
import 'package:ai4asd/content/models/training_mode.dart';
import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/core/audio/silent_audio_service.dart';
import 'package:ai4asd/core/clock.dart';
import 'package:ai4asd/core/record/record_store.dart';
import 'package:ai4asd/core/speech/speech_judge.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/features/instruction/instruction_screen.dart';
import 'package:ai4asd/features/practice/practice_select_screen.dart';
import 'package:ai4asd/features/say/say_screen.dart';
import 'package:ai4asd/features/today/today_controller.dart';
import 'package:ai4asd/features/training/engine/answer_payload.dart';
import 'package:ai4asd/features/training/engine/judging.dart';
import 'package:ai4asd/features/training/engine/round_callbacks.dart';
import 'package:ai4asd/features/training/engine/round_engine.dart';
import 'package:ai4asd/features/training/templates/tap_select/tap_select_template.dart';
import 'package:ai4asd/features/training/widgets/verdict_badge.dart';

import 'support/test_data.dart';

String _topicFor(int domainId) => switch (domainId) {
      1 => '10101',
      2 => '20101',
      3 => '30101',
      6 => 'food',
      _ => 'food',
    };

/// 按模板映射领域并带配置进入会话页，词库用固定 4 词食物类。
Future<ProviderContainer> _pumpPracticeSession(
  WidgetTester tester,
  String templateKey,
) async {
  const domainByTemplate = {
    'tapSelect': 1,
    'dragDrop': 2,
    'sayWord': 3,
    'listenTap': 6,
  };
  final domainId = domainByTemplate[templateKey]!;
  final topic = _topicFor(domainId);
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    wordBankRepositoryProvider.overrideWithValue(const FakeWordBankRepository()),
    courseCatalogRepositoryProvider.overrideWithValue(
      const FakeCourseCatalogRepository(),
    ),
    audioServiceProvider.overrideWithValue(SilentAudioService()),
  ]);
  addTearDown(container.dispose);

  appRouter.go(
    '/practice/$domainId/$topic/session',
    extra: PracticeStartConfig(
      domainId: domainId,
      categoryId: topic,
      wordIds: const ['food_0', 'food_1', 'food_2', 'food_3'],
      mode: TrainingMode.general,
      cardCount: 3,
    ),
  );
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(routerConfig: appRouter),
  ));
  await tester.pumpAndSettle();
  return container;
}

/// 图标完整落在卡片矩形内（防止图标仍停在屏幕正中/别的卡上）。
void _expectIconInside(WidgetTester tester, Finder card, Finder icon) {
  final cardRect = tester.getRect(card);
  final iconRect = tester.getRect(icon);
  expect(cardRect.contains(iconRect.topLeft), isTrue);
  expect(cardRect.contains(iconRect.bottomRight), isTrue);
}

/// 把 [label] 的拖卡拖到对应目标区（目标区按 drop-zone-<label> 定位）。
Future<void> _dragToDropZone(WidgetTester tester, String label) async {
  final gesture = await tester.startGesture(
    tester.getCenter(find.text(label).last),
  );
  await tester.pump(const Duration(milliseconds: 100));
  await gesture.moveTo(
    tester.getCenter(find.byKey(ValueKey('drop-zone-$label'))),
  );
  await tester.pump();
  await gesture.up();
  await tester.pumpAndSettle();
}

/// 进入认一认任务页（今日计划首次引导后直接进入，ManualSpeechJudge 不自动判定）。
Future<ProviderContainer> _pumpSayScreen(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    recordStoreProvider.overrideWithValue(InMemoryRecordStore()),
    wordBankRepositoryProvider.overrideWithValue(const FakeWordBankRepository()),
    audioServiceProvider.overrideWithValue(SilentAudioService()),
    nowProvider.overrideWithValue(() => DateTime(2026, 12, 12, 9)),
    speechJudgeProvider.overrideWithValue(const ManualSpeechJudge()),
  ]);
  addTearDown(container.dispose);

  await container.read(todayProvider.future);
  await container.read(todayProvider.notifier).completeOnboarding({});

  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: const MaterialApp(home: SayScreen()),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  return container;
}

/// 模板级宿主：固定卡片顺序并回填生产判定结果，避免路由随机洗牌。
class _TapSelectHost extends StatefulWidget {
  const _TapSelectHost({required this.round});

  final TrainingRound round;

  @override
  State<_TapSelectHost> createState() => _TapSelectHostState();
}

class _TapSelectHostState extends State<_TapSelectHost> {
  VerdictKind? _verdict;
  late final _AnswerSubmitter _engine;

  @override
  void initState() {
    super.initState();
    _engine = _AnswerSubmitter(_onSubmit);
  }

  void _onSubmit(AnswerPayload payload) {
    final kind = judgeRound(widget.round, payload).kind;
    if (kind == VerdictKind.skipped) return;
    setState(() => _verdict = kind);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => const TapSelectTemplate().build(
            context,
            RoundTemplateArgs(
              round: widget.round,
              engine: _engine,
              toast: (_) {},
              verdict: _verdict,
            ),
          ),
        ),
      ),
    );
  }
}

class _AnswerSubmitter implements RoundEngineApi {
  _AnswerSubmitter(this.onSubmit);

  final void Function(AnswerPayload) onSubmit;

  @override
  void submitAnswer(AnswerPayload payload) => onSubmit(payload);

  @override
  void requestHint() {}
}

void main() {
  group('VerdictBadge', () {
    testWidgets('correct：显示绿色 ✓（size 120、IgnorePointer）', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: Center(child: VerdictBadge(kind: VerdictKind.correct)),
        ),
      ));

      final iconFinder = find.byIcon(Icons.check_circle);
      expect(iconFinder, findsOneWidget);
      final icon = tester.widget<Icon>(iconFinder);
      expect(icon.size, 120);
      expect(icon.color, const Color(0xAA4CAF50));
      expect(find.byIcon(Icons.cancel), findsNothing);
      final ignorePointer = tester.widget<IgnorePointer>(
        find.descendant(
          of: find.byType(VerdictBadge),
          matching: find.byType(IgnorePointer),
        ),
      );
      expect(ignorePointer.ignoring, isTrue);
    });

    testWidgets('incorrect：显示红色 ✗（size 120、IgnorePointer）', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: Center(child: VerdictBadge(kind: VerdictKind.incorrect)),
        ),
      ));

      final iconFinder = find.byIcon(Icons.cancel);
      expect(iconFinder, findsOneWidget);
      final icon = tester.widget<Icon>(iconFinder);
      expect(icon.size, 120);
      expect(icon.color, const Color(0x99E53935));
      expect(find.byIcon(Icons.check_circle), findsNothing);
      final ignorePointer = tester.widget<IgnorePointer>(
        find.descendant(
          of: find.byType(VerdictBadge),
          matching: find.byType(IgnorePointer),
        ),
      );
      expect(ignorePointer.ignoring, isTrue);
    });

    testWidgets('skipped：不渲染任何图标', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: Center(child: VerdictBadge(kind: VerdictKind.skipped)),
        ),
      ));

      expect(find.byType(Icon), findsNothing);
    });
  });

  group('找一找（tapSelect）', () {
    testWidgets('正确卡在第 1 张：✓ 锚定在第 1 张卡范围内', (tester) async {
      final round = TrainingRound.fromJson({
        'templateKey': 'tapSelect',
        'contentKey': 'practice',
        'questionString': '哪个是鸡蛋？',
        'questionCards': [
          {'label': '鸡蛋', 'isCorrect': true},
          {'label': '米饭'},
          {'label': '面条'},
        ],
        'answerString': '鸡蛋',
      });
      await tester.pumpWidget(_TapSelectHost(round: round));

      const firstKey = ValueKey('answer-card-鸡蛋');
      await tester.tap(find.byKey(firstKey));
      await tester.pump();

      final firstCard = find.byKey(firstKey);
      final check = find.descendant(
        of: firstCard,
        matching: find.byIcon(Icons.check_circle),
      );
      expect(check, findsOneWidget);
      expect(find.byIcon(Icons.cancel), findsNothing);
      for (final label in ['米饭', '面条']) {
        final other = find.byKey(ValueKey('answer-card-$label'));
        expect(
          find.descendant(of: other, matching: find.byIcon(Icons.check_circle)),
          findsNothing,
          reason: label,
        );
      }
      _expectIconInside(tester, firstCard, check);
    });

    testWidgets('点错：✗ 锚定在被点卡上，700ms 后消失', (tester) async {
      final container = await _pumpPracticeSession(tester, 'tapSelect');
      final round = container.read(roundEngineProvider).currentRound!;
      final wrong = round.questionCards.firstWhere((c) => !c.isCorrect).label;
      final wrongKey = ValueKey('answer-card-$wrong');

      await tester.tap(find.byKey(wrongKey));
      await tester.pump();

      expect(find.byIcon(Icons.check_circle), findsNothing);
      final cancel = find.descendant(
        of: find.byKey(wrongKey),
        matching: find.byIcon(Icons.cancel),
      );
      expect(cancel, findsOneWidget);
      _expectIconInside(tester, find.byKey(wrongKey), cancel);
      for (final card in round.questionCards.where((c) => c.label != wrong)) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey('answer-card-${card.label}')),
            matching: find.byIcon(Icons.cancel),
          ),
          findsNothing,
          reason: card.label,
        );
      }

      // 窗口结束前 1ms 仍可见（防"一出现就消失"的回归）。
      await tester.pump(
        RoundEngine.wrongFeedbackWindow - const Duration(milliseconds: 1),
      );
      expect(find.byIcon(Icons.cancel), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.byIcon(Icons.cancel), findsNothing);
    });

    testWidgets('点对：✓ 锚定在点对的卡上，900ms 后进入下一题', (tester) async {
      final container = await _pumpPracticeSession(tester, 'tapSelect');
      final round = container.read(roundEngineProvider).currentRound!;
      final correct = round.questionCards.firstWhere((c) => c.isCorrect).label;
      final correctKey = ValueKey('answer-card-$correct');

      await tester.tap(find.byKey(correctKey));
      await tester.pump();

      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.byIcon(Icons.cancel), findsNothing);
      final check = find.descendant(
        of: find.byKey(correctKey),
        matching: find.byIcon(Icons.check_circle),
      );
      expect(check, findsOneWidget);
      _expectIconInside(tester, find.byKey(correctKey), check);
      for (final card in round.questionCards.where((c) => c.label != correct)) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey('answer-card-${card.label}')),
            matching: find.byIcon(Icons.check_circle),
          ),
          findsNothing,
          reason: card.label,
        );
      }

      // 窗口结束前 1ms 仍可见（防"一出现就消失"的回归）。
      await tester.pump(
        RoundEngine.feedbackWindow - const Duration(milliseconds: 1),
      );
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.text('第 2/10 题'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(container.read(roundEngineProvider).roundIndex, 1);
    });

    testWidgets('反馈窗口内连点其他卡：图标不漂移', (tester) async {
      final container = await _pumpPracticeSession(tester, 'tapSelect');
      final round = container.read(roundEngineProvider).currentRound!;
      final wrong = round.questionCards.firstWhere((c) => !c.isCorrect).label;
      final other = round.questionCards.firstWhere((c) => c.label != wrong).label;
      final wrongKey = ValueKey('answer-card-$wrong');
      final otherKey = ValueKey('answer-card-$other');

      await tester.tap(find.byKey(wrongKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byKey(otherKey));
      await tester.pump();

      expect(
        find.descendant(
          of: find.byKey(wrongKey),
          matching: find.byIcon(Icons.cancel),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(otherKey),
          matching: find.byIcon(Icons.cancel),
        ),
        findsNothing,
      );
      expect(find.byIcon(Icons.check_circle), findsNothing);

      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byIcon(Icons.cancel), findsNothing);
    });

    testWidgets('回合切换后新回合无残留图标', (tester) async {
      final container = await _pumpPracticeSession(tester, 'tapSelect');
      final round = container.read(roundEngineProvider).currentRound!;
      final correct = round.questionCards.firstWhere((c) => c.isCorrect).label;

      await tester.tap(find.byKey(ValueKey('answer-card-$correct')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));

      expect(find.text('第 2/10 题'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(find.byIcon(Icons.cancel), findsNothing);
      expect(container.read(roundEngineProvider).roundIndex, 1);
    });
  });

  group('听一听（listenTap）', () {
    testWidgets('点错：✗ 锚定在被点卡上，700ms 后消失', (tester) async {
      final container = await _pumpPracticeSession(tester, 'listenTap');
      final round = container.read(roundEngineProvider).currentRound!;
      final wrong = round.questionCards.firstWhere((c) => !c.isCorrect).label;
      final wrongKey = ValueKey('listen-card-$wrong');

      await tester.tap(find.byKey(wrongKey));
      await tester.pump();

      expect(find.byIcon(Icons.check_circle), findsNothing);
      final cancel = find.descendant(
        of: find.byKey(wrongKey),
        matching: find.byIcon(Icons.cancel),
      );
      expect(cancel, findsOneWidget);
      _expectIconInside(tester, find.byKey(wrongKey), cancel);
      for (final card in round.questionCards.where((c) => c.label != wrong)) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey('listen-card-${card.label}')),
            matching: find.byIcon(Icons.cancel),
          ),
          findsNothing,
          reason: card.label,
        );
      }

      // 窗口结束前 1ms 仍可见（防"一出现就消失"的回归）。
      await tester.pump(
        RoundEngine.wrongFeedbackWindow - const Duration(milliseconds: 1),
      );
      expect(find.byIcon(Icons.cancel), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.byIcon(Icons.cancel), findsNothing);
    });

    testWidgets('点对：✓ 锚定在点对的卡上，900ms 后进入下一题', (tester) async {
      final container = await _pumpPracticeSession(tester, 'listenTap');
      final round = container.read(roundEngineProvider).currentRound!;
      final correct = round.questionCards.firstWhere((c) => c.isCorrect).label;
      final correctKey = ValueKey('listen-card-$correct');

      await tester.tap(find.byKey(correctKey));
      await tester.pump();

      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.byIcon(Icons.cancel), findsNothing);
      final check = find.descendant(
        of: find.byKey(correctKey),
        matching: find.byIcon(Icons.check_circle),
      );
      expect(check, findsOneWidget);
      _expectIconInside(tester, find.byKey(correctKey), check);
      for (final card in round.questionCards.where((c) => c.label != correct)) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey('listen-card-${card.label}')),
            matching: find.byIcon(Icons.check_circle),
          ),
          findsNothing,
          reason: card.label,
        );
      }

      // 窗口结束前 1ms 仍可见（防"一出现就消失"的回归）。
      await tester.pump(
        RoundEngine.feedbackWindow - const Duration(milliseconds: 1),
      );
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.text('第 2/10 题'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(container.read(roundEngineProvider).roundIndex, 1);
    });
  });

  group('认一认（sayWord）', () {
    testWidgets('说对了/提示后说对：✓ 锚定在图卡上，900ms 后进入下一题', (tester) async {
      final container = await _pumpPracticeSession(tester, 'sayWord');
      const cardKey = ValueKey('say-word-card');

      await tester.tap(find.text('说对了'));
      await tester.pump();

      expect(find.byIcon(Icons.cancel), findsNothing);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      final check = find.descendant(
        of: find.byKey(cardKey),
        matching: find.byIcon(Icons.check_circle),
      );
      expect(check, findsOneWidget);
      _expectIconInside(tester, find.byKey(cardKey), check);

      // 窗口结束前 1ms 仍可见（防"一出现就消失"的回归）。
      await tester.pump(
        RoundEngine.feedbackWindow - const Duration(milliseconds: 1),
      );
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.text('第 2/10 题'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsNothing);

      // 「提示后说对」同样判 correct。
      await tester.tap(find.text('提示后说对'));
      await tester.pump();
      expect(
        find.descendant(
          of: find.byKey(cardKey),
          matching: find.byIcon(Icons.check_circle),
        ),
        findsOneWidget,
      );
      await tester.pump(const Duration(milliseconds: 900));
      expect(find.text('第 3/10 题'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(container.read(roundEngineProvider).roundIndex, 2);
    });

    testWidgets('没说：不显示图标并直接进入下一题', (tester) async {
      final container = await _pumpPracticeSession(tester, 'sayWord');

      await tester.tap(find.text('没说'));
      await tester.pump();

      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(find.byIcon(Icons.cancel), findsNothing);
      expect(find.text('第 2/10 题'), findsOneWidget);
      expect(container.read(roundEngineProvider).roundIndex, 1);
      expect(container.read(roundEngineProvider).lastVerdict, isNull);
    });
  });

  group('认一认任务页回归', () {
    testWidgets('判定后不出现 ✓/✗ 锚定图标', (tester) async {
      final container = await _pumpSayScreen(tester);

      await tester.tap(find.text('说对了'));
      await tester.pump();

      expect(
        container.read(roundEngineProvider).lastVerdict,
        VerdictKind.correct,
      );
      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(find.byIcon(Icons.cancel), findsNothing);
    });
  });

  group('拖一拖（dragDrop）', () {
    testWidgets('配齐后每个已配对目标区各有一个 ✓', (tester) async {
      final container = await _pumpPracticeSession(tester, 'dragDrop');
      final round = container.read(roundEngineProvider).currentRound!;
      final labels = round.destCards.map((c) => c.label).toList();

      await _dragToDropZone(tester, labels.first);
      expect(find.byIcon(Icons.check_circle), findsNothing,
          reason: '未配齐不显示图标');

      for (final label in labels.skip(1)) {
        await _dragToDropZone(tester, label);
      }

      expect(find.byIcon(Icons.cancel), findsNothing);
      expect(find.byIcon(Icons.check_circle), findsNWidgets(labels.length));
      for (final label in labels) {
        final zone = find.byKey(ValueKey('drop-zone-$label'));
        final check = find.descendant(
          of: zone,
          matching: find.byIcon(Icons.check_circle),
        );
        expect(check, findsOneWidget, reason: label);
        _expectIconInside(tester, zone, check);
      }

      await tester.pump(const Duration(milliseconds: 900));
      expect(find.text('练完啦！'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsNothing);
    });
  });

  group('听指令页回归', () {
    testWidgets('作答后不出现 ✓/✗ 锚定图标', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = PrefsService(await SharedPreferences.getInstance());
      final container = ProviderContainer(overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        recordStoreProvider.overrideWithValue(InMemoryRecordStore()),
        wordBankRepositoryProvider
            .overrideWithValue(const FakeWordBankRepository()),
        audioServiceProvider.overrideWithValue(SilentAudioService()),
        nowProvider.overrideWithValue(() => DateTime(2026, 12, 12, 9)),
      ]);
      addTearDown(container.dispose);

      // 全部勾为已会：听指令词池非空，首回合为一步 tapSelect。
      await container.read(todayProvider.future);
      await container.read(todayProvider.notifier).completeOnboarding(
            {for (final w in testWordBank().words) w.wordId},
          );

      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: InstructionScreen()),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final today = container.read(todayProvider).value!;
      final id = today.instructionItemIds.first;
      final target = today.bank.byId(id)!.name;
      await tester.tap(find.text(target).first);
      await tester.pump();

      expect(
        container.read(roundEngineProvider).lastVerdict,
        VerdictKind.correct,
      );
      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(find.byIcon(Icons.cancel), findsNothing);
    });
  });
}
