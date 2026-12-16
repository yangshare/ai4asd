import 'dart:convert';
import 'dart:io';

import 'game_progress.dart';

/// 读写 `gamesDir/progress.json`；损坏/字段缺失回退默认并回调 onError。
class GameProgressStore {
  GameProgressStore({required this.gamesDir, this.onError});

  final Directory gamesDir;
  final void Function(String message)? onError;

  File get _file => File(
        '${gamesDir.path}${Platform.pathSeparator}progress.json',
      );

  Map<String, GameProgress> _readAll() {
    if (!_file.existsSync()) return {};
    try {
      final raw = _file.readAsStringSync().trim();
      if (raw.isEmpty) return {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('progress.json 根节点不是对象');
      }
      final result = <String, GameProgress>{};
      decoded.forEach((key, value) {
        if (value is Map<String, dynamic>) {
          final progress = GameProgress.fromJson(value);
          if (progress.levelId.isNotEmpty) result[key] = progress;
        }
      });
      return result;
    } catch (e) {
      onError?.call('progress.json 损坏或不可读，回退默认: $e');
      return {};
    }
  }

  Future<GameProgress> load(
    String gameId, {
    required String defaultLevelId,
  }) async {
    final all = _readAll();
    final progress = all[gameId];
    if (progress == null || progress.levelId.isEmpty) {
      return GameProgress(levelId: defaultLevelId);
    }
    return progress;
  }

  Future<void> save(String gameId, GameProgress progress) async {
    try {
      gamesDir.createSync(recursive: true);
      final all = _readAll();
      all[gameId] = progress;
      final map = <String, dynamic>{
        for (final entry in all.entries) entry.key: entry.value.toJson(),
      };
      final text = jsonEncode(map);
      final tmp = File('${_file.path}.tmp');
      try {
        tmp.writeAsStringSync(text, flush: true);
        if (_file.existsSync()) _file.deleteSync();
        tmp.renameSync(_file.path);
      } catch (_) {
        _file.writeAsStringSync(text, flush: true);
      }
    } catch (e) {
      onError?.call('写入 progress.json 失败: $e');
    }
  }
}
