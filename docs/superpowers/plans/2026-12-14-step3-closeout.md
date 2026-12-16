# 第 3 步收尾（验收 + 清理 + 合并）Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

> **进度口径**：本文件的复选框于 2026-12-15 按 git log 与代码实际状态回填；
> 未勾项为尚未执行的人工验收。以 git log 与代码为准。

**Goal:** 清理 8 项已知小遗留，完成全量验证，把 `dev` 通过 PR 合入 `main`，并交付真机验收清单。

**Architecture:** 三组独立提交：测试补强与共享假音频、生产代码重构（命名/死字段/死常量）、进步页导出解耦与聚合去重。全部为小步改动，无数据结构或内容变更；每组提交后跑相关测试，最后全量验证再推送。

**Tech Stack:** Flutter 3.50 / Dart 3.14、Riverpod 3、flutter_test、PowerShell（Windows 路径）。

**Spec:** `docs/superpowers/specs/2026-12-14-step3-closeout-design.md`

## Global Constraints

- 项目根目录：`E:\开源项目\自闭症\ai4asd`；所有命令用 PowerShell 在根目录执行。
- 不新增依赖，不修改 `assets/`、词库 JSON、音频或图卡。
- 防抖行为不得改变：`AnswerGuard` 类、`answer_guard_test.dart` 与 `RoundEngine.submitAnswer` 内部持锁逻辑全部保留。
- 空内容导出文案必须保持「还没有可导出的内容」；其他导出错误保持「导出失败：$e」。
- 不改变进步页聚合结果，只减少重复计算。
- 每个提交信息末尾加：`Co-Authored-By: Claude Code <noreply@anthropic.com>`。
- 基线：最近记录 `flutter test` 294 例全绿；执行 Task 1 前先复核。若实际数量与 294 不同，按「实际基线 + 新增用例数」判断，并在完成说明中记录实际值。
- 三个提交的顺序与信息固定：
  1. `test(cleanup): 补齐断言并复用测试假音频`
  2. `refactor(cleanup): 修正命名并删除模板 guard 透传与 bgm 死常量`
  3. `fix(progress): 导出与聚合解耦并去除重复计算`

## Review Focus

- **聚合失败时导出**：词库加载失败导致进步页错误态时，导出按钮仍可点并调用分享，不能因聚合失败丢掉原始记录导出能力 → Task 3 新用例覆盖。
- **空内容导出**：无记录且无评估时，只显示「还没有可导出的内容」，不调用 `FileSharer` → Task 3 现有用例覆盖。
- **听指令 targets 边界**：`targets` 含停用词或未知 id 时静默跳过、不抛异常 → Task 1 两个新用例覆盖。
- **模板 guard 删除后的点击防抖**：防抖仍由引擎保证，快速连点不会双提交 → Task 2 回归 `tap_select_tap_test.dart`、`round_engine_test.dart`、`answer_guard_test.dart`。
- **真实词库词名重复**：67 个词名全局唯一是判序前提 → Task 1 真实资产用例覆盖。

---

### Task 1: 测试补强与共享假音频

**Files:**
- Modify: `test/word_bank_assets_test.dart`
- Modify: `test/instruction_specs_test.dart`
- Create: `test/support/fake_audio.dart`
- Modify: `test/instruction_screen_test.dart`（删除本地 `_FakeAudio`，改用共享 `FakeAudio`）
- Modify: `test/say_screen_test.dart`（同上）

**Interfaces:**
- Consumes: `AssetWordBankRepository().load()`、`buildInstructionSpecs({required String day, required int steps, required WordBank bank, required Map<String, WordStatus> wordStatus, required List<String> sayWordIds, List<String>? targets, int count = 5})`、`AudioService`。
- Produces: `test/support/fake_audio.dart` 中的 `class FakeAudio implements AudioService`，字段 `List<List<String?>> questions`、`int correct`、`int incorrect`、`int praise`；后续测试统一使用它。

- [x] **Step 1: 在 `test/word_bank_assets_test.dart` 写入词名唯一用例**

在 `main()` 内追加：

