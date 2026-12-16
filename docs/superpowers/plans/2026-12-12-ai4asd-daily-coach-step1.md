# ai4asd 每日训练助手 · 一期第 1 步（最小可用闭环）实现计划

> **面向 AI 代理的工作者：** 必需子技能：使用 superpowers:subagent-driven-development（推荐）或 superpowers:executing-plans 逐任务实现此计划。步骤使用复选框（`- [ ]`）语法来跟踪进度。

> **进度口径**：本文件的复选框于 2026-12-15 按 git log 与代码实际状态回填；
> 未勾项为尚未执行的人工验收。以 git log 与代码为准。

**目标：** 交付「词库 8 词 → 今日计划 → 认一认 → 要哪个 → 记录落盘 → 打卡」的最小可用闭环，跑几天验证孩子是否愿意坐下来。

**架构：** 纯函数负责排课与掌握判定（`core/plan`、`core/record`），按天 JSON 文件落盘记录；认一认复用 `RoundEngine`，新增家长判定载荷 `PromptAnswer` 与轻反馈开关；要哪个用独立 `MandController` 管理 5 秒等待与 8 轮记录；`TodayController` 负责今日计划、引导、续做与打卡状态。首页从课程墙改为今日计划，原课程墙整体迁到 `/library`。

**技术栈：** Flutter 3.50.2 / Dart 3.14.2、Riverpod 3、go_router 18、path_provider 2.1.6；TDD；每任务一 commit。

**规格：** `docs/superpowers/specs/2026-12-12-ai4asd-daily-coach-design.md`（本计划只覆盖 §14 第 1 步）

---

## 范围边界（先读，防止做多）

本计划**只做第 1 步**。以下内容明确**不在本计划内**，不要顺手实现：

| 不做 | 原因 |
|---|---|
| 听指令任务（第三件事） | 规格 §14 第 2 步；今日计划按 `plan.tasks` 动态显示，二期加任务即可 |
| 进步页、词表视图、周报 | 规格 §14 第 3 步 |
| 家长录音 / TTS 音频 | 规格 §14 第 2 步；`AudioService` 继续用 `SilentAudioService` |
| 评估复评、六维雷达改造 | 规格 §9.4 第 3 步 |
| ASR 语音识别 | 二期；本期只留 `SpeechJudge` 接口与手动实现 |
| 档位 1/3 的独立内容 | 规格 §7.4；只保留 `tier` 数据字段，默认 2 |
| 记录导出、云同步、账号、多孩子 | 非目标 |

**与规格 §11.1 的一处细化（已论证，不是偏离产品目标）：** 规格说引擎「唯一改动是 lightFeedback」。但认一认的 F 档要求「记录 F 并跳过该词」，而现有引擎答错后会在本回合重试。因此本计划给引擎增加两处小扩展：`PromptAnswer` 家长判定载荷（P/E 完成、F 跳过）与 `VerdictKind.skipped`。回合状态机其余逻辑与判定逻辑不动。

**一期的「今日计划」只显示两件事：** 规格第 1 步没有听指令，因此页头按 `plan.tasks.length` 显示「今日 2 件事」，二期加任务后自动变三件。

**资源说明：** 8 张 ARASAAC 图卡（CC BY-NC-SA）在任务 6 下载并入库；若执行环境断网，先跳过任务 6，`CardImage` 会回落到占位色块（不阻塞闭环），联网后补跑即可。

---

## 文件结构（先锁定分解决策）

### 新增

| 文件 | 职责 |
|---|---|
| `lib/core/speech/prompt_level.dart` | P/E/F 提示等级枚举（记录、引擎、语音判定共用） |
| `lib/core/speech/speech_judge.dart` | 语音判定抽象 + 手动实现（一期默认）+ provider |
| `lib/core/record/practice_event.dart` | 一次判定 = 一条记录（规格 §9.1） |
| `lib/core/record/mand_round_log.dart` | 提要求任务的单轮结果（用于续做与结算） |
| `lib/core/record/mastery_evaluator.dart` | 词状态纯函数判定（未学/学习中/已掌握） |
| `lib/core/record/record_store.dart` | 记录仓库接口 + provider |
| `lib/core/record/json_record_store.dart` | 按天 JSON 文件实现（损坏 `.bad` 隔离） |
| `lib/core/plan/day_utils.dart` | `YYYY-MM-DD` 日期串工具（UTC 解析，避免时区误差） |
| `lib/core/plan/plan_models.dart` | `DailyPlan` / `PlanTask` / `TaskType` / `ChildState` / `DayCompletion` |
| `lib/core/plan/reinforcers.dart` | `Reinforcer` 模型与 8 个默认强化物 |
| `lib/core/plan/scheduler.dart` | `planFor(...)` 纯函数排课（规格 §8） |
| `lib/core/clock.dart` | `nowProvider`（测试可替换当前时间） |
| `lib/content/models/word.dart` | `Word` / `WordCategory` / `WordBank` |
| `lib/content/word_bank_repository.dart` | 词库仓库接口 + assets 实现 + provider |
| `lib/features/training/templates/say_word/say_word_template.dart` | `sayWord` 模板：大图卡 + 家长判定条 |
| `lib/features/training/widgets/light_feedback_overlay.dart` | 轻反馈（星星，无弹窗按钮） |
| `lib/features/today/today_state.dart` | 今日运行时状态（计划、任务进度、记录） |
| `lib/features/today/today_controller.dart` | 今日计划加载/生成/续做/打卡持久化 |
| `lib/features/today/today_screen.dart` | 今日计划首屏（含任务卡片与结算） |
| `lib/features/today/onboarding_view.dart` | 首次使用：勾选孩子已会的词 |
| `lib/features/today/today_complete_view.dart` | 今日完成页（今天的词、主动说出次数、明天见） |
| `lib/features/say/say_screen.dart` | 认一认任务页（组题、记录、续做、完成） |
| `lib/features/mand/mand_controller.dart` | 要哪个：5 秒等待、8 轮、会话结束 |
| `lib/features/mand/mand_screen.dart` | 要哪个任务页（强化物选择、计时、判定） |
| `assets/content/words/index.json` | 词库类别索引（避免依赖 AssetManifest） |
| `assets/content/words/food.json` | 食物类 4 词 |
| `assets/content/words/fruit.json` | 水果类 4 词 |
| `assets/content/cards/*.png` | 8 张 ARASAAC 图卡（任务 6 生成） |
| `assets/content/cards/ATTRIBUTION.md` | ARASAAC 署名与许可 |
| `tools/fetch_word_cards.dart` | 8 词图卡抓取工具（可复用于二期批量） |
| `test/support/test_data.dart` | 测试假数据：内存记录仓库、假词库、假词库仓库 |
| `test/practice_event_test.dart` | 记录模型单测 |
| `test/mastery_evaluator_test.dart` | 掌握判定单测 |
| `test/record_store_test.dart` | 记录仓库单测 |
| `test/word_bank_test.dart` | 词库解析与 assets 加载单测 |
| `test/plan_engine_test.dart` | 排课规则单测 |
| `test/say_word_template_test.dart` | 家长判定条组件测试 |
| `test/today_controller_test.dart` | 今日状态/续做/打卡单测 |
| `test/say_screen_test.dart` | 认一认页测试 |
| `test/mand_screen_test.dart` | 要哪个页测试 |
| `test/today_flow_test.dart` | 全流程与中途退出续做 widget 测试 |

### 修改

| 文件 | 变化 |
|---|---|
| `pubspec.yaml` | 增加 `path_provider`、`assets/content/words/`、`assets/content/cards/` |
| `lib/core/storage/storage_keys.dart` | 增加 `profile.firstDay`、`words.seedMastered`、`today.*`、`settings.tier` |
| `lib/features/training/engine/answer_payload.dart` | 增加 `PromptAnswer` |
| `lib/features/training/engine/judging.dart` | `VerdictKind.skipped` + 家长判定分支 |
| `lib/features/training/engine/round_engine_state.dart` | 增加 `lightFeedback` |
| `lib/features/training/engine/round_engine.dart` | `start(lightFeedback:)`、F 跳过、轻反馈自动继续 |
| `lib/features/training/engine/template_registry.dart` | 注册 `SayWordTemplate` |
| `lib/features/training/widgets/training_scaffold.dart` | 轻反馈时用 `LightFeedbackOverlay` 替代鼓励弹层 |
| `lib/app/router.dart` | `/` → 今日计划；新增 `/library`、`/today/say`、`/today/mand` |
| `lib/features/home/home_screen.dart` | 移出 `DoubleBackExit`，顶栏支持返回 |
| `lib/main.dart` | 注入记录仓库（path_provider 文档目录） |
| `lib/features/settings/settings_screen.dart` | 增加 ARASAAC 署名 |
| `test/judging_test.dart` | 家长判定用例 |
| `test/round_engine_test.dart` | F 跳过与轻反馈用例 |
| `test/widget_test.dart` | 启动冒烟改为今日计划/首次引导 |

---

## 任务 1：提示等级与练习记录模型

**文件：**
- 创建：`lib/core/speech/prompt_level.dart`
- 创建：`lib/core/record/practice_event.dart`
- 测试：`test/practice_event_test.dart`

- [x] **步骤 1：编写失败的测试 `test/practice_event_test.dart`**

```dart
import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/core/record/practice_event.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';

void main() {
  test('toJson/fromJson 往返一致', () {
    const e = PracticeEvent(
      ts: '2026-12-12T10:31:00.000',
      day: '2026-12-12',
      taskType: 'say',
      targetId: 'food_binggan',
      promptLevel: PromptLevel.e,
      attempts: 2,
      durationMs: 8400,
    );
    final back = PracticeEvent.fromJson(e.toJson());
    expect(back.ts, e.ts);
    expect(back.day, e.day);
    expect(back.taskType, 'say');
    expect(back.targetId, 'food_binggan');
    expect(back.promptLevel, PromptLevel.e);
    expect(back.attempts, 2);
    expect(back.durationMs, 8400);
    expect(back.reinforcerId, isNull);
    expect(back.skipped, isFalse);
  });

  test('未知提示等级按 F 兜底（不虚增掌握）', () {
    final e = PracticeEvent.fromJson(const {'promptLevel': 'X', 'attempts': '3'});
    expect(e.promptLevel, PromptLevel.f);
    expect(e.attempts, 3);
  });

  test('P/E/F 编码与解析', () {
    expect(PromptLevel.p.code, 'P');
    expect(PromptLevel.e.code, 'E');
    expect(PromptLevel.f.code, 'F');
    expect(PromptLevel.tryParse('e'), PromptLevel.e);
    expect(PromptLevel.tryParse('F'), PromptLevel.f);
    expect(PromptLevel.tryParse(null), isNull);
    expect(PromptLevel.p.isCompleted, isTrue);
    expect(PromptLevel.e.isCompleted, isTrue);
    expect(PromptLevel.f.isCompleted, isFalse);
  });
}
```

- [x] **步骤 2：运行测试验证失败**

运行：`flutter test test/practice_event_test.dart -v`
预期：FAIL，报错 `Error: Couldn't resolve the package 'ai4asd'` 或 `PromptLevel isn't defined`。

- [x] **步骤 3：实现 `lib/core/speech/prompt_level.dart`**

```dart
/// 提示等级（P/E/F 三级，沿用竞品评估模块的约定，规格 §6）：
/// - P 无提示独立完成；
/// - E 手势/辅助提示后完成；
/// - F 示范后完成，或未完成。
///
/// 记录口径：每次尝试记录「最少提示等级」，对错只是提示等级的副产品。
enum PromptLevel {
  p,
  e,
  f;

  /// 落盘/上屏用的单字母编码（P/E/F）。
  String get code => name.toUpperCase();

  /// 完成判定：P/E 视为完成，F 视为未完成（认一认 F 会跳过该词）。
  bool get isCompleted => this != PromptLevel.f;

  static PromptLevel? tryParse(String? raw) {
    switch (raw?.trim().toUpperCase()) {
      case 'P':
        return PromptLevel.p;
      case 'E':
        return PromptLevel.e;
      case 'F':
        return PromptLevel.f;
      default:
        return null;
    }
  }
}
```

- [x] **步骤 4：实现 `lib/core/record/practice_event.dart`**

```dart
import '../speech/prompt_level.dart';

/// 一次判定 = 一条记录（规格 §9.1）。
///
/// 落盘位置由 RecordStore 按 [day] 决定；跨零点仍归属任务开始日。
class PracticeEvent {
  const PracticeEvent({
    required this.ts,
    required this.day,
    required this.taskType,
    required this.targetId,
    required this.promptLevel,
    this.attempts = 1,
    this.durationMs = 0,
    this.reinforcerId,
    this.skipped = false,
  });

  /// 设备本地时间 ISO8601（如 2026-12-12T10:31:00.000）。
  final String ts;

  /// 归属日（YYYY-MM-DD）：任务开始时确定，跨零点不变。
  final String day;

  /// 'say' | 'mand' | 'instruction'。
  final String taskType;

  /// 目标 id：say/instruction 为 wordId；mand 为强化物 id。
  final String targetId;

  final PromptLevel promptLevel;

  /// 本次判定前的尝试次数（一期恒为 1）。
  final int attempts;

  /// 从出题到判定的耗时（毫秒）。
  final int durationMs;

  /// 提要求任务使用的强化物 id（其余任务为 null）。
  final String? reinforcerId;

  /// 该目标是否被跳过（认一认 F = 跳过该词；提要求整任务跳过不写事件）。
  final bool skipped;

  factory PracticeEvent.fromJson(Map<String, dynamic> json) => PracticeEvent(
        ts: json['ts']?.toString() ?? '',
        day: json['day']?.toString() ?? '',
        taskType: json['taskType']?.toString() ?? '',
        targetId: json['targetId']?.toString() ?? '',
        // 容错：未知/缺失等级按 F 处理（宁可不算掌握，也不虚增）。
        promptLevel:
            PromptLevel.tryParse(json['promptLevel']?.toString()) ??
                PromptLevel.f,
        attempts: _asInt(json['attempts'], 1),
        durationMs: _asInt(json['durationMs'], 0),
        reinforcerId: json['reinforcerId']?.toString(),
        skipped: json['skipped'] == true,
      );

  Map<String, dynamic> toJson() => {
        'ts': ts,
        'day': day,
        'taskType': taskType,
        'targetId': targetId,
        'promptLevel': promptLevel.code,
        'attempts': attempts,
        'durationMs': durationMs,
        'reinforcerId': reinforcerId,
        'skipped': skipped,
      };

  static int _asInt(Object? v, int fallback) {
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? fallback;
    return fallback;
  }
}
```

- [x] **步骤 5：运行测试验证通过**

运行：`flutter test test/practice_event_test.dart -v`
预期：PASS（3 个用例）。

- [x] **步骤 6：Commit**

```bash
git add lib/core/speech/prompt_level.dart lib/core/record/practice_event.dart test/practice_event_test.dart
git commit -m "feat(record): 提示等级与练习记录模型" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 2：掌握度判定纯函数

**文件：**
- 创建：`lib/core/record/mastery_evaluator.dart`
- 测试：`test/mastery_evaluator_test.dart`

- [x] **步骤 1：编写失败的测试 `test/mastery_evaluator_test.dart`**

```dart
import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/content/models/word.dart';
import 'package:ai4asd/core/record/mastery_evaluator.dart';
import 'package:ai4asd/core/record/practice_event.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';

PracticeEvent say(String ts, PromptLevel level, {String target = 'w1'}) =>
    PracticeEvent(
      ts: ts,
      day: ts.substring(0, 10),
      taskType: 'say',
      targetId: target,
      promptLevel: level,
    );

void main() {
  test('无记录 → 未学；勾选已会 → 已掌握', () {
    expect(MasteryEvaluator.evaluate('w1', const []), WordStatus.unlearned);
    expect(
      MasteryEvaluator.evaluate('w1', const [], seeded: true),
      WordStatus.mastered,
    );
  });

  test('只有 1 次记录不判掌握', () {
    final events = [say('2026-12-10T10:00:00', PromptLevel.p)];
    expect(MasteryEvaluator.evaluate('w1', events), WordStatus.learning);
  });

  test('连续 2 次 P → 已掌握', () {
    final events = [
      say('2026-12-10T10:00:00', PromptLevel.p),
      say('2026-12-11T10:00:00', PromptLevel.p),
    ];
    expect(MasteryEvaluator.evaluate('w1', events), WordStatus.mastered);
  });

  test('已掌握后连续 2 次 E/F → 回退学习中', () {
    final events = [
      say('2026-12-10T10:00:00', PromptLevel.p),
      say('2026-12-11T10:00:00', PromptLevel.p),
      say('2026-12-12T10:00:00', PromptLevel.e),
      say('2026-12-13T10:00:00', PromptLevel.f),
    ];
    expect(MasteryEvaluator.evaluate('w1', events), WordStatus.learning);
  });

  test('回退过程中插入 1 次 P 会重置失败连续数', () {
    final events = [
      say('2026-12-10T10:00:00', PromptLevel.p),
      say('2026-12-11T10:00:00', PromptLevel.p),
      say('2026-12-12T10:00:00', PromptLevel.e),
      say('2026-12-13T10:00:00', PromptLevel.p),
      say('2026-12-14T10:00:00', PromptLevel.e),
    ];
    expect(MasteryEvaluator.evaluate('w1', events), WordStatus.mastered);
  });

  test('跳过（F）计入连续计数；乱序记录按时间排序', () {
    final events = [
      say('2026-12-13T10:00:00', PromptLevel.f),
      say('2026-12-10T10:00:00', PromptLevel.p),
      say('2026-12-12T10:00:00', PromptLevel.f),
      say('2026-12-11T10:00:00', PromptLevel.p),
    ];
    expect(MasteryEvaluator.evaluate('w1', events), WordStatus.learning);
  });

  test('只统计 say 任务的记录', () {
    final events = [
      PracticeEvent(
        ts: '2026-12-10T10:00:00',
        day: '2026-12-10',
        taskType: 'mand',
        targetId: 'w1',
        promptLevel: PromptLevel.p,
      ),
      PracticeEvent(
        ts: '2026-12-11T10:00:00',
        day: '2026-12-11',
        taskType: 'mand',
        targetId: 'w1',
        promptLevel: PromptLevel.p,
      ),
    ];
    expect(MasteryEvaluator.evaluate('w1', events), WordStatus.unlearned);
  });

  test('evaluateAll 覆盖全部词', () {
    const words = [
      Word(wordId: 'w1', name: '饼干', categoryId: 'food'),
      Word(wordId: 'w2', name: '苹果', categoryId: 'fruit'),
    ];
    final events = [
      say('2026-12-10T10:00:00', PromptLevel.p, target: 'w1'),
      say('2026-12-11T10:00:00', PromptLevel.p, target: 'w1'),
    ];
    final map = MasteryEvaluator.evaluateAll(words, events, {'w2'});
    expect(map['w1'], WordStatus.mastered);
    expect(map['w2'], WordStatus.mastered);
  });
}
```

- [x] **步骤 2：运行测试验证失败**

运行：`flutter test test/mastery_evaluator_test.dart -v`
预期：FAIL，报错 `mastery_evaluator.dart not found`。

- [x] **步骤 3：实现 `lib/core/record/mastery_evaluator.dart`**

```dart
import '../../content/models/word.dart';
import '../speech/prompt_level.dart';
import 'practice_event.dart';

