# ai4asd 独立练习模块设计规格

- 日期：2026-12-19
- 状态：待评审
- 取代：`docs/superpowers/specs/2026-12-14-ai4asd-practice-design.md` 的 §4 页面与导航、§5 回合生成、§6 会话与反馈（其「无记录」「轻反馈」等约定保留）
- 参考：AideKids（模拟器实测）「认知训练」流程

## 1. 背景与目标

**现状**：「补练」模块（`/practice`）只是今日计划旁边的补充入口：8 类词库卡片 → 点类别弹「选一种练法」（认一认 / 听一听 / 找一找 / 拖一拖）→ 会话 → 结算；固定用「教学初 + min(3,N) 张」，引擎已有的 `TrainingMode` 三档、`selectedContents` 选内容、`cardCount` 2/3/4 张都没用上；入口只是今日页 AppBar 的一个图标。

**用户决定**（2026-12-19 brainstorming）：把「补练」升级为独立的「练习」模块，照 AideKids 认知训练的组织方式做：**7 个领域页签 + 类别卡网格 + 选训练内容 + 三档模式 + 会话内切卡片数**；现有 4 种题型按「领域 = 练法」挂到 4 个领域页签下；入口仍在今日页（AppBar 图标 + 今日完成页按钮）。

**目标**：

- 练习首页是独立模块首页：底部 7 个领域页签（顺序照 AideKids：认知训练 / 逻辑思维 / 表达性语言 / 社交语言 / 数学思维 / 听觉训练 / 精细动作），每页左侧竖排「编号圆 + 领域名」，右侧两行类别卡网格；
- 现有 4 种练法按领域挂载：认知训练=找一找、逻辑思维=拖一拖、表达性语言=认一认、听觉训练=听一听；其余 3 个领域页签保留，显示空态「内容准备中」；
- 点类别 →「请选择训练内容」：词卡多选 + 三档模式 + 全选 / 取消全选 / 开始，按 AideKids 的联动与校验；
- 会话页按 AideKids：顶栏「泛化：<题干> 第 x/N 题」/「教学：…」、右上 2张/3张/4张 切换候选卡数（从下一题生效）、齿轮回选词页；
- 教学(初) 每回合先展示示范卡（正确卡大图）再出题；教学(高) 直接出题；
- 练习全程仍不写训练记录、不影响今日计划与进步页。

**成功标准**：

- 今日页右上角图标（tooltip「练习」）与今日完成页「去练习看看」进入练习首页；
- 7 个领域页签可切换；4 个有内容的页签展示 8 类词库类别卡，3 个空领域展示空态；
- 4 个领域各自进入对应练法会话；选词 / 模式 / 卡片数 / 示范卡 / 结算三按钮符合本规格；
- 不写任何训练记录；`flutter analyze` clean、全部测试通过、debug APK 可构建。

## 2. 范围

### 2.1 本期交付

1. 练习首页 `PracticeHomeScreen`：7 领域底部页签 + 竖排领域标 + 类别卡网格（沿用现有卡片与响应式布局）+ 空领域占位；
2. 领域 → 练法映射（4 个有内容）+ 空领域（3 个）；
3. 选训练内容页 `PracticeSelectScreen`：词卡多选、全选 / 取消全选、三档模式单选、说明文案、开始校验；
4. 会话页 `PracticeSessionScreen` / `PracticeScaffold` 改造：模式前缀题干、x/N 题号、2张/3张/4张 切换、齿轮回选词页、示范卡、结算三按钮；
5. `buildPracticeRounds` 重写：按所选词 + 模式生成回合（contentKey = wordId、泛化 / 教学 10 题、拖一拖分组）；
6. 引擎：`RoundEngineState.cardCount` + `RoundEngine.setCardCount(n)`（重采样后续回合候选卡）、`SessionAssembler.applyCardCount` 公开、`TrainingConfig.copyWith`；
7. `SayWordTemplate` 可选隐藏题干（练习页题干统一放顶栏）；
8. 今日页入口文案改动（tooltip「练习」、按钮「去练习看看」）；
9. 测试更新与新增。