```dart
test('词库 name 全局唯一', () async {
  final bank = await const AssetWordBankRepository().load();
  final seen = <String, String>{};
  final duplicates = <String>[];
  for (final word in bank.words) {
    final previous = seen[word.name];
    if (previous != null) {
      duplicates.add('${word.name} ($previous / ${word.wordId})');
    } else {
      seen[word.name] = word.wordId;
    }
  }
  expect(duplicates, isEmpty, reason: '重复词名：${duplicates.join(', ')}');
});
```

- [x] **Step 2: 运行词名用例**

Run: `flutter test test/word_bank_assets_test.dart`
Expected: PASS（预检已确认 67 个词名无重复；若失败，说明真实词库有重复，停止并报告，不要改词库数据）。

- [x] **Step 3: 在 `test/instruction_specs_test.dart` 写入两个 target 边界用例**

先把测试辅助 `_w` 改为支持停用标记：

```dart
Word _w(String id, String category, {bool disabled = false}) => Word(
      wordId: id,
      name: id,
      categoryId: category,
      image: 'assets/content/cards/$id.png',
      disabled: disabled,
    );
```

在 `main()` 内追加：

```dart
test('targets 含停用词：跳过停用词', () {
  final bank = WordBank([
    WordCategory(categoryId: 'food', name: '食物', words: [
      _w('food_0', 'food'),
      _w('food_1', 'food', disabled: true),
      _w('food_2', 'food'),
    ]),
  ]);
  final specs = buildInstructionSpecs(
    day: '2026-12-12',
    steps: 1,
    bank: bank,
    wordStatus: _mastered(bank),
    sayWordIds: const [],
    targets: const ['food_0', 'food_1'],
  );
  expect(specs.map((s) => s.word.wordId), ['food_0']);
});

test('targets 只含未知 id：返回空且不抛异常', () {
  final bank = _bank();
  final specs = buildInstructionSpecs(
    day: '2026-12-12',
    steps: 1,
    bank: bank,
    wordStatus: _mastered(bank),
    sayWordIds: const [],
    targets: const ['no_such_word'],
  );
  expect(specs, isEmpty);
});
```

- [x] **Step 4: 运行 target 边界用例**

Run: `flutter test test/instruction_specs_test.dart`
Expected: PASS（两个用例锁定现有跳过行为）。

- [x] **Step 5: 创建共享 `FakeAudio` 并替换两处本地类**

创建 `test/support/fake_audio.dart`：把 `test/instruction_screen_test.dart` 中 `class _FakeAudio implements AudioService` 的实现原样移入，类名改为 `FakeAudio`，保留全部字段与 override 方法；文件顶部 import：

```dart
import 'package:ai4asd/core/audio/audio_service.dart';
```

在 `test/instruction_screen_test.dart`：

- 删除本地 `_FakeAudio` 类；
- 如有 `import 'package:ai4asd/core/audio/audio_service.dart';` 仅因该类而存在，则删除；
- 添加 `import 'support/fake_audio.dart';`；
- 把所有 `_FakeAudio()` 替换为 `FakeAudio()`（该文件共 3 处实例化，约在 103 / 132 / 319 行）。

在 `test/say_screen_test.dart` 做同样处理（共 1 处实例化，类定义 1 处）。

- [x] **Step 6: 运行受影响的两个页面测试**

Run: `flutter test test/instruction_screen_test.dart test/say_screen_test.dart`
Expected: PASS，行为与断言不变。

- [x] **Step 7: 全量测试**

Run: `flutter test`
Expected: All tests passed（应为 297 例：基线 294 + 词名 1 例 + target 边界 2 例；导出用例尚未加入）。

- [x] **Step 8: 提交**

