# ai4asd 补练判定反馈图标锚定设计

- 日期：2026-12-15
- 状态：已评审（设计对话确认：覆盖全部 4 种补练题型；答错 ✗ 落在点错选项；卡片居中大图标；方案 A）
- 上游规格：`docs/superpowers/specs/2026-12-14-ai4asd-practice-design.md` §4.4（补练会话页）
- 范围：仅调整补练页答对/答错瞬时图标 ✓/✗ 的显示位置与承载方式；判定结果、反馈时长、音效、记录与结算不变

## 1. 背景与问题

现状补练页的瞬时反馈 `_VerdictFlash` 位于 `PracticeScaffold` 的 `Stack` 中，以 `Center` 显示在**整个屏幕正中央**（`lib/features/practice/practice_scaffold.dart`）。三张候选卡横排时，图标恰好落在中间的卡上：例如题目「哪个是鸡蛋？」正确答案是第 1 张「鸡蛋」，孩子点对后 ✓ 却盖在中间「米饭」卡上，容易让自闭症儿童误以为米饭是正确答案。答错时的 ✗ 同样居中，也会误导。

## 2. 目标

- ✓ 显示在**本次点对的那张选项卡**上（点对 = 被点的卡就是正确答案）；✗ 显示在**本次点错的那张选项卡**上；
- 覆盖全部 4 种补练题型：`sayWord`（认一认）、`listenTap`（听一听）、`tapSelect`（找一找）、`dragDrop`（拖一拖）；
- 保持现有图标样式与反馈时长（沿用现在的大号半透明 ✓/✗）；
- 听指令页、认一认任务页等其它使用同一批模板的页面行为不变。

## 3. 方案与接口

采用「模板内锚定 + 引擎只透传判定」：

- `RoundTemplateArgs`（`lib/features/training/engine/round_callbacks.dart`）新增可选字段：
  ```dart
  final VerdictKind? verdict; // 默认 null：非补练页不显示锚定反馈
  ```
- `PracticeScaffold`：
  - 向模板传 `verdict: state.lastVerdict`；
  - 删除 `_VerdictFlash` 及仅为它存在的 `Stack`（正文直接为 `Column(_TopBar, Expanded(body))`）。
- 新增共享组件 `VerdictBadge`（`lib/features/training/widgets/verdict_badge.dart`）：
  - 入参 `VerdictKind kind`（非空必填）；仅 `correct` / `incorrect` 渲染图标，`skipped` 渲染空占位（引擎对 skipped 本就立即切题，不会出现该值）；
  - `IgnorePointer` + 居中 `Icon`：正确 `Icons.check_circle` 颜色 `Color(0xAA4CAF50)`；错误 `Icons.cancel` 颜色 `Color(0x99E53935)`；`size: 120`（与现 `_VerdictFlash` 完全一致）；
  - 模板将卡片包在 `Stack` 中，图标通过 `Positioned.fill(child: VerdictBadge(...))` 叠在目标卡上，**不改变卡片尺寸与布局、不拦截点击**。
- 引擎状态不改：模板只读 `args.verdict`，不新增 provider 或字段；判定逻辑、计时器、音效、记录、结算均不变。
- 为便于测试与定位，卡片加稳定 `Key`：
  - 找一找：`ValueKey('answer-card-<label>')`；
  - 听一听：`ValueKey('listen-card-<label>')`；
  - 认一认：`const ValueKey('say-word-card')`（唯一图卡）；
  - 拖一拖：目标区 `ValueKey('drop-zone-<label>')`。

## 4. 各题型锚定规则

### 4.1 找一找（tapSelect）/ 听一听（listenTap）

- 模板 State 记录本次点击的卡 `CardInfo? _picked`：`_onTap` 始终调用 `engine.submitAnswer(...)`，但仅当 `args.verdict == null` 时更新 `_picked`（反馈窗口内连点被引擎拒绝并 toast，图标不会漂移）；
- `verdict != null` 时，在 `card.label == _picked?.label` 的那张卡片内叠加 `VerdictBadge(verdict)`：点对 → ✓ 在被点卡上；点错 → ✗ 在被点卡上；
- 回合切换（`didUpdateWidget` 中 `!identical(oldWidget.args.round, widget.args.round)`）时清空 `_picked`，防止串回合。

### 4.2 认一认（sayWord）

- 只有唯一图卡：`verdict != null` 时在该图卡内叠加 `VerdictBadge`；
- 「说对了 / 提示后说对」判为 correct → ✓ 在图卡上；「没说」为 skipped 且引擎直接下一题，不显示图标。

### 4.3 拖一拖（dragDrop）

