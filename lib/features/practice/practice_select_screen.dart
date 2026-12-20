import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../content/course_catalog_repository.dart';
import '../../content/models/practice_course.dart';
import '../../content/models/training_mode.dart';
import '../../content/models/word.dart';
import '../../content/word_bank_repository.dart';
import '../../core/storage/prefs_service.dart';
import '../../core/storage/storage_keys.dart';
import '../../core/ui/app_toast.dart';
import 'practice_courses.dart';
import 'practice_domain.dart';
import 'practice_logic_select_screen.dart';
import 'practice_rounds.dart';
import 'practice_template.dart';

/// 进入练习会话页的初始参数（选内容页产出，会话路由消费）。
@immutable
class PracticeStartConfig {
  const PracticeStartConfig({
    required this.domainId,
    required this.categoryId,
    required this.wordIds,
    required this.mode,
    this.cardCount = 3,
  });

  final int domainId;
  final String categoryId;
  final List<String> wordIds;
  final TrainingMode mode;
  final int cardCount;
}

/// 选训练内容页（规格 §5.3）：本领域本类别的可用词多选 + 模式选择 + 开始。
class PracticeSelectScreen extends ConsumerStatefulWidget {
  const PracticeSelectScreen({
    super.key,
    required this.domainId,
    required this.categoryId,
    this.initialContentId,
  });

  final int domainId;
  final String categoryId;

  /// 领域 2 逻辑选择页的 `?content=<id>` 预选项（其他领域忽略）。
  final String? initialContentId;

  @override
  ConsumerState<PracticeSelectScreen> createState() =>
      _PracticeSelectScreenState();
}

class _PracticeSelectScreenState extends ConsumerState<PracticeSelectScreen> {
  TrainingMode _mode = TrainingMode.general;
  Set<String> _selected = {};

  /// 首次拿到 data 时默认全选；只做一次，之后保留用户选择。
  bool _initialized = false;

  /// 领域非法 / 无内容时只安排一次回退，避免 build 中重复跳转。
  bool _redirectScheduled = false;

