import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../content/course_catalog_repository.dart';
import '../../content/models/practice_course.dart';
import '../../content/models/word.dart';
import '../../content/word_bank_repository.dart';
import '../../core/storage/prefs_service.dart';
import '../../core/storage/storage_keys.dart';
import '../../core/ui/app_toast.dart';
import '../../core/ui/placeholder_image.dart';
import 'practice_courses.dart';
import 'practice_domain.dart';
import 'practice_rounds.dart';
import 'practice_template.dart';

/// 练习首页（规格 2026-12-19-practice-courses-design §5.2）：7 个领域底部页签 +
/// 左侧竖排领域标 + 右侧内容区。
///
/// 领域 1/2/3 展示课程目录网格（36/30/33 门）；领域 6 展示 8 类词库类别卡；
/// 领域 4/5/7 空态。
class PracticeHomeScreen extends ConsumerStatefulWidget {
  const PracticeHomeScreen({super.key, this.initialDomainId});

  /// `?domain=<1..7>`：初始选中的领域；缺省 / 非法回退认知训练。
  final int? initialDomainId;

  @override
  ConsumerState<PracticeHomeScreen> createState() => _PracticeHomeScreenState();
}

class _PracticeHomeScreenState extends ConsumerState<PracticeHomeScreen> {
  late int _domainId;

  @override
  void initState() {
    super.initState();
    _domainId = PracticeDomain.fromId(widget.initialDomainId).id;
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  void _selectDomain(int id) => setState(() => _domainId = id);

  Set<String> _disabledIds() => ref
      .read(sharedPrefsProvider)
      .getStringList(StorageKeys.wordsDisabled)
      .toSet();

  void _onCategoryTap(WordCategory category) {
    final usable = practiceUsableWords(category).length;
    if (usable < PracticeTemplate.minWords) {
      AppToast.show(
        context,
        '可用词不足（至少 ${PracticeTemplate.minWords} 个）',
      );
      return;
    }
    context.push('/practice/$_domainId/${category.categoryId}');
  }

  void _onCourseTap(PracticeCourse course, WordCategory resolved) {
    final usable = practiceUsableWords(resolved).length;
    if (usable < PracticeTemplate.minWords) {
      AppToast.show(
        context,
        '可用词不足（至少 ${PracticeTemplate.minWords} 个）',
      );
      return;
    }
    context.push('/practice/$_domainId/${course.courseId}');
  }

  /// 领域 2 逻辑课：有子内容的课先进入「请选择训练内容」页；无子内容直达会话。
  void _onLogicCourseTap(PracticeCourse course) {
    final catalog = ref.read(courseCatalogProvider).value;
    final count = catalog?.logicRoundsOf(course.courseId).length ?? 0;
    if (count == 0) {
      AppToast.show(context, '内容准备中');
      return;
    }
    final hasContents =
        catalog?.logicContentsOf(course.courseId).isNotEmpty ?? false;
    context.push(
      hasContents
          ? '/practice/2/${course.courseId}'
          : '/practice/2/${course.courseId}/session',
    );
  }

  @override
  Widget build(BuildContext context) {
    final domain = PracticeDomain.fromId(_domainId);
    final bankAsync = ref.watch(wordBankProvider);
    final catalogAsync =
        domain.usesCourses ? ref.watch(courseCatalogProvider) : null;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: _back),
        title: const Text('练习'),
      ),
      body: Column(
        children: [
          Expanded(child: _buildBody(domain, bankAsync, catalogAsync)),
          _DomainTabs(selectedId: _domainId, onSelect: _selectDomain),
        ],
      ),
    );
  }

  Widget _buildBody(
    PracticeDomain domain,
    AsyncValue<WordBank> bankAsync,
    AsyncValue<CourseCatalog>? catalogAsync,
  ) {
    if (bankAsync.isLoading || (catalogAsync?.isLoading ?? false)) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = bankAsync.error ?? catalogAsync?.error;
    if (error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('加载失败：$error', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () {
                ref.invalidate(wordBankProvider);
                ref.invalidate(courseCatalogProvider);
              },
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }
    final rawBank = bankAsync.requireValue;
    final catalog = catalogAsync?.value;
    final disabledIds = _disabledIds();
    final bank = applyDisabled(rawBank, disabledIds);
    return _DomainBody(
      domain: domain,
      bank: bank,
      rawBank: rawBank,
      catalog: catalog,
      disabledIds: disabledIds,
      onCategoryTap: _onCategoryTap,
      onCourseTap: _onCourseTap,
      onLogicTap: _onLogicCourseTap,
    );
  }
}

