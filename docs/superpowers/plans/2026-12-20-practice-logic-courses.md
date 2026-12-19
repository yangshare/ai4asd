# 练习课程目录对齐竞品当前分类 + 逻辑思维新题型 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 把练习板块领域 1/2/3 的课程目录按竞品当前界面重做（36/30/33 门、改名、改顺序、重配卡片集），并为领域 2 逻辑思维 30 门课新增 5 个真正的逻辑题型模板与自编题目内容。

**Architecture:** 领域 1/3 仍走 `WordCategory` + `tapSelect`/`sayWord`，只改课程目录数据与卡片集映射；领域 2 不再走词库，新增 `logic.json` 题池 + 5 个 `RoundTemplate`（`logicMatch` / `logicChoice` / `logicClassify` / `logicOrder` / `logicMemory`），点课程直接进会话。引擎只做两处小扩展：`TrainingRound.promptCards` 字段与 `VerdictAnswer` 判定；`applyCardCount` 改为模板白名单。

**Tech Stack:** Flutter / Dart 3.14（显式 implements）、Riverpod 3、go_router、`material_ui` 包、Python 3（PIL + edge-tts + requests）资产工具。

**Spec:** `docs/superpowers/specs/2026-12-19-practice-logic-courses-design.md`

## Global Constraints

- 练习全程不写训练记录：不 import `core/record/*`，不读写 `recordStoreProvider` / `todayProvider`。
- 领域 4/5/7 保持空态「内容准备中」；领域 6 保持 8 类词库类别卡；领域 1/3 练法不变（tapSelect 找一找 / sayWord 认一认）。
- 领域 2 不做选内容页、不做泛化/教学/示范卡；仅 `logicMatch` 支持 2/3/4 张。
- 不复制竞品图标 PNG / 题目数据；课程图标取卡片图（`assets/content/cards/<icon_word>.png`）。
- 课程数量与 ID：领域 1 `10101–10136`（36）、领域 2 `20101–20130`（30）、领域 3 `30101–30133`（33）；名称与顺序逐字对齐 spec §3。
- 新词：`home` 6 词（Task 5 后 `EXPECTED_NEW_WORDS=278`）；再增 `own` 5 + `src` 6 + `job_jingche` 1 = 12 词（Task 12 后 `EXPECTED_NEW_WORDS=290`）。
- 直接在当前 `dev` 分支开发与提交，不建分支/worktree，不 push。
- Windows PowerShell：跑 Flutter 命令前先 `$env:Path = "E:\flutter\bin;$env:Path"`。
- 每个任务收尾：`flutter analyze` 0 issue、相关测试全绿、`git commit`。
- 最终验收：`flutter analyze` clean、`flutter test --concurrency=1` 全绿、`flutter build apk --debug` 成功。

## Review Focus

- 某门领域 2 课题目不足/缺题（`logicRoundsOf` 为空）→ 首页卡片置灰 + toast「内容准备中」，深链会话页显示「内容准备中」+ 返回，不崩溃（Task 12、16、17）。
- 分一分/排一排放错后引擎 700ms 解锁重试时，模板没有清空摆放 → 必须清空重来（Task 8、9 测试）。
- 深链 `/practice/2/<courseId>/session`（无 `extra`）与 `/practice/2/<courseId>`（选内容页路由）→ 前者直接开逻辑会话，后者重定向到会话（Task 16、17 测试）。
- `applyCardCount` 白名单遗漏 → 分类/排序/记忆题的 `questionCards` 在 `assemble` 时被裁成 3 张；测试须断言 `logicClassify` 物品数、`logicOrder` 卡数在 assemble 后不变（Task 4）。
- 领域 2 会话内齿轮/返回/结算「换内容」→ 不得落到选内容页形成循环（Task 16、17 测试）。
- 词库停用词只影响领域 1/3 课程；领域 2 卡片不因停用变灰、计数显示「N 题」（Task 17 测试）。

---

### Task 1: `TrainingRound.promptCards` 字段

**Files:**
- Modify: `lib/content/models/training_round.dart`
- Test: `test/training_round_test.dart`
- Docs: `docs/superpowers/specs/2026-12-19-practice-logic-courses-design.md`、`docs/superpowers/plans/2026-12-20-practice-logic-courses.md`（首次入库）

**Interfaces:**
- Produces: `TrainingRound.promptCards`（`List<CardInfo>`，默认 `const []`）；`TrainingRound.fromJson` 读 `promptCards`（列表）或 `promptCard`（单对象/列表）；`copyWith` 保留 `promptCards`。

- [ ] **Step 1: Write the failing test**

在 `test/training_round_test.dart` 的 `main()` 里加一个 `test`：

```dart
test('promptCards / promptCard 解析与 copyWith 保留', () {
  final r = TrainingRound.fromJson(const {
    'promptCards': [
      {'label': '手套', 'url': 'assets/content/cards/cloth_shoutao.png'},
      {'label': '帽子', 'url': 'assets/content/cards/cloth_maozi.png'},
    ],
    'questionCards': [
      {'label': '手套', 'isCorrect': true},
    ],
  });
  expect(r.promptCards.map((c) => c.label).toList(), ['手套', '帽子']);
  expect(r.promptCards.first.url, 'assets/content/cards/cloth_shoutao.png');

  final single = TrainingRound.fromJson(const {
    'promptCard': {'label': '猫'},
  });
  expect(single.promptCards.single.label, '猫');

  final copied = r.copyWith(questionCards: const []);
  expect(copied.promptCards, same(r.promptCards));
  expect(TrainingRound.fromJson(const {}).promptCards, isEmpty);
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/training_round_test.dart`
Expected: 编译失败 / 断言失败（`promptCards` 未定义）。

- [ ] **Step 3: Implement `promptCards` in `lib/content/models/training_round.dart`**

- 构造参数加 `this.promptCards = const []`；字段 `final List<CardInfo> promptCards;`。
- `fromJson` 中在解析 `questionCards` 之后加：

```dart
final promptRaw = rest.remove('promptCards') ?? rest.remove('promptCard');
final promptCards = promptRaw is Map<String, dynamic>
    ? [CardInfo.fromJson(promptRaw)]
    : cards(promptRaw);
```

并把 `promptCards: promptCards` 传进 `TrainingRound(...)`。
- `copyWith` 的 `TrainingRound(...)` 里加 `promptCards: promptCards,`。

- [ ] **Step 4: Run test to verify it passes**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/training_round_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```powershell
git add lib/content/models/training_round.dart test/training_round_test.dart docs/superpowers/specs/2026-12-19-practice-logic-courses-design.md docs/superpowers/plans/2026-12-20-practice-logic-courses.md
git commit -m "feat(practice): TrainingRound 新增 promptCards 字段并入库逻辑课程设计规格与计划"
```

---

### Task 2: `PracticeCourse.template`、`CourseCatalog.logicRounds` 与仓库加载 `logic.json`

**Files:**
- Modify: `lib/content/models/practice_course.dart`
- Modify: `lib/content/course_catalog_repository.dart`
- Test: `test/practice_course_catalog_model_test.dart`（新建）

**Interfaces:**
- Produces:
  - `PracticeCourse.template`（`String`，默认 `''`）
  - `CourseCatalog.logicRounds`（`Map<String, List<TrainingRound>>`，默认 `const {}`）
  - `CourseCatalog.logicRoundsOf(String courseId) → List<TrainingRound>`（缺省 `const []`）
  - `AssetCourseCatalogRepository.load()` 额外读 `assets/content/courses/logic.json`：`{"courses":[{"courseId":"20101","rounds":[{...TrainingRound JSON...}]}]}`；文件缺失时 `logicRounds` 为空表不抛错。

- [ ] **Step 1: Write the failing test**

新建 `test/practice_course_catalog_model_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:ai4asd/content/course_catalog_repository.dart';
import 'package:ai4asd/content/models/practice_course.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('PracticeCourse.fromJson 读 template，缺省空串', () {
    final withTemplate = PracticeCourse.fromJson(const {
      'courseId': '20101',
      'name': '相同配对',
      'icon': 'assets/content/cards/cloth_shoutao.png',
      'template': 'logicMatch',
    }, domainId: 2);
    expect(withTemplate.template, 'logicMatch');
    final vocab = PracticeCourse.fromJson(const {
      'courseId': '10101',
      'name': '蔬菜',
      'wordIds': ['veg_baicai'],
    }, domainId: 1);
    expect(vocab.template, '');
  });

  test('CourseCatalog.logicRoundsOf 缺省为空', () {
    const catalog = CourseCatalog(coursesByDomain: {}, words: {});
    expect(catalog.logicRoundsOf('20101'), isEmpty);
  });

  test('仓库缺 logic.json 时不抛错（logicRounds 可为空）', () async {
    final catalog = await const AssetCourseCatalogRepository().load();
    expect(catalog.logicRoundsOf('__missing__'), isEmpty);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/practice_course_catalog_model_test.dart`
Expected: 编译失败（`template` / `logicRoundsOf` 未定义）。

- [ ] **Step 3: Implement**

- `lib/content/models/practice_course.dart`：`import 'training_round.dart';`
  - `PracticeCourse` 加 `final String template;`，构造 `this.template = ''`，`fromJson` 加 `template: json['template']?.toString() ?? ''`。
  - `CourseCatalog` 加 `final Map<String, List<TrainingRound>> logicRounds;`，构造 `this.logicRounds = const {}`，方法：

```dart
List<TrainingRound> logicRoundsOf(String courseId) =>
    logicRounds[courseId] ?? const [];
```

- `lib/content/course_catalog_repository.dart`：`import 'models/training_round.dart';`，在 `load()` 的 `return CourseCatalog(...)` 前：

```dart
final logicRounds = <String, List<TrainingRound>>{};
try {
  final logicRaw =
      await rootBundle.loadString('assets/content/courses/logic.json');
  final decodedLogic = jsonDecode(logicRaw) as Map<String, dynamic>;
  for (final entry in (decodedLogic['courses'] as List<dynamic>? ?? const [])) {
    if (entry is! Map<String, dynamic>) continue;
    final courseId = entry['courseId']?.toString() ?? '';
    if (courseId.isEmpty) continue;
    logicRounds[courseId] = [
      for (final round in (entry['rounds'] as List<dynamic>? ?? const []))
        if (round is Map<String, dynamic>) TrainingRound.fromJson(round),
    ];
  }
} catch (_) {
  // logic.json 尚未生成（或读取失败）：逻辑题池为空，不影响词汇课程。
}
return CourseCatalog(
  coursesByDomain: coursesByDomain,
  words: words,
  logicRounds: logicRounds,
);
```

- [ ] **Step 4: Run test to verify it passes**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/practice_course_catalog_model_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```powershell
git add lib/content/models/practice_course.dart lib/content/course_catalog_repository.dart test/practice_course_catalog_model_test.dart
git commit -m "feat(practice): 课程模型新增 template 与逻辑题池加载"
```

---

### Task 3: `LogicTemplate` 枚举

**Files:**
- Create: `lib/features/practice/practice_logic_template.dart`
- Test: `test/practice_logic_template_test.dart`（新建）

**Interfaces:**
- Produces: `enum LogicTemplate { match, choice, classify, order, memory }`，字段 `id` / `title` / `description` / `icon`；`bool get supportsCardCount`（仅 `match` 为 true）；`static LogicTemplate? byId(String id)`。

- [ ] **Step 1: Write the failing test**

新建 `test/practice_logic_template_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:ai4asd/features/practice/practice_logic_template.dart';

void main() {
  test('5 个逻辑题型：id / 练法名', () {
    expect(LogicTemplate.values.map((t) => t.id).toList(), [
      'logicMatch', 'logicChoice', 'logicClassify', 'logicOrder', 'logicMemory',
    ]);
    expect(LogicTemplate.values.map((t) => t.title).toList(), [
      '配一配', '选一选', '分一分', '排一排', '记一记',
    ]);
    expect(LogicTemplate.byId('logicClassify'), LogicTemplate.classify);
    expect(LogicTemplate.byId('dragDrop'), isNull);
  });

  test('supportsCardCount：仅配一配', () {
    expect(LogicTemplate.match.supportsCardCount, isTrue);
    for (final t in [LogicTemplate.choice, LogicTemplate.classify,
      LogicTemplate.order, LogicTemplate.memory]) {
      expect(t.supportsCardCount, isFalse, reason: t.id);
    }
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/practice_logic_template_test.dart`
Expected: FAIL（文件不存在）。

- [ ] **Step 3: Implement `lib/features/practice/practice_logic_template.dart`**