### 2.2 本期不做

- 社交语言 / 数学思维 / 精细动作 三个空领域的内容（无词卡 / 词音，保持空态）；
- AideKids 主界面的收藏、家长中心 / 设置中心按钮、会员横幅、温馨提醒等装饰（设置 / 家长中心仍在今日页）；
- 拖一拖的 2/3/4 张切换（分组固定 3 词一组，余 1 并入上一组）；
- 练习记录、进步页统计、学习历史、跨会话记住上次模式 / 所选词 / 卡片数（每次进入默认 泛化 + 全选 + 3 张）；
- 语音识别 / ASR（认一认仍由家长按「说对了 / 提示后说对 / 没说」判定）；
- 词库内容新增、新题型、每日三项与记录层的任何行为变更。

## 3. 术语与 AideKids 实测行为

| 术语 | 含义 |
|---|---|
| 领域 `PracticeDomain` | 7 个底部页签：1 认知训练 / 2 逻辑思维 / 3 表达性语言 / 4 社交语言 / 5 数学思维 / 6 听觉训练 / 7 精细动作 |
| 练法 `PracticeTemplate` | 现有 4 个模板：sayWord 认一认 / listenTap 听一听 / tapSelect 找一找 / dragDrop 拖一拖 |
| 模式 `TrainingMode` | general 泛化 / teachEasy 教学(初) / teachHard 教学(高) |
| 选训练内容 | 点类别卡片后进入的选词 + 选模式页 |
| 示范卡 | 教学(初) 回合开始前展示的正确卡大图 |

AideKids 实测行为（模拟器 1280×720 横屏）：

- 底部 7 页签切换整页：选中页左侧竖排编号圆 + 竖排领域名，右侧两行横滑类别卡；
- 点有词的类别 →「请选择训练内容」：词卡多选默认全选；切到 教学模式(初)/(高) 自动只留 1 个词（单选）；泛化可多选；说明「教学模式：选择某1个内容强化训练。 泛化模式：所选内容中随机训练。」；全选 / 取消全选 / 开始；
- 会话页：左上返回箭头（回主界面）、居中「泛化：哪一个是 X？ 第 1/10 题」或「教学：…」、右上 2张/3张/4张（改后从下一题起生效）、最右齿轮（回选内容页）；教学(初)/(高) 每回合先亮一张正确卡（示范卡）再出候选卡；
- 泛化模式固定 10 题（从所选词随机抽，选 2 个词也是 10 题）；教学模式固定 10 题同一个词；
- 无词可选的特殊类别（如相同配对）跳过选内容页直接进会话。

## 4. 领域与练法映射（方案甲）

| 编号 | 领域 | 练法（模板） | 说明 |
|---|---|---|---|
| 1 | 认知训练 | 找一找 `tapSelect` | 听「哪个是 X？」，点对应的图 |
| 2 | 逻辑思维 | 拖一拖 `dragDrop` | 把图片拖到一样的位置 |
| 3 | 表达性语言 | 认一认 `sayWord` | 看图说词，家长判定 |
| 4 | 社交语言 | —（空态「内容准备中」） | 无内容 |
| 5 | 数学思维 | —（空态「内容准备中」） | 无内容 |
| 6 | 听觉训练 | 听一听 `listenTap` | 听词语，点对应的图 |
| 7 | 精细动作 | —（空态「内容准备中」） | 无内容 |

- `PracticeDomain` 枚举字段：`id`（1..7，与 AideKids 编号一致）、`title`（领域名）、`template`（`PracticeTemplate?`，空领域为 null）、`icon`（底部页签图标）；提供 `byId` / `templateOf`。
- 有内容领域页签：左侧竖排「编号圆 + 领域名」+ 该领域练法的 8 类词库类别卡（数据 / 封面 / 停用词规则同现有 `PracticeScreen`）；点类别进入选内容页。
- 空领域页签：左侧同样显示竖排标记，正文显示空态图标 +「内容准备中」+ 一行说明（如「这一类的词卡和词音还在准备中」）。

