# ai4asd 每日训练助手 · 第 3 步「看见进步」设计规格

- 日期：2026-12-13
- 状态：已评审（设计对话确认）
- 上游规格：`docs/superpowers/specs/2026-12-12-ai4asd-daily-coach-design.md` §9、§14
- 前置：第 1 步、第 2 步已完成并人工验收通过

## 1. 目标与范围

第 3 步要让家长「看得出进步」：一屏看到本周三个数、两条趋势、每个词的状态，以及每 4 周可对比的六维评估。

**本期交付：**

1. 进步页 `/progress`：概览 + 词表两个 Tab；
2. 规则版周报：实时生成一段人话总结，不存档；
3. 强化物饱和提示：连续使用 / 连续跳过两条规则；
4. 真实六维题库（24 题）+ 评估结果持久化 + 首次/本次雷达对比 + 每 4 周复评提醒；
5. 记录一键导出（含评估历史）；
6. 顺带修复引导期「已会」被 `completeOnboarding` 覆盖的问题（与掌握数据同源）。

**本期不做：**

- tier 1/3 词库内容与自动定档；
- 周报历史存档；
- ASR、`ReportWriter` 接大模型、拍照生成词卡；
- 与第 3 步无关的重构（记录导出以外的云同步、账号、多孩子等仍为非目标）。

## 2. 与上游规格的取舍

| 上游要求 | 本规格落地 | 理由 |
|---|---|---|
| §9.4「评估结果写入 `ChildState.tier`，家长可改」 | **只展示建议档位，不写入** | 当前 67 个词全部 `tier=2`，排课按 `w.tier == child.tier` 过滤；写入 1/3 会让当天认一认词池为空。等 tier 1/3 词库就绪后再启用。 |
| §9.2「启动时加载近 90 天用于聚合」 | 启动加载不变；**进步页按需加载全部记录** | 掌握状态迁移需要完整历史，否则「很久以前已掌握」的词可能被误算成本周新掌握。个人数据量小，按需全量加载可接受。 |
| §9.2「记录可一键导出为单个 JSON」 | **纳入本期** | 解决 step1/step2 计划中「非目标/延后」的矛盾；导出为合并 JSON 并调系统分享。 |
| §9.3「每周一段人话总结」 | 实时生成、不存档 | 个人自用场景无需回看历史周报；实时生成不会过期。 |
| §5.2 饱和提示（同一强化物连续 3 天使用） | 本期做 | step1 计划明确「饱和提示随第 3 步」。 |
| §10.3 连续跳过 ≥3 天提示更换强化物 | 本期做，新增跳过日记录 | 现有跳过只写当日 prefs，跨天即丢；需要 `mand.skipDays`。 |

## 3. 数据口径

### 3.1 统计窗口

- **本周**：今天往前 7 个自然日（含今天），即 `[today-6, today]`。采用滚动窗口而不是周一到周日，避免周一早上「本周」为空。
- **近 30 天**：`[today-29, today]`。
- 日期一律用本地日期字符串 `YYYY-MM-DD`，复用 `lib/core/plan/day_utils.dart` 的 `shiftDay`。

### 3.2 三个本周数字

| 指标 | 定义 |
|---|---|
| 新掌握词数 | 某词在「窗口开始前一天」结束时不是 `mastered`，在「今天」结束时是 `mastered`。引导期勾选的「已会」在窗口开始时即视为已掌握，不计入新增。 |
| 主动表达次数 | `taskType == 'mand'` 且 `promptLevel == P` 的事件数。 |
| 完成天数 | 窗口内 `DayCompletion.isComplete == true` 的天数（`done >= min(2, total)`，复用现有定义）。 |

词状态一律用 `MasteryEvaluator.evaluateAll(words, events, seeded)` 推导；统计使用「当前未停用词库」（`applyDisabled`），停用词不参与以上指标。所有统计只使用 `day <= today` 的事件，防止异常时钟写入的未来日期污染结果。

### 3.3 两条曲线

1. **主动说出率（近 30 天）**
   - 每天取 `mand` 事件 `P 数 / 总 mand 数`，取值 0~1。
   - 当天没有 mand 事件（未做或整任务跳过）→ 该日**不产生点**，不做补 0；折线连接相邻有效点。
   - 有效点少于 2 个时，图表显示「数据还不够」占位文案，不画线。

