import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../content/models/word.dart';
import '../../content/word_bank_repository.dart';
import '../../core/clock.dart';
import '../../core/plan/day_utils.dart';
import '../../core/plan/plan_models.dart';
import '../../core/plan/reinforcers.dart';
import '../../core/plan/scheduler.dart';
import '../../core/record/mand_round_log.dart';
import '../../core/record/mastery_evaluator.dart';
import '../../core/record/practice_event.dart';
import '../../core/record/record_store.dart';
import '../../core/record/skip_day_log.dart';
import '../../core/storage/prefs_service.dart';
import '../../core/storage/storage_keys.dart';
import 'today_state.dart';

/// 今日计划与进度（规格 §11.4 数据流的中枢）。
///
/// 职责：
/// - 启动加载近 90 天记录 → 掌握判定 → 今日计划（无则生成并持久化）；
/// - 首次使用引导（勾选已会词）；
/// - 认一认游标、要哪个轮次日志、任务完成/跳过；
/// - 跨天自动重算，完成历史用于「连续 3 天未完成 → 减 1 词」。
class TodayController extends AsyncNotifier<TodayState> {
  @override
  Future<TodayState> build() async {
    ref.keepAlive();
    final bank = await ref.watch(wordBankProvider.future);
    return _load(bank);
  }

  /// 组装今日状态（原 build() 的主体，行为不变）。
  ///
  /// 重置也走这条路径：今天的记录删掉后，词状态回退、recentEvents 变干净
  /// 都是「重新加载」的副产物，不需要第二套逻辑。
  Future<TodayState> _load(WordBank rawBank) async {
    final prefs = ref.read(sharedPrefsProvider);
    // 停用覆盖统一在此应用：排课、认一认、听指令、勾选页看到同一状态。
    final bank = applyDisabled(
      rawBank,
      prefs.getStringList(StorageKeys.wordsDisabled).toSet(),
    );
    final store = ref.read(recordStoreProvider);
    final now = ref.read(nowProvider)();
    final day = dayString(now);
    final firstDay = prefs.getString(StorageKeys.profileFirstDay);
    final seeded = prefs.getStringList(StorageKeys.seedMasteredWords).toSet();
    final events = await store.loadRange(
      fromDay: shiftDay(day, -90),
      toDay: day,
    );
    final statuses = MasteryEvaluator.evaluateAll(bank.words, events, seeded);
    final reinforcers = defaultReinforcers;

    if (firstDay.isEmpty) {
      return TodayState(
        day: day,
        dayIndex: 1,
        bank: bank,
        wordStatus: statuses,
        recentEvents: events,
        reinforcers: reinforcers,
        onboarding: true,
      );
    }

    final dayIndex = dayIndexSince(firstDay, day);
    var plan = _readSavedPlan(prefs, day);
    if (plan == null) {
      plan = await _generatePlan(
        day: day,
        dayIndex: dayIndex,
        bank: bank,
        statuses: statuses,
        recent: events,
        reinforcers: reinforcers,
      );
      await _resetTodayKeys(prefs, plan);
      await _writeCompletion(prefs, plan, 0);
    }

    final mandLog = _decodeMandLog(prefs.getString(StorageKeys.todayMandLog));
    return TodayState(
      day: day,
      dayIndex: dayIndex,
      bank: bank,
      wordStatus: statuses,
      plan: plan,
      say: TaskProgress(
        done: prefs.getBool(StorageKeys.todaySayDone),
        cursor: prefs.getInt(StorageKeys.todaySayCursor),
      ),
      mand: TaskProgress(
        done: prefs.getBool(StorageKeys.todayMandDone),
        skipped: prefs.getBool(StorageKeys.todayMandSkipped),
      ),
      instruction: TaskProgress(
        done: prefs.getBool(StorageKeys.todayInstructionDone),
        skipped: prefs.getBool(StorageKeys.todayInstructionSkipped),
        cursor: prefs.getInt(StorageKeys.todayInstructionCursor),
      ),
      mandLog: mandLog,
      mandReinforcers: prefs.getStringList(StorageKeys.todayMandReinforcers),
      recentEvents: events,
      reinforcers: reinforcers,
    );
  }

