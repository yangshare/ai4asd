import 'package:flutter_test/flutter_test.dart';
import 'package:ai4asd/content/models/answer_type.dart';
import 'package:ai4asd/content/models/card_info.dart';
import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';
import 'package:ai4asd/features/training/engine/answer_payload.dart';
import 'package:ai4asd/features/training/engine/judging.dart';

TrainingRound round({
  String? answerString,
  AnswerType answerType = AnswerType.stringEqual,
  int? answerNumber,
  Map<String, dynamic> extra = const {},
  List<CardInfo> cards = const [],
  List<CardInfo> destCards = const [],
}) {
  return TrainingRound(
    questionString: '测试题干',
    questionCards: cards,
    destCards: destCards,
    answerString: answerString,
    answerType: answerType,
    answerNumber: answerNumber,
    extra: extra,
  );
}

void main() {
  group('judgeRound - stringEqual（点选配对）', () {
    test('isCorrect 标记优先', () {
      final r = round(
        answerString: '白菜',
        cards: const [
          CardInfo(label: '白菜', isCorrect: true),
          CardInfo(label: '黄瓜'),
        ],
      );
      expect(judgeRound(r, TapAnswer(r.questionCards[0])).kind,
          VerdictKind.correct);
      expect(judgeRound(r, TapAnswer(r.questionCards[1])).kind,
          VerdictKind.incorrect);
    });

    test('无标记时与 answerString 等值', () {
      final r = round(
        answerString: '白菜',
        cards: const [CardInfo(label: '白菜'), CardInfo(label: '黄瓜')],
      );
      expect(judgeRound(r, TapAnswer(r.questionCards[0])).kind,
          VerdictKind.correct);
      expect(judgeRound(r, TapAnswer(r.questionCards[1])).kind,
          VerdictKind.incorrect);
    });
  });

  group('judgeRound - number（数值题）', () {
    test('卡片 label 解析为数字并等于 answerNumber', () {
      final r = round(
          answerType: AnswerType.number,
          answerNumber: 7,
          cards: const [CardInfo(label: '7'), CardInfo(label: '9')]);
      expect(judgeRound(r, TapAnswer(r.questionCards[0])).kind,
          VerdictKind.correct);
      expect(judgeRound(r, TapAnswer(r.questionCards[1])).kind,
          VerdictKind.incorrect);
    });
  });

  group('judgeRound - sequence（排序题）', () {
    test('作答序列逐位比对', () {
      final r = round(
        answerType: AnswerType.sequence,
        extra: const {
          'answerSequence': ['星期一', '星期二', '星期三'],
        },
      );
      final ok = SequenceAnswer(
        orderedIndexes: const [0, 1, 2],
        orderedLabels: const ['星期一', '星期二', '星期三'],
      );
      final bad = SequenceAnswer(
        orderedIndexes: const [1, 0, 2],
        orderedLabels: const ['星期二', '星期一', '星期三'],
      );
      expect(judgeRound(r, ok).kind, VerdictKind.correct);
      expect(judgeRound(r, bad).kind, VerdictKind.incorrect);
    });
  });

  group('judgeRound - region（拖拽配对）', () {
    test('全组配齐且落点 label 相等 → 正确', () {
      final r = round(
        answerType: AnswerType.region,
        cards: const [CardInfo(label: '白菜'), CardInfo(label: '黄瓜')],
        destCards: const [CardInfo(label: '白菜'), CardInfo(label: '黄瓜')],
      );
      final ok = DropAnswer(const [
        DropPlacement(
            dragged: CardInfo(label: '白菜'), target: CardInfo(label: '白菜')),
        DropPlacement(
            dragged: CardInfo(label: '黄瓜'), target: CardInfo(label: '黄瓜')),
      ]);
      expect(judgeRound(r, ok).kind, VerdictKind.correct);
    });

    test('未配齐 → 错误（原版：全组配齐才 Check）', () {
      final r = round(
        answerType: AnswerType.region,
        cards: const [CardInfo(label: '白菜'), CardInfo(label: '黄瓜')],
        destCards: const [CardInfo(label: '白菜'), CardInfo(label: '黄瓜')],
      );
      final partial = DropAnswer(const [
        DropPlacement(
            dragged: CardInfo(label: '白菜'), target: CardInfo(label: '白菜')),
      ]);
      expect(judgeRound(r, partial).kind, VerdictKind.incorrect);
    });

    test('落点错位 → 错误', () {
      final r = round(
        answerType: AnswerType.region,
        cards: const [CardInfo(label: '白菜'), CardInfo(label: '黄瓜')],
        destCards: const [CardInfo(label: '白菜'), CardInfo(label: '黄瓜')],
      );
      final mismatch = DropAnswer(const [
        DropPlacement(
            dragged: CardInfo(label: '白菜'), target: CardInfo(label: '黄瓜')),
        DropPlacement(
            dragged: CardInfo(label: '黄瓜'), target: CardInfo(label: '白菜')),
      ]);
      expect(judgeRound(r, mismatch).kind, VerdictKind.incorrect);
    });
  });

  group('answerType 宽松解析', () {
    test('未知值回退 stringEqual', () {
      expect(AnswerType.tryParse('mystery'), AnswerType.stringEqual);
      expect(AnswerType.tryParse(null), AnswerType.stringEqual);
      expect(AnswerType.tryParse('region'), AnswerType.region);
    });
  });

  group('家长判定（PromptAnswer）', () {
    final round = TrainingRound.fromJson(const {
      'templateKey': 'sayWord',
      'contentKey': 'say',
      'questionString': '这是什么？',
      'questionCards': [
        {'label': '饼干', 'isCorrect': true},
      ],
    });

    test('P/E 视为完成', () {
      expect(
        judgeRound(round, const PromptAnswer(PromptLevel.p)).kind,
        VerdictKind.correct,
      );
      expect(
        judgeRound(round, const PromptAnswer(PromptLevel.e)).kind,
        VerdictKind.correct,
      );
    });

    test('F 视为跳过', () {
      expect(
        judgeRound(round, const PromptAnswer(PromptLevel.f)).kind,
        VerdictKind.skipped,
      );
    });
  });

  group('judgeRound - VerdictAnswer（模板自判）', () {
    test('correct true → correct，false → incorrect，与 answerType 无关', () {
      final r = round(answerType: AnswerType.sequence);
      expect(judgeRound(r, const VerdictAnswer(correct: true)).kind,
          VerdictKind.correct);
      expect(judgeRound(r, const VerdictAnswer(correct: false)).kind,
          VerdictKind.incorrect);
    });
  });
}
