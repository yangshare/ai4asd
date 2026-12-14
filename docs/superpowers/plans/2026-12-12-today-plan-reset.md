# 今日计划重置 · 实现计划

> **面向 AI 代理的工作者：** 必需子技能：使用 superpowers:subagent-driven-development（推荐）或 superpowers:executing-plans 逐任务实现此计划。步骤使用复选框（`- [ ]`）语法来跟踪进度。

**目标：** 今日计划页增加「重置今日计划」：清掉今天的进度与训练记录，词不变，从头再练一遍（误点纠错 + 开发期反复走全流程）。

**架构：** 三层定点扩展，`RecordStore` 增加按天删除能力（Json 删当天文件、InMemory 过滤内存）；`TodayController` 把 `build()` 的组装逻辑抽成 `_load(bank)`，新增 `resetToday()` 复用同一条加载路径（不 `invalidateSelf`：界面不闪 loading、不瞬回旧「已完成」）；入口是今日计划页 AppBar 的 ⋮ 菜单 + 二次确认弹窗，不在孩子的主动线上。

**技术栈：** Flutter 3.50.2 / Dart 3.14.2、Riverpod 3、shared_preferences；TDD；每任务一 commit；`package:material_ui/material_ui.dart`（Flutter 3.50 已弃用 `material.dart`，`import 'package:flutter/material.dart'` 会报 deprecation）。

**规格：** `docs/superpowers/specs/2026-12-12-today-plan-reset-design.md`（上游：`2026-12-12-ai4asd-daily-coach-design.md` §5）

---

## 范围边界（先读，防止做多）

设计文档 §4 明确不做，本计划一起不做：

| 不做 | 原因 |
|---|---|
| 换词 / 重跑排课 | 今天的计划是 `Random(day.hashCode)` 种子生成的；保留 `today.plan` 就保证「同一批词」 |
| 撤销 / 回收站 | 重置就是主动丢弃，没有恢复路径 |
| 家长算术门禁 | 单用户自用 App，二次确认足够；孩子误点要连过两关 |
| debug-only 开关 | 不存在「正式用户」，测试便利与纠错便利是同一个人受益 |
| 清其他日期的记录 / 动 `profile.firstDay`、`words.seedMastered`、设置项 | 重置只影响今天 |

**基线（2026-12-12 18:06 实测，dev@70764cc）：** `flutter test` = 106 个用例全部通过。注意：写计划时基线是 103（dev@a685bea），期间另一会话提交了 `70764cc`（record 追加串行化 + 原子写），带来 3 个新用例并改动了 `json_record_store.dart` 的 `append`。**并发会话可能继续改变用例总数**——各任务里的用例数是核对参考，不是硬门槛；以「`All tests passed` + 本计划新增的 9 个用例都通过」为准。若执行时基线不是全绿，**先停下来报告**，不要在本计划里顺手修无关失败。

## 执行前准备

1. **建专用 worktree**（superpowers:using-git-worktrees）：当前工作区有与本计划无关的未提交改动（`lib/app/router.dart`、`lib/features/mand/mand_screen.dart`、`lib/features/training/setting_panel.dart`、`test/mand_screen_test.dart` 及两个未跟踪测试文件），不要把它们混进本次提交。从 `dev` 切一个 worktree，名称建议 `today-plan-reset`。
2. **确认命令可用**：仓库根目录执行 `flutter test test/record_store_test.dart`，应 PASS（Flutter 3.50.2 在 PATH；`mumu.bat` 里写的 SDK 是 `E:\flutter`）。
3. 所有命令都在 **repo 根目录**执行。

## 文件结构（先锁定分解决策）

**不新增源文件**，全部是既有文件的定点扩展：

