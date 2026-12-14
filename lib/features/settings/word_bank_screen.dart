import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../content/word_bank_repository.dart';
import '../../core/storage/prefs_service.dart';
import '../../core/storage/storage_keys.dart';
import '../progress/progress_controller.dart';

/// 词库管理（规格 §4.4）：按类别列出全部词，每词「停用」与「已会」两个开关。
/// 改动只写 prefs，在下次生成计划时生效（页面顶部明示）。
class WordBankScreen extends ConsumerStatefulWidget {
  const WordBankScreen({super.key});

  @override
  ConsumerState<WordBankScreen> createState() => _WordBankScreenState();
}

class _WordBankScreenState extends ConsumerState<WordBankScreen> {
  Set<String> _disabled = {};
  Set<String> _mastered = {};

  @override
  void initState() {
    super.initState();
    final prefs = ref.read(sharedPrefsProvider);
    _disabled = prefs.getStringList(StorageKeys.wordsDisabled).toSet();
    _mastered = prefs.getStringList(StorageKeys.seedMasteredWords).toSet();
  }

  Future<void> _saveDisabled() async {
    await ref
        .read(sharedPrefsProvider)
        .setStringList(StorageKeys.wordsDisabled, _disabled.toList());
    // 停用集合参与进步页统计与词表状态，改动后让旧快照失效。
    ref.invalidate(progressProvider);
  }

  Future<void> _saveMastered() async {
    await ref
        .read(sharedPrefsProvider)
        .setStringList(StorageKeys.seedMasteredWords, _mastered.toList());
    ref.invalidate(progressProvider);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(wordBankProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('词库管理')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        data: (bank) => ListView(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                '改动在下次生成计划时生效（明天）。今天已生成的计划不变。',
                style: TextStyle(fontSize: 14, color: Color(0xFF8D6E63)),
              ),
            ),
            for (final category in bank.categories) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Text(
                  category.name,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              for (final word in category.words)
                ListTile(
                  dense: true,
                  title: Text(word.name),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('停用', style: TextStyle(fontSize: 12)),
                      Switch(
                        key: ValueKey('disabled_${word.wordId}'),
                        value: _disabled.contains(word.wordId),
                        onChanged: (value) {
                          setState(() {
                            if (value) {
                              _disabled.add(word.wordId);
                            } else {
                              _disabled.remove(word.wordId);
                            }
                          });
                          _saveDisabled();
                        },
                      ),
                      const SizedBox(width: 4),
                      const Text('已会', style: TextStyle(fontSize: 12)),
                      Switch(
                        key: ValueKey('mastered_${word.wordId}'),
                        value: _mastered.contains(word.wordId),
                        onChanged: (value) {
                          setState(() {
                            if (value) {
                              _mastered.add(word.wordId);
                            } else {
                              _mastered.remove(word.wordId);
                            }
                          });
                          _saveMastered();
                        },
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
