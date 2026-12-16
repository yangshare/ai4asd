# ai4asd 补练（自由练习）改造实现计划

> **面向 AI 代理的工作者：** 必需子技能：使用 superpowers:subagent-driven-development（推荐）或 superpowers:executing-plans 逐任务实现此计划。步骤使用复选框（`- [ ]`）语法来跟踪进度。

> **进度口径**：本文件的复选框于 2026-12-15 按 git log 与代码实际状态回填；
> 未勾项为尚未执行的人工验收。以 git log 与代码为准。

**目标：** 把 `/library` 课程墙改造成 `/practice` 补练入口：8 类词库 × 4 种题型，复用 `RoundEngine` 与现有模板，不写训练记录；同时清理旧课程墙的全部死代码与资源。

**架构：** 新增 `features/practice/` 四个文件——题型枚举 `PracticeTemplate`、纯函数回合生成 `buildPracticeRounds`、类别选择页 `PracticeScreen`、补练训练壳 `PracticeScaffold` 与会话页 `PracticeSessionScreen`。`CourseRoundSet` 从 `content_repository.dart` 迁到独立模型文件后，删除旧课程墙（home / training_screen / setting_panel / training_scaffold / mock / remote / catalog）。

**技术栈：** Flutter 3.50 / Dart 3.14、Riverpod 3.x、go_router 18、flutter_test。所有命令在项目根 `E:\开源项目\自闭症\ai4asd` 执行；若 `flutter` 不在 PATH，先按 README「环境要求」设置环境变量。

---

## 文件结构（先锁定分解决策）

### 新增

| 文件 | 职责 |
|---|---|
| `lib/content/models/course_round_set.dart` | 回合池模型（从 `content_repository.dart` 迁出，字段不变） |
| `lib/features/practice/practice_template.dart` | 补练题型枚举：id / 标题 / 说明 / 图标 / 最低词数 |
| `lib/features/practice/practice_rounds.dart` | 纯函数：词库 + 类别 + 题型 → `CourseRoundSet`；可用词与 cardCount 辅助函数 |
| `lib/features/practice/practice_screen.dart` | 类别选择页（8 类网格）+ 题型弹层 + `?category=` 自动打开 |
| `lib/features/practice/practice_scaffold.dart` | 补练训练壳：顶部信息条 / 模板分派 / 瞬时反馈 / 结算页 |
| `lib/features/practice/practice_session_screen.dart` | 会话页：词库 → 回合池 → 引擎启动 → PracticeScaffold；无记录 |
| `test/practice_rounds_test.dart` | 回合生成单测 |
| `test/practice_screen_test.dart` | 选择页 / 弹层 Widget 测试 |
| `test/practice_session_test.dart` | 会话页 / 结算 / 无记录保护 Widget 测试 |
| `test/drag_drop_template_test.dart` | 拖拽目标区图片与 label 判定测试 |
| `test/listen_tap_template_test.dart` | 题干音不重复自动播放测试 |

### 修改

| 文件 | 变更 |
|---|---|
| `lib/app/router.dart` | 新增 `/practice`、`/practice/:categoryId/:templateKey`；删除 `/library`、`/training/:courseId` |
| `lib/features/today/today_screen.dart` | 「课程库」图标 → 「补练」→ `/practice` |
| `lib/features/today/today_complete_view.dart` | 「去课程库看看」→ 「去补练看看」→ `/practice`（规格 §4.1 的旧入口清理） |
| `lib/features/training/templates/drag_drop/drag_drop_template.dart` | 目标区显示图片、弹性宽度、label 匹配才吸附 |
| `lib/features/training/templates/listen_tap/listen_tap_template.dart` | 删除 `initState` 自动播放（引擎统一播放） |
| `lib/features/training/engine/round_engine.dart`、`session_assembler.dart` | `CourseRoundSet` 导入迁移 |
| `lib/features/say/say_screen.dart`、`lib/features/instruction/instruction_screen.dart` | 同上 |
| `lib/core/storage/storage_keys.dart` | 删除 `favorites` 与 `progress.*` 键族，更新头注释 |
| `lib/content/models/training_mode.dart` | 删除 `TrainingModeX` 扩展 |
| `lib/main.dart` | 删除 `ContentRepository` / `MockContentRepository` 的 import 与 override |
| `pubspec.yaml` | 删除 catalog/courses/icons 三条 asset 与 `dio` 依赖 |
| `test/parent_auth_sheet_test.dart`、`today_flow_test.dart`、`widget_test.dart` | 删除 `MockContentRepository` / `contentRepositoryProvider` override 与 import |
| `test/session_assembler_test.dart` | 用本地夹具替换 `MockCourseData` / `MockRoundFactory`，导入新模型路径 |
| `test/round_engine_test.dart`、`test/tap_select_tap_test.dart` | 导入新模型路径 |
| `test/support/fake_audio.dart` | 增加 `stopQuestionCalls` 计数（验证退出停音） |
| `README.md` | 架构速览与内容接入改为词库/补练口径 |

### 删除

`lib/features/home/`、`lib/features/training/training_screen.dart`、`lib/features/training/setting_panel.dart`、`lib/features/training/widgets/training_scaffold.dart`、`lib/features/training/widgets/hint_round_overlay.dart`、`lib/content/content_repository.dart`、`lib/content/mock/`、`lib/content/remote/`、`lib/core/net/`、`lib/content/models/course_models.dart`、`assets/content/catalog.json`、`assets/content/icons/`、`assets/content/courses/`、`tools/gen_catalog.dart`、`test/catalog_test.dart`、`test/setting_panel_test.dart`。

---

### Task 1：迁移 `CourseRoundSet` 到独立模型文件

**文件：**
- 创建：`lib/content/models/course_round_set.dart`
- 修改：`lib/content/content_repository.dart`、`lib/content/mock/mock_content_repository.dart`、`lib/content/remote/remote_content_repository.dart`、`lib/features/training/engine/round_engine.dart:6`、`lib/features/training/engine/session_assembler.dart:3`、`lib/features/say/say_screen.dart:6`、`lib/features/instruction/instruction_screen.dart:6`
- 测试：`test/round_engine_test.dart:5`、`test/session_assembler_test.dart:2`、`test/tap_select_tap_test.dart:7`

- [x] **步骤 1：创建新模型文件**

`lib/content/models/course_round_set.dart`：

```dart
import 'training_round.dart';

/// 回合池（对应原版 {categoryId}/getroundres 响应的客户端视图）。
///
/// [schemaVersion] 预留版本字段；[extra] 保留顶层未知字段
/// （list/total 等包裹结构抓包定稿后在此可见，不丢数据）。
class CourseRoundSet {
  const CourseRoundSet({
    required this.courseId,
    required this.categoryId,
    this.schemaVersion = 1,
    required this.roundPool,
    this.extra = const {},
  });

  final String courseId;
  final String categoryId;
  final int schemaVersion;
  final List<TrainingRound> roundPool;
  final Map<String, dynamic> extra;
}
```

- [x] **步骤 2：从 `content_repository.dart` 移除 `CourseRoundSet` 并修正 import**

把 `lib/content/content_repository.dart` 整体替换为：

```dart
import 'models/course_models.dart';
import 'models/course_round_set.dart';

/// 场景级重资源（对应原版 {categoryId}/getsceneres：图集/音效包）。
/// 本期仅骨架预留，训练资源走回合数据内的相对路径。
class SceneResource {
  const SceneResource({this.extra = const {}});

  final Map<String, dynamic> extra;
}

/// 内容仓库抽象 —— mock/远端双实现的切换点。
///
/// 与原版三个数据端点一一对应：
/// - [loadCatalog]  ≙ /gettypes + 课程注册表（7 分类 + 160 课）
/// - [loadCourse]   ≙ {categoryId}/getroundres（回合题目数据）
/// - [loadScene]    ≙ {categoryId}/getsceneres（场景级重资源，仅重情景场景）
abstract class ContentRepository {
  Future<CatalogBundle> loadCatalog();
  Future<CourseRoundSet> loadCourse(String courseId);
  Future<SceneResource?> loadScene(String categoryId, String courseId);
}
```

- [x] **步骤 3：给 mock / remote 仓库补新模型 import**

`lib/content/mock/mock_content_repository.dart` 在 `import '../models/course_models.dart';` 后加一行：

```dart
import '../models/course_round_set.dart';
```

`lib/content/remote/remote_content_repository.dart` 在 `import '../models/course_models.dart';` 后加一行：

```dart
import '../models/course_round_set.dart';
```

- [x] **步骤 4：替换 lib 内 4 处 `CourseRoundSet` 导入**

把以下文件中 `import '../../../content/content_repository.dart';`（say/instruction 为 `import '../../content/content_repository.dart';`）替换为指向新模型的相对路径：

- `lib/features/training/engine/round_engine.dart` → `import '../../../content/models/course_round_set.dart';`
- `lib/features/training/engine/session_assembler.dart` → `import '../../../content/models/course_round_set.dart';`
- `lib/features/say/say_screen.dart` → `import '../../content/models/course_round_set.dart';`
- `lib/features/instruction/instruction_screen.dart` → `import '../../content/models/course_round_set.dart';`

- [x] **步骤 5：替换测试导入**

把以下文件中的 `import 'package:ai4asd/content/content_repository.dart';` 替换为：

```dart
import 'package:ai4asd/content/models/course_round_set.dart';
```

- `test/round_engine_test.dart`
- `test/session_assembler_test.dart`
- `test/tap_select_tap_test.dart`

- [x] **步骤 6：验证**

运行：

```powershell
flutter analyze
flutter test test/round_engine_test.dart test/session_assembler_test.dart test/tap_select_tap_test.dart
```

预期：analyze 0 issue；三个测试文件全部通过（行为零变化）。

- [x] **步骤 7：Commit**

```powershell
git add lib/content/models/course_round_set.dart lib/content/content_repository.dart lib/content/mock/mock_content_repository.dart lib/content/remote/remote_content_repository.dart lib/features/training/engine/round_engine.dart lib/features/training/engine/session_assembler.dart lib/features/say/say_screen.dart lib/features/instruction/instruction_screen.dart test/round_engine_test.dart test/session_assembler_test.dart test/tap_select_tap_test.dart
git commit -m "refactor(content): 将 CourseRoundSet 迁移到独立模型文件" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 2：补练题型枚举与回合生成纯函数

**文件：**
- 创建：`lib/features/practice/practice_template.dart`、`lib/features/practice/practice_rounds.dart`
- 测试：`test/practice_rounds_test.dart`

- [x] **步骤 1：编写失败的测试**

`test/practice_rounds_test.dart`：

```dart
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/content/models/answer_type.dart';
import 'package:ai4asd/content/models/word.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/features/practice/practice_rounds.dart';
import 'package:ai4asd/features/practice/practice_template.dart';