| 文件 | 职责 / 本次变化 |
|---|---|
| `lib/core/record/record_store.dart` | 记录仓库接口 + provider；增加 `deleteDay(String day)` |
| `lib/core/record/json_record_store.dart` | 按天 JSON 文件实现；`deleteDay` 删当天 `<day>.json`（不存在即成功，**不走** `.bad` 隔离） |
| `test/support/test_data.dart` | `InMemoryRecordStore`；`deleteDay` 按 day 过滤 `events` |
| `lib/features/today/today_controller.dart` | 抽 `_load(WordBank bank)`；新增 `resetToday()` |
| `lib/features/today/today_screen.dart` | AppBar ⋮ 菜单（仅 `plan != null` 显示）+ 确认框 + SnackBar |
| `test/record_store_test.dart` | `deleteDay` 用例：Json 删当天、文件/目录不存在静默成功、InMemory 只清当天 |
| `test/today_controller_test.dart` | `resetToday` 用例：清理语义 + 词不变 + 词状态回退 + 幂等/引导期空操作 |
| `test/today_screen_test.dart` | ⋮ 菜单用例：确认重置、取消不改状态、首次引导不显示 |
| `test/today_flow_test.dart` | 端到端：完成 → 重置 → 再完成，记录仍 8+8 而非 16+16 |

## 任务分解说明（为什么是 3 个任务）

- 任务 1 = 数据层能按天删除；任务 2 = 状态层能重置。两者各自可独立测试，不依赖 UI，审查者可以分别否掉（例如「deleteDay 该不该留 `.bad`」 vs 「重置该不该重跑 `_load`」）。
- 任务 3 = 用户可见交付物（入口 + 端到端证据）。**端到端测试与 UI 放同一任务**：入口不存在时它必然红（找不到 ⋮），拆出去会得到一个「一写就绿」的假 TDD 任务。

---

## Task 1：记录仓库支持按天删除

**文件：**
- 修改：`lib/core/record/record_store.dart`（接口）
- 修改：`lib/core/record/json_record_store.dart`（实现）
- 修改：`test/support/test_data.dart`（`InMemoryRecordStore` 实现）
- 测试：`test/record_store_test.dart`

- [x] **步骤 1：编写失败的测试**

在 `test/record_store_test.dart` 顶部 import 区加一行（写在 `package:ai4asd/...` 分组之后）：

```dart
import 'support/test_data.dart';
```

在 `main()` 的最后一个 `test(...)`（「损坏文件同日追加：隔离旧文件并写入新事件」）之后、`main()` 的右括号之前追加：

```dart
  test('deleteDay：删掉当天文件，其他日期不受影响', () async {
    final store = JsonRecordStore(root: dir);
    await store.append(event(ts: '2026-12-11T20:00:00', day: '2026-12-11', target: 'a'));
    await store.append(event(ts: '2026-12-12T09:00:00', day: '2026-12-12', target: 'b'));

    await store.deleteDay('2026-12-12');

    expect(File('${dir.path}/2026-12-12.json').existsSync(), isFalse);
    expect(File('${dir.path}/2026-12-11.json').existsSync(), isTrue);
    final all = await store.loadRange(fromDay: '2026-12-11', toDay: '2026-12-12');
    expect(all.map((e) => e.targetId), ['a']);
  });

  test('deleteDay：文件或目录不存在时静默成功，可重复调用', () async {
    final store = JsonRecordStore(root: Directory('${dir.path}/missing'));
    await store.deleteDay('2026-12-12');
    await store.deleteDay('2026-12-12');
    expect(
      await store.loadRange(fromDay: '2026-12-01', toDay: '2026-12-31'),
      isEmpty,
    );
  });

  test('deleteDay：InMemory 实现只清当天', () async {
    final store = InMemoryRecordStore()
      ..events.add(event(ts: '2026-12-11T20:00:00', day: '2026-12-11', target: 'a'))
      ..events.add(event(ts: '2026-12-12T09:00:00', day: '2026-12-12', target: 'b'));

    await store.deleteDay('2026-12-12');

    expect(store.events.map((e) => e.day), ['2026-12-11']);
  });
```

- [x] **步骤 2：运行测试验证失败**

