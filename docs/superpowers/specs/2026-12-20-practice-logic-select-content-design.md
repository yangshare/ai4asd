# 领域 2 逻辑思维「先选训练内容」页设计规格（对齐竞品）

- 日期：2026-12-20
- 状态：已评审（用户确认按竞品结构对齐）
- 取代：`docs/superpowers/specs/2026-12-19-practice-logic-courses-design.md` 中「领域 2 不做『选训练内容』页」「领域 2 课程卡点击直接进会话」「20108 仅 3 种规律 / 20119 8 个场景与题目」的口径；其余（题型模板、判定、无记录约定）沿用；引擎仅新增 `TrainingConfig.allowSingleContent` 以支持单题子内容。
- 部分被取代（2026-12-20）：`docs/superpowers/specs/2026-12-20-practice-logic-fangwei-place-design.md` 将 20119 方位从 logicChoice 4 组 × 2 题改为 logicPlace 拖拽落点 4 组 × 10 题；选择页/子内容流程与其余课程口径沿用本规格。
- 竞品依据：模拟器 `127.0.0.1:7555` 里 `com.aidekids.mm` 当前版本逻辑思维 30 门课程逐门实测（2026-12-20），关键截图存于 `build/recon/`（不入库）。

## 1. 背景与目标

**背景**：上一版把领域 2 的 30 门逻辑课全部做成「点课程卡 → 直接进会话」。实测竞品后确认：竞品逻辑思维并不是全部直达，而是**部分课程先进入「请选择训练内容」页**（单选一项子训练内容后再开始练习），其余课程才直达会话。

**竞品实测结果**：

1. **30 门课程中有 16 门会先进入「请选择训练内容」页**：

   | courseId | 课程名 | 竞品选择页选项（实测） |
   |---|---|---|
   | 20106 | 排序 | 51 个生活情景/排序题（喝水、刷牙、扫地…少到多、大到小、春夏秋冬…） |
   | 20107 | 反义词 | 20 个词对（长和短、粗和细…深色和浅色） |
   | 20108 | 找规律 | 8 种规律：ABAB / ABCABC / AABAAB / ABBABB / ABCDABCD / ABCCABCC / AABCAABC / AABBAABB |
   | 20114 | 事物的来源 | 32 个水果名（苹果、香蕉…甘蔗） |
   | 20119 | 方位 | 前后 / 左右 / 上下 / 里外 |
   | 20120 | 哪里错了 | 1~10题 / 11~20题 / 21~30题 / 31~40题 / 41~50题 |
   | 20121 | 高阶分类 | 23 个分类主题（冬天、夏天…金属） |
   | 20122 | 分类对应(初阶) | 17 条题干式选项 |
   | 20123 | 分类对应(中阶) | 17 条题干式选项 |
   | 20124 | 分类对应(高阶) | 19 条题干式选项 |
   | 20125 | 逻辑推理(初阶) | 17 条题干式选项 |
   | 20126 | 逻辑推理(中阶) | 17 条题干式选项（与 20123 实为同一批） |
   | 20127 | 逻辑推理(高阶) | 19 条题干式选项（与 20124 实为同一批） |
   | 20128 | 形状空间(初阶) | 17 条题干式选项 |
   | 20129 | 形状空间(中阶) | 22 个家用电器/电脑名 |
   | 20130 | 形状空间(高阶) | 26 条题干式选项 |

2. **其余 14 门点课程卡直接进会话**（无选择页）：20101 相同配对、20102 相似配对、20103 影子配对、20104 分类、20105 肯定与否定、20109 怎么办、20110 吃什么、20111 住哪里、20112 物品功能配对、20113 物品所属权、20115 职业相关联、20116 找不同、20117 找不一类、20118 什么不见了。

