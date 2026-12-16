# ai4asd 第 3 步「看见进步」实现计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

> **进度口径**：本文件的复选框于 2026-12-15 按 git log 与代码实际状态回填；
> 未勾项为尚未执行的人工验收。以 git log 与代码为准。

**Goal:** 交付进步页、规则周报、强化物饱和提示、真实六维评估与复评对比、记录导出，并修复引导期「已会」被覆盖。

**Architecture:** 统计、周报、饱和判断、评估评分全部写成纯函数，放在 `lib/core/`；UI 通过 Riverpod provider 消费结果。评估历史用 `EvalStore` 接口 + JSON 文件，导出走纯函数 + `FileSharer` 接口，测试可注入内存实现。

**Tech Stack:** Flutter 3.50 / Dart ^3.14.2、Riverpod 3（手写 provider，无 codegen）、go_router、shared_preferences、path_provider、新增 `share_plus`。

**Spec:** `docs/superpowers/specs/2026-12-13-ai4asd-daily-coach-step3-design.md`

## Global Constraints

- Dart SDK `^3.14.2`，沿用现有 `flutter_lints ^6.0.0`；不引入 riverpod_generator。
- 唯一新增依赖：`share_plus`（实现分享；测试中用 `FakeFileSharer`，不触发插件）。
- 日期一律本地 `YYYY-MM-DD`，用 `lib/core/plan/day_utils.dart` 的 `dayString/parseDay/shiftDay`；业务逻辑不直接调 `DateTime.now()`，用 `nowProvider`。
- 统计只使用 `day <= today` 的事件；停用词不参与统计；引导期 `seedMasteredWords` 视为已掌握。
- 建议档位只展示，绝不写入 `settings.tier`。
- UI 文案必须与规格一致；UI 文件沿用 `package:material_ui/material_ui.dart` 导入。
- 测试不联网、不读真实 assets、不依赖插件；用 `test/support/test_data.dart` 的内存实现。
- 每个任务独立提交；提交信息用中文，结尾带：
  `Co-Authored-By: Claude Code <noreply@anthropic.com>`

## Review Focus

以下五类输入/失败模式最可能在真实使用中咬人，对应测试已分配：

1. **滚动 7 天窗口边界**（第 7 天计入、第 8 天不计）以及未来日期事件 —— Task 1 的窗口测试。
2. **0 或 1 个数据点的曲线**（新装 App、只练了一天）—— Task 7 的占位测试。
3. **`evals.json` 损坏或被手改** —— Task 5 的隔离测试。
4. **导出无可导出的内容、写临时文件失败** —— Task 11 的异常测试。
5. **复评到期恰好第 28 天 / 第 27 天** —— Task 4 的 `isEvalDue` 边界测试与 Task 10 的提示测试。

---

## 文件结构

**新增：**

| 文件 | 职责 |
|---|---|
| `lib/core/progress/progress_models.dart` | `DailyPoint`、`WeeklySummary`、`WordProgress`、`ProgressSnapshot` |
| `lib/core/progress/progress_aggregator.dart` | 周统计、两条曲线、词状态与卡住判定（纯函数） |
| `lib/core/progress/weekly_report.dart` | `WeeklyReportInput`、`ReportWriter`、`RuleBasedReportWriter`、输入组装 |
| `lib/core/record/skip_day_log.dart` | `mand.skipDays` 编解码/追加/裁剪 |
| `lib/core/record/reinforcer_saturation.dart` | 两条饱和规则（纯函数） |
| `lib/core/eval/eval_models.dart` | 维度、题目、结果、评分、档位建议、到期判断 |
| `lib/core/eval/eval_store.dart` | `EvalStore` 接口 + provider |
| `lib/core/eval/json_eval_store.dart` | `evals.json` 实现 + `.bad` 隔离 |
| `lib/core/record/export_builder.dart` | `buildExportJson` 纯函数 |
| `lib/core/record/file_sharer.dart` | `FileSharer` 接口、`SharePlusFileSharer`、临时目录 provider |
| `lib/core/record/export_service.dart` | 导出编排（读全量 → 写文件 → 分享） |
| `lib/core/ui/line_chart.dart` | 自绘折线图 |
| `lib/features/eval/eval_questions.dart` | 24 题题库 |
| `lib/features/progress/progress_controller.dart` | `ProgressData` + `progressProvider` |
| `lib/features/progress/progress_screen.dart` | 进步页（Scaffold + 概览 Tab） |
| `lib/features/progress/word_list_tab.dart` | 词表 Tab |
| `lib/features/today/today_hints.dart` | 今日页提示计算 + 关闭 |
| `lib/features/today/hint_banner.dart` | 提示条组件 |

**修改：**

| 文件 | 改动 |
|---|---|
| `lib/core/plan/plan_models.dart` | 增加 `decodeDayCompletions/encodeDayCompletions` |
| `lib/core/record/record_store.dart` | 增加 `loadAll()` 默认实现 |
| `lib/core/storage/storage_keys.dart` | 增加三个键 |
| `lib/features/today/today_controller.dart` | 跳过日记录、完成度编解码复用、引导并集 |
| `lib/features/today/today_screen.dart` | 提示条、进步入口 |
| `lib/features/today/today_complete_view.dart` | 「看进步」按钮 |
| `lib/features/eval/eval_screen.dart` | 重写为真实题库 + 历史对比 |
| `lib/app/router.dart` | `/progress` 路由 |
| `lib/main.dart` | 注入 `EvalStore`、`FileSharer`、临时目录 |
| `pubspec.yaml` | `share_plus` |

**测试：**
`test/progress_aggregator_test.dart`、`test/weekly_report_test.dart`、`test/reinforcer_saturation_test.dart`、`test/eval_models_test.dart`、`test/eval_questions_test.dart`、`test/eval_store_test.dart`、`test/eval_screen_test.dart`、`test/line_chart_test.dart`、`test/completion_codec_test.dart`、`test/progress_screen_test.dart`、`test/word_list_tab_test.dart`、`test/today_hints_test.dart`、`test/export_builder_test.dart`、`test/export_service_test.dart`；并扩展现有 `test/today_controller_test.dart`、`test/today_screen_test.dart`、`test/today_flow_test.dart`、`test/record_store_test.dart`。

---

### Task 1: 进步数据模型与聚合器

**Files:**
- Create: `lib/core/progress/progress_models.dart`
- Create: `lib/core/progress/progress_aggregator.dart`
- Test: `test/progress_aggregator_test.dart`

**Interfaces:**
- Consumes: `PracticeEvent`、`WordBank`/`Word`、`DayCompletion`、`MasteryEvaluator`、`shiftDay`。
- Produces:
  - `DailyPoint({required String day, required double value})`
  - `WeeklySummary({required int newlyMastered, required int spontaneousCount, required int completedDays})`
  - `WordProgress({required Word word, required String categoryName, required WordStatus status, required bool stuck, required bool disabled})`
  - `ProgressSnapshot({required String today, required WeeklySummary summary, required List<DailyPoint> sayRateSeries, required List<DailyPoint> masterySeries, required List<WordProgress> words, required List<Word> newlyMasteredWords, required List<Word> stuckWords})`
  - `ProgressAggregator.snapshot({required String today, required WordBank bank, required List<PracticeEvent> events, required List<DayCompletion> completions, required Set<String> seededWordIds, required Set<String> disabledWordIds})`
  - 同时暴露 `weeklySummary(...)`、`sayRateSeries(...)`、`masterySeries(...)`、`wordProgress(...)`、`newlyMasteredWords(...)`、`stuckWords(...)`；按需接收 `today/bank/events/completions/seededWordIds/disabledWordIds`；仅 `sayRateSeries` 与 `masterySeries` 带 `int days = 30`。

- [x] **Step 1: 写失败测试**