## 5. 页面与导航

### 5.1 路由

| 路由 | 页面 | 说明 |
|---|---|---|
| `/practice` | `PracticeHomeScreen` | 练习首页；`?domain=<1..7>` 指定初始领域（缺省 / 非法 → 1） |
| `/practice/:domainId/:categoryId` | `PracticeSelectScreen` | 选训练内容页 |
| `/practice/:domainId/:categoryId/session` | `PracticeSessionScreen` | 会话页；开始配置经 go_router `extra` 传入 `PracticeStartConfig` |
| `/` | `TodayScreen` | 右上角图标 tooltip「练习」→ `/practice`；今日完成页按钮「去练习看看」→ `/practice` |

- `PracticeStartConfig`（不可变）：`domainId`、`categoryId`、`wordIds`（所选词 id；泛化 ≥2、教学 ==1）、`mode`（`TrainingMode`）、`cardCount`（2/3/4，默认 3）。
- 非法 `domainId`（不存在或空领域）→ 回退 `/practice`；`categoryId` 不存在或可用词 < 2 → 提示「这个类别暂时没有足够的词」+ 返回按钮（同现有异常态）。
- 会话路由缺 `extra`（深链 / 刷新）→ 回退到该类别选内容页 `/practice/:domainId/:categoryId`；`extra` 与当前词库不符（所选词全部停用 / 不满足模式校验）→ 同样回退。
- 练习首页 `?domain=` 只作初始值；切页签是本地状态，不跳路由。

### 5.2 练习首页

- `Scaffold` + AppBar：返回按钮 + 标题「练习」。
- 正文从上到下：
  1. 领域内容区（`Expanded`）：`Row` [左侧竖排领域标（编号圆 + 竖排领域名，约 48 宽，`flex-shrink: 0`）；右侧 `Expanded` 类别卡网格或空态]；
  2. 底部领域页签栏（固定高度）：7 个等宽项（图标 + 领域名），选中项高亮、未选变淡；点击切换 `_domainId`。
- 类别卡网格沿用现行 `PracticeScreen` 的响应式规则：
  - 宽屏（宽 ≥ 700）4 列 × 2 行铺满不滚动（条件同现有 `_CategoryGrid`：类别 ≤ 8、fitH ∈ [140, cellW×1.1]）；
  - 窄屏 2 列可滚动；
  - 卡片：封面（首个启用词 image，缺省 `Icons.image` 占位）、类别名、`N 个词`；
  - 停用词实时计算；可用词 < 2 的类别卡片置灰，点击 toast「可用词不足（至少 2 个）」；
  - 点击可用类别 → `context.push('/practice/$domainId/${category.categoryId}')`。
- 词库加载中 `CircularProgressIndicator`；失败：错误文案 +「重试」（`ref.invalidate(wordBankProvider)`）。
- 底部页签栏在 320 宽 + 1.5 字体下不溢出（`Expanded` + 文本缩放 / `FittedBox` 兜底）。

### 5.3 选训练内容页

- AppBar：返回按钮 + 标题「请选择训练内容」。
- 正文（自上而下）：
  1. 词卡网格：该类别全部启用词（停用词不显示）；词卡为可选中的圆角按钮（词名 + 选中勾）；默认全选；
     - 泛化模式：点词切换选中 / 取消；
     - 教学模式(初)/(高)：单选——点一个词只选中它；
  2. 说明文案：「教学模式：选择某1个内容强化训练。　泛化模式：所选内容中随机训练。」
  3. 模式单选行：泛化模式 / 教学模式(初) / 教学模式(高)，默认 泛化模式；
  4. 操作按钮：全选 / 取消全选 / 开始。
- 模式切换联动：
  - 切到 教学(初)/(高)：若已选 > 1 个，只保留按词表顺序的第一个已选词；若已选 0 个保持空；
  - 切回 泛化：保持当前选择（可继续加选）；
  - 教学模式下「全选」禁用（置灰）；「取消全选」清空。