/// 词掌握状态（由记录推导，不手动维护，规格 §6）。
enum WordStatus {
  unlearned('未学'),
  learning('学习中'),
  mastered('已掌握');

  const WordStatus(this.label);
  final String label;
}

/// 掌握判定（纯函数）：
/// - 连续 2 次 P → 已掌握；
/// - 已掌握后连续 2 次 E/F → 回退学习中；
/// - 只有 1 次记录不判掌握；跳过（F）计入连续计数；
/// - 首次使用勾选的「已会词」以已掌握为初值参与回退（[seeded]）。
class MasteryEvaluator {
  MasteryEvaluator._();

  static WordStatus evaluate(
    String wordId,
    List<PracticeEvent> events, {
    bool seeded = false,
  }) {
    final relevant = events
        .where((e) => e.taskType == 'say' && e.targetId == wordId)
        .toList()
      ..sort((a, b) => _epoch(a.ts).compareTo(_epoch(b.ts)));
    if (relevant.isEmpty) {
      return seeded ? WordStatus.mastered : WordStatus.unlearned;
    }
    var status = seeded ? WordStatus.mastered : WordStatus.learning;
    var pStreak = 0;
    var failStreak = 0;
    for (final e in relevant) {
      if (e.promptLevel == PromptLevel.p) {
        pStreak++;
        failStreak = 0;
        if (status != WordStatus.mastered && pStreak >= 2) {
          status = WordStatus.mastered;
        }
      } else {
        pStreak = 0;
        failStreak++;
        if (status == WordStatus.mastered && failStreak >= 2) {
          status = WordStatus.learning;
        }
      }
    }
    return status;
  }

  static Map<String, WordStatus> evaluateAll(
    List<Word> words,
    List<PracticeEvent> events,
    Set<String> seededWordIds,
  ) {
    return {
      for (final w in words)
        w.wordId: evaluate(
          w.wordId,
          events,
          seeded: seededWordIds.contains(w.wordId),
        ),
    };
  }

  static int _epoch(String ts) =>
      DateTime.tryParse(ts)?.microsecondsSinceEpoch ?? 0;
}
```

- [x] **步骤 4：运行测试验证通过**

运行：`flutter test test/mastery_evaluator_test.dart -v`
预期：PASS（8 个用例）。

- [x] **步骤 5：Commit**

```bash
git add lib/core/record/mastery_evaluator.dart test/mastery_evaluator_test.dart
git commit -m "feat(record): 掌握度判定纯函数" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 3：按天 JSON 记录仓库

**文件：**
- 创建：`lib/core/record/record_store.dart`
- 创建：`lib/core/record/json_record_store.dart`
- 测试：`test/record_store_test.dart`

- [x] **步骤 1：编写失败的测试 `test/record_store_test.dart`**

```dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/core/record/json_record_store.dart';
import 'package:ai4asd/core/record/practice_event.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';

PracticeEvent event({
  required String ts,
  required String day,
  required String target,
}) =>
    PracticeEvent(
      ts: ts,
      day: day,
      taskType: 'say',
      targetId: target,
      promptLevel: PromptLevel.p,
    );

void main() {
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('ai4asd_records');
  });

  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('追加后可按天读回', () async {
    final store = JsonRecordStore(root: dir);
    await store.append(event(ts: '2026-12-11T20:00:00', day: '2026-12-11', target: 'a'));
    await store.append(event(ts: '2026-12-12T09:00:00', day: '2026-12-12', target: 'b'));

    final all = await store.loadRange(fromDay: '2026-12-11', toDay: '2026-12-12');
    expect(all.map((e) => e.targetId), ['a', 'b']);

    final oneDay = await store.loadRange(fromDay: '2026-12-12', toDay: '2026-12-12');
    expect(oneDay.single.targetId, 'b');
  });

  test('跨零点归属开始日：day 字段决定落盘文件', () async {
    final store = JsonRecordStore(root: dir);
    await store.append(event(ts: '2026-12-13T00:05:00', day: '2026-12-12', target: 'a'));

    expect(File('${dir.path}/2026-12-12.json').existsSync(), isTrue);
    expect(File('${dir.path}/2026-12-13.json').existsSync(), isFalse);
    final loaded = await store.loadRange(fromDay: '2026-12-12', toDay: '2026-12-12');
    expect(loaded.single.day, '2026-12-12');
  });

  test('损坏文件重命名 .bad 且不影响其他日期', () async {
    File('${dir.path}/2026-12-12.json').writeAsStringSync('{ 坏数据');
    final store = JsonRecordStore(root: dir);
    await store.append(event(ts: '2026-12-13T09:00:00', day: '2026-12-13', target: 'b'));

    final all = await store.loadRange(fromDay: '2026-12-12', toDay: '2026-12-13');
    expect(all.single.targetId, 'b');
    expect(File('${dir.path}/2026-12-12.json.bad').existsSync(), isTrue);
    expect(File('${dir.path}/2026-12-12.json').existsSync(), isFalse);
  });

  test('空目录返回空列表', () async {
    final store = JsonRecordStore(root: Directory('${dir.path}/missing'));
    expect(await store.loadRange(fromDay: '2026-12-01', toDay: '2026-12-31'), isEmpty);
  });
}
```

- [x] **步骤 2：运行测试验证失败**

运行：`flutter test test/record_store_test.dart -v`
预期：FAIL，报错 `json_record_store.dart not found`。

- [x] **步骤 3：实现 `lib/core/record/record_store.dart`**

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'practice_event.dart';

/// 记录仓库（规格 §9.2）：按天 JSON 文件实现；换 SQLite 只改实现，接口不动。
abstract class RecordStore {
  /// 读取 [fromDay, toDay] 闭区间内的全部记录（按天文件逐个读取）。
  Future<List<PracticeEvent>> loadRange({
    required String fromDay,
    required String toDay,
  });

  /// 追加一条记录：写入 [PracticeEvent.day] 对应的当天文件。
  Future<void> append(PracticeEvent event);
}

/// main() 注入（与 ContentRepository 同风格）。
final recordStoreProvider = Provider<RecordStore>((ref) {
  throw UnimplementedError('请在 main() 中 override recordStoreProvider');
});
```

- [x] **步骤 4：实现 `lib/core/record/json_record_store.dart`**

```dart
import 'dart:convert';
import 'dart:io';

import 'practice_event.dart';
import 'record_store.dart';

/// 按天 JSON 文件实现：`<root>/YYYY-MM-DD.json`，内容为事件数组。
///
/// 损坏兜底（规格 §10.3）：单日文件解析失败 → 重命名 `.bad` 保留现场、
/// 跳过该日，其余日期照常加载。
class JsonRecordStore implements RecordStore {
  JsonRecordStore({required this.root});

  final Directory root;

  static final RegExp _dayFile = RegExp(r'^(\d{4}-\d{2}-\d{2})\.json$');

  @override
  Future<List<PracticeEvent>> loadRange({
    required String fromDay,
    required String toDay,
  }) async {
    if (!root.existsSync()) return const [];
    final result = <PracticeEvent>[];
    final files = root
        .listSync()
        .whereType<File>()
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final file in files) {
      final name = file.uri.pathSegments.last;
      final match = _dayFile.firstMatch(name);
      if (match == null) continue;
      final day = match.group(1)!;
      if (day.compareTo(fromDay) < 0 || day.compareTo(toDay) > 0) continue;
      result.addAll(_readDay(file));
    }
    return result;
  }

  @override
  Future<void> append(PracticeEvent event) async {
    root.createSync(recursive: true);
    final file = File(
      '${root.path}${Platform.pathSeparator}${event.day}.json',
    );
    final existing = file.existsSync() ? _readDay(file) : <PracticeEvent>[];
    existing.add(event);
    await file.writeAsString(
      jsonEncode(existing.map((e) => e.toJson()).toList()),
    );
  }

  /// 读取单日文件；损坏 → 重命名 .bad + 返回空列表。
  List<PracticeEvent> _readDay(File file) {
    try {
      final raw = file.readAsStringSync();
      if (raw.trim().isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) throw const FormatException('记录文件不是数组');
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(PracticeEvent.fromJson)
          .toList();
    } catch (_) {
      _quarantine(file);
      return const [];
    }
  }

  void _quarantine(File file) {
    try {
      final bad = File('${file.path}.bad');
      if (bad.existsSync()) bad.deleteSync();
      file.renameSync(bad.path);
    } catch (_) {
      // 隔离失败不阻塞加载。
    }
  }
}
```

- [x] **步骤 5：运行测试验证通过**

运行：`flutter test test/record_store_test.dart -v`
预期：PASS（4 个用例）。

- [x] **步骤 6：Commit**

```bash
git add lib/core/record/record_store.dart lib/core/record/json_record_store.dart test/record_store_test.dart
git commit -m "feat(record): 按天 JSON 记录仓库" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 4：词库模型与 8 词资产

**文件：**
- 创建：`lib/content/models/word.dart`
- 创建：`lib/content/word_bank_repository.dart`
- 创建：`assets/content/words/index.json`
- 创建：`assets/content/words/food.json`
- 创建：`assets/content/words/fruit.json`
- 修改：`pubspec.yaml`（assets 增加 `assets/content/words/`；**本任务先不加 cards 目录，任务 6 再添加**）
- 测试：`test/word_bank_test.dart`

- [x] **步骤 1：编写失败的测试 `test/word_bank_test.dart`**

```dart
import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/content/models/word.dart';
import 'package:ai4asd/content/word_bank_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('WordCategory 解析与 WordBank 索引', () {
    final category = WordCategory.fromJson(const {
      'categoryId': 'food',
      'name': '食物',
      'words': [
        {
          'wordId': 'food_binggan',
          'name': '饼干',
          'aliases': ['饼饼'],
          'image': 'assets/content/cards/food_binggan.png',
          'tier': 2,
        },
        {
          'wordId': 'food_suannai',
          'name': '酸奶',
          'disabled': true,
        },
      ],
    });
    final bank = WordBank([category]);
    expect(bank.words.length, 2);
    expect(bank.byId('food_binggan')?.name, '饼干');
    expect(bank.byId('food_suannai')?.disabled, isTrue);
    expect(bank.byId('missing'), isNull);
    // ofTier 过滤停用词。
    expect(bank.ofTier(2).map((w) => w.wordId), ['food_binggan']);
  });

  test('真实 assets：加载 8 个词、2 个类别', () async {
    final bank = await const AssetWordBankRepository().load();
    expect(bank.categories.length, 2);
    expect(bank.words.length, 8);
    expect(bank.words.every((w) => w.tier == 2), isTrue);
    expect(bank.words.every((w) => w.image != null), isTrue);
    expect(bank.categories.map((c) => c.categoryId).toSet(), {'food', 'fruit'});
  });
}
```

- [x] **步骤 2：运行测试验证失败**

运行：`flutter test test/word_bank_test.dart -v`
预期：FAIL，报错 `word.dart not found`。

- [x] **步骤 3：实现 `lib/content/models/word.dart`**

```dart
/// 词条（规格 §7.1）。
class Word {
  const Word({
    required this.wordId,
    required this.name,
    required this.categoryId,
    this.aliases = const [],
    this.image,
    this.audio,
    this.tier = 2,
    this.disabled = false,
  });

  final String wordId;
  final String name;
  final String categoryId;

  /// 孩子的说法（如「饼饼」），二期 ASR 匹配用。
  final List<String> aliases;

  /// 图卡资源（assets 路径或 cards/ 相对路径，缺省走占位图）。
  final String? image;

  /// 词音（一期静默降级，二期接家长录音 / TTS）。
  final String? audio;

  /// 档位：1 单词萌芽 / 2 单词扩展 / 3 短句。
  final int tier;

  /// 临时停用标记（规格 §12：不删数据）。
  final bool disabled;

  factory Word.fromJson(
    Map<String, dynamic> json, {
    required String categoryId,
  }) {
    return Word(
      wordId: json['wordId']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      categoryId: json['categoryId']?.toString() ?? categoryId,
      aliases: (json['aliases'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      image: _str(json['image']),
      audio: _str(json['audio']),
      tier: (json['tier'] as num?)?.toInt() ?? 2,
      disabled: json['disabled'] == true,
    );
  }

  static String? _str(Object? v) {
    final s = v?.toString().trim();
    return (s == null || s.isEmpty) ? null : s;
  }
}

class WordCategory {
  const WordCategory({
    required this.categoryId,
    required this.name,
    required this.words,
  });

  final String categoryId;
  final String name;
  final List<Word> words;

  factory WordCategory.fromJson(Map<String, dynamic> json) {
    final categoryId = json['categoryId']?.toString() ?? '';
    return WordCategory(
      categoryId: categoryId,
      name: json['name']?.toString() ?? categoryId,
      words: (json['words'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map((w) => Word.fromJson(w, categoryId: categoryId))
          .toList(),
    );
  }
}

/// 全部词库（按语义类别分组）。
class WordBank {
  const WordBank(this.categories);

  final List<WordCategory> categories;

  List<Word> get words => [for (final c in categories) ...c.words];

  Word? byId(String wordId) {
    for (final w in words) {
      if (w.wordId == wordId) return w;
    }
    return null;
  }

  List<Word> ofTier(int tier) =>
      words.where((w) => w.tier == tier && !w.disabled).toList();

  List<Word> ofCategory(String categoryId) {
    for (final c in categories) {
      if (c.categoryId == categoryId) return c.words;
    }
    return const [];
  }
}
```

- [x] **步骤 4：实现 `lib/content/word_bank_repository.dart`**

```dart
import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models/word.dart';

/// 词库仓库：assets/content/words/index.json 列出全部类别文件。
abstract class WordBankRepository {
  Future<WordBank> load();
}

class AssetWordBankRepository implements WordBankRepository {
  const AssetWordBankRepository();

  @override
  Future<WordBank> load() async {
    final indexRaw =
        await rootBundle.loadString('assets/content/words/index.json');
    final index = jsonDecode(indexRaw) as Map<String, dynamic>;
    final ids = (index['categoryIds'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList();
    final categories = <WordCategory>[];
    for (final id in ids) {
      final raw = await rootBundle.loadString('assets/content/words/$id.json');
      categories.add(
        WordCategory.fromJson(jsonDecode(raw) as Map<String, dynamic>),
      );
    }
    return WordBank(categories);
  }
}

final wordBankRepositoryProvider = Provider<WordBankRepository>(
  (ref) => const AssetWordBankRepository(),
);

final wordBankProvider = FutureProvider<WordBank>(
  (ref) => ref.watch(wordBankRepositoryProvider).load(),
);
```

- [x] **步骤 5：创建词库资产（8 词，两个类别各 4 词）**

`assets/content/words/index.json`：

```json
{
  "categoryIds": ["food", "fruit"]
}
```

`assets/content/words/food.json`：

```json
{
  "categoryId": "food",
  "name": "食物",
  "words": [
    {
      "wordId": "food_binggan",
      "name": "饼干",
      "aliases": ["饼饼"],
      "image": "assets/content/cards/food_binggan.png",
      "audio": "assets/audio/words/food_binggan.mp3",
      "tier": 2
    },
    {
      "wordId": "food_suannai",
      "name": "酸奶",
      "aliases": ["奶"],
      "image": "assets/content/cards/food_suannai.png",
      "audio": "assets/audio/words/food_suannai.mp3",
      "tier": 2
    },
    {
      "wordId": "food_miantiao",
      "name": "面条",
      "aliases": ["面面"],
      "image": "assets/content/cards/food_miantiao.png",
      "audio": "assets/audio/words/food_miantiao.mp3",
      "tier": 2
    },
    {
      "wordId": "food_mifan",
      "name": "米饭",
      "aliases": ["饭饭"],
      "image": "assets/content/cards/food_mifan.png",
      "audio": "assets/audio/words/food_mifan.mp3",
      "tier": 2
    }
  ]
}
```

`assets/content/words/fruit.json`：

```json
{
  "categoryId": "fruit",
  "name": "水果",
  "words": [
    {
      "wordId": "fruit_pingguo",
      "name": "苹果",
      "aliases": ["果果"],
      "image": "assets/content/cards/fruit_pingguo.png",
      "audio": "assets/audio/words/fruit_pingguo.mp3",
      "tier": 2
    },
    {
      "wordId": "fruit_xiangjiao",
      "name": "香蕉",
      "aliases": ["蕉蕉"],
      "image": "assets/content/cards/fruit_xiangjiao.png",
      "audio": "assets/audio/words/fruit_xiangjiao.mp3",
      "tier": 2
    },
    {
      "wordId": "fruit_juzi",
      "name": "橘子",
      "aliases": ["橘橘"],
      "image": "assets/content/cards/fruit_juzi.png",
      "audio": "assets/audio/words/fruit_juzi.mp3",
      "tier": 2
    },
    {
      "wordId": "fruit_putao",
      "name": "葡萄",
      "aliases": ["葡葡"],
      "image": "assets/content/cards/fruit_putao.png",
      "audio": "assets/audio/words/fruit_putao.mp3",
      "tier": 2
    }
  ]
}
```

- [x] **步骤 6：修改 `pubspec.yaml` 的 assets 段**

```yaml
  assets:
    - assets/content/catalog.json
    - assets/content/courses/
    - assets/content/icons/
    - assets/content/words/
```

- [x] **步骤 7：运行测试验证通过**

运行：`flutter test test/word_bank_test.dart -v`
预期：PASS（2 个用例，第二个用例真的从 assets 读出 8 个词）。

- [x] **步骤 8：Commit**

```bash
git add lib/content/models/word.dart lib/content/word_bank_repository.dart assets/content/words pubspec.yaml test/word_bank_test.dart
git commit -m "feat(content): 词库模型与 8 词资产" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 5：规则排课引擎

**文件：**
- 创建：`lib/core/plan/day_utils.dart`
- 创建：`lib/core/plan/reinforcers.dart`
- 创建：`lib/core/plan/plan_models.dart`
- 创建：`lib/core/plan/scheduler.dart`
- 测试：`test/plan_engine_test.dart`

- [x] **步骤 1：编写失败的测试 `test/plan_engine_test.dart`**

```dart
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/content/models/word.dart';
import 'package:ai4asd/core/plan/plan_models.dart';
import 'package:ai4asd/core/plan/reinforcers.dart';
import 'package:ai4asd/core/plan/scheduler.dart';
import 'package:ai4asd/core/record/mastery_evaluator.dart';
import 'package:ai4asd/core/record/practice_event.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';

Word word(String id, String category) => Word(
      wordId: id,
      name: id,
      categoryId: category,
    );

