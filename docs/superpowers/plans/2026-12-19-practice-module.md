# 独立练习模块 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 把「补练」升级为独立「练习」模块：7 个领域页签首页、选训练内容页（选词 + 三档模式）、AideKids 式会话顶栏（模式前缀题干 + 2/3/4 张切换 + 齿轮）、教学(初) 示范卡，仍不写训练记录。

**Architecture:** 纯函数 `buildPracticeRounds` 按「所选词 + 模式」生成回合（contentKey = wordId，泛化 / 教学固定 10 题，拖一拖 3 词分组）；页面分三层：`PracticeHomeScreen`（`/practice`）→ `PracticeSelectScreen`（`/practice/:domainId/:categoryId`）→ `PracticeSessionScreen`（`/practice/:domainId/:categoryId/session`，配置走 go_router `extra` 的 `PracticeStartConfig`）。引擎新增 `RoundEngineState.cardCount` 与 `RoundEngine.setCardCount` 重采样后续回合候选卡。

**Tech Stack:** Flutter 3.50 / Dart 3.14、Riverpod 3、go_router 18、`material_ui`、shared_preferences。

**Spec:** `docs/superpowers/specs/2026-12-19-practice-module-design.md`（执行前先读；本计划的接口名、文案与行为以它为准）。

## Global Constraints

- 在 `dev` 分支直接改：不建分支 / worktree，不 `git push`；每个任务结束做一次 commit，信息用 `feat(practice): …` 风格，末尾附 `Co-Authored-By: Claude Code <noreply@anthropic.com>`。
- 练习链路不 import `core/record/*`，不读写 `recordStoreProvider` / `todayProvider`，不写任何训练记录。
- 精确文案（逐字一致）：`请选择训练内容`、`练习`、`教学模式：选择某1个内容强化训练。　泛化模式：所选内容中随机训练。`、`泛化模式`、`教学模式(初)`、`教学模式(高)`、`全选`、`取消全选`、`开始`、`请选择一个哦！`、`最少选择两个哦！`、`可用词不足（至少 2 个）`、`这个类别暂时没有足够的词`、`内容准备中`、`泛化：`、`教学：`、`2张`/`3张`/`4张`、`第 x/N 题`、`练完啦！`、`再练一次`、`换内容`、`返回练习`、`去练习看看`。
- 精确行为：`practiceMaxRounds = 10`；`practiceDragGroupSize = 3`（余 1 并入上一组）；教学(初) 示范卡 `1500ms`；三档一律 `lightFeedback: true`（答对 900ms 自动下一题，不弹鼓励层）；每次进入选词页默认 泛化 + 全选 + 3 张，不跨会话持久化；`setCardCount` 当前题不动、只改后续回合、`AnswerType.region` 跳过。
- 不新增第三方依赖。中文注释。每个任务结束跑 `flutter analyze`（0 issue）与相关 `flutter test`；Task 7 跑全量测试与 `flutter build apk --debug`。
- 测试容器**不 override `recordStoreProvider`**（一旦误接记录层会直接抛 UnimplementedError）。
- 环境：`E:\flutter\bin` 等工具链见 README；PowerShell 为主。

## Review Focus

- **切换卡片数后答对进入下一题**：必须按新档位显示候选卡且正确卡唯一、当前题不被重采样（Task 6 测试 `setCardCount → 答案 → 第 2 题 2 张卡`）。
- **教学(初) 示范卡期间点击**：1.5s 内点原卡片位置不得提交答案 / 锁答案，1.5s 后正常出题（Task 6 测试 `示范卡期间点击不提交答案`）。
- **回选词页改选后再次开始**：必须按新选择 / 新模式的回合开跑，不能复用上次配置（Task 6 测试 `选内容页改选后开始 → 回合只含所选词`）。
- **停用词 / 失效配置的深链**：所选词含已停用词或数量不满足模式时，会话页回退选词页而不是用坏配置开跑（Task 6 测试 `失效配置回退选词页`）。
- **再练一次 / 退出后引擎计时器**：再练一次从第 1 题、0 错重新开始并沿用当前卡片数；退出会话停音（Task 6 测试 `再练一次` 与 `中途返回停引擎`）。

---

### Task 1: 引擎——会话内切换候选卡数

**Files:**
- Modify: `lib/content/models/training_session.dart`
- Modify: `lib/features/training/engine/round_engine_state.dart`
- Modify: `lib/features/training/engine/session_assembler.dart`
- Modify: `lib/features/training/engine/round_engine.dart`
- Test: `test/round_engine_test.dart`

**Interfaces:**
- Consumes: 现有 `RoundEngine.start/exitSession`、`SessionAssembler.assemble`、`TrainingConfig`、`TrainingSession`、`AnswerType.region`。
- Produces：
  - `TrainingSession copyWith({List<TrainingRound>? rounds})`
  - `TrainingConfig copyWith({int? cardCount})`
  - `static TrainingRound SessionAssembler.applyCardCount(TrainingRound round, int cardCount, math.Random random)`（原 `_applyCardCount` 公开，逻辑不变）
  - `RoundEngineState.cardCount`（`int`，默认 3，`copyWith` 支持）
  - `void RoundEngine.setCardCount(int cardCount)`

- [ ] **Step 1: 在 `test/round_engine_test.dart` 的 `main()` 末尾新增失败测试**

```dart
  group('RoundEngine.setCardCount', () {
    CourseRoundSet poolWith({required bool includeRegion}) => CourseRoundSet(
          courseId: 'p',
          categoryId: 'p',
          roundPool: [
            TrainingRound.fromJson(const {
              'templateKey': 'tapSelect',
              'contentKey': 'a',
              'questionString': '哪个是 a？',
              'questionCards': [
                {'label': 'a', 'isCorrect': true},
                {'label': 'b'},
                {'label': 'c'},
                {'label': 'd'},
              ],
              'answerString': 'a',
            }),
            if (includeRegion)
              TrainingRound.fromJson(const {
                'templateKey': 'dragDrop',
                'contentKey': 'a',
                'questionString': '拖一拖',
                'questionCards': [
                  {'label': 'a', 'isCorrect': true},
                  {'label': 'b', 'isCorrect': true},
                ],
                'destCards': [
                  {'label': 'a', 'isCorrect': true},
                  {'label': 'b', 'isCorrect': true},
                ],
                'answerType': 'region',
              }),
            TrainingRound.fromJson(const {
              'templateKey': 'tapSelect',
              'contentKey': 'a',
              'questionString': '哪个是 a？',
              'questionCards': [
                {'label': 'a', 'isCorrect': true},
                {'label': 'b'},
                {'label': 'c'},
                {'label': 'd'},
              ],
              'answerString': 'a',
            }),
          ],
        );

    test('setCardCount：更新 cardCount，只重采样后续回合，当前题不变', () async {
      final container = await makeContainer();
      addTearDown(container.dispose);
      final engine = container.read(roundEngineProvider.notifier);
      engine.start(
        pool: poolWith(includeRegion: false),
        config: const TrainingConfig(
          courseId: 'p',
          categoryId: 'p',
          mode: TrainingMode.teachEasy,
          selectedContents: ['a'],
          cardCount: 3,
        ),
        settingSaved: true,
        lightFeedback: true,
        toast: (_) {},
      );

      final before = container.read(roundEngineProvider);
      expect(before.cardCount, 3);
      expect(before.currentRound!.questionCards.length, 3);
      expect(before.session!.rounds[1].questionCards.length, 3);
      final current = before.currentRound;

      engine.setCardCount(2);

      final after = container.read(roundEngineProvider);
      expect(after.cardCount, 2);
      expect(after.roundIndex, 0);
      expect(identical(after.currentRound, current), isTrue);
      expect(after.currentRound!.questionCards.length, 3);
      for (final round in after.session!.rounds.skip(1)) {
        expect(round.questionCards.length, 2);
        expect(round.questionCards.where((c) => c.isCorrect).length, 1);
      }
    });

    test('setCardCount：区域判定（拖拽）回合保持原样', () async {
      final container = await makeContainer();
      addTearDown(container.dispose);
      final engine = container.read(roundEngineProvider.notifier);
      engine.start(
        pool: poolWith(includeRegion: true),
        config: const TrainingConfig(
          courseId: 'p',
          categoryId: 'p',
          mode: TrainingMode.teachEasy,
          selectedContents: ['a'],
          cardCount: 3,
        ),
        settingSaved: true,
        lightFeedback: true,
        toast: (_) {},
      );

      engine.setCardCount(4);

      final state = container.read(roundEngineProvider);
      expect(state.cardCount, 4);
      expect(state.session!.rounds[1].questionCards.length, 2);
      expect(state.session!.rounds[1].destCards.length, 2);
      expect(state.session!.rounds[2].questionCards.length, 4);
    });
  });
```