/// 固定类别夹具：N 个启用词，图/音路径与真实词库同形。
WordCategory categoryOf(int n) => WordCategory(
      categoryId: 'food',
      name: '食物',
      words: [
        for (var i = 0; i < n; i++)
          Word(
            wordId: 'food_$i',
            name: '词$i',
            categoryId: 'food',
            image: 'assets/content/cards/food_$i.png',
            audio: 'assets/audio/words/food_$i.mp3',
          ),
      ],
    );

void main() {
  test('sayWord：每词 1 回合、单卡、问句音与 extra 正确', () {
    final category = categoryOf(4);
    final pool = buildPracticeRounds(
      category: category,
      template: PracticeTemplate.sayWord,
      cardCount: 3,
      rng: Random(7),
    );

    expect(pool.courseId, 'practice-food-sayWord');
    expect(pool.categoryId, 'food');
    expect(pool.roundPool.length, 4);
    for (final round in pool.roundPool) {
      final word =
          category.words.firstWhere((w) => w.name == round.answerString);
      expect(round.templateKey, 'sayWord');
      expect(round.contentKey, practiceContentKey);
      expect(round.questionString, '这是什么？');
      expect(round.questionAudios, [AudioAssets.questionWhatIsThis]);
      expect(round.questionCards.length, 1);
      expect(round.questionCards.single.isCorrect, isTrue);
      expect(round.questionCards.single.url, word.image);
      expect(round.extra['wordId'], word.wordId);
      expect(round.extra['wordAudio'], word.audio);
    }
  });

  for (final template in [
    PracticeTemplate.listenTap,
    PracticeTemplate.tapSelect,
  ]) {
    test('${template.id}：N 回合、候选为全部启用词、题干音为词音', () {
      final category = categoryOf(4);
      final pool = buildPracticeRounds(
        category: category,
        template: template,
        cardCount: 3,
        rng: Random(3),
      );

      expect(pool.roundPool.length, 4);
      for (final round in pool.roundPool) {
        final word =
            category.words.firstWhere((w) => w.name == round.answerString);
        expect(round.questionCards.length, 4);
        expect(round.questionCards.where((c) => c.isCorrect).length, 1);
        expect(round.questionCards.every((c) => c.url != null), isTrue);
        expect(round.questionAudios, [word.audio]);
        expect(
          round.questionString,
          template == PracticeTemplate.tapSelect
              ? '哪个是${word.name}？'
              : '',
        );
      }
    });
  }

  test('dragDrop：3 词分组，余 1 并入上一组（2/3/8/9/10）', () {
    final expected = <int, List<int>>{
      2: [2],
      3: [3],
      8: [3, 3, 2],
      9: [3, 3, 3],
      10: [3, 3, 4],
    };
    for (final entry in expected.entries) {
      final pool = buildPracticeRounds(
        category: categoryOf(entry.key),
        template: PracticeTemplate.dragDrop,
        cardCount: 3,
        rng: Random(entry.key),
      );
      expect(
        pool.roundPool.map((r) => r.questionCards.length).toList(),
        entry.value,
        reason: 'N=${entry.key}',
      );
      for (final round in pool.roundPool) {
        expect(round.answerType, AnswerType.region);
        expect(round.contentKey, practiceContentKey);
        expect(round.destCards.length, round.questionCards.length);
        expect(round.destCards.every((c) => c.isCorrect), isTrue);
        expect(round.destCards.every((c) => c.url != null), isTrue);
        expect(round.questionCards.every((c) => c.isCorrect), isTrue);
      }
    }
  });

  test('停用词过滤：回合数与候选卡同步减少', () {
    final category = WordCategory(
      categoryId: 'food',
      name: '食物',
      words: [
        for (var i = 0; i < 4; i++)
          Word(
            wordId: 'food_$i',
            name: '词$i',
            categoryId: 'food',
            disabled: i < 2,
          ),
      ],
    );
    final pool = buildPracticeRounds(
      category: category,
      template: PracticeTemplate.tapSelect,
      cardCount: 2,
      rng: Random(1),
    );

    expect(pool.roundPool.length, 2);
    for (final round in pool.roundPool) {
      expect(round.questionCards.length, 2);
      expect(round.questionCards.any((c) => c.label == '词0'), isFalse);
    }
  });

  test('可用词 < 2：返回空池', () {
    final pool = buildPracticeRounds(
      category: categoryOf(1),
      template: PracticeTemplate.sayWord,
      cardCount: 1,
    );
    expect(pool.roundPool, isEmpty);
  });

  test('固定种子：两次调用结果一致；不同种子结果不同', () {
    List<String?> order(int seed) => buildPracticeRounds(
          category: categoryOf(10),
          template: PracticeTemplate.tapSelect,
          cardCount: 3,
          rng: Random(seed),
        ).roundPool.map((r) => r.answerString).toList();

    expect(order(42), order(42));
    expect(order(43), isNot(equals(order(42))));
  });

  test('practiceCardCount = min(3, N)', () {
    expect(practiceCardCount(categoryOf(2)), 2);
    expect(practiceCardCount(categoryOf(3)), 3);
    expect(practiceCardCount(categoryOf(10)), 3);
  });
}
```

- [x] **步骤 2：运行测试确认失败**

运行：`flutter test test/practice_rounds_test.dart`
预期：编译失败，提示找不到 `package:ai4asd/features/practice/practice_rounds.dart`。

- [x] **步骤 3：创建题型枚举**

`lib/features/practice/practice_template.dart`：

```dart
import 'package:material_ui/material_ui.dart';

/// 补练题型（规格 §4.3）：id 对应模板注册表键，标题/说明/图标用于题型弹层。
enum PracticeTemplate {
  sayWord(
    id: 'sayWord',
    title: '认一认',
    description: '看图说词，家长按「说对 / 提示后说对 / 没说」判定',
    icon: Icons.record_voice_over,
  ),
  listenTap(
    id: 'listenTap',
    title: '听一听',
    description: '听词语，点对应的图片（可重播）',
    icon: Icons.hearing,
  ),
  tapSelect(
    id: 'tapSelect',
    title: '找一找',
    description: '听问句「哪个是 X？」，点对应的图片',
    icon: Icons.search,
  ),
  dragDrop(
    id: 'dragDrop',
    title: '拖一拖',
    description: '把图片拖到对应的位置',
    icon: Icons.open_with,
  );

  const PracticeTemplate({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
  });

  final String id;
  final String title;
  final String description;
  final IconData icon;

  /// 进入题型所需的最少可用词数（拖拽成组、点选需要干扰项）。
  static const int minWords = 2;

  /// 按模板键解析；非法值返回 null（调用方回退 `/practice`）。
  static PracticeTemplate? tryParse(String? key) {
    for (final template in values) {
      if (template.id == key) return template;
    }
    return null;
  }
}
```

- [x] **步骤 4：创建回合生成函数**

`lib/features/practice/practice_rounds.dart`：

```dart
import 'dart:math' as math;

import '../../content/models/course_round_set.dart';
import '../../content/models/training_round.dart';
import '../../content/models/word.dart';
import '../../core/audio/audio_assets.dart';
import 'practice_template.dart';

/// 补练回合共用的内容键（SessionAssembler 教学模式按它筛选）。
const String practiceContentKey = 'practice';

/// 拖拽回合题干（图图配对，不要求识字）。
const String practiceDragQuestion = '把图片拖到一样的位置';

/// 类别内可用词（已应用停用词覆盖后 `!disabled` 的词）。
List<Word> practiceUsableWords(WordCategory category) =>
    category.words.where((w) => !w.disabled).toList();

/// 候选卡数：min(3, 可用词数)。
int practiceCardCount(WordCategory category) =>
    math.min(3, practiceUsableWords(category).length);

/// 词库 + 类别 + 题型 → 回合池（规格 §5）。
///
/// - 只使用启用词；词序用 [rng] 洗牌（默认 `Random()`，测试可传固定种子）；
/// - 所有回合 `contentKey = 'practice'`；
/// - 可用词 < 2（或 cardCount < 1）返回空池（调用方已禁用入口，仍做防御）；
/// - 候选卡采样与展示顺序洗牌交给 SessionAssembler；[cardCount] 由调用方
///   按 [practiceCardCount] 计算并同时传给 `TrainingConfig`。
CourseRoundSet buildPracticeRounds({
  required WordCategory category,
  required PracticeTemplate template,
  required int cardCount,
  math.Random? rng,
}) {
  final random = rng ?? math.Random();
  final words = practiceUsableWords(category)..shuffle(random);
  final courseId = 'practice-${category.categoryId}-${template.id}';
  if (words.length < PracticeTemplate.minWords || cardCount < 1) {
    return CourseRoundSet(
      courseId: courseId,
      categoryId: category.categoryId,
      roundPool: const [],
    );
  }

  final rounds = switch (template) {
    PracticeTemplate.sayWord => _sayWordRounds(words),
    PracticeTemplate.listenTap || PracticeTemplate.tapSelect =>
      _choiceRounds(template, words),
    PracticeTemplate.dragDrop => _dragDropRounds(words),
  };
  return CourseRoundSet(
    courseId: courseId,
    categoryId: category.categoryId,
    roundPool: rounds,
  );
}

/// 认一认：每词一回合，单张正确卡；词音放 extra 供「给提示」播放。
List<TrainingRound> _sayWordRounds(List<Word> words) => [
      for (final word in words)
        TrainingRound.fromJson({
          'templateKey': PracticeTemplate.sayWord.id,
          'contentKey': practiceContentKey,
          'questionString': '这是什么？',
          // 题干音是通用问句；词音只在「给提示」时播（避免变成提示）。
          'questionAudio': AudioAssets.questionWhatIsThis,
          'questionCards': [
            {
              'label': word.name,
              'url': word.image,
              'isCorrect': true,
            },
          ],
          'answerString': word.name,
          'answerType': 'stringEqual',
          'wordId': word.wordId,
          'wordAudio': word.audio,
        }),
    ];