WordBank bank({
  int food = 4,
  int fruit = 4,
}) =>
    WordBank([
      WordCategory(
        categoryId: 'food',
        name: '食物',
        words: [for (var i = 0; i < food; i++) word('food_$i', 'food')],
      ),
      WordCategory(
        categoryId: 'fruit',
        name: '水果',
        words: [for (var i = 0; i < fruit; i++) word('fruit_$i', 'fruit')],
      ),
    ]);

Map<String, WordStatus> statuses(WordBank b, WordStatus status) =>
    {for (final w in b.words) w.wordId: status};

PracticeEvent sayEvent(String day, String target) => PracticeEvent(
      ts: '${day}T10:00:00.000',
      day: day,
      taskType: 'say',
      targetId: target,
      promptLevel: PromptLevel.p,
    );

DailyPlan plan({
  required WordBank b,
  Map<String, WordStatus>? status,
  List<PracticeEvent> recent = const [],
  List<DayCompletion> completions = const [],
  int dayIndex = 1,
}) =>
    planFor(
      day: '2026-12-12',
      dayIndex: dayIndex,
      child: ChildState(
        tier: 2,
        wordStatus: status ?? statuses(b, WordStatus.unlearned),
      ),
      recent: recent,
      bank: b,
      recentCompletions: completions,
      rng: math.Random(42),
    );

