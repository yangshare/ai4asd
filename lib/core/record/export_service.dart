import 'dart:io';

import '../eval/eval_store.dart';
import '../plan/day_utils.dart';
import 'export_builder.dart';
import 'file_sharer.dart';
import 'record_store.dart';

/// 导出空内容时抛出（调用方据此显示「还没有可导出的内容」）；
/// 写文件/分享失败原样抛出原始异常。
class ExportException implements Exception {
  const ExportException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 一键导出（规格 §7）：记录 + 评估历史 → 临时 JSON → 系统分享。
class ExportService {
  ExportService({
    required this.recordStore,
    required this.evalStore,
    required this.fileSharer,
    required this.tempDir,
    required this.now,
  });

  final RecordStore recordStore;
  final EvalStore evalStore;
  final FileSharer fileSharer;
  final Future<Directory> Function() tempDir;
  final DateTime Function() now;

  /// 导出全部记录（不限 90 天）与全部评估历史。
  ///
  /// 分享成功后保留临时文件：系统分享可能异步读取，提前删除会让接收方
  /// 拿到空文件。写入或分享失败则删除已写文件并原样抛出。
  Future<void> exportAll() async {
    final records = await recordStore.loadAll();
    final evaluations = await evalStore.loadAll();
    if (records.isEmpty && evaluations.isEmpty) {
      throw const ExportException('还没有可导出的内容');
    }

    final timestamp = now();
    final json = buildExportJson(
      records: records,
      evaluations: evaluations,
      exportedAt: timestamp.toIso8601String(),
    );

    final dir = await tempDir();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    // 首次用规格文件名；同日重复导出追加序号，避免覆盖仍被系统分享
    // 异步读取的上一次文件。
    final baseName = 'ai4asd-export-${dayString(timestamp)}';
    var file = File('${dir.path}${Platform.pathSeparator}$baseName.json');
    var suffix = 1;
    while (await file.exists()) {
      file = File(
        '${dir.path}${Platform.pathSeparator}$baseName-${suffix++}.json',
      );
    }
    try {
      await file.writeAsString(json, flush: true);
      await fileSharer.shareFile(file.path, subject: 'ai4asd 训练记录');
    } catch (_) {
      // 失败不弹分享面板：清掉半成品，把原始错误抛回调用方。
      if (await file.exists()) {
        try {
          await file.delete();
        } catch (_) {
          // 清理失败不掩盖原始错误。
        }
      }
      rethrow;
    }
  }
}