/// 领域内容区：左侧竖排领域标 + 右侧课程网格 / 类别网格或空态。
class _DomainBody extends StatelessWidget {
  const _DomainBody({
    required this.domain,
    required this.bank,
    required this.rawBank,
    required this.catalog,
    required this.disabledIds,
    required this.onCategoryTap,
    required this.onCourseTap,
    required this.onLogicTap,
  });

  final PracticeDomain domain;

  /// 已应用停用覆盖的词库（领域 6 类别网格用）。
  final WordBank bank;

  /// 原始词库（课程解析时自行应用停用覆盖）。
  final WordBank rawBank;
  final CourseCatalog? catalog;
  final Set<String> disabledIds;
  final void Function(WordCategory category) onCategoryTap;
  final void Function(PracticeCourse course, WordCategory resolved) onCourseTap;
  final void Function(PracticeCourse course) onLogicTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 20, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _DomainMarker(domain: domain),
          const SizedBox(width: 8),
          Expanded(child: _buildContent()),
        ],
      ),
    );
  }

  Widget _buildContent() {
    if (!domain.hasContent) return _EmptyDomain(domain: domain);
    if (domain.usesCourses && catalog != null) {
      return _CourseGrid(
        courses: catalog!.ofDomain(domain.id),
        catalog: catalog!,
        bank: rawBank,
        disabledIds: disabledIds,
        onCourseTap: onCourseTap,
        onLogicTap: onLogicTap,
      );
    }
    return _CategoryGrid(bank: bank, onCategoryTap: onCategoryTap);
  }
}

/// 左侧竖排领域标：红色编号圆 + 竖排领域名（逐字一列）。
class _DomainMarker extends StatelessWidget {
  const _DomainMarker({required this.domain});

  final PracticeDomain domain;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 48,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            key: const ValueKey('practice-domain-number'),
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: Color(0xFFE5534B),
              shape: BoxShape.circle,
            ),
            child: Text(
              '${domain.id}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Container(
                key: const ValueKey('practice-domain-name'),
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFBEED4),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final ch in domain.title.split(''))
                      Text(
                        ch,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF6D4C41),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 课程网格（领域 1/2/3）：宽屏 5 列、中等 3 列、窄屏 2 列，始终纵向滚动。
class _CourseGrid extends StatelessWidget {
  const _CourseGrid({
    required this.courses,
    required this.catalog,
    required this.bank,
    required this.disabledIds,
    required this.onCourseTap,
    required this.onLogicTap,
  });

  final List<PracticeCourse> courses;
  final CourseCatalog catalog;
  final WordBank bank;
  final Set<String> disabledIds;
  final void Function(PracticeCourse course, WordCategory resolved)
      onCourseTap;
  final void Function(PracticeCourse course) onLogicTap;

  static const double _spacing = 12;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 700 ? 5 : (width >= 440 ? 3 : 2);
        final cellW = (width - _spacing * (columns - 1)) / columns;
        final coverSize = (cellW * 0.5).clamp(44.0, 100.0);
        return GridView.builder(
          padding: const EdgeInsets.only(bottom: 8),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: _spacing,
            crossAxisSpacing: _spacing,
            mainAxisExtent: cellW,
          ),
          itemCount: courses.length,
          itemBuilder: (context, index) {
            final course = courses[index];
            if (course.template.isNotEmpty) {
              final count = catalog.logicRoundsOf(course.courseId).length;
              return _CourseCard(
                course: course,
                countText: '$count 题',
                enabled: count > 0,
                coverSize: coverSize,
                onTap: () => onLogicTap(course),
              );
            }
            final resolved = resolvePracticeCourse(
              course: course,
              catalog: catalog,
              bank: bank,
              disabledIds: disabledIds,
            );
            final usableCount = practiceUsableWords(resolved).length;
            return _CourseCard(
              course: course,
              countText: '$usableCount 个词',
              enabled: usableCount >= PracticeTemplate.minWords,
              coverSize: coverSize,
              onTap: () => onCourseTap(course, resolved),
            );
          },
        );
      },
    );
  }
}

