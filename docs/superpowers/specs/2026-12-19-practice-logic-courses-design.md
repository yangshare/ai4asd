# 练习课程目录对齐竞品当前分类 + 逻辑思维新题型设计规格

- 日期：2026-12-19
- 状态：待评审
- 部分被取代（2026-12-20）：领域 2「不做选内容页 / 点卡直达」「20108 三种规律」「20119 八个场景」口径由 `docs/superpowers/specs/2026-12-20-practice-logic-select-content-design.md` 取代；题型模板 / 判定 / 无记录约定仍有效。
- 取代：`docs/superpowers/specs/2026-12-19-practice-courses-design.md` 的课程名称 / 数量 / 卡片集口径（其余模板、引擎、选内容页、无记录约定沿用）
- 参考：模拟器（127.0.0.1:16384）里竞品 AideKids `com.aidekids.mm` **当前版本**的 7 个领域卡片网格（已逐屏核对）
- 用户口径（2026-12-19 已确认）：按竞品当前界面的分类把练习板块领域 1/2/3 课程目录**重做**（改名、改顺序、按新主题重配卡片集）；领域 2 选择「做真正的新题型（找不同、分类、排序……）」。

## 1. 背景与目标

**现状**：练习三领域课程目录（2026-12-19 上一版）按旧版 APK 图标主题命名：领域 1 认知 36 门（10101–10136）、领域 2 逻辑思维 30 门（20101–21201 等，全部走 `dragDrop` 拖一拖）、领域 3 表达性语言 35 门（30101–30135）。课程名与竞品 App 当前界面上的真实分类名大面积不一致（领域 1 只有 22 个同名且顺序不同；领域 2 几乎全不一致；领域 3 竞品当前只有 33 张卡）。

**竞品当前界面**（模拟器 `com.aidekids.mm` 实测，两行横滑卡片网格）：
- 领域 1 认知训练：36 张（上排 18 + 下排 18）
- 领域 2 逻辑思维：30 张（上排 15 + 下排 15）
- 领域 3 表达性语言：33 张（上排 17 + 下排 16；没有「数字、货币、方向」）

**目标**：
- 领域 1 / 2 / 3 的课程名与显示顺序逐字对齐竞品当前界面（§3）。
- 领域 1 / 3 每门课按新名字重配卡片集：复用现有 40 套课程卡片集与 272 个课程专属词，仅新增「居家场所」6 词（§4）。
- 领域 2 的 30 门课使用与名字相符的**真正的逻辑题型**：新增 5 个题型模板（配一配 / 选一选 / 分一分 / 排一排 / 记一记）+ 自编题目内容（每门课 6–10 题，§5、§6）；点领域 2 课程卡直接进入会话（不经选内容页）。
- 练习全程仍不写训练记录；`flutter analyze` clean、全部测试通过、debug APK 可构建。

## 2. 范围

### 2.1 本期交付

1. 领域 1/2/3 课程目录重生成：`assets/content/courses/{1,2,3}.json`、`words.json`；领域 2 新增 `assets/content/courses/logic.json`（题目数据）。
2. 领域 1/3 课程 ↔ 卡片集映射（§4.1/§4.2）；新增「居家场所」卡片集 6 词（`home`）；课程图标仍取本课程卡片图（不复制竞品图标）。
3. 领域 1/3 新增/改动数据走既有工具链：`tools/course_catalog_data.py`、`tools/gen_course_catalog.py`、`tools/fetch_course_cards.py`、`tools/gen_course_audio.py`。
4. 领域 2 五个新题型模板（§5）与 30 门课程内容（§6）：`logic.json` 由新工具生成；新素材包括新词 12 个（§6.3）、剪影图、是/否选项图、方位合成场景图、题目语音。
5. 模型 / 流程改造（§7）：`PracticeCourse.template`、`TrainingRound.promptCards`、`CourseCatalog.logicRounds`、`LogicTemplate` 枚举、领域 2 首页卡片（题数 + 点击直达会话）、选内容页重定向、会话页 / 练习壳按题型展示。
6. 判定扩展（§5.3）：`VerdictAnswer`；`applyCardCount` 白名单化。
7. 测试更新与新增（§8）。

### 2.2 本期不做

- 领域 4 / 5 / 6 / 7 不动：4/5/7 仍空态「内容准备中」，6 听觉训练仍是 8 类词库类别卡。
- 领域 1 / 3 练法不变（tapSelect 找一找 / sayWord 认一认）；领域 3 课程仍走现有「选训练内容」页。
- 领域 2 不做「选训练内容」页、不做泛化 / 教学（初）/ 教学（高）模式选择与示范卡；仅 `logicMatch` 支持 2/3/4 张切换。
- 不复制竞品图标 PNG 或竞品题目数据；题目全部自编，图片复用现有卡片图 + 自生成图。
- 不做课程收藏、学习进度、跨会话记忆；练习不写训练记录（沿用现行规格 §11）。

## 3. 竞品当前分类与课程 ID（口径）

顺序 = 竞品网格**先上排从左到右、再下排从左到右**。课程 ID 按领域内序号顺延：`10101–10136`、`20101–20130`、`30101–30133`。

### 3.1 领域 1 认知训练（36，tapSelect 找一找）

```
上排：蔬菜 水果 动物 交通工具 生活用品 常见物品 身体部位 人物 动作 衣物 食物 饮料 玩具 颜色 形状 居家场所 场所 家用电器
下排：家具 职业 天气 自然 自然场所 教学用具 数字 表情与感觉 季节 时间 乐器 植物与花朵 节日 货币 质地 立体形状 安全标识 方向
```

| courseId | 名称 | courseId | 名称 | courseId | 名称 |
|---|---|---|---|---|---|
| 10101 | 蔬菜 | 10113 | 玩具 | 10125 | 数字 |
| 10102 | 水果 | 10114 | 颜色 | 10126 | 表情与感觉 |
| 10103 | 动物 | 10115 | 形状 | 10127 | 季节 |
| 10104 | 交通工具 | 10116 | 居家场所 | 10128 | 时间 |
| 10105 | 生活用品 | 10117 | 场所 | 10129 | 乐器 |
| 10106 | 常见物品 | 10118 | 家用电器 | 10130 | 植物与花朵 |
| 10107 | 身体部位 | 10119 | 家具 | 10131 | 节日 |
| 10108 | 人物 | 10120 | 职业 | 10132 | 货币 |
| 10109 | 动作 | 10121 | 天气 | 10133 | 质地 |
| 10110 | 衣物 | 10122 | 自然 | 10134 | 立体形状 |
| 10111 | 食物 | 10123 | 自然场所 | 10135 | 安全标识 |
| 10112 | 饮料 | 10124 | 教学用具 | 10136 | 方向 |

