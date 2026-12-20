import 'dart:math' as math;

import '../../../content/models/course_round_set.dart';
import '../../../content/models/training_mode.dart';
import '../../../content/models/training_round.dart';
import '../../../content/models/training_session.dart';

/// 训练配置（设置面板「开始」时确定）。
class TrainingConfig {
  const TrainingConfig({
    required this.courseId,
    required this.categoryId,
    required this.mode,
    required this.selectedContents,
    this.cardCount = 3,
    this.allowSingleContent = false,
  });

  final String courseId;
  final String categoryId;
  final TrainingMode mode;

  /// 所选内容键列表（教学模式强制单个；泛化 ≥2）。
  final List<String> selectedContents;

  /// 候选卡数档位（原版 cardCount：2/3/4 张）。
  final int cardCount;

  /// 逻辑课单选子内容时只含 1 个 contentKey；默认 false（词库练习泛化仍 ≥2）。
  final bool allowSingleContent;

  TrainingConfig copyWith({int? cardCount}) => TrainingConfig(
        courseId: courseId,
        categoryId: categoryId,
        mode: mode,
        selectedContents: selectedContents,
        cardCount: cardCount ?? this.cardCount,
        allowSingleContent: allowSingleContent,
      );
}

/// 会话组装器：回合池 + 配置 → TrainingSession。
///
/// 出题策略（情报 05 §2.2）：
/// - teachEasy/teachHard：单内容（强制校验「请选择一个哦！」）、固定顺序；
/// - general：内容池 ≥2（「最少选择两个哦！」）、randomShuffle 洗牌。
/// 候选卡按 cardCount 采样（保留正确卡 + 随机干扰卡 + 打乱展示顺序）。
class SessionAssembler {
  SessionAssembler._();

  static TrainingSession assemble({
    required CourseRoundSet pool,
    required TrainingConfig config,
    math.Random? rng,
  }) {
    final random = rng ?? math.Random();
    final rounds = switch (config.mode) {
      TrainingMode.teachEasy || TrainingMode.teachHard =>
        _teachRounds(pool, config),
      TrainingMode.general => _generalRounds(pool, config, random),
    };
    return TrainingSession(
      courseId: config.courseId,
      categoryId: config.categoryId,
      mode: config.mode,
      rounds: rounds
          .map((r) => applyCardCount(r, config.cardCount, random))
          .toList(),
    );
  }

  /// 教学模式：单内容固定顺序。
  static List<TrainingRound> _teachRounds(
      CourseRoundSet pool, TrainingConfig config) {
    if (config.selectedContents.isEmpty) {
      throw const SessionConfigException('请选择一个哦！');
    }
    final content = config.selectedContents.first;
    final rounds =
        pool.roundPool.where((r) => r.contentKey == content).toList();
    if (rounds.isEmpty) {
      throw SessionConfigException('内容「$content」暂无可用题目');
    }
    return rounds;
  }

  /// 泛化模式：内容池 ≥2（allowSingleContent 时 ≥1），randomShuffle。
  static List<TrainingRound> _generalRounds(
      CourseRoundSet pool, TrainingConfig config, math.Random random) {
    if (config.selectedContents.length < (config.allowSingleContent ? 1 : 2)) {
      throw const SessionConfigException('最少选择两个哦！');
    }
    final selected = config.selectedContents.toSet();
    final rounds =
        pool.roundPool.where((r) => selected.contains(r.contentKey)).toList();
    if (rounds.isEmpty) {
      throw const SessionConfigException('所选内容暂无可用题目');
    }
    rounds.shuffle(random);
    return rounds;
  }

  /// 支持会话内 2/3/4 张切换的模板（其余模板的 questionCards 不做裁剪）。
  static const Set<String> cardCountTemplateKeys = {
    'tapSelect', 'listenTap', 'logicMatch',
  };

  static bool supportsCardCount(TrainingRound round) =>
      cardCountTemplateKeys.contains(round.templateKey);

  /// 按 cardCount 采样候选卡：保留正确卡 + 随机抽干扰卡，再打乱展示顺序。
  /// 白名单外模板（拖拽/逻辑题等）回合不做候选裁剪。
  static TrainingRound applyCardCount(
      TrainingRound round, int cardCount, math.Random random) {
    if (!supportsCardCount(round)) return round;
    final cards = round.questionCards;
    if (cards.length <= cardCount) {
      return round.copyWith(
          questionCards: [...cards]..shuffle(random));
    }
    final correct = cards.where((c) => c.isCorrect).toList();
    final distractors = cards.where((c) => !c.isCorrect).toList()
      ..shuffle(random);
    final keepDistractors =
        (cardCount - correct.length).clamp(0, distractors.length);
    final sampled = [
      ...correct.take(cardCount),
      ...distractors.take(keepDistractors),
    ]..shuffle(random);
    return round.copyWith(questionCards: sampled);
  }
}

/// 设置校验失败（UI 捕获后 toast 文案）。
class SessionConfigException implements Exception {
  const SessionConfigException(this.message);

  final String message;

  @override
  String toString() => message;
}