运行：`flutter test test/record_store_test.dart -v`
预期：FAIL，编译错误 `The method 'deleteDay' isn't defined for the type 'JsonRecordStore'`（`InMemoryRecordStore` 同样报错）。

- [x] **步骤 3：给接口加 `deleteDay`**

修改 `lib/core/record/record_store.dart`，在 `append` 之后加：

```dart
  /// 删除某天的记录（重置今日计划用）：当天文件不存在视为成功。
  ///
  /// 主动丢弃，**不走** `.bad` 隔离——隔离是给损坏文件保留现场的；
  /// `.bad` 文件本就不参与 loadRange，重置不动它们。
  Future<void> deleteDay(String day);
```

- [x] **步骤 4：实现 `JsonRecordStore.deleteDay`**

在 `lib/core/record/json_record_store.dart` 的 `append` 之后加（与文件内其他文件操作一致，用同步 IO；文件不存在时不抛异常）：

```dart
  @override
  Future<void> deleteDay(String day) async {
    final file = File('${root.path}${Platform.pathSeparator}$day.json');
    if (file.existsSync()) file.deleteSync();
  }
```

- [x] **步骤 5：实现 `InMemoryRecordStore.deleteDay`**

在 `test/support/test_data.dart` 的 `loadRange` 之后加：

```dart
  @override
  Future<void> deleteDay(String day) async =>
      events.removeWhere((e) => e.day == day);
```

- [x] **步骤 6：运行测试验证通过**

运行：`flutter test test/record_store_test.dart -v`
预期：PASS（该文件现有 8 个用例 + 新增 3 个 = 11 个）。

- [x] **步骤 7：Commit**