### 3.2 领域 2 逻辑思维（30，题型见 §6）

```
上排：相同配对 相似配对 影子配对 分类 肯定与否定 排序 反义词 找规律 怎么办 吃什么 住哪里 物品功能配对 物品所属权 事物的来源 职业相关联
下排：找不同 找不一类 什么不见了 方位 哪里错了 高阶分类 分类对应(初阶) 分类对应(中阶) 分类对应(高阶) 逻辑推理(初阶) 逻辑推理(中阶) 逻辑推理(高阶) 形状空间(初阶) 形状空间(中阶) 形状空间(高阶)
```

- 竞品卡片标签只写「分类对应」「逻辑推理」「形状空间」，难度标在插画内；我们 `name` 写成「分类对应(初阶)」「逻辑推理(中阶)」「形状空间(高阶)」等（同领域唯一，沿用上一版「食物推理(初阶)」写法）。
- 课程 ID：`20101`（相同配对）… `20115`（职业相关联）、`20116`（找不同）… `20130`（形状空间(高阶)），按上表顺序 1:1 顺延。

### 3.3 领域 3 表达性语言（33，sayWord 认一认）

```
上排（17）：蔬菜 水果 动物 交通工具 生活用品 常见物品 身体部位 人物 动作 衣物 食物 饮料 玩具 颜色 形状 居家场所 场所
下排（16）：家用电器 家具 职业 天气 自然 自然场所 教学用具 表情与感觉 季节 时间 乐器 植物与花朵 节日 质地 立体形状 安全标识
```

- 即领域 1 名单去掉「数字、货币、方向」；`30101–30117` = 上排 17 个，`30118–30133` = 下排 16 个。**旧版 35 门（30101–30135）作废。**

## 4. 领域 1 / 3 卡片集映射与新词

### 4.1 领域 1 ↔ 卡片集（图标词 = 课程 `icon` 取用的卡片图）

| courseId | 名称 | 卡片集 | 图标词 | courseId | 名称 | 卡片集 | 图标词 |
|---|---|---|---|---|---|---|---|
| 10101 | 蔬菜 | veg | veg_huluobo | 10119 | 家具 | furniture | furniture_shafa |
| 10102 | 水果 | fruit | fruit_ningmeng | 10120 | 职业 | job | job_yisheng |
| 10103 | 动物 | animal | animal_changjinglu | 10121 | 天气 | weather | weather_duoyun |
| 10104 | 交通工具 | vehicle | vehicle_qiche | 10122 | 自然 | plant | plant_shu |
| 10105 | 生活用品 | daily | daily_beizi | 10123 | 自然场所 | scenery | scenery_shan |
| 10106 | 常见物品 | tool | tool_shoudiantong | 10124 | 教学用具 | stationery | stationery_qianbi |
| 10107 | 身体部位 | body | body_shou | 10125 | 数字 | number | number_3 |
| 10108 | 人物 | person | person_baobao | 10126 | 表情与感觉 | emotion | emotion_kaixin |
| 10109 | 动作 | action | action_pao | 10127 | 季节 | season | season_chuntian |
| 10110 | 衣物 | cloth | cloth_yifu | 10128 | 时间 | time | time_shizhong |
| 10111 | 食物 | food | food_mianbao | 10129 | 乐器 | instrument | instrument_gu |
| 10112 | 饮料 | drink | drink_guozhi | 10130 | 植物与花朵 | plant | plant_meigui |
| 10113 | 玩具 | toy | toy_jimu | 10131 | 节日 | festive | festive_zongzi |
| 10114 | 颜色 | color | color_hongse | 10132 | 货币 | money | money_qianbao |
| 10115 | 形状 | shape | shape_zhengfangxing | 10133 | 质地 | nature | nature_mutou |
| 10116 | 居家场所 | home（新） | home_keting | 10134 | 立体形状 | build | build_fangzi |
| 10117 | 场所 | place | place_shangdian | 10135 | 安全标识 | safety | safety_honglvdeng |
| 10118 | 家用电器 | appliance | appliance_xiangji | 10136 | 方向 | direction | direction_zhuanwan |

- 「自然」（10122）与「植物与花朵」（10130）共用 `plant` 集——沿用上一版「植物 / 花朵」共用同一套词的做法，可接受。
- 复用到的现有词若被用户在词库管理里停用，课程可用词数同步减少（沿用现行 `applyDisabled` 规则）。
- `playground`、`habit`、`space`、`letter`、`festival`、`mixed` 等卡片集不再被领域 1/3 课程引用，但保留在数据/资产里（领域 2 题目素材继续引用其中的词图）。

### 4.2 领域 3 ↔ 卡片集

领域 3 的 33 个名称与领域 1 同名课程**共用同一卡片集与图标词**（`30101 蔬菜` = `veg` / `veg_huluobo`；`30117 场所` = `place` / `place_shangdian`；`30118 家用电器` = `appliance` / `appliance_xiangji`；… `30133 安全标识` = `safety` / `safety_honglvdeng`）。不另立新词。

### 4.3 新增「居家场所」卡片集（`home`，6 词）

| wordId | 名称 |
|---|---|
| home_keting | 客厅 |
| home_woshi | 卧室 |
| home_chufang | 厨房 |
| home_weishengjian | 卫生间 |
| home_yangtai | 阳台 |
| home_shufang | 书房 |

- 加入 `tools/course_catalog_data.py` 的 `NEW_WORDS["home"]` 与 `CARD_SETS["home"]`；图卡由 `tools/fetch_course_cards.py` 走现有 ARASAAC 搜索/置顶/emoji 兜底管线生成 `assets/content/cards/home_*.png`；词音由 `tools/gen_course_audio.py` 生成 `assets/audio/words/home_*.mp3`。
- 生成后拼 contact sheet 抽查，不符项按现有办法调搜索词/置顶/emoji 兜底。

## 5. 领域 2 新题型（5 个模板）

### 5.0 公共约定

| 模板 id | 练法名 | 说明 | 哪些课用 |
|---|---|---|---|
| `logicMatch` | 配一配 | 把上面的卡片拖到对应的卡片上 | 7 门（§6） |
| `logicChoice` | 选一选 | 听问题，点一张卡片 | 16 门 |
| `logicClassify` | 分一分 | 把卡片拖到对应的筐里 | 5 门 |
| `logicOrder` | 排一排 | 把卡片按顺序排好 | 1 门 |
| `logicMemory` | 记一记 | 记住卡片，找出不见的那一张 | 1 门 |

