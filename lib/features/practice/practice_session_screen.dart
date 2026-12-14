import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../content/models/training_mode.dart';
import '../../content/models/word.dart';
import '../../content/word_bank_repository.dart';
import '../../core/storage/prefs_service.dart';
import '../../core/storage/storage_keys.dart';
import '../training/engine/round_engine.dart';
import '../training/engine/session_assembler.dart';
import 'practice_rounds.dart';
import 'practice_scaffold.dart';
import 'practice_template.dart';

/// 补练会话页（规格 §4.4）：词库 → 回合池 → 引擎 → PracticeScaffold。
///
/// 全程不读写训练记录（规格 §6.3）：不依赖记录层与今日计划状态。
class PracticeSessionScreen extends ConsumerStatefulWidget {
  const PracticeSessionScreen({
    super.key,
    required this.categoryId,
    required this.templateKey,
  });

  final String categoryId;
  final String templateKey;

  @override
  ConsumerState<PracticeSessionScreen> createState() =>
      _PracticeSessionScreenState();
}

class _PracticeSessionScreenState extends ConsumerState<PracticeSessionScreen> {
  late final RoundEngine _sessionEngine;
  late final PracticeTemplate? _template;
  bool _started = false;
  bool _startScheduled = false;

  @override
  void initState() {
    super.initState();
    _sessionEngine = ref.read(roundEngineProvider.notifier);
    _template = PracticeTemplate.tryParse(widget.templateKey);
    if (_template == null) {
      // 非法题型：回退选择页（规格 §4.1）。不能 build 期间改路由。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go('/practice');
      });
    }
  }

  @override
  void dispose() {
    // 非按钮退出（系统返回/手势/路由替换）也停引擎，避免旧计时器推进新会话。
    _sessionEngine.exitSession();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final template = _template;
    if (template == null) return const SizedBox.shrink();
    final async = ref.watch(wordBankProvider);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: _exit),
        title: const Text('补练'),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _MessageView(
          message: '词库加载失败：$e',
          onBack: _exit,
        ),
        data: (rawBank) {
          final bank = applyDisabled(rawBank, _disabledIds());
          final category = _findCategory(bank, widget.categoryId);
          if (category == null ||
              practiceUsableWords(category).length <
                  PracticeTemplate.minWords) {
            return _MessageView(
              message: '这个类别暂时没有足够的词',
              onBack: _exit,
            );
          }
          if (!_started) {
            if (!_startScheduled) {
              _startScheduled = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _startSession(category, template);
              });
            }
            return const Center(child: CircularProgressIndicator());
          }
          return PracticeScaffold(
            categoryName: category.name,
            template: template,
            onRestart: () => _startSession(category, template),
            onChangeTemplate: () {
              if (context.canPop()) {
                context.pop(practiceChangeTemplateResult);
              } else {
                context.go('/practice?category=${category.categoryId}');
              }
            },
            onBackToCategories: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/practice');
              }
            },
          );
        },
      ),
    );
  }

  Set<String> _disabledIds() => ref
      .read(sharedPrefsProvider)
      .getStringList(StorageKeys.wordsDisabled)
      .toSet();

  WordCategory? _findCategory(WordBank bank, String categoryId) {
    for (final category in bank.categories) {
      if (category.categoryId == categoryId) return category;
    }
    return null;
  }

  void _startSession(WordCategory category, PracticeTemplate template) {
    if (!mounted) return;
    final cardCount = practiceCardCount(category);
    final pool = buildPracticeRounds(
      category: category,
      template: template,
      cardCount: cardCount,
    );
    _startScheduled = false;
    _started = true;
    _sessionEngine.start(
      pool: pool,
      config: TrainingConfig(
        courseId: pool.courseId,
        categoryId: category.categoryId,
        mode: TrainingMode.teachEasy,
        selectedContents: const [practiceContentKey],
        cardCount: cardCount,
      ),
      settingSaved: true,
      lightFeedback: true,
      toast: _toast,
    );
    setState(() {});
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        duration: const Duration(milliseconds: 1500),
        behavior: SnackBarBehavior.floating,
      ));
  }

  /// 中途返回：停引擎；可 pop 则回上一页，深链直达则回选择页（规格 §6.4）。
  void _exit() {
    _sessionEngine.exitSession();
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/practice');
    }
  }
}

class _MessageView extends StatelessWidget {
  const _MessageView({required this.message, required this.onBack});

  final String message;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: onBack, child: const Text('返回')),
        ],
      ),
    );
  }
}
