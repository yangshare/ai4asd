# 补练判定反馈图标锚定 实现计划

> **面向 AI 代理的工作者：** 必需子技能：使用 superpowers:subagent-driven-development（推荐）或 superpowers:executing-plans 逐任务实现此计划。步骤使用复选框（`- [ ]`）语法来跟踪进度。

> **进度口径**：本文件的复选框于 2026-12-15 按 git log 与代码实际状态回填；
> 未勾项为尚未执行的人工验收。以 git log 与代码为准。

**目标：** 把补练页答对/答错的瞬时 ✓/✗ 从屏幕正中移到本次被操作的卡片上（找一找/听一听/认一认/拖一拖四种题型全部覆盖），图标样式、时长、判定与统计均不变。

**架构：** `RoundTemplateArgs` 新增 `VerdictKind? verdict`，`PracticeScaffold` 透传引擎 `state.lastVerdict` 并移除全屏 `_VerdictFlash`；新增共享 `VerdictBadge` 组件；各题型模板在自己的卡片 `Stack` 内用 `Positioned.fill` 叠加徽标并记录本次点击卡；非补练页不传 `verdict`（默认 null），模板不渲染任何图标。

**技术栈：** Flutter / Dart 3.14 / material_ui / flutter_test / Riverpod（沿用现有测试容器）

**规格：** `docs/superpowers/specs/2026-12-15-practice-verdict-anchor-design.md`

---

## 文件结构

- 创建 `lib/features/training/widgets/verdict_badge.dart`：共享判定徽标组件（对=绿色 ✓；错=红色 ✗；skipped 不渲染）。
- 修改 `lib/features/training/engine/round_callbacks.dart`：`RoundTemplateArgs` 增加 `VerdictKind? verdict`（默认 null）。
- 修改 `lib/features/practice/practice_scaffold.dart`：传入 `verdict: state.lastVerdict`；删除 `_VerdictFlash` 与包裹 `Stack`，正文改为直接 `Column(_TopBar, Expanded(body))`。
- 修改 `lib/features/training/templates/tap_select/tap_select_template.dart`：记录 `_picked`、卡片 Key、叠加徽标。
- 修改 `lib/features/training/templates/listen_tap/listen_tap_template.dart`：记录 `_picked`、卡片 Key、叠加徽标。
- 修改 `lib/features/training/templates/say_word/say_word_template.dart`：唯一图卡 Key + 叠加徽标。
- 修改 `lib/features/training/templates/drag_drop/drag_drop_template.dart`：目标区 Key，判对时在已配对目标区叠加徽标。
- 创建 `test/practice_feedback_test.dart`：覆盖 §6.2 全部场景与听指令/认一认任务页回归。
- 不改：`lib/features/instruction/instruction_screen.dart`、`lib/features/say/say_screen.dart`、`sequence_tap_template.dart`、引擎状态与计时器。

---

### Task 1：共享判定徽标与参数透传

**文件：**
- 创建：`lib/features/training/widgets/verdict_badge.dart`
- 修改：`lib/features/training/engine/round_callbacks.dart:1-31`
- 修改：`lib/features/practice/practice_scaffold.dart:1-194`
- 测试：`test/practice_feedback_test.dart`（新建）

- [x] **步骤 1：编写失败的测试**

新建 `test/practice_feedback_test.dart`，写入：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/features/training/engine/judging.dart';
import 'package:ai4asd/features/training/widgets/verdict_badge.dart';

void main() {
  group('VerdictBadge', () {
    testWidgets('correct：显示绿色 ✓（size 120、IgnorePointer）', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: Center(child: VerdictBadge(kind: VerdictKind.correct)),
        ),
      ));

      final iconFinder = find.byIcon(Icons.check_circle);
      expect(iconFinder, findsOneWidget);
      final icon = tester.widget<Icon>(iconFinder);
      expect(icon.size, 120);
      expect(icon.color, const Color(0xAA4CAF50));
      expect(find.byIcon(Icons.cancel), findsNothing);
      expect(
        find.descendant(
          of: find.byType(VerdictBadge),
          matching: find.byType(IgnorePointer),
        ),
        findsOneWidget,
      );
    });

    testWidgets('incorrect：显示红色 ✗（size 120、IgnorePointer）', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: Center(child: VerdictBadge(kind: VerdictKind.incorrect)),
        ),
      ));

      final iconFinder = find.byIcon(Icons.cancel);
      expect(iconFinder, findsOneWidget);
      final icon = tester.widget<Icon>(iconFinder);
      expect(icon.size, 120);
      expect(icon.color, const Color(0x99E53935));
      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(
        find.descendant(
          of: find.byType(VerdictBadge),
          matching: find.byType(IgnorePointer),
        ),
        findsOneWidget,
      );
    });

    testWidgets('skipped：不渲染任何图标', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: Center(child: VerdictBadge(kind: VerdictKind.skipped)),
        ),
      ));

      expect(find.byType(Icon), findsNothing);
    });
  });
}
```

- [x] **步骤 2：运行测试验证失败**

运行：`flutter test test/practice_feedback_test.dart`

预期：FAIL（编译错误：`verdict_badge.dart` 不存在 / `VerdictBadge` 未定义）。

- [x] **步骤 3：编写最少实现代码**

创建 `lib/features/training/widgets/verdict_badge.dart`：

```dart
import 'package:material_ui/material_ui.dart';