```dart
// test/progress_aggregator_test.dart
PracticeEvent _say(String day, String id, PromptLevel level) => PracticeEvent(
      ts: '${day}T10:00:00.000',
      day: day,
      taskType: 'say',
      targetId: id,
      promptLevel: level,
    );

PracticeEvent _mand(String day, String id, PromptLevel level) => PracticeEvent(
      ts: '${day}T10:05:00.000',
      day: day,
      taskType: 'mand',
      targetId: id,
      promptLevel: level,
      reinforcerId: id,
    );

test('本周：第 7 天计入、第 8 天不计，已会词不计新增', () {
  final summary = ProgressAggregator.weeklySummary(
    today: '2026-12-13',
    bank: testWordBank(),
    events: [
      _say('2026-12-07', 'food_0', PromptLevel.p),
      _say('2026-12-07', 'food_0', PromptLevel.p),
      _say('2026-12-06', 'food_1', PromptLevel.p),
      _say('2026-12-06', 'food_1', PromptLevel.p),
      _mand('2026-12-07', 'r_biscuit', PromptLevel.p),
      _mand('2026-12-06', 'r_biscuit', PromptLevel.p),
    ],
    completions: const [
      DayCompletion(day: '2026-12-07', done: 2, total: 3),
      DayCompletion(day: '2026-12-06', done: 2, total: 3),
    ],
    seededWordIds: const {},
    disabledWordIds: const {},
  );
  expect(summary.newlyMastered, 1); // food_0
  expect(summary.spontaneousCount, 1); // 12-07 only
  expect(summary.completedDays, 1); // 12-07 only
});

test('引导期已会词不计新掌握', () {
  final summary = ProgressAggregator.weeklySummary(
    today: '2026-12-13',
    bank: testWordBank(),
    events: const [],
    completions: const [],
    seededWordIds: const {'food_0'},
    disabledWordIds: const {},
  );
  expect(summary.newlyMastered, 0);
});

test('未来日期事件不参与统计', () {
  final summary = ProgressAggregator.weeklySummary(
    today: '2026-12-13',
    bank: testWordBank(),
    events: [
      _say('2026-12-14', 'food_0', PromptLevel.p),
      _say('2026-12-14', 'food_0', PromptLevel.p),
      _mand('2026-12-14', 'r_biscuit', PromptLevel.p),
    ],
    completions: const [],
    seededWordIds: const {},
    disabledWordIds: const {},
  );
  expect(summary.newlyMastered, 0);
  expect(summary.spontaneousCount, 0);
});

test('主动说出率：无 mand 的日子不产生点', () {
  final series = ProgressAggregator.sayRateSeries(
    today: '2026-12-13',
    events: [
      _mand('2026-12-11', 'r', PromptLevel.p),
      _mand('2026-12-11', 'r', PromptLevel.e),
      _mand('2026-12-11', 'r', PromptLevel.f),
      _mand('2026-12-13', 'r', PromptLevel.p),
      _mand('2026-12-13', 'r', PromptLevel.p),
    ],
  );
  expect(series.map((p) => p.day), ['2026-12-11', '2026-12-13']);
  expect(series[0].value, closeTo(1 / 3, 1e-9));
  expect(series[1].value, 1.0);
});

test('累计掌握曲线：空白日沿用前值', () {
  final series = ProgressAggregator.masterySeries(
    today: '2026-12-13',
    bank: testWordBank(),
    events: [
      _say('2026-12-12', 'food_0', PromptLevel.p),
      _say('2026-12-13', 'food_0', PromptLevel.p),
    ],
    seededWordIds: const {},
    disabledWordIds: const {},
  );
  expect(series.length, 30);
  expect(series.first.day, '2026-11-14');
  double valueAt(String day) => series.firstWhere((p) => p.day == day).value;
  expect(valueAt('2026-12-12'), 0);
  expect(valueAt('2026-12-13'), 1);
});

test('卡住词：最近 3 次全是 E/F 且当前学习中', () {
  final snapshot = ProgressAggregator.snapshot(
    today: '2026-12-13',
    bank: testWordBank(),
    events: [
      _say('2026-12-10', 'food_0', PromptLevel.e),
      _say('2026-12-11', 'food_0', PromptLevel.f),
      _say('2026-12-12', 'food_0', PromptLevel.e),
      _say('2026-12-10', 'food_1', PromptLevel.p),
      _say('2026-12-11', 'food_1', PromptLevel.e),
      _say('2026-12-12', 'food_1', PromptLevel.f),
      _say('2026-12-11', 'food_2', PromptLevel.e),
      _say('2026-12-12', 'food_2', PromptLevel.f),
    ],
    completions: const [],
    seededWordIds: const {},
    disabledWordIds: const {'food_3'},
  );
  expect(snapshot.stuckWords.map((w) => w.wordId), ['food_0']);
  expect(
    snapshot.words.firstWhere((w) => w.word.wordId == 'food_3').disabled,
    isTrue,
  );
});
```

- [x] **Step 2: 运行测试确认失败**

Run: `flutter test test/progress_aggregator_test.dart`
Expected: FAIL，提示 `ProgressAggregator` 未定义。

- [x] **Step 3: 实现模型与聚合器**

`progress_models.dart` 只放不可变值对象，字段与上面 Interfaces 一致。

`progress_aggregator.dart` 的实现口径：

- `_window(today)`：`start = shiftDay(today, -6)`，`end = today`。
- `weeklySummary`：
  - 过滤 `day <= today`；
  - `newlyMasteredWords` 用 `MasteryEvaluator.evaluate`：
    - 周初事件 = `day < start`；周末事件 = `day <= today`；
    - 周初状态不是 `mastered`、周末是 `mastered` 的词计入；
  - `spontaneousCount` = 窗口内 `taskType=='mand' && promptLevel==p` 的条数；
  - `completedDays` = 窗口内 `DayCompletion.isComplete` 的条数。
- `newlyMasteredWords` 按词库类别顺序输出，只含未停用词。
- `sayRateSeries`：从 `today-29` 到 `today`，逐日聚合 mand 事件；无 mand 事件的日子不加入；值为 `P 数 / 总数`。
- `masterySeries`：从 `today-29` 到 `today`，逐日用「该日及以前」的事件调用 `MasteryEvaluator.evaluateAll`，统计未停用词中 `mastered` 的数量；总是返回 30 个点。
- `wordProgress`：当前状态 + 每词最近 3 条 `say` 事件全为 E/F 且状态为 `learning` 时 `stuck=true`；`categoryName` 从 `WordBank.categories` 取。
- `stuckWords`：`wordProgress` 中 `stuck` 的词，按最近一条非 P 事件的 `ts` 降序；`ts` 解析失败按 0。
- `snapshot` 组合以上结果。

- [x] **Step 4: 运行测试确认通过**

Run: `flutter test test/progress_aggregator_test.dart`
Expected: PASS。

- [x] **Step 5: 提交**

```bash
git add lib/core/progress/progress_models.dart lib/core/progress/progress_aggregator.dart test/progress_aggregator_test.dart
git commit -m "feat(step3): 进步数据模型与聚合器" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 2: 规则版周报

**Files:**
- Create: `lib/core/progress/weekly_report.dart`
- Test: `test/weekly_report_test.dart`

**Interfaces:**
- Consumes: `ProgressSnapshot`、`WordBank`、`PracticeEvent`、`day_utils`。
- Produces:
  - `WeeklyReportInput({required bool hasAnyEvent, required int completedDays, required int newMasteredCount, String? topCategoryName, required List<String> topMasteredWordNames, required String mostActiveCategoryName, required List<String> stuckWordNames, required int mandPCount, required int mandTotal, double? previousSayRate})`
  - `abstract class ReportWriter { String write(WeeklyReportInput input); }`
  - `class RuleBasedReportWriter implements ReportWriter { const RuleBasedReportWriter(); }`
  - `WeeklyReportInput buildWeeklyReportInput({required String today, required WordBank bank, required ProgressSnapshot snapshot, required List<PracticeEvent> events})`

- [x] **Step 1: 写失败测试**

```dart
// test/weekly_report_test.dart
const _writer = RuleBasedReportWriter();

WeeklyReportInput _input({
  bool hasAnyEvent = true,
  int completedDays = 5,
  int newMasteredCount = 1,
  String? topCategoryName = '食物',
  List<String> topMasteredWordNames = const ['饼干'],
  String mostActiveCategoryName = '食物',
  List<String> stuckWordNames = const [],
  int mandPCount = 12,
  int mandTotal = 16,
  double? previousSayRate = 0.5,
}) =>
    WeeklyReportInput(
      hasAnyEvent: hasAnyEvent,
      completedDays: completedDays,
      newMasteredCount: newMasteredCount,
      topCategoryName: topCategoryName,
      topMasteredWordNames: topMasteredWordNames,
      mostActiveCategoryName: mostActiveCategoryName,
      stuckWordNames: stuckWordNames,
      mandPCount: mandPCount,
      mandTotal: mandTotal,
      previousSayRate: previousSayRate,
    );

test('空记录只给一句', () {
  expect(
    _writer.write(_input(hasAnyEvent: false)),
    '这周还没有训练记录，先完成一次今日计划吧。',
  );
});

test('完整周报按模板拼接', () {
  expect(
    _writer.write(_input()),
    '这周完成 5 天训练，新掌握 1 个词。 '
    '进步最快的是食物，饼干已不用提示。 '
    '主动表达 12 次，主动说出率 75%，比前一周高 25 个百分点。',
  );
});

test('零新掌握时提示最活跃类别', () {
  expect(
    _writer.write(_input(newMasteredCount: 0, topMasteredWordNames: const [])),
    '这周完成 5 天训练，新掌握 0 个词。 '
    '这周还没有新掌握的词，继续在食物上多练。 '
    '主动表达 12 次，主动说出率 75%，比前一周高 25 个百分点。',
  );
});

test('卡住词追加且最多两句', () {
  final text = _writer.write(
    _input(stuckWordNames: const ['杯子', '勺子', '苹果']),
  );
  expect(text, contains('「杯子」「勺子」仍依赖提示，建议先示范一次再等待。'));
  expect(text, isNot(contains('苹果')));
});

