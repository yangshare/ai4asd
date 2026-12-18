import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/audio/game_audio.dart';
import '../core/config/g5_config.dart';
import '../core/config/game_settings.dart';
import '../core/data/game_data_store.dart';
import '../core/data/game_event.dart';
import '../core/lifecycle/demo_narration.dart';
import '../core/lifecycle/game_scheduler.dart';

enum G5State {
  idle,
  a1,
  a2,
  a3,
  a4,
  a3Timeout,
  bPlaying,
  bPaused,
  bReplay,
  done,
}

/// g5 年糕音乐会：A 模式（animals 动物叫声+家长确认）与
/// B 模式（song 儿歌填词按 charTimingsMs 暂停）。
class G5Controller extends ChangeNotifier {
  G5Controller({
    required this.config,
    required this.mode,
    required this.scheduler,
    required this.audio,
    required this.dataStore,
    required this.settings,
    required this.onRoundFinished,
    Random? random,
  }) : random = random ?? Random();

  final G5Config config;
  final G5ModeConfig mode;
  final GameScheduler scheduler;
  final GameAudio audio;
  final GameDataStore dataStore;
  final GameSettings settings;
  final VoidCallback onRoundFinished;
  final Random random;

  G5State _state = G5State.idle;
  List<G5Animal> _activeAnimals = const [];
  final Set<String> _completedAnimalIds = {};
  G5Animal? _currentAnimal;
  int _aTrialNumber = 0;
  DateTime? _a2StartAt;
  int _callFrameIndex = 0;
  bool _replayingCall = false;
  int _replayToken = 0;
  GameTimer? _replayFallbackTimer;
  bool _showPraiseHint = false;
  int _a4DurationMs = 0;
  G5Song? _song;
  int _lineIndex = 0;
  List<int> _pausePositions = const [];
  int _currentPauseIndex = 0;
  int _gapIndex = 0;
  int _bTrialNumber = 0;
  int _highlightedChars = 0;
  DateTime? _pauseStartedAt;
  int _notesBurstToken = 0;
  bool _disposed = false;
  int _generation = 0;
  GameTimer? _timer;
  GameTimer? _timeoutTimer;
  GameTimer? _frameTicker;
  GameTimer? _highlightTimer;
  GameTimer? _a2FallbackTimer;
  final List<GameTimer> _demoTimers = [];
  final Map<G5SongLine, List<int>> _timingsCache =
      Map<G5SongLine, List<int>>.identity();
  bool _demoActive = false;
  int _demoGeneration = 0;
  String? _demoAnimalId;
  bool _demoPraisePulse = false;
  int _demoLineIndex = 0;
  bool _demoHintPulse = false;
  bool _demoCallFrame = false;

  bool get isAMode => mode.kind == 'A';
  G5State get state => _state;
  List<G5Animal> get activeAnimals => _activeAnimals;
  Set<String> get completedAnimalIds => _completedAnimalIds;
  G5Animal? get currentAnimal => _currentAnimal;
  int get callFrameIndex => _callFrameIndex;
  bool get isReplayingCall => _replayingCall;
  bool get showPraiseHint => _showPraiseHint;
  bool get showCallFrame =>
      _callFrameIndex == 1 &&
      (_state == G5State.a2 ||
          _state == G5State.a4 ||
          (_state == G5State.a3 && _replayingCall));
  G5Song? get song => _song;
  int get lineIndex => _lineIndex;
  List<int> get pausePositions => _pausePositions;
  int get currentPauseIndex => _currentPauseIndex;
  int get gapIndex => _gapIndex;
  int get bTrialNumber => _bTrialNumber;
  int get highlightedChars => _highlightedChars;
  int get notesBurstToken => _notesBurstToken;
  bool get praiseEnabled =>
      isAMode ? _state == G5State.a3 : _state == G5State.bPaused;
  bool get demoActive => _demoActive;
  String? get demoAnimalId => _demoAnimalId;
  bool get demoPraisePulse => _demoPraisePulse;
  int get demoLineIndex => _demoLineIndex;
  bool get demoHintPulse => _demoHintPulse;
  bool get demoCallFrame => _demoCallFrame;

