import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;

/// 可取消的定时句柄。
abstract class GameTimer {
  void cancel();
  bool get isActive;
}

/// 游戏模块统一调度器：延时 + 游戏时钟（暂停时时钟与计时一起冻结）。
abstract class GameScheduler {
  DateTime now();
  GameTimer schedule(Duration delay, void Function() callback);
  void pause();
  void resume();
  bool get isPaused;
  void dispose();
}

/// 生产实现：基于 Timer；pause 时取消全部定时器，resume 按剩余时间重排。
class TimerGameScheduler implements GameScheduler {
  TimerGameScheduler({DateTime Function()? now}) : _realNow = now ?? DateTime.now;

  final DateTime Function() _realNow;
  final List<_TimerEntry> _entries = [];
  Duration _frozen = Duration.zero;
  DateTime? _pausedReal;
  bool _disposed = false;

  @override
  DateTime now() {
    final current = _pausedReal ?? _realNow();
    return current.subtract(_frozen);
  }

  @override
  bool get isPaused => _pausedReal != null;

  /// 仅测试使用：当前仍登记的定时器数量。
  @visibleForTesting
  int get pendingTimerCount => _entries.length;

  @override
  GameTimer schedule(Duration delay, void Function() callback) {
    final entry = _TimerEntry(
      now().add(delay),
      callback,
      (e) => _entries.remove(e),
    );
    if (_disposed) {
      entry.active = false;
      return entry;
    }
    _entries.add(entry);
    if (_pausedReal == null) _arm(entry);
    return entry;
  }

  void _arm(_TimerEntry entry) {
    if (entry.timer != null) return;
    final remaining = entry.due.difference(now());
    entry.timer = Timer(
      remaining <= Duration.zero ? Duration.zero : remaining,
      () => _fire(entry),
    );
  }

  void _fire(_TimerEntry entry) {
    entry.timer = null;
    if (_disposed || !entry.active || _pausedReal != null) return;
    entry.active = false;
    _entries.remove(entry);
    entry.callback();
  }

  @override
  void pause() {
    if (_pausedReal != null || _disposed) return;
    _pausedReal = _realNow();
    for (final entry in _entries) {
      entry.timer?.cancel();
      entry.timer = null;
    }
  }

  @override
  void resume() {
    final pausedReal = _pausedReal;
    if (pausedReal == null || _disposed) return;
    _frozen = _frozen + _realNow().difference(pausedReal);
    _pausedReal = null;
    for (final entry in _entries) {
      if (entry.active) _arm(entry);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final entry in _entries) {
      entry.timer?.cancel();
      entry.active = false;
    }
    _entries.clear();
  }
}

class _TimerEntry implements GameTimer {
  _TimerEntry(this.due, this.callback, this._remove);

  final DateTime due;
  final void Function() callback;
  final void Function(_TimerEntry entry) _remove;
  Timer? timer;
  bool active = true;

  @override
  bool get isActive => active;

  @override
  void cancel() {
    if (!active) return;
    active = false;
    timer?.cancel();
    timer = null;
    _remove(this);
  }
}
