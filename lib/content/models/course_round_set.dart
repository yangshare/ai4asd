import 'training_round.dart';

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
