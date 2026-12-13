import '../../../content/models/card_info.dart';
import '../../../content/models/training_round.dart';

/// 按 `round.extra['cardOrder']`（label 列表）还原候选卡展示顺序。
///
/// `SessionAssembler` 在按 cardCount 采样后会对候选卡洗牌；听指令要求
/// 「卡片顺序按日期 + 目标词确定性」，因此出题方把展示顺序写进 cardOrder，
/// 由模板还原。未提供 cardOrder 的回合（自由练习）保持原顺序。
List<CardInfo> orderedCards(TrainingRound round) {
  final raw = round.extra['cardOrder'];
  if (raw is! List || raw.isEmpty) return round.questionCards;
  final order = raw.map((e) => e.toString()).toList();
  final cards = [...round.questionCards];
  int rank(CardInfo card) {
    final index = order.indexOf(card.label);
    return index < 0 ? order.length : index;
  }

  cards.sort((a, b) => rank(a).compareTo(rank(b)));
  return cards;
}