2. **累计掌握词数（近 30 天）**
   - 对 30 天中的每一天，用「该日及以前」的 `say` 事件推导全部未停用词的状态，统计 `mastered` 数量。
   - 没有训练记录的日子沿用前一天的数量，曲线连续。

### 3.4 卡住词

满足以下全部条件：

- 当前状态为 `learning`；
- 该词至少有 3 条 `say` 事件（只计 `day <= today`）；
- 最近 3 条 `say` 事件全部是 `E` 或 `F`。

用于词表「卡住」徽标与周报提醒，不影响掌握判定。

### 3.5 周报模板

`ReportWriter` 接口 + 本期实现 `RuleBasedReportWriter`（固定模板、可测）。接口签名面向未来大模型实现保留。

生成规则（按顺序拼接，最多 4 句；前一周对比并入主动表达句，不单独成句）：

1. 窗口内没有任何记录：
   > 这周还没有训练记录，先完成一次今日计划吧。
2. 有记录时，第一句固定：
   > 这周完成 {days} 天训练，新掌握 {newCount} 个词。
3. `newCount > 0`：
   > 进步最快的是{类别名}，{词1}、{词2}已不用提示。
   - 类别取「窗口内新掌握词最多的类别」；并列时按词库类别顺序取先出现者。
   - 词最多列 2 个；只有 1 个时只列 1 个。
4. `newCount == 0`：
   > 这周还没有新掌握的词，继续在{最活跃类别}上多练。
   - 最活跃类别 = 窗口内 `say` + `instruction` 事件目标词所属类别中事件数最多者；并列或没有事件时取词库第一个类别。
5. 存在卡住词时追加：
   > 「{卡住词1}」「{卡住词2}」仍依赖提示，建议先示范一次再等待。
   - 最多列 2 个，按最近一次非 P 记录从新到旧排序；只有 1 个时只列 1 个。
6. 窗口内 mand 总数 > 0 时追加：
   > 主动表达 {pCount} 次，主动说出率 {rate}%{，比前一周{高|低} {delta} 个百分点}。
   - `delta` 取整数；前一周无 mand 事件时省略花括号部分。

句与句之间用一个空格连接。所有数字取整（比率四舍五入到整数百分比）。

## 4. 强化物饱和提示

两条规则，均基于最近 3 个自然日（即今天、昨天、前天）：

1. **连续使用**：同一强化物在 3 天里每天至少有一条 `mand` 事件以它为 `targetId` → 提示「「{名称}」已连续 3 天使用，换一个试试」。
2. **连续跳过**：3 天每天都跳过提要求 → 提示「提要求已连续跳过 3 天，换个强化物或先准备实物」。

展示优先级：连续跳过 > 连续使用；同一天最多显示一条饱和提示。

**新增跳过日记录：**

- 新 prefs 键 `mand.skipDays`，内容为日期字符串 JSON 数组，只保留近 30 天。
- `skipMand()` 追加今天；「重置今日计划」的 `_clearTodayProgress` 从列表中移除今天。
- 该键只服务饱和判断，不进入 `PracticeEvent`，不改变现有 `skipped` 语义（`PracticeEvent` 注释明确「提要求整任务跳过不写事件」）。

## 5. 评估模块

### 5.1 题库结构

- 六维：数与量、语言理解、语义认知、社交沟通、常识认知、精细动作。
- 每维 4 题，共 **24 题**；**全年龄共用同一套**，保证复评分数严格可比。
- 年龄段只作为结果元数据保存与展示，不影响题目选择。
- 每题固定 P/E/F 三档，题干与评分指导见附录 A。
- 题目在 `lib/features/eval/eval_questions.dart` 中以 `const` 列表维护，不引入资源加载。

```dart
enum EvalDimension { quantity, language, semantic, social, general, fineMotor }

class EvalQuestion {
  final String id;          // q_num_1 ...
  final EvalDimension dimension;
  final String stem;        // 家长照着做的题干
  final String guidance;    // P 的通过标准
}
```

### 5.2 评分

