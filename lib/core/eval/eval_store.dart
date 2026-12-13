import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'eval_models.dart';

/// 评估历史仓库（规格 §5.3）：本地 JSON 文件实现；换存储只改实现，接口不动。
abstract class EvalStore {
  /// 读取全部评估结果，按 [EvalResult.ts] 升序。
  Future<List<EvalResult>> loadAll();

  /// 追加一次评估结果。
  Future<void> append(EvalResult result);
}

/// main() 注入（与 RecordStore 同风格）。
final evalStoreProvider = Provider<EvalStore>((ref) {
  throw UnimplementedError('请在 main() 中 override evalStoreProvider');
});
