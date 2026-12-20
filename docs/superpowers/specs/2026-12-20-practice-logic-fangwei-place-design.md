# 领域 2「方位」拖拽落点玩法（放一放）设计规格

- 日期：2026-12-20
- 状态：已评审（用户确认原型与方向：参照竞品把方位玩成「拖到指定位置」，四组各扩到 10 题）
- 取代：`docs/superpowers/specs/2026-12-20-practice-logic-select-content-design.md` 中 20119 方位的玩法、题量与子内容回合口径（4 组 × 2 题 `logicChoice` → 4 组 × 10 题 `logicPlace`）；选择页、`?content=<id>` 过滤、齿轮/换内容、其余 15 门有子内容课程与 14 门直达课全部沿用该规格。
- 竞品依据：AideKids 方位会话截图（老师模式「把球放到桌子左边 第 1/10 题」：桌子 + 可拖的球 + 顶部题干与进度；用户 2026-12-20 提供）。
- 原型：`.superpowers/brainstorm/1678-1797763570/content/fangwei-drag-proto.html`（不入库，可拖拽试玩：4 个子内容可切换）。

## 1. 背景与目标

**背景**：20119 方位现在是 `logicChoice`「看合成场景图 → 点 4 张方位词卡」，4 个子内容（前后 / 左右 / 上下 / 里外）各 2 题共 8 题。它考的是「看方位词认方位」，孩子要先认字卡再选；竞品方位是**动作型玩法**：题面「把球放到桌子左边」，场景里给出参照物与可拖物品，孩子把物品拖到指定位置才算答对。

**为什么改**：用户反馈「拖到指定位置更科学，孩子更容易懂」——用摆放动作直接表征空间关系（桌子的左边/右边、上面/下面、碗里面/外面、房子前面/后面），不需要先过一层文字符号，更贴近自闭症儿童具象学习特点；同时与竞品的题量一致（每组 10 题，顶栏「第 1/10 题」），拖拽练习才有足够重复量。

**目标**：

1. 新增逻辑题型模板 `logicPlace`（练法名「放一放」），交互 = 拖物品到画面里的方位落点区。
2. 20119 方位题库重写为 40 题（4 个子内容 × 10 题），题干改为「把X放到Y<方位>」并补 40 条题干语音；子内容分组与顺序（前后 / 左右 / 上下 / 里外）不变。
3. 选择页、会话链路、引擎判定/防错抖/提示/轻反馈/结算全部沿用；不进训练记录、不新增记录格式。

## 2. 范围

### 2.1 本期交付

1. 新模板 `LogicPlaceTemplate`（`lib/features/training/templates/logic_place/logic_place_template.dart`）：按 `layout` 渲染参照物 + 两个方位落点区 + 右侧可拖物品；拖到落点提交 `TapAnswer(落点卡)` 由引擎按 `answerString` 判定；答对吸附到落点并显示 ✓，答错回弹并显示 ✗，提示高亮/闪烁正确落点。
2. `LogicTemplate` 枚举新增 `place`（id `logicPlace`，练法名「放一放」，说明「把物品拖到指定的位置」）；模板注册表注册。
3. 数据与工具：`20119` 换模板为 `logicPlace`（`tools/course_catalog_data.py`，重生成 `2.json`）；`tools/logic_course_data.py` 新增方位题组长（4 组 × 10 题，见 §5）与 `PLACE_RELATIONS`；`tools/gen_logic_courses.py` 支持 `logicPlace` 回合生成与校验；`tools/gen_logic_images.py` 生成 `fangwei_bowl_front.png`（碗前沿遮挡层）；`tools/gen_logic_audio.py` 生成 40 条题干语音；重生成 `logic.json`。
4. 测试、README、素材署名、旧规格指针、本规格与计划入库。

### 2.2 本期不做