- P = 1.0，E = 0.6，F = 0.3。
- 每维得分 = 该维 4 题得分的算术平均，取值 0~1。
- 六维均值用于建议档位：
  - `< 0.45` → 建议档位 1
  - `[0.45, 0.75)` → 建议档位 2
  - `>= 0.75` → 建议档位 3
- 建议档位**只展示，不写入 `settings.tier`**；结果页同时显示「当前词库仅含档位 2，建议仅供参考」。

### 5.3 存储

```dart
class EvalResult {
  final String ts;          // ISO8601
  final String day;         // YYYY-MM-DD
  final String ageBand;     // 选择的年龄段文案
  final List<double> values; // 6 维，顺序同 EvalDimension
  final Map<String, String> answers; // qid -> P/E/F
  final int version;        // 1
}
```

- `EvalStore` 接口：`loadAll()`、`append(result)`。
- `JsonEvalStore`：`<documents>/evals.json`，内容为结果数组。
- 损坏处理：解析失败 → 重命名为 `evals.json.bad` 保留现场，按空历史启动（与记录文件 `.bad` 策略一致）。
- 首次 = 历史按 `ts` 升序的第一个；本次 = 最后一个。历史多于 2 条时仍只对比首次与本次。

### 5.4 复评提醒

- 有评估历史且 `today - 最近一次.day >= 28 天` → 今日页显示「该复评了」轻提示，点击进 `/eval`；评估页顶部同时显示横幅。
- 关闭状态按天记忆：prefs 键 `hints.reevalDismissed` 存关闭日期；当天关闭后不再出现，次日条件仍在则重新出现。
- 无评估历史时不显示复评提示；首次评估入口仍在课程库页（现有入口不动）。

## 6. 页面与交互

### 6.1 进步页 `/progress`

- AppBar 标题「进步」，右上角导出图标；底部 `TabBar`：概览 / 词表。
- **概览 Tab**（纵向滚动）：
  1. 周报卡：`RuleBasedReportWriter` 输出的一段话；
  2. 三个数字块：新掌握 / 主动表达 / 完成天数；
  3. 主动说出率折线（近 30 天）；
  4. 累计掌握词数折线（近 30 天）；
  5. 评估复评到期横幅（如到期）。
- **词表 Tab**：
  - 顶部筛选条：全部 / 未学 / 学习中 / 已掌握；
  - 按类别分组，每词一行：词名 + 状态标签 + 「卡住」徽标（如满足 §3.4）+ 「已停用」灰标（如停用）；
  - 状态颜色：未学灰、学习中橙、已掌握绿；停用词整行置灰。
- **折线图规格**：`LineChart` 接受 `List<LineSeries>`（名称、颜色、`List<double?>` 点）；x 轴为日期，标首/中/末三个 `MM-DD`；y 轴 0~1（比率）或 0~自动上限（计数）；无点或仅 1 个点时显示占位文案；不引图表库。
- 空状态：没有记录时数字为 0，图表显示占位文案，周报显示 §3.5 第 1 句；词表仍展示全部词及其当前状态。
- 入口：今日页 AppBar 增加「进步」图标；今日完成页增加「看进步」按钮。

### 6.2 今日页轻提示

位置：三张任务卡上方的细条（同一时间最多两条：复评到期、饱和提示）。

- 复评到期：见 §5.4。
- 饱和提示：见 §4；关闭状态存 `hints.saturationDismissed`（日期字符串）。
- 每条提示右侧有关闭按钮；关闭只影响当天。
- 提示不影响任务卡点击与完成判定。

### 6.3 评估页改造

**无历史（首次）：**

1. 选年龄段（若孩子档案已有年龄段，则预选）；
2. 24 题逐题作答：显示维度名、第 n/24、题干、评分指导、P/E/F 选项；上一题 / 下一题；
3. 结果页：单系列雷达 + 建议档位文案 + 「返回修改」「保存并完成」；
4. 「保存并完成」才写入 `EvalStore` 并返回上一页；「返回修改」不落盘。

**有历史（复评）：**

1. 进入即显示首次/本次对比：双系列雷达（首次蓝 `#63B8FF` / 本次橙 `#FFB74D`）+ 图例 + 两个评估日期 + 建议档位；若历史只有 1 条，显示单系列 + 「4 周后再来看对比」；
2. 「重新评估」按钮 → 年龄段选择（预选上次年龄段）→ 24 题 → 结果页同样显示首次 vs 本次；
3. 「保存并完成」追加一条历史后返回；
4. 顶部横幅：距上次评估 ≥28 天时显示「距上次评估已 N 天，建议复评」。

