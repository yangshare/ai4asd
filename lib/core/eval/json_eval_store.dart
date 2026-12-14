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
  JsonEvalStore({required this.file, String Function(File file)? readRaw})
    : _readRaw = readRaw ?? _defaultReadRaw;

  final File file;

  /// 原始读取函数；测试可注入以模拟瞬时 I/O 错误。
  final String Function(File file) _readRaw;

  static String _defaultReadRaw(File file) => file.readAsStringSync();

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

  /// 读取全部结果；**解析失败**才重命名 .bad + 返回空列表。
  ///
  /// I/O 错误（文件被占用、权限问题等）必须向上抛：若当成损坏隔离，
  /// `append` 会基于空历史覆写主文件，把全部评估历史静默清空。
  ///
  /// 返回的列表必须是可增长的：append 会在其结果上直接 `add`。
  List<EvalResult> _read() {
    final raw = _readRaw(file);
    if (raw.trim().isEmpty) return <EvalResult>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) throw const FormatException('评估文件不是数组');
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(EvalResult.fromJson)
          .toList();
    } on FormatException {
      _quarantine();
      return <EvalResult>[];
    } on TypeError {
      // JSON 合法但字段类型不对：同样视为损坏数据。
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
