import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/features/training/engine/answer_payload.dart';
import 'package:ai4asd/features/training/engine/judging.dart';
import 'package:ai4asd/features/training/engine/round_callbacks.dart';
import 'package:ai4asd/features/training/templates/logic_choice/logic_choice_template.dart';
import 'package:ai4asd/features/training/templates/logic_match/logic_match_template.dart';
import 'package:ai4asd/features/training/widgets/verdict_badge.dart';

class _FakeEngine implements RoundEngineApi {
  final List<AnswerPayload> answers = [];
  @override
  void submitAnswer(AnswerPayload payload) => answers.add(payload);
  @override
  void requestHint() {}
}

Future<void> _pumpTemplate(
  WidgetTester tester,
  RoundTemplate template,
  RoundTemplateArgs args,
) async {
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (ctx) => Scaffold(body: template.build(ctx, args)),
    ),
  ));
  await tester.pump();
}

TrainingRound _matchRound() => TrainingRound.fromJson({
      'templateKey': 'logicMatch',
      'contentKey': '20101-01',
      'questionString': '哪一张和它一样？',
      'promptCards': [
        {'label': '手套', 'url': 'assets/content/cards/cloth_shoutao.png'},
      ],
      'questionCards': [
        {
          'label': '手套',
          'url': 'assets/content/cards/cloth_shoutao.png',
          'isCorrect': true,
        },
        {'label': '帽子', 'url': 'assets/content/cards/cloth_maozi.png'},
        {'label': '袜子', 'url': 'assets/content/cards/cloth_wazi.png'},
      ],
      'answerType': 'stringEqual',
    });

TrainingRound _fourOptionRound() => TrainingRound.fromJson({
      'templateKey': 'logicMatch',
      'contentKey': '20101-01',
      'questionString': '哪一张和它一样？',
      'promptCards': [
        {'label': '手套', 'url': 'assets/content/cards/cloth_shoutao.png'},
      ],
      'questionCards': [
        {
          'label': '手套',
          'url': 'assets/content/cards/cloth_shoutao.png',
          'isCorrect': true,
        },
        {'label': '帽子', 'url': 'assets/content/cards/cloth_maozi.png'},
        {'label': '袜子', 'url': 'assets/content/cards/cloth_wazi.png'},
        {'label': '鞋子', 'url': 'assets/content/cards/cloth_xiezi.png'},
      ],
      'answerType': 'stringEqual',
    });

TrainingRound _choiceRound({
  String? promptStyle,
  List<Map<String, dynamic>>? promptCards,
  int optionCount = 2,
}) => TrainingRound.fromJson({
      'templateKey': 'logicChoice',
      'contentKey': '20117-01',
      'questionString': '哪个不是水果？',
      'promptStyle': ?promptStyle,
      'promptCards': promptCards ??
          [
            {'label': '苹果', 'url': 'assets/content/cards/fruit_pingguo.png'},
          ],
      'questionCards': [
        {
          'label': '香蕉',
          'url': 'assets/content/cards/fruit_xiangjiao.png',
          'isCorrect': true,
        },
        {'label': '汽车', 'url': 'assets/content/cards/vehicle_qiche.png'},
        if (optionCount >= 3)
          {'label': '帽子', 'url': 'assets/content/cards/cloth_maozi.png'},
        if (optionCount >= 4)
          {'label': '袜子', 'url': 'assets/content/cards/cloth_wazi.png'},
      ],
    });

void _useViewSize(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pumpTemplateWithTopBar(
  WidgetTester tester,
  RoundTemplate template,
  RoundTemplateArgs args,
) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Column(
        children: [
          const SizedBox(height: 58),
          Expanded(child: Builder(builder: (ctx) => template.build(ctx, args))),
        ],
      ),
    ),
  ));
  await tester.pump();
}