## 7. 记录导出

- `RecordStore` 增加 `loadAll()`：
  - 接口提供默认实现：`loadRange(fromDay: '0000-01-01', toDay: '9999-12-31')`；
  - `JsonRecordStore` 直接复用该默认实现。
- 纯函数 `buildExportJson({records, evaluations, exportedAt})` 输出：

```json
{
  "app": "ai4asd",
  "version": 1,
  "exportedAt": "2026-12-13T21:30:00.000",
  "records": [ ...PracticeEvent.toJson()... ],
  "evaluations": [ ...EvalResult... ]
}
```

- 记录按 `ts` 升序；评估按 `ts` 升序。
- 文件名：`ai4asd-export-YYYY-MM-DD.json`，写入 `getTemporaryDirectory()`，UTF-8。
- 分享：新增 `share_plus` 依赖；分享动作包在 `FileSharer` 接口后（`SharePlusFileSharer` 实现），测试注入假实现。
- 导出入口：进步页 AppBar 图标；无记录且无评估时禁用并 toast「还没有可导出的内容」。
- 失败：toast 报错，清理临时文件，不弹分享面板。

## 8. 数据流与错误处理

- `progressProvider`（`FutureProvider`）按需加载：
  - 词库（`wordBankProvider`）+ 停用/已会 prefs；
  - 全部记录（`RecordStore.loadAll()`）；
  - 完成度（prefs `today.completions`；现有私有读取逻辑抽成公开 provider/读取方法）；
  - 评估历史（`EvalStore.loadAll()`）；
  - 当前日期（`nowProvider`，测试可注入）。
- `todayHintsProvider` 只加载近 7 天记录（`loadRange`）+ 评估历史 + 关闭状态，不触发全量记录加载。
- 计算全部在纯函数 `ProgressAggregator` 中完成，UI 只渲染。
- 加载失败：页面显示错误文案 + 重试；记录文件损坏仍由 `JsonRecordStore` 隔离，不阻塞。
- 评估文件损坏：`JsonEvalStore` 隔离 `.bad` 后按空历史启动。
- 提示关闭按天存储；跨天自然失效。
- 导出时若临时文件写入失败，按 §7 处理。

## 9. 顺带修复：引导期「已会」覆盖

现状：引导期仍可从今日页 AppBar 进设置 → 词库管理标记「已会」，写入 `seedMasteredWords`；随后点「开始今天的训练」时，`completeOnboarding(_selected)` 用勾选页集合整体覆盖该键，导致词库管理里的标记丢失。

修复：

- `completeOnboarding` 读取 prefs 中已有 `seedMasteredWords`，与 `seededWordIds` 求并集；
- 用并集计算掌握状态、写回 prefs；
- 不改变勾选页的行为与文案；
- 增加单测：预置一个已会词，再以另一集合完成引导，断言两者都在结果中。

## 10. 变更清单

**新增：**

| 文件 | 职责 |
|---|---|
| `lib/core/progress/progress_models.dart` | `WeeklySummary`、`DailyPoint`、`WeeklyReportInput` 等值对象 |
| `lib/core/progress/progress_aggregator.dart` | 周统计、两条曲线、卡住词（纯函数） |
| `lib/core/progress/weekly_report.dart` | `ReportWriter` 接口 + `RuleBasedReportWriter` |
| `lib/core/record/export_builder.dart` | `buildExportJson` 纯函数 |
| `lib/core/record/file_sharer.dart` | `FileSharer` 接口 + `SharePlusFileSharer` |
| `lib/core/record/reinforcer_saturation.dart` | 两条饱和规则（纯函数） |
| `lib/core/eval/eval_models.dart` | `EvalDimension`、`EvalResult`、评分与档位建议 |
| `lib/core/eval/eval_store.dart` | `EvalStore` 接口 + provider |
| `lib/core/eval/json_eval_store.dart` | `evals.json` 本地实现 + `.bad` 隔离 |
| `lib/core/ui/line_chart.dart` | 自绘折线图（无新图表依赖） |
| `lib/features/eval/eval_questions.dart` | 24 题题库 |
| `lib/features/progress/progress_screen.dart` | 进步页（两个 Tab） |
| `lib/features/progress/progress_controller.dart` | 加载与聚合 provider |
| `lib/features/today/hint_banner.dart` | 今日页轻提示组件 |
| `lib/features/today/today_hints.dart` | 复评到期 + 饱和提示计算与关闭状态 |

