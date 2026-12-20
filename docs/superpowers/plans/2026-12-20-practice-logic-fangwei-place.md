# 方位「放一放」拖拽落点玩法 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 20119 方位改为竞品式「把物品拖到指定位置」玩法：新增 `logicPlace`（放一放）模板，题库扩为 4 组 × 10 题（40 题），拖对吸附打 ✓、拖错回弹打 ✗、提示闪烁正确落点。

**Architecture:** 纯 Flutter 侧新题型模板 `LogicPlaceTemplate` 在 920×440 设计坐标系里用现有透明底 PNG 拼场景（参照物 + 碗前沿遮挡层 + 可拖物品），落点区是真实 `DragTarget`，松手提交 `TapAnswer(落点卡)` 由现有引擎按 `answerString` 判定，不改引擎/judging；数据侧用 `tools/` 脚本把 20119 的 8 题 `logicChoice` 换成 40 题 `logicPlace` 并生成 40 条题干语音。

**Tech Stack:** Flutter (material_ui)、Riverpod、PIL/edge-tts Python 工具链、flutter_test widget 测试。

**Spec:** `docs/superpowers/specs/2026-12-20-practice-logic-fangwei-place-design.md`

## Global Constraints

- 只改 20119 方位；其余 29 门逻辑课、领域 1/3/6 行为不变。
- 不改 `round_engine.dart`、`judging.dart`、`session_assembler.dart`、选择页/会话/路由；练习不写训练记录。
- 模板设计坐标 920×440，落点区层在最上层；参照物与碗前沿层包 `IgnorePointer`。
- 稳定 Key：物品 `logic-place-item-<物品 label>`；落点区 `logic-place-zone-<落点 label>`；提示高亮 `logic-place-zone-hint-<落点 label>`；参照物 `logic-place-ref-<参照物 label>`；碗前沿层 `logic-place-bowl-front`。
- 素材复用现有图卡；仅新增派生图 `assets/content/cards/fangwei_bowl_front.png`；本期不调用 LocModel。
- dev 分支直接开发（不建 worktree/新分支）；完成后直接 commit，不 push（用户偏好）。
- 验证闸门：`python tools/gen_logic_courses.py` 幂等 0 错、`flutter analyze` 0 issue、`flutter test --concurrency=1` 全绿、`flutter build apk --debug` 成功。

## Review Focus

1. **缩放视口下拖拽 feedback 变大**（845×480 含顶栏 / 640×360）：拖起后 feedback 屏幕尺寸必须等于静态物品显示尺寸（`设计 size × scale`）。
2. **落点区与参照物重叠时可拖可看**（`bowl_io/inside` 在碗口上、`house_fb/back` 在房子区域上）：拖入能命中，提示/悬停/徽标在最上层可见。
3. **反馈窗口与重试**：wrong 700ms / correct 900ms 内不可再提交、不重复提交；答错解锁后可再次拖动；2 秒防抖拒绝后不卡死。
4. **状态不串题**：回合切换或解锁时清空上一题落点/徽标，物品回起点；拖到落点外静默回原位不提交。
5. **坏数据拦截**：未知 `layout`、zone 键/label 不匹配、题型与 `2.json` 不一致、题干重复被 `gen_logic_courses.py` 校验拦截；真实 40 回合全渲染无异常。

---

### Task 1: `logicPlace` 模板 + 碗前沿素材 + 枚举/注册表

**Files:**
- Modify: `lib/features/practice/practice_logic_template.dart`（加 `place` 枚举项）
- Create: `lib/features/training/templates/logic_place/logic_place_template.dart`
- Modify: `lib/features/training/engine/template_registry.dart`（注册 `LogicPlaceTemplate`）
- Modify: `tools/gen_logic_images.py`（新增 `fangwei_bowl_front.png` 生成）
- Create: `assets/content/cards/fangwei_bowl_front.png`（脚本产物）
- Modify: `assets/content/cards/ATTRIBUTION.md`
- Modify: `test/practice_logic_template_test.dart`
- Create: `test/logic_place_template_test.dart`

**Interfaces:**
- Produces:
  - `LogicTemplate.place`：id `'logicPlace'`，title `'放一放'`，description `'把物品拖到指定的位置'`，icon `Icons.pan_tool_alt`。
  - `class LogicPlaceTemplate extends RoundTemplate`：`const LogicPlaceTemplate()`，`String get id => 'logicPlace'`，`Widget build(BuildContext context, RoundTemplateArgs args)`。
  - 回合同构（来自 spec §4.1）：`promptCards=[参照物]`、`questionCards=[物品]`、`destCards=[{label, zone}×2]`、`answerString=正确落点 label`、`extra['layout'] ∈ {table_lr, table_ud, bowl_io, house_fb}`。
  - 模板碰撞判定：`onAccept` 时 `setState(_pickedZone = zoneCard); engine.submitAnswer(TapAnswer(zoneCard))`；`verdict == correct && _pickedZone != null` → 物品渲染在落点姿态、该落点区叠 `VerdictBadge(correct)`；`verdict == incorrect` → 物品留起点、`_pickedZone` 落点区叠 `VerdictBadge(incorrect)`；解锁（verdict 非空→null）或新 round 对象 → `_pickedZone = null`。

