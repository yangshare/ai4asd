import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../content/content_repository.dart';
import '../../content/models/training_mode.dart';
import '../../content/models/training_round.dart';
import '../../core/audio/audio_assets.dart';
import '../../core/plan/instruction_specs.dart';
import '../../core/plan/plan_models.dart';
import '../../core/record/practice_event.dart';
import '../../core/record/record_store.dart';
import '../../core/speech/prompt_level.dart';
import '../today/today_controller.dart';
import '../today/today_state.dart';
import '../training/engine/answer_guard.dart';
import '../training/engine/answer_payload.dart';
import '../training/engine/judging.dart';
import '../training/engine/round_callbacks.dart';
import '../training/engine/round_engine.dart';
import '../training/engine/round_engine_state.dart';
import '../training/engine/session_assembler.dart';
import '../training/templates/sequence_tap/sequence_tap_template.dart';
import '../training/templates/tap_select/tap_select_template.dart';

/// 听指令任务页（规格 §6）：一步点选 / 两步顺序点选（sequenceTap），
/// 家长条判 P/E/F，游标续做，整任务可跳过。
class InstructionScreen extends ConsumerStatefulWidget {
  const InstructionScreen({super.key});

  @override
  ConsumerState<InstructionScreen> createState() => _InstructionScreenState();
}

class _InstructionScreenState extends ConsumerState<InstructionScreen> {
  static final AnswerGuard _fallbackGuard = AnswerGuard();

  /// 两步指令的收件人卡标签。
  static const String _momLabel = '妈妈';

  bool _started = false;
  bool _alreadyDone = false;
  bool _completedMarked = false;
  bool _skipped = false;
  String _day = '';
  int _startCursor = 0;
  int _total = 0;
  DateTime _shownAt = DateTime.now();
  int _lastRoundIndex = -1;

  /// 引擎通知器缓存：dispose 时不能再用 ref（Riverpod 在组件卸载后禁用 ref），
  /// 因此 initState 取好后由 [dispose] 直接停引擎。
  late final RoundEngine _sessionEngine;

  RoundEngine get _engine => _sessionEngine;

  @override
  void initState() {
    super.initState();
    _sessionEngine = ref.read(roundEngineProvider.notifier);
  }

