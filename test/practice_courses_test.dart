import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/content/models/practice_course.dart';
import 'package:ai4asd/content/models/word.dart';
import 'package:ai4asd/features/practice/practice_courses.dart';
import 'package:ai4asd/features/practice/practice_domain.dart';
import 'package:ai4asd/features/practice/practice_rounds.dart';

WordBank _bank() => WordBank([
      WordCategory(categoryId: 'food', name: '食物', words: [
        for (var i = 0; i < 4; i++)
          Word(
            wordId: 'food_$i',
            name: '词$i',
            categoryId: 'food',
            image: 'assets/content/cards/food_$i.png',
            audio: 'assets/audio/words/food_$i.mp3',
          ),
      ]),
    ]);

Word _newWord(String id, String name) => Word(
      wordId: id,
      name: name,
      categoryId: 'courses',
      image: 'assets/content/cards/$id.png',
      audio: 'assets/audio/words/$id.mp3',
    );

CourseCatalog _catalog() => CourseCatalog(
      coursesByDomain: {
        1: const [
          PracticeCourse(
            courseId: '10101',
            domainId: 1,
            name: '蔬菜',
            icon: 'assets/content/cards/10101_new.png',
            wordIds: ['food_0', '10101_new', 'unknown_id', 'food_2'],
          ),
        ],
        3: const [
          PracticeCourse(
            courseId: '30101',
            domainId: 3,
            name: '食物',
            icon: '',
            wordIds: ['food_0', 'food_1'],
          ),
        ],
      },
      words: {
        '10101_new': _newWord('10101_new', '新词'),
      },
    );

void main() {
  test('resolvePracticeCourse：现有词 + 课程专属词混合解析、保序、跳过未知 id', () {
    final category = resolvePracticeCourse(
      course: _catalog().findCourse(1, '10101')!,
      catalog: _catalog(),
      bank: _bank(),
      disabledIds: const {},
    );

    expect(category.categoryId, '10101');
    expect(category.name, '蔬菜');
    expect(category.words.map((w) => w.wordId).toList(), [
      'food_0',
      '10101_new',
      'food_2',
    ]);
    expect(category.words.map((w) => w.name).toList(), ['词0', '新词', '词2']);
    expect(category.words.every((w) => w.categoryId == '10101'), isTrue);
    expect(category.words.every((w) => !w.disabled), isTrue);
    expect(category.words[1].image, 'assets/content/cards/10101_new.png');
  });

  test('resolvePracticeCourse：disabledIds 标记停用并影响可用词', () {
    final category = resolvePracticeCourse(
      course: _catalog().findCourse(1, '10101')!,
      catalog: _catalog(),
      bank: _bank(),
      disabledIds: const {'FOOD_0', ' 10101_new '},
    );

    expect(category.words.map((w) => w.disabled).toList(), [true, true, false]);
    expect(practiceUsableWords(category).map((w) => w.wordId).toList(), [
      'food_2',
    ]);
  });

  test('resolvePracticeCourse：保留词条 confusables（易混词）', () {
    final catalog = CourseCatalog(
      coursesByDomain: const {
        1: [
          PracticeCourse(
            courseId: '10101',
            domainId: 1,
            name: '蔬菜',
            icon: 'assets/content/cards/10101_new.png',
            wordIds: ['10101_new', 'food_0'],
          ),
        ],
      },
      words: {
        '10101_new': const Word(
          wordId: '10101_new',
          name: '新词',
          categoryId: 'courses',
          image: 'assets/content/cards/10101_new.png',
          audio: 'assets/audio/words/10101_new.mp3',
          confusables: ['food_0'],
        ),
      },
    );

    final category = resolvePracticeCourse(
      course: catalog.findCourse(1, '10101')!,
      catalog: catalog,
      bank: _bank(),
      disabledIds: const {},
    );

    expect(category.words.first.confusables, ['food_0']);
    expect(category.words[1].confusables, isEmpty);
  });

  test('resolvePracticeTopic：领域 1/3 走课程，领域 6 走词库类别', () {
    final bank = _bank();
    final catalog = _catalog();

    final course = resolvePracticeTopic(
      domain: PracticeDomain.cognitive,
      topicId: '10101',
      bank: bank,
      catalog: catalog,
      disabledIds: const {},
    );
    expect(course?.categoryId, '10101');
    expect(course?.name, '蔬菜');

    final expressive = resolvePracticeTopic(
      domain: PracticeDomain.expressive,
      topicId: '30101',
      bank: bank,
      catalog: catalog,
      disabledIds: const {'food_1'},
    );
    expect(expressive?.words.map((w) => w.wordId).toList(), [
      'food_0',
      'food_1',
    ]);
    expect(expressive?.name, '食物');
    expect(
      practiceUsableWords(expressive!).map((w) => w.wordId).toList(),
      ['food_0'],
    );

    final category = resolvePracticeTopic(
      domain: PracticeDomain.auditory,
      topicId: 'food',
      bank: bank,
      catalog: catalog,
      disabledIds: const {'food_1'},
    );
    expect(category?.categoryId, 'food');
    expect(category?.name, '食物');
    expect(practiceUsableWords(category!).map((w) => w.wordId).toList(), [
      'food_0',
      'food_2',
      'food_3',
    ]);
  });

  test('resolvePracticeTopic：课程 / 类别 / 目录不存在返回 null', () {
    final bank = _bank();
    final catalog = _catalog();
    expect(
      resolvePracticeTopic(
        domain: PracticeDomain.expressive,
        topicId: '30999',
        bank: bank,
        catalog: catalog,
        disabledIds: const {},
      ),
      isNull,
    );
    expect(
      resolvePracticeTopic(
        domain: PracticeDomain.cognitive,
        topicId: '19999',
        bank: bank,
        catalog: catalog,
        disabledIds: const {},
      ),
      isNull,
    );
    expect(
      resolvePracticeTopic(
        domain: PracticeDomain.cognitive,
        topicId: '10101',
        bank: bank,
        catalog: null,
        disabledIds: const {},
      ),
      isNull,
    );
    expect(
      resolvePracticeTopic(
        domain: PracticeDomain.auditory,
        topicId: 'unknown',
        bank: bank,
        catalog: catalog,
        disabledIds: const {},
      ),
      isNull,
    );
  });

  test('PracticeDomain.usesCourses：仅领域 1/2/3 走课程目录', () {
    expect(PracticeDomain.cognitive.usesCourses, isTrue);
    expect(PracticeDomain.logic.usesCourses, isTrue);
    expect(PracticeDomain.expressive.usesCourses, isTrue);
    expect(PracticeDomain.social.usesCourses, isFalse);
    expect(PracticeDomain.math.usesCourses, isFalse);
    expect(PracticeDomain.auditory.usesCourses, isFalse);
    expect(PracticeDomain.fineMotor.usesCourses, isFalse);
  });
}
