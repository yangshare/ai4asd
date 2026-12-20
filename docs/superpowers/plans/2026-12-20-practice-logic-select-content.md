# 领域 2 逻辑思维「先选训练内容」页 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** 按竞品把领域 2 逻辑思维的 16 门课改成先进入「请选择训练内容」页（粉色胶囊单选 + 开始），选中哪一项只练该项题目；其余 14 门保持点卡直达会话。

**Architecture:** `logic.json` 每门可带 `contents`（id/label/roundKeys），16 门有子内容的课先经新页面 `LogicSelectScreen` 单选一项，再带 `?content=<id>` 进入现有逻辑会话并按 `roundKeys` 过滤题池；`TrainingConfig` 增 `allowSingleContent` 放行单题子内容。题库与模板不变，实现在现有练习模块内。

**Tech Stack:** Flutter / Dart 3.14、Riverpod 3、go_router、Python 3（PIL + edge-tts 资产工具）。

**Spec:** `docs/superpowers/specs/2026-12-20-practice-logic-select-content-design.md`

## Global Constraints

- 练习全程不写训练记录：不 import `core/record/*`，不读写 `recordStoreProvider` / `todayProvider`。
- 竞品分流口径固定：16 门有选择页 = 20106、20107、20108、20114、20119、20120、20121、20122、20123、20124、20125、20126、20127、20128、20129、20130；其余 14 门（20101–20105、20109–20113、20115–20118）直达会话不变。
- 选择页必须**单选**；未选点开始必须提示原文 `最少选择 1 个哦！`；标题原文 `请选择训练内容`。
- 选择页背景 `#AEE5FE`、胶囊底色 `#F76C76`、胶囊白字单行 ellipsis、最大宽度 260；开始按钮右下角。
- 方位 20119 子内容 label 依次为 `前后` / `左右` / `上下` / `里外`，每组 2 题；左右组用新场景 `scene_fangwei_9.png` / `scene_fangwei_10.png`，答案卡用 `direction_zuo`（左）/ `direction_you`（右），不放 `space_pangbian` / `space_zhongjian`。
- 20108 的 8 个子内容 label（逐字取 spec §5.3 表格）：`ABAB`、`ABCABC`、`AABAAB`、`ABBABB`、`ABCDABCD`、`ABCCABCC`、`AABCAABC`、`AABBAABB`。

- 2026-12-20 之前已执行的其它全局约定：直接在当前 `dev` 分支开发与提交，不建分支/worktree，不 push；Windows PowerShell 跑 Flutter 前先 `$env:Path = "E:\flutter\bin;$env:Path"`；每个任务收尾 `flutter analyze` 0 issue、相关测试全绿、`git commit`；最终 `flutter test --concurrency=1` 全绿、`flutter build apk --debug` 成功。

## Review Focus

- 单题子内容（20106/20107/20114/20120/20121–20130 每项 1 题，20108 c3–c8 1 题）点开始进入会话：必须正常显示 `第 1/1 题` 而不是「无法开始练习」（`SessionAssembler._generalRounds` 的 ≥2 校验需由 `allowSingleContent` 放行）。
- 深链 `/practice/2/20119/session` 无 `content` 或 `content` 非法：必须重定向选择页 `/practice/2/20119`，不能崩溃或开全题池。
- 选择页单选：先点 A 再点 B 只能保留 B（✓ 移动），开始后题池只含 B 的回合。
- 选择页开始后齿轮 / 结算「换内容」：回选择页且原选中胶囊仍带 ✓（通过 `?content=<id>` 回填）。
- 首页分流：有 `contents` 的课点卡进选择页，无 `contents` 的直达课（含测试 fake 目录）仍直达会话；领域 1/3/6 选内容页不受影响。
- 传统词库练习泛化模式 <2 内容仍抛「最少选择两个哦！」（`allowSingleContent` 默认 false）。

---

### Task 0: 规格与计划入库

**Files:**
- Add: `docs/superpowers/specs/2026-12-20-practice-logic-select-content-design.md`（已存在）
- Add: `docs/superpowers/plans/2026-12-20-practice-logic-select-content.md`（本文件）

- [x] **Step 1: 提交文档**

```powershell
git add docs/superpowers/specs/2026-12-20-practice-logic-select-content-design.md docs/superpowers/plans/2026-12-20-practice-logic-select-content.md
git commit -m "docs: 新增领域 2 逻辑课先选训练内容设计规格与计划"
```

---

### Task 1: 数据工具与资源（contents / 20108 八规律 / 20119 四组方位 / 新场景图）

**Files:**
- Modify: `tools/logic_course_data.py`
- Modify: `tools/gen_logic_courses.py`
- Modify: `tools/gen_logic_images.py`
- Regenerate: `assets/content/courses/logic.json`
- Add: `assets/content/cards/scene_fangwei_9.png`、`assets/content/cards/scene_fangwei_10.png`

**Interfaces:**
- Produces：`logic.json` 中 16 门课的 `contents: [{id, label, roundKeys}]`（id 形如 `20119-c1`）；20119 新 8 题（01/02 前后、03/04 左右、05/06 上下、07/08 里外）；20108 10 题覆盖 8 种 pattern、PATTERN_SPECS 8 种键；`scene_fangwei_9/10.png`。

- [x] **Step 1: 改 `tools/logic_course_data.py` 的 `PATTERN_SPECS`（spec §4.3）**

8 个键（`ABAB`、`ABCABC`、`AABAAB`、`ABBABB`、`ABCDABCD`、`ABCCABCC`、`AABCAABC`、`AABBAABB`），值 `(sequence, next)` 逐字取 spec §4.3：
`ABAB→("ABAB","A")`、`ABCABC→("ABCAB","C")`、`AABAAB→("AABAA","B")`、`ABBABB→("ABBAB","B")`、`ABCDABCD→("ABCDABC","D")`、`ABCCABCC→("ABCCABC","C")`、`AABCAABC→("AABCAAB","C")`、`AABBAABB→("AABBAA","B")`。

