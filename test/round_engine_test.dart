import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/content/models/course_round_set.dart';
import 'package:ai4asd/content/models/training_mode.dart';
import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/core/audio/audio_service.dart';
import 'package:ai4asd/core/audio/silent_audio_service.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/features/training/engine/answer_payload.dart';
import 'package:ai4asd/features/training/engine/round_engine.dart';
import 'package:ai4asd/features/training/engine/round_engine_state.dart';
import 'package:ai4asd/features/training/engine/session_assembler.dart';

import 'support/fake_audio.dart';

/// 引擎单测：静默音频（或传入的 [audio]）+ mock prefs（Riverpod 3 容器直接驱动 Notifier）。
Future<ProviderContainer> makeContainer({AudioService? audio}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  return ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    audioServiceProvider.overrideWithValue(audio ?? SilentAudioService()),
  ]);
}

CourseRoundSet singleRoundPool() => CourseRoundSet(
      courseId: '10101',
      categoryId: '101',
      roundPool: [
        TrainingRound.fromJson(const {
          'templateKey': 'tapSelect',
          'contentKey': '白菜',
          'questionString': '哪个是白菜？',
          'questionCards': [
            {'label': '白菜', 'isCorrect': true},
            {'label': '黄瓜'},
          ],
          'answerString': '白菜',
          'answerType': 'stringEqual',
        }),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RoundEngine（回合状态机）', () {
    test('答错不清零 → 重试直到答对 → hintRound → sessionFinished 全链', () async {
      final container = await makeContainer();
      addTearDown(container.dispose);

      final engine = container.read(roundEngineProvider.notifier);
      engine.start(
        pool: singleRoundPool(),
        config: TrainingConfig(
          courseId: '10101',
          categoryId: '101',
          mode: TrainingMode.teachEasy,
          selectedContents: const ['白菜'],
        ),
        settingSaved: true,
        toast: (_) {},
      );

      var state = container.read(roundEngineProvider);
      expect(state.phase, RoundPhase.roundActive);
      expect(state.currentRound, isNotNull);

      // 答错：mistakes++、回合不结束、进度不清零。
      final wrongCard =
          state.currentRound!.questionCards.firstWhere((c) => !c.isCorrect);
      engine.submitAnswer(TapAnswer(wrongCard));
      state = container.read(roundEngineProvider);
      expect(state.totalMistakes, 1);
      expect(state.phase, RoundPhase.roundActive);
      expect(state.wrongAttemptsInRound, 1);

      // 等答错反馈窗口（wrongFeedbackWindow=700ms）+ 2 秒防抖窗口过去
      // （原版行为：任何两次提交间隔须 ≥2s，否则 toast「不要点太快哦」）。
      await Future<void>.delayed(const Duration(milliseconds: 2200));

      // 答对 → 反馈窗口（feedbackWindow=900ms）后进入 hintRound（鼓励页）。
      final rightCard =
          state.currentRound!.questionCards.firstWhere((c) => c.isCorrect);
      engine.submitAnswer(TapAnswer(rightCard));
      await Future<void>.delayed(const Duration(milliseconds: 1000));
      state = container.read(roundEngineProvider);
      expect(state.totalMistakes, 1);
      expect(state.phase, RoundPhase.hintRound);

      // 等答对反馈窗口（feedbackWindow=900ms）后继续 → 会话结束。
      await Future<void>.delayed(const Duration(milliseconds: 1000));
      engine.continueToNext();
      state = container.read(roundEngineProvider);
      expect(state.phase, RoundPhase.sessionFinished);
    });

    test('防抖：2 秒窗口内二次提交被拒并 toast', () async {
      final container = await makeContainer();
      addTearDown(container.dispose);
      final toasts = <String>[];

      final engine = container.read(roundEngineProvider.notifier);
      engine.start(
        pool: singleRoundPool(),
        config: TrainingConfig(
          courseId: '10101',
          categoryId: '101',
          mode: TrainingMode.teachEasy,
          selectedContents: const ['白菜'],
        ),
        settingSaved: true,
        toast: toasts.add,
      );

      var state = container.read(roundEngineProvider);
      final wrongCard =
          state.currentRound!.questionCards.firstWhere((c) => !c.isCorrect);
      engine.submitAnswer(TapAnswer(wrongCard));
      await Future<void>.delayed(const Duration(milliseconds: 800));

      // 解锁后立即再次提交（距上次成功提交 <2s）：防抖拒绝、不计错。
      state = container.read(roundEngineProvider);
      engine.submitAnswer(TapAnswer(wrongCard));
      expect(
        toasts.any((t) => t.contains('不要点太快')),
        isTrue,
      );
      expect(container.read(roundEngineProvider).totalMistakes, 1);
    });

    test('reopenSetup 回设置面板；无应答超时触发 autoHint', () async {
      final container = await makeContainer();
      addTearDown(container.dispose);

      final engine = container.read(roundEngineProvider.notifier);
      engine.start(
        pool: singleRoundPool(),
        config: TrainingConfig(
          courseId: '10101',
          categoryId: '101',
          mode: TrainingMode.teachEasy,
          selectedContents: const ['白菜'],
        ),
        settingSaved: true,
        toast: (_) {},
      );
      expect(
          container.read(roundEngineProvider).phase, RoundPhase.roundActive);

      engine.reopenSetup();
      expect(container.read(roundEngineProvider).phase,
          RoundPhase.awaitingSetup);
    });

    test('无应答超时 → hintVisible=true（noAnswerTimeout=8s）', () async {
      final container = await makeContainer();
      addTearDown(container.dispose);

      final engine = container.read(roundEngineProvider.notifier);
      engine.start(
        pool: singleRoundPool(),
        config: TrainingConfig(
          courseId: '10101',
          categoryId: '101',
          mode: TrainingMode.teachEasy,
          selectedContents: const ['白菜'],
        ),
        settingSaved: true,
        toast: (_) {},
      );

      expect(container.read(roundEngineProvider).hintVisible, isFalse);
      await Future<void>.delayed(const Duration(seconds: 9));
      expect(container.read(roundEngineProvider).hintVisible, isTrue);
    });

    test('泛化模式 <2 内容被拒并 toast 校验文案', () async {
      final container = await makeContainer();
      addTearDown(container.dispose);
      final toasts = <String>[];

      final engine = container.read(roundEngineProvider.notifier);
      engine.start(
        pool: singleRoundPool(),
        config: TrainingConfig(
          courseId: '10101',
          categoryId: '101',
          mode: TrainingMode.general,
          selectedContents: const ['白菜'], // 泛化最少 2 个
        ),
        settingSaved: true, // 跳过面板直接开跑 → 组装失败 → 回面板 + toast
        toast: toasts.add,
      );

      expect(container.read(roundEngineProvider).phase,
          RoundPhase.awaitingSetup);
      expect(toasts.any((t) => t.contains('最少选择两个')), isTrue);
    });
  });

  group('家长判定与轻反馈', () {
    CourseRoundSet sayPool({int count = 2}) => CourseRoundSet(
          courseId: 'today-say',
          categoryId: 'today',
          roundPool: [
            for (var i = 0; i < count; i++)
              TrainingRound.fromJson({
                'templateKey': 'sayWord',
                'contentKey': 'say',
                'questionString': '这是什么？',
                'questionCards': [
                  {'label': '词$i', 'isCorrect': true},
                ],
                'wordId': 'w_$i',
              }),
          ],
        );

    TrainingConfig sayConfig() => TrainingConfig(
          courseId: 'today-say',
          categoryId: 'today',
          mode: TrainingMode.teachEasy,
          selectedContents: const ['say'],
          cardCount: 1,
        );

    test('PromptAnswer(F) 直接跳过该回合且不计错误', () async {
      final container = await makeContainer();
      addTearDown(container.dispose);
      final engine = container.read(roundEngineProvider.notifier);
      engine.start(
        pool: sayPool(),
        config: sayConfig(),
        settingSaved: true,
        toast: (_) {},
      );

      engine.submitAnswer(const PromptAnswer(PromptLevel.f));
      final state = container.read(roundEngineProvider);
      expect(state.roundIndex, 1);
      expect(state.totalMistakes, 0);
      expect(state.phase, RoundPhase.roundActive);
    });

    test('lightFeedback=true：全程自动推进，不进入 hintRound，末回合直接结束', () async {
      final container = await makeContainer();
      addTearDown(container.dispose);
      final engine = container.read(roundEngineProvider.notifier);
      engine.start(
        pool: sayPool(count: 6),
        config: sayConfig(),
        settingSaved: true,
        lightFeedback: true,
        toast: (_) {},
      );

      // 6 回合全部：答对 → 900ms 反馈窗 → 直接下一题，中途不进 hintRound。
      for (var i = 0; i < 6; i++) {
        engine.submitAnswer(const PromptAnswer(PromptLevel.p));
        await Future<void>.delayed(const Duration(milliseconds: 1000));
        final state = container.read(roundEngineProvider);
        expect(
          state.phase,
          i < 5 ? RoundPhase.roundActive : RoundPhase.sessionFinished,
        );
        if (i < 5) {
          expect(state.roundIndex, i + 1);
        }
      }
    });
  });

  group('答对表扬按题型选池', () {
    // 说得真好！：仅开口题（sayWord）适用，非开口题听到会与任务不符。
    const speakPraise = 'assets/audio/praise_5.mp3';

    CourseRoundSet logicPlacePool() => CourseRoundSet(
          courseId: '20119',
          categoryId: '201',
          roundPool: [
            TrainingRound.fromJson(const {
              'templateKey': 'logicPlace',
              'contentKey': 'front',
              'questionString': '把球放到房子前面',
              'questionCards': [
                {'label': '球', 'isCorrect': true},
              ],
              'answerString': '前面',
              'answerType': 'stringEqual',
            }),
          ],
        );

    TrainingConfig logicPlaceConfig() => TrainingConfig(
          courseId: '20119',
          categoryId: '201',
          mode: TrainingMode.teachEasy,
          selectedContents: const ['front'],
          cardCount: 1,
        );

    test('非开口题（放一放 logicPlace）答对表扬不含「说得真好」', () async {
      final audio = FakeAudio();
      final container = await makeContainer(audio: audio);
      addTearDown(container.dispose);
      final engine = container.read(roundEngineProvider.notifier);
      engine.start(
        pool: logicPlacePool(),
        config: logicPlaceConfig(),
        settingSaved: true,
        toast: (_) {},
      );
      final round = container.read(roundEngineProvider).currentRound!;
      engine.submitAnswer(TapAnswer(round.questionCards.first));
      expect(audio.praisePools, hasLength(1));
      expect(audio.praisePools.single, isNotEmpty);
      expect(audio.praisePools.single, isNot(contains(speakPraise)));
    });

    test('非开口题（找一找 tapSelect）答对表扬不含「说得真好」', () async {
      final audio = FakeAudio();
      final container = await makeContainer(audio: audio);
      addTearDown(container.dispose);
      final engine = container.read(roundEngineProvider.notifier);
      engine.start(
        pool: singleRoundPool(),
        config: TrainingConfig(
          courseId: '10101',
          categoryId: '101',
          mode: TrainingMode.teachEasy,
          selectedContents: const ['白菜'],
          cardCount: 1,
        ),
        settingSaved: true,
        toast: (_) {},
      );
      final round = container.read(roundEngineProvider).currentRound!;
      engine.submitAnswer(
        TapAnswer(round.questionCards.firstWhere((c) => c.isCorrect)),
      );
      expect(audio.praisePools, hasLength(1));
      expect(audio.praisePools.single, isNotEmpty);
      expect(audio.praisePools.single, isNot(contains(speakPraise)));
    });

    test('开口题 sayWord 答对表扬仍含「说得真好」', () async {
      final audio = FakeAudio();
      final container = await makeContainer(audio: audio);
      addTearDown(container.dispose);
      final engine = container.read(roundEngineProvider.notifier);
      engine.start(
        pool: CourseRoundSet(
          courseId: 'today-say',
          categoryId: 'today',
          roundPool: [
            TrainingRound.fromJson(const {
              'templateKey': 'sayWord',
              'contentKey': 'say',
              'questionString': '这是什么？',
              'questionCards': [
                {'label': '苹果', 'isCorrect': true},
              ],
              'wordId': 'w_0',
            }),
          ],
        ),
        config: TrainingConfig(
          courseId: 'today-say',
          categoryId: 'today',
          mode: TrainingMode.teachEasy,
          selectedContents: const ['say'],
          cardCount: 1,
        ),
        settingSaved: true,
        toast: (_) {},
      );
      engine.submitAnswer(const PromptAnswer(PromptLevel.p));
      expect(audio.praisePools, hasLength(1));
      expect(audio.praisePools.single, contains(speakPraise));
    });
  });

  group('RoundEngine.setCardCount', () {
    CourseRoundSet poolWith({required bool includeRegion}) => CourseRoundSet(
          courseId: 'p',
          categoryId: 'p',
          roundPool: [
            TrainingRound.fromJson(const {
              'templateKey': 'tapSelect',
              'contentKey': 'a',
              'questionString': '哪个是 a？',
              'questionCards': [
                {'label': 'a', 'isCorrect': true},
                {'label': 'b'},
                {'label': 'c'},
                {'label': 'd'},
              ],
              'answerString': 'a',
            }),
            if (includeRegion)
              TrainingRound.fromJson(const {
                'templateKey': 'dragDrop',
                'contentKey': 'a',
                'questionString': '拖一拖',
                'questionCards': [
                  {'label': 'a', 'isCorrect': true},
                  {'label': 'b', 'isCorrect': true},
                ],
                'destCards': [
                  {'label': 'a', 'isCorrect': true},
                  {'label': 'b', 'isCorrect': true},
                ],
                'answerType': 'region',
              }),
            TrainingRound.fromJson(const {
              'templateKey': 'tapSelect',
              'contentKey': 'a',
              'questionString': '哪个是 a？',
              'questionCards': [
                {'label': 'a', 'isCorrect': true},
                {'label': 'b'},
                {'label': 'c'},
                {'label': 'd'},
              ],
              'answerString': 'a',
            }),
          ],
        );

    test('setCardCount：更新 cardCount，只重采样后续回合，当前题不变', () async {
      final container = await makeContainer();
      addTearDown(container.dispose);
      final engine = container.read(roundEngineProvider.notifier);
      engine.start(
        pool: poolWith(includeRegion: false),
        config: const TrainingConfig(
          courseId: 'p',
          categoryId: 'p',
          mode: TrainingMode.teachEasy,
          selectedContents: ['a'],
          cardCount: 3,
        ),
        settingSaved: true,
        lightFeedback: true,
        toast: (_) {},
      );

      final before = container.read(roundEngineProvider);
      expect(before.cardCount, 3);
      expect(before.currentRound!.questionCards.length, 3);
      expect(before.session!.rounds[1].questionCards.length, 3);
      final current = before.currentRound;

      engine.setCardCount(2);

      final after = container.read(roundEngineProvider);
      expect(after.cardCount, 2);
      expect(after.roundIndex, 0);
      expect(identical(after.currentRound, current), isTrue);
      expect(after.currentRound!.questionCards.length, 3);
      for (final round in after.session!.rounds.skip(1)) {
        expect(round.questionCards.length, 2);
        expect(round.questionCards.where((c) => c.isCorrect).length, 1);
      }
    });

    test('setCardCount：区域判定（拖拽）回合保持原样', () async {
      final container = await makeContainer();
      addTearDown(container.dispose);
      final engine = container.read(roundEngineProvider.notifier);
      engine.start(
        pool: poolWith(includeRegion: true),
        config: const TrainingConfig(
          courseId: 'p',
          categoryId: 'p',
          mode: TrainingMode.teachEasy,
          selectedContents: ['a'],
          cardCount: 3,
        ),
        settingSaved: true,
        lightFeedback: true,
        toast: (_) {},
      );

      engine.setCardCount(4);

      final state = container.read(roundEngineProvider);
      expect(state.cardCount, 4);
      expect(state.session!.rounds[1].questionCards.length, 2);
      expect(state.session!.rounds[1].destCards.length, 2);
      expect(state.session!.rounds[2].questionCards.length, 4);
    });

    test('setCardCount：不改逻辑题回合，白名单模板正常重采样', () async {
      final container = await makeContainer();
      addTearDown(container.dispose);
      final engine = container.read(roundEngineProvider.notifier);
      TrainingRound sixCardRound(String templateKey, String contentKey) =>
          TrainingRound.fromJson({
            'templateKey': templateKey,
            'contentKey': contentKey,
            'questionString': '题',
            'questionCards': [
              for (var i = 0; i < 6; i++)
                {'label': '卡$i', 'isCorrect': i == 0},
            ],
            'answerString': '卡0',
          });
      engine.start(
        pool: CourseRoundSet(
          courseId: 'p',
          categoryId: 'p',
          roundPool: [
            sixCardRound('logicChoice', 'x'),
            sixCardRound('logicChoice', 'x'),
            sixCardRound('tapSelect', 'x'),
          ],
        ),
        config: const TrainingConfig(
          courseId: 'p',
          categoryId: 'p',
          mode: TrainingMode.teachEasy,
          selectedContents: ['x'],
          cardCount: 3,
        ),
        settingSaved: true,
        lightFeedback: true,
        toast: (_) {},
      );

      final before = container.read(roundEngineProvider);
      expect(before.roundIndex, 0);
      expect(before.currentRound!.templateKey, 'logicChoice');
      expect(before.currentRound!.questionCards.length, 6);
      expect(before.session!.rounds[1].questionCards.length, 6);
      expect(before.session!.rounds[2].questionCards.length, 3);

      engine.setCardCount(2);

      final after = container.read(roundEngineProvider);
      expect(after.cardCount, 2);
      expect(after.roundIndex, 0);
      // 当前题不变。
      expect(identical(after.currentRound, before.currentRound), isTrue);
      expect(after.currentRound!.questionCards.length, 6);
      // 逻辑题回合跳过裁剪，保持原样。
      expect(after.session!.rounds[1].questionCards.length, 6);
      expect(after.session!.rounds[1].templateKey, 'logicChoice');
      // 白名单模板按新档位重采样。
      expect(after.session!.rounds[2].questionCards.length, 2);
      expect(
          after.session!.rounds[2].questionCards.where((c) => c.isCorrect).length,
          1);
    });
  });
}