- UI 的 `DragTarget` 只接受同 `label` 的拖卡、全组配齐才提交，正常交互只会得到 correct；
- `verdict == VerdictKind.correct` 时，在**每个已配对的目标区**（`_placed.containsKey(dest.label)` 的 `_DropZone`）内叠加 ✓；
- 未配齐时 `verdict == null` 无图标；incorrect 在正常 UI 路径不可达，防御性地不在任何卡上显示图标。

### 4.4 其它页面

- 听指令页（`instruction_screen.dart`，使用 `tapSelect` / `sequenceTap`）与认一认任务页（`say_screen.dart`，使用 `sayWord`）构造 `RoundTemplateArgs` 时不传 `verdict`（默认 `null`），模板不显示任何 ✓/✗ 图标，行为与现状一致；
- `sequenceTap` 只用于听指令页，本次不改动。

## 5. 边界与不变项

- 反馈时长不变：沿用引擎现有计时（正确 900ms、错误 700ms）；`_enterRound` / `sessionFinished` 清空 `lastVerdict` 即卸载图标，不新增计时器；
- 连点保护：引擎 2 秒防抖与 `answerLocked` 逻辑不变；`verdict` 显示期间点击其他卡不会移动图标；
- 布局：`Positioned.fill` 覆盖不改变卡片宽高，不引发溢出或位移；图标 `IgnorePointer` 不拦截手势；
- 图标样式/颜色/尺寸与现 `_VerdictFlash` 相同（仅位置改变）；
- 判定、音效、正确提示高亮（`hintVisible`）、`wrongAttemptsInRound`、`totalMistakes`、结算页、记录写入均不变。

## 6. 文件与测试

### 6.1 修改

- `lib/features/training/engine/round_callbacks.dart`：`RoundTemplateArgs` 增加 `VerdictKind? verdict`（默认 `null`），引入 `judging.dart`。
- `lib/features/training/widgets/verdict_badge.dart`（新增）：共享 `VerdictBadge` 组件。
- `lib/features/practice/practice_scaffold.dart`：传入 `verdict`；删除 `_VerdictFlash` 与包裹 `Stack`。
- `lib/features/training/templates/tap_select/tap_select_template.dart`：记录 `_picked`、加卡片 Key、叠加 `VerdictBadge`。
- `lib/features/training/templates/listen_tap/listen_tap_template.dart`：同上（改为记录本地 `_picked`）。
- `lib/features/training/templates/say_word/say_word_template.dart`：唯一图卡加 Key 并叠加 `VerdictBadge`。
- `lib/features/training/templates/drag_drop/drag_drop_template.dart`：目标区加 Key，判对时在已配对目标区叠加 `VerdictBadge`。

### 6.2 新增测试（`test/practice_feedback_test.dart`）

- 找一找：
  - 点错卡 → `Icons.cancel` 出现在被点错卡范围内，页面无 `Icons.check_circle`；700ms 后图标消失；
  - 点对（构造正确选项位于第 1 张卡的回合）→ `Icons.check_circle` 出现在第 1 张卡范围内，其余卡内无图标；900ms 后进入下一题；
  - 反馈窗口内连点其他卡，图标仍在原被点卡上；
  - 回合切换后旧 `_picked` 不残留（新回合未点击时无图标）。
- 听一听：点对/点错图标锚定在被点卡上（与找一找同断言方式）。
- 认一认：点「说对了」→ ✓ 在唯一图卡（`say-word-card`）范围内；点「没说」→ 无图标并直接进入下一题。
- 拖一拖：完成一组拖拽后，每个已配对目标区（`drop-zone-<label>`）范围内各有一个 ✓，数量等于目标区数。
- 听指令页回归：进入听指令点选回合（不传 `verdict`）并作答，页面不出现 `Icons.check_circle` / `Icons.cancel` 反馈图标。

断言方式：用 `find.descendant(of: find.byKey(cardKey), matching: find.byIcon(...))` 或比较 `tester.getRect(icon)` 落在 `tester.getRect(card)` 内。

### 6.3 回归

- `flutter analyze` 无问题；
- `flutter test --concurrency=1` 全绿（既有 `progress_screen_test.dart:271` 在默认并发下偶发失败，串行验证）。

## 7. 验收标准

1. 找一找题目「哪个是鸡蛋？」且「鸡蛋」在第 1 张卡时，点对后 ✓ 出现在第 1 张「鸡蛋」卡上，而不是屏幕中央/中间卡；
2. 任意题型点错时 ✗ 出现在被点错的那张卡上；
3. 听一听、认一认、拖一拖均按 §4 规则在被操作的卡上显示反馈；
4. 图标样式、显示时长、音效、结算统计与改前一致；
5. 听指令页与认一认任务页不出现新增图标。