void main() {
  test('每天必有 mand 任务，且只有一个', () {
    final p = plan(b: bank());
    expect(p.taskOf(TaskType.mand), isNotNull);
    expect(p.tasks.where((t) => t.type == TaskType.mand).length, 1);
    expect(p.taskOf(TaskType.mand)!.roundTarget, 8);
    expect(p.taskOf(TaskType.mand)!.reinforcers.length, 3);
  });

  test('8 个未学词 → 选满 8 个，不重复', () {
    final b = bank();
    final p = plan(b: b);
    final items = p.taskOf(TaskType.say)!.items;
    expect(items.length, 8);
    expect(items.toSet().length, 8);
  });

  test('5 学习中 + 3 未学 → 5/3 配比', () {
    final b = bank(food: 5, fruit: 3);
    final status = <String, WordStatus>{
      ...statuses(b, WordStatus.unlearned),
      for (var i = 0; i < 5; i++) 'food_$i': WordStatus.learning,
    };
    final p = plan(b: b, status: status);
    final items = p.taskOf(TaskType.say)!.items;
    final learning = items.where((id) => id.startsWith('food_')).length;
    final unlearned = items.where((id) => id.startsWith('fruit_')).length;
    expect(learning, 5);
    expect(unlearned, 3);
  });

  test('同类别连续不超过 4 个', () {
    final b = bank(food: 5, fruit: 3);
    final p = plan(b: b);
    final items = p.taskOf(TaskType.say)!.items;
    for (var i = 4; i < items.length; i++) {
      final category = b.byId(items[i])!.categoryId;
      final run = items.skip(i - 3).take(4).every(
            (id) => b.byId(id)!.categoryId == category,
          );
      expect(run, isFalse, reason: '位置 $i 出现 5 连排');
    }
  });

  test('连续 3 天未完成 → 次日减 1 个词', () {
    final b = bank();
    final p = plan(
      b: b,
      completions: const [
        DayCompletion(day: '2026-12-09', done: 1, total: 2),
        DayCompletion(day: '2026-12-10', done: 0, total: 2),
        DayCompletion(day: '2026-12-11', done: 1, total: 2),
      ],
    );
    expect(p.taskOf(TaskType.say)!.items.length, 7);
  });

  test('恢复完成 3 天后加回 8 个', () {
    final b = bank();
    final p = plan(
      b: b,
      completions: const [
        DayCompletion(day: '2026-12-01', done: 0, total: 2),
        DayCompletion(day: '2026-12-02', done: 0, total: 2),
        DayCompletion(day: '2026-12-03', done: 0, total: 2),
        DayCompletion(day: '2026-12-09', done: 2, total: 2),
        DayCompletion(day: '2026-12-10', done: 2, total: 2),
        DayCompletion(day: '2026-12-11', done: 2, total: 2),
      ],
    );
    expect(p.taskOf(TaskType.say)!.items.length, 8);
  });

  test('已掌握词 3 天未复习 → 至少抽 1 个复习', () {
    final b = bank();
    final status = <String, WordStatus>{
      ...statuses(b, WordStatus.unlearned),
      'food_0': WordStatus.mastered,
    };
    final p = plan(
      b: b,
      status: status,
      recent: [sayEvent('2026-12-01', 'food_0')],
    );
    expect(p.taskOf(TaskType.say)!.items, contains('food_0'));
  });

  test('全部已掌握且无记录 → 仍有 say 词（复习 1 个），不崩溃', () {
    final b = bank();
    final p = plan(b: b, status: statuses(b, WordStatus.mastered));
    expect(p.taskOf(TaskType.say)!.items.length, 1);
  });

  test('强化学列表按 dayIndex 轮换', () {
    final b = bank();
    final p1 = plan(b: b, dayIndex: 1);
    final p2 = plan(b: b, dayIndex: 2);
    expect(
      p1.taskOf(TaskType.mand)!.reinforcers,
      isNot(equals(p2.taskOf(TaskType.mand)!.reinforcers)),
    );
    expect(defaultReinforcers.length, greaterThan(3));
  });
}
```

- [x] **步骤 2：运行测试验证失败**

运行：`flutter test test/plan_engine_test.dart -v`
预期：FAIL，报错 `scheduler.dart not found`。

- [x] **步骤 3：实现 `lib/core/plan/day_utils.dart`**

```dart
/// 日期串工具：统一 YYYY-MM-DD，并用 UTC 解析避免夏令时/时区误差。
String dayString(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

DateTime parseDay(String day) {
  final parts = day.split('-');
  return DateTime.utc(
    int.parse(parts[0]),
    int.parse(parts[1]),
    int.parse(parts[2]),
  );
}

String shiftDay(String day, int deltaDays) =>
    dayString(parseDay(day).add(Duration(days: deltaDays)));

int dayIndexSince(String firstDay, String day) =>
    parseDay(day).difference(parseDay(firstDay)).inDays + 1;
```

- [x] **步骤 4：实现 `lib/core/plan/reinforcers.dart`**

```dart
/// 强化物（家长从清单里挑 2~3 样孩子当下真想要的东西，规格 §5.2）。
class Reinforcer {
  const Reinforcer({required this.id, required this.name});

  final String id;
  final String name;
}

/// 一期默认清单（家长可在要哪个任务里改选；二期可加自定义）。
const List<Reinforcer> defaultReinforcers = [
  Reinforcer(id: 'r_biscuit', name: '饼干'),
  Reinforcer(id: 'r_bubble', name: '泡泡'),
  Reinforcer(id: 'r_car', name: '小汽车'),
  Reinforcer(id: 'r_yogurt', name: '酸奶'),
  Reinforcer(id: 'r_blocks', name: '积木'),
  Reinforcer(id: 'r_video', name: '动画片'),
  Reinforcer(id: 'r_ball', name: '球'),
  Reinforcer(id: 'r_sticker', name: '贴纸'),
];
```

- [x] **步骤 5：实现 `lib/core/plan/plan_models.dart`**

```dart
import '../record/mastery_evaluator.dart';
import 'reinforcers.dart';

enum TaskType {
  say('认一认'),
  mand('要哪个'),
  instruction('听指令');

  const TaskType(this.label);
  final String label;

  static TaskType? tryParse(String? raw) {
    for (final t in TaskType.values) {
      if (t.name == raw) return t;
    }
    return null;
  }
}

/// 当日任务（规格 §8 输出结构）。
class PlanTask {
  const PlanTask({
    required this.type,
    this.items = const [],
    this.targetMinutes = 5,
    this.roundTarget = 0,
    this.reinforcers = const [],
  });

  final TaskType type;

  /// say / instruction：wordId 列表（顺序即出题顺序）。
  final List<String> items;

  final int targetMinutes;

  /// mand：目标轮数（8）。
  final int roundTarget;

  /// mand：预选强化物 id（2~3 个）。
  final List<String> reinforcers;

  factory PlanTask.fromJson(Map<String, dynamic> json) => PlanTask(
        type: TaskType.tryParse(json['type']?.toString()) ?? TaskType.say,
        items: (json['items'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(),
        targetMinutes: (json['targetMinutes'] as num?)?.toInt() ?? 5,
        roundTarget: (json['roundTarget'] as num?)?.toInt() ?? 0,
        reinforcers: (json['reinforcers'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'items': items,
        'targetMinutes': targetMinutes,
        'roundTarget': roundTarget,
        'reinforcers': reinforcers,
      };
}

class DailyPlan {
  const DailyPlan({
    required this.day,
    required this.dayIndex,
    required this.tasks,
  });

  final String day;
  final int dayIndex;
  final List<PlanTask> tasks;

  PlanTask? taskOf(TaskType type) {
    for (final t in tasks) {
      if (t.type == type) return t;
    }
    return null;
  }

  int get totalMinutes => tasks.fold(0, (sum, t) => sum + t.targetMinutes);

  factory DailyPlan.fromJson(Map<String, dynamic> json) => DailyPlan(
        day: json['day']?.toString() ?? '',
        dayIndex: (json['dayIndex'] as num?)?.toInt() ?? 1,
        tasks: (json['tasks'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(PlanTask.fromJson)
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'day': day,
        'dayIndex': dayIndex,
        'tasks': tasks.map((t) => t.toJson()).toList(),
      };
}

/// 排课输入的孩子状态：档位 + 词状态 + 强化物清单（规格 §8）。
class ChildState {
  const ChildState({
    required this.tier,
    required this.wordStatus,
    this.reinforcers = defaultReinforcers,
  });

  final int tier;
  final Map<String, WordStatus> wordStatus;
  final List<Reinforcer> reinforcers;

  WordStatus statusOf(String wordId) =>
      wordStatus[wordId] ?? WordStatus.unlearned;
}

/// 一天的计划完成情况（用于「连续 3 天未完成 → 减 1 词」）。
class DayCompletion {
  const DayCompletion({
    required this.day,
    required this.done,
    required this.total,
  });

  final String day;
  final int done;
  final int total;

  /// 完成定义：完成数 ≥ min(2, 任务数)（规格 §8 规则 5）。
  bool get isComplete => done >= (total < 2 ? total : 2);

  factory DayCompletion.fromJson(Map<String, dynamic> json) => DayCompletion(
        day: json['day']?.toString() ?? '',
        done: (json['done'] as num?)?.toInt() ?? 0,
        total: (json['total'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {'day': day, 'done': done, 'total': total};
}
```

- [x] **步骤 6：实现 `lib/core/plan/scheduler.dart`**

```dart
import 'dart:math' as math;

import '../../content/models/word.dart';
import '../record/mastery_evaluator.dart';
import '../record/practice_event.dart';
import 'day_utils.dart';
import 'plan_models.dart';
import 'reinforcers.dart';

/// 排课规则引擎（规格 §8）：纯函数、无 IO、可独立测试。
///
/// 一期只生成 say + mand 两件事；instruction 在二期加入时扩充分支即可。
DailyPlan planFor({
  required String day,
  required int dayIndex,
  required ChildState child,
  required List<PracticeEvent> recent,
  required WordBank bank,
  required List<DayCompletion> recentCompletions,
  math.Random? rng,
}) {
  final random = rng ?? math.Random(day.hashCode);
  final target =
      _sayTarget(recentCompletions.where((d) => d.day != day).toList());

  var pool =
      bank.words.where((w) => w.tier == child.tier && !w.disabled).toList();
  if (pool.isEmpty) {
    pool = bank.words.where((w) => !w.disabled).toList();
  }
  if (pool.isEmpty) {
    throw StateError('词库为空，无法排课');
  }

  final mastered = <Word>[];
  final learning = <Word>[];
  final unlearned = <Word>[];
  for (final w in pool) {
    switch (child.statusOf(w.wordId)) {
      case WordStatus.mastered:
        mastered.add(w);
      case WordStatus.learning:
        learning.add(w);
      case WordStatus.unlearned:
        unlearned.add(w);
    }
  }

  final review = _reviewWords(mastered, recent, day);
  final picked = <Word>[];
  // 只排「学习中 + 新词 + 1 个复习」；不用已掌握词凑数（避免浪费时间）。
  var total = math.min(
    target,
    learning.length + unlearned.length + (review.isEmpty ? 0 : 1),
  );
  if (total == 0) total = math.min(1, pool.length);
  if (review.isNotEmpty) picked.add(review.first);

  final remaining = total - picked.length;
  final learningQuota = (remaining * 0.7).floor();
  final newQuota = remaining - learningQuota;
  _takeInto(picked, learning, learningQuota, random);
  _takeInto(picked, unlearned, newQuota, random);
  var shortfall = total - picked.length;
  if (shortfall > 0) {
    shortfall -= _takeInto(picked, learning, shortfall, random);
  }
  if (shortfall > 0) {
    shortfall -= _takeInto(picked, unlearned, shortfall, random);
  }
  if (shortfall > 0) {
    _takeInto(picked, mastered, shortfall, random);
  }

  final ordered = _interleaveByCategory(picked);
  final reinforcers = _pickReinforcers(child.reinforcers, dayIndex);

  return DailyPlan(
    day: day,
    dayIndex: dayIndex,
    tasks: [
      PlanTask(
        type: TaskType.say,
        items: ordered.map((w) => w.wordId).toList(),
        targetMinutes: 5,
      ),
      PlanTask(
        type: TaskType.mand,
        targetMinutes: 5,
        roundTarget: 8,
        reinforcers: reinforcers,
      ),
    ],
  );
}

/// 连续 3 天未完成 → 减 1 词；恢复完成 3 天后加回（规格 §8 规则 5）。
/// 只统计有完成记录的日子：整天没打开 App 不算「未完成」。
int _sayTarget(List<DayCompletion> history) {
  var target = 8;
  var incompleteRun = 0;
  var completeRun = 0;
  final sorted = [...history]..sort((a, b) => a.day.compareTo(b.day));
  for (final d in sorted) {
    if (d.isComplete) {
      completeRun++;
      incompleteRun = 0;
      if (completeRun >= 3) target = 8;
    } else {
      incompleteRun++;
      completeRun = 0;
      if (incompleteRun >= 3) target = 7;
    }
  }
  return target;
}

/// 已掌握词每 3 天抽 1 个复习（规格 §8 规则 3）。
/// 返回按「最久未复习」升序排列的候选，调用方只取第 1 个。
List<Word> _reviewWords(
  List<Word> mastered,
  List<PracticeEvent> recent,
  String day,
) {
  if (mastered.isEmpty) return const [];
  final cutoff = parseDay(day).subtract(const Duration(days: 3));
  final lastSeen = <String, DateTime>{};
  for (final e in recent) {
    if (e.taskType != 'say') continue;
    final ts = DateTime.tryParse(e.ts);
    if (ts == null) continue;
    final prev = lastSeen[e.targetId];
    if (prev == null || ts.isAfter(prev)) lastSeen[e.targetId] = ts;
  }
  final due = mastered.where((w) {
    final seen = lastSeen[w.wordId];
    return seen == null ||
        seen.isBefore(cutoff) ||
        seen.isAtSameMomentAs(cutoff);
  }).toList()
    ..sort((a, b) {
      final at = lastSeen[a.wordId] ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bt = lastSeen[b.wordId] ?? DateTime.fromMillisecondsSinceEpoch(0);
      return at.compareTo(bt);
    });
  return due;
}

int _takeInto(
  List<Word> picked,
  List<Word> source,
  int count,
  math.Random random,
) {
  if (count <= 0) return 0;
  final pickedIds = picked.map((w) => w.wordId).toSet();
  final candidates = source
      .where((w) => !pickedIds.contains(w.wordId))
      .toList()
    ..shuffle(random);
  final take = math.min(count, candidates.length);
  picked.addAll(candidates.take(take));
  return take;
}

/// 同类词轮转（规格 §8 规则 4）：每次优先取剩余最多的类别，
/// 剩余数相同时优先换类别；已连续 4 个同类时强制换类（无可换时放宽）。
List<Word> _interleaveByCategory(List<Word> words) {
  final byCategory = <String, List<Word>>{};
  for (final w in words) {
    byCategory.putIfAbsent(w.categoryId, () => []).add(w);
  }
  final categories = byCategory.keys.toList()..sort();
  final result = <Word>[];
  String? lastCategory;
  var runLength = 0;
  while (result.length < words.length) {
    String? chosen;
    var bestRemaining = -1;
    for (final c in categories) {
      final remaining = byCategory[c]!.length;
      if (remaining == 0) continue;
      if (runLength >= 4 && c == lastCategory) continue;
      final better = remaining > bestRemaining ||
          (remaining == bestRemaining &&
              c != lastCategory &&
              (chosen == null || chosen == lastCategory));
      if (better) {
        chosen = c;
        bestRemaining = remaining;
      }
    }
    if (chosen == null) {
      for (final c in categories) {
        if (byCategory[c]!.isNotEmpty) {
          chosen = c;
          break;
        }
      }
    }
    if (chosen == null) break;
    final word = byCategory[chosen]!.removeAt(0);
    result.add(word);
    if (chosen == lastCategory) {
      runLength++;
    } else {
      lastCategory = chosen;
      runLength = 1;
    }
  }
  return result;
}

List<String> _pickReinforcers(List<Reinforcer> all, int dayIndex) {
  final source = all.isEmpty ? defaultReinforcers : all;
  if (source.isEmpty) return const [];
  final start = dayIndex % source.length;
  return List.generate(
    math.min(3, source.length),
    (i) => source[(start + i) % source.length].id,
  );
}
```

- [x] **步骤 7：运行测试验证通过**

运行：`flutter test test/plan_engine_test.dart -v`
预期：PASS（9 个用例）。

- [x] **步骤 8：Commit**

```bash
git add lib/core/plan test/plan_engine_test.dart
git commit -m "feat(plan): 规则排课引擎" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 6：8 张 ARASAAC 图卡与署名

**文件：**
- 创建：`tools/fetch_word_cards.dart`
- 创建：`assets/content/cards/food_binggan.png` 等 8 张（运行工具生成）
- 创建：`assets/content/cards/ATTRIBUTION.md`
- 修改：`pubspec.yaml`（assets 增加 `assets/content/cards/`）

- [x] **步骤 1：编写图卡抓取工具 `tools/fetch_word_cards.dart`**

```dart
import 'dart:convert';
import 'dart:io';

/// 8 个基础词的 ARASAAC 图卡抓取（一次性工具，可复用于二期批量）。
///
/// 用法（项目根目录）：dart run tools/fetch_word_cards.dart
/// 输出：assets/content/cards/<wordId>.png
///
/// 口径：搜索 API 取第一条结果；中文检索不对时，改 terms 里的检索词重跑，
/// 并人工抽查每张图。ARASAAC 署名见 assets/content/cards/ATTRIBUTION.md。
const Map<String, String> terms = {
  'food_binggan': '饼干',
  'food_suannai': '酸奶',
  'food_miantiao': '面条',
  'food_mifan': '米饭',
  'fruit_pingguo': '苹果',
  'fruit_xiangjiao': '香蕉',
  'fruit_juzi': '橘子',
  'fruit_putao': '葡萄',
};

Future<void> main() async {
  final client = HttpClient();
  final outDir = Directory('assets/content/cards')
    ..createSync(recursive: true);
  try {
    for (final entry in terms.entries) {
      final id = await _search(client, entry.value);
      if (id == null) {
        stderr.writeln('未找到「${entry.value}」（${entry.key}），跳过');
        continue;
      }
      final bytes = await _download(client, id);
      final file =
          File('${outDir.path}${Platform.pathSeparator}${entry.key}.png');
      await file.writeAsBytes(bytes);
      stdout.writeln('已下载 ${file.path} ←「${entry.value}」pictogram $id');
    }
  } finally {
    client.close(force: true);
  }
}

Future<int?> _search(HttpClient client, String term) async {
  final uri = Uri.parse(
    'https://api.arasaac.org/v1/pictograms/zh/search/${Uri.encodeComponent(term)}',
  );
  final request = await client.getUrl(uri);
  request.headers.set(
    HttpHeaders.userAgentHeader,
    'ai4asd-asset-fetcher/1.0',
  );
  final response = await request.close();
  final body = await response.transform(utf8.decoder).join();
  if (response.statusCode != 200) {
    stderr.writeln('搜索失败 ${response.statusCode}：$term');
    return null;
  }
  final decoded = jsonDecode(body);
  if (decoded is! List || decoded.isEmpty) return null;
  final first = decoded.first;
  if (first is! Map) return null;
  final rawId = first['_id'];
  return rawId is num ? rawId.toInt() : int.tryParse('$rawId');
}

Future<List<int>> _download(HttpClient client, int id) async {
  final uri = Uri.parse('https://static.arasaac.org/pictograms/$id/${id}_500.png');
  final request = await client.getUrl(uri);
  request.headers.set(
    HttpHeaders.userAgentHeader,
    'ai4asd-asset-fetcher/1.0',
  );
  final response = await request.close();
  if (response.statusCode != 200) {
    throw HttpException('图片下载失败：$uri（${response.statusCode}）');
  }
  return response.fold<List<int>>(<int>[], (acc, chunk) => acc..addAll(chunk));
}
```

- [x] **步骤 2：运行工具下载 8 张图**

运行：`dart run tools/fetch_word_cards.dart`
预期：输出 8 行「已下载 ... ←「词」pictogram N」；`assets/content/cards/` 下出现 8 个 PNG。

若某词输出「未找到」：把 `terms` 里该词换成更具体的检索词（如「苏打饼干」「原味酸奶」），重跑；仍无结果则该词先用占位图，不阻塞后续任务。

- [x] **步骤 3：人工抽查 8 张图**

用 Read 工具逐张打开 `assets/content/cards/*.png`，确认图与词对应（饼干不是蛋糕、苹果不是番茄等）。不对就改 `terms` 重跑该词。

- [x] **步骤 4：创建 `assets/content/cards/ATTRIBUTION.md`**

```markdown
# 图卡素材署名

本目录下的 8 张象形图来自 ARASAAC（https://arasaac.org）：

- 许可：CC BY-NC-SA 4.0（署名 - 非商业性使用 - 相同方式共享）
- 作者：Sergio Palao
- 版权：Government of Aragón（西班牙阿拉贡政府）

本项目为个人自用（非商业）。若将来商用，需按 CC BY-NC-SA 重新评估授权，
或替换为自绘 / 家长拍照素材（设计规格 §7.2、§15）。
```

- [x] **步骤 5：修改 `pubspec.yaml` 的 assets 段**

```yaml
  assets:
    - assets/content/catalog.json
    - assets/content/courses/
    - assets/content/icons/
    - assets/content/words/
    - assets/content/cards/
```

- [x] **步骤 6：验证 assets 可加载**

运行：`flutter test test/word_bank_test.dart -v`
预期：PASS（词库仍能加载；此时卡片文件已存在）。

再运行一次完整测试确认没有资源目录缺失问题：

运行：`flutter test`
预期：现有测试全绿（任务 1~5 新增的测试也全绿）。

- [x] **步骤 7：Commit**

```bash
git add tools/fetch_word_cards.dart assets/content/cards pubspec.yaml
git commit -m "chore(assets): ARASAAC 8 词图卡与署名" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 7：引擎支持家长判定与轻反馈

**文件：**
- 修改：`lib/features/training/engine/answer_payload.dart`
- 修改：`lib/features/training/engine/judging.dart`
- 修改：`lib/features/training/engine/round_engine_state.dart`
- 修改：`lib/features/training/engine/round_engine.dart`
- 创建：`lib/features/training/widgets/light_feedback_overlay.dart`
- 修改：`lib/features/training/widgets/training_scaffold.dart`
- 测试：`test/judging_test.dart`、`test/round_engine_test.dart`

- [x] **步骤 1：在 `test/judging_test.dart` 末尾追加失败用例**

在文件末尾的 `group(...)` 之后、`main()` 的右括号之前追加：

```dart
  group('家长判定（PromptAnswer）', () {
    final round = TrainingRound.fromJson(const {
      'templateKey': 'sayWord',
      'contentKey': 'say',
      'questionString': '这是什么？',
      'questionCards': [
        {'label': '饼干', 'isCorrect': true},
      ],
    });

    test('P/E 视为完成', () {
      expect(
        judgeRound(round, const PromptAnswer(PromptLevel.p)).kind,
        VerdictKind.correct,
      );
      expect(
        judgeRound(round, const PromptAnswer(PromptLevel.e)).kind,
        VerdictKind.correct,
      );
    });

    test('F 视为跳过', () {
      expect(
        judgeRound(round, const PromptAnswer(PromptLevel.f)).kind,
        VerdictKind.skipped,
      );
    });
  });
```

同时在 `test/judging_test.dart` 顶部补 import（`answer_payload.dart` 已有则跳过，只加 `prompt_level.dart`）：

```dart
import 'package:ai4asd/core/speech/prompt_level.dart';
```

- [x] **步骤 2：在 `test/round_engine_test.dart` 末尾追加失败用例**

在 `main()` 的右括号之前追加：

```dart
  group('家长判定与轻反馈', () {
    CourseRoundSet sayPool({int count = 2}) => CourseRoundSet(
          courseId: 'today-say',
          categoryId: 'today',
          roundPool: [
            for (var i = 0; i < count; i++)
              TrainingRound.fromJson({
                'templateKey': 'sayWord',
                'contentKey': 'say',
                'questionString': '这是什么？',
                'questionCards': [
                  {'label': '词$i', 'isCorrect': true},
                ],
                'wordId': 'w_$i',
              }),
          ],
        );

    TrainingConfig sayConfig() => TrainingConfig(
          courseId: 'today-say',
          categoryId: 'today',
          mode: TrainingMode.teachEasy,
          selectedContents: const ['say'],
          cardCount: 1,
        );

    test('PromptAnswer(F) 直接跳过该回合且不计错误', () async {
      final container = await makeContainer();
      addTearDown(container.dispose);
      final engine = container.read(roundEngineProvider.notifier);
      engine.start(
        pool: sayPool(),
        config: sayConfig(),
        settingSaved: true,
        toast: (_) {},
      );

      engine.submitAnswer(const PromptAnswer(PromptLevel.f));
      final state = container.read(roundEngineProvider);
      expect(state.roundIndex, 1);
      expect(state.totalMistakes, 0);
      expect(state.phase, RoundPhase.roundActive);
    });

    test('lightFeedback=true：普通回合立即下一题，第 6 回合奖励动画后自动继续', () async {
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

      // 前 5 回合：900ms 正确音反馈后直接下一题（不进 hintRound）。
      for (var i = 0; i < 5; i++) {
        engine.submitAnswer(const PromptAnswer(PromptLevel.p));
        await Future<void>.delayed(const Duration(milliseconds: 1000));
        expect(container.read(roundEngineProvider).roundIndex, i + 1);
        expect(
          container.read(roundEngineProvider).phase,
          RoundPhase.roundActive,
        );
      }

      // 第 6 回合（最后一题）：播轻奖励动画，1.2s 后自动结束会话。
      engine.submitAnswer(const PromptAnswer(PromptLevel.e));
      await Future<void>.delayed(const Duration(milliseconds: 1000));
      expect(
        container.read(roundEngineProvider).phase,
        RoundPhase.hintRound,
      );
      await Future<void>.delayed(const Duration(milliseconds: 1300));
      expect(
        container.read(roundEngineProvider).phase,
        RoundPhase.sessionFinished,
      );
    });
  });
```

同时在 `test/round_engine_test.dart` 顶部补 import：

```dart
import 'package:ai4asd/core/speech/prompt_level.dart';
```

- [x] **步骤 3：运行测试验证失败**

运行：`flutter test test/judging_test.dart test/round_engine_test.dart -v`
预期：FAIL，编译错误 `PromptAnswer isn't defined`、`VerdictKind.skipped isn't defined`。

- [x] **步骤 4：修改 `lib/features/training/engine/answer_payload.dart`**

顶部加 import：

```dart
import '../../../core/speech/prompt_level.dart';
```

在文件末尾追加：

```dart
/// 家长判定（认一认 / 听指令线下形态）：直接把提示等级交给引擎。
/// P/E 视为完成，F 视为未完成并跳过该回合（不惩罚、不纠缠）。
class PromptAnswer extends AnswerPayload {
  const PromptAnswer(this.level);

  final PromptLevel level;
}
```

- [x] **步骤 5：修改 `lib/features/training/engine/judging.dart`**

把 `VerdictKind` 改为：

```dart
enum VerdictKind { correct, incorrect, skipped }
```

在 `AnswerVerdict` 中加：

```dart
  static const skipped = AnswerVerdict._(VerdictKind.skipped);
```

把 `judgeRound` 改为先处理家长判定：

```dart
AnswerVerdict judgeRound(TrainingRound round, AnswerPayload payload) {
  // 家长判定优先：不参与题型比对，P/E 完成、F 跳过。
  if (payload is PromptAnswer) {
    return payload.level.isCompleted
        ? AnswerVerdict.correct
        : AnswerVerdict.skipped;
  }
  final correct = switch (round.answerType) {
    AnswerType.stringEqual => _judgeString(round, payload),
    AnswerType.number => _judgeNumber(round, payload),
    AnswerType.sequence => _judgeSequence(round, payload),
    AnswerType.region => _judgeRegion(round, payload),
  };
  return correct ? AnswerVerdict.correct : AnswerVerdict.incorrect;
}
```

- [x] **步骤 6：修改 `lib/features/training/engine/round_engine_state.dart`**

加字段与 copyWith：

```dart
  const RoundEngineState({
    this.phase = RoundPhase.sessionLoading,
    this.session,
    this.roundIndex = 0,
    this.answerLocked = false,
    this.wrongAttemptsInRound = 0,
    this.hintVisible = false,
    this.lastVerdict,
    this.totalMistakes = 0,
    this.lightFeedback = false,
  });

  /// 轻反馈模式（今日计划内的屏幕任务）：答对后播表扬音 + 星星，
  /// 不弹「继续学习 / 更换内容」鼓励页，自动进入下一题。
  final bool lightFeedback;
```

在 `copyWith` 参数中加 `bool? lightFeedback`，并在构造中加：

```dart
      lightFeedback: lightFeedback ?? this.lightFeedback,
```

- [x] **步骤 7：修改 `lib/features/training/engine/round_engine.dart`**

在字段区加：

```dart
  bool _lightFeedback = false;
  Timer? _lightTimer;
```

在常量区加：

```dart
  static const Duration lightFeedbackWindow = Duration(milliseconds: 1200);
```

把 `start` 的签名与开头改为：

```dart
  void start({
    required CourseRoundSet pool,
    required TrainingConfig config,
    required bool settingSaved,
    bool lightFeedback = false,
    void Function(String message)? toast,
  }) {
    _disposed = false; // 同一实例被再次 start（重新进入任务）时复用。
    _pool = pool;
    _config = config;
    _toast = toast;
    _lightFeedback = lightFeedback;
    _audio = ref.read(audioServiceProvider);
    _autoHintEnabled = ref.read(settingsProvider).autoHint;
    _guard = AnswerGuard();
    state = state.copyWith(
      phase: RoundPhase.awaitingSetup,
      lightFeedback: lightFeedback,
    );
    if (settingSaved) {
      _beginSession();
    }
  }
```

把 `submitAnswer` 中判定后的分支改为（在 `_cancelNoAnswerTimer(); state = state.copyWith(answerLocked: true);` 之后）：

```dart
    final verdict = judgeRound(round, payload);
    if (verdict.kind == VerdictKind.skipped) {
      // F：不罚、不纠缠，直接下一题（认一认的「没说」档）。
      _feedbackTimer?.cancel();
      _lightTimer?.cancel();
      _advanceFromActive();
      return;
    }
    if (verdict.kind == VerdictKind.correct) {
      // 答对：正确音 + 随机表扬 + 掌声叠加。
      _audio?.playCorrect(round.answerYAudio ?? AudioAssets.correct);
      _audio?.playPraise(AudioAssets.praise);
      _audio?.playApplause(AudioAssets.applause);
      state = state.copyWith(lastVerdict: VerdictKind.correct);
      _feedbackTimer = Timer(feedbackWindow, () {
        if (_disposed) return;
        if (_lightFeedback && !_isRewardRound(state.roundIndex)) {
          // 反馈要轻（规格 §5.4）：音效已播，立刻下一题，不弹任何东西。
          state = state.copyWith(answerLocked: false);
          _advanceFromActive();
          return;
        }
        state = state.copyWith(
            phase: RoundPhase.hintRound, answerLocked: false);
        if (_lightFeedback) {
          // 每 6 回合一次星星奖励动画，随后自动继续。
          _lightTimer = Timer(lightFeedbackWindow, () {
            if (!_disposed) continueToNext();
          });
        }
      });
    } else {
```

（其余答错分支保持原样。）

在类中新增这两个成员/方法（放在 `_enterRound` 之前即可）：

```dart
  /// 今日计划内的轻反馈：每 [lightRewardEvery] 回合给一次星星动画。
  static const int lightRewardEvery = 6;

  bool _isRewardRound(int roundIndex) =>
      (roundIndex + 1) % lightRewardEvery == 0;

  /// 从当前回合直接推进（不经过 hintRound，不播奖励）。
  void _advanceFromActive() {
    final next = state.roundIndex + 1;
    if (state.hasMoreRounds) {
      _enterRound(next);
    } else {
      state = state.copyWith(
        phase: RoundPhase.sessionFinished,
        answerLocked: false,
        clearVerdict: true,
      );
    }
  }
```

把 `continueToNext` 开头改为：

```dart
  void continueToNext() {
    _lightTimer?.cancel();
    _lightTimer = null;
    if (_disposed || state.phase != RoundPhase.hintRound) return;
```

把 `_cleanup` 改为同时取消轻反馈计时器：

```dart
  void _cleanup() {
    _disposed = true;
    _noAnswerTimer?.cancel();
    _feedbackTimer?.cancel();
    _lightTimer?.cancel();
    _noAnswerTimer = null;
    _feedbackTimer = null;
    _lightTimer = null;
    _audio?.stopQuestion();
  }
```

- [x] **步骤 8：创建 `lib/features/training/widgets/light_feedback_overlay.dart`**

```dart
import 'package:material_ui/material_ui.dart';

/// 轻反馈（规格 §5.4）：星星 + 「真棒」，不弹按钮、不打断节奏。
/// 显示时长由引擎的 lightFeedbackWindow 控制，本组件无计时器。
class LightFeedbackOverlay extends StatelessWidget {
  const LightFeedbackOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.6, end: 1),
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutBack,
          builder: (context, scale, child) =>
              Transform.scale(scale: scale, child: child),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x22000000),
                  blurRadius: 12,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.star, size: 48, color: Color(0xFFFFC107)),
                Icon(Icons.star, size: 56, color: Color(0xFFFFC107)),
                Icon(Icons.star, size: 48, color: Color(0xFFFFC107)),
                SizedBox(width: 12),
                Text(
                  '真棒！',
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF5D4037),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
```

- [x] **步骤 9：修改 `lib/features/training/widgets/training_scaffold.dart`**

加 import：

```dart
import 'light_feedback_overlay.dart';
```

把 `hintRound` 的覆盖层改为：

```dart
            // 轻反馈模式（今日计划内的任务）：每 6 回合一次的星星奖励；
            // 自由练习保持原版「继续学习 / 更换内容」鼓励页。
            if (state.phase == RoundPhase.hintRound)
              state.lightFeedback
                  ? const LightFeedbackOverlay()
                  : HintRoundOverlay(
                      onContinue: engine.continueToNext,
                      onChangeSetting: engine.reopenSetup,
                    ),
```

- [x] **步骤 10：运行测试验证通过**

运行：`flutter test test/judging_test.dart test/round_engine_test.dart -v`
预期：PASS（原有引擎用例 + 新增 4 个用例全绿）。

- [x] **步骤 11：Commit**

```bash
git add lib/features/training/engine lib/features/training/widgets test/judging_test.dart test/round_engine_test.dart
git commit -m "feat(engine): 家长判定与轻反馈" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 8：sayWord 家长判定模板

**文件：**
- 创建：`lib/features/training/templates/say_word/say_word_template.dart`
- 修改：`lib/features/training/engine/template_registry.dart`
- 测试：`test/say_word_template_test.dart`

- [x] **步骤 1：编写失败的测试 `test/say_word_template_test.dart`**

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';
import 'package:ai4asd/features/training/engine/answer_guard.dart';
import 'package:ai4asd/features/training/engine/answer_payload.dart';
import 'package:ai4asd/features/training/engine/round_callbacks.dart';
import 'package:ai4asd/features/training/templates/say_word/say_word_template.dart';

class _FakeEngine implements RoundEngineApi {
  final List<AnswerPayload> submitted = [];
  int hints = 0;

  @override
  void submitAnswer(AnswerPayload payload) => submitted.add(payload);

  @override
  void requestHint() => hints++;
}

TrainingRound _round() => TrainingRound.fromJson(const {
      'templateKey': 'sayWord',
      'contentKey': 'say',
      'questionString': '这是什么？',
      'questionCards': [
        {'label': '饼干', 'url': null, 'isCorrect': true},
      ],
      'wordId': 'food_binggan',
    });

Future<void> _pump(
  WidgetTester tester,
  _FakeEngine engine, {
  VoidCallback? onHint,
}) async {
  final template = SayWordTemplate(onHint: onHint);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => template.build(
          context,
          RoundTemplateArgs(
            round: _round(),
            engine: engine,
            guard: AnswerGuard(),
            toast: (_) {},
          ),
        ),
      ),
    ),
  ));
}

void main() {
  testWidgets('三个判定按钮分别提交 P/E/F', (tester) async {
    final engine = _FakeEngine();
    await _pump(tester, engine);

    await tester.tap(find.text('说对了'));
    await tester.pump();
    expect((engine.submitted.single as PromptAnswer).level, PromptLevel.p);

    await tester.pump(const Duration(milliseconds: 400));
    engine.submitted.clear();
    await tester.tap(find.text('提示后说对'));
    await tester.pump();
    expect((engine.submitted.single as PromptAnswer).level, PromptLevel.e);

    await tester.pump(const Duration(milliseconds: 400));
    engine.submitted.clear();
    await tester.tap(find.text('没说'));
    await tester.pump();
    expect((engine.submitted.single as PromptAnswer).level, PromptLevel.f);
  });

  testWidgets('给提示：requestHint + onHint 各一次', (tester) async {
    final engine = _FakeEngine();
    var hintCalls = 0;
    await _pump(tester, engine, onHint: () => hintCalls++);

    await tester.tap(find.text('给提示'));
    await tester.pump();
    expect(engine.hints, 1);
    expect(hintCalls, 1);
  });

  testWidgets('300ms 内连点同一判定只提交一次', (tester) async {
    final engine = _FakeEngine();
    await _pump(tester, engine);

    await tester.tap(find.text('说对了'));
    await tester.tap(find.text('说对了'));
    await tester.pump();
    expect(engine.submitted.length, 1);
  });
}
```

- [x] **步骤 2：运行测试验证失败**

运行：`flutter test test/say_word_template_test.dart -v`
预期：FAIL，报错 `say_word_template.dart not found`。

- [x] **步骤 3：实现 `lib/features/training/templates/say_word/say_word_template.dart`**

```dart
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/speech/prompt_level.dart';
import '../../../../core/ui/placeholder_image.dart';
import '../../engine/answer_payload.dart';
import '../../engine/round_callbacks.dart';

/// 认一认模板（规格 §5.1）：一张大图卡 + 家长判定条。
///
/// 判定（家长点按，对应 ManualSpeechJudge 形态）：
/// - P 说对了（无提示）→ PromptAnswer(P)
/// - E 提示后说对 → 先「给提示」高亮 + 示范音，再记 E
/// - F 没说 → 记 F 并跳过该词（引擎直接下一题）
class SayWordTemplate extends RoundTemplate {
  const SayWordTemplate({this.onHint});

  /// 「给提示」附加动作（示范音播放等）；引擎侧高亮由 requestHint 负责。
  final VoidCallback? onHint;

  @override
  String get id => 'sayWord';

  @override
  Widget build(BuildContext context, RoundTemplateArgs args) =>
      _SayWordView(args: args, onHint: onHint);
}

class _SayWordView extends StatefulWidget {
  const _SayWordView({required this.args, this.onHint});

  final RoundTemplateArgs args;
  final VoidCallback? onHint;

  @override
  State<_SayWordView> createState() => _SayWordViewState();
}

class _SayWordViewState extends State<_SayWordView> {
  DateTime _lastJudge = DateTime.fromMillisecondsSinceEpoch(0);

  void _judge(PromptLevel level) {
    final now = DateTime.now();
    // 家长判定条 300ms 去抖（规格 §12）。
    if (now.difference(_lastJudge).inMilliseconds < 300) return;
    _lastJudge = now;
    widget.args.engine.submitAnswer(PromptAnswer(level));
  }

  void _hint() {
    widget.args.engine.requestHint();
    widget.onHint?.call();
  }

  @override
  Widget build(BuildContext context) {
    final args = widget.args;
    final round = args.round;
    final card = round.questionCards.isNotEmpty ? round.questionCards.first : null;
    final name = card?.label ?? round.answerString ?? '';
    final hinted = args.hintVisible;

    return Column(
      children: [
        const SizedBox(height: 8),
        Text(
          round.questionString,
          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
        ),
        Expanded(
          child: Center(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = math.min(
                      constraints.maxWidth,
                      constraints.maxHeight,
                    ) *
                    0.72;
                return AnimatedContainer(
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
                );
              },
            ),
          ),
        ),
        if (hinted)
          const Padding(
            padding: EdgeInsets.only(bottom: 4),
            child: Text(
              '看这张，听妈妈说：',
              style: TextStyle(fontSize: 18, color: Color(0xFFFF6F00)),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          child: Row(
            children: [
              OutlinedButton.icon(
                onPressed: _hint,
                icon: const Icon(Icons.lightbulb_outline),
                label: const Text('给提示'),
              ),
              const SizedBox(width: 12),
              Text(
                '家长看：$name',
                style: const TextStyle(
                  fontSize: 16,
                  color: Color(0xFF9E9E9E),
                ),
              ),
              const Spacer(),
              FilledButton(
                onPressed: () => _judge(PromptLevel.p),
                child: const Text('说对了'),
              ),
              const SizedBox(width: 12),
              FilledButton(
                onPressed: () => _judge(PromptLevel.e),
                child: const Text('提示后说对'),
              ),
              const SizedBox(width: 12),
              OutlinedButton(
                onPressed: () => _judge(PromptLevel.f),
                child: const Text('没说'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
```

- [x] **步骤 4：修改 `lib/features/training/engine/template_registry.dart`**

加 import：

```dart
import '../templates/say_word/say_word_template.dart';
```

在 `withDefaults()` 中注册：

```dart
    r.register(const SayWordTemplate());
```

- [x] **步骤 5：运行测试验证通过**

运行：`flutter test test/say_word_template_test.dart -v`
预期：PASS（3 个用例）。

- [x] **步骤 6：Commit**

```bash
git add lib/features/training/templates/say_word lib/features/training/engine/template_registry.dart test/say_word_template_test.dart
git commit -m "feat(say): 家长判定模板" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 9：今日状态与持久化

**文件：**
- 创建：`lib/core/clock.dart`
- 创建：`lib/core/record/mand_round_log.dart`
- 创建：`lib/features/today/today_state.dart`
- 创建：`lib/features/today/today_controller.dart`
- 修改：`lib/core/storage/storage_keys.dart`
- 测试：`test/today_controller_test.dart`、`test/support/test_data.dart`

- [x] **步骤 1：创建测试假数据 `test/support/test_data.dart`**

```dart
import 'package:ai4asd/content/models/word.dart';
import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/record/practice_event.dart';
import 'package:ai4asd/core/record/record_store.dart';

/// 内存记录仓库：测试用，行为与按天文件实现一致（按 day 过滤）。
class InMemoryRecordStore implements RecordStore {
  final List<PracticeEvent> events = [];

  @override
  Future<void> append(PracticeEvent event) async => events.add(event);

  @override
  Future<List<PracticeEvent>> loadRange({
    required String fromDay,
    required String toDay,
  }) async =>
      events
          .where((e) =>
              e.day.compareTo(fromDay) >= 0 && e.day.compareTo(toDay) <= 0)
          .toList();
}

/// 固定 8 词、2 类别，与真实 assets 同形。
WordBank testWordBank() => WordBank([
      WordCategory(
        categoryId: 'food',
        name: '食物',
        words: [
          for (var i = 0; i < 4; i++)
            Word(
              wordId: 'food_$i',
              name: ['饼干', '酸奶', '面条', '米饭'][i],
              categoryId: 'food',
              image: 'assets/content/cards/food_$i.png',
              audio: 'assets/audio/words/food_$i.mp3',
            ),
        ],
      ),
      WordCategory(
        categoryId: 'fruit',
        name: '水果',
        words: [
          for (var i = 0; i < 4; i++)
            Word(
              wordId: 'fruit_$i',
              name: ['苹果', '香蕉', '橘子', '葡萄'][i],
              categoryId: 'fruit',
              image: 'assets/content/cards/fruit_$i.png',
              audio: 'assets/audio/words/fruit_$i.mp3',
            ),
        ],
      ),
    ]);

class FakeWordBankRepository implements WordBankRepository {
  const FakeWordBankRepository();

  @override
  Future<WordBank> load() async => testWordBank();
}
```

- [x] **步骤 2：编写失败的测试 `test/today_controller_test.dart`**

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/core/clock.dart';
import 'package:ai4asd/core/plan/plan_models.dart';
import 'package:ai4asd/core/record/mand_round_log.dart';
import 'package:ai4asd/core/record/practice_event.dart';
import 'package:ai4asd/core/record/record_store.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/core/storage/storage_keys.dart';
import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/features/today/today_controller.dart';

import 'support/test_data.dart';

Future<ProviderContainer> makeContainer({
  Map<String, Object> prefsValues = const {},
  DateTime Function()? clock,
  InMemoryRecordStore? store,
}) async {
  SharedPreferences.setMockInitialValues(prefsValues);
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    recordStoreProvider.overrideWithValue(store ?? InMemoryRecordStore()),
    wordBankRepositoryProvider.overrideWithValue(const FakeWordBankRepository()),
    nowProvider.overrideWithValue(clock ?? () => DateTime(2026, 12, 12, 9)),
  ]);
  addTearDown(container.dispose);
  return container;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('首次使用：进入引导，不生成计划', () async {
    final container = await makeContainer();
    final state = await container.read(todayProvider.future);
    expect(state.onboarding, isTrue);
    expect(state.plan, isNull);
    expect(state.bank.words.length, 8);
  });

  test('完成引导：写入首日与已会词，生成两件事计划', () async {
    final container = await makeContainer();
    await container.read(todayProvider.future);
    await container.read(todayProvider.notifier).completeOnboarding({'food_0'});

    final state = container.read(todayProvider).value!;
    expect(state.onboarding, isFalse);
    expect(state.dayIndex, 1);
    expect(state.plan, isNotNull);
    expect(state.plan!.tasks.length, 2);
    expect(state.plan!.taskOf(TaskType.say)!.items.length, greaterThanOrEqualTo(1));
    expect(state.plan!.taskOf(TaskType.mand)!.roundTarget, 8);

    final prefs = container.read(sharedPrefsProvider);
    expect(prefs.getString(StorageKeys.profileFirstDay), '2026-12-12');
    expect(prefs.getStringList(StorageKeys.seedMasteredWords), ['food_0']);
  });

  test('认一认：逐词推进，走完即完成', () async {
    final container = await makeContainer();
    await container.read(todayProvider.future);
    await container.read(todayProvider.notifier).completeOnboarding({});

    final total = container.read(todayProvider).value!.sayWordCount;
    for (var i = 0; i < total; i++) {
      await container.read(todayProvider.notifier).advanceSay();
    }
    final state = container.read(todayProvider).value!;
    expect(state.say.cursor, total);
    expect(state.say.done, isTrue);
    expect(state.isComplete, isFalse); // mand 还没做
  });

  test('要哪个：写满 8 轮即完成；跳过也算完成', () async {
    final container = await makeContainer();
    await container.read(todayProvider.future);
    await container.read(todayProvider.notifier).completeOnboarding({});

    final total = container.read(todayProvider).value!.mandRoundTarget;
    final log = <MandRoundLog>[];
    for (var i = 0; i < total; i++) {
      log.add(MandRoundLog(
        level: PromptLevel.p,
        reinforcerId: 'r_biscuit',
        ts: '2026-12-12T10:0$i:00.000',
      ));
      await container
          .read(todayProvider.notifier)
          .recordMandRound(List.of(log), const ['r_biscuit', 'r_bubble']);
    }
    var state = container.read(todayProvider).value!;
    expect(state.mand.done, isTrue);
    expect(state.spontaneousCount, 8);

    final container2 = await makeContainer();
    await container2.read(todayProvider.future);
    await container2.read(todayProvider.notifier).completeOnboarding({});
    await container2.read(todayProvider.notifier).skipMand();
    state = container2.read(todayProvider).value!;
    expect(state.mand.skipped, isTrue);
    expect(state.mand.finished, isTrue);
  });

  test('跨天：重新生成计划，dayIndex+1，旧完成记录留档', () async {
    var now = DateTime(2026, 12, 12, 9);
    final container = await makeContainer(clock: () => now);
    await container.read(todayProvider.future);
    await container.read(todayProvider.notifier).completeOnboarding({});

    now = DateTime(2026, 12, 13, 9);
    container.invalidate(todayProvider);
    final state = await container.read(todayProvider.future);
    expect(state.day, '2026-12-13');
    expect(state.dayIndex, 2);
    expect(state.say.cursor, 0);
    expect(state.say.done, isFalse);

    final prefs = container.read(sharedPrefsProvider);
    expect(prefs.getString(StorageKeys.todayCompletions), contains('2026-12-12'));
  });
}
```

- [x] **步骤 3：运行测试验证失败**

运行：`flutter test test/today_controller_test.dart -v`
预期：FAIL，报错 `nowProvider not found` / `today_controller.dart not found`。

- [x] **步骤 4：创建 `lib/core/clock.dart`**

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 当前时间（测试可 override 固定时间，避免跨天/时钟抖动）。
final nowProvider = Provider<DateTime Function()>((ref) => DateTime.now);
```

- [x] **步骤 5：创建 `lib/core/record/mand_round_log.dart`**

```dart
import '../speech/prompt_level.dart';

/// 提要求任务的一轮结果（用于续做与结算，不直接落 PracticeEvent 文件）。
class MandRoundLog {
  const MandRoundLog({
    required this.level,
    required this.ts,
    this.reinforcerId,
  });

  final PromptLevel level;
  final String? reinforcerId;
  final String ts;

  factory MandRoundLog.fromJson(Map<String, dynamic> json) => MandRoundLog(
        level: PromptLevel.tryParse(json['level']?.toString()) ??
            PromptLevel.f,
        reinforcerId: json['reinforcerId']?.toString(),
        ts: json['ts']?.toString() ?? '',
      );

  Map<String, dynamic> toJson() => {
        'level': level.code,
        'reinforcerId': reinforcerId,
        'ts': ts,
      };
}
```

- [x] **步骤 6：修改 `lib/core/storage/storage_keys.dart`**

在 `profile.*` 区加：

```dart
  static const profileFirstDay = 'profile.firstDay';
```

在文件末尾前的「其他」区加：

```dart
  // ---- words.* ----
  static const seedMasteredWords = 'words.seedMastered';

  // ---- settings.tier ----
  static const settingsTier = 'settings.tier';

  // ---- today.*（当日计划与进度，跨天重算） ----
  static const todayDay = 'today.day';
  static const todayPlan = 'today.plan';
  static const todaySayCursor = 'today.sayCursor';
  static const todaySayDone = 'today.sayDone';
  static const todayMandDone = 'today.mandDone';
  static const todayMandSkipped = 'today.mandSkipped';
  static const todayMandLog = 'today.mandLog';
  static const todayMandReinforcers = 'today.mandReinforcers';
  static const todayCompletions = 'today.completions';
```

- [x] **步骤 7：创建 `lib/features/today/today_state.dart`**

```dart
import '../../content/models/word.dart';
import '../../core/plan/plan_models.dart';
import '../../core/plan/reinforcers.dart';
import '../../core/record/mand_round_log.dart';
import '../../core/record/mastery_evaluator.dart';
import '../../core/record/practice_event.dart';
import '../../core/speech/prompt_level.dart';

/// 单个任务的进度。
class TaskProgress {
  const TaskProgress({
    this.done = false,
    this.skipped = false,
    this.cursor = 0,
  });

  final bool done;
  final bool skipped;

  /// say：已判定词数；mand：已完成轮数（无 log 时兜底）。
  final int cursor;

  /// 完成或跳过都算「今天这件事结束了」。
  bool get finished => done || skipped;

  TaskProgress copyWith({bool? done, bool? skipped, int? cursor}) =>
      TaskProgress(
        done: done ?? this.done,
        skipped: skipped ?? this.skipped,
        cursor: cursor ?? this.cursor,
      );
}

/// 今日运行时状态（由 TodayController 构建，UI 只读）。
class TodayState {
  const TodayState({
    required this.day,
    required this.dayIndex,
    required this.bank,
    required this.wordStatus,
    this.plan,
    this.say = const TaskProgress(),
    this.mand = const TaskProgress(),
    this.mandLog = const [],
    this.mandReinforcers = const [],
    this.recentEvents = const [],
    this.reinforcers = defaultReinforcers,
    this.onboarding = false,
  });

  final String day;
  final int dayIndex;
  final WordBank bank;
  final Map<String, WordStatus> wordStatus;
  final DailyPlan? plan;
  final TaskProgress say;
  final TaskProgress mand;
  final List<MandRoundLog> mandLog;
  final List<String> mandReinforcers;
  final List<PracticeEvent> recentEvents;
  final List<Reinforcer> reinforcers;
  final bool onboarding;

  /// say 任务的目标词（保持计划顺序）。
  List<Word> get sayWords {
    final ids = plan?.taskOf(TaskType.say)?.items ?? const <String>[];
    final result = <Word>[];
    for (final id in ids) {
      final word = bank.byId(id);
      if (word != null) result.add(word);
    }
    return result;
  }

  int get sayWordCount =>
      plan?.taskOf(TaskType.say)?.items.length ?? 0;

  int get mandRoundTarget => plan?.taskOf(TaskType.mand)?.roundTarget ?? 8;

  /// 提要求任务的主动说出次数（P 档）。
  int get spontaneousCount =>
      mandLog.where((e) => e.level == PromptLevel.p).length;

  /// 已完成/已跳过的任务数（跳过不计失败）。
  int get completedCount =>
      (say.finished ? 1 : 0) + (mand.finished ? 1 : 0);

  int get plannedCount => plan?.tasks.length ?? 0;

  /// 今日是否收工（所有任务完成或跳过）。
  bool get isComplete =>
      plan != null && say.finished && mand.finished;

  TodayState copyWith({
    String? day,
    int? dayIndex,
    WordBank? bank,
    Map<String, WordStatus>? wordStatus,
    DailyPlan? plan,
    TaskProgress? say,
    TaskProgress? mand,
    List<MandRoundLog>? mandLog,
    List<String>? mandReinforcers,
    List<PracticeEvent>? recentEvents,
    List<Reinforcer>? reinforcers,
    bool? onboarding,
  }) =>
      TodayState(
        day: day ?? this.day,
        dayIndex: dayIndex ?? this.dayIndex,
        bank: bank ?? this.bank,
        wordStatus: wordStatus ?? this.wordStatus,
        plan: plan ?? this.plan,
        say: say ?? this.say,
        mand: mand ?? this.mand,
        mandLog: mandLog ?? this.mandLog,
        mandReinforcers: mandReinforcers ?? this.mandReinforcers,
        recentEvents: recentEvents ?? this.recentEvents,
        reinforcers: reinforcers ?? this.reinforcers,
        onboarding: onboarding ?? this.onboarding,
      );
}
```

- [x] **步骤 8：创建 `lib/features/today/today_controller.dart`**

```dart
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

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
    final prefs = ref.read(sharedPrefsProvider);
    final store = ref.read(recordStoreProvider);
    final bank = await ref.watch(wordBankProvider.future);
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

  /// 首次使用：写入首日与已会词，生成今天的计划。
  Future<void> completeOnboarding(Set<String> seededWordIds) async {
    final s = state.value;
    if (s == null) return;
    final prefs = ref.read(sharedPrefsProvider);
    final statuses =
        MasteryEvaluator.evaluateAll(s.bank.words, s.recentEvents, seededWordIds);
    final plan = planFor(
      day: s.day,
      dayIndex: 1,
      child: ChildState(
        tier: prefs.getInt(StorageKeys.settingsTier, fallback: 2),
        wordStatus: statuses,
        reinforcers: s.reinforcers,
      ),
      recent: s.recentEvents,
      bank: s.bank,
      recentCompletions: _readCompletions(prefs),
    );
    await prefs.setString(StorageKeys.profileFirstDay, s.day);
    await prefs.setStringList(
      StorageKeys.seedMasteredWords,
      seededWordIds.toList(),
    );
    await _resetTodayKeys(prefs, plan);
    await _writeCompletion(prefs, plan, 0);
    state = AsyncData(s.copyWith(
      onboarding: false,
      dayIndex: 1,
      plan: plan,
      wordStatus: statuses,
      say: const TaskProgress(),
      mand: const TaskProgress(),
      mandLog: const [],
    ));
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
    await prefs.setStringList(
      StorageKeys.todayMandReinforcers,
      reinforcers,
    );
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
  Future<void> skipMand() async {
    final s = state.value;
    if (s == null || s.plan == null) return;
    final next = s.copyWith(mand: s.mand.copyWith(skipped: true));
    state = AsyncData(next);
    final prefs = ref.read(sharedPrefsProvider);
    await prefs.setBool(StorageKeys.todayMandSkipped, true);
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
    await prefs.setString(
      StorageKeys.todayPlan,
      jsonEncode(plan.toJson()),
    );
    await prefs.setInt(StorageKeys.todaySayCursor, 0);
    await prefs.setBool(StorageKeys.todaySayDone, false);
    await prefs.setBool(StorageKeys.todayMandDone, false);
    await prefs.setBool(StorageKeys.todayMandSkipped, false);
    await prefs.setString(StorageKeys.todayMandLog, '[]');
    await prefs.setStringList(StorageKeys.todayMandReinforcers, const []);
  }

  /// 写当日完成度（done/total），并只保留近 30 天。
  Future<void> _writeCompletion(
    PrefsService prefs,
    DailyPlan plan,
    int done,
  ) async {
    final map = _decodeCompletions(prefs.getString(StorageKeys.todayCompletions));
    map[plan.day] =
        DayCompletion(day: plan.day, done: done, total: plan.tasks.length);
    final cutoff = shiftDay(plan.day, -30);
    map.removeWhere((day, _) => day.compareTo(cutoff) < 0);
    await prefs.setString(
      StorageKeys.todayCompletions,
      jsonEncode({
        for (final e in map.entries) e.key: e.value.toJson(),
      }),
    );
  }

  List<DayCompletion> _readCompletions(PrefsService prefs) =>
      _decodeCompletions(prefs.getString(StorageKeys.todayCompletions))
          .values
          .toList();

  Map<String, DayCompletion> _decodeCompletions(String raw) {
    if (raw.isEmpty) return {};
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return {};
      return {
        for (final e in json.entries)
          if (e.value is Map<String, dynamic>)
            e.key: DayCompletion.fromJson(e.value as Map<String, dynamic>),
      };
    } catch (_) {
      return {};
    }
  }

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

final todayProvider =
    AsyncNotifierProvider<TodayController, TodayState>(TodayController.new);
```

- [x] **步骤 9：运行测试验证通过**

运行：`flutter test test/today_controller_test.dart -v`
预期：PASS（5 个用例）。

- [x] **步骤 10：Commit**

```bash
git add lib/core/clock.dart lib/core/record/mand_round_log.dart lib/core/storage/storage_keys.dart lib/features/today/today_state.dart lib/features/today/today_controller.dart test/support/test_data.dart test/today_controller_test.dart
git commit -m "feat(today): 今日状态与持久化" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 10：认一认任务页

**文件：**
- 创建：`lib/core/speech/speech_judge.dart`
- 创建：`lib/features/say/say_screen.dart`
- 测试：`test/say_screen_test.dart`

- [x] **步骤 1：编写失败的测试 `test/say_screen_test.dart`**

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/core/audio/silent_audio_service.dart';
import 'package:ai4asd/core/clock.dart';
import 'package:ai4asd/core/record/record_store.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';
import 'package:ai4asd/core/speech/speech_judge.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/features/say/say_screen.dart';
import 'package:ai4asd/features/today/today_controller.dart';

import 'support/test_data.dart';

Future<ProviderContainer> _pumpSay(
  WidgetTester tester, {
  required InMemoryRecordStore store,
  SpeechJudge? judge,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    recordStoreProvider.overrideWithValue(store),
    wordBankRepositoryProvider.overrideWithValue(const FakeWordBankRepository()),
    audioServiceProvider.overrideWithValue(SilentAudioService()),
    nowProvider.overrideWithValue(() => DateTime(2026, 12, 12, 9)),
    speechJudgeProvider.overrideWithValue(judge ?? const ManualSpeechJudge()),
  ]);
  addTearDown(container.dispose);

  // 先完成引导，生成今日计划。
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

void main() {
  testWidgets('认一认：判定记录落盘、游标推进、8 词后完成', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpSay(tester, store: store);

    final total = container.read(todayProvider).value!.sayWordCount;
    for (var i = 0; i < total; i++) {
      expect(find.text('说对了'), findsOneWidget);
      await tester.tap(find.text('说对了'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2300));
    }

    expect(find.text('认一认完成！'), findsOneWidget);
    expect(store.events.where((e) => e.taskType == 'say').length, total);
    expect(
      store.events.every((e) => e.promptLevel.code == 'P'),
      isTrue,
    );
    expect(container.read(todayProvider).value!.say.done, isTrue);
  });

  testWidgets('中途退出后从下一词续做', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpSay(tester, store: store);

    // 判定 3 个词。
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('说对了'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2300));
    }
    expect(container.read(todayProvider).value!.say.cursor, 3);

    // 重新进入（模拟退出后返回）：直接重建页面。
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: SayScreen()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('第 4/8 词'), findsOneWidget);
  });

  testWidgets('SpeechJudge 返回 P 时自动判定（二期 ASR 省点击）', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpSay(
      tester,
      store: store,
      judge: const _AutoPJudge(),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(store.events.length, 1);
    expect(store.events.single.promptLevel.code, 'P');
    expect(container.read(todayProvider).value!.say.cursor, 1);
  });
}

class _AutoPJudge implements SpeechJudge {
  const _AutoPJudge();

  @override
  Future<PromptLevel?> judge({
    required String targetWord,
    required List<String> aliases,
  }) async =>
      PromptLevel.p;
}
```

- [x] **步骤 2：运行测试验证失败**

运行：`flutter test test/say_screen_test.dart -v`
预期：FAIL，报错 `speech_judge.dart not found` / `say_screen.dart not found`。

- [x] **步骤 3：创建 `lib/core/speech/speech_judge.dart`**

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'prompt_level.dart';

/// 语音判定抽象（规格 §10.1）。识别结果永不作为最终判定者：
/// - 一期 ManualSpeechJudge 永远返回 null → 家长点按；
/// - 二期 ASR 命中目标词/别名时返回 P（仅省点击），不匹配仍问家长。
abstract class SpeechJudge {
  Future<PromptLevel?> judge({
    required String targetWord,
    required List<String> aliases,
  });
}

class ManualSpeechJudge implements SpeechJudge {
  const ManualSpeechJudge();

  @override
  Future<PromptLevel?> judge({
    required String targetWord,
    required List<String> aliases,
  }) async =>
      null;
}

final speechJudgeProvider = Provider<SpeechJudge>(
  (ref) => const ManualSpeechJudge(),
);
```

- [x] **步骤 4：创建 `lib/features/say/say_screen.dart`**

```dart
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../content/content_repository.dart';
import '../../content/models/training_mode.dart';
import '../../content/models/training_round.dart';
import '../../content/models/word.dart';
import '../../core/audio/audio_assets.dart';
import '../../core/plan/plan_models.dart';
import '../../core/record/practice_event.dart';
import '../../core/record/record_store.dart';
import '../../core/speech/prompt_level.dart';
import '../../core/speech/speech_judge.dart';
import '../today/today_controller.dart';
import '../today/today_state.dart';
import '../training/engine/answer_guard.dart';
import '../training/engine/answer_payload.dart';
import '../training/engine/round_callbacks.dart';
import '../training/engine/round_engine.dart';
import '../training/engine/round_engine_state.dart';
import '../training/engine/session_assembler.dart';
import '../training/templates/say_word/say_word_template.dart';
import '../training/widgets/light_feedback_overlay.dart';

/// 认一认任务页（规格 §5.1）：把计划里的词做成 sayWord 回合，
/// 家长逐词判定 P/E/F，事件立即落盘，游标推进 → 退出可续做。
class SayScreen extends ConsumerStatefulWidget {
  const SayScreen({super.key});

  @override
  ConsumerState<SayScreen> createState() => _SayScreenState();
}

class _SayScreenState extends ConsumerState<SayScreen> {
  static final AnswerGuard _fallbackGuard = AnswerGuard();

  bool _started = false;
  bool _alreadyDone = false;
  bool _completedMarked = false;
  String _day = '';
  int _startCursor = 0;
  int _total = 0;
  List<Word> _words = const [];
  DateTime _shownAt = DateTime.now();
  int _lastRoundIndex = -1;

  RoundEngine get _engine => ref.read(roundEngineProvider.notifier);

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(todayProvider);
    final engineState = ref.watch(roundEngineProvider);

    ref.listen<int>(
      roundEngineProvider.select((s) => s.roundIndex),
      (previous, next) {
        if (next != _lastRoundIndex) {
          _lastRoundIndex = next;
          _shownAt = DateTime.now();
          _tryAutoJudge();
        }
      },
    );

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: _exit),
        title: const Text('认一认'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 20),
            child: Center(
              child: Text(
                _progressText(engineState),
                style: const TextStyle(fontSize: 16),
              ),
            ),
          ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        data: (today) {
          if (!_started && !_alreadyDone) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _startOnce(today);
            });
          }
          if (_alreadyDone ||
              (_started &&
                  engineState.phase == RoundPhase.sessionFinished)) {
            _markCompleteOnce();
            return _SayFinishedView(
              total: _total == 0 ? today.sayWordCount : _total,
              onBack: () => Navigator.of(context).maybePop(),
            );
          }
          if (!_started) {
            return const Center(child: CircularProgressIndicator());
          }
          final round = engineState.currentRound;
          if (round == null) {
            return const Center(child: Text('回合数据缺失'));
          }
          final template = SayWordTemplate(onHint: _playHint);
          final args = RoundTemplateArgs(
            round: round,
            engine: _RecordingEngine(_engine, _record),
            guard: _engine.guardOrNull ?? _fallbackGuard,
            toast: _toast,
            hintVisible: engineState.hintVisible,
          );
          final done = _startCursor + engineState.roundIndex;
          return Column(
            children: [
              LinearProgressIndicator(
                value: _total == 0 ? 0 : done / _total,
                minHeight: 6,
              ),
              Expanded(
                child: Stack(
                  children: [
                    IgnorePointer(
                      ignoring: engineState.phase != RoundPhase.roundActive ||
                          engineState.answerLocked,
                      child: template.build(context, args),
                    ),
                    if (engineState.phase == RoundPhase.hintRound)
                      const LightFeedbackOverlay(),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  String _progressText(RoundEngineState state) {
    if (!_started || _total == 0) return '';
    final index = (_startCursor + state.roundIndex + 1).clamp(1, _total);
    return '第 $index/$_total 词';
  }

  void _startOnce(TodayState today) {
    if (!mounted || _started || _alreadyDone) return;
    if (today.plan == null) {
      Navigator.of(context).maybePop();
      return;
    }
    _started = true;
    _day = today.day;
    _words = today.sayWords;
    _startCursor = today.say.cursor.clamp(0, _words.length);
    _total = _words.length;
    if (today.say.done || _startCursor >= _words.length) {
      setState(() {
        _started = false;
        _alreadyDone = true;
      });
      if (!today.say.done) {
        unawaited(ref.read(todayProvider.notifier).completeSay());
      }
      return;
    }

    final remaining = _words.sublist(_startCursor);
    final rounds = <TrainingRound>[];
    for (final word in remaining) {
      rounds.add(TrainingRound.fromJson({
        'templateKey': 'sayWord',
        // 全部回合共用 contentKey，教模式按它筛选且保持计划顺序。
        'contentKey': 'say',
        'questionString': '这是什么？',
        // 题干音是通用问句；词音只在「给提示」时播（避免变成提示）。
        'questionAudio': 'assets/audio/questions/what_is_this.mp3',
        'questionCards': [
          {
            'label': word.name,
            'url': word.image,
            'isCorrect': true,
          },
        ],
        'answerString': word.name,
        'wordId': word.wordId,
        'wordAudio': word.audio,
      }));
    }
    _engine.start(
      pool: CourseRoundSet(
        courseId: 'today-say',
        categoryId: 'today',
        roundPool: rounds,
      ),
      config: const TrainingConfig(
        courseId: 'today-say',
        categoryId: 'today',
        mode: TrainingMode.teachEasy,
        selectedContents: ['say'],
        cardCount: 1,
      ),
      settingSaved: true,
      lightFeedback: true,
      toast: _toast,
    );
    _shownAt = DateTime.now();
    _lastRoundIndex = 0;
    _tryAutoJudge();
  }

  void _record(PromptLevel level) {
    final round = ref.read(roundEngineProvider).currentRound;
    if (round == null) return;
    final wordId = round.extra['wordId']?.toString() ?? '';
    final now = DateTime.now();
    unawaited(ref.read(recordStoreProvider).append(PracticeEvent(
          ts: now.toIso8601String(),
          day: _day,
          taskType: TaskType.say.name,
          targetId: wordId,
          promptLevel: level,
          attempts: 1,
          durationMs: now.difference(_shownAt).inMilliseconds,
          skipped: level == PromptLevel.f,
        )));
    unawaited(ref.read(todayProvider.notifier).advanceSay());
  }

  Future<void> _tryAutoJudge() async {
    if (!mounted || !_started) return;
    final current = ref.read(roundEngineProvider);
    if (current.phase != RoundPhase.roundActive || current.answerLocked) {
      return;
    }
    final roundIndex = current.roundIndex;
    final round = current.currentRound;
    if (round == null) return;
    final wordId = round.extra['wordId']?.toString() ?? '';
    Word? word;
    for (final w in _words) {
      if (w.wordId == wordId) {
        word = w;
        break;
      }
    }
    if (word == null) return;
    final level = await ref.read(speechJudgeProvider).judge(
          targetWord: word.name,
          aliases: word.aliases,
        );
    if (!mounted || level == null) return;
    // 等待期间家长可能已手动判定：回合变了就不再自动提交。
    final latest = ref.read(roundEngineProvider);
    if (latest.phase != RoundPhase.roundActive ||
        latest.answerLocked ||
        latest.roundIndex != roundIndex) {
      return;
    }
    _record(level);
    _engine.submitAnswer(PromptAnswer(level));
  }

  /// 「给提示」：播该词的示范音（不是题干音，避免把词音当成提示提前播）。
  void _playHint() {
    final round = ref.read(roundEngineProvider).currentRound;
    if (round == null) return;
    final wordAudio = round.extra['wordAudio']?.toString();
    if (wordAudio == null || wordAudio.isEmpty) return;
    unawaited(ref.read(audioServiceProvider).playQuestion([wordAudio]));
  }

  void _markCompleteOnce() {
    if (_completedMarked) return;
    _completedMarked = true;
    // 不在 build 期间改 provider：放到下一帧。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(ref.read(todayProvider.notifier).completeSay());
      }
    });
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        duration: const Duration(milliseconds: 1500),
        behavior: SnackBarBehavior.floating,
      ));
  }

  void _exit() {
    _engine.exitSession();
    Navigator.of(context).maybePop();
  }
}

/// 记录钩子：模板提交 PromptAnswer 之前先落盘（引擎不感知记录层）。
class _RecordingEngine implements RoundEngineApi {
  _RecordingEngine(this._inner, this._onPrompt);

  final RoundEngineApi _inner;
  final void Function(PromptLevel level) _onPrompt;

  @override
  void submitAnswer(AnswerPayload payload) {
    if (payload is PromptAnswer) _onPrompt(payload.level);
    _inner.submitAnswer(payload);
  }

  @override
  void requestHint() => _inner.requestHint();
}

class _SayFinishedView extends StatelessWidget {
  const _SayFinishedView({required this.total, required this.onBack});

  final int total;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.star, size: 90, color: Color(0xFFFFC107)),
          const SizedBox(height: 16),
          const Text(
            '认一认完成！',
            style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text('今天练了 $total 个词。'),
          const SizedBox(height: 24),
          OutlinedButton(
            onPressed: onBack,
            child: const Text('返回今日计划'),
          ),
        ],
      ),
    );
  }
}
```

- [x] **步骤 5：运行测试验证通过**

运行：`flutter test test/say_screen_test.dart -v`
预期：PASS（3 个用例）。

- [x] **步骤 6：Commit**

```bash
git add lib/core/speech/speech_judge.dart lib/features/say test/say_screen_test.dart
git commit -m "feat(say): 认一认任务页" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 11：要哪个任务

**文件：**
- 创建：`lib/features/mand/mand_controller.dart`
- 创建：`lib/features/mand/mand_screen.dart`
- 测试：`test/mand_screen_test.dart`

- [x] **步骤 1：编写失败的测试 `test/mand_screen_test.dart`**

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/clock.dart';
import 'package:ai4asd/core/record/record_store.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/features/mand/mand_screen.dart';
import 'package:ai4asd/features/today/today_controller.dart';

import 'support/test_data.dart';

Future<ProviderContainer> _pumpMand(
  WidgetTester tester, {
  required InMemoryRecordStore store,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    recordStoreProvider.overrideWithValue(store),
    wordBankRepositoryProvider.overrideWithValue(const FakeWordBankRepository()),
    nowProvider.overrideWithValue(() => DateTime(2026, 12, 12, 9)),
  ]);
  addTearDown(container.dispose);

  await container.read(todayProvider.future);
  await container.read(todayProvider.notifier).completeOnboarding({});

  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: const MaterialApp(home: MandScreen()),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  return container;
}

void main() {
  testWidgets('选 2~3 样强化物 → 5 秒等待 → 主动说出记 P', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpMand(tester, store: store);

    // 计划预选 3 样，可直接开始。
    expect(find.text('要哪个'), findsWidgets);
    await tester.tap(find.text('开始'));
    await tester.pump();

    expect(find.text('别急着给，等他开口'), findsOneWidget);
    await tester.tap(find.text('主动说出'));
    await tester.pump();
    expect(find.text('马上给他！'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1600));
    expect(container.read(todayProvider).value!.mandLog.length, 1);
    expect(store.events.single.taskType, 'mand');
    expect(store.events.single.promptLevel.code, 'P');
  });

  testWidgets('5 秒没说出 → 提示建议出现', (tester) async {
    final store = InMemoryRecordStore();
    await _pumpMand(tester, store: store);
    await tester.tap(find.text('开始'));
    await tester.pump();

    await tester.pump(const Duration(seconds: 6));
    expect(find.textContaining('手势指一下'), findsOneWidget);
  });

  testWidgets('8 轮后完成；跳过顺延不计失败', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpMand(tester, store: store);
    await tester.tap(find.text('开始'));
    await tester.pump();

    for (var i = 0; i < 8; i++) {
      await tester.tap(find.text('主动说出'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1600));
    }
    expect(find.text('要哪个完成！'), findsOneWidget);
    expect(container.read(todayProvider).value!.mand.done, isTrue);

    // 另一容器验证跳过。
    final store2 = InMemoryRecordStore();
    final container2 = await _pumpMand(tester, store: store2);
    await tester.tap(find.text('跳过顺延'));
    await tester.pump();
    expect(container2.read(todayProvider).value!.mand.skipped, isTrue);
  });
}
```

- [x] **步骤 2：运行测试验证失败**

运行：`flutter test test/mand_screen_test.dart -v`
预期：FAIL，报错 `mand_screen.dart not found`。

- [x] **步骤 3：创建 `lib/features/mand/mand_controller.dart`**

```dart
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/plan/plan_models.dart';
import '../../core/record/mand_round_log.dart';
import '../../core/record/practice_event.dart';
import '../../core/record/record_store.dart';
import '../../core/speech/prompt_level.dart';
import '../today/today_controller.dart';

enum MandPhase { setup, waiting, prompted, feedback, finished }

/// 提要求任务状态（规格 §5.2）：
/// setup（选强化物）→ waiting（5 秒等待）→ prompted（5 秒后给提示建议）
/// → feedback（马上给他 / 下一轮）→ … → finished。
class MandState {
  const MandState({
    this.phase = MandPhase.setup,
    this.roundTarget = 8,
    this.secondsLeft = 5,
    this.selectedReinforcers = const [],
    this.log = const [],
    this.currentReinforcerId,
    this.message,
    this.skipped = false,
  });

  final MandPhase phase;
  final int roundTarget;
  final int secondsLeft;
  final List<String> selectedReinforcers;
  final List<MandRoundLog> log;
  final String? currentReinforcerId;
  final String? message;
  final bool skipped;

  int get completedRounds => log.length;
  int get pCount => log.where((e) => e.level == PromptLevel.p).length;
  int get eCount => log.where((e) => e.level == PromptLevel.e).length;
  int get fCount => log.where((e) => e.level == PromptLevel.f).length;

  MandState copyWith({
    MandPhase? phase,
    int? roundTarget,
    int? secondsLeft,
    List<String>? selectedReinforcers,
    List<MandRoundLog>? log,
    String? currentReinforcerId,
    String? message,
    bool clearMessage = false,
    bool? skipped,
  }) =>
      MandState(
        phase: phase ?? this.phase,
        roundTarget: roundTarget ?? this.roundTarget,
        secondsLeft: secondsLeft ?? this.secondsLeft,
        selectedReinforcers:
            selectedReinforcers ?? this.selectedReinforcers,
        log: log ?? this.log,
        currentReinforcerId:
            currentReinforcerId ?? this.currentReinforcerId,
        message: clearMessage ? null : (message ?? this.message),
        skipped: skipped ?? this.skipped,
      );
}

/// 要哪个：5 秒等待 + 8 轮或 5 分钟结束（规格 §5.2）。
class MandController extends Notifier<MandState> {
  Timer? _ticker;
  Timer? _feedbackTimer;
  DateTime _startedAt = DateTime.now();
  DateTime _roundStartedAt = DateTime.now();

  static const Duration roundWindow = Duration(seconds: 5);
  static const Duration sessionWindow = Duration(minutes: 5);
  static const Duration feedbackWindow = Duration(milliseconds: 1500);

  @override
  MandState build() {
    ref.onDispose(_cleanup);
    return const MandState();
  }

  /// 进入页面时调用：有历史日志 → 直接续做；否则停在选强化物。
  /// 无条件重置：同一 Notifier 实例被再次进入时也能从持久化日志恢复。
  void start({
    required List<String> selected,
    required List<MandRoundLog> log,
    required int roundTarget,
  }) {
    _cleanup();
    _startedAt = DateTime.now();
    state = MandState(
      phase: MandPhase.setup,
      roundTarget: roundTarget,
      selectedReinforcers: selected,
      log: log,
    );
    if (log.isNotEmpty) _beginRound();
  }

  void toggleReinforcer(String id) {
    if (state.phase != MandPhase.setup) return;
    final list = [...state.selectedReinforcers];
    if (list.contains(id)) {
      list.remove(id);
    } else {
      if (list.length >= 3) return;
      list.add(id);
    }
    state = state.copyWith(selectedReinforcers: list);
  }

  void confirmSetup() {
    if (state.phase != MandPhase.setup) return;
    if (state.selectedReinforcers.length < 2) return;
    unawaited(ref
        .read(todayProvider.notifier)
        .setMandReinforcers(state.selectedReinforcers));
    _beginRound();
  }

  void judge(PromptLevel level) {
    if (state.phase != MandPhase.waiting &&
        state.phase != MandPhase.prompted) {
      return;
    }
    _ticker?.cancel();
    final now = DateTime.now();
    final log = MandRoundLog(
      level: level,
      reinforcerId: state.currentReinforcerId,
      ts: now.toIso8601String(),
    );
    final nextLog = [...state.log, log];
    state = state.copyWith(
      phase: MandPhase.feedback,
      log: nextLog,
      message: level == PromptLevel.f ? '没关系，下一轮再试' : '马上给他！',
    );

    final day = ref.read(todayProvider).value?.day ?? '';
    unawaited(ref.read(recordStoreProvider).append(PracticeEvent(
          ts: now.toIso8601String(),
          day: day,
          taskType: TaskType.mand.name,
          targetId: log.reinforcerId ?? '',
          promptLevel: level,
          attempts: 1,
          durationMs: now.difference(_roundStartedAt).inMilliseconds,
          reinforcerId: log.reinforcerId,
        )));
    unawaited(ref
        .read(todayProvider.notifier)
        .recordMandRound(nextLog, state.selectedReinforcers));

    _feedbackTimer?.cancel();
    _feedbackTimer = Timer(feedbackWindow, () {
      if (state.completedRounds >= state.roundTarget) {
        _finish();
      } else {
        _beginRound();
      }
    });
  }

  /// 跳过顺延：当天不做，不计失败。
  void skip() {
    _cleanup();
    unawaited(ref.read(todayProvider.notifier).skipMand());
    state = state.copyWith(phase: MandPhase.finished, skipped: true);
  }

  void _beginRound() {
    if (state.completedRounds >= state.roundTarget) {
      _finish();
      return;
    }
    if (DateTime.now().difference(_startedAt) >= sessionWindow) {
      _finish();
      return;
    }
    if (state.selectedReinforcers.isEmpty) {
      state = state.copyWith(phase: MandPhase.setup);
      return;
    }
    _roundStartedAt = DateTime.now();
    state = state.copyWith(
      phase: MandPhase.waiting,
      secondsLeft: roundWindow.inSeconds,
      currentReinforcerId: state.selectedReinforcers[
          state.completedRounds % state.selectedReinforcers.length],
      clearMessage: true,
    );
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (state.phase != MandPhase.waiting) return;
      final left = state.secondsLeft - 1;
      if (left <= 0) {
        _ticker?.cancel();
        state = state.copyWith(phase: MandPhase.prompted, secondsLeft: 0);
      } else {
        state = state.copyWith(secondsLeft: left);
      }
    });
  }

  void _finish() {
    _ticker?.cancel();
    _feedbackTimer?.cancel();
    unawaited(ref.read(todayProvider.notifier).completeMand());
    state = state.copyWith(phase: MandPhase.finished);
  }

  void _cleanup() {
    _ticker?.cancel();
    _feedbackTimer?.cancel();
    _ticker = null;
    _feedbackTimer = null;
  }
}