- 只改 20119 方位。其余 14 门逻辑课与 15 门有子内容的逻辑课玩法/题量不动（用户确认）。
- 不做竞品「教学模式 / 泛化模式」切换与顶栏「教学模式：」前缀（沿用 `PracticeMethod.fromLogic`：逻辑会话 `modePrefix=false`，顶栏显示「方位 · 放一放 ｜ 题干 ｜ 第 x/10 题」）。
- 不做拖拽手势引导手指（fingerGuide）与新插画体系；物品、参照物一律用现有 ARASAAC 透明底图卡（缺造型才用本机 LocModel 生成，本期清单未缺）。
- 不扩写其他课程的「第 1/10 题」。
- 不保留旧 20119 的 `logicChoice` 8 题与 `scene_fangwei_5/6/9/10` 引用（旧场景图文件保留在 `assets/content/cards/`，20119 课程图标仍取 `scene_fangwei_1.png`）。

## 3. 方案与取舍

- **方案 A（采用，已用原型确认）——Flutter 实时拼场景 + 落点区拖拽**：参照物与物品用现有透明底 PNG，模板按 920×440 设计坐标系摆放位置、落点区与落点姿态；落点区是真实 `DragTarget`，命中/高亮/吸附/遮挡层次（房子挡住身后的小狗、碗前沿遮住碗里的苹果）都在 Flutter 层完成。优点：物品真的跟着手指走、落点可判定可测试、复用现有图卡与引擎，素材成本最低。
- 方案 B——用 AI 生图 / PIL 预先合成每题一张「答案场景图」，界面只叠透明热区：物品无法拖动跟随，只能点击或拖动一个占位圆点，违背「拖到指定位置」；且每题要两张图（起手态 + 落点态），40 题成本高、风格不稳定。不采用。
- 方案 C——只把 `logicChoice` 的选项改成方向箭头/图标：没有摆放动作，仍是符号选择，不解决「孩子更容易懂」。不采用。

## 4. 数据模型

### 4.1 `logicPlace` 回合 JSON（`assets/content/courses/logic.json`）

```json
{
  "templateKey": "logicPlace",
  "contentKey": "20119-11",
  "questionString": "把球放到桌子左边",
  "questionAudio": "assets/audio/courses/logic_<sha1前10位>.mp3",
  "answerType": "stringEqual",
  "answerString": "左边",
  "layout": "table_lr",
  "promptCards": [
    {"label": "桌子", "url": "assets/content/cards/furniture_zhuozi.png"}
  ],
  "questionCards": [
    {"label": "球", "url": "assets/content/cards/daily_qiu.png"}
  ],
  "destCards": [
    {"label": "左边", "zone": "left"},
    {"label": "右边", "zone": "right"}
  ]
}
```

- `promptCards` 恒为 1 张 = 参照物；`questionCards` 恒为 1 张 = 可拖物品；`destCards` 恒为 2 张 = 两个落点区，各带额外字段 `zone`（`CardInfo.extra['zone']`）。
- 判定：`answerType=stringEqual` + `answerString=<正确落点 label>`；模板在落点区收到拖放时提交 `TapAnswer(zoneCard)`（`zoneCard` 为该 `destCard` 实例），引擎 `_judgeString` 走 `answerString` 等值（`questionCards` 不放 `isCorrect`，避免命中 `isCorrect` 分支）。**不改引擎与 judging**。
- `layout` 为顶层未知字段 → 解析进 `round.extra['layout']`（`TrainingRound.fromJson` 无需改动）。
- 布局与方位键（`PLACE_RELATIONS`，唯一数据源在 `tools/logic_course_data.py`）：

| layout | 参照物 | zone 键 → label（两落点区） |
|---|---|---|
| `table_lr` | 桌子 `furniture_zhuozi` | `left`→左边、`right`→右边 |
| `table_ud` | 桌子 `furniture_zhuozi` | `above`→上面、`below`→下面 |
| `bowl_io` | 碗 `daily_wan` | `inside`→里面、`outside`→外面 |
| `house_fb` | 房子 `build_fangzi` | `front`→前面、`back`→后面 |

- `questionString` 恒为 `把<物品口语名>放到<参照物 label><answerString>`（如「把球放到桌子左边」「把苹果放到碗里面」「把小狗放到房子前面」），生成时校验。**口语名规则**：词表里 `animal_gou` label 是「狗」、`animal_mao` label 是「猫」，题干口语名用「小狗」「小猫」（沿用 20111「小狗住在哪里？」配「狗」卡的既有惯例；其余物品口语名 = label）；物品卡 `questionCards[0].label` 仍保持词表 label（狗/猫），用于 Key 与卡片文案。`tools/logic_course_data.py` 提供 `place_speech_name(label)` 统一换算（`{"狗": "小狗", "猫": "小猫"}`，其余原样）。

