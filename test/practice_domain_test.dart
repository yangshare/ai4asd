import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/features/practice/practice_domain.dart';
import 'package:ai4asd/features/practice/practice_template.dart';

void main() {
  test('7 个领域：编号、名称、练法映射', () {
    expect(PracticeDomain.values.map((d) => d.id).toList(), [1, 2, 3, 4, 5, 6, 7]);
    expect(PracticeDomain.values.map((d) => d.title).toList(), [
      '认知训练', '逻辑思维', '表达性语言', '社交语言', '数学思维', '听觉训练', '精细动作',
    ]);
    expect(PracticeDomain.cognitive.template, PracticeTemplate.tapSelect);
    expect(PracticeDomain.logic.template, isNull);
    expect(PracticeDomain.logic.usesLogic, isTrue);
    expect(PracticeDomain.logic.hasContent, isTrue);
    expect(PracticeDomain.cognitive.usesLogic, isFalse);
    expect(PracticeDomain.expressive.template, PracticeTemplate.sayWord);
    expect(PracticeDomain.auditory.template, PracticeTemplate.listenTap);
    expect(PracticeDomain.social.template, isNull);
    expect(PracticeDomain.math.template, isNull);
    expect(PracticeDomain.fineMotor.template, isNull);
    expect(PracticeDomain.cognitive.hasContent, isTrue);
    expect(PracticeDomain.social.hasContent, isFalse);
  });

  test('fromId / byId：缺省与非法回退认知训练', () {
    expect(PracticeDomain.byId(6), PracticeDomain.auditory);
    expect(PracticeDomain.byId(99), isNull);
    expect(PracticeDomain.fromId(6), PracticeDomain.auditory);
    expect(PracticeDomain.fromId(null), PracticeDomain.cognitive);
    expect(PracticeDomain.fromId(99), PracticeDomain.cognitive);
  });

  test('PracticeTemplate.supportsCardCount：仅找一找与听一听', () {
    expect(PracticeTemplate.tapSelect.supportsCardCount, isTrue);
    expect(PracticeTemplate.listenTap.supportsCardCount, isTrue);
    expect(PracticeTemplate.sayWord.supportsCardCount, isFalse);
    expect(PracticeTemplate.dragDrop.supportsCardCount, isFalse);
  });

  test('usesCourses：仅领域 1/2/3 走课程目录', () {
    expect(PracticeDomain.cognitive.usesCourses, isTrue);
    expect(PracticeDomain.logic.usesCourses, isTrue);
    expect(PracticeDomain.expressive.usesCourses, isTrue);
    expect(PracticeDomain.social.usesCourses, isFalse);
    expect(PracticeDomain.math.usesCourses, isFalse);
    expect(PracticeDomain.auditory.usesCourses, isFalse);
    expect(PracticeDomain.fineMotor.usesCourses, isFalse);
  });
}
