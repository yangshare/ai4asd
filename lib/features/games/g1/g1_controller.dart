import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/audio/game_audio.dart';
import '../core/config/g1_config.dart';
import '../core/config/game_settings.dart';
import '../core/data/game_data_store.dart';
import '../core/data/game_event.dart';
import '../core/lifecycle/demo_narration.dart';
import '../core/lifecycle/game_scheduler.dart';

enum G1State { idle, s1, s2, s2w, s3, s4, s5, s6 }

class G1Option {
  const G1Option({required this.item, required this.isNo});

  final G1Item item;
  final bool isNo;
}

/// g1 我想要：S1 出题 → S2 等待选择 →（wait 模式 S2W 沙漏）→ S3 示范 → S4 发声等待
/// → S5 兑现提示 → S6 10 秒奖励。
class G1Controller extends ChangeNotifier {
  G1Controller({
    required this.config,
    required this.mode,
    required this.scheduler,
    required this.audio,
    required this.dataStore,
    required this.settings,
    required this.onRoundFinished,
    Random? random,
  }) : random = random ?? Random();

  final G1Config config;
  final G1ModeConfig mode;
  final GameScheduler scheduler;
  final GameAudio audio;
  final GameDataStore dataStore;
  final GameSettings settings;
  final VoidCallback onRoundFinished;
  final Random random;

  G1State _state = G1State.idle;
  int _trial = 1;
  List<G1Option> _options = const [];
  G1Item? _selected;
  G1Giver? _giver;
  bool _vocal = false;
  double _highlightFraction = 0;
  int _durationMs = 0;
  bool _disposed = false;
  int _generation = 0;
  DateTime? _trialStartAt;
  GameTimer? _timer;
  GameTimer? _waitTickTimer;
  GameTimer? _highlightTimer;
  int _waitRemaining = 0;
  final List<GameTimer> _demoTimers = [];
  bool _demoActive = false;
  String? _demoItemId;
  String? _demoLabel;
  int _demoGeneration = 0;
  List<G1Option> _demoOptions = const [];

  G1State get state => _state;
  int get trial => _trial;
  List<G1Option> get options => _options;
  G1Item? get selectedItem => _selected;
  G1Giver? get giver => _giver;
  bool get vocal => _vocal;
  double get highlightFraction => _highlightFraction;
  int get durationMs => _durationMs;

  /// S2W 数字倒计时剩余秒数（进入 S2W 时为 `mode.wait`，每秒减 1，离开后归 0）。
  int get waitRemaining => _waitRemaining;
  bool get demoActive => _demoActive;
  String? get demoItemId => _demoItemId;
  String? get demoLabel => _demoLabel;
  List<G1Option> get demoOptions => _demoOptions;

  void startTrial() {
    _trial = 1;
    _beginTrial();
  }

  void _beginTrial({bool keepStart = false}) {
    _generation++;
    final generation = _generation;
    _selected = null;
    _vocal = false;
    _highlightFraction = 0;
    _durationMs = 0;
    _waitRemaining = 0;
    _giver = config.givers[(_trial - 1) % config.givers.length];
    _options = _buildOptions();
    if (!keepStart) _trialStartAt = scheduler.now();
    _state = G1State.s1;
    notifyListeners();
    unawaited(
      audio.playVoice(config.askVoice, queue: false, interrupt: true).then((_) {
        if (_disposed || generation != _generation || _state != G1State.s1) {
          return;
        }
        _state = G1State.s2;
        notifyListeners();
      }),
    );
  }

  List<G1Option> _buildOptions() {
    final pool = [...config.items]..shuffle(random);
    final rawCount =
        mode.special == 'no_option' ? mode.choices - 1 : mode.choices;
    final take = rawCount.clamp(1, pool.length).toInt();
    final options = pool
        .take(take)
        .map((item) => G1Option(item: item, isNo: false))
        .toList();
    if (mode.special == 'no_option') {
      options.add(G1Option(item: config.noCard, isNo: true));
    }
    options.shuffle(random);
    return options;
  }

