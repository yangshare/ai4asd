# 补练类别页布局优化（方案 A）实现计划

> **面向 AI 代理的工作者：** 必需子技能：使用 superpowers:subagent-driven-development（推荐）或 superpowers:executing-plans 逐任务实现此计划。步骤使用复选框（`- [ ]`）语法来跟踪进度。

> **进度口径**：本文件的复选框于 2026-12-15 按 git log 与代码实际状态回填；
> 未勾项为尚未执行的人工验收。以 git log 与代码为准。

**目标：** 将 `/practice` 类别选择页改为自适应四列大图卡布局：横屏平板一屏显示 8 类且不滚动，卡片接近方形、封面约 100px；窄屏保持 2 列滚动。

**架构：** 只改 `practice_screen.dart` 内的私有布局组件 `_CategoryGrid` 与 `_CategoryCard`。布局在副标题下方的 `Expanded > LayoutBuilder` 中按可用宽高计算列数、行高与封面尺寸；交互（点卡片弹层、停用词禁用、`?category=` 自动弹层）保持原样。

**技术栈：** Flutter / Dart 3.14 / material_ui / flutter_test / Riverpod（仅沿用现有测试容器）

**规格：** `docs/superpowers/specs/2026-12-14-practice-layout-optimization-design.md`

---

## 文件结构

- 修改 `lib/features/practice/practice_screen.dart`：新增 `dart:math` 导入；重写 `_CategoryGrid`（断点、铺满模式判定、GridDelegate、封面尺寸计算）与 `_CategoryCard`（视觉规格）。无新增文件。
- 修改 `test/practice_screen_test.dart`：新增横屏平板视口辅助函数与 2 个 widget 测试（布局 / 视觉规格）；现有用例不改。

---

### 任务 1：自适应四列大图卡布局与卡片视觉

**文件：**
- 修改：`lib/features/practice/practice_screen.dart:1-12`（导入）、`lib/features/practice/practice_screen.dart:154-268`（`_CategoryGrid` / `_CategoryCard`）
- 测试：`test/practice_screen_test.dart:42-47`（辅助函数）、`test/practice_screen_test.dart:49-196`（新增用例）

- [x] **步骤 1：编写失败的测试**

在 `test/practice_screen_test.dart` 的 `_wideViewport` 函数之后（约第 47 行后）新增辅助函数：

```dart
/// 横屏平板 845×480：4 列 × 2 行铺满一屏，不滚动。
void _landscapeTabletViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(845, 480);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}
```

在 `main()` 内、`testWidgets('窄屏 360x640：页面可滚动且不溢出', ...)` 之前新增两个测试：

```dart
  testWidgets('845×480 横屏：4 列 × 2 行铺满一屏不滚动', (tester) async {
    _landscapeTabletViewport(tester);
    await _pumpPractice(tester);

    expect(tester.takeException(), isNull);
    expect(find.byType(Card), findsNWidgets(8));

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
      final rect = tester.getRect(find.text(name));
      expect(rect.bottom, lessThanOrEqualTo(480), reason: name);
    }

    // 4 列 × 2 行：前 4 类同一行，后 4 类在同一行的更下方。
    final firstRowTop = tester.getTopLeft(find.text('食物')).dy;
    for (final name in ['水果', '日常用品', '动物']) {
      expect(
        tester.getTopLeft(find.text(name)).dy,
        closeTo(firstRowTop, 0.5),
        reason: name,
      );
    }
    final secondRowTop = tester.getTopLeft(find.text('身体部位')).dy;
    expect(secondRowTop, greaterThan(firstRowTop));
    for (final name in ['衣物', '交通工具', '动作词']) {
      expect(
        tester.getTopLeft(find.text(name)).dy,
        closeTo(secondRowTop, 0.5),
        reason: name,
      );
    }

    final grid = tester.widget<GridView>(find.byType(GridView));
    expect(grid.physics, isA<NeverScrollableScrollPhysics>());
    expect(grid.padding, const EdgeInsets.fromLTRB(20, 0, 20, 16));
  });

  testWidgets('卡片与副标题视觉规格：暖白、圆角 18、无外边距、大封面', (tester) async {
    _landscapeTabletViewport(tester);
    await _pumpPractice(tester);

    final cards = tester.widgetList<Card>(find.byType(Card)).toList();
    expect(cards, hasLength(8));
    expect(cards.every((c) => c.margin == EdgeInsets.zero), isTrue);
    expect(cards.first.color, const Color(0xFFFFFDF9));
    final shape = cards.first.shape as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.circular(18));

    final subtitle = tester.widget<Text>(find.text('选一类，陪孩子多练几轮'));
    expect(subtitle.style?.fontSize, 15);

    final nameText = tester.widget<Text>(find.text('食物'));
    expect(nameText.style?.fontSize, 19);

    final countText = tester.widget<Text>(find.text('4 个词').first);
    expect(countText.style?.fontSize, 13);

    final cover = tester.widgetList<CardImage>(find.byType(CardImage)).first;
    expect(cover.size, inInclusiveRange(90, 105));
  });
```

