import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/content/models/card_info.dart';
import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/core/audio/silent_audio_service.dart';
import 'package:ai4asd/core/ui/placeholder_image.dart';
import 'package:ai4asd/features/training/engine/answer_payload.dart';
import 'package:ai4asd/features/training/engine/round_callbacks.dart';
import 'package:ai4asd/features/training/templates/drag_drop/drag_drop_template.dart';

class _FakeEngine implements RoundEngineApi {
  final List<AnswerPayload> submitted = [];

  @override
  void submitAnswer(AnswerPayload payload) => submitted.add(payload);

  @override
  void requestHint() {}
}

TrainingRound _round({required bool withUrls}) => TrainingRound.fromJson({
      'templateKey': 'dragDrop',
      'contentKey': 'practice',
      'questionString': '把图片拖到一样的位置',
      'questionCards': [
        {
          'label': '苹果',
          'url': withUrls ? 'assets/content/cards/fruit_0.png' : null,
          'isCorrect': true,
        },
        {
          'label': '香蕉',
          'url': withUrls ? 'assets/content/cards/fruit_1.png' : null,
          'isCorrect': true,
        },
      ],
      'destCards': [
        {
          'label': '苹果',
          'url': withUrls ? 'assets/content/cards/fruit_0.png' : null,
          'isCorrect': true,
        },
        {
          'label': '香蕉',
          'url': withUrls ? 'assets/content/cards/fruit_1.png' : null,
          'isCorrect': true,
        },
      ],
      'answerType': 'region',
    });

Future<void> _pump(
  WidgetTester tester,
  TrainingRound round,
  RoundEngineApi engine,
) async {
  final container = ProviderContainer(overrides: [
    audioServiceProvider.overrideWithValue(SilentAudioService()),
  ]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => SizedBox(
            width: 800,
            height: 600,
            child: const DragDropTemplate().build(
              context,
              RoundTemplateArgs(round: round, engine: engine, toast: (_) {}),
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.pump();
}

Future<void> _dragTo(
  WidgetTester tester,
  Finder card,
  Finder target,
) async {
  final gesture = await tester.startGesture(tester.getCenter(card));
  await tester.pump(const Duration(milliseconds: 100));
  await gesture.moveTo(tester.getCenter(target));
  await tester.pump();
  await gesture.up();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('目标卡带 url：空目标区显示目标图片（图图配对）', (tester) async {
    await _pump(tester, _round(withUrls: true), _FakeEngine());

    // 2 张目标图 + 2 张拖卡图。
    expect(find.byType(CardImage), findsNWidgets(4));
    expect(find.byIcon(Icons.shopping_basket), findsNothing);
  });

  testWidgets('目标卡无 url：保持篮子图标 + 文字', (tester) async {
    await _pump(tester, _round(withUrls: false), _FakeEngine());

    expect(find.byIcon(Icons.shopping_basket), findsNWidgets(2));
    expect(find.byType(CardImage), findsNWidgets(2));
  });

  testWidgets('拖到 label 不同的目标区不吸附，拖卡留在池中', (tester) async {
    final engine = _FakeEngine();
    await _pump(tester, _round(withUrls: true), engine);

    final targets = find.byType(DragTarget<CardInfo>);
    expect(targets, findsNWidgets(2));
    expect(find.text('苹果'), findsNWidgets(2)); // 目标区文字 + 拖卡

    // 「苹果」拖卡 → 「香蕉」目标区（label 不同，应拒绝）。
    await _dragTo(tester, find.text('苹果').last, targets.at(1));

    expect(engine.submitted, isEmpty);
    expect(find.text('苹果'), findsNWidgets(2), reason: '拖卡仍在池中');
  });

  testWidgets('同 label 吸附，全组配齐才提交', (tester) async {
    final engine = _FakeEngine();
    await _pump(tester, _round(withUrls: true), engine);

    final targets = find.byType(DragTarget<CardInfo>);

    await _dragTo(tester, find.text('苹果').last, targets.at(0));
    expect(find.text('苹果'), findsOneWidget, reason: '拖卡已离开池');
    expect(engine.submitted, isEmpty);

    await _dragTo(tester, find.text('香蕉').last, targets.at(1));
    expect(engine.submitted.length, 1);
    final payload = engine.submitted.single;
    expect(payload, isA<DropAnswer>());
    expect((payload as DropAnswer).placements.length, 2);
  });
}