3. **选择页交互（实测）**：
   - 浅蓝底（取样 `#AEE5FE`），左上角黄色返回箭头，顶部居中标题「请选择训练内容」。
   - 粉色圆角胶囊，一行 4–8 个（按文字长度自适应），可多行排列。
   - **单选**：点一项出现深色 ✓；再点另一项，✓ 移到新项（旧项取消）。
   - 右下角蓝色圆角「开始」按钮；未选任何项点「开始」弹出提示「最少选择 1 个哦！」，留在本页。
   - 点返回回到逻辑思维课程网格。
   - 进入会话后点右上齿轮，回到该选择页并**保留上次选中的那一项**。
   - 会话顶栏：20119 方位等操练型课程显示「教学模式：<题干> 第 1/10 题」；题干式单选课程（如 20125 逻辑推理(初阶) 只选一条题干）显示纯题干、无进度数字。

**目标**：把我们的领域 2 逻辑思维对齐成竞品结构——16 门有子内容的课程先进入「请选择训练内容」页（单选），选中哪一项就只练该项对应的题目；14 门无子内容的课程保持点卡直达。题面与素材仍使用我们自编的题库/模板（不复刻竞品场景题与插画）。

## 2. 范围

### 2.1 本期交付

1. 数据模型：`logic.json` 每门课新增可选 `contents` 列表（`id` / `label` / `roundKeys`）；`LogicContent` 模型与 `CourseCatalog.logicContentsOf`。
2. 数据与工具：`tools/logic_course_data.py` 增 `CONTENT_SPECS`（16 门）、`20108` 扩为竞品 8 种规律、`20119` 重组为 前后/左右/上下/里外 4 组 × 2 题；`tools/gen_logic_courses.py` 写出并校验 `contents`；`tools/gen_logic_images.py` 补 2 张「左右」方位场景图；重新生成 `logic.json`（与语音）。
3. 新页面 `LogicSelectScreen`：竞品样式单选胶囊 + 开始校验 + 回选记忆。
4. 路由与流程：`/practice/2/<courseId>` 渲染选择页（无子内容课仍重定向会话）；首页点有子内容的逻辑课 → 选择页，无子内容的 → 会话；会话路由 `?content=<id>` 过滤题池；齿轮 / 结算「换内容」回选择页并保留选中项；深链无 `content` 回到选择页。
5. 测试、README、旧规格标注、本规格与计划入库。

### 2.2 本期不做

- 不复刻竞品 300+ 条子内容对应的场景题/3D 摆放玩法/插画；题型仍为现有 5 个逻辑模板（配一配/选一选/分一分/排一排/记一记），`方位` 仍为「看场景图选方位词」的 `logicChoice`。
- 不做竞品的「教学模式/泛化模式」切换、进度「第 1/10 题」的题数放大（我们按选中子内容的实际题数出题，如 方位 2 题、题干式 1 题）。
- 其他 15 门有选择页的课程不扩充题目数量到竞品的规模；子内容按我们现有题池组织（见 §5）。
- 领域 1/3/6 的选内容页与 14 门直达逻辑课流程不变；领域 4/5/7 仍空态。
- 不写训练记录（沿用）。
- 竞品选择页长标签用省略号截断；我们的长题干标签同样截断显示，不换行。

## 3. 方案与取舍

- **方案 A（采用）——竞品结构对齐**：按竞品 16/30 分流；16 门课加单选「请选择训练内容」页；子内容按我们现有题池组织（方位、找规律、反义词、排序等按竞品概念分组，其余按题干/筐组合），选中哪项只练哪项；无子内容的 14 门直达不变。
- 方案 B——只给 20119 方位加选择页：改动最小，但其他 15 门有子内容的课仍与竞品不同，用户已明确要按竞品做，不采用。
- 方案 C——连同竞品全部 300+ 子项题目与场景插画一起复刻：涉及版权素材与数百道场景题，工作量与素材不可行，不采用。

## 4. 数据模型

### 4.1 `logic.json` 结构（新增 `contents`）