test('前一周无数据时不提对比', () {
  final text = _writer.write(_input(previousSayRate: null));
  expect(text, endsWith('主动说出率 75%。'));
});
```

- [x] **Step 2: 运行测试确认失败**

Run: `flutter test test/weekly_report_test.dart`
Expected: FAIL，`RuleBasedReportWriter` 未定义。

- [x] **Step 3: 实现周报**

规则严格按规格 §3.5：

- 第一句：`这周完成 $completedDays 天训练，新掌握 $newMasteredCount 个词。`
- 第二句：
  - `newMasteredCount > 0`：`进步最快的是$topCategoryName，${topMasteredWordNames.take(2).join('、')}已不用提示。`
  - 否则：`这周还没有新掌握的词，继续在$mostActiveCategoryName上多练。`
- 第三句：`stuckWordNames` 非空时 `「${stuckWordNames.take(2).join('」「')}」仍依赖提示，建议先示范一次再等待。`
- 第四句：`mandTotal > 0` 时 `主动表达 $mandPCount 次，主动说出率 $rate%`；`previousSayRate != null` 时追加 `，比前一周${delta >= 0 ? '高' : '低'} ${delta.abs()} 个百分点`；最后加 `。`
- `rate` = `(mandPCount * 100 / mandTotal).round()`；`delta` = `rate - (previousSayRate * 100).round()`。
- 句子用单个空格连接。

`buildWeeklyReportInput`：

- `hasAnyEvent` = 窗口内（`today-6..today`）有任意事件；
- `completedDays/newMasteredCount` 取 `snapshot.summary` 与 `snapshot.newlyMasteredWords.length`；
- 顶类别 = 新掌握词按 `categoryId` 分组后数量最多者，并列按 `bank.categories` 顺序；名称用 `WordCategory.name`；
- 新掌握词名 = `snapshot.newlyMasteredWords` 的前 2 个（按词库顺序）；
- 最活跃类别 = 窗口内 `say`/`instruction` 事件的目标词（`bank.byId(targetId)`）按类别计数最多者，并列按词库顺序；没有事件取第一个类别；
- 卡住词名 = `snapshot.stuckWords` 前 2 个的 `name`；
- `mandPCount/mandTotal` = 窗口内 mand 事件；
- `previousSayRate` = `today-13..today-7` 的 mand P/总数；无 mand 事件时为 `null`。

- [x] **Step 4: 运行测试确认通过**

Run: `flutter test test/weekly_report_test.dart`
Expected: PASS。

- [x] **Step 5: 提交**

```bash
git add lib/core/progress/weekly_report.dart test/weekly_report_test.dart
git commit -m "feat(step3): 规则版周报生成" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 3: 强化物饱和规则与跳过日记录

**Files:**
- Create: `lib/core/record/skip_day_log.dart`
- Create: `lib/core/record/reinforcer_saturation.dart`
- Modify: `lib/core/storage/storage_keys.dart`
- Modify: `lib/features/today/today_controller.dart`（`skipMand` 与 `_clearTodayProgress`）
- Test: `test/reinforcer_saturation_test.dart`
- Test: `test/today_controller_test.dart`（追加用例）

**Interfaces:**
- Consumes: `PracticeEvent`、`Reinforcer`、`defaultReinforcers`、`shiftDay`、`PrefsService`。
- Produces:
  - `StorageKeys.mandSkipDays = 'mand.skipDays'`
  - `List<String> decodeSkipDays(String raw)`
  - `String encodeSkipDays(Iterable<String> days)`
  - `List<String> addSkipDay(List<String> days, String day, {int keepDays = 30})`
  - `List<String> removeSkipDay(List<String> days, String day)`
  - `enum SaturationKind { skipped, overused }`
  - `class SaturationAdvice { const SaturationAdvice({required this.kind, this.reinforcer}); final SaturationKind kind; final Reinforcer? reinforcer; String get message; }`
  - `SaturationAdvice? detectSaturation({required String today, required List<PracticeEvent> events, required List<String> skipDays, required List<Reinforcer> reinforcers})`

- [x] **Step 1: 写失败测试**

```dart
// test/reinforcer_saturation_test.dart
PracticeEvent _mand(String day, String id) => PracticeEvent(
      ts: '${day}T10:00:00.000',
      day: day,
      taskType: 'mand',
      targetId: id,
      promptLevel: PromptLevel.p,
      reinforcerId: id,
    );

test('同一强化物连续 3 天使用 → 建议更换', () {
  final advice = detectSaturation(
    today: '2026-12-13',
    events: [
      _mand('2026-12-11', 'r_biscuit'),
      _mand('2026-12-12', 'r_biscuit'),
      _mand('2026-12-13', 'r_biscuit'),
    ],
    skipDays: const [],
    reinforcers: defaultReinforcers,
  );
  expect(advice?.kind, SaturationKind.overused);
  expect(advice?.message, '「饼干」已连续 3 天使用，换一个试试');
});

test('断一天不算连续', () {
  final advice = detectSaturation(
    today: '2026-12-13',
    events: [
      _mand('2026-12-11', 'r_biscuit'),
      _mand('2026-12-13', 'r_biscuit'),
    ],
    skipDays: const [],
    reinforcers: defaultReinforcers,
  );
  expect(advice, isNull);
});

test('连续跳过优先于连续使用', () {
  final advice = detectSaturation(
    today: '2026-12-13',
    events: [
      _mand('2026-12-11', 'r_biscuit'),
      _mand('2026-12-12', 'r_biscuit'),
      _mand('2026-12-13', 'r_biscuit'),
    ],
    skipDays: const ['2026-12-11', '2026-12-12', '2026-12-13'],
    reinforcers: defaultReinforcers,
  );
  expect(advice?.kind, SaturationKind.skipped);
  expect(advice?.message, '提要求已连续跳过 3 天，换个强化物或先准备实物');
});

test('addSkipDay 去重并只保留近 30 天', () {
  final days = addSkipDay(['2026-10-01', '2026-12-12'], '2026-12-12');
  expect(days.where((d) => d == '2026-12-12').length, 1);
  expect(days, isNot(contains('2026-10-01')));
});
```

在 `test/today_controller_test.dart` 追加：

```dart
test('跳过提要求写入 skipDays，重置移除当天', () async {
  final container = await makeContainer();
  await container.read(todayProvider.future);
  await container.read(todayProvider.notifier).completeOnboarding({});
  await container.read(todayProvider.notifier).skipMand();

  final prefs = container.read(sharedPrefsProvider);
  expect(decodeSkipDays(prefs.getString(StorageKeys.mandSkipDays)),
      contains('2026-12-12'));

  await container.read(todayProvider.notifier).resetToday();
  expect(decodeSkipDays(prefs.getString(StorageKeys.mandSkipDays)),
      isNot(contains('2026-12-12')));
});
```

- [x] **Step 2: 运行测试确认失败**

Run: `flutter test test/reinforcer_saturation_test.dart test/today_controller_test.dart`
Expected: FAIL，`detectSaturation` 未定义。

- [x] **Step 3: 实现**

- `skip_day_log.dart`：
  - `decodeSkipDays`：空串或 JSON 解析失败返回 `const []`；过滤非字符串。
  - `addSkipDay`：先 `removeSkipDay` 去重，加入 `day`，过滤 `>= shiftDay(day, -(keepDays - 1))`，升序排序。
  - `removeSkipDay`：移除等于 `day` 的项。
- `reinforcer_saturation.dart`：
  - 最近 3 天 = `[today, shiftDay(today,-1), shiftDay(today,-2)]`。
  - 先判跳过：3 天都在 `skipDays` → `SaturationKind.skipped`。
  - 再判使用：按 `reinforcers` 顺序，若某强化物在 3 天里每天都有 `taskType=='mand' && targetId==id` 的事件 → `SaturationKind.overused`。
  - 只计 `day <= today`。
  - `message` 按规格固定文案。
- `today_controller.dart`：
  - `skipMand()` 在写 `todayMandSkipped` 后，读取 `mand.skipDays`，用 `addSkipDay` 计算后以 `encodeSkipDays` 写回。
  - `_clearTodayProgress` 里 `removeSkipDay(..., dayString(now))`；注意 `_clearTodayProgress` 当前签名只有 `prefs`，可在调用前算好 `today = dayString(ref.read(nowProvider)())` 传入，或在该方法内读取 `nowProvider`。

- [x] **Step 4: 运行测试确认通过**

Run: `flutter test test/reinforcer_saturation_test.dart test/today_controller_test.dart`
Expected: PASS。

- [x] **Step 5: 提交**