### 4.2 子内容 `contents`

`20119` 四个子内容顺序不变（前后 / 左右 / 上下 / 里外），每组 10 题：

```json
[
  {"id": "20119-c1", "label": "前后", "roundKeys": ["20119-01", ..., "20119-10"]},
  {"id": "20119-c2", "label": "左右", "roundKeys": ["20119-11", ..., "20119-20"]},
  {"id": "20119-c3", "label": "上下", "roundKeys": ["20119-21", ..., "20119-30"]},
  {"id": "20119-c4", "label": "里外", "roundKeys": ["20119-31", ..., "20119-40"]}
]
```

- 选中任一子内容进会话 → 10 题，顶栏「第 x/10 题」。

## 5. 20119 题库（4 组 × 10 题 = 40 题）

生成规则（`_place_group(layout, ref_id, item_ids)`）：`item_ids` 5 个物品，回合 r=0..9：物品 = `item_ids[r % 5]`、方位 = `zones[r % 2]`（严格左右交替；每个物品在两个方位各出现 1 次，每个方位各 5 题）。`questionString = 把<物品>放到<参照物><方位 label>`。

| 子内容 | 回合 | layout / 参照物 | 物品顺序（循环两轮） | 方位交替（第 1 题起） |
|---|---|---|---|---|
| c1 前后 | 01–10 | `house_fb` / 房子 | 小狗、小猫、兔子、球、汽车 | 前面 / 后面 交替 |
| c2 左右 | 11–20 | `table_lr` / 桌子 | 球、小猫、小狗、苹果、积木 | 左边 / 右边 交替 |
| c3 上下 | 21–30 | `table_ud` / 桌子 | 小猫、球、苹果、积木、书包 | 上面 / 下面 交替 |
| c4 里外 | 31–40 | `bowl_io` / 碗 | 苹果、橘子、香蕉、草莓、积木 | 里面 / 外面 交替 |

逐题清单（回合从 1 计）：
- 前后：01 小狗·前面 / 02 小猫·后面 / 03 兔子·前面 / 04 球·后面 / 05 汽车·前面 / 06 小狗·后面 / 07 小猫·前面 / 08 兔子·后面 / 09 球·前面 / 10 汽车·后面。
- 左右：11 球·左边 / 12 小猫·右边 / 13 小狗·左边 / 14 苹果·右边 / 15 积木·左边 / 16 球·右边 / 17 小猫·左边 / 18 小狗·右边 / 19 苹果·左边 / 20 积木·右边。
- 上下：21 小猫·上面 / 22 球·下面 / 23 苹果·上面 / 24 积木·下面 / 25 书包·上面 / 26 小猫·下面 / 27 球·上面 / 28 苹果·下面 / 29 积木·上面 / 30 书包·下面。
- 里外：31 苹果·里面 / 32 橘子·外面 / 33 香蕉·里面 / 34 草莓·外面 / 35 积木·里面 / 36 苹果·外面 / 37 橘子·里面 / 38 香蕉·外面 / 39 草莓·里面 / 40 积木·外面。

物品 wordId：小狗 `animal_gou`（卡 label「狗」，题干口语名「小狗」）、小猫 `animal_mao`（卡 label「猫」，题干口语名「小猫」）、兔子 `animal_tuzi`、球 `daily_qiu`、汽车 `vehicle_qiche`、苹果 `fruit_pingguo`、积木 `toy_jimu`、书包 `stationery_shubao`、橘子 `fruit_juzi`、香蕉 `fruit_xiangjiao`、草莓 `fruit_caomei`。参照物：房子 `build_fangzi`、桌子 `furniture_zhuozi`、碗 `daily_wan`。以上图卡均已存在（`assets/content/cards/<wordId>.png`）。

## 6. `logicPlace` 模板 UI 与交互

### 6.1 画布与缩放

