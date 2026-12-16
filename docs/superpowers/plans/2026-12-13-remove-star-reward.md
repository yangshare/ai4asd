# 移除星星奖励浮层 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

> **进度口径**：本文件的复选框于 2026-12-15 按 git log 与代码实际状态回填；
> 未勾项为尚未执行的人工验收。以 git log 与代码为准。

**Goal:** 今日计划（认一认 / 听指令）答对后只播声音，900ms 后直接下一题——移除每 6 回合一次的 ⭐⭐⭐「真棒！」奖励浮层及其全部代码。

**Architecture:** 引擎轻反馈路径（`lightFeedback == true`）去掉「奖励回合」特例，与普通回合统一为 `answerLocked=false` + `_advanceFromActive()`；浮层组件与状态字段在无引用后删除。自由练习（`lightFeedback == false`）的 hintRound 鼓励页行为完全不变。

**Tech Stack:** Flutter + Riverpod 3（Notifier）、`flutter_test` 直接驱动 `ProviderContainer`。

**Spec:** `docs/superpowers/specs/2026-12-13-remove-star-reward-design.md`

## Global Constraints

- 只改「今日计划轻反馈」路径；自由练习（`/library`）答对后仍弹 `HintRoundOverlay`（继续学习 / 更换内容），不得改变。
- 保留答对声音（正确音 + `AudioAssets.praise` 随机表扬 + 掌声位）与 `_VerdictFlash`（✓/✗ 瞬时图标）、会话结束页。
- 不新增家长设置开关、不做替代庆祝动画。
- `RoundEngine.start(lightFeedback:)` 参数与私有 `_lightFeedback` 字段必须保留（它是轻反馈与自由练习的唯一区分点）。
- 每个任务结束时 `flutter analyze` 无新增告警；全部任务结束时 `flutter test` 全绿。

## Review Focus

- 末回合（第 6 题）答对后必须直接 `sessionFinished`，不能卡在 hintRound 或残留计时器 → Task 1 新用例覆盖。
- 自由练习答对后仍停在 hintRound 等 `continueToNext()` → `test('答错不清零 → 重试直到答对 → hintRound → sessionFinished 全链')` 覆盖（Task 1 全文件跑）。
- 「没说」跳档（`PromptAnswer(PromptLevel.f)`）仍直接推进且无残留计时 → `test('PromptAnswer(F) 直接跳过该回合且不计错误')` 覆盖。
- 删除浮层后 `say_screen` 与 `TrainingScaffold` 在 hintRound 阶段不再渲染任何浮层（认一认只剩卡片与进度条）→ 由 `flutter analyze` + 现有 widget 测试（`say_screen_test` / `tap_select_tap_test`）保证不回归。
- 退出页面（`exitSession` / `dispose`）清理计时器路径不因删除 `_lightTimer` 而出错 → `_cleanup` 与 `say_screen.dispose` 现有路径覆盖（`say_screen_test` 全跑）。

---

### Task 1: 引擎轻反馈路径移除奖励回合分支

**Files:**
- Modify: `test/round_engine_test.dart:247-282`（替换现有 `lightFeedback=true` 用例）
- Modify: `lib/features/training/engine/round_engine.dart`（类文档注释 23-25 行、字段 42 行、常量 49 行、118-122 行、189 行、199-215 行、246-248 行、291/294 行）

**Interfaces:**
- Consumes: `RoundEngine.start({required CourseRoundSet pool, required TrainingConfig config, required bool settingSaved, bool lightFeedback = false, void Function(String message)? toast})`、`RoundEngine.submitAnswer(AnswerPayload)`、`RoundPhase`。
- Produces: `lightFeedback == true` 时，任意回合答对 → 播放声音 → `feedbackWindow`(900ms) 后 `_advanceFromActive()`（末回合直接 `RoundPhase.sessionFinished`）；引擎不再有 `lightFeedbackWindow` / `lightRewardEvery` / `_isRewardRound` / `_lightTimer`。`continueToNext()` 语义不变（自由练习专用）。

- [x] **Step 1: 重写失败用例**

把 `test/round_engine_test.dart` 中现有用例 `lightFeedback=true：普通回合立即下一题，第 6 回合奖励动画后自动继续`（247-282 行）整段替换为：

```dart
    test('lightFeedback=true：全程自动推进，不进入 hintRound，末回合直接结束', () async {
      final container = await makeContainer();
      addTearDown(container.dispose);
      final engine = container.read(roundEngineProvider.notifier);
      engine.start(
        pool: sayPool(count: 6),
        config: sayConfig(),
        settingSaved: true,
        lightFeedback: true,
        toast: (_) {},
      );

      // 6 回合全部：答对 → 900ms 反馈窗 → 直接下一题，中途不进 hintRound。
      for (var i = 0; i < 6; i++) {
        engine.submitAnswer(const PromptAnswer(PromptLevel.p));
        await Future<void>.delayed(const Duration(milliseconds: 1000));
        final state = container.read(roundEngineProvider);
        expect(
          state.phase,
          i < 5 ? RoundPhase.roundActive : RoundPhase.sessionFinished,
        );
        if (i < 5) {
          expect(state.roundIndex, i + 1);
        }
      }
    });
```

- [x] **Step 2: 跑用例确认失败**

