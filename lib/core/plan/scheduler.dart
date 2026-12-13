import 'dart:math' as math;

import '../../content/models/word.dart';
import '../record/mastery_evaluator.dart';
import '../record/practice_event.dart';
import 'day_utils.dart';
import 'instruction_rules.dart';
import 'instruction_specs.dart';
import 'plan_models.dart';
import 'reinforcers.dart';

/// 排课规则引擎（规格 §8）：纯函数、无 IO、可独立测试。
///
/// 产出当日三件事：say（认一认）+ mand（要哪个）+ instruction（听指令）。
DailyPlan planFor({
  required String day,
  required int dayIndex,
  required ChildState child,
  required List<PracticeEvent> recent,
  required WordBank bank,
  required List<DayCompletion> recentCompletions,
  int instructionSteps = 1,
  math.Random? rng,
}) {
  final random = rng ?? math.Random(day.hashCode);
  final target =
      _sayTarget(recentCompletions.where((d) => d.day != day).toList());

  var pool =
      bank.words.where((w) => w.tier == child.tier && !w.disabled).toList();
  if (pool.isEmpty) {
    pool = bank.words.where((w) => !w.disabled).toList();
  }
  if (pool.isEmpty) {
    // 规格 §8 规则 1：mand 雷打不动，词库为空也必须产出当日计划。
    // say / instruction 保留空任务以维持今日页固定渲染三张卡的结构。
    return DailyPlan(
      day: day,
      dayIndex: dayIndex,
      tasks: [
        const PlanTask(type: TaskType.say),
        PlanTask(
          type: TaskType.mand,
          targetMinutes: 5,
          roundTarget: 8,
          reinforcers: _pickReinforcers(child.reinforcers, dayIndex),
        ),
        PlanTask(type: TaskType.instruction, steps: instructionSteps),
      ],
    );
  }

  final mastered = <Word>[];
  final learning = <Word>[];
  final unlearned = <Word>[];
  for (final w in pool) {
    switch (child.statusOf(w.wordId)) {
      case WordStatus.mastered:
        mastered.add(w);
      case WordStatus.learning:
        learning.add(w);
      case WordStatus.unlearned:
        unlearned.add(w);
    }
  }

  final review = _reviewWords(mastered, recent, day);
  final picked = <Word>[];
  // 只排「学习中 + 新词 + 1 个复习」；不用已掌握词凑数（避免浪费时间）。
  var total = math.min(
    target,
    learning.length + unlearned.length + (review.isEmpty ? 0 : 1),
  );
  if (total == 0) total = math.min(1, pool.length);
  if (review.isNotEmpty) picked.add(review.first);

  final remaining = total - picked.length;
  final learningQuota = (remaining * 0.7).floor();
  final newQuota = remaining - learningQuota;
  _takeInto(picked, learning, learningQuota, random);
  _takeInto(picked, unlearned, newQuota, random);
  var shortfall = total - picked.length;
  if (shortfall > 0) {
    shortfall -= _takeInto(picked, learning, shortfall, random);
  }
  if (shortfall > 0) {
    shortfall -= _takeInto(picked, unlearned, shortfall, random);
  }
  if (shortfall > 0) {
    _takeInto(picked, mastered, shortfall, random);
  }

  final ordered = _interleaveByCategory(picked);
  final reinforcers = _pickReinforcers(child.reinforcers, dayIndex);

  // 听指令：目标取「已掌握 + 学习中」词池，与认一认的选词规则相互独立；
  // 步数按升级/回退规则从当前值推导（只在生成计划时计算，当天计划不重排）。
  final steps = nextInstructionSteps(
    current: instructionSteps,
    recent: recent,
    day: day,
  );
  final instructionSpecs = buildInstructionSpecs(
    day: day,
    steps: steps,
    bank: bank,
    wordStatus: child.wordStatus,
    sayWordIds: ordered.map((w) => w.wordId).toList(),
  );

  return DailyPlan(
    day: day,
    dayIndex: dayIndex,
    tasks: [
      PlanTask(
        type: TaskType.say,
        items: ordered.map((w) => w.wordId).toList(),
        targetMinutes: 5,
      ),
      PlanTask(
        type: TaskType.mand,
        targetMinutes: 5,
        roundTarget: 8,
        reinforcers: reinforcers,
      ),
      PlanTask(
        type: TaskType.instruction,
        items: instructionSpecs.map((s) => s.word.wordId).toList(),
        targetMinutes: 5,
        steps: steps,
      ),
    ],
  );
}