  G5SongLine? get currentLine {
    final s = _song;
    if (s == null || _lineIndex < 0 || _lineIndex >= s.lines.length) {
      return null;
    }
    return s.lines[_lineIndex];
  }

  List<G5Animal> get _modeAnimals {
    final enabled = config.animals.where((a) => a.enabled).toList();
    return enabled.isEmpty ? List<G5Animal>.from(config.animals) : enabled;
  }

  void _log(String message) => dataStore.logError(message);

  void startTrial() {
    _generation++;
    if (isAMode) {
      _startAMode();
    } else {
      _startBMode();
    }
  }

  // ---------- A 模式 ----------

  void _startAMode() {
    final enabled = config.animals.where((a) => a.enabled).toList();
    if (enabled.isEmpty) {
      _activeAnimals = List<G5Animal>.from(config.animals);
      if (config.animals.isNotEmpty) {
        _log('g5 所有动物 enabled=false，回退显示全部动物');
      }
    } else {
      _activeAnimals = enabled;
    }
    _completedAnimalIds.clear();
    _aTrialNumber = 0;
    _currentAnimal = null;
    _showPraiseHint = false;
    _replayingCall = false;
    _replayToken++;
    _replayFallbackTimer?.cancel();
    _replayFallbackTimer = null;
    if (_activeAnimals.isEmpty) {
      _log('g5 无可用动物');
      _state = G5State.done;
      notifyListeners();
      _finishRound();
      return;
    }
    _state = G5State.a1;
    notifyListeners();
  }

  void tapAnimal(String id) {
    if (!isAMode) return;
    if (_state == G5State.a3) {
      if (_currentAnimal?.id == id) {
        _replayCall();
      }
      return;
    }
    if (_state != G5State.a1) return;
    G5Animal? animal;
    for (final item in _activeAnimals) {
      if (item.id == id && !_completedAnimalIds.contains(id)) {
        animal = item;
        break;
      }
    }
    if (animal == null) return;
    _currentAnimal = animal;
    _generation++;
    final generation = _generation;
    _a2StartAt = scheduler.now();
    _state = G5State.a2;
    _callFrameIndex = 0;
    _showPraiseHint = false;
    notifyListeners();
    _startFrameTicker(generation);
    _playCallSound(animal, generation);
  }

  void _startFrameTicker(int generation) {
    _frameTicker?.cancel();
    _frameTicker = scheduler.schedule(const Duration(milliseconds: 250), () {
      if (_disposed || generation != _generation) return;
      if (_state != G5State.a2 &&
          _state != G5State.a4 &&
          !(_state == G5State.a3 && _replayingCall)) {
        return;
      }
      _callFrameIndex = 1 - _callFrameIndex;
      notifyListeners();
      _startFrameTicker(generation);
    });
  }

  void _playCallSound(G5Animal animal, int generation) {
    void done() {
      if (_disposed || generation != _generation || _state != G5State.a2) {
        return;
      }
      _enterA3(generation);
    }

    _a2FallbackTimer?.cancel();
    _a2FallbackTimer = scheduler.schedule(
      const Duration(milliseconds: 1200),
      done,
    );
    if (!settings.animalSoundsEnabled || animal.callSound.isEmpty) {
      return;
    }
    final started = scheduler.now();
    unawaited(
      audio.playVoice(animal.callSound, queue: false, interrupt: true).then((_) {
        if (_disposed ||
            generation != _generation ||
            _state != G5State.a2) {
          return;
        }
        final elapsed = scheduler.now().difference(started);
        if (elapsed < const Duration(milliseconds: 50)) {
          // 立即完成视为资源缺失：保持兜底计时到固定时长。
          return;
        }
        done();
      }),
    );
  }

  void _enterA3(int generation) {
    if (_disposed || generation != _generation) return;
    _a2FallbackTimer?.cancel();
    _state = G5State.a3;
    _replayingCall = false;
    _scheduleA3Timers(generation);
    notifyListeners();
  }