- 「开始」校验（不通过用现有 AppToast 风格 toast，停留本页）：
  - 教学(初/高)：未选中恰好 1 个 →「请选择一个哦！」；
  - 泛化：选中 < 2 个 →「最少选择两个哦！」；
  - 通过 → `context.push('/practice/$domainId/$categoryId/session', extra: PracticeStartConfig(...))`。
- 从会话页返回（齿轮 / 系统返回）本页状态保留（选词 / 模式不丢）。
- 异常：词库加载失败 → 错误 + 重试；类别不存在 / 可用词 < 2 → 文案 + 返回。

### 5.4 会话页

- AppBar：`leading` 返回按钮（退出会话 → 回练习首页 `/practice?domain=<domainId>`）；标题「练习」；`actions` 齿轮图标按钮（tooltip「重选内容」→ 回选词页：可 pop 则 pop，否则 go `/practice/:domainId/:categoryId`）。
- AppBar 下方信息条（原 `_TopBar` 改造，一行三区）：
  - 左：`类别名 · 练法名`（如「食物 · 找一找」）；
  - 中：`$modeLabel：$questionText`：

    | 模板 | questionText |
    |---|---|
    | tapSelect | `round.questionString`（「哪个是 X？」） |
    | dragDrop | `round.questionString`（「把图片拖到一样的位置」） |
    | listenTap | 「听一听，点一点」 |
    | sayWord | 「这是什么？」（`round.questionString`；练习页认一认模板隐藏自己那行题干） |

    `modeLabel`：general →「泛化」；teachEasy / teachHard →「教学」。
  - 右：`第 ${roundIndex+1}/${maxRoundCount} 题` + 卡片数选择器「2张 3张 4张」（仅 tapSelect / listenTap 显示；当前档位圆形高亮，同 AideKids）。
- 卡片数切换：
  - 点 2/3/4 张 → `RoundEngine.setCardCount(n)`；当前题不变，从下一题起按新档位重采样候选卡（AideKids 行为）；
  - 档位状态放 `RoundEngineState.cardCount`；「再练一次」沿用当前档位；
  - 类别启用词不足 n 张时按实际数量显示（`applyCardCount` 现有行为）。
- 示范卡（教学(初)）：
  - 条件：`session.mode == TrainingMode.teachEasy` 且 模板 ∈ {tapSelect, listenTap}；
  - 行为：每回合开始先显示 1.5s 示范卡（居中的正确卡大图 + 词名），期间不渲染模板 / 不接受输入；1.5s 后显示正常题目；题干音仍由引擎进入回合时播放（词音）；
  - 教学(高) 与 泛化：不显示示范卡，直接出题；
  - 认一认（本身即大图卡）、拖一拖（目标区即图）不做示范卡。
  - 实现：`PracticeScaffold` 改为 `ConsumerStatefulWidget`，按 `roundIndex` / `session` 变化启动 1500ms 计时器。
- 模板分派 / 反馈 / 判定 / 连点防抖 / autoHint / 轻反馈：全部沿用现状。**三档模式（泛化 / 教学初 / 教学高）一律 `lightFeedback: true`**：答对 900ms 后自动下一题，不弹 `hintRound`「继续学习 / 更换内容」鼓励层；示范卡只用于教学(初)。
- 结算页（`sessionFinished`）：图标 +「练完啦！」+「本次 N 题」+ 零错 / 出错文案 + 三按钮：
  - 「再练一次」（主按钮）：按同一配置（所选词 / 模式 / 当前卡片数）重新生成回合（新洗牌）并启动；
  - 「换内容」：回选词页（pop 或 go `/practice/:domainId/:categoryId`）；
  - 「返回练习」：回练习首页 `/practice?domain=<domainId>`。
- 中途退出：顶层返回 / 系统返回 / dispose 都调用 `engine.exitSession()`（停音、清计时器），同现状。
- 异常态：词库加载失败 / 类别不足 / 无法开始 → 文案 + 返回（同现状）。