```json
{
  "courseId": "20119",
  "contents": [
    {"id": "20119-c1", "label": "前后", "roundKeys": ["20119-01", "20119-02"]},
    {"id": "20119-c2", "label": "左右", "roundKeys": ["20119-03", "20119-04"]},
    {"id": "20119-c3", "label": "上下", "roundKeys": ["20119-05", "20119-06"]},
    {"id": "20119-c4", "label": "里外", "roundKeys": ["20119-07", "20119-08"]}
  ],
  "rounds": [ ... ]
}
```

- 只有 16 门「先选训练内容」课程带 `contents`；其余 14 门不写该键（读取为空表）。
- `contents` 约束：非空；`id` 课程内唯一（形如 `<courseId>-c<n>`）；`label` 非空且课程内唯一；`roundKeys` 每个非空、引用本课程存在的回合；同一课程的 `roundKeys` 互不重叠且并集 = 该课程全部回合（不遗漏、不重复）。
- 回合本体不变（无新增字段）：`TrainingRound.fromJson` 无需改动。

### 4.2 Dart 模型与仓库

`lib/content/models/practice_course.dart`：

```dart
class LogicContent {
  const LogicContent({required this.id, required this.label, required this.roundKeys});
  final String id;
  final String label;
  final List<String> roundKeys;
  factory LogicContent.fromJson(Map<String, dynamic> json); // id/label 缺省空串并跳过；roundKeys 取字符串列表
}
```

- `CourseCatalog` 新增 `Map<String, List<LogicContent>> logicContents`（默认 `const {}`）与 `List<LogicContent> logicContentsOf(String courseId)`；`logicRoundsOf` 不变。
- `AssetCourseCatalogRepository.load()` 解析 `logic.json` 每门课的 `contents`（缺失/非法跳过，不抛错，沿用现有 `catch (_)` 容错）。

### 4.3 工具链

- `tools/logic_course_data.py`：
  - `PATTERN_SPECS` 扩为 8 种（与竞品选项同名）：
    `ABAB → ("ABAB","A")`、`ABCABC → ("ABCAB","C")`、`AABAAB → ("AABAA","B")`、`ABBABB → ("ABBAB","B")`、`ABCDABCD → ("ABCDABC","D")`、`ABCCABCC → ("ABCCABC","C")`、`AABCAABC → ("AABCAAB","C")`、`AABBAABB → ("AABBAA","B")`。
  - `AUTO_COURSES["20108"].params.modes` 改为 `["ABAB","ABCABC","AABAAB","ABBABB","ABCDABCD","ABCCABCC","AABCAABC","AABBAABB","ABAB","ABCABC"]`（10 题覆盖 8 种，其中 ABAB/ABCABC 各 2 题）。
  - `HAND_COURSES["20119"]` 重写为 8 题（见 §5.5），新增 `("scene", 9)` / `("scene", 10)` 两张场景图；不再使用 `space_pangbian` / `space_zhongjian` 作答案。
  - 新增 `CONTENT_SPECS = {courseId: [(suffix, label, [roundNo...]), ...]}` 覆盖需要自定义分组的课（20106、20107、20108、20114、20119、20121、20122、20123、20124）；另定义 `QUESTION_LABEL_COURSES = {"20120","20125","20126","20127","20128","20129","20130"}`，生成时每个回合一个子内容、`label` 直接取该回合 `questionString`。两集合合并 = 16 门，与竞品实测名单一致。
- `tools/gen_logic_courses.py`：
  - 对 16 门课生成 `contents`（`id = "<courseId>-<suffix>"`；`roundKeys = "<courseId>-<NN>"`）。`QUESTION_LABEL_COURSES` 的 suffix 用 `c1..c10`。
  - 校验：16 门均有 `contents`、其余 14 门无；§4.1 全部约束；`QUESTION_LABEL_COURSES` 的 `questionString` 课程内唯一；`CONTENT_SPECS` 引用的轮次编号不越界。