```dart
import 'package:material_ui/material_ui.dart';

/// 领域 2 逻辑思维题型（规格 2026-12-19-practice-logic-courses-design §5.0）。
enum LogicTemplate {
  match('logicMatch', '配一配', '把上面的卡片拖到对应的卡片上', Icons.open_with),
  choice('logicChoice', '选一选', '听问题，点一张卡片', Icons.touch_app),
  classify('logicClassify', '分一分', '把卡片拖到对应的筐里', Icons.category),
  order('logicOrder', '排一排', '把卡片按顺序排好', Icons.format_list_numbered),
  memory('logicMemory', '记一记', '记住卡片，找出不见的那一张', Icons.visibility);

  const LogicTemplate(this.id, this.title, this.description, this.icon);

  final String id;
  final String title;
  final String description;
  final IconData icon;

  bool get supportsCardCount => this == LogicTemplate.match;

  static LogicTemplate? byId(String id) {
    for (final t in values) {
      if (t.id == id) return t;
    }
    return null;
  }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/practice_logic_template_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```powershell
git add lib/features/practice/practice_logic_template.dart test/practice_logic_template_test.dart
git commit -m "feat(practice): 新增逻辑思维 5 种题型枚举"
```

---

### Task 4: `VerdictAnswer` 判定 + `applyCardCount` 模板白名单

**Files:**
- Modify: `lib/features/training/engine/answer_payload.dart`
- Modify: `lib/features/training/engine/judging.dart`
- Modify: `lib/features/training/engine/session_assembler.dart`
- Modify: `lib/features/training/engine/round_engine.dart`
- Test: `test/judging_test.dart`、`test/session_assembler_test.dart`、`test/round_engine_test.dart`

**Interfaces:**
- Produces:
  - `class VerdictAnswer extends AnswerPayload { const VerdictAnswer({required this.correct}); final bool correct; }`
  - `judgeRound`：`VerdictAnswer` → `correct ? AnswerVerdict.correct : AnswerVerdict.incorrect`（不看 `answerType`）
  - `SessionAssembler.cardCountTemplateKeys = {'tapSelect', 'listenTap', 'logicMatch'}`
  - `static bool SessionAssembler.supportsCardCount(TrainingRound round)`
  - `SessionAssembler.applyCardCount` 对白名单外模板原样返回；`RoundEngine.setCardCount` 循环跳过白名单外回合。

- [ ] **Step 1: Write the failing tests**

`test/judging_test.dart` 末尾加：

```dart
group('judgeRound - VerdictAnswer（模板自判）', () {
  test('correct true → correct，false → incorrect，与 answerType 无关', () {
    final r = round(answerType: AnswerType.sequence);
    expect(judgeRound(r, const VerdictAnswer(correct: true)).kind,
        VerdictKind.correct);
    expect(judgeRound(r, const VerdictAnswer(correct: false)).kind,
        VerdictKind.incorrect);
  });
});
```

`test/session_assembler_test.dart` 末尾加：

```dart
group('applyCardCount 模板白名单', () {
  TrainingRound logicRound(String templateKey) => TrainingRound.fromJson({
        'templateKey': templateKey,
        'contentKey': 'r1',
        'questionCards': [
          for (var i = 0; i < 6; i++) {'label': '卡$i', 'isCorrect': i == 0},
        ],
      });

  test('logicClassify / logicChoice / logicOrder / logicMemory 原样返回', () {
    for (final key in ['logicClassify', 'logicChoice', 'logicOrder', 'logicMemory']) {
      final r = logicRound(key);
      final out = SessionAssembler.applyCardCount(r, 2, math.Random(1));
      expect(out.questionCards.length, 6, reason: key);
      expect(SessionAssembler.supportsCardCount(r), isFalse, reason: key);
    }
  });

  test('logicMatch / tapSelect / listenTap 按 cardCount 裁剪', () {
    for (final key in ['logicMatch', 'tapSelect', 'listenTap']) {
      final r = logicRound(key);
      expect(SessionAssembler.supportsCardCount(r), isTrue, reason: key);
      final out = SessionAssembler.applyCardCount(r, 2, math.Random(1));
      expect(out.questionCards.length, 2, reason: key);
      expect(out.questionCards.where((c) => c.isCorrect).length, 1, reason: key);
    }
  });
});
```

（`session_assembler_test.dart` 若缺 `import 'dart:math' as math;` 则补上。）

`test/round_engine_test.dart` 加一条 `setCardCount` 不改逻辑题回合的用例（按该文件现有 harness 风格构造 3 个回合的池：第 0 题 `logicChoice`、第 1 题 `logicChoice` 各 6 张卡、第 2 题 `tapSelect` 6 张卡；`start` 后 `setCardCount(2)`，断言第 1 题仍 6 张、第 2 题变 2 张、当前题不变）。

- [ ] **Step 2: Run tests to verify they fail**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/judging_test.dart test/session_assembler_test.dart test/round_engine_test.dart`
Expected: FAIL（`VerdictAnswer` / `supportsCardCount` 未定义；逻辑题回合被裁成 2 张）。

- [ ] **Step 3: Implement**

- `answer_payload.dart`：加

```dart
/// 模板自行判定的整组结果（分一分等）。
class VerdictAnswer extends AnswerPayload {
  const VerdictAnswer({required this.correct});

  final bool correct;
}
```

- `judging.dart` 的 `judgeRound`：在 `PromptAnswer` 分支后加

```dart
if (payload is VerdictAnswer) {
  return payload.correct ? AnswerVerdict.correct : AnswerVerdict.incorrect;
}
```

- `session_assembler.dart`：

```dart
/// 支持会话内 2/3/4 张切换的模板（其余模板的 questionCards 不做裁剪）。
static const Set<String> cardCountTemplateKeys = {
  'tapSelect', 'listenTap', 'logicMatch',
};

static bool supportsCardCount(TrainingRound round) =>
    cardCountTemplateKeys.contains(round.templateKey);
```

`applyCardCount` 开头把 `if (round.answerType == AnswerType.region) return round;` 改为 `if (!supportsCardCount(round)) return round;`（`AnswerType` import 若因此未使用则删除）。

- `round_engine.dart` 的 `setCardCount` 循环里把 `if (round.answerType == AnswerType.region) continue;` 改为 `if (!SessionAssembler.supportsCardCount(round)) continue;`（`AnswerType` import 若未使用则删除）。

- [ ] **Step 4: Run tests to verify they pass**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/judging_test.dart test/session_assembler_test.dart test/round_engine_test.dart`
Expected: PASS（若旧用例依赖 sayWord/region 的原行为，按新白名单语义修正——sayWord 单卡不变）。

- [ ] **Step 5: Commit**

```powershell
git add lib/features/training/engine test/judging_test.dart test/session_assembler_test.dart test/round_engine_test.dart
git commit -m "feat(training): VerdictAnswer 判定与 applyCardCount 模板白名单"
```

---

### Task 5: 领域 1/3 课程目录重做 + 「居家场所」6 词

**Files:**
- Modify: `tools/course_catalog_data.py`（`COURSES[1]`、`COURSES[3]`、`NEW_WORDS["home"]`、`CARD_SETS["home"]`）
- Modify: `tools/gen_course_catalog.py`（`EXPECTED_COUNTS`、`EXPECTED_NEW_WORDS = 278`）
- Regenerate: `assets/content/courses/1.json`、`3.json`、`words.json`
- New assets: `assets/content/cards/home_*.png`（6）、`assets/audio/words/home_*.mp3`（6）
- Test: `test/practice_course_catalog_test.dart`（改领域 1/3 断言）

**Interfaces:**
- Consumes: Task 2 的 `PracticeCourse.template`（缺省 `''`）。
- Produces: 领域 1/3 新目录（spec §3.1/§3.3/§4.1/§4.2/§4.3）；`NEW_WORDS` 含 `home` 6 词（`home_keting` 客厅、`home_woshi` 卧室、`home_chufang` 厨房、`home_weishengjian` 卫生间、`home_yangtai` 阳台、`home_shufang` 书房）。

- [ ] **Step 1: Update `tools/course_catalog_data.py`**

- `NEW_WORDS` 加：

```python
    "home": [
        ("home_keting", "客厅"), ("home_woshi", "卧室"),
        ("home_chufang", "厨房"), ("home_weishengjian", "卫生间"),
        ("home_yangtai", "阳台"), ("home_shufang", "书房"),
    ],
```

- `CARD_SETS` 加 `"home": _ids("home"),`。
- `COURSES[1]` 整体替换为 spec §4.1 的 36 行 `(courseId, 名称, 卡片集, 图标词)`；`COURSES[3]` 替换为 spec §3.3/§4.2 的 33 行（`30101 蔬菜 veg veg_huluobo` … `30117 场所 place place_shangdian`、`30118 家用电器 appliance appliance_xiangji` … `30133 安全标识 safety safety_honglvdeng`；与领域 1 同名课程同卡片集同图标词）。`COURSES[2]` 本任务先保持旧 30 行不动（Task 12 改）。
- `tools/gen_course_catalog.py`：`EXPECTED_COUNTS = {1: 36, 2: 30, 3: 33}`、`EXPECTED_NEW_WORDS = 278`。

- [ ] **Step 2: Regenerate catalog JSON & assets**

Run（项目根目录）:
```powershell
python tools/gen_course_catalog.py
python tools/fetch_course_cards.py
python tools/gen_course_audio.py
```
Expected: `已生成：3 个领域，99 门课程，278 个新词`；`assets/content/cards/home_*.png` 6 张、`assets/audio/words/home_*.mp3` 6 条存在且非空。
（如某张 home 图 ARASAAC 未命中，按 `fetch_course_cards.py` 现有 `SEARCH_TERMS`/`PINNED`/`EMOJI_FALLBACK` 表补条目后重跑 `--only <wordId>`；拼 contact sheet 抽查 6 张图可辨认。）

- [ ] **Step 3: Update `test/practice_course_catalog_test.dart`**

- `_expectedCourseIds`：领域 1 保持 10101–10136；领域 3 改为 30101–30133。
- 新增领域 1/3 名称断言常量并断言顺序完全一致：

```dart
const _namesDomain1 = [
  '蔬菜', '水果', '动物', '交通工具', '生活用品', '常见物品', '身体部位', '人物',
  '动作', '衣物', '食物', '饮料', '玩具', '颜色', '形状', '居家场所', '场所',
  '家用电器', '家具', '职业', '天气', '自然', '自然场所', '教学用具', '数字',
  '表情与感觉', '季节', '时间', '乐器', '植物与花朵', '节日', '货币', '质地',
  '立体形状', '安全标识', '方向',
];
const _namesDomain3 = [
  '蔬菜', '水果', '动物', '交通工具', '生活用品', '常见物品', '身体部位', '人物',
  '动作', '衣物', '食物', '饮料', '玩具', '颜色', '形状', '居家场所', '场所',
  '家用电器', '家具', '职业', '天气', '自然', '自然场所', '教学用具', '表情与感觉',
  '季节', '时间', '乐器', '植物与花朵', '节日', '质地', '立体形状', '安全标识',
];
```

在第一个 `test` 里把 `catalog.ofDomain(3).length` 改为 `33`，并加：
```dart
expect(catalog.ofDomain(1).map((c) => c.name).toList(), _namesDomain1);
expect(catalog.ofDomain(3).map((c) => c.name).toList(), _namesDomain3);
```
在「每门课程的全部词可解析…」后加领域 3 共用断言：

```dart
test('领域 3 与领域 1 同名课程共用卡片集', () async {
  final catalog = await const AssetCourseCatalogRepository().load();
  final byName = {for (final c in catalog.ofDomain(1)) c.name: c};
  for (final c in catalog.ofDomain(3)) {
    expect(c.wordIds, byName[c.name]!.wordIds, reason: c.courseId);
  }
});
```
（该测试的 `for (final domainId in [1, 2, 3])` 循环对领域 2 旧数据仍成立：Task 12 之前领域 2 仍是旧词库课程。）

- [ ] **Step 4: Run tests**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/practice_course_catalog_test.dart test/practice_courses_test.dart`
Expected: PASS（若 `practice_courses_test` 引用了被删的旧课程名/词，按其 fake 数据更新）。

- [ ] **Step 5: Commit**

```powershell
git add tools/course_catalog_data.py tools/gen_course_catalog.py assets/content/courses assets/content/cards assets/audio/words test/practice_course_catalog_test.dart
git commit -m "feat(courses): 领域 1/3 课程目录对齐竞品当前分类并新增居家场所卡片集"
```

---

### Task 6: `LogicMatchTemplate`（配一配）

**Files:**
- Create: `lib/features/training/templates/logic_match/logic_match_template.dart`
- Modify: `lib/features/training/engine/template_registry.dart`
- Test: `test/practice_logic_templates_test.dart`（新建；含共用 `_FakeEngine` / `_pump`）

