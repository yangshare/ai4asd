import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/features/training/engine/answer_guard.dart';
import 'package:ai4asd/features/training/engine/answer_payload.dart';
import 'package:ai4asd/features/training/engine/round_callbacks.dart';
import 'package:ai4asd/features/training/templates/sequence_tap/sequence_tap_template.dart';

class _FakeEngine implements RoundEngineApi {
  final List<AnswerPayload> submitted = [];

  @override
  void submitAnswer(AnswerPayload payload) => submitted.add(payload);

  @override
  void requestHint() {}
}

TrainingRound _round() => TrainingRound.fromJson(const {
      'templateKey': 'sequenceTap',
      'contentKey': 'instruction',
      'questionString': '先拿球，再给妈妈',
      'answerType': 'sequence',
      'answerSequence': ['球', '妈妈'],
      'questionCards': [
        {'label': '球', 'isCorrect': true},
        {'label': '苹果'},
        {'label': '杯子'},
        {'label': '妈妈'},
      ],
      'cardOrder': ['球', '苹果', '杯子', '妈妈'],
    });

Future<void> _pump(
  WidgetTester tester,
  _FakeEngine engine, {
  bool hintVisible = false,
}) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => const SequenceTapTemplate().build(
          context,
          RoundTemplateArgs(
            round: _round(),
            engine: engine,
            guard: AnswerGuard(),
            toast: (_) {},
            hintVisible: hintVisible,
          ),
        ),
      ),
    ),
  ));
}

void main() {
  // 缺图时卡面走 PlaceholderImage（显示标签首字）：单字词「球」会出现两个
  // 同名 Text（占位图 30 号 + 卡面标签 20 号），两者都在同一张卡的
  // GestureDetector 内，取第一个即可（同 instruction_screen_test 的 _tapCard）。
  final ball = find.text('球').first;

  testWidgets('点物品再点妈妈：提交 [物品, 妈妈]，选择清空', (tester) async {
    final engine = _FakeEngine();
    await _pump(tester, engine);

    await tester.tap(ball);
    await tester.pump();
    expect(find.text('拿起来了'), findsOneWidget);
    expect(engine.submitted, isEmpty);

    await tester.tap(find.text('妈妈'));
    await tester.pump();

    final answer = engine.submitted.single as SequenceAnswer;
    expect(answer.orderedLabels, ['球', '妈妈']);
    expect(find.text('拿起来了'), findsNothing);
  });

  testWidgets('先点妈妈：提交单元素序列（引擎判错）', (tester) async {
    final engine = _FakeEngine();
    await _pump(tester, engine);

    await tester.tap(find.text('妈妈'));
    await tester.pump();

    final answer = engine.submitted.single as SequenceAnswer;
    expect(answer.orderedLabels, ['妈妈']);
  });

  testWidgets('选错物品再点妈妈：提交错误序列', (tester) async {
    final engine = _FakeEngine();
    await _pump(tester, engine);

    await tester.tap(find.text('苹果'));
    await tester.pump();
    await tester.tap(find.text('妈妈'));
    await tester.pump();

    final answer = engine.submitted.single as SequenceAnswer;
    expect(answer.orderedLabels, ['苹果', '妈妈']);
  });

  testWidgets('hintVisible 高亮正确物品卡', (tester) async {
    final engine = _FakeEngine();
    await _pump(tester, engine, hintVisible: true);

    expect(find.byIcon(Icons.touch_app), findsOneWidget);
  });

  testWidgets('卡片按 cardOrder 顺序展示', (tester) async {
    final engine = _FakeEngine();
    await _pump(tester, engine);

    final ballX = tester.getTopLeft(ball).dx;
    final appleX = tester.getTopLeft(find.text('苹果')).dx;
    final cupX = tester.getTopLeft(find.text('杯子')).dx;
    expect(ballX, lessThan(appleX));
    expect(appleX, lessThan(cupX));
  });
}