- [x] **Step 2: 改 `AUTO_COURSES["20108"]["params"]["modes"]`（spec §4.3）**

```python
"modes": [
    "ABAB", "ABCABC", "AABAAB", "ABBABB", "ABCDABCD",
    "ABCCABCC", "AABCAABC", "AABBAABB", "ABAB", "ABCABC",
],
```

- [x] **Step 3: 重写 `HAND_COURSES["20119"]`（spec §5.5）**

8 题，题干均为 `"它在哪里？"`，`promptStyle: "single"`，`prompt: [("scene", n)]`，options 依次：
1. scene 5，正确 `space_qianmian`，干扰 `space_houmian` / `space_shangmian` / `space_xiamian`。
2. scene 6，正确 `space_houmian`，干扰 `space_qianmian` / `space_shangmian` / `space_xiamian`。
3. scene 9，正确 `direction_zuo`，干扰 `direction_you` / `direction_shang` / `direction_xia`。
4. scene 10，正确 `direction_you`，干扰 `direction_zuo` / `direction_shang` / `direction_xia`。
5. scene 1，正确 `space_shangmian`，干扰 `space_xiamian` / `space_limian` / `space_waimian`。
6. scene 2，正确 `space_xiamian`，干扰 `space_shangmian` / `space_limian` / `space_waimian`。
7. scene 3，正确 `space_limian`，干扰 `space_waimian` / `space_shangmian` / `space_xiamian`。
8. scene 4，正确 `space_waimian`，干扰 `space_limian` / `space_shangmian` / `space_xiamian`。

- [x] **Step 4: 在 `tools/logic_course_data.py` 加子内容定义**

```python
# 16 门「先选训练内容」课程（竞品实测名单）的子内容表：
# courseId → [(suffix, label, [1-based 回合序号, ...]), ...]
CONTENT_SPECS = {
    "20106": [
        ("c1", "一~四", [1]), ("c2", "二~五", [2]), ("c3", "三~六", [3]),
        ("c4", "四~七", [4]), ("c5", "五~八", [5]), ("c6", "六~九", [6]),
        ("c7", "七~十", [7]), ("c8", "早上到晚上", [8]),
        ("c9", "春夏秋冬", [9]), ("c10", "昨天今天明天", [10]),
    ],
    "20107": [
        ("c1", "左和右", [1]), ("c2", "上和下", [2]), ("c3", "前和后", [3]),
        ("c4", "上面和下面", [4]), ("c5", "里面和外面", [5]),
        ("c6", "前面和后面", [6]), ("c7", "早上和晚上", [7]),
        ("c8", "昨天和明天", [8]),
    ],
    "20108": [
        ("c1", "ABAB", [1, 9]), ("c2", "ABCABC", [2, 10]),
        ("c3", "AABAAB", [3]), ("c4", "ABBABB", [4]),
        ("c5", "ABCDABCD", [5]), ("c6", "ABCCABCC", [6]),
        ("c7", "AABCAABC", [7]), ("c8", "AABBAABB", [8]),
    ],
    "20114": [
        ("c1", "牛奶", [1]), ("c2", "鸡蛋", [2]), ("c3", "羊毛", [3]),
        ("c4", "面包", [4]), ("c5", "米饭", [5]), ("c6", "果汁", [6]),
        ("c7", "围巾", [7]),
    ],
    "20119": [
        ("c1", "前后", [1, 2]), ("c2", "左右", [3, 4]),
        ("c3", "上下", [5, 6]), ("c4", "里外", [7, 8]),
    ],
    "20121": [  # label 依次为 spec §5.7 的 10 个筐组合
        ("c1", "水果、蔬菜、动物", [1]), ("c2", "食物、玩具、衣物", [2]),
        ("c3", "家用电器、家具、文具", [3]), ("c4", "交通工具、乐器、植物", [4]),
        ("c5", "水果、蔬菜、饮料", [5]), ("c6", "动物、交通工具、玩具", [6]),
        ("c7", "衣物、食物、家具", [7]), ("c8", "文具、乐器、家用电器", [8]),
        ("c9", "饮料、生活用品、植物", [9]), ("c10", "自然、建筑、季节", [10]),
    ],
    "20122": [  # spec §5.8
        ("c1", "动物、食物", [1]), ("c2", "水果、玩具", [2]),
        ("c3", "交通工具、衣物", [3]), ("c4", "植物、文具", [4]),
        ("c5", "家用电器、天气", [5]), ("c6", "生活用品、乐器", [6]),
        ("c7", "场所、职业", [7]), ("c8", "建筑、自然", [8]),
        ("c9", "水果、蔬菜", [9]), ("c10", "动物、交通工具", [10]),
    ],
    "20123": [  # spec §5.9
        ("c1", "水果、蔬菜、动物", [1]), ("c2", "食物、玩具、衣物", [2]),
        ("c3", "家用电器、家具、文具", [3]), ("c4", "交通工具、乐器、植物", [4]),
        ("c5", "水果、蔬菜、饮料", [5]), ("c6", "动物、交通工具、玩具", [6]),
        ("c7", "衣物、食物、家具", [7]), ("c8", "文具、乐器、家用电器", [8]),
        ("c9", "饮料、生活用品、植物", [9]), ("c10", "自然、建筑、天气", [10]),
    ],
    "20124": [  # 同 20123 筐组合（spec §5.10）
        ("c1", "水果、蔬菜、动物", [1]), ("c2", "食物、玩具、衣物", [2]),
        ("c3", "家用电器、家具、文具", [3]), ("c4", "交通工具、乐器、植物", [4]),
        ("c5", "水果、蔬菜、饮料", [5]), ("c6", "动物、交通工具、玩具", [6]),
        ("c7", "衣物、食物、家具", [7]), ("c8", "文具、乐器、家用电器", [8]),
        ("c9", "饮料、生活用品、植物", [9]), ("c10", "自然、建筑、天气", [10]),
    ],
}

# 子内容 label 直接取各回合 questionString（每回合 1 项，10 项）。
QUESTION_LABEL_COURSES = {
    "20120", "20125", "20126", "20127", "20128", "20129", "20130",
}
```

