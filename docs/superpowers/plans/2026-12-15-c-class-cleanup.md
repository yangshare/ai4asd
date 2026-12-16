# ai4asd C 类小遗留清理 实现计划

> **面向 AI 代理的工作者：** 必需子技能：使用 superpowers:subagent-driven-development（推荐）或 superpowers:executing-plans 逐任务实现此计划。步骤使用复选框（`- [ ]`）语法来跟踪进度。

> **进度口径**：本文件的复选框于 2026-12-15 按 git log 与执行记录补勾（原执行时未回填）；
> 全部步骤均已完成。以 git log 与代码为准。

**目标：** 清掉 C1–C8 八项小遗留，使文档与代码一致、测试断言补齐、导出测试的并发偶发失败消除；零生产逻辑改动。

**架构：** 全部改动落在文档、注释与测试上，按设计 §7 分四组独立提交（每组可单独 `git revert`）。测试侧只加回归护栏，不改任何生产代码行为。C6 的 427 个复选框用一个「先全部校验、再统一落盘」的 PowerShell 脚本批量回填。

**技术栈：** Flutter 3.50.2 / Dart 3.14.2（`E:\flutter`；每个 PowerShell 会话先执行 `$env:Path = "E:\flutter\bin;$env:Path"`）、flutter_test、PowerShell 7。

**上游设计：** `docs/superpowers/specs/2026-12-15-c-class-cleanup-design.md`

**执行分支：** `dev`。不推送、不建 PR、不重建 APK（设计 §3 非目标）。

---

## 与设计的偏差（执行前必读）

**C7 的修法与设计 §5.2 不同。** 设计写的是：`_RecordingSharer` 加 `Completer<void>`，用例改为 `await tester.runAsync(() => sharer.shared)`。规划阶段实测这样写**必然死锁**（15 秒超时；`tap → runAsync(shared)` 与 `tap → pump → runAsync(shared)` 两种顺序都试过）。原因：导出链由 `onPressed` 在 flutter_test 的假异步区启动，真实磁盘 I/O 完成后的续体排进假微任务队列，只有 `tester.pump()` 能冲刷到 `shareFile`；在 `runAsync` 里直接 await 那个 future 永远等不到。

本计划保留设计意图（不设时间预算），改为「隔离临时目录 + 无预算轮询」，`_RecordingSharer` 不动。详见任务 4。

**没有「先写失败测试」的步骤。** 本计划零生产逻辑改动，C2/C3/C4 的新断言断言的是已有行为，写完即通过。

## 规划阶段已验证的事实（执行者不必重做）

- C2/C3/C4 的最终代码已在临时副本上跑通：`practice_feedback_test.dart` 25/25、`practice_rounds_test.dart` 10/10。
- 变异检查（临时改 `lib/`，同一命令内还原，`git diff -- lib` 为空）证明新断言有效：
  - 计时器实际时长改得比 `RoundEngine.feedbackWindow` / `wrongFeedbackWindow` 常量短 → 5 个边界断言用例失败；
  - `IgnorePointer.ignoring` 改成 `false` → 两个 `VerdictBadge` 用例失败；
  - 候选卡/目标卡 label 全部坍缩成同一个 → C4 用例失败（"listenTap 候选卡 label 重复"）。
- C7 的最终写法在副本上通过（8/8），专属临时目录由 `addTearDown` 自动清理。
- C6 回填脚本已在计划文件副本上跑通：441 勾 / 6 未勾 / 合计 447，逐文件与设计 §6.5 一致；LF 换行、无 BOM、结尾单 LF 保持不变。
- 仓库里的 Dart 文件是旧版 `dart format`（3.7 之前的 short style）排版，用当前 SDK 对整文件跑 `dart format` 会重排大量无关行。**不要对整文件跑 `dart format`。** 新增的代码块已用当前格式化器核对过。

## 推送前基线（设计 §9，2026-12-15 实测）

- `flutter analyze`：No issues found!
- `flutter test --concurrency=1`：354/354 全绿
- 已知：默认并发下 `progress_screen_test.dart` 的导出用例偶发失败（任务 4 修复）

---

## 文件结构

