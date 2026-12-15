import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/audio/game_audio.dart';
import '../core/config/g2_config.dart';
import '../core/config/game_settings.dart';
import '../core/data/game_data_store.dart';
import '../core/data/game_event.dart';
import '../core/data/game_progress.dart';
import '../core/data/game_progress_store.dart';
import '../core/lifecycle/game_scheduler.dart';
import '../core/stage/game_stage.dart';
import 'g2_prompt_builder.dart';

enum G2State { idle, s1, s2, s3b, s3 }

enum G2DropResult { accepted, placedFirst, rebound, wrong }

/// g2 设计坐标布局（屏幕绘制与控制器命中判定共用）。
class G2Layout {
  static const Rect basketRect = Rect.fromLTWH(432, 780, 480, 420);
  static const Rect huihuiRect = Rect.fromLTWH(1440, 380, 420, 420);
  static const double itemSize = 360;

  static List<Rect> itemRects(int count) {
    switch (count) {
      case 1:
        return const [Rect.fromLTWH(492, 280, 360, 360)];
      case 2:
        return const [
          Rect.fromLTWH(252, 280, 360, 360),
          Rect.fromLTWH(732, 280, 360, 360),
        ];
      case 3:
        return const [
          Rect.fromLTWH(132, 280, 360, 360),
          Rect.fromLTWH(492, 280, 360, 360),
          Rect.fromLTWH(852, 280, 360, 360),
        ];
      case 4:
        return const [
          Rect.fromLTWH(202, 100, 360, 360),
          Rect.fromLTWH(722, 100, 360, 360),
          Rect.fromLTWH(202, 450, 360, 360),
          Rect.fromLTWH(722, 450, 360, 360),
        ];
      default:
        return const [];
    }
  }
}

/// g2 听指令小管家：S1 两遍指令（第二遍高亮）→ S2 等待点选/拖拽 →
/// S3b 选错（重播+目标轻晃，连错 2 次微光）→ S3 正确。
class G2Controller extends ChangeNotifier {
  G2Controller({
    required this.config,
    required this.level,
    required this.initialProgress,
    required this.scheduler,
    required this.audio,
    required this.dataStore,
    required this.progressStore,
    required this.settings,
    required this.onRoundFinished,
    Random? random,
  }) : random = random ?? Random() {
    _builder = G2PromptBuilder(config: config, random: this.random);
  }

  final G2Config config;
  final G2LevelConfig level;
  final GameProgress initialProgress;
  final GameScheduler scheduler;
  final GameAudio audio;
  final GameDataStore dataStore;
  final GameProgressStore progressStore;
  final GameSettings settings;
  final VoidCallback onRoundFinished;
  final Random random;
  late final G2PromptBuilder _builder;

  G2State _state = G2State.idle;
  G2Prompt? _prompt;
  int _trial = 1;
  int _wrongCount = 0;
  bool _inGlow = false;
  int _seqStep = 0;
  double _highlightFraction = 0;
  int _reboundToken = 0;
  int _shakeToken = 0;
  DateTime? _trialStartAt;
  bool _shakeDone = false;
  bool _replayDone = false;
  bool _disposed = false;
  int _generation = 0;
  GameTimer? _timer;
  GameTimer? _highlightTimer;
  final List<GameEvent> _roundEvents = [];
  final List<GameTimer> _demoTimers = [];
  bool _demoActive = false;
  G2Prompt? _demoPrompt;
  bool _demoShowGhost = false;

  G2State get state => _state;
  int get trial => _trial;
  G2Prompt? get prompt => _prompt;
  G2Prompt? get displayPrompt => _demoPrompt ?? _prompt;
  int get wrongCount => _wrongCount;
  bool get inGlow => _inGlow;
  int get seqStep => _seqStep;
  int get reboundToken => _reboundToken;
  int get shakeToken => _shakeToken;
  double get highlightFraction => _highlightFraction;
  bool get demoActive => _demoActive;
  bool get demoShowGhost => _demoShowGhost;

  List<G2Item> get displayItems {
    final p = displayPrompt;
    if (p == null) return const [];
    final items = <G2Item>[];
    for (final id in p.optionIds) {
      final item = config.itemById(id);
      if (item != null) items.add(item);
    }
    return items;
  }

  String? get currentExpectedId {
    final p = _prompt;
    if (p == null || p.targetIds.isEmpty) return null;
    if (p.action == 'seq') {
      final index = _seqStep < p.targetIds.length
          ? _seqStep
          : p.targetIds.length - 1;
      return p.targetIds[index];
    }
    return p.targetIds.first;
  }

  bool isTargetOption(String itemId) {
    final p = _prompt;
    if (p == null) return false;
    if (p.action == 'category') return p.targetIds.contains(itemId);
    return currentExpectedId == itemId;
  }

  void _log(String message) => dataStore.logError(message);

  void startTrial() {
    _trial = 1;
    _roundEvents.clear();
    _startTrial();
  }

