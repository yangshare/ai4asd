import 'dart:convert';

import '../eval/eval_models.dart';
import 'practice_event.dart';

/// 记录导出（规格 §7）：合并训练记录与评估历史为单个 JSON 字符串。
///
/// 纯函数：不读写文件，也不改变调用方传入列表的顺序。
/// 记录与评估均按 `ts` 升序；顶层字段顺序固定为
/// `app / version / exportedAt / records / evaluations`。
String buildExportJson({
  required List<PracticeEvent> records,
  required List<EvalResult> evaluations,
  required String exportedAt,
}) {
  final sortedRecords = [...records]..sort((a, b) => a.ts.compareTo(b.ts));
  final sortedEvaluations = [...evaluations]
    ..sort((a, b) => a.ts.compareTo(b.ts));
  return jsonEncode({
    'app': 'ai4asd',
    'version': 1,
    'exportedAt': exportedAt,
    'records': [for (final record in sortedRecords) record.toJson()],
    'evaluations': [
      for (final evaluation in sortedEvaluations) evaluation.toJson(),
    ],
  });
}