```powershell
git add test/word_bank_assets_test.dart test/instruction_specs_test.dart test/support/fake_audio.dart test/instruction_screen_test.dart test/say_screen_test.dart
git commit -m "test(cleanup): 补齐断言并复用测试假音频" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 2: 重构清理（命名、guard 死字段、bgm 死常量）

**Files:**
- Modify: `lib/core/plan/instruction_rules.dart`
- Modify: `lib/features/training/engine/round_callbacks.dart`
- Modify: `lib/features/training/engine/round_engine.dart`
- Modify: `lib/features/training/widgets/training_scaffold.dart`
- Modify: `lib/features/say/say_screen.dart`
- Modify: `lib/features/instruction/instruction_screen.dart`
- Modify: `lib/core/audio/audio_assets.dart`
- Modify: `test/say_word_template_test.dart`
- Modify: `test/sequence_tap_template_test.dart`
- Modify: `test/tap_select_tap_test.dart`

**Interfaces:**
- Consumes: 现有 `RoundEngine`、`RoundTemplateArgs`、`AnswerGuard`。
- Produces: `RoundTemplateArgs({required TrainingRound round, required RoundEngineApi engine, required void Function(String) toast, bool hintVisible = false})`（无 `guard`）；`RoundEngine` 不再暴露 `guardOrNull`，内部 `_guard` 与防抖行为不变。

- [x] **Step 1: 运行重构安全网测试**

Run: `flutter test test/instruction_rules_test.dart test/round_engine_test.dart test/tap_select_tap_test.dart test/say_screen_test.dart test/instruction_screen_test.dart test/answer_guard_test.dart`
Expected: PASS（确认基线）。

- [x] **Step 2: 重命名 `anyF`**

在 `lib/core/plan/instruction_rules.dart` 中把局部变量 `anyF`（约第 38 行）及其返回使用（约第 41 行）重命名为 `allDaysHaveF`；判定逻辑不动。

- [x] **Step 3: 运行听指令规则测试**

Run: `flutter test test/instruction_rules_test.dart`
Expected: PASS。

- [x] **Step 4: 从 `RoundTemplateArgs` 删除 `guard`**

在 `lib/features/training/engine/round_callbacks.dart`：

- 删除 `import 'answer_guard.dart';`；
- 删除构造参数 `required this.guard,`；
- 删除字段 `final AnswerGuard guard;` 及其注释；
- 删除 `copyWith` 中的 `guard: guard,`。

- [x] **Step 5: 清理 `guard` 的所有调用方**

- `lib/features/training/engine/round_engine.dart`：删除 `AnswerGuard? get guardOrNull => _guard;` 及其注释；保留 `_guard` 字段与 `AnswerGuard()` 初始化。
- `lib/features/training/widgets/training_scaffold.dart`：删除 `RoundTemplateArgs` 的 `guard:` 实参、`static final AnswerGuard _fallbackGuard` 与 `answer_guard.dart` import。
- `lib/features/say/say_screen.dart`：删除 `guard:` 实参、`_fallbackGuard` 静态字段与 `answer_guard.dart` import。
- `lib/features/instruction/instruction_screen.dart`：同上。
- 三个模板测试中删除 `RoundTemplateArgs` 的 `guard:` 实参与不再使用的 `AnswerGuard` import。

- [x] **Step 6: 运行 analyze 与重构安全网测试**

Run: `flutter analyze`
Expected: No issues found!

Run: `flutter test test/round_engine_test.dart test/tap_select_tap_test.dart test/say_word_template_test.dart test/sequence_tap_template_test.dart test/say_screen_test.dart test/instruction_screen_test.dart test/answer_guard_test.dart`
Expected: PASS（快速连点仍只提交一次，自由练习 hintRound 行为不变）。

- [x] **Step 7: 删除 `AudioAssets.bgm` 死常量**

从 `lib/core/audio/audio_assets.dart` 删除 `static const bgm = 'assets/audio/bgm.mp3';`；不改 `AudioService` / `AudioplayersService` 的 BGM 方法。

- [x] **Step 8: 运行 analyze 与音频资产测试**

Run: `flutter analyze`
Expected: No issues found!

Run: `flutter test test/word_bank_assets_test.dart`
Expected: PASS。

- [x] **Step 9: 全量测试**

Run: `flutter test`
Expected: All tests passed（仍为 297 例）。

- [x] **Step 10: 提交**

```powershell
git add lib/core/plan/instruction_rules.dart lib/features/training/engine/round_callbacks.dart lib/features/training/engine/round_engine.dart lib/features/training/widgets/training_scaffold.dart lib/features/say/say_screen.dart lib/features/instruction/instruction_screen.dart lib/core/audio/audio_assets.dart test/say_word_template_test.dart test/sequence_tap_template_test.dart test/tap_select_tap_test.dart
git commit -m "refactor(cleanup): 修正命名并删除模板 guard 透传与 bgm 死常量" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 3: 进步页导出解耦与聚合去重

