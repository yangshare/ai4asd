import 'dart:async';

import 'package:audioplayers/audioplayers.dart';

import '../assets/game_asset_resolver.dart';
import '../config/game_settings.dart';
import '../lifecycle/game_scheduler.dart';
import 'game_audio.dart';

/// 底层播放后端：生产为 audioplayers，测试可注入 fake。
abstract class GameAudioBackend {
  void setCompletionCallback(String channel, void Function()? callback);

  Future<void> play(
    String channel,
    String assetKey, {
    required double volume,
    required double rate,
    Duration? position,
  });

  Future<Duration?> duration(String channel);
  Future<void> stop(String channel);
  Future<void> pause(String channel);
  Future<void> resume(String channel);
  Future<void> setPlaybackRate(String channel, double rate);
  Future<void> setVolume(String channel, double volume);
  Future<void> dispose();
}

/// 游戏三通道共用的 AudioContext：Android 不申请系统音频焦点
/// （默认的 AUDIOFOCUS_GAIN 会让 voice / sfx / reward 三个播放器互相抢焦点：
/// 新请求焦点的播放器会让另一个收到 AUDIOFOCUS_LOSS，被 audioplayers 直接
/// 暂停且不会恢复，表现为「答对了」语音/重复叫声/儿歌被音效打断或无声）。
AudioContext buildGameAudioContext() =>
    AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build();

class _AudioplayersBackend implements GameAudioBackend {
  _AudioplayersBackend() {
    for (final entry in _players.entries) {
      _subs[entry.key] = entry.value.onPlayerComplete.listen((_) {
        _callbacks[entry.key]?.call();
      });
    }
    final context = buildGameAudioContext();
    _contextReady = Future.wait([
      for (final player in _players.values) player.setAudioContext(context),
    ]).then((_) {}, onError: (_) {});
  }

  final Map<String, AudioPlayer> _players = {
    'voice': AudioPlayer(playerId: 'ai4asd_games_voice'),
    'sfx': AudioPlayer(playerId: 'ai4asd_games_sfx'),
    'reward': AudioPlayer(playerId: 'ai4asd_games_reward'),
  };
  final Map<String, StreamSubscription<void>> _subs = {};
  final Map<String, void Function()?> _callbacks = {};
  late final Future<void> _contextReady;

  @override
  void setCompletionCallback(String channel, void Function()? callback) {
    _callbacks[channel] = callback;
  }

  @override
  Future<void> play(
    String channel,
    String assetKey, {
    required double volume,
    required double rate,
    Duration? position,
  }) async {
    await _contextReady;
    final player = _players[channel]!;
    await player.setPlaybackRate(rate);
    if (channel == 'sfx') {
      await player.play(
        AssetSource(assetKey),
        volume: volume,
        mode: PlayerMode.lowLatency,
      );
    } else {
      await player.play(
        AssetSource(assetKey),
        volume: volume,
        position: position,
      );
    }
  }