- [x] **步骤 2：运行测试验证失败**

运行：`flutter test test/practice_screen_test.dart`

预期：新增用例 FAIL——现状 845×480 走 2 列分支，`身体部位`/`动作词` 底边超出 480、`GridView.physics` 不是 `NeverScrollableScrollPhysics`；卡片 `margin` 非零、`color` 不是 `0xFFFFFDF9`、圆角不是 18、副标题字号是 18、类别名字号是 20、封面尺寸约 64。

- [x] **步骤 3：编写实现代码**

在 `lib/features/practice/practice_screen.dart` 文件顶部新增导入（放在最前，后空一行再接 package 导入）：

```dart
import 'dart:math' as math;
```

将 `lib/features/practice/practice_screen.dart` 中 `/// 类别网格：宽屏 4 列 × 2 行；窄屏 2 列可滚动。` 到文件末尾（第 154-268 行，`_CategoryGrid` 与 `_CategoryCard` 两个类）整体替换为：

```dart
/// 类别网格：宽度 >= 700 用 4 列；空间合适时 2 行铺满一屏不滚动，
/// 否则 1:1 卡片可滚动；窄屏 2 列 1:1 可滚动。
class _CategoryGrid extends StatelessWidget {
  const _CategoryGrid({required this.bank, required this.onCategoryTap});

  final WordBank bank;
  final void Function(WordCategory category) onCategoryTap;

  static const double _columnBreakpoint = 700;
  static const double _spacing = 12;
  static const double _horizontalPadding = 20;
  static const double _bottomPadding = 16;
  static const double _minFitHeight = 140;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 10, 20, 8),
          child: Text(
            '选一类，陪孩子多练几轮',
            style: TextStyle(fontSize: 15, color: Color(0xFF8D6E63)),
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final height = constraints.maxHeight;
              final columns = width >= _columnBreakpoint ? 4 : 2;
              final cellW = (width -
                      _horizontalPadding * 2 -
                      _spacing * (columns - 1)) /
                  columns;

              // 4 列时若 2 行高度合适，就铺满一屏并禁止滚动；
              // 过高（大屏 / 竖屏）或过矮时退回 1:1 卡片滚动。
              double? fitCellH;
              if (columns == 4) {
                final fitH = (height - _bottomPadding - _spacing) / 2;
                if (fitH >= _minFitHeight && fitH <= cellW * 1.1) {
                  fitCellH = fitH;
                }
              }
              final cardH = fitCellH ?? cellW;
              final coverSize = (math.min(cellW, cardH) * 0.55)
                  .floor()
                  .clamp(56, 140)
                  .toDouble();

              return GridView.builder(
                padding: const EdgeInsets.fromLTRB(
                  _horizontalPadding,
                  0,
                  _horizontalPadding,
                  _bottomPadding,
                ),
                physics: fitCellH != null
                    ? const NeverScrollableScrollPhysics()
                    : null,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: _spacing,
                  crossAxisSpacing: _spacing,
                  mainAxisExtent: fitCellH,
                  childAspectRatio: 1,
                ),
                itemCount: bank.categories.length,
                itemBuilder: (context, index) {
                  final category = bank.categories[index];
                  return _CategoryCard(
                    category: category,
                    coverSize: coverSize,
                    onTap: () => onCategoryTap(category),
                  );
                },
              );
            },
          ),
        ),
      ],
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
      margin: EdgeInsets.zero,
      color: enabled ? const Color(0xFFFFFDF9) : const Color(0xFFEEEEEE),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (cover == null)
                Icon(
                  Icons.image,
                  size: coverSize,
                  color: const Color(0xFFBDBDBD),
                )
              else
                CardImage(
                  url: cover,
                  label: category.name,
                  size: coverSize,
                ),
              const SizedBox(height: 4),
              Text(
                category.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                  color: enabled ? null : const Color(0xFF9E9E9E),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '${usable.length} 个词',
                style: const TextStyle(
                  fontSize: 13,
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

- [x] **步骤 4：运行测试验证通过**

运行：`flutter test test/practice_screen_test.dart`

预期：全部 PASS（含原有 1280×800、360×640 用例与新增 2 个用例）。

- [x] **步骤 5：全量静态检查与回归**

运行：`flutter analyze`

预期：No issues found。

运行：`flutter test`

预期：所有测试 PASS，无新增失败。

- [x] **步骤 6：Commit**

```powershell
git add lib/features/practice/practice_screen.dart test/practice_screen_test.dart
git commit -m "feat(practice): 补练类别页改为自适应四列大图卡布局" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```
