import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ai4asd/content/models/course_models.dart';

void main() {
  group('catalog.json（课程注册表）', () {
    late CatalogBundle catalog;

    setUpAll(() {
      // flutter test 的 CWD 是项目根，直接读文件（不拉起 rootBundle）。
      final raw = File('assets/content/catalog.json').readAsStringSync();
      catalog =
          CatalogBundle.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    });

    test('7 个分类', () {
      expect(catalog.kinds.length, 7);
      expect(catalog.kinds.map((k) => k.kindId).toSet(),
          {'1', '2', '3', '4', '5', '6', '7'});
    });

    test('160 门课程', () {
      expect(catalog.courses.length, 160);
    });

    test('kindId 显式字段生效：50101→kindId 7（精细动作页）、70101→kindId 5（数学思维页）', () {
      // 分类页号 ≠ 课号前缀（情报修正项），代码禁止前缀推断。
      final c1 = catalog.courseById('50101');
      expect(c1, isNotNull);
      expect(c1!.kindId, '7');
      expect(c1.categoryId, '501');

      final c2 = catalog.courseById('70101');
      expect(c2, isNotNull);
      expect(c2!.kindId, '5');
      expect(c2.categoryId, '701');
    });

    test('10101 名称按词表实锤取「蔬菜」', () {
      final c = catalog.courseById('10101');
      expect(c, isNotNull);
      expect(c!.name, '蔬菜');
    });

    test('coursesOfKind 过滤 + 排序', () {
      final kind1 = catalog.coursesOfKind('1');
      expect(kind1.length, 36);
      final ids = kind1.map((c) => c.courseId).toList();
      expect(ids, equals([...ids]..sort()));
    });

    test('所有课程图标文件存在', () {
      for (final c in catalog.courses) {
        final f = File('assets/content/${c.icon}');
        expect(f.existsSync(), isTrue, reason: '缺图标: ${c.icon}');
      }
    });
  });
}