- **入口与路由**：领域 2 课程卡点击 → `context.push('/practice/2/<courseId>/session')`（不带 `extra`）；直接访问 `/practice/2/<courseId>`（选内容页路由）在页面内重定向到同一会话路由。领域 1/3 路由与选内容页流程不变。
- **会话配置**：`TrainingMode.general`；`selectedContents` = 该课题池全部 `contentKey`；`cardCount` 默认 3（仅 `logicMatch` 可用顶栏 2张/3张/4张 切换）；`lightFeedback: true`；无示范卡（`_TeachCardGate` 不启用）；中途返回/齿轮行为沿用：左上返回 → `/practice?domain=2`，齿轮 → 因领域 2 无选内容页，回练习首页 `/practice?domain=2`。
- **结算与按钮**：逻辑会话结算页只显示「再练一次」与「返回练习」两个按钮，**不显示「换内容」**（领域 2 没有选内容页，避免「换内容 → 选内容页 → 重定向回会话」的循环）。「再练一次」= 同一题池重新洗牌再开，「返回练习」= `/practice?domain=2`。实现上 `PracticeScaffold` 增加 `showChangeContent`（或 `onBackToSelect == null` 时隐藏该按钮）。
- **题数**：每次会话 = 该课题池全部题目（`SessionAssembler` 泛化洗牌后全取），`第 x/N 题` 的 N = 题池题数（每门课 6–10 题，见 §6）。
- **顶栏**：左「课程名 · 练法名」（如「找不一类 · 选一选」）；中 `round.questionString`（**不带**「泛化：」前缀）；右 `第 x/N 题` + 卡片数选择器（仅 `logicMatch`）。
- **题干语音**：每题 `questionAudio` 写进 `questionAudios`，引擎进入回合时自动播放（沿用现有行为）；音频文件按题干文本去重（见 §6.4）。
- **反馈**：正确 → ✓ 锚定在被操作卡片 / 筐上，轻反馈 900ms 后自动下一题；错误 → ✗ 锚定 + 计 mistakes，700ms 后解锁可重试；答错 ≥2 次或 8s 无应答（autoHint）→ `hintVisible` 高亮正确项（各模板定义见 §5.2）。防抖锁 / `exitSession` / `setCardCount` 等沿用引擎现状。
- **文件位置**：`lib/features/training/templates/logic_match/logic_match_template.dart`、`logic_choice/…`、`logic_classify/…`、`logic_order/…`、`logic_memory/…`，均在 `RoundTemplateRegistry.withDefaults()` 注册。

### 5.1 数据契约（TrainingRound 字段用法）

`TrainingRound` 新增建模字段 **`promptCards`（`List<CardInfo>`）**：`fromJson` 读取 `promptCards` / `promptCard`（缺省空表；宽松解析同 `questionCards`），`copyWith` 原样保留；未识别的顶层键照旧落 `extra`。

| 模板 | promptCards | questionCards | destCards | answerType | 判定 | 其他 extra |
|---|---|---|---|---|---|---|
| `logicMatch` | 1 张提示卡（要拖的卡） | 2–4 张选项卡，恰 1 张 `isCorrect`（`applyCardCount` 采样后展示） | — | `stringEqual` | 拖/点到选项 → `TapAnswer(option)`，按 `isCorrect` 判 | — |
| `logicChoice` | 0–N 张题干图（找规律序列 / 被问卡 / 情景图） | 2–4 张选项卡，恰 1 张 `isCorrect` | — | `stringEqual` | 点选项 → `TapAnswer(option)` | `promptStyle`: `pattern`（末尾加「?」占位框）/ `row`（原样横排）/ 缺省 `single`（单张大图） |
| `logicClassify` | — | 物品卡（`extra['bin']` = 正确筐 label） | 2–3 个筐（`label` + 可空 `url` 代表图） | `stringEqual`（占位，不参与判定） | 全部放完 → `VerdictAnswer(correct: 每个物品都进对筐)` | — |
| `logicOrder` | — | 待排序卡（乱序） | — | `sequence` | 填满 N 个槽 → `SequenceAnswer(orderedIndexes, orderedLabels)`，引擎逐位比对 | `answerSequence`: 正确 label 顺序 |
| `logicMemory` | 3 张要记的卡（含被藏起的那张） | 2–4 张选项，恰 1 张 `isCorrect`（= 被藏卡；其 label 必在 promptCards 中） | — | `stringEqual` | 点选项 → `TapAnswer(option)` | `showMs`（默认 2000） |

- `promptCards` 不参与 `applyCardCount` 裁剪。
- 所有逻辑回合 `contentKey` 在课程内唯一（`<courseId>-<两位序号>`），以支持 `setCardCount` 的池内回找。

### 5.2 各模板交互

#### `logicMatch` 配一配（拖到对应卡片）

- 布局：上方居中 1 张大提示卡（`promptCards.first`，可拖）；下方一行选项卡（数量 = 当前 `cardCount`，2/3/4）。
- 交互：提示卡 `Draggable<CardInfo>`；选项卡是 `DragTarget<CardInfo>` **且**可点击。任何选项都接受落点（不拒绝、不吸附即判），落点或点击 → `engine.submitAnswer(TapAnswer(option))`。
- 反馈：✓ / ✗ 用 `VerdictBadge` 锚定在该选项卡上（`args.verdict` + 本次 `_picked` 选项）；回合切换（`!identical(oldWidget.round, widget.round)`）清 `_picked`。
- 提示：`hintVisible` 时正确选项闪烁高亮（复用 `HintAnimationMixin`）。
- 卡片数：`supportsCardCount = true`；切换走 `RoundEngine.setCardCount`（只重采样后续回合的 `questionCards`）。

#### `logicChoice` 选一选（听问题点选项）

- 布局：`promptCards` 非空时，在选项卡上方居中展示：`promptStyle=single` → 单张大图（≤ 220）；`row` → 一行横排；`pattern` → 一行横排序列卡 + 末尾一个虚线圆角「?」占位框。下方一行选项卡（尺寸/样式同 `TapSelectTemplate` 的 `_AnswerCard` 200×220）。
- 交互：点选项 → `TapAnswer(option)`（判定、防抖、提示闪烁、✓/✗ 锚定同 `TapSelectTemplate`）。
- 卡片数：不支持（选项数由题目数据决定：是/否题为 2 张，其余一般 4 张）。

