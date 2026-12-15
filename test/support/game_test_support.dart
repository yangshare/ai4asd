import 'dart:async';
import 'dart:io';

import 'package:ai4asd/features/games/core/config/game_config_repository.dart';
import 'package:ai4asd/features/games/core/config/game_settings.dart';
import 'package:ai4asd/features/games/core/lifecycle/game_scheduler.dart';

/// 测试用手动调度器：advance 推进虚拟时钟并按到期顺序触发回调。
class ManualGameScheduler implements GameScheduler {
  ManualGameScheduler({DateTime? start})
      : _now = start ?? DateTime(2026, 12, 20, 15, 30, 21);

  DateTime _now;
  bool _paused = false;
  final List<_ManualEntry> _entries = [];

  @override
  DateTime now() => _now;

  @override
  GameTimer schedule(Duration delay, void Function() callback) {
    final entry = _ManualEntry(_now.add(delay), callback);
    _entries.add(entry);
    return entry;
  }

  void advance(Duration delta) {
    if (_paused) return;
    final target = _now.add(delta);
    var guard = 0;
    while (guard++ < 100000) {
      _entries.removeWhere((e) => !e.active);
      _ManualEntry? next;
      for (final e in _entries) {
        if (!e.due.isAfter(target) &&
            (next == null || e.due.isBefore(next.due))) {
          next = e;
        }
      }
      if (next == null) break;
      if (next.due.isAfter(_now)) _now = next.due;
      next.active = false;
      _entries.remove(next);
      next.callback();
    }
    if (target.isAfter(_now)) _now = target;
  }

  bool get isPaused => _paused;

  @override
  void pause() => _paused = true;

  @override
  void resume() => _paused = false;

  @override
  void dispose() {
    _entries.clear();
  }
}

class _ManualEntry implements GameTimer {
  _ManualEntry(this.due, this.callback);

  final DateTime due;
  final void Function() callback;
  bool active = true;

  @override
  bool get isActive => active;

  @override
  void cancel() => active = false;
}

Future<void> flush() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.microtask(() {});
  }
}

/// 从仓库磁盘读取 bundled 配置；可写覆盖层文件。
Future<GameConfig> loadShippedConfig(
  String gameId, {
  Directory? gamesDir,
  String? overrideText,
}) async {
  final dir = gamesDir ??
      Directory.systemTemp.createTempSync('ai4asd_cfg_test_');
  if (overrideText != null) {
    final cfgDir = Directory('${dir.path}${Platform.pathSeparator}config')
      ..createSync(recursive: true);
    File('${cfgDir.path}${Platform.pathSeparator}$gameId.json')
        .writeAsStringSync(overrideText);
  }
  final repo = GameConfigRepository(
    gamesDir: dir,
    assetLoader: (key) async => File(key).readAsStringSync(),
  );
  return repo.load(gameId);
}