- 设计坐标系固定 **920 × 440**（逻辑 px）；模板根：`Padding(all: 24)` → `LayoutBuilder` → `scale = min(maxWidth / 920, maxHeight / 440)` → `Center(SizedBox(920×440 容器, child: FittedBox(fit: BoxFit.contain, child: SizedBox(920×440, child: Stack))))`（实现可为 `Transform.scale`，但拖拽 feedback 必须用 `设计尺寸 × scale` 的**屏幕尺寸**，避免拖起后变大——沿用 `LogicMatchTemplate` 的做法与回归测试）。
- 适配目标视口：845×480（含 AppBar + 58 顶栏，触发缩小）、800×600、1280×800 平板横屏，无溢出。

### 6.2 布局常量（设计 px；位置为 500×500 原图卡按 box 尺寸 `BoxFit.contain` 渲染时的**外框**）

通用：物品起点托盘（右侧悬停）`start = (cx 852, cy 235, size 110)`，所有 layout 一致。

| layout | 参照物 box (left, top, w, h) | 落点区 rect (x, y, w, h) / 形状 | 落点姿态 (cx, cy, size) / 层级 |
|---|---|---|---|
| `table_lr` | (240, 55, 360, 360) | 左边 (20, 105, 210, 275) 圆角矩形；右边 (610, 105, 175, 275) 圆角矩形 | 左边 (125, 300, 110) 前；右边 (697, 300, 110) 前 |
| `table_ud` | (240, 55, 360, 360) | 上面 (245, 15, 350, 165) 圆角矩形；下面 (265, 200, 310, 185) 圆角矩形 | 上面 (420, 67, 100) 前；下面 (420, 206, 100) 前 |
| `bowl_io` | 碗 (250, 54, 340, 340)；前沿层 `fangwei_bowl_front.png` 同 box | 里面 (275, 128, 290, 110) **胶囊形**（大圆角）；外面 (615, 175, 170, 195) 圆角矩形 | 里面 (420, 202, 100) 碗与前沿之间；外面 (700, 295, 100) 前 |
| `house_fb` | (260, 50, 300, 300) | 前面 (240, 250, 350, 175) 圆角矩形；后面 (240, 15, 370, 195) 圆角矩形 | 前面 (415, 350, 170) 前（盖住房子）；后面 (545, 250, 170) 房子之后（被房子挡住右半） |

说明：
- 落点区「前」= 画在参照物之上；`house_fb/back` = 画在参照物之下（先画物品再画房子 → 小狗被房子挡住）；`bowl_io/inside` = 先画碗 → 画物品 → 再画 `fangwei_bowl_front.png`（碗前沿盖住苹果下缘，形成「在碗里」）。
- 物品起点与任一落点区不重叠；两落点区互不重叠。
- 落点区外观：虚线圆角边框（已实现 `_DashedRoundedBorderPainter` 的同类实现，圆角 26 / 胶囊半径取 min(w,h)/2），淡色底（白 28%、棕 `#8D6E63` 38% 虚线）；中央偏下 13px 灰棕小字显示落点 label（左边/右边…）；拖拽悬停：边框 `#FF9800`、底 `#FFB74D` 26%；提示：橙色粗边框闪烁；放对：绿 `#43A047` 边框 + 淡绿底。
- 物品显示：`Image.asset(url)` `BoxFit.contain`，尺寸 = 当前姿态 size；起点态带轻微投影；拖拽反馈同样大小 + 更强投影；`childWhenDragging` 原位 35% 透明。
- **层级（从底到顶）**：参照物/碗前沿与物品按 §6.2 姿态层级（behind → 参照物 → between → 碗前沿 → front）→ **落点区层（最上层）**。落点区的虚线、标签、悬停高亮、提示闪烁与 ✓/✗ 徽标都画在最上层，保证与参照物重叠的落点区（尤其 `bowl_io/inside` 在碗口上、`house_fb/back` 在房子区域上）清晰可见、可命中；参照物与碗前沿层包 `IgnorePointer`。

### 6.3 状态、交互与判定

