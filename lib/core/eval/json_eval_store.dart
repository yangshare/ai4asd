import 'dart:convert';
import 'dart:io';

import 'eval_models.dart';
import 'eval_store.dart';

/// 评估历史单文件 JSON 实现：`<documents>/evals.json`，内容为结果数组。
///
/// 损坏兜底（规格 §10.3）：解析失败 → 重命名 `.bad` 保留现场、按空历史启动。
/// 空白文件（写入被中断后的残留）按空历史处理，不隔离。
///
/// 写入安全：追加走「临时文件 + 原子改名」并串行排队——写到一半被杀不会
/// 留下截断的评估文件，并发追加也不会因「读全文→覆写」交错而丢结果。
class JsonEvalStore implements EvalStore {
  JsonEvalStore({required this.file});

  final File file;

  /// 追加队列尾：后一条追加等前一条写完再读改写，避免 last-writer-wins。
  Future<void> _tail = Future<void>.value();

  @override
  Future<List<EvalResult>> loadAll() async {
    if (!file.existsSync()) return const [];
    final results = _read();
    results.sort((a, b) => a.ts.compareTo(b.ts));
    return results;
  }

  @override
  Future<void> append(EvalResult result) {
    final next = _tail.then((_) => _appendNow(result));
    // 单次失败不毒化队列（错误仍抛给本次调用方）。
    _tail = next.catchError((Object _) {});
    return next;
  }

  Future<void> _appendNow(EvalResult result) async {
    file.parent.createSync(recursive: true);
    final existing = file.existsSync() ? _read() : <EvalResult>[];
    existing.add(result);
    final json = jsonEncode(existing.map((e) => e.toJson()).toList());
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(json, flush: true);
    await tmp.rename(file.path);
  }

  /// 读取全部结果；损坏 → 重命名 .bad + 返回空列表。
  ///
  /// 返回的列表必须是可增长的：append 会在其结果上直接 `add`。
  List<EvalResult> _read() {
    try {
      final raw = file.readAsStringSync();
      if (raw.trim().isEmpty) return <EvalResult>[];
      final decoded = jsonDecode(raw);
      if (decoded is! List) throw const FormatException('评估文件不是数组');
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(EvalResult.fromJson)
          .toList();
    } catch (_) {
      _quarantine();
      return <EvalResult>[];
    }
  }

  void _quarantine() {
    try {
      final bad = File('${file.path}.bad');
      if (bad.existsSync()) bad.deleteSync();
      file.renameSync(bad.path);
    } catch (_) {
      // 隔离失败不阻塞加载。
    }
  }
}