**Files:**
- Modify: `lib/features/progress/progress_screen.dart`
- Modify: `lib/core/progress/progress_aggregator.dart`
- Modify: `test/progress_screen_test.dart`

**Interfaces:**
- Consumes: `ExportService.exportAll()`、`ExportException.message`、`ProgressAggregator.snapshot(...)`。
- Produces:
  - `ProgressAggregator.weeklySummary({..., List<Word>? newlyMasteredOverride})`
  - `ProgressAggregator.stuckWords({..., List<WordProgress>? progressOverride})`
  - `ProgressScreen._export(BuildContext context, WidgetRef ref)`（无 `ProgressData` 参数）
  - `_pumpProgress(..., WordBankRepository bankRepository = const FakeWordBankRepository())`

- [x] **Step 1: 扩展测试辅助并加入失败词库假实现**

在 `test/progress_screen_test.dart`：

- 添加 import：`import 'package:ai4asd/content/models/word.dart';`
- 在文件内定义：

```dart
class _FailingWordBankRepository implements WordBankRepository {
  const _FailingWordBankRepository();

  @override
  Future<WordBank> load() async => throw StateError('bank load failed');
}
```

- 给 `_pumpProgress` 增加参数 `WordBankRepository bankRepository = const FakeWordBankRepository(),`，并把 override 改为：

```dart
wordBankRepositoryProvider.overrideWithValue(bankRepository),
```

- [x] **Step 2: 写入聚合失败仍可导出的失败测试**

在 `main()` 末尾追加：

```dart
testWidgets('聚合失败时导出仍可用', (tester) async {
  final sharer = _RecordingSharer();
  await _pumpProgress(
    tester,
    bankRepository: const _FailingWordBankRepository(),
    sharer: sharer,
  );
  expect(find.textContaining('进步数据加载失败'), findsOneWidget);

  await tester.tap(find.byIcon(Icons.ios_share));
  // 导出会写真实临时文件：用 runAsync 让 dart:io 的 Future 完成。
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 100)),
  );
  await tester.pumpAndSettle();

  expect(sharer.paths, hasLength(1));
});
```

- [x] **Step 3: 运行新用例确认失败**

Run: `flutter test test/progress_screen_test.dart --plain-name "聚合失败时导出仍可用"`
Expected: FAIL —— 当前 `data == null` 时导出按钮 `onPressed` 为 null，`sharer.paths` 为空。

- [x] **Step 4: 改造 `ProgressScreen` 导出入口**

在 `lib/features/progress/progress_screen.dart`：

- `build` 中删除 `final data = ref.watch(progressProvider).value;`；
- 导出按钮改为始终可用：

```dart
IconButton(
  icon: const Icon(Icons.ios_share),
  tooltip: '导出记录',
  onPressed: () => _export(context, ref),
),
```

- `_export` 改为：

```dart
Future<void> _export(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final service = ExportService(
    recordStore: ref.read(recordStoreProvider),
    evalStore: ref.read(evalStoreProvider),
    fileSharer: ref.read(fileSharerProvider),
    tempDir: ref.read(exportTempDirProvider),
    now: ref.read(nowProvider),
  );
  try {
    await service.exportAll();
  } on ExportException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('导出失败：$e')));
  }
}
```

- 删除不再使用的 `_export` 前置空内容判断与 `ProgressData` 参数。

- [x] **Step 5: 运行导出相关用例**

Run: `flutter test test/progress_screen_test.dart --plain-name "聚合失败时导出仍可用"`
Expected: PASS。

Run: `flutter test test/progress_screen_test.dart --plain-name "无内容时点击导出只提示不分享"`
Expected: PASS，提示文案仍为「还没有可导出的内容」，`sharer.paths` 为空。

- [x] **Step 6: 聚合去重**

在 `lib/core/progress/progress_aggregator.dart`：

- `snapshot` 开头计算一次：

```dart
final newlyMastered = newlyMasteredWords(
  today: today,
  bank: bank,
  events: events,
  seededWordIds: seededWordIds,
  disabledWordIds: disabledWordIds,
);
final words = wordProgress(
  today: today,
  bank: bank,
  events: events,
  seededWordIds: seededWordIds,
  disabledWordIds: disabledWordIds,
);
```

- `weeklySummary` 增加可选参数 `List<Word>? newlyMasteredOverride`，内部改为：