/// 听一听 / 找一找：每词一回合，候选 = 全部启用词，正确卡唯一。
List<TrainingRound> _choiceRounds(
  PracticeTemplate template,
  List<Word> words,
) =>
    [
      for (final word in words)
        TrainingRound.fromJson({
          'templateKey': template.id,
          'contentKey': practiceContentKey,
          'questionString': template == PracticeTemplate.tapSelect
              ? '哪个是${word.name}？'
              : '',
          // 题干音 = 该词词音（引擎进入回合时播放）。
          'questionAudio': word.audio,
          'questionCards': [
            for (final candidate in words)
              {
                'label': candidate.name,
                'url': candidate.image,
                'isCorrect': candidate.wordId == word.wordId,
              },
          ],
          'answerString': word.name,
          'answerType': 'stringEqual',
        }),
    ];

/// 拖一拖：按 3 词分组，余数 1 并入上一组（组大小 2～4），图图配对。
List<TrainingRound> _dragDropRounds(List<Word> words) {
  final groups = <List<Word>>[];
  for (var i = 0; i < words.length; i += 3) {
    groups.add(words.sublist(i, math.min(i + 3, words.length)));
  }
  if (groups.length >= 2 && groups.last.length == 1) {
    final last = groups.removeLast();
    groups.last.addAll(last);
  }
  return [
    for (final group in groups)
      TrainingRound.fromJson({
        'templateKey': PracticeTemplate.dragDrop.id,
        'contentKey': practiceContentKey,
        'questionString': practiceDragQuestion,
        'questionCards': [
          for (final word in group)
            {
              'label': word.name,
              'url': word.image,
              'isCorrect': true,
            },
        ],
        'destCards': [
          for (final word in group)
            {
              'label': word.name,
              'url': word.image,
              'isCorrect': true,
            },
        ],
        'answerType': 'region',
      }),
  ];
}
```

- [x] **步骤 5：运行测试验证通过**

运行：`flutter test test/practice_rounds_test.dart`
预期：全部 PASS。

- [x] **步骤 6：静态检查**

运行：`flutter analyze`
预期：0 issue。

- [x] **步骤 7：Commit**

```powershell
git add lib/features/practice/practice_template.dart lib/features/practice/practice_rounds.dart test/practice_rounds_test.dart
git commit -m "feat(practice): 新增补练题型与回合生成" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 3：模板适配——拖拽目标区图图配对 + 听音去重

**文件：**
- 修改：`lib/features/training/templates/drag_drop/drag_drop_template.dart:74-182`、`lib/features/training/templates/listen_tap/listen_tap_template.dart:34-55`
- 测试：`test/drag_drop_template_test.dart`、`test/listen_tap_template_test.dart`

- [x] **步骤 1：编写失败的测试**

`test/drag_drop_template_test.dart`：

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/content/models/card_info.dart';
import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/core/audio/silent_audio_service.dart';
import 'package:ai4asd/core/ui/placeholder_image.dart';
import 'package:ai4asd/features/training/engine/answer_payload.dart';
import 'package:ai4asd/features/training/engine/round_callbacks.dart';
import 'package:ai4asd/features/training/templates/drag_drop/drag_drop_template.dart';

class _FakeEngine implements RoundEngineApi {
  final List<AnswerPayload> submitted = [];

  @override
  void submitAnswer(AnswerPayload payload) => submitted.add(payload);

  @override
  void requestHint() {}
}

TrainingRound _round({required bool withUrls}) => TrainingRound.fromJson({
      'templateKey': 'dragDrop',
      'contentKey': 'practice',
      'questionString': '把图片拖到一样的位置',
      'questionCards': [
        {
          'label': '苹果',
          'url': withUrls ? 'assets/content/cards/fruit_0.png' : null,
          'isCorrect': true,
        },
        {
          'label': '香蕉',
          'url': withUrls ? 'assets/content/cards/fruit_1.png' : null,
          'isCorrect': true,
        },
      ],
      'destCards': [
        {
          'label': '苹果',
          'url': withUrls ? 'assets/content/cards/fruit_0.png' : null,
          'isCorrect': true,
        },
        {
          'label': '香蕉',
          'url': withUrls ? 'assets/content/cards/fruit_1.png' : null,
          'isCorrect': true,
        },
      ],
      'answerType': 'region',
    });