## 6. 回合生成规则

重写 `lib/features/practice/practice_rounds.dart`：

```dart
/// 泛化 / 教学的会话题数（认一认 / 听一听 / 找一找）。
const int practiceMaxRounds = 10;

/// 拖一拖每回合卡数（固定 3 词一组，余 1 并入上一组）。
const int practiceDragGroupSize = 3;

CourseRoundSet buildPracticeRounds({
  required WordCategory category,      // 已应用停用词的类别
  required PracticeTemplate template,
  required List<String> selectedWordIds,
  required TrainingMode mode,
  int cardCount = 3,
  Random? rng,
});
```

- 可用词 `practiceUsableWords(category)`（`!disabled`，保留现有函数）；所选词 = 可用词中 `wordId ∈ selectedWordIds` 的（保留词表顺序）。
- 防御（返回空池）：所选词为空；教学模式所选 ≠ 1；泛化模式所选 < 2；`cardCount < 2`（拖一拖不校验）。
- 回合 `contentKey = word.wordId`（教学 / 泛化过滤键；拖一拖见 §6.2）。
- 回合经现有 JSON 结构由 `TrainingRound.fromJson` 构造。

### 6.1 认一认 / 听一听 / 找一找（10 题）

| 模式 | 题序 |
|---|---|
| general 泛化 | 所选词用 `rng` 洗牌 → 循环取满 10 题（`shuffled[i % len]`）；所选词 ≥ 10 时取洗牌后前 10 个 |
| teachEasy / teachHard 教学 | 所选的那 1 个词重复 10 题（固定顺序） |

- 每题回合体与现行相同：
  - sayWord：单卡正确卡 + `wordAudio` in extra + 问句音 `AudioAssets.questionWhatIsThis` + questionString「这是什么？」；
  - listenTap / tapSelect：`questionCards` = 该类别**全部启用词**（干扰项来自全类别，不受所选词限制），正确卡唯一，题干音 = 词音；tapSelect questionString「哪个是 X？」，listenTap 空串。
  - 易混词过滤：词条 `confusables`（同音 / 近音，如 心形 ↔ 星形）在 tapSelect / listenTap 候选中双向互斥——目标词与其易混词不同时出现在 `questionCards`；其他目标词出题时两者仍可同作干扰项。sayWord 单卡、dragDrop 图图配对不受影响。
- 候选卡数不在生成阶段裁剪：交给 `SessionAssembler.applyCardCount`（`cardCount`），与会话内 `setCardCount` 重采样一致。

### 6.2 拖一拖

- 词序：泛化 → 所选词洗牌；教学 → 原序（单个词）。
- 分组：按 `practiceDragGroupSize = 3` 切分；余数 1 时并入上一组（组大小 2～4）：N=2 → [2]，N=3 → [3]，N=8 → [3,3,2]，N=9 → [3,3,3]，N=10 → [3,3,4]。
- 每组一回合：`questionCards`（拖卡）洗牌、`destCards` = 组内词；全部 `isCorrect: true` 带 `url`；`answerType: region`；questionString = `practiceDragQuestion`。
- 回合 `contentKey` = 组内第一个词的 `wordId`（`SessionAssembler` 泛化的 `selected.contains(contentKey)` 与教学的单内容过滤都能通过）。
- 泛化所选 2 词 → 1 组 1 回合（2 卡）；教学（单个词）→ 1 回合 1 对。
- 拖一拖不显示卡片数选择器，分组固定 3。

### 6.3 引擎配合

- `TrainingConfig.selectedContents`：
  - general → 所选词全部 `wordId`（≥2；`SessionAssembler` 泛化校验通过并再洗牌一次，顺序无影响）；
  - teachEasy / teachHard → `[所选词 wordId]`（单内容）。
- `TrainingConfig.cardCount` = `PracticeStartConfig.cardCount`（默认 3）。
- `SessionAssembler._applyCardCount` 公开为 `static TrainingRound applyCardCount(TrainingRound round, int cardCount, math.Random random)`（逻辑不变）。
- `TrainingConfig` 加 `copyWith({int? cardCount})`；`TrainingSession` 加 `copyWith({List<TrainingRound>? rounds})`。