- [ ] **Step 2: 运行测试确认失败**

Run: `flutter test test/round_engine_test.dart`
Expected: 编译失败（`cardCount` / `setCardCount` 未定义）。

- [ ] **Step 3: 实现**

1. `lib/content/models/training_session.dart` 加 `copyWith`：

```dart
  TrainingSession copyWith({List<TrainingRound>? rounds}) => TrainingSession(
        courseId: courseId,
        categoryId: categoryId,
        mode: mode,
        rounds: rounds ?? this.rounds,
      );
```

2. `lib/features/training/engine/session_assembler.dart`：
   - `TrainingConfig` 末尾加：

```dart
  TrainingConfig copyWith({int? cardCount}) => TrainingConfig(
        courseId: courseId,
        categoryId: categoryId,
        mode: mode,
        selectedContents: selectedContents,
        cardCount: cardCount ?? this.cardCount,
      );
```

   - 把 `static TrainingRound _applyCardCount(` 改名为公开的 `static TrainingRound applyCardCount(`，`assemble` 内调用处同步改名；其余逻辑不变。

3. `lib/features/training/engine/round_engine_state.dart`：
   - 构造函数加 `this.cardCount = 3,`，加字段 `final int cardCount;`（注释：当前候选卡档位 2/3/4）。
   - `copyWith` 加参数 `int? cardCount,` 并传 `cardCount: cardCount ?? this.cardCount`。

4. `lib/features/training/engine/round_engine.dart`：
   - `_beginSession()` 的 `state = state.copyWith(...)` 增加 `cardCount: config.cardCount,`。
   - 新增方法（需 import `../../../content/models/answer_type.dart` 与 `../../../content/models/training_round.dart`）：

```dart
  /// 会话内切换候选卡数（2/3/4 张）：当前题不变，从下一题起重采样。
  ///
  /// 后续回合按 templateKey + contentKey 在回合池里找源回合（同键回合的
  /// questionCards 语义等价，取第一个即可）；区域判定（拖拽）回合不动。
  void setCardCount(int cardCount) {
    if (_disposed) return;
    final pool = _pool;
    final config = _config;
    final session = state.session;
    if (pool == null || config == null || session == null) return;
    if (state.cardCount == cardCount) return;
    _config = config.copyWith(cardCount: cardCount);
    final rounds = [...session.rounds];
    for (var i = state.roundIndex + 1; i < rounds.length; i++) {
      final round = rounds[i];
      if (round.answerType == AnswerType.region) continue;
      TrainingRound? source;
      for (final candidate in pool.roundPool) {
        if (candidate.templateKey == round.templateKey &&
            candidate.contentKey == round.contentKey) {
          source = candidate;
          break;
        }
      }
      if (source == null) continue;
      rounds[i] = SessionAssembler.applyCardCount(source, cardCount, _rng);
    }
    state = state.copyWith(
      cardCount: cardCount,
      session: session.copyWith(rounds: rounds),
    );
  }
```

- [ ] **Step 4: 运行测试确认通过**

Run: `flutter test test/round_engine_test.dart`（全绿）；再 `flutter analyze`（0 issue）。
Expected: PASS。

- [ ] **Step 5: Commit**

```bash
git add lib/content/models/training_session.dart lib/features/training/engine/round_engine_state.dart lib/features/training/engine/session_assembler.dart lib/features/training/engine/round_engine.dart test/round_engine_test.dart
git commit -m "feat(practice): 引擎支持会话内切换候选卡数

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 2: 领域模型、模板能力与认一认题干开关

**Files:**
- Create: `lib/features/practice/practice_domain.dart`
- Modify: `lib/features/practice/practice_template.dart`
- Modify: `lib/features/training/templates/say_word/say_word_template.dart`
- Create: `test/practice_domain_test.dart`
- Modify: `test/say_word_template_test.dart`

**Interfaces:**
- Produces：
  - `enum PracticeDomain { cognitive(1,'认知训练',tapSelect,school), logic(2,'逻辑思维',dragDrop,extension), expressive(3,'表达性语言',sayWord,record_voice_over), social(4,'社交语言',null,groups), math(5,'数学思维',null,calculate), auditory(6,'听觉训练',listenTap,hearing), fineMotor(7,'精细动作',null,pan_tool) }`；字段 `id/title/template/icon`；`bool get hasContent`；`static PracticeDomain? byId(int id)`；`static PracticeDomain fromId(int? id)`（非法/缺省 → cognitive）。
  - `PracticeTemplate.supportsCardCount`（仅 `tapSelect` / `listenTap` 为 true）。
  - `SayWordTemplate({VoidCallback? onHint, bool showQuestion = true})`。

- [ ] **Step 1: 写失败测试**

`test/practice_domain_test.dart`（新文件）：

```dart
import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/features/practice/practice_domain.dart';
import 'package:ai4asd/features/practice/practice_template.dart';

void main() {
  test('7 个领域：编号、名称、练法映射', () {
    expect(PracticeDomain.values.map((d) => d.id).toList(), [1, 2, 3, 4, 5, 6, 7]);
    expect(PracticeDomain.values.map((d) => d.title).toList(), [
      '认知训练', '逻辑思维', '表达性语言', '社交语言', '数学思维', '听觉训练', '精细动作',
    ]);
    expect(PracticeDomain.cognitive.template, PracticeTemplate.tapSelect);
    expect(PracticeDomain.logic.template, PracticeTemplate.dragDrop);
    expect(PracticeDomain.expressive.template, PracticeTemplate.sayWord);
    expect(PracticeDomain.auditory.template, PracticeTemplate.listenTap);
    expect(PracticeDomain.social.template, isNull);
    expect(PracticeDomain.math.template, isNull);
    expect(PracticeDomain.fineMotor.template, isNull);
    expect(PracticeDomain.cognitive.hasContent, isTrue);
    expect(PracticeDomain.social.hasContent, isFalse);
  });

  test('fromId / byId：缺省与非法回退认知训练', () {
    expect(PracticeDomain.byId(6), PracticeDomain.auditory);
    expect(PracticeDomain.byId(99), isNull);
    expect(PracticeDomain.fromId(6), PracticeDomain.auditory);
    expect(PracticeDomain.fromId(null), PracticeDomain.cognitive);
    expect(PracticeDomain.fromId(99), PracticeDomain.cognitive);
  });

  test('PracticeTemplate.supportsCardCount：仅找一找与听一听', () {
    expect(PracticeTemplate.tapSelect.supportsCardCount, isTrue);
    expect(PracticeTemplate.listenTap.supportsCardCount, isTrue);
    expect(PracticeTemplate.sayWord.supportsCardCount, isFalse);
    expect(PracticeTemplate.dragDrop.supportsCardCount, isFalse);
  });
}
```

`test/say_word_template_test.dart`：`_pump` 加可选参数 `bool showQuestion = true` 并传 `SayWordTemplate(onHint: onHint, showQuestion: showQuestion)`；新增用例：

```dart
  testWidgets('showQuestion: false 隐藏题干，判定条仍在', (tester) async {
    final engine = _FakeEngine();
    await _pump(tester, engine, showQuestion: false);

    expect(find.text('这是什么？'), findsNothing);
    expect(find.text('说对了'), findsOneWidget);
  });
```

- [ ] **Step 2: 运行测试确认失败**

Run: `flutter test test/practice_domain_test.dart test/say_word_template_test.dart`
Expected: 编译失败（`PracticeDomain` 不存在、`showQuestion` 未定义）。

- [ ] **Step 3: 实现**

1. `lib/features/practice/practice_domain.dart`（新文件，按 Interfaces 中的枚举；顶部 `import 'package:material_ui/material_ui.dart';` 与 `import 'practice_template.dart';`）。`byId` 线性查找返回 `PracticeDomain?`；`fromId(int? id) => byId(id ?? -1) ?? cognitive;`。

2. `lib/features/practice/practice_template.dart`：在 `PracticeTemplate` 枚举内加：

```dart
  /// 会话顶栏是否显示「2张 / 3张 / 4张」候选卡数切换。
  bool get supportsCardCount =>
      this == PracticeTemplate.tapSelect || this == PracticeTemplate.listenTap;
