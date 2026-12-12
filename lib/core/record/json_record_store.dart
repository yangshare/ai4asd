import 'dart:convert';
import 'dart:io';

import 'practice_event.dart';
import 'record_store.dart';

/// 按天 JSON 文件实现：`<root>/YYYY-MM-DD.json`，内容为事件数组。
///
/// 损坏兜底（规格 §10.3）：单日文件解析失败 → 重命名 `.bad` 保留现场、
/// 跳过该日，其余日期照常加载。
///
/// 写入安全：追加走「临时文件 + 原子改名」并串行排队——写到一半被杀不会
/// 留下截断的当日文件（截断文件下次会被隔离，当日记录整体掉出聚合），
/// 并发追加也不会因「读全文→覆写」交错而丢事件。
class JsonRecordStore implements RecordStore {
  JsonRecordStore({required this.root});

  final Directory root;

  static final RegExp _dayFile = RegExp(r'^(\d{4}-\d{2}-\d{2})\.json$');

  /// 追加队列尾：后一条追加等前一条写完再读改写，避免 last-writer-wins。
  Future<void> _tail = Future<void>.value();

  @override
  Future<List<PracticeEvent>> loadRange({
    required String fromDay,
    required String toDay,
  }) async {
    if (!root.existsSync()) return const [];
    final result = <PracticeEvent>[];
    final files = root
        .listSync()
        .whereType<File>()
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final file in files) {
      final name = file.uri.pathSegments.last;
      final match = _dayFile.firstMatch(name);
      if (match == null) continue;
      final day = match.group(1)!;
      if (day.compareTo(fromDay) < 0 || day.compareTo(toDay) > 0) continue;
      result.addAll(_readDay(file));
    }
    return result;
  }

  @override
  Future<void> append(PracticeEvent event) {
    final next = _tail.then((_) => _appendNow(event));
    // 单次失败不毒化队列（错误仍抛给本次调用方）。
    _tail = next.catchError((Object _) {});
    return next;
  }

  Future<void> _appendNow(PracticeEvent event) async {
    root.createSync(recursive: true);
    final file = File(
      '${root.path}${Platform.pathSeparator}${event.day}.json',
    );
    final existing = file.existsSync() ? _readDay(file) : <PracticeEvent>[];
    existing.add(event);
    final json = jsonEncode(existing.map((e) => e.toJson()).toList());
    // 临时文件不匹配 _dayFile 正则，中途残留不会被 loadRange 读到。
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(json, flush: true);
    await tmp.rename(file.path);
  }

  /// 删除某天记录（今日计划重置用）：文件不存在视为成功。
  ///
  /// 特意**不**排进 append 串行队列：一条同日 append 若在删除之后才落盘，
  /// 会把当天文件写回来。当前唯一调用方（今日计划重置）不会撞上——重置入口
  /// 只出现在今日计划页，那条路上没有 append 在飞。
  @override
  Future<void> deleteDay(String day) async {
    final file = File('${root.path}${Platform.pathSeparator}$day.json');
    if (file.existsSync()) file.deleteSync();
  }

  /// 读取单日文件；损坏 → 重命名 .bad + 返回空列表。
  ///
  /// 返回的列表必须是可增长的：append 会在其结果上直接 `add`。
  List<PracticeEvent> _readDay(File file) {
    try {
      final raw = file.readAsStringSync();
      if (raw.trim().isEmpty) return <PracticeEvent>[];
      final decoded = jsonDecode(raw);
      if (decoded is! List) throw const FormatException('记录文件不是数组');
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(PracticeEvent.fromJson)
          .toList();
    } catch (_) {
      _quarantine(file);
      return <PracticeEvent>[];
    }
  }

  void _quarantine(File file) {
    try {
      final bad = File('${file.path}.bad');
      if (bad.existsSync()) bad.deleteSync();
      file.renameSync(bad.path);
    } catch (_) {
      // 隔离失败不阻塞加载。
    }
  }
}
