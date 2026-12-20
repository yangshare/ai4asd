import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';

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

  test('每个音频可加载，路径与 AudioAssets 一致', () async {
    final bank = await const AssetWordBankRepository().load();
    for (final word in bank.words) {
      expect(AudioAssets.word(word.wordId), word.audio);
      final data = await rootBundle.load(word.audio!);
      expect(data.lengthInBytes, greaterThan(0), reason: word.wordId);
      for (final steps in [1, 2]) {
        final path = AudioAssets.instruction(word.wordId, steps);
        expect(
          (await rootBundle.load(path)).lengthInBytes,
          greaterThan(0),
          reason: path,
        );
      }
    }
    expect(
      (await rootBundle.load(AudioAssets.questionWhatIsThis)).lengthInBytes,
      greaterThan(0),
    );
    for (final path in {...AudioAssets.praise, ...AudioAssets.praiseSpeak}) {
      expect(
        (await rootBundle.load(path)).lengthInBytes,
        greaterThan(0),
        reason: path,
      );
    }
    for (final path in [
      AudioAssets.correct,
      AudioAssets.incorrect,
      AudioAssets.click,
    ]) {
      expect(
        (await rootBundle.load(path)).lengthInBytes,
        greaterThan(0),
        reason: path,
      );
    }
  });

  test('词库 name 全局唯一', () async {
    final bank = await const AssetWordBankRepository().load();
    expect(bank.words, isNotEmpty);
    final seen = <String, String>{};
    final duplicates = <String>[];
    for (final word in bank.words) {
      final previous = seen[word.name];
      if (previous != null) {
        duplicates.add('${word.name} ($previous / ${word.wordId})');
      } else {
        seen[word.name] = word.wordId;
      }
    }
    expect(duplicates, isEmpty, reason: '重复词名：${duplicates.join(', ')}');
  });
}