```

3. `lib/features/training/templates/say_word/say_word_template.dart`：
   - `SayWordTemplate` 加 `this.showQuestion = true` 构造参数与 `final bool showQuestion;`，`build` 里传给 `_SayWordView`。
   - `_SayWordView` 加同名字段（默认 true）；`build` 中把 `Text(round.questionString, …)` 用 `if (widget.showQuestion)` 包住（前面的 `SizedBox(height: 8)` 保留）。

- [ ] **Step 4: 运行测试确认通过**

Run: `flutter test test/practice_domain_test.dart test/say_word_template_test.dart` + `flutter analyze`。
Expected: PASS、0 issue。

- [ ] **Step 5: Commit**

```bash
git add lib/features/practice/practice_domain.dart lib/features/practice/practice_template.dart lib/features/training/templates/say_word/say_word_template.dart test/practice_domain_test.dart test/say_word_template_test.dart
git commit -m "feat(practice): 新增练习领域模型与模板能力

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 3: 回合生成重写 + 移除旧补练页面

**Files:**
- Rewrite: `lib/features/practice/practice_rounds.dart`
- Rewrite: `test/practice_rounds_test.dart`
- Modify: `lib/features/practice/practice_template.dart`（删 `practiceChangeTemplateResult`）
- Modify: `lib/app/router.dart`（移除旧 `/practice` 两条路由、相关 import 与注释行）
- Delete: `lib/features/practice/practice_screen.dart`、`lib/features/practice/practice_session_screen.dart`、`lib/features/practice/practice_scaffold.dart`
- Delete: `test/practice_screen_test.dart`、`test/practice_session_test.dart`、`test/practice_feedback_test.dart`

**Interfaces:**
- Produces：

```dart
const int practiceMaxRounds = 10;
const int practiceDragGroupSize = 3;
const String practiceDragQuestion = '把图片拖到一样的位置';
List<Word> practiceUsableWords(WordCategory category);

CourseRoundSet buildPracticeRounds({
  required WordCategory category,
  required PracticeTemplate template,
  required List<String> selectedWordIds,
  required TrainingMode mode,
  int cardCount = 3,
  math.Random? rng,
});
```

- [ ] **Step 1: 重写 `test/practice_rounds_test.dart`（失败测试）**

去掉旧文件，按下面要点写完整用例（沿用 `categoryOf(int n)` 夹具：`wordId: 'food_$i'`、`name: '词$i'`、`image: 'assets/content/cards/food_$i.png'`、`audio: 'assets/audio/words/food_$i.mp3'`）：

1. `泛化 tapSelect：10 回合、contentKey=wordId、候选为全部启用词`——selected 4 词 + `mode: TrainingMode.general` + `rng: Random(7)`：`roundPool.length == practiceMaxRounds`（10）；`contentKey` 集合 == 4 个 wordId；每回合 `questionCards.length == 4`、恰 1 张 `isCorrect` 且 label 等于该 contentKey 对应词的 name；`questionAudios == [word.audio]`、`questionString == '哪个是${word.name}？'`。
2. `泛化 listenTap：questionString 为空、题干音为词音`（同上，template listenTap，selected 4 词）。
3. `泛化所选 2 词：10 回合都在 2 词之间`（`selectedWordIds: ['food_0','food_2']`，`roundPool.length == 10`，`contentKey` 集合 == `{'food_0','food_2'}`）。
4. `泛化所选 ≥10 词：取洗牌后 10 个不同词`（`categoryOf(12)` 全选，template sayWord：`length == 10`，contentKey 去重后 10 个）。
5. `教学(初)/教学(高)：所选词 × 10 回合、固定顺序、干扰项来自全类别`（`for (final mode in [TrainingMode.teachEasy, TrainingMode.teachHard])`，`selectedWordIds: ['food_2']`，tapSelect：10 回合全 `contentKey == 'food_2'`、`answerString == '词2'`、`questionCards.length == 4`）。
6. `sayWord：单卡、问句音与 extra 保留`（teachEasy 选 `food_0`：`templateKey == 'sayWord'`、`questionString == '这是什么？'`、`questionAudios == [AudioAssets.questionWhatIsThis]`、单卡 isCorrect + url、`extra['wordId'] == 'food_0'`、`extra['wordAudio'] == 'assets/audio/words/food_0.mp3'`）。
7. `停用词过滤：不进候选卡也不出题`（4 词里 `food_0` disabled，selected `food_0/food_1/food_2` 泛化 tapSelect：contentKey 集合 `{'food_1','food_2'}`，候选卡无 `词0`、length == 3）。
8. `dragDrop：N=2/3/8/9/10 分组 2 / 3 / [3,3,2] / [3,3,3] / [3,3,4]`（全选 + 泛化 + `rng: Random(N)`；每组：`answerType == AnswerType.region`、`destCards.length == questionCards.length`、`questionCards`/`destCards` label 集合一致且唯一、均 `isCorrect && url != null`、`contentKey` ∈ 该组词 wordId 集合）。
9. `dragDrop：拖卡顺序与目标卡顺序独立`（N=9 至少一回合顺序不同——沿用旧用例断言）。
10. `dragDrop 教学：单字 1 回合 1 对`（`selectedWordIds: ['food_1']` teachEasy：1 回合、1 拖卡 1 目标、`contentKey == 'food_1'`）。
11. `防御：空选择 / 泛化 1 词 / 教学 2 词 / cardCount<2 → 空池；拖拽不校验 cardCount`。
12. `固定种子：两次调用结果一致`（`order(42)==order(42)`、`order(43)!=order(42)`，比 `contentKey` 序列）。

- [ ] **Step 2: 运行测试确认失败**

Run: `flutter test test/practice_rounds_test.dart`
Expected: 编译失败（签名不匹配）。

- [ ] **Step 3: 重写 `lib/features/practice/practice_rounds.dart`**

```dart
import 'dart:math' as math;

import '../../content/models/course_round_set.dart';
import '../../content/models/training_mode.dart';
import '../../content/models/training_round.dart';
import '../../content/models/word.dart';
import '../../core/audio/audio_assets.dart';
import 'practice_template.dart';

/// 泛化 / 教学的会话题数（认一认 / 听一听 / 找一找）。
const int practiceMaxRounds = 10;

/// 拖一拖每回合卡数（固定 3 词一组，余 1 并入上一组）。
const int practiceDragGroupSize = 3;

/// 拖拽回合题干（图图配对，不要求识字）。
const String practiceDragQuestion = '把图片拖到一样的位置';

/// 类别内可用词（已应用停用词覆盖后 `!disabled` 的词）。
List<Word> practiceUsableWords(WordCategory category) =>
    category.words.where((w) => !w.disabled).toList();

/// 词库 + 类别 + 所选词 + 模式 → 回合池（规格 §6）。
///
/// - 回合 `contentKey = word.wordId`（教学 / 泛化过滤键）；
/// - 认一认 / 听一听 / 找一找：泛化 = 所选词洗牌循环取满 10 题，教学 = 所选词 × 10；
/// - 拖一拖：3 词一组（余 1 并入上一组），contentKey = 组首词 wordId；
/// - 防御不满足（空选择 / 泛化 <2 / 教学 ≠1 / 非拖拽 cardCount < 2）返回空池。
CourseRoundSet buildPracticeRounds({
  required WordCategory category,
  required PracticeTemplate template,
  required List<String> selectedWordIds,
  required TrainingMode mode,
  int cardCount = 3,
  math.Random? rng,
}) {
  final random = rng ?? math.Random();
  final usable = practiceUsableWords(category);
  final selectedSet = selectedWordIds.toSet();
  final words = [for (final w in usable) if (selectedSet.contains(w.wordId)) w];
  final courseId = 'practice-${category.categoryId}-${template.id}';
  CourseRoundSet empty() => CourseRoundSet(
        courseId: courseId,
        categoryId: category.categoryId,
        roundPool: const [],
      );

  if (words.isEmpty) return empty();
  if (mode == TrainingMode.general) {
    if (words.length < 2) return empty();
  } else if (words.length != 1) {
    return empty();
  }
  if (template != PracticeTemplate.dragDrop && cardCount < 2) return empty();

  if (template == PracticeTemplate.dragDrop) {
    final ordered = mode == TrainingMode.general ? ([...words]..shuffle(random)) : words;
    return CourseRoundSet(
      courseId: courseId,
      categoryId: category.categoryId,
      roundPool: _dragDropRounds(ordered, random),
    );
  }

  final List<Word> sequence;
  if (mode == TrainingMode.general) {
    final shuffled = [...words]..shuffle(random);
    sequence = [
      for (var i = 0; i < practiceMaxRounds; i++) shuffled[i % shuffled.length],
    ];
  } else {
    sequence = List<Word>.filled(practiceMaxRounds, words.single);
  }
  return CourseRoundSet(
    courseId: courseId,
    categoryId: category.categoryId,
    roundPool: [
      for (final word in sequence)
        template == PracticeTemplate.sayWord
            ? _sayWordRound(word)
            : _choiceRound(template, word, usable),
    ],
  );
}

TrainingRound _sayWordRound(Word word) => TrainingRound.fromJson({
      'templateKey': PracticeTemplate.sayWord.id,
      'contentKey': word.wordId,
      'questionString': '这是什么？',
      'questionAudio': AudioAssets.questionWhatIsThis,
      'questionCards': [
        {'label': word.name, 'url': word.image, 'isCorrect': true},
      ],
      'answerString': word.name,
      'answerType': 'stringEqual',
      'wordId': word.wordId,
      'wordAudio': word.audio,
    });

TrainingRound _choiceRound(PracticeTemplate template, Word word, List<Word> usable) =>
    TrainingRound.fromJson({
      'templateKey': template.id,
      'contentKey': word.wordId,
      'questionString':
          template == PracticeTemplate.tapSelect ? '哪个是${word.name}？' : '',
      'questionAudio': word.audio,
      'questionCards': [
        for (final candidate in usable)
          {
            'label': candidate.name,
            'url': candidate.image,
            'isCorrect': candidate.wordId == word.wordId,
          },
      ],
      'answerString': word.name,
      'answerType': 'stringEqual',
    });

List<TrainingRound> _dragDropRounds(List<Word> words, math.Random random) {
  final groups = <List<Word>>[];
  for (var i = 0; i < words.length; i += practiceDragGroupSize) {
    groups.add(words.sublist(i, math.min(i + practiceDragGroupSize, words.length)));
  }
  if (groups.length >= 2 && groups.last.length == 1) {
    final last = groups.removeLast();
    groups.last.addAll(last);
  }
  return [
    for (final group in groups)
      TrainingRound.fromJson({
        'templateKey': PracticeTemplate.dragDrop.id,
        'contentKey': group.first.wordId,
        'questionString': practiceDragQuestion,
        'questionCards': [
          for (final word in ([...group]..shuffle(random)))
            {'label': word.name, 'url': word.image, 'isCorrect': true},
        ],
        'destCards': [
          for (final word in group)
            {'label': word.name, 'url': word.image, 'isCorrect': true},
        ],
        'answerType': 'region',
      }),
  ];
}
```