- [x] **Step 5: 改 `tools/gen_logic_courses.py` 生成并校验 `contents`**

- 新增 `build_contents(course_id, rounds, errors)`：若 course_id 在 `QUESTION_LABEL_COURSES`：`[(f"c{i+1}", r["questionString"], [i+1]) for i, r in enumerate(rounds)]`；若在 `CONTENT_SPECS`：按 spec 列表生成；否则返回 `None`。
- 校验：`sorted(set(CONTENT_SPECS) | QUESTION_LABEL_COURSES) == 16 门名单`；每门 label 非空且唯一；轮次编号 1..len(rounds) 不越界；每个回合恰好属于一个子内容；`roundKeys` 生成 `f"{course_id}-{n:02d}"`。
- `courses_payload.append({"courseId": course_id, **({"contents": contents} if contents is not None else {}), "rounds": rounds})`；`contents` 结构 `{"id": f"{courseId}-{suffix}", "label": label, "roundKeys": [...]}`。

- [x] **Step 6: 改 `tools/gen_logic_images.py` 加场景 9/10**

- `SCENES` 追加 `("scene_fangwei_9.png", "cat left of dog")`、`("scene_fangwei_10.png", "cat right of dog")`；docstring 改为 1..10。
- 新增 `scene_9` / `scene_10`：`scene_9` 猫左（`center_x=130, bottom=430`, width 170）+ 狗右（`center_x=372, bottom=430`, width 210）；`scene_10` 狗左（`center_x=130`）+ 猫右（`center_x=372`）；`SCENE_BUILDERS` 追加。

- [x] **Step 7: 重新生成并核对**

```powershell
python tools/gen_logic_courses.py
python tools/gen_logic_audio.py
python tools/gen_logic_images.py --force
python -c "import json; d=json.load(open(r'assets/content/courses/logic.json',encoding='utf-8')); cs={c['courseId']:c for c in d['courses']}; print(len(cs), sum(len(c.get('contents',[])) for c in cs.values())); print(cs['20119']['contents']); print([ (c['id'],c['label'],c['roundKeys']) for c in cs['20108']['contents']])"
```

Expected: 校验 0 错；30 门课、`contents` 总数 = 10+8+8+7+4+8+10×4+10×6 = 145 项（按 spec §5 求和）；20119 contents 为 前后/左右/上下/里外；20108 为 8 项。生成 `scene_fangwei_9.png` / `scene_fangwei_10.png` 非空。把 `logic.json` 与两张新图入提交。

- [x] **Step 8: 跑既有测试确认数据变化未破坏**

```powershell
$env:Path = "E:\flutter\bin;$env:Path"
flutter analyze
flutter test test/practice_course_catalog_test.dart test/practice_logic_templates_test.dart --concurrency=1
```

Expected: 0 issue、两组测试全绿（如 20119/20108 渲染测试报错，回到 Step 3/4 修正数据）。

- [x] **Step 9: Commit**

```powershell
git add tools/logic_course_data.py tools/gen_logic_courses.py tools/gen_logic_images.py assets/content/courses/logic.json assets/content/cards/scene_fangwei_9.png assets/content/cards/scene_fangwei_10.png
git commit -m "feat(logic): 逻辑课子内容数据与方位四组/找规律八模式"
```

---

### Task 2: `LogicContent` 模型 / 仓库解析 / 题池过滤 / 单题放行

**Files:**
- Modify: `lib/content/models/practice_course.dart`
- Modify: `lib/content/course_catalog_repository.dart`
- Modify: `lib/features/practice/practice_logic_rounds.dart`
- Modify: `lib/features/training/engine/session_assembler.dart`
- Test: `test/practice_course_catalog_model_test.dart`、`test/practice_course_catalog_test.dart`、`test/practice_logic_rounds_test.dart`、`test/session_assembler_test.dart`

**Interfaces:**
- Produces：
  - `class LogicContent { const LogicContent({required String id, required String label, required List<String> roundKeys}); factory LogicContent.fromJson(Map<String, dynamic> json); }`
  - `CourseCatalog.logicContents: Map<String, List<LogicContent>>`（默认 `const {}`）、`List<LogicContent> logicContentsOf(String courseId)`
  - `List<TrainingRound> logicRoundsForContent(List<TrainingRound> rounds, LogicContent content)`
  - `LogicContent? logicContentById(List<LogicContent> contents, String? id)`
  - `TrainingConfig.allowSingleContent`（`bool`，默认 `false`；`copyWith` 保留）；`logicTrainingConfig` 设 `allowSingleContent: true`。

- [x] **Step 1: 写失败测试 — 模型与仓库**

`test/practice_course_catalog_model_test.dart` 追加：

```dart
test('LogicContent.fromJson 解析 id/label/roundKeys', () {
  final c = LogicContent.fromJson(const {
    'id': '20119-c1',
    'label': '前后',
    'roundKeys': ['20119-01', '20119-02'],
  });
  expect(c.id, '20119-c1');
  expect(c.label, '前后');
  expect(c.roundKeys, ['20119-01', '20119-02']);
});

test('CourseCatalog.logicContentsOf 缺省为空', () {
  const catalog = CourseCatalog(coursesByDomain: {}, words: {});
  expect(catalog.logicContentsOf('20119'), isEmpty);
});
```

