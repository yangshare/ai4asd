import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/features/training/engine/answer_payload.dart';
import 'package:ai4asd/features/training/engine/round_callbacks.dart';
import 'package:ai4asd/features/training/templates/logic_match/logic_match_template.dart';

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
  });
}
