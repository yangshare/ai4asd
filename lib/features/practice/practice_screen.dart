import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../content/models/word.dart';
import '../../content/word_bank_repository.dart';
import '../../core/storage/prefs_service.dart';
import '../../core/storage/storage_keys.dart';
import '../../core/ui/app_toast.dart';
import '../../core/ui/placeholder_image.dart';
import 'practice_rounds.dart';
import 'practice_template.dart';

/// 补练类别选择页（规格 §4.2）：8 类词库网格 + 题型弹层。
class PracticeScreen extends ConsumerStatefulWidget {
  const PracticeScreen({super.key, this.initialCategoryId});

  /// `?category=<id>`：进入后自动打开该类别题型弹层（结算页「换个题型」用）。
  final String? initialCategoryId;

  @override
  ConsumerState<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends ConsumerState<PracticeScreen> {
  bool _autoSheetHandled = false;

  @override
  void didUpdateWidget(covariant PracticeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 路由复用时（同一路径、仅 query 变化）允许再次自动打开。
    if (oldWidget.initialCategoryId != widget.initialCategoryId) {
      _autoSheetHandled = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(wordBankProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('补练')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('词库加载失败：$e', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => ref.invalidate(wordBankProvider),
                child: const Text('重试'),
              ),
            ],
          ),
        ),
        data: (rawBank) {
          final bank = applyDisabled(rawBank, _disabledIds());
          _maybeAutoOpen(bank);
          return _CategoryGrid(bank: bank, onCategoryTap: _onCategoryTap);
        },
      ),
    );
  }

  Set<String> _disabledIds() => ref
      .read(sharedPrefsProvider)
      .getStringList(StorageKeys.wordsDisabled)
      .toSet();

  void _maybeAutoOpen(WordBank bank) {
    final categoryId = widget.initialCategoryId;
    if (_autoSheetHandled || categoryId == null || categoryId.isEmpty) return;
    _autoSheetHandled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final category in bank.categories) {
        if (category.categoryId == categoryId) {
          _openTemplateSheet(category);
          return;
        }
      }
    });
  }

  void _onCategoryTap(WordCategory category) {
    final usable = practiceUsableWords(category).length;
    if (usable < PracticeTemplate.minWords) {
      AppToast.show(
        context,
        '可用词不足（至少 ${PracticeTemplate.minWords} 个）',
      );
      return;
    }
    _openTemplateSheet(category);
  }

  void _openTemplateSheet(WordCategory category) {
    final usable = practiceUsableWords(category).length;
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        // 矮窗口（如 600 高）下 4 个选项会超出弹层高度：交给滚动视图。
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
                child: Text(
                  '${category.name} · 选一种练法',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              for (final template in PracticeTemplate.values)
                ListTile(
                  enabled: usable >= PracticeTemplate.minWords,
                  leading: Icon(template.icon),
                  title: Text(
                    template.title,
                    style: const TextStyle(fontSize: 18),
                  ),
                  subtitle: Text(
                    usable >= PracticeTemplate.minWords
                        ? template.description
                        : '可用词不足（至少 ${PracticeTemplate.minWords} 个）',
                  ),
                  onTap: () async {
                    Navigator.of(sheetContext).pop();
                    final result = await context.push<String>(
                      '/practice/${category.categoryId}/${template.id}',
                    );
                    if (!mounted) return;
                    // 从结算页「换个题型」pop 回来：留在本页并重开该类别弹层，
                    // 不重建路由栈（保留今日页在下层）。
                    if (result == practiceChangeTemplateResult) {
                      _openTemplateSheet(category);
                    }
                  },
                ),
              const SizedBox(height: 8),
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
  static const double _horizontalPadding = 20;
  static const double _bottomPadding = 16;
  static const double _minFitHeight = 140;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(
            _horizontalPadding,
            10,
            _horizontalPadding,
            8,
          ),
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
