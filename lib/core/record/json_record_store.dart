import 'dart:convert';
import 'dart:io';

import 'practice_event.dart';
import 'record_store.dart';

/// 按天 JSON 文件实现：`<root>/YYYY-MM-DD.json`，内容为事件数组。
///
/// 损坏兜底（规格 §10.3）：单日文件解析失败 → 重命名 `.bad` 保留现场、
/// 跳过该日，其余日期照常加载。
class JsonRecordStore implements RecordStore {
  JsonRecordStore({required this.root});

  final Directory root;

  static final RegExp _dayFile = RegExp(r'^(\d{4}-\d{2}-\d{2})\.json$');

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
  Future<void> append(PracticeEvent event) async {
    root.createSync(recursive: true);
    final file = File(
      '${root.path}${Platform.pathSeparator}${event.day}.json',
    );
    final existing = file.existsSync() ? _readDay(file) : <PracticeEvent>[];
    existing.add(event);
    await file.writeAsString(
      jsonEncode(existing.map((e) => e.toJson()).toList()),
    );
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