class _CourseCard extends StatelessWidget {
  const _CourseCard({
    required this.course,
    required this.countText,
    required this.enabled,
    required this.coverSize,
    required this.onTap,
  });

  final PracticeCourse course;
  final String countText;
  final bool enabled;
  final double coverSize;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      color: enabled ? const Color(0xFFFFFDF9) : const Color(0xFFEEEEEE),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: course.icon.isEmpty
                      ? Icon(
                          Icons.image,
                          size: coverSize,
                          color: const Color(0xFFBDBDBD),
                        )
                      : CardImage(
                          url: course.icon,
                          label: course.name,
                          size: coverSize,
                        ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                course.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: enabled ? null : const Color(0xFF9E9E9E),
                ),
              ),
              const SizedBox(height: 1),
              Text(
                countText,
                style: const TextStyle(
                  fontSize: 11,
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

/// 类别网格：宽度 >= 700 用 4 列；空间合适时 2 行铺满一屏不滚动，
/// 否则 1:1 卡片可滚动；窄屏 2 列 1:1 可滚动。
class _CategoryGrid extends StatelessWidget {
  const _CategoryGrid({required this.bank, required this.onCategoryTap});

  final WordBank bank;
  final void Function(WordCategory category) onCategoryTap;

  static const double _columnBreakpoint = 700;
  static const double _spacing = 12;
  static const double _bottomPadding = 4;
  static const double _minFitHeight = 140;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        final columns = width >= _columnBreakpoint ? 4 : 2;
        final cellW = (width - _spacing * (columns - 1)) / columns;

        // 4 列时若类别数不超过 2 行（≤ 8 类）且 2 行高度合适，
        // 就铺满一屏并禁止滚动；类别更多、过高（大屏 / 竖屏）或
        // 过矮时退回 1:1 卡片滚动。
        double? fitCellH;
        if (columns == 4 && bank.categories.length <= columns * 2) {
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
          padding: const EdgeInsets.only(bottom: _bottomPadding),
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
              // 高度不足（窄屏 / 矮卡片 / 大字体）时封面按剩余高度等比缩小，
              // 固定文字不被挤压，避免 RenderFlex 溢出。
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: cover == null
                      ? Icon(
                          Icons.image,
                          size: coverSize,
                          color: const Color(0xFFBDBDBD),
                        )
                      : CardImage(
                          url: cover,
                          label: category.name,
                          size: coverSize,
                        ),
                ),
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

/// 空领域占位：领域图标 +「内容准备中」+ 说明。
class _EmptyDomain extends StatelessWidget {
  const _EmptyDomain({required this.domain});

  final PracticeDomain domain;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(domain.icon, size: 56, color: const Color(0xFFBDBDBD)),
          const SizedBox(height: 12),
          const Text(
            '内容准备中',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            '这一类的词卡和词音还在准备中',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, color: Color(0xFF8D6E63)),
          ),
        ],
      ),
    );
  }
}

/// 底部 7 个领域页签：选中项高亮，点击切换领域（本地状态，不跳路由）。
class _DomainTabs extends StatelessWidget {
  const _DomainTabs({required this.selectedId, required this.onSelect});

  final int selectedId;
  final void Function(int domainId) onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      decoration: const BoxDecoration(
        color: Color(0xFFFBEED4),
        border: Border(top: BorderSide(color: Color(0xFFE6D3A8))),
      ),
      child: Row(
        children: [
          for (final domain in PracticeDomain.values)
            Expanded(
              // Material 在各页签自身层：选中底色与水波画在页签层，
              // 不被外层 Container 的不透明底色盖住。
              child: Material(
                color: domain.id == selectedId
                    ? const Color(0xFFFFE7B8)
                    : Colors.transparent,
                child: InkWell(
                  key: ValueKey('practice-domain-tab-${domain.id}'),
                  onTap: () => onSelect(domain.id),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        domain.icon,
                        size: 22,
                        color: domain.id == selectedId
                            ? const Color(0xFFB45309)
                            : const Color(0xFF8D6E63),
                      ),
                      const SizedBox(height: 2),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            domain.title,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: domain.id == selectedId
                                  ? const Color(0xFFB45309)
                                  : const Color(0xFF8D6E63),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
