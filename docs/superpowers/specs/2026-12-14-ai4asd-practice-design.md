# ai4asd 补练（自由练习）改造设计规格

- 日期：2026-12-14
- 状态：已评审（设计对话确认）
- 上游规格：`docs/superpowers/specs/2026-12-12-ai4asd-daily-coach-design.md` §11.3（课程墙降为 `/library` 自由练习）、§12（160 课内容不填）
- 前置：第 1～3 步已完成；每日三项与训练引擎稳定

## 1. 背景与问题

原版主界面的 160 课课程墙目前整体挂在 `/library`，作为「自由练习」保留。现状与问题：

1. `assets/content/catalog.json` 中 160 课全部 `enabled: true`，但 `assets/content/courses/` 下只有 `10101.json` 一份内容；点开其余 159 课会显示「训练内容加载失败」。
2. 新方向的内容资产是词库：8 类 67 词，全部带图卡与词音；训练引擎已有 5 个模板（`sayWord` / `listenTap` / `tapSelect` / `dragDrop` / `sequenceTap`），其中前 4 个可直接由词库驱动。
3. 产品定位是「每日训练助手」，课程墙不再承载主线，但家长需要一个**定向补练**入口：按类别挑主题，再挑一种练法，陪孩子额外练几轮。
4. 旧课程墙还拖着一套只服务它的死代码：`features/home`、`TrainingScreen`、`SettingPanel`、`ContentRepository`、mock/remote 仓库、160 个课程图标。

**目标**：把 `/library` 改造成 `/practice` 补练入口，内容源从「160 课目录」切换为「8 类词库」，复用现有引擎与模板，不写训练记录；同时清理旧课程墙的全部死代码与资源。本规格生效后，上游 §11.3 的 `/library` 由 `/practice` 取代。

**成功标准**：

- 家长从今日计划进入补练页，两次点击内开始练习；
- 8 个类别、4 种题型均可进入并完成一轮；
- 墙上不再存在点开即报错的课程；
- 补练不写入任何训练记录，不影响今日计划与进步页；
- 旧课程墙入口、代码与资源清理干净，`flutter analyze` 无问题、全部测试通过、debug APK 可构建。

## 2. 范围

### 2.1 本期交付

1. `/practice` 类别选择页：8 类网格，显示封面、类别名、可用词数；
2. 类别下的题型弹层：认一认 / 听一听 / 找一找 / 拖一拖；
3. `/practice/:categoryId/:templateKey` 练习会话页：复用 `RoundEngine` 与现有模板，轻反馈、无记录；
4. 纯函数 `buildPracticeRounds`：词库 + 类别 + 题型 → `CourseRoundSet`；
5. `DragDropTemplate` 目标区显示目标图片（支持非阅读儿童做图图配对）；
6. 旧课程墙、目录、仓库、设置面板及相关资源的清理；
7. 新增/更新测试，保证全量回归通过。

### 2.2 本期不做

- 薄弱词推荐、按词勾选、练习历史；
- 难度选择、设置面板、教学模式/泛化模式切换；
- 补练记录、进步页统计、周报纳入补练；
- 家长门禁（补练页不加算术验证）；
- 新增词库内容、新增题型；
- 每日三项（认一认/要哪个/听指令）的任何行为变更；
- 远端内容仓库、账号、多孩子、云同步。

## 3. 术语与现状

| 术语 | 含义 |
|---|---|
| 词库 `WordBank` | `assets/content/words/*.json`，8 个 `WordCategory`，共 67 个 `Word` |
| 停用词 | `StorageKeys.wordsDisabled` 中列出的 `wordId`；统一经 `applyDisabled` 应用 |
| 训练引擎 `RoundEngine` | `lib/features/training/engine/round_engine.dart`，回合状态机与判定 |
| 回合池 `CourseRoundSet` | 引擎输入；现位于 `lib/content/content_repository.dart`，本期迁移到 `lib/content/models/course_round_set.dart` |
| 模板 | `sayWord` / `listenTap` / `tapSelect` / `dragDrop` / `sequenceTap`；补练只用前 4 个 |
| 轻反馈 `lightFeedback` | 引擎参数；答对后自动下一题，不弹「继续学习/更换内容」鼓励页 |