  void _startTrial() {
    final prompt = _builder.build(level, onIssue: _log);
    if (prompt == null) {
      _log('g2 无法为 ${level.id} 生成题目');
      onRoundFinished();
      return;
    }
    _prompt = prompt;
    _state = G2State.s1;
    _wrongCount = 0;
    _inGlow = false;
    _seqStep = 0;
    _highlightFraction = 0;
    _trialStartAt = scheduler.now();
    _generation++;
    final generation = _generation;
    notifyListeners();
    unawaited(
      audio.playVoice(prompt.voiceRef, queue: false, interrupt: true).then((_) async {
        if (_disposed ||
            generation != _generation ||
            _state != G2State.s1) {
          return;
        }
        _highlightFraction = 0;
        notifyListeners();
        await audio.playVoice(
          prompt.voiceRef,
          queue: false,
          interrupt: true,
          onStarted: (duration) {
            if (_disposed ||
                generation != _generation ||
                _state != G2State.s1) {
              return;
            }
            _startHighlight(generation, duration);
          },
        );
        if (_disposed ||
            generation != _generation ||
            _state != G2State.s1) {
          return;
        }
        _stopHighlight();
        _highlightFraction = 1;
        _state = G2State.s2;
        notifyListeners();
      }),
    );
  }

  void _startHighlight(int generation, Duration? duration) {
    _highlightTimer?.cancel();
    final started = scheduler.now();
    final rawTotal =
        (duration ?? const Duration(seconds: 2)).inMilliseconds;
    final total = rawTotal <= 0 ? 2000 : rawTotal;
    void tick() {
      if (_disposed || generation != _generation) return;
      final elapsed = scheduler.now().difference(started).inMilliseconds;
      final value = (elapsed / total).clamp(0.0, 1.0).toDouble();
      if ((value - _highlightFraction).abs() >= 0.01 || value >= 1.0) {
        _highlightFraction = value;
        notifyListeners();
      }
      if (value < 1.0) {
        _highlightTimer =
            scheduler.schedule(const Duration(milliseconds: 50), tick);
      }
    }

    _highlightTimer =
        scheduler.schedule(const Duration(milliseconds: 50), tick);
  }

  void _stopHighlight() {
    _highlightTimer?.cancel();
    _highlightTimer = null;
  }

  /// 点灰灰重播当前指令一遍（带高亮），不改变 prompt/wrongCount。
  void replayPrompt() {
    if (_state != G2State.s2 || _prompt == null) return;
    _generation++;
    final generation = _generation;
    _highlightFraction = 0;
    notifyListeners();
    unawaited(
      audio.playVoice(
        _prompt!.voiceRef,
        queue: false,
        interrupt: true,
        onStarted: (duration) {
          if (_disposed ||
              generation != _generation ||
              _state != G2State.s2) {
            return;
          }
          _startHighlight(generation, duration);
        },
      ).then((_) {
        if (_disposed ||
            generation != _generation ||
            _state != G2State.s2) {
          return;
        }
        _stopHighlight();
        _highlightFraction = 1;
        notifyListeners();
      }),
    );
  }

  void tapItem(String itemId) {
    if (_state != G2State.s2 || _prompt == null) return;
    final p = _prompt!;
    if (p.action == 'seq') {
      if (p.targetIds.take(_seqStep).contains(itemId)) return;
      if (itemId == currentExpectedId) {
        _seqStep++;
        if (_seqStep >= p.targetIds.length) {
          _enterS3();
        } else {
          notifyListeners();
        }
      } else {
        _enterS3b();
      }
      return;
    }
    if (p.action == 'category') {
      if (p.targetIds.contains(itemId)) {
        _enterS3();
      } else {
        _enterS3b();
      }
      return;
    }
    if (itemId == p.targetIds.first) {
      _enterS3();
    } else {
      _enterS3b();
    }
  }

  G2DropResult dropItem(String itemId, Offset dropPosition) {
    if (_state != G2State.s2 || _prompt == null) return G2DropResult.rebound;
    final p = _prompt!;
    if (p.action == 'seq' && p.targetIds.take(_seqStep).contains(itemId)) {
      _reboundToken++;
      notifyListeners();
      return G2DropResult.rebound;
    }
    final basketHit =
        inflateByPercent(G2Layout.basketRect, 0.20).contains(dropPosition);
    final huihuiHit =
        inflateByPercent(G2Layout.huihuiRect, 0.20).contains(dropPosition);
    String? zone;
    if (basketHit) {
      zone = 'basket';
    } else if (huihuiHit) {
      zone = 'huihui';
    }
    if (zone == null) {
      _reboundToken++;
      notifyListeners();
      return G2DropResult.rebound;
    }
    final expectedZone = switch (p.action) {
      'putin' || 'seq' => 'basket',
      'give' || 'category' => 'huihui',
      _ => null,
    };
    if (expectedZone == null || zone != expectedZone) {
      _enterS3b();
      return G2DropResult.wrong;
    }
    if (p.action == 'seq') {
      if (itemId == currentExpectedId) {
        _seqStep++;
        if (_seqStep >= p.targetIds.length) {
          _enterS3();
          return G2DropResult.accepted;
        }
        notifyListeners();
        return G2DropResult.placedFirst;
      }
      _enterS3b();
      return G2DropResult.wrong;
    }
    if (p.action == 'category') {
      if (p.targetIds.contains(itemId)) {
        _enterS3();
        return G2DropResult.accepted;
      }
      _enterS3b();
      return G2DropResult.wrong;
    }
    if (itemId == p.targetIds.first) {
      _enterS3();
      return G2DropResult.accepted;
    }
    _enterS3b();
    return G2DropResult.wrong;
  }

