import 'package:flutter_test/flutter_test.dart';
import 'package:ai4asd/content/course_catalog_repository.dart';
import 'package:ai4asd/content/models/practice_course.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('PracticeCourse.fromJson 读 template，缺省空串', () {
    final withTemplate = PracticeCourse.fromJson(const {
      'courseId': '20101',
      'name': '相同配对',
      'icon': 'assets/content/cards/cloth_shoutao.png',
      'template': 'logicMatch',
    }, domainId: 2);
    expect(withTemplate.template, 'logicMatch');
    final vocab = PracticeCourse.fromJson(const {
      'courseId': '10101',
      'name': '蔬菜',
      'wordIds': ['veg_baicai'],
    }, domainId: 1);
    expect(vocab.template, '');
  });

  test('CourseCatalog.logicRoundsOf 缺省为空', () {
    const catalog = CourseCatalog(coursesByDomain: {}, words: {});
    expect(catalog.logicRoundsOf('20101'), isEmpty);
  });

  test('仓库缺 logic.json 时不抛错（logicRounds 可为空）', () async {
    final catalog = await const AssetCourseCatalogRepository().load();
    expect(catalog.logicRoundsOf('__missing__'), isEmpty);
  });

  test('LogicContent.fromJson 解析 id/label/roundKeys', () {
    final c = LogicContent.fromJson(const {
      'id': '20119-c1',
      'label': '前后',
      'roundKeys': ['20119-01', '20119-02'],
    });
    expect(c.id, '20119-c1');
    expect(c.label, '前后');
    expect(c.roundKeys, ['20119-01', '20119-02']);
  });

  test('CourseCatalog.logicContentsOf 缺省为空', () {
    const catalog = CourseCatalog(coursesByDomain: {}, words: {});
    expect(catalog.logicContentsOf('20119'), isEmpty);
  });
}