## 7. 引擎改动

### 7.1 `RoundEngineState` 增加 `cardCount`

- `final int cardCount`（默认 3）；`copyWith` 支持。
- `_beginSession()` 写入 `config.cardCount`。

### 7.2 `RoundEngine.setCardCount(int cardCount)`

- 守卫：`_disposed` / `_pool == null` / `_config == null` 或与当前档位相同 → 返回。
- 更新 `_config`（`copyWith(cardCount: n)`）与 `state.cardCount`。
- 只改 `roundIndex` 之后的回合（当前题不动）；`AnswerType.region` 跳过；其余在 `_pool.roundPool` 中按 `templateKey` + `contentKey` 找源回合（取第一个匹配项即可），`applyCardCount(source, n, _rng)` 后替换。说明：所选词 < 10 时泛化池里会有多个回合共用同一 `contentKey`，但这些回合的 `questionCards` 语义等价（同为全类别启用词 + 同一正确卡），任取一个重采样结果一致，不需要按索引一一映射。
- 用新 `TrainingSession`（同 courseId / categoryId / mode，替换 rounds）写回 `state.session`；`roundIndex` / `totalMistakes` / 计时器 / 防抖状态不变；当前回合对象保持 `identical`（模板 `didUpdateWidget` 不会清掉已点卡）。

## 8. 练习模块文件与职责

| 文件 | 职责 |
|---|---|
| `lib/features/practice/practice_domain.dart`（新） | `PracticeDomain` 枚举：id / title / template? / icon；`byId`、`templateOf` |
| `lib/features/practice/practice_template.dart` | 现有 `PracticeTemplate` 枚举保留；补 `supportsCardCount`（tapSelect / listenTap）；删除 `practiceChangeTemplateResult` |
| `lib/features/practice/practice_rounds.dart` | 重写 `buildPracticeRounds`（§6）；保留 `practiceUsableWords`、`practiceContentKey`（若仍需要） |
| `lib/features/practice/practice_home_screen.dart`（新，替代 `practice_screen.dart`） | 练习首页（§5.2） |
| `lib/features/practice/practice_select_screen.dart`（新） | 选训练内容页（§5.3）+ `PracticeStartConfig` |
| `lib/features/practice/practice_session_screen.dart` | 改造：路由 / extra / 配置校验 / 启动 / 重启 / 退出（§5.4） |
| `lib/features/practice/practice_scaffold.dart` | 改造：顶栏（模式前缀 + 卡片数切换）、示范卡、结算三按钮 |

## 9. 今日页入口与文档

- `today_screen.dart`：AppBar 图标 `tooltip: '练习'`，`onPressed → context.push('/practice')`（图标可保持 `Icons.grid_view`）。
- `today_complete_view.dart`：按钮文字「去练习看看」→ `/practice`。
- 路由表注释、`README.md` 架构速览 / 业务内容接入中的「补练」口径改为「练习：7 个领域页签 × 4 练法」。

## 10. 导航与返回行为汇总

| 位置 | 行为 |
|---|---|
| 练习首页返回 | pop 回今日页 |
| 练习首页点类别 | push 选内容页 |
| 选内容页返回 | pop 回练习首页 |
| 选内容页「开始」 | push 会话页（带 extra） |
| 会话页左上返回 | 退出会话回练习首页（`/practice?domain=<id>`） |
| 会话页齿轮 | 回选词页（pop 或 go） |
| 系统返回 | 默认路由 pop（会话 → 选词页 → 首页 → 今日） |
| 结算「再练一次」 | 原配置重新生成并启动（留在会话路由） |
| 结算「换内容」 | 回选词页 |
| 结算「返回练习」 | 回练习首页 |

## 11. 无记录 / 无副作用保证

