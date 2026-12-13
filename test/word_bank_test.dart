import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/content/models/word.dart';
import 'package:ai4asd/content/word_bank_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('WordCategory 解析与 WordBank 索引', () {
    final category = WordCategory.fromJson(const {
      'categoryId': 'food',
      'name': '食物',
      'words': [
        {
          'wordId': 'food_binggan',
          'name': '饼干',
          'aliases': ['饼饼'],
          'image': 'assets/content/cards/food_binggan.png',
          'tier': 2,
        },
        {
          'wordId': 'food_suannai',
          'name': '酸奶',
          'disabled': true,
        },
      ],
    });
    final bank = WordBank([category]);
    expect(bank.words.length, 2);
    expect(bank.byId('food_binggan')?.name, '饼干');
    expect(bank.byId('food_suannai')?.disabled, isTrue);
    expect(bank.byId('missing'), isNull);
    // ofTier 过滤停用词。
    expect(bank.ofTier(2).map((w) => w.wordId), ['food_binggan']);
  });

  test('真实 assets：加载 8 个类别、67 个词', () async {
    final bank = await const AssetWordBankRepository().load();
    expect(bank.categories.length, 8);
    expect(bank.words.length, 67);
    expect(
      bank.categories.map((c) => c.categoryId).toSet(),
      {'food', 'fruit', 'daily', 'animal', 'body', 'cloth', 'vehicle', 'action'},
    );
    expect(bank.words.every((w) => w.tier == 2), isTrue);
    expect(bank.words.every((w) => w.image != null), isTrue);
    expect(bank.words.map((w) => w.wordId).toSet().length, 67);
    // 每类的 wordId 都以类别 id 为前缀。
    for (final category in bank.categories) {
      for (final word in category.words) {
        expect(word.wordId.startsWith('${category.categoryId}_'), isTrue,
            reason: word.wordId);
      }
    }
  });
}