import '../engine/judging.dart';

/// 答对/答错瞬时反馈徽标（对=绿色勾；错=红色叉）。
///
/// 由模板叠加在目标卡片内（`Positioned.fill`）：不改变卡片布局、不拦截点击。
/// 仅 correct / incorrect 渲染；skipped（以及未传入时的 null）不渲染。
class VerdictBadge extends StatelessWidget {
  const VerdictBadge({super.key, required this.kind});

  final VerdictKind kind;

  @override
  Widget build(BuildContext context) {
    if (kind == VerdictKind.skipped) return const SizedBox.shrink();
    return IgnorePointer(
      child: Center(
        child: Icon(
          kind == VerdictKind.correct ? Icons.check_circle : Icons.cancel,
          size: 120,
          color: kind == VerdictKind.correct
              ? const Color(0xAA4CAF50)
              : const Color(0x99E53935),
        ),
      ),
    );
  }
}
```

修改 `lib/features/training/engine/round_callbacks.dart`：在文件顶部的导入区新增 `import 'judging.dart';`，并让 `RoundTemplateArgs` 变为：

```dart
class RoundTemplateArgs {
  const RoundTemplateArgs({
    required this.round,
    required this.engine,
    required this.toast,
    this.hintVisible = false,
    this.verdict,
  });

  final TrainingRound round;
  final RoundEngineApi engine;

  /// 轻提示（防抖文案/校验文案用）。
  final void Function(String message) toast;

  /// autoHint 高亮（hintVisible=true 时模板高亮正确项）。
  final bool hintVisible;

  /// 补练页最近一次判定结论（用于在被操作的卡片上锚定 ✓/✗）；
  /// 非补练页（听指令 / 认一认任务页）不传，默认 null。
  final VerdictKind? verdict;
}
```

修改 `lib/features/practice/practice_scaffold.dart`：

1. 删除 `import '../training/engine/judging.dart';`（不再使用 `VerdictKind`）。
2. 类文档首行改为：

```dart
/// 补练专用训练壳（规格 §4.4）：顶部信息条 + 模板分派（反馈图标由模板锚定在卡片上）+ 结算。
```

3. `args` 构造增加 `verdict: state.lastVerdict`：

```dart
        final args = RoundTemplateArgs(
          round: round,
          engine: engine,
          toast: (msg) => _toast(context, msg),
          hintVisible: state.hintVisible,
          verdict: state.lastVerdict,
        );
```

4. 把 `return Stack(children: [Column(...), if (state.lastVerdict != null) _VerdictFlash(...)])` 这段直接替换为：

```dart
        return Column(
          children: [
            _TopBar(
              categoryName: categoryName,
              templateTitle: template.title,
              state: state,
              round: round,
            ),
            Expanded(child: body),
          ],
        );
```

5. 删除整个 `class _VerdictFlash`（含其上方注释「答对/答错瞬时反馈（对=绿色勾；错=红色叉）。」）。

- [x] **步骤 4：运行测试与静态检查**

运行：`flutter test test/practice_feedback_test.dart`

预期：3 个 `VerdictBadge` 用例全部 PASS。

运行：`flutter analyze`

预期：No issues found。

- [x] **步骤 5：Commit**

```powershell
git add lib/features/training/widgets/verdict_badge.dart lib/features/training/engine/round_callbacks.dart lib/features/practice/practice_scaffold.dart test/practice_feedback_test.dart
git commit -m "feat(practice): 新增 VerdictBadge 并向模板透传判定" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 2：找一找（tapSelect）锚定 + 听指令页回归

**文件：**
- 修改：`lib/features/training/templates/tap_select/tap_select_template.dart`
- 测试：`test/practice_feedback_test.dart`

- [x] **步骤 1：编写失败的测试**

将 `test/practice_feedback_test.dart` 顶部的 import 区整体替换为：

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/app/router.dart';
import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/core/audio/silent_audio_service.dart';
import 'package:ai4asd/core/clock.dart';
import 'package:ai4asd/core/record/record_store.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/features/instruction/instruction_screen.dart';
import 'package:ai4asd/features/today/today_controller.dart';
import 'package:ai4asd/features/training/engine/answer_payload.dart';
import 'package:ai4asd/features/training/engine/judging.dart';
import 'package:ai4asd/features/training/engine/round_callbacks.dart';
import 'package:ai4asd/features/training/engine/round_engine.dart';
import 'package:ai4asd/features/training/templates/tap_select/tap_select_template.dart';
import 'package:ai4asd/features/training/widgets/verdict_badge.dart';

import 'support/test_data.dart';
```

在 `void main()` 之前新增辅助函数与模板级宿主：

```dart
/// 进入补练会话页（/practice/food/<templateKey>），词库用固定 4 词食物类。
Future<ProviderContainer> _pumpPracticeSession(
  WidgetTester tester,
  String templateKey,
) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    wordBankRepositoryProvider.overrideWithValue(const FakeWordBankRepository()),
    audioServiceProvider.overrideWithValue(SilentAudioService()),
  ]);
  addTearDown(container.dispose);

  appRouter.go('/practice/food/$templateKey');
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(routerConfig: appRouter),
  ));
  await tester.pumpAndSettle();
  return container;
}