**修改：**

| 文件 | 改动 |
|---|---|
| `lib/core/record/record_store.dart` | 增加 `loadAll()` 默认实现 |
| `lib/core/storage/storage_keys.dart` | 增加 `mand.skipDays`、`hints.reevalDismissed`、`hints.saturationDismissed` |
| `lib/features/eval/eval_screen.dart` | 重写为真实题库 + 历史对比 + 保存 |
| `lib/features/today/today_screen.dart` | 顶部提示 + AppBar 进步入口 |
| `lib/features/today/today_complete_view.dart` | 「看进步」按钮 |
| `lib/features/today/today_controller.dart` | 跳过日记录；`completeOnboarding` 并集修复 |
| `lib/app/router.dart` | 新增 `/progress` |
| `lib/main.dart` | 注入 `EvalStore`、`FileSharer` |
| `pubspec.yaml` | 新增 `share_plus` |

## 11. 测试策略

**纯函数单测：**

- `progress_aggregator_test.dart`
  - 三个本周数字；窗口边界（第 7 天计入、第 8 天不计）；
  - 新掌握迁移（周初已掌握不计新增、周中两次 P 计新增、引导期已会不计新增）；
  - 主动说出率：无 mand 日期不补点、P/E/F 混合；
  - 累计掌握曲线：空白日沿用前值；
  - 卡住词：最近 3 次 E/F、混合 P 不算、少于 3 条不算。
- `weekly_report_test.dart`：四类模板、并列类别、卡住词排序、前一周对比、空记录。
- `reinforcer_saturation_test.dart`：连续 3 天使用、断一天不算、连续跳过、重置移除当天、优先级。
- `eval_models_test.dart`：评分平均、档位阈值边界、答案序列化。
- `eval_store_test.dart`：追加/读取/排序、损坏文件隔离。
- `export_builder_test.dart`：合并格式、排序、空数据。
- `onboarding_merge_test.dart`：引导期已会并集。

**Widget 测试：**

- 进步页：两个 Tab、空状态、三个数字、词表筛选与状态徽标；
- 今日页：复评提示出现/关闭、饱和提示出现/关闭、不影响任务卡；
- 评估页：首次流程、24 题作答、保存后历史增加、复评双系列与日期；
- 导出：点击调用假 `FileSharer`，无记录且无评估时禁用。

**验收命令：**

```bash
flutter analyze
flutter test
flutter build apk --debug
```

**人工验收：**

1. 构造一周记录，核对三个数字与两条曲线；
2. 词表状态与「卡住」徽标符合预期；
3. 今日页两种提示按条件出现，关闭后当天不再出现；
4. 完成一次评估并保存，再模拟 28 天后进入，看到复评提示与双系列对比；
5. 点击导出，系统分享面板出现，JSON 内容包含记录与评估；
6. 引导期在词库管理勾「已会」→ 返回完成引导 → 该词仍是已掌握。

## 12. 验收标准

- 所有新增/修改均有测试覆盖，`flutter test` 全绿；
- `flutter analyze` 无问题；
- debug APK 构建成功；
- 进步页在空数据、单日数据、多日数据三种情况下都不崩溃且文案正确；
- 评估首次/复评流程完整，保存后重进能看到对比；
- 导出文件可被 JSON 解析，记录数与实际一致；
- 不引入 tier 1/3 内容，不改变每日三件事的节奏。

## 附录 A：六维评估题库（24 题）

> P = 无提示独立完成；E = 手势/辅助提示后完成；F = 示范后完成或未完成。每题家长按孩子实际表现选一档。

### 数与量