- [ ] **Step 4: 删除旧补练页面与旧测试、清理引用**

- 删除文件：`lib/features/practice/practice_screen.dart`、`lib/features/practice/practice_session_screen.dart`、`lib/features/practice/practice_scaffold.dart`、`test/practice_screen_test.dart`、`test/practice_session_test.dart`、`test/practice_feedback_test.dart`。
- `lib/features/practice/practice_template.dart`：删除顶部 `practiceChangeTemplateResult` 常量及其注释。
- `lib/app/router.dart`：删除 `practice_screen.dart` / `practice_session_screen.dart` import；删除两条 `/practice` `GoRoute`；删除 doc 注释里的 `/practice` 两行（Task 4–6 会用新路由补回）。

- [ ] **Step 5: 运行测试确认通过**

Run: `flutter test test/practice_rounds_test.dart test/practice_domain_test.dart` → PASS；`flutter analyze` → 0 issue；`flutter test`（全量）→ 全绿（旧补练测试已删）。

- [ ] **Step 6: Commit**

```bash
git add -A lib/features/practice lib/app/router.dart test/practice_rounds_test.dart test/practice_screen_test.dart test/practice_session_test.dart test/practice_feedback_test.dart
git commit -m "refactor(practice): 重写练习回合生成并移除旧补练页面

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 4: 练习首页 + `/practice` 路由 + 今日入口

**Files:**
- Create: `lib/features/practice/practice_home_screen.dart`
- Modify: `lib/app/router.dart`
- Modify: `lib/features/today/today_screen.dart`（tooltip / key）
- Modify: `lib/features/today/today_complete_view.dart`（「去练习看看」）
- Create: `test/practice_home_test.dart`

**Interfaces:**
- Consumes: `PracticeDomain`（Task 2）、`practiceUsableWords` / `PracticeTemplate.minWords`（Task 2/3）、`wordBankProvider` / `applyDisabled`。
- Produces：
  - `PracticeHomeScreen({Key? key, int? initialDomainId})`
  - 路由 `/practice`（`?domain=` 解析为 `initialDomainId`）
  - 关键 Key：`practice-domain-tab-<1..7>`、`practice-domain-number`、`practice-domain-name`、`today-practice-entry`

**首页结构（按规格 §5.2 实现）：**
- `Scaffold(appBar: AppBar(leading: BackButton(onPressed: _back), title: Text('练习')))`；`_back`: `canPop ? pop() : go('/')`。
- 正文 `Column`：`Expanded(_DomainBody)` + `_DomainTabs(height 64)`。
- `_DomainBody`：`Padding(fromLTRB(12, 0, 20, 12))` → `Row`[`_DomainMarker`(宽 48，圆 34 红圆 `Color(0xFFE5534B)` 内放编号 + 竖排领域名（`domain.title.split('')` 逐字 `Text` 放进圆角容器，外包 `Flexible`+`FittedBox(scaleDown)`）)，`SizedBox(8)`，`Expanded(domain.hasContent ? _CategoryGrid : _EmptyDomain)`]。
- `_CategoryGrid`：从原 `practice_screen.dart` 的 `_CategoryGrid` / `_CategoryCard` 搬来，去掉副标题与网格外层 padding（水平 padding 已在外层）；保留：`columns = width >= 700 ? 4 : 2`；`cellW = (width - 12 * (columns - 1)) / columns`；4 列且类别 ≤ 8 时 `fitH = (height - 4 - 12) / 2`，`fitH ∈ [140, cellW * 1.1]` 用 `fitCellH` 并 `NeverScrollableScrollPhysics`；`GridView.builder(padding: EdgeInsets.only(bottom: 4), mainAxisSpacing/crossAxisSpacing 12, mainAxisExtent: fitCellH, childAspectRatio: 1)`；卡片样式（`Card` 暖白 `0xFFFFFDF9`、圆角 18、`margin: zero`，启用色；可用词 < 2 置灰 `0xFFEEEEEE`、名称 `0xFF9E9E9E`；封面 `CardImage` 首个启用词图，无则 `Icons.image`；名称 19 粗体、`N 个词` 13 号 `0xFF8D6E63`；`coverSize = (min(cellW, cardH) * 0.55).floor().clamp(56, 140)`）。
- `_EmptyDomain`：`Icon(domain.icon, size 56, 0xFFBDBDBD)` + `Text('内容准备中')` + `Text('这一类的词卡和词音还在准备中')`。
- `_DomainTabs`：`Container(height: 64, color: 0xFFFBEED4, 上边框 0xFFE6D3A8)` 内 `Row` 7 个 `Expanded` `InkWell(key: ValueKey('practice-domain-tab-${domain.id}'), onTap: () => onSelect(domain.id))`；每项 Column [`Icon(domain.icon, size 22)`（选中 `0xFFB45309` / 未选 `0xFF8D6E63`），`FittedBox(scaleDown, child: Text(domain.title, maxLines: 1, fontSize 11, bold))`]；选中项背景 `0xFFFFE7B8`。
- 状态：`late int _domainId`（initState 里 `PracticeDomain.fromId(widget.initialDomainId).id`）；点页签 `setState(() => _domainId = id)`。
- 加载 / 错误态与停用词逻辑照搬旧 `practice_screen.dart`（`_disabledIds()` 读 `StorageKeys.wordsDisabled`；错误显示「词库加载失败：$e」+「重试」`ref.invalidate(wordBankProvider)`；`_onCategoryTap` 可用词 < 2 → `AppToast.show(context, '可用词不足（至少 2 个）')`，否则 `context.push('/practice/$_domainId/${category.categoryId}')`）。

**路由（`lib/app/router.dart`）** 加回并更新注释：

```dart
    // 练习：7 个领域页签首页 → 选内容 → 会话（规格 2026-12-19）。
    GoRoute(
      path: '/practice',
      builder: (ctx, state) => PracticeHomeScreen(
        initialDomainId: int.tryParse(state.uri.queryParameters['domain'] ?? ''),
      ),
    ),