Future<void> _pump(
  WidgetTester tester,
  TrainingRound round,
  RoundEngineApi engine,
) async {
  final container = ProviderContainer(overrides: [
    audioServiceProvider.overrideWithValue(SilentAudioService()),
  ]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => SizedBox(
            width: 800,
            height: 600,
            child: const DragDropTemplate().build(
              context,
              RoundTemplateArgs(round: round, engine: engine, toast: (_) {}),
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.pump();
}

Future<void> _dragTo(
  WidgetTester tester,
  Finder card,
  Finder target,
) async {
  final gesture = await tester.startGesture(tester.getCenter(card));
  await tester.pump(const Duration(milliseconds: 100));
  await gesture.moveTo(tester.getCenter(target));
  await tester.pump();
  await gesture.up();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('目标卡带 url：空目标区显示目标图片（图图配对）', (tester) async {
    await _pump(tester, _round(withUrls: true), _FakeEngine());

    // 2 张目标图 + 2 张拖卡图。
    expect(find.byType(CardImage), findsNWidgets(4));
    expect(find.byIcon(Icons.shopping_basket), findsNothing);
  });

  testWidgets('目标卡无 url：保持篮子图标 + 文字', (tester) async {
    await _pump(tester, _round(withUrls: false), _FakeEngine());

    expect(find.byIcon(Icons.shopping_basket), findsNWidgets(2));
    expect(find.byType(CardImage), findsNWidgets(2));
  });

  testWidgets('拖到 label 不同的目标区不吸附，拖卡留在池中', (tester) async {
    final engine = _FakeEngine();
    await _pump(tester, _round(withUrls: true), engine);

    final targets = find.byType(DragTarget<CardInfo>);
    expect(targets, findsNWidgets(2));
    expect(find.text('苹果'), findsNWidgets(2)); // 目标区文字 + 拖卡

    // 「苹果」拖卡 → 「香蕉」目标区（label 不同，应拒绝）。
    await _dragTo(tester, find.text('苹果').last, targets.at(1));

    expect(engine.submitted, isEmpty);
    expect(find.text('苹果'), findsNWidgets(2), reason: '拖卡仍在池中');
  });

  testWidgets('同 label 吸附，全组配齐才提交', (tester) async {
    final engine = _FakeEngine();
    await _pump(tester, _round(withUrls: true), engine);

    final targets = find.byType(DragTarget<CardInfo>);

    await _dragTo(tester, find.text('苹果').last, targets.at(0));
    expect(find.text('苹果'), findsOneWidget, reason: '拖卡已离开池');
    expect(engine.submitted, isEmpty);

    await _dragTo(tester, find.text('香蕉').last, targets.at(1));
    expect(engine.submitted.length, 1);
    final payload = engine.submitted.single;
    expect(payload, isA<DropAnswer>());
    expect((payload as DropAnswer).placements.length, 2);
  });
}
```

`test/listen_tap_template_test.dart`：

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/features/training/engine/answer_payload.dart';
import 'package:ai4asd/features/training/engine/round_callbacks.dart';
import 'package:ai4asd/features/training/templates/listen_tap/listen_tap_template.dart';

import 'support/fake_audio.dart';

class _FakeEngine implements RoundEngineApi {
  @override
  void submitAnswer(AnswerPayload payload) {}

  @override
  void requestHint() {}
}

TrainingRound _round() => TrainingRound.fromJson({
      'templateKey': 'listenTap',
      'contentKey': 'practice',
      'questionAudio': 'assets/audio/words/food_binggan.mp3',
      'questionCards': [
        {'label': '饼干', 'isCorrect': true},
        {'label': '酸奶'},
      ],
      'answerString': '饼干',
      'answerType': 'stringEqual',
    });

void main() {
  testWidgets('题干音不自动播放；「再听一遍」仍可手动重播', (tester) async {
    final audio = FakeAudio();
    final container = ProviderContainer(overrides: [
      audioServiceProvider.overrideWithValue(audio),
    ]);
    addTearDown(container.dispose);

    final round = _round();
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => const ListenTapTemplate().build(
              context,
              RoundTemplateArgs(
                round: round,
                engine: _FakeEngine(),
                toast: (_) {},
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pump();

    // 引擎进入回合时负责播题干音；模板不得再自动播一遍（规格 §5.6）。
    expect(audio.questions, isEmpty);

    await tester.tap(find.text('再听一遍'));
    await tester.pump();
    expect(audio.questions.length, 1);
    expect(audio.questions.single, ['assets/audio/words/food_binggan.mp3']);
  });
}
```

- [x] **步骤 2：运行测试确认失败**

运行：

```powershell
flutter test test/drag_drop_template_test.dart test/listen_tap_template_test.dart
```

预期：
- 拖拽图片测试 FAIL（空目标区仍是篮子图标，`CardImage` 只有 2 个）；
- label 不匹配测试 FAIL（当前 `!hasPlaced` 会接受任意拖卡）；
- 听音测试 FAIL（`initState` 自动播放，`audio.questions` 已有 1 条）。

- [x] **步骤 3：修改 `drag_drop_template.dart`**

3a. 目标区改为弹性宽度（`_DragDropViewState.build` 的目标区 `Row`）：

```dart
          Expanded(
            flex: 3,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final dest in round.destCards)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: _DropZone(
                        dest: dest,
                        placed: _placed[dest.label],
                        highlighted: widget.args.hintVisible &&
                            !_placed.containsKey(dest.label),
                        onAccept: (dragged) => _onAccept(dragged, dest),
                      ),
                    ),
                  ),
              ],
            ),
          ),
```

3b. 目标区只接受同 label 拖卡（`_DropZone.build` 开头）：

```dart
    return DragTarget<CardInfo>(
      // 只接受 label 相同的拖卡：放错不吸附，避免一次误放占满目标后无法纠正。
      onWillAcceptWithDetails: (details) =>
          !hasPlaced && details.data.label == dest.label,
      onAcceptWithDetails: (details) => onAccept(details.data),
```

3c. 删除 `Container` 的固定宽度（原 `width: 220,` 一行删除），保留 `height: 230`：

```dart
        return Container(
          height: 230,
          decoration: BoxDecoration(
```

3d. 空状态显示目标图片（`_DropZone.build` 的 `else` 分支）：

```dart
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // 目标卡带图时显示目标图片，支持非阅读儿童做图图配对；
                    // 无图（旧数据）保持篮子图标 + 文字。
                    if (dest.url != null)
                      CardImage(url: dest.url, label: dest.label, size: 100)
                    else
                      const Icon(Icons.shopping_basket,
                          size: 64, color: Color(0xFFBDBDBD)),
                    const SizedBox(height: 6),
                    Text(dest.label,
                        style: const TextStyle(
                            fontSize: 18, color: Color(0xFF757575))),
                  ],
                ),
```

- [x] **步骤 4：修改 `listen_tap_template.dart`**

删除 `_ListenTapViewState` 的整个 `initState` 方法：

```dart
  @override
  void initState() {
    super.initState();
    // 进回合自动播题音（听音辨声入口动作）。
    WidgetsBinding.instance.addPostFrameCallback((_) => _play());
  }
```

并给 `_play` 加注释（题干音统一由引擎在进入回合时播放，避免连续播两遍）：

```dart
  /// 手动重播题干音（「再听一遍」按钮）。
  ///
  /// 进入回合的题干音统一由引擎播放（规格 §5.6）；模板不再自动播，
  /// 否则补练的 listenTap 回合会连续播两遍。
  void _play() {
```

- [x] **步骤 5：运行测试验证通过**

运行：

```powershell
flutter test test/drag_drop_template_test.dart test/listen_tap_template_test.dart
```

预期：全部 PASS。

- [x] **步骤 6：回归受影响的模板测试**

运行：

```powershell
flutter test test/say_word_template_test.dart test/sequence_tap_template_test.dart test/tap_select_tap_test.dart test/instruction_screen_test.dart
```

预期：全部 PASS（dragDrop / listenTap 未被这些页面使用，行为不变）。

- [x] **步骤 7：Commit**

```powershell
git add lib/features/training/templates/drag_drop/drag_drop_template.dart lib/features/training/templates/listen_tap/listen_tap_template.dart test/drag_drop_template_test.dart test/listen_tap_template_test.dart
git commit -m "fix(training): 拖拽目标区支持图片配对并去掉听音重复自动播放" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 4：补练类别选择页与 `/practice` 路由

**文件：**
- 创建：`lib/features/practice/practice_screen.dart`
- 修改：`lib/app/router.dart:1-68`、`lib/features/today/today_screen.dart:36-41`、`lib/features/today/today_complete_view.dart:40-43`
- 测试：`test/practice_screen_test.dart`

- [x] **步骤 1：编写失败的测试**

`test/practice_screen_test.dart`：

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/app/router.dart';
import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/core/audio/silent_audio_service.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/core/ui/placeholder_image.dart';

import 'support/test_data.dart';

/// 补练页测试容器：不依赖今日计划 / 记录仓库。
Future<ProviderContainer> _pumpPractice(
  WidgetTester tester, {
  String location = '/practice',
  Map<String, Object> prefsValues = const {},
}) async {
  SharedPreferences.setMockInitialValues(prefsValues);
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    wordBankRepositoryProvider.overrideWithValue(
      const FakeWordBankRepository(),
    ),
    audioServiceProvider.overrideWithValue(SilentAudioService()),
  ]);
  addTearDown(container.dispose);

  // 先定位再挂载：避免首帧落到 / 构建 TodayScreen（本文件不依赖今日计划）。
  appRouter.go(location);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(routerConfig: appRouter),
  ));
  await tester.pumpAndSettle();
  return container;
}

/// 宽屏 4 列 × 2 行：8 个类别卡片全部在视口内（GridView.builder 懒构建）。
void _wideViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('8 个类别卡片：名称与可用词数正确', (tester) async {
    _wideViewport(tester);
    await _pumpPractice(tester);

    for (final name in [
      '食物',
      '水果',
      '日常用品',
      '动物',
      '身体部位',
      '衣物',
      '交通工具',
      '动作词',
    ]) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    expect(find.text('4 个词'), findsNWidgets(2));
    expect(find.text('2 个词'), findsNWidgets(6));
  });

  testWidgets('封面取首个启用词图片', (tester) async {
    _wideViewport(tester);
    await _pumpPractice(tester);

    expect(
      find.byWidgetPredicate((w) =>
          w is CardImage && w.url == 'assets/content/cards/food_0.png'),
      findsOneWidget,
    );
  });

  testWidgets('首个词停用后封面顺延到下一个启用词', (tester) async {
    _wideViewport(tester);
    await _pumpPractice(tester, prefsValues: {
      'words.disabled': ['food_0'],
    });

    expect(
      find.byWidgetPredicate((w) =>
          w is CardImage && w.url == 'assets/content/cards/food_1.png'),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate((w) =>
          w is CardImage && w.url == 'assets/content/cards/food_0.png'),
      findsNothing,
    );
    expect(find.text('3 个词'), findsOneWidget);
  });

  testWidgets('全部词停用：卡片显示 0 个词 + 图标占位', (tester) async {
    _wideViewport(tester);
    await _pumpPractice(tester, prefsValues: {
      'words.disabled': ['food_0', 'food_1', 'food_2', 'food_3'],
    });

    expect(find.text('0 个词'), findsOneWidget);
    expect(find.byIcon(Icons.image), findsOneWidget);
  });

  testWidgets('可用词 < 2 的类别：点击 toast 提示，不打开弹层', (tester) async {
    _wideViewport(tester);
    await _pumpPractice(tester, prefsValues: {
      'words.disabled': ['food_1', 'food_2', 'food_3'],
    });

    await tester.tap(find.text('食物'));
    await tester.pump();

    expect(find.text('可用词不足（至少 2 个）'), findsOneWidget);
    expect(find.textContaining('选一种练法'), findsNothing);
    // 等 toast 自动消失，避免测试结束时还有挂起的计时器。
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('点类别卡片打开题型弹层：4 个选项齐全', (tester) async {
    _wideViewport(tester);
    await _pumpPractice(tester);

    await tester.tap(find.text('食物'));
    await tester.pumpAndSettle();

    expect(find.text('食物 · 选一种练法'), findsOneWidget);
    expect(find.text('认一认'), findsOneWidget);
    expect(find.text('听一听'), findsOneWidget);
    expect(find.text('找一找'), findsOneWidget);
    expect(find.text('拖一拖'), findsOneWidget);
    expect(find.byIcon(Icons.record_voice_over), findsOneWidget);
    expect(find.byIcon(Icons.hearing), findsOneWidget);
    expect(find.byIcon(Icons.search), findsOneWidget);
    expect(find.byIcon(Icons.open_with), findsOneWidget);
  });

  testWidgets('?category=food 进入时自动打开食物弹层', (tester) async {
    _wideViewport(tester);
    await _pumpPractice(tester, location: '/practice?category=food');

    expect(find.text('食物 · 选一种练法'), findsOneWidget);
  });

  testWidgets('可用词 < 2：弹层 4 个选项禁用并提示原因', (tester) async {
    _wideViewport(tester);
    await _pumpPractice(
      tester,
      location: '/practice?category=food',
      prefsValues: {
        'words.disabled': ['food_1', 'food_2', 'food_3'],
      },
    );

    expect(find.text('可用词不足（至少 2 个）'), findsNWidgets(4));
    final tiles = tester.widgetList<ListTile>(find.byType(ListTile)).toList();
    expect(tiles.length, 4);
    expect(tiles.every((t) => t.enabled == false), isTrue);

    // 点击禁用项不导航、弹层仍在。
    await tester.tap(find.text('认一认'));
    await tester.pumpAndSettle();
    expect(find.text('食物 · 选一种练法'), findsOneWidget);
  });

  testWidgets('窄屏 360x640：页面可滚动且不溢出', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _pumpPractice(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('食物'), findsOneWidget);
    expect(find.text('选一类，陪孩子多练几轮'), findsOneWidget);
  });
}
```

- [x] **步骤 2：运行测试确认失败**

运行：`flutter test test/practice_screen_test.dart`
预期：FAIL——`/practice` 路由不存在，页面找不到「食物」等类别。

- [x] **步骤 3：创建类别选择页**

`lib/features/practice/practice_screen.dart`：

```dart
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../content/models/word.dart';
import '../../content/word_bank_repository.dart';
import '../../core/storage/prefs_service.dart';
import '../../core/storage/storage_keys.dart';
import '../../core/ui/app_toast.dart';
import '../../core/ui/placeholder_image.dart';
import 'practice_rounds.dart';
import 'practice_template.dart';

/// 补练类别选择页（规格 §4.2）：8 类词库网格 + 题型弹层。
class PracticeScreen extends ConsumerStatefulWidget {
  const PracticeScreen({super.key, this.initialCategoryId});

  /// `?category=<id>`：进入后自动打开该类别题型弹层（结算页「换个题型」用）。
  final String? initialCategoryId;

  @override
  ConsumerState<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends ConsumerState<PracticeScreen> {
  bool _autoSheetHandled = false;

  @override
  void didUpdateWidget(covariant PracticeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 路由复用时（同一路径、仅 query 变化）允许再次自动打开。
    if (oldWidget.initialCategoryId != widget.initialCategoryId) {
      _autoSheetHandled = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(wordBankProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('补练')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('词库加载失败：$e', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => ref.invalidate(wordBankProvider),
                child: const Text('重试'),
              ),
            ],
          ),
        ),
        data: (rawBank) {
          final bank = applyDisabled(rawBank, _disabledIds());
          _maybeAutoOpen(bank);
          return _CategoryGrid(bank: bank, onCategoryTap: _onCategoryTap);
        },
      ),
    );
  }

  Set<String> _disabledIds() => ref
      .read(sharedPrefsProvider)
      .getStringList(StorageKeys.wordsDisabled)
      .toSet();

  void _maybeAutoOpen(WordBank bank) {
    final categoryId = widget.initialCategoryId;
    if (_autoSheetHandled || categoryId == null || categoryId.isEmpty) return;
    _autoSheetHandled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final category in bank.categories) {
        if (category.categoryId == categoryId) {
          _openTemplateSheet(category);
          return;
        }
      }
    });
  }

  void _onCategoryTap(WordCategory category) {
    final usable = practiceUsableWords(category).length;
    if (usable < PracticeTemplate.minWords) {
      AppToast.show(
        context,
        '可用词不足（至少 ${PracticeTemplate.minWords} 个）',
      );
      return;
    }
    _openTemplateSheet(category);
  }

  void _openTemplateSheet(WordCategory category) {
    final usable = practiceUsableWords(category).length;
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
              child: Text(
                '${category.name} · 选一种练法',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            for (final template in PracticeTemplate.values)
              ListTile(
                enabled: usable >= PracticeTemplate.minWords,
                leading: Icon(template.icon),
                title: Text(
                  template.title,
                  style: const TextStyle(fontSize: 18),
                ),
                subtitle: Text(
                  usable >= PracticeTemplate.minWords
                      ? template.description
                      : '可用词不足（至少 ${PracticeTemplate.minWords} 个）',
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  context.push(
                    '/practice/${category.categoryId}/${template.id}',
                  );
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

/// 类别网格：宽屏 4 列 × 2 行；窄屏 2 列可滚动。
class _CategoryGrid extends StatelessWidget {
  const _CategoryGrid({required this.bank, required this.onCategoryTap});

  final WordBank bank;
  final void Function(WordCategory category) onCategoryTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 16, 24, 0),
              child: Text(
                '选一类，陪孩子多练几轮',
                style: TextStyle(fontSize: 18, color: Color(0xFF8D6E63)),
              ),
            ),
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.all(24),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: wide ? 4 : 2,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 16,
                  childAspectRatio: wide ? 1.15 : 0.8,
                ),
                itemCount: bank.categories.length,
                itemBuilder: (context, index) {
                  final category = bank.categories[index];
                  return _CategoryCard(
                    category: category,
                    coverSize: wide ? 96 : 64,
                    onTap: () => onCategoryTap(category),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.category,
    required this.coverSize,
    required this.onTap,
  });

  final WordCategory category;
  final double coverSize;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final usable = practiceUsableWords(category);
    final enabled = usable.length >= PracticeTemplate.minWords;
    final cover = usable.isEmpty ? null : usable.first.image;

    return Card(
      color: enabled ? null : const Color(0xFFEEEEEE),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: cover == null
                      ? const Icon(
                          Icons.image,
                          size: 64,
                          color: Color(0xFFBDBDBD),
                        )
                      : CardImage(
                          url: cover,
                          label: category.name,
                          size: coverSize,
                        ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                category.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: enabled ? null : const Color(0xFF9E9E9E),
                ),
              ),
              Text(
                '${usable.length} 个词',
                style: const TextStyle(
                  fontSize: 14,
                  color: Color(0xFF8D6E63),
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

- [x] **步骤 4：注册 `/practice` 路由**

`lib/app/router.dart`：

4a. 在 import 区加：

```dart
import '../features/practice/practice_screen.dart';
```

4b. 在 `/` 路由之后加：

```dart
    // 补练（原课程墙位置）：8 类词库 × 4 种题型（规格 §4）。
    GoRoute(
      path: '/practice',
      builder: (ctx, state) => PracticeScreen(
        initialCategoryId: state.uri.queryParameters['category'],
      ),
    ),
```

4c. 更新路由表头注释，加一行（`/library` 行留到任务 6 删除）：

```dart
/// /practice         补练：类别选择（原课程墙位置）
```

- [x] **步骤 5：今日页与完成页入口改指向补练**

`lib/features/today/today_screen.dart`：

```dart
              IconButton(
                tooltip: '补练',
                icon: const Icon(Icons.grid_view),
                onPressed: () => context.push('/practice'),
              ),
```

`lib/features/today/today_complete_view.dart`：

```dart
              OutlinedButton(
                onPressed: () => context.push('/practice'),
                child: const Text('去补练看看'),
              ),
```

- [x] **步骤 6：运行测试验证通过**

运行：

```powershell
flutter test test/practice_screen_test.dart test/today_screen_test.dart
```

预期：全部 PASS（today_screen_test 不依赖该入口文案，行为不变）。

- [x] **步骤 7：Commit**

```powershell
git add lib/features/practice/practice_screen.dart lib/app/router.dart lib/features/today/today_screen.dart lib/features/today/today_complete_view.dart test/practice_screen_test.dart
git commit -m "feat(practice): 新增补练类别选择页" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 5：补练会话页、训练壳与结算

**文件：**
- 创建：`lib/features/practice/practice_scaffold.dart`、`lib/features/practice/practice_session_screen.dart`
- 修改：`lib/app/router.dart`（加会话路由）、`test/support/fake_audio.dart`（加 `stopQuestionCalls`）
- 测试：`test/practice_session_test.dart`、`test/practice_screen_test.dart`（补导航用例）

- [x] **步骤 1：给 `FakeAudio` 增加停音计数**

`test/support/fake_audio.dart`（整体替换，保留原 import）：

```dart
import 'package:ai4asd/core/audio/audio_service.dart';

/// 记录音频调用的假实现（断言指令音 / 题干音 / 词音 / 正误音 / 表扬 / 停音）。
class FakeAudio implements AudioService {
  final List<List<String?>> questions = [];
  int correct = 0;
  int incorrect = 0;
  int praise = 0;
  int stopQuestionCalls = 0;

  @override
  Future<void> playQuestion(List<String?> assetPaths) async =>
      questions.add(assetPaths);
  @override
  Future<void> playCorrect(String? assetPath) async => correct++;
  @override
  Future<void> playIncorrect(String? assetPath) async => incorrect++;
  @override
  Future<void> playPraise(List<String?> assetPaths) async => praise++;
  @override
  Future<void> playBgm(String? assetPath) async {}
  @override
  Future<void> stopBgm() async {}
  @override
  Future<void> stopQuestion() async => stopQuestionCalls++;
  @override
  Future<void> playApplause(String? assetPath) async {}
  @override
  Future<void> playClick(String? assetPath) async {}
  @override
  Future<void> pauseAll() async {}
  @override
  Future<void> resumeAll() async {}
  @override
  Future<void> disposeAll() async {}
}
```

- [x] **步骤 2：创建补练训练壳**

`lib/features/practice/practice_scaffold.dart`：

```dart
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../content/models/training_round.dart';
import '../../core/audio/audio_assets.dart';
import '../../core/ui/app_button.dart';
import '../training/engine/judging.dart';
import '../training/engine/round_callbacks.dart';
import '../training/engine/round_engine.dart';
import '../training/engine/round_engine_state.dart';
import '../training/engine/template_registry.dart';
import '../training/templates/say_word/say_word_template.dart';
import 'practice_template.dart';

/// 补练专用训练壳（规格 §4.4）：顶部信息条 + 模板分派 + 瞬时反馈 + 结算。
///
/// 与旧 TrainingScaffold 的差异：不挂设置面板、不弹鼓励层；
/// 结算页提供「再练一次 / 换个题型 / 返回类别」。
class PracticeScaffold extends ConsumerWidget {
  const PracticeScaffold({
    super.key,
    required this.categoryName,
    required this.template,
    required this.onRestart,
    required this.onChangeTemplate,
    required this.onBackToCategories,
  });

  final String categoryName;
  final PracticeTemplate template;
  final VoidCallback onRestart;
  final VoidCallback onChangeTemplate;
  final VoidCallback onBackToCategories;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final engine = ref.watch(roundEngineProvider.notifier);
    final state = ref.watch(roundEngineProvider);

    switch (state.phase) {
      case RoundPhase.sessionLoading:
        return const Center(child: CircularProgressIndicator());

      case RoundPhase.awaitingSetup:
        return _PracticeMessage(
          message: '无法开始练习',
          onBack: onBackToCategories,
        );

      case RoundPhase.roundActive:
      case RoundPhase.hintRound:
        final round = state.currentRound;
        if (round == null) {
          return _PracticeMessage(
            message: '回合数据缺失',
            onBack: onBackToCategories,
          );
        }
        final args = RoundTemplateArgs(
          round: round,
          engine: engine,
          toast: (msg) => _toast(context, msg),
          hintVisible: state.hintVisible,
        );
        final body = round.templateKey == PracticeTemplate.sayWord.id
            ? SayWordTemplate(onHint: () => _playHint(ref)).build(context, args)
            : ref
                    .watch(roundTemplateRegistryProvider)
                    .byKey(round.templateKey)
                    ?.build(context, args) ??
                const Center(child: Text('未知题型'));
        return Stack(
          children: [
            Column(
              children: [
                _TopBar(
                  categoryName: categoryName,
                  templateTitle: template.title,
                  state: state,
                  round: round,
                ),
                Expanded(child: body),
              ],
            ),
            // 答对/答错的瞬时视觉反馈（复用引擎 VerdictKind）。
            if (state.lastVerdict != null)
              _VerdictFlash(kind: state.lastVerdict!),
          ],
        );

      case RoundPhase.sessionFinished:
        return _PracticeFinished(
          totalRounds: state.session?.maxRoundCount ?? 0,
          mistakes: state.totalMistakes,
          onRestart: onRestart,
          onChangeTemplate: onChangeTemplate,
          onBackToCategories: onBackToCategories,
        );
    }
  }

  /// 「给提示」示范音：播当前回合的词音（认一认模板的 onHint 钩子）。
  void _playHint(WidgetRef ref) {
    final round = ref.read(roundEngineProvider).currentRound;
    final wordAudio = round?.extra['wordAudio']?.toString();
    if (wordAudio == null || wordAudio.isEmpty) return;
    ref.read(audioServiceProvider).playQuestion([wordAudio]);
  }

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        duration: const Duration(milliseconds: 1500),
        behavior: SnackBarBehavior.floating,
      ));
  }
}

/// 顶部信息条：类别名 · 题型名 / 题干 / 第 x/N 题。
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.categoryName,
    required this.templateTitle,
    required this.state,
    required this.round,
  });

  final String categoryName;
  final String templateTitle;
  final RoundEngineState state;
  final TrainingRound round;

  @override
  Widget build(BuildContext context) {
    final middle = switch (round.templateKey) {
      'tapSelect' || 'dragDrop' => round.questionString,
      'listenTap' => '听一听，点一点',
      // sayWord 模板内已有「这是什么？」题干，这里不再重复。
      _ => '',
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      color: const Color(0xFFF6E7C8),
      child: Row(
        children: [
          Text(
            '$categoryName · $templateTitle',
            style: const TextStyle(fontSize: 16, color: Color(0xFF8D6E63)),
          ),
          Expanded(
            child: Center(
              child: Text(
                middle,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
          Text(
            '第 ${state.roundIndex + 1}/${state.session?.maxRoundCount ?? 0} 题',
            style: const TextStyle(fontSize: 16, color: Color(0xFF8D6E63)),
          ),
        ],
      ),
    );
  }
}

/// 答对/答错瞬时反馈（对=绿色勾；错=红色叉）。
class _VerdictFlash extends StatelessWidget {
  const _VerdictFlash({required this.kind});

  final VerdictKind kind;

  @override
  Widget build(BuildContext context) {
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

/// 结算页（规格 §6.4）：再练一次 / 换个题型 / 返回类别。
class _PracticeFinished extends StatelessWidget {
  const _PracticeFinished({
    required this.totalRounds,
    required this.mistakes,
    required this.onRestart,
    required this.onChangeTemplate,
    required this.onBackToCategories,
  });

  final int totalRounds;
  final int mistakes;
  final VoidCallback onRestart;
  final VoidCallback onChangeTemplate;
  final VoidCallback onBackToCategories;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.emoji_events, size: 90, color: Color(0xFFFFC107)),
          const SizedBox(height: 16),
          const Text(
            '练完啦！',
            style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text('本次 $totalRounds 题', style: const TextStyle(fontSize: 18)),
          const SizedBox(height: 4),
          Text(
            mistakes == 0 ? '一次都没错，太棒了！' : '出错 $mistakes 次，继续加油！',
            style: const TextStyle(fontSize: 18, color: Color(0xFF616161)),
          ),
          const SizedBox(height: 28),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              AppButton(
                onPressed: onRestart,
                child: const Text('再练一次', style: TextStyle(fontSize: 18)),
              ),
              OutlinedButton(
                onPressed: onChangeTemplate,
                child: const Text('换个题型'),
              ),
              OutlinedButton(
                onPressed: onBackToCategories,
                child: const Text('返回类别'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 异常态提示（无法开始 / 词库失败 / 类别词不足）。
class _PracticeMessage extends StatelessWidget {
  const _PracticeMessage({required this.message, required this.onBack});

  final String message;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(message, style: const TextStyle(fontSize: 20)),
          const SizedBox(height: 16),
          OutlinedButton(onPressed: onBack, child: const Text('返回')),
        ],
      ),
    );
  }
}
```

- [x] **步骤 3：创建补练会话页**

`lib/features/practice/practice_session_screen.dart`：

```dart
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../content/models/training_mode.dart';
import '../../content/models/word.dart';
import '../../content/word_bank_repository.dart';
import '../../core/storage/prefs_service.dart';
import '../../core/storage/storage_keys.dart';
import '../training/engine/round_engine.dart';
import '../training/engine/session_assembler.dart';
import 'practice_rounds.dart';
import 'practice_scaffold.dart';
import 'practice_template.dart';

/// 补练会话页（规格 §4.4）：词库 → 回合池 → 引擎 → PracticeScaffold。
///
/// 全程不读写训练记录（规格 §6.3）：不 import core/record/*、
/// 不读写 recordStoreProvider / todayProvider。
class PracticeSessionScreen extends ConsumerStatefulWidget {
  const PracticeSessionScreen({
    super.key,
    required this.categoryId,
    required this.templateKey,
  });

  final String categoryId;
  final String templateKey;

  @override
  ConsumerState<PracticeSessionScreen> createState() =>
      _PracticeSessionScreenState();
}

class _PracticeSessionScreenState extends ConsumerState<PracticeSessionScreen> {
  late final RoundEngine _sessionEngine;
  late final PracticeTemplate? _template;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _sessionEngine = ref.read(roundEngineProvider.notifier);
    _template = PracticeTemplate.tryParse(widget.templateKey);
    if (_template == null) {
      // 非法题型：回退选择页（规格 §4.1）。不能 build 期间改路由。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go('/practice');
      });
    }
  }

  @override
  void dispose() {
    // 非按钮退出（系统返回/手势/路由替换）也停引擎，避免旧计时器推进新会话。
    _sessionEngine.exitSession();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final template = _template;
    if (template == null) return const SizedBox.shrink();
    final async = ref.watch(wordBankProvider);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: _exit),
        title: const Text('补练'),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _MessageView(
          message: '词库加载失败：$e',
          onBack: _exit,
        ),
        data: (rawBank) {
          final bank = applyDisabled(rawBank, _disabledIds());
          final category = _findCategory(bank, widget.categoryId);
          if (category == null ||
              practiceUsableWords(category).length <
                  PracticeTemplate.minWords) {
            return _MessageView(
              message: '这个类别暂时没有足够的词',
              onBack: _exit,
            );
          }
          if (!_started) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _startSession(category, template);
            });
            return const Center(child: CircularProgressIndicator());
          }
          return PracticeScaffold(
            categoryName: category.name,
            template: template,
            onRestart: () => _startSession(category, template),
            onChangeTemplate: () =>
                context.go('/practice?category=${category.categoryId}'),
            onBackToCategories: () => context.go('/practice'),
          );
        },
      ),
    );
  }

  Set<String> _disabledIds() => ref
      .read(sharedPrefsProvider)
      .getStringList(StorageKeys.wordsDisabled)
      .toSet();

  WordCategory? _findCategory(WordBank bank, String categoryId) {
    for (final category in bank.categories) {
      if (category.categoryId == categoryId) return category;
    }
    return null;
  }

  void _startSession(WordCategory category, PracticeTemplate template) {
    if (!mounted) return;
    final cardCount = practiceCardCount(category);
    final pool = buildPracticeRounds(
      category: category,
      template: template,
      cardCount: cardCount,
    );
    _started = true;
    _sessionEngine.start(
      pool: pool,
      config: TrainingConfig(
        courseId: pool.courseId,
        categoryId: category.categoryId,
        mode: TrainingMode.teachEasy,
        selectedContents: const [practiceContentKey],
        cardCount: cardCount,
      ),
      settingSaved: true,
      lightFeedback: true,
      toast: _toast,
    );
    setState(() {});
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        duration: const Duration(milliseconds: 1500),
        behavior: SnackBarBehavior.floating,
      ));
  }

  /// 中途返回：停引擎；可 pop 则回上一页，深链直达则回选择页（规格 §6.4）。
  void _exit() {
    _sessionEngine.exitSession();
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/practice');
    }
  }
}

class _MessageView extends StatelessWidget {
  const _MessageView({required this.message, required this.onBack});

  final String message;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: onBack, child: const Text('返回')),
        ],
      ),
    );
  }
}
```

- [x] **步骤 4：注册会话路由**

`lib/app/router.dart`：

4a. 在 import 区加：

```dart
import '../features/practice/practice_session_screen.dart';
```

4b. 在 `/practice` 路由之后加：

```dart
    GoRoute(
      path: '/practice/:categoryId/:templateKey',
      builder: (ctx, state) => PracticeSessionScreen(
        categoryId: state.pathParameters['categoryId'] ?? '',
        templateKey: state.pathParameters['templateKey'] ?? '',
      ),
    ),
```

4c. 路由表头注释加一行：

```dart
/// /practice/:categoryId/:templateKey  补练会话
```

- [x] **步骤 5：编写会话测试**

`test/practice_session_test.dart`：

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/app/router.dart';
import 'package:ai4asd/content/models/card_info.dart';
import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/core/audio/audio_service.dart';
import 'package:ai4asd/core/audio/silent_audio_service.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';

import 'support/fake_audio.dart';
import 'support/test_data.dart';

/// 补练会话测试容器：**故意不 override recordStoreProvider**，
/// 补练链路无记录依赖（规格 §6.3）——一旦误接记录层，本文件全部用例会崩。
Future<ProviderContainer> _pumpSession(
  WidgetTester tester, {
  String location = '/practice/food/sayWord',
  Map<String, Object> prefsValues = const {},
  AudioService? audio,
}) async {
  SharedPreferences.setMockInitialValues(prefsValues);
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    wordBankRepositoryProvider.overrideWithValue(
      const FakeWordBankRepository(),
    ),
    audioServiceProvider.overrideWithValue(audio ?? SilentAudioService()),
  ]);
  addTearDown(container.dispose);

  // 先定位再挂载：首帧直接进补练路由，不构建今日计划。
  appRouter.go(location);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(routerConfig: appRouter),
  ));
  await tester.pumpAndSettle();
  return container;
}