final mandProvider =
    NotifierProvider<MandController, MandState>(MandController.new);
```

- [x] **步骤 4：创建 `lib/features/mand/mand_screen.dart`**

```dart
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/plan/plan_models.dart';
import '../../core/plan/reinforcers.dart';
import '../../core/speech/prompt_level.dart';
import '../today/today_controller.dart';
import '../today/today_state.dart';
import 'mand_controller.dart';

/// 要哪个任务页（规格 §5.2）：线下提要求，App 只负责等待计时、提示与记录。
class MandScreen extends ConsumerStatefulWidget {
  const MandScreen({super.key});

  @override
  ConsumerState<MandScreen> createState() => _MandScreenState();
}

class _MandScreenState extends ConsumerState<MandScreen> {
  bool _started = false;
  bool _alreadyDone = false;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(todayProvider);
    final state = ref.watch(mandProvider);

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).maybePop()),
        title: const Text('要哪个'),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        data: (today) {
          if (!_started && !_alreadyDone) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _startOnce(today);
            });
          }
          // 已完成（含刚做完）：只显示结算，不再启动会话。
          if (_alreadyDone || state.phase == MandPhase.finished) {
            final view = state.phase == MandPhase.finished
                ? state
                : MandState(
                    phase: MandPhase.finished,
                    skipped: today.mand.skipped,
                    log: today.mandLog,
                  );
            return _MandFinishedView(
              state: view,
              onBack: () => Navigator.of(context).maybePop(),
            );
          }
          if (!_started) {
            return const Center(child: CircularProgressIndicator());
          }
          switch (state.phase) {
            case MandPhase.setup:
              return _SetupView(state: state, today: today);
            case MandPhase.waiting:
            case MandPhase.prompted:
            case MandPhase.feedback:
              return _RoundView(state: state);
            case MandPhase.finished:
              return const SizedBox.shrink();
          }
        },
      ),
    );
  }

  void _startOnce(TodayState today) {
    if (!mounted || _started || _alreadyDone) return;
    // 已完成：不启动会话，直接展示结算。
    if (today.mand.finished) {
      setState(() => _alreadyDone = true);
      return;
    }
    setState(() => _started = true);
    final planReinforcers =
        today.plan?.taskOf(TaskType.mand)?.reinforcers ?? const <String>[];
    final selected =
        today.mandReinforcers.isNotEmpty ? today.mandReinforcers : planReinforcers;
    final effective = selected.isEmpty
        ? defaultReinforcers.take(3).map((r) => r.id).toList()
        : selected;
    ref.read(mandProvider.notifier).start(
          selected: effective,
          log: today.mandLog,
          roundTarget: today.mandRoundTarget,
        );
  }
}