现有可复用能力：

- 词条字段：`wordId`、`name`、`image`、`audio`、`tier`、`disabled`；
- 所有 67 词均有图卡与词音；缺资源时 UI 占位、音频静默降级；
- `RoundEngine.start` 已支持 `settingSaved: true`（跳过设置面板）与 `lightFeedback: true`；
- `SessionAssembler` 按 `cardCount` 采样候选卡并洗牌；`answerType == region` 的拖拽回合不做裁剪。

## 4. 页面与导航

### 4.1 路由

| 路由 | 页面 | 说明 |
|---|---|---|
| `/practice` | `PracticeScreen` | 类别选择页，替换原 `/library` |
| `/practice/:categoryId/:templateKey` | `PracticeSessionScreen` | 练习会话页 |
| `/` | `TodayScreen` | 不变；右上角「课程库」图标改为「补练」，跳 `/practice` |
| `/training/:courseId` | 删除 | 旧课程墙入口一并移除 |

`templateKey` 取 `PracticeTemplate.id`：`sayWord` / `listenTap` / `tapSelect` / `dragDrop`。非法值回退到 `/practice`。

### 4.2 类别选择页

- AppBar 标题「补练」；正文顶部一行说明「选一类，陪孩子多练几轮」。
- 8 张类别卡片，顺序沿用 `assets/content/words/index.json` 的 `categoryIds`；数据来自 `wordBankProvider` + 停用词覆盖：
  - 宽屏（`maxWidth >= 900`）4 列 × 2 行；窄屏 2 列，可滚动；
  - 卡片内容：封面图、类别名、`N 个词`；
  - 封面取该类别**第一个启用词**的 `image`；没有启用词时用 `Icons.image` 占位；
  - 点击卡片 → 打开该类别题型弹层。
- 加载中：`CircularProgressIndicator`；加载失败：错误文案 + 「重试」按钮（`ref.invalidate(wordBankProvider)`）。
- 可用词数 `< 2` 的类别：卡片置灰，点击 toast「可用词不足（至少 2 个）」。

### 4.3 题型弹层

`showModalBottomSheet`，标题为类别名 + 「选一种练法」，列出 4 个 `ListTile`：

| 题型 | 标题 | 副标题 | 图标 |
|---|---|---|---|
| `sayWord` | 认一认 | 看图说词，家长按「说对 / 提示后说对 / 没说」判定 | `record_voice_over` |
| `listenTap` | 听一听 | 听词语，点对应的图片（可重播） | `hearing` |
| `tapSelect` | 找一找 | 听问句「哪个是 X？」，点对应的图片 | `search` |
| `dragDrop` | 拖一拖 | 把图片拖到对应的位置 | `open_with` |

- 每个选项显示标题、副标题、前置图标；
- 类别可用词数 `< 2` 时，4 个选项全部禁用，副标题改为「可用词不足（至少 2 个）」；
- 点击选项 → `context.push('/practice/$categoryId/${template.id}')`，关闭弹层。

### 4.4 练习会话页

- AppBar：返回按钮、标题「补练」。
- 顶部信息条：
  - 左侧：类别名 · 题型名；
  - 中间题干：`tapSelect` / `dragDrop` 显示 `round.questionString`；`listenTap` 显示「听一听，点一点」；`sayWord` 不显示（模板内已有「这是什么？」）；
  - 右侧：「第 x/N 题」。
- 正文：按 `roundTemplateRegistryProvider.byKey(round.templateKey)` 分派模板；`sayWord` 例外——由 `PracticeScaffold` 直接构造 `SayWordTemplate(onHint: ...)`，点击「给提示」时播 `round.extra['wordAudio']`；模板缺失时显示「未知题型」。
- 反馈：复用现有对勾/叉号瞬时反馈（`VerdictKind`）。
- 结算视图（`RoundPhase.sessionFinished`）：
  - 图标 + 「练完啦！」；
  - `本次 N 题`；`M == 0` 时显示「一次都没错，太棒了！」，否则「出错 M 次，继续加油！」；
  - 三个按钮：
    - **再练一次**（主按钮）：同类别同题型重新洗牌并启动；
    - **换个题型**：返回 `/practice?category=<categoryId>`，选择页首帧自动打开该类别弹层；
    - **返回类别**：返回 `/practice`。