/// 完成 4 个 sayWord 回合（food 类 4 个启用词）。
Future<void> _finishSayWord(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    expect(find.text('说对了'), findsOneWidget);
    await tester.tap(find.text('说对了'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));
  }
}

void main() {
  testWidgets('进入 sayWord：引擎启动并渲染家长判定条', (tester) async {
    await _pumpSession(tester);

    expect(find.text('食物 · 认一认'), findsOneWidget);
    expect(find.text('第 1/4 题'), findsOneWidget);
    expect(find.text('这是什么？'), findsOneWidget);
    expect(find.text('说对了'), findsOneWidget);
    expect(find.text('提示后说对'), findsOneWidget);
    expect(find.text('没说'), findsOneWidget);
  });

  testWidgets('完成全部回合 → 结算页三个按钮', (tester) async {
    await _pumpSession(tester);
    await _finishSayWord(tester);

    expect(find.text('练完啦！'), findsOneWidget);
    expect(find.text('本次 4 题'), findsOneWidget);
    expect(find.text('一次都没错，太棒了！'), findsOneWidget);
    expect(find.text('再练一次'), findsOneWidget);
    expect(find.text('换个题型'), findsOneWidget);
    expect(find.text('返回类别'), findsOneWidget);
  });

  testWidgets('再练一次：同题型重新开始，回合数不变', (tester) async {
    await _pumpSession(tester);
    await _finishSayWord(tester);

    await tester.tap(find.text('再练一次'));
    await tester.pump();

    expect(find.text('练完啦！'), findsNothing);
    expect(find.text('第 1/4 题'), findsOneWidget);
    expect(find.text('说对了'), findsOneWidget);
  });

  testWidgets('换个题型：回到选择页并自动打开该类别弹层', (tester) async {
    await _pumpSession(tester);
    await _finishSayWord(tester);

    await tester.tap(find.text('换个题型'));
    await tester.pumpAndSettle();

    expect(find.text('食物 · 选一种练法'), findsOneWidget);
  });

  testWidgets('返回类别：回到选择页', (tester) async {
    await _pumpSession(tester);
    await _finishSayWord(tester);

    await tester.tap(find.text('返回类别'));
    await tester.pumpAndSettle();

    expect(find.text('选一类，陪孩子多练几轮'), findsOneWidget);
  });

  testWidgets('中途返回：停引擎（停音）并回选择页', (tester) async {
    final audio = FakeAudio();
    await _pumpSession(tester, audio: audio);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.text('选一类，陪孩子多练几轮'), findsOneWidget);
    expect(audio.stopQuestionCalls, greaterThanOrEqualTo(1));
  });

  testWidgets('类别可用词 < 2：提示并返回', (tester) async {
    await _pumpSession(
      tester,
      prefsValues: {
        'words.disabled': ['food_1', 'food_2', 'food_3'],
      },
    );

    expect(find.text('这个类别暂时没有足够的词'), findsOneWidget);
    await tester.tap(find.text('返回'));
    await tester.pumpAndSettle();
    expect(find.text('选一类，陪孩子多练几轮'), findsOneWidget);
  });

  testWidgets('非法题型：回退选择页', (tester) async {
    await _pumpSession(tester, location: '/practice/food/bogus');
    expect(find.text('选一类，陪孩子多练几轮'), findsOneWidget);
  });

  testWidgets('listenTap：题干音由引擎只播一次', (tester) async {
    final audio = FakeAudio();
    await _pumpSession(
      tester,
      location: '/practice/food/listenTap',
      audio: audio,
    );

    expect(audio.questions.length, 1);
    expect(audio.questions.single.single, startsWith('assets/audio/words/'));
  });

  testWidgets('dragDrop：4 词合成一组，图图配对目标区可渲染', (tester) async {
    await _pumpSession(tester, location: '/practice/food/dragDrop');

    expect(find.text('食物 · 拖一拖'), findsOneWidget);
    expect(find.text('第 1/1 题'), findsOneWidget);
    expect(find.byType(DragTarget<CardInfo>), findsNWidgets(4));
  });
}
```

- [x] **步骤 6：运行会话测试**

运行：`flutter test test/practice_session_test.dart`
预期：全部 PASS。

- [x] **步骤 7：补选择页 → 会话页导航用例**

在 `test/practice_screen_test.dart` 的 `main()` 末尾追加：

```dart
  testWidgets('点题型选项进入对应练习会话', (tester) async {
    _wideViewport(tester);
    await _pumpPractice(tester);

    await tester.tap(find.text('食物'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('认一认'));
    await tester.pumpAndSettle();

    expect(find.text('食物 · 认一认'), findsOneWidget);
    expect(find.text('第 1/4 题'), findsOneWidget);
    expect(find.text('说对了'), findsOneWidget);
  });
```

- [x] **步骤 8：运行两个测试文件**

运行：

```powershell
flutter test test/practice_screen_test.dart test/practice_session_test.dart
```

预期：全部 PASS。

- [x] **步骤 9：验证补练链路无记录依赖**

运行：

```powershell
Select-String -Path "lib\features\practice\*.dart" -Pattern "core/record|record_store|practice_event|today_controller|todayProvider|today_state"
```

预期：无输出（补练不 import 记录层与今日计划）。

- [x] **步骤 10：Commit**

```powershell
git add lib/features/practice/practice_scaffold.dart lib/features/practice/practice_session_screen.dart lib/app/router.dart test/practice_session_test.dart test/practice_screen_test.dart test/support/fake_audio.dart
git commit -m "feat(practice): 新增补练会话页与结算" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 6：清理旧课程墙、内容仓库与配置

**文件：**
- 修改：`lib/app/router.dart`、`lib/main.dart`、`pubspec.yaml`、`lib/core/storage/storage_keys.dart`、`lib/content/models/training_mode.dart`、`lib/features/training/engine/round_callbacks.dart:13`、`lib/features/eval/eval_screen.dart:478`、`test/parent_auth_sheet_test.dart`、`test/today_flow_test.dart`、`test/widget_test.dart`、`test/session_assembler_test.dart`
- 删除：见步骤 1

- [x] **步骤 1：删除旧课程墙文件与资源**

```powershell
Remove-Item -Recurse -Force "lib\features\home"
Remove-Item -Force "lib\features\training\training_screen.dart"
Remove-Item -Force "lib\features\training\setting_panel.dart"
Remove-Item -Force "lib\features\training\widgets\training_scaffold.dart"
Remove-Item -Force "lib\features\training\widgets\hint_round_overlay.dart"
Remove-Item -Force "lib\content\content_repository.dart"
Remove-Item -Recurse -Force "lib\content\mock"
Remove-Item -Recurse -Force "lib\content\remote"
Remove-Item -Recurse -Force "lib\core\net"
Remove-Item -Force "lib\content\models\course_models.dart"
Remove-Item -Force "assets\content\catalog.json"
Remove-Item -Recurse -Force "assets\content\icons"
Remove-Item -Recurse -Force "assets\content\courses"
Remove-Item -Force "tools\gen_catalog.dart"
Remove-Item -Force "test\catalog_test.dart"
Remove-Item -Force "test\setting_panel_test.dart"
```

- [x] **步骤 2：清理路由**

`lib/app/router.dart`：

2a. 删除两个 import：

```dart
import '../features/home/home_screen.dart';
import '../features/training/training_screen.dart';
```

2b. 删除两个路由：

```dart
    // 原课程墙整体搬到 /library，代码保留，随时可回去玩。
    GoRoute(path: '/library', builder: (ctx, state) => const HomeScreen()),
```

```dart
    GoRoute(
      path: '/training/:courseId',
      builder: (ctx, state) => TrainingScreen(
        courseId: state.pathParameters['courseId'] ?? '',
      ),
    ),
```

2c. 把路由表头注释替换为：

```dart
/// 路由表（对应原版 SceneMgr/SceneConfig 注册表）。
///
/// /                 今日计划（新首页）
/// /practice         补练：类别选择（原课程墙位置）
/// /practice/:categoryId/:templateKey  补练会话
/// /today/say        认一认
/// /today/mand       要哪个
/// /settings         设置页
/// /profile          家长中心（门禁后）
/// /eval             认知评估
/// /progress         进步（概览 + 词表）
```

- [x] **步骤 3：清理 `main.dart`**

删除以下 import：

```dart
import 'content/content_repository.dart';
import 'content/mock/mock_content_repository.dart';
// 切换远端仓库时取消下面注释：
// import 'content/remote/remote_content_repository.dart';
import 'features/training/training_screen.dart' show contentRepositoryProvider;
```

删除内容仓库构造块：

```dart
  // 内容仓库：mock（assets JSON）⟷ remote（getroundres 风格 API）。
  // 服务端就位后对调下面两行 + 填 baseUrl 即完成切换。
  final ContentRepository repository = MockContentRepository();
  // final ContentRepositoryLike repository = RemoteContentRepository(
  //   baseUrl: 'https://your-server.example.com/api',
  //   logRequests: true, // 抓包对齐期开启日志拦截器
  // );
```

删除 override 行：

```dart
      contentRepositoryProvider.overrideWithValue(repository),
```

- [x] **步骤 4：清理 `pubspec.yaml` 并同步锁文件**

4a. 删除依赖 `dio: ^5.11.1`。

4b. 把 assets 段替换为：

```yaml
  assets:
    - assets/content/words/
    - assets/content/cards/
    - assets/audio/
    - assets/audio/words/
    - assets/audio/instructions/
    - assets/audio/questions/
```

4c. 运行：

```powershell
flutter pub get
```

预期：依赖解析成功，`pubspec.lock` 更新（移除 dio 及传递依赖）。

- [x] **步骤 5：清理 `StorageKeys`**

`lib/core/storage/storage_keys.dart`：

5a. 头注释替换为：

```dart
/// 本地存储键域（shared_preferences 前缀分组设计）。
///
/// 原版键名还原自情报 01/02/06 文档（StorageMgr 分散键），此处按域前缀化：
/// - `settings.*`   全局设置（即时持久化，无保存按钮）
/// - `profile.*`    孩子档案（替代账号体系）
/// - `agreement`    协议同意标记
/// - `today.*` / `mand.*` / `hints.*`  每日计划与提示
/// - `words.*`      词库停用与已会
```

5b. 删除整段 `progress.*` 键族（`progressSceneMode` / `progressSceneGrade` / `progressCardCount` / `progressSelectedContents` / `progressSettingSaved`）。

5c. 从「其他」段删除：

```dart
  static const favorites = 'favorites';
```

- [x] **步骤 6：删除 `TrainingModeX` 扩展**

`lib/content/models/training_mode.dart` 整体替换为：

```dart
/// 三档训练模式（对应原版 G101Setting 的三个 toggle）。
///
/// - teachEasy 教学初：单个内容强制选择、固定顺序逐题教、多引导（示范卡+手指引导）。
/// - teachHard 教学高：单个内容、题量/难度更高、引导减少。
/// - general 泛化：内容池 ≥2、randomShuffle 洗牌随机训练。
enum TrainingMode { teachEasy, teachHard, general }
```

- [x] **步骤 7：更新残留注释**

`lib/features/training/engine/round_callbacks.dart` 第 13 行附近：

```dart
/// 模板构建参数：一个回合渲染所需的全部依赖（由训练页每次
/// 引擎 state 变化时重建，数据单向流动）。
```

`lib/features/eval/eval_screen.dart` 第 478 行：

```dart
      // 因此从补练/今日页进入并保存后，回到今日页的复评横幅也会清除。
```

- [x] **步骤 8：清理测试中的内容仓库 override**

`test/parent_auth_sheet_test.dart`：

- 删除 import `package:ai4asd/content/mock/mock_content_repository.dart`；
- 删除 import `package:ai4asd/features/training/training_screen.dart`；
- 删除 override：

```dart
        contentRepositoryProvider.overrideWithValue(
          const MockContentRepository(),
        ),
```

`test/today_flow_test.dart`：

- 删除 import `package:ai4asd/content/mock/mock_content_repository.dart`；
- 删除 import `package:ai4asd/features/training/training_screen.dart`；
- 删除 override：

```dart
        contentRepositoryProvider.overrideWithValue(MockContentRepository()),
```

`test/widget_test.dart`：

- 删除 import `package:ai4asd/content/mock/mock_content_repository.dart`；
- 删除 import `package:ai4asd/features/training/training_screen.dart`；
- 删除 override：

```dart
        contentRepositoryProvider.overrideWithValue(MockContentRepository()),
```

- [x] **步骤 9：重写 `session_assembler_test.dart` 的夹具**

把 `test/session_assembler_test.dart` 整体替换为：

```dart
import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/content/models/course_round_set.dart';
import 'package:ai4asd/content/models/training_mode.dart';
import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/features/training/engine/session_assembler.dart';

/// 构造回合池（走与生产相同的 TrainingRound.fromJson 解析路径）。
///
/// 点选类：每词一回合，候选卡 = 全词表；拖拽类：3 词一组（与旧 mock 工厂同形）。
CourseRoundSet buildPool({
  List<String> templates = const ['tapSelect'],
  List<String> words = const ['白菜', '黄瓜', '南瓜', '辣椒', '土豆', '毛豆'],
}) {
  final rounds = <TrainingRound>[];
  for (final template in templates) {
    if (template == 'dragDrop') {
      for (var i = 0; i + 3 <= words.length; i += 3) {
        final group = words.sublist(i, i + 3);
        rounds.add(TrainingRound.fromJson({
          'templateKey': 'dragDrop',
          'contentKey': group.join('|'),
          'questionString': '把下面的蔬菜拖到对应的篮子里',
          'questionCards': [
            for (final w in group) {'label': w, 'isCorrect': true},
          ],
          'destCards': [
            for (final w in group) {'label': w, 'isCorrect': true},
          ],
          'answerType': 'region',
        }));
      }
      continue;
    }
    for (final word in words) {
      rounds.add(TrainingRound.fromJson({
        'templateKey': template,
        'contentKey': word,
        'questionString': '哪个是$word？',
        'questionCards': [
          for (final w in words) {'label': w, 'isCorrect': w == word},
        ],
        'answerString': word,
        'answerType': 'stringEqual',
      }));
    }
  }
  return CourseRoundSet(
    courseId: '10101',
    categoryId: '101',
    roundPool: rounds,
  );
}

void main() {
  group('SessionAssembler（三档出题策略）', () {
    late CourseRoundSet pool;

    setUp(() {
      pool = buildPool();
    });

    test('教学模式：单内容固定顺序', () {
      final session = SessionAssembler.assemble(
        pool: pool,
        config: TrainingConfig(
          courseId: '10101',
          categoryId: '101',
          mode: TrainingMode.teachEasy,
          selectedContents: const ['白菜'],
          cardCount: 3,
        ),
      );
      expect(session.rounds, isNotEmpty);
      expect(session.rounds.every((r) => r.contentKey == '白菜'), isTrue);
      // 固定顺序：与回合池中的出现顺序一致。
      final poolOrder = pool.roundPool
          .where((r) => r.contentKey == '白菜')
          .map((r) => r.answerString)
          .toList();
      expect(session.rounds.map((r) => r.answerString).toList(), poolOrder);
    });

    test('教学模式：空选择 → 「请选择一个哦！」', () {
      expect(
        () => SessionAssembler.assemble(
          pool: pool,
          config: TrainingConfig(
            courseId: '10101',
            categoryId: '101',
            mode: TrainingMode.teachEasy,
            selectedContents: const [],
          ),
        ),
        throwsA(predicate((e) => e.toString() == '请选择一个哦！')),
      );
    });

    test('泛化模式：内容池 <2 → 「最少选择两个哦！」', () {
      expect(
        () => SessionAssembler.assemble(
          pool: pool,
          config: TrainingConfig(
            courseId: '10101',
            categoryId: '101',
            mode: TrainingMode.general,
            selectedContents: const ['白菜'],
          ),
        ),
        throwsA(predicate((e) => e.toString() == '最少选择两个哦！')),
      );
    });

    test('泛化模式：洗牌后内容集合不变', () {
      final session = SessionAssembler.assemble(
        pool: pool,
        config: TrainingConfig(
          courseId: '10101',
          categoryId: '101',
          mode: TrainingMode.general,
          selectedContents: const ['白菜', '黄瓜', '南瓜'],
          cardCount: 3,
        ),
      );
      expect(session.rounds.length, 3);
      final contents = session.rounds.map((r) => r.contentKey).toSet();
      expect(contents, {'白菜', '黄瓜', '南瓜'});
    });

    test('cardCount=2：2 张候选且恰好 1 张正确', () {
      final session = SessionAssembler.assemble(
        pool: pool,
        config: TrainingConfig(
          courseId: '10101',
          categoryId: '101',
          mode: TrainingMode.teachEasy,
          selectedContents: const ['白菜'],
          cardCount: 2,
        ),
      );
      for (final r in session.rounds) {
        expect(r.questionCards.length, 2);
        expect(r.questionCards.where((c) => c.isCorrect).length, 1);
      }
    });

    test('cardCount=4：4 张候选且恰好 1 张正确', () {
      final session = SessionAssembler.assemble(
        pool: pool,
        config: TrainingConfig(
          courseId: '10101',
          categoryId: '101',
          mode: TrainingMode.teachEasy,
          selectedContents: const ['黄瓜'],
          cardCount: 4,
        ),
      );
      for (final r in session.rounds) {
        expect(r.questionCards.length, 4);
        expect(r.questionCards.where((c) => c.isCorrect).length, 1);
      }
    });

    test('拖拽回合不做候选裁剪（全组语义）', () {
      final dragPool = buildPool(templates: const ['dragDrop']);
      expect(dragPool.roundPool, isNotEmpty);
      final groupKey = dragPool.roundPool.first.contentKey;
      final session = SessionAssembler.assemble(
        pool: dragPool,
        config: TrainingConfig(
          courseId: '10101',
          categoryId: '101',
          mode: TrainingMode.teachEasy,
          selectedContents: [groupKey],
          cardCount: 2,
        ),
      );
      expect(session.rounds, isNotEmpty);
      for (final r in session.rounds) {
        // 区域判定回合：候选卡保持全组（3 张拖卡 + 3 目标槽）。
        expect(r.questionCards.length, 3);
        expect(r.destCards.length, 3);
      }
    });
  });
}
```

- [x] **步骤 10：全量静态检查与测试**

运行：

```powershell
flutter analyze
flutter test
```

预期：analyze 0 issue；全部测试通过（旧 catalog / setting_panel 测试已删除，其余无回归）。

- [x] **步骤 11：Commit**

先确认删除清单无误：

```powershell
git status --short
```

再提交（`-A` 包含删除）：

```powershell
git add -A
git commit -m "refactor(cleanup): 删除旧课程墙与内容仓库" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 7：README 口径更新与最终验收

**文件：**
- 修改：`README.md:32-84`

- [x] **步骤 1：更新 README**

1a. 「常用命令」中的测试说明改为：

```markdown
flutter test             # 单元/Widget 测试（判定/防抖/状态机/出题策略/补练/页面流程）
```

1b. 「架构速览」代码块整体替换为：

```markdown
lib/
  app/          路由(go_router) / 主题 / 16:9 舞台适配（1280×720 横屏）
  core/         storage(键域) / audio(音频实现) / ui(通用组件)
  content/      词库模型（宽松 fromJson）/ WordBankRepository（assets/content/words/）
  features/
    today/      今日计划：认一认 / 要哪个 / 听指令
    practice/   补练：8 类词库 × 4 种题型（认一认/听一听/找一找/拖一拖）
    training/   训练引擎：RoundEngine 状态机 + 题型模板注册表
                ├─ templates/  sayWord / listenTap / tapSelect / dragDrop / sequenceTap
                └─ engine/     回合状态机/判定/防抖/出题策略
    settings/   设置页（五开关即改即存）+ 词库管理
    profile/    家长中心（孩子档案 + 家长门禁）
    eval/       认知评估骨架 + 六维雷达图
```

1c. 「业务内容接入」整节替换为：

```markdown
## 业务内容接入（内容来了怎么插）

### 1. 词库（唯一内容源）

- 词库在 `assets/content/words/*.json`（8 类 67 词），`index.json` 的 `categoryIds` 决定类别顺序。
- 新增词：在对应类别 JSON 加词条（`wordId` / `name` / `image` / `audio` / `tier`），图卡放 `assets/content/cards/`，词音放 `assets/audio/words/`（命名见 `core/audio/audio_assets.dart`）。
- 每日三项与补练共用同一词库；停用词在 设置 → 词库管理 调整，补练页按停用后的可用词数实时启用/禁用入口。

### 2. 新题型模板

实现 `RoundTemplate`（`lib/features/training/engine/round_callbacks.dart`），在 `template_registry.dart` 注册即可；补练入口只需在 `features/practice/practice_template.dart` 增加枚举项并在 `practice_rounds.dart` 生成对应回合。

### 3. 音频素材

放入 `assets/audio/`（命名见 `core/audio/audio_assets.dart`），`main.dart` 把 `SilentAudioService` 换成 `AudioplayersService()` 一行生效。题面图片放 `assets/content/cards/`，回合数据 `url` 字段填相对路径即可。
```

1d. 「素材来源与口径（重要）」整节替换为：

```markdown
## 素材来源与口径（重要）

- 词库图卡与词音由 `tools/fetch_word_cards.dart` / `tools/gen_tts_audio.py` 生成，全部本地打包、离线可用。
- 缺图走占位卡面（`core/ui/placeholder_image.dart`），缺音静默降级，不阻塞训练。
- 旧版 160 课课程墙、课程目录与远端内容仓库已移除；内容演进以词库为唯一入口。
```

- [x] **步骤 2：静态检查**

运行：`flutter analyze`
预期：0 issue。

- [x] **步骤 3：全量测试**

运行：`flutter test`
预期：全部 PASS。

- [x] **步骤 4：构建 debug APK**

运行：`flutter build apk --debug`
预期：BUILD SUCCESSFUL（中文路径下 aapt 的 `Illegal byte sequence` 提示属已知非致命噪音）。

- [x] **步骤 5：Commit**

```powershell
git add README.md
git commit -m "docs(readme): 更新为词库与补练口径" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

- [ ] **步骤 6：人工验收（真机/模拟器，对照规格 §9）** <!-- 待真机验收 -->

按顺序检查并记录结果：

1. 今日计划右上角显示「补练」，点击进入 `/practice`；
2. 8 个类别与词数正确；在设置 → 词库管理停用若干词后返回，词数减少；
3. 每类可打开弹层，4 种题型可进入；可用词 < 2 时选项全部禁用并显示原因；
4. 4 种题型各完成一轮：`sayWord` 的 P/E/F、`listenTap` 的重播、`tapSelect` 的题干、`dragDrop` 的图图配对（拖错不吸附、拖对吸附）；
5. 结算页「再练一次 / 换个题型 / 返回类别」行为符合规格 §6.4；
6. 补练全程不产生训练记录，进步页数字不变；
7. 旧课程墙入口与 160 课资源不再存在，无「训练内容加载失败」路径。

---

## 完成定义

- [x] `flutter analyze` 0 issue；
- [x] `flutter test` 全绿；
- [x] `flutter build apk --debug` 成功；
- [x] 补练链路 grep 不到 `core/record`、`record_store`、`todayProvider`；
- [ ] 规格 §9 人工验收全部通过。 <!-- 待真机验收 -->