class _SetupView extends ConsumerWidget {
  const _SetupView({required this.state, required this.today});

  final MandState state;
  final TodayState today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(mandProvider.notifier);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '选 2~3 样孩子现在真想要的东西',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text('放到看得见、够不着的地方。开始后 App 会计时 5 秒，别急着给。'),
          const SizedBox(height: 20),
          Expanded(
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final r in today.reinforcers)
                    FilterChip(
                      label: Text(r.name),
                      selected: state.selectedReinforcers.contains(r.id),
                      onSelected: (_) => notifier.toggleReinforcer(r.id),
                    ),
                ],
              ),
            ),
          ),
          Row(
            children: [
              OutlinedButton(
                onPressed: notifier.skip,
                child: const Text('跳过顺延'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: state.selectedReinforcers.length >= 2
                    ? notifier.confirmSetup
                    : null,
                child: const Text('开始'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RoundView extends ConsumerWidget {
  const _RoundView({required this.state});

  final MandState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(mandProvider.notifier);
    var reinforcerName = '';
    for (final r in defaultReinforcers) {
      if (r.id == state.currentReinforcerId) {
        reinforcerName = r.name;
        break;
      }
    }
    final enabled = state.phase == MandPhase.waiting ||
        state.phase == MandPhase.prompted;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '第 ${state.completedRounds + 1}/${state.roundTarget} 轮',
            style: const TextStyle(fontSize: 18, color: Color(0xFF8D6E63)),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '强化物：$reinforcerName',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (state.phase == MandPhase.waiting) ...[
                    Text(
                      '${state.secondsLeft}',
                      style: const TextStyle(
                        fontSize: 88,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFFF9800),
                      ),
                    ),
                    const Text(
                      '别急着给，等他开口',
                      style: TextStyle(fontSize: 24),
                    ),
                  ] else if (state.phase == MandPhase.prompted) ...[
                    const Text(
                      '给点提示：手势指一下 + 说首字',
                      style: TextStyle(fontSize: 24, color: Color(0xFFE65100)),
                    ),
                    const SizedBox(height: 8),
                    const Text('他说出来后，点下面的按钮记录。'),
                  ] else if (state.phase == MandPhase.feedback) ...[
                    Text(
                      state.message ?? '',
                      style: const TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF2E7D32),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (state.phase == MandPhase.feedback)
            const SizedBox.shrink()
          else
            Row(
              children: [
                OutlinedButton(
                  onPressed: notifier.skip,
                  child: const Text('跳过顺延'),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: enabled
                      ? () => notifier.judge(PromptLevel.p)
                      : null,
                  child: const Text('主动说出'),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: enabled
                      ? () => notifier.judge(PromptLevel.e)
                      : null,
                  child: const Text('提示后说出'),
                ),
                const SizedBox(width: 12),
                OutlinedButton(
                  onPressed: enabled
                      ? () => notifier.judge(PromptLevel.f)
                      : null,
                  child: const Text('没说'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _MandFinishedView extends StatelessWidget {
  const _MandFinishedView({required this.state, required this.onBack});

  final MandState state;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            state.skipped ? Icons.skip_next : Icons.emoji_events,
            size: 90,
            color: const Color(0xFFFFC107),
          ),
          const SizedBox(height: 16),
          Text(
            state.skipped ? '今天先跳过，明天再试' : '要哪个完成！',
            style: const TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          if (!state.skipped) ...[
            Text(
              '主动说出率 ${state.completedRounds == 0 ? 0 : (state.pCount * 100 / state.completedRounds).round()}%',
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '主动说出 ${state.pCount} 次 · 提示后 ${state.eCount} 次 · 没说 ${state.fCount} 次',
              style: const TextStyle(fontSize: 18),
            ),
          ],
          const SizedBox(height: 24),
          OutlinedButton(
            onPressed: onBack,
            child: const Text('返回今日计划'),
          ),
        ],
      ),
    );
  }
}
```

- [x] **步骤 5：运行测试验证通过**

运行：`flutter test test/mand_screen_test.dart -v`
预期：PASS（3 个用例）。

- [x] **步骤 6：Commit**

```bash
git add lib/features/mand test/mand_screen_test.dart
git commit -m "feat(mand): 要哪个任务" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 12：今日计划页与首次引导

**文件：**
- 创建：`lib/features/today/onboarding_view.dart`
- 创建：`lib/features/today/today_complete_view.dart`
- 创建：`lib/features/today/today_screen.dart`
- 测试：`test/today_screen_test.dart`

- [x] **步骤 1：编写失败的测试 `test/today_screen_test.dart`**

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/clock.dart';
import 'package:ai4asd/core/record/record_store.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/features/today/today_controller.dart';
import 'package:ai4asd/features/today/today_screen.dart';

import 'support/test_data.dart';

Future<ProviderContainer> _pumpToday(
  WidgetTester tester, {
  InMemoryRecordStore? store,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    recordStoreProvider.overrideWithValue(store ?? InMemoryRecordStore()),
    wordBankRepositoryProvider.overrideWithValue(const FakeWordBankRepository()),
    nowProvider.overrideWithValue(() => DateTime(2026, 12, 12, 9)),
  ]);
  addTearDown(container.dispose);

  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: const MaterialApp(home: TodayScreen()),
  ));
  await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets('首次使用显示引导，勾选后进入今日计划', (tester) async {
    final container = await _pumpToday(tester);

    expect(find.text('第一次使用'), findsOneWidget);
    expect(find.text('饼干'), findsOneWidget);

    await tester.tap(find.text('饼干'));
    await tester.tap(find.text('开始今天的训练'));
    await tester.pumpAndSettle();

    expect(find.text('第一次使用'), findsNothing);
    expect(find.text('认一认'), findsOneWidget);
    expect(find.text('要哪个'), findsOneWidget);
    expect(find.textContaining('第 1 天'), findsOneWidget);
    expect(
      container.read(todayProvider).value!.wordStatus['food_0'],
      isNotNull,
    );
  });

  testWidgets('中途退出后卡片显示进行中', (tester) async {
    final container = await _pumpToday(tester);
    await tester.tap(find.text('开始今天的训练'));
    await tester.pumpAndSettle();

    await container.read(todayProvider.notifier).advanceSay();
    await tester.pumpAndSettle();

    expect(find.textContaining('进行中 1/'), findsOneWidget);
  });

  testWidgets('两件事完成 → 今日完成页', (tester) async {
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
    expect(find.text('明天见。'), findsOneWidget);
    expect(find.text('再来一轮'), findsNothing);
  });
}
```

- [x] **步骤 2：运行测试验证失败**

运行：`flutter test test/today_screen_test.dart -v`
预期：FAIL，报错 `today_screen.dart not found`。

- [x] **步骤 3：创建 `lib/features/today/onboarding_view.dart`**

```dart
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ui/app_button.dart';
import 'today_controller.dart';
import 'today_state.dart';

/// 首次使用（规格 §7.1）：勾选孩子已经会说的词，直接置为已掌握。
class OnboardingView extends ConsumerStatefulWidget {
  const OnboardingView({super.key, required this.today});

  final TodayState today;

  @override
  ConsumerState<OnboardingView> createState() => _OnboardingViewState();
}

class _OnboardingViewState extends ConsumerState<OnboardingView> {
  final Set<String> _selected = {};
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final today = widget.today;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '第一次使用',
            style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            '勾选孩子已经会说的词（不确定就不勾）。这些词会直接记为已掌握，不从零开始。',
            style: TextStyle(fontSize: 16),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final word in today.bank.words)
                    FilterChip(
                      label: Text(word.name),
                      selected: _selected.contains(word.wordId),
                      onSelected: (value) {
                        setState(() {
                          if (value) {
                            _selected.add(word.wordId);
                          } else {
                            _selected.remove(word.wordId);
                          }
                        });
                      },
                    ),
                ],
              ),
            ),
          ),
          Row(
            children: [
              const Text(
                '不确定？先不勾，训练中会重新判定。',
                style: TextStyle(fontSize: 14, color: Color(0xFF8D6E63)),
              ),
              const Spacer(),
              AppButton(
                onPressed: _saving
                    ? null
                    : () async {
                        setState(() => _saving = true);
                        await ref
                            .read(todayProvider.notifier)
                            .completeOnboarding(_selected);
                        if (mounted) setState(() => _saving = false);
                      },
                child: const Text('开始今天的训练'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
```

- [x] **步骤 4：创建 `lib/features/today/today_complete_view.dart`**

```dart
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import 'today_state.dart';

/// 今日完成页（规格 §5.4）：到点即止，不提供「再来一轮」。
class TodayCompleteView extends StatelessWidget {
  const TodayCompleteView({super.key, required this.today});

  final TodayState today;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.emoji_events, size: 90, color: Color(0xFFFFC107)),
          const SizedBox(height: 16),
          const Text(
            '今天完成啦！',
            style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            '今天练了 ${today.sayWordCount} 个词，主动说出 ${today.spontaneousCount} 次。',
            style: const TextStyle(fontSize: 18),
          ),
          const SizedBox(height: 8),
          const Text(
            '明天见。',
            style: TextStyle(fontSize: 18, color: Color(0xFF8D6E63)),
          ),
          const SizedBox(height: 24),
          OutlinedButton(
            onPressed: () => context.push('/library'),
            child: const Text('去课程库看看'),
          ),
        ],
      ),
    );
  }
}
```

- [x] **步骤 5：创建 `lib/features/today/today_screen.dart`**

```dart
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/ui/double_back_exit.dart';
import 'onboarding_view.dart';
import 'today_complete_view.dart';
import 'today_controller.dart';
import 'today_state.dart';