`test/practice_course_catalog_test.dart` 追加：

```dart
test('领域 2 子内容：16 门有 contents、14 门直达无 contents，覆盖每个回合且不重叠', () async {
  final catalog = await const AssetCourseCatalogRepository().load();
  const withContents = {
    '20106','20107','20108','20114','20119','20120','20121','20122','20123',
    '20124','20125','20126','20127','20128','20129','20130',
  };
  for (final course in catalog.ofDomain(2)) {
    final contents = catalog.logicContentsOf(course.courseId);
    final rounds = catalog.logicRoundsOf(course.courseId);
    if (withContents.contains(course.courseId)) {
      expect(contents, isNotEmpty, reason: course.courseId);
      final labels = contents.map((c) => c.label).toList();
      expect(labels.toSet().length, labels.length, reason: '${course.courseId} label 重复');
      final seen = <String>{};
      for (final c in contents) {
        expect(c.roundKeys, isNotEmpty, reason: c.id);
        for (final k in c.roundKeys) {
          expect(seen.add(k), isTrue, reason: '${c.id} 重复 $k');
        }
      }
      expect(seen, rounds.map((r) => r.contentKey).toSet(), reason: course.courseId);
    } else {
      expect(contents, isEmpty, reason: course.courseId);
    }
  }
});

test('20119 方位四组：前后/左右/上下/里外，答案依次正确', () async {
  final catalog = await const AssetCourseCatalogRepository().load();
  final contents = catalog.logicContentsOf('20119');
  expect(contents.map((c) => c.label).toList(), ['前后', '左右', '上下', '里外']);
  expect(contents[0].roundKeys, ['20119-01', '20119-02']);
  expect(contents[1].roundKeys, ['20119-03', '20119-04']);
  expect(contents[2].roundKeys, ['20119-05', '20119-06']);
  expect(contents[3].roundKeys, ['20119-07', '20119-08']);
  final rounds = {for (final r in catalog.logicRoundsOf('20119')) r.contentKey: r};
  expect(rounds['20119-01']!.questionCards.firstWhere((c) => c.isCorrect).label, '前面');
  expect(rounds['20119-02']!.questionCards.firstWhere((c) => c.isCorrect).label, '后面');
  expect(rounds['20119-03']!.questionCards.firstWhere((c) => c.isCorrect).label, '左');
  expect(rounds['20119-04']!.questionCards.firstWhere((c) => c.isCorrect).label, '右');
  expect(rounds['20119-05']!.questionCards.firstWhere((c) => c.isCorrect).label, '上面');
  expect(rounds['20119-06']!.questionCards.firstWhere((c) => c.isCorrect).label, '下面');
  expect(rounds['20119-07']!.questionCards.firstWhere((c) => c.isCorrect).label, '里面');
  expect(rounds['20119-08']!.questionCards.firstWhere((c) => c.isCorrect).label, '外面');
});
```

- [x] **Step 2: 写失败测试 — 过滤助手与单题放行**

`test/practice_logic_rounds_test.dart` 追加：

```dart
test('logicRoundsForContent 只保留指定回合且保持顺序', () {
  final rounds = [
    for (final key in ['20117-01', '20117-02', '20117-03'])
      TrainingRound.fromJson({
        'templateKey': 'logicChoice',
        'contentKey': key,
        'questionString': '哪个不是水果？',
        'questionCards': [
          {'label': '苹果', 'url': 'a.png', 'isCorrect': true},
          {'label': '汽车', 'url': 'b.png'},
        ],
      }),
  ];
  const content = LogicContent(id: 'c1', label: '前后', roundKeys: ['20117-03', '20117-01']);
  expect(
    logicRoundsForContent(rounds, content).map((r) => r.contentKey).toList(),
    ['20117-01', '20117-03'],
  );
  expect(
    logicRoundsForContent(
      rounds,
      const LogicContent(id: 'c', label: 'l', roundKeys: ['none']),
    ),
    isEmpty,
  );
});

test('logicContentById 命中与未命中', () {
  const contents = [
    LogicContent(id: 'c1', label: '前后', roundKeys: ['a']),
    LogicContent(id: 'c2', label: '左右', roundKeys: ['b']),
  ];
  expect(logicContentById(contents, 'c2')!.label, '左右');
  expect(logicContentById(contents, 'c9'), isNull);
  expect(logicContentById(contents, null), isNull);
});

test('logicTrainingConfig 允许单题（allowSingleContent=true）', () {
  final config = logicTrainingConfig(courseId: '20119', rounds: _rounds().take(1).toList());
  expect(config.allowSingleContent, isTrue);
  final session = SessionAssembler.assemble(
    pool: buildLogicRounds(courseId: '20119', rounds: _rounds().take(1).toList()),
    config: config,
  );
  expect(session.rounds.length, 1);
});
```

`test/session_assembler_test.dart` 追加：

```dart
test('泛化模式 allowSingleContent=true：1 个内容可开；默认 false 仍抛', () {
  final single = pool.roundPool.take(1).toList();
  final onePool = CourseRoundSet(
    courseId: pool.courseId,
    categoryId: pool.categoryId,
    roundPool: single,
  );
  final ok = SessionAssembler.assemble(
    pool: onePool,
    config: TrainingConfig(
      courseId: 'x', categoryId: 'y', mode: TrainingMode.general,
      selectedContents: [single.first.contentKey], allowSingleContent: true,
    ),
  );
  expect(ok.rounds.length, 1);
  expect(
    () => SessionAssembler.assemble(
      pool: onePool,
      config: TrainingConfig(
        courseId: 'x', categoryId: 'y', mode: TrainingMode.general,
        selectedContents: [single.first.contentKey],
      ),
    ),
    throwsA(predicate((e) => e.toString() == '最少选择两个哦！')),
  );
});
```

