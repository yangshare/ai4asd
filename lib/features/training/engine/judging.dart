import '../../../content/models/answer_type.dart';
import '../../../content/models/training_round.dart';
import 'answer_payload.dart';

/// 判定结论。
enum VerdictKind { correct, incorrect, skipped }

class AnswerVerdict {
  const AnswerVerdict._(this.kind);

  final VerdictKind kind;

  static const correct = AnswerVerdict._(VerdictKind.correct);
  static const incorrect = AnswerVerdict._(VerdictKind.incorrect);
  static const skipped = AnswerVerdict._(VerdictKind.skipped);
}

/// 纯函数判定入口：按 round.answerType 分派四种比对方式。
/// 无 IO、无状态，可独立单测。
///
/// 原版三种判定并存（情报 05 §4.3）：
/// 1. 字符串：answerString 等值/包含（选择/配对类）
/// 2. 索引/顺序：作答序列与预期顺序逐位比对（排序题）+ 数值比对
/// 3. 区域：拖拽落点命中目标区 / 遮罩块命中
///
/// 家长判定（[PromptAnswer]）优先于题型比对：P/E 完成、F 跳过。
AnswerVerdict judgeRound(TrainingRound round, AnswerPayload payload) {
  // 家长判定优先：不参与题型比对，P/E 完成、F 跳过。
  if (payload is PromptAnswer) {
    return payload.level.isCompleted
        ? AnswerVerdict.correct
        : AnswerVerdict.skipped;
  }
  if (payload is VerdictAnswer) {
    return payload.correct ? AnswerVerdict.correct : AnswerVerdict.incorrect;
  }
  final correct = switch (round.answerType) {
    AnswerType.stringEqual => _judgeString(round, payload),
    AnswerType.number => _judgeNumber(round, payload),
    AnswerType.sequence => _judgeSequence(round, payload),
    AnswerType.region => _judgeRegion(round, payload),
  };
  return correct ? AnswerVerdict.correct : AnswerVerdict.incorrect;
}

/// 字符串等值：优先 isCorrect 标记，其次与 answerString 等值。
bool _judgeString(TrainingRound round, AnswerPayload payload) {
  if (payload is! TapAnswer) return false;
  final card = payload.card;
  if (round.questionCards.any((c) => c.isCorrect)) {
    return card.isCorrect;
  }
  final expected = round.answerString;
  return expected != null && card.label == expected;
}

/// 数值比对：卡片 label 可解析为数字且等于 answerNumber。
bool _judgeNumber(TrainingRound round, AnswerPayload payload) {
  if (payload is! TapAnswer) return false;
  final expected = round.answerNumber;
  if (expected == null) return false;
  final value = int.tryParse(payload.card.label);
  return value == expected;
}

/// 序列比对：作答序列与预期序列（round.extra['answerSequence']）逐位相等。
bool _judgeSequence(TrainingRound round, AnswerPayload payload) {
  if (payload is! SequenceAnswer) return false;
  final expectedRaw = round.extra['answerSequence'];
  final expected = expectedRaw is List
      ? expectedRaw.map((e) => e.toString()).toList()
      : const <String>[];
  if (expected.isEmpty) return false;
  if (expected.length != payload.orderedLabels.length) return false;
  for (var i = 0; i < expected.length; i++) {
    if (expected[i] != payload.orderedLabels[i]) return false;
  }
  return true;
}

/// 区域判定：拖拽落点。原版约定「全组配齐才 Check」——
/// 放置数不等于拖卡数视为未完成（判错，等待继续拖）。
/// 每个落点：拖动卡与目标卡 label 相等（配对语义）。
bool _judgeRegion(TrainingRound round, AnswerPayload payload) {
  if (payload is! DropAnswer) return false;
  if (round.questionCards.isNotEmpty &&
      payload.placements.length != round.questionCards.length) {
    return false;
  }
  for (final p in payload.placements) {
    if (p.dragged.label != p.target.label) return false;
  }
  return true;
}