  void _deferGo(String location) {
    if (_redirectScheduled) return;
    _redirectScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.go(location);
    });
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/practice');
    }
  }

  Set<String> _disabledIds() => ref
      .read(sharedPrefsProvider)
      .getStringList(StorageKeys.wordsDisabled)
      .toSet();

  void _toggleWord(String wordId, List<Word> usable) {
    final usableIds = {for (final w in usable) w.wordId};
    if (!usableIds.contains(wordId)) return;
    setState(() {
      if (_mode == TrainingMode.general) {
        if (!_selected.remove(wordId)) _selected.add(wordId);
      } else {
        _selected = {wordId};
      }
    });
  }

  void _setMode(TrainingMode mode, List<Word> usable) {
    setState(() {
      _mode = mode;
      // 教学只能练 1 个词：多选时保留可用词中的第一个已选项。
      if (mode != TrainingMode.general && _selected.length > 1) {
        final first = usable.firstWhere((w) => _selected.contains(w.wordId));
        _selected = {first.wordId};
      }
    });
  }

  void _selectAll(List<Word> usable) {
    setState(() => _selected = {for (final w in usable) w.wordId});
  }

  void _clearAll() => setState(() => _selected = {});

  void _start(List<Word> usable) {
    if (_mode == TrainingMode.general) {
      if (_selected.length < 2) {
        AppToast.show(context, '最少选择两个哦！');
        return;
      }
    } else if (_selected.length != 1) {
      AppToast.show(context, '请选择一个哦！');
      return;
    }
    context.push(
      '/practice/${widget.domainId}/${widget.categoryId}/session',
      extra: PracticeStartConfig(
        domainId: widget.domainId,
        categoryId: widget.categoryId,
        wordIds: [
          for (final w in usable)
            if (_selected.contains(w.wordId)) w.wordId,
        ],
        mode: _mode,
        cardCount: 3,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final domain = PracticeDomain.byId(widget.domainId);
    if (domain == null || !domain.hasContent) {
      _deferGo('/practice');
      return const SizedBox.shrink();
    }
    if (domain.usesLogic) {
      return LogicSelectScreen(
        courseId: widget.categoryId,
        initialContentId: widget.initialContentId,
      );
    }

    final bankAsync = ref.watch(wordBankProvider);
    final catalogAsync =
        domain.usesCourses ? ref.watch(courseCatalogProvider) : null;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: _back),
        title: const Text('请选择训练内容'),
      ),
      body: _buildBody(domain, bankAsync, catalogAsync),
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
    final category = resolvePracticeTopic(
      domain: domain,
      topicId: widget.categoryId,
      bank: bankAsync.requireValue,
      catalog: catalogAsync?.value,
      disabledIds: _disabledIds(),
    );
    final usable =
        category == null ? const <Word>[] : practiceUsableWords(category);
    if (category == null || usable.length < PracticeTemplate.minWords) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('这个类别暂时没有足够的词'),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: _back, child: const Text('返回')),
          ],
        ),
      );
    }
    if (!_initialized) {
      _initialized = true;
      _selected = {for (final w in usable) w.wordId};
    }
    final usableIds = {for (final w in usable) w.wordId};
    _selected.removeWhere((id) => !usableIds.contains(id));
    return _buildContent(usable);
  }

  Widget _buildContent(List<Word> usable) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final word in usable)
                  _WordChip(
                    key: ValueKey('select-word-${word.wordId}'),
                    word: word,
                    selected: _selected.contains(word.wordId),
                    onTap: () => _toggleWord(word.wordId, usable),
                  ),
              ],
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 24, vertical: 4),
          child: Text(
            '教学模式：选择某1个内容强化训练。　泛化模式：所选内容中随机训练。',
            style: TextStyle(fontSize: 13, color: Color(0xFF8D6E63)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _ModeOption(
                key: const ValueKey('select-mode-general'),
                label: '泛化模式',
                selected: _mode == TrainingMode.general,
                onTap: () => _setMode(TrainingMode.general, usable),
              ),
              _ModeOption(
                key: const ValueKey('select-mode-teachEasy'),
                label: '教学模式(初)',
                selected: _mode == TrainingMode.teachEasy,
                onTap: () => _setMode(TrainingMode.teachEasy, usable),
              ),
              _ModeOption(
                key: const ValueKey('select-mode-teachHard'),
                label: '教学模式(高)',
                selected: _mode == TrainingMode.teachHard,
                onTap: () => _setMode(TrainingMode.teachHard, usable),
              ),
              OutlinedButton(
                key: const ValueKey('select-all'),
                onPressed: _mode == TrainingMode.general
                    ? () => _selectAll(usable)
                    : null,
                child: const Text('全选'),
              ),
              OutlinedButton(
                key: const ValueKey('select-none'),
                onPressed: _clearAll,
                child: const Text('取消全选'),
              ),
              FilledButton(
                key: const ValueKey('select-start'),
                onPressed: () => _start(usable),
                child: const Text('开始'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 圆角胶囊词卡：选中红底白字 + 勾，未选浅红底深棕字。
class _WordChip extends StatelessWidget {
  const _WordChip({
    super.key,
    required this.word,
    required this.selected,
    required this.onTap,
  });

  final Word word;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0xFFF07167) : const Color(0xFFF7E3E1),
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                const Icon(Icons.check, size: 20, color: Colors.white),
                const SizedBox(width: 6),
              ],
              Text(
                word.name,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: selected ? Colors.white : const Color(0xFF6D4C41),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 模式单选：20×20 圆形指示 + 文案。
class _ModeOption extends StatelessWidget {
  const _ModeOption({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? const Color(0xFF49A7FD) : Colors.white,
                border: Border.all(
                  color: selected
                      ? const Color(0xFF2F80ED)
                      : const Color(0xFFBDBDBD),
                  width: 2,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text(label, style: const TextStyle(fontSize: 15)),
          ],
        ),
      ),
    );
  }
}
