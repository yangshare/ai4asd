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

/// 类别网格：宽屏 4 列 × 2 行；窄屏 2 列可滚动。
class _CategoryGrid extends StatelessWidget {
  const _CategoryGrid({required this.bank, required this.onCategoryTap});

  final WordBank bank;
  final void Function(WordCategory category) onCategoryTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 16, 24, 0),
              child: Text(
                '选一类，陪孩子多练几轮',
                style: TextStyle(fontSize: 18, color: Color(0xFF8D6E63)),
              ),
            ),
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.all(24),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: wide ? 4 : 2,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 16,
                  childAspectRatio: wide ? 1.15 : 0.8,
                ),
                itemCount: bank.categories.length,
                itemBuilder: (context, index) {
                  final category = bank.categories[index];
                  return _CategoryCard(
                    category: category,
                    coverSize: wide ? 96 : 64,
                    onTap: () => onCategoryTap(category),
                  );
                },
              ),
            ),
          ],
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
      color: enabled ? null : const Color(0xFFEEEEEE),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: cover == null
                      ? const Icon(
                          Icons.image,
                          size: 64,
                          color: Color(0xFFBDBDBD),
                        )
                      : CardImage(
                          url: cover,
                          label: category.name,
                          size: coverSize,
                        ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                category.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: enabled ? null : const Color(0xFF9E9E9E),
                ),
              ),
              Text(
                '${usable.length} 个词',
                style: const TextStyle(
                  fontSize: 14,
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
