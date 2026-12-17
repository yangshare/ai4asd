import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/audio/game_audio.dart';
import '../core/config/g3_config.dart';
import '../core/config/game_settings.dart';
import '../core/data/game_data_store.dart';
import '../core/data/game_event.dart';
import '../core/data/game_progress.dart';
import '../core/data/game_progress_store.dart';
import '../core/lifecycle/demo_narration.dart';
import '../core/lifecycle/game_scheduler.dart';

enum G3State { idle, waitTurn, spawning, stable, popping }

/// g3 设计坐标布局。
class G3Layout {
  static const double motionCenterX = 960;
  static const double bubbleSize = 320;
  static const double bubbleRadius = 160;
  static const double hitRadius = 184; // 160 × 1.15
  static const double spawnCenterY = 1200;
  static const double stableCenterY = 1120; // 顶部边缘越过 80% 线 y=960
  static const double minCenterY = 240; // 顶部留 80 边距（中心 = 80 + 160）
  static const Rect pauseHotspot = Rect.fromLTWH(0, 1080, 240, 120);

  /// 底部计数条（左缘固定 320、距底 36、高 72）。
  static const double countBarLeft = 320;
  static const double countBarRight = 320;
  static const double countBarBottom = 36;
  static const double countBarHeight = 72;

  /// 场景内年糕：放在暂停热区上方、计数条左侧，不遮挡进度格。
  static const double huihuiSize = 230;
  static const Rect huihuiRect = Rect.fromLTWH(50, 840, huihuiSize, huihuiSize);

  /// Demo 幽灵手指图标边长。
  static const double ghostSize = 130;

  /// `Icons.touch_app` 指尖圆环中心在图标框内的相对位置（实测 140px 下为
  /// (66.5, 43.5)）：手指必须按指尖对齐泡泡中心，否则孩子会照着去点空白处。
  static const Offset ghostFingertipRatio = Offset(0.475, 0.311);
}

/// g3 泡泡轮流站：T3b 等待轮 → T1 出泡 → T2 有效戳 / T3 无效戳 → 下一回合。
/// 一轮固定 bubblesPerRound 个泡泡。
class G3Controller extends ChangeNotifier {
  G3Controller({
    required this.config,
    required this.level,
    required this.initialProgress,
    required this.scheduler,
    required this.audio,
    required this.dataStore,
    required this.progressStore,
    required this.settings,
    required this.onRoundFinished,
    math.Random? random,
  }) : random = random ?? math.Random();

  final G3Config config;
  final G3LevelConfig level;
  final GameProgress initialProgress;
  final GameScheduler scheduler;
  final GameAudio audio;
  final GameDataStore dataStore;
  final GameProgressStore progressStore;
  final GameSettings settings;
  final VoidCallback onRoundFinished;
  final math.Random random;

  static const int _tickMs = 50;

  G3State _state = G3State.idle;
  int _count = 0;
  int _playerIndex = 0;
  int _bubbleAgeMs = 0;
  Offset? _bubbleCenter;
  Offset? _popPosition;
  bool _bubbleStable = false;
  DateTime? _stableAt;
  int _lastNoteIndex = -1;
  int _wobbleToken = 0;
  bool _paused = false;
  bool _disposed = false;
  int _generation = 0;
  GameTimer? _tickTimer;
  GameTimer? _popTimer;
  final List<GameEvent> _roundEvents = [];
  final List<GameTimer> _demoTimers = [];
  bool _demoActive = false;
  bool _demoGhost = false;
  bool _demoPopped = false;
  int _demoGeneration = 0;
  Offset _demoBubble = const Offset(G3Layout.motionCenterX, 680);

  G3State get state => _state;
  int get count => _count;
  int get playerIndex => _playerIndex;
  Offset? get bubbleCenter => _bubbleCenter;
  Offset? get popPosition => _popPosition;
  bool get bubbleStable => _bubbleStable;
  int get wobbleToken => _wobbleToken;
  bool get paused => _paused;
  bool get demoActive => _demoActive;
  bool get demoGhost => _demoGhost;
  bool get demoPopped => _demoPopped;
  Offset get demoBubble => _demoBubble;
  double get bubbleOpacity {
    if (_state != G3State.spawning) return 1;
    return (_bubbleAgeMs / 200).clamp(0.0, 1.0).toDouble();
  }

  List<G3Player> get activePlayers {
    final players = config.avatars.players;
    if (players.isEmpty) return const [];
    final count = level.avatars.clamp(1, players.length).toInt();
    return players.take(count).toList();
  }

