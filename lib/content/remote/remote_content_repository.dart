import 'package:dio/dio.dart';

import '../../core/net/dio_factory.dart';
import '../content_repository.dart';
import '../models/course_models.dart';
import '../models/course_round_set.dart';
import '../models/training_round.dart';

/// 远端内容仓库：getroundres 风格 API（对应原版三个数据端点）。
///
/// 【唯一抓包适配点】原版 getroundres 顶层包裹（list/total）与
/// questionInfos 内层结构未还原（情报 05 不确定项#4），需要抓一次真实
/// 响应定稿。所有响应适配收敛到 [adaptRoundResponse] / [adaptCatalogResponse]
/// 两个私有方法——定稿时只改这两个方法，模型与上层零改动。
class RemoteContentRepository implements ContentRepository {
  RemoteContentRepository({
    required String baseUrl,
    this.logRequests = false,
  }) : _dio = DioFactory.create(baseUrl: baseUrl, logRequests: logRequests);

  final Dio _dio;
  final bool logRequests;

  @override
  Future<CatalogBundle> loadCatalog() async {
    // ≙ /gettypes：7 分类课程清单。
    final res = await _dio.get<dynamic>('/gettypes');
    return adaptCatalogResponse(res.data);
  }

  @override
  Future<CourseRoundSet> loadCourse(String courseId) async {
    // ≙ {categoryId}/getroundres：categoryId 由课程注册表提供，
    // 禁止从 courseId 前缀推断（分类页号 ≠ 课号前缀）。
    final catalog = await loadCatalog();
    final course = catalog.courseById(courseId);
    if (course == null) {
      throw StateError('课程注册表中不存在 courseId=$courseId');
    }
    final res = await _dio.get<dynamic>('/${course.categoryId}/getroundres');
    final rounds = adaptRoundResponse(res.data);
    return CourseRoundSet(
      courseId: courseId,
      categoryId: course.categoryId,
      roundPool: rounds,
      extra: {'source': 'remote'},
    );
  }

  @override
  Future<SceneResource?> loadScene(String categoryId, String courseId) async {
    // ≙ {categoryId}/getsceneres：仅 202/603/605/701~717 等重情景场景。
    try {
      final res = await _dio.get<dynamic>('/$categoryId/getsceneres');
      return SceneResource(
        extra: res.data is Map<String, dynamic>
            ? res.data as Map<String, dynamic>
            : const {},
      );
    } on DioException {
      return null; // 场景级资源可选，缺失不阻塞训练。
    }
  }

  // ---- 抓包适配点（getroundres 结构定稿时只改这里）----

  List<TrainingRound> adaptRoundResponse(dynamic data) {
    // 当前按「直接返回回合数组」假设适配；真实结构定稿后在此补包裹拆包：
    //   data['list'] / data['total'] / questionInfos 内层字段映射。
    if (data is List) {
      return data
          .whereType<Map<String, dynamic>>()
          .map(TrainingRound.fromJson)
          .toList();
    }
    if (data is Map<String, dynamic>) {
      final list = data['list'] ?? data['rounds'] ?? data['questionInfos'];
      if (list is List) {
        return list
            .whereType<Map<String, dynamic>>()
            .map(TrainingRound.fromJson)
            .toList();
      }
    }
    throw FormatException('getroundres 响应结构无法解析（抓包后适配 adaptRoundResponse）');
  }

  CatalogBundle adaptCatalogResponse(dynamic data) {
    if (data is Map<String, dynamic>) {
      return CatalogBundle.fromJson(data);
    }
    throw FormatException('gettypes 响应结构无法解析（抓包后适配 adaptCatalogResponse）');
  }
}