```powershell
git add lib/core/record/record_store.dart lib/core/record/json_record_store.dart test/support/test_data.dart test/record_store_test.dart
git commit -m "feat(record): 记录仓库支持按天删除" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## Task 2：TodayController 抽 `_load` + 新增 `resetToday`

**文件：**
- 修改：`lib/features/today/today_controller.dart`
- 测试：`test/today_controller_test.dart`

- [x] **步骤 1：编写失败的测试**

在 `test/today_controller_test.dart` 顶部 import 区补三个 import（`dart:convert` 放最前，`package:...` 分组内按路径排序）：

```dart
import 'dart:convert';
```
```dart
import 'package:ai4asd/core/record/mastery_evaluator.dart';
import 'package:ai4asd/core/record/practice_event.dart';
```

在 `void main()` 之前加一个读回完成度的小工具（复用 `_writeCompletion` 的落盘格式）：

```dart
/// 读回 today.completions（与 _writeCompletion 落盘格式一致）。
Map<String, DayCompletion> readCompletions(ProviderContainer container) {
  final raw =
      container.read(sharedPrefsProvider).getString(StorageKeys.todayCompletions);
  final json = jsonDecode(raw) as Map<String, dynamic>;
  return {
    for (final e in json.entries)
      e.key: DayCompletion.fromJson(e.value as Map<String, dynamic>),
  };
}
```

在 `main()` 内、最后一个 `test(...)`（「跨天：重新生成计划，dayIndex+1，旧完成记录留档」）之后追加：

```dart
  test('重置今日计划：清进度与今天记录，词不变，词状态按剩余记录重推', () async {
    final store = InMemoryRecordStore();
    final container = await makeContainer(store: store);
    await container.read(todayProvider.future);
    await container.read(todayProvider.notifier).completeOnboarding({});

    final sayIds = container
        .read(todayProvider)
        .value!
        .plan!
        .taskOf(TaskType.say)!
        .items;
    final first = sayIds.first;

    // 昨天 1 次 P（词已进入学习中）+ 今天每个词 2 次 P（推成已掌握）。
    await store.append(PracticeEvent(
      ts: '2026-12-11T10:00:00.000',
      day: '2026-12-11',
      taskType: 'say',
      targetId: first,
      promptLevel: PromptLevel.p,
    ));
    for (final id in sayIds) {
      for (var i = 0; i < 2; i++) {
        await store.append(PracticeEvent(
          ts: '2026-12-12T10:0$i:00.000',
          day: '2026-12-12',
          taskType: 'say',
          targetId: id,
          promptLevel: PromptLevel.p,
        ));
      }
    }

    // 重载：让 wordStatus / recentEvents 反映刚写入的记录
    //（认一认页正是边判边落盘，重进任务时重新加载）。
    container.invalidate(todayProvider);
    var state = await container.read(todayProvider.future);
    expect(state.wordStatus[first], WordStatus.mastered);
    expect(
      state.plan!.taskOf(TaskType.say)!.items,
      sayIds,
      reason: '命中的是今天已存的 today.plan，不重排',
    );

    // 做完两件事：认一认走满 + 要哪个 8 轮。
    for (var i = 0; i < state.sayWordCount; i++) {
      await container.read(todayProvider.notifier).advanceSay();
    }
    final log = <MandRoundLog>[];
    for (var i = 0; i < state.mandRoundTarget; i++) {
      log.add(MandRoundLog(level: PromptLevel.p, ts: '2026-12-12T11:00:0$i.000'));
      await container
          .read(todayProvider.notifier)
          .recordMandRound(List.of(log), const []);
    }
    expect(container.read(todayProvider).value!.isComplete, isTrue);
    expect(readCompletions(container)['2026-12-12']!.done, 2);

    await container.read(todayProvider.notifier).resetToday();
    state = container.read(todayProvider).value!;

    // 清掉的：进度、今天的记录、今天的完成数。
    expect(state.say.cursor, 0);
    expect(state.say.done, isFalse);
    expect(state.mand.done, isFalse);
    expect(state.mand.skipped, isFalse);
    expect(state.mandLog, isEmpty);
    expect(state.mandReinforcers, isEmpty);
    expect(state.isComplete, isFalse, reason: '两件事重新可做');
    expect(store.events.map((e) => e.day), ['2026-12-11'],
        reason: '今天记录清空，昨天保留');
    expect(state.recentEvents.map((e) => e.day), ['2026-12-11']);
    expect(readCompletions(container)['2026-12-12']!.done, 0);
    expect(readCompletions(container)['2026-12-12']!.total, 2);

    // 保留的：同一批词、同一个 dayIndex、身份与偏好。
    expect(state.day, '2026-12-12');
    expect(state.dayIndex, 1);
    expect(
      state.plan!.taskOf(TaskType.say)!.items,
      sayIds,
      reason: '同一批词，顺序不变',
    );
    expect(
      container.read(sharedPrefsProvider).getString(StorageKeys.profileFirstDay),
      '2026-12-12',
    );

    // 词状态按剩余记录重推：今天刚被推成已掌握的词退回学习中/未学。
    expect(state.wordStatus[first], WordStatus.learning);
    expect(state.wordStatus[sayIds.last], WordStatus.unlearned);
  });

  test('重置幂等：首次引导（无计划）时空操作，连按两次结果相同', () async {
    final container = await makeContainer();
    await container.read(todayProvider.future);

    // 引导期 plan == null：空操作，不抛异常。
    await container.read(todayProvider.notifier).resetToday();
    expect(container.read(todayProvider).value!.onboarding, isTrue);

    await container.read(todayProvider.notifier).completeOnboarding({});
    await container.read(todayProvider.notifier).resetToday();
    final once = container.read(todayProvider).value!;
    await container.read(todayProvider.notifier).resetToday();
    final twice = container.read(todayProvider).value!;

    expect(twice.say.cursor, 0);
    expect(twice.isComplete, isFalse);
    expect(
      twice.plan!.taskOf(TaskType.say)!.items,
      once.plan!.taskOf(TaskType.say)!.items,
    );
  });
```

- [x] **步骤 2：运行测试验证失败**

运行：`flutter test test/today_controller_test.dart -v`
预期：FAIL，编译错误 `The method 'resetToday' isn't defined for the type 'TodayController'`。