/// 图标完整落在卡片矩形内（防止图标仍停在屏幕正中/别的卡上）。
void _expectIconInside(WidgetTester tester, Finder card, Finder icon) {
  final cardRect = tester.getRect(card);
  final iconRect = tester.getRect(icon);
  expect(cardRect.contains(iconRect.topLeft), isTrue);
  expect(cardRect.contains(iconRect.bottomRight), isTrue);
}

/// 模板级宿主：固定卡片顺序并回填生产判定结果，避免路由随机洗牌。
class _TapSelectHost extends StatefulWidget {
  const _TapSelectHost({required this.round});

  final TrainingRound round;

  @override
  State<_TapSelectHost> createState() => _TapSelectHostState();
}

class _TapSelectHostState extends State<_TapSelectHost> {
  VerdictKind? _verdict;
  late final _AnswerSubmitter _engine;

  @override
  void initState() {
    super.initState();
    _engine = _AnswerSubmitter(_onSubmit);
  }

  void _onSubmit(AnswerPayload payload) {
    final kind = judgeRound(widget.round, payload).kind;
    if (kind == VerdictKind.skipped) return;
    setState(() => _verdict = kind);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => const TapSelectTemplate().build(
            context,
            RoundTemplateArgs(
              round: widget.round,
              engine: _engine,
              toast: (_) {},
              verdict: _verdict,
            ),
          ),
        ),
      ),
    );
  }
}

class _AnswerSubmitter implements RoundEngineApi {
  _AnswerSubmitter(this.onSubmit);

  final void Function(AnswerPayload) onSubmit;

  @override
  void submitAnswer(AnswerPayload payload) => onSubmit(payload);

  @override
  void requestHint() {}
}
```

在 `main()` 内、`VerdictBadge` group 之后追加：

```dart
  group('找一找（tapSelect）', () {
    testWidgets('正确卡在第 1 张：✓ 锚定在第 1 张卡范围内', (tester) async {
      final round = TrainingRound.fromJson({
        'templateKey': 'tapSelect',
        'contentKey': 'practice',
        'questionString': '哪个是鸡蛋？',
        'questionCards': [
          {'label': '鸡蛋', 'isCorrect': true},
          {'label': '米饭'},
          {'label': '面条'},
        ],
        'answerString': '鸡蛋',
      });
      await tester.pumpWidget(_TapSelectHost(round: round));

      const firstKey = ValueKey('answer-card-鸡蛋');
      await tester.tap(find.byKey(firstKey));
      await tester.pump();

      final firstCard = find.byKey(firstKey);
      final check = find.descendant(
        of: firstCard,
        matching: find.byIcon(Icons.check_circle),
      );
      expect(check, findsOneWidget);
      expect(find.byIcon(Icons.cancel), findsNothing);
      for (final label in ['米饭', '面条']) {
        final other = find.byKey(ValueKey('answer-card-$label'));
        expect(
          find.descendant(of: other, matching: find.byIcon(Icons.check_circle)),
          findsNothing,
          reason: label,
        );
      }
      _expectIconInside(tester, firstCard, check);
    });

    testWidgets('点错：✗ 锚定在被点卡上，700ms 后消失', (tester) async {
      final container = await _pumpPracticeSession(tester, 'tapSelect');
      final round = container.read(roundEngineProvider).currentRound!;
      final wrong = round.questionCards.firstWhere((c) => !c.isCorrect).label;
      final wrongKey = ValueKey('answer-card-$wrong');

      await tester.tap(find.byKey(wrongKey));
      await tester.pump();

      expect(find.byIcon(Icons.check_circle), findsNothing);
      final cancel = find.descendant(
        of: find.byKey(wrongKey),
        matching: find.byIcon(Icons.cancel),
      );
      expect(cancel, findsOneWidget);
      _expectIconInside(tester, find.byKey(wrongKey), cancel);
      for (final card in round.questionCards.where((c) => c.label != wrong)) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey('answer-card-${card.label}')),
            matching: find.byIcon(Icons.cancel),
          ),
          findsNothing,
          reason: card.label,
        );
      }

      await tester.pump(const Duration(milliseconds: 700));
      expect(find.byIcon(Icons.cancel), findsNothing);
    });

    testWidgets('点对：✓ 锚定在点对的卡上，900ms 后进入下一题', (tester) async {
      final container = await _pumpPracticeSession(tester, 'tapSelect');
      final round = container.read(roundEngineProvider).currentRound!;
      final correct = round.questionCards.firstWhere((c) => c.isCorrect).label;
      final correctKey = ValueKey('answer-card-$correct');

      await tester.tap(find.byKey(correctKey));
      await tester.pump();

      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.byIcon(Icons.cancel), findsNothing);
      final check = find.descendant(
        of: find.byKey(correctKey),
        matching: find.byIcon(Icons.check_circle),
      );
      expect(check, findsOneWidget);
      _expectIconInside(tester, find.byKey(correctKey), check);
      for (final card in round.questionCards.where((c) => c.label != correct)) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey('answer-card-${card.label}')),
            matching: find.byIcon(Icons.check_circle),
          ),
          findsNothing,
          reason: card.label,
        );
      }

      await tester.pump(const Duration(milliseconds: 900));
      expect(find.text('第 2/4 题'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(container.read(roundEngineProvider).roundIndex, 1);
    });

    testWidgets('反馈窗口内连点其他卡：图标不漂移', (tester) async {
      final container = await _pumpPracticeSession(tester, 'tapSelect');
      final round = container.read(roundEngineProvider).currentRound!;
      final wrong = round.questionCards.firstWhere((c) => !c.isCorrect).label;
      final other = round.questionCards.firstWhere((c) => c.label != wrong).label;
      final wrongKey = ValueKey('answer-card-$wrong');
      final otherKey = ValueKey('answer-card-$other');

      await tester.tap(find.byKey(wrongKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byKey(otherKey));
      await tester.pump();

      expect(
        find.descendant(
          of: find.byKey(wrongKey),
          matching: find.byIcon(Icons.cancel),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(otherKey),
          matching: find.byIcon(Icons.cancel),
        ),
        findsNothing,
      );
      expect(find.byIcon(Icons.check_circle), findsNothing);

      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byIcon(Icons.cancel), findsNothing);
    });

    testWidgets('回合切换后新回合无残留图标', (tester) async {
      final container = await _pumpPracticeSession(tester, 'tapSelect');
      final round = container.read(roundEngineProvider).currentRound!;
      final correct = round.questionCards.firstWhere((c) => c.isCorrect).label;

      await tester.tap(find.byKey(ValueKey('answer-card-$correct')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));

      expect(find.text('第 2/4 题'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(find.byIcon(Icons.cancel), findsNothing);
      expect(container.read(roundEngineProvider).roundIndex, 1);
    });
  });

  group('听指令页回归', () {
    testWidgets('作答后不出现 ✓/✗ 锚定图标', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = PrefsService(await SharedPreferences.getInstance());
      final container = ProviderContainer(overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        recordStoreProvider.overrideWithValue(InMemoryRecordStore()),
        wordBankRepositoryProvider
            .overrideWithValue(const FakeWordBankRepository()),
        audioServiceProvider.overrideWithValue(SilentAudioService()),
        nowProvider.overrideWithValue(() => DateTime(2026, 12, 12, 9)),
      ]);
      addTearDown(container.dispose);

      // 全部勾为已会：听指令词池非空，首回合为一步 tapSelect。
      await container.read(todayProvider.future);
      await container.read(todayProvider.notifier).completeOnboarding(
            {for (final w in testWordBank().words) w.wordId},
          );

      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: InstructionScreen()),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final today = container.read(todayProvider).value!;
      final id = today.instructionItemIds.first;
      final target = today.bank.byId(id)!.name;
      await tester.tap(find.text(target).first);
      await tester.pump();

      expect(
        container.read(roundEngineProvider).lastVerdict,
        VerdictKind.correct,
      );
      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(find.byIcon(Icons.cancel), findsNothing);
    });
  });