（`pool` 是该测试文件里已有的样例池；若变量名不同按文件内已有变量适配。）

- [x] **Step 3: 运行测试确认失败**

```powershell
$env:Path = "E:\flutter\bin;$env:Path"
flutter test test/practice_course_catalog_model_test.dart test/practice_logic_rounds_test.dart test/session_assembler_test.dart --concurrency=1
```

Expected: 编译失败（`LogicContent` / `logicContentsOf` / `allowSingleContent` 未定义）。

- [x] **Step 4: 实现模型与仓库解析**

`lib/content/models/practice_course.dart` 顶部（`PracticeCourse` 之前或之后）加：

```dart
/// 逻辑课子训练内容（logic.json 的 `contents[]`）：单选后只练 [roundKeys]。
class LogicContent {
  const LogicContent({
    required this.id,
    required this.label,
    required this.roundKeys,
  });

  final String id;
  final String label;
  final List<String> roundKeys;

  factory LogicContent.fromJson(Map<String, dynamic> json) => LogicContent(
        id: json['id']?.toString() ?? '',
        label: json['label']?.toString() ?? '',
        roundKeys: (json['roundKeys'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList(),
      );
}
```

`CourseCatalog` 加字段 `this.logicContents = const {}`、`final Map<String, List<LogicContent>> logicContents;`、`List<LogicContent> logicContentsOf(String courseId) => logicContents[courseId] ?? const [];`。

`lib/content/course_catalog_repository.dart`：`load()` 内 `final logicContents = <String, List<LogicContent>>{};`；遍历 `entry` 时：

```dart
final contents = <LogicContent>[];
for (final raw in (entry['contents'] as List<dynamic>? ?? const [])) {
  if (raw is! Map<String, dynamic>) continue;
  final c = LogicContent.fromJson(raw);
  if (c.id.isEmpty || c.label.isEmpty) continue;
  contents.add(c);
}
if (contents.isNotEmpty) logicContents[courseId] = contents;
```

`return CourseCatalog(..., logicContents: logicContents)`。

- [x] **Step 5: 实现过滤助手与 `allowSingleContent`**

`lib/features/practice/practice_logic_rounds.dart`：

```dart
List<TrainingRound> logicRoundsForContent(
  List<TrainingRound> rounds,
  LogicContent content,
) {
  final keys = content.roundKeys.toSet();
  return [for (final r in rounds) if (keys.contains(r.contentKey)) r];
}

LogicContent? logicContentById(List<LogicContent> contents, String? id) {
  if (id == null) return null;
  for (final c in contents) {
    if (c.id == id) return c;
  }
  return null;
}
```

`logicTrainingConfig` 增 `allowSingleContent: true`。

`lib/features/training/engine/session_assembler.dart`：`TrainingConfig` 加 `this.allowSingleContent = false`、`final bool allowSingleContent;`，`copyWith` 保留；`_generalRounds` 判断改为：

```dart
if (config.selectedContents.length < (config.allowSingleContent ? 1 : 2)) {
  throw const SessionConfigException('最少选择两个哦！');
}
```

导入 `LogicContent` 到 `practice_logic_rounds.dart`（`../../content/models/practice_course.dart`）。

- [x] **Step 6: 运行测试确认通过**

```powershell
$env:Path = "E:\flutter\bin;$env:Path"
flutter analyze
flutter test test/practice_course_catalog_model_test.dart test/practice_course_catalog_test.dart test/practice_logic_rounds_test.dart test/session_assembler_test.dart --concurrency=1
```

Expected: 0 issue、全绿。

- [x] **Step 7: Commit**

```powershell
git add lib/content/models/practice_course.dart lib/content/course_catalog_repository.dart lib/features/practice/practice_logic_rounds.dart lib/features/training/engine/session_assembler.dart test/practice_course_catalog_model_test.dart test/practice_course_catalog_test.dart test/practice_logic_rounds_test.dart test/session_assembler_test.dart
git commit -m "feat(practice): 逻辑课子内容模型解析与单题会话放行"
```

---

### Task 3: `LogicSelectScreen` 选择页 + `PracticeSelectScreen` 领域 2 委托 + 路由 `content` 预选

**Files:**
- Create: `lib/features/practice/practice_logic_select_screen.dart`
- Modify: `lib/features/practice/practice_select_screen.dart`
- Modify: `lib/app/router.dart`
- Test: `test/practice_logic_select_test.dart`（新）

**Interfaces:**
- Consumes：`LogicContent`、`CourseCatalog.logicContentsOf`、`LogicTemplate`、`AppToast`。
- Produces：`LogicSelectScreen({super.key, required String courseId, String? initialContentId})`；页面 Keys：`logic-select-back`、`logic-content-<id>`、`logic-content-check-<id>`、`logic-start`；`PracticeSelectScreen(initialContentId: ...)`；路由 `/practice/:domainId/:categoryId` 的 `content` 查询参数传给 `PracticeSelectScreen.initialContentId`。

- [x] **Step 1: 写失败 widget 测试 `test/practice_logic_select_test.dart`**

测试容器参照 `test/practice_select_test.dart` 的 `_pump`（SharedPreferences mock、prefs、FakeWordBankRepository、FixedCourseCatalogRepository、SilentAudioService、`appRouter.go(location)`）。

在文件内构造含 `contents` 的 fake 目录：