**Interfaces:**
- Consumes: `RoundTemplate`、`RoundTemplateArgs`（`round.promptCards` / `round.questionCards` / `hintVisible` / `verdict`）、`VerdictBadge`、`HintAnimationMixin`、`CardImage`、`TapAnswer`。
- Produces: `class LogicMatchTemplate extends RoundTemplate`，`id == 'logicMatch'`；注册进 `RoundTemplateRegistry.withDefaults()`。

- [ ] **Step 1: Write the failing widget tests**

新建 `test/practice_logic_templates_test.dart`（本任务先写公共 helper + logicMatch 组，后续任务往同一文件追加分组）：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ai4asd/content/models/card_info.dart';
import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/features/training/engine/answer_payload.dart';
import 'package:ai4asd/features/training/engine/judging.dart';
import 'package:ai4asd/features/training/engine/round_callbacks.dart';
import 'package:ai4asd/features/training/templates/logic_match/logic_match_template.dart';
import 'package:ai4asd/features/training/widgets/verdict_badge.dart';

class _FakeEngine implements RoundEngineApi {
  final List<AnswerPayload> answers = [];
  @override
  void submitAnswer(AnswerPayload payload) => answers.add(payload);
  @override
  void requestHint() {}
}

Future<void> _pumpTemplate(
  WidgetTester tester,
  RoundTemplate template,
  RoundTemplateArgs args,
) async {
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (ctx) => Scaffold(body: template.build(ctx, args)),
    ),
  ));
  await tester.pump();
}

TrainingRound _matchRound() => TrainingRound.fromJson({
      'templateKey': 'logicMatch',
      'contentKey': '20101-01',
      'questionString': '哪一张和它一样？',
      'promptCards': [
        {'label': '手套', 'url': 'assets/content/cards/cloth_shoutao.png'},
      ],
      'questionCards': [
        {'label': '手套', 'url': 'assets/content/cards/cloth_shoutao.png', 'isCorrect': true},
        {'label': '帽子', 'url': 'assets/content/cards/cloth_maozi.png'},
        {'label': '袜子', 'url': 'assets/content/cards/cloth_wazi.png'},
      ],
      'answerType': 'stringEqual',
    });

void main() {
  group('logicMatch 配一配', () {
    testWidgets('渲染提示卡与选项，点正确选项提交 TapAnswer(correct)', (tester) async {
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicMatchTemplate(),
        RoundTemplateArgs(round: _matchRound(), engine: engine, toast: (_) {}),
      );
      expect(find.byKey(const ValueKey('logic-option-手套')), findsOneWidget);
      expect(find.byKey(const ValueKey('logic-option-帽子')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('logic-option-手套')));
      expect(engine.answers, hasLength(1));
      final tap = engine.answers.single as TapAnswer;
      expect(tap.card.label, '手套');
      expect(tap.card.isCorrect, isTrue);
    });

    testWidgets('点错选项提交 TapAnswer(incorrect)；hintVisible 高亮正确项', (tester) async {
      final engine = _FakeEngine();
      await _pumpTemplate(
        tester,
        const LogicMatchTemplate(),
        RoundTemplateArgs(
          round: _matchRound(),
          engine: engine,
          toast: (_) {},
          hintVisible: true,
        ),
      );
      expect(find.byKey(const ValueKey('logic-option-hint-手套')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('logic-option-帽子')));
      expect((engine.answers.single as TapAnswer).card.label, '帽子');
      expect((engine.answers.single as TapAnswer).card.isCorrect, isFalse);
    });
  });
}
```

（拖拽交互在 Task 16 的端到端逻辑会话测试或本组后补一条 `startGesture`+`moveTo` 拖提示卡到选项的用例。）

- [ ] **Step 2: Run test to verify it fails**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/practice_logic_templates_test.dart`
Expected: FAIL（文件/类不存在）。

- [ ] **Step 3: Implement `LogicMatchTemplate`**

`lib/features/training/templates/logic_match/logic_match_template.dart`：
- `class LogicMatchTemplate extends RoundTemplate { const LogicMatchTemplate(); String get id => 'logicMatch'; }`
- `_LogicMatchView extends StatefulWidget`，`with SingleTickerProviderStateMixin, HintAnimationMixin`（或 `TickerProviderStateMixin`）：
  - 布局：`Padding(24)` + `Column`：上部 `Expanded` 居中 `Draggable<CardInfo>`（提示卡 = `round.promptCards.first`，大号卡 200×200 + `CardImage` + label）；下部 `Expanded` 一行 `Wrap` 选项卡（`round.questionCards`，每张 `DragTarget<CardInfo>` + `GestureDetector(onTap)`，Key `ValueKey('logic-option-${card.label}')`；`hintVisible && card.isCorrect` 时闪烁高亮 + Key `ValueKey('logic-option-hint-${card.label}')` 标记在卡片容器上）。
  - 落点/点击：`_picked = card; engine.submitAnswer(TapAnswer(card));`（`args.verdict != null` 时不再改 `_picked`，与 `TapSelectTemplate` 一致）。
  - `verdict` 非空且 `card.label == _picked?.label` → `Positioned.fill(VerdictBadge(kind: verdict))`。
  - `didUpdateWidget`：`!identical(oldWidget.args.round, widget.args.round)` → `_picked = null`；同步 hint 闪烁（参考 `TapSelectTemplate._syncHint`）。
  - 选项卡外观：白底、圆角 16、边框（高亮橙 4 / 默认 `0xFFE0E0E0` 2）、`CardImage(url: card.url, label: card.label, size: 140)` + `Text(card.label)`。
- `template_registry.dart`：`import '../templates/logic_match/logic_match_template.dart';` 并在 `withDefaults()` 注册 `r.register(const LogicMatchTemplate());`。

- [ ] **Step 4: Run test to verify it passes**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/practice_logic_templates_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```powershell
git add lib/features/training/templates/logic_match lib/features/training/engine/template_registry.dart test/practice_logic_templates_test.dart
git commit -m "feat(practice): 新增配一配逻辑题型模板"
```

---

### Task 7: `LogicChoiceTemplate`（选一选）

**Files:**
- Create: `lib/features/training/templates/logic_choice/logic_choice_template.dart`
- Modify: `lib/features/training/engine/template_registry.dart`
- Test: `test/practice_logic_templates_test.dart`

**Interfaces:**
- Produces: `class LogicChoiceTemplate extends RoundTemplate`，`id == 'logicChoice'`；读取 `round.promptCards`、`round.extra['promptStyle']`（`single` 缺省 / `row` / `pattern`）、`round.questionCards`（2–4 选项，`isCorrect`）。

- [ ] **Step 1: Write the failing tests（追加 `logicChoice 选一选` 分组）**

```dart
TrainingRound _choiceRound({String? promptStyle}) => TrainingRound.fromJson({
      'templateKey': 'logicChoice',
      'contentKey': '20117-01',
      'questionString': '哪个不是水果？',
      'promptStyle': ?promptStyle,
      'promptCards': [
        {'label': '苹果', 'url': 'assets/content/cards/fruit_pingguo.png'},
      ],
      'questionCards': [
        {'label': '香蕉', 'url': 'assets/content/cards/fruit_xiangjiao.png', 'isCorrect': true},
        {'label': '汽车', 'url': 'assets/content/cards/vehicle_qiche.png'},
      ],
    });
```
（`'promptStyle': ?promptStyle` 是 Dart 3 的 null-aware map entry；也可按 `if (promptStyle != null) 'promptStyle': promptStyle` 写。）

测试用例：
- `渲染 promptCards 与选项，点选项提交 TapAnswer`（`find.byKey(ValueKey('logic-prompt-苹果'))`、`find.byKey(ValueKey('logic-option-香蕉'))`；点香蕉 → `TapAnswer(label 香蕉)`）。
- `promptStyle=pattern 末尾显示「?」占位`（round 的 `promptCards` 给 2 张 + `promptStyle: 'pattern'` → `find.byKey(const ValueKey('logic-pattern-placeholder'))` 存在）。
- `hintVisible 高亮正确选项 + verdict 锚定`（`hintVisible: true` → Key `logic-option-hint-香蕉`；`verdict: VerdictKind.correct` 且点过香蕉后 `find.byType(VerdictBadge)` 找到）。

- [ ] **Step 2: Run test to verify it fails**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/practice_logic_templates_test.dart`
Expected: FAIL（`LogicChoiceTemplate` 未定义）。

- [ ] **Step 3: Implement**

- `_LogicChoiceView`（`TickerProviderStateMixin` + `HintAnimationMixin`）：
  - `promptCards` 非空时在选项上方居中显示：
    - `single`（缺省）：`CardImage(url, label, size: 200)` 一张，Key `ValueKey('logic-prompt-${c.label}')`；
    - `row` / `pattern`：`Wrap`/`Row` 横排 `CardImage(..., size: 120)`；`pattern` 末尾追加一个虚线圆角「?」框（`Container` 120×120，`Text('?', fontSize: 48)`，Key `ValueKey('logic-pattern-placeholder')`）。
  - 选项：一行 `Wrap`，外观与 `TapSelectTemplate._AnswerCard` 相同（200×220），Key `ValueKey('logic-option-${card.label}')`；点击 → `_picked = card; engine.submitAnswer(TapAnswer(card));`。
  - 提示闪烁 / ✓✗ 锚定 / `didUpdateWidget` 清 `_picked`：与 Task 6 / `TapSelectTemplate` 同款。
- 注册：`template_registry.dart` 注册 `const LogicChoiceTemplate()`。

- [ ] **Step 4: Run test to verify it passes**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/practice_logic_templates_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```powershell
git add lib/features/training/templates/logic_choice lib/features/training/engine/template_registry.dart test/practice_logic_templates_test.dart
git commit -m "feat(practice): 新增选一选逻辑题型模板"
```

---

### Task 8: `LogicClassifyTemplate`（分一分）

**Files:**
- Create: `lib/features/training/templates/logic_classify/logic_classify_template.dart`
- Modify: `lib/features/training/engine/template_registry.dart`
- Test: `test/practice_logic_templates_test.dart`

**Interfaces:**
- Consumes: `VerdictAnswer`（Task 4）、`round.destCards`（筐：`label` + 可空 `url`）、`round.questionCards`（物品：`card.extra['bin']` = 正确筐 `label`）。
- Produces: `class LogicClassifyTemplate extends RoundTemplate`，`id == 'logicClassify'`。

- [ ] **Step 1: Write the failing tests（追加 `logicClassify 分一分` 分组）**

round 构造：
```dart
TrainingRound _classifyRound() => TrainingRound.fromJson({
      'templateKey': 'logicClassify',
      'contentKey': '20104-01',
      'questionString': '把卡片分一分',
      'destCards': [
        {'label': '水果', 'url': 'assets/content/cards/fruit_pingguo.png'},
        {'label': '蔬菜', 'url': 'assets/content/cards/veg_baicai.png'},
      ],
      'questionCards': [
        {'label': '苹果', 'url': 'assets/content/cards/fruit_pingguo.png', 'bin': '水果'},
        {'label': '香蕉', 'url': 'assets/content/cards/fruit_xiangjiao.png', 'bin': '水果'},
        {'label': '白菜', 'url': 'assets/content/cards/veg_baicai.png', 'bin': '蔬菜'},
        {'label': '黄瓜', 'url': 'assets/content/cards/veg_huanggua.png', 'bin': '蔬菜'},
      ],
    });
```
测试：
- `拖物品到正确筐，全部放完提交 VerdictAnswer(correct: true)`：依次把 4 张物品拖到 `ValueKey('logic-bin-水果')` / `logic-bin-蔬菜`（用 `tester.startGesture` + `moveTo` + `up` 同现有 dragDrop 测试手法）→ `engine.answers.single` 是 `VerdictAnswer` 且 `correct == true`。
- `放错筐 → 提交 VerdictAnswer(correct: false)；verdict 清空后清空摆放`：先把苹果拖到蔬菜 → 其余放对 → `correct == false`；再 pump 一个 `args.verdict = null` 的新 widget（模拟解锁）→ 物品卡全部回到卡池（`find.byKey(ValueKey('logic-item-苹果'))` 可见于池）。
- `hintVisible 高亮未放物品的正确筐`：`hintVisible: true` → `ValueKey('logic-bin-hint-水果')` 存在。

- [ ] **Step 2: Run test to verify it fails**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/practice_logic_templates_test.dart`
Expected: FAIL（`LogicClassifyTemplate` 未定义）。

- [ ] **Step 3: Implement**

