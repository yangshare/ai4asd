import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../content/course_catalog_repository.dart';
import '../../content/models/practice_course.dart';
import '../../content/models/training_mode.dart';
import '../../content/models/training_round.dart';
import '../../content/models/word.dart';
import '../../content/word_bank_repository.dart';
import '../../core/storage/prefs_service.dart';
import '../../core/storage/storage_keys.dart';
import '../training/engine/round_engine.dart';
import '../training/engine/session_assembler.dart';
import 'practice_courses.dart';
import 'practice_domain.dart';
import 'practice_logic_rounds.dart';
import 'practice_logic_template.dart';
import 'practice_method.dart';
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
    this.logicContentId,
  });

  final int domainId;
  final String categoryId;

  /// 选内容页产出的开始配置；缺失 / 失效时回退选词页。
  final PracticeStartConfig? start;

  /// 领域 2 逻辑选择页选中的子内容 id（路由 `?content=<id>`）。
  final String? logicContentId;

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
    final isLogic = domain == PracticeDomain.logic;
    if (!isLogic && widget.start == null) {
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
      body: _buildBody(domain, widget.start, bankAsync, catalogAsync),
    );
  }

  Widget _buildBody(
    PracticeDomain domain,
    PracticeStartConfig? start,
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
    final isLogicDomain = domain == PracticeDomain.logic;
    final logicCourse = isLogicDomain
        ? catalogAsync?.value?.findCourse(2, widget.categoryId)
        : null;
    if (isLogicDomain &&
        (logicCourse == null || logicCourse.template.isNotEmpty)) {
      final catalog = catalogAsync?.value;
      if (logicCourse == null || catalog == null) {
        return _MessageView(message: '内容准备中', onBack: _exitToHome);
      }
      final logicTemplate = LogicTemplate.byId(logicCourse.template);
      final allRounds = catalog.logicRoundsOf(logicCourse.courseId);
      if (logicTemplate == null || allRounds.isEmpty) {
        return _MessageView(message: '内容准备中', onBack: _exitToHome);
      }
      final contents = catalog.logicContentsOf(logicCourse.courseId);
      final List<TrainingRound> rounds;
      if (contents.isNotEmpty) {
        final content = logicContentById(contents, widget.logicContentId);
        if (content == null) {
          // 深链未带 / 非法 content：回选择页让用户先选训练内容。
          _deferGo('/practice/2/${logicCourse.courseId}');
          return const SizedBox.shrink();
        }
        rounds = logicRoundsForContent(allRounds, content);
        if (rounds.isEmpty) {
          return _MessageView(message: '内容准备中', onBack: _exitToHome);
        }
      } else {
        rounds = allRounds;
      }
      if (!_started) {
        if (!_startScheduled) {
          _startScheduled = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _startLogicSession(logicCourse, rounds);
          });
        }
        return const Center(child: CircularProgressIndicator());
      }
      return PracticeScaffold(
        domain: domain,
        categoryName: logicCourse.name,
        method: PracticeMethod.fromLogic(logicTemplate),
        showChangeContent: contents.isNotEmpty,
        onRestart: () => _startLogicSession(logicCourse, rounds),
        onBackToSelect: _backToSelect,
        onBackToHome: _exitToHome,
        onCardCountChanged: _changeCardCount,
      );
    }
    final startConfig = start;
    if (startConfig == null) {
      // 逻辑域但课程不是逻辑课（旧数据 / 缺 template）且无 start：沿用旧回退。
      _deferGo('/practice/${widget.domainId}/${widget.categoryId}');
      return const SizedBox.shrink();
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
      for (final id in startConfig.wordIds)
        if (usableIds.contains(id)) id,
    ];
    final valid = startConfig.domainId == widget.domainId &&
        startConfig.categoryId == widget.categoryId &&
        (startConfig.mode == TrainingMode.general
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
          if (mounted) _startSession(category, domain, startConfig);
        });
      }
      return const Center(child: CircularProgressIndicator());
    }
    return PracticeScaffold(
      domain: domain,
      categoryName: category.name,
      method: PracticeMethod.fromTemplate(domain.template!),
      onRestart: () => _startSession(category, domain, startConfig),
      onBackToSelect: _backToSelect,
      onBackToHome: _exitToHome,
      onCardCountChanged: _changeCardCount,
    );
  }

  void _startLogicSession(PracticeCourse course, List<TrainingRound> rounds) {
    if (!mounted) return;
    final pool = buildLogicRounds(courseId: course.courseId, rounds: rounds);
    final config = logicTrainingConfig(
      courseId: course.courseId,
      rounds: rounds,
      cardCount: _cardCount,
    );
    _startScheduled = false;
    _started = true;
    _sessionEngine.start(
      pool: pool,
      config: config,
      settingSaved: true,
      lightFeedback: true,
      toast: _toast,
    );
    setState(() {});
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

  /// 齿轮「重选内容」：停引擎；词库可 pop 则回选词页，深链直达则跳选词页。
  /// 领域 2 有子内容的课回逻辑选择页并保留选中项；其余逻辑课回练习首页。
  void _backToSelect() {
    if (PracticeDomain.byId(widget.domainId) == PracticeDomain.logic) {
      final catalog = ref.read(courseCatalogProvider).value;
      final contents = catalog?.logicContentsOf(widget.categoryId) ?? const [];
      final content = logicContentById(contents, widget.logicContentId);
      if (content != null) {
        _sessionEngine.exitSession();
        context.go(
          '/practice/2/${widget.categoryId}'
          '?content=${Uri.encodeQueryComponent(content.id)}',
        );
        return;
      }
      _exitToHome();
      return;
    }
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