- `tools/gen_logic_images.py`：`SCENES` 增 `scene_fangwei_9.png`（猫在狗的左边）、`scene_fangwei_10.png`（猫在狗的右边）；新增 `scene_9` / `scene_10` 构建器（并排同基线：场景 9 猫左狗右、场景 10 狗左猫右；cat≈170px、dog≈210px）。其余 1–8 保留（7 旁边 / 8 中间 不再被 20119 引用但文件保留）。
- 重新执行：`python tools/gen_logic_courses.py`、`python tools/gen_logic_images.py --force`（或仅生成新场景）、`python tools/gen_logic_audio.py`。题干文本未新增（20119/20108 题干不变），音频哈希不变；如工具报告缺文件再补。

## 5. 16 门课程子内容定义

> `cu` 为子内容 id 后缀（`20119-c1`）；轮次为 1 起始的回合序号，映射到 `contentKey = "<courseId>-NN"`。

### 5.1 20106 排序（10 项，各 1 题）

| id | label | 回合 |
|---|---|---|
| c1 | 一~四 | 01 |
| c2 | 二~五 | 02 |
| c3 | 三~六 | 03 |
| c4 | 四~七 | 04 |
| c5 | 五~八 | 05 |
| c6 | 六~九 | 06 |
| c7 | 七~十 | 07 |
| c8 | 早上到晚上 | 08 |
| c9 | 春夏秋冬 | 09 |
| c10 | 昨天今天明天 | 10 |

### 5.2 20107 反义词（8 项，各 1 题）

`c1 左和右`(01)、`c2 上和下`(02)、`c3 前和后`(03)、`c4 上面和下面`(04)、`c5 里面和外面`(05)、`c6 前面和后面`(06)、`c7 早上和晚上`(07)、`c8 昨天和明天`(08)。

### 5.3 20108 找规律（8 项，10 题）

| id | label | 回合 |
|---|---|---|
| c1 | ABAB | 01, 09 |
| c2 | ABCABC | 02, 10 |
| c3 | AABAAB | 03 |
| c4 | ABBABB | 04 |
| c5 | ABCDABCD | 05 |
| c6 | ABCCABCC | 06 |
| c7 | AABCAABC | 07 |
| c8 | AABBAABB | 08 |

### 5.4 20114 事物的来源（7 项，各 1 题）

`c1 牛奶`(01)、`c2 鸡蛋`(02)、`c3 羊毛`(03)、`c4 面包`(04)、`c5 米饭`(05)、`c6 果汁`(06)、`c7 围巾`(07)。

### 5.5 20119 方位（4 项 × 2 题）——按竞品重组

| id | label | 回合 | 场景图 | 正确答案 | 选项（4 张） |
|---|---|---|---|---|---|
| c1 | 前后 | 01 | scene 5 狗在房子前面 | 前面 `space_qianmian` | 前面 / 后面 / 上面 / 下面 |
| | | 02 | scene 6 狗在房子后面 | 后面 `space_houmian` | 前面 / 后面 / 上面 / 下面 |
| c2 | 左右 | 03 | scene 9 猫在狗的左边（新） | 左 `direction_zuo` | 左 / 右 / 上 / 下 |
| | | 04 | scene 10 猫在狗的右边（新） | 右 `direction_you` | 左 / 右 / 上 / 下 |
| c3 | 上下 | 05 | scene 1 猫在桌子上面 | 上面 `space_shangmian` | 上面 / 下面 / 里面 / 外面 |
| | | 06 | scene 2 猫在桌子下面 | 下面 `space_xiamian` | 上面 / 下面 / 里面 / 外面 |
| c4 | 里外 | 07 | scene 3 苹果在碗里面 | 里面 `space_limian` | 里面 / 外面 / 上面 / 下面 |
| | | 08 | scene 4 苹果在碗外面 | 外面 `space_waimian` | 里面 / 外面 / 上面 / 下面 |

- 题干仍为「它在哪里？」（音频复用同一哈希文件）。
- 去掉原「旁边 / 中间」两题；`左右` 组答案卡使用现有 `direction_zuo`（左）/ `direction_you`（右）及 `direction_shang/direction_xia` 作干扰，不新增词卡/语音。
- 选项顺序在 `HAND_COURSES` 中固定书写、`gen_logic_courses.py` 原样输出（沿用现有手工题处理）。

