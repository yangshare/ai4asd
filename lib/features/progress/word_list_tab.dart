import 'package:material_ui/material_ui.dart';

import '../../core/progress/progress_models.dart';
import '../../core/record/mastery_evaluator.dart';

/// 词表 Tab（规格 §6.1）：按类别分组展示全部词与掌握状态，可按状态筛选。
class WordListTab extends StatefulWidget {
  const WordListTab({super.key, required this.words});

  final List<WordProgress> words;

  @override
  State<WordListTab> createState() => _WordListTabState();
}

class _WordListTabState extends State<WordListTab> {
  /// 当前筛选；null 表示「全部」。
  WordStatus? _filter;

  @override
  Widget build(BuildContext context) {
    final filtered = _filter == null
        ? widget.words
        : widget.words.where((w) => w.status == _filter).toList();
    // Map 保持插入顺序：类别按首次出现的顺序分组。
    final groups = <String, List<WordProgress>>{};
    for (final word in filtered) {
      groups.putIfAbsent(word.categoryName, () => []).add(word);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              FilterChip(
                label: const Text('全部'),
                selected: _filter == null,
                onSelected: (_) => setState(() => _filter = null),
              ),
              for (final status in WordStatus.values)
                FilterChip(
                  label: Text(status.label),
                  selected: _filter == status,
                  // 再点一次已选中的状态回到「全部」。
                  onSelected: (selected) =>
                      setState(() => _filter = selected ? status : null),
                ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const Center(child: Text('没有符合条件的词'))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    for (final group in groups.entries) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 12, bottom: 4),
                        child: Text(
                          group.key,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      for (final progress in group.value)
                        _WordRow(progress: progress),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _WordRow extends StatelessWidget {
  const _WordRow({required this.progress});

  final WordProgress progress;

  @override
  Widget build(BuildContext context) {
    final disabled = progress.disabled;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              progress.word.name,
              style: TextStyle(
                fontSize: 16,
                color: disabled ? const Color(0xFF9E9E9E) : null,
              ),
            ),
          ),
          if (progress.stuck) ...[
            const _Tag(
              text: '卡住',
              color: Color(0xFFE65100),
              background: Color(0xFFFFF3E0),
            ),
            const SizedBox(width: 6),
          ],
          if (disabled) ...[
            const _Tag(
              text: '已停用',
              color: Color(0xFF757575),
              background: Color(0xFFEEEEEE),
            ),
            const SizedBox(width: 6),
          ],
          _Tag(
            text: progress.status.label,
            color: disabled
                ? const Color(0xFF9E9E9E)
                : _statusColor(progress.status),
            background: disabled
                ? const Color(0xFFF5F5F5)
                : _statusBackground(progress.status),
          ),
        ],
      ),
    );
  }

  static Color _statusColor(WordStatus status) => switch (status) {
        WordStatus.unlearned => const Color(0xFF9E9E9E),
        WordStatus.learning => const Color(0xFFE65100),
        WordStatus.mastered => const Color(0xFF2E7D32),
      };

  static Color _statusBackground(WordStatus status) => switch (status) {
        WordStatus.unlearned => const Color(0xFFF5F5F5),
        WordStatus.learning => const Color(0xFFFFF3E0),
        WordStatus.mastered => const Color(0xFFE8F5E9),
      };
}

/// 小标签（状态 / 卡住 / 已停用）。
class _Tag extends StatelessWidget {
  const _Tag({
    required this.text,
    required this.color,
    required this.background,
  });

  final String text;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 12, color: color),
      ),
    );
  }
}