- 状态：`CardInfo? _pickedZone`（本次落入的落点卡实例）、`Animation<double>? _blink` + `bool _blinking`（`TickerProviderStateMixin, HintAnimationMixin`）。
- 落点 `DragTarget<CardInfo>`：`onWillAcceptWithDetails: (_) => args.verdict == null`；`onAcceptWithDetails: (d) { if (args.verdict == null) setState(() => _pickedZone = zoneCard); args.engine.submitAnswer(TapAnswer(zoneCard)); }`。
- 物品 `Draggable<CardInfo>`：`data` = 物品卡；`maxSimultaneousDrags: args.verdict == null ? 1 : 0`；拖到落点外不提交（松手自动回原位）。
- 渲染分支：
  - `verdict == null`：物品在起点；无徽标。
  - `verdict == correct` 且 `_pickedZone` 命中正确（`label == round.answerString`）：物品渲染在该落点姿态（含层级/遮挡）；该落点区叠加 `VerdictBadge(kind: correct)`（`Positioned.fill`）；落点区 done 样式。
  - `verdict == incorrect`：物品留在起点；`_pickedZone` 对应落点区叠加 `VerdictBadge(kind: incorrect)`，落点区红闪样式。
- `didUpdateWidget`：
  - `!identical(oldRound, newRound)` → 清 `_pickedZone`（防止串题）。
  - `oldVerdict != null && newVerdict == null`（反馈窗口结束解锁）→ 清 `_pickedZone`，可重试。
  - `hintVisible` 变化 → 启动/停止 blink（同 `LogicChoiceTemplate._syncHint`）。
- 提示：`hintVisible && verdict == null` → 正确落点区（`destCards.firstWhere((c) => c.label == round.answerString)`）高亮橙色粗边框并闪烁（`FadeTransition` 作用于高亮层）；错误落点不提示。
- 引擎行为沿用：答对 900ms 后下一题（`lightFeedback: true`，直接切换回合，`_enterRound` 重置）；答错 700ms 解锁可重试并累计 `totalMistakes`；错 ≥2 次或 8 秒无操作自动 `hintVisible=true`；2 秒防抖 toast 沿用。
- 回合切换：物品回到起点、`_pickedZone` 清空、无徽标。

### 6.4 稳定 Key（测试锚点）

- 物品：`ValueKey('logic-place-item-<物品卡 label>')`（如 `logic-place-item-球`；狗的 key 为 `logic-place-item-狗`，不是题干里的「小狗」）
- 落点区：`ValueKey('logic-place-zone-<落点 label>')`（如 `logic-place-zone-左边`）；提示高亮内层容器：`ValueKey('logic-place-zone-hint-<落点 label>')`
- 参照物：`ValueKey('logic-place-ref-<参照物 label>')`
- 落点 label 文案本身用 `Text(card.label)`。

## 7. 工具链与资源

### 7.1 `tools/course_catalog_data.py`

- `LOGIC_TEMPLATE_IDS` 增 `"logicPlace"`。
- 课程表 `20119 方位`：模板 `logicChoice` → `logicPlace`（图标仍 `scene_fangwei_1`）。
- 运行 `python tools/gen_course_catalog.py` 重生成 `assets/content/courses/2.json`；其余 1/2/3/index/words 文件应字节不变（`git diff` 核对仅 20119 的 `template` 行变化）。

### 7.2 `tools/logic_course_data.py`

- 新增 `PLACE_RELATIONS`（§4.1 表）与 `_place_group(layout, ref_id, item_ids)`（§5 规则）。
- `HAND_COURSES["20119"]` 重写为 4 组拼接的 40 条 place spec（每条形如 `{"layout": ..., "reference": wordId, "item": wordId, "zone": zoneKey}`）。
- `CONTENT_SPECS["20119"]` 改为 4 项、每组 1–10 / 11–20 / 21–30 / 31–40。

### 7.3 `tools/gen_logic_courses.py`

- `convert_hand_rounds(info, template)`：当 `template == "logicPlace"` 时按 place spec 生成回合（`questionString` = `把<物品口语名>放到<参照物 label><answerString>`，口语名经 `place_speech_name(label)` 换算；`promptCards=[参照物]`、`questionCards=[物品]`、`destCards=[{label, zone}×2]`、`answerString`、`layout`、`answerType="stringEqual"`）。
- `validate_course` 新增 `logicPlace` 分支（在通用选项校验之前 `continue`）：
  - `answerType == "stringEqual"`；`promptCards` 恰 1 张、`questionCards` 恰 1 张；`destCards` 恰 2 张且 label / zone 各自唯一；`layout` ∈ `PLACE_RELATIONS` 且两 zone 恰为该 layout 的两个键；label 与键一一对应；`answerString` 等于其中一个 label；`questionString == 把<place_speech_name(物品 label)>放到<参照物 label><answerString>`；`questionAudio` 与题干哈希一致（`finalize_rounds` 已统一）；同课 `questionString` 唯一。
  - 不要求 `questionCards` 有 `isCorrect`，不要求 `2–4` 张选项卡。
