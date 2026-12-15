import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/features/training/engine/answer_payload.dart';
import 'package:ai4asd/features/training/engine/round_callbacks.dart';
import 'package:ai4asd/features/training/templates/listen_tap/listen_tap_template.dart';

import 'support/fake_audio.dart';

class _FakeEngine implements RoundEngineApi {
  @override
  void submitAnswer(AnswerPayload payload) {}

  @override
  void requestHint() {}
}

TrainingRound _round() => TrainingRound.fromJson({
      'templateKey': 'listenTap',
      'contentKey': 'practice',
      'questionAudio': 'assets/audio/words/food_binggan.mp3',
      'questionCards': [
        {'label': '饼干', 'isCorrect': true},
        {'label': '酸奶'},
      ],
      'answerString': '饼干',
      'answerType': 'stringEqual',
    });

void main() {
  testWidgets('题干音不自动播放；「再听一遍」仍可手动重播', (tester) async {
    final audio = FakeAudio();
    final container = ProviderContainer(overrides: [
      audioServiceProvider.overrideWithValue(audio),
    ]);
    addTearDown(container.dispose);

    final round = _round();
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => const ListenTapTemplate().build(
              context,
              RoundTemplateArgs(
                round: round,
                engine: _FakeEngine(),
                toast: (_) {},
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pump();

    // 引擎进入回合时负责播题干音；模板不得再自动播一遍（规格 §5.6）。
    expect(audio.questions, isEmpty);

    await tester.tap(find.text('再听一遍'));
    await tester.pump();
    expect(audio.questions.length, 1);
    expect(audio.questions.single, ['assets/audio/words/food_binggan.mp3']);
  });
}
