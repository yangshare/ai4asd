# ai4asd C 类小遗留清理设计

- 日期：2026-12-15
- 状态：设计已确认（对话确认：C6 口径 = 只勾真做完的）
- 上游：`2026-12-15-dev-to-main-integration-design.md`（PR #4 已合入 main）
- 范围：仅文档、注释与测试断言；**零生产逻辑改动**

---

## 1. 背景

`main` 已集成（PR #4），但第 3 步收尾与判定锚定终审各留下一批 deferred 小项。逐条核实代码后，8 项遗留的真实状态如下（与既有记忆有出入，以本表为准）：

| # | 项 | 核实结果 |
|---|---|---|
| C1 | `VerdictBadge` 文档措辞 | 文档写"（以及未传入时的 null）不渲染"，但 `final VerdictKind kind` 非空必填，null 传不进来——措辞误导 |
| C2 | 反馈窗口边界前可见性断言 | 缺。现有用例只断言"tap 后可见 → pump(700/900ms) 后消失"，未断言 699/899ms 时仍在 |
| C3 | `IgnorePointer.ignoring` | 缺。`test/practice_feedback_test.dart:174,196` 只 `find.byType(IgnorePointer)` 存在 |
| C4 | 补练候选卡 label 唯一 | 缺。`practice_rounds_test.dart` 8 个用例均未断言回合内 `questionCards` / `destCards` label 唯一 |
| C5 | 布局规格 §6.2 | 滞后。规格只列 3 条断言，实际新增 3 个用例未写入 |
| C6 | 计划复选框 | 8 个文件共 447 个框，仅 `today-plan-reset` 的 20 个已勾（427 未勾） |
| C7 | 导出测试并发偶发失败 | 根因已定位（§5），单跑 5 次全过、`--concurrency=1` 全量 354 全绿，仅默认并发偶发 |
| C8 | README 首段 | 矛盾。"Flutter 脚手架……按内容包架构随时可插" vs 文末"词库为唯一入口" |

## 2. 目标与成功标准

**目标**：清掉 C1–C8，使文档与代码一致、测试断言补齐、并发偶发失败消除。

**成功标准**

1. C1–C8 全部处理；
2. `flutter analyze` 无问题；
3. `flutter test` **默认并发**全绿（验证 C7 真的修好）；
4. `flutter test --concurrency=1` 全绿（回归基线）；
5. 工作区干净，改动按 §6 分 4 组提交。

## 3. 非目标

- 真机验收（B 类）：第 3 步附录 A 10 项 + 补练 4 题型 + 判定锚定位置 + 听指令跨回合给提示；
- D 类二期：档位 1/3、家长录音、ASR、`ReportWriter` 接大模型、拍照生成词卡、听指令线下模式、release 签名；
- 任何生产代码行为变更——本次只动文档、注释、测试；
- 重新构建 debug APK。

## 4. C1–C5、C8 逐项改动

### 4.1 C1：`VerdictBadge` 文档

`lib/features/training/widgets/verdict_badge.dart` 类注释：

```
/// 由模板叠加在目标卡片内（`Positioned.fill`）：不改变卡片布局、不拦截点击。
/// 仅 correct / incorrect 渲染；skipped（以及未传入时的 null）不渲染。
```

改为：

```
/// 由模板叠加在目标卡片内（`Positioned.fill`）：不改变卡片布局、不拦截点击。
/// [kind] 非空必填；仅 correct / incorrect 渲染图标，skipped 渲染空占位
/// （引擎对 skipped 本就立即切题，不会出现该值）。
```

同步修正 `docs/superpowers/specs/2026-12-15-practice-verdict-anchor-design.md` §3 同一句。

### 4.2 C2：反馈窗口边界前可见性断言

`test/practice_feedback_test.dart` 两处现有用例各加边界前断言，**时长取引擎常量**而非硬编码：