| 文件 | 动作 | 职责 |
|---|---|---|
| `docs/superpowers/plans/2026-12-15-c-class-cleanup.md` | 创建 | 本计划 |
| `lib/features/training/widgets/verdict_badge.dart` | 修改 | C1：类注释措辞 |
| `docs/superpowers/specs/2026-12-15-practice-verdict-anchor-design.md` | 修改 | C1：§3 同一句 |
| `test/practice_feedback_test.dart` | 修改 | C2：边界前可见性断言；C3：`ignoring` 断言 |
| `test/practice_rounds_test.dart` | 修改 | C4：label 唯一用例 |
| `docs/superpowers/specs/2026-12-14-practice-layout-optimization-design.md` | 修改 | C5：§6.2 补 3 条 |
| `README.md` | 修改 | C8：首段口径 |
| `docs/superpowers/plans/` 下 8 个文件（不含 `2026-12-12-today-plan-reset.md`） | 修改 | C6：复选框回填 + 文件头说明 |
| `test/progress_screen_test.dart` | 修改 | C7：隔离临时目录 + 无预算轮询 |

---

### Task 0：规格与计划入库

**文件：**
- 入库：`docs/superpowers/specs/2026-12-15-c-class-cleanup-design.md`（当前未跟踪）
- 入库：`docs/superpowers/plans/2026-12-15-c-class-cleanup.md`

设计 §7 的四组提交不含这两份文档，但成功标准要求工作区干净，故先单独入库。

- [x] **步骤 1：确认当前状态**

  运行：`git status --porcelain`
  预期：只列出 `?? docs/superpowers/plans/2026-12-15-c-class-cleanup.md` 与 `?? docs/superpowers/specs/2026-12-15-c-class-cleanup-design.md`。

- [x] **步骤 2：Commit**

  ```powershell
  git add docs/superpowers/specs/2026-12-15-c-class-cleanup-design.md docs/superpowers/plans/2026-12-15-c-class-cleanup.md
  git commit -m "docs(cleanup): C 类小遗留清理设计与实现计划" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
  ```

  预期：提交成功；`git status --porcelain` 无输出。

---

### Task 1：C1–C4 判定锚定断言与 VerdictBadge 文档（提交组 1）

**文件：**
- 修改：`lib/features/training/widgets/verdict_badge.dart:7-8`
- 修改：`docs/superpowers/specs/2026-12-15-practice-verdict-anchor-design.md:31`
- 修改：`test/practice_feedback_test.dart`（VerdictBadge group 2 处；点错用例 2 处；点对用例 3 处）
- 修改：`test/practice_rounds_test.dart`（末尾新增 1 个用例）

- [x] **步骤 1：C1 修正 `VerdictBadge` 类注释**

  `lib/features/training/widgets/verdict_badge.dart`，把

  ```dart
  /// 由模板叠加在目标卡片内（`Positioned.fill`）：不改变卡片布局、不拦截点击。
  /// 仅 correct / incorrect 渲染；skipped（以及未传入时的 null）不渲染。
  ```

  改为

  ```dart
  /// 由模板叠加在目标卡片内（`Positioned.fill`）：不改变卡片布局、不拦截点击。
  /// [kind] 非空必填；仅 correct / incorrect 渲染图标，skipped 渲染空占位
  /// （引擎对 skipped 本就立即切题，不会出现该值）。
  ```

  只改注释，不动 `build`。

- [x] **步骤 2：C1 同步规格 §3 同一句**

  `docs/superpowers/specs/2026-12-15-practice-verdict-anchor-design.md` 第 31 行，把

  ```
  - 入参 `VerdictKind kind`；仅 `correct` / `incorrect` 渲染，`skipped` 或 `null` 不渲染（引擎对 skipped 本就立即切题，不会出现该值）；
  ```

  改为

  ```
  - 入参 `VerdictKind kind`（非空必填）；仅 `correct` / `incorrect` 渲染图标，`skipped` 渲染空占位（引擎对 skipped 本就立即切题，不会出现该值）；
  ```

- [x] **步骤 3：C3 断言 `IgnorePointer.ignoring`**

  `test/practice_feedback_test.dart` 的 `VerdictBadge` group 里，下面这段出现 2 次（correct / incorrect 用例各一处），两处都替换：

  ```dart
        expect(
          find.descendant(
            of: find.byType(VerdictBadge),
            matching: find.byType(IgnorePointer),
          ),
          findsOneWidget,
        );
  ```

  改为

  ```dart
        final ignorePointer = tester.widget<IgnorePointer>(
          find.descendant(
            of: find.byType(VerdictBadge),
            matching: find.byType(IgnorePointer),
          ),
        );
        expect(ignorePointer.ignoring, isTrue);
  ```