- `_LogicClassifyView extends StatefulWidget`：state `Map<String, String> _placed`（物品 label → 筐 label）。
  - 布局：上部 `Expanded` 一行筐（每筐 `DragTarget<CardInfo>`：容器内 `CardImage`（有 url 时）+ 筐名 `Text`，Key `ValueKey('logic-bin-${bin.label}')`；`hintVisible && 未放物品中任一正确筐 == bin.label` 时橙色边框 + Key `ValueKey('logic-bin-hint-${bin.label}')`；`verdict == correct` 时叠加 `VerdictBadge(correct)`）；下部 `Expanded` 物品卡池（未放置物品，`Draggable<CardInfo>`，Key `ValueKey('logic-item-${card.label}')`）。
  - `_onAccept(CardInfo item, CardInfo bin)`：记录 `_placed[item.label] = bin.label`；当 `_placed.length == round.questionCards.length` 时 `final allCorrect = round.questionCards.every((c) => _placed[c.label] == c.extra['bin']); engine.submitAnswer(VerdictAnswer(correct: allCorrect));`。
  - `didUpdateWidget`：round 变化 → `_placed.clear()`；`oldWidget.args.verdict != null && widget.args.verdict == null`（解锁）→ `_placed.clear()`（清空重来）。
  - 已放置物品从池中移除（`_placed.containsKey(card.label)` 过滤）。
- 注册：`template_registry.dart` 注册 `const LogicClassifyTemplate()`。

- [ ] **Step 4: Run test to verify it passes**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/practice_logic_templates_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```powershell
git add lib/features/training/templates/logic_classify lib/features/training/engine/template_registry.dart test/practice_logic_templates_test.dart
git commit -m "feat(practice): 新增分一分逻辑题型模板"
```

---

### Task 9: `LogicOrderTemplate`（排一排）

**Files:**
- Create: `lib/features/training/templates/logic_order/logic_order_template.dart`
- Modify: `lib/features/training/engine/template_registry.dart`
- Test: `test/practice_logic_templates_test.dart`

**Interfaces:**
- Consumes: `SequenceAnswer`、`round.questionCards`（乱序卡）、`round.extra['answerSequence']`（正确 label 顺序，`List<String>`）。
- Produces: `class LogicOrderTemplate extends RoundTemplate`，`id == 'logicOrder'`。

- [ ] **Step 1: Write the failing tests（追加 `logicOrder 排一排` 分组）**

round 构造：
```dart
TrainingRound _orderRound() => TrainingRound.fromJson({
      'templateKey': 'logicOrder',
      'contentKey': '20106-01',
      'questionString': '按顺序排一排',
      'answerSequence': ['一', '二', '三'],
      'questionCards': [
        {'label': '三', 'url': 'assets/content/cards/number_3.png'},
        {'label': '一', 'url': 'assets/content/cards/number_1.png'},
        {'label': '二', 'url': 'assets/content/cards/number_2.png'},
      ],
      'answerType': 'sequence',
    });
```
测试：
- `点卡依次入槽，填满提交 SequenceAnswer（正确顺序）`：依次点 `logic-item-一`、`logic-item-二`、`logic-item-三` → `engine.answers.single` 为 `SequenceAnswer`，`orderedLabels == ['一','二','三']`；`judgeRound(round, answer).kind == VerdictKind.correct`。
- `点错顺序提交错误序列`：点 一、三、二 → `orderedLabels == ['一','三','二']` → `judgeRound` incorrect。
- `hintVisible 显示每槽正确答案缩略图`：`hintVisible: true` → `find.byKey(const ValueKey('logic-slot-hint-0'))` 存在。

- [ ] **Step 2: Run test to verify it fails**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/practice_logic_templates_test.dart`
Expected: FAIL（`LogicOrderTemplate` 未定义）。

- [ ] **Step 3: Implement**

- state `List<CardInfo?> _slots`（长度 = `round.questionCards.length`）。
  - 布局：上部一行 N 个槽（`DragTarget<CardInfo>` + `GestureDetector`：空槽显示序号，已填显示 `CardImage` + label，点击已填槽取出回池；Key `ValueKey('logic-slot-$i')`）；`hintVisible` 时空槽内显示正确卡缩略图（正确卡 = `questionCards.firstWhere((c) => c.label == answerSequence[i])`，Key `ValueKey('logic-slot-hint-$i')`）。下部卡池：未入槽的卡（`Draggable` + 点击自动填入最左空槽；Key `ValueKey('logic-item-${card.label}')`）。
  - 槽全填满 → `engine.submitAnswer(SequenceAnswer(orderedIndexes: [for (final c in _slots) round.questionCards.indexOf(c!)], orderedLabels: [for (final c in _slots) c!.label]))`。
  - `didUpdateWidget`：round 变化或解锁（`old.verdict != null && new.verdict == null`）→ 清空 `_slots`。
  - 正确后 `verdict == correct` 时槽位叠加 `VerdictBadge(correct)`。
- 注册：`template_registry.dart` 注册 `const LogicOrderTemplate()`。

- [ ] **Step 4: Run test to verify it passes**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/practice_logic_templates_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```powershell
git add lib/features/training/templates/logic_order lib/features/training/engine/template_registry.dart test/practice_logic_templates_test.dart
git commit -m "feat(practice): 新增排一排逻辑题型模板"
```

---

### Task 10: `LogicMemoryTemplate`（记一记）

**Files:**
- Create: `lib/features/training/templates/logic_memory/logic_memory_template.dart`
- Modify: `lib/features/training/engine/template_registry.dart`
- Test: `test/practice_logic_templates_test.dart`

**Interfaces:**
- Consumes: `round.promptCards`（3 张要记的卡）、`round.questionCards`（选项，`isCorrect` = 被藏卡）、`round.extra['showMs']`（默认 2000）、`TapAnswer`。
- Produces: `class LogicMemoryTemplate extends RoundTemplate`，`id == 'logicMemory'`。

- [ ] **Step 1: Write the failing tests（追加 `logicMemory 记一记` 分组）**

round 构造：
```dart
TrainingRound _memoryRound({int showMs = 2000}) => TrainingRound.fromJson({
      'templateKey': 'logicMemory',
      'contentKey': '20118-01',
      'questionString': '什么不见了？',
      'showMs': showMs,
      'promptCards': [
        {'label': '苹果', 'url': 'assets/content/cards/fruit_pingguo.png'},
        {'label': '香蕉', 'url': 'assets/content/cards/fruit_xiangjiao.png'},
        {'label': '橘子', 'url': 'assets/content/cards/fruit_juzi.png'},
      ],
      'questionCards': [
        {'label': '苹果', 'url': 'assets/content/cards/fruit_pingguo.png', 'isCorrect': true},
        {'label': '香蕉', 'url': 'assets/content/cards/fruit_xiangjiao.png'},
        {'label': '橘子', 'url': 'assets/content/cards/fruit_juzi.png'},
      ],
    });
```
测试：
- `记住阶段显示全部 promptCards 与提示文案，未到时间不显示选项`：pump 后 `find.text('记住它们哦')` 存在、`find.byKey(ValueKey('logic-option-苹果'))` 不存在；`tester.pump(const Duration(milliseconds: 2000))` 后 `记住它们哦` 消失、`find.byKey(ValueKey('logic-option-苹果'))` 出现。
- `提问阶段显示其余卡 + ? 空位，点选项提交 TapAnswer`：pump 2000ms 后 `find.byKey(const ValueKey('logic-memory-remaining-香蕉'))` 存在、`find.byKey(const ValueKey('logic-memory-missing'))` 存在、被藏卡「苹果」不出现在剩余区；点 `logic-option-苹果` → `TapAnswer(label 苹果)`。
- `hintVisible 闪烁正确选项`：`hintVisible: true` → `ValueKey('logic-option-hint-苹果')`。

- [ ] **Step 2: Run test to verify it fails**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/practice_logic_templates_test.dart`
Expected: FAIL（`LogicMemoryTemplate` 未定义）。

- [ ] **Step 3: Implement**

- `_LogicMemoryView`：state `bool _showMemorize`；`Timer? _timer`。
  - `initState`：`_showMemorize = true; _timer = Timer(Duration(milliseconds: showMs), () { if (mounted) setState(() => _showMemorize = false); });`
  - `didUpdateWidget`：round 变化 → 重启计时（cancel + 同 initState）。
  - `dispose`：`_timer?.cancel()`。
  - 记住阶段：`Column`：`Text('记住它们哦')` + 一排 `CardImage(promptCards, size: 140)` + label。
  - 提问阶段：上方一排 `promptCards` 中 `label != 正确选项 label` 的卡（Key `ValueKey('logic-memory-remaining-${c.label}')`）+ 一个「?」占位框（Key `ValueKey('logic-memory-missing')`）；下方选项卡（同 `_AnswerCard` 样式，Key `ValueKey('logic-option-${c.label}')`，点击 → `TapAnswer`，提示闪烁与 ✓/✗ 锚定同 Task 6）。
  - `showMs`：`(round.extra['showMs'] as num?)?.toInt() ?? 2000`。
- 注册：`template_registry.dart` 注册 `const LogicMemoryTemplate()`。

- [ ] **Step 4: Run test to verify it passes**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/practice_logic_templates_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```powershell
git add lib/features/training/templates/logic_memory lib/features/training/engine/template_registry.dart test/practice_logic_templates_test.dart
git commit -m "feat(practice): 新增记一记逻辑题型模板"
```

---

### Task 11: 领域 2 素材生成工具 `tools/gen_logic_images.py`

**Files:**
- Create: `tools/gen_logic_images.py`
- Regenerate assets: `assets/content/cards/sil_*.png`（21）、`answer_yes.png`、`answer_no.png`、`scene_fangwei_1..8.png`

**Interfaces:**
- Produces：500×500 PNG：
  - 剪影 `assets/content/cards/sil_<wordId>.png`：词池 = 动物 13（`animal_*` 含 `animal_changjinglu` 等）+ 交通工具 8（`vehicle_*`）= 21 词；
  - `answer_yes.png`（白底绿色 ✓）、`answer_no.png`（白底红色 ✗）；
  - `scene_fangwei_1..8.png`（方位合成场景，见 spec §6.4：猫在桌上/桌下、苹果在碗里/碗外、狗在房子前/后、猫在狗旁边、球在中间）。

- [ ] **Step 1: Write `tools/gen_logic_images.py`**

要点：
- 读 `assets/content/words/*.json` + `assets/content/courses/words.json` 得到 wordId → 图片路径；输入卡片图为透明底 500×500 PNG。
- `make_silhouette(src, dst)`：按 alpha > 阈值（或非白像素）得到 mask，输出白底（RGB `#FFFFFF`）+ 剪影色 `#37474F`。
- `make_answer(path, glyph, color)`：PIL `ImageDraw` 画圆 + ✓/✗ 折线（或 `Segoe UI Symbol` 字体），500×500 白底。
- `make_scene(items, dst)`：在 500×500 白底画布上按 `(scale, x, y)` 粘贴缩放后的透明卡图（用 `Image.alpha_composite`）。8 个场景的具体素材/位置：1 猫(`animal_mao`)在桌子(`furniture_zhuozi`)上面；2 猫在桌子下面；3 苹果(`fruit_pingguo`)在碗(`daily_wan`)里面；4 苹果在碗外面；5 狗(`animal_gou`)在房子(`build_fangzi`)前面；6 狗在房子后面；7 猫在狗旁边；8 球(`daily_qiu`)在中间（两侧积木 `toy_jimu` 或盒子）。
- 支持 `--sheet <dir>` 输出 contact sheet 便于抽查；幂等（已存在跳过，`--force` 重生成）。
- 运行后人工 Read 抽查 8 张场景 + 1 张剪影 contact sheet（可辨认、位置关系正确）。

- [ ] **Step 2: Run and verify assets**

Run:
```powershell
python tools/gen_logic_images.py
python -c "from PIL import Image; import glob; [print(p, Image.open(p).size) for p in sorted(glob.glob('assets/content/cards/sil_*.png'))+['assets/content/cards/answer_yes.png','assets/content/cards/answer_no.png']+sorted(glob.glob('assets/content/cards/scene_fangwei_*.png'))]"
```
Expected: 21 张剪影 + 2 张是否图 + 8 张场景，全部 `(500, 500)`。

- [ ] **Step 3: Commit**

```powershell
git add tools/gen_logic_images.py assets/content/cards
git commit -m "feat(courses): 生成领域 2 剪影/是否/方位场景图"
```

---

### Task 12: 领域 2 课程表（2.json 30 门）+ 12 个新词

**Files:**
- Modify: `tools/course_catalog_data.py`（`COURSES[2]`、`NEW_WORDS` 增 `own`/`src`、`NEW_WORDS["job"]` 加 `job_jingche`、`LOGIC_TEMPLATE_IDS`）
- Modify: `tools/gen_course_catalog.py`（领域 2 分支、`EXPECTED_NEW_WORDS = 290`）
- Regenerate: `assets/content/courses/2.json`、`words.json`；新资产 `assets/content/cards/{own_*,src_*,job_jingche}.png` + `assets/audio/words/...mp3`
- Test: `test/practice_course_catalog_test.dart`