#### `logicClassify` 分一分（拖到筐里）

- 布局：上方一行 2–3 个筐（大圆角容器：`CardImage`（有 url 时）+ 筐名 label）；下方物品卡池（每张物品卡 `Draggable`）。
- 交互：把物品卡拖到任一筐（`DragTarget` 接受所有物品）→ 物品从卡池移入该筐显示；**所有物品都放完时**计算 `allCorrect`（每个物品 `card.extra['bin'] == 所放筐.label`）并 `engine.submitAnswer(VerdictAnswer(correct: allCorrect))`。
- 反馈：判对 → 各筐叠加 ✓，900ms 后下一题；判错 → 显示 ✗，700ms 引擎解锁（`args.verdict` 回到 null）后**清空摆放**（物品全部回卡池）重来。回合切换清空摆放。
- 提示：`hintVisible` 时，把每个未放物品的**正确筐**高亮（橙色边框）。
- 不支持卡片数。

#### `logicOrder` 排一排（把卡片按顺序排好）

- 布局：上方一排 N 个带序号（1..N）的空槽；下方乱序卡池（`questionCards`）。
- 交互：把卡拖到空槽（`DragTarget`，空槽才接受），或**点击卡池中的卡**自动填入最左空槽；点击已填槽可取出放回卡池。N 个槽都填满 → `engine.submitAnswer(SequenceAnswer(orderedIndexes: [各槽卡片在 questionCards 的下标], orderedLabels: [各槽 label]))`。
- 反馈：判对 → 各槽 ✓ 后下一题；判错 → ✗ 后 700ms 解锁并**清空全部槽**重来。回合切换清空。
- 提示：`hintVisible` 时，每个空槽内显示该位置正确答案卡的淡色缩略图。
- 不支持卡片数。

#### `logicMemory` 记一记（记住卡片，找出不见的那一张）

- 两阶段状态机（`StatefulWidget`，按 `round` 变化重置；`dispose` 取消计时器）：
  1. **记住阶段**：居中展示 `promptCards` 全部卡片（一排）+ 文案「记住它们哦」，持续 `extra['showMs']`（缺省 2000ms）；期间不渲染选项卡、不接受作答。
  2. **提问阶段**：隐藏 promptCards；改为展示「promptCards 中除被藏卡外的其余卡 + 一个『?』空位」；下方展示 `questionCards` 选项（2–4 张，尺寸/样式同 `_AnswerCard`）。点选项 → `TapAnswer(option)`。
- 被判正确后、下一题前保持提问阶段即可（由引擎 900ms 后切题）；错误反馈 ✓/✗ 锚定在选项上。
- 提示：`hintVisible` 时正确选项闪烁高亮。
- 不支持卡片数。

### 5.3 判定与引擎扩展

1. `lib/features/training/engine/answer_payload.dart` 新增：
   ```dart
   /// 模板自行判定的整组结果（分一分等）。
   class VerdictAnswer extends AnswerPayload {
     const VerdictAnswer({required this.correct});
     final bool correct;
   }
   ```
2. `judging.dart` 的 `judgeRound`：在 `PromptAnswer` 分支之后加
   `if (payload is VerdictAnswer) return payload.correct ? AnswerVerdict.correct : AnswerVerdict.incorrect;`（不读 `answerType`）。
3. `SessionAssembler.applyCardCount` 改为**模板白名单**：
   ```dart
   static const Set<String> cardCountTemplateKeys = {'tapSelect', 'listenTap', 'logicMatch'};
   static bool supportsCardCount(TrainingRound round) =>
       cardCountTemplateKeys.contains(round.templateKey);
   // applyCardCount 开头：if (!supportsCardCount(round)) return round;
   ```
   （取代现有 `answerType == AnswerType.region` 判断；`sayWord` 单卡本就不受影响。）`RoundEngine.setCardCount` 的循环里 `if (!SessionAssembler.supportsCardCount(round)) continue;`。
4. `TrainingRound.promptCards` 新字段（见 §5.1）。
5. `PracticeCourse` 新增 `template`（String，缺省 `''`；`fromJson` 读 `template`）：领域 1/3 为空，领域 2 为五个模板 id 之一。
6. 新增 `lib/features/practice/practice_logic_template.dart`：
   ```dart
   enum LogicTemplate {
     match('logicMatch', '配一配', '把上面的卡片拖到对应的卡片上', ...),
     choice('logicChoice', '选一选', '听问题，点一张卡片', ...),
     classify('logicClassify', '分一分', '把卡片拖到对应的筐里', ...),
     order('logicOrder', '排一排', '把卡片按顺序排好', ...),
     memory('logicMemory', '记一记', '记住卡片，找出不见的那一张', ...);
     // id / title / description / icon；byId(String) → LogicTemplate?；supportsCardCount => this == match
   }
   ```

## 6. 领域 2 30 门课程（模板 / 内容）

### 6.1 课程表