  void _enterS3b() {
    _wrongCount++;
    if (_wrongCount >= 2) _inGlow = true;
    _generation++;
    final generation = _generation;
    _stopHighlight();
    _state = G2State.s3b;
    _shakeDone = false;
    _replayDone = false;
    _shakeToken++;
    notifyListeners();
    _timer?.cancel();
    _timer = scheduler.schedule(const Duration(seconds: 3), () {
      if (_disposed || generation != _generation) return;
      _shakeDone = true;
      _maybeLeaveS3b(generation);
    });
    unawaited(
      audio.playVoice(config.retryVoice, queue: false, interrupt: true).then((_) async {
        if (_disposed ||
            generation != _generation ||
            _state != G2State.s3b) {
          return;
        }
        await audio.playVoice(_prompt!.voiceRef, queue: false, interrupt: true);
        if (_disposed ||
            generation != _generation ||
            _state != G2State.s3b) {
          return;
        }
        _replayDone = true;
        _maybeLeaveS3b(generation);
      }),
    );
  }

  void _maybeLeaveS3b(int generation) {
    if (_disposed ||
        generation != _generation ||
        _state != G2State.s3b) {
      return;
    }
    if (!_shakeDone || !_replayDone) return;
    _state = G2State.s2;
    notifyListeners();
  }

  void _enterS3() {
    _generation++;
    final generation = _generation;
    final p = _prompt!;
    final now = scheduler.now();
    final duration = now.difference(_trialStartAt!).inMilliseconds;
    final result =
        _wrongCount == 0 ? GameResult.independent : GameResult.prompted;
    final prompt = _wrongCount == 0 ? 0 : (_inGlow ? 2 : 1);
    final event = GameEvent(
      ts: formatGameTimestamp(now),
      game: 'g2',
      level: level.id,
      trial: _trial,
      stimulus: p.key,
      result: result,
      prompt: prompt,
      vocal: false,
      vocalNote: '',
      durationMs: duration < 0 ? 0 : duration,
      giver: '',
      note: '',
    );
    _roundEvents.add(event);
    unawaited(dataStore.appendEvent(event));
    _stopHighlight();
    _state = G2State.s3;
    _highlightFraction = 1;
    notifyListeners();
    unawaited(audio.playSfx('sfx_correct.wav'));
    _timer?.cancel();
    _timer = scheduler.schedule(const Duration(milliseconds: 1000), () {
      if (_disposed || generation != _generation) return;
      if (_trial < config.trialsPerRound) {
        _trial++;
        _startTrial();
      } else {
        _finishRound();
      }
    });
  }

  void _finishRound() {
    final updated = settleRoundProgress(
      levelIds: config.levelIds,
      current: GameProgress(
        levelId: level.id,
        streak: initialProgress.streak,
      ),
      roundCompleted: true,
    );
    unawaited(progressStore.save('g2', updated));
    onRoundFinished();
  }

  void startDemo(VoidCallback onDone) {
    cancelDemo();
    _demoActive = true;
    final prompt = _builder.build(level, onIssue: _log);
    _demoPrompt = prompt;
    _demoShowGhost = false;
    _highlightFraction = 0;
    notifyListeners();
    if (prompt != null && settings.demoVoiceEnabled) {
      final generation = ++_generation;
      unawaited(
        audio.playVoice(
          prompt.voiceRef,
          queue: false,
          interrupt: true,
          onStarted: (duration) {
            if (_disposed || !_demoActive || generation != _generation) return;
            _startHighlight(generation, duration);
          },
        ),
      );
    }
    _demoTimers.add(
        scheduler.schedule(const Duration(milliseconds: 2200), () {
      if (!_demoActive) return;
      _stopHighlight();
      _highlightFraction = 1;
      _demoShowGhost = _demoPrompt?.drag ?? false;
      notifyListeners();
    }));
    _demoTimers.add(scheduler.schedule(const Duration(seconds: 5), () {
      if (!_demoActive) return;
      cancelDemo();
      onDone();
    }));
  }

  void cancelDemo() {
    for (final timer in _demoTimers) {
      timer.cancel();
    }
    _demoTimers.clear();
    _stopHighlight();
    if (!_demoActive) return;
    _demoActive = false;
    _demoPrompt = null;
    _demoShowGhost = false;
    audio.stopVoice();
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _highlightTimer?.cancel();
    for (final timer in _demoTimers) {
      timer.cancel();
    }
    _demoTimers.clear();
    super.dispose();
  }
}
