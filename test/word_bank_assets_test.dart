import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/content/word_bank_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('每个词都有图卡，且可加载', () async {
    final bank = await const AssetWordBankRepository().load();
    for (final word in bank.words) {
      final data = await rootBundle.load(word.image!);
      expect(data.lengthInBytes, greaterThan(0), reason: word.wordId);
    }
    final mom = await rootBundle.load('assets/content/cards/person_mom.png');
    expect(mom.lengthInBytes, greaterThan(0));
  });
}