| courseId | 课程名 | 模板 | 题数 | 内容与素材 |
|---|---|---|---|---|
| 20101 | 相同配对 | logicMatch | 10 | 自动：任意卡片集抽词；提示 = 词卡，选项 4 = 同图卡 + 3 异图卡。题「哪一张和它一样？」 |
| 20102 | 相似配对 | logicMatch | 10 | 自动：提示 = 某词，正确 = **同卡片集**另一词，干扰 = 其他集；题「哪一张和它是一类？」 |
| 20103 | 影子配对 | logicMatch | 10 | 提示 = 彩色词卡，选项 = 剪影图（`sil_<wordId>.png`，新生成，剪影池 = 动物 13 + 交通工具 8 = 21 词）；题「哪一张是它的影子？」 |
| 20104 | 分类 | logicClassify | 10 | 2 筐各 2–3 物品；筐对（水果/蔬菜、动物/交通工具、食物/玩具、衣物/文具、家用电器/家具、植物/乐器、饮品/日常用品、植物/自然物…）。题「把卡片分一分」 |
| 20105 | 肯定与否定 | logicChoice | 10 | prompt = 被问卡；题「这是<名称>吗？」；选项 = 是的（`answer_yes.png`）/ 不是（`answer_no.png`）；5 题是 + 5 题不是；`promptStyle=single` |
| 20106 | 排序 | logicOrder | 10 | 数字连续 4–5 个（一~四、二~五、…、六~九 / 一~五…）、时间（早上 中午 下午 晚上）、季节（春天 夏天 秋天 冬天）、时间词（昨天 今天 明天）；题「按顺序排一排」 |
| 20107 | 反义词 | logicChoice | 8 | prompt = 题干词卡；题「<词>的反义词是什么？」；词对：左-右、上-下、前-后、上面-下面、里面-外面、前面-后面、早上-晚上、昨天-明天；选项 4 取自 direction/space/time |
| 20108 | 找规律 | logicChoice | 10 | `promptStyle=pattern`；ABAB / AABB / ABCABC 图案（形状/颜色/水果/动物/交通工具）；题「接下来是什么？」；选项 3 张 |
| 20109 | 怎么办 | logicChoice | 10 | 情景题（无 prompt 图）：下雨了→雨伞、天黑了→手电筒、手脏了→洗手、冷了→穿衣、饿了→吃饭、渴了→喝水、困了→睡觉、头发乱了→梳头、脸脏了→洗脸、牙齿脏了→刷牙；选项 4 张 |
| 20110 | 吃什么 | logicChoice | 6 | 熊猫→竹子、兔子→胡萝卜、猴子→香蕉、猫→鱼、牛→草、鸭子→鱼；选项 4 张 |
| 20111 | 住哪里 | logicChoice | 6 | 小鸟→树上、小鱼→河里、蜜蜂→花朵、熊猫→森林、小狗→房子、牛→草地；选项 4 张 |
| 20112 | 物品功能配对 | logicMatch | 8 | 牙刷→刷牙、梳子→梳头、毛巾→洗脸、香皂→洗澡、勺子→吃饭、杯子→喝水、雨伞→下雨、钥匙→锁；题「它是做什么用的？」 |
| 20113 | 物品所属权 | logicMatch | 8 | 奶瓶→宝宝、领带→爸爸、口红→妈妈、拐杖→爷爷、眼镜→奶奶、书包→姐姐、娃娃→妹妹、机器人→哥哥；题「这是谁的？」；选项 = 人物卡（person 9 词）；新词 5（§6.3） |
| 20114 | 事物的来源 | logicMatch | 7 | 牛奶→牛、鸡蛋→鸡、羊毛→羊、蜂蜜→蜜蜂、面包→小麦、米饭→水稻、果汁→橘子；题「它来自哪里？」；新词 6（§6.3） |
| 20115 | 职业相关联 | logicMatch | 7 | 医生→医院、老师→学校、消防员→消防车、厨师→餐厅、司机→公交车、警察→警车、农民→蔬菜；题「哪个和它有关系？」；新词 1（§6.3） |
| 20116 | 找不同 | logicChoice | 10 | 选项 4 张：3 张相同卡 + 1 张不同卡；题「哪一个不一样？」 |
| 20117 | 找不一类 | logicChoice | 10 | 选项 4 张：3 张同类 + 1 张异类；题「哪个不是<类别名>？」（水果/动物/交通工具/玩具/蔬菜/衣物/食物/乐器/文具/家用电器… 取卡片集名） |
| 20118 | 什么不见了 | logicMemory | 10 | 3 张同集卡展示 2000ms → 藏 1 张；题「什么不见了？」；选项 3 张（被藏卡 + 2 干扰） |
| 20119 | 方位 | logicChoice | 8 | prompt = 合成场景图 `scene_fangwei_1..8.png`（新生成，§6.4），`promptStyle=single`；题「它在哪里？」；选项 4 张 = 空间概念卡（space 8 词：上面/下面/里面/外面/前面/后面/旁边/中间） |
| 20120 | 哪里错了 | logicChoice | 8 | prompt = 用错的物品卡；题「用<错物><错事>，应该用什么？」（如「用梳子刷牙，应该用什么？」）；选项 4 张物品卡：正确项依次为 牙刷、梳子、毛巾、勺子、铅笔、香皂、帽子、杯子 + 3 干扰 |
| 20121 | 高阶分类 | logicClassify | 10 | 3 筐，6–8 物品/题 |
| 20122 | 分类对应(初阶) | logicClassify | 10 | 2 筐，4 物品/题 |
| 20123 | 分类对应(中阶) | logicClassify | 10 | 3 筐，6 物品/题 |
| 20124 | 分类对应(高阶) | logicClassify | 10 | 3 筐，8 物品/题 |
| 20125 | 逻辑推理(初阶) | logicChoice | 10 | 1 步音频情景题（选项图：水果/动物/人物/数字/文具卡） |
| 20126 | 逻辑推理(中阶) | logicChoice | 10 | 2 步比较 / 简单加减情景题（图：人物/动物/数字卡） |
| 20127 | 逻辑推理(高阶) | logicChoice | 10 | 3 步 / 混合加减情景题（图：动物/人物/数字卡） |
| 20128 | 形状空间(初阶) | logicChoice | 10 | 形状基础题（选项图：shape / number / daily 卡） |
| 20129 | 形状空间(中阶) | logicChoice | 10 | 边/角数量与简单组合（选项图：shape / number 卡） |
| 20130 | 形状空间(高阶) | logicChoice | 10 | 形状拼合 / 观察推理（选项图：shape / build 卡） |

- 「题数」为设计目标；实现可在 ±2 内调整，但每门课题池 ≥ 6 题，所有题的 `questionString` 必填（非空、带标点或问号）、`questionAudio` 路径必填。
- 20125–20130 的题目按上表「出题口径」自编情景句 + 图片选项，内容落在 `tools/logic_course_data.py` 的题目表里（唯一数据源）；题干要口语化、每个情景只问一个明确问题，选项 3–4 张且恰 1 张正确。
- 每门课 `icon`：由数据表指定为该课题池中的一张代表卡图（沿用「不复制竞品图标」口径）。

### 6.2 `logic.json` 结构

`assets/content/courses/logic.json`（由工具生成）：

```json
{
  "courses": [
    {
      "courseId": "20101",
      "rounds": [
        {
          "templateKey": "logicMatch",
          "contentKey": "20101-01",
          "questionString": "哪一张和它一样？",
          "questionAudio": "assets/audio/courses/logic_<hash10>.mp3",
          "promptCards": [
            {"label": "手套", "url": "assets/content/cards/cloth_shoutao.png"}
          ],
          "questionCards": [
            {"label": "手套", "url": "assets/content/cards/cloth_shoutao.png", "isCorrect": true},
            {"label": "帽子", "url": "assets/content/cards/cloth_maozi.png"},
            {"label": "袜子", "url": "assets/content/cards/cloth_wazi.png"},
            {"label": "围巾", "url": "assets/content/cards/cloth_weijin.png"}
          ],
          "answerType": "stringEqual"
        }
      ]
    }
  ]
}
```

