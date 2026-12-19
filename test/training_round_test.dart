import 'package:flutter_test/flutter_test.dart';
import 'package:ai4asd/content/models/card_info.dart';
import 'package:ai4asd/content/models/training_round.dart';

void main() {
  group('TrainingRound/CardInfo 宽松解析（内容层可演进性）', () {
    test('缺字段给默认值不抛异常', () {
      final r = TrainingRound.fromJson(const {});
      expect(r.templateKey, 'tapSelect');
      expect(r.questionString, '');
      expect(r.questionCards, isEmpty);
      expect(r.answerType.toString(), 'AnswerType.stringEqual');
    });

    test('未知字段整体保留在 extra（抓包定稿后零丢失）', () {
      final r = TrainingRound.fromJson(const {
        'templateKey': 'tapSelect',
        'questionString': '哪个是白菜？',
        'someFutureField': 'future-value',
        'nested': {'a': 1},
      });
      expect(r.extra['someFutureField'], 'future-value');
      expect(r.extra['nested'], {'a': 1});
    });

    test('同义字段合并：isAnswer/answer → isCorrect', () {
      final c = CardInfo.fromJson(const {
        'nameLabel': '白菜',
        'isAnswer': true,
      });
      expect(c.label, '白菜');
      expect(c.isCorrect, isTrue);

      final c2 = CardInfo.fromJson(const {'answer': 1});
      expect(c2.isCorrect, isTrue);
    });

    test('answerCardInfo 对象转单候选卡', () {
      final r = TrainingRound.fromJson(const {
        'answerCardInfo': {'nameLabel': '白菜', 'isCorrect': true},
      });
      expect(r.questionCards.length, 1);
      expect(r.questionCards.first.label, '白菜');
      expect(r.questionCards.first.isCorrect, isTrue);
    });

    test('questionAudio 字符串与数组两形态', () {
      final r1 = TrainingRound.fromJson(const {'questionAudio': '白菜'});
      expect(r1.questionAudios, ['白菜']);
      final r2 = TrainingRound.fromJson(const {
        'questionAudio': ['a', 'b'],
      });
      expect(r2.questionAudios, ['a', 'b']);
    });

    test('answerType 未知字符串回退 stringEqual', () {
      final r = TrainingRound.fromJson(const {'answerType': 'mystery'});
      expect(r.answerType.toString(), 'AnswerType.stringEqual');
    });

    test('promptCards / promptCard 解析与 copyWith 保留', () {
      final r = TrainingRound.fromJson(const {
        'promptCards': [
          {'label': '手套', 'url': 'assets/content/cards/cloth_shoutao.png'},
          {'label': '帽子', 'url': 'assets/content/cards/cloth_maozi.png'},
        ],
        'questionCards': [
          {'label': '手套', 'isCorrect': true},
        ],
      });
      expect(r.promptCards.map((c) => c.label).toList(), ['手套', '帽子']);
      expect(r.promptCards.first.url, 'assets/content/cards/cloth_shoutao.png');

      final single = TrainingRound.fromJson(const {
        'promptCard': {'label': '猫'},
      });
      expect(single.promptCards.single.label, '猫');

      final copied = r.copyWith(questionCards: const []);
      expect(copied.promptCards, same(r.promptCards));
      expect(TrainingRound.fromJson(const {}).promptCards, isEmpty);
    });
  });
}