```
（doc 注释加 `/practice  练习首页（?domain=1..7）`；`import '../features/practice/practice_home_screen.dart';`）

**今日入口**：`today_screen.dart` 的该 `IconButton` 改为 `key: const ValueKey('today-practice-entry')`、`tooltip: '练习'`（图标保持 `Icons.grid_view`）；`today_complete_view.dart` 的 `'去补练看看'` → `'去练习看看'`。

- [ ] **Step 1: 写 `test/practice_home_test.dart`（失败测试）**

辅助 `_pumpHome(tester, {location = '/practice', prefsValues, repository})` 照旧 `practice_screen_test` 的 `_pumpPractice`（SharedPreferences mock + `PrefsService` + `ProviderContainer(overrides: sharedPrefs, wordBankRepository, audio SilentAudioService)` + `appRouter.go(location)` + `MaterialApp.router(routerConfig: appRouter)` + `pumpAndSettle`）；`_wideViewport` 1280×800、`_landscapeTabletViewport` 845×480。

用例：

1. `默认 1 认知训练：7 个页签 + 8 类类别卡`：
   - 7 个 `ValueKey('practice-domain-tab-<id>')` 存在；8 个类别名 `find.text(name)` 各 1；`find.text('4 个词') ×2`、`find.text('2 个词') ×6`；
   - `find.descendant(of: byKey('practice-domain-number'), matching: find.text('1'))` 1 个；`-domain-name` 内有 `认`/`知`/`训`/`练` 四个 `Text`。
2. `点页签切换领域：竖排名/编号与内容变化`：tap `tab-2` → number 内 `2`、name 内 `逻`、仍有 `食物`；tap `tab-4` → number `4`、`find.text('内容准备中')` 1、`find.text('食物')` 0；tap `tab-6` → `内容准备中` 0、`食物` 1。
3. `?domain=6 初始选中听觉训练`；`非法 domain 回退认知训练`（`/practice?domain=abc` 与 `/practice?domain=99` → number `1`）。
4. `封面取首个启用词图片`（`CardImage.url == 'assets/content/cards/food_0.png'`）。
5. `首个词停用后封面顺延到下一个启用词`（`words.disabled: ['food_0']` → `food_1.png` 有、`food_0.png` 无、`3 个词` 1 个）。
6. `全部词停用：0 个词 + 图标占位`（`0 个词` 1、`Icons.image` 1）。
7. `可用词 < 2：点击 toast 提示且不跳转`（`words.disabled: ['food_1','food_2','food_3']`；tap `食物`、pump → `find.text('可用词不足（至少 2 个）')` 1；`find.text('请选择训练内容')` 0；`pump(2s)` 清 toast）。
8. `845×480 横屏：4 列 × 2 行铺满不滚动`：无异常；`Card` 8 个且 rect 都在 480 内；首行 4 类 y 相同、次行 4 类 y 相同且更下；`GridView.physics is NeverScrollableScrollPhysics`。
9. `窄屏 320×640 + 字体 1.5：不溢出`（`takeException() == null`，7 个页签 key 都在，`食物` 可见）；`700×420 + 字体 1.5：不溢出`；`360×640：可滚动不溢出`。
10. `卡片视觉规格`（沿用旧断言：暖白 `0xFFFFFDF9`、圆角 18、`margin == zero`）。
11. `今日页 tooltip「练习」进入练习首页`：照旧 `_pumpFromToday` 的 override（+ `recordStoreProvider: InMemoryRecordStore()`、`evalStoreProvider: InMemoryEvalStore()`、`nowProvider`) → `appRouter.go('/')` → `tap(find.byTooltip('练习'))` → `pumpAndSettle` → `find.byKey(ValueKey('practice-domain-tab-1'))` 1 个。

- [ ] **Step 2: 运行确认失败**

Run: `flutter test test/practice_home_test.dart`
Expected: 编译失败（`PracticeHomeScreen` 不存在 / 路由未注册）。

- [ ] **Step 3: 按「首页结构」「路由」「今日入口」实现**（上面已给出全部结构与值）。

- [ ] **Step 4: 运行确认通过**

Run: `flutter test test/practice_home_test.dart` + `flutter analyze`。
Expected: PASS、0 issue。

- [ ] **Step 5: Commit**

```bash
git add lib/features/practice/practice_home_screen.dart lib/app/router.dart lib/features/today/today_screen.dart lib/features/today/today_complete_view.dart test/practice_home_test.dart
git commit -m "feat(practice): 新增练习首页与领域页签

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 5: 选训练内容页 + `/practice/:domainId/:categoryId` 路由

**Files:**
- Create: `lib/features/practice/practice_select_screen.dart`
- Modify: `lib/app/router.dart`
- Create: `test/practice_select_test.dart`

**Interfaces:**
- Consumes: `PracticeDomain.byId`、`practiceUsableWords`、`PracticeTemplate.minWords`、`AppToast`、`wordBankProvider`。
- Produces：
  - `class PracticeStartConfig { const PracticeStartConfig({required int domainId, required String categoryId, required List<String> wordIds, required TrainingMode mode, int cardCount = 3}); }`（`@immutable`）
  - `PracticeSelectScreen({Key? key, required int domainId, required String categoryId})`
  - 路由 `/practice/:domainId/:categoryId`
  - 关键 Key：`select-word-<wordId>`、`select-mode-general`、`select-mode-teachEasy`、`select-mode-teachHard`、`select-all`、`select-none`、`select-start`

**页面实现要点（规格 §5.3）：**
- `domain = PracticeDomain.byId(widget.domainId)`；`domain == null || !domain.hasContent` → `_deferGo('/practice')` 并返回 `SizedBox.shrink()`（`_deferGo` 用 `addPostFrameCallback` + 一次性的 `_redirectScheduled` 守卫）。
- AppBar：`title: Text('请选择训练内容')`，`leading: BackButton(onPressed: _back)`（`canPop ? pop() : go('/practice')`）。
- `wordBankProvider` loading/error（错时「词库加载失败：$e」+ 重试）。
- data：`bank = applyDisabled(rawBank, _disabledIds())`；按 `categoryId` 找类别；`usable = practiceUsableWords(category)`；`category == null || usable.length < PracticeTemplate.minWords` → 居中 `这个类别暂时没有足够的词` + `OutlinedButton('返回', onPressed: _back)`。
- 首次 data：`_initialized = true; _selected = {for (final w in usable) w.wordId};`；每次 build 先 `_selected.removeWhere((id) => !usableIds.contains(id))`。
- 状态：`TrainingMode _mode = TrainingMode.general; Set<String> _selected = {};`
- 词卡 `_WordChip(key: ValueKey('select-word-${word.wordId}'))`：圆角胶囊 `InkWell(onTap)`，选中底色 `0xFFF07167` 白字 + `Icon(Icons.check, size 20, white)`；未选底色 `0xFFF7E3E1` 深棕字；字号 18。
- 词卡区：`Expanded(SingleChildScrollView(padding: EdgeInsets.fromLTRB(24, 12, 24, 8), child: Wrap(spacing: 12, runSpacing: 12)))`。
- 说明行：`Text('教学模式：选择某1个内容强化训练。　泛化模式：所选内容中随机训练。')`。
- 底部操作区（`Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center)`）：
  - `_ModeOption(key: ValueKey('select-mode-general'), label: '泛化模式')`
  - `_ModeOption(key: ValueKey('select-mode-teachEasy'), label: '教学模式(初)')`
  - `_ModeOption(key: ValueKey('select-mode-teachHard'), label: '教学模式(高)')`
  - `OutlinedButton(key: ValueKey('select-all'), onPressed: _mode == TrainingMode.general ? _selectAll : null, child: Text('全选'))`
  - `OutlinedButton(key: ValueKey('select-none'), onPressed: _clearAll, child: Text('取消全选'))`
  - `FilledButton(key: ValueKey('select-start'), onPressed: () => _start(usable), child: Text('开始'))`
  - `_ModeOption`：`InkWell(onTap)` → Row[20×20 圆形（选中填充 `0xFF49A7FD`、边框 `0xFF2F80ED`；未选白底灰边）、`Text(label)`]。
- 交互：
  - `_toggleWord(wordId, usable)`：泛化 → 选中集合 add/remove 切换；教学 → `_selected = {wordId}`。
  - `_setMode(mode, usable)`：`_mode = mode`；若 `mode != general && _selected.length > 1` → 保留 `usable.firstWhere((w) => _selected.contains(w.wordId)).wordId` 单个。
  - `_selectAll(usable)`: `_selected = {for (final w in usable) w.wordId}`。
  - `_clearAll()`: `_selected = {}`。
  - `_start(usable)`：泛化且 `< 2` → `AppToast.show(context, '最少选择两个哦！')` 并返回；教学且 `!= 1` → `AppToast.show(context, '请选择一个哦！')` 并返回；否则 `context.push('/practice/${widget.domainId}/${widget.categoryId}/session', extra: PracticeStartConfig(domainId: widget.domainId, categoryId: widget.categoryId, wordIds: [for (final w in usable) if (_selected.contains(w.wordId)) w.wordId], mode: _mode, cardCount: 3))`。
- 路由（`router.dart`）：在 session 路由之前加：

```dart
    GoRoute(
      path: '/practice/:domainId/:categoryId',
      builder: (ctx, state) => PracticeSelectScreen(
        domainId: int.tryParse(state.pathParameters['domainId'] ?? '') ?? 0,
        categoryId: state.pathParameters['categoryId'] ?? '',
      ),
    ),
```
（import `practice_select_screen.dart`；注释补 `/practice/:domainId/:categoryId  选训练内容`）