### 5.6 20120 哪里错了（8 项，各 1 题，label=题干）

`QUESTION_LABEL_COURSES` 自动生成：`c1..c8` 的 `label` 依次为各回合 `questionString`（用梳子刷牙，应该用什么？…）。

### 5.7 20121 高阶分类（10 项，各 1 题，label=筐组合）

`水果、蔬菜、动物` / `食物、玩具、衣物` / `家用电器、家具、文具` / `交通工具、乐器、植物` / `水果、蔬菜、饮料` / `动物、交通工具、玩具` / `衣物、食物、家具` / `文具、乐器、家用电器` / `饮料、生活用品、植物` / `自然、建筑、季节`（回合 01–10）。

### 5.8 20122 分类对应(初阶)（10 项，各 1 题，label=筐组合）

`动物、食物` / `水果、玩具` / `交通工具、衣物` / `植物、文具` / `家用电器、天气` / `生活用品、乐器` / `场所、职业` / `建筑、自然` / `水果、蔬菜` / `动物、交通工具`（回合 01–10）。

### 5.9 20123 分类对应(中阶)（10 项，各 1 题，label=筐组合）

`水果、蔬菜、动物` / `食物、玩具、衣物` / `家用电器、家具、文具` / `交通工具、乐器、植物` / `水果、蔬菜、饮料` / `动物、交通工具、玩具` / `衣物、食物、家具` / `文具、乐器、家用电器` / `饮料、生活用品、植物` / `自然、建筑、天气`（回合 01–10）。

### 5.10 20124 分类对应(高阶)（10 项，各 1 题，label=筐组合）

同 20123 的 10 个筐组合（回合 01–10，物品数量为高阶配置）。

### 5.11 20125–20130 逻辑推理(初/中/高) 与 形状空间(初/中/高)（各 10 项，每项 1 题，label=题干）

`c1..c10` 的 `label` = 各回合 `questionString`（课程内唯一，已核对）。对应用户在竞品里看到的长题干胶囊；我们 UI 对长 label 单行省略号截断。

## 6. 页面与流程

### 6.1 `LogicSelectScreen`（新，`lib/features/practice/practice_logic_select_screen.dart`）

构造：`LogicSelectScreen({required String courseId, String? initialContentId})`。ConsumerState。

- 数据源：`courseCatalogProvider`（只依赖课程目录，不需要词库）。加载中 → 浅蓝底居中小菊花；错误 → 「加载失败：…」+ 重试（invalidate `courseCatalogProvider`）。
- 课程目录就绪后：
  - 课程不存在 / `template` 非法 / 题池为空 / `logicContentsOf(courseId)` 为空 → post-frame `context.go('/practice/2/$courseId/session')`（14 门直达课与旧数据走原直达路径；缺失/空池由会话页显示「内容准备中」）。
  - 否则渲染选择页（`contents` 只保留 `roundKeys` 与本课题池有交集的项，实际数据全部有交集）。
- 选择页 UI（对齐竞品截图）：
  - `Scaffold(backgroundColor: Color(0xFFAEE5FE))`；无 AppBar。
  - 顶部：左上返回按钮（Key `logic-select-back`，`Icons.arrow_back`，暖黄色）；居中标题「请选择训练内容」（黑色，约 30px）。
  - 中部：可滚动区域，`Wrap(spacing ≈ 14, runSpacing ≈ 14)` 排列粉色胶囊（Key `logic-content-<id>`）。胶囊：圆角 24、底色 `#F76C76`、白字约 18px、单行 `TextOverflow.ellipsis`、最大宽度约 260（长题干截断，仿竞品）；选中时在胶囊右侧叠加深色 ✓（`Icons.check`，Key `logic-content-check-<id>`）。
  - **单选**：点胶囊 `setState(_selectedId = content.id)`；未选点开始不改变选择。
  - 右下角：「开始」按钮（Key `logic-start`，蓝色圆角，宽约 150 高约 58，白字约 26px）。点击：`_selectedId == null` → `AppToast.show(context, '最少选择 1 个哦！')` 留在本页；否则 `context.push('/practice/2/$courseId/session?content=<id>')`。
  - 初始选择：`initialContentId` 命中某个 `content.id` 时预选中，否则无选中。
  - 返回：`context.canPop() ? context.pop() : context.go('/practice?domain=2')`。