  G3Player? get currentPlayer {
    final players = activePlayers;
    if (players.isEmpty) return null;
    return players[_playerIndex % players.length];
  }

  void startTrial() {
    _count = 0;
    _playerIndex = 0;
    _roundEvents.clear();
    _startTurn();
  }

  void _startTurn() {
    _generation++;
    final generation = _generation;
    _bubbleCenter = null;
    _popPosition = null;
    _bubbleStable = false;
    _stableAt = null;
    _bubbleAgeMs = 0;
    _tickTimer?.cancel();
    _tickTimer = null;
    if (level.waitTurn > 0) {
      _state = G3State.waitTurn;
      notifyListeners();
      _playWaitSong(generation);
    } else {
      _spawnBubble(generation);
    }
  }

  void _playWaitSong(int generation) {
    final started = scheduler.now();
    var done = false;
    GameTimer? fallbackTimer;
    void proceed() {
      if (done || _disposed || generation != _generation) return;
      done = true;
      fallbackTimer?.cancel();
      _spawnBubble(generation);
    }

    fallbackTimer = scheduler.schedule(
      Duration(seconds: config.waitSongSeconds),
      proceed,
    );
    unawaited(
      audio.playVoice(config.waitSongVoice, queue: false, interrupt: true).then((_) {
        if (done || _disposed || generation != _generation) return;
        final elapsed = scheduler.now().difference(started);
        if (elapsed < const Duration(milliseconds: 50)) {
          // 立即完成视为资源缺失：保持兜底计时到固定时长。
          return;
        }
        proceed();
      }),
    );
  }

  void _spawnBubble(int generation) {
    _state = G3State.spawning;
    _bubbleStable = false;
    _stableAt = null;
    _bubbleAgeMs = 0;
    _bubbleCenter =
        const Offset(G3Layout.motionCenterX, G3Layout.spawnCenterY);
    notifyListeners();
    final player = currentPlayer;
    final voice = player?.turnVoice;
    if (voice != null && voice.isNotEmpty) {
      unawaited(audio.playVoice(voice, queue: false, interrupt: true));
    }
    _startTicks(generation);
  }

  void _startTicks(int generation) {
    _tickTimer?.cancel();
    _tickTimer = scheduler.schedule(const Duration(milliseconds: _tickMs), () {
      if (_disposed || generation != _generation) return;
      if (_state != G3State.spawning && _state != G3State.stable) return;
      _bubbleAgeMs += _tickMs;
      _updateBubble();
      notifyListeners();
      _startTicks(generation);
    });
  }

  void _updateBubble() {
    final age = _bubbleAgeMs / 1000.0;
    final x = G3Layout.motionCenterX +
        level.sway * math.sin(2 * math.pi * age / 2.0);
    final rising = G3Layout.spawnCenterY - level.speed * age;
    final double y;
    if (rising > G3Layout.minCenterY) {
      y = rising;
    } else {
      y = G3Layout.minCenterY + 12 * math.sin(2 * math.pi * age / 1.6);
    }
    _bubbleCenter = Offset(x, y);
    if (!_bubbleStable && y <= G3Layout.stableCenterY) {
      _bubbleStable = true;
      _stableAt = scheduler.now();
      _state = G3State.stable;
    }
  }

  void tapAt(Offset point) {
    if (_paused || _disposed) return;
    final center = _bubbleCenter;
    if (center == null) return;
    // 浮点误差容差：设计坐标恰好位于 184 半径边界时仍命中。
    if ((point - center).distance > G3Layout.hitRadius + 1e-6) return;
    if (_state == G3State.stable && _bubbleStable) {
      _popBubble();
    } else if (_state == G3State.spawning || _state == G3State.popping) {
      _wobbleToken++;
      notifyListeners();
    }
  }

  int _pickNoteIndex() {
    final length = config.noteSfx.length;
    if (length <= 1) return 0;
    var index = random.nextInt(length);
    if (index == _lastNoteIndex) {
      index = (index + 1) % length;
    }
    return index;
  }