```dart
CourseCatalog _logicCatalogWithContents() {
  final rounds = [
    for (var i = 1; i <= 8; i++)
      TrainingRound.fromJson({
        'templateKey': 'logicChoice',
        'contentKey': '20119-0$i',
        'questionString': '它在哪里？',
        'questionCards': [
          {'label': '苹果', 'url': 'assets/content/cards/fruit_0.png', 'isCorrect': true},
          {'label': '香蕉', 'url': 'assets/content/cards/fruit_1.png'},
        ],
      }),
  ];
  return CourseCatalog(
    coursesByDomain: const {
      2: [
        PracticeCourse(
          courseId: '20119', domainId: 2, name: '方位',
          icon: 'assets/content/cards/fruit_0.png', wordIds: [],
          template: 'logicChoice',
        ),
      ],
    },
    words: const {},
    logicRounds: {'20119': rounds},
    logicContents: const {
      '20119': [
        LogicContent(id: '20119-c1', label: '前后', roundKeys: ['20119-01', '20119-02']),
        LogicContent(id: '20119-c2', label: '左右', roundKeys: ['20119-03', '20119-04']),
        LogicContent(id: '20119-c3', label: '上下', roundKeys: ['20119-05', '20119-06']),
        LogicContent(id: '20119-c4', label: '里外', roundKeys: ['20119-07', '20119-08']),
        LogicContent(id: '20119-c5', label: '单题', roundKeys: ['20119-08']),
      ],
    },
  );
}
```

用例：
1. `进入选择页：标题 + 4 个胶囊 + 默认无选中`：`/practice/2/20119` → `find.text('请选择训练内容')` 1、`find.text('前后')` 等 4 个 label、`find.byKey(ValueKey('logic-content-check-20119-c1'))` 无。
2. `单选：点前后再点左右只保留左右`：tap `logic-content-20119-c1` → check c1 有、c2 无；tap `logic-content-20119-c2` → check c1 无、c2 有。
3. `未选点开始 toast 最少选择 1 个哦！且不跳转`：tap `logic-start` → pump → `find.text('最少选择 1 个哦！')` 1；router uri.path 仍 `/practice/2/20119`。
4. `选中后开始进入会话路由并带 content`：tap c1 → tap `logic-start` → pumpAndSettle → uri.path `/practice/2/20119/session`、uri.queryParameters['content'] == '20119-c1'。
5. `?content=20119-c2 进入时预选左右`：`/practice/2/20119?content=20119-c2` → check c2 有、c1 无。
6. `返回按钮回练习首页领域 2`：`/practice/2/20119` 点 `logic-select-back` → uri.path `/practice`、domain=2（无可 pop 时）。

- [x] **Step 2: 运行确认失败**

```powershell
$env:Path = "E:\flutter\bin;$env:Path"
flutter test test/practice_logic_select_test.dart --concurrency=1
```

Expected: 失败（`LogicSelectScreen` 不存在 / 选择页未渲染）。

- [x] **Step 3: 实现 `LogicSelectScreen`**

`lib/features/practice/practice_logic_select_screen.dart`（新建，ConsumerStatefulWidget）：

- `initState`：`_selectedId = widget.initialContentId;`
- `build`：`ref.watch(courseCatalogProvider)`：
  - loading → `Scaffold(backgroundColor: _bg, body: Center(CircularProgressIndicator()))`。
  - error → `Scaffold(... Center(Column(Text('加载失败：$error'), OutlinedButton('重试' → invalidate courseCatalogProvider))))`。
  - data：`catalog.findCourse(2, widget.courseId)`；若 `course == null || course.template.isEmpty || LogicTemplate.byId(course.template) == null || catalog.logicRoundsOf(courseId).isEmpty || contents.isEmpty` → post-frame `context.go('/practice/2/${widget.courseId}/session')` 返回 `SizedBox.shrink()`；`contents = [for (final c in catalog.logicContentsOf(id)) if (c.roundKeys.any(roundKeys.contains)) c]`（若非空）。
  - 渲染：`Scaffold(backgroundColor: Color(0xFFAEE5FE), body: SafeArea(child: Column(...)))`：
    - 顶部高 64：`Stack`：`Align(left, IconButton(key: ValueKey('logic-select-back'), icon: Icon(Icons.arrow_back, size: 34, color: Color(0xFFFFB300)), onPressed: _back))` + `Center(Text('请选择训练内容', style: TextStyle(fontSize: 30, color: Colors.black, fontWeight: FontWeight.w500)))`。
    - `Expanded(SingleChildScrollView(padding: EdgeInsets.fromLTRB(36, 16, 36, 8), child: Wrap(spacing: 14, runSpacing: 14, children: [for (final c in contents) _ContentPill(...)])))`。
    - `Padding(EdgeInsets.fromLTRB(24, 8, 24, 16), child: Align(alignment: Alignment.centerRight, child: _StartButton(key: ValueKey('logic-start'), onPressed: _start)))`。
  - `_ContentPill`：`GestureDetector`/`InkWell` `key: ValueKey('logic-content-${c.id}')` 外包 `ConstrainedBox(maxWidth: 260)`；`Container(padding: symmetric(h:22,v:12), decoration: BoxDecoration(color: Color(0xFFF76C76), borderRadius: BorderRadius.circular(26)), child: Stack(clipBehavior: Clip.none, children: [Text(c.label, maxLines: 1, overflow: ellipsis, style: white 18), if (selected) Positioned(right: -14, top: -6, child: Transform.rotate(angle: -0.25, child: Icon(Icons.check, key: ValueKey('logic-content-check-${c.id}'), color: Color(0xFF9C1B5E), size: 30)))]))`。（✓ 用 `Stack` 叠加，不挤动文字。）
  - `_start`：`if (_selectedId == null) { AppToast.show(context, '最少选择 1 个哦！'); return; }`；`context.push('/practice/2/${widget.courseId}/session?content=${Uri.encodeQueryComponent(_selectedId!)}')`。
  - `_back`：`context.canPop() ? context.pop() : context.go('/practice?domain=2')`。
  - `_StartButton`：`Material(color: Color(0xFF4FA9F5), borderRadius: BorderRadius.circular(18), child: InkWell(onTap: onPressed, child: Container(width: 150, height: 60, alignment: center, child: Text('开始', style: TextStyle(fontSize: 28, color: Colors.white, fontWeight: FontWeight.w500)))))`。

