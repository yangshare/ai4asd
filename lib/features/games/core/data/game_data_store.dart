import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'game_event.dart';

/// 事件落盘：`gamesDir/events/YYYY-MM-DD.json`（数组追加）+ 错误日志。
///
/// 所有 I/O 异常被捕获并写 `game_error.log`，不向上抛、不阻塞游戏流程。
class GameDataStore {
  GameDataStore({
    required this.gamesDir,
    this.onError,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final Directory gamesDir;
  final void Function(String message)? onError;
  final DateTime Function() _now;

  Directory get _eventsDir =>
      Directory('${gamesDir.path}${Platform.pathSeparator}events');

  File _dayFile(String day) => File(
        '${_eventsDir.path}${Platform.pathSeparator}$day.json',
      );

  Future<void> appendEvent(GameEvent event) async {
    final day = event.ts.length >= 10
        ? event.ts.substring(0, 10)
        : _dayString(_now());
    final file = _dayFile(day);
    try {
      _eventsDir.createSync(recursive: true);
      List<dynamic> list = [];
      if (file.existsSync()) {
        final raw = file.readAsStringSync().trim();
        if (raw.isNotEmpty) {
          try {
            final decoded = jsonDecode(raw);
            if (decoded is List) {
              list = List<dynamic>.from(decoded);
            } else {
              logError('事件文件 $day.json 不是数组，已重置为单条新记录');
            }
          } catch (e) {
            logError('事件文件 $day.json 解析失败，已重置为单条新记录: $e');
          }
        }
      }
      list.add(event.toJson());
      final text = jsonEncode(list);
      final tmp = File('${file.path}.tmp');
      try {
        tmp.writeAsStringSync(text, flush: true);
        if (file.existsSync()) file.deleteSync();
        tmp.renameSync(file.path);
      } catch (e) {
        logError('事件原子写入失败，改为直接覆盖写: $e');
        file.writeAsStringSync(text, flush: true);
      }
    } catch (e) {
      logError(
        '写入事件失败(${event.game}/${event.level}/trial ${event.trial}): $e',
      );
    }
  }

  Future<List<GameEvent>> loadEvents(String day) async {
    final file = _dayFile(day);
    if (!file.existsSync()) return const [];
    try {
      final raw = file.readAsStringSync().trim();
      if (raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(GameEvent.fromJson)
          .toList();
    } catch (e) {
      logError('读取事件文件 $day.json 失败: $e');
      return const [];
    }
  }

  void logError(String message) {
    onError?.call(message);
    debugPrint('游戏模块错误: $message');
    try {
      gamesDir.createSync(recursive: true);
      final log = File(
        '${gamesDir.path}${Platform.pathSeparator}game_error.log',
      );
      log.writeAsStringSync(
        '${formatGameTimestamp(_now())} $message\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {
      // 日志写失败不影响游戏。
    }
  }

  String _dayString(DateTime time) =>
      '${time.year.toString().padLeft(4, '0')}-'
      '${time.month.toString().padLeft(2, '0')}-'
      '${time.day.toString().padLeft(2, '0')}';
}