  void _popBubble() {
    final generation = _generation;
    _tickTimer?.cancel();
    _tickTimer = null;
    _state = G3State.popping;
    _popPosition = _bubbleCenter;
    _count++;
    final now = scheduler.now();
    final noteIndex = _pickNoteIndex();
    _lastNoteIndex = noteIndex;
    if (config.noteSfx.isNotEmpty) {
      unawaited(audio.playSfx(config.noteSfx[noteIndex]));
    }
    final duration = _stableAt == null
        ? 0
        : now.difference(_stableAt!).inMilliseconds;
    final event = GameEvent(
      ts: formatGameTimestamp(now),
      game: 'g3',
      level: level.id,
      trial: _count,
      stimulus: 'bubble',
      result: GameResult.independent,
      prompt: 0,
      vocal: false,
      vocalNote: '',
      durationMs: duration < 0 ? 0 : duration,
      giver: '',
      note: '',
    );
    _roundEvents.add(event);
    unawaited(dataStore.appendEvent(event));
    notifyListeners();
    _popTimer?.cancel();
    _popTimer = scheduler.schedule(const Duration(milliseconds: 300), () {
      if (_disposed || generation != _generation) return;
      if (_count >= config.bubblesPerRound) {
        _finishRound();
        return;
      }
      final players = activePlayers;
      if (players.isNotEmpty) {
        _playerIndex = (_playerIndex + 1) % players.length;
      }
      _startTurn();
    });
  }

  void _finishRound() {
    _generation++;
    _state = G3State.idle;
    if (config.celebrationSfx.isNotEmpty) {
      unawaited(audio.playSfx(config.celebrationSfx));
    }
    final updated = settleRoundProgress(
      levelIds: config.levelIds,
      current: GameProgress(
        levelId: level.id,
        streak: initialProgress.streak,
      ),
      roundCompleted: true,
    );
    unawaited(progressStore.save('g3', updated));
    notifyListeners();
    onRoundFinished();
  }

  /// 点年糕重播当前回合语音（等待轮重播短歌；空则忽略）。
  void replayCurrentVoice() {
    if (_paused || _disposed) return;
    if (_state == G3State.waitTurn) {
      if (config.waitSongVoice.isNotEmpty) {
        // 重播开启新的等待轮播放代际：被 interrupt 的旧 future 失效，
        // 等待轮只由最新一次短歌播完（或缺失兜底）推进，避免提前进入 T1。
        _playWaitSong(++_generation);
      }
      return;
    }
    final voice = currentPlayer?.turnVoice;
    if (voice == null || voice.isEmpty) return;
    unawaited(audio.playVoice(voice, queue: false, interrupt: true));
  }

  /// 左下角家长暂停：冻结调度器、音频与动画，保留状态。
  void pause() {
    if (_paused || _disposed) return;
    _paused = true;
    scheduler.pause();
    unawaited(audio.pauseAll());
    notifyListeners();
  }

  void resumeFromPause() {
    if (!_paused || _disposed) return;
    _paused = false;
    scheduler.resume();
    unawaited(audio.resumeAll());
    notifyListeners();
  }

  void startDemo(VoidCallback onDone) {
    cancelDemo();
    _demoActive = true;
    final generation = ++_demoGeneration;
    _demoGhost = false;
    _demoPopped = false;
    _demoBubble = const Offset(G3Layout.motionCenterX, 680);
    notifyListeners();
    playDemoNarration(
      audio: audio,
      settings: settings,
      voiceRef: level.demoVoice,
      isCurrent: () => _isDemoCurrent(generation),
      onDone: () => _startDemoAnimation(generation, onDone),
    );
  }

  bool _isDemoCurrent(int generation) =>
      !_disposed && _demoActive && generation == _demoGeneration;

  void _startDemoAnimation(int generation, VoidCallback onDone) {
    if (!_isDemoCurrent(generation)) return;
    void finish() {
      if (!_isDemoCurrent(generation)) return;
      cancelDemo();
      onDone();
    }

    _demoTimers.add(scheduler.schedule(const Duration(seconds: 1), () {
      if (!_isDemoCurrent(generation)) return;
      _demoGhost = true;
      notifyListeners();
    }));
    _demoTimers.add(scheduler.schedule(const Duration(milliseconds: 1800), () {
      if (!_isDemoCurrent(generation)) return;
      _demoPopped = true;
      notifyListeners();
    }));
    _demoTimers.add(scheduler.schedule(const Duration(seconds: 3), finish));
  }

  void cancelDemo() {
    _demoGeneration++;
    for (final timer in _demoTimers) {
      timer.cancel();
    }
    _demoTimers.clear();
    if (!_demoActive) return;
    _demoActive = false;
    _demoGhost = false;
    _demoPopped = false;
    audio.stopVoice();
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _tickTimer?.cancel();
    _popTimer?.cancel();
    for (final timer in _demoTimers) {
      timer.cancel();
    }
    _demoTimers.clear();
    super.dispose();
  }
}
