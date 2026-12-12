import 'package:ai4asd/content/models/word.dart';
import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/record/practice_event.dart';
import 'package:ai4asd/core/record/record_store.dart';

/// 内存记录仓库：测试用，行为与按天文件实现一致（按 day 过滤）。
class InMemoryRecordStore implements RecordStore {
  final List<PracticeEvent> events = [];

  @override
  Future<void> append(PracticeEvent event) async => events.add(event);

  @override
  Future<List<PracticeEvent>> loadRange({
    required String fromDay,
    required String toDay,
  }) async =>
      events
          .where((e) =>
              e.day.compareTo(fromDay) >= 0 && e.day.compareTo(toDay) <= 0)
          .toList();

  @override
  Future<void> deleteDay(String day) async =>
      events.removeWhere((e) => e.day == day);
}

/// 固定 8 词、2 类别，与真实 assets 同形。
WordBank testWordBank() => WordBank([
      WordCategory(
        categoryId: 'food',
        name: '食物',
        words: [
          for (var i = 0; i < 4; i++)
            Word(
              wordId: 'food_$i',
              name: ['饼干', '酸奶', '面条', '米饭'][i],
              categoryId: 'food',
              image: 'assets/content/cards/food_$i.png',
              audio: 'assets/audio/words/food_$i.mp3',
            ),
        ],
      ),
      WordCategory(
        categoryId: 'fruit',
        name: '水果',
        words: [
          for (var i = 0; i < 4; i++)
            Word(
              wordId: 'fruit_$i',
              name: ['苹果', '香蕉', '橘子', '葡萄'][i],
              categoryId: 'fruit',
              image: 'assets/content/cards/fruit_$i.png',
              audio: 'assets/audio/words/fruit_$i.mp3',
            ),
        ],
      ),
    ]);

class FakeWordBankRepository implements WordBankRepository {
  const FakeWordBankRepository();

  @override
  Future<WordBank> load() async => testWordBank();
}