void main() {
  group('logicMatch 配一配', () {
    testWidgets('渲染提示卡与选项，点正确选项提交 TapAnswer(correct)', (tester) async {
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicMatchTemplate(),
        RoundTemplateArgs(round: _matchRound(), engine: engine, toast: (_) {}),
      );
      expect(find.byKey(const ValueKey('logic-option-手套')), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-option-帽子')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('logic-option-手套')));
      expect(engine.answers, hasLength(1));
      final tap = engine.answers.single as TapAnswer;
      expect(tap.card.label, '手套');
      expect(tap.card.isCorrect, isTrue);
    });

    testWidgets('点错选项提交 TapAnswer(incorrect)；hintVisible 高亮正确项', (tester) async {
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicMatchTemplate(),
        RoundTemplateArgs(
          round: _matchRound(),
          engine: engine,
          toast: (_) {},
          hintVisible: true,
        ),
      );
      expect(find.byKey(const ValueKey('logic-option-hint-手套')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('logic-option-帽子')));
      expect((engine.answers.single as TapAnswer).card.label, '帽子');
      expect((engine.answers.single as TapAnswer).card.isCorrect, isFalse);
    });

    testWidgets('4 张选项在 845×480 与 800×600 视口下不溢出且可点选', (tester) async {
      for (final size in const [Size(845, 480), Size(800, 600)]) {
        _useViewSize(tester, size);
        final engine = _FakeEngine();
        await _pumpTemplate(
          tester,
          const LogicMatchTemplate(),
          RoundTemplateArgs(
            round: _fourOptionRound(),
            engine: engine,
            toast: (_) {},
          ),
        );
        expect(tester.takeException(), isNull, reason: 'viewport $size 无溢出');
        expect(find.byKey(const ValueKey('logic-option-鞋子')), findsOneWidget);
        // 几何断言：提示卡与全部选项都在视口内，且提示卡不与选项纵向重叠。
        final promptRect =
            tester.getRect(find.byKey(const ValueKey('logic-prompt-card')));
        final optionRects = [
          for (final label in ['手套', '帽子', '袜子', '鞋子'])
            tester.getRect(find.byKey(ValueKey('logic-option-$label'))),
        ];
        final viewport = Offset.zero & size;
        expect(viewport.contains(promptRect.topLeft), isTrue);
        expect(viewport.contains(promptRect.bottomRight - const Offset(0.01, 0.01)),
            isTrue);
        for (final r in optionRects) {
          expect(viewport.contains(r.topLeft), isTrue, reason: '$r 在视口内');
          expect(
              viewport.contains(r.bottomRight - const Offset(0.01, 0.01)),
              isTrue,
              reason: '$r 在视口内');
          expect(r.top, greaterThanOrEqualTo(promptRect.bottom),
              reason: '选项不与提示卡重叠');
        }
        await tester.tap(find.byKey(const ValueKey('logic-option-手套')));
        expect((engine.answers.single as TapAnswer).card.label, '手套');
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('模拟 58 高顶栏后 3/4 张选项在 845×480 下不溢出', (tester) async {
      _useViewSize(tester, const Size(845, 480));
      for (final round in [_matchRound(), _fourOptionRound()]) {
        final engine = _FakeEngine();
        await _pumpTemplateWithTopBar(
          tester,
          const LogicMatchTemplate(),
          RoundTemplateArgs(
            round: round,
            engine: engine,
            toast: (_) {},
            hintVisible: true,
          ),
        );
        expect(tester.takeException(), isNull, reason: '${round.questionCards.length} 张选项无溢出');
        expect(find.byKey(const ValueKey('logic-option-hint-手套')), findsOneWidget);
        final promptRect =
            tester.getRect(find.byKey(const ValueKey('logic-prompt-card')));
        for (final card in round.questionCards) {
          final r = tester
              .getRect(find.byKey(ValueKey('logic-option-${card.label}')));
          expect(r.bottom, lessThanOrEqualTo(480), reason: '选项在视口内');
          expect(r.right, lessThanOrEqualTo(845), reason: '选项在视口内');
          expect(r.top, greaterThanOrEqualTo(promptRect.bottom),
              reason: '选项不与提示卡重叠');
        }
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  });

  group('logicChoice 选一选', () {
    testWidgets('渲染 promptCards 与选项，点选项提交 TapAnswer', (tester) async {
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicChoiceTemplate(),
        RoundTemplateArgs(round: _choiceRound(), engine: engine, toast: (_) {}),
      );
      expect(find.byKey(const ValueKey('logic-prompt-苹果')), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const ValueKey('logic-prompt-苹果'))),
        const Size(200, 200),
      );
      expect(find.byKey(const ValueKey('logic-option-香蕉')), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-option-汽车')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('logic-option-香蕉')));
      expect(engine.answers, hasLength(1));
      final tap = engine.answers.single as TapAnswer;
      expect(tap.card.label, '香蕉');
      expect(tap.card.isCorrect, isTrue);
    });

    testWidgets('promptStyle=pattern 末尾显示「?」占位', (tester) async {
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicChoiceTemplate(),
        RoundTemplateArgs(
          round: _choiceRound(
            promptStyle: 'pattern',
            promptCards: [
              {'label': '苹果', 'url': 'assets/content/cards/fruit_pingguo.png'},
              {'label': '香蕉', 'url': 'assets/content/cards/fruit_xiangjiao.png'},
            ],
          ),
          engine: engine,
          toast: (_) {},
        ),
      );
      expect(find.byKey(const ValueKey('logic-prompt-苹果')), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-prompt-香蕉')), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const ValueKey('logic-prompt-苹果'))),
        const Size(120, 120),
      );
      expect(
        find.byKey(const ValueKey('logic-pattern-placeholder')),
        findsOneWidget,
      );
      expect(
        tester.getSize(
            find.byKey(const ValueKey('logic-pattern-placeholder'))),
        const Size(120, 120),
      );
      expect(find.text('?'), findsOneWidget);
    });

    testWidgets('hintVisible 高亮正确选项 + verdict 锚定', (tester) async {
      final round = _choiceRound();
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicChoiceTemplate(),
        RoundTemplateArgs(
          round: round,
          engine: engine,
          toast: (_) {},
          hintVisible: true,
        ),
      );
      expect(find.byKey(const ValueKey('logic-option-hint-香蕉')), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-option-香蕉')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('logic-option-香蕉')));
      expect((engine.answers.single as TapAnswer).card.label, '香蕉');

      await _pumpTemplate(
        tester,
        const LogicChoiceTemplate(),
        RoundTemplateArgs(
          round: round,
          engine: engine,
          toast: (_) {},
          verdict: VerdictKind.correct,
        ),
      );
      expect(find.byType(VerdictBadge), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('logic-option-香蕉')),
          matching: find.byType(VerdictBadge),
        ),
        findsOneWidget,
      );
    });

    testWidgets('4 张选项在 845×480（含顶栏）与 800×600 视口下不溢出且不重叠', (tester) async {
      final twoPrompts = [
        {'label': '苹果', 'url': 'assets/content/cards/fruit_pingguo.png'},
        {'label': '香蕉', 'url': 'assets/content/cards/fruit_xiangjiao.png'},
      ];
      final scenarios = <({Size size, bool topBar, String style})>[
        (size: const Size(845, 480), topBar: true, style: 'single'),
        (size: const Size(845, 480), topBar: true, style: 'pattern'),
        (size: const Size(800, 600), topBar: false, style: 'single'),
        (size: const Size(800, 600), topBar: false, style: 'pattern'),
      ];
      for (final s in scenarios) {
        _useViewSize(tester, s.size);
        final engine = _FakeEngine();
        final round = s.style == 'single'
            ? _choiceRound(optionCount: 4)
            : _choiceRound(
                promptStyle: s.style,
                promptCards: twoPrompts,
                optionCount: 4,
              );
        final args = RoundTemplateArgs(
          round: round,
          engine: engine,
          toast: (_) {},
        );
        if (s.topBar) {
          await _pumpTemplateWithTopBar(
              tester, const LogicChoiceTemplate(), args);
        } else {
          await _pumpTemplate(tester, const LogicChoiceTemplate(), args);
        }
        expect(tester.takeException(), isNull,
            reason: '${s.size} ${s.style} 无溢出');
        final promptRects = s.style == 'single'
            ? [tester.getRect(find.byKey(const ValueKey('logic-prompt-苹果')))]
            : [
                tester.getRect(find.byKey(const ValueKey('logic-prompt-苹果'))),
                tester.getRect(find.byKey(const ValueKey('logic-prompt-香蕉'))),
                tester
                    .getRect(find.byKey(const ValueKey('logic-pattern-placeholder'))),
              ];
        final promoBottom = promptRects
            .map((r) => r.bottom)
            .reduce((a, b) => a > b ? a : b);
        final viewport = Offset.zero & s.size;
        for (final r in promptRects) {
          expect(viewport.contains(r.topLeft), isTrue,
              reason: '${s.size} ${s.style} 提示区在视口内');
          expect(
              viewport.contains(r.bottomRight - const Offset(0.01, 0.01)),
              isTrue,
              reason: '${s.size} ${s.style} 提示区在视口内');
        }
        for (final label in ['香蕉', '汽车', '帽子', '袜子']) {
          final r = tester.getRect(find.byKey(ValueKey('logic-option-$label')));
          expect(viewport.contains(r.topLeft), isTrue,
              reason: '${s.size} ${s.style} $label 在视口内');
          expect(
              viewport.contains(r.bottomRight - const Offset(0.01, 0.01)),
              isTrue,
              reason: '${s.size} ${s.style} $label 在视口内');
          expect(r.top, greaterThanOrEqualTo(promoBottom),
              reason: '${s.size} ${s.style} $label 不与提示区重叠');
        }
        await tester.tap(find.byKey(const ValueKey('logic-option-香蕉')));
        expect((engine.answers.single as TapAnswer).card.label, '香蕉');
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  });
}