- [x] **Step 1: 写失败的模板 widget 测试 `test/logic_place_template_test.dart`**

  文件骨架（与 `test/practice_logic_templates_test.dart` 同风格：`_FakeEngine`/`_RejectOnceEngine` 实现 `RoundEngineApi`、`_pumpTemplate`、`_useViewSize`、`_pumpTemplateWithTopBar`（顶部 `SizedBox(height: 58)`））：

```dart
TrainingRound _placeRound({
  String contentKey = '20119-11',
  String layout = 'table_lr',
  String refLabel = '桌子',
  String refUrl = 'assets/content/cards/furniture_zhuozi.png',
  String itemLabel = '球',
  String itemUrl = 'assets/content/cards/daily_qiu.png',
  String answer = '左边',
  List<Map<String, dynamic>> zones = const [
    {'label': '左边', 'zone': 'left'},
    {'label': '右边', 'zone': 'right'},
  ],
}) => TrainingRound.fromJson({
      'templateKey': 'logicPlace',
      'contentKey': contentKey,
      'questionString': '把$itemLabel放到$refLabel$answer',
      'layout': layout,
      'answerString': answer,
      'answerType': 'stringEqual',
      'promptCards': [{'label': refLabel, 'url': refUrl}],
      'questionCards': [{'label': itemLabel, 'url': itemUrl}],
      'destCards': zones,
    });

Future<void> _dragItemToZone(WidgetTester tester, String item, String zone) async {
  final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(ValueKey('logic-place-item-$item'))));
  await tester.pump(const Duration(milliseconds: 100));
  await gesture.moveTo(
      tester.getCenter(find.byKey(ValueKey('logic-place-zone-$zone'))));
  await tester.pump();
  await gesture.up();
  await tester.pump();
}
```

  测试用例（`group('logicPlace 放一放', ...)`）：
  1. `'table_lr 渲染参照物/物品/两个落点区'`：pump `LogicPlaceTemplate` + `_placeRound()`；断言 `logic-place-ref-桌子`、`logic-place-item-球`、`logic-place-zone-左边`、`logic-place-zone-右边` 各 findsOneWidget，`find.text('左边')`/`find.text('右边')` 各 1，`engine.answers` 为空。
  2. `'四种 layout 关键元素齐全且无异常'`：循环
     - `table_ud`：ref 桌子、item 小猫 `animal_mao.png`、zones 上面(above)/下面(below)，answer 上面；
     - `bowl_io`：ref 碗 `daily_wan.png`、item 苹果 `fruit_pingguo.png`、zones 里面(inside)/外面(outside)，answer 里面；断言 `logic-place-bowl-front` findsOneWidget；
     - `house_fb`：ref 房子 `build_fangzi.png`、item 小狗 `animal_gou.png`、zones 前面(front)/后面(back)，answer 前面。
     每种 pump 后 `tester.takeException()` isNull 且对应 ref/item/两 zone Key 存在。
  3. `'拖到正确落点提交 TapAnswer(落点卡)，verdict=correct 吸附落点并锚定 ✓'`：`_dragItemToZone(tester, '球', '左边')` → `engine.answers` 长度 1，`(answer as TapAnswer).card.label == '左边'`，`judgeRound(round, answer).kind == VerdictKind.correct`；再用同一 round/engine 以 `verdict: VerdictKind.correct` 重 pump → `VerdictBadge` 是 `logic-place-zone-左边` 的后代、`logic-place-zone-右边` 无 badge；物品中心 `tester.getCenter(find.byKey(ValueKey('logic-place-item-球')))` 落在 `tester.getRect(find.byKey(ValueKey('logic-place-zone-左边')))` 内。
  4. `'拖到错误落点提交错误卡，✗ 锚定错误落点；解锁后可重试'`：拖到 `右边` → `TapAnswer.card.label == '右边'`、`judgeRound` incorrect；`verdict: VerdictKind.incorrect` 重 pump → badge 在 `logic-place-zone-右边` 内、`左边` 无；物品中心不在 `右边` zone rect 内（仍在起点，x 大于 zone.right）；`verdict: null` 重 pump → 无 `VerdictBadge`；再次拖到 `左边` → `engine.answers` 长度 2 且第二条 label `左边`。
  5. `'hintVisible 高亮正确落点并闪烁，错误落点不提示'`：`hintVisible: true` → `logic-place-zone-hint-左边` 存在、`logic-place-zone-hint-右边` 不存在；`hintVisible: false` 重 pump → hint Key 消失；结尾 `await tester.pumpWidget(const SizedBox.shrink());` 释放 ticker。
  6. `'2 秒防抖拒绝后可再次拖动重试，不卡死'`：`_RejectOnceEngine`；第一次 `_dragItemToZone('球','左边')` → `calls == 1`、`answers` 空；第二次同拖 → `calls == 2`、`answers` 长度 1 label `左边`。
  7. `'回合切换清空徽标与落点，物品回起点'`：round1 拖 `左边` 并 `verdict: correct` 重 pump（有 badge）；再 pump 新 round 对象 `_placeRound(contentKey: '20119-12', answer: '右边')` + `verdict: null` → 无 `VerdictBadge`，物品中心不在任一 zone 内；拖 `右边` → 新答案 label `右边`。
  8. `'四种 layout 在 845×480（含顶栏）、800×600、640×360 下不溢出且关键元素在视口内'`：对 4 layout × 3 视口循环 pump（845×480 用 `_pumpTemplateWithTopBar`，其余 `_pumpTemplate`），`tester.takeException()` isNull；ref/两 zone/物品 rect 均在视口内（top ≥ 顶栏高度）；并在 640×360 下真实拖 `house_fb` 小狗 → `后面` 提交成功、845×480（含顶栏）下拖 `bowl_io` 苹果 → `里面` 提交成功（验证重叠落点可命中）。每次末尾 `pumpWidget(SizedBox.shrink())`。
  9. `'拖拽 feedback 与静态物品同屏尺寸（不放大）'`：845×480 用 `_pumpTemplateWithTopBar` + `_placeRound()`；先记 `itemSize = tester.getSize(find.byKey(ValueKey('logic-place-item-球')))`，断言 `itemSize.width < 110`（已缩放）；`startGesture` 物品中心 → pump 100ms → `moveBy(Offset(40,40))` → pump；找 `find.byWidgetPredicate((w) => w is Material && w.color == Colors.transparent)`，断言其 rect 宽高 `closeTo(itemSize.width/height, 0.01)`；`gesture.up()` 清理。
  10. `'注册表按 logicPlace 取到 LogicPlaceTemplate'`：`RoundTemplateRegistry.withDefaults().byKey('logicPlace')` `isA<LogicPlaceTemplate>()`。