- [x] **步骤 4：C2 点错用例加边界前断言（2 处）**

  下面这段出现 2 次且文本完全相同（找一找、听一听的「点错：✗ 锚定在被点卡上，700ms 后消失」各一处），两处都替换：

  ```dart
        await tester.pump(const Duration(milliseconds: 700));
        expect(find.byIcon(Icons.cancel), findsNothing);
  ```

  改为

  ```dart
        // 窗口结束前 1ms 仍可见（防"一出现就消失"的回归）。
        await tester.pump(
          RoundEngine.wrongFeedbackWindow - const Duration(milliseconds: 1),
        );
        expect(find.byIcon(Icons.cancel), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 1));
        expect(find.byIcon(Icons.cancel), findsNothing);
  ```

- [x] **步骤 5：C2 点对用例加边界前断言（3 处）**

  下面这段出现 3 次且文本完全相同（找一找、听一听、认一认的「点对 / 说对了」用例各一处），三处都替换：

  ```dart
        await tester.pump(const Duration(milliseconds: 900));
        expect(find.text('第 2/4 题'), findsOneWidget);
        expect(find.byIcon(Icons.check_circle), findsNothing);
  ```

  改为

  ```dart
        // 窗口结束前 1ms 仍可见（防"一出现就消失"的回归）。
        await tester.pump(
          RoundEngine.feedbackWindow - const Duration(milliseconds: 1),
        );
        expect(find.byIcon(Icons.check_circle), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 1));
        expect(find.text('第 2/4 题'), findsOneWidget);
        expect(find.byIcon(Icons.check_circle), findsNothing);
  ```

  不要动另外 3 处 `milliseconds: 900`（「回合切换后新回合无残留图标」、认一认第二次判定、拖一拖结算）——设计 §4.2 只要求 3 处。

- [x] **步骤 6：确认替换范围**

  运行：

  ```powershell
  Select-String -Path test\practice_feedback_test.dart -Pattern "milliseconds: 700"
  Select-String -Path test\practice_feedback_test.dart -Pattern "milliseconds: 900"
  ```

  预期：第一条无输出；第二条恰好 3 处。

- [x] **步骤 7：静态分析 + 反馈测试**

  运行：`flutter analyze`
  预期：`No issues found!`

  运行：`flutter test test/practice_feedback_test.dart`
  预期：`All tests passed!`，25 例。

- [x] **步骤 8：C4 新增 label 唯一用例**

  `test/practice_rounds_test.dart`，在 `practiceCardCount = min(3, N)` 用例之后、`main` 的收尾 `}` 之前插入：

  ```dart
    test('4 种题型：每回合候选卡与目标卡 label 唯一', () {
      final category = categoryOf(10);
      for (final template in [
        PracticeTemplate.sayWord,
        PracticeTemplate.listenTap,
        PracticeTemplate.tapSelect,
        PracticeTemplate.dragDrop,
      ]) {
        final pool = buildPracticeRounds(
          category: category,
          template: template,
          cardCount: practiceCardCount(category),
          rng: Random(7),
        );

        expect(pool.roundPool, isNotEmpty, reason: template.id);
        for (final round in pool.roundPool) {
          final questionLabels = round.questionCards.map((c) => c.label).toList();
          expect(
            questionLabels.toSet().length,
            questionLabels.length,
            reason: '${template.id} 候选卡 label 重复',
          );
          if (template == PracticeTemplate.dragDrop) {
            final destLabels = round.destCards.map((c) => c.label).toList();
            expect(
              destLabels.toSet().length,
              destLabels.length,
              reason: 'dragDrop 目标卡 label 重复',
            );
            expect(questionLabels.toSet(), destLabels.toSet());
          }
        }
      }
    });
  ```

  `categoryOf`、`Random`、`PracticeTemplate`、`practiceCardCount` 该文件已引入，无需加 import。

- [x] **步骤 9：运行回合生成测试**

  运行：`flutter test test/practice_rounds_test.dart`
  预期：`All tests passed!`，10 例（原 9 例 + 新增 1 例）。

- [x] **步骤 10：Commit（提交组 1）**

  ```powershell
  git add lib/features/training/widgets/verdict_badge.dart docs/superpowers/specs/2026-12-15-practice-verdict-anchor-design.md test/practice_feedback_test.dart test/practice_rounds_test.dart
  git commit -m "test(cleanup): 补齐判定锚定断言并修正 VerdictBadge 文档" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
  ```