- 练习链路仍不 import `core/record/*`，不读写 `recordStoreProvider` / `todayProvider`；
- 不写任何训练记录、`PracticeEvent`、`DayCompletion`；
- 测试用「不注入 recordStoreProvider 的 ProviderScope」跑通练习流程作为回归保护。

## 12. 测试计划

### 12.1 `test/practice_rounds_test.dart`（重写）

1. 领域映射：7 个 `PracticeDomain` 的 id / title / 模板（1→tapSelect、2→dragDrop、3→sayWord、6→listenTap、4/5/7→null）；
2. 泛化（tapSelect / listenTap / sayWord）：10 回合；contentKey = 所选词 id；所选词全部出现；候选卡 = 全部启用词且正确卡唯一；
3. 教学（teachEasy / teachHard）：10 回合全为所选词，固定顺序；
4. 泛化所选 2 词：10 回合都在 2 词间循环；
5. 泛化所选 ≥10 词：取洗牌后 10 个不同词；
6. 停用词过滤：停用词不进所选 / 不进候选；
7. 拖一拖：N=2/3/8/9/10 分组 2 / 3 / [3,3,2] / [3,3,3] / [3,3,4]；contentKey 规则；教学 1 回合 1 对；
8. 防御：空选择 / 泛化 1 词 / 教学 2 词 / cardCount < 2 → 空池；
9. 固定种子：两次调用结果一致。

### 12.2 `test/practice_home_test.dart`（新，替换 `practice_screen_test.dart` 首页部分）

- 默认 `1 认知训练` 选中，8 类类别卡名称 / 词数 / 封面；
- 切底部页签：2 逻辑思维、3 表达性语言、6 听觉训练；4 社交语言 / 5 数学思维 / 7 精细动作 → 空态「内容准备中」；竖排名 / 编号随页签变化；
- 停用词：封面顺延、词数减少、0 词占位、<2 toast 不导航；
- `?domain=6` 初始选中听觉训练；非法 domain 回退 1；
- 点类别 → 进入 `/practice/<domain>/<category>` 选内容页；
- 布局：845×480 4×2 不滚动；320×640 / 360×640 可滚动不溢出；字体 1.5 不溢出（含 7 页签底栏）。

### 12.3 `test/practice_select_test.dart`（新）

- 初始：全部词卡选中 + 泛化选中 + 说明文案 + 全选 / 取消全选 / 开始；
- 点词卡切换选中；取消全选 → 全未选；全选 → 全选；
- 切 教学模式(初)：>1 已选 → 只留第一个；点另一词单选替换；全选禁用；切回泛化保留当前选择；
- 开始校验：泛化 <2 → toast「最少选择两个哦！」；教学 0 →「请选择一个哦！」；不导航；
- 校验通过 → 进会话页（路由与配置正确）；
- 从会话齿轮返回后选词 / 模式保留。

### 12.4 `test/practice_session_test.dart`（重写）

- 选内容页 → 开始 → 会话：模板渲染；顶栏「泛化：… 第 1/10 题」/「教学：…」；
- 卡片数：2/3/4 张切换 → `setCardCount` 生效（下一题候选卡数变化，当前题不变）；认一认不显示切换；
- 教学(初) 示范卡：进入回合先显示示范卡 1.5s 再出题；教学(高) 直接出题；
- 各模板完成回合 → 结算：「本次 N 题」+ 三按钮；
- 再练一次（含保持卡片数）；换内容 → 选词页；返回练习 → 首页；
- 会话返回 → 首页；齿轮 → 选词页；中途返回 exitSession；
- 异常：缺 extra / 非法 domain / 类别词不足 → 回退 / 提示；
- 从今日页进入（tooltip「练习」）→ 首页 → 类别 → 选词 → 开始 → 完成 10 题；
- 无 recordStoreProvider 也能跑通（无记录保护）。

### 12.5 引擎测试

- `test/round_engine_test.dart` 增：`setCardCount` 只改后续回合候选卡、当前题不变、region 回合不变、cardCount 状态更新；
- `test/session_assembler_test.dart`：`applyCardCount` 公开名（原用例保持通过）。