- [x] **Step 2: 更新 `test/practice_logic_template_test.dart` 并跑测试确认失败**

  测试名改 `'6 个逻辑题型：id / 练法名'`：id 列表追加 `'logicPlace'`，title 列表追加 `'放一放'`；`supportsCardCount` 循环加 `LogicTemplate.place`。断言 `LogicTemplate.byId('logicPlace') == LogicTemplate.place`。
  Run: `flutter test test/logic_place_template_test.dart test/practice_logic_template_test.dart`
  Expected: 编译失败（`LogicPlaceTemplate`/`LogicTemplate.place` 未定义）。

- [x] **Step 3: 实现枚举、模板与注册**

  1. `practice_logic_template.dart` 枚举末尾追加：
     `place('logicPlace', '放一放', '把物品拖到指定的位置', Icons.pan_tool_alt);`
  2. 新建 `lib/features/training/templates/logic_place/logic_place_template.dart`，实现要点（常量严格照 spec §6.2 表）：
     - 私有常量：`_stageW = 920.0`、`_stageH = 440.0`；`_startPose = _PlacePose(cx: 852, cy: 235, size: 110, layer: _PlaceLayer.front)`；`enum _PlaceLayer { behind, between, front }`；`class _PlacePose { cx, cy, size, layer }`；`class _PlaceRect { x, y, w, h }`；`class _ZoneSpec { zone, rect, landing, pill }`；`class _PlaceLayout { refBox, overlayUrl, zones: Map<String,_ZoneSpec> }`；`const Map<String,_PlaceLayout> _layouts = {...}` 四个 layout 值照 spec §6.2 表（`bowl_io.overlayUrl = 'assets/content/cards/fangwei_bowl_front.png'`、`inside.pill = true`、`inside.landing.layer = between`、`back.landing.layer = behind`，其余 `front`）。
     - `_LogicPlaceViewState with TickerProviderStateMixin, HintAnimationMixin`：`CardInfo? _pickedZone`、`Animation<double>? _blink`、`bool _blinking`；`initState`/`didUpdateWidget` 同步 hint（仿 `LogicChoiceTemplate._syncHint`）并在 `!identical(oldRound, newRound)` 或 `oldVerdict != null && verdict == null` 时 `_pickedZone = null`；`dispose` 停 blink。
     - `build`：`Padding(all: 24)` → `LayoutBuilder` 算 `scale = min(maxWidth/920, maxHeight/440)` → `Center(SizedBox(920*scale, 440*scale, child: FittedBox(fit: BoxFit.fill, child: SizedBox(920×440, child: _buildStage(...)))))`。
     - `_buildStage` 层序（从底到顶）：物品（仅 `placed.layer == behind`）→ 参照物 `Positioned` + `IgnorePointer(_placeImage(ref))`（Key `logic-place-ref-<label>`）→ 物品（`placed.layer == between`）→ 碗前沿 `Positioned` + `IgnorePointer(_placeImage(overlayUrl))`（Key `logic-place-bowl-front`）→ 物品（未放置或 `placed.layer == front`）→ 落点区层（最上层，按 `round.destCards` 遍历，`layout.zones[card.extra['zone']]` 命中才渲染）。
     - 物品：`Positioned`（落点姿态或起点）→ `Draggable<CardInfo>`（Key `logic-place-item-<label>`，`data: item`，`maxSimultaneousDrags: verdict == null ? 1 : 0`，`feedback: Material(color: Colors.transparent, child: SizedBox(size*scale, size*scale, child: _placeImage(...)))`，`childWhenDragging: Opacity(0.35, child: image)`，`child: image`）。
     - 落点区：`Positioned` → `DragTarget<CardInfo>`（Key `logic-place-zone-<label>`；`onWillAcceptWithDetails: (_) => verdict == null`；`onAcceptWithDetails: (_) => _onDrop(card)`）builder 返回 `Stack(fit: expand)`：`_ZoneBox`（高亮时 Key `logic-place-zone-hint-<label>`；虚线圆角/胶囊边框 + 淡底 + 底部 13px 灰棕 label 文本；hover 橙边橙底、highlight 橙粗边 + `FadeTransition(opacity: _blink)`、done 绿边淡绿底、wrong 红边）+ `badge = verdict != null && identical(card, _pickedZone) ? verdict : null` 时 `Positioned.fill(VerdictBadge(kind: badge))`。
     - `_placeImage(url, label)`：`CardImage.resolveCardAsset(url)` 为空 → `PlaceholderImage(label: label)`；否则 `Image.asset(asset, fit: BoxFit.contain, errorBuilder: (_, _, _) => PlaceholderImage(label: label))`。
     - 提示：`highlighted = args.hintVisible && verdict == null && card.label == round.answerString`；blink 用 `HintAnimationMixin.startBlink()` 返回的 `Animation<double>`。
  3. `template_registry.dart`：import 新模板并在 `withDefaults()` 追加 `r.register(const LogicPlaceTemplate());`。
  4. `tools/gen_logic_images.py`：新增
     ```python
     def make_bowl_front(words, dst):
         """碗前沿遮挡层：daily_wan 原图 500×500 中碗口前沿以下的像素，其余透明。"""
         im = Image.open(card_path("daily_wan", words)).convert("RGBA")
         out = Image.new("RGBA", SIZE, (0, 0, 0, 0))
         src = im.load(); dst_px = out.load()
         cx, cy, rx, ry = 250, 192, 226, 96
         for y in range(SIZE[1]):
             for x in range(SIZE[0]):
                 if src[x, y][3] == 0:
                     continue
                 t = (x - cx) / rx
                 front = y > cy if abs(t) >= 1 else y >= cy + ry * math.sqrt(1 - t * t)
                 if front:
                     dst_px[x, y] = src[x, y]
         out.save(dst)
     ```
     加入 `jobs`：`(CARD_DIR / "fangwei_bowl_front.png", lambda: make_bowl_front(words, CARD_DIR / "fangwei_bowl_front.png"))`；docstring 产物列表补一行。
  5. 运行 `python tools/gen_logic_images.py`，确认打印已生成 `assets/content/cards/fangwei_bowl_front.png`（其余文件跳过）；用 `python -c "from PIL import Image; im=Image.open('assets/content/cards/fangwei_bowl_front.png'); print(im.size, im.mode, im.getchannel('A').getbbox())"` 检查输出 `(500, 500) RGBA (23, 193, 477, 408)`（原图坐标前沿 bbox，等价于原型 454×316 裁剪坐标 (0,101,454,316) + 偏移 (23,92)）。
  6. `assets/content/cards/ATTRIBUTION.md` 末尾追加一条：`fangwei_bowl_front.png` 碗前沿遮挡层（由既有 ARASAAC 碗图卡 `daily_wan.png` 经 PIL 裁出前沿部分，项目自生成）。