  @override
  void dispose() {
    // 非按钮退出（系统返回/手势/路由替换）不会经过 _exit：这里兜底停引擎，
    // 否则旧的 feedback/light 计时器会在下次进入的新会话中推进回合。
    _sessionEngine.exitSession();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(todayProvider);
    final engineState = ref.watch(roundEngineProvider);

    ref.listen<int>(
      roundEngineProvider.select((s) => s.roundIndex),
      (previous, next) {
        if (next != _lastRoundIndex) {
          _lastRoundIndex = next;
          _shownAt = DateTime.now();
        }
      },
    );

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: _exit),
        title: const Text('听指令'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 20),
            child: Center(
              child: Text(
                _progressText(engineState),
                style: const TextStyle(fontSize: 16),
              ),
            ),
          ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        data: (today) {
          if (!_started && !_alreadyDone) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _startOnce(today);
            });
          }
          if (_skipped) {
            return _InstructionFinishedView(
              total: _total == 0 ? today.instructionItemCount : _total,
              skipped: true,
              onBack: _exit,
            );
          }
          if (_alreadyDone ||
              (_started &&
                  engineState.phase == RoundPhase.sessionFinished)) {
            _markCompleteOnce();
            return _InstructionFinishedView(
              total: _total == 0 ? today.instructionItemCount : _total,
              skipped: false,
              onBack: _exit,
            );
          }
          if (!_started) {
            return const Center(child: CircularProgressIndicator());
          }
          final round = engineState.currentRound;
          if (round == null) {
            return const Center(child: Text('回合数据缺失'));
          }
          final args = RoundTemplateArgs(
            round: round,
            engine: _RecordingEngine(_engine, _submitAnswer),
            guard: _engine.guardOrNull ?? _fallbackGuard,
            toast: _toast,
            hintVisible: engineState.hintVisible,
          );
          final done = _startCursor + engineState.roundIndex;
          return Column(
            children: [
              LinearProgressIndicator(
                value: _total == 0 ? 0 : done / _total,
                minHeight: 6,
              ),
              Expanded(
                child: IgnorePointer(
                  ignoring: engineState.phase != RoundPhase.roundActive ||
                      engineState.answerLocked,
                  child: (round.templateKey == 'sequenceTap'
                          ? const SequenceTapTemplate()
                          : const TapSelectTemplate())
                      .build(context, args),
                ),
              ),
              _ParentBar(
                onHint: _requestHint,
                onNoAnswer: () =>
                    _submitAnswer(const PromptAnswer(PromptLevel.f)),
                onSkip: _skipTask,
              ),
            ],
          );
        },
      ),
    );
  }

  String _progressText(RoundEngineState state) {
    if (!_started || _total == 0) return '';
    final index = (_startCursor + state.roundIndex + 1).clamp(1, _total);
    return '第 $index/$_total 条';
  }

  void _startOnce(TodayState today) {
    if (!mounted || _started || _alreadyDone) return;
    if (today.plan == null) {
      Navigator.of(context).maybePop();
      return;
    }
    _started = true;
    _day = today.day;
    _total = today.instructionItemCount;
    _startCursor = today.instruction.cursor.clamp(0, _total);
    if (today.instruction.finished || _startCursor >= _total) {
      setState(() {
        _started = false;
        _alreadyDone = true;
        _skipped = today.instruction.skipped;
      });
      if (!today.instruction.finished) {
        unawaited(ref.read(todayProvider.notifier).completeInstruction());
      }
      return;
    }

    final remaining = today.instructionItemIds.sublist(_startCursor);
    final specs = buildInstructionSpecs(
      day: _day,
      steps: today.instructionSteps,
      bank: today.bank,
      wordStatus: today.wordStatus,
      sayWordIds: today.sayWords.map((w) => w.wordId).toList(),
      targets: remaining,
    );
    final rounds = [for (final spec in specs) _roundOf(spec)];
    if (rounds.isEmpty) {
      // 目标词在词库中找不到（词库被替换等）：视为完成，避免卡死。
      setState(() {
        _started = false;
        _alreadyDone = true;
      });
      unawaited(ref.read(todayProvider.notifier).completeInstruction());
      return;
    }
    _engine.start(
      pool: CourseRoundSet(
        courseId: 'today-instruction',
        categoryId: 'today',
        roundPool: rounds,
      ),
      config: const TrainingConfig(
        courseId: 'today-instruction',
        categoryId: 'today',
        mode: TrainingMode.teachEasy,
        selectedContents: ['instruction'],
        // 4 = 两步指令的 3 物品卡 + 妈妈卡（教学模式会按 cardCount 采样并
        // 洗牌，展示顺序由回合 extra.cardOrder 还原）。
        cardCount: 4,
      ),
      settingSaved: true,
      lightFeedback: true,
      toast: _toast,
    );
    _shownAt = DateTime.now();
    _lastRoundIndex = 0;
  }

  TrainingRound _roundOf(InstructionSpec spec) {
    final cards = <Map<String, dynamic>>[
      for (final word in spec.cards)
        {
          'label': word.name,
          'url': word.image,
          'isCorrect': word.wordId == spec.word.wordId,
        },
      // 两步指令：末尾追加固定「妈妈」卡（收件人）。
      if (spec.steps >= 2)
        {
          'label': _momLabel,
          'url': 'assets/content/cards/person_mom.png',
        },
    ];
    return TrainingRound.fromJson({
      'templateKey': spec.steps >= 2 ? 'sequenceTap' : 'tapSelect',
      'contentKey': 'instruction',
      'questionString': spec.question,
      'questionAudio': spec.audio,
      'answerString': spec.word.name,
      'answerType': spec.steps >= 2 ? 'sequence' : 'stringEqual',
      if (spec.steps >= 2) 'answerSequence': [spec.word.name, _momLabel],
      'questionCards': cards,
      'cardOrder': [for (final card in cards) card['label']],
      'wordId': spec.word.wordId,
    });
  }

  /// 提交一次作答：**引擎接受后**才落盘（规格 §6.4）。
  ///
  /// - 提交前捕获 wordId / 点错次数 / 耗时（F 会推进回合，提交后取不到）；
  /// - P/E 判定取提交前的 wrongAttemptsInRound 与 hintVisible；
  /// - 被防抖或锁定拒绝的提交不产生记录。
  void _submitAnswer(AnswerPayload payload) {
    final before = ref.read(roundEngineProvider);
    final wordId = before.currentRound?.extra['wordId']?.toString() ?? '';
    final attempts = before.wrongAttemptsInRound + 1;
    final durationMs = DateTime.now().difference(_shownAt).inMilliseconds;
    if (before.phase != RoundPhase.roundActive || before.answerLocked) {
      _engine.submitAnswer(payload);
      return;
    }
    _engine.submitAnswer(payload);
    final after = ref.read(roundEngineProvider);
    final accepted = after.answerLocked ||
        after.roundIndex != before.roundIndex ||
        after.phase != before.phase;
    if (!accepted) return;
    if (payload is PromptAnswer) {
      // 家长条：F（没说）直接落盘并跳过；P/E 防御性保留。
      _record(payload.level, wordId, attempts, durationMs);
      return;
    }
    // 选择题作答：只有判对才落盘；点错不落，attempts 已按提交前次数算好。
    if (after.lastVerdict != VerdictKind.correct) return;
    final level = before.wrongAttemptsInRound > 0 || before.hintVisible
        ? PromptLevel.e
        : PromptLevel.p;
    _record(level, wordId, attempts, durationMs);
  }

  void _record(PromptLevel level, String wordId, int attempts, int durationMs) {
    final now = DateTime.now();
    unawaited(ref.read(recordStoreProvider).append(PracticeEvent(
          ts: now.toIso8601String(),
          day: _day,
          taskType: TaskType.instruction.name,
          targetId: wordId,
          promptLevel: level,
          attempts: attempts,
          durationMs: durationMs,
          skipped: level == PromptLevel.f,
        )));
    unawaited(ref.read(todayProvider.notifier).advanceInstruction());
  }

  /// 「给提示」：引擎高亮正确卡 + 重播指令音。
  void _requestHint() {
    if (ref.read(roundEngineProvider).answerLocked) return;
    _engine.requestHint();
    final round = ref.read(roundEngineProvider).currentRound;
    if (round != null && round.questionAudios.isNotEmpty) {
      unawaited(
        ref.read(audioServiceProvider).playQuestion(round.questionAudios),
      );
    }
  }

  void _skipTask() {
    if (_skipped) return;
    setState(() => _skipped = true);
    _engine.exitSession();
    unawaited(ref.read(todayProvider.notifier).skipInstruction());
  }

  void _markCompleteOnce() {
    if (_completedMarked) return;
    _completedMarked = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(ref.read(todayProvider.notifier).completeInstruction());
      }
    });
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        duration: const Duration(milliseconds: 1500),
        behavior: SnackBarBehavior.floating,
      ));
  }

  void _exit() {
    _engine.exitSession();
    Navigator.of(context).maybePop();
  }
}