Run: `flutter test test/round_engine_test.dart --plain-name "lightFeedback=true：全程自动推进，不进入 hintRound，末回合直接结束"`
Expected: FAIL —— 第 6 回合（`i == 5`）实际停在 `RoundPhase.hintRound`，与期望的 `sessionFinished` 不符。

- [x] **Step 3: 实现引擎改动**

`lib/features/training/engine/round_engine.dart` 按下列各处修改：

1. 删除字段与常量：`Timer? _lightTimer;`（42 行）、`static const Duration lightFeedbackWindow`（49 行）、`lightRewardEvery` 注释与常量及 `_isRewardRound`（118-122 行）。
2. 答对分支（199-215 行）改为——轻反馈模式下与普通回合一致：

```dart
      _feedbackTimer = Timer(feedbackWindow, () {
        if (_disposed) return;
        if (_lightFeedback) {
          // 轻反馈（今日计划内任务）：只有声音，立刻下一题，不弹任何东西。
          state = state.copyWith(answerLocked: false);
          _advanceFromActive();
          return;
        }
        state = state.copyWith(
            phase: RoundPhase.hintRound, answerLocked: false);
      });
```

3. 删除 `_lightTimer` 的三处使用：skipped 分支（189 行 `_lightTimer?.cancel();`）、`continueToNext()` 开头（246-248 行的 `_lightTimer?.cancel(); _lightTimer = null;`）、`_cleanup()`（291、294 行各一行）。
4. 注释同步：类文档 23-25 行的「随后弹 UIHintRound」「每回合答对后必弹 UIHintRound」补上轻反馈例外（自由练习弹、今日计划自动下一题）。

- [x] **Step 4: 跑用例确认通过**

Run: `flutter test test/round_engine_test.dart`
Expected: PASS（新用例与同组其余用例全绿，尤其 `答错不清零 → 重试直到答对 → hintRound → sessionFinished 全链` 仍在 hintRound 处通过）。

- [x] **Step 5: Commit**

```bash
git add test/round_engine_test.dart lib/features/training/engine/round_engine.dart
git commit -m "feat(training): 轻反馈不再每 6 回合弹奖励，答对后直接下一题"
```

---

### Task 2: 删除奖励浮层组件与遗留状态字段

**这是纯删除任务，没有可先写的失败用例**：删掉浮层后没有任何可观察行为需要新增断言，本任务的检查手段是「编译通过 + 现有测试套件全绿」（Task 1 的用例已经锁住引擎侧行为）。

**Files:**
- Delete: `lib/features/training/widgets/light_feedback_overlay.dart`
- Modify: `lib/features/training/widgets/training_scaffold.dart:15,73-81`
- Modify: `lib/features/say/say_screen.dart:25,156-157`
- Modify: `lib/features/training/engine/round_engine_state.dart:19,41-43,64,75`
- Modify: `lib/features/training/engine/round_engine.dart:75-78`

**Interfaces:**
- Consumes: Task 1 之后的引擎——轻反馈模式永不进入 `RoundPhase.hintRound`。
- Produces: `RoundEngineState` 不再有 `lightFeedback` 字段与 `copyWith` 参数；`HintRoundOverlay` 仅由自由练习路径触达；`LightFeedbackOverlay` 不存在。

- [x] **Step 1: 删除浮层引用、组件文件与遗留状态字段**

1. `lib/features/say/say_screen.dart`：删掉 import `'../training/widgets/light_feedback_overlay.dart'`（25 行）与 Stack 中的 `if (engineState.phase == RoundPhase.hintRound) const LightFeedbackOverlay(),`（156-157 行）。
2. `lib/features/training/widgets/training_scaffold.dart`：删掉 import `'light_feedback_overlay.dart'`（15 行）；hintRound 分支（73-81 行）简化为：

```dart
            // 自由练习：答对后弹「继续学习 / 更换内容」鼓励页
            //（今日计划轻反馈已在引擎侧自动下一题，不会进入 hintRound）。
            if (state.phase == RoundPhase.hintRound)
              HintRoundOverlay(
                onContinue: engine.continueToNext,
                onChangeSetting: engine.reopenSetup,
              ),
```

3. 删除文件 `lib/features/training/widgets/light_feedback_overlay.dart`。
4. `lib/features/training/engine/round_engine_state.dart`：删掉构造参数 `this.lightFeedback = false`（19 行）、字段声明及其注释（41-43 行）、`copyWith` 的 `bool? lightFeedback` 参数（64 行）与 `lightFeedback: lightFeedback ?? this.lightFeedback`（75 行）。
5. `lib/features/training/engine/round_engine.dart` 的 `start()`（75-78 行）改为：

```dart
    state = state.copyWith(phase: RoundPhase.awaitingSetup);
```

（私有 `_lightFeedback` 字段与 `start(lightFeedback:)` 参数保留不动。）

- [x] **Step 2: 跑 analyze + 全量测试确认通过**

Run: `flutter analyze`
Expected: `No issues found!`
Run: `flutter test`
Expected: 全部 PASS（重点看 `say_screen_test` / `tap_select_tap_test` / `instruction_screen_test` / `round_engine_test` 无回归）。

- [x] **Step 3: Commit**

```bash
git add -A lib/features/training/widgets/light_feedback_overlay.dart lib/features/training/widgets/training_scaffold.dart lib/features/say/say_screen.dart lib/features/training/engine/round_engine_state.dart lib/features/training/engine/round_engine.dart
git commit -m "refactor(training): 删除星星奖励浮层与遗留 lightFeedback 状态字段"
```
