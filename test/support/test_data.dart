import 'package:ai4asd/content/course_catalog_repository.dart';
import 'package:ai4asd/content/models/practice_course.dart';
import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/content/models/word.dart';
import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/eval/eval_models.dart';
import 'package:ai4asd/core/eval/eval_store.dart';
import 'package:ai4asd/core/record/practice_event.dart';
import 'package:ai4asd/core/record/record_store.dart';

/// 内存记录仓库：测试用，行为与按天文件实现一致（按 day 过滤）。
///
/// `extends` 而非 `implements`：继承 [RecordStore.loadAll] 的默认实现，
/// 与生产实现走同一条全量读取路径。
class InMemoryRecordStore extends RecordStore {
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

/// 内存评估历史：测试用，行为与文件实现一致（按 ts 升序读回）。
class InMemoryEvalStore implements EvalStore {
  final List<EvalResult> results = [];

  @override
  Future<List<EvalResult>> loadAll() async =>
      [...results]..sort((a, b) => a.ts.compareTo(b.ts));

  @override
  Future<void> append(EvalResult result) async => results.add(result);
}

/// 固定 8 类 20 词，与真实 assets 同形（覆盖听指令的跨类别干扰项）。
WordBank testWordBank() => WordBank([
      WordCategory(categoryId: 'food', name: '食物', words: [
        for (var i = 0; i < 4; i++)
          Word(
            wordId: 'food_$i',
            name: ['饼干', '酸奶', '面条', '米饭'][i],
            categoryId: 'food',
            image: 'assets/content/cards/food_$i.png',
            audio: 'assets/audio/words/food_$i.mp3',
          ),
      ]),
      WordCategory(categoryId: 'fruit', name: '水果', words: [
        for (var i = 0; i < 4; i++)
          Word(
            wordId: 'fruit_$i',
            name: ['苹果', '香蕉', '橘子', '葡萄'][i],
            categoryId: 'fruit',
            image: 'assets/content/cards/fruit_$i.png',
            audio: 'assets/audio/words/fruit_$i.mp3',
          ),
      ]),
      WordCategory(categoryId: 'daily', name: '日常用品', words: [
        Word(
          wordId: 'daily_0',
          name: '杯子',
          categoryId: 'daily',
          image: 'assets/content/cards/daily_0.png',
          audio: 'assets/audio/words/daily_0.mp3',
        ),
        Word(
          wordId: 'daily_1',
          name: '勺子',
          categoryId: 'daily',
          image: 'assets/content/cards/daily_1.png',
          audio: 'assets/audio/words/daily_1.mp3',
        ),
      ]),
      WordCategory(categoryId: 'animal', name: '动物', words: [
        Word(
          wordId: 'animal_0',
          name: '猫',
          categoryId: 'animal',
          image: 'assets/content/cards/animal_0.png',
          audio: 'assets/audio/words/animal_0.mp3',
        ),
        Word(
          wordId: 'animal_1',
          name: '狗',
          categoryId: 'animal',
          image: 'assets/content/cards/animal_1.png',
          audio: 'assets/audio/words/animal_1.mp3',
        ),
      ]),
      WordCategory(categoryId: 'body', name: '身体部位', words: [
        Word(
          wordId: 'body_0',
          name: '手',
          categoryId: 'body',
          image: 'assets/content/cards/body_0.png',
          audio: 'assets/audio/words/body_0.mp3',
        ),
        Word(
          wordId: 'body_1',
          name: '脚',
          categoryId: 'body',
          image: 'assets/content/cards/body_1.png',
          audio: 'assets/audio/words/body_1.mp3',
        ),
      ]),
      WordCategory(categoryId: 'cloth', name: '衣物', words: [
        Word(
          wordId: 'cloth_0',
          name: '衣服',
          categoryId: 'cloth',
          image: 'assets/content/cards/cloth_0.png',
          audio: 'assets/audio/words/cloth_0.mp3',
        ),
        Word(
          wordId: 'cloth_1',
          name: '鞋',
          categoryId: 'cloth',
          image: 'assets/content/cards/cloth_1.png',
          audio: 'assets/audio/words/cloth_1.mp3',
        ),
      ]),
      WordCategory(categoryId: 'vehicle', name: '交通工具', words: [
        Word(
          wordId: 'vehicle_0',
          name: '汽车',
          categoryId: 'vehicle',
          image: 'assets/content/cards/vehicle_0.png',
          audio: 'assets/audio/words/vehicle_0.mp3',
        ),
        Word(
          wordId: 'vehicle_1',
          name: '火车',
          categoryId: 'vehicle',
          image: 'assets/content/cards/vehicle_1.png',
          audio: 'assets/audio/words/vehicle_1.mp3',
        ),
      ]),
      WordCategory(categoryId: 'action', name: '动作词', words: [
        Word(
          wordId: 'action_0',
          name: '吃',
          categoryId: 'action',
          image: 'assets/content/cards/action_0.png',
          audio: 'assets/audio/words/action_0.mp3',
        ),
        Word(
          wordId: 'action_1',
          name: '喝',
          categoryId: 'action',
          image: 'assets/content/cards/action_1.png',
          audio: 'assets/audio/words/action_1.mp3',
        ),
      ]),
    ]);

class FakeWordBankRepository implements WordBankRepository {
  const FakeWordBankRepository();

  @override
  Future<WordBank> load() async => testWordBank();
}

/// 固定词库仓库：测试自定义类别/词数时使用。
class FixedWordBankRepository implements WordBankRepository {
  const FixedWordBankRepository(this.bank);

