import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/content/models/word.dart';

import 'support/test_data.dart';

void main() {
  test('applyDisabled 标记停用并过滤 ofTier', () {
    final bank = testWordBank();
    final next = applyDisabled(bank, {'food_0', 'FOOD_1', ' not_a_word ', ''});

    expect(next.byId('food_0')!.disabled, isTrue);
    expect(next.byId('food_1')!.disabled, isTrue, reason: '大小写与空白容错');
    expect(next.byId('food_2')!.disabled, isFalse);
    expect(next.words.length, bank.words.length);
    expect(next.ofTier(2).map((w) => w.wordId), isNot(contains('food_0')));
    expect(bank.byId('food_0')!.disabled, isFalse, reason: '原词库不被修改');
  });

  test('applyDisabled 幂等：重复应用结果一致', () {
    final once = applyDisabled(testWordBank(), {'food_0'});
    final twice = applyDisabled(once, {'food_0'});

    expect(twice.byId('food_0')!.disabled, isTrue);
    expect(twice.ofTier(2).length, once.ofTier(2).length);
  });
}