```bash
git add lib/core/record/skip_day_log.dart lib/core/record/reinforcer_saturation.dart lib/core/storage/storage_keys.dart lib/features/today/today_controller.dart test/reinforcer_saturation_test.dart test/today_controller_test.dart
git commit -m "feat(step3): 强化物饱和规则与跳过日记录" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 4: 评估模型、评分与题库

**Files:**
- Create: `lib/core/eval/eval_models.dart`
- Create: `lib/features/eval/eval_questions.dart`
- Test: `test/eval_models_test.dart`
- Test: `test/eval_questions_test.dart`

**Interfaces:**
- Consumes: `PromptLevel`、`day_utils`。
- Produces:
  - `enum EvalDimension { quantity, language, semantic, social, general, fineMotor }`，带 `label`。
  - `class EvalQuestion { const EvalQuestion({required this.id, required this.dimension, required this.stem, required this.guidance}); }`
  - `const List<EvalQuestion> evalQuestions;`（24 题，见规格附录 A）
  - `const List<String> evalAgeBands;`（1~6 岁六档文案，与现有 EvalScreen/Profile 一致）
  - `const List<String> evalOptionLabels = ['P_无提示完成', 'E_提示后完成', 'F_示范后完成或未完成'];`
  - `double evalScore(PromptLevel level);`（P 1.0 / E 0.6 / F 0.3）
  - `List<double> evalDimensionValues(Map<String, PromptLevel> answers);`（缺失按 F）
  - `int suggestTier(List<double> values);`（`<0.45→1`、`<0.75→2`、否则 3）
  - `class EvalResult`：`ts/day/ageBand/values/answers/version`，含 `fromJson/toJson`。
  - `bool isEvalDue({required String today, required List<EvalResult> history, int days = 28});`

- [x] **Step 1: 写失败测试**

```dart
// test/eval_models_test.dart
test('题库 24 题，每维 4 题，ID 唯一', () {
  expect(evalQuestions.length, 24);
  for (final d in EvalDimension.values) {
    expect(evalQuestions.where((q) => q.dimension == d).length, 4);
  }
  expect(evalQuestions.map((q) => q.id).toSet().length, 24);
});

test('每维取平均，缺失按 F', () {
  final allP = {
    for (final q in evalQuestions) q.id: PromptLevel.p,
  };
  expect(evalDimensionValues(allP), everyElement(1.0));

  final allF = {
    for (final q in evalQuestions) q.id: PromptLevel.f,
  };
  expect(evalDimensionValues(allF), everyElement(closeTo(0.3, 1e-9)));

  expect(evalDimensionValues(const {}), everyElement(closeTo(0.3, 1e-9)));
});

test('建议档位边界', () {
  expect(suggestTier(List.filled(6, 0.449)), 1);
  expect(suggestTier(List.filled(6, 0.45)), 2);
  expect(suggestTier(List.filled(6, 0.749)), 2);
  expect(suggestTier(List.filled(6, 0.75)), 3);
});

test('EvalResult JSON 往返', () {
  final result = EvalResult(
    ts: '2026-12-13T10:00:00.000',
    day: '2026-12-13',
    ageBand: '3岁（25~36月）',
    values: const [1, 0.6, 0.3, 1, 0.6, 0.3],
    answers: const {'q_num_1': PromptLevel.p, 'q_num_2': PromptLevel.e},
  );
  final back = EvalResult.fromJson(result.toJson());
  expect(back.day, result.day);
  expect(back.answers['q_num_2'], PromptLevel.e);
  expect(back.values, result.values);
});

test('复评到期：第 28 天 true，第 27 天 false', () {
  EvalResult at(String day) => EvalResult(
        ts: '${day}T10:00:00.000',
        day: day,
        ageBand: '3岁（25~36月）',
        values: const [0.5, 0.5, 0.5, 0.5, 0.5, 0.5],
        answers: const {},
      );
  expect(isEvalDue(today: '2026-12-13', history: [at('2026-11-15')]), isTrue);
  expect(isEvalDue(today: '2026-12-13', history: [at('2026-11-16')]), isFalse);
  expect(isEvalDue(today: '2026-12-13', history: const []), isFalse);
});
```

- [x] **Step 2: 运行测试确认失败**

Run: `flutter test test/eval_models_test.dart test/eval_questions_test.dart`
Expected: FAIL，符号未定义。

- [x] **Step 3: 实现**

- 题库严格照规格附录 A 逐条录入；`evalQuestions` 顺序按维度分组（数量→语言→语义→社交→常识→精细）。
- `evalDimensionValues`：按 `EvalDimension.values` 顺序，每题得分 = `evalScore(answers[q.id] ?? PromptLevel.f)`，取平均。
- `EvalResult.fromJson`：`values` 转为 `List<double>`，不足 6 个补 0，超出截断；`answers` 解析 `P/E/F` 为 `PromptLevel`，未知按 F。
- `isEvalDue`：历史为空 false；取 `history` 中最大的 `day`，与 `today` 的 `parseDay` 差值 `>= days`。

- [x] **Step 4: 运行测试确认通过**

Run: `flutter test test/eval_models_test.dart test/eval_questions_test.dart`
Expected: PASS。

- [x] **Step 5: 提交**

```bash
git add lib/core/eval/eval_models.dart lib/features/eval/eval_questions.dart test/eval_models_test.dart test/eval_questions_test.dart
git commit -m "feat(step3): 六维评估模型、评分与 24 题题库" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 5: 评估历史存储

**Files:**
- Create: `lib/core/eval/eval_store.dart`
- Create: `lib/core/eval/json_eval_store.dart`
- Modify: `lib/main.dart`
- Test: `test/eval_store_test.dart`
- Test support: 在 `test/support/test_data.dart` 增加 `InMemoryEvalStore`

**Interfaces:**
- Consumes: `EvalResult`。
- Produces:
  - `abstract class EvalStore { Future<List<EvalResult>> loadAll(); Future<void> append(EvalResult result); }`
  - `final evalStoreProvider = Provider<EvalStore>((ref) => throw UnimplementedError('请在 main() 中 override evalStoreProvider'));`
  - `class JsonEvalStore implements EvalStore { JsonEvalStore({required this.file}); final File file; }`

- [x] **Step 1: 写失败测试**

```dart
// test/eval_store_test.dart
test('追加后按 ts 升序读回', () async {
  final dir = Directory.systemTemp.createTempSync('eval_store_test');
  addTearDown(() => dir.deleteSync(recursive: true));
  final store = JsonEvalStore(file: File('${dir.path}/evals.json'));

  final later = EvalResult(ts: '2026-12-13T10:00:00.000', day: '2026-12-13', ageBand: '3岁', values: List.filled(6, 0.5), answers: const {});
  final earlier = EvalResult(ts: '2026-11-15T10:00:00.000', day: '2026-11-15', ageBand: '3岁', values: List.filled(6, 0.3), answers: const {});
  await store.append(later);
  await store.append(earlier);

  final all = await store.loadAll();
  expect(all.map((e) => e.day), ['2026-11-15', '2026-12-13']);
});

test('损坏文件隔离为 .bad 并按空历史启动', () async {
  final dir = Directory.systemTemp.createTempSync('eval_store_bad');
  addTearDown(() => dir.deleteSync(recursive: true));
  final file = File('${dir.path}/evals.json')..writeAsStringSync('not json');
  final store = JsonEvalStore(file: file);

  expect(await store.loadAll(), isEmpty);
  expect(File('${file.path}.bad').existsSync(), isTrue);
  expect(file.existsSync(), isFalse);
});
```

`test/support/test_data.dart`：

```dart
class InMemoryEvalStore implements EvalStore {
  final List<EvalResult> results = [];

  @override
  Future<List<EvalResult>> loadAll() async =>
      [...results]..sort((a, b) => a.ts.compareTo(b.ts));

  @override
  Future<void> append(EvalResult result) async => results.add(result);
}
```

- [x] **Step 2: 运行测试确认失败**

Run: `flutter test test/eval_store_test.dart`
Expected: FAIL，`JsonEvalStore` 未定义。

- [x] **Step 3: 实现**

- `eval_store.dart`：接口 + provider。
- `json_eval_store.dart`：
  - `loadAll()`：文件不存在 → `[]`；读取失败/JSON 非数组 → 删除同名 `.bad`（若存在）后 `rename` 为 `.bad`，返回 `[]`；成功则解析并按 `ts` 升序。
  - `append()`：先 `loadAll()`（确保损坏已隔离），加入结果，写临时文件 `${file.path}.tmp` 后 `rename`；目录不存在时创建。
- `main.dart`：`final evalStore = JsonEvalStore(file: File('${documents.path}${Platform.pathSeparator}evals.json'));`，在 `ProviderScope.overrides` 中加 `evalStoreProvider.overrideWithValue(evalStore)`。
- 测试中的 `InMemoryEvalStore` 供后续任务使用。

- [x] **Step 4: 运行测试确认通过**

Run: `flutter test test/eval_store_test.dart`
Expected: PASS。

- [x] **Step 5: 提交**