- 运行 `python tools/gen_logic_courses.py` 两次输出字节一致（幂等校验 0 错）。

### 7.4 `tools/gen_logic_images.py`

- 新增 `fangwei_bowl_front.png`（500×500 RGBA）：由 `daily_wan.png` 原图（500×500，内容 alpha bbox (23,92,477,408)）像素生成，仅保留碗前沿（碗口椭圆前沿以下）像素：**原图坐标系**椭圆中心 (250, 192)、rx=226、ry=96（`|t|<1` 时 `py >= cy + ry*sqrt(1-t²)` 记前沿，否则 `py > cy`），其余透明。与原型 `bowl_front.png`（裁剪图 454×316 坐标中心 (227,100)，alpha bbox (0,101,454,316)）等价：原图前沿 bbox 为 (23,193,477,408)，即裁剪坐标加上偏移 (23,92)。注意 `daily_wan.png` 无 alpha 通道，需先 `convert("RGBA")`。
- 加入 `jobs`、docstring 与 `ATTRIBUTION.md`（项目自生成，基于既有 ARASAAC 碗图卡）。
- 既有 `scene_fangwei_*.png` 逻辑不动（文件保留）。

### 7.5 `tools/gen_logic_audio.py`

- 重生成 `logic.json` 后运行 `python tools/gen_logic_audio.py`：只补缺失 → 为 40 条新题干生成 `assets/audio/courses/logic_<hash>.mp3`（非空、时长合理）。
- 旧题干「它在哪里？」音频变成无引用孤儿文件，若确认其他课程/测试均不引用则删除该 mp3（`logic.json` 中不再出现即删）。

### 7.6 素材来源

- 无新增 AI 生成素材：参照物与物品全部复用现有 ARASAAC/项目图卡；`fangwei_bowl_front.png` 由 PIL 从既有碗图卡派生。本机 LocModel 画图引擎确认可用（端口 8790，flux-2-klein-4b），后续如需新增物件造型再走该技能，本期不调用。

## 8. 模型与页面集成

- `lib/features/practice/practice_logic_template.dart`：枚举加 `place('logicPlace', '放一放', '把物品拖到指定的位置', Icons.pan_tool_alt)`。`supportsCardCount` 仍仅 `match`。
- `lib/features/training/engine/template_registry.dart`：`withDefaults()` 注册 `LogicPlaceTemplate()`。
- `PracticeMethod.fromLogic` 沿用（`title=放一放`、`supportsCardCount=false`、`modePrefix=false`、`teachCard=false`、`listenPrompt=false`）。
- 选择页 / 会话 / 路由 / 首页 / 引擎 / judging 代码不改；`PracticeSessionScreen` 走现有逻辑分支：`20119` 有 `contents` → 选页 → 会话 `?content=<cid>` 过滤 10 题。
- 顶栏：`方位 · 放一放` ｜ `把小狗放到房子前面` ｜ `第 1/10 题`（题干 9–10 字，走现有 22px 单行）。

## 9. 文件清单

### 9.1 新增

- `lib/features/training/templates/logic_place/logic_place_template.dart`
- `assets/content/cards/fangwei_bowl_front.png`
- `assets/audio/courses/logic_*.mp3`（40 条新题干语音；旧孤儿按 §7.5 处理）
- 测试：`test/logic_place_template_test.dart`
- 本规格与计划文档

### 9.2 修改