- [x] **Step 4: 运行测试确认全过**

  Run: `flutter test test/logic_place_template_test.dart test/practice_logic_template_test.dart`
  Expected: 全部 PASS。
  若 `house_fb` back 落点被参照物挡住导致拖放失败，确认落点区层在 Stack 最后（最上层）且参照物包 `IgnorePointer`。

- [x] **Step 5: 提交**

  ```powershell
  git add lib/features/practice/practice_logic_template.dart lib/features/training/engine/template_registry.dart lib/features/training/templates/logic_place/logic_place_template.dart tools/gen_logic_images.py assets/content/cards/fangwei_bowl_front.png assets/content/cards/ATTRIBUTION.md test/logic_place_template_test.dart test/practice_logic_template_test.dart docs/superpowers/specs/2026-12-20-practice-logic-fangwei-place-design.md docs/superpowers/plans/2026-12-20-practice-logic-fangwei-place.md
  git commit -m "feat(practice): logicPlace 放一放拖拽落点模板与碗前沿遮挡层"
  ```

---

### Task 2: 20119 题库 40 题 + 工具链生成 + 真实数据测试

**Files:**
- Modify: `tools/course_catalog_data.py`（`LOGIC_TEMPLATE_IDS` + 20119 模板）
- Modify: `tools/logic_course_data.py`（`PLACE_RELATIONS`、`_place_group`、`HAND_COURSES["20119"]`、`CONTENT_SPECS["20119"]`）
- Modify: `tools/gen_logic_courses.py`（`convert_place_rounds`、`validate_course` 的 `logicPlace` 分支）
- 重生成：`assets/content/courses/2.json`、`assets/content/courses/logic.json`、`assets/audio/courses/logic_<hash>.mp3`（40 条新增；确认后删除旧「它在哪里？」孤儿音频）
- Modify: `test/practice_course_catalog_test.dart`
- Modify: `test/practice_logic_templates_test.dart`（真实 40 回合渲染回归）
- Modify: `test/practice_logic_select_test.dart`（真实目录测试更新）