```bash
git add lib/core/eval/eval_store.dart lib/core/eval/json_eval_store.dart lib/main.dart test/eval_store_test.dart test/support/test_data.dart
git commit -m "feat(step3): 评估历史 JSON 存储" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 6: 评估页改造

**Files:**
- Modify: `lib/features/eval/eval_screen.dart`（整体重写）
- Test: `test/eval_screen_test.dart`

**Interfaces:**
- Consumes: `evalStoreProvider`、`evalQuestions`、`evalDimensionValues`、`suggestTier`、`isEvalDue`、`evalAgeBands`、`evalOptionLabels`、`RadarChart`/`RadarSeries`、`profile.ageBand` prefs、`nowProvider`。
- Produces: 可用的 `EvalScreen`（无历史 → 年龄段 → 24 题 → 结果；有历史 → 对比页 → 重新评估）。

- [x] **Step 1: 写失败测试**

```dart
// test/eval_screen_test.dart
Future<InMemoryEvalStore> _pumpEval(
  WidgetTester tester, {
  List<EvalResult> history = const [],
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final store = InMemoryEvalStore()..results.addAll(history);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        evalStoreProvider.overrideWithValue(store),
        nowProvider.overrideWithValue(() => DateTime(2026, 12, 13, 9)),
      ],
      child: const MaterialApp(home: EvalScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return store;
}

testWidgets('首次评估：24 题全 P → 保存写入历史', (tester) async {
  final store = await _pumpEval(tester);
  expect(find.text('开始评估'), findsOneWidget);
  await tester.tap(find.text('3岁（25~36月）'));
  await tester.tap(find.text('开始评估'));
  await tester.pumpAndSettle();

  for (var i = 0; i < 24; i++) {
    expect(find.text('第 ${i + 1}/24 题'), findsOneWidget);
    await tester.tap(find.text('P_无提示完成'));
    await tester.pump();
    await tester.tap(find.text(i == 23 ? '完成评估' : '下一题'));
    await tester.pumpAndSettle();
  }

  expect(find.text('保存并完成'), findsOneWidget);
  expect(find.textContaining('建议档位 3'), findsOneWidget);
  await tester.tap(find.text('保存并完成'));
  await tester.pumpAndSettle();
  expect(store.results.length, 1);
  expect(store.results.single.values, List.filled(6, 1.0));
});

testWidgets('有历史：显示首次/本次对比与重新评估', (tester) async {
  await _pumpEval(tester, history: [
    EvalResult(ts: '2026-11-15T10:00:00.000', day: '2026-11-15', ageBand: '3岁（25~36月）', values: List.filled(6, 0.5), answers: const {}),
    EvalResult(ts: '2026-12-13T10:00:00.000', day: '2026-12-13', ageBand: '3岁（25~36月）', values: List.filled(6, 0.8), answers: const {}),
  ]);
  expect(find.textContaining('首次评估'), findsOneWidget);
  expect(find.textContaining('本次评估'), findsOneWidget);
  expect(find.text('重新评估'), findsOneWidget);
});
```

- [x] **Step 2: 运行测试确认失败**

Run: `flutter test test/eval_screen_test.dart`
Expected: FAIL，页面仍是示例题库（找不到「开始评估」/「保存并完成」）。

- [x] **Step 3: 实现评估页**

状态机：`_EvalPhase { loading, agePick, questions, result }`。

- 初始化：`evalStore.loadAll()`；
  - 无历史 → `agePick`；预选 `prefs.getString(StorageKeys.profileAgeBand)`（若在 `evalAgeBands` 中）。
  - 有历史 → 对比页（不是 phase，而是 `agePick` 的有历史分支）。
- 年龄段页：标题「认知评估」；六个 `OutlinedButton`；底部「开始评估」。有历史时，页面先显示：
  - 两个日期，文案分别为 `首次 YYYY-MM-DD` 与 `本次 YYYY-MM-DD`；图例文案为 `首次评估`/`本次评估`（避免文本重复导致测试歧义）；
  - 双系列雷达（历史 1 条时单系列 + 「4 周后再来看对比」）；
  - 「重新评估」按钮；
  - 顶部：`isEvalDue` 时显示「距上次评估已 N 天，建议复评」。
- 题目页：维度名 + `第 n/24 题` + 题干 + `家长指导：{guidance}` + 三个 `ChoiceChip`（`evalOptionLabels`）+ 上一题/下一题；最后一题按钮文案「完成评估」。
- 结果页：`RadarChart`；有历史时 series = `首次评估`（`Color(0xFF63B8FF)`）+ `本次评估`（`Color(0xFFFFB74D)`）+ 图例行（两个色点 + 文本「首次评估」「本次评估」）；无历史单系列「本次评估」。显示「建议档位 X（当前词库仅含档位 2，建议仅供参考）」。
- 「保存并完成」：构造 `EvalResult(ts: now.toIso8601String(), day: dayString(now), ageBand: _selectedAgeBand, values: evalDimensionValues(_answers), answers: _answers)`，`await evalStore.append(result)`，`Navigator.maybePop()`。
- 「返回修改」：回到第一题，不落盘。

- [x] **Step 4: 运行测试确认通过**

Run: `flutter test test/eval_screen_test.dart`
Expected: PASS。

- [x] **Step 5: 提交**

```bash
git add lib/features/eval/eval_screen.dart test/eval_screen_test.dart
git commit -m "feat(step3): 评估页真实题库与复评对比" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 7: 折线图组件

**Files:**
- Create: `lib/core/ui/line_chart.dart`
- Test: `test/line_chart_test.dart`

**Interfaces:**
- Produces:
  - `class LineSeries { const LineSeries({required this.name, required this.color, required this.values}); final String name; final Color color; final List<double?> values; }`
  - `class LineChart extends StatelessWidget { const LineChart({super.key, required this.labels, required this.series, this.maxY, this.height = 160}); }`
  - `labels.length` 与每个 `series.values.length` 一致；`null` 表示该日无点。

- [x] **Step 1: 写失败测试**

```dart
// test/line_chart_test.dart
testWidgets('多点折线正常渲染', (tester) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: LineChart(
        labels: const ['12-01', '12-02', '12-03'],
        series: [
          LineSeries(name: '主动说出率', color: Colors.blue, values: const [0.2, null, 0.8]),
        ],
      ),
    ),
  ));
  expect(tester.takeException(), isNull);
  expect(find.byType(CustomPaint), findsWidgets);
});

testWidgets('0/1 个点显示占位文案', (tester) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: LineChart(
        labels: const ['12-01'],
        series: [LineSeries(name: 'x', color: Colors.blue, values: const [0.5])],
      ),
    ),
  ));
  expect(find.text('数据还不够'), findsOneWidget);
});
```

- [x] **Step 2: 运行测试确认失败**

Run: `flutter test test/line_chart_test.dart`
Expected: FAIL，`LineChart` 未定义。

- [x] **Step 3: 实现**

- 统计所有 series 中非 null 点数；`< 2` → `Center(child: Text('数据还不够'))`。
- `maxY ??= max(1.0, 所有非 null 值的最大值)`；比率图调用方传 `maxY: 1.0`。
- CustomPainter 画：
  - 3 条水平网格线（0/50%/100%）；
  - 每个非 null 点画圆点；相邻非 null 点之间画线段（遇到 null 断线）；
  - x 轴标签：`labels.first`、`labels[labels.length~/2]`、`labels.last`，用 `TextPainter` 画在底部；
  - y 最大值标签（如 `100%` 或整数）。
- 颜色由调用方传入，默认蓝 `Color(0xFF63B8FF)`。

- [x] **Step 4: 运行测试确认通过**

Run: `flutter test test/line_chart_test.dart`
Expected: PASS。

- [x] **Step 5: 提交**

```bash
git add lib/core/ui/line_chart.dart test/line_chart_test.dart
git commit -m "feat(step3): 自绘折线图组件" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 8: 进步页概览与入口

**Files:**
- Create: `lib/features/progress/progress_controller.dart`
- Create: `lib/features/progress/progress_screen.dart`
- Modify: `lib/core/plan/plan_models.dart`（完成度编解码）
- Modify: `lib/core/record/record_store.dart`（增加 `loadAll()` 默认实现）
- Modify: `lib/features/today/today_controller.dart`（复用编解码）
- Modify: `lib/app/router.dart`
- Modify: `lib/features/today/today_screen.dart`（AppBar 进步图标）
- Modify: `lib/features/today/today_complete_view.dart`（看进步按钮）
- Test: `test/completion_codec_test.dart`
- Test: `test/progress_screen_test.dart`
- Test: 扩展 `test/record_store_test.dart`（`loadAll`）
- Test: 扩展 `test/today_screen_test.dart`（断言进步入口）

**Interfaces:**
- Consumes: `wordBankProvider`、`sharedPrefsProvider`、`recordStoreProvider.loadAll()`、`evalStoreProvider`、`ProgressAggregator`、`buildWeeklyReportInput`、`RuleBasedReportWriter`、`LineChart`、`isEvalDue`。
- Produces:
  - `List<DayCompletion> decodeDayCompletions(String raw)`
  - `String encodeDayCompletions(Iterable<DayCompletion> values)`
  - `class ProgressData { const ProgressData({required this.snapshot, required this.report, required this.evalHistory, required this.hasRecords}); }`（`hasRecords = events.isNotEmpty`，供导出禁用判断）
  - `final progressProvider = FutureProvider<ProgressData>(...)`
  - `class ProgressScreen extends ConsumerWidget`

- [x] **Step 1: 写失败测试**

`test/completion_codec_test.dart`：

```dart
test('完成度编解码往返', () {
  const values = [DayCompletion(day: '2026-12-12', done: 2, total: 3)];
  final raw = encodeDayCompletions(values);
  final back = decodeDayCompletions(raw);
  expect(back.single.day, '2026-12-12');
  expect(back.single.done, 2);
});

test('损坏完成度返回空列表', () {
  expect(decodeDayCompletions('not json'), isEmpty);
});
```

`test/record_store_test.dart` 追加：

```dart
test('loadAll 返回所有日期的记录', () async {
  final dir = Directory.systemTemp.createTempSync('record_load_all');
  addTearDown(() => dir.deleteSync(recursive: true));
  final store = JsonRecordStore(root: dir);
  await store.append(PracticeEvent(ts: '2026-12-12T10:00:00.000', day: '2026-12-12', taskType: 'say', targetId: 'food_0', promptLevel: PromptLevel.p));
  await store.append(PracticeEvent(ts: '2025-01-01T10:00:00.000', day: '2025-01-01', taskType: 'say', targetId: 'food_0', promptLevel: PromptLevel.p));

  expect((await store.loadAll()).map((e) => e.day), ['2025-01-01', '2026-12-12']);
});
```

`test/progress_screen_test.dart`：

```dart
Future<ProviderContainer> _pumpProgress(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({
    StorageKeys.todayCompletions:
        '{"2026-12-12":{"day":"2026-12-12","done":2,"total":3}}',
  });
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final store = InMemoryRecordStore()
    ..events.addAll([
      PracticeEvent(ts: '2026-12-12T10:00:00.000', day: '2026-12-12', taskType: 'say', targetId: 'food_0', promptLevel: PromptLevel.p),
      PracticeEvent(ts: '2026-12-12T10:01:00.000', day: '2026-12-12', taskType: 'say', targetId: 'food_0', promptLevel: PromptLevel.p),
      PracticeEvent(ts: '2026-12-12T10:02:00.000', day: '2026-12-12', taskType: 'mand', targetId: 'r_biscuit', promptLevel: PromptLevel.p, reinforcerId: 'r_biscuit'),
    ]);
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    recordStoreProvider.overrideWithValue(store),
    wordBankRepositoryProvider.overrideWithValue(const FakeWordBankRepository()),
    evalStoreProvider.overrideWithValue(InMemoryEvalStore()),
    nowProvider.overrideWithValue(() => DateTime(2026, 12, 12, 9)),
  ]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: const MaterialApp(home: ProgressScreen()),
  ));
  await tester.pumpAndSettle();
  return container;
}