- 中途返回：调用 `engine.exitSession()` 后 `pop`；若当前路由无法 `pop`（深链直达），回退到 `/practice`；不弹确认。
- 异常：
  - 词库加载失败 → 错误文案 + 返回；
  - 类别不存在或可用词 `< 2` → 提示「这个类别暂时没有足够的词」+ 返回按钮；
  - 引擎进入 `awaitingSetup`（理论不出现）→ 提示「无法开始练习」+ 返回。

## 5. 回合生成规则

### 5.1 入口与通用规则

新增纯函数 `lib/features/practice/practice_rounds.dart`：

```dart
CourseRoundSet buildPracticeRounds({
  required WordCategory category,   // 已应用停用词覆盖
  required PracticeTemplate template,
  required int cardCount,           // min(3, 可用词数)
  Random? rng,
});
```

- 只使用 `!word.disabled` 的词；
- 词序用 `rng` 洗牌（默认 `Random()`，测试可传固定种子）；
- 所有回合 `contentKey = 'practice'`；
- `CourseRoundSet.courseId = 'practice-<categoryId>-<template.id>'`，`categoryId = category.categoryId`；
- 可用词数 `< 2` 时返回空池（调用方在此之前已禁用入口，仍做防御）；
- `cardCount = min(3, N)`；候选卡采样与洗牌交给 `SessionAssembler`。

### 5.2 各题型回合

| 字段 | `sayWord` | `listenTap` | `tapSelect` | `dragDrop` |
|---|---|---|---|---|
| 回合数 | N（每词 1 回合） | N | N | 按 3 词分组 |
| `questionString` | `这是什么？` | 空 | `哪个是 X？` | `把图片拖到一样的位置` |
| `questionAudios` | `[AudioAssets.questionWhatIsThis]` | `[word.audio]` | `[word.audio]` | 空 |
| `questionCards` | 单张正确卡 `{label, url, isCorrect: true}` | 本类别全部启用词，正确词标 `isCorrect` | 同 `listenTap` | 本组词，全部 `isCorrect: true`，带 `url` |
| `destCards` | 空 | 空 | 空 | 本组词，全部 `isCorrect: true`，带 `url` |
| `answerType` | `stringEqual`（判定由家长 `PromptAnswer` 覆盖） | `stringEqual` | `stringEqual` | `region` |
| `answerString` | 词名 | 词名 | 词名 | 空 |
| `extra` | `wordId`、`wordAudio`（供「给提示」播示范音） | — | — | — |

### 5.3 拖拽分组

- 按 3 词一组顺序切分；
- 余数 1 时并入上一组（组大小 2～4），避免出现 1 词组；
- 示例：N=8 → 3+3+2；N=9 → 3+3+3；N=10 → 3+3+4；N=2 → 2；N=3 → 3；
- 每组一个回合，拖卡与目标卡使用同一组词，按 `label` 判定。

### 5.4 边界

- `N == 2`：`cardCount = 2`；拖拽为单组 2 词；
- 停用词在进入选择页时读取一次；从练习返回选择页后重新读取，停用变更即时生效；
- 缺图：`CardImage` 走现有占位；缺音：`AudioService` 静默降级；
- 同类别同题型重复练习时，词序与候选卡顺序重新洗牌。

### 5.5 `DragDropTemplate` 目标区修复

现状：`_DropZone` 空状态只显示购物篮图标 + 目标文字，非阅读儿童无法完成「图 → 文字」配对。

修改：

- `dest.url != null` 时，空状态显示目标图片（`CardImage`）+ 文字；`dest.url == null` 时保持现有篮子 + 文字；已放置状态不变；
- 目标区宽度改为弹性（`Expanded` + 内边距），不再固定 220，保证 4 个目标在窄屏下也能排下；
- 目标区只接受 `label` 相同的拖卡（`onWillAcceptWithDetails` 增加 `details.data.label == dest.label`），放错不吸附；避免一次放错就占满全部目标、无法纠正。