**Interfaces:**
- Consumes: Task 2 `PracticeCourse.template`；Task 11 生成的 `answer_no.png` / `scene_fangwei_1.png`。
- Produces: `2.json` 30 门（`courseId/name/icon/template/wordIds:[]`）；`words.json` 290 词（新增 `own_naiping` 奶瓶、`own_lingdai` 领带、`own_kouhong` 口红、`own_guazhang` 拐杖、`own_yanjing` 眼镜、`src_ji` 鸡、`src_yang` 羊、`src_mifeng` 蜜蜂、`src_xiaomai` 小麦、`src_shuidao` 水稻、`src_yangmao` 羊毛、`job_jingche` 警车）。

- [ ] **Step 1: Update `tools/course_catalog_data.py`**

- 新增 `LOGIC_TEMPLATE_IDS = {"logicMatch", "logicChoice", "logicClassify", "logicOrder", "logicMemory"}`。
- `NEW_WORDS` 增：

```python
    "own": [
        ("own_naiping", "奶瓶"), ("own_lingdai", "领带"), ("own_kouhong", "口红"),
        ("own_guazhang", "拐杖"), ("own_yanjing", "眼镜"),
    ],
    "src": [
        ("src_ji", "鸡"), ("src_yang", "羊"), ("src_mifeng", "蜜蜂"),
        ("src_xiaomai", "小麦"), ("src_shuidao", "水稻"), ("src_yangmao", "羊毛"),
    ],
```
- `NEW_WORDS["job"]` 末尾加 `("job_jingche", "警车")`。
- `COURSES[2]` 替换为 30 行 `(courseId, 名称, 模板id, 图标词)`，顺序与 spec §3.2 一致：

```python
    2: [
        ("20101", "相同配对", "logicMatch", "cloth_shoutao"),
        ("20102", "相似配对", "logicMatch", "cloth_wazi"),
        ("20103", "影子配对", "logicMatch", "animal_shizi"),
        ("20104", "分类", "logicClassify", "fruit_pingguo"),
        ("20105", "肯定与否定", "logicChoice", "answer_no"),
        ("20106", "排序", "logicOrder", "number_3"),
        ("20107", "反义词", "logicChoice", "direction_zuo"),
        ("20108", "找规律", "logicChoice", "shape_xingxing"),
        ("20109", "怎么办", "logicChoice", "tool_yusan"),
        ("20110", "吃什么", "logicChoice", "animal_xiongmao"),
        ("20111", "住哪里", "logicChoice", "build_fangzi"),
        ("20112", "物品功能配对", "logicMatch", "daily_yashua"),
        ("20113", "物品所属权", "logicMatch", "own_naiping"),
        ("20114", "事物的来源", "logicMatch", "drink_niunai"),
        ("20115", "职业相关联", "logicMatch", "job_yisheng"),
        ("20116", "找不同", "logicChoice", "color_hongse"),
        ("20117", "找不一类", "logicChoice", "fruit_xiangjiao"),
        ("20118", "什么不见了", "logicMemory", "animal_tuzi"),
        ("20119", "方位", "logicChoice", "scene_fangwei_1"),
        ("20120", "哪里错了", "logicChoice", "daily_shuzi"),
        ("20121", "高阶分类", "logicClassify", "appliance_xiyiji"),
        ("20122", "分类对应(初阶)", "logicClassify", "fruit_juzi"),
        ("20123", "分类对应(中阶)", "logicClassify", "fruit_putao"),
        ("20124", "分类对应(高阶)", "logicClassify", "fruit_xigua"),
        ("20125", "逻辑推理(初阶)", "logicChoice", "person_gege"),
        ("20126", "逻辑推理(中阶)", "logicChoice", "person_jiejie"),
        ("20127", "逻辑推理(高阶)", "logicChoice", "animal_daxiang"),
        ("20128", "形状空间(初阶)", "logicChoice", "shape_yuanxing"),
        ("20129", "形状空间(中阶)", "logicChoice", "shape_sanjiaoxing"),
        ("20130", "形状空间(高阶)", "logicChoice", "toy_jimu"),
    ],
```

- [ ] **Step 2: Update `tools/gen_course_catalog.py`**

- `EXPECTED_NEW_WORDS = 290`。
- 课程循环里按 `domain_id == 2` 分支：校验 `template in LOGIC_TEMPLATE_IDS`、名称同领域唯一、`(ROOT / "assets/content/cards" / f"{icon_word}.png").exists()`；输出 `{"courseId": course_id, "name": name, "icon": f"assets/content/cards/{icon_word}.png", "template": template, "wordIds": []}`。领域 1/3 保持现有校验与输出。

- [ ] **Step 3: Regenerate & fetch assets**

Run:
```powershell
python tools/gen_course_catalog.py
python tools/fetch_course_cards.py
python tools/gen_course_audio.py
```
Expected: `已生成：3 个领域，99 门课程，290 个新词`；`assets/content/cards/{own_*,src_*,job_jingche}.png` 12 张、对应词音 12 条存在。（如某词 ARASAAC 未命中，按 `fetch_course_cards.py` 现有表补 `SEARCH_TERMS`/`PINNED`/`EMOJI_FALLBACK` 后 `--only <wordId>` 重跑；抽查 12 张图。）

- [ ] **Step 4: Update catalog test for domain 2**

`test/practice_course_catalog_test.dart`：
- `_expectedCourseIds[2]` 改为 `'20101' … '20130'`。
- 加领域 2 名称常量（spec §3.2 30 个，含 `分类对应(初阶)` 等）并断言 `catalog.ofDomain(2).map((c) => c.name)` 相等。
- 加断言：领域 2 每门课 `wordIds` 为空、`template` ∈ `LogicTemplate.values.map((t) => t.id)`。
- 「每门课程的全部词可解析…」循环改为只遍历 `[1, 3]`（领域 2 无词）。
- 原「每门课程名称非空唯一、词数 ≥2」循环改为 `[1, 3]`；领域 2 另测名称非空唯一、icon 可 `rootBundle.load`。
- 形状易混词用例保留（10115 仍是 `形状`、`shape` 集不变）。