- [ ] **Step 1: 写 `test/practice_select_test.dart`（失败测试）**

辅助 `_pump(tester, {location = '/practice/1/food', prefsValues, repository})` 同 Task 4 的 `_pumpHome`；需要额外的 `ProviderContainer` 返回（测试断言状态）。所有出现 toast 的用例结尾 `await tester.pump(const Duration(seconds: 2));` 清 `AppToast` 计时器。

用例：

1. `初始：默认泛化 + 全选 + 说明文案 + 按钮`：`find.text('请选择训练内容')` 1；`泛化模式`/`教学模式(初)`/`教学模式(高)` 各 1；`find.textContaining('教学模式：选择某1个内容强化训练')` 1；4 个词 `饼干/酸奶/面条/米饭` 各 1；4 个 `select-word-food_i` 内都有 `Icons.check`。
2. `点词卡切换选中`：tap `select-word-food_1` → 该卡内无 check；再 tap → 有 check。
3. `取消全选 / 全选`：tap `select-none` → 4 个词卡内 check 全无；tap `select-all` → 又有 4 个。
4. `切教学模式(初)：自动只留第一个词；点另一词单选替换；全选禁用`：
   - tap `select-mode-teachEasy` → 仅 `select-word-food_0` 有 check；
   - `tester.widget<OutlinedButton>(find.byKey(ValueKey('select-all'))).onPressed == null`；tap 它无变化；
   - tap `select-word-food_1` → 仅 `food_1` 有 check；
   - tap `select-mode-general` → `food_1` 仍选中、其余未选（保留当前选择）。
5. `开始校验（泛化 <2）`：tap `select-none`、tap `select-start`、pump → `find.text('最少选择两个哦！')` 1；仍停留在选内容页（`find.text('请选择训练内容')` 1；**不检查导航**，会话路由由 Task 6 注册）。
6. `开始校验（教学 0）`：tap `select-mode-teachEasy`（当前选 1 个）→ tap `select-none` → tap `select-start` → `find.text('请选择一个哦！')` 1。
7. `异常：非法/空领域回退首页`：`/practice/99/food` → `pumpAndSettle` 后 `find.byKey(ValueKey('practice-domain-tab-1'))` 1；`/practice/4/food` 同样回退。
8. `异常：类别不存在或可用词 <2`：`/practice/1/unknown` → `find.text('这个类别暂时没有足够的词')` 1 + `返回` 按钮；`/practice/1/food` + `words.disabled: ['food_1','food_2','food_3']` → 同样提示。
9. `从首页点类别进入选内容页`：`location: '/practice'` → tap `find.text('食物')` → `pumpAndSettle` → `find.text('请选择训练内容')` 1 且 `select-word-food_0` 存在；`location: '/practice?domain=2'` → tap `食物` → 同样进入（后续模板映射由 Task 6 断言）。

- [ ] **Step 2: 运行确认失败**

Run: `flutter test test/practice_select_test.dart`
Expected: 编译失败。

- [ ] **Step 3: 按「页面实现要点」「路由」实现。**

- [ ] **Step 4: 运行确认通过**

Run: `flutter test test/practice_select_test.dart` + `flutter analyze`。
Expected: PASS、0 issue。

- [ ] **Step 5: Commit**

```bash
git add lib/features/practice/practice_select_screen.dart lib/app/router.dart test/practice_select_test.dart
git commit -m "feat(practice): 新增练习选训练内容页

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 6: 会话页与训练壳改造 + `/practice/:domainId/:categoryId/session` 路由

**Files:**
- Modify: `lib/features/practice/practice_session_screen.dart`
- Modify: `lib/features/practice/practice_scaffold.dart`
- Modify: `lib/app/router.dart`
- Rewrite: `test/practice_session_test.dart`

**Interfaces:**
- Consumes: `PracticeStartConfig`、`PracticeDomain`、`buildPracticeRounds`、`practiceUsableWords`、`RoundEngine.setCardCount` / `RoundEngineState.cardCount`、`SayWordTemplate(showQuestion:)`。
- Produces：
  - `PracticeSessionScreen({Key? key, required int domainId, required String categoryId, PracticeStartConfig? start})`
  - `PracticeScaffold({Key? key, required PracticeDomain domain, required String categoryName, required PracticeTemplate template, required VoidCallback onRestart, required VoidCallback onBackToSelect, required VoidCallback onBackToHome, required ValueChanged<int> onCardCountChanged})`
  - `static const Duration PracticeScaffold.teachCardDuration = Duration(milliseconds: 1500);`
  - 关键 Key：`practice-reselect`（齿轮）、`practice-question`（顶栏题干）、`card-count-<2|3|4>`、`teach-card`

**会话页 `PracticeSessionScreen` 实现要点（规格 §5.4）：**
- 字段：`late final RoundEngine _sessionEngine; bool _started = false; bool _startScheduled = false; bool _redirectScheduled = false; late int _cardCount;`（initState：`_sessionEngine = ref.read(roundEngineProvider.notifier); _cardCount = widget.start?.cardCount ?? 3;`）。
- `dispose`：`_sessionEngine.exitSession();`
- build：
  - `domain = PracticeDomain.byId(widget.domainId)`；`domain == null || !domain.hasContent` → `_deferGo('/practice')`，返回 `SizedBox.shrink()`。
  - `start == null` → `_deferGo('/practice/${widget.domainId}/${widget.categoryId}')`，返回 `SizedBox.shrink()`。
  - AppBar：`leading: BackButton(onPressed: _exitToHome)`、`title: Text('练习')`、`actions: [IconButton(key: ValueKey('practice-reselect'), tooltip: '重选内容', icon: Icon(Icons.settings), onPressed: _backToSelect)]`。
  - body `wordBankProvider.when(loading: spinner, error: _MessageView('词库加载失败：$e', onBack: _exitToHome), data: ...)`：
    - `bank = applyDisabled(rawBank, _disabledIds())`；找 `category`；`category == null || practiceUsableWords(category).length < PracticeTemplate.minWords` → `_MessageView('这个类别暂时没有足够的词', onBack: _exitToHome)`。
    - `usableIds = {for (final w in practiceUsableWords(category)) w.wordId}`；`selectedIds = [for (final id in start.wordIds) if (usableIds.contains(id)) id]`；
    - `valid = start.domainId == widget.domainId && start.categoryId == widget.categoryId && (start.mode == TrainingMode.general ? selectedIds.length >= 2 : selectedIds.length == 1)`；不合法 → `_deferGo('/practice/${domain.id}/${category.categoryId}')`，返回 `SizedBox.shrink()`。
    - `!_started`：同现有做法，`_startScheduled` 守卫 + `addPostFrameCallback` 调 `_startSession(category, domain, start)`，返回 spinner。
    - `_started`：`PracticeScaffold(domain: domain, categoryName: category.name, template: domain.template!, onRestart: () => _startSession(category, domain, start), onBackToSelect: _backToSelect, onBackToHome: _exitToHome, onCardCountChanged: _changeCardCount)`。
- `_startSession(category, domain, config)`：
  - 过滤所选词（按词表顺序）：`selectedIds = [for (final w in practiceUsableWords(category)) if (config.wordIds.contains(w.wordId)) w.wordId]`；
  - `pool = buildPracticeRounds(category: category, template: domain.template!, selectedWordIds: selectedIds, mode: config.mode, cardCount: _cardCount)`；
  - `_startScheduled = false; _started = true;`；
  - `_sessionEngine.start(pool: pool, config: TrainingConfig(courseId: pool.courseId, categoryId: category.categoryId, mode: config.mode, selectedContents: config.mode == TrainingMode.general ? selectedIds : [selectedIds.single], cardCount: _cardCount), settingSaved: true, lightFeedback: true, toast: _toast)`；`setState(() {})`。
- `_changeCardCount(int n)`：`_sessionEngine.setCardCount(n); setState(() => _cardCount = n);`
- `_exitToHome()`：`_sessionEngine.exitSession(); context.go('/practice?domain=${widget.domainId}');`
- `_backToSelect()`：`_sessionEngine.exitSession(); if (context.canPop()) context.pop(); else context.go('/practice/${widget.domainId}/${widget.categoryId}');`
- `_toast` / `_MessageView` 同旧文件（旧 `_MessageView` 原样保留）。
- 路由（`router.dart`）在 select 路由之前加：

```dart
    GoRoute(
      path: '/practice/:domainId/:categoryId/session',
      builder: (ctx, state) => PracticeSessionScreen(
        domainId: int.tryParse(state.pathParameters['domainId'] ?? '') ?? 0,
        categoryId: state.pathParameters['categoryId'] ?? '',
        start: state.extra is PracticeStartConfig
            ? state.extra as PracticeStartConfig
            : null,
      ),
    ),