- [x] **Step 4: 改 `PracticeSelectScreen` 与 router**

- `PracticeSelectScreen` 增 `this.initialContentId` 构造参数 + `final String? initialContentId;`；`build` 中 `if (domain.usesLogic) { return LogicSelectScreen(courseId: widget.categoryId, initialContentId: widget.initialContentId); }`（替换原 `_deferGo` 两行）。
- `lib/app/router.dart`：`PracticeSelectScreen(...)` 增加 `initialContentId: state.uri.queryParameters['content']`；文件顶部注释同步（`/practice/:domainId/:categoryId  选训练内容（领域 2 有子内容的课为逻辑单选页）`）。

- [x] **Step 5: 运行测试确认通过**

```powershell
$env:Path = "E:\flutter\bin;$env:Path"
flutter analyze
flutter test test/practice_logic_select_test.dart test/practice_select_test.dart test/practice_home_test.dart --concurrency=1
```

Expected: 0 issue、全绿（既有 `practice_select_test` 的 `/practice/2/20117` 重定向仍通过——其 fake 目录无 contents）。

- [x] **Step 6: Commit**

```powershell
git add lib/features/practice/practice_logic_select_screen.dart lib/features/practice/practice_select_screen.dart lib/app/router.dart test/practice_logic_select_test.dart
git commit -m "feat(practice): 逻辑课先选训练内容页（单选胶囊+开始校验）"
```

---

### Task 4: 会话按子内容过滤 + 齿轮/换内容 + 首页分流

**Files:**
- Modify: `lib/features/practice/practice_session_screen.dart`
- Modify: `lib/features/practice/practice_home_screen.dart`
- Modify: `lib/app/router.dart`
- Test: `test/practice_logic_select_test.dart`（追加）、`test/practice_home_test.dart`（追加）

**Interfaces:**
- Consumes：`logicContentsOf`、`logicContentById`、`logicRoundsForContent`、`logicTrainingConfig(allowSingleContent)`、`PracticeScaffold(showChangeContent)`。
- Produces：`PracticeSessionScreen({..., String? logicContentId})`；`PracticeSessionScreen._backToSelect` 对带子内容课程回 `/practice/2/<id>?content=<id>`；首页 `_onLogicCourseTap` 对 `logicContentsOf(id).isNotEmpty` push `/practice/2/<id>`。

- [x] **Step 1: 追加失败测试到 `test/practice_logic_select_test.dart`**

复用 `_pump` 与 `_logicCatalogWithContents()`：
1. `选中前后进入会话：只出该组题（第 1/2 题）`：`/practice/2/20119/session?content=20119-c1` → `find.text('方位 · 选一选')` 1、`find.text('第 1/2 题')` 1；`container.read(roundEngineProvider).session!.rounds.map((r) => r.contentKey).toSet() == {'20119-01','20119-02'}`。
2. `单题子内容会话正常开始（第 1/1 题）`：`/practice/2/20119/session?content=20119-c5` → `find.text('第 1/1 题')` 1、`find.text('无法开始练习')` 无。
3. `深链无 content 重定向选择页`：`/practice/2/20119/session` → pumpAndSettle → `find.text('请选择训练内容')` 1、uri.path `/practice/2/20119`。
4. `未知 content 重定向选择页`：`/practice/2/20119/session?content=nope` → 同上。
5. `会话齿轮回选择页并保留选中`：`/practice/2/20119/session?content=20119-c2` → tap `practice-reselect` → pumpAndSettle → `find.text('请选择训练内容')` 1、`find.byKey(ValueKey('logic-content-check-20119-c2'))` 1、uri.path `/practice/2/20119`、query content `20119-c2`。
6. `结算页出现换内容，点击回选择页并保留选中`：从 c1 会话做题（tap `logic-option-苹果`，pump 900ms ×2）→ `find.text('练完啦！')`、`find.text('换内容')` 1 → tap 换内容 → pumpAndSettle → 选择页 + check c1 1。
7. `首页：有子内容的课点卡进选择页`：`/practice?domain=2` + `_logicCatalogWithContents` → tap `方位` → pumpAndSettle → `请选择训练内容` 1、uri.path `/practice/2/20119`。
8. `首页：无 contents 的直达课仍直达会话`（用 `testCourseCatalog`：tap `相同配对` → `相同配对 · 配一配`，地点 `/practice/2/20101/session`）——已有 `practice_home_test` 覆盖；若 helper 不同可仅保留第 7 条。

- [x] **Step 2: 运行确认失败**

```powershell
$env:Path = "E:\flutter\bin;$env:Path"
flutter test test/practice_logic_select_test.dart --concurrency=1
```

Expected: 新用例失败（会话用全题池显示 `第 1/4 题` 或深链未重定向等）。

- [x] **Step 3: 实现会话页过滤与齿轮/换内容**

- `router.dart`：session 路由 builder 增 `logicContentId: state.uri.queryParameters['content']`。
- `PracticeSessionScreen`：新增 `final String? logicContentId;` 构造参数（默认 null）。
- `_buildBody` 领域 2 分支（`if (isLogicDomain && (logicCourse == null || logicCourse.template.isNotEmpty))`）改：
  - `final contents = catalog.logicContentsOf(logicCourse.courseId);`
  - 若 `contents.isNotEmpty`：`final content = logicContentById(contents, widget.logicContentId); if (content == null) { _deferGo('/practice/2/${logicCourse.courseId}'); return const SizedBox.shrink(); } rounds = logicRoundsForContent(allRounds, content);`；若 `rounds.isEmpty` → `_MessageView(message: '内容准备中', onBack: _exitToHome)`。
  - 若 `contents.isEmpty`：`rounds = allRounds`（直达）。
  - `PracticeScaffold(showChangeContent: contents.isNotEmpty, onBackToSelect: _backToSelect, ...)`；`onRestart: () => _startLogicSession(logicCourse, rounds)`。