  void tapOption(G1Option option) {
    if (_state != G1State.s2) return;
    if (option.isNo) {
      _generation++;
      final generation = _generation;
      _state = G1State.s1;
      notifyListeners();
      unawaited(
        audio.playVoice(config.noVoice, queue: false, interrupt: true).then((_) {
          if (_disposed ||
              generation != _generation ||
              _state != G1State.s1) {
            return;
          }
          _beginTrial(keepStart: true);
        }),
      );
      return;
    }
    _selected = option.item;
    _durationMs =
        scheduler.now().difference(_trialStartAt!).inMilliseconds;
    if (_durationMs < 0) _durationMs = 0;
    if (mode.special == 'wait_card') {
      _enterS2W();
    } else {
      _enterS3();
    }
  }

  void _enterS2W() {
    _generation++;
    final generation = _generation;
    _state = G1State.s2w;
    _waitRemaining = mode.wait;
    notifyListeners();
    unawaited(audio.playVoice(config.waitVoice, queue: false, interrupt: true));
    if (mode.wait <= 0) {
      _enterS3();
      return;
    }
    _timer?.cancel();
    _timer = scheduler.schedule(Duration(seconds: mode.wait), () {
      if (_disposed || generation != _generation || _state != G1State.s2w) {
        return;
      }
      _enterS3();
    });
    _startWaitCountdown(generation);
  }

  void _startWaitCountdown(int generation) {
    _waitTickTimer?.cancel();
    void tick() {
      if (_disposed ||
          generation != _generation ||
          _state != G1State.s2w ||
          _waitRemaining <= 1) {
        return;
      }
      _waitRemaining--;
      notifyListeners();
      _waitTickTimer = scheduler.schedule(const Duration(seconds: 1), tick);
    }

    _waitTickTimer = scheduler.schedule(const Duration(seconds: 1), tick);
  }

  void _enterS3() {
    _generation++;
    final generation = _generation;
    final selected = _selected;
    if (selected == null) return;
    _waitTickTimer?.cancel();
    _waitTickTimer = null;
    _waitRemaining = 0;
    _state = G1State.s3;
    _highlightFraction = 0;
    notifyListeners();
    unawaited(
      audio.playVoice(
        selected.voice,
        queue: false,
        interrupt: true,
        onStarted: (duration) {
          if (_disposed ||
              generation != _generation ||
              _state != G1State.s3) {
            return;
          }
          _startHighlight(duration);
        },
      ).then((_) {
        if (_disposed || generation != _generation || _state != G1State.s3) {
          return;
        }
        _stopHighlight();
        _enterS4();
      }),
    );
  }