  void _scheduleA3Timers(int generation) {
    _showPraiseHint = false;
    _timer?.cancel();
    _timer = scheduler.schedule(Duration(seconds: mode.wait), () {
      if (_disposed || generation != _generation || _state != G5State.a3) {
        return;
      }
      _showPraiseHint = true;
      notifyListeners();
    });
    _timeoutTimer?.cancel();
    _timeoutTimer =
        scheduler.schedule(Duration(seconds: config.timeoutSeconds), () {
      if (_disposed || generation != _generation || _state != G5State.a3) {
        return;
      }
      _onA3Timeout();
    });
  }

  void _replayCall() {
    final animal = _currentAnimal;
    if (animal == null) return;
    if (!settings.animalSoundsEnabled || animal.callSound.isEmpty) return;
    _replayToken++;
    final token = _replayToken;
    final generation = _generation;
    _replayingCall = true;
    _callFrameIndex = 0;
    _scheduleA3Timers(generation);
    notifyListeners();
    _startFrameTicker(generation);
    _replayFallbackTimer?.cancel();
    _replayFallbackTimer =
        scheduler.schedule(const Duration(milliseconds: 1200), () {
      if (_disposed || token != _replayToken) return;
      _endReplay();
    });
    final started = scheduler.now();
    unawaited(
      audio.playVoice(animal.callSound, queue: false, interrupt: true).then((_) {
        if (_disposed || token != _replayToken || _state != G5State.a3) {
          return;
        }
        final elapsed = scheduler.now().difference(started);
        if (elapsed < const Duration(milliseconds: 50)) {
          // 立即完成视为资源缺失：保持兜底计时到固定时长。
          return;
        }
        _endReplay();
      }),
    );
  }

  void _endReplay() {
    _replayFallbackTimer?.cancel();
    _replayFallbackTimer = null;
    if (!_replayingCall) return;
    _replayingCall = false;
    _callFrameIndex = 0;
    _frameTicker?.cancel();
    if (_state == G5State.a3) notifyListeners();
  }

  void _onA3Timeout() {
    _generation++;
    final generation = _generation;
    _timer?.cancel();
    _timeoutTimer?.cancel();
    _replayingCall = false;
    _replayToken++;
    _replayFallbackTimer?.cancel();
    _replayFallbackTimer = null;
    _frameTicker?.cancel();
    final animal = _currentAnimal;
    if (animal == null || _a2StartAt == null) return;
    final now = scheduler.now();
    final duration = now.difference(_a2StartAt!).inMilliseconds;
    _state = G5State.a3Timeout;
    _showPraiseHint = false;
    notifyListeners();
    unawaited(audio.playSfx('sfx_ding.wav'));
    _timer = scheduler.schedule(const Duration(seconds: 1), () {
      if (_disposed ||
          generation != _generation ||
          _state != G5State.a3Timeout) {
        return;
      }
      _recordA(
        animal,
        result: GameResult.incorrect,
        vocal: false,
        durationMs: duration,
      );
      _completeAnimal(animal);
    });
  }

  void confirmYes() {
    if (isAMode) {
      _confirmA();
    } else {
      _confirmB();
    }
  }

  void _confirmA() {
    if (_state != G5State.a3) return;
    _generation++;
    final generation = _generation;
    _timer?.cancel();
    _timeoutTimer?.cancel();
    _replayingCall = false;
    _replayToken++;
    _replayFallbackTimer?.cancel();
    _replayFallbackTimer = null;
    final animal = _currentAnimal;
    if (animal == null || _a2StartAt == null) return;
    final now = scheduler.now();
    final duration = now.difference(_a2StartAt!).inMilliseconds;
    _state = G5State.a4;
    _showPraiseHint = false;
    _a4DurationMs = duration < 0 ? 0 : duration;
    notifyListeners();
    unawaited(audio.playSfx(config.praiseSfx));
    unawaited(audio.playVoice(config.yesVoice, queue: true));
    if (settings.animalSoundsEnabled && animal.callSound.isNotEmpty) {
      unawaited(audio.playVoice(animal.callSound, queue: true));
    }
    _startFrameTicker(generation);
    _timer = scheduler.schedule(const Duration(seconds: 2), () {
      if (_disposed || generation != _generation || _state != G5State.a4) {
        return;
      }
      _recordA(
        animal,
        result: GameResult.independent,
        vocal: true,
        durationMs: _a4DurationMs,
      );
      _completeAnimal(animal);
    });
  }