**Interfaces:**
- Consumes: Task 1 `LogicPlaceTemplate`、`LogicTemplate.place`、`LogicTemplate.byId('logicPlace')`。
- Produces: `logic.json` 中 `20119` 40 回合 `logicPlace`（字段见 spec §4.1），`contents` c1–c4 各 10 个 roundKey；`PLACE_RELATIONS`、`PLACE_SPEECH_NAMES`（`{"狗": "小狗", "猫": "小猫"}`）、`place_speech_name(label)` 与 `_place_group(layout, reference, items)`；`gen_logic_courses.py` 校验 `logicPlace` 回合（题干口语名用 `place_speech_name`，物品卡 label 仍为词表「狗/猫」）。

- [x] **Step 1: 写/改真实数据测试（预期先失败）**

  1. `test/practice_course_catalog_test.dart`：
     - import `package:ai4asd/content/models/answer_type.dart`；
     - 模板映射表 `'20119': 'logicChoice'` → `'logicPlace'`；
     - `'领域 2 逻辑题池：每门课 ≥6 题且格式合法'` 的 switch 在 `logicOrder` 后加 `logicPlace` 分支：`promptCards.length == 1`、`questionCards.length == 1`、`destCards.length == 2`、`answerType == AnswerType.stringEqual`、`destCards` 的 `extra['zone']` 非空且互异、`destCards.map((c) => c.label)` 包含 `answerString`、`r.extra['layout']` ∈ `{'table_lr','table_ud','bowl_io','house_fb'}`；
     - 重写 `'20119 方位：前后/左右/上下/里外 四组各 10 题 logicPlace'`：
       ```dart
       final catalog = await const AssetCourseCatalogRepository().load();
       final course = catalog.findCourse(2, '20119')!;
       expect(course.template, 'logicPlace');
       final contents = catalog.logicContentsOf('20119');
       expect(contents.map((c) => c.label).toList(), ['前后', '左右', '上下', '里外']);
       final rounds = {for (final r in catalog.logicRoundsOf('20119')) r.contentKey: r};
       expect(rounds.length, 40);
       expect(rounds.values.map((r) => r.questionString).toSet().length, 40);
       final groups = [
         (id: 0, layout: 'house_fb', ref: '房子', items: [('小狗', '狗'), ('小猫', '猫'), ('兔子', '兔子'), ('球', '球'), ('汽车', '汽车')], answers: ['前面', '后面']),
         (id: 1, layout: 'table_lr', ref: '桌子', items: [('球', '球'), ('小猫', '猫'), ('小狗', '狗'), ('苹果', '苹果'), ('积木', '积木')], answers: ['左边', '右边']),
         (id: 2, layout: 'table_ud', ref: '桌子', items: [('小猫', '猫'), ('球', '球'), ('苹果', '苹果'), ('积木', '积木'), ('书包', '书包')], answers: ['上面', '下面']),
         (id: 3, layout: 'bowl_io', ref: '碗', items: [('苹果', '苹果'), ('橘子', '橘子'), ('香蕉', '香蕉'), ('草莓', '草莓'), ('积木', '积木')], answers: ['里面', '外面']),
       ];
       for (final g in groups) {
         final c = contents[g.id];
         final expectedKeys = [for (var i = 1; i <= 10; i++) '20119-${(g.id * 10 + i).toString().padLeft(2, '0')}'];
         expect(c.roundKeys, expectedKeys);
         for (var r = 0; r < 10; r++) {
           final round = rounds[expectedKeys[r]]!;
           final (spoken, cardLabel) = g.items[r % 5];
           final answer = g.answers[r % 2];
           expect(round.templateKey, 'logicPlace');
           expect(round.extra['layout'], g.layout);
           expect(round.promptCards.single.label, g.ref);
           expect(round.questionCards.single.label, cardLabel);
           expect(round.destCards.map((d) => d.label).toList(), g.answers);
           expect(round.answerString, answer);
           expect(round.questionString, '把$spoken放到${g.ref}$answer');
         }
       }
       ```
  2. `test/practice_logic_select_test.dart` 的 `'真实目录：方位选择页 → 选前后 → 会话只出前后组 2 题'` 改名/改为 10 题：选 `前后` 开始后断言 `方位 · 放一放`、`把小狗放到房子前面`、`第 1/10 题`，并断言 `container.read(roundEngineProvider).session!.rounds.map((r) => r.contentKey).toSet() == {for (var i = 1; i <= 10; i++) '20119-${i.toString().padLeft(2, '0')}'}`（`_pump` 返回值接住 container）。
  3. `test/practice_logic_templates_test.dart` 真实数据回归组新增 `'20119 方位：全部 40 回合用 LogicPlaceTemplate 可渲染且注册表命中'`：真实目录 `logicRoundsOf('20119')` 长度 40；`expect(RoundTemplateRegistry.withDefaults().byKey('logicPlace'), isA<LogicPlaceTemplate>())`；逐回合 `_pumpTemplate(..., const LogicPlaceTemplate(), ...)` 无异常，`pumpWidget(SizedBox.shrink())` 收尾。import `logic_place_template.dart`。