testWidgets('概览显示三个数、周报与两个 Tab', (tester) async {
  await _pumpProgress(tester);
  expect(find.text('概览'), findsOneWidget);
  expect(find.text('词表'), findsOneWidget);
  expect(find.text('新掌握'), findsOneWidget);
  expect(find.text('主动表达'), findsOneWidget);
  expect(find.text('完成天数'), findsOneWidget);
  expect(find.textContaining('这周完成 1 天训练'), findsOneWidget);
});
```

- [x] **Step 2: 运行测试确认失败**

Run: `flutter test test/completion_codec_test.dart test/progress_screen_test.dart`
Expected: FAIL，符号未定义。

- [x] **Step 3: 实现**

- `plan_models.dart`：把 `today_controller._decodeCompletions` 的逻辑提取为公开 `decodeDayCompletions`；新增 `encodeDayCompletions`。`today_controller._writeCompletion/_readCompletions` 改调它们，行为不变。
- `record_store.dart`：在 `RecordStore` 抽象类里加具体默认方法：
  ```dart
  Future<List<PracticeEvent>> loadAll() =>
      loadRange(fromDay: '0000-01-01', toDay: '9999-12-31');
  ```
- `progress_controller.dart`：
  ```dart
  final progressProvider = FutureProvider<ProgressData>((ref) async {
    final now = ref.read(nowProvider)();
    final today = dayString(now);
    final rawBank = await ref.watch(wordBankProvider.future);
    final prefs = ref.read(sharedPrefsProvider);
    final seeded = prefs.getStringList(StorageKeys.seedMasteredWords).toSet();
    final disabled = prefs.getStringList(StorageKeys.wordsDisabled).toSet();
    final events = await ref.read(recordStoreProvider).loadAll();
    final completions = decodeDayCompletions(prefs.getString(StorageKeys.todayCompletions));
    final snapshot = ProgressAggregator.snapshot(today: today, bank: rawBank, events: events, completions: completions, seededWordIds: seeded, disabledWordIds: disabled);
    final reportInput = buildWeeklyReportInput(today: today, bank: rawBank, snapshot: snapshot, events: events);
    final report = const RuleBasedReportWriter().write(reportInput);
    final evals = await ref.read(evalStoreProvider).loadAll();
    return ProgressData(
      snapshot: snapshot,
      report: report,
      evalHistory: evals,
      hasRecords: events.isNotEmpty,
    );
  });
  ```
- `progress_screen.dart`：
  - `DefaultTabController(length: 2)` 包裹 `Scaffold`；
  - AppBar 标题「进步」，底部 `TabBar`（概览/词表）；此任务先不添加导出图标；
  - `progressProvider.when(loading/error/data)`；
  - 概览 Tab：`ListView`，依次周报 `Card`、三个数字块（`Row` + `Expanded` `Card`）、两个 `LineChart` 卡片；`isEvalDue` 时顶部加「该复评了」`Card`，点击 `context.push('/eval')`；
  - 图表：`sayRateSeries` 传 `maxY: 1.0`，标签用 `MM-DD`；`masterySeries` 自动上限；
  - 词表 Tab 暂时放 `const Center(child: Text('词表内容'))`，Task 9 替换（避免与 Tab 标签「词表」重名，保证测试唯一）。
- `router.dart`：`GoRoute(path: '/progress', builder: (ctx, state) => const ProgressScreen())`。
- `today_screen.dart`：AppBar actions 增加 `IconButton(tooltip: '进步', icon: Icon(Icons.insights), onPressed: () => context.push('/progress'))`。
- `today_complete_view.dart`：在「去课程库看看」旁/下加 `OutlinedButton(onPressed: () => context.push('/progress'), child: Text('看进步'))`。
- `today_screen_test.dart`：在完成引导后断言 `find.byIcon(Icons.insights), findsOneWidget`。

- [x] **Step 4: 运行测试确认通过**

Run: `flutter test test/completion_codec_test.dart test/progress_screen_test.dart test/record_store_test.dart test/today_screen_test.dart`
Expected: PASS。

- [x] **Step 5: 提交**

```bash
git add lib/core/plan/plan_models.dart lib/core/record/record_store.dart lib/features/today/today_controller.dart lib/features/progress lib/app/router.dart lib/features/today/today_screen.dart lib/features/today/today_complete_view.dart test/completion_codec_test.dart test/progress_screen_test.dart test/record_store_test.dart test/today_screen_test.dart
git commit -m "feat(step3): 进步页概览与入口" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 9: 词表 Tab

**Files:**
- Create: `lib/features/progress/word_list_tab.dart`
- Modify: `lib/features/progress/progress_screen.dart`（词表 Tab 使用 `WordListTab`）
- Test: `test/word_list_tab_test.dart`

**Interfaces:**
- Consumes: `WordProgress`。
- Produces: `class WordListTab extends StatefulWidget { const WordListTab({super.key, required this.words}); final List<WordProgress> words; }`

- [x] **Step 1: 写失败测试**

```dart
// test/word_list_tab_test.dart
List<WordProgress> _words() => [
      const WordProgress(
        word: Word(wordId: 'food_0', name: '饼干', categoryId: 'food'),
        categoryName: '食物',
        status: WordStatus.mastered,
        stuck: false,
        disabled: false,
      ),
      const WordProgress(
        word: Word(wordId: 'food_1', name: '杯子', categoryId: 'food'),
        categoryName: '食物',
        status: WordStatus.learning,
        stuck: true,
        disabled: false,
      ),
      const WordProgress(
        word: Word(wordId: 'food_2', name: '酸奶', categoryId: 'food'),
        categoryName: '食物',
        status: WordStatus.learning,
        stuck: false,
        disabled: true,
      ),
    ];

testWidgets('词表显示状态、卡住与停用', (tester) async {
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: WordListTab(words: _words()))));
  expect(find.text('食物'), findsOneWidget);
  expect(find.text('饼干'), findsOneWidget);
  expect(find.text('卡住'), findsOneWidget);
  expect(find.text('已停用'), findsOneWidget);
  expect(find.widgetWithText(FilterChip, '已掌握'), findsOneWidget);
});

testWidgets('筛选只看学习中', (tester) async {
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: WordListTab(words: _words()))));
  await tester.tap(find.widgetWithText(FilterChip, '学习中'));
  await tester.pumpAndSettle();
  expect(find.text('饼干'), findsNothing);
  expect(find.text('杯子'), findsOneWidget);
});
```

- [x] **Step 2: 运行测试确认失败**

Run: `flutter test test/word_list_tab_test.dart`
Expected: FAIL，`WordListTab` 未定义。

