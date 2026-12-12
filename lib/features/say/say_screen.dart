import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../content/content_repository.dart';
import '../../content/models/training_mode.dart';
import '../../content/models/training_round.dart';
import '../../content/models/word.dart';
import '../../core/audio/audio_assets.dart';
import '../../core/plan/plan_models.dart';
import '../../core/record/practice_event.dart';
import '../../core/record/record_store.dart';
import '../../core/speech/prompt_level.dart';
import '../../core/speech/speech_judge.dart';
import '../today/today_controller.dart';
import '../today/today_state.dart';
import '../training/engine/answer_guard.dart';
import '../training/engine/answer_payload.dart';
import '../training/engine/round_callbacks.dart';
import '../training/engine/round_engine.dart';
import '../training/engine/round_engine_state.dart';
import '../training/engine/session_assembler.dart';
import '../training/templates/say_word/say_word_template.dart';
import '../training/widgets/light_feedback_overlay.dart';

/// 认一认任务页（规格 §5.1）：把计划里的词做成 sayWord 回合，
/// 家长逐词判定 P/E/F，事件立即落盘，游标推进 → 退出可续做。
class SayScreen extends ConsumerStatefulWidget {
  const SayScreen({super.key});

  @override
  ConsumerState<SayScreen> createState() => _SayScreenState();
}

class _SayScreenState extends ConsumerState<SayScreen> {
  static final AnswerGuard _fallbackGuard = AnswerGuard();

  bool _started = false;
  bool _alreadyDone = false;
  bool _completedMarked = false;
  String _day = '';
  int _startCursor = 0;
  int _total = 0;
  List<Word> _words = const [];
  DateTime _shownAt = DateTime.now();
  int _lastRoundIndex = -1;