/// 连续 3 天未完成 → 减 1 词；恢复完成 3 天后加回（规格 §8 规则 5）。
/// 只统计有完成记录的日子：整天没打开 App 不算「未完成」。
int _sayTarget(List<DayCompletion> history) {
  var target = 8;
  var incompleteRun = 0;
  var completeRun = 0;
  final sorted = [...history]..sort((a, b) => a.day.compareTo(b.day));
  for (final d in sorted) {
    if (d.isComplete) {
      completeRun++;
      incompleteRun = 0;
      if (completeRun >= 3) target = 8;
    } else {
      incompleteRun++;
      completeRun = 0;
      if (incompleteRun >= 3) target = 7;
    }
  }
  return target;
}

/// 已掌握词每 3 天抽 1 个复习（规格 §8 规则 3）。
/// 返回按「最久未复习」升序排列的候选，调用方只取第 1 个。
List<Word> _reviewWords(
  List<Word> mastered,
  List<PracticeEvent> recent,
  String day,
) {
  if (mastered.isEmpty) return const [];
  final cutoff = parseDay(day).subtract(const Duration(days: 3));
  final lastSeen = <String, DateTime>{};
  for (final e in recent) {
    if (e.taskType != 'say') continue;
    final ts = DateTime.tryParse(e.ts);
    if (ts == null) continue;
    final prev = lastSeen[e.targetId];
    if (prev == null || ts.isAfter(prev)) lastSeen[e.targetId] = ts;
  }
  final due = mastered.where((w) {
    final seen = lastSeen[w.wordId];
    return seen == null ||
        seen.isBefore(cutoff) ||
        seen.isAtSameMomentAs(cutoff);
  }).toList()
    ..sort((a, b) {
      final at = lastSeen[a.wordId] ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bt = lastSeen[b.wordId] ?? DateTime.fromMillisecondsSinceEpoch(0);
      return at.compareTo(bt);
    });
  return due;
}

int _takeInto(
  List<Word> picked,
  List<Word> source,
  int count,
  math.Random random,
) {
  if (count <= 0) return 0;
  final pickedIds = picked.map((w) => w.wordId).toSet();
  final candidates = source
      .where((w) => !pickedIds.contains(w.wordId))
      .toList()
    ..shuffle(random);
  final take = math.min(count, candidates.length);
  picked.addAll(candidates.take(take));
  return take;
}

/// 同类词轮转（规格 §8 规则 4）：每次优先取剩余最多的类别，
/// 剩余数相同时优先换类别；已连续 4 个同类时强制换类（无可换时放宽）。
List<Word> _interleaveByCategory(List<Word> words) {
  final byCategory = <String, List<Word>>{};
  for (final w in words) {
    byCategory.putIfAbsent(w.categoryId, () => []).add(w);
  }
  final categories = byCategory.keys.toList()..sort();
  final result = <Word>[];
  String? lastCategory;
  var runLength = 0;
  while (result.length < words.length) {
    String? chosen;
    var bestRemaining = -1;
    for (final c in categories) {
      final remaining = byCategory[c]!.length;
      if (remaining == 0) continue;
      if (runLength >= 4 && c == lastCategory) continue;
      final better = remaining > bestRemaining ||
          (remaining == bestRemaining &&
              c != lastCategory &&
              (chosen == null || chosen == lastCategory));
      if (better) {
        chosen = c;
        bestRemaining = remaining;
      }
    }
    if (chosen == null) {
      for (final c in categories) {
        if (byCategory[c]!.isNotEmpty) {
          chosen = c;
          break;
        }
      }
    }
    if (chosen == null) break;
    final word = byCategory[chosen]!.removeAt(0);
    result.add(word);
    if (chosen == lastCategory) {
      runLength++;
    } else {
      lastCategory = chosen;
      runLength = 1;
    }
  }
  return result;
}

List<String> _pickReinforcers(List<Reinforcer> all, int dayIndex) {
  final source = all.isEmpty ? defaultReinforcers : all;
  if (source.isEmpty) return const [];
  final start = dayIndex % source.length;
  return List.generate(
    math.min(3, source.length),
    (i) => source[(start + i) % source.length].id,
  );
}
