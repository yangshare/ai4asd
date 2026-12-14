import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'practice_event.dart';

/// 记录仓库（规格 §9.2）：按天 JSON 文件实现；换 SQLite 只改实现，接口不动。
abstract class RecordStore {
  /// 读取 [fromDay, toDay] 闭区间内的全部记录（按天文件逐个读取）。
  Future<List<PracticeEvent>> loadRange({
    required String fromDay,
    required String toDay,
  });

  /// 读取全部记录（进步页全量聚合用）。
  ///
  /// 默认实现覆盖全部合法日期（`YYYY-MM-DD`）；实现可覆写以走更快的路径。
  Future<List<PracticeEvent>> loadAll() =>
      loadRange(fromDay: '0000-01-01', toDay: '9999-12-31');

  /// 追加一条记录：写入 [PracticeEvent.day] 对应的当天文件。
  Future<void> append(PracticeEvent event);

  /// 删除某天的记录（重置今日计划用）：当天文件不存在视为成功。
  ///
  /// 主动丢弃，**不走** `.bad` 隔离——隔离是给损坏文件保留现场的；
  /// `.bad` 文件本就不参与 loadRange，重置不动它们。
  Future<void> deleteDay(String day);
}

/// main() 注入（与 ContentRepository 同风格）。
final recordStoreProvider = Provider<RecordStore>((ref) {
  throw UnimplementedError('请在 main() 中 override recordStoreProvider');
});