  /// 正在自动判定中的回合下标：同一回合只允许一次自动判定。
  ///
  /// start() 期间 listener（游标/回合变化）与 _startOnce 末尾的显式调用可能
  /// 重叠（重进任务时 roundIndex 从旧值 → 0）；无守卫会对同一回合重复
  /// 落盘并重复提交。
  int? _autoJudgeRound;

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
          _tryAutoJudge();
        }
      },
    );

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: _exit),
        title: const Text('认一认'),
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
          if (_alreadyDone ||
              (_started &&
                  engineState.phase == RoundPhase.sessionFinished)) {
            _markCompleteOnce();
            return _SayFinishedView(
              total: _total == 0 ? today.sayWordCount : _total,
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
          final template = SayWordTemplate(onHint: _playHint);
          final args = RoundTemplateArgs(
            round: round,
            engine: _RecordingEngine(_engine, _record),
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
                child: Stack(
                  children: [
                    IgnorePointer(
                      ignoring: engineState.phase != RoundPhase.roundActive ||
                          engineState.answerLocked,
                      child: template.build(context, args),
                    ),
                    if (engineState.phase == RoundPhase.hintRound)
                      const LightFeedbackOverlay(),
                  ],
                ),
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
    return '第 $index/$_total 词';
  }

  void _startOnce(TodayState today) {
    if (!mounted || _started || _alreadyDone) return;
    if (today.plan == null) {
      Navigator.of(context).maybePop();
      return;
    }
    _started = true;
    _day = today.day;
    _words = today.sayWords;
    _startCursor = today.say.cursor.clamp(0, _words.length);
    _total = _words.length;
    if (today.say.done || _startCursor >= _words.length) {
      setState(() {
        _started = false;
        _alreadyDone = true;
      });
      if (!today.say.done) {
        unawaited(ref.read(todayProvider.notifier).completeSay());
      }
      return;
    }

    final remaining = _words.sublist(_startCursor);
    final rounds = <TrainingRound>[];
    for (final word in remaining) {
      rounds.add(TrainingRound.fromJson({
        'templateKey': 'sayWord',
        // 全部回合共用 contentKey，教模式按它筛选且保持计划顺序。
        'contentKey': 'say',
        'questionString': '这是什么？',
        // 题干音是通用问句；词音只在「给提示」时播（避免变成提示）。
        'questionAudio': 'assets/audio/questions/what_is_this.mp3',
        'questionCards': [
          {
            'label': word.name,
            'url': word.image,
            'isCorrect': true,
          },
        ],
        'answerString': word.name,
        'wordId': word.wordId,
        'wordAudio': word.audio,
      }));
    }
    _engine.start(
      pool: CourseRoundSet(
        courseId: 'today-say',
        categoryId: 'today',
        roundPool: rounds,
      ),
      config: const TrainingConfig(
        courseId: 'today-say',
        categoryId: 'today',
        mode: TrainingMode.teachEasy,
        selectedContents: ['say'],
        cardCount: 1,
      ),
      settingSaved: true,
      lightFeedback: true,
      toast: _toast,
    );
    _shownAt = DateTime.now();
    _lastRoundIndex = 0;
    _tryAutoJudge();
  }

  void _record(PromptLevel level) {
    final round = ref.read(roundEngineProvider).currentRound;
    if (round == null) return;
    final wordId = round.extra['wordId']?.toString() ?? '';
    final now = DateTime.now();
    unawaited(ref.read(recordStoreProvider).append(PracticeEvent(
          ts: now.toIso8601String(),
          day: _day,
          taskType: TaskType.say.name,
          targetId: wordId,
          promptLevel: level,
          attempts: 1,
          durationMs: now.difference(_shownAt).inMilliseconds,
          skipped: level == PromptLevel.f,
        )));
    unawaited(ref.read(todayProvider.notifier).advanceSay());
  }

  Future<void> _tryAutoJudge() async {
    if (!mounted || !_started) return;
    final current = ref.read(roundEngineProvider);
    if (current.phase != RoundPhase.roundActive || current.answerLocked) {
      return;
    }
    final roundIndex = current.roundIndex;
    // 同一回合已在自动判定中：start 时 listener 与显式调用可能重叠。
    if (_autoJudgeRound == roundIndex) return;
    final round = current.currentRound;
    if (round == null) return;
    final wordId = round.extra['wordId']?.toString() ?? '';
    Word? word;
    for (final w in _words) {
      if (w.wordId == wordId) {
        word = w;
        break;
      }
    }
    if (word == null) return;
    _autoJudgeRound = roundIndex;
    PromptLevel? level;
    try {
      level = await ref.read(speechJudgeProvider).judge(
            targetWord: word.name,
            aliases: word.aliases,
          );
    } finally {
      _autoJudgeRound = null;
    }
    if (!mounted || level == null) return;
    // 等待期间家长可能已手动判定：回合变了就不再自动提交。
    final latest = ref.read(roundEngineProvider);
    if (latest.phase != RoundPhase.roundActive ||
        latest.answerLocked ||
        latest.roundIndex != roundIndex) {
      return;
    }
    _record(level);
    _engine.submitAnswer(PromptAnswer(level));
  }

  /// 「给提示」：播该词的示范音（不是题干音，避免把词音当成提示提前播）。
  void _playHint() {
    final round = ref.read(roundEngineProvider).currentRound;
    if (round == null) return;
    final wordAudio = round.extra['wordAudio']?.toString();
    if (wordAudio == null || wordAudio.isEmpty) return;
    unawaited(ref.read(audioServiceProvider).playQuestion([wordAudio]));
  }

  void _markCompleteOnce() {
    if (_completedMarked) return;
    _completedMarked = true;
    // 不在 build 期间改 provider：放到下一帧。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(ref.read(todayProvider.notifier).completeSay());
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

/// 记录钩子：模板提交 PromptAnswer 之前先落盘（引擎不感知记录层）。
///
/// 顺序安全依赖一条不变量：认一认的三种判定（P/E/F）都会被引擎接受并推进
/// 回合，而 `_enterRound` 每次进新回合都会 reset 防抖锁——所以「先落盘、
/// 引擎后拒绝」的错位在当前流程里不可达（见 say_screen_test 的
/// 「1.5 秒内连续判定两个词」）。若将来复用本模式（听指令 / ASR 自动判定），
/// 必须先确认引擎一定接受该提交，否则改成「引擎接受后再落盘」。
class _RecordingEngine implements RoundEngineApi {
  _RecordingEngine(this._inner, this._onPrompt);

  final RoundEngineApi _inner;
  final void Function(PromptLevel level) _onPrompt;

  @override
  void submitAnswer(AnswerPayload payload) {
    if (payload is PromptAnswer) _onPrompt(payload.level);
    _inner.submitAnswer(payload);
  }

  @override
  void requestHint() => _inner.requestHint();
}

class _SayFinishedView extends StatelessWidget {
  const _SayFinishedView({required this.total, required this.onBack});

  final int total;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.star, size: 90, color: Color(0xFFFFC107)),
          const SizedBox(height: 16),
          const Text(
            '认一认完成！',
            style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text('今天练了 $total 个词。'),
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