- [x] **Step 2: 跑测试确认失败**

  Run: `flutter test test/practice_course_catalog_test.dart test/practice_logic_select_test.dart test/practice_logic_templates_test.dart`
  Expected: FAIL（20119 仍是旧 8 题 `logicChoice`：题数/模板/文案断言失败）。

- [x] **Step 3: 改数据工具链并重生成**

  1. `tools/course_catalog_data.py`：`LOGIC_TEMPLATE_IDS` 加 `"logicPlace"`；课程表 20119 行改 `("20119", "方位", "logicPlace", "scene_fangwei_1"),`。
  2. `tools/logic_course_data.py`：
     - 新增 `PLACE_RELATIONS = {"table_lr": [("left", "左边"), ("right", "右边")], "table_ud": [("above", "上面"), ("below", "下面")], "bowl_io": [("inside", "里面"), ("outside", "外面")], "house_fb": [("front", "前面"), ("back", "后面")]}`；
     - 新增 `PLACE_SPEECH_NAMES = {"狗": "小狗", "猫": "小猫"}` 与 `def place_speech_name(label): return PLACE_SPEECH_NAMES.get(label, label)`（词表卡 label「狗/猫」→ 题干口语名「小狗/小猫」；沿用 20111 惯例）；
     - 新增 `_place_group(layout, reference, items)`：`for r in range(len(items) * 2)` 生成 `{"layout": layout, "reference": reference, "item": items[r % len(items)], "zone": PLACE_RELATIONS[layout][r % 2][0]}`；
     - `HAND_COURSES["20119"] = _place_group("house_fb", "build_fangzi", ["animal_gou", "animal_mao", "animal_tuzi", "daily_qiu", "vehicle_qiche"]) + _place_group("table_lr", "furniture_zhuozi", ["daily_qiu", "animal_mao", "animal_gou", "fruit_pingguo", "toy_jimu"]) + _place_group("table_ud", "furniture_zhuozi", ["animal_mao", "daily_qiu", "fruit_pingguo", "toy_jimu", "stationery_shubao"]) + _place_group("bowl_io", "daily_wan", ["fruit_pingguo", "fruit_juzi", "fruit_xiangjiao", "fruit_caomei", "toy_jimu"])`（顺序 = 前后、左右、上下、里外）；
     - `CONTENT_SPECS["20119"] = [("c1", "前后", list(range(1, 11))), ("c2", "左右", list(range(11, 21))), ("c3", "上下", list(range(21, 31))), ("c4", "里外", list(range(31, 41)))]`。
  3. `tools/gen_logic_courses.py`：
     - import `PLACE_RELATIONS, place_speech_name`；
     - 新增 `convert_place_rounds(info)`：每条 spec 用 `word(spec["reference"])`/`word(spec["item"])`，`zones = PLACE_RELATIONS[spec["layout"]]`，`answer = dict(zones)[spec["zone"]]`，`spoken = place_speech_name(item["label"])`，返回 `{"questionString": f"把{spoken}放到{reference['label']}{answer}", "promptCards": [reference], "questionCards": [item], "destCards": [{"label": label, "zone": key} for key, label in zones], "answerString": answer, "layout": spec["layout"], "answerType": "stringEqual"}`；
     - `convert_hand_rounds` 开头 `if template == "logicPlace": return convert_place_rounds(info)`；
     - `validate_course` 在 `logicOrder` / `logicClassify` 分支之前加 `logicPlace` 分支并 `continue`：校验 `answerType == "stringEqual"`、1 张 `promptCards`、1 张 `questionCards`、2 张 `destCards`（label 与 zone 各自唯一）、`layout` 合法且 `destCards` 的 zone 集合 = 该 layout 的 zone 集合且 label 一一对应、`answerString` ∈ dest labels、`questionString == f"把{place_speech_name(item.label)}放到{ref.label}{answerString}"`、同课题干唯一（函数顶部加 `seen_questions = set()`，分支中 `check(question not in seen_questions, ...)` 后 `add`）；
     - 题数校验：`validate_course` 原有 `exact_count=False` 分支对手工课限制 `6 <= len(rounds) <= 10`，20119 为 40 题会被拦；当 `template == "logicPlace"` 时把题数校验改为 `check(len(rounds) == 40, f"{course_id} logicPlace 题数应为 40，实际 {len(rounds)}", errors)`（其余手工课仍 6–10）。
  4. 运行生成（PowerShell）：
     ```powershell
     python tools/gen_course_catalog.py
     git status --short assets/content/courses
     python tools/gen_logic_courses.py
     python tools/gen_logic_courses.py
     python tools/gen_logic_audio.py
     ```
     Expected：`gen_course_catalog.py` 后只有 `assets/content/courses/2.json` 变化（仅 20119 的 `"template": "logicPlace"`）；`gen_logic_courses.py` 输出「已生成：30 门逻辑课程，308 道题，145 个子内容」且连续两次运行后 `logic.json` 字节一致（`git diff --stat` 不增加）；`gen_logic_audio.py` 生成 40 条新 mp3、失败 0。
  5. 旧「它在哪里？」音频：`python -c "import hashlib;print('logic_'+hashlib.sha1('它在哪里？'.encode('utf-8')).hexdigest()[:10]+'.mp3')"` 得文件名；确认 `logic.json` 不再引用（`Select-String -Path assets/content/courses/logic.json -Pattern '它在哪里'` 无命中）后用 `git rm assets/audio/courses/<该文件名>` 删除孤儿。

