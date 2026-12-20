import 'dart:math';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/content/course_catalog_repository.dart';
import 'package:ai4asd/content/models/answer_type.dart';
import 'package:ai4asd/content/models/training_mode.dart';
import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/features/practice/practice_courses.dart';
import 'package:ai4asd/features/practice/practice_logic_template.dart';
import 'package:ai4asd/features/practice/practice_rounds.dart';
import 'package:ai4asd/features/practice/practice_template.dart';

const Map<int, List<String>> _expectedCourseIds = {
  1: [
    '10101', '10102', '10103', '10104', '10105', '10106', '10107', '10108',
    '10109', '10110', '10111', '10112', '10113', '10114', '10115', '10116',
    '10117', '10118', '10119', '10120', '10121', '10122', '10123', '10124',
    '10125', '10126', '10127', '10128', '10129', '10130', '10131', '10132',
    '10133', '10134', '10135', '10136',
  ],
  2: [
    '20101', '20102', '20103', '20104', '20105', '20106', '20107', '20108',
    '20109', '20110', '20111', '20112', '20113', '20114', '20115', '20116',
    '20117', '20118', '20119', '20120', '20121', '20122', '20123', '20124',
    '20125', '20126', '20127', '20128', '20129', '20130',
  ],
  3: [
    '30101', '30102', '30103', '30104', '30105', '30106', '30107', '30108',
    '30109', '30110', '30111', '30112', '30113', '30114', '30115', '30116',
    '30117', '30118', '30119', '30120', '30121', '30122', '30123', '30124',
    '30125', '30126', '30127', '30128', '30129', '30130', '30131', '30132',
    '30133',
  ],
};