- `_backToSelect`：最前加逻辑分支：
```dart
if (PracticeDomain.byId(widget.domainId) == PracticeDomain.logic) {
  final catalog = ref.read(courseCatalogProvider).value;
  final contents = catalog?.logicContentsOf(widget.categoryId) ?? const [];
  if (contents.isNotEmpty && logicContentById(contents, widget.logicContentId) != null) {
    _sessionEngine.exitSession();
    context.go('/practice/2/${widget.categoryId}?content=${Uri.encodeQueryComponent(widget.logicContentId!)}');
    return;
  }
  _exitToHome();
  return;
}
```
（替换现有 `if (... == logic) { _exitToHome(); return; }`；单词库保留原 pop/go 逻辑。）

- [x] **Step 4: 实现首页分流**

`practice_home_screen.dart` `_onLogicCourseTap`：
```dart
final catalog = ref.read(courseCatalogProvider).value;
final count = catalog?.logicRoundsOf(course.courseId).length ?? 0;
if (count == 0) { AppToast.show(context, '内容准备中'); return; }
final hasContents = (catalog?.logicContentsOf(course.courseId).isNotEmpty ?? false);
context.push(hasContents
    ? '/practice/2/${course.courseId}'
    : '/practice/2/${course.courseId}/session');
```

- [x] **Step 5: 运行测试确认通过（含回归）**

```powershell
$env:Path = "E:\flutter\bin;$env:Path"
flutter analyze
flutter test test/practice_logic_select_test.dart test/practice_logic_session_test.dart test/practice_select_test.dart test/practice_home_test.dart test/practice_session_test.dart --concurrency=1
```

Expected: 0 issue、全绿。若既有用例受影响，按新口径更新（如 `practice_logic_select` 与 `practice_session` 的领域 2 齿轮测试用 fake 无 contents 仍保持原断言）。

- [x] **Step 6: Commit**

```powershell
git add lib/features/practice/practice_session_screen.dart lib/features/practice/practice_home_screen.dart lib/app/router.dart test/practice_logic_select_test.dart
git commit -m "feat(practice): 逻辑会话按所选子内容过滤并支持齿轮/换内容回选"
```

---

### Task 5: 文档同步与全量验证

**Files:**
- Modify: `README.md`
- Modify: `docs/superpowers/specs/2026-12-19-practice-logic-courses-design.md`（顶部加指针）

- [x] **Step 1: 更新 README**

- 第 54 行左右：领域 2 描述改为「30 门课程网格（配一配 / 选一选 / 分一分 / 排一排 / 记一记；16 门先进入『请选择训练内容』单选页，14 门点卡直达会话）」。
- 第 89 行左右：「领域 2 点课程卡直达逻辑会话（不经选内容页）」改为「领域 2 有子内容的 16 门课先进入单选『请选择训练内容』页（`logic.json` 的 `contents`），其余 14 门点卡直达逻辑会话；领域 1/3 仍走选训练内容页」。
- 第 90 行左右补一句 `CourseCatalog.logicContentsOf` + `practice_logic_rounds.dart` 的 `logicRoundsForContent` 过滤说明。
- 第 103 行左右场景图数量 `scene_fangwei_1..8.png`（8 张）改为 `scene_fangwei_1..10.png`（10 张，含左右两张）。

- [x] **Step 2: 旧规格加「部分被取代」指针**

在 `docs/superpowers/specs/2026-12-19-practice-logic-courses-design.md` 头部（状态行后）追加一行：

`> 部分被取代（2026-12-20）：领域 2「不做选内容页/点卡直达」「20108 三种规律」「20119 八个场景」口径由 \`docs/superpowers/specs/2026-12-20-practice-logic-select-content-design.md\` 取代；题型模板/判定/无记录约定仍有效。`

- [x] **Step 3: 全量验证**

```powershell
$env:Path = "E:\flutter\bin;$env:Path"
flutter analyze
flutter test --concurrency=1
flutter build apk --debug
```

Expected：`flutter analyze` No issues found；`flutter test` 全绿；`flutter build apk --debug` 成功。记录测试总数与 APK 产物路径/大小。

- [x] **Step 4: Commit**

```powershell
git add README.md docs/superpowers/specs/2026-12-19-practice-logic-courses-design.md
git commit -m "docs: 同步逻辑课先选训练内容的练习口径"
```

---

## Self-Review

- **Spec coverage**：§4 数据模型/§4.3 工具链 → Task 1、Task 2；§5 16 门子内容 → Task 1；§6.1 选择页 → Task 3；§6.2 路由与首页 → Task 3/4；§6.3 会话过滤与单题放行 → Task 2/4；§6.4 边界表 → Task 3/4 测试；§7 文件清单 → 各任务；§8 测试计划 → Task 2/3/4；§9 验收 → Task 5 全量验证 + 测试。
- **Type consistency**：`LogicContent.id/label/roundKeys`、`logicContentsOf`、`logicContentById`、`logicRoundsForContent`、`TrainingConfig.allowSingleContent` 全程同名；`logicContentId` 参数在 router/session 一致。
- **Review Focus 覆盖**：单题子内容（Task 2、Task 4 用例 2）；深链无/非法 content（Task 4 用例 3/4）；单选（Task 3 用例 2）；齿轮/换内容回选（Task 4 用例 5/6）；首页分流（Task 4 用例 7 + 既有回归）；词库 <2 仍抛（Task 2 session_assembler 用例）。