  /// 首次使用：写入首日与已会词，生成今天的计划。
  Future<void> completeOnboarding(Set<String> seededWordIds) async {
    final s = state.value;
    if (s == null) return;
    final prefs = ref.read(sharedPrefsProvider);
    // 词库页勾选的「已会」可能早于引导完成写入，合并而非覆盖，避免丢失。
    final existingSeeded = prefs
        .getStringList(StorageKeys.seedMasteredWords)
        .toSet();
    final mergedSeeded = {...existingSeeded, ...seededWordIds};
    final statuses = MasteryEvaluator.evaluateAll(
      s.bank.words,
      s.recentEvents,
      mergedSeeded,
    );
    final plan = await _generatePlan(
      day: s.day,
      dayIndex: 1,
      bank: s.bank,
      statuses: statuses,
      recent: s.recentEvents,
      reinforcers: s.reinforcers,
    );
    await prefs.setString(StorageKeys.profileFirstDay, s.day);
    await prefs.setStringList(
      StorageKeys.seedMasteredWords,
      mergedSeeded.toList(),
    );
    await _resetTodayKeys(prefs, plan);
    await _writeCompletion(prefs, plan, 0);
    state = AsyncData(
      s.copyWith(
        onboarding: false,
        dayIndex: 1,
        plan: plan,
        wordStatus: statuses,
        say: const TaskProgress(),
        mand: const TaskProgress(),
        mandLog: const [],
      ),
    );
  }

  /// 认一认判定一次：游标 +1；走完自动置完成。
  Future<void> advanceSay() async {
    final s = state.value;
    if (s == null || s.plan == null) return;
    final total = s.sayWordCount;
    final cursor = math.min(s.say.cursor + 1, total);
    final say = s.say.copyWith(
      cursor: cursor,
      done: s.say.done || cursor >= total,
    );
    final next = s.copyWith(say: say);
    state = AsyncData(next);
    final prefs = ref.read(sharedPrefsProvider);
    await prefs.setInt(StorageKeys.todaySayCursor, cursor);
    if (say.done) {
      await prefs.setBool(StorageKeys.todaySayDone, true);
    }
    await _writeCompletion(prefs, s.plan!, next.completedCount);
  }

  Future<void> completeSay() async {
    final s = state.value;
    if (s == null || s.plan == null || s.say.done) return;
    final next = s.copyWith(say: s.say.copyWith(done: true));
    state = AsyncData(next);
    final prefs = ref.read(sharedPrefsProvider);
    await prefs.setBool(StorageKeys.todaySayDone, true);
    await _writeCompletion(prefs, s.plan!, next.completedCount);
  }

  /// 要哪个：每轮结束写入日志；满 8 轮自动完成。
  Future<void> recordMandRound(
    List<MandRoundLog> log,
    List<String> reinforcers,
  ) async {
    final s = state.value;
    if (s == null || s.plan == null) return;
    final mand = s.mand.copyWith(
      done: s.mand.done || log.length >= s.mandRoundTarget,
    );
    final next = s.copyWith(
      mandLog: log,
      mand: mand,
      mandReinforcers: reinforcers,
    );
    state = AsyncData(next);
    final prefs = ref.read(sharedPrefsProvider);
    await prefs.setString(
      StorageKeys.todayMandLog,
      jsonEncode(log.map((e) => e.toJson()).toList()),
    );
    await prefs.setStringList(StorageKeys.todayMandReinforcers, reinforcers);
    if (mand.done) {
      await prefs.setBool(StorageKeys.todayMandDone, true);
    }
    await _writeCompletion(prefs, s.plan!, next.completedCount);
  }

  Future<void> completeMand() async {
    final s = state.value;
    if (s == null || s.plan == null || s.mand.done) return;
    final next = s.copyWith(mand: s.mand.copyWith(done: true));
    state = AsyncData(next);
    final prefs = ref.read(sharedPrefsProvider);
    await prefs.setBool(StorageKeys.todayMandDone, true);
    await _writeCompletion(prefs, s.plan!, next.completedCount);
  }

  /// 跳过顺延：当天不做，不计失败（算今日任务结束）。
  ///
  /// 跳过日按**时钟日**记录（与饱和判断同一口径）：跨零点未重载时，
  /// 计划日可能还是昨天，但用户是在今天跳过。
  ///
  /// 先落盘再更新状态：`todayHintsProvider` 监听状态变化重算饱和提示，
  /// 若先改状态，重算会读到尚未写入的旧 skipDays，连续 3 天提示当次丢失。
  Future<void> skipMand() async {
    final s = state.value;
    if (s == null || s.plan == null) return;
    final prefs = ref.read(sharedPrefsProvider);
    // 跨天保留跳过日，用于「连续跳过 3 天」的饱和判断。
    final day = dayString(ref.read(nowProvider)());
    final skipDays = addSkipDay(
      decodeSkipDays(prefs.getString(StorageKeys.mandSkipDays)),
      day,
    );
    await prefs.setString(StorageKeys.mandSkipDays, encodeSkipDays(skipDays));
    await prefs.setBool(StorageKeys.todayMandSkipped, true);

    final next = s.copyWith(mand: s.mand.copyWith(skipped: true));
    state = AsyncData(next);
    await _writeCompletion(prefs, s.plan!, next.completedCount);
  }

