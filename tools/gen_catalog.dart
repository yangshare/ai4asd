// 一次性工具脚本：解析 docs/竞品分析/业务模块/<分类>/清单.md 生成 assets/content/catalog.json
// 用法（项目根目录执行）：dart run tools/gen_catalog.dart
//   可选传参覆盖：dart run tools/gen_catalog.dart <清单根目录> <输出路径>
//   注意：清单根目录所在位置属「竞品分析」本地资料（整目录不入库），换机器需先把资料放回原位。
//
// 口径说明（重要）：
// - 分类页号 ≠ 课号前缀：05_数学思维/ 下是 7xxxx 课号、07_精细动作/ 下是 5xxxx 课号。
//   kindId 一律取目录号、categoryId 取课号前 3 位，禁止任何前缀推断。
// - 名称取自清单.md（中高置信）；「—」名称兜底为「课程 xxxx」。
// - 10101 名称冲突：清单.md 写「形状空间」，但词表（JS 字符串池实锤）为「蔬菜」，
//   样例课以词表为准，此处同样覆写，保证首页与训练页一致。

import 'dart:convert';
import 'dart:io';

const Map<String, ({int kindId, String name})> kKindByDir = {
  '01_认知训练': (kindId: 1, name: '认知训练'),
  '02_逻辑思维': (kindId: 2, name: '逻辑思维'),
  '03_表达性语言': (kindId: 3, name: '表达性语言'),
  '04_社交语言': (kindId: 4, name: '社交语言'),
  '05_数学思维': (kindId: 5, name: '数学思维'),
  '06_听觉训练': (kindId: 6, name: '听觉训练'),
  '07_精细动作': (kindId: 7, name: '精细动作'),
};

/// 词表实锤覆写：courseId → 课程名
const Map<String, String> kNameOverrides = {
  '10101': '蔬菜',
};

void main(List<String> args) {
  final docsDir = args.isNotEmpty ? args[0] : 'docs/竞品分析/业务模块';
  final outPath = args.length > 1
      ? args[1]
      : 'assets/content/catalog.json';

  final kinds = <Map<String, dynamic>>[];
  final courses = <Map<String, dynamic>>[];

  for (final entry in kKindByDir.entries) {
    final dir = Directory('$docsDir/${entry.key}');
    final listFile = File('${dir.path}/清单.md');
    if (!listFile.existsSync()) {
      stderr.writeln('警告：缺少 ${listFile.path}，跳过 ${entry.key}');
      continue;
    }
    kinds.add({
      'kindId': '${entry.value.kindId}',
      'name': entry.value.name,
      'pageOrder': entry.value.kindId,
    });

    final parsed = _parseListMd(listFile.readAsStringSync());
    for (final (courseId, name) in parsed) {
      final kindId = '${entry.value.kindId}';
      final categoryId = courseId.substring(0, 3);
      courses.add({
        'courseId': courseId,
        'kindId': kindId,
        'categoryId': categoryId,
        'name': kNameOverrides[courseId] ??
            ((name.isEmpty || name == '—') ? '课程 $courseId' : name),
        'icon': 'icons/$courseId.png',
        'enabled': true,
      });
    }
  }

  courses.sort((a, b) =>
      (a['courseId'] as String).compareTo(b['courseId'] as String));

  final catalog = <String, dynamic>{
    'schemaVersion': 1,
    'kinds': kinds,
    'courses': courses,
  };

  final out = File(outPath);
  out.parent.createSync(recursive: true);
  out.writeAsStringSync(
      const JsonEncoder.withIndent(' ').convert(catalog));
  stdout.writeln('已生成 $outPath：${kinds.length} 个分类，${courses.length} 门课程');
}

/// 解析清单.md 中的表格行：| 10101 | 形状空间 | `课程图标/10101.png` |
List<(String, String)> _parseListMd(String md) {
  final result = <(String, String)>[];
  final rowRe = RegExp(r'^\|\s*(\d{5})\s*\|\s*([^|]+?)\s*\|', multiLine: true);
  for (final m in rowRe.allMatches(md)) {
    result.add((m.group(1)!, m.group(2)!.trim()));
  }
  return result;
}