  void _recordA(
    G5Animal animal, {
    required GameResult result,
    required bool vocal,
    required int durationMs,
  }) {
    _aTrialNumber++;
    final event = GameEvent(
      ts: formatGameTimestamp(scheduler.now()),
      game: 'g5',
      level: mode.id,
      trial: _aTrialNumber,
      stimulus: animal.id,
      result: result,
      prompt: 0,
      vocal: vocal,
      vocalNote: '',
      durationMs: durationMs < 0 ? 0 : durationMs,
      giver: '',
      note: '',
    );
    unawaited(dataStore.appendEvent(event));
  }

  void _completeAnimal(G5Animal animal) {
    _frameTicker?.cancel();
    _replayingCall = false;
    _replayToken++;
    _replayFallbackTimer?.cancel();
    _replayFallbackTimer = null;
    _completedAnimalIds.add(animal.id);
    _currentAnimal = null;
    _showPraiseHint = false;
    final remaining =
        _activeAnimals.any((a) => !_completedAnimalIds.contains(a.id));
    if (remaining) {
      _state = G5State.a1;
      notifyListeners();
    } else {
      _state = G5State.done;
      notifyListeners();
      _finishRound();
    }
  }

  // ---------- B 模式 ----------

  void _startBMode() {
    _song = config.songs.isEmpty ? null : config.songs.first;
    if (_song == null || _song!.lines.isEmpty) {
      _log('g5 B 模式无可用儿歌');
      _state = G5State.done;
      notifyListeners();
      _finishRound();
      return;
    }
    _lineIndex = 0;
    _bTrialNumber = 0;
    _highlightedChars = 0;
    _beginLine();
  }

  List<int> _computePausePositions(G5SongLine line) {
    final gapPerLine = mode.gapPerLine;
    if (gapPerLine <= 0) return const [];
    final raw = config.gapPositionsFor(gapPerLine);
    final length = line.text.length;
    final positions =
        raw.where((p) => p > 0 && p < length).toSet().toList()..sort();
    return positions;
  }

  void _beginLine() {
    final line = _song!.lines[_lineIndex];
    _pausePositions = _computePausePositions(line);
    _currentPauseIndex = 0;
    _gapIndex = 0;
    _highlightedChars = 0;
    _playLineFrom(0, pauseCursor: 0);
  }

  List<int> _timingsForLine(G5SongLine line) {
    final cached = _timingsCache[line];
    if (cached != null) return cached;
    final n = line.text.length;
    final timings = line.charTimingsMs;
    if (timings.length == n + 1 && timings.isNotEmpty) {
      var valid = timings.first == 0;
      for (var i = 1; i < timings.length && valid; i++) {
        if (timings[i] <= timings[i - 1]) valid = false;
      }
      if (valid) {
        _timingsCache[line] = timings;
        return timings;
      }
    }
    _log('g5 句「${line.text}」charTimingsMs 非法，按字数比例估算');
    final fallback = [for (var i = 0; i <= n; i++) i * 300];
    _timingsCache[line] = fallback;
    return fallback;
  }

  int _charsForMs(List<int> timings, int ms) {
    var count = 0;
    for (var i = 1; i < timings.length; i++) {
      if (timings[i] <= ms) {
        count = i;
      } else {
        break;
      }
    }
    return count;
  }