  Future<void> setMandReinforcers(List<String> ids) async {
    final s = state.value;
    if (s == null) return;
    state = AsyncData(s.copyWith(mandReinforcers: ids));
    await ref
        .read(sharedPrefsProvider)
        .setStringList(StorageKeys.todayMandReinforcers, ids);
  }

  /// 听指令判定一次：游标 +1；走完自动置完成。
  Future<void> advanceInstruction() async {
    final s = state.value;
    if (s == null || s.plan == null) return;
    final total = s.instructionItemCount;
    final cursor = math.min(s.instruction.cursor + 1, total);
    final instruction = s.instruction.copyWith(
      cursor: cursor,
      done: s.instruction.done || cursor >= total,
    );
    final next = s.copyWith(instruction: instruction);
    state = AsyncData(next);
    final prefs = ref.read(sharedPrefsProvider);
    await prefs.setInt(StorageKeys.todayInstructionCursor, cursor);
    if (instruction.done) {
      await prefs.setBool(StorageKeys.todayInstructionDone, true);
    }
    await _writeCompletion(prefs, s.plan!, next.completedCount);
  }

  Future<void> completeInstruction() async {
    final s = state.value;
    if (s == null || s.plan == null || s.instruction.done) return;
    final next = s.copyWith(instruction: s.instruction.copyWith(done: true));
    state = AsyncData(next);
    final prefs = ref.read(sharedPrefsProvider);
    await prefs.setBool(StorageKeys.todayInstructionDone, true);
    await _writeCompletion(prefs, s.plan!, next.completedCount);
  }

  /// 跳过顺延：当天不做听指令，不计失败（算今日任务结束）。
  Future<void> skipInstruction() async {
    final s = state.value;
    if (s == null || s.plan == null) return;
    final next = s.copyWith(instruction: s.instruction.copyWith(skipped: true));
    state = AsyncData(next);
    final prefs = ref.read(sharedPrefsProvider);
    await prefs.setBool(StorageKeys.todayInstructionSkipped, true);
    await _writeCompletion(prefs, s.plan!, next.completedCount);
  }

  /// 重置今日计划：当作今天没练过（设计文档 §4）。
  ///
  /// 保留 today.day / today.plan（同一批词、同一个 dayIndex），清进度与
  /// 今天的记录后按现计划重新加载。重载走 _load 而非 invalidateSelf：
  /// 界面不闪 loading，也不会瞬间回显旧的「已完成」。
  Future<void> resetToday() async {
    final s = state.value;
    if (s == null || s.plan == null) return;
    final prefs = ref.read(sharedPrefsProvider);
    await _clearTodayProgress(prefs, s.day);
    // 完成数归零与 30 天裁剪复用日常打卡同一条路径。
    await _writeCompletion(prefs, s.plan!, 0);
    await ref.read(recordStoreProvider).deleteDay(s.day);
    // guard 只兜住这次「重新加载」：失败时 state 变 AsyncError，
    // 今日页走既有的「加载失败 + 重试」，不会静默卡在旧状态。
    // 上面的 prefs 写入与 deleteDay 在 guard 之外——那里出错会在状态
    // 刷新之前直接抛出，不会被这段兜住。
    state = await AsyncValue.guard(() => _load(s.bank));
  }

  // ---- 持久化辅助 ----