- 「点错：✗ 锚定在被点卡上，700ms 后消失」（找一找 / 听一听共 2 处）：
  ```dart
  // 窗口结束前 1ms 仍可见（防"一出现就消失"的回归）。
  await tester.pump(RoundEngine.wrongFeedbackWindow - const Duration(milliseconds: 1));
  expect(find.byIcon(Icons.cancel), findsOneWidget);
  await tester.pump(const Duration(milliseconds: 1));
  expect(find.byIcon(Icons.cancel), findsNothing);
  ```
- 「点对：✓ 锚定在点对的卡上，900ms 后进入下一题」（找一找 / 听一听 / 认一认共 3 处）：
  ```dart
  await tester.pump(RoundEngine.feedbackWindow - const Duration(milliseconds: 1));
  expect(find.byIcon(Icons.check_circle), findsOneWidget);
  await tester.pump(const Duration(milliseconds: 1));
  ```

现有用例已 `import round_engine.dart`，常量可直接引用。

### 4.3 C3：`IgnorePointer.ignoring` 断言

`test/practice_feedback_test.dart` 的 `VerdictBadge` group 两个用例，把

```dart
expect(
  find.descendant(of: find.byType(VerdictBadge), matching: find.byType(IgnorePointer)),
  findsOneWidget,
);
```

改为同时断言 `ignoring == true`：

```dart
final ignorePointer = tester.widget<IgnorePointer>(
  find.descendant(of: find.byType(VerdictBadge), matching: find.byType(IgnorePointer)),
);
expect(ignorePointer.ignoring, isTrue);
```

### 4.4 C4：补练候选卡 label 唯一断言

`test/practice_rounds_test.dart` 新增用例「4 种题型：每回合候选卡与目标卡 label 唯一」：

- 对 `sayWord` / `listenTap` / `tapSelect` / `dragDrop` 各生成 `categoryOf(10)` 的回合池；
- 断言每个回合 `questionCards.map((c) => c.label).toSet().length == questionCards.length`；
- `dragDrop` 额外断言 `destCards` label 唯一，且 `questionCards` 与 `destCards` 的 label 集合相等。

理由：四模板的卡片 `Key` 都用 `label`（`answer-card-<label>` / `listen-card-<label>` / `drop-zone-<label>`），label 重复会让 `find.byKey` 命中多元素、图标锚定到错误的卡。词库全局唯一已有 `word_bank_assets_test.dart` 断言，但补练生成侧没有。

### 4.5 C5：布局规格 §6.2 同步

`docs/superpowers/specs/2026-12-14-practice-layout-optimization-design.md` §6.2 补齐实际新增的 3 个用例：

- `845×480 且类别数 > 8`：退回可滚动 1:1 网格（`physics` 不是 `NeverScrollableScrollPhysics`，首卡宽高相等）；
- `320×640 + 字体放大 1.5`：卡片内容等比缩小不溢出（`tester.takeException()` 为 null）；
- `700×420 + 字体放大 1.5`：铺满模式下卡片内容不溢出。

### 4.6 C8：README 首段

`README.md` 第 5 行：

```
自闭症儿童训练 App（Flutter 脚手架）——基于对原版 AideKids APK 的逆向情报（`docs/竞品分析/设计文档`）重建技术框架，业务内容（题库/音频/图片）按内容包架构随时可插。
```

改为与文末一致的词库口径：

```
自闭症儿童训练 App（Flutter）——定位为「每日训练助手」：每天告诉家长练什么、让孩子在真实生活里开口、自动记录并展示进步。内容以本地词库（8 类 67 词）为唯一入口，全功能离线可用。
```

## 5. C7：导出测试并发偶发失败

### 5.1 根因

`test/progress_screen_test.dart:243`「聚合失败时导出仍可用」：

1. **`tempDir` 默认 `Directory.systemTemp`**——所有测试共用系统临时目录，导出文件名 `ai4asd-export-2026-12-12.json` 落在公共目录，与并发运行的其它测试文件争 I/O；
2. **轮询是真实时间预算**：`for (var i = 0; i < 50 && sharer.paths.isEmpty; i++)` 每次 `runAsync(20ms)`，总预算 1 秒。而 `ExportService.exportAll()` 里的 `file.writeAsString(json, flush: true)` 是真实磁盘同步写——机器负载下 1 秒不够，`sharer.paths` 仍为空，断言失败。

