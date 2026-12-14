import 'dart:convert';

import '../record/mastery_evaluator.dart';
import 'reinforcers.dart';

enum TaskType {
  say('认一认'),
  mand('要哪个'),
  instruction('听指令');

  const TaskType(this.label);
  final String label;

  static TaskType? tryParse(String? raw) {
    for (final t in TaskType.values) {
      if (t.name == raw) return t;
    }
    return null;
  }
}

/// 当日任务（规格 §8 输出结构）。
class PlanTask {
  const PlanTask({
    required this.type,
    this.items = const [],
    this.targetMinutes = 5,
    this.roundTarget = 0,
    this.reinforcers = const [],
    this.steps = 1,
  });

  final TaskType type;

  /// say / instruction：wordId 列表（顺序即出题顺序）。
  final List<String> items;

  final int targetMinutes;

  /// mand：目标轮数（8）。
  final int roundTarget;

  /// mand：预选强化物 id（2~3 个）。
  final List<String> reinforcers;

  /// instruction：指令步数（1 一步 / 2 两步）；其余任务恒为 1。
  final int steps;

  factory PlanTask.fromJson(Map<String, dynamic> json) => PlanTask(
    type: TaskType.tryParse(json['type']?.toString()) ?? TaskType.say,
    items: (json['items'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList(),
    targetMinutes: (json['targetMinutes'] as num?)?.toInt() ?? 5,
    roundTarget: (json['roundTarget'] as num?)?.toInt() ?? 0,
    reinforcers: (json['reinforcers'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList(),
    steps: (json['steps'] as num?)?.toInt() ?? 1,
  );

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'items': items,
    'targetMinutes': targetMinutes,
    'roundTarget': roundTarget,
    'reinforcers': reinforcers,
    'steps': steps,
  };
}

class DailyPlan {
  const DailyPlan({
    required this.day,
    required this.dayIndex,
    required this.tasks,
  });

  final String day;
  final int dayIndex;
  final List<PlanTask> tasks;

  PlanTask? taskOf(TaskType type) {
    for (final t in tasks) {
      if (t.type == type) return t;
    }
    return null;
  }

  int get totalMinutes => tasks.fold(0, (sum, t) => sum + t.targetMinutes);

  factory DailyPlan.fromJson(Map<String, dynamic> json) => DailyPlan(
    day: json['day']?.toString() ?? '',
    dayIndex: (json['dayIndex'] as num?)?.toInt() ?? 1,
    tasks: (json['tasks'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PlanTask.fromJson)
        .toList(),
  );

  Map<String, dynamic> toJson() => {
    'day': day,
    'dayIndex': dayIndex,
    'tasks': tasks.map((t) => t.toJson()).toList(),
  };
}

/// 排课输入的孩子状态：档位 + 词状态 + 强化物清单（规格 §8）。
class ChildState {
  const ChildState({
    required this.tier,
    required this.wordStatus,
    this.reinforcers = defaultReinforcers,
  });

  final int tier;
  final Map<String, WordStatus> wordStatus;
  final List<Reinforcer> reinforcers;

  WordStatus statusOf(String wordId) =>
      wordStatus[wordId] ?? WordStatus.unlearned;
}

/// 一天的计划完成情况（用于「连续 3 天未完成 → 减 1 词」）。
class DayCompletion {
  const DayCompletion({
    required this.day,
    required this.done,
    required this.total,
  });

  final String day;
  final int done;
  final int total;

  /// 完成定义：完成数 ≥ min(2, 任务数)（规格 §8 规则 5）。
  bool get isComplete => done >= (total < 2 ? total : 2);

  factory DayCompletion.fromJson(Map<String, dynamic> json) => DayCompletion(
    day: json['day']?.toString() ?? '',
    done: (json['done'] as num?)?.toInt() ?? 0,
    total: (json['total'] as num?)?.toInt() ?? 0,
  );

  Map<String, dynamic> toJson() => {'day': day, 'done': done, 'total': total};
}

/// 解码 `today.completions`（按天完成度历史）。
///
/// 外层 key 是落盘时的权威日期：内层 `day` 与 key 不一致（旧数据/迁移）
/// 时以 key 为准，避免解码后按内层 day 重键、覆盖另一天的完成记录。
///
/// 空串、损坏 JSON、非对象 JSON 一律返回空列表；值不是对象的条目跳过。
List<DayCompletion> decodeDayCompletions(String raw) {
  if (raw.isEmpty) return const [];
  try {
    final json = jsonDecode(raw);
    if (json is! Map<String, dynamic>) return const [];
    return [
      for (final entry in json.entries)
        if (entry.value is Map<String, dynamic>)
          DayCompletion.fromJson({
            ...(entry.value as Map<String, dynamic>),
            'day': entry.key,
          }),
    ];
  } catch (_) {
    return const [];
  }
}

/// 编码完成度历史：以 `day` 为键，重复 day 后者覆盖（与落盘格式一致）。
String encodeDayCompletions(Iterable<DayCompletion> values) =>
    jsonEncode({for (final value in values) value.day: value.toJson()});