  DailyPlan? _readSavedPlan(PrefsService prefs, String day) {
    if (prefs.getString(StorageKeys.todayDay) != day) return null;
    final raw = prefs.getString(StorageKeys.todayPlan);
    if (raw.isEmpty) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return null;
      return DailyPlan.fromJson(json);
    } catch (_) {
      return null;
    }
  }

  Future<void> _resetTodayKeys(PrefsService prefs, DailyPlan plan) async {
    await prefs.setString(StorageKeys.todayDay, plan.day);
    await prefs.setString(StorageKeys.todayPlan, jsonEncode(plan.toJson()));
    await _clearTodayProgress(prefs, plan.day);
  }

  /// 清空今日进度键（两条重置路径共用：跨天重排与手动重置）。
  ///
  /// [day] 是要清理的「计划日」，由调用方传入：跨天重排传 `plan.day`，
  /// 手动重置传状态的 `s.day`。跳过日既可能写在计划日（旧数据/同日），
  /// 也可能写在时钟日（跨零点后跳过），两处都清，避免重置后提示复活。
  Future<void> _clearTodayProgress(PrefsService prefs, String day) async {
    await prefs.setInt(StorageKeys.todaySayCursor, 0);
    await prefs.setBool(StorageKeys.todaySayDone, false);
    await prefs.setBool(StorageKeys.todayMandDone, false);
    await prefs.setBool(StorageKeys.todayMandSkipped, false);
    await prefs.setString(StorageKeys.todayMandLog, '[]');
    await prefs.setStringList(StorageKeys.todayMandReinforcers, const []);
    await prefs.setInt(StorageKeys.todayInstructionCursor, 0);
    await prefs.setBool(StorageKeys.todayInstructionDone, false);
    await prefs.setBool(StorageKeys.todayInstructionSkipped, false);
    // 「重置今日计划」撤回计划日与时钟日的跳过记录；跨天重排时两者相同。
    final clockDay = dayString(ref.read(nowProvider)());
    var skipDays = removeSkipDay(
      decodeSkipDays(prefs.getString(StorageKeys.mandSkipDays)),
      day,
    );
    if (clockDay != day) skipDays = removeSkipDay(skipDays, clockDay);
    await prefs.setString(StorageKeys.mandSkipDays, encodeSkipDays(skipDays));
  }

  /// 生成当日计划（引导完成与跨天重排共用）。
  ///
  /// 听指令步数：读 prefs 当前值传给排课，并把排课结果的 steps 写回
  /// （升级/回退只在生成计划时发生，当天已存的计划不重排）。
  Future<DailyPlan> _generatePlan({
    required String day,
    required int dayIndex,
    required WordBank bank,
    required Map<String, WordStatus> statuses,
    required List<PracticeEvent> recent,
    required List<Reinforcer> reinforcers,
  }) async {
    final prefs = ref.read(sharedPrefsProvider);
    final currentSteps = prefs.getInt(
      StorageKeys.settingsInstructionSteps,
      fallback: 1,
    );
    final plan = planFor(
      day: day,
      dayIndex: dayIndex,
      child: ChildState(
        tier: prefs.getInt(StorageKeys.settingsTier, fallback: 2),
        wordStatus: statuses,
        reinforcers: reinforcers,
      ),
      recent: recent,
      bank: bank,
      recentCompletions: _readCompletions(prefs),
      instructionSteps: currentSteps,
    );
    await prefs.setInt(
      StorageKeys.settingsInstructionSteps,
      plan.taskOf(TaskType.instruction)?.steps ?? currentSteps,
    );
    return plan;
  }

  /// 写当日完成度（done/total），并只保留近 30 天。
  ///
  /// 编解码复用 [decodeDayCompletions]/[encodeDayCompletions]（进步页共用），
  /// 落盘格式不变。
  Future<void> _writeCompletion(
    PrefsService prefs,
    DailyPlan plan,
    int done,
  ) async {
    final map = {
      for (final completion in _readCompletions(prefs))
        completion.day: completion,
    };
    map[plan.day] = DayCompletion(
      day: plan.day,
      done: done,
      total: plan.tasks.length,
    );
    final cutoff = shiftDay(plan.day, -30);
    map.removeWhere((day, _) => day.compareTo(cutoff) < 0);
    await prefs.setString(
      StorageKeys.todayCompletions,
      encodeDayCompletions(map.values),
    );
  }

  List<DayCompletion> _readCompletions(PrefsService prefs) =>
      decodeDayCompletions(prefs.getString(StorageKeys.todayCompletions));

  List<MandRoundLog> _decodeMandLog(String raw) {
    if (raw.isEmpty || raw == '[]') return const [];
    try {
      final json = jsonDecode(raw);
      if (json is! List) return const [];
      return json
          .whereType<Map<String, dynamic>>()
          .map(MandRoundLog.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }
}

final todayProvider = AsyncNotifierProvider<TodayController, TodayState>(
  TodayController.new,
);