---

### Task 2：C5、C8 文档同步（提交组 2）

**文件：**
- 修改：`docs/superpowers/specs/2026-12-14-practice-layout-optimization-design.md`（§6.2）
- 修改：`README.md:5`

- [x] **步骤 1：C5 补齐布局规格 §6.2**

  `docs/superpowers/specs/2026-12-14-practice-layout-optimization-design.md` 的 `### 6.2 新增测试断言（845×480）` 下，在现有 3 条之后追加 3 条：

  ```
  - `845×480 且类别数 > 8`：退回可滚动 1:1 网格（`physics` 不是 `NeverScrollableScrollPhysics`，首卡宽高相等）；
  - `320×640 + 字体放大 1.5`：卡片内容等比缩小不溢出（`tester.takeException()` 为 null）；
  - `700×420 + 字体放大 1.5`：铺满模式下卡片内容不溢出。
  ```

  标题保持不动。对应的三个用例在 `test/practice_screen_test.dart`，本次不改测试。

- [x] **步骤 2：C8 README 首段**

  `README.md` 第 5 行，把

  ```
  自闭症儿童训练 App（Flutter 脚手架）——基于对原版 AideKids APK 的逆向情报（`docs/竞品分析/设计文档`）重建技术框架，业务内容（题库/音频/图片）按内容包架构随时可插。
  ```

  改为

  ```
  自闭症儿童训练 App（Flutter）——定位为「每日训练助手」：每天告诉家长练什么、让孩子在真实生活里开口、自动记录并展示进步。内容以本地词库（8 类 67 词）为唯一入口，全功能离线可用。
  ```

- [x] **步骤 3：核对改动**

  运行：`git diff -- README.md docs/superpowers/specs/2026-12-14-practice-layout-optimization-design.md`
  预期：README 恰好 1 行替换（1 增 1 删）；布局规格恰好新增 3 行。

- [x] **步骤 4：静态分析**

  运行：`flutter analyze`
  预期：`No issues found!`

- [x] **步骤 5：Commit（提交组 2）**

  ```powershell
  git add README.md docs/superpowers/specs/2026-12-14-practice-layout-optimization-design.md
  git commit -m "docs(cleanup): 同步布局规格 §6.2 与 README 首段口径" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
  ```

---

### Task 3：C6 计划复选框回填（提交组 3）

**文件：**
- 修改：`docs/superpowers/plans/` 下 8 个文件（见脚本 `$files`；`2026-12-12-today-plan-reset.md` 已 20/20 全勾，不动）
- 临时脚本（不入库）：`C:\Users\Administrator\AppData\Local\Temp\c6_backfill.ps1`

**口径**（设计 §6）：已完成的勾 `[x]`；未执行的保持 `[ ]` 并加行尾注释 `<!-- 待真机验收 -->`；条件步骤勾选并注明 `<!-- 条件不成立：… -->`。

**有据可查、应当勾的人工项**（设计 §6.3）：

| 文件:行 | 步骤 | 证据 |
|---|---|---|
| `step1.md:1788` | 步骤 3：人工抽查 8 张图 | 8 张是 68 张的子集，已被 `3070c45` 的逐张核对覆盖 |
| `step2.md:791` | 步骤 5：人工逐张核对 | 提交 `3070c45` 正文：「68 张图已逐张人工核对，图文一致」 |
| `step2.md:1606` | 步骤 11：人工试听抽查 | 2026-12-13 用户确认试听完成 |
| `step2.md:4868` | 步骤 3：真机手测清单 | 2026-12-13 用户确认 8 条手测完成 |
| `practice.md:2801-2804` | 完成定义 4 项 | analyze / test / build apk / grep 均有实测记录 |