影响范围：只有 `dragDrop` 模板；`sequenceTap` / 听指令不使用该模板。

### 5.6 `ListenTapTemplate` 自动播放去重

现状：引擎在进入回合时已播放 `questionAudios`，而 `ListenTapTemplate.initState` 又主动播放一次；若补练给 `listenTap` 回合设置题干音，会连续播两遍。

修改：删除 `ListenTapTemplate` 的 `initState` 自动播放，保留「再听一遍」按钮；题干音统一由引擎播放。

影响范围：只有 `listenTap` 模板；补练是当前唯一使用者，旧课程墙已删除。

## 6. 会话与反馈

### 6.1 引擎启动参数

| 参数 | 值 |
|---|---|
| `pool` | `buildPracticeRounds(...)` 生成的 `CourseRoundSet` |
| `config.courseId` | `pool.courseId` |
| `config.categoryId` | 词库类别 id |
| `config.mode` | `TrainingMode.teachEasy` |
| `config.selectedContents` | `['practice']` |
| `config.cardCount` | `min(3, N)` |
| `settingSaved` | `true` |
| `lightFeedback` | `true` |

`teachEasy` 按 `contentKey` 过滤并保持池内顺序；洗牌已在 `buildPracticeRounds` 完成。

### 6.2 反馈与判定

- 答对：正确音 + 随机表扬 + 对勾 → 900ms 后自动下一题；表扬按题型选池：仅 `sayWord` 可抽到「说得真好！」，其余题型用通用表扬池（见 2026-12-13 step2 规格 §5.1 更正）；
- 答错：错误音 + 叉号，回合不结束；错 2 次或 8 秒无应答自动高亮正确卡；
- `sayWord`：家长 P/E/F；P/E 判对，F 跳过该词；「给提示」高亮并播该词示范音；
- `dragDrop`：目标区只接受同 `label` 拖卡，全组配齐即判定通过；引擎的 `label` 比对保留为兜底。

### 6.3 无记录保证

- 补练链路不 import `core/record/*`、不读写 `recordStoreProvider`；
- 不读写 `todayProvider`、不写 `PracticeEvent`、不触发 `DayCompletion`；
- 测试用「不注入 record store 的 ProviderScope」跑通补练流程，作为无记录的回归保护。

### 6.4 结算与退出

- **再练一次**：重新调用 `buildPracticeRounds`（新洗牌）→ `engine.start(...)`；本地 `_started` 保持 true，引擎自身重置回合与错误数；
- **换个题型**：`context.go('/practice?category=<categoryId>')`；选择页读取 query 参数，在词库数据加载完成后自动打开该类别弹层；
- **返回类别**：`context.go('/practice')`；
- 中途返回 / 系统返回 / 路由替换：`dispose` 中调用 `engine.exitSession()`，停音并清计时器。

## 7. 清理范围

### 7.1 删除的文件与目录

| 路径 | 原因 |
|---|---|
| `lib/features/home/`（`home_screen.dart`、`home_controller.dart`） | 旧课程墙 UI 与收藏 |
| `lib/features/training/training_screen.dart` | 旧课程入口、`catalogProvider`、`contentRepositoryProvider` |
| `lib/features/training/setting_panel.dart` | 旧设置面板（补练不需要） |
| `lib/features/training/widgets/training_scaffold.dart` | 由补练专用 `PracticeScaffold` 替代 |
| `lib/features/training/widgets/hint_round_overlay.dart` | 只被旧训练壳使用；补练用轻反馈，不需要鼓励弹层 |
| `lib/content/content_repository.dart` | 删除；`CourseRoundSet` 迁出 |
| `lib/content/mock/`、`lib/content/remote/` | 旧内容仓库双实现 |
| `lib/core/net/dio_factory.dart` | 只被 remote 仓库使用 |
| `lib/content/models/course_models.dart` | 160 课目录模型 |
| `assets/content/catalog.json` | 160 课目录数据 |
| `assets/content/icons/` | 160 个课程图标 |
| `assets/content/courses/10101.json` | 唯一旧课程内容 |
| `tools/gen_catalog.dart` | 只用于生成已删除的 `catalog.json` |
| `test/catalog_test.dart`、`test/setting_panel_test.dart` | 对应功能删除 |