- [x] **Step 3: 实现**

- 顶部 `Wrap`/`ListView` 筛选 `FilterChip`：全部 / 未学 / 学习中 / 已掌握；状态用 `WordStatus` 匹配。
- 按 `categoryName` 分组，保持传入顺序；每组一个标题 + 词行。
- 每行：词名、状态标签（未学灰 / 学习中橙 / 已掌握绿）、`stuck` 时「卡住」橙色徽标、`disabled` 时「已停用」灰标并整行置灰。
- 空筛选结果时显示「没有符合条件的词」。
- 替换 `progress_screen.dart` 词表 Tab 的占位组件为 `WordListTab(words: data.snapshot.words)`。

- [x] **Step 4: 运行测试确认通过**

Run: `flutter test test/word_list_tab_test.dart test/progress_screen_test.dart`
Expected: PASS。

- [x] **Step 5: 提交**

```bash
git add lib/features/progress/word_list_tab.dart lib/features/progress/progress_screen.dart test/word_list_tab_test.dart
git commit -m "feat(step3): 词表视图与状态筛选" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 10: 今日页轻提示

**Files:**
- Create: `lib/features/today/today_hints.dart`
- Create: `lib/features/today/hint_banner.dart`
- Modify: `lib/core/storage/storage_keys.dart`（两个关闭键）
- Modify: `lib/features/today/today_screen.dart`（`_TodayBody` 改为 ConsumerWidget 并渲染提示）
- Test: `test/today_hints_test.dart`
- Modify: `test/today_screen_test.dart`、`test/today_flow_test.dart`（补 `evalStoreProvider` override）

**Interfaces:**
- Consumes: `evalStoreProvider`、`recordStoreProvider`、`sharedPrefsProvider`、`nowProvider`、`isEvalDue`、`detectSaturation`、`decodeSkipDays`、`defaultReinforcers`。
- Produces:
  - `StorageKeys.hintsReevalDismissed = 'hints.reevalDismissed'`
  - `StorageKeys.hintsSaturationDismissed = 'hints.saturationDismissed'`
  - `enum TodayHintKind { reeval, saturation }`
  - `class TodayHint { const TodayHint({required this.kind, required this.message}); }`
  - `final todayHintsProvider = FutureProvider<List<TodayHint>>(...)`
  - `Future<void> dismissTodayHint(PrefsService prefs, TodayHintKind kind, String day)`
  - `class HintBanner extends StatelessWidget`（message、onTap、onDismiss）

- [x] **Step 1: 写失败测试**

```dart
// test/today_hints_test.dart
testWidgets('复评到期显示提示，关闭后当天消失', (tester) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final evalStore = InMemoryEvalStore()
    ..results.add(EvalResult(
      ts: '2026-11-15T10:00:00.000',
      day: '2026-11-15',
      ageBand: '3岁（25~36月）',
      values: List.filled(6, 0.5),
      answers: const {},
    ));
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    evalStoreProvider.overrideWithValue(evalStore),
    recordStoreProvider.overrideWithValue(InMemoryRecordStore()),
    wordBankRepositoryProvider.overrideWithValue(const FakeWordBankRepository()),
    nowProvider.overrideWithValue(() => DateTime(2026, 12, 13, 9)),
  ]);
  addTearDown(container.dispose);
  await container.read(todayProvider.future);
  await container.read(todayProvider.notifier).completeOnboarding({});

  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: const MaterialApp(home: TodayScreen()),
  ));
  await tester.pumpAndSettle();
  expect(find.textContaining('该复评了'), findsOneWidget);

  await tester.tap(find.byIcon(Icons.close).first);
  await tester.pumpAndSettle();
  expect(find.textContaining('该复评了'), findsNothing);
  expect(prefs.getString(StorageKeys.hintsReevalDismissed), '2026-12-13');
});

testWidgets('连续使用强化物显示饱和提示', (tester) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final store = InMemoryRecordStore()
    ..events.addAll([
      for (final day in ['2026-12-11', '2026-12-12', '2026-12-13'])
        PracticeEvent(
          ts: '${day}T10:00:00.000',
          day: day,
          taskType: 'mand',
          targetId: 'r_biscuit',
          promptLevel: PromptLevel.p,
          reinforcerId: 'r_biscuit',
        ),
    ]);
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    evalStoreProvider.overrideWithValue(InMemoryEvalStore()),
    recordStoreProvider.overrideWithValue(store),
    wordBankRepositoryProvider.overrideWithValue(const FakeWordBankRepository()),
    nowProvider.overrideWithValue(() => DateTime(2026, 12, 13, 9)),
  ]);
  addTearDown(container.dispose);
  await container.read(todayProvider.future);
  await container.read(todayProvider.notifier).completeOnboarding({});
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: const MaterialApp(home: TodayScreen()),
  ));
  await tester.pumpAndSettle();
  expect(find.textContaining('「饼干」已连续 3 天使用'), findsOneWidget);
});
```

- [x] **Step 2: 运行测试确认失败**

Run: `flutter test test/today_hints_test.dart`
Expected: FAIL，`todayHintsProvider` 未定义；现有 `today_screen_test`/`today_flow_test` 可能因缺少 `evalStoreProvider` 报错。

- [x] **Step 3: 实现**

- `today_hints.dart`：
  - 读取 `today = dayString(nowProvider())`；
  - 评估历史：`isEvalDue` 且 `prefs.getString(hintsReevalDismissed) != today` → 提示「该复评了：距上次评估已 N 天」；
  - 近 7 天记录：`loadRange(fromDay: shiftDay(today,-7), toDay: today)`；`detectSaturation(...)` 非空且未关闭 → 提示 `advice.message`；
  - 返回顺序：复评在前、饱和在后；饱和最多一条。
- `hint_banner.dart`：`Material` + `InkWell`，左侧 `Icons.info_outline`，中间 `Expanded(Text(message))`，右侧 `IconButton(Icons.close)`；`onTap` 可选。
- `today_screen.dart`：`_TodayBody` 改 `ConsumerWidget`；在标题上方渲染 `ref.watch(todayHintsProvider).value ?? const []`；每条的 `onDismiss` 调 `dismissTodayHint(prefs, kind, today.day)` 后 `ref.invalidate(todayHintsProvider)`；复评提示 `onTap: () => context.push('/eval')`，饱和提示 `onTap: () => context.push('/today/mand')`。
- `storage_keys.dart`：加两个关闭键。
- 更新 `test/today_screen_test.dart` 与 `test/today_flow_test.dart` 的 overrides，加入 `evalStoreProvider.overrideWithValue(InMemoryEvalStore())`。

- [x] **Step 4: 运行测试确认通过**

Run: `flutter test test/today_hints_test.dart test/today_screen_test.dart test/today_flow_test.dart`
Expected: PASS。

- [x] **Step 5: 提交**

```bash
git add lib/features/today/today_hints.dart lib/features/today/hint_banner.dart lib/core/storage/storage_keys.dart lib/features/today/today_screen.dart test/today_hints_test.dart test/today_screen_test.dart test/today_flow_test.dart
git commit -m "feat(step3): 今日页复评与饱和提示" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 11: 记录导出

**Files:**
- Create: `lib/core/record/export_builder.dart`
- Create: `lib/core/record/file_sharer.dart`
- Create: `lib/core/record/export_service.dart`
- Modify: `lib/features/progress/progress_screen.dart`（导出图标）
- Modify: `lib/main.dart`（`FileSharer`、临时目录）
- Modify: `pubspec.yaml`（`share_plus`）
- Test: `test/export_builder_test.dart`
- Test: `test/export_service_test.dart`

**Interfaces:**
- Consumes: `RecordStore`、`EvalStore`、`PracticeEvent`、`EvalResult`、`dayString`。
- Produces:
  - `String buildExportJson({required List<PracticeEvent> records, required List<EvalResult> evaluations, required String exportedAt})`
  - `abstract class FileSharer { Future<void> shareFile(String path, {String? subject}); }`
  - `class SharePlusFileSharer implements FileSharer`
  - `final fileSharerProvider = Provider<FileSharer>((ref) => throw UnimplementedError(...));`
  - `final exportTempDirProvider = Provider<Future<Directory> Function()>((ref) => getTemporaryDirectory);`
  - `class ExportException implements Exception { const ExportException(this.message); final String message; }`
  - `class ExportService { ExportService({required this.recordStore, required this.evalStore, required this.fileSharer, required this.tempDir, required this.now}); Future<void> exportAll(); }`

- [x] **Step 1: 写失败测试**

```dart
// test/export_builder_test.dart
test('合并 JSON：字段齐全、按 ts 升序', () {
  final json = buildExportJson(
    records: [
      _event('2026-12-13T10:00:00.000', '2026-12-13'),
      _event('2026-12-12T10:00:00.000', '2026-12-12'),
    ],
    evaluations: [
      EvalResult(ts: '2026-12-13T11:00:00.000', day: '2026-12-13', ageBand: '3岁', values: List.filled(6, 0.5), answers: const {}),
    ],
    exportedAt: '2026-12-13T21:30:00.000',
  );
  final decoded = jsonDecode(json) as Map<String, dynamic>;
  expect(decoded['app'], 'ai4asd');
  expect(decoded['version'], 1);
  expect((decoded['records'] as List).length, 2);
  expect((decoded['records'] as List).first['day'], '2026-12-12');
  expect((decoded['evaluations'] as List).length, 1);
});
```