- [x] **步骤 1：写入回填脚本**

  用 Write 工具把下面内容保存为 `C:\Users\Administrator\AppData\Local\Temp\c6_backfill.ps1`（UTF-8，需在 PowerShell 7 下运行）。脚本是「两段式」：先对 8 个文件全部校验并生成新内容，全部通过后才统一落盘；任何一处锚点不符即抛错，不写任何文件。

  ```powershell
  param(
    [string]$PlansDir = 'docs/superpowers/plans'
  )

  # C6：按 git log 与代码实际状态回填 8 个计划文件的复选框。
  # 两遍执行：先全部校验并生成新内容，全部通过后才落盘（任何一处不符即整体中止，不写半成品）。
  $ErrorActionPreference = 'Stop'
  $utf8NoBom = New-Object System.Text.UTF8Encoding($false)

  $files = @(
    '2026-12-12-ai4asd-daily-coach-step1.md'
    '2026-12-13-ai4asd-daily-coach-step2.md'
    '2026-12-13-ai4asd-daily-coach-step3.md'
    '2026-12-13-remove-star-reward.md'
    '2026-12-14-ai4asd-practice.md'
    '2026-12-14-practice-layout-optimization.md'
    '2026-12-14-step3-closeout.md'
    '2026-12-15-practice-verdict-anchor.md'
  )

  # 保持 [ ] 并加行尾注释：尚未执行的人工验收。键 = "文件名:行号"（回填前的行号）。
  $keep = @{
    '2026-12-12-ai4asd-daily-coach-step1.md:5423' = '- [ ] **步骤 4：真机手测清单（家长本人执行）** <!-- 待真机验收 -->'
    '2026-12-13-ai4asd-daily-coach-step3.md:1543' = '- [ ] **Step 3: 人工验收（家长视角）** <!-- 待真机验收 -->'
    '2026-12-14-ai4asd-practice.md:2785' = '- [ ] **步骤 6：人工验收（真机/模拟器，对照规格 §9）** <!-- 待真机验收 -->'
    '2026-12-14-ai4asd-practice.md:2805' = '- [ ] 规格 §9 人工验收全部通过。 <!-- 待真机验收 -->'
    '2026-12-14-step3-closeout.md:523' = '- [ ] **Step 5: 交付验收清单** <!-- 待真机验收 -->'
    '2026-12-14-step3-closeout.md:527' = '- [ ] **Step 6: 处理验收结果** <!-- 待真机验收 -->'
  }

  # 勾选并加行尾注释：条件步骤，条件不成立。
  $noted = @{
    '2026-12-12-ai4asd-daily-coach-step1.md:5385' = '- [x] **步骤 2：运行测试验证失败（如果路由/装配有缺口）** <!-- 条件不成立：无缺口 -->'
    '2026-12-12-ai4asd-daily-coach-step1.md:5433' = '- [x] **步骤 5：Commit（如有修复）** <!-- 条件不成立：无修复 -->'
    '2026-12-13-ai4asd-daily-coach-step2.md:4881' = '- [x] **步骤 4：验收未过时的处理** <!-- 条件不成立：验收通过 -->'
    '2026-12-13-ai4asd-daily-coach-step2.md:4885' = '- [x] **步骤 5：收尾提交（如有修复）** <!-- 条件不成立：无修复 -->'
    '2026-12-13-ai4asd-daily-coach-step3.md:1552' = '- [x] **Step 4: 如有修复则提交** <!-- 条件不成立：无修复 -->'
  }

  # 整行改写（非复选框行）：第 7 条手测项里的 /library 已随旧课程墙删除。
  $rewrite = @{
    '2026-12-12-ai4asd-daily-coach-step1.md:5431' = @{
      old = '7. 设置页能看到 ARASAAC 署名；`/library` 能看到原课程墙并返回。'
      new = '7. 设置页能看到 ARASAAC 署名。（已作废：`/library` 随旧课程墙删除）'
    }
  }

  # 文件头说明：插到第 3 行（"面向 AI 代理的工作者" / "For agentic workers"）之后。
  $header = @(
    '> **进度口径**：本文件的复选框于 2026-12-15 按 git log 与代码实际状态回填；'
    '> 未勾项为尚未执行的人工验收。以 git log 与代码为准。'
  )

  $pending = @()
  foreach ($name in $files) {
    $path = (Resolve-Path -LiteralPath (Join-Path $PlansDir $name)).Path
    $lines = [System.IO.File]::ReadAllLines($path)
    if ($lines.Count -lt 4 -or $lines[0] -notmatch '^# ' -or $lines[2] -notmatch '工作者|agentic workers') {
      throw "$name：文件头结构与预期不符（行 1 应为标题、行 3 应为工作者说明）"
    }

    $seen = @{}
    for ($i = 0; $i -lt $lines.Count; $i++) {
      $key = "${name}:$($i + 1)"
      if ($keep.ContainsKey($key)) {
        if ($lines[$i] -notmatch '^- \[ \] ') { throw "$key 不是未勾复选框行：$($lines[$i])" }
        $lines[$i] = $keep[$key]
        $seen[$key] = $true
      } elseif ($noted.ContainsKey($key)) {
        if ($lines[$i] -notmatch '^- \[ \] ') { throw "$key 不是未勾复选框行：$($lines[$i])" }
        $lines[$i] = $noted[$key]
        $seen[$key] = $true
      } elseif ($rewrite.ContainsKey($key)) {
        if ($lines[$i] -ne $rewrite[$key].old) { throw "$key 原文不符：$($lines[$i])" }
        $lines[$i] = $rewrite[$key].new
        $seen[$key] = $true
      } elseif ($lines[$i] -match '^- \[ \] ') {
        $lines[$i] = $lines[$i] -replace '^- \[ \] ', '- [x] '
      }
    }

    foreach ($k in ($keep.Keys + $noted.Keys + $rewrite.Keys)) {
      if ($k.StartsWith("${name}:") -and -not $seen.ContainsKey($k)) {
        throw "$k 未命中（行号或文件名写错）"
      }
    }

    $out = @($lines[0..2]) + @('') + $header + @($lines[3..($lines.Count - 1)])
    # 原文件为 LF 换行、结尾单个 LF、无 BOM：逐行用 "`n" 连接以保持字节级一致。
    $pending += [pscustomobject]@{ Path = $path; Text = (($out -join "`n") + "`n") }
  }

  foreach ($item in $pending) {
    [System.IO.File]::WriteAllText($item.Path, $item.Text, $utf8NoBom)
    "updated: $($item.Path)"
  }
  ```

- [x] **步骤 2：运行脚本**

  在仓库根目录运行：`& "C:\Users\Administrator\AppData\Local\Temp\c6_backfill.ps1"`
  预期：输出 8 行 `updated: …\docs\superpowers\plans\<文件名>`。
  若抛错：不要改脚本去迁就，先按报错键核对行号与原文。

- [x] **步骤 3：核对逐文件计数**

  运行：

  ```powershell
  Get-ChildItem docs\superpowers\plans -File |
    Where-Object Name -ne '2026-12-15-c-class-cleanup.md' |
    ForEach-Object {
      $x = (Select-String -Path $_.FullName -Pattern '^- \[x\]' -AllMatches).Count
      $o = (Select-String -Path $_.FullName -Pattern '^- \[ \]' -AllMatches).Count
      "{0,-52} [x]={1,3} [ ]={2}" -f $_.Name, $x, $o
    }
  ```

  （排除本计划自身：它也在 `plans/` 目录里，且自己的步骤尚未勾完。）

  预期：

  ```
  2026-12-12-ai4asd-daily-coach-step1.md              [x]=102 [ ]=1
  2026-12-12-today-plan-reset.md                      [x]= 20 [ ]=0
  2026-12-13-ai4asd-daily-coach-step2.md              [x]=121 [ ]=0
  2026-12-13-ai4asd-daily-coach-step3.md              [x]= 63 [ ]=1
  2026-12-13-remove-star-reward.md                    [x]=  8 [ ]=0
  2026-12-14-ai4asd-practice.md                       [x]= 58 [ ]=2
  2026-12-14-practice-layout-optimization.md           [x]=  6 [ ]=0
  2026-12-14-step3-closeout.md                        [x]= 37 [ ]=2
  2026-12-15-practice-verdict-anchor.md               [x]= 26 [ ]=0
  ```

  合计 441 勾 / 6 未勾 / 447。

- [x] **步骤 4：核对未勾项与条件注释**

  运行：

  ```powershell
  Select-String -Path docs\superpowers\plans\*.md -Pattern '^- \[ \]' |
    Where-Object Filename -ne '2026-12-15-c-class-cleanup.md'
  Select-String -Path docs\superpowers\plans\*.md -Pattern '<!-- 条件不成立' |
    Where-Object Filename -ne '2026-12-15-c-class-cleanup.md'
  git diff --stat -- docs/superpowers/plans
  ```

  预期：第一条恰好 6 行，每行以 `<!-- 待真机验收 -->` 结尾；第二条恰好 5 行；第三条列出 8 个文件，`2026-12-12-today-plan-reset.md` 与本计划自身都不在其中（本计划已在任务 0 入库，不在 diff 里）。

- [x] **步骤 5：静态分析**

  运行：`flutter analyze`
  预期：`No issues found!`

- [x] **步骤 6：Commit（提交组 3）**

  ```powershell
  git add docs/superpowers/plans
  git commit -m "docs(plan): 按 git log 回填计划复选框" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
  ```

---

### Task 4：C7 导出测试并发偶发失败（提交组 4）

**文件：**
- 修改：`test/progress_screen_test.dart`（「聚合失败时导出仍可用」用例）

**为什么不用 `Completer`**：见开头「与设计的偏差」。导出链在假异步区启动，真实 I/O 的续体只有 `tester.pump()` 能冲刷，所以必须「让出真实事件循环」与 `pump` 交替进行；`Completer` 在这条链上没有任何优势，反而引入死锁风险。

- [x] **步骤 1：隔离临时目录并去掉时间预算**

  `test/progress_screen_test.dart`，把

  ```dart
      final sharer = _RecordingSharer();
      await _pumpProgress(
        tester,
        bankRepository: const _FailingWordBankRepository(),
        sharer: sharer,
      );
      expect(find.textContaining('进步数据加载失败'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.ios_share));
      // 导出会写真实临时文件：runAsync 让当前 dart:io 的 Future 在真实时间
      // 里完成，pump 再推进依赖它的后续步骤；交替进行直到分享被调用。
      for (var i = 0; i < 50 && sharer.paths.isEmpty; i++) {
  ```

  改为

  ```dart
      final sharer = _RecordingSharer();
      // 专属临时目录：不再和其它并发运行的测试文件争 systemTemp 里的同名文件。
      final tempDir = Directory.systemTemp.createTempSync('progress_export');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      await _pumpProgress(
        tester,
        bankRepository: const _FailingWordBankRepository(),
        sharer: sharer,
        tempDir: () async => tempDir,
      );
      expect(find.textContaining('进步数据加载失败'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.ios_share));
      // 导出会写真实临时文件：runAsync 让当前 dart:io 的 Future 在真实时间
      // 里完成，pump 再推进依赖它的后续步骤；交替进行直到分享被调用。
      // 不设时间预算：旧版 50 轮 × 20ms = 1 秒，并发负载下不够，正是偶发失败
      // 的根因。2000 轮只是防死循环的护栏（实测约 6 轮完成）。
      for (var i = 0; i < 2000 && sharer.paths.isEmpty; i++) {
  ```

  `_RecordingSharer`、`_pumpProgress`、清理导出文件的 `addTearDown` 均不改。`dart:io` 该文件已引入。

- [x] **步骤 2：静态分析 + 单文件测试**

  运行：`flutter analyze`
  预期：`No issues found!`

  运行：`flutter test test/progress_screen_test.dart`
  预期：`All tests passed!`，8 例。

  运行：`Get-ChildItem $env:TEMP -Directory -Filter "progress_export*"`
  预期：无输出（专属目录已由 `addTearDown` 清理）。

- [x] **步骤 3：默认并发全量，连续 3 次**

  运行：

  ```powershell
  1..3 | ForEach-Object { flutter test 2>&1 | Select-Object -Last 1 }
  ```

  预期：三次都是 `All tests passed!`，测试数 355（基线 354 + 任务 1 新增 1 例）。

- [x] **步骤 4：串行全量**

  运行：`flutter test --concurrency=1`
  预期：`All tests passed!`，355 例。

- [x] **步骤 5：Commit（提交组 4）**

  ```powershell
  git add test/progress_screen_test.dart
  git commit -m "test(cleanup): 消除导出测试的并发偶发失败" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
  ```

- [x] **步骤 6：最终核对**

  运行：`git status --porcelain`
  预期：无输出。

  运行：`git log --oneline -6`
  预期：最上面 5 个提交依次是任务 0、1、2、3、4 的提交信息。

---

## 完成定义

- C1–C8 全部处理；
- `flutter analyze` 无问题；
- `flutter test` 默认并发全绿（355 例）；
- `flutter test --concurrency=1` 全绿（355 例）；
- 工作区干净，共 5 个提交（任务 0 的文档入库 + 设计 §7 的四组）。

## 回滚

五个提交互相独立，任何一个可单独 `git revert`。C6 回填若需整体重来：`git checkout -- docs/superpowers/plans` 即可还原到上一提交。