const _namesDomain1 = [
  '蔬菜', '水果', '动物', '交通工具', '生活用品', '常见物品', '身体部位', '人物',
  '动作', '衣物', '食物', '饮料', '玩具', '颜色', '形状', '居家场所', '场所',
  '家用电器', '家具', '职业', '天气', '自然', '自然场所', '教学用具', '数字',
  '表情与感觉', '季节', '时间', '乐器', '植物与花朵', '节日', '货币', '质地',
  '立体形状', '安全标识', '方向',
];
const _namesDomain2 = [
  '相同配对', '相似配对', '影子配对', '分类', '肯定与否定', '排序', '反义词', '找规律',
  '怎么办', '吃什么', '住哪里', '物品功能配对', '物品所属权', '事物的来源', '职业相关联',
  '找不同', '找不一类', '什么不见了', '方位', '哪里错了', '高阶分类', '分类对应(初阶)',
  '分类对应(中阶)', '分类对应(高阶)', '逻辑推理(初阶)', '逻辑推理(中阶)', '逻辑推理(高阶)',
  '形状空间(初阶)', '形状空间(中阶)', '形状空间(高阶)',
];
const _namesDomain3 = [
  '蔬菜', '水果', '动物', '交通工具', '生活用品', '常见物品', '身体部位', '人物',
  '动作', '衣物', '食物', '饮料', '玩具', '颜色', '形状', '居家场所', '场所',
  '家用电器', '家具', '职业', '天气', '自然', '自然场所', '教学用具', '表情与感觉',
  '季节', '时间', '乐器', '植物与花朵', '节日', '质地', '立体形状', '安全标识',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('课程数量与 courseId 顺序严格对齐竞品清单（36 / 30 / 33）', () async {
    final catalog = await const AssetCourseCatalogRepository().load();
    expect(catalog.ofDomain(1).length, 36);
    expect(catalog.ofDomain(2).length, 30);
    expect(catalog.ofDomain(3).length, 33);
    for (final entry in _expectedCourseIds.entries) {
      expect(
        catalog.ofDomain(entry.key).map((c) => c.courseId).toList(),
        entry.value,
        reason: '领域 ${entry.key}',
      );
    }
    expect(catalog.ofDomain(1).map((c) => c.name).toList(), _namesDomain1);
    expect(catalog.ofDomain(2).map((c) => c.name).toList(), _namesDomain2);
    expect(catalog.ofDomain(3).map((c) => c.name).toList(), _namesDomain3);
    expect(catalog.ofDomain(6), isEmpty);
  });

  test('领域 2 课程 → 模板映射与设计一致（20101..20130）', () async {
    final catalog = await const AssetCourseCatalogRepository().load();
    const expected = <String, String>{
      '20101': 'logicMatch',
      '20102': 'logicMatch',
      '20103': 'logicMatch',
      '20104': 'logicClassify',
      '20105': 'logicChoice',
      '20106': 'logicOrder',
      '20107': 'logicChoice',
      '20108': 'logicChoice',
      '20109': 'logicChoice',
      '20110': 'logicChoice',
      '20111': 'logicChoice',
      '20112': 'logicMatch',
      '20113': 'logicMatch',
      '20114': 'logicMatch',
      '20115': 'logicMatch',
      '20116': 'logicChoice',
      '20117': 'logicChoice',
      '20118': 'logicMemory',
      '20119': 'logicPlace',
      '20120': 'logicChoice',
      '20121': 'logicClassify',
      '20122': 'logicClassify',
      '20123': 'logicClassify',
      '20124': 'logicClassify',
      '20125': 'logicChoice',
      '20126': 'logicChoice',
      '20127': 'logicChoice',
      '20128': 'logicChoice',
      '20129': 'logicChoice',
      '20130': 'logicChoice',
    };
    expect(
      {for (final c in catalog.ofDomain(2)) c.courseId: c.template},
      expected,
    );
  });

  test('领域 1/3 每门课程名称非空唯一、词数 ≥2 且图标可加载', () async {
    final catalog = await const AssetCourseCatalogRepository().load();
    for (final domainId in [1, 3]) {
      final names = <String>{};
      for (final course in catalog.ofDomain(domainId)) {
        expect(course.domainId, domainId, reason: course.courseId);
        expect(course.name, isNotEmpty, reason: course.courseId);
        expect(names.add(course.name), isTrue, reason: '${course.courseId} ${course.name}');
        expect(course.wordIds.length, greaterThanOrEqualTo(2), reason: course.courseId);
        expect(
          course.wordIds.toSet().length,
          course.wordIds.length,
          reason: '${course.courseId} 重复 wordId',
        );
        expect(course.icon, isNotEmpty, reason: course.courseId);
        final icon = await rootBundle.load(course.icon);
        expect(icon.lengthInBytes, greaterThan(0), reason: course.icon);
      }
    }
  });

  test('领域 2 每门课程名称非空唯一、模板有效、无词表且图标可加载', () async {
    final catalog = await const AssetCourseCatalogRepository().load();
    final validTemplates = LogicTemplate.values.map((t) => t.id).toSet();
    final names = <String>{};
    for (final course in catalog.ofDomain(2)) {
      expect(course.domainId, 2, reason: course.courseId);
      expect(course.name, isNotEmpty, reason: course.courseId);
      expect(names.add(course.name), isTrue, reason: '${course.courseId} ${course.name}');
      expect(course.wordIds, isEmpty, reason: course.courseId);
      expect(validTemplates, contains(course.template), reason: course.courseId);
      expect(course.icon, isNotEmpty, reason: course.courseId);
      final icon = await rootBundle.load(course.icon);
      expect(icon.lengthInBytes, greaterThan(0), reason: course.icon);
    }
  });

  test('领域 2 专属新词不进领域 1/3 课程卡片集', () async {
    final catalog = await const AssetCourseCatalogRepository().load();
    const domain2OnlyWords = {
      'own_naiping', 'own_lingdai', 'own_kouhong', 'own_guazhang', 'own_yanjing',
      'src_ji', 'src_yang', 'src_mifeng', 'src_xiaomai', 'src_shuidao', 'src_yangmao',
      'job_jingche',
    };
    for (final domainId in [1, 3]) {
      for (final course in catalog.ofDomain(domainId)) {
        for (final wordId in course.wordIds) {
          expect(
            domain2OnlyWords,
            isNot(contains(wordId)),
            reason: '${course.courseId} 含领域 2 专属词 $wordId',
          );
        }
      }
    }
    expect(catalog.findCourse(1, '10120')!.wordIds, isNot(contains('job_jingche')));
    expect(catalog.findCourse(3, '30120')!.wordIds, isNot(contains('job_jingche')));
  });

  test('领域 1/3 每门课程的全部词可解析，图卡与词音可加载', () async {
    final catalog = await const AssetCourseCatalogRepository().load();
    final bank = await const AssetWordBankRepository().load();
    final checkedAssets = <String>{};
    for (final domainId in [1, 3]) {
      for (final course in catalog.ofDomain(domainId)) {
        for (final wordId in course.wordIds) {
          final word = bank.byId(wordId) ?? catalog.wordById(wordId);
          expect(word, isNotNull, reason: '${course.courseId} 未知词 $wordId');
          expect(word!.name, isNotEmpty, reason: wordId);
          expect(word.image, isNotNull, reason: wordId);
          expect(word.audio, isNotNull, reason: wordId);
          for (final path in [word.image!, word.audio!]) {
            if (!checkedAssets.add(path)) continue;
            final data = await rootBundle.load(path);
            expect(data.lengthInBytes, greaterThan(0), reason: path);
          }
        }
      }
    }
  });

  test('领域 3 与领域 1 同名课程共用卡片集', () async {
    final catalog = await const AssetCourseCatalogRepository().load();
    final byName = {for (final c in catalog.ofDomain(1)) c.name: c};
    for (final c in catalog.ofDomain(3)) {
      expect(c.wordIds, byName[c.name]!.wordIds, reason: c.courseId);
    }
  });

  test('形状课程真实数据：心形 / 星形（近音）不同时出现在选择候选卡', () async {
    final catalog = await const AssetCourseCatalogRepository().load();
    final bank = await const AssetWordBankRepository().load();
    final course = catalog.findCourse(1, '10115')!;
    final shape = resolvePracticeCourse(
      course: course,
      catalog: catalog,
      bank: bank,
      disabledIds: const {},
    );
    final usable = practiceUsableWords(shape);
    final heart = usable.singleWhere((w) => w.name == '心形');
    final star = usable.singleWhere((w) => w.name == '星形');
    expect(heart.confusables, contains(star.wordId));
    expect(star.confusables, contains(heart.wordId));

    final pool = buildPracticeRounds(
      category: shape,
      template: PracticeTemplate.tapSelect,
      selectedWordIds: usable.map((w) => w.wordId).toList(),
      mode: TrainingMode.general,
      rng: Random(7),
    );
    expect(pool.roundPool.length, practiceMaxRounds);
    for (final round in pool.roundPool) {
      final labels = round.questionCards.map((c) => c.label).toList();
      final excluded = round.contentKey == heart.wordId
          ? star.name
          : round.contentKey == star.wordId
              ? heart.name
              : null;
      if (excluded != null) {
        expect(labels, isNot(contains(excluded)), reason: '$labels');
      }
    }

    for (final pair in [(heart, star), (star, heart)]) {
      final teach = buildPracticeRounds(
        category: shape,
        template: PracticeTemplate.tapSelect,
        selectedWordIds: [pair.$1.wordId],
        mode: TrainingMode.teachEasy,
        rng: Random(7),
      );
      for (final round in teach.roundPool) {
        final labels = round.questionCards.map((c) => c.label).toList();
        expect(labels, contains(pair.$1.name));
        expect(labels, isNot(contains(pair.$2.name)));
      }
    }
  });

  test('现有 8 类 67 词词库仍可加载', () async {
    final bank = await const AssetWordBankRepository().load();
    expect(bank.categories.length, 8);
    expect(bank.words.length, 67);
  });

  test('领域 2 逻辑题池：每门课 ≥6 题且格式合法', () async {
    final catalog = await const AssetCourseCatalogRepository().load();
    final loadedUrls = <String>{};
    for (final course in catalog.ofDomain(2)) {
      final rounds = catalog.logicRoundsOf(course.courseId);
      expect(rounds.length, greaterThanOrEqualTo(6), reason: course.courseId);
      final keys = <String>{};
      for (final r in rounds) {
        expect(keys.add(r.contentKey), isTrue, reason: '${course.courseId} 重复 contentKey');
        expect(r.questionString, isNotEmpty, reason: r.contentKey);
        expect(r.questionAudios, isNotEmpty, reason: r.contentKey);
        expect(r.questionAudios.first, startsWith('assets/audio/courses/'), reason: r.contentKey);
        for (final path in r.questionAudios) {
          if (!loadedUrls.add(path)) continue;
          final data = await rootBundle.load(path);
          expect(data.lengthInBytes, greaterThan(0), reason: path);
        }
        final correct = r.questionCards.where((c) => c.isCorrect).toList();
        switch (course.template) {
          case 'logicClassify':
            expect(r.destCards.length, inInclusiveRange(2, 3), reason: r.contentKey);
            expect(r.questionCards.length, greaterThanOrEqualTo(4), reason: r.contentKey);
            final bins = r.destCards.map((b) => b.label).toSet();
            for (final item in r.questionCards) {
              expect(bins, contains(item.extra['bin']), reason: '${r.contentKey} ${item.label}');
            }
          case 'logicOrder':
            final expected = (r.extra['answerSequence'] as List).map((e) => e.toString()).toList();
            expect(expected.toSet(), r.questionCards.map((c) => c.label).toSet(), reason: r.contentKey);
          case 'logicPlace':
            expect(r.promptCards.length, 1, reason: r.contentKey);
            expect(r.questionCards.length, 1, reason: r.contentKey);
            expect(r.destCards.length, 2, reason: r.contentKey);
            expect(r.answerType, AnswerType.stringEqual, reason: r.contentKey);
            final zones = r.destCards.map((c) => c.extra['zone']).toList();
            expect(
              zones.every((z) => z != null && z.toString().isNotEmpty),
              isTrue,
              reason: r.contentKey,
            );
            expect(zones.toSet().length, 2, reason: r.contentKey);
            expect(
              r.destCards.map((c) => c.label),
              contains(r.answerString),
              reason: r.contentKey,
            );
            expect(
              const {'table_lr', 'table_ud', 'bowl_io', 'house_fb'},
              contains(r.extra['layout']),
              reason: r.contentKey,
            );
          default:
            expect(correct.length, 1, reason: r.contentKey);
            expect(r.questionCards.length, inInclusiveRange(2, 4), reason: r.contentKey);
            if (course.template == 'logicMemory') {
              expect(r.promptCards.length, 3, reason: r.contentKey);
              expect(r.promptCards.map((c) => c.label), contains(correct.single.label));
            }
            if (course.template == 'logicMatch') {
              expect(r.promptCards.length, 1, reason: r.contentKey);
            }
        }
        for (final card in [...r.promptCards, ...r.questionCards, ...r.destCards]) {
          final url = card.url;
          if (url == null || !loadedUrls.add(url)) continue;
          final data = await rootBundle.load(url);
          expect(data.lengthInBytes, greaterThan(0), reason: url);
        }
      }
    }
  });

  test('领域 2 子内容：16 门有 contents、14 门直达无 contents，覆盖每个回合且不重叠', () async {
    final catalog = await const AssetCourseCatalogRepository().load();
    const withContents = {
      '20106', '20107', '20108', '20114', '20119', '20120', '20121', '20122',
      '20123', '20124', '20125', '20126', '20127', '20128', '20129', '20130',
    };
    for (final course in catalog.ofDomain(2)) {
      final contents = catalog.logicContentsOf(course.courseId);
      final rounds = catalog.logicRoundsOf(course.courseId);
      if (withContents.contains(course.courseId)) {
        expect(contents, isNotEmpty, reason: course.courseId);
        final labels = contents.map((c) => c.label).toList();
        expect(labels.toSet().length, labels.length,
            reason: '${course.courseId} label 重复');
        final seen = <String>{};
        for (final c in contents) {
          expect(c.roundKeys, isNotEmpty, reason: c.id);
          for (final k in c.roundKeys) {
            expect(seen.add(k), isTrue, reason: '${c.id} 重复 $k');
          }
        }
        expect(seen, rounds.map((r) => r.contentKey).toSet(),
            reason: course.courseId);
      } else {
        expect(contents, isEmpty, reason: course.courseId);
      }
    }
  });

  test('20119 方位：前后/左右/上下/里外 四组各 10 题 logicPlace', () async {
    final catalog = await const AssetCourseCatalogRepository().load();
    final course = catalog.findCourse(2, '20119')!;
    expect(course.template, 'logicPlace');
    final contents = catalog.logicContentsOf('20119');
    expect(contents.map((c) => c.label).toList(), ['前后', '左右', '上下', '里外']);
    final rounds = {for (final r in catalog.logicRoundsOf('20119')) r.contentKey: r};
    expect(rounds.length, 40);
    expect(rounds.values.map((r) => r.questionString).toSet().length, 40);
    final groups = [
      (id: 0, layout: 'house_fb', ref: '房子', items: [('小狗', '狗'), ('小猫', '猫'), ('兔子', '兔子'), ('球', '球'), ('汽车', '汽车')], answers: ['前面', '后面']),
      (id: 1, layout: 'table_lr', ref: '桌子', items: [('球', '球'), ('小猫', '猫'), ('小狗', '狗'), ('苹果', '苹果'), ('积木', '积木')], answers: ['左边', '右边']),
      (id: 2, layout: 'table_ud', ref: '桌子', items: [('小猫', '猫'), ('球', '球'), ('苹果', '苹果'), ('积木', '积木'), ('书包', '书包')], answers: ['上面', '下面']),
      (id: 3, layout: 'bowl_io', ref: '碗', items: [('苹果', '苹果'), ('橘子', '橘子'), ('香蕉', '香蕉'), ('草莓', '草莓'), ('积木', '积木')], answers: ['里面', '外面']),
    ];
    for (final g in groups) {
      final c = contents[g.id];
      final expectedKeys = [for (var i = 1; i <= 10; i++) '20119-${(g.id * 10 + i).toString().padLeft(2, '0')}'];
      expect(c.roundKeys, expectedKeys);
      for (var r = 0; r < 10; r++) {
        final round = rounds[expectedKeys[r]]!;
        final (spoken, cardLabel) = g.items[r % 5];
        final answer = g.answers[r % 2];
        expect(round.templateKey, 'logicPlace');
        expect(round.extra['layout'], g.layout);
        expect(round.promptCards.single.label, g.ref);
        expect(round.questionCards.single.label, cardLabel);
        expect(round.destCards.map((d) => d.label).toList(), g.answers);
        expect(round.answerString, answer);
        expect(round.questionString, '把$spoken放到${g.ref}$answer');
      }
    }
  });
}
