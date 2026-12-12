/// 课程目录模型（课程注册表，数据源 assets/content/catalog.json，
/// 由 tools/gen_catalog.dart 从 docs/竞品分析/业务模块/*/清单.md 生成）。
///
/// 口径（情报修正项）：kindId/categoryId 一律取 catalog.json 显式字段，
/// **禁止从 courseId 前缀推断分类**——分类页号与课号前缀存在错位
/// （第 5 页「数学思维」的课号是 7xxxx、第 7 页「精细动作」是 5xxxx）。
library;

class CatalogKind {
  const CatalogKind({
    required this.kindId,
    required this.name,
    required this.pageOrder,
  });

  final String kindId;
  final String name;
  final int pageOrder;

  factory CatalogKind.fromJson(Map<String, dynamic> json) => CatalogKind(
        kindId: json['kindId']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        pageOrder: (json['pageOrder'] as num?)?.toInt() ?? 0,
      );
}

class CatalogCourse {
  const CatalogCourse({
    required this.courseId,
    required this.kindId,
    required this.categoryId,
    required this.name,
    required this.icon,
    this.enabled = true,
  });

  final String courseId;
  final String kindId;
  final String categoryId;
  final String name;

  /// 图标资源路径（assets 内相对路径，如 'icons/10101.png'）。
  final String icon;
  final bool enabled;

  String get iconAsset => 'assets/content/$icon';

  factory CatalogCourse.fromJson(Map<String, dynamic> json) => CatalogCourse(
        courseId: json['courseId']?.toString() ?? '',
        kindId: json['kindId']?.toString() ?? '',
        categoryId: json['categoryId']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        icon: json['icon']?.toString() ?? '',
        enabled: json['enabled'] is bool ? json['enabled'] as bool : true,
      );
}

class CatalogBundle {
  const CatalogBundle({
    required this.schemaVersion,
    required this.kinds,
    required this.courses,
  });

  final int schemaVersion;
  final List<CatalogKind> kinds;
  final List<CatalogCourse> courses;

  factory CatalogBundle.fromJson(Map<String, dynamic> json) => CatalogBundle(
        schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 0,
        kinds: (json['kinds'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(CatalogKind.fromJson)
            .toList(),
        courses: (json['courses'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(CatalogCourse.fromJson)
            .toList(),
      );

  List<CatalogCourse> coursesOfKind(String kindId) =>
      courses.where((c) => c.kindId == kindId && c.enabled).toList()
        ..sort((a, b) => a.courseId.compareTo(b.courseId));

  CatalogCourse? courseById(String courseId) {
    for (final c in courses) {
      if (c.courseId == courseId) return c;
    }
    return null;
  }
}