```
（import `practice_select_screen.dart` 拿 `PracticeStartConfig`；doc 注释补 session 行。）

**训练壳 `PracticeScaffold` 实现要点（规格 §5.4 / §7）：**
- 改为 `ConsumerStatefulWidget`，保留原有分支：`sessionLoading` → spinner；`awaitingSetup` → `_PracticeMessage('无法开始练习', onBack: onBackToHome)`；`roundActive`/`hintRound`；`sessionFinished` → `_PracticeFinished`。
- `roundActive`/`hintRound` 分支的 `body` 分派：`round.templateKey == PracticeTemplate.sayWord.id ? SayWordTemplate(onHint: () => _playHint(), showQuestion: false).build(context, args) : ref.watch(roundTemplateRegistryProvider).byKey(round.templateKey)?.build(context, args) ?? const Center(child: Text('未知题型'))`（`_playHint()` 同旧逻辑读 `extra['wordAudio']`）。
- 顶栏 `_TopBar`（一行三区，`Container(padding: symmetric(horizontal: 20, vertical: 10), color: 0xFFF6E7C8)`）：
  - 左：`Flexible(Text('$categoryName · ${template.title}', fontSize 16, 0xFF8D6E63, maxLines 1, ellipsis))`
  - 中：`Expanded(flex: 2, child: Center(Text(center, key: ValueKey('practice-question'), fontSize 22, bold, maxLines 1, ellipsis)))`，其中：

```dart
final modeLabel = switch (session?.mode) {
  TrainingMode.general => '泛化',
  TrainingMode.teachEasy || TrainingMode.teachHard => '教学',
  null => '',
};
final question = switch (template) {
  PracticeTemplate.tapSelect || PracticeTemplate.dragDrop => round.questionString,
  PracticeTemplate.listenTap => '听一听，点一点',
  PracticeTemplate.sayWord => round.questionString,
};
final center = question.isEmpty ? '' : '$modeLabel：$question';
```
  - 右：`Row(mainAxisSize: min)`：`Text('第 ${state.roundIndex + 1}/${session?.maxRoundCount ?? 0} 题')` + `if (template.supportsCardCount) ...[SizedBox(width: 8), _CardCountSelector(current: state.cardCount, onChanged: onCardCountChanged)]`。
- `_CardCountSelector`：`for (final n in const [2, 3, 4])` → `InkWell(key: ValueKey('card-count-$n'), borderRadius 18, onTap: () => onChanged(n), child: Container(width 38, height 38, alignment: center, decoration: BoxDecoration(shape: circle, color: n == current ? 0xFFCDE7FF : null, border: Border.all(color: n == current ? 0xFF4A90D9 : Colors.transparent)), child: Text('$n张', fontSize 14, fontWeight: n == current ? bold : normal)))`。
- 示范卡 `_TeachCardGate`（放在 `Expanded(child: _TeachCardGate(active: teachActive, round: round, child: body))`）：
  - `teachActive = state.session?.mode == TrainingMode.teachEasy && (template == PracticeTemplate.tapSelect || template == PracticeTemplate.listenTap)`。
  - `_TeachCardGate` 为 `StatefulWidget`：字段 `active`、`round`、`child`；`initState` 调 `_start()`；`didUpdateWidget` 中 `if (oldWidget.active != widget.active || !identical(oldWidget.round, widget.round)) _start();`；`_start()`：`_timer?.cancel(); if (active) { _show = true; _timer = Timer(PracticeScaffold.teachCardDuration, () { if (mounted) setState(() => _show = false); }); } else { _show = false; }`；`dispose` 取消 timer。
  - `build`：`!_show` → `widget.child`；否则返回 `Center(key: ValueKey('teach-card'), child: Column(mainAxisSize: min, children: [白色圆角容器 + CardImage(url: card.url, label: card.label, size: 220), SizedBox(12), Text(card.label, fontSize 28, bold)]))`，`card` = `round.questionCards` 中第一个 `isCorrect`（没有则第一张）。
- 结算页 `_PracticeFinished`：按钮 `AppButton(onPressed: onRestart, child: Text('再练一次', fontSize 18))`、`OutlinedButton(onPressed: onBackToSelect, child: Text('换内容'))`、`OutlinedButton(onPressed: onBackToHome, child: Text('返回练习'))`。

- [ ] **Step 1: 重写 `test/practice_session_test.dart`（失败测试）**

辅助：
- `_pumpSession(tester, {required String location, PracticeStartConfig? start, Map<String,Object> prefsValues, AudioService? audio, WordBank? bank})`：overrides 仅 `sharedPrefsProvider`、`wordBankRepositoryProvider`、`audioServiceProvider`（**不 override recordStoreProvider**）；`appRouter.go(location, extra: start)`；`pumpAndSettle`；返回 `ProviderContainer`。
- `_start(...)` 构造 `PracticeStartConfig` 的小助手。
- `_finishChoiceRounds(tester, container, rounds)`：每回合读 `container.read(roundEngineProvider).currentRound!` 找 `isCorrect` 卡 label，`tap(find.text(label).first)` → `pump()` → `pump(1000ms)`（沿用旧 helper）。
- `_finishDragRound(tester, container)`：沿用旧 helper（按 `destCards` 顺序拖动到 `DragTarget<CardInfo>` 第 i 个）。
- `_sixWordFoodBank()`：6 词食物类（旧文件同款）用于拖一拖 2 组用例。
- `_pumpFromToday(tester)`：同旧 helper（overrides 加 `recordStoreProvider: InMemoryRecordStore()`、`evalStoreProvider: InMemoryEvalStore()`、`nowProvider: () => DateTime(2026, 12, 12, 9)`）。

用例（每条都对应规格 §12.4）：
1. `泛化 tapSelect：顶栏 + 10 题`：`location '/practice/1/food/session'`，start(domainId:1, categoryId:'food', wordIds: 全 4 词, mode general, cardCount 3) → `find.text('食物 · 找一找')`；`find.textContaining('泛化：')` 1；`find.text('第 1/10 题')` 1；`container.read(roundEngineProvider).session!.rounds.length == 10`；`find.byKey(ValueKey('card-count-3'))` 存在。
2. `泛化 sayWord：顶栏「泛化：这是什么？」且模板不重复题干`：start(domainId:3, mode general, 全 4 词) → `find.text('泛化：这是什么？')` 1、`find.text('这是什么？')` 0（仅顶栏一处）、`find.text('说对了')` 1。
3. `教学(初) 示范卡：先卡后题，1500ms`：start(domainId:1, wordIds:['food_0'], mode teachEasy) → 进入后 `find.byKey(ValueKey('teach-card'))` 1、`find.byKey(ValueKey('answer-card-饼干'))` 0、`find.text('教学：哪个是饼干？')` 1、`第 1/10 题`；`pump(PracticeScaffold.teachCardDuration)` → `teach-card` 0、`answer-card-饼干` 1。
4. `教学(初) 示范卡期间点击不提交答案`：同上进入后 tap `tester.getCenter(find.byKey(ValueKey('teach-card')))`、pump → `container.read(roundEngineProvider).lastVerdict` 为 null、`answerLocked` 为 false、`roundIndex` 0；再 `pump(teachCardDuration)` 出题。
5. `教学(高) 直接出题`：start(domainId:1, wordIds:['food_0'], mode teachHard) → `teach-card` 0、`answer-card-饼干` 1、`教学：哪个是饼干？` 1。
6. `卡片数切换：2张 当前题不动、下一题起 2 张`：start(domainId:1, general, 全 4 词, cardCount 3) → 记 `currentBefore = state.currentRound`（`questionCards.length == 3`）；tap `card-count-2` → pump → `state.cardCount == 2`、`identical(state.currentRound, currentBefore)`、`state.session!.rounds[1].questionCards.length == 2`；答对当前题（tap `answer-card-<correct>`、pump、pump 1000ms）→ `state.roundIndex == 1`、`state.currentRound!.questionCards.length == 2`、恰 1 张正确卡。
7. `认一认不显示卡片数切换`：sayWord session → `find.byKey(ValueKey('card-count-2'))` 0。
8. `sayWord 完成 10 回合 → 结算三按钮`：general 4 词 → 循环 10 次 tap `说对了`（每次 `pump()` + `pump(1000ms)`）→ `练完啦！`、`本次 10 题`、`一次都没错，太棒了！`、`再练一次`/`换内容`/`返回练习` 各 1。
9. `tapSelect / listenTap 完成 10 回合 → 结算`：`_finishChoiceRounds(tester, container, 10)` → `练完啦！`、`本次 10 题`。
10. `dragDrop：6 词 2 组跨回合不丢拖卡`：`_sixWordFoodBank()`，start(domainId:2, general, 全 6 词) → `第 1/2 题`、`Draggable<CardInfo>` 3 个 → `_finishDragRound` → `第 2/2 题`、再拖 → `练完啦！`、`本次 2 题`。
11. `dragDrop 教学：单字 1 回合 1 对`：start(domainId:2, wordIds:['food_1'], mode teachEasy) → `第 1/1 题`、`DragTarget<CardInfo>` 1 个、`Draggable<CardInfo>` 1 个。
12. `再练一次：从头开始、沿用当前卡片数、错误清零`：general tapSelect → 切 2 张（`card-count-2`）→ `_finishChoiceRounds(tester, container, 10)` → `练完啦！` → tap `再练一次`、pump → `第 1/10 题`、`state.cardCount == 2`、`state.roundIndex == 0`、`state.totalMistakes == 0`、`state.currentRound!.questionCards.length == 2`（重建时 cardCount 用 `_cardCount`）。
13. `换内容 → 选词页；返回练习 → 首页`：general sayWord 完成 10 题 → tap `换内容` → `pumpAndSettle` → `find.text('请选择训练内容')` 1（无栈时 go 选词页）；另起 session 完成后 tap `返回练习` → `pumpAndSettle` → `find.byKey(ValueKey('practice-domain-tab-1'))` 1。
14. `会话左上返回 → 练习首页并停引擎`：FakeAudio；tap `find.byType(BackButton)` → `pumpAndSettle` → home tab 存在、`audio.stopQuestionCalls >= 1`。
15. `齿轮 → 回选词页（状态保留）`：`location '/practice/1/food'` → 取消选 2 词（tap `select-word-food_2`、`select-word-food_3`）→ tap `select-start` → `pumpAndSettle` → 会话（`第 1/10 题`、`泛化：`）→ tap `practice-reselect` → `pumpAndSettle` → `请选择训练内容` 且 `select-word-food_2` 仍无 check（状态保留）。
16. `选内容页改选后开始 → 回合只含所选词`：同上流程只留 food_0/food_1 → start → `container.read(roundEngineProvider).session!.rounds.map((r) => r.contentKey).toSet() == {'food_0','food_1'}`。
17. `教学模式开始 → 示范卡 + 10 题同一词`：`/practice/1/food` → tap `select-mode-teachEasy` → tap `select-start` → `pumpAndSettle` → `teach-card` 1、`第 1/10 题`、`教学：哪个是饼干？`；`pump(teachCardDuration)` → `answer-card-饼干`；`state.session!.rounds.every((r) => r.contentKey == 'food_0')`。
18. `失效配置回退选词页`：`location '/practice/1/food/session'` + start(general, wordIds:['food_0'] 只有 1 个) → `pumpAndSettle` → `find.text('请选择训练内容')` 1（回到选词页）；`words.disabled: ['food_1','food_2','food_3']` + start(general, ['food_0','food_1']) → 回到选词页并 `find.text('这个类别暂时没有足够的词')` 1；缺 `extra`（`start: null`）→ 回退选词页（`请选择训练内容` 1）；`/practice/99/food/session` + start → 回退首页 tab-1。
19. `从今日页进入：tooltip 练习 → 首页 → 食物 → 开始 → 完成 10 题`：`_pumpFromToday` → tap `find.byTooltip('练习')` → `pumpAndSettle` → tap `find.text('食物')` → `pumpAndSettle` → tap `select-start` → `pumpAndSettle` → `第 1/10 题` → `_finishChoiceRounds(tester, container, 10)` → `练完啦！`、`本次 10 题`。（该容器没有 recordStoreProvider —— 无记录保护。）

- [ ] **Step 2: 运行确认失败**

Run: `flutter test test/practice_session_test.dart`
Expected: 编译失败（新接口不存在 / session 路由未注册）。

- [ ] **Step 3: 实现 `practice_session_screen.dart`、`practice_scaffold.dart`、路由**（按上面的要点；从旧提交取回可参考 `git show 2783dbb:lib/features/practice/practice_scaffold.dart` 的反馈分派与 `_PracticeMessage`）。

- [ ] **Step 4: 运行确认通过**

Run: `flutter test test/practice_session_test.dart` + `flutter analyze`。
Expected: PASS、0 issue。

- [ ] **Step 5: Commit**

```bash
git add lib/features/practice/practice_session_screen.dart lib/features/practice/practice_scaffold.dart lib/app/router.dart test/practice_session_test.dart
git commit -m "feat(practice): 改造练习会话页与训练壳

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 7: 回迁反馈用例、README 口径与最终验收