| ID | 题干 | P 的通过标准 |
|---|---|---|
| q_num_1 | 在桌上放 5 块积木，对孩子说「给我 3 块积木」。 | 无提示拿对 3 块。 |
| q_num_2 | 把 5 块积木排成一排，让孩子一边用手指点一边数，最后说出总数。 | 手口一致点数并说对总数。 |
| q_num_3 | 左右两堆放积木（3 块 vs 5 块），问孩子「哪边多？」。 | 无提示指对多的一边。 |
| q_num_4 | 出示数字卡 1、3、5、7、9，让孩子说出数字。 | 无提示说对 3 个以上。 |

### 语言理解

| ID | 题干 | P 的通过标准 |
|---|---|---|
| q_lang_1 | 准备杯子、球、勺子，对孩子说「把杯子给我」「把球放桌上」「拿勺子」中的 3 条指令。 | 无提示完成至少 2 条。 |
| q_lang_2 | 对孩子说「先拿苹果，再放到桌上」（连续两步指令）。 | 无提示按顺序完成两步。 |
| q_lang_3 | 摆出苹果、香蕉、汽车、杯子 4 张图卡，逐一问「这是哪个？」。 | 无提示说对 3 个以上。 |
| q_lang_4 | 把球放在桌子上面，再放到桌子下面，对孩子说「把球放到桌子下面」。 | 无提示放对。 |

### 语义认知

| ID | 题干 | P 的通过标准 |
|---|---|---|
| q_sem_1 | 准备杯子、梳子、勺子，问「哪个用来喝水？」「哪个用来梳头？」「哪个用来吃饭？」。 | 无提示配对至少 2 组。 |
| q_sem_2 | 混放 3 张水果图卡和 3 张动物图卡，让孩子把水果和动物分开。 | 无提示全部分对。 |
| q_sem_3 | 出示 3 张图卡（2 张同类 + 1 张不同类），问「哪一张不一样？」。 | 无提示指对。 |
| q_sem_4 | 准备一大一小两个球、一长一短两根棒，依次问「哪个大？」「哪个小？」「哪个长？」「哪个短？」。 | 无提示答对至少 3 问。 |

### 社交沟通

| ID | 题干 | P 的通过标准 |
|---|---|---|
| q_soc_1 | 在孩子背后 1 米处叫他的名字 3 次（每次间隔 5 秒）。 | 3 次中至少 2 次转头或看过来。 |
| q_soc_2 | 家人回家时，观察孩子是否会挥手或说「你好」。 | 自然情境下主动做。 |
| q_soc_3 | 和孩子玩滚球，你一次、他一次，观察能否轮流 3 个来回。 | 无提示完成 3 个来回。 |
| q_soc_4 | 把喜欢的零食放在看得见但拿不到的地方，观察孩子是否用手指指。 | 主动用手指指。 |

### 常识认知

| ID | 题干 | P 的通过标准 |
|---|---|---|
| q_gk_1 | 出示红、黄、蓝 3 张色卡，问「哪个是红色？」「哪个是黄色？」「哪个是蓝色？」。 | 无提示答对 3 个。 |
| q_gk_2 | 出示圆形、方形、三角形积木或图卡，问「哪个是圆形？」「哪个是方形？」「哪个是三角形？」。 | 无提示答对 3 个。 |
| q_gk_3 | 出示猫、狗、牛图卡，问「猫怎么叫？」「狗怎么叫？」「牛怎么叫？」。 | 无提示答对至少 2 个。 |
| q_gk_4 | 出示雨伞、牙刷、勺子图卡，问「哪个用来挡雨？」「哪个用来刷牙？」「哪个用来吃饭？」。 | 无提示答对至少 2 个。 |

### 精细动作

| ID | 题干 | P 的通过标准 |
|---|---|---|
| q_fm_1 | 准备 10 粒小珠子和一个瓶口较窄的瓶子，让孩子用拇指和食指捏起放入瓶中。 | 无提示放入 8 粒以上。 |
| q_fm_2 | 让孩子把 4 块积木一块一块向上叠高。 | 无提示叠起 4 块。 |
| q_fm_3 | 给孩子纸和笔，示范画一条横线，让孩子模仿画线。 | 无提示画出接近的线。 |
| q_fm_4 | 给孩子一本薄绘本，让他一页一页翻 3 页。 | 无提示翻 3 页。 |

### 选项文案

每题选项统一为：

- `P_无提示完成`
- `E_提示后完成`
- `F_示范后完成或未完成`

评分按 §5.2，不按选项文案解析。