```dart
newlyMastered: (newlyMasteredOverride ??
        newlyMasteredWords(
          today: today,
          bank: bank,
          events: events,
          seededWordIds: seededWordIds,
          disabledWordIds: disabledWordIds,
        ))
    .length,
```

- `stuckWords` 增加可选参数 `List<WordProgress>? progressOverride`，内部改为：

```dart
final progress = progressOverride ??
    wordProgress(
      today: today,
      bank: bank,
      events: events,
      seededWordIds: seededWordIds,
      disabledWordIds: disabledWordIds,
    );
```

- `snapshot` 调用处改为 `weeklySummary(..., newlyMasteredOverride: newlyMastered)`、`words: words`、`newlyMasteredWords: newlyMastered`、`stuckWords(..., progressOverride: words)`。

- [x] **Step 7: 运行聚合与进步页测试**

Run: `flutter test test/progress_aggregator_test.dart test/progress_screen_test.dart test/weekly_report_test.dart`
Expected: PASS（聚合结果与现有断言完全一致）。

- [x] **Step 8: 运行 analyze 与全量测试**

Run: `flutter analyze`
Expected: No issues found!

Run: `flutter test`
Expected: All tests passed（298 例：基线 294 + 新增 4 例）。

- [x] **Step 9: 提交**

```powershell
git add lib/features/progress/progress_screen.dart lib/core/progress/progress_aggregator.dart test/progress_screen_test.dart
git commit -m "fix(progress): 导出与聚合解耦并去除重复计算" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 4: 终验与推送 `dev`

**Files:** 无（只运行命令）。

**Interfaces:**
- Consumes: Task 1–3 的三个提交。
- Produces: 推送后的 `origin/dev`；构建产物 `build\app\outputs\flutter-apk\app-debug.apk`。

- [x] **Step 1: 静态检查**

Run: `flutter analyze`
Expected: No issues found!

- [x] **Step 2: 全量测试**

Run: `flutter test`
Expected: All tests passed（298 例；若数量不同，记录实际值并确认无失败）。

- [x] **Step 3: 构建 debug APK**

Run: `flutter build apk --debug`
Expected: 构建成功，产物存在于 `build\app\outputs\flutter-apk\app-debug.apk`。

- [x] **Step 4: 确认工作区干净**

Run: `git status --short`
Expected: 无输出（`build/` 已被忽略）。

- [x] **Step 5: 推送 dev**

Run: `git push origin dev`
Expected: 推送成功。

- [x] **Step 6: 确认 dev 与远端同步**

Run: `git log --oneline origin/dev..dev`
Expected: 无输出（无未推送提交）。

---

### Task 5: PR 合并与真机验收交接

**Files:** 无（用户操作 + 验证命令）。

**Interfaces:**
- Consumes: 已推送的 `dev`。
- Produces: 合并后的 `origin/main`；真机验收结论。

- [x] **Step 1: 打开 PR 比较页**

Run:

```powershell
Start-Process "https://github.com/yangshare/ai4asd/compare/main...dev?expand=1"
```

请用户在该页面点击 Create PR，再点击 Merge（merge commit，沿用 PR #1 风格）。

- [x] **Step 2: 等待用户确认 PR 已合并**

等待用户回复「已合并」后继续；不要自行猜测合并结果。

- [x] **Step 3: 确认 main 已包含 dev**

Run:

```powershell
git fetch origin main
git merge-base --is-ancestor dev origin/main
```

Expected: 命令退出码 0（无报错输出）。

- [x] **Step 4: 切到 main 并重新构建**

Run:

```powershell
git checkout main
git pull origin main
flutter build apk --debug
```

Expected: 构建成功。

- [ ] **Step 5: 交付验收清单** <!-- 待真机验收 -->

把规格附录 A 的 10 项清单发给用户，请用户安装 `build\app\outputs\flutter-apk\app-debug.apk` 后逐项确认，并等待用户反馈。

- [ ] **Step 6: 处理验收结果** <!-- 待真机验收 -->

- 全部通过：报告收尾完成，记录验收日期与 APK 路径。
- 有失败项：记录复现步骤；在 `main` 上新建分支 `fix/post-merge-acceptance`，按 TDD 修复并用新的 PR 合并，然后重新执行附录 A 对应项。
