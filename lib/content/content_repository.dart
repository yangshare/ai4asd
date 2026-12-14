import 'models/course_models.dart';
import 'models/course_round_set.dart';

/// 场景级重资源（对应原版 {categoryId}/getsceneres：图集/音效包）。
/// 本期仅骨架预留，训练资源走回合数据内的相对路径。
class SceneResource {
  const SceneResource({this.extra = const {}});

  final Map<String, dynamic> extra;
}

/// 内容仓库抽象 —— mock/远端双实现的切换点。
///
/// 与原版三个数据端点一一对应：
/// - [loadCatalog]  ≙ /gettypes + 课程注册表（7 分类 + 160 课）
/// - [loadCourse]   ≙ {categoryId}/getroundres（回合题目数据）
/// - [loadScene]    ≙ {categoryId}/getsceneres（场景级重资源，仅重情景场景）
abstract class ContentRepository {
  Future<CatalogBundle> loadCatalog();
  Future<CourseRoundSet> loadCourse(String courseId);
  Future<SceneResource?> loadScene(String categoryId, String courseId);
}