### 12.6 回归

- `test/practice_feedback_test.dart`：入口改为新的选内容 → 会话流程，保留 ✓/✗ 锚定断言；
- 全量 `flutter test` 通过、`flutter analyze` 0 issue、`flutter build apk --debug` 成功。

## 13. 验收标准

1. 今日页右上角图标 tooltip「练习」，今日完成页按钮「去练习看看」，点击进入练习首页；
2. 练习首页 7 个领域页签齐全、可切换；1/2/3/6 有 8 类类别卡且左侧竖排编号 + 领域名；4/5/7 显示「内容准备中」；
3. 点类别进入「请选择训练内容」，词卡默认全选；教学模式单选且自动只留 1 词；全选 / 取消全选 / 开始行为符合 §5.3；校验 toast 文案正确；
4. 4 个领域各自进入对应练法会话；会话顶栏含模式前缀题干与 x/10 题；2/3/4 张从下一题生效；
5. 教学(初) 回合先显示示范卡再出题；教学(高) 直接出题；泛化 10 题随机；
6. 结算页三个按钮符合 §5.4；中途返回停引擎；
7. 练习全程不产生训练记录，进步页数字不变；
8. `flutter analyze` clean、`flutter test` 全绿、debug APK 可构建。

## 14. 风险与取舍

| 风险 | 应对 |
|---|---|
| 10 题固定 vs 现有回合数测试 | 统一按 §6；旧用例按新语义改写 |
| 泛化 / 教学在 `SessionAssembler` 的 contentKey 过滤 | 回合 contentKey = wordId；拖一拖 = 组首词 wordId；会话 `selectedContents` 对应传 wordIds / 单词 |
| 会话内改卡片数重采样顺序 | 只动 `roundIndex` 之后的回合；按 templateKey + contentKey 在 `_pool` 找源回合 |
| 教学(初) / (高) 在 AideKids 差异不可见（题池不同） | 本规格定义 初 = 示范卡、高 = 无示范卡；其余相同 |
| 拖一拖无法用 2/3/4 张 | 本期不做（固定 3 词一组）；后续要做时在 `buildPracticeRounds` 按 cardCount 分组 + `setCardCount` 重建 |
| 7 页签底栏在窄屏溢出 | `Expanded` + 图标缩放 + 文本 `FittedBox` / 省略 |
| 旧 practice 测试大面积改写 | 同步替换为 home / select / session 三组测试；feedback 测试改入口 |

## 15. 文件清单

### 15.1 新增

- `lib/features/practice/practice_domain.dart`
- `lib/features/practice/practice_home_screen.dart`
- `lib/features/practice/practice_select_screen.dart`
- `test/practice_home_test.dart`
- `test/practice_select_test.dart`

### 15.2 修改

- `lib/features/practice/practice_rounds.dart`（重写）
- `lib/features/practice/practice_template.dart`
- `lib/features/practice/practice_session_screen.dart`
- `lib/features/practice/practice_scaffold.dart`
- `lib/features/training/engine/round_engine.dart`（`setCardCount`）
- `lib/features/training/engine/round_engine_state.dart`（`cardCount`）
- `lib/features/training/engine/session_assembler.dart`（`applyCardCount` 公开、`TrainingConfig.copyWith`）
- `lib/content/models/training_session.dart`（`copyWith`）
- `lib/features/training/templates/say_word/say_word_template.dart`（`showQuestion`）
- `lib/features/today/today_screen.dart`（tooltip「练习」）
- `lib/features/today/today_complete_view.dart`（「去练习看看」）
- `lib/app/router.dart`（路由与注释）
- `README.md`（练习模块口径）
- 测试：`practice_rounds_test.dart`、`practice_session_test.dart`、`practice_feedback_test.dart`、`round_engine_test.dart`

### 15.3 删除

- `lib/features/practice/practice_screen.dart`
- `test/practice_screen_test.dart`（由 `practice_home_test.dart` / `practice_select_test.dart` 替代）