/// 今日计划首屏（规格 §5）：第 N 天 + 任务卡片 + 打勾 + 完成页。
class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(todayProvider);
    return DoubleBackExit(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('今日计划'),
          actions: [
            IconButton(
              tooltip: '课程库',
              icon: const Icon(Icons.grid_view),
              onPressed: () => context.push('/library'),
            ),
            IconButton(
              tooltip: '设置',
              icon: const Icon(Icons.settings),
              onPressed: () => context.push('/settings'),
            ),
            IconButton(
              tooltip: '家长中心',
              icon: const Icon(Icons.family_restroom),
              onPressed: () => context.push('/profile'),
            ),
          ],
        ),
        body: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('今日计划加载失败：$e'),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => ref.invalidate(todayProvider),
                  child: const Text('重试'),
                ),
              ],
            ),
          ),
          data: (today) {
            if (today.onboarding) return OnboardingView(today: today);
            if (today.isComplete) return TodayCompleteView(today: today);
            return _TodayBody(today: today);
          },
        ),
      ),
    );
  }
}

class _TodayBody extends StatelessWidget {
  const _TodayBody({required this.today});

  final TodayState today;

  @override
  Widget build(BuildContext context) {
    final plan = today.plan!;
    final sayCursor = today.say.cursor;
    final mandRounds = today.mandLog.length;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '第 ${today.dayIndex} 天 · 今日${plan.tasks.length}件事',
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            '约 ${plan.totalMinutes} 分钟 · 做完就收工',
            style: const TextStyle(fontSize: 16, color: Color(0xFF8D6E63)),
          ),
          const SizedBox(height: 24),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _TaskCard(
                    index: 1,
                    title: '认一认',
                    subtitle: '${today.sayWordCount} 个词 · 约 5 分钟',
                    status: today.say.done
                        ? '已完成'
                        : sayCursor > 0
                            ? '进行中 $sayCursor/${today.sayWordCount}'
                            : '未开始',
                    finished: today.say.finished,
                    onTap: () => context.push('/today/say'),
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: _TaskCard(
                    index: 2,
                    title: '要哪个',
                    subtitle: '${today.mandRoundTarget} 轮 · 约 5 分钟',
                    status: today.mand.done
                        ? '已完成'
                        : today.mand.skipped
                            ? '已跳过'
                            : mandRounds > 0
                                ? '进行中 $mandRounds/${today.mandRoundTarget}'
                                : '未开始',
                    finished: today.mand.finished,
                    onTap: () => context.push('/today/mand'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.index,
    required this.title,
    required this.subtitle,
    required this.status,
    required this.finished,
    required this.onTap,
  });

  final int index;
  final String title;
  final String subtitle;
  final String status;
  final bool finished;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: finished ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: const Color(0xFFFF9800),
                    child: Text(
                      '$index',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  Icon(
                    finished
                        ? Icons.check_circle
                        : Icons.play_circle_fill,
                    size: 36,
                    color: finished
                        ? const Color(0xFF4CAF50)
                        : const Color(0xFFFF9800),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(subtitle, style: const TextStyle(fontSize: 16)),
              const Spacer(),
              Text(
                status,
                style: TextStyle(
                  fontSize: 16,
                  color: finished
                      ? const Color(0xFF4CAF50)
                      : const Color(0xFF8D6E63),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
```

- [x] **步骤 6：运行测试验证通过**

运行：`flutter test test/today_screen_test.dart -v`
预期：PASS（3 个用例）。

- [x] **步骤 7：Commit**

```bash
git add lib/features/today test/today_screen_test.dart
git commit -m "feat(today): 今日计划页与首次引导" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 13：路由改造、main 装配与署名

**文件：**
- 修改：`lib/app/router.dart`
- 修改：`lib/features/home/home_screen.dart`
- 修改：`lib/main.dart`
- 修改：`pubspec.yaml`（增加 `path_provider`）
- 修改：`lib/features/settings/settings_screen.dart`
- 修改：`test/widget_test.dart`

- [x] **步骤 1：修改 `lib/app/router.dart`**

加 import：

```dart
import '../features/mand/mand_screen.dart';
import '../features/say/say_screen.dart';
import '../features/today/today_screen.dart';
```

把路由表改为：

```dart
final appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    // 首页 = 今日计划（规格 §11.3）。
    GoRoute(path: '/', builder: (ctx, state) => const TodayScreen()),
    // 原课程墙整体搬到 /library，代码保留，随时可回去玩。
    GoRoute(path: '/library', builder: (ctx, state) => const HomeScreen()),
    GoRoute(
      path: '/today/say',
      builder: (ctx, state) => const SayScreen(),
    ),
    GoRoute(
      path: '/today/mand',
      builder: (ctx, state) => const MandScreen(),
    ),
    GoRoute(
      path: '/training/:courseId',
      builder: (ctx, state) => TrainingScreen(
        courseId: state.pathParameters['courseId'] ?? '',
      ),
    ),
    GoRoute(path: '/settings', builder: (ctx, state) => const SettingsScreen()),
    GoRoute(
        path: '/profile',
        builder: (ctx, state) => const _ParentGated(child: ProfileScreen())),
    GoRoute(path: '/eval', builder: (ctx, state) => const EvalScreen()),
  ],
);
```

同步更新文件顶部路由注释为：

```dart
/// /                 今日计划（新首页）
/// /library          课程墙（原主界面）
/// /today/say        认一认
/// /today/mand       要哪个
/// /training/:id     训练场景（自由练习）
/// /settings         设置页
/// /profile          家长中心（门禁后）
/// /eval             认知评估
```

- [x] **步骤 2：修改 `lib/features/home/home_screen.dart`**

删除 `DoubleBackExit` 的 import 与使用：

```dart
// 删除：
// import '../../core/ui/double_back_exit.dart';
```

把 `HomeScreen.build` 的返回从：

```dart
    return DoubleBackExit(
      child: Scaffold(
        body: Column(
          ...
        ),
      ),
    );
```

改为：

```dart
    return Scaffold(
      body: Column(
        children: [
          _TopBar(),
          _NoticeBar(),
          Expanded(
            child: catalogAsync.when(
              loading: () =>
                  const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('课程目录加载失败：$e')),
              data: (_) => PageView.builder(
                itemCount: kindsSorted.length,
                controller: PageController(initialPage: home.pageIndex),
                onPageChanged: (i) =>
                    ref.read(homeProvider.notifier).setPage(i),
                itemBuilder: (ctx, i) =>
                    _CategoryPage(kind: kindsSorted[i]),
              ),
            ),
          ),
        ],
      ),
    );
```

在 `_TopBar` 的 `Row` 最前面加返回按钮：

```dart
          if (context.canPop())
            IconButton(
              tooltip: '返回',
              icon: const Icon(Icons.arrow_back),
              onPressed: () => context.pop(),
            ),
```

- [x] **步骤 3：修改 `pubspec.yaml` 增加 `path_provider`**

在 `dependencies` 中 `audioplayers` 之后加：

```yaml
  path_provider: ^2.1.6
```

- [x] **步骤 4：修改 `lib/main.dart` 注入记录仓库**

加 import：

```dart
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'core/record/json_record_store.dart';
import 'core/record/record_store.dart';
```

在 `final prefs = PrefsService(await SharedPreferences.getInstance());` 之后加：

```dart
  // 记录落盘目录：应用文档目录/records/YYYY-MM-DD.json（规格 §9.2）。
  final documents = await getApplicationDocumentsDirectory();
  final RecordStore recordStore = JsonRecordStore(
    root: Directory('${documents.path}${Platform.pathSeparator}records'),
  );
```

在 `ProviderScope` 的 overrides 中加：

```dart
      recordStoreProvider.overrideWithValue(recordStore),
```

- [x] **步骤 5：修改 `lib/features/settings/settings_screen.dart` 增加署名**

在 `ListView` 的 `children` 末尾（最后一个 `_SwitchRow` 之后）加：

```dart
          const Divider(),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              '图卡素材：ARASAAC（arasaac.org），CC BY-NC-SA 4.0；'
              '作者 Sergio Palao；版权归阿拉贡政府（西班牙）。',
              style: TextStyle(fontSize: 12, color: Color(0xFF8D6E63)),
            ),
          ),
```

- [x] **步骤 6：修改 `test/widget_test.dart` 的启动冒烟**

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/app/app.dart';
import 'package:ai4asd/content/mock/mock_content_repository.dart';
import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/record/record_store.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/features/training/training_screen.dart';

import 'support/test_data.dart';

void main() {
  testWidgets('App 启动冒烟：今日计划（首次使用引导）渲染', (tester) async {
    // 没有这一行，widget 测试里 SharedPreferences.getInstance() 永远挂起。
    SharedPreferences.setMockInitialValues({});
    final prefs = PrefsService(await SharedPreferences.getInstance());
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        contentRepositoryProvider.overrideWithValue(MockContentRepository()),
        recordStoreProvider.overrideWithValue(InMemoryRecordStore()),
        wordBankRepositoryProvider.overrideWithValue(const FakeWordBankRepository()),
      ],
      child: const Ai4asdApp(),
    ));
    await tester.pumpAndSettle(const Duration(seconds: 2));

    expect(find.text('第一次使用'), findsOneWidget);
  });
}
```

- [x] **步骤 7：运行冒烟与全量测试**

运行：`flutter test test/widget_test.dart -v`
预期：PASS。

运行：`flutter test`
预期：全部 PASS（含此前所有任务新增用例）。

- [x] **步骤 8：Commit**

```bash
git add lib/app/router.dart lib/features/home/home_screen.dart lib/main.dart pubspec.yaml pubspec.lock lib/features/settings/settings_screen.dart test/widget_test.dart
git commit -m "feat(app): 今日计划首页与路由装配" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 14：全流程与中途退出续做测试

**文件：**
- 创建：`test/today_flow_test.dart`

- [x] **步骤 1：编写全流程测试 `test/today_flow_test.dart`**

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/app/app.dart';
import 'package:ai4asd/app/router.dart';
import 'package:ai4asd/content/mock/mock_content_repository.dart';
import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/core/audio/silent_audio_service.dart';
import 'package:ai4asd/core/clock.dart';
import 'package:ai4asd/core/record/record_store.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/features/training/training_screen.dart';

import 'support/test_data.dart';

Future<InMemoryRecordStore> _pumpApp(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final store = InMemoryRecordStore();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      contentRepositoryProvider.overrideWithValue(MockContentRepository()),
      recordStoreProvider.overrideWithValue(store),
      wordBankRepositoryProvider.overrideWithValue(const FakeWordBankRepository()),
      audioServiceProvider.overrideWithValue(SilentAudioService()),
      nowProvider.overrideWithValue(() => DateTime(2026, 12, 12, 9)),
    ],
    child: const Ai4asdApp(),
  ));
  await tester.pumpAndSettle();
  // appRouter 是全局单例：上一个用例可能停在别的页面，强制回首页。
  appRouter.go('/');
  await tester.pumpAndSettle();
  return store;
}

