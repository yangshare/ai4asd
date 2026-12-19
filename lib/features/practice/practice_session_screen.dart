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
import '../training/engine/round_engine.dart';
import '../training/engine/session_assembler.dart';
import 'practice_courses.dart';
import 'practice_domain.dart';
import 'practice_rounds.dart';
import 'practice_scaffold.dart';
import 'practice_select_screen.dart';
import 'practice_template.dart';

/// 练习会话页（规格 §5.4）：词库 → 回合池 → 引擎 → PracticeScaffold。
///
/// 全程不读写训练记录（规格 §6.3）：不依赖记录层与今日计划状态。
class PracticeSessionScreen extends ConsumerStatefulWidget {
  const PracticeSessionScreen({
    super.key,
    required this.domainId,
    required this.categoryId,
    this.start,
  });

  final int domainId;
  final String categoryId;

  /// 选内容页产出的开始配置；缺失 / 失效时回退选词页。
  final PracticeStartConfig? start;

  @override
  ConsumerState<PracticeSessionScreen> createState() =>
      _PracticeSessionScreenState();
}

class _PracticeSessionScreenState extends ConsumerState<PracticeSessionScreen> {
  late final RoundEngine _sessionEngine;
  bool _started = false;
  bool _startScheduled = false;
  bool _redirectScheduled = false;
  late int _cardCount;

  @override
  void initState() {
    super.initState();
    _sessionEngine = ref.read(roundEngineProvider.notifier);
    _cardCount = widget.start?.cardCount ?? 3;
  }

  @override
  void dispose() {
    // 非按钮退出（系统返回/手势/路由替换）也停引擎，避免旧计时器推进新会话。
    _sessionEngine.exitSession();
    super.dispose();
  }

  void _deferGo(String location) {
    if (_redirectScheduled) return;
    _redirectScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.go(location);
    });
  }

  Set<String> _disabledIds() => ref
      .read(sharedPrefsProvider)
      .getStringList(StorageKeys.wordsDisabled)
      .toSet();

  @override
  Widget build(BuildContext context) {
    final domain = PracticeDomain.byId(widget.domainId);
    if (domain == null || !domain.hasContent) {
      _deferGo('/practice');
      return const SizedBox.shrink();
    }
    final start = widget.start;
    if (start == null) {
      _deferGo('/practice/${widget.domainId}/${widget.categoryId}');
      return const SizedBox.shrink();
    }

    final bankAsync = ref.watch(wordBankProvider);
    final catalogAsync =
        domain.usesCourses ? ref.watch(courseCatalogProvider) : null;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: _exitToHome),
        title: const Text('练习'),
        actions: [
          IconButton(
            key: const ValueKey('practice-reselect'),
            tooltip: '重选内容',
            icon: const Icon(Icons.settings),
            onPressed: _backToSelect,
          ),
        ],
      ),
      body: _buildBody(domain, start, bankAsync, catalogAsync),
    );
  }

  Widget _buildBody(
    PracticeDomain domain,
    PracticeStartConfig start,
    AsyncValue<WordBank> bankAsync,
    AsyncValue<CourseCatalog>? catalogAsync,
  ) {
    if (bankAsync.isLoading || (catalogAsync?.isLoading ?? false)) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = bankAsync.error ?? catalogAsync?.error;
    if (error != null) {
      return _MessageView(
        message: '加载失败：$error',
        onBack: _exitToHome,
      );
    }
    final category = resolvePracticeTopic(
      domain: domain,
      topicId: widget.categoryId,
      bank: bankAsync.requireValue,
      catalog: catalogAsync?.value,
      disabledIds: _disabledIds(),
    );
    if (category == null ||
        practiceUsableWords(category).length < PracticeTemplate.minWords) {
      return _MessageView(
        message: '这个类别暂时没有足够的词',
        onBack: _exitToHome,
      );
    }
    final usableIds = {
      for (final w in practiceUsableWords(category)) w.wordId,
    };
    final selectedIds = [
      for (final id in start.wordIds)
        if (usableIds.contains(id)) id,
    ];
    final valid = start.domainId == widget.domainId &&
        start.categoryId == widget.categoryId &&
        (start.mode == TrainingMode.general
            ? selectedIds.length >= 2
            : selectedIds.length == 1);
    if (!valid) {
      _deferGo('/practice/${domain.id}/${category.categoryId}');
      return const SizedBox.shrink();
    }
    if (!_started) {
      if (!_startScheduled) {
        _startScheduled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _startSession(category, domain, start);
        });
      }
      return const Center(child: CircularProgressIndicator());
    }
    return PracticeScaffold(
      domain: domain,
      categoryName: category.name,
      template: domain.template!,
      onRestart: () => _startSession(category, domain, start),
      onBackToSelect: _backToSelect,
      onBackToHome: _exitToHome,
      onCardCountChanged: _changeCardCount,
    );
  }

  void _startSession(
    WordCategory category,
    PracticeDomain domain,
    PracticeStartConfig config,
  ) {
    if (!mounted) return;
    final selectedIds = [
      for (final w in practiceUsableWords(category))
        if (config.wordIds.contains(w.wordId)) w.wordId,
    ];
    final pool = buildPracticeRounds(
      category: category,
      template: domain.template!,
      selectedWordIds: selectedIds,
      mode: config.mode,
      cardCount: _cardCount,
    );
    _startScheduled = false;
    _started = true;
    _sessionEngine.start(
      pool: pool,
      config: TrainingConfig(
        courseId: pool.courseId,
        categoryId: category.categoryId,
        mode: config.mode,
        selectedContents: config.mode == TrainingMode.general
            ? selectedIds
            : [selectedIds.single],
        cardCount: _cardCount,
      ),
      settingSaved: true,
      lightFeedback: true,
      toast: _toast,
    );
    setState(() {});
  }

  void _changeCardCount(int cardCount) {
    _sessionEngine.setCardCount(cardCount);
    setState(() => _cardCount = cardCount);
  }

  /// 左上返回：停引擎并回练习首页对应领域。
  void _exitToHome() {
    _sessionEngine.exitSession();
    context.go('/practice?domain=${widget.domainId}');
  }

  /// 齿轮「重选内容」：停引擎；可 pop 则回选词页，深链直达则跳选词页。
  void _backToSelect() {
    _sessionEngine.exitSession();
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/practice/${widget.domainId}/${widget.categoryId}');
    }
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
