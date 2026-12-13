import '../../content/models/word.dart';
import '../../core/plan/plan_models.dart';
import '../../core/plan/reinforcers.dart';
import '../../core/record/mand_round_log.dart';
import '../../core/record/mastery_evaluator.dart';
import '../../core/record/practice_event.dart';
import '../../core/speech/prompt_level.dart';

/// 单个任务的进度。
class TaskProgress {
  const TaskProgress({
    this.done = false,
    this.skipped = false,
    this.cursor = 0,
  });

  final bool done;
  final bool skipped;

  /// say：已判定词数；mand：已完成轮数（无 log 时兜底）。
  final int cursor;

  /// 完成或跳过都算「今天这件事结束了」。
  bool get finished => done || skipped;

  TaskProgress copyWith({bool? done, bool? skipped, int? cursor}) =>
      TaskProgress(
        done: done ?? this.done,
        skipped: skipped ?? this.skipped,
        cursor: cursor ?? this.cursor,
      );
}

/// 今日运行时状态（由 TodayController 构建，UI 只读）。
class TodayState {
  const TodayState({
    required this.day,
    required this.dayIndex,
    required this.bank,
    required this.wordStatus,
    this.plan,
    this.say = const TaskProgress(),
    this.mand = const TaskProgress(),
    this.instruction = const TaskProgress(),
    this.mandLog = const [],
    this.mandReinforcers = const [],
    this.recentEvents = const [],
    this.reinforcers = defaultReinforcers,
    this.onboarding = false,
  });

  final String day;
  final int dayIndex;
  final WordBank bank;
  final Map<String, WordStatus> wordStatus;
  final DailyPlan? plan;
  final TaskProgress say;
  final TaskProgress mand;
  final TaskProgress instruction;
  final List<MandRoundLog> mandLog;
  final List<String> mandReinforcers;
  final List<PracticeEvent> recentEvents;
  final List<Reinforcer> reinforcers;
  final bool onboarding;

  /// say 任务的目标词（保持计划顺序）。
  List<Word> get sayWords {
    final ids = plan?.taskOf(TaskType.say)?.items ?? const <String>[];
    final result = <Word>[];
    for (final id in ids) {
      final word = bank.byId(id);
      if (word != null) result.add(word);
    }
    return result;
  }

  int get sayWordCount =>
      plan?.taskOf(TaskType.say)?.items.length ?? 0;

  int get mandRoundTarget => plan?.taskOf(TaskType.mand)?.roundTarget ?? 8;

  /// 提要求任务的主动说出次数（P 档）。
  int get spontaneousCount =>
      mandLog.where((e) => e.level == PromptLevel.p).length;

  /// 听指令的目标词 id（来自当日计划，顺序即出题顺序）。
  List<String> get instructionItemIds =>
      plan?.taskOf(TaskType.instruction)?.items ?? const <String>[];

  int get instructionItemCount => instructionItemIds.length;

  /// 听指令步数（1 一步 / 2 两步）。
  int get instructionSteps => plan?.taskOf(TaskType.instruction)?.steps ?? 1;

  /// 某个计划任务的进度。
  TaskProgress progressOf(TaskType type) => switch (type) {
        TaskType.say => say,
        TaskType.mand => mand,
        TaskType.instruction => instruction,
      };

  /// 已完成/已跳过的任务数（跳过不计失败；按计划任务逐一统计，
  /// 旧版两件事计划不会把不存在的 instruction 算进来）。
  int get completedCount =>
      plan?.tasks.where((t) => progressOf(t.type).finished).length ?? 0;

  int get plannedCount => plan?.tasks.length ?? 0;

  /// 今日是否收工（计划内所有任务结束——完成或跳过）。
  bool get isComplete =>
      plan != null && plan!.tasks.every((t) => progressOf(t.type).finished);

  TodayState copyWith({
    String? day,
    int? dayIndex,
    WordBank? bank,
    Map<String, WordStatus>? wordStatus,
    DailyPlan? plan,
    TaskProgress? say,
    TaskProgress? mand,
    TaskProgress? instruction,
    List<MandRoundLog>? mandLog,
    List<String>? mandReinforcers,
    List<PracticeEvent>? recentEvents,
    List<Reinforcer>? reinforcers,
    bool? onboarding,
  }) =>
      TodayState(
        day: day ?? this.day,
        dayIndex: dayIndex ?? this.dayIndex,
        bank: bank ?? this.bank,
        wordStatus: wordStatus ?? this.wordStatus,
        plan: plan ?? this.plan,
        say: say ?? this.say,
        mand: mand ?? this.mand,
        instruction: instruction ?? this.instruction,
        mandLog: mandLog ?? this.mandLog,
        mandReinforcers: mandReinforcers ?? this.mandReinforcers,
        recentEvents: recentEvents ?? this.recentEvents,
        reinforcers: reinforcers ?? this.reinforcers,
        onboarding: onboarding ?? this.onboarding,
      );
}