- 每条 `rounds[i]` 即 `TrainingRound.fromJson` 可解析的 map：`templateKey / contentKey / questionString / questionAudio / promptCards / questionCards / destCards / answerType`，外加模板所需的顶层额外键（`answerSequence`、`showMs`、`promptStyle`）——这些键由 `TrainingRound.fromJson` 原样收进 `extra`。
- `logicClassify` 物品卡的 `"bin"`、筐卡放在 `destCards`；`logicOrder` 的 `extra['answerSequence']` 为正确顺序 `label` 列表；`logicMemory` 的 `questionCards` 中被藏卡 `isCorrect: true` 且其 label 是 `promptCards` 之一。
- `2.json` 中每门课：`{ "courseId": "20101", "name": "相同配对", "icon": "assets/content/cards/cloth_shoutao.png", "template": "logicMatch", "wordIds": [] }`（领域 2 课程无 `wordIds`）。

### 6.3 新增词（领域 2，共 12 词：所属权 5 + 来源 6 + 职业 1；另 §4.3 的 6 词）

| 集 | wordId | 名称 | 用在哪 |
|---|---|---|---|
| own | own_naiping | 奶瓶 | 20113 物品所属权 |
| own | own_lingdai | 领带 | 20113 |
| own | own_kouhong | 口红 | 20113 |
| own | own_guazhang | 拐杖 | 20113 |
| own | own_yanjing | 眼镜 | 20113 |
| src | src_ji | 鸡 | 20114 事物的来源 |
| src | src_yang | 羊 | 20114 |
| src | src_mifeng | 蜜蜂 | 20114 |
| src | src_xiaomai | 小麦 | 20114 |
| src | src_shuidao | 水稻 | 20114 |
| src | src_yangmao | 羊毛 | 20114 |
| job | job_jingche | 警车 | 20115 职业相关联 |

- 计入 `tools/course_catalog_data.py` 的 `NEW_WORDS`（`EXPECTED_NEW_WORDS` 272 → 272 + 6 + 12 = **290**）与 `assets/content/courses/words.json`；图卡 + 词音走 `fetch_course_cards.py` / `gen_course_audio.py` 现有管线。
- 这些新词只作为领域 2 题目素材（不进领域 1/3 课程卡片集）；`words.json` 里照常登记，领域 2 不依赖 `resolvePracticeCourse`。

### 6.4 领域 2 素材生成

1. **剪影图**：`tools/gen_logic_images.py` 读取 `assets/content/cards/<wordId>.png`（透明底 PNG），按 alpha/非白像素生成 500×500 深色（`#37474F`）剪影 `assets/content/cards/sil_<wordId>.png`；词池 = 动物 13 + 交通工具 8 = 21 词。影子配对题目里选项用剪影图，label 仍是原词名。
2. **是 / 否选项图**：`assets/content/cards/answer_yes.png`（绿色 ✓）、`answer_no.png`（红色 ✗），500×500 白底，PIL 绘制；label 分别为「是的」「不是」。
3. **方位合成场景图** `assets/content/cards/scene_fangwei_1..8.png`（500×500 白底，PIL 用现有透明卡图缩放拼贴）：
   1. 猫在桌子上面（`animal_mao` + `furniture_zhuozi`）→ 上面
   2. 猫在桌子下面 → 下面
   3. 苹果在碗里面（`fruit_pingguo` + `daily_wan`）→ 里面
   4. 苹果在碗外面 → 外面
   5. 狗在房子前面（`animal_gou` + `build_fangzi`）→ 前面
   6. 狗在房子后面 → 后面
   7. 猫在狗旁边 → 旁边
   8. 球在中间（两侧积木/盒子 + `daily_qiu`）→ 中间
4. **题目语音**：`tools/gen_logic_audio.py`：读 `logic.json` 里所有 `questionString`，按文本哈希去重，用 edge-tts 晓晓 `-10%` 生成并静音裁剪到 `assets/audio/courses/logic_<hash10>.mp3`（与 `tools/gen_course_audio.py` 同一管线；幂等、`--force`、逐条失败不中断）；把路径写回 `logic.json`。工具在生成 `logic.json` 时也可先占位路径再生成音频。
5. **生成工具**：
   - `tools/logic_course_data.py`：领域 2 唯一数据源——每门课的 `template`、`icon`、题池定义（自动题用的卡片集/词池 + 手工题表）。
   - `tools/gen_logic_courses.py`：生成 `assets/content/courses/logic.json` 并校验（§8 的静态约束），自动题按固定随机种子生成（可复现）。
   - `tools/gen_logic_images.py`、`tools/gen_logic_audio.py` 如上。
   - 生成后把新图拼 contact sheet 抽查。

## 7. 代码改造

### 7.1 模型与仓库

- `lib/content/models/practice_course.dart`：`PracticeCourse` 新增 `template`（String，默认 `''`，`fromJson` 读 `template`）。
- `lib/content/models/training_round.dart`：新增 `promptCards`（`List<CardInfo>`，默认 `const []`），`fromJson` 读 `promptCards` / `promptCard`，`copyWith` 保留。
- `lib/content/models/practice_course.dart` 的 `CourseCatalog` 新增 `logicRounds`（`Map<String, List<TrainingRound>>`，按 courseId）与 `LogicRoundsOf(String courseId)`；`AssetCourseCatalogRepository.load()` 额外加载 `assets/content/courses/logic.json` 解析成 `TrainingRound` 列表（缺文件时为空表，不破坏旧测试 fake）。
- `lib/features/practice/practice_domain.dart`：
  - `logic` 领域：`template` 改为 `null`；新增 `bool get usesLogic => this == logic;`；`hasContent => template != null || usesLogic`。
  - 现有 `usesCourses` 不变（1/2/3 为 true）。
- `lib/features/practice/practice_logic_template.dart`（新）：`LogicTemplate` 枚举（id / title / description / icon；`byId`；`supportsCardCount`）。
- `lib/features/practice/practice_logic_rounds.dart`（新）：
  ```dart
  /// 逻辑课题池 → CourseRoundSet（categoryId = courseId；roundPool = 题目原样）。
  CourseRoundSet buildLogicRounds({required String courseId, required List<TrainingRound> rounds});
  /// 逻辑会话 TrainingConfig：general、selectedContents = 全部 contentKey、cardCount 默认 3。
  TrainingConfig logicTrainingConfig({required String courseId, required List<TrainingRound> rounds, int cardCount = 3});
  ```

### 7.2 练习首页（`practice_home_screen.dart`）