  void _playLineFrom(int startMs, {required int pauseCursor}) {
    final song = _song;
    if (song == null) return;
    final line = song.lines[_lineIndex];
    final timings = _timingsForLine(line);
    final nextPauseIndex =
        pauseCursor < _pausePositions.length ? pauseCursor : -1;
    final endMs =
        nextPauseIndex >= 0 ? timings[_pausePositions[nextPauseIndex]] : null;
    _generation++;
    final generation = _generation;
    _gapIndex = nextPauseIndex + 1;
    _state = G5State.bPlaying;
    _highlightedChars = _charsForMs(timings, startMs);
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
    notifyListeners();
    _startBHighlightTicker(generation, timings, startMs, endMs);
    unawaited(
      audio
          .playVoiceSegment(line.audio, startMs: startMs, endMs: endMs)
          .then((_) {
        if (_disposed || generation != _generation) return;
        _stopBHighlightTicker();
        if (nextPauseIndex >= 0) {
          _enterBPaused(nextPauseIndex);
        } else {
          _finishLine();
        }
      }),
    );
  }

  void _startBHighlightTicker(
    int generation,
    List<int> timings,
    int startMs,
    int? endMs,
  ) {
    _highlightTimer?.cancel();
    var elapsed = 0;
    void tick() {
      if (_disposed ||
          generation != _generation ||
          _state != G5State.bPlaying) {
        return;
      }
      elapsed += 50;
      var ms = startMs + elapsed;
      if (endMs != null && ms > endMs) ms = endMs;
      final chars = _charsForMs(timings, ms);
      if (chars != _highlightedChars) {
        _highlightedChars = chars;
        notifyListeners();
      }
      if (endMs == null || startMs + elapsed < endMs) {
        _highlightTimer =
            scheduler.schedule(const Duration(milliseconds: 50), tick);
      }
    }

    _highlightTimer =
        scheduler.schedule(const Duration(milliseconds: 50), tick);
  }

  void _stopBHighlightTicker() {
    _highlightTimer?.cancel();
    _highlightTimer = null;
  }

  void _enterBPaused(int pauseIndex) {
    _generation++;
    final generation = _generation;
    _state = G5State.bPaused;
    _currentPauseIndex = pauseIndex;
    _gapIndex = pauseIndex + 1;
    _highlightedChars = _pausePositions[pauseIndex];
    _pauseStartedAt = scheduler.now();
    notifyListeners();
    _timeoutTimer?.cancel();
    _timeoutTimer =
        scheduler.schedule(Duration(seconds: config.timeoutSeconds), () {
      if (_disposed ||
          generation != _generation ||
          _state != G5State.bPaused) {
        return;
      }
      _onBTimeout();
    });
  }

  void _confirmB() {
    if (_state != G5State.bPaused) return;
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
    final now = scheduler.now();
    final duration = _pauseStartedAt == null
        ? 0
        : now.difference(_pauseStartedAt!).inMilliseconds;
    _recordB(
      result: GameResult.independent,
      vocal: true,
      prompt: 0,
      durationMs: duration,
    );
    unawaited(audio.playSfx(config.praiseSfx));
    _notesBurstToken++;
    final finishedPause = _currentPauseIndex;
    final timings = _timingsForLine(_song!.lines[_lineIndex]);
    final pauseMs = timings[_pausePositions[finishedPause]];
    _playLineFrom(pauseMs, pauseCursor: finishedPause + 1);
  }

  void _onBTimeout() {
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
    final now = scheduler.now();
    final duration = _pauseStartedAt == null
        ? 0
        : now.difference(_pauseStartedAt!).inMilliseconds;
    _recordB(
      result: GameResult.prompted,
      vocal: false,
      prompt: 1,
      durationMs: duration,
    );
    _generation++;
    final generation = _generation;
    _state = G5State.bReplay;
    _stopBHighlightTicker();
    notifyListeners();
    final line = _song!.lines[_lineIndex];
    unawaited(
      audio
          .playVoiceSegment(
            line.audio,
            startMs: 0,
            endMs: null,
            playbackRate: 0.8,
          )
          .then((_) {
        if (_disposed ||
            generation != _generation ||
            _state != G5State.bReplay) {
          return;
        }
        _finishLine();
      }),
    );
  }