- `lib/features/practice/practice_logic_template.dart`
- `lib/features/training/engine/template_registry.dart`
- `tools/course_catalog_data.py`、`tools/logic_course_data.py`、`tools/gen_logic_courses.py`、`tools/gen_logic_images.py`
- `assets/content/courses/2.json`（重生成，仅 20119 template 行）、`assets/content/courses/logic.json`（重生成）
- `assets/content/cards/ATTRIBUTION.md`、`README.md`
- 旧规格 `docs/superpowers/specs/2026-12-20-practice-logic-select-content-design.md` 顶部加「20119 方位玩法/题量被本规格取代」指针
- 测试：`test/practice_logic_template_test.dart`、`test/practice_logic_templates_test.dart`、`test/practice_course_catalog_test.dart`、`test/practice_logic_select_test.dart`、`test/practice_logic_session_test.dart`（可并入新测试文件）、`test/judging_test.dart`

## 10. 测试计划

1. **模板单元/Widget**（`test/logic_place_template_test.dart`，fake 回合 + `_FakeEngine`/`_RejectOnceEngine` 风格）：
   - 渲染参照物 + 物品 + 两个落点区（Key 断言）；`hintVisible=true` 时正确落点带 `logic-place-zone-hint-<label>`，错误落点不带；退出提示停止闪烁不抛 ticker 异常。
   - 把物品拖到正确落点 → 提交 `TapAnswer(zoneCard)`，来源为 `destCards` 实例（label=正确落点）；以 `verdict: correct` 重渲染 → 物品在落点姿态（`logic-place-item-*` 存在且中心落到落点附近 / 位于正确落点 Stack 内），正确落点内含 `VerdictBadge`，`judgeRound` 判 correct。
   - 拖到错误落点 → 提交错误落点卡；`verdict: incorrect` 时错误落点含 `VerdictBadge`、物品仍在起点；解锁（verdict→null）后 `_pickedZone` 清空并可再次拖放提交；再拖正确落点后判 correct。
   - 防抖：首次提交被拒（verdict 仍 null）后仍可再次拖动重试，不卡死。
   - 回合切换（新 round 对象）清空徽标与 `_pickedZone`，物品回起点。
   - 4 种 layout 在 845×480（含顶栏）、800×600、640×360 下渲染无异常；物品起点与落点区在视口内；缩放后仍能拖到正确落点；拖拽 feedback 与静态物品同屏尺寸（不放大）。
   - 真实数据回归：20119 全部 40 回合用 `LogicPlaceTemplate` 渲染无异常（含 bowl_io 前沿层、house_fb 遮挡层）。
2. **判定**（`test/judging_test.dart`）：`logicPlace` 回合 `TapAnswer(正确落点卡)` → correct；`TapAnswer(错误落点卡)` → incorrect；`answerString` 等值语义。
3. **模板枚举/注册表**（`test/practice_logic_template_test.dart`、`practice_logic_templates_test.dart`）：6 个逻辑题型 id/练法名顺序含 `place`「放一放」；`supportsCardCount` 仍仅配一配；注册表能按 `logicPlace` 取到模板（真实 28 门课首题渲染测试覆盖 20119）。
4. **真实数据约束**（`test/practice_course_catalog_test.dart`）：
   - 模板映射表 20119 → `logicPlace`。
   - `领域 2 逻辑题池格式` 新增 `logicPlace` 分支：1 参照物 + 1 物品 + 2 落点区（含 zone），`answerString` 在落点 label 中，图卡/语音可加载。
   - 20119 专项：`contents` 4 项依次前后/左右/上下/里外，各 10 个 `roundKey`（01–10 / 11–20 / 21–30 / 31–40）；40 题全为 `logicPlace`；逐组断言 layout、参照物 label、物品顺序、方位交替、题干 `把<物品>放到<参照物><方位>`、`answerString`；每组两方位各 5 题；40 条题干互不相同；40 条 `questionAudio` 文件存在。