- 课程卡新增「逻辑课」分支（`course.template.isNotEmpty`）：
  - 可用性 = `catalog.logicRoundsOf(course.courseId)` 非空；不可用置灰 + 点击 toast「内容准备中」。
  - 第二行计数文案改为 `N 题`（N = 题池题数）；词汇课程仍为 `N 个词`。
  - 点击 → `context.push('/practice/2/${course.courseId}/session')`（领域 2 直接进会话，不走选内容页）。
- 领域 1/3 行为不变（36 / 33 门课程网格、可用词数、停用词规则）。

### 7.3 选内容页与会话页

- `practice_select_screen.dart`：若 `domain.usesLogic`（或 `domain == logic`）→ 在页面内重定向到 `/practice/2/<categoryId>/session`（post-frame `context.go`，不渲染选词 UI）。
- `practice_session_screen.dart`：
  - 领域 2 分支：等词库 + 课程目录加载；取 `catalog.findCourse(2, categoryId)`；找不到 / `LogicTemplate.byId(course.template) == null` / 题池为空 → `_MessageView('内容准备中', onBack: _exitToHome)`。
  - 启动：`buildLogicRounds` + `logicTrainingConfig` → `_sessionEngine.start(pool:…, config:…, settingSaved: true, lightFeedback: true, toast: _toast)`；`_cardCount` 默认 3，`onCardCountChanged` → `_changeCardCount`（`setCardCount`）。
  - `PracticeScaffold` 传新的 `method`（见 §7.4）：`categoryName = course.name`；`method = PracticeMethod.fromLogic(logicTemplate)`。
  - 领域 1/3/6 分支不变（仅适配 `practice` 壳的 `method` 参数）。
- `practice_scaffold.dart`：
  - 把 `template: PracticeTemplate` 参数替换为 `method`（内部小类 `PracticeMethod`：`title`、`supportsCardCount`、`modePrefix`（顶栏题干前是否加「泛化：/教学：」）、`listenPrompt`（listenTap 的固定题干「听一听，点一点」）、`teachCard`（教学(初)示范卡））。由 `PracticeTemplate` 与 `LogicTemplate` 各提供工厂构造；领域 1/3/6 行为不变。
  - `_TopBar`：左「`$categoryName · ${method.title}`」；中 `method.modePrefix ? '$modeLabel：$question' : question`（逻辑题型不加前缀，`question = round.questionString`）；右 `第 x/${N} 题` + 卡片数选择器（`method.supportsCardCount`）。
  - `_TeachCardGate` 仅当 `method.teachCard && mode == teachEasy` 启用（逻辑题型恒 false）。
- `practice_scaffold.dart` 的 `sayWord` 特例保持（`round.templateKey == sayWord.id`）。逻辑题型走通用注册表分派。

### 7.4 模板注册与引擎

- `template_registry.dart`：`withDefaults()` 注册 `LogicMatchTemplate`、`LogicChoiceTemplate`、`LogicClassifyTemplate`、`LogicOrderTemplate`、`LogicMemoryTemplate`（5 个新模板实现 §5）。
- `answer_payload.dart` / `judging.dart` / `session_assembler.dart` / `round_engine.dart`：按 §5.3。

### 7.5 工具链

- `tools/course_catalog_data.py`：`COURSES` 按 §3/§4 重写（领域 1 36、领域 2 30、领域 3 33；领域 2 行带模板 id 与图标词，无卡片集）；`NEW_WORDS` 增 §4.3 `home` 6 词与 §6.3 12 词；`CARD_SETS` 增 `home`。
- `tools/gen_course_catalog.py`：`EXPECTED_COUNTS = {1: 36, 2: 30, 3: 33}`、`EXPECTED_NEW_WORDS = 290`；领域 2 输出 `template` 且 `wordIds: []`（不做卡片集校验）；领域 1/3 仍校验卡片集与图标词。
- 新工具见 §6.4。
- `README.md` 练习模块口径同步（领域 2 新题型、课程数量 36/30/33）。

## 8. 测试计划

1. **`test/practice_course_catalog_test.dart`（改写）**
   - 课程数量与 ID：领域 1 = 36（`10101`…`10136`）、领域 2 = 30（`20101`…`20130`）、领域 3 = 33（`30101`…`30133`）；名称列表与 §3 的竞品名单逐一相等（常量表断言）；`ofDomain(6)` 空。
   - 领域 1/3：`wordIds` ≥ 2、图标/每词图卡+词音可 `rootBundle.load`；图标词在卡片集内；领域 3 与领域 1 同名课程 `wordIds` 相同。
   - 领域 2：每门课 `template` ∈ `LogicTemplate` id；`logicRoundsOf(courseId)` ≥ 6。
   - 每个逻辑回合静态约束：`contentKey` 课程内唯一；`questionString` 非空；`questionAudio` 存在且可加载；`questionCards` 恰 1 张 `isCorrect`（match/choice/memory）或 `sequence` 的 `answerSequence` 与 `questionCards` label 集合相等（order）；`logicClassify`：2–3 筐、物品 ≥ 4、每物品 `extra['bin']` ∈ 筐 label 且各筐非空；`logicMemory`：`promptCards` = 3 张、正确选项 label 在 `promptCards` 中；所有卡片 url 与音频路径可加载；`logicMatch` 选项 ≥ 2 且 ≤ 4。
   - 既有「形状真实数据：心形 / 星形近音不同时候选」用例保留（10115 仍是形状、shape 集未变）。
2. **`test/practice_logic_templates_test.dart`（新）**：五个模板 widget 测试——
   - logicMatch：渲染提示卡 + 选项；拖正确选项判对（✓），点错选项判错（✗、mistakes 累计、解锁后可重试）；`hintVisible` 高亮正确项；`cardCount` 切换后下一题选项数变化。
   - logicChoice：渲染 promptCards（single/row/pattern 含「?」）；点正确/错误选项的判定与 ✓/✗ 锚定、提示闪烁。
   - logicClassify：拖物品到筐、全放完判对；放错一筐 → 判错、解锁后清空重来；提示高亮正确筐。
   - logicOrder：点卡入槽 / 拖入槽；填满提交判对；错序判错清空重来；提示显示缩略图。
   - logicMemory：先展示 promptCards（pump `showMs` 前不显示选项），到时显示「其余卡 + ?」与选项；点对判对。