```

- [x] **步骤 2：运行测试验证失败**

运行：`flutter test test/practice_feedback_test.dart`

预期：`找一找` 5 个用例 FAIL（找不到 `answer-card-*` Key；卡片内无 `check_circle`/`cancel` 图标）；`VerdictBadge` 3 个与 `听指令页回归` 1 个 PASS。

- [x] **步骤 3：编写实现代码**

修改 `lib/features/training/templates/tap_select/tap_select_template.dart`：

1. 顶部相对导入区新增：

```dart
import '../../engine/judging.dart';
import '../../widgets/verdict_badge.dart';
```

2. 将 `_TapSelectViewState` 整体替换为：

```dart
// 听指令一屏多回合复用同一 State，每个回合的「给提示」都会新建 blink
// controller（旧的已 dispose），必须用可多 ticker 的 TickerProviderStateMixin。
class _TapSelectViewState extends State<_TapSelectView>
    with TickerProviderStateMixin, HintAnimationMixin {
  Animation<double>? _blink;
  bool _blinking = false;

  /// 本次点击的卡片：用于把 ✓/✗ 锚定在被点卡上。
  CardInfo? _picked;

  @override
  void didUpdateWidget(covariant _TapSelectView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.args.round, widget.args.round)) {
      _picked = null; // 回合切换清空，防止旧点击串到新回合。
    }
    _syncHint(widget.args.hintVisible);
  }

  @override
  void initState() {
    super.initState();
    _syncHint(widget.args.hintVisible);
  }

  /// hintVisible=true → 高亮并闪烁正确卡；false → 停止。
  void _syncHint(bool hintVisible) {
    if (hintVisible && !_blinking) {
      setState(() {
        _blinking = true;
        _blink = startBlink();
      });
    } else if (!hintVisible && _blinking) {
      setState(() {
        _blinking = false;
        stopBlink();
        _blink = null;
      });
    }
  }

  void _onTap(CardInfo card) {
    // 防抖唯一由引擎负责（引擎 submitAnswer 内部持锁 + toast）。
    // 模板不要自行再加锁，否则同一时间戳的第二次 tryAcquire 会静默拒绝
    // 真实点击（「点了没反应」）。
    // 反馈窗口内（verdict != null）不更新 _picked：图标不随连点漂移。
    if (widget.args.verdict == null) {
      setState(() => _picked = card);
    }
    widget.args.engine.submitAnswer(TapAnswer(card));
  }

  @override
  Widget build(BuildContext context) {
    final round = widget.args.round;
    final verdict = widget.args.verdict;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: SingleChildScrollView(
          child: Wrap(
            spacing: 20,
            runSpacing: 20,
            alignment: WrapAlignment.center,
            children: [
              for (final card in orderedCards(round))
                _AnswerCard(
                  key: ValueKey('answer-card-${card.label}'),
                  card: card,
                  blink: card.isCorrect ? _blink : null,
                  highlighted: card.isCorrect && _blinking,
                  badge: verdict != null && card.label == _picked?.label
                      ? verdict
                      : null,
                  onTap: () => _onTap(card),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
```

3. 将 `_AnswerCard` 整体替换为：

```dart
class _AnswerCard extends StatelessWidget {
  const _AnswerCard({
    super.key,
    required this.card,
    required this.highlighted,
    required this.blink,
    required this.badge,
    required this.onTap,
  });

  final CardInfo card;
  final bool highlighted;
  final Animation<double>? blink;

  /// 非空时在卡片内叠加 ✓/✗（不改变卡片尺寸）。
  final VerdictKind? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cardWidget = Container(
      width: 200,
      height: 220,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: highlighted
              ? const Color(0xFFFF9800)
              : const Color(0xFFE0E0E0),
          width: highlighted ? 4 : 2,
        ),
        boxShadow: const [
          BoxShadow(
              color: Color(0x22000000), blurRadius: 8, offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CardImage(url: card.url, label: card.label, size: 140),
          const SizedBox(height: 8),
          Text(
            card.label,
            style:
                const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );

    final blink = this.blink;
    final animated = highlighted && blink != null
        ? FadeTransition(opacity: blink, child: cardWidget)
        : cardWidget;
    final badge = this.badge;

    return GestureDetector(
      onTap: onTap,
      child: Stack(
        children: [
          animated,
          if (badge != null)
            Positioned.fill(child: VerdictBadge(kind: badge)),
        ],
      ),
    );
  }
}
```

- [x] **步骤 4：运行测试验证通过**

运行：`flutter test test/practice_feedback_test.dart test/tap_select_tap_test.dart test/instruction_screen_test.dart test/practice_session_test.dart`

预期：全部 PASS（含既有 tapSelect / 听指令 / 补练会话测试，无新增失败）。

运行：`flutter analyze`

预期：No issues found。

- [x] **步骤 5：Commit**

```powershell
git add lib/features/training/templates/tap_select/tap_select_template.dart test/practice_feedback_test.dart
git commit -m "feat(practice): 找一找判定图标锚定到被点卡" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 3：听一听（listenTap）锚定

**文件：**
- 修改：`lib/features/training/templates/listen_tap/listen_tap_template.dart`
- 测试：`test/practice_feedback_test.dart`

- [x] **步骤 1：编写失败的测试**

在 `test/practice_feedback_test.dart` 的 `main()` 内、`听指令页回归` group 之前追加：

```dart
  group('听一听（listenTap）', () {
    testWidgets('点错：✗ 锚定在被点卡上，700ms 后消失', (tester) async {
      final container = await _pumpPracticeSession(tester, 'listenTap');
      final round = container.read(roundEngineProvider).currentRound!;
      final wrong = round.questionCards.firstWhere((c) => !c.isCorrect).label;
      final wrongKey = ValueKey('listen-card-$wrong');

      await tester.tap(find.byKey(wrongKey));
      await tester.pump();

      expect(find.byIcon(Icons.check_circle), findsNothing);
      final cancel = find.descendant(
        of: find.byKey(wrongKey),
        matching: find.byIcon(Icons.cancel),
      );
      expect(cancel, findsOneWidget);
      _expectIconInside(tester, find.byKey(wrongKey), cancel);
      for (final card in round.questionCards.where((c) => c.label != wrong)) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey('listen-card-${card.label}')),
            matching: find.byIcon(Icons.cancel),
          ),
          findsNothing,
          reason: card.label,
        );
      }

      await tester.pump(const Duration(milliseconds: 700));
      expect(find.byIcon(Icons.cancel), findsNothing);
    });

    testWidgets('点对：✓ 锚定在点对的卡上，900ms 后进入下一题', (tester) async {
      final container = await _pumpPracticeSession(tester, 'listenTap');
      final round = container.read(roundEngineProvider).currentRound!;
      final correct = round.questionCards.firstWhere((c) => c.isCorrect).label;
      final correctKey = ValueKey('listen-card-$correct');

      await tester.tap(find.byKey(correctKey));
      await tester.pump();

      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.byIcon(Icons.cancel), findsNothing);
      final check = find.descendant(
        of: find.byKey(correctKey),
        matching: find.byIcon(Icons.check_circle),
      );
      expect(check, findsOneWidget);
      _expectIconInside(tester, find.byKey(correctKey), check);
      for (final card in round.questionCards.where((c) => c.label != correct)) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey('listen-card-${card.label}')),
            matching: find.byIcon(Icons.check_circle),
          ),
          findsNothing,
          reason: card.label,
        );
      }

      await tester.pump(const Duration(milliseconds: 900));
      expect(find.text('第 2/4 题'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(container.read(roundEngineProvider).roundIndex, 1);
    });
  });
```

- [x] **步骤 2：运行测试验证失败**

运行：`flutter test test/practice_feedback_test.dart`

预期：`听一听` 2 个用例 FAIL（找不到 `listen-card-*` Key）。

- [x] **步骤 3：编写实现代码**

修改 `lib/features/training/templates/listen_tap/listen_tap_template.dart`：

1. 顶部相对导入区新增：

```dart
import '../../engine/judging.dart';
import '../../widgets/verdict_badge.dart';
```

2. 将 `_ListenTapViewState` 整体替换为：

```dart
class _ListenTapViewState extends ConsumerState<_ListenTapView> {
  /// 本次点击的卡片：用于把 ✓/✗ 锚定在被点卡上。
  CardInfo? _picked;

  @override
  void didUpdateWidget(covariant _ListenTapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.args.round, widget.args.round)) {
      _picked = null; // 回合切换清空，防止旧点击串到新回合。
    }
  }

  /// 手动重播题干音（「再听一遍」按钮）。
  ///
  /// 进入回合的题干音统一由引擎播放（规格 §5.6）；模板不再自动播，
  /// 否则补练的 listenTap 回合会连续播两遍。
  void _play() {
    final round = widget.args.round;
    try {
      final audio = ref.read(audioServiceProvider);
      final audios = round.questionAudios.isNotEmpty
          ? round.questionAudios
          : [
              if (round.categoryAudio != null) round.categoryAudio!,
            ];
      audio.playQuestion(audios);
    } catch (_) {
      // 未注入音频服务：静默。
    }
  }

  void _onTap(CardInfo card) {
    // 防抖唯一由引擎负责（同 tapSelect：模板预取会与引擎二次取锁互斥）。
    // 反馈窗口内不更新 _picked：图标不随连点漂移。
    if (widget.args.verdict == null) {
      setState(() => _picked = card);
    }
    widget.args.engine.submitAnswer(TapAnswer(card));
  }

  @override
  Widget build(BuildContext context) {
    final round = widget.args.round;
    final verdict = widget.args.verdict;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          // 重播按钮（🔊，听音训练核心交互）。
          OutlinedButton.icon(
            onPressed: _play,
            icon: const Icon(Icons.volume_up, size: 32),
            label: const Text('再听一遍', style: TextStyle(fontSize: 18)),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: Wrap(
                  spacing: 20,
                  runSpacing: 20,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final card in round.questionCards)
                      _ListenCard(
                        key: ValueKey('listen-card-${card.label}'),
                        card: card,
                        highlighted:
                            widget.args.hintVisible && card.isCorrect,
                        badge: verdict != null && card.label == _picked?.label
                            ? verdict
                            : null,
                        onTap: () => _onTap(card),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
```

3. 将 `_ListenCard` 整体替换为：

```dart
class _ListenCard extends StatelessWidget {
  const _ListenCard({
    super.key,
    required this.card,
    required this.highlighted,
    required this.badge,
    required this.onTap,
  });

  final CardInfo card;
  final bool highlighted;

  /// 非空时在卡片内叠加 ✓/✗（不改变卡片尺寸）。
  final VerdictKind? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final badge = this.badge;
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        children: [
          Container(
            width: 200,
            height: 220,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: highlighted
                    ? const Color(0xFFFF9800)
                    : const Color(0xFFE0E0E0),
                width: highlighted ? 4 : 2,
              ),
              boxShadow: const [
                BoxShadow(
                    color: Color(0x22000000),
                    blurRadius: 8,
                    offset: Offset(0, 4)),
              ],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CardImage(url: card.url, label: card.label, size: 140),
                const SizedBox(height: 8),
                Text(
                  card.label,
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          if (badge != null)
            Positioned.fill(child: VerdictBadge(kind: badge)),
        ],
      ),
    );
  }
}
```

- [x] **步骤 4：运行测试验证通过**

运行：`flutter test test/practice_feedback_test.dart test/listen_tap_template_test.dart test/practice_session_test.dart`

预期：全部 PASS。

运行：`flutter analyze`

预期：No issues found。

- [x] **步骤 5：Commit**

```powershell
git add lib/features/training/templates/listen_tap/listen_tap_template.dart test/practice_feedback_test.dart
git commit -m "feat(practice): 听一听判定图标锚定到被点卡" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 4：认一认（sayWord）锚定 + 认一认任务页回归

**文件：**
- 修改：`lib/features/training/templates/say_word/say_word_template.dart`
- 测试：`test/practice_feedback_test.dart`

- [x] **步骤 1：编写失败的测试**

1. 在 `test/practice_feedback_test.dart` 的 import 区新增（保持字母顺序）：

```dart
import 'package:ai4asd/core/speech/speech_judge.dart';
import 'package:ai4asd/features/say/say_screen.dart';
```

2. 在 `void main()` 之前新增：

```dart
/// 进入认一认任务页（今日计划首次引导后直接进入，ManualSpeechJudge 不自动判定）。
Future<ProviderContainer> _pumpSayScreen(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    recordStoreProvider.overrideWithValue(InMemoryRecordStore()),
    wordBankRepositoryProvider.overrideWithValue(const FakeWordBankRepository()),
    audioServiceProvider.overrideWithValue(SilentAudioService()),
    nowProvider.overrideWithValue(() => DateTime(2026, 12, 12, 9)),
    speechJudgeProvider.overrideWithValue(const ManualSpeechJudge()),
  ]);
  addTearDown(container.dispose);

  await container.read(todayProvider.future);
  await container.read(todayProvider.notifier).completeOnboarding({});

  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: const MaterialApp(home: SayScreen()),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  return container;
}
```

3. 在 `main()` 内、`听一听` group 之后追加：

```dart
  group('认一认（sayWord）', () {
    testWidgets('说对了/提示后说对：✓ 锚定在图卡上，900ms 后进入下一题', (tester) async {
      final container = await _pumpPracticeSession(tester, 'sayWord');
      const cardKey = ValueKey('say-word-card');

      await tester.tap(find.text('说对了'));
      await tester.pump();

      expect(find.byIcon(Icons.cancel), findsNothing);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      final check = find.descendant(
        of: find.byKey(cardKey),
        matching: find.byIcon(Icons.check_circle),
      );
      expect(check, findsOneWidget);
      _expectIconInside(tester, find.byKey(cardKey), check);

      await tester.pump(const Duration(milliseconds: 900));
      expect(find.text('第 2/4 题'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsNothing);

      // 「提示后说对」同样判 correct。
      await tester.tap(find.text('提示后说对'));
      await tester.pump();
      expect(
        find.descendant(
          of: find.byKey(cardKey),
          matching: find.byIcon(Icons.check_circle),
        ),
        findsOneWidget,
      );
      await tester.pump(const Duration(milliseconds: 900));
      expect(find.text('第 3/4 题'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(container.read(roundEngineProvider).roundIndex, 2);
    });

    testWidgets('没说：不显示图标并直接进入下一题', (tester) async {
      final container = await _pumpPracticeSession(tester, 'sayWord');

      await tester.tap(find.text('没说'));
      await tester.pump();

      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(find.byIcon(Icons.cancel), findsNothing);
      expect(find.text('第 2/4 题'), findsOneWidget);
      expect(container.read(roundEngineProvider).roundIndex, 1);
      expect(container.read(roundEngineProvider).lastVerdict, isNull);
    });
  });

  group('认一认任务页回归', () {
    testWidgets('判定后不出现 ✓/✗ 锚定图标', (tester) async {
      final container = await _pumpSayScreen(tester);

      await tester.tap(find.text('说对了'));
      await tester.pump();

      expect(
        container.read(roundEngineProvider).lastVerdict,
        VerdictKind.correct,
      );
      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(find.byIcon(Icons.cancel), findsNothing);
    });
  });
```

- [x] **步骤 2：运行测试验证失败**

运行：`flutter test test/practice_feedback_test.dart`

预期：`认一认（sayWord）` 2 个用例 FAIL（找不到 `say-word-card` Key / 图卡内无 ✓）；`认一认任务页回归` 与既有用例 PASS。

- [x] **步骤 3：编写实现代码**

修改 `lib/features/training/templates/say_word/say_word_template.dart`：

1. 顶部相对导入区新增：

```dart
import '../../widgets/verdict_badge.dart';
```

2. 在 `_SayWordViewState.build` 中，`final hinted = args.hintVisible;` 之后新增：

```dart
    final verdict = args.verdict;
```

3. 将 `LayoutBuilder` 的 `builder` 返回的 `AnimatedContainer` 包裹为带 Key 的 `Stack`：

```dart
                return Stack(
                  key: const ValueKey('say-word-card'),
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: hinted
                              ? const Color(0xFFFF9800)
                              : const Color(0xFFE0E0E0),
                          width: hinted ? 6 : 2,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x1A000000),
                            blurRadius: 10,
                            offset: Offset(0, 5),
                          ),
                        ],
                      ),
                      child: CardImage(
                        url: card?.url,
                        label: name,
                        size: size,
                      ),
                    ),
                    if (verdict != null)
                      Positioned.fill(child: VerdictBadge(kind: verdict)),
                  ],
                );
```

文件其余部分（题干、判定按钮条等）保持不变。

- [x] **步骤 4：运行测试验证通过**

运行：`flutter test test/practice_feedback_test.dart test/say_word_template_test.dart test/say_screen_test.dart test/practice_session_test.dart`

预期：全部 PASS。

运行：`flutter analyze`

预期：No issues found。

- [x] **步骤 5：Commit**

```powershell
git add lib/features/training/templates/say_word/say_word_template.dart test/practice_feedback_test.dart
git commit -m "feat(practice): 认一认判定图标锚定到图卡" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 5：拖一拖（dragDrop）锚定 + 全量回归

**文件：**
- 修改：`lib/features/training/templates/drag_drop/drag_drop_template.dart`
- 测试：`test/practice_feedback_test.dart`

- [x] **步骤 1：编写失败的测试**

1. 在 `test/practice_feedback_test.dart` 的 `void main()` 之前新增：

```dart
/// 把 [label] 的拖卡拖到对应目标区（目标区按 drop-zone-<label> 定位）。
Future<void> _dragToDropZone(WidgetTester tester, String label) async {
  final gesture = await tester.startGesture(
    tester.getCenter(find.text(label).last),
  );
  await tester.pump(const Duration(milliseconds: 100));
  await gesture.moveTo(
    tester.getCenter(find.byKey(ValueKey('drop-zone-$label'))),
  );
  await tester.pump();
  await gesture.up();
  await tester.pumpAndSettle();
}
```

2. 在 `main()` 内、`认一认任务页回归` group 之后追加：

```dart
  group('拖一拖（dragDrop）', () {
    testWidgets('配齐后每个已配对目标区各有一个 ✓', (tester) async {
      final container = await _pumpPracticeSession(tester, 'dragDrop');
      final round = container.read(roundEngineProvider).currentRound!;
      final labels = round.destCards.map((c) => c.label).toList();

      await _dragToDropZone(tester, labels.first);
      expect(find.byIcon(Icons.check_circle), findsNothing,
          reason: '未配齐不显示图标');

      for (final label in labels.skip(1)) {
        await _dragToDropZone(tester, label);
      }

      expect(find.byIcon(Icons.cancel), findsNothing);
      expect(find.byIcon(Icons.check_circle), findsNWidgets(labels.length));
      for (final label in labels) {
        final zone = find.byKey(ValueKey('drop-zone-$label'));
        final check = find.descendant(
          of: zone,
          matching: find.byIcon(Icons.check_circle),
        );
        expect(check, findsOneWidget, reason: label);
        _expectIconInside(tester, zone, check);
      }

      await tester.pump(const Duration(milliseconds: 900));
      expect(find.text('练完啦！'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsNothing);
    });
  });
```

- [x] **步骤 2：运行测试验证失败**

运行：`flutter test test/practice_feedback_test.dart`

预期：`拖一拖` 用例 FAIL（找不到 `drop-zone-*` Key；目标区内无 ✓）。

- [x] **步骤 3：编写实现代码**

修改 `lib/features/training/templates/drag_drop/drag_drop_template.dart`：

1. 顶部相对导入区新增：

```dart
import '../../engine/judging.dart';
import '../../widgets/verdict_badge.dart';
```

2. 在 `_DragDropViewState.build` 中，`final round = widget.args.round;` 之后新增：

```dart
    final verdict = widget.args.verdict;
```

3. 将 `_DropZone` 构造替换为（增加 Key 与 `showCorrect`）：

```dart
                      child: _DropZone(
                        key: ValueKey('drop-zone-${dest.label}'),
                        dest: dest,
                        placed: _placed[dest.label],
                        highlighted: widget.args.hintVisible &&
                            !_placed.containsKey(dest.label),
                        showCorrect: verdict == VerdictKind.correct &&
                            _placed.containsKey(dest.label),
                        onAccept: (dragged) => _onAccept(dragged, dest),
                      ),
```

4. 将 `_DropZone` 整体替换为：

```dart
class _DropZone extends StatelessWidget {
  const _DropZone({
    super.key,
    required this.dest,
    required this.placed,
    required this.highlighted,
    required this.showCorrect,
    required this.onAccept,
  });

  final CardInfo dest;
  final CardInfo? placed;
  final bool highlighted;

  /// 判对反馈：仅本目标区已配对且整组判对时为 true（叠加 ✓）。
  final bool showCorrect;
  final ValueChanged<CardInfo> onAccept;

  @override
  Widget build(BuildContext context) {
    final hasPlaced = placed != null;
    return DragTarget<CardInfo>(
      // 只接受 label 相同的拖卡：放错不吸附，避免一次误放占满目标后无法纠正。
      onWillAcceptWithDetails: (details) =>
          !hasPlaced && details.data.label == dest.label,
      onAcceptWithDetails: (details) => onAccept(details.data),
      builder: (ctx, candidate, rejected) {
        return Stack(
          children: [
            Container(
              height: 230,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: candidate.isNotEmpty
                    ? const Color(0xFFFFF3E0)
                    : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: highlighted
                      ? const Color(0xFFFF9800)
                      : (candidate.isNotEmpty
                          ? const Color(0xFFFFB74D)
                          : const Color(0xFFBDBDBD)),
                  width: highlighted || candidate.isNotEmpty ? 4 : 2,
                ),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: hasPlaced
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CardImage(
                              url: placed!.url,
                              label: placed!.label,
                              size: 120),
                          const SizedBox(height: 6),
                          Text(placed!.label,
                              style: const TextStyle(fontSize: 18)),
                        ],
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          // 目标卡带图时显示目标图片，支持非阅读儿童做图图配对；
                          // 无图（旧数据）保持篮子图标 + 文字。
                          if (dest.url != null)
                            CardImage(
                                url: dest.url, label: dest.label, size: 100)
                          else
                            const Icon(Icons.shopping_basket,
                                size: 64, color: Color(0xFFBDBDBD)),
                          const SizedBox(height: 6),
                          Text(dest.label,
                              style: const TextStyle(
                                  fontSize: 18, color: Color(0xFF757575))),
                        ],
                      ),
              ),
            ),
            if (showCorrect)
              const Positioned.fill(
                child: VerdictBadge(kind: VerdictKind.correct),
              ),
          ],
        );
      },
    );
  }
}
```

文件其余部分（`_DragCard`、拖卡池等）保持不变。

- [x] **步骤 4：运行测试验证通过**

运行：`flutter test test/practice_feedback_test.dart test/drag_drop_template_test.dart test/practice_session_test.dart`

预期：全部 PASS。

- [x] **步骤 5：全量静态检查与回归**

运行：`flutter analyze`

预期：No issues found。

运行：`flutter test --concurrency=1`

预期：全部测试 PASS（串行规避既有 `progress_screen_test.dart:271` 默认并发偶发失败）。

- [x] **步骤 6：Commit**

```powershell
git add lib/features/training/templates/drag_drop/drag_drop_template.dart test/practice_feedback_test.dart
git commit -m "feat(practice): 拖一拖判定图标锚定到已配对目标区" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```