### 6.2 路由与首页

- `lib/app/router.dart`：
  - `/practice/:domainId/:categoryId` 把 `state.uri.queryParameters['content']` 传入 `PracticeSelectScreen(initialContentId: ...)`。
  - `/practice/:domainId/:categoryId/session` 把 `state.uri.queryParameters['content']` 传入 `PracticeSessionScreen(logicContentId: ...)`。
  - 路由注释同步（领域 2 有子内容课先选训练内容）。
- `PracticeSelectScreen`：新增可选 `initialContentId`；`domain.usesLogic` 分支改为直接 `return LogicSelectScreen(courseId: widget.categoryId, initialContentId: widget.initialContentId)`（不再无条件重定向会话）。领域 1/3/6 逻辑不变。
- `PracticeHomeScreen._onLogicCourseTap`：题池非空后，读 `catalog.logicContentsOf(courseId)`：非空 → `push('/practice/2/<courseId>')`（先选训练内容）；为空 → `push('/practice/2/<courseId>/session')`（直达，保持现状）。卡片第二行仍显示总题数 `N 题`。

### 6.3 会话页（`PracticeSessionScreen`）

- 新增可选参数 `logicContentId`（来自查询参数 `content`）。
- 领域 2 分支：
  - `contents = catalog.logicContentsOf(courseId)`。
  - `contents` 非空：查找 `id == logicContentId` 的项；找不到（深链无参 / 非法 id）→ post-frame `context.go('/practice/2/$courseId')`（回选择页）；找到 → `rounds = rules whose contentKey ∈ content.roundKeys`（用 `practice_logic_rounds.dart` 新函数 `logicRoundsForContent(allRounds, content)`）；为空 → 「内容准备中」。
  - `contents` 为空：保持现有行为 `rounds = allRounds`（直达课）。
  - 用过滤后的 `rounds` 调 `_startLogicSession`（`logicTrainingConfig` 的 `selectedContents` 自动为该子内容回合；`再练一次` 继续用同一过滤题池）。
  - `PracticeScaffold.showChangeContent = contents.isNotEmpty`；`onBackToSelect` 指向 `_backToSelect`。
- **单题子内容放行**（builder check 发现）：`SessionAssembler._generalRounds` 现要求 `selectedContents.length >= 2`，而多数子内容只有 1 题（20106/20107/20114/20120/20121–20130 每项 1 题，20108 的 c3–c8 也 1 题）。处理：`TrainingConfig` 新增可选 `allowSingleContent`（默认 `false`，`copyWith` 保留）；`_generalRounds` 下限改为 `allowSingleContent ? 1 : 2`（0 个仍报原异常）；`logicTrainingConfig` 传 `allowSingleContent: true`。词库练习（领域 1/3/6）默认值不变，选内容页的「泛化 ≥2 / 教学 =1」UI 校验与现有 `session_assembler_test` 断言不变。
- `_backToSelect`（齿轮）：领域 2 且课程有 `contents` 且 `logicContentId` 命中 → `exitSession()` + `context.go('/practice/2/$courseId?content=<id>')`（回选择页并保留选中项）；否则沿用回练习首页 `/practice?domain=2`。
- 结算页：有子内容的课显示「换内容」（回选择页并保留选中）；直达课仍只有「再练一次 / 返回练习」。
- 顶栏/题型模板/引擎/判定不变。

### 6.4 边界与回退