- [x] **步骤 3：抽出 `_load(bank)`**

修改 `lib/features/today/today_controller.dart`：

1. import 区加一行（排在 `../../content/word_bank_repository.dart` 之前）：

```dart
import '../../content/models/word.dart';
```

2. 把 `build()`（第 27-97 行整段）替换为下面两段——`build()` 只剩 watch 词库，其余原封不动搬进 `_load`：

```dart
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
  Future<TodayState> _load(WordBank bank) async {
    final prefs = ref.read(sharedPrefsProvider);
    final store = ref.read(recordStoreProvider);
    final now = ref.read(nowProvider)();
    final day = dayString(now);
    final firstDay = prefs.getString(StorageKeys.profileFirstDay);
    final seeded = prefs.getStringList(StorageKeys.seedMasteredWords).toSet();
    final events = await store.loadRange(
      fromDay: shiftDay(day, -90),
      toDay: day,
    );
    final statuses =
        MasteryEvaluator.evaluateAll(bank.words, events, seeded);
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
      plan = planFor(
        day: day,
        dayIndex: dayIndex,
        child: ChildState(
          tier: prefs.getInt(StorageKeys.settingsTier, fallback: 2),
          wordStatus: statuses,
          reinforcers: reinforcers,
        ),
        recent: events,
        bank: bank,
        recentCompletions: _readCompletions(prefs),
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
      mandLog: mandLog,
      mandReinforcers:
          prefs.getStringList(StorageKeys.todayMandReinforcers),
      recentEvents: events,
      reinforcers: reinforcers,
    );
  }
```

要点：`ref.watch(wordBankProvider.future)` 只留在 `build()` 里，保持「词库变化 → 今日状态重建」的依赖关系；`_load` 内部一律 `ref.read`。

- [x] **步骤 4：新增 `resetToday()`**

在 `setMandReinforcers` 之后、`// ---- 持久化辅助 ----` 注释之前插入：

```dart
  /// 重置今日计划：当作今天没练过（设计文档 §4）。
  ///
  /// 保留 today.day / today.plan（同一批词、同一个 dayIndex），清进度与
  /// 今天的记录后按现计划重新加载。重载走 _load 而非 invalidateSelf：
  /// 界面不闪 loading，也不会瞬间回显旧的「已完成」。
  Future<void> resetToday() async {
    final s = state.value;
    if (s == null || s.plan == null) return;
    final prefs = ref.read(sharedPrefsProvider);
    await prefs.setInt(StorageKeys.todaySayCursor, 0);
    await prefs.setBool(StorageKeys.todaySayDone, false);
    await prefs.setBool(StorageKeys.todayMandDone, false);
    await prefs.setBool(StorageKeys.todayMandSkipped, false);
    await prefs.setString(StorageKeys.todayMandLog, '[]');
    await prefs.setStringList(StorageKeys.todayMandReinforcers, const []);
    // 完成数归零与 30 天裁剪复用日常打卡同一条路径。
    await _writeCompletion(prefs, s.plan!, 0);
    await ref.read(recordStoreProvider).deleteDay(s.day);
    // guard 兜住加载异常：失败时 state 变 AsyncError，
    // 今日页走既有的「加载失败 + 重试」，不会静默卡在旧状态。
    state = await AsyncValue.guard(() => _load(s.bank));
  }
```

- [x] **步骤 5：运行测试验证通过**

运行：`flutter test test/today_controller_test.dart test/record_store_test.dart -v`
预期：PASS（今日 controller 原 5 个用例行为不变 + 新增 2 个 = 7 个；record 11 个）。

- [x] **步骤 6：Commit**

