import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';
import 'package:ai4asd/features/training/engine/answer_payload.dart';
import 'package:ai4asd/features/training/engine/round_callbacks.dart';
import 'package:ai4asd/features/training/templates/say_word/say_word_template.dart';

class _FakeEngine implements RoundEngineApi {
  final List<AnswerPayload> submitted = [];
  int hints = 0;

  @override
  void submitAnswer(AnswerPayload payload) => submitted.add(payload);

  @override
  void requestHint() => hints++;
}

TrainingRound _round() => TrainingRound.fromJson(const {
      'templateKey': 'sayWord',
      'contentKey': 'say',
      'questionString': '这是什么？',
      'questionCards': [
        {'label': '饼干', 'url': null, 'isCorrect': true},
      ],
      'wordId': 'food_binggan',
    });

Future<void> _pump(
  WidgetTester tester,
  _FakeEngine engine, {
  VoidCallback? onHint,
  bool showQuestion = true,
}) async {
  final template = SayWordTemplate(onHint: onHint, showQuestion: showQuestion);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => template.build(
          context,
          RoundTemplateArgs(
            round: _round(),
            engine: engine,
            toast: (_) {},
          ),
        ),
      ),
    ),
  ));
}

void main() {
  testWidgets('三个判定按钮分别提交 P/E/F', (tester) async {
    final engine = _FakeEngine();
    await _pump(tester, engine);

    await tester.tap(find.text('说对了'));
    await tester.pump();
    expect((engine.submitted.single as PromptAnswer).level, PromptLevel.p);

    await tester.pump(const Duration(milliseconds: 400));
    engine.submitted.clear();
    await tester.tap(find.text('提示后说对'));
    await tester.pump();
    expect((engine.submitted.single as PromptAnswer).level, PromptLevel.e);

    await tester.pump(const Duration(milliseconds: 400));
    engine.submitted.clear();
    await tester.tap(find.text('没说'));
    await tester.pump();
    expect((engine.submitted.single as PromptAnswer).level, PromptLevel.f);
  });

  testWidgets('给提示：requestHint + onHint 各一次', (tester) async {
    final engine = _FakeEngine();
    var hintCalls = 0;
    await _pump(tester, engine, onHint: () => hintCalls++);

    await tester.tap(find.text('给提示'));
    await tester.pump();
    expect(engine.hints, 1);
    expect(hintCalls, 1);
  });

  testWidgets('300ms 内连点同一判定只提交一次', (tester) async {
    final engine = _FakeEngine();
    await _pump(tester, engine);

    await tester.tap(find.text('说对了'));
    await tester.tap(find.text('说对了'));
    await tester.pump();
    expect(engine.submitted.length, 1);
  });

  testWidgets('showQuestion: false 隐藏题干，判定条仍在', (tester) async {
    final engine = _FakeEngine();
    await _pump(tester, engine, showQuestion: false);

    expect(find.text('这是什么？'), findsNothing);
    expect(find.text('说对了'), findsOneWidget);
  });
}