  void _startHighlight(Duration? duration) {
    _highlightTimer?.cancel();
    final started = scheduler.now();
    final rawTotal =
        (duration ?? const Duration(seconds: 2)).inMilliseconds;
    final total = rawTotal <= 0 ? 2000 : rawTotal;
    void tick() {
      if (_disposed || _state != G1State.s3) return;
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

  void _enterS4() {
    _generation++;
    final generation = _generation;
    _vocal = false;
    if (mode.wait <= 0) {
      _enterS5();
      return;
    }
    _state = G1State.s4;
    notifyListeners();
    _timer?.cancel();
    _timer = scheduler.schedule(Duration(seconds: mode.wait), () {
      if (_disposed || generation != _generation || _state != G1State.s4) {
        return;
      }
      _vocal = false;
      _enterS5();
    });
  }

  /// D1 发声确认按钮（仅 vocalConfirmButton=true 时有效）。
  void confirmVocal() {
    if (_state != G1State.s4 || !config.vocalConfirmButton) return;
    _timer?.cancel();
    _generation++;
    _vocal = true;
    unawaited(audio.playVoice(config.praiseVoice, queue: false, interrupt: true));
    _enterS5();
  }

  void _enterS5() {
    _generation++;
    _state = G1State.s5;
    notifyListeners();
    final giver = _giver;
    if (giver != null) {
      unawaited(audio.playVoice(giver.voice, queue: true));
    }
  }

  void continueFromS5() {
    if (_state != G1State.s5) return;
    final selected = _selected;
    final giver = _giver;
    if (selected == null || giver == null) return;
    _generation++;
    final event = GameEvent(
      ts: formatGameTimestamp(scheduler.now()),
      game: 'g1',
      level: mode.id,
      trial: _trial,
      stimulus: selected.id,
      result: GameResult.independent,
      prompt: 0,
      vocal: _vocal,
      vocalNote: '',
      durationMs: _durationMs,
      giver: giver.name,
      note: '',
    );
    unawaited(dataStore.appendEvent(event));
    _enterS6();
  }

  void _enterS6() {
    _generation++;
    final generation = _generation;
    _state = G1State.s6;
    notifyListeners();
    unawaited(audio.playReward(config.rewardSfx));
    _timer?.cancel();
    _timer = scheduler.schedule(const Duration(seconds: 10), () {
      if (_disposed || generation != _generation || _state != G1State.s6) {
        return;
      }
      if (_trial < config.trialsPerRound) {
        _trial++;
        _beginTrial();
      } else {
        _finishRound();
      }
    });
  }

  void _finishRound() {
    onRoundFinished();
  }

  /// 点年糕重听当前题语音（不改变事件/状态）。
  void replayPrompt() {
    if (_state != G1State.s2 && _state != G1State.s2w) return;
    unawaited(audio.playVoice(config.askVoice, queue: false, interrupt: true));
  }

  void startDemo(VoidCallback onDone) {
    cancelDemo();
    _demoActive = true;
    final generation = ++_demoGeneration;
    final G1Item? demoItem;
    if (mode.special == 'no_option') {
      final pool = [...config.items]..shuffle(random);
      final take = pool.isEmpty
          ? 0
          : (mode.choices - 1).clamp(1, pool.length).toInt();
      final shown = pool.take(take).toList();
      demoItem = shown.isEmpty ? null : shown.first;
      _demoOptions = [
        ...shown.map((item) => G1Option(item: item, isNo: false)),
        G1Option(item: config.noCard, isNo: true),
      ]..shuffle(random);
    } else {
      final items = config.items;
      demoItem = items.isEmpty ? null : items[random.nextInt(items.length)];
      _demoOptions =
          items.map((item) => G1Option(item: item, isNo: false)).toList();
    }
    _demoItemId = demoItem?.id;
    _demoLabel = null;
    notifyListeners();
    playDemoNarration(
      audio: audio,
      settings: settings,
      voiceRef: mode.demoVoice,
      isCurrent: () => _isDemoCurrent(generation),
      onDone: () => _startDemoAnimation(generation, demoItem, onDone),
    );
  }

  bool _isDemoCurrent(int generation) =>
      !_disposed && _demoActive && generation == _demoGeneration;

  void _startDemoAnimation(
    int generation,
    G1Item? demoItem,
    VoidCallback onDone,
  ) {
    if (!_isDemoCurrent(generation)) return;
    void finish() {
      if (!_isDemoCurrent(generation)) return;
      cancelDemo();
      onDone();
    }

    if (demoItem == null) {
      _demoTimers.add(scheduler.schedule(const Duration(seconds: 2), finish));
      return;
    }
    final item = demoItem;
    if (!settings.demoVoiceEnabled) {
      _demoTimers.add(scheduler.schedule(const Duration(milliseconds: 800), () {
        if (!_isDemoCurrent(generation)) return;
        _demoLabel = '我想要${item.label}';
        notifyListeners();
      }));
      _demoTimers.add(
          scheduler.schedule(const Duration(milliseconds: 3000), finish));
      return;
    }
    unawaited(
      audio.playVoice(config.askVoice, queue: false, interrupt: true).then((_) {
        if (!_isDemoCurrent(generation)) return;
        _demoLabel = '我想要${item.label}';
        notifyListeners();
        if (item.voice.isEmpty) {
          _demoTimers.add(
              scheduler.schedule(const Duration(milliseconds: 1200), finish));
          return;
        }
        unawaited(
          audio
              .playVoice(item.voice, queue: false, interrupt: true)
              .then((_) {
            if (!_isDemoCurrent(generation)) return;
            _demoTimers.add(
                scheduler.schedule(const Duration(milliseconds: 800), finish));
          }),
        );
      }),
    );
  }

  void cancelDemo() {
    _demoGeneration++;
    for (final timer in _demoTimers) {
      timer.cancel();
    }
    _demoTimers.clear();
    if (!_demoActive) return;
    _demoActive = false;
    _demoItemId = null;
    _demoLabel = null;
    _demoOptions = const [];
    audio.stopVoice();
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _waitTickTimer?.cancel();
    _highlightTimer?.cancel();
    for (final timer in _demoTimers) {
      timer.cancel();
    }
    _demoTimers.clear();
    super.dispose();
  }
}