**Files:**
- Create: `test/practice_feedback_test.dart`（自 Task 3 删除前的旧文件改回入口）
- Modify: `README.md`
- Modify: `lib/features/eval/eval_screen.dart`（仅注释「补练」→「练习」）

**Interfaces:**
- 仅测试与文档，无新接口。

- [ ] **Step 1: 重建 `test/practice_feedback_test.dart`**

旧文件在 Task 3 被删除，从 Task 3 提交的父提交取回：

```bash
git show $(git log --diff-filter=D --format=%H -n 1 -- test/practice_feedback_test.dart)^:test/practice_feedback_test.dart > test/practice_feedback_test.dart
```

然后改三处：
1. import 增 `package:ai4asd/content/models/training_mode.dart` 与 `package:ai4asd/features/practice/practice_select_screen.dart`；
2. `_pumpPracticeSession(tester, templateKey)` 改为按模板映射领域并带配置进会话：

```dart
Future<ProviderContainer> _pumpPracticeSession(
  WidgetTester tester,
  String templateKey,
) async {
  const domainByTemplate = {
    'tapSelect': 1,
    'dragDrop': 2,
    'sayWord': 3,
    'listenTap': 6,
  };
  final domainId = domainByTemplate[templateKey]!;
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    wordBankRepositoryProvider.overrideWithValue(const FakeWordBankRepository()),
    audioServiceProvider.overrideWithValue(SilentAudioService()),
  ]);
  addTearDown(container.dispose);

  appRouter.go(
    '/practice/$domainId/food/session',
    extra: PracticeStartConfig(
      domainId: domainId,
      categoryId: 'food',
      wordIds: const ['food_0', 'food_1', 'food_2', 'food_3'],
      mode: TrainingMode.general,
      cardCount: 3,
    ),
  );
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(routerConfig: appRouter),
  ));
  await tester.pumpAndSettle();
  return container;
}
```
3. 全文把 `第 2/4 题` 改为 `第 2/10 题`、`第 3/4 题` 改为 `第 3/10 题`；其余断言与用例保持不变（dragDrop 组：4 词泛化 → 3+1 并成 1 组 4 对，仍是完成即「练完啦！」）。

- [ ] **Step 2: 运行确认通过**

Run: `flutter test test/practice_feedback_test.dart`
Expected: PASS。

- [ ] **Step 3: 更新文档**

- `README.md`：
  - 架构速览行：`practice/   练习：7 个领域页签（4 个有内容）× 4 种练法（找一找/拖一拖/认一认/听一听）`；
  - 「每日三项与补练共用同一词库…补练页按停用后的可用词数实时启用/禁用入口」→「每日三项与练习共用同一词库；停用词在 设置 → 词库管理 调整，练习页按停用后的可用词数实时启用/禁用入口。」；
  - 新题型段落「补练入口只需在 `features/practice/practice_template.dart` 增加枚举项并在 `practice_rounds.dart` 生成对应回合」→ 把「补练」改「练习」，并补一句「领域→练法的映射在 `features/practice/practice_domain.dart`」。
- `lib/features/eval/eval_screen.dart` 注释「从补练/今日页进入」→「从练习/今日页进入」。

- [ ] **Step 4: 最终验收**

Run:
- `flutter analyze` → 0 issue
- `flutter test` → 全量通过
- `flutter build apk --debug` → 成功（中文路径下 aapt 的 Illegal byte sequence 告警可忽略，见 README/memory）
Expected: 三条全过。

- [ ] **Step 5: Commit**

```bash
git add test/practice_feedback_test.dart README.md lib/features/eval/eval_screen.dart
git commit -m "docs(practice): 回迁反馈用例并更新练习模块口径

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 完成定义

- 规格 §13 的 8 条验收标准逐条成立；
- `flutter analyze` 0 issue、`flutter test` 全绿、`flutter build apk --debug` 成功；
- `docs/superpowers/specs/2026-12-19-practice-module-design.md` 与计划同步（若实现中发现规格需改，先改规格再继续）。