单跑 5 次全过、`--concurrency=1` 全量 354 全绿，与"仅并发负载下才超预算"一致。

### 5.2 修法

> **实施偏差（2026-12-15）**：本节第 2 点的 `Completer` 写法实测会死锁（导出链在假异步区启动，真实 I/O 的续体只有 `tester.pump()` 能冲刷，`runAsync(() => sharer.shared)` 等不到）。实现按计划「与设计的偏差」改为「隔离临时目录 + 无预算轮询」（2000 轮只是防死循环护栏），见 `docs/superpowers/plans/2026-12-15-c-class-cleanup.md`「与设计的偏差」。

1. **隔离临时目录**：用例改用 `Directory.systemTemp.createTempSync('progress_export')` 并 `addTearDown(() => dir.deleteSync(recursive: true))`，经 `_pumpProgress` 的 `tempDir` 参数注入（该参数已存在，`:73`）；
2. **去掉时间预算**：`_RecordingSharer` 增加 `Completer<void>`，在 `shareFile` 内 `complete()`；用例改为

   ```dart
   await tester.tap(find.byIcon(Icons.ios_share));
   await tester.runAsync(() => sharer.shared);  // 确定性等待，无时间上限
   await tester.pump();
   expect(sharer.paths, hasLength(1));
   ```

   `runAsync` 会一直等到 future 完成，不受负载影响。

保留原有 `addTearDown` 清理 `sharer.paths` 指向的真实临时文件（改用专属目录后，清理范围更明确）。

## 6. C6：计划复选框回填

### 6.1 口径

447 个框按真实状态回填：已完成的勾 `[x]`，**未执行的保持 `[ ]` 并加行尾注释说明原因**。

### 6.2 不勾清单（6 项）

| 文件:行 | 步骤 | 不勾原因 |
|---|---|---|
| `2026-12-12-ai4asd-daily-coach-step1.md:5423` | 步骤 4：真机手测清单（家长本人执行） | 记忆未确认执行；且清单第 7 条「`/library` 能看到原课程墙并返回」**已作废**（课程墙已随补练改造删除），该子项改写为「（已作废：`/library` 随旧课程墙删除）」 |
| `2026-12-13-ai4asd-daily-coach-step3.md:1543` | Step 3: 人工验收（家长视角）6 项 | 未执行，待真机验收 |
| `2026-12-14-ai4asd-practice.md:2785` | 步骤 6：人工验收（真机/模拟器）7 项 | 未执行，待真机验收 |
| `2026-12-14-ai4asd-practice.md:2805` | 完成定义：规格 §9 人工验收全部通过 | 未执行，待真机验收 |
| `2026-12-14-step3-closeout.md:523` | Step 5: 交付验收清单 | 未执行，待真机验收 |
| `2026-12-14-step3-closeout.md:527` | Step 6: 处理验收结果 | 未执行，待真机验收 |

行尾注释统一格式：`<!-- 待真机验收 -->`。

### 6.3 有据可查、应当勾的人工项

| 文件:行 | 步骤 | 证据 |
|---|---|---|
| `step2.md:791` | 步骤 5：人工逐张核对（按类别分批） | 提交 `3070c45` 正文：「68 张图已逐张人工核对，图文一致」 |
| `step2.md:1606` | 步骤 11：人工试听抽查（5 分钟） | 2026-12-13 用户确认试听完成（多音字/首尾音自然度） |
| `step2.md:4868` | 步骤 3：真机手测清单（家长视角逐条过） | 2026-12-13 用户确认 8 条手测完成 |
| `step1.md:1788` | 步骤 3：人工抽查 8 张图 | 8 张是 68 张的子集，已被 `3070c45` 的逐张核对覆盖 |
| `practice.md:2801` | 完成定义：`flutter analyze` 0 issue | 2026-12-15 实测 No issues found |
| `practice.md:2802` | 完成定义：`flutter test` 全绿 | 2026-12-15 实测 354/354 |
| `practice.md:2803` | 完成定义：`flutter build apk --debug` 成功 | 2026-12-14 23:55 构建成功，覆盖该计划范围 |
| `practice.md:2804` | 完成定义：补练链路 grep 不到记录依赖 | 2026-12-15 实测 `lib/features/practice/` 无 `core/record` / `recordStore` / `todayProvider` |