  void _finishLine() {
    _stopBHighlightTicker();
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
    final song = _song!;
    final line = song.lines[_lineIndex];
    _highlightedChars = line.text.length;
    if (_lineIndex + 1 < song.lines.length) {
      _lineIndex++;
      _beginLine();
    } else {
      _generation++;
      _state = G5State.done;
      notifyListeners();
      _finishRound();
    }
  }

  void _recordB({
    required GameResult result,
    required bool vocal,
    required int prompt,
    required int durationMs,
  }) {
    _bTrialNumber++;
    final song = _song;
    if (song == null) return;
    final stimulus = '${song.songId}:L${_lineIndex + 1}:G$_gapIndex';
    final event = GameEvent(
      ts: formatGameTimestamp(scheduler.now()),
      game: 'g5',
      level: mode.id,
      trial: _bTrialNumber,
      stimulus: stimulus,
      result: result,
      prompt: prompt,
      vocal: vocal,
      vocalNote: '',
      durationMs: durationMs < 0 ? 0 : durationMs,
      giver: '',
      note: '',
    );
    unawaited(dataStore.appendEvent(event));
  }

  void _finishRound() {
    onRoundFinished();
  }

  void tapHuihui() {
    // g5 无每题语音，点击忽略。
  }

  void startDemo(VoidCallback onDone) {
    cancelDemo();
    _demoActive = true;
    final generation = ++_demoGeneration;
    if (isAMode) {
      final animals = _modeAnimals;
      _demoAnimalId = animals.isEmpty ? null : animals.first.id;
      _demoPraisePulse = true;
      _demoCallFrame = false;
    } else {
      _demoLineIndex = 0;
      _demoHintPulse = true;
      _demoPraisePulse = true;
    }
    notifyListeners();
    playDemoNarration(
      audio: audio,
      settings: settings,
      voiceRef: mode.demoVoice,
      isCurrent: () => _isDemoCurrent(generation),
      onDone: () => _startDemoAnimation(generation, onDone),
    );
  }

  bool _isDemoCurrent(int generation) =>
      !_disposed && _demoActive && generation == _demoGeneration;

  void _startDemoAnimation(int generation, VoidCallback onDone) {
    if (!_isDemoCurrent(generation)) return;
    if (isAMode) {
      final animals = _modeAnimals;
      if (settings.demoVoiceEnabled &&
          settings.animalSoundsEnabled &&
          animals.isNotEmpty &&
          animals.first.callSound.isNotEmpty) {
        unawaited(audio.playVoice(
          animals.first.callSound,
          queue: false,
          interrupt: true,
        ));
      }
      _demoTimers.add(scheduler.schedule(const Duration(milliseconds: 500), () {
        if (!_isDemoCurrent(generation)) return;
        _demoCallFrame = true;
        notifyListeners();
      }));
      _demoTimers.add(
          scheduler.schedule(const Duration(milliseconds: 1100), () {
        if (!_isDemoCurrent(generation)) return;
        _demoCallFrame = false;
        notifyListeners();
      }));
    }
    _demoTimers.add(scheduler.schedule(const Duration(milliseconds: 2400), () {
      if (!_isDemoCurrent(generation)) return;
      cancelDemo();
      onDone();
    }));
  }

  void cancelDemo() {
    _demoGeneration++;
    for (final timer in _demoTimers) {
      timer.cancel();
    }
    _demoTimers.clear();
    if (!_demoActive) return;
    _demoActive = false;
    _demoAnimalId = null;
    _demoPraisePulse = false;
    _demoHintPulse = false;
    _demoCallFrame = false;
    audio.stopVoice();
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timeoutTimer?.cancel();
    _frameTicker?.cancel();
    _highlightTimer?.cancel();
    _a2FallbackTimer?.cancel();
    _replayFallbackTimer?.cancel();
    for (final timer in _demoTimers) {
      timer.cancel();
    }
    _demoTimers.clear();
    super.dispose();
  }
}