3. **`test/judging_test.dart` / `session_assembler_test.dart` / `round_engine_test.dart` 增**：`VerdictAnswer` 判对/判错；`applyCardCount` 对 `logicClassify / logicOrder / logicMemory / logicChoice` 原样返回、对 `logicMatch` 生效；`TrainingRound.fromJson` 解析 `promptCards`。
4. **`test/practice_home_test.dart`（更新）**：领域 2 显示 30 门新课程名，卡片计数为 `N 题`；点课程直达 `/practice/2/<id>/session`（不经过选内容页）；领域 1 新名称（如 10105 生活用品、10116 居家场所、10133 质地…）与领域 3 33 门；停用词规则只影响领域 1/3；布局用例沿用。
5. **`test/practice_session_test.dart` / `practice_select_test.dart` / `practice_feedback_test.dart`（更新）**：领域 2 会话跑通 5 个模板各一条（如 20117 找不一类、20101 相同配对、20104 分类、20106 排序、20118 什么不见了）→ 结算（再练一次 / 返回练习，「换内容」不显示）；齿轮在领域 2 回练习首页；旧 dragDrop 领域 2 用例改写或移至领域 1/3 词库场景；fake 目录数据同步（`test/support/test_data.dart`）。
6. **`test/practice_domain_test.dart`（更新）**：`logic.template` 为 null、`logic.usesLogic` true、`logic.hasContent` true。
7. **`test/practice_logic_rounds_test.dart`（新）**：`buildLogicRounds` / `logicTrainingConfig`（selectedContents = 全部 contentKey、mode general、cardCount），`buildLogicRounds` 空池处理。
8. 回归：`flutter analyze` 0 issue、`flutter test --concurrency=1` 全绿、`flutter build apk --debug` 成功。

## 9. 验收标准

1. 练习首页领域 1 显示竞品当前的 36 门（蔬菜…方向）、领域 2 显示 30 门（相同配对…形状空间(高阶)）、领域 3 显示 33 门（蔬菜…安全标识），名称与顺序与 §3 完全一致。
2. 领域 1 / 3 随机点课程可进入「请选择训练内容」→ 会话 → 结算，词卡来自新映射的卡片集；「居家场所」有 6 个词（客厅/卧室/厨房/卫生间/阳台/书房）图音可加载。
3. 领域 2 点课程直接进会话；5 类题型（配一配/选一选/分一分/排一排/记一记）交互、判定、提示、重试、结算均符合 §5；`配一配` 可切换 2/3/4 张并影响下一题选项数。
4. 领域 2 每门课会话题数 = 该课题池题数、题干语音可播放、✓/✗ 锚定正确；不写训练记录。
5. 领域 6 仍 8 类词库类别；领域 4/5/7 仍空态；现有 8 类 67 词日常闭环不受影响。
6. `flutter analyze` clean、`flutter test` 全绿、debug APK 可构建。

## 10. 风险与取舍

| 风险 | 应对 |
|---|---|
| 领域 2 题目自编，内容量大（约 270 题 + 约 150 条题干语音去重） | 自动题（配对/找规律/找不同/找不一类/分类/排序/记一记）由脚本按卡片集生成，固定种子可复现；只对情景题（怎么办/吃什么/住哪里/反义词/哪里错了/推理/形状空间/物品功能等）写数据表；生成器校验格式与资源存在 |
| 领域 2 新题型模板 UI 交互复杂（拖拽/计时） | 每模板独立 widget 测试 + 复用现有 `CardImage`/`VerdictBadge`/`HintAnimationMixin`/`orderedCards`；轻反馈与解锁语义走现有引擎不新增状态机 |
| `applyCardCount` 白名单改动影响既有 tapSelect/listenTap/sayWord | 白名单包含原有两个 + logicMatch；`sayWord` 单卡本就不变；测试覆盖既有用例 |
| 剪影 / 合成场景图质量 | PIL 生成后拼 contact sheet 人工抽查；合成素材用现有透明底 500px 卡图缩放拼贴 |
| 新词 ARASAAC 无合适图 | 沿用 `fetch_course_cards.py` 的搜索词覆盖 / 置顶 / emoji 兜底表；生成后抽查 |
| 领域 3 从 35 门改为 33 门 | 按竞品当前界面 33 张为准；旧 `30134/30135` 相关测试同步删改 |
| 题型/课程枚举与现有测试耦合 | `practice_domain_test` / `practice_home_test` / `practice_select_test` / `practice_session_test` 同步更新（§8） |

## 11. 文件清单

### 11.1 新增

- `lib/features/practice/practice_logic_template.dart`
- `lib/features/practice/practice_logic_rounds.dart`
- `lib/features/training/templates/logic_match/logic_match_template.dart`
- `lib/features/training/templates/logic_choice/logic_choice_template.dart`
- `lib/features/training/templates/logic_classify/logic_classify_template.dart`
- `lib/features/training/templates/logic_order/logic_order_template.dart`
- `lib/features/training/templates/logic_memory/logic_memory_template.dart`
- `assets/content/courses/logic.json`
- `assets/content/cards/`：`home_*.png`（6）、`own_*.png`（5）、`src_*.png`（6）、`job_jingche.png`、`sil_*.png`（21）、`answer_yes.png`、`answer_no.png`、`scene_fangwei_1..8.png`
- `assets/audio/words/home_*.mp3`（6）等新词词音；`assets/audio/courses/logic_*.mp3`（题干语音）
- `tools/logic_course_data.py`、`tools/gen_logic_courses.py`、`tools/gen_logic_audio.py`、`tools/gen_logic_images.py`
- 测试：`test/practice_logic_templates_test.dart`、`test/practice_logic_rounds_test.dart`

### 11.2 修改

- `tools/course_catalog_data.py`、`tools/gen_course_catalog.py`
- `assets/content/courses/{1,2,3}.json`、`words.json`（重生成）
- `lib/content/models/practice_course.dart`、`lib/content/models/training_round.dart`、`lib/content/course_catalog_repository.dart`
- `lib/features/practice/practice_domain.dart`、`practice_home_screen.dart`、`practice_select_screen.dart`、`practice_session_screen.dart`、`practice_scaffold.dart`
- `lib/features/training/engine/answer_payload.dart`、`judging.dart`、`session_assembler.dart`、`round_engine.dart`、`template_registry.dart`
- `README.md`、`assets/content/cards/ATTRIBUTION.md`（新卡署名口径）
- 测试：`test/practice_course_catalog_test.dart`、`practice_home_test.dart`、`practice_select_test.dart`、`practice_session_test.dart`、`practice_feedback_test.dart`、`practice_domain_test.dart`、`practice_courses_test.dart`、`judging_test.dart`、`session_assembler_test.dart`、`round_engine_test.dart`、`test/support/test_data.dart`