`test/export_service_test.dart`：

```dart
test('导出写文件并调用分享器', () async {
  final dir = Directory.systemTemp.createTempSync('export_test');
  addTearDown(() => dir.deleteSync(recursive: true));
  final store = InMemoryRecordStore()..events.add(_event('2026-12-13T10:00:00.000', '2026-12-13'));
  final evals = InMemoryEvalStore();
  final sharer = _RecordingSharer();

  final service = ExportService(
    recordStore: store,
    evalStore: evals,
    fileSharer: sharer,
    tempDir: () async => dir,
    now: () => DateTime(2026, 12, 13, 21, 30),
  );
  await service.exportAll();

  expect(sharer.paths.single, endsWith('ai4asd-export-2026-12-13.json'));
  final decoded = jsonDecode(File(sharer.paths.single).readAsStringSync());
  expect((decoded['records'] as List).length, 1);
});

test('无内容时抛 ExportException', () async {
  final service = ExportService(
    recordStore: InMemoryRecordStore(),
    evalStore: InMemoryEvalStore(),
    fileSharer: _RecordingSharer(),
    tempDir: () async => Directory.systemTemp,
    now: () => DateTime(2026, 12, 13),
  );
  expect(service.exportAll(), throwsA(isA<ExportException>()));
});

test('分享失败时删除已写文件', () async {
  final dir = Directory.systemTemp.createTempSync('export_fail');
  addTearDown(() => dir.deleteSync(recursive: true));
  final store = InMemoryRecordStore()
    ..events.add(_event('2026-12-13T10:00:00.000', '2026-12-13'));
  final service = ExportService(
    recordStore: store,
    evalStore: InMemoryEvalStore(),
    fileSharer: _ThrowingSharer(),
    tempDir: () async => dir,
    now: () => DateTime(2026, 12, 13),
  );
  expect(service.exportAll(), throwsA(isA<StateError>()));
  expect(
    dir.listSync().whereType<File>().where((f) => f.path.endsWith('.json')),
    isEmpty,
  );
});
```

在 `test/progress_screen_test.dart` 增加：

```dart
class _RecordingSharer implements FileSharer {
  final List<String> paths = [];
  @override
  Future<void> shareFile(String path, {String? subject}) async => paths.add(path);
}

testWidgets('无内容时点击导出只提示不分享', (tester) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final sharer = _RecordingSharer();
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    recordStoreProvider.overrideWithValue(InMemoryRecordStore()),
    wordBankRepositoryProvider.overrideWithValue(const FakeWordBankRepository()),
    evalStoreProvider.overrideWithValue(InMemoryEvalStore()),
    fileSharerProvider.overrideWithValue(sharer),
    exportTempDirProvider.overrideWithValue(() async => Directory.systemTemp),
    nowProvider.overrideWithValue(() => DateTime(2026, 12, 12, 9)),
  ]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: const MaterialApp(home: ProgressScreen()),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.ios_share));
  await tester.pump();
  expect(find.text('还没有可导出的内容'), findsOneWidget);
  expect(sharer.paths, isEmpty);
});
```

- [x] **Step 2: 运行测试确认失败**

Run: `flutter test test/export_builder_test.dart test/export_service_test.dart`
Expected: FAIL，符号未定义。

- [x] **Step 3: 实现**

- `export_builder.dart`：按 `ts` 升序排序记录与评估；输出规格 §7 的 JSON；用 `jsonEncode`。
- `file_sharer.dart`：
  - `SharePlusFileSharer.shareFile` 用 `SharePlus.instance.share(ShareParams(files: [XFile(path)], subject: subject))`；
  - `exportTempDirProvider` 默认 `getTemporaryDirectory`。
- `export_service.dart`：
  - `exportAll()`：`loadAll()` 两边；都空 → `ExportException('还没有可导出的内容')`；
  - 文件名 `ai4asd-export-${dayString(now())}.json`；写 `tempDir`（不存在则创建）；
  - 写失败或分享失败：删除已写文件后 rethrow；
  - 分享成功保留临时文件（系统分享可能异步读取）。
- `pubspec.yaml`：`share_plus: ^12.0.0`；运行 `flutter pub get`。
- `main.dart`：注入 `fileSharerProvider.overrideWithValue(const SharePlusFileSharer())` 和 `exportTempDirProvider.overrideWithValue(getTemporaryDirectory)`。
- `progress_screen.dart`：AppBar 加导出 `IconButton(Icons.ios_share)`；点击：
  - 若 `!data.hasRecords && data.evalHistory.isEmpty` → `SnackBar('还没有可导出的内容')`；
  - 否则构造 `ExportService` 并 `await exportAll()`；异常 → `SnackBar('导出失败：$e')`。

- [x] **Step 4: 运行测试确认通过**

Run: `flutter test test/export_builder_test.dart test/export_service_test.dart test/progress_screen_test.dart`
Expected: PASS。

- [x] **Step 5: 提交**

```bash
git add lib/core/record/export_builder.dart lib/core/record/file_sharer.dart lib/core/record/export_service.dart lib/features/progress/progress_screen.dart lib/main.dart pubspec.yaml pubspec.lock test/export_builder_test.dart test/export_service_test.dart test/progress_screen_test.dart
git commit -m "feat(step3): 记录与评估一键导出" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 12: 修复引导期「已会」覆盖

**Files:**
- Modify: `lib/features/today/today_controller.dart`（`completeOnboarding`）
- Test: `test/today_controller_test.dart`（追加用例）

**Interfaces:**
- Consumes: `StorageKeys.seedMasteredWords`、`MasteryEvaluator`。
- Produces: `completeOnboarding` 对已会词做并集，不覆盖。

- [x] **Step 1: 写失败测试**

在 `test/today_controller_test.dart` 追加：

```dart
test('引导完成合并已有已会词，不覆盖', () async {
  final container = await makeContainer(
    prefsValues: {
      StorageKeys.seedMasteredWords: ['food_0'],
    },
  );
  await container.read(todayProvider.future);
  await container.read(todayProvider.notifier).completeOnboarding({'food_1'});

  final prefs = container.read(sharedPrefsProvider);
  final seeded = prefs.getStringList(StorageKeys.seedMasteredWords).toSet();
  expect(seeded, containsAll(['food_0', 'food_1']));

  final state = container.read(todayProvider).value!;
  expect(state.wordStatus['food_0'], WordStatus.mastered);
  expect(state.wordStatus['food_1'], WordStatus.mastered);
});
```

- [x] **Step 2: 运行测试确认失败**

Run: `flutter test test/today_controller_test.dart --plain-name "引导完成合并已有已会词，不覆盖"`
Expected: FAIL，`food_0` 不在 `seeded` 中。

- [x] **Step 3: 实现**

`completeOnboarding` 开头：

```dart
final existingSeeded =
    prefs.getStringList(StorageKeys.seedMasteredWords).toSet();
final mergedSeeded = {...existingSeeded, ...seededWordIds};
```

用 `mergedSeeded` 替代 `seededWordIds` 传入 `MasteryEvaluator.evaluateAll` 并写回 prefs。

- [x] **Step 4: 运行测试确认通过**

Run: `flutter test test/today_controller_test.dart`
Expected: PASS。

- [x] **Step 5: 提交**

```bash
git add lib/features/today/today_controller.dart test/today_controller_test.dart
git commit -m "fix(step3): 引导完成合并已会词而非覆盖" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 13: 全量验收

**Files:**
- 无新增代码；发现问题回到对应任务修复并重跑。

- [x] **Step 1: 静态分析与全量测试**

Run:
```bash
flutter analyze
flutter test
```
Expected：`No issues found!`，全部测试 PASS。

- [x] **Step 2: 构建 debug APK**

Run: `flutter build apk --debug`
Expected：生成 `build\app\outputs\flutter-apk\app-debug.apk`。中文路径下 aapt 的 `Illegal byte sequence` 警告为非致命现象。

- [ ] **Step 3: 人工验收（家长视角）** <!-- 待真机验收 -->

1. 构造一周记录，核对进步页三个数与两条曲线；
2. 词表状态与「卡住」徽标符合预期；
3. 今日页复评提示、饱和提示按条件出现，关闭后当天不再出现；
4. 完成一次评估并保存，再模拟 28 天后进入，看到复评提示与双系列对比；
5. 点击导出，系统分享面板出现，JSON 含记录与评估；
6. 引导期在词库管理勾「已会」→ 返回完成引导 → 该词仍是已掌握。

- [x] **Step 4: 如有修复则提交** <!-- 条件不成立：无修复，无需提交 -->

```bash
git add -A
git commit -m "fix(step3): 验收问题修复" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

（全部通过且工作区 clean 时跳过此步。）