- [x] **Step 4: 跑测试确认通过**

  Run: `flutter test test/practice_course_catalog_test.dart test/practice_logic_select_test.dart test/practice_logic_templates_test.dart test/logic_place_template_test.dart`
  Expected: 全部 PASS。如 20119 选择页真实目录测试里选择页胶囊或会话顶栏断言失败，核对 `LogicSelectScreen` 流程（无需改页面代码，只更新期望文本与题数）。

- [x] **Step 5: 提交**

  ```powershell
  git add tools/course_catalog_data.py tools/logic_course_data.py tools/gen_logic_courses.py assets/content/courses/2.json assets/content/courses/logic.json assets/audio/courses test/practice_course_catalog_test.dart test/practice_logic_templates_test.dart test/practice_logic_select_test.dart
  git commit -m "feat(logic): 20119 方位改 40 题 logicPlace 拖拽落点题库与语音"
  ```

---

### Task 3: 端到端会话测试 + 文档 + 全量验证与 APK

**Files:**
- Modify: `test/practice_logic_select_test.dart`（新增真实目录拖拽端到端用例）
- Modify: `README.md`
- Modify: `docs/superpowers/specs/2026-12-20-practice-logic-select-content-design.md`（顶部加部分被取代指针）
- 回填本计划复选框

**Interfaces:**
- Consumes: Task 1 `LogicPlaceTemplate` + Task 2 真实 20119 数据与 `LogicSelectScreen` → 会话流程（无新接口）。

- [x] **Step 1: 写失败的端到端用例（`test/practice_logic_select_test.dart`）**

  > 注（Ruling）：`SessionAssembler._generalRounds` 在 general 模式下会 `shuffle` 回合（现有 lib 行为，不改 lib），所以首题不固定是 `20119-11`。用例必须从 `roundEngineProvider.currentRound` 动态读当前回合的物品/正确落点/错误落点。

  ```dart
  Future<void> _dragPlace(WidgetTester tester, String item, String zone) async {
    final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(ValueKey('logic-place-item-$item'))));
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.moveTo(
        tester.getCenter(find.byKey(ValueKey('logic-place-zone-$zone'))));
    await tester.pump();
    await gesture.up();
    await tester.pump();
  }

  testWidgets('真实目录：选左右 → 拖错停留计错，拖对进入第 2/10 题', (tester) async {
    final catalog = (await tester.runAsync(
      () => const AssetCourseCatalogRepository().load(),
    ))!;
    final container = await _pump(
      tester,
      location: '/practice/2/20119?content=20119-c2',
      catalogRepository: FixedCourseCatalogRepository(catalog),
    );
    expect(find.text('方位 · 放一放'), findsOneWidget);
    expect(find.text('第 1/10 题'), findsOneWidget);

    final firstRound = container.read(roundEngineProvider).currentRound!;
    final item = firstRound.questionCards.single.label;
    final correct = firstRound.answerString!;
    final wrong = firstRound.destCards
        .map((d) => d.label)
        .firstWhere((l) => l != correct);
    expect(find.text(firstRound.questionString), findsOneWidget);
    expect(find.byKey(ValueKey('logic-place-item-$item')), findsOneWidget);

    // 拖错：停留第 1 题并计 1 次错误。
    await _dragPlace(tester, item, wrong);
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('第 1/10 题'), findsOneWidget);
    expect(container.read(roundEngineProvider).totalMistakes, 1);

    // 拖对：900ms 后进入第 2/10 题（新回合题干与题号更新）。
    await _dragPlace(tester, item, correct);
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('第 2/10 题'), findsOneWidget);
    final secondRound = container.read(roundEngineProvider).currentRound!;
    expect(secondRound.contentKey, isNot(firstRound.contentKey));
    expect(find.text(secondRound.questionString), findsOneWidget);
    expect(find.text(firstRound.questionString), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  ```
  （若 `_dragPlace` 期间提示音/计时器导致 `pumpAndSettle` 超时，用固定 `pump` 不用 `pumpAndSettle`。）