### 7.2 模型迁移

- `CourseRoundSet` 从 `content_repository.dart` 移到 `content/models/course_round_set.dart`，字段与解析不变；
- 更新引用：`round_engine.dart`、`session_assembler.dart`、`say_screen.dart`、`instruction_screen.dart`、`round_engine_test.dart`、`session_assembler_test.dart`、`tap_select_tap_test.dart`。

### 7.3 配置与存储键

- `pubspec.yaml` 删除 `assets/content/catalog.json`、`assets/content/courses/`、`assets/content/icons/` 三条 asset，并删除只被 remote 仓库使用的 `dio` 依赖；
- `main.dart` 删除 `ContentRepository` / `MockContentRepository` 的 import 与 override；
- `training_mode.dart` 删除只服务旧设置面板/旧训练入口的 `TrainingModeX` 扩展，保留 `TrainingMode` 枚举；
- `StorageKeys` 删除不再使用的 `favorites` 与 `progress.*` 键族（含 `progressSceneGrade`），同步更新文件头注释；保留 `wordsDisabled`、`seedMasteredWords` 及其余键；
- `README.md` 的「架构速览」与「业务内容接入」章节改为词库/补练口径，删除课程墙、`ContentRepository`、`gen_catalog`、160 图标相关描述。

### 7.4 测试更新

- `parent_auth_sheet_test.dart`：删除 `MockContentRepository` / `contentRepositoryProvider` override 与 import；
- `today_flow_test.dart`、`widget_test.dart`：同上；
- `session_assembler_test.dart`：删除 `MockCourseData` / `MockRoundFactory` 依赖；用本地测试夹具（`TrainingRound` 或原始 map + `TrainingRound.fromJson`）构造 6 词回合池，保留现有三档出题策略与拖拽不裁剪的断言；导入新模型路径；
- 其余引用 `CourseRoundSet` 的测试只改 import。

### 7.5 保留

- `RoundEngine`、`SessionAssembler`、`TrainingConfig`、`TrainingMode`、`TrainingSession`、`TrainingRound`、`CardInfo`、`AnswerType`；
- 5 个模板（`sequenceTap` 继续服务听指令）；
- 词库、图卡、音频、每日三项、评估、进步、导出等全部现有功能；
- `StorageKeys.wordsDisabled`、`seedMasteredWords`。

## 8. 测试计划

### 8.1 新增单元测试（`test/practice_rounds_test.dart`）

1. `sayWord`：N 回合、每回合单卡、`wordId`/`wordAudio` 正确、`questionAudio` 为通用问句音；
2. `listenTap` / `tapSelect`：N 回合、候选卡 = 全部启用词、正确卡唯一、题干音为词音、题干文案正确；
3. `dragDrop`：N=2/3/8/9/10 的分组结果分别为 2 / 3 / 3+3+2 / 3+3+3 / 3+3+4，`destCards` 带 `url`；
4. 停用词过滤：禁用后回合数与候选卡同步减少；
5. 可用词 `< 2`：返回空池；
6. 固定种子：两次调用结果一致；不同种子结果可不同；
7. `cardCount = min(3, N)`。

### 8.2 新增 Widget 测试

`test/practice_screen_test.dart`：

- 8 个类别卡片、名称与词数正确；
- 封面取首个启用词图片；无启用词显示占位；
- 点卡片打开弹层，4 个选项齐全；
- 可用词 `< 2` 时选项禁用且提示原因；
- 选项点击后导航到对应路由；
- 带 `?category=food` 进入时自动打开食物弹层。

`test/practice_session_test.dart`：

- 进入后引擎启动，渲染对应模板；
- `sayWord` 显示家长判定条；
- 完成全部回合后显示结算页与三个按钮；
- 「再练一次」重新开始且回合数不变；
- 中途返回调用 `exitSession`；
- 不注入 `recordStoreProvider` 也能完整跑通（无记录保护）。

`test/drag_drop_template_test.dart`：

- `destCards` 带 `url` 时目标区显示图片；
- 无 `url` 时保持篮子 + 文字；
- 拖错目标（label 不同）不吸附，拖卡留在池中。