  @override
  Future<Duration?> duration(String channel) async {
    await _contextReady;
    try {
      return await _players[channel]!.getDuration();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> stop(String channel) async {
    await _contextReady;
    try {
      await _players[channel]!.stop();
    } catch (_) {}
  }

  @override
  Future<void> pause(String channel) async {
    await _contextReady;
    try {
      await _players[channel]!.pause();
    } catch (_) {}
  }

  @override
  Future<void> resume(String channel) async {
    await _contextReady;
    try {
      await _players[channel]!.resume();
    } catch (_) {}
  }

  @override
  Future<void> setPlaybackRate(String channel, double rate) async {
    await _contextReady;
    try {
      await _players[channel]!.setPlaybackRate(rate);
    } catch (_) {}
  }

  @override
  Future<void> setVolume(String channel, double volume) async {
    await _contextReady;
    try {
      await _players[channel]!.setVolume(volume);
    } catch (_) {}
  }

  @override
  Future<void> dispose() async {
    await _contextReady;
    for (final sub in _subs.values) {
      await sub.cancel();
    }
    for (final player in _players.values) {
      try {
        await player.dispose();
      } catch (_) {}
    }
  }
}

class _VoiceItem {
  _VoiceItem(this.ref, {this.onStarted});

  final String ref;
  final void Function(Duration? duration)? onStarted;
  final Completer<void> done = Completer<void>();
}

class _Segment {
  _Segment(this.ref);

  final String ref;
  final Completer<void> done = Completer<void>();
  GameTimer? pauseTimer;
}

class AudioplayersGameAudio implements GameAudio {
  AudioplayersGameAudio({
    required this.resolver,
    required this.scheduler,
    GameSettings settings = const GameSettings(),
    GameAudioBackend? backend,
  })  : _voiceVolume = settings.voiceVolume.clamp(0, 100).toInt(),
        _sfxEnabled = settings.sfxEnabled,
        _backend = backend ?? _AudioplayersBackend() {
    _backend.setCompletionCallback('voice', _onVoiceChannelComplete);
  }

  final GameAssetResolver resolver;
  final GameScheduler scheduler;
  final GameAudioBackend _backend;

  int _voiceVolume;
  bool _sfxEnabled;
  bool _disposed = false;
  String? _lastVoiceRef;
  Duration? _lastVoiceDuration;
  String? _lastSfxRef;
  DateTime? _lastSfxAt;
  _VoiceItem? _currentVoice;
  final List<_VoiceItem> _voiceQueue = [];
  _Segment? _segment;

  @override
  String? get lastVoiceRef => _lastVoiceRef;

  @override
  Duration? get lastVoiceDuration => _lastVoiceDuration;

  @override
  Future<void> playVoice(
    String ref, {
    bool queue = true,
    bool interrupt = false,
    void Function(Duration? duration)? onStarted,
  }) async {
    if (_disposed) return;
    final item = _VoiceItem(ref, onStarted: onStarted);
    // queue: false 与 interrupt: true 均表示“立即播放并打断当前语音”：
    // 会重置 voice 通道（停止当前播放、完成被抢占的 Future/队列）。
    if (interrupt || !queue) {
      await _resetVoiceChannel();
      _currentVoice = item;
      unawaited(_startVoice(item));
      await item.done.future;
      return;
    }
    if (_currentVoice != null || _segment != null || _voiceQueue.isNotEmpty) {
      _voiceQueue.add(item);
      await item.done.future;
      return;
    }
    _currentVoice = item;
    unawaited(_startVoice(item));
    await item.done.future;
  }

  Future<void> _resetVoiceChannel() async {
    _cancelSegment();
    final current = _currentVoice;
    _currentVoice = null;
    final queued = List<_VoiceItem>.from(_voiceQueue);
    _voiceQueue.clear();
    if (current != null && !current.done.isCompleted) {
      current.done.complete();
    }
    for (final item in queued) {
      if (!item.done.isCompleted) item.done.complete();
    }
    try {
      await _backend.stop('voice');
    } catch (_) {}
  }

  Future<void> _startVoice(_VoiceItem item) async {
    _lastVoiceRef = item.ref;
    try {
      await _backend.play(
        'voice',
        resolver.assetKey(item.ref),
        volume: _voiceVolume / 100,
        rate: 1.0,
      );
      if (!identical(_currentVoice, item)) {
        if (!item.done.isCompleted) item.done.complete();
        return;
      }
      final d = await _backend.duration('voice');
      if (!identical(_currentVoice, item)) {
        if (!item.done.isCompleted) item.done.complete();
        return;
      }
      if (d != null && d > Duration.zero) _lastVoiceDuration = d;
      item.onStarted?.call(d);
    } catch (_) {
      resolver.reportMissing(item.ref);
      if (identical(_currentVoice, item)) {
        _finishCurrentVoice();
      } else if (!item.done.isCompleted) {
        item.done.complete();
      }
    }
  }

  void _finishCurrentVoice() {
    final item = _currentVoice;
    _currentVoice = null;
    if (item != null && !item.done.isCompleted) item.done.complete();
    _playNextVoice();
  }

  void _playNextVoice() {
    if (_disposed || _currentVoice != null || _segment != null) return;
    if (_voiceQueue.isEmpty) return;
    final next = _voiceQueue.removeAt(0);
    _currentVoice = next;
    unawaited(_startVoice(next));
  }

  void _onVoiceChannelComplete() {
    if (_segment != null) {
      _finishSegment();
      return;
    }
    _finishCurrentVoice();
  }

  void _cancelSegment() {
    final seg = _segment;
    _segment = null;
    seg?.pauseTimer?.cancel();
    if (seg != null && !seg.done.isCompleted) seg.done.complete();
  }

  void _finishSegment() {
    final seg = _segment;
    if (seg == null) return;
    _segment = null;
    seg.pauseTimer?.cancel();
    if (!seg.done.isCompleted) seg.done.complete();
    _playNextVoice();
  }

  Future<void> _pauseAndFinishSegment(_Segment seg) async {
    if (!identical(_segment, seg)) return;
    try {
      await _backend.pause('voice');
    } catch (_) {}
    if (!identical(_segment, seg)) return;
    _finishSegment();
  }

  @override
  Future<void> playVoiceSegment(
    String ref, {
    required int startMs,
    int? endMs,
    double playbackRate = 1.0,
  }) async {
    if (_disposed) return;
    await _resetVoiceChannel();
    final seg = _Segment(ref);
    _segment = seg;
    try {
      await _backend.setPlaybackRate('voice', playbackRate);
      await _backend.play(
        'voice',
        resolver.assetKey(ref),
        volume: _voiceVolume / 100,
        rate: playbackRate,
        position: Duration(milliseconds: startMs),
      );
      if (!identical(_segment, seg)) {
        await seg.done.future;
        return;
      }
      final d = await _backend.duration('voice');
      if (!identical(_segment, seg)) {
        await seg.done.future;
        return;
      }
      if (d != null && d > Duration.zero) _lastVoiceDuration = d;
      if (endMs != null) {
        final length = endMs - startMs;
        if (length <= 0) {
          _finishSegment();
        } else {
          final rate = playbackRate > 0 ? playbackRate : 1.0;
          final delayUs = (length * 1000 / rate).round();
          seg.pauseTimer =
              scheduler.schedule(Duration(microseconds: delayUs), () {
            if (!identical(_segment, seg)) return;
            unawaited(_pauseAndFinishSegment(seg));
          });
        }
      }
    } catch (_) {
      resolver.reportMissing(ref);
      if (identical(_segment, seg)) _finishSegment();
    }
    await seg.done.future;
  }

  @override
  Future<void> playSfx(String ref, {bool bypassDedupe = false}) async {
    if (_disposed || !_sfxEnabled) return;
    final now = scheduler.now();
    if (!bypassDedupe &&
        _lastSfxRef == ref &&
        _lastSfxAt != null &&
        now.difference(_lastSfxAt!) < const Duration(milliseconds: 300)) {
      return;
    }
    _lastSfxRef = ref;
    _lastSfxAt = now;
    try {
      await _backend.play(
        'sfx',
        resolver.assetKey(ref),
        volume: 1.0,
        rate: 1.0,
      );
    } catch (_) {
      resolver.reportMissing(ref);
    }
  }

  @override
  Future<void> playReward(String ref) async {
    if (_disposed) return;
    try {
      await _backend.play(
        'reward',
        resolver.assetKey(ref),
        volume: _voiceVolume / 100,
        rate: 1.0,
      );
    } catch (_) {
      resolver.reportMissing(ref);
    }
  }

  void _clearVoiceQueue() {
    _cancelSegment();
    final current = _currentVoice;
    _currentVoice = null;
    final queued = List<_VoiceItem>.from(_voiceQueue);
    _voiceQueue.clear();
    if (current != null && !current.done.isCompleted) {
      current.done.complete();
    }
    for (final item in queued) {
      if (!item.done.isCompleted) item.done.complete();
    }
    unawaited(_backend.stop('voice'));
  }

  @override
  void stopVoice() => _clearVoiceQueue();

  @override
  void stopAll() {
    _clearVoiceQueue();
    unawaited(_backend.stop('sfx'));
    unawaited(_backend.stop('reward'));
  }

  @override
  void replayLastVoice() {
    final ref = _lastVoiceRef;
    if (ref == null || ref.isEmpty) return;
    unawaited(playVoice(ref, queue: false, interrupt: true));
  }

  @override
  Future<void> replayLastSfx() async {
    final ref = _lastSfxRef;
    if (ref == null || ref.isEmpty) return;
    await playSfx(ref, bypassDedupe: true);
  }

  @override
  Future<void> pauseAll() async {
    for (final channel in const ['voice', 'sfx', 'reward']) {
      try {
        await _backend.pause(channel);
      } catch (_) {}
    }
  }

  @override
  Future<void> resumeAll() async {
    for (final channel in const ['voice', 'sfx', 'reward']) {
      try {
        await _backend.resume(channel);
      } catch (_) {}
    }
  }

  @override
  void setVoiceVolume(int volume) {
    if (_disposed) return;
    _voiceVolume = volume.clamp(0, 100).toInt();
    unawaited(_backend.setVolume('voice', _voiceVolume / 100));
    unawaited(_backend.setVolume('reward', _voiceVolume / 100));
  }

  @override
  void setSfxEnabled(bool enabled) {
    if (_disposed) return;
    _sfxEnabled = enabled;
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _cancelSegment();
    final current = _currentVoice;
    _currentVoice = null;
    if (current != null && !current.done.isCompleted) {
      current.done.complete();
    }
    for (final item in _voiceQueue) {
      if (!item.done.isCompleted) item.done.complete();
    }
    _voiceQueue.clear();
    await _backend.dispose();
  }
}