- [ ] **Step 5: Run tests**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/practice_course_catalog_test.dart`
Expected: PASS

- [ ] **Step 6: Commit**

```powershell
git add tools/course_catalog_data.py tools/gen_course_catalog.py assets/content/courses assets/content/cards assets/audio/words test/practice_course_catalog_test.dart
git commit -m "feat(courses): 领域 2 课程表对齐竞品当前分类并补齐 12 个新词"
```

---

### Task 13: 逻辑课程数据与生成器（自动生成类 14 门）

**Files:**
- Create: `tools/logic_course_data.py`
- Create: `tools/gen_logic_courses.py`
- Generated: `assets/content/courses/logic.json`
- Test: `test/practice_course_catalog_test.dart`（加逻辑题池校验）

**Interfaces:**
- Consumes: `assets/content/words/*.json`、`assets/content/courses/words.json`（wordId → `label`/`image`）、`tools/course_catalog_data.py` 的 `CARD_SETS`。
- Produces: `assets/content/courses/logic.json`：

```json
{"courses": [{"courseId": "20101", "rounds": [
  {"templateKey": "logicMatch", "contentKey": "20101-01", "questionString": "哪一张和它一样？",
   "questionAudio": "assets/audio/courses/logic_<hash10>.mp3",
   "promptCards": [{"label": "手套", "url": "..."}],
   "questionCards": [{"label": "手套", "url": "...", "isCorrect": true}, ...],
   "answerType": "stringEqual"}
]}]}
```

- `audio_path(text)` 规则（两脚本共用，放 `tools/logic_course_data.py`）：`hashlib.sha1(text.encode('utf-8')).hexdigest()[:10]` → `assets/audio/courses/logic_<hash10>.mp3`；每回合写 `questionAudio` 为该路径（本任务不要求文件已存在）。

- [ ] **Step 1: Write `tools/logic_course_data.py`（数据部分）**

内容：
- 读取并缓存词表：`load_words()` → `{wordId: {"label": 名称, "url": "assets/content/cards/<wordId>.png"}}`（来源：`assets/content/words/*.json`（跳过 `index.json`）+ `assets/content/courses/words.json`）；`word(wordId)`、`sil(wordId)`（url 换 `sil_<wordId>.png`）、`scene(n)`（`assets/content/cards/scene_fangwei_<n>.png`，label `情景`）、`ANSWER_YES`（`{"label": "是的", "url": "assets/content/cards/answer_yes.png"}`）、`ANSWER_NO`（`{"label": "不是", "url": "assets/content/cards/answer_no.png"}`）。
- 集合中文名 `SET_LABELS = {"fruit": "水果", "animal": "动物", "vehicle": "交通工具", "toy": "玩具", "veg": "蔬菜", "cloth": "衣物", "food": "食物", "instrument": "乐器", "stationery": "文具", "appliance": "家用电器", ...}`。
- 14 门自动课的定义（`AUTO_COURSES`：courseId → 生成函数名 + 参数）；16 门手工课的题表 `HAND_COURSES`（Task 14 填）。
- `audio_path(text)`。

- [ ] **Step 2: Write `tools/gen_logic_courses.py`（自动生成 + 写出 logic.json）**

要求：
- 固定随机种子（`random.Random(20101)` 等按课程），重复运行输出字节一致。
- 生成 14 门自动课的回合（每门 10 题），`contentKey = f"{courseId}-{i+1:02d}"`；选项顺序打乱（种子内），恰 1 张 `isCorrect: true`；`answerType: stringEqual`（`logicOrder` 为 `sequence`）。
- 具体算法：
  - **20101 相同配对（logicMatch）**：词池 = 动物/水果/交通工具/玩具/衣物/日常用品/食物/家用电器/家具 各集轮流取词；题 `哪一张和它一样？`；`promptCards=[词卡]`；选项 4 = 同词卡 + 3 张不同图卡。
  - **20102 相似配对（logicMatch）**：按集合轮转（水果/动物/交通工具/玩具/衣物/食物/文具/乐器/家用电器/植物）；`prompt`=该集词 i，正确 = 同集下一词，干扰 3 张 = 其他集的词；题 `哪一张和它是一类？`。
  - **20103 影子配对（logicMatch）**：剪影池 = 动物 13 + 交通工具 8（21 词）；`prompt`=彩色卡，选项 4 = 剪影（正确 = `sil(同词)`，其余 `sil(他词)`）；题 `哪一张是它的影子？`。
  - **20104 分类（logicClassify）**：10 组 2 筐对：`(fruit, veg) (animal, vehicle) (food, toy) (cloth, stationery) (appliance, furniture) (plant, instrument) (drink, daily) (nature, build) (weather, season) (job, place)`；每筐 2–3 物品（从筐集里取，4–6 物品/题），筐卡 = `{"label": 集合中文名, "url": 该集首词图}`；物品 `bin` = 筐 label；题 `把卡片分一分`。
  - **20105 肯定与否定（logicChoice）**：10 题：前 5 题「是」（`promptCards=[词卡 X]`，`questionString="这是<X名>吗？"`，选项 `[ANSWER_YES(isCorrect), ANSWER_NO]`）；后 5 题「不是」（prompt 是 Y，问题问「这是<X名>吗？」X≠Y，选项 `[ANSWER_YES, ANSWER_NO(isCorrect)]`）；`promptStyle=single`。
  - **20106 排序（logicOrder）**：10 题 = 数字序列 7 条（`一~四、二~五、三~六、四~七、五~八、六~九、七~十`）+ 时间 `早上 中午 下午 晚上` + 季节 `春天 夏天 秋天 冬天` + 时间词 `昨天 今天 明天`；`questionCards` 乱序、`answerSequence` = 正确顺序 labels、`answerType: sequence`；题 `按顺序排一排`。
  - **20108 找规律（logicChoice）**：10 题：模式轮转 `ABAB`（4 张序列）、`AABB`（4 张）、`ABCABC`（5 张序列 `A B C A B`）；每组取 2–3 张不同卡（集合轮转：形状/颜色/水果/动物/交通工具）；`promptCards` = 序列，`promptStyle: "pattern"`；正确 = 序列下一项，干扰 2 张（≠正确）；题 `接下来是什么？`；选项 3 张。
  - **20116 找不同（logicChoice）**：10 题：选项 4 = 3 张同词卡 + 1 张异词卡（异词卡 `isCorrect`）；题 `哪一个不一样？`。
  - **20117 找不一类（logicChoice）**：10 题：集合轮转（水果/动物/交通工具/玩具/蔬菜/衣物/食物/乐器/文具/家用电器）；选项 4 = 该集 3 词 + 1 张他集词（他集词 `isCorrect`）；题 `哪个不是<集合中文名>？`。
  - **20118 什么不见了（logicMemory）**：10 题：集合轮转（水果/动物/玩具/文具/交通工具/衣物/食物/日常用品/植物/乐器）；`promptCards` = 该集 3 词；被藏 = 其中 1 张（`isCorrect`）；选项 = 同样 3 张乱序；`showMs: 2000`；题 `什么不见了？`。
  - **20121 高阶分类（logicClassify）**：10 题，3 筐 6–8 物品（筐组如 `(fruit, veg, animal)`、`(food, toy, cloth)`、`(appliance, furniture, stationery)`、`(vehicle, instrument, plant)`、`(fruit, veg, drink)`…）；题 `把卡片分一分`。
  - **20122 分类对应(初阶)（logicClassify）**：10 题，2 筐 4 物品（筐对：`(animal, food) (fruit, toy) (vehicle, cloth) (plant, stationery) (appliance, weather) (daily, instrument) (place, job) (build, nature) (fruit, veg) (animal, vehicle)`）。
  - **20123 分类对应(中阶)（logicClassify）**：10 题，3 筐 6 物品。
  - **20124 分类对应(高阶)（logicClassify）**：10 题，3 筐 8 物品。
  - 校验：生成器对每门课断言题数 10、选项 label 不重复（同题内）、`isCorrect` 恰 1（非 order）、`logicClassify` 筐 2–3 / 物品 ≥4 / 每物品 `bin` ∈ 筐 label / 每筐非空 / `logicOrder` `answerSequence` 与题卡 label 集合相等；失败 `sys.exit(1)`。
- 输出 `logic.json`（`json.dumps(..., ensure_ascii=False, indent=2)`）；本任务只写自动类 14 门（`HAND_COURSES` 为空则跳过；Task 14 补齐）。

- [ ] **Step 3: Run generator & add catalog test checks**

Run: `python tools/gen_logic_courses.py`
Expected: 生成 `assets/content/courses/logic.json`（14 门）。

在 `test/practice_course_catalog_test.dart` 加逻辑题池校验（本任务先覆盖已生成课程，Task 14 后覆盖全部 30 门）：

```dart
test('领域 2 逻辑题池：每门课 ≥6 题且格式合法', () async {
  final catalog = await const AssetCourseCatalogRepository().load();
  for (final course in catalog.ofDomain(2)) {
    final rounds = catalog.logicRoundsOf(course.courseId);
    if (rounds.isEmpty) continue; // Task 14 补全 30 门后删除本行
    expect(rounds.length, greaterThanOrEqualTo(6), reason: course.courseId);
    final keys = <String>{};
    for (final r in rounds) {
      expect(keys.add(r.contentKey), isTrue, reason: '${course.courseId} 重复 contentKey');
      expect(r.questionString, isNotEmpty, reason: r.contentKey);
      expect(r.questionAudios, isNotEmpty, reason: r.contentKey);
      expect(r.questionAudios.first, startsWith('assets/audio/courses/'), reason: r.contentKey);
      final correct = r.questionCards.where((c) => c.isCorrect).toList();
      switch (course.template) {
        case 'logicClassify':
          expect(r.destCards.length, inInclusiveRange(2, 3), reason: r.contentKey);
          expect(r.questionCards.length, greaterThanOrEqualTo(4), reason: r.contentKey);
          final bins = r.destCards.map((b) => b.label).toSet();
          for (final item in r.questionCards) {
            expect(bins, contains(item.extra['bin']), reason: '${r.contentKey} ${item.label}');
          }
        case 'logicOrder':
          final expected = (r.extra['answerSequence'] as List).map((e) => e.toString()).toList();
          expect(expected.toSet(), r.questionCards.map((c) => c.label).toSet(), reason: r.contentKey);
        default:
          expect(correct.length, 1, reason: r.contentKey);
          expect(r.questionCards.length, inInclusiveRange(2, 4), reason: r.contentKey);
          if (course.template == 'logicMemory') {
            expect(r.promptCards.length, 3, reason: r.contentKey);
            expect(r.promptCards.map((c) => c.label), contains(correct.single.label));
          }
          if (course.template == 'logicMatch') {
            expect(r.promptCards.length, 1, reason: r.contentKey);
          }
      }
      for (final card in [...r.promptCards, ...r.questionCards, ...r.destCards]) {
        if (card.url == null) continue;
        final data = await rootBundle.load(card.url!);
        expect(data.lengthInBytes, greaterThan(0), reason: card.url);
      }
    }
  }
});
```
（`logicClassify` 回合 `answerType` 用缺省 `stringEqual`，`questionCards` 中无 `isCorrect` 要求；上面 switch 已按模板分支。）

- [ ] **Step 4: Run tests**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/practice_course_catalog_test.dart`
Expected: PASS（此时仅 14 门自动课在 logic.json，循环按 `ofDomain(2)` 全量 30 门会因缺 16 门题池失败——因此本任务把循环断言写成 `for (final course in catalog.ofDomain(2)) { final rounds = ...; if (rounds.isEmpty) continue; ... }`，Task 14 补全后再去掉 `if (rounds.isEmpty) continue;` 并把题数断言收紧为全部 30 门）。

- [ ] **Step 5: Commit**

```powershell
git add tools/logic_course_data.py tools/gen_logic_courses.py assets/content/courses/logic.json test/practice_course_catalog_test.dart
git commit -m "feat(courses): 逻辑思维自动生成类 14 门课题池与生成器"
```

---

### Task 14: 手工题表 16 门补全 logic.json（全部 30 门）

**Files:**
- Modify: `tools/logic_course_data.py`（`HAND_COURSES` 16 门题表）
- Modify: `tools/gen_logic_courses.py`（合并手工题表）
- Regenerate: `assets/content/courses/logic.json`
- Test: `test/practice_course_catalog_test.dart`（去掉 `rounds.isEmpty` 跳过、断言 30 门都有题）

**Interfaces:**
- Consumes: Task 13 的 `load_words()/word()/sil()/scene()/ANSWER_YES/ANSWER_NO/audio_path()`。
- Produces: `logic.json` 全部 30 门课程；手工题表条目形如（作者在 `logic_course_data.py` 里用 `wordId` 写，生成器转成 CardInfo map）：

```python
# 例：20107 反义词
"20107": [
  {"question": "左的反义词是什么？",
   "prompt": ["direction_zuo"],
   "options": [("direction_you", True), ("direction_shang", False), ("direction_qian", False), ("direction_hou", False)]},
  ...
]
```
（生成器把 `prompt` 的 wordId 列表转成 `promptCards`；`options` 转成 `questionCards`（`wordId` → `{"label", "url", "isCorrect"}`）；`logicMatch` 的 `options` 第一项可标 `True`；`logicClassify` 手工课不需要；`promptStyle` 可选写进条目。）

- [ ] **Step 1: Author `HAND_COURSES` for 16 courses（按 spec §6.1 口径）**

必须覆盖的课程与题数下限：
- `20107` 反义词（8 题，logicChoice）：词对 左-右、上-下、前-后、上面-下面、里面-外面、前面-后面、早上-晚上、昨天-明天；题 `「X」的反义词是什么？`（纯文本不带书名号：`上的反义词是什么？`），`promptCards=[X 词卡]`，选项 4 = 正确答案 + 3 个同域干扰（direction/space/time）。
- `20109` 怎么办（10 题，logicChoice）：下雨了→`tool_yusan`、天黑了看不见→`tool_shoudiantong`、手脏了→`action_xishou`、冷了→`habit_chuanyi`、饿了→`habit_chifan`、渴了→`action_he`、困了→`habit_shuijiao`、头发乱了→`habit_shutou`、脸脏了→`habit_xilian`、牙齿脏了→`habit_shuaya`；每题选项 4（正确 + 3 干扰），无 prompt。
- `20110` 吃什么（6 题，logicChoice）：熊猫→`plant_zhuzi`、兔子→`veg_huluobo`、猴子→`fruit_xiangjiao`、猫→`animal_yu`、牛→`plant_cao`、鸭子→`animal_yu`（干扰选项需避开与正确项重复）；题 `<动物>吃什么？`，选项 4。
- `20111` 住哪里（6 题，logicChoice）：小鸟→`plant_shu`、小鱼→`scenery_he`、蜜蜂→`plant_hua`、熊猫→`scenery_senlin`、小狗→`build_fangzi`、牛→`plant_cao`；题 `<动物>住在哪里？`，选项 4。
- `20112` 物品功能配对（8 题，logicMatch）：牙刷→`habit_shuaya`、梳子→`habit_shutou`、毛巾→`habit_xilian`、香皂→`habit_xizao`、勺子→`habit_chifan`、杯子→`action_he`、雨伞→`weather_xiayu`、钥匙→`tool_suo`；`promptCards=[物品]`，题 `它是做什么用的？`，选项 4（正确 + 3 干扰）。
- `20113` 物品所属权（8 题，logicMatch）：奶瓶→`person_baobao`、领带→`person_baba`、口红→`person_mom`、拐杖→`person_yeye`、眼镜→`person_nainai`、书包→`person_jiejie`、娃娃→`person_meimei`、机器人→`person_gege`；`promptCards=[物品]`，题 `这是谁的？`，选项 4 人物卡（`person` 集 9 词中取）。
- `20114` 事物的来源（7 题，logicMatch）：牛奶→`animal_niu`、鸡蛋→`src_ji`、羊毛→`src_yang`、蜂蜜→`src_mifeng`、面包→`src_xiaomai`、米饭→`src_shuidao`、果汁→`fruit_juzi`；`promptCards=[成品]`，题 `它来自哪里？`，选项 4。
- `20115` 职业相关联（7 题，logicMatch）：医生→`place_yiyuan`、老师→`place_xuexiao`、消防员→`vehicle_xiaofangche`、厨师→`place_canting`、司机→`vehicle_gongjiao`、警察→`job_jingche`、农民→`veg_huluobo`；`promptCards=[职业]`，题 `哪个和它有关系？`，选项 4。
- `20119` 方位（8 题，logicChoice）：`promptCards=[scene(1..8)]`，`promptStyle: "single"`，题 `它在哪里？`；正确答案依次 `space_shangmian / space_xiamian / space_limian / space_waimian / space_qianmian / space_houmian / space_pangbian / space_zhongjian`，选项 4 从 `space` 8 词取（含正确）。
- `20120` 哪里错了（8 题，logicChoice）：题如 `用梳子刷牙，应该用什么？`；prompt = 错物词卡；正确项依次 牙刷(`daily_yashua`)、梳子(`daily_shuzi`)、毛巾(`daily_maojin`)、勺子(`daily_shaozi`)、铅笔(`stationery_qianbi`)、香皂(`daily_xiangzao`)、帽子(`cloth_maozi`)、杯子(`daily_beizi`)；每题 4 选项。
- `20125` 逻辑推理(初阶)（10 题，logicChoice）：1 步情景题，选项图 3–4 张（`fruit_*` / `animal_*` / `person_*` / `number_*` / `stationery_*`），例：`小明有苹果和香蕉，他吃了苹果，还剩什么？`（正确 `fruit_xiangjiao`）；`盘子里有3个苹果，吃掉1个，还剩几个？`（正确 `number_2`，选项 `number_1/2/3`）。
- `20126` 逻辑推理(中阶)（10 题）：2 步比较/加减，例：`哥哥比姐姐高，姐姐比弟弟高，谁最高？`（正确 `person_gege`，选项 哥哥/姐姐/弟弟）；`3加2等于几？`（正确 `number_5`）。
- `20127` 逻辑推理(高阶)（10 题）：3 步/混合加减，例：`大象比长颈鹿重，长颈鹿比熊猫重，谁最轻？`（正确 `animal_xiongmao`）；`小明有5块糖，吃了2块，又买了1块，现在有几块？`（正确 `number_4`）。
- `20128` 形状空间(初阶)（10 题）：形状基础，例：`哪个形状有3个角？`（正确 `shape_sanjiaoxing`，选项 4 形状卡）；`什么东西是圆圆的？`（正确 `daily_qiu`，选项球/书/尺子/积木）。
- `20129` 形状空间(中阶)（10 题）：边角计数与简单组合，例：`正方形有几条边？`（正确 `number_4`）；`两个三角形一共有几个角？`（正确 `number_6`）。
- `20130` 形状空间(高阶)（10 题）：形状拼合/观察推理，例：`用两个相同的三角形可以拼成什么形状？`（正确 `shape_zhengfangxing`）；`用4个正方形可以拼成什么？`（正确 `shape_zhengfangxing`）。

要求：题干口语化、每题只问一个明确问题；每题选项 label 互不重复、恰 1 个 `isCorrect: true`；题干文本全部填 `question`（生成器写 `questionString` 并设 `questionAudio = audio_path(question)`）。若某个 `wordId` 在词表中不存在，生成器报错退出——作者以 `load_words()` 实际键为准（如 `person_yeye` 等以 words.json 为准）。

- [ ] **Step 2: Update `gen_logic_courses.py`**

- 合并 `HAND_COURSES`：按 courseId 找到课程（`2.json` 的 `template`），把每条手工题转成 round map（`templateKey` 取课程模板；`contentKey = f"{courseId}-{i+1:02d}"`；`promptCards`/`questionCards`/`destCards`/`answerType`/`extra` 按模板填；`logicChoice` 无 prompt 时省略 `promptCards`；`logicMatch` 的 `answerType: stringEqual`）。
- 校验 30 门课程（2.json）全部有题池；缺一门则报错退出。

- [ ] **Step 3: Regenerate & tighten test**

Run: `python tools/gen_logic_courses.py` → logic.json 含 30 门。

`test/practice_course_catalog_test.dart`：去掉 `if (rounds.isEmpty) continue;`；循环 30 门断言题池 ≥6。

- [ ] **Step 4: Run tests**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/practice_course_catalog_test.dart`
Expected: PASS（注意：此时音频文件尚未生成，测试只断言 `questionAudios.first` 路径前缀；音频文件可加载断言在 Task 15 加）。

- [ ] **Step 5: Commit**

```powershell
git add tools/logic_course_data.py tools/gen_logic_courses.py assets/content/courses/logic.json test/practice_course_catalog_test.dart
git commit -m "feat(courses): 补全逻辑思维 30 门课题池（手工情景题表）"
```

---

### Task 15: 题干语音生成工具 `tools/gen_logic_audio.py`

**Files:**
- Create: `tools/gen_logic_audio.py`
- Generated: `assets/audio/courses/logic_*.mp3`
- Test: `test/practice_course_catalog_test.dart`（加音频可加载断言）

**Interfaces:**
- Consumes: `logic.json` 的 `questionString` 与 `questionAudio` 路径；`tools/gen_tts_audio.py` 的 `VOICE`、`SENTENCE_RATE`、`trim_silence`。
- Produces: 每个 `questionAudio` 路径的 mp3（按文本哈希去重；幂等、`--force`、逐条失败不中断）。

- [ ] **Step 1: Write `tools/gen_logic_audio.py`**

用法：`python tools/gen_logic_audio.py [--force] [--only <hash>]`。
- 读 `logic.json`：遍历 `courses[].rounds[]`，收集 `{questionAudio: questionString}`（同路径多题文本相同）。
- 对每个路径：已存在且非 0 字节且非 `--force` → 跳过；否则 `edge_tts.Communicate(text, voice=VOICE, rate=SENTENCE_RATE).save(path)` → `trim_silence(path)`（参考 `tools/gen_course_audio.py` 的 `synth` 实现与 `probe_duration`）。
- 打印 `generated / skipped / failures`；有失败时退出码非 0。

- [ ] **Step 2: Run it**

Run: `python tools/gen_logic_audio.py`
Expected: 生成 `assets/audio/courses/logic_*.mp3`（数量 = logic.json 去重后的题干数，通常 150–250 条，全部非空）。

- [ ] **Step 3: Add audio-load assertions to catalog test**

在 `test/practice_course_catalog_test.dart` 的逻辑题池测试循环里，对 `r.questionAudios` 的每条路径 `await rootBundle.load(path)` 且 `lengthInBytes > 0`（若已存在卡片 url 加载循环，可合并为同一循环）。

- [ ] **Step 4: Run tests**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/practice_course_catalog_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```powershell
git add tools/gen_logic_audio.py assets/audio/courses test/practice_course_catalog_test.dart
git commit -m "feat(courses): 生成逻辑思维题干语音"
```

---

### Task 16: 逻辑会话接入 + 练习壳 `PracticeMethod` 重构

**Files:**
- Create: `lib/features/practice/practice_logic_rounds.dart`
- Create: `lib/features/practice/practice_method.dart`
- Modify: `lib/features/practice/practice_scaffold.dart`
- Modify: `lib/features/practice/practice_session_screen.dart`
- Test: `test/practice_logic_rounds_test.dart`（新建）、`test/practice_session_test.dart`（适配 `PracticeMethod` 签名变化，若有直接构造 PracticeScaffold 的用例）

**Interfaces:**
- Consumes: `LogicTemplate`（Task 3）、`TrainingRound.promptCards`（Task 1）、`CourseCatalog.logicRoundsOf` / `PracticeCourse.template`（Task 2）、5 个模板已注册（Task 6–10）。
- Produces:
  - `lib/features/practice/practice_logic_rounds.dart`：
    ```dart
    CourseRoundSet buildLogicRounds({required String courseId, required List<TrainingRound> rounds});
    TrainingConfig logicTrainingConfig({required String courseId, required List<TrainingRound> rounds, int cardCount = 3});
    ```
  - `lib/features/practice/practice_method.dart`：
    ```dart
    class PracticeMethod {
      const PracticeMethod({required this.title, required this.supportsCardCount, required this.modePrefix, required this.teachCard, required this.listenPrompt});
      factory PracticeMethod.fromTemplate(PracticeTemplate template);
      factory PracticeMethod.fromLogic(LogicTemplate template);
      final String title; final bool supportsCardCount; final bool modePrefix; final bool teachCard; final bool listenPrompt;
    }
    ```
  - `PracticeScaffold` 构造参数：`template` 替换为 `method`（`PracticeMethod`），新增 `showChangeContent = true`。
  - `PracticeSessionScreen`：当 `domain == PracticeDomain.logic` 且课程 `template.isNotEmpty` 时走逻辑会话分支（不要求 `widget.start`）；领域 2 但课程 `template` 为空时仍走原词汇分支（兼容 Task 17 之前的旧 fake 数据与旧用例）。

- [ ] **Step 1: Write the failing tests**

新建 `test/practice_logic_rounds_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:ai4asd/content/models/training_mode.dart';
import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/features/practice/practice_logic_rounds.dart';
import 'package:ai4asd/features/training/engine/session_assembler.dart';

List<TrainingRound> _rounds() => [
      for (var i = 1; i <= 3; i++)
        TrainingRound.fromJson({
          'templateKey': 'logicChoice',
          'contentKey': '20117-0$i',
          'questionString': '哪个不是水果？',
          'questionAudio': 'assets/audio/courses/logic_x.mp3',
          'questionCards': [
            {'label': '苹果', 'url': 'a.png', 'isCorrect': true},
            {'label': '汽车', 'url': 'b.png'},
            {'label': '香蕉', 'url': 'c.png'},
          ],
        }),
    ];

void main() {
  test('buildLogicRounds：categoryId=courseId，roundPool 原样保留', () {
    final pool = buildLogicRounds(courseId: '20117', rounds: _rounds());
    expect(pool.courseId, 'practice-logic-20117');
    expect(pool.categoryId, '20117');
    expect(pool.roundPool.length, 3);
  });

  test('logicTrainingConfig：general、selectedContents=全部 contentKey、cardCount 默认 3', () {
    final config = logicTrainingConfig(courseId: '20117', rounds: _rounds());
    expect(config.mode, TrainingMode.general);
    expect(config.selectedContents, ['20117-01', '20117-02', '20117-03']);
    expect(config.cardCount, 3);
    expect(config.categoryId, '20117');
    expect(config.courseId, 'practice-logic-20117');
  });

  test('assemble 后逻辑回合全部进入会话且选项数不被裁剪', () {
    final rounds = _rounds();
    final session = SessionAssembler.assemble(
      pool: buildLogicRounds(courseId: '20117', rounds: rounds),
      config: logicTrainingConfig(courseId: '20117', rounds: rounds, cardCount: 2),
    );
    expect(session.rounds.length, 3);
    // cardCount=2 不得裁掉 logicChoice 的选项（白名单外原样保留 3 张）。
    expect(session.rounds.every((r) => r.questionCards.length == 3), isTrue);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/practice_logic_rounds_test.dart`
Expected: FAIL（文件不存在）。

- [ ] **Step 3: Implement**

- `practice_logic_rounds.dart`（按 Interfaces 签名；`buildLogicRounds` 用 `CourseRoundSet(courseId: 'practice-logic-$courseId', categoryId: courseId, roundPool: List.unmodifiable(rounds))`；`logicTrainingConfig` 用 `TrainingConfig(courseId: 'practice-logic-$courseId', categoryId: courseId, mode: TrainingMode.general, selectedContents: [for (final r in rounds) r.contentKey], cardCount: cardCount)`）。
- `practice_method.dart`：

```dart
class PracticeMethod {
  const PracticeMethod({
    required this.title,
    required this.supportsCardCount,
    required this.modePrefix,
    required this.teachCard,
    required this.listenPrompt,
  });

  factory PracticeMethod.fromTemplate(PracticeTemplate template) => PracticeMethod(
        title: template.title,
        supportsCardCount: template.supportsCardCount,
        modePrefix: true,
        teachCard: template == PracticeTemplate.tapSelect ||
            template == PracticeTemplate.listenTap,
        listenPrompt: template == PracticeTemplate.listenTap,
      );

  factory PracticeMethod.fromLogic(LogicTemplate template) => PracticeMethod(
        title: template.title,
        supportsCardCount: template.supportsCardCount,
        modePrefix: false,
        teachCard: false,
        listenPrompt: false,
      );

  final String title;
  final bool supportsCardCount;
  final bool modePrefix;
  final bool teachCard;
  final bool listenPrompt;
}
```

- `practice_scaffold.dart`：
  - `final PracticeMethod method;` 替换 `final PracticeTemplate template;`；构造 `required this.method`、`this.showChangeContent = true`。
  - `_TopBar` 接 `PracticeMethod method`：`question = method.listenPrompt ? '听一听，点一点' : round.questionString;` `center = question.isEmpty ? '' : (method.modePrefix ? '$modeLabel：$question' : question);`；卡片数选择器 `if (method.supportsCardCount)`。
  - 教学(初) 示范卡：`teachActive = state.session?.mode == TrainingMode.teachEasy && widget.method.teachCard;`
  - `_PracticeFinished` 加 `showChangeContent`；为 false 时不渲染「换内容」按钮。
  - `sayWord` 特例判断保留（`round.templateKey == PracticeTemplate.sayWord.id`）。
- `practice_session_screen.dart`：
  - `build`：`final isLogic = domain == PracticeDomain.logic;`；`if (!isLogic && widget.start == null) { _deferGo(...); return const SizedBox.shrink(); }`；`_buildBody(domain, widget.start, ...)`。
  - `_buildBody` 签名 `PracticeStartConfig? start`；在 `resolvePracticeTopic` 之前加：

```dart
final logicCourse = domain == PracticeDomain.logic
    ? catalogAsync?.value?.findCourse(2, widget.categoryId)
    : null;
if (logicCourse != null && logicCourse.template.isNotEmpty) {
  final catalog = catalogAsync!.requireValue;
  final logicTemplate = LogicTemplate.byId(logicCourse.template);
  final rounds = catalog.logicRoundsOf(logicCourse.courseId);
  if (logicTemplate == null || rounds.isEmpty) {
    return _MessageView(message: '内容准备中', onBack: _exitToHome);
  }
  if (!_started) {
    if (!_startScheduled) {
      _startScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startLogicSession(logicCourse, rounds);
      });
    }
    return const Center(child: CircularProgressIndicator());
  }
  return PracticeScaffold(
    domain: domain,
    categoryName: logicCourse.name,
    method: PracticeMethod.fromLogic(logicTemplate),
    showChangeContent: false,
    onRestart: () => _startLogicSession(logicCourse, rounds),
    onBackToSelect: _exitToHome,
    onBackToHome: _exitToHome,
    onCardCountChanged: _changeCardCount,
  );
}
```
  - `_startLogicSession(PracticeCourse course, List<TrainingRound> rounds)`：

```dart
void _startLogicSession(PracticeCourse course, List<TrainingRound> rounds) {
  if (!mounted) return;
  final pool = buildLogicRounds(courseId: course.courseId, rounds: rounds);
  final config = logicTrainingConfig(
    courseId: course.courseId,
    rounds: rounds,
    cardCount: _cardCount,
  );
  _startScheduled = false;
  _started = true;
  _sessionEngine.start(
    pool: pool,
    config: config,
    settingSaved: true,
    lightFeedback: true,
    toast: _toast,
  );
  setState(() {});
}
```
  - 非逻辑分支沿用原逻辑，`start!` 非空断言；`PracticeScaffold(... method: PracticeMethod.fromTemplate(domain.template!), ...)`。
  - 需要 `import '../../content/models/training_round.dart';`、`import 'practice_logic_rounds.dart';`、`import 'practice_logic_template.dart';`、`import 'practice_method.dart';`。

- [ ] **Step 4: Run tests**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/practice_logic_rounds_test.dart test/practice_session_test.dart`
Expected: PASS（`practice_session_test` 若因 `PracticeScaffold` 构造签名改动报错，改测试内直接构造处为 `method: PracticeMethod.fromTemplate(...)`；注意本任务后 `PracticeDomain.logic.template` 仍是 `dragDrop`，旧领域 2 拖一拖会话用例在 Task 17 处理。）

- [ ] **Step 5: Commit**

```powershell
git add lib/features/practice/practice_logic_rounds.dart lib/features/practice/practice_method.dart lib/features/practice/practice_scaffold.dart lib/features/practice/practice_session_screen.dart test/practice_logic_rounds_test.dart test/practice_session_test.dart
git commit -m "feat(practice): 逻辑会话接入与练习壳按练法展示"
```

---

### Task 17: 领域 2 首页/选内容页/`PracticeDomain` 改造与测试同步

**Files:**
- Modify: `lib/features/practice/practice_domain.dart`
- Modify: `lib/features/practice/practice_home_screen.dart`
- Modify: `lib/features/practice/practice_select_screen.dart`
- Modify: `test/support/test_data.dart`
- Modify: `test/practice_domain_test.dart`、`test/practice_home_test.dart`、`test/practice_select_test.dart`、`test/practice_session_test.dart`、`test/practice_feedback_test.dart`、`test/practice_courses_test.dart`
- Create: `test/practice_logic_session_test.dart`（领域 2 逻辑会话端到端 widget 测试）

**Interfaces:**
- Consumes: `LogicTemplate`、`PracticeMethod`、`buildLogicRounds` / `logicTrainingConfig`、`CourseCatalog.logicRoundsOf`、`PracticeCourse.template`。
- Produces:
  - `PracticeDomain.logic` 的 `template` 为 `null`；新增 `bool get usesLogic => this == logic;`；`hasContent => template != null || usesLogic`。
  - 首页领域 2 卡片：计数文案 `N 题`；可用 = `logicRoundsOf(courseId).isNotEmpty`；点击 → `context.push('/practice/2/<courseId>/session')`；不可用置灰 + toast「内容准备中」。
  - 选内容页：领域 2 → 重定向到 `/practice/2/<categoryId>/session`。

- [ ] **Step 1: Write failing tests**

`test/practice_domain_test.dart` 更新：
```dart
expect(PracticeDomain.logic.template, isNull);
expect(PracticeDomain.logic.usesLogic, isTrue);
expect(PracticeDomain.logic.hasContent, isTrue);
expect(PracticeDomain.cognitive.usesLogic, isFalse);
```

`test/support/test_data.dart`：`testCourseCatalog()` 改为非 `const` 返回，领域 2 放 5 门逻辑 fake 课程并带 `logicRounds`：

```dart
PracticeCourse _logicCourse(String id, String name, String template) =>
    PracticeCourse(
      courseId: id, domainId: 2, name: name,
      icon: 'assets/content/cards/food_0.png', template: template,
    );

List<TrainingRound> _logicPool(String courseId, String template) => [
  for (var i = 1; i <= 2; i++)
    TrainingRound.fromJson(switch (template) {
      'logicMatch' => {
          'templateKey': template, 'contentKey': '$courseId-0$i',
          'questionString': '哪一张和它一样？',
          'promptCards': [{'label': '苹果', 'url': 'assets/content/cards/fruit_0.png'}],
          'questionCards': [
            {'label': '苹果', 'url': 'assets/content/cards/fruit_0.png', 'isCorrect': true},
            {'label': '香蕉', 'url': 'assets/content/cards/fruit_1.png'},
          ],
        },
      'logicChoice' => {
          'templateKey': template, 'contentKey': '$courseId-0$i',
          'questionString': '哪个不是水果？',
          'questionCards': [
            {'label': '苹果', 'url': 'assets/content/cards/fruit_0.png', 'isCorrect': true},
            {'label': '汽车', 'url': 'assets/content/cards/food_0.png'},
          ],
        },
      'logicClassify' => {
          'templateKey': template, 'contentKey': '$courseId-0$i',
          'questionString': '把卡片分一分',
          'destCards': [{'label': '水果'}, {'label': '蔬菜'}],
          'questionCards': [
            {'label': '苹果', 'url': 'assets/content/cards/fruit_0.png', 'bin': '水果'},
            {'label': '白菜', 'url': 'assets/content/cards/food_0.png', 'bin': '蔬菜'},
          ],
        },
      'logicOrder' => {
          'templateKey': template, 'contentKey': '$courseId-0$i',
          'questionString': '按顺序排一排',
          'answerSequence': ['一', '二'],
          'questionCards': [
            {'label': '二', 'url': 'assets/content/cards/food_0.png'},
            {'label': '一', 'url': 'assets/content/cards/food_0.png'},
          ],
          'answerType': 'sequence',
        },
      _ => {
          'templateKey': 'logicMemory', 'contentKey': '$courseId-0$i',
          'questionString': '什么不见了？', 'showMs': 2000,
          'promptCards': [
            {'label': '苹果', 'url': 'assets/content/cards/fruit_0.png'},
            {'label': '香蕉', 'url': 'assets/content/cards/fruit_1.png'},
          ],
          'questionCards': [
            {'label': '苹果', 'url': 'assets/content/cards/fruit_0.png', 'isCorrect': true},
            {'label': '香蕉', 'url': 'assets/content/cards/fruit_1.png'},
          ],
        },
    }),
];
```
（`test_data.dart` 需 `import 'package:ai4asd/content/models/training_round.dart';`；`testCourseCatalog` 的 `logicRounds` 为 `{'20101': _logicPool('20101','logicMatch'), '20104': ..., '20106': ..., '20117': ..., '20118': ...}`；`coursesByDomain[2]` 5 门：`20101 相同配对 logicMatch`、`20104 分类 logicClassify`、`20106 排序 logicOrder`、`20117 找不一类 logicChoice`、`20118 什么不见了 logicMemory`。）

`test/practice_home_test.dart` 更新/新增：
- 旧用例「点课程进入选内容页路由」里的 `?domain=2` 段落改为：点领域 2 课程卡 → 进入会话路由（`find.text('相同配对 · 配一配')` 或 router 位置断言 `/practice/2/20101/session`）。
- 新用例：领域 2 显示 5 门 fake 逻辑课，计数文案为 `2 题`；逻辑课不因 `words.disabled` 变灰。
- 新用例：领域 2 某课程 `logicRoundsOf` 为空（用 `FixedCourseCatalogRepository` 构造）→ 卡片置灰、点击 toast「内容准备中」且不跳转。
- 若 fake 目录领域 2 无词库类别，原「领域 2 词库类别卡」断言删除。

`test/practice_select_test.dart`：新增用例 `/practice/2/20117` 直接访问 → 重定向进会话（渲染逻辑题，不显示「请选择训练内容」）。

新建 `test/practice_logic_session_test.dart`：用 `FakeWordBankRepository` + `FakeCourseCatalogRepository`，直接 `appRouter.go('/practice/2/<id>/session')`（**不带 extra**，覆盖深链）跑 5 个模板各一条逻辑会话（20101 配一配：点正确选项 → 900ms 后下一题/结算；20117 选一选；20104 分一分：拖对 → 结算；20106 排一排；20118 记一记），断言：
- 顶栏「课程名 · 练法名」、题干无「泛化：」前缀、`第 1/2 题`；
- 完成全部题后结算页显示「再练一次」「返回练习」且**没有**「换内容」；
- 点齿轮 / 返回 → 回 `/practice?domain=2`；
- 不注入 `recordStoreProvider` 也能跑通（无记录保护）。

- [ ] **Step 2: Run tests to verify they fail**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/practice_domain_test.dart test/practice_home_test.dart test/practice_select_test.dart test/practice_logic_session_test.dart`
Expected: FAIL。

- [ ] **Step 3: Implement**

- `practice_domain.dart`：`logic(2, '逻辑思维', null, Icons.extension)`；`bool get usesLogic => this == logic;`；`bool get hasContent => template != null || usesLogic;`。
- `practice_home_screen.dart`：
  - 新增 `_onLogicCourseTap(PracticeCourse course)`：`final catalog = ref.read(courseCatalogProvider).value; final count = catalog?.logicRoundsOf(course.courseId).length ?? 0; if (count == 0) { AppToast.show(context, '内容准备中'); return; } context.push('/practice/2/${course.courseId}/session');`
  - `_CourseGrid` itemBuilder：`if (course.template.isNotEmpty) { final count = catalog.logicRoundsOf(course.courseId).length; return _CourseCard(course: course, countText: '$count 题', enabled: count > 0, coverSize: coverSize, onTap: () => onLogicTap(course)); }`（把回调传进 `_CourseGrid`）；词汇课走原 `resolvePracticeCourse` 分支，`countText: '$usableCount 个词'`。
  - `_CourseCard` 参数改为 `countText`（String）与 `enabled`（bool），文案 `Text(countText)` 替换 `'$usableCount 个词'`。
  - 领域 2 的 `_CourseGrid` 不再依赖停用词（`resolvePracticeCourse` 不调用）。
- `practice_select_screen.dart`：在 `build` 中 `domain` 校验后加：
  ```dart
  if (domain.usesLogic) {
    _deferGo('/practice/2/${widget.categoryId}/session');
    return const SizedBox.shrink();
  }
  ```
  （复用该文件现有的 post-frame 重定向模式。）
- 清理旧领域 2 词库/dragDrop 测试：
  - `practice_session_test.dart`：删除/改写依赖 `domain 2 + dragDrop` 的用例（`dragDrop：6 词 2 组…`、`dragDrop 教学…`、`领域 2 课程 dragDrop：顶栏…`）；若该文件仍有构造 `PracticeScaffold` 的直接调用，同步 `method:` 参数。
  - `practice_feedback_test.dart`：删除 `拖一拖（dragDrop）` 分组（领域 2 不再走 dragDrop）及 `domainByTemplate['dragDrop']` 映射；其余模板（tapSelect/sayWord/listenTap）用例保留。
  - `practice_courses_test.dart`：把领域 2 词库课程相关用例（`resolvePracticeTopic` 走 domain 2 的 20101）改为领域 1/3 或删除；保留 `resolvePracticeCourse` 通用用例。
- `test/support/test_data.dart` 按 Step 1 改。

- [ ] **Step 4: Run tests**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter analyze; flutter test --concurrency=1`
Expected: analyze 0 issue；全部测试通过（修复遗漏的旧领域 2 断言）。

- [ ] **Step 5: Commit**

```powershell
git add lib/features/practice test
git commit -m "feat(practice): 领域 2 课程卡直达逻辑会话并清理旧拖一拖领域 2 用例"
```

---

### Task 18: 文档同步与全量验收

**Files:**
- Modify: `README.md`（练习模块口径：领域 1/2/3 课程数 36/30/33、领域 2 五种逻辑题型）
- Modify: `assets/content/cards/ATTRIBUTION.md`（新增图卡口径：home/own/src/job 新词图卡 + 剪影/合成图为项目自生成）
- 验证：全量 analyze / test / build APK

- [ ] **Step 1: Update docs**

- `README.md`：把「练习：7 个领域页签 × 4 练法」相关段落改为「领域 1 认知训练（36 门课程，找一找）、领域 2 逻辑思维（30 门课程，配一配/选一选/分一分/排一排/记一记）、领域 3 表达性语言（33 门课程，认一认）、领域 6 听觉训练（8 类词库类别，听一听）；4/5/7 内容准备中」；内容来源说明加 `assets/content/courses/logic.json` 与 `tools/logic_course_data.py`。
- `ATTRIBUTION.md`：补「居家场所/所属权/来源/职业 新词图卡」来源说明与「剪影、是/否选项、方位合成场景图为项目自生成（基于既有 ARASAAC 图卡）」一句。

- [ ] **Step 2: Run full verification**

Run:
```powershell
$env:Path = "E:\flutter\bin;$env:Path"
flutter analyze
flutter test --concurrency=1
flutter build apk --debug
```
Expected: `No issues found!`；全部测试通过（记录用例总数）；`✓ Built build\app\outputs\flutter-apk\app-debug.apk`。

- [ ] **Step 3: Commit**

```powershell
git add README.md assets/content/cards/ATTRIBUTION.md
git commit -m "docs: 更新练习课程目录与逻辑思维新题型说明"
```