### 8.3 回归

- 删除旧测试后，全量 `flutter test` 通过；
- `flutter analyze` 无问题；
- `flutter build apk --debug` 成功。

## 9. 验收标准

1. 今日计划右上角显示「补练」，点击进入 `/practice`；
2. 页面显示 8 个类别，词数与词库一致；停用词后词数减少；
3. 每个类别可打开弹层，4 种题型可进入；可用词 `< 2` 时全部禁用；
4. 4 种题型均可完成一轮；`sayWord` 的 P/E/F 判定、`listenTap` 的重播、`tapSelect` 的题干、`dragDrop` 的图图配对均正常；
5. 结算页三个按钮行为符合 §6.4；
6. 补练全程不产生训练记录，进步页数字不变；
7. 旧课程墙入口与 160 课资源不再存在，无「训练内容加载失败」路径；
8. `flutter analyze` clean、`flutter test` 全绿、debug APK 构建成功。

## 10. 风险与取舍

| 风险 | 应对 |
|---|---|
| 删除旧代码影响 `main.dart` 与多个测试 | 按 §7 清单逐项删除，先迁移 `CourseRoundSet`，再删仓库；每步跑 analyze/test |
| `TrainingScaffold` 被替换后模板分派行为变化 | 新 `PracticeScaffold` 只保留模板分派、顶部栏、瞬时反馈、结算；不引入设置面板与鼓励弹层 |
| `DragDropTemplate` 目标区改动影响其他页面 | 只有补练使用 `dragDrop`；听指令用 `sequenceTap` / `tapSelect`，不受影响 |
| 全局引擎单例：补练与每日任务同时只能有一个会话 | 进入补练前今日任务页已退出；补练 `dispose` 时 `exitSession`，与现有页面行为一致 |
| 词库停用导致类别词数不足 | 选择页实时按停用词计算；`< 2` 时禁用入口 |
| 拖拽目标区图片过大/布局溢出 | 目标区改为弹性宽度；`CardImage` 尺寸沿用现有实现；Widget 测试覆盖 2～4 个目标 |
| 删除 160 个图标后仓库体积变化 | 属预期清理；词库图卡与音频保留 |

## 11. 文件清单

### 11.1 新增

- `lib/features/practice/practice_screen.dart`（类别选择页 + 题型弹层）
- `lib/features/practice/practice_session_screen.dart`（会话页）
- `lib/features/practice/practice_scaffold.dart`（补练专用训练壳）
- `lib/features/practice/practice_rounds.dart`（纯函数回合生成）
- `lib/features/practice/practice_template.dart`（题型枚举：id/标题/说明/图标/最低词数）
- `lib/content/models/course_round_set.dart`（迁移）
- `test/practice_rounds_test.dart`
- `test/practice_screen_test.dart`
- `test/practice_session_test.dart`
- `test/drag_drop_template_test.dart`

### 11.2 修改

- `lib/app/router.dart`（路由替换）
- `lib/features/today/today_screen.dart`（图标 tooltip/跳转）
- `lib/features/training/templates/drag_drop/drag_drop_template.dart`（目标区图片 + 弹性宽度）
- `lib/features/training/templates/listen_tap/listen_tap_template.dart`（删除重复自动播放）
- `lib/features/training/engine/round_engine.dart`、`session_assembler.dart`（`CourseRoundSet` 导入）
- `lib/features/say/say_screen.dart`、`lib/features/instruction/instruction_screen.dart`（同上）
- `lib/core/storage/storage_keys.dart`（删除废弃键）
- `lib/content/models/training_mode.dart`（删除 `TrainingModeX` 扩展）
- `lib/main.dart`（删除仓库 override）
- `pubspec.yaml`（删除 asset 条目）
- `test/parent_auth_sheet_test.dart`、`today_flow_test.dart`、`widget_test.dart`、`session_assembler_test.dart`、`round_engine_test.dart`、`tap_select_tap_test.dart`（清理依赖与导入）
- `README.md`（架构速览与内容接入章节改为词库/补练口径）

### 11.3 删除

见 §7.1。