/// 作答钩子：模板提交统一走 `_submitAnswer`（引擎接受后落盘）。
class _RecordingEngine implements RoundEngineApi {
  _RecordingEngine(this._inner, this._submit);

  final RoundEngineApi _inner;
  final void Function(AnswerPayload payload) _submit;

  @override
  void submitAnswer(AnswerPayload payload) => _submit(payload);

  @override
  void requestHint() => _inner.requestHint();
}

/// 家长条：给提示 / 没说（记 F）/ 今天跳过（整任务）。
class _ParentBar extends StatelessWidget {
  const _ParentBar({
    required this.onHint,
    required this.onNoAnswer,
    required this.onSkip,
  });

  final VoidCallback onHint;
  final VoidCallback onNoAnswer;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            onPressed: onHint,
            icon: const Icon(Icons.lightbulb_outline),
            label: const Text('给提示'),
          ),
          FilledButton(
            onPressed: onNoAnswer,
            child: const Text('没说'),
          ),
          TextButton(
            onPressed: onSkip,
            child: const Text('今天跳过'),
          ),
        ],
      ),
    );
  }
}

class _InstructionFinishedView extends StatelessWidget {
  const _InstructionFinishedView({
    required this.total,
    required this.skipped,
    required this.onBack,
  });

  final int total;
  final bool skipped;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            skipped ? Icons.skip_next : Icons.star,
            size: 90,
            color: const Color(0xFFFFC107),
          ),
          const SizedBox(height: 16),
          Text(
            skipped ? '今天先跳过，明天再试' : '听指令完成！',
            style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          if (!skipped) Text('今天听了 $total 个指令。'),
          const SizedBox(height: 24),
          OutlinedButton(
            onPressed: onBack,
            child: const Text('返回今日计划'),
          ),
        ],
      ),
    );
  }
}