| 入口 | 行为 |
|---|---|
| 首页点有 `contents` 的课 | 进 `/practice/2/<id>` 选择页 |
| 首页点无 `contents` 的课 | 直接进 `/practice/2/<id>/session`（现状） |
| 直接访问 `/practice/2/<id>`（有 contents） | 选择页（无预选） |
| 直接访问 `/practice/2/<id>?content=<cid>` | 选择页并预选该项 |
| 直接访问 `/practice/2/<id>/session`（有 contents，无 content） | 重定向回 `/practice/2/<id>` 选择页 |
| 直接访问 `/practice/2/<id>/session?content=<未知>` | 重定向回 `/practice/2/<id>` 选择页 |
| 直接访问 `/practice/2/<id>/session?content=<cid>` | 用该子内容题池开会话 |
| 会话齿轮（有 contents） | 停引擎，回 `/practice/2/<id>?content=<cid>` 选择页，该胶囊预选中 |
| 结算「换内容」（有 contents） | 同上回选择页 |
| 结算「再练一次」 | 同子内容题池重新开 |
| 选择页返回 | 可 pop 则 pop；否则 `/practice?domain=2` |
| 未选内容点开始 | toast「最少选择 1 个哦！」，停留在选择页 |
| 有 contents 但选中项题池为空（脏数据） | 「内容准备中」+ 返回 |

## 7. 文件清单

### 7.1 新增

- `lib/features/practice/practice_logic_select_screen.dart`
- `assets/content/cards/scene_fangwei_9.png`、`scene_fangwei_10.png`
- 测试：`test/practice_logic_select_test.dart`（新）
- 本规格与计划文档

### 7.2 修改

- `lib/content/models/practice_course.dart`（`LogicContent`、`CourseCatalog.logicContents`）
- `lib/content/course_catalog_repository.dart`（解析 `contents`）
- `lib/features/practice/practice_logic_rounds.dart`（`logicRoundsForContent` / `logicContentById`；`logicTrainingConfig` 传 `allowSingleContent: true`）
- `lib/features/training/engine/session_assembler.dart`（`TrainingConfig.allowSingleContent` 默认 false；`_generalRounds` 下限按该标志 1/2）
- `lib/features/practice/practice_select_screen.dart`（`initialContentId`、领域 2 分支委托）
- `lib/features/practice/practice_session_screen.dart`（`logicContentId`、过滤、齿轮/换内容、showChangeContent）
- `lib/features/practice/practice_home_screen.dart`（有子内容的课先走选择页）
- `lib/app/router.dart`（查询参数透传、注释）
- `tools/logic_course_data.py`、`tools/gen_logic_courses.py`、`tools/gen_logic_images.py`
- `assets/content/courses/logic.json`（重生成，含 `contents`）
- `README.md`（领域 2 流程口径）
- 旧规格 `docs/superpowers/specs/2026-12-19-practice-logic-courses-design.md`（顶部加「部分被取代」指针）
- 测试：`test/practice_course_catalog_model_test.dart`、`practice_course_catalog_test.dart`、`practice_logic_rounds_test.dart`、`practice_home_test.dart`、`practice_select_test.dart`、`practice_logic_session_test.dart`、`test/support/test_data.dart`（按需）

## 8. 测试计划

1. **目录模型/仓库**：`LogicContent.fromJson`；`CourseCatalog.logicContentsOf` 缺省空；仓库解析真实 `logic.json` 的 `contents`。
2. **真实数据约束**（`practice_course_catalog_test.dart`）：
   - 16 门课 `contents` 非空且 label 唯一；14 门直授课 `contents` 为空；
   - 每门课的 `roundKeys` 互不重叠、全部存在、并集 = 该课全部回合；
   - 20119 的 4 个 label 依次为 `前后 / 左右 / 上下 / 里外`，每组 2 题，答案依次 前面/后面、左/右、上面/下面、里面/外面，场景 9/10 可加载；
   - 20108 的 8 个 label 为 8 种规律且前 8 题模式与之一一对应（可断言 rounds promptCards 的 label 序列模式或 roundKeys）；
   - `QUESTION_LABEL_COURSES` 每门 10 项且 label=questionString。
