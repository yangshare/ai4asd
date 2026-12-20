import '../../../content/models/card_info.dart';
import '../../../core/speech/prompt_level.dart';

/// 交互答案载荷（sealed）：模板 → 引擎的唯一提交入口。
///
/// 三种形态对应三类判定：点选（TapAnswer）、拖拽落点（DropAnswer）、
/// 序列作答（SequenceAnswer）。
sealed class AnswerPayload {
  const AnswerPayload();
}

/// 点选一张候选卡。
class TapAnswer extends AnswerPayload {
  const TapAnswer(this.card);

  final CardInfo card;
}

/// 一次拖拽落点：拖动卡 → 目标区卡。
class DropPlacement {
  const DropPlacement({required this.dragged, required this.target});

  final CardInfo dragged;
  final CardInfo target;
}

/// 拖拽类答案：整组放置结果（原版约定：全组配齐才 Check）。
class DropAnswer extends AnswerPayload {
  const DropAnswer(this.placements);

  final List<DropPlacement> placements;
}

/// 序列作答：按顺序提交的候选索引与标签（排序题）。
class SequenceAnswer extends AnswerPayload {
  const SequenceAnswer({required this.orderedIndexes, required this.orderedLabels});

  final List<int> orderedIndexes;
  final List<String> orderedLabels;
}

/// 家长判定（认一认 / 听指令线下形态）：直接把提示等级交给引擎。
/// P/E 视为完成，F 视为未完成并跳过该回合（不惩罚、不纠缠）。
class PromptAnswer extends AnswerPayload {
  const PromptAnswer(this.level);

  final PromptLevel level;
}

/// 模板自行判定的整组结果（分一分等）。
class VerdictAnswer extends AnswerPayload {
  const VerdictAnswer({required this.correct});

  final bool correct;
}