5. **选择页/会话**（`test/practice_logic_select_test.dart`）：
   - 真实目录测试更新：选 `前后` 开始 → 顶栏 `方位 · 放一放`、`第 1/10 题`，题干按 `roundEngineProvider.currentRound` 的当前回合动态断言（属于前后组）；会话回合集合 = `20119-01..10`。
   - 新增/扩展端到端（真实目录）：选 `左右` → 会话 `?content=20119-c2` → 按 `roundEngineProvider.currentRound` 动态取物品/正确落点/错误落点与题干 → 拖错落点 → 留在第 1 题并计 1 次错误；拖正确落点 → 900ms 后进入 `第 2/10 题`（新回合题干与题号更新）。
   - 洗牌口径：general 模式沿用现有 `SessionAssembler._generalRounds` 洗牌（不改 lib），会话首题在所选子内容 10 题内随机；验收/测试按 `roundEngineProvider.currentRound` 的题干与落点动态断言（不再写死首题 `把小狗放到房子前面` / `把球放到桌子左边` / 下一题 `把小猫放到桌子右边`），题号仍为 `第 1/10 题` → `第 2/10 题`。
   - 既有 fake 选择页测试不受影响（fake 仍用 logicChoice 回合仅测选页机制）。
6. **工具与回归**：`python tools/gen_logic_courses.py` 幂等 0 错；`python tools/gen_logic_images.py` 产出 `fangwei_bowl_front.png` 且幂等；`python tools/gen_logic_audio.py` 补齐 40 条；`flutter analyze` 0 issue；`flutter test --concurrency=1` 全绿；`flutter build apk --debug` 成功。

## 11. 验收标准

1. 练习首页领域 2 点 `方位` → 选择页 4 个胶囊（前后/左右/上下/里外）不变；选 `左右` 点开始 → 顶栏 `方位 · 放一放`、右上 `第 1/10 题`，自动播题干语音；题干在左右组 10 题内随机（general 模式沿用现有 `SessionAssembler._generalRounds` 洗牌，不改 lib），按 `roundEngineProvider.currentRound` 的题干与落点动态断言。
2. 画面：参照物（如桌子）居中、当前物品在右侧托盘；左右两侧各一个虚线落点区（左边/右边）；按当前回合把物品拖到正确落点 → 落点高亮、松手吸附到该落点、打 ✓、900ms 后进入 `第 2/10 题`（新回合题干与题号更新）；拖到错误落点 → 打 ✗、物品回原位、仍停在第 1 题可重试；错 2 次或 8 秒 → 正确落点闪烁提示。
3. 四个子内容都能跑：前后（房子挡住后面的小狗、前面小狗挡住房子）、左右（桌子两侧）、上下（桌子上面/下面）、里外（苹果在碗里被碗前沿遮住 / 碗外落点）；每组 10 题；结算页「再练一次 / 换内容 / 返回练习」照旧；齿轮回选页保留选中。
4. 40 题题干互不相同、语音均可播；`logic.json` 与工具校验通过；`flutter analyze` clean、`flutter test --concurrency=1` 全绿、debug APK 可构建。
5. 其余 29 门逻辑课与领域 1/3/6 行为不变；练习不写训练记录。

## 12. 风险与说明

| 风险 | 应对 |
|---|---|
| 拖拽 feedback 在 FittedBox 缩放后变大（logicMatch 曾踩坑） | 用 LayoutBuilder 算出的 `scale` 显式给 feedback 定屏幕尺寸，并加同尺寸回归测试 |
| 参照物/碗前沿盖住落点区导致 `house_fb/back` 收不到拖放或看不见高亮 | 落点区层放最上层并包 DragTarget；参照物与前沿层包 `IgnorePointer`；测试真实拖入 back 落点并断言徽标可见 |
| 碗前沿遮挡层坐标与碗图卡不一致 | 由 `daily_wan` 原图（500×500）同一椭圆公式派生，测试断言从落点落位（碗在中间、苹果被挡下缘）与真实数据渲染无异常 |
| 旧 20119 场景图/题干语音残留 | 生成器不再引用 `scene_fangwei_5/6/9/10`；旧「它在哪里？」音频确认无引用后删除；文件保留不影响其他课 |
| `gen_course_catalog.py` 重生成影响其他课程文件 | 运行后 `git diff` 核对仅 `2.json` 20119 template 行变化，其余字节一致 |
| 拖拽在 widget 测试里受缩放影响坐标 | 用 Key 取落点区中心（`tester.getCenter`）做 `startGesture/moveTo`，与现有 logicMatch 拖拽测试同法 |
| 长题干折行/顶栏布局 | 新题干最长 10 字，走现有 22px 单行；会话顶栏测试覆盖 |
