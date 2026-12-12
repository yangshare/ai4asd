import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'practice_event.dart';

/// 记录仓库（规格 §9.2）：按天 JSON 文件实现；换 SQLite 只改实现，接口不动。
abstract class RecordStore {
  /// 读取 [fromDay, toDay] 闭区间内的全部记录（按天文件逐个读取）。
  Future<List<PracticeEvent>> loadRange({
    required String fromDay,
    required String toDay,
  });

  /// 追加一条记录：写入 [PracticeEvent.day] 对应的当天文件。
  Future<void> append(PracticeEvent event);
}

/// main() 注入（与 ContentRepository 同风格）。
final recordStoreProvider = Provider<RecordStore>((ref) {
  throw UnimplementedError('请在 main() 中 override recordStoreProvider');
});