  final WordBank bank;

  @override
  Future<WordBank> load() async => bank;
}

/// 领域 2 逻辑课程（无 wordIds，练法由 template 指定）。
PracticeCourse _logicCourse(String id, String name, String template) =>
    PracticeCourse(
      courseId: id,
      domainId: 2,
      name: name,
      icon: 'assets/content/cards/food_0.png',
      wordIds: const [],
      template: template,
    );

/// 逻辑课程假题池：每门课 2 回合，contentKey 课程内唯一。
List<TrainingRound> _logicPool(String courseId, String template) => [
      for (var i = 1; i <= 2; i++)
        TrainingRound.fromJson(switch (template) {
          'logicMatch' => {
              'templateKey': template,
              'contentKey': '$courseId-0$i',
              'questionString': '哪一张和它一样？',
              'promptCards': [
                {
                  'label': '苹果',
                  'url': 'assets/content/cards/fruit_0.png',
                },
              ],
              'questionCards': [
                {
                  'label': '苹果',
                  'url': 'assets/content/cards/fruit_0.png',
                  'isCorrect': true,
                },
                {
                  'label': '香蕉',
                  'url': 'assets/content/cards/fruit_1.png',
                },
              ],
            },
          'logicChoice' => {
              'templateKey': template,
              'contentKey': '$courseId-0$i',
              'questionString': '哪个不是水果？',
              'questionCards': [
                {
                  'label': '苹果',
                  'url': 'assets/content/cards/fruit_0.png',
                  'isCorrect': true,
                },
                {
                  'label': '汽车',
                  'url': 'assets/content/cards/food_0.png',
                },
              ],
            },
          'logicClassify' => {
              'templateKey': template,
              'contentKey': '$courseId-0$i',
              'questionString': '把卡片分一分',
              'destCards': [
                {'label': '水果'},
                {'label': '蔬菜'},
              ],
              'questionCards': [
                {
                  'label': '苹果',
                  'url': 'assets/content/cards/fruit_0.png',
                  'bin': '水果',
                },
                {
                  'label': '白菜',
                  'url': 'assets/content/cards/food_0.png',
                  'bin': '蔬菜',
                },
              ],
            },
          'logicOrder' => {
              'templateKey': template,
              'contentKey': '$courseId-0$i',
              'questionString': '按顺序排一排',
              'answerSequence': ['一', '二'],
              'questionCards': [
                {
                  'label': '二',
                  'url': 'assets/content/cards/food_0.png',
                },
                {
                  'label': '一',
                  'url': 'assets/content/cards/food_0.png',
                },
              ],
              'answerType': 'sequence',
            },
          _ => {
              'templateKey': 'logicMemory',
              'contentKey': '$courseId-0$i',
              'questionString': '什么不见了？',
              'showMs': 2000,
              'promptCards': [
                {
                  'label': '苹果',
                  'url': 'assets/content/cards/fruit_0.png',
                },
                {
                  'label': '香蕉',
                  'url': 'assets/content/cards/fruit_1.png',
                },
              ],
              'questionCards': [
                {
                  'label': '苹果',
                  'url': 'assets/content/cards/fruit_0.png',
                  'isCorrect': true,
                },
                {
                  'label': '香蕉',
                  'url': 'assets/content/cards/fruit_1.png',
                },
              ],
            },
        }),
    ];

/// 测试课程目录：领域 1 两门词汇课、领域 2 五门逻辑课、领域 3 一门词汇课；
/// 词引用 testWordBank，逻辑课题池各 2 道。
CourseCatalog testCourseCatalog() => CourseCatalog(
      coursesByDomain: {
        1: const [
          PracticeCourse(
            courseId: '10101',
            domainId: 1,
            name: '蔬菜',
            icon: 'assets/content/cards/food_0.png',
            wordIds: ['food_0', 'food_1', 'food_2', 'food_3'],
          ),
          PracticeCourse(
            courseId: '10102',
            domainId: 1,
            name: '水果',
            icon: 'assets/content/cards/fruit_0.png',
            wordIds: ['fruit_0', 'fruit_1', 'fruit_2', 'fruit_3'],
          ),
        ],
        2: [
          _logicCourse('20101', '相同配对', 'logicMatch'),
          _logicCourse('20104', '分类', 'logicClassify'),
          _logicCourse('20106', '排序', 'logicOrder'),
          _logicCourse('20117', '找不一类', 'logicChoice'),
          _logicCourse('20118', '什么不见了', 'logicMemory'),
        ],
        3: const [
          PracticeCourse(
            courseId: '30101',
            domainId: 3,
            name: '食物',
            icon: 'assets/content/cards/food_0.png',
            wordIds: ['food_0', 'food_1', 'food_2', 'food_3', 'food_4', 'food_5'],
          ),
        ],
      },
      words: const {},
      logicRounds: {
        '20101': _logicPool('20101', 'logicMatch'),
        '20104': _logicPool('20104', 'logicClassify'),
        '20106': _logicPool('20106', 'logicOrder'),
        '20117': _logicPool('20117', 'logicChoice'),
        '20118': _logicPool('20118', 'logicMemory'),
      },
    );

class FakeCourseCatalogRepository implements CourseCatalogRepository {
  const FakeCourseCatalogRepository();

  @override
  Future<CourseCatalog> load() async => testCourseCatalog();
}

class FixedCourseCatalogRepository implements CourseCatalogRepository {
  const FixedCourseCatalogRepository(this.catalog);

  final CourseCatalog catalog;

  @override
  Future<CourseCatalog> load() async => catalog;
}