- [x] **Step 2: 运行确认通过（若失败按输出修复测试节奏/时序）**

  Run: `flutter test test/practice_logic_select_test.dart`
  Expected: PASS（若此前未通过，检查 drop 后 verdict 渲染与 900ms/700ms 推进）。

- [x] **Step 3: 更新文档**

  1. `README.md`：
     - 架构速览领域 2：「（配一配 / 选一选 / 分一分 / 排一排 / 记一记 / 放一放；…）」；模板列表加 `logicPlace`；
     - 练习课程目录：`logic.json` 题数 276 → 308（30 门课，`20119 方位` 4 组 × 10 题 `logicPlace` 拖拽落点）；
     - ② 段口径：领域 2 六种题型；`20119` 由 `(scene, n)` 场景图改 `logicPlace`（参照物 + 物品 + 两个方位落点区，`layout` ∈ `table_lr/table_ud/bowl_io/house_fb`）。
     - 素材口径（§素材来源与口径）：在 `tools/gen_logic_images.py` 自生成清单里补「碗前沿遮挡层 `fangwei_bowl_front.png` 1 张（由既有碗图卡派生）」；`scene_fangwei_1..10.png` 仍保留（20119 图标用 `scene_fangwei_1`）。
     - 全局搜索确认无残留「5 个逻辑模板 / 五种逻辑题型 / 276 题」等旧口径。
  2. `docs/superpowers/specs/2026-12-20-practice-logic-select-content-design.md` 顶部列表加：
     `- 部分被取代（2026-12-20）：`docs/superpowers/specs/2026-12-20-practice-logic-fangwei-place-design.md` 将 20119 方位从 logicChoice 4 组 × 2 题改为 logicPlace 拖拽落点 4 组 × 10 题；选择页/子内容流程与其余课程口径沿用本规格。`
  3. `docs/superpowers/specs/2026-12-20-practice-logic-fangwei-place-design.md` §8 的枚举说明「把物品拖到对应的位置」改为「把物品拖到指定的位置」（与 §2.1 及实现 `practice_logic_template.dart` 一致；Task 1 review 记的 Minor）。
  4. 同步洗牌口径到本规格 §10.5 / §11.1：general 模式沿用现有 `SessionAssembler._generalRounds` 洗牌（不改 lib），会话首题在所选子内容 10 题内随机；验收/测试按 `roundEngineProvider.currentRound` 的题干与落点动态断言（不再写死首题 `把小狗放到房子前面` / `把球放到桌子左边` / 下一题 `把小猫放到桌子右边`），题号仍为 `第 1/10 题` → `第 2/10 题`。

- [x] **Step 4: 全量验证**

  ```powershell
  python tools/gen_logic_courses.py
  python tools/gen_logic_images.py
  git diff --exit-code assets/content/courses/logic.json
  flutter analyze
  flutter test --concurrency=1
  flutter build apk --debug
  ```
  Expected：工具 0 错且 `logic.json` 无 diff（幂等）；`flutter analyze` No issues found；全部测试通过（698 + 新增约 15–20 例）；APK 构建成功输出 `build/app/outputs/flutter-apk/app-debug.apk`。

- [x] **Step 5: 回填计划复选框并提交**

  将本计划所有已完成步骤 `- [ ]` 改 `- [x]`。
  ```powershell
  git add README.md docs/superpowers/specs/2026-12-20-practice-logic-select-content-design.md docs/superpowers/specs/2026-12-20-practice-logic-fangwei-place-design.md docs/superpowers/plans/2026-12-20-practice-logic-fangwei-place.md test/practice_logic_select_test.dart
  git commit -m "docs: 同步方位放一放口径并补真实目录拖拽端到端测试"
  ```
  （不 push。）

---

## Self-Review

- Spec coverage：§4 数据模型 → Task 2；§5 题库 → Task 2；§6 模板 UI/交互 → Task 1；§7 工具链 → Task 1（碗前沿）+ Task 2（其余工具与音频）；§8 集成 → Task 1 枚举/注册表 + Task 2/3 真实数据链路测试；§9 文件清单 → Task 1–3；§10 测试计划 → Task 1（模板 1、2、3、4 部分）、Task 2（真实数据 4、模板枚举、40 回合回归）、Task 3（选择页/会话 5、工具与回归 6）；§11 验收 → Task 3 全量验证 + 手工真机可选。
- 类型一致性：`LogicTemplate.place`、`LogicPlaceTemplate`、Key 命名、`zone`/`layout`/`answerString` 字段在 Task 1–3 一致；`PLACE_RELATIONS` 键与 Dart `_layouts` 键集合一致。
- Review Focus 对应测试：① Task 1 用例 9；② Task 1 用例 2/8；③ Task 1 用例 4/6；④ Task 1 用例 4/5/7；⑤ Task 2 校验脚本 + 真实 40 回合渲染（`practice_logic_templates_test.dart`）+ Task 3 端到端。