### 6.4 条件步骤（勾选并注明条件不成立）

| 文件:行 | 步骤 | 处理 |
|---|---|---|
| `step1.md:5385` | 步骤 2：运行测试验证失败（如果路由/装配有缺口） | 勾选，行尾注 `<!-- 条件不成立：无缺口 -->` |
| `step1.md:5433` | 步骤 5：Commit（如有修复） | 勾选，行尾注 `<!-- 条件不成立：无修复 -->` |
| `step2.md:4881` | 步骤 4：验收未过时的处理 | 勾选，行尾注 `<!-- 条件不成立：验收通过 -->` |
| `step2.md:4885` | 步骤 5：收尾提交（如有修复） | 勾选，行尾注 `<!-- 条件不成立：无修复 -->` |
| `step3.md:1552` | Step 4: 如有修复则提交 | 勾选，行尾注 `<!-- 条件不成立：无修复 -->` |

### 6.5 回填后统计

- 总框数 447；已勾 441（20 原有 + 421 本次）；未勾 6。
- 逐文件预期：`step1` 102/103、`step2` 121/121、`step3` 63/64、`remove-star-reward` 8/8、`practice` 58/60、`layout` 6/6、`closeout` 37/39、`verdict-anchor` 26/26、`today-plan-reset` 20/20（不变）。
- 校验：102+121+63+8+58+6+37+26+20 = 441；未勾 1+0+1+0+2+0+2+0+0 = 6；合计 447。

### 6.6 文件头说明

8 个被回填的计划文件各在文件头加一行：

```
> **进度口径**：本文件的复选框于 2026-12-15 按 git log 与代码实际状态回填；
> 未勾项为尚未执行的人工验收。以 git log 与代码为准。
```

`today-plan-reset.md` 已 20/20 全勾，不加该行。

## 7. 提交分组

| 组 | 项 | 提交信息 |
|---|---|---|
| 1 | C1、C2、C3、C4 | `test(cleanup): 补齐判定锚定断言并修正 VerdictBadge 文档` |
| 2 | C5、C8 | `docs(cleanup): 同步布局规格 §6.2 与 README 首段口径` |
| 3 | C6 | `docs(plan): 按 git log 回填计划复选框` |
| 4 | C7 | `test(cleanup): 消除导出测试的并发偶发失败` |

每组结束时 `flutter analyze`；第 4 组后跑 `flutter test`（默认并发）与 `flutter test --concurrency=1` 双验证。

## 8. 风险与回滚

| 风险 | 处置 |
|---|---|
| C2 边界断言与引擎计时器实现耦合 | 用 `RoundEngine.feedbackWindow` / `wrongFeedbackWindow` 常量而非硬编码；引擎改时长时断言自动跟随 |
| C6 误勾 | 不勾清单逐条列在 §6.2，每条附原因；`git diff` 可逐行复核 |
| C7 改 `_RecordingSharer` 影响同文件其它用例 | 该类只被 `progress_screen_test.dart` 内部使用；`export_service_test.dart` 有自己的同名类，互不影响 |
| C4 断言在真实词库下不成立 | 用 `categoryOf(10)` 夹具（词名 `词0`…`词9` 天然唯一），不依赖真实词库 |

四组提交互相独立，任何一组可单独 `git revert`。

## 9. 推送前基线（2026-12-15 实测）

- `flutter analyze`：No issues found（4.0s）
- `flutter test --concurrency=1`：354/354 全绿（01:15）
- `flutter test test/progress_screen_test.dart` 单跑 5 次：全绿
- `main` = `origin/main` = `c8bfb69`；`dev` = `origin/dev` = `cfa931c`；工作区干净
- 已知：默认并发下 `progress_screen_test.dart:271` 偶发失败（C7 本次修复）
