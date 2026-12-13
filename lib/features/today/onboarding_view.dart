import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ui/app_button.dart';
import 'today_controller.dart';
import 'today_state.dart';

/// 首次使用（规格 §7.1）：勾选孩子已经会说的词，直接置为已掌握。
class OnboardingView extends ConsumerStatefulWidget {
  const OnboardingView({super.key, required this.today});

  final TodayState today;

  @override
  ConsumerState<OnboardingView> createState() => _OnboardingViewState();
}

class _OnboardingViewState extends ConsumerState<OnboardingView> {
  final Set<String> _selected = {};
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final today = widget.today;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '第一次使用',
            style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            '勾选孩子已经会说的词（不确定就不勾）。这些词会直接记为已掌握，不从零开始。',
            style: TextStyle(fontSize: 16),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final category in today.bank.categories) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 12, bottom: 4),
                      child: Row(
                        children: [
                          Text(
                            category.name,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const Spacer(),
                          TextButton(
                            onPressed: () => setState(() {
                              _selected.addAll(
                                category.words.map((w) => w.wordId),
                              );
                            }),
                            child: const Text('这类都会'),
                          ),
                          TextButton(
                            onPressed: () => setState(() {
                              _selected.removeAll(
                                category.words.map((w) => w.wordId),
                              );
                            }),
                            child: const Text('清空本类'),
                          ),
                        ],
                      ),
                    ),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final word in category.words)
                          FilterChip(
                            label: Text(word.name),
                            selected: _selected.contains(word.wordId),
                            onSelected: (value) {
                              setState(() {
                                if (value) {
                                  _selected.add(word.wordId);
                                } else {
                                  _selected.remove(word.wordId);
                                }
                              });
                            },
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          Row(
            children: [
              // Expanded 而非固定宽 Text：窄屏下说明文字换行，避免横向溢出。
              const Expanded(
                child: Text(
                  '不确定？先不勾，训练中会重新判定。',
                  style: TextStyle(fontSize: 14, color: Color(0xFF8D6E63)),
                ),
              ),
              const SizedBox(width: 12),
              AppButton(
                onPressed: _saving
                    ? null
                    : () async {
                        setState(() => _saving = true);
                        await ref
                            .read(todayProvider.notifier)
                            .completeOnboarding(_selected);
                        if (mounted) setState(() => _saving = false);
                      },
                child: const Text('开始今天的训练'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
