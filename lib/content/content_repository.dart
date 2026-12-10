import 'models/course_models.dart';
import 'models/training_round.dart';

/// 场景级重资源（对应原版 {categoryId}/getsceneres：图集/音效包）。
/// 本期仅骨架预留，训练资源走回合数据内的相对路径。
class SceneResource {
  const SceneResource({this.extra = const {}});

  final Map<String, dynamic> extra;
}

/// 回合池（对应原版 {categoryId}/getroundres 响应的客户端视图）。
///
/// [schemaVersion] 预留版本字段；[extra] 保留顶层未知字段
/// （list/total 等包裹结构抓包定稿后在此可见，不丢数据）。
class CourseRoundSet {
  const CourseRoundSet({
    required this.courseId,
    required this.categoryId,
    this.schemaVersion = 1,
    required this.roundPool,
    this.extra = const {},
  });

  final String courseId;
  final String categoryId;
  final int schemaVersion;
  final List<TrainingRound> roundPool;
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