```powershell
git add lib/features/today/today_controller.dart test/today_controller_test.dart
git commit -m "feat(today): 抽 _load 与重置今日计划数据层" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## Task 3：今日计划页 ⋮ 入口 + 端到端验证

**文件：**
- 修改：`lib/features/today/today_screen.dart`
- 测试：`test/today_screen_test.dart`、`test/today_flow_test.dart`

- [x] **步骤 1：编写失败的 widget 测试**

在 `test/today_screen_test.dart` 的 `main()` 内、最后一个 `testWidgets`（「宽屏 800x600…」）之后追加。三个用例复用已有的 `_pumpToday`（它返回 `ProviderContainer`，并已 override 了时间、词库与记录仓库）：

```dart
  testWidgets('完成页 ⋮ → 确认重置 → 回到任务卡视图并提示已重置', (tester) async {
    final container = await _pumpToday(tester);
    await tester.tap(find.text('开始今天的训练'));
    await tester.pumpAndSettle();

    final total = container.read(todayProvider).value!.sayWordCount;
    for (var i = 0; i < total; i++) {
      await container.read(todayProvider.notifier).advanceSay();
    }
    await container.read(todayProvider.notifier).completeMand();
    await tester.pumpAndSettle();
    expect(find.text('今天完成啦！'), findsOneWidget);

    await tester.tap(find.byTooltip('更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重置今日计划'));
    await tester.pumpAndSettle();
    expect(find.text('重置今日计划？'), findsOneWidget);

    await tester.tap(find.text('确认重置'));
    await tester.pumpAndSettle();

    expect(find.text('今日计划已重置'), findsOneWidget);
    expect(find.text('今天完成啦！'), findsNothing);
    expect(find.text('认一认'), findsOneWidget);
    expect(find.text('要哪个'), findsOneWidget);
    final state = container.read(todayProvider).value!;
    expect(state.say.cursor, 0);
    expect(state.say.done, isFalse);
    expect(state.mand.done, isFalse);
  });

  testWidgets('重置确认框点取消：状态不变，仍停在完成页', (tester) async {
    final container = await _pumpToday(tester);
    await tester.tap(find.text('开始今天的训练'));
    await tester.pumpAndSettle();

    final total = container.read(todayProvider).value!.sayWordCount;
    for (var i = 0; i < total; i++) {
      await container.read(todayProvider.notifier).advanceSay();
    }
    await container.read(todayProvider.notifier).completeMand();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重置今日计划'));
    await tester.pumpAndSettle();
    expect(find.text('重置今日计划？'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(find.text('今天完成啦！'), findsOneWidget);
    final state = container.read(todayProvider).value!;
    expect(state.say.done, isTrue);
    expect(state.mand.done, isTrue);
  });

  testWidgets('首次引导不显示 ⋮ 菜单（无计划时无处重置）', (tester) async {
    await _pumpToday(tester);

    expect(find.text('第一次使用'), findsOneWidget);
    expect(find.byTooltip('更多'), findsNothing);
  });
```

- [x] **步骤 2：编写失败的端到端测试**

在 `test/today_flow_test.dart` 的 `main()` 内、最后一个 `testWidgets`（「认一认中途退出…」）之后追加（`_pumpApp` 返回 `InMemoryRecordStore`，可断言落盘条数）：

```dart
  testWidgets('完成 → 重置今日计划 → 再完成一遍，记录不叠加', (tester) async {
    final store = await _pumpApp(tester);
    await tester.tap(find.text('开始今天的训练'));
    await tester.pumpAndSettle();

    Future<void> runSay() async {
      await tester.tap(find.text('认一认'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 8; i++) {
        expect(find.text('说对了'), findsOneWidget);
        await tester.tap(find.text('说对了'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 2300));
      }
      expect(find.text('认一认完成！'), findsOneWidget);
      await tester.tap(find.text('返回今日计划'));
      await tester.pumpAndSettle();
    }

    Future<void> runMand() async {
      await tester.tap(find.text('要哪个'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('开始'));
      await tester.pump();
      for (var i = 0; i < 8; i++) {
        expect(find.text('主动说出'), findsOneWidget);
        await tester.tap(find.text('主动说出'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1600));
      }
      expect(find.text('要哪个完成！'), findsOneWidget);
      await tester.tap(find.text('返回今日计划'));
      await tester.pumpAndSettle();
    }

    // 第一遍：做完两件事 → 结算页，今天落盘 8 + 8 条。
    await runSay();
    await runMand();
    expect(find.text('今天完成啦！'), findsOneWidget);
    expect(store.events.where((e) => e.taskType == 'say').length, 8);
    expect(store.events.where((e) => e.taskType == 'mand').length, 8);

    // 结算页共用同一个 AppBar：从 ⋮ 重置。
    await tester.tap(find.byTooltip('更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重置今日计划'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认重置'));
    await tester.pumpAndSettle();

    expect(find.text('今日计划已重置'), findsOneWidget);
    expect(find.text('今天完成啦！'), findsNothing);
    expect(find.text('认一认'), findsOneWidget);
    expect(find.text('要哪个'), findsOneWidget);
    expect(store.events, isEmpty, reason: '今天的记录被清空');

    // 等 SnackBar 自动消失，避免遮挡后续点击。
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // 第二遍：同样的词、同样的流程再做一次。
    await runSay();
    await runMand();
    expect(find.text('今天完成啦！'), findsOneWidget);
    expect(store.events.where((e) => e.taskType == 'say').length, 8);
    expect(store.events.where((e) => e.taskType == 'mand').length, 8);
    expect(store.events.length, 16, reason: '重做不翻倍');
  });
```

- [x] **步骤 3：运行测试验证失败**

运行：`flutter test test/today_screen_test.dart test/today_flow_test.dart -v`
预期：FAIL。`today_screen_test` 新增的 3 个用例里，前 2 个在 `tester.tap(find.byTooltip('更多'))` 处抛 `Bad state: No element`（⋮ 还不存在）；第 3 个（引导期不显示）在当前实现下也通过，它守的是「别回归」。`today_flow_test` 新增用例在同一处失败。

- [x] **步骤 4：实现 ⋮ 菜单与确认框**

修改 `lib/features/today/today_screen.dart`：

1. 在 AppBar `actions` 的「家长中心」`IconButton` 之后追加（缩进与相邻项一致）：

```dart
            // 重置入口藏在 ⋮ 菜单里（设计文档 §3）：纠错与测试工具，
            // 不放孩子的主动线上；无计划时（引导 / 加载中 / 失败）不显示。
            if (async.value?.plan != null)
              PopupMenuButton<String>(
                tooltip: '更多',
                icon: const Icon(Icons.more_vert),
                onSelected: (_) => _confirmReset(context, ref),
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'reset', child: Text('重置今日计划')),
                ],
              ),
```

2. 在 `TodayScreen` 类之后、`_TodayBody` 类之前，加顶层私有函数：

```dart
/// 重置今日计划：二次确认 → 清进度与今天的记录 → SnackBar。
///
/// 不复用 `showAppDialog`（core/ui/app_dialog.dart）：它只给 VoidCallback、
/// 拿不到确认结果，而重置是异步动作且要先确认再执行；这里用 `showDialog<bool>`
/// 直接拿布尔结果（同 `profile_screen.dart` 的用法）。
Future<void> _confirmReset(BuildContext context, WidgetRef ref) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('重置今日计划？'),
      content: const Text(
        '今天已完成的进度和训练记录将被删除，且无法恢复。'
        '今天的词不变，会从头再练一遍。',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('确认重置'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  await ref.read(todayProvider.notifier).resetToday();
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text('今日计划已重置')),
  );
}
```

- [x] **步骤 5：运行测试验证通过**

运行：`flutter test test/today_screen_test.dart test/today_flow_test.dart -v`
预期：PASS（today_screen_test 原有 5 个 + 新增 3 个 = 8 个；today_flow_test 原有 2 个 + 新增 1 个 = 3 个）。

若 `check` 型 analyzer 报 `use_build_context_synchronously`：`if (!context.mounted) return;` 已在 `await` 之后、`ScaffoldMessenger` 之前，如仍报警，先跑 `flutter analyze lib/features/today/today_screen.dart` 看具体行号再修，不要靠加 ignore 绕过。

- [x] **步骤 6：全量回归**

运行：`flutter test`
预期：`All tests passed!`，用例数为 **115**（基线 106 + 本计划新增 9）。若并发会话又改变了总数，以「全部通过 + 本计划 9 个新用例都在」为准；若出现无关失败，停下来报告，不要顺手改与本计划无关的文件。

- [x] **步骤 7：Commit**

```powershell
git add lib/features/today/today_screen.dart test/today_screen_test.dart test/today_flow_test.dart
git commit -m "feat(today): 今日计划重置入口与端到端验证" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 验收（三个任务做完后）

### 1. 自动化（必须）

```powershell
flutter test
```

预期：`All tests passed!`，115 个用例（基线 106 + 9；并发会话可能再改变总数，以全部通过为准）。设计文档 §7 的测试策略逐行落点：

| 设计文档要求 | 落点 |
|---|---|
| `deleteDay` 删后读不到当天、其他日期不受影响 | 任务 1 步骤 1 第 1 个用例 |
| 文件不存在不抛异常 | 任务 1 步骤 1 第 2 个用例 |
| InMemory 只清当天 | 任务 1 步骤 1 第 3 个用例 |
| 做完 say + mand 后重置：游标/完成位/日志/完成数/记录清零 | 任务 2 步骤 1 第 1 个用例 |
| 重置前刚被推成 mastered 的词回退 | 任务 2 `wordStatus[first] == learning` |
| 重置后 plan 与重置前是同一份 | 任务 2 `plan.items == sayIds` |
| 端到端：完成 → 重置 → 再完成，8+8 不翻倍 | 任务 3 步骤 2 |
| 确认框「取消」不改变状态 | 任务 3 步骤 1 第 2 个用例 |
| 首次引导不显示 ⋮ | 任务 3 步骤 1 第 3 个用例 |

### 2. 人工冒烟（可选，交给用户跑；代理不要接手）

在仓库根目录双击 / 运行 `mumu.bat`（它会自动找 MuMu 模拟器并 `flutter run`），走一遍：首次引导 → 开始训练 → ⋮ → 重置今日计划 → 确认 → 任务卡回到「未开始」→ 再做完一遍，结算页显示「主动说出 8 次」。

**预期可观察结果**（设计文档 §4）：今天的词一个没换、顺序不变；今天刚被推成「已掌握」的词退回「学习中 / 未学」；今天的记录条数与第一次相同，不翻倍。

---

## 自检记录（写计划时已核对）

- **规格覆盖度**：设计文档 §4（清掉/保留/不做）、§5.1/§5.2/§5.3、§6 边界表、§7 测试策略、§8 改动清单（8 个文件）逐条有落点，无遗漏。
- **占位符扫描**：无「TODO / 待定 / 类似任务 N」；每个实现步骤都带可直接粘贴的代码块与预期输出。
- **类型一致性**：`deleteDay(String day)`（接口 / Json / InMemory / 调用方一致）、`resetToday()`、`_load(WordBank bank)`、`StorageKeys.today*` 键名、`MandRoundLog(level:, ts:, reinforcerId:)`、`DayCompletion.fromJson` 均与现有代码核对过；`AsyncValue.guard` 已在 Riverpod 3.5.0（`async_value.dart:529`）确认存在。
- **基线事实**：`flutter test` 于 2026-12-12 18:06 实测 106 个用例全绿（基线在开发途中由 103 变为 106：另一会话提交 `70764cc` 新增 3 个用例并改了 `json_record_store.dart` 的 `append` 为串行化 + 原子写）；`WordBank` 来自 `content/models/word.dart`（`word_bank_repository.dart` 不 re-export），故任务 2 必须补该 import。