void main() {
  testWidgets('今日计划 → 认一认 → 要哪个 → 结算页', (tester) async {
    final store = await _pumpApp(tester);

    // 首次使用：不勾任何词，直接开始。
    expect(find.text('第一次使用'), findsOneWidget);
    await tester.tap(find.text('开始今天的训练'));
    await tester.pumpAndSettle();

    expect(find.text('认一认'), findsOneWidget);
    expect(find.text('要哪个'), findsOneWidget);

    // 认一认：8 次「说对了」（默认 8 个新词）。
    await tester.tap(find.text('认一认'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 8; i++) {
      expect(find.text('说对了'), findsOneWidget);
      await tester.tap(find.text('说对了'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2300));
    }
    expect(find.text('认一认完成！'), findsOneWidget);
    expect(store.events.where((e) => e.taskType == 'say').length, 8);
    await tester.tap(find.text('返回今日计划'));
    await tester.pumpAndSettle();

    // 要哪个：计划已预选 3 样，直接开始 → 8 轮主动说出。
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
    expect(store.events.where((e) => e.taskType == 'mand').length, 8);
    await tester.tap(find.text('返回今日计划'));
    await tester.pumpAndSettle();

    // 结算页：两个任务都打勾，不提供再来一轮。
    expect(find.text('今天完成啦！'), findsOneWidget);
    expect(find.textContaining('主动说出 8 次'), findsOneWidget);
    expect(find.text('再来一轮'), findsNothing);
  });

  testWidgets('认一认中途退出 → 今日计划显示进行中 → 从第 4 词续做', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.text('开始今天的训练'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('认一认'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('说对了'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2300));
    }

    // 返回今日计划。
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.textContaining('进行中 3/8'), findsOneWidget);

    // 再进入：从第 4 词开始。
    await tester.tap(find.text('认一认'));
    await tester.pumpAndSettle();
    expect(find.text('第 4/8 词'), findsOneWidget);
  });
}
```

- [x] **步骤 2：运行测试验证失败（如果路由/装配有缺口）** <!-- 条件不成立：无缺口，无需修复 -->

运行：`flutter test test/today_flow_test.dart -v`
预期：首次运行可能暴露路由或布局问题；按报错修到 PASS。若全绿则直接进入下一步。

- [x] **步骤 3：运行全量测试**

运行：`flutter test`
预期：全部 PASS。

- [x] **步骤 4：Commit**

```bash
git add test/today_flow_test.dart
git commit -m "test: 今日计划全流程与续做" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 15：收尾验证

**文件：**（仅修复验证中发现的问题）

- [x] **步骤 1：静态分析**

运行：`flutter analyze`
预期：`No issues found!`。若出现 lint（未使用 import、`dynamic`、`avoid_print` 等），就地修掉并重跑。

- [x] **步骤 2：全量测试**

运行：`flutter test`
预期：全部 PASS，无跳过用例。

- [x] **步骤 3：构建 debug APK**

运行：`flutter build apk --debug`
预期：`✓ Built build/app/outputs/flutter-apk/app-debug.apk`。

- [ ] **步骤 4：真机手测清单（家长本人执行）** <!-- 待真机验收 -->

1. 安装 debug APK，横屏打开 → 首次使用引导勾选 0 个词 → 开始；
2. 今日计划显示「第 1 天 · 今日 2 件事」；
3. 认一认：8 张图卡（ARASAAC 图），点「给提示」图卡高亮，点「说对了」立刻下一张、第 6 张出现星星奖励，点「没说」直接跳到下一张；
4. 中途按返回 → 今日计划显示「进行中 N/8」→ 再进入从第 N+1 词继续；
5. 要哪个：选 2~3 样强化物 → 开始 → 5 秒倒计时 → 超时出现「手势指一下 + 说首字」→ 点「主动说出」出现「马上给他！」；
6. 两件事做完 → 「今天完成啦！今天练了 X 个词，主动说出 Y 次。」→ 没有「再来一轮」；
7. 设置页能看到 ARASAAC 署名。（已作废：`/library` 随旧课程墙删除）

- [x] **步骤 5：Commit（如有修复）** <!-- 条件不成立：无修复，无需提交 -->

```bash
git add -A
git commit -m "chore: 收尾验证与手测修复" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 规格覆盖自检

| 规格条目 | 对应任务 | 状态 |
|---|---|---|
| §5.1 认一认（8 图卡、P/E/F、F 跳过、提示） | 7、8、10 | 覆盖 |
| §5.2 要哪个（5 秒、轮次、立即强化、跳过、8 轮/5 分钟、说出率） | 11 | 覆盖；强化物使用次数已记入事件，饱和提示随第 3 步 |
| §5.4 反馈要轻、到点即止 | 7、10、11、12 | 覆盖 |
| §6 P/E/F 与掌握判定 | 1、2 | 覆盖 |
| §7.1 词库 8 词、别名、已会词勾选 | 4、12 | 覆盖（先 8 词验证） |
| §7.2 ARASAAC 图卡 | 6 | 覆盖 |
| §7.3 音频 | — | 明确延后到第 2 步（本期静默降级） |
| §7.4 档位字段 | 5、9 | 仅保留 `tier` 字段，默认 2 |
| §8 排课规则 1~5 | 5 | 覆盖；规则 6（听指令升级）随第 2 步 |
| §9.1 记录结构 | 1 | 覆盖 |
| §9.2 按天 JSON、损坏隔离 | 3 | 覆盖；导出延后 |
| §9.3 进步页 | — | 明确延后到第 3 步 |
| §9.4 评估复评 | — | 明确延后到第 3 步 |
| §10.1 SpeechJudge 接口 + 手动实现 | 10 | 覆盖（ASR 二期） |
| §10.3 降级：无音频/断网/中途退出/跳过/损坏文件 | 3、10、11 | 覆盖 |
| §11.1 引擎改动 | 7 | 覆盖（含 PromptAnswer 的必要细化） |
| §11.3 路由 | 13 | 覆盖 |
| §11.4 数据流 | 9、10、11、12 | 覆盖 |
| §12 8 秒无应答、2 秒防抖、300ms 家长去抖、停用词、跨零点 | 1、4、7、8、9 | 覆盖；认一认的「没说」由家长点 F 跳过（8 秒高亮继承自引擎） |
| §13 测试策略 | 各任务 + 14 | 覆盖 |
| §14 第 1 步交付 | 全部 | 覆盖 |

**已知未覆盖（本期明确不做）：** 听指令、进步页、音频、评估复评、ASR、导出、档位 1/3 内容。均与规格 §14 的分步一致。

---

## 执行交接

计划已完成并保存到 `docs/superpowers/plans/2026-12-12-ai4asd-daily-coach-step1.md`。两种执行方式：

1. **子代理驱动（推荐）** —— 每个任务调度一个新的子代理，任务间进行审查，快速迭代。
2. **内联执行** —— 在当前会话中使用 `superpowers:executing-plans` 执行任务，批量执行并设有检查点。

**建议先做：** 在独立 worktree 中执行（当前仓库只有 `dev` 一个工作区）。可先调用 `superpowers:using-git-worktrees` 创建 `step1-daily-loop` 工作区，再开始任务 1。
