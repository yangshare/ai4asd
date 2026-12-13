import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/content/content_repository.dart';
import 'package:ai4asd/content/models/training_mode.dart';
import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/core/audio/silent_audio_service.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/features/training/engine/answer_guard.dart';
import 'package:ai4asd/features/training/engine/round_callbacks.dart';
import 'package:ai4asd/features/training/engine/round_engine.dart';
import 'package:ai4asd/features/training/engine/session_assembler.dart';
import 'package:ai4asd/features/training/templates/tap_select/tap_select_template.dart';

Future<ProviderContainer> _makeContainer() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  return ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    audioServiceProvider.overrideWithValue(SilentAudioService()),
  ]);
}

CourseRoundSet _pool() => CourseRoundSet(
      courseId: 't',
      categoryId: 't',
      roundPool: [
        for (var i = 0; i < 2; i++)
          TrainingRound.fromJson({
            'templateKey': 'tapSelect',
            'contentKey': 'c',
            'questionString': '哪个是词$i？',
            'questionCards': [
              {'label': '词$i', 'isCorrect': true},
              {'label': '干扰$i'},
            ],
            'answerString': '词$i',
          }),
      ],
    );

/// 直接渲染 tapSelect 模板，跟随引擎状态重建。
class _Host extends ConsumerWidget {
  const _Host();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(roundEngineProvider);
    final engine = ref.read(roundEngineProvider.notifier);
    final round = state.currentRound;
    if (round == null) return const SizedBox.shrink();
    return TapSelectTemplate().build(
      context,
      RoundTemplateArgs(
        round: round,
        engine: engine,
        guard: engine.guardOrNull ?? AnswerGuard(),
        toast: (_) {},
      ),
    );
  }
}

void main() {
  testWidgets('真点卡片：引擎接受并推进（修复模板与引擎双重防抖）', (tester) async {
    final container = await _makeContainer();
    addTearDown(container.dispose);

    final engine = container.read(roundEngineProvider.notifier);
    engine.start(
      pool: _pool(),
      config: const TrainingConfig(
        courseId: 't',
        categoryId: 't',
        mode: TrainingMode.teachEasy,
        selectedContents: ['c'],
        cardCount: 2,
      ),
      settingSaved: true,
      lightFeedback: true,
      toast: (_) {},
    );

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: Scaffold(body: _Host())),
    ));

    await tester.tap(find.text('词0'));
    await tester.pump();

    // 修复前：模板先取锁、引擎再取锁被拒 → answerLocked 恒为 false、回合不动。
    expect(container.read(roundEngineProvider).answerLocked, isTrue);

    await tester.pump(const Duration(milliseconds: 1000));
    expect(container.read(roundEngineProvider).roundIndex, 1);
  });
}