3. **逻辑回合过滤**（`practice_logic_rounds_test.dart`）：`logicRoundsForContent` 保留顺序、只留指定 keys、未命中为空；`logicContentById` 命中/未命中；`logicTrainingConfig` 的 `allowSingleContent == true`；**1 题子内容**可完整 start/assemble（单题会话）。`session_assembler_test.dart` 增：`allowSingleContent=true` + 1 个 contentKey 成功；默认 `false` + 1 个仍抛「最少选择两个哦！」。
4. **选择页 widget 测试**（`practice_logic_select_test.dart`，使用含 `contents` 的 fake 目录）：
   - 选择页显示标题「请选择训练内容」与全部胶囊；默认无选中；点胶囊出现 ✓ 且单选（点第二项 ✓ 移动）；
   - 未选点「开始」→ toast「最少选择 1 个哦！」且仍停留在选择页；
   - 选中「前后」点开始 → 进入 `/practice/2/20119/session?content=20119-c1`，顶栏 `第 1/2 题`，只出现前后组的题；
   - `?content=20119-c2` 进入时预选「左右」；
   - 会话齿轮 → 回选择页且原胶囊仍选中；结算页出现「换内容」，点击回选择页保留选中；「再练一次」同题池重开；
   - 深链 `/practice/2/20119/session` 无 `content` → 重定向 `/practice/2/20119` 选择页；
   - 无 `contents` 的 fake 课点首页卡 → 直接进会话（现状回归）。
5. **既有测试回归**：`practice_home_test`（fake 目录无 contents → 直达逻辑不变）、`practice_select_test`（`/practice/2/20117` 重定向会话仍成立）、`practice_logic_session_test`（`/practice/2/20101/session` 等直达课不变）、`practice_course_catalog_test` 原有校验 + 新增约束。
6. **工具与资源**：`python tools/gen_logic_courses.py` 幂等且校验 0 错；`python tools/gen_logic_images.py` 产出 10 张方位场景；`flutter analyze` 0 issue；`flutter test --concurrency=1` 全绿；`flutter build apk --debug` 成功。

## 9. 验收标准

1. 练习首页领域 2 点 `方位` → 进入浅蓝「请选择训练内容」页，显示 4 个粉色胶囊 `前后 / 左右 / 上下 / 里外`；未选点「开始」提示「最少选择 1 个哦！」；单选（再点另一项替换）；选 `前后` 点开始 → 会话只出「前面 / 后面」2 题；选 `左右` → 出「左 / 右」2 题（新场景图）。
2. 16 门课（§5 名单）均先进入选择页；其余 14 门点卡仍直达会话。
3. 会话齿轮/结算「换内容」回到选择页并保留上次选中项；深链会话无 `content` 回选择页。
4. `logic.json` 中 16 门课 `contents` 覆盖全部回合且无遗漏/重复；`flutter analyze` clean、`flutter test` 全绿、debug APK 可构建。
5. 领域 1/3/6 选内容页与 14 门直授课行为不变；练习不写训练记录。

## 10. 风险与说明

| 风险 | 应对 |
|---|---|
| 20119 去掉 旁边/中间 后，引用它们的测试/文档失效 | 同步更新测试与旧规格；`space_pangbian/space_zhongjian` 仍作为 20107 干扰项保留 |
| 20108 扩为 8 种规律后随机种子输出变化 | 生成器固定种子、重复运行字节一致；校验每种模式所需不同卡片数（最多 4 张）在卡片集内足够 |
| 长题干胶囊在 1280 宽一行放不下 | 胶囊最大宽度 260 + 单行省略号 + `Wrap` 自动换行 + 区域可滚动（10 项最多 2–3 行） |
| 直达课与选择页路由冲突 | `contents` 为空即走原直达/重定向逻辑，由 `LogicSelectScreen` 与 `PracticeSessionScreen` 的 `contents` 分支统一判定 |
| 齿轮返回选页的记忆 | 通过路由查询参数 `content` 传递选中项；选择页初始化读取 `initialContentId` |
| 竞品内容规模差异 | 本规范围绕「流程 + 子内容分组」对齐；竞品 300+ 场景题不在本期 |
