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
import '../core/lifecycle/demo_narration.dart';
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

  /// 正确给到年糕后的物品：缩小并落在年糕下半身，避免挡住年糕的表情。
  static const double huihuiItemSize = 160;
  static final Offset huihuiItemCenter = Offset(
    huihuiRect.center.dx,
    huihuiRect.bottom - huihuiItemSize / 2 - 16,
  );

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

/// g2 听指令小管家：S1 播一遍指令 → S2 等待点选/拖拽 →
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
  int _reboundToken = 0;
  int _shakeToken = 0;
  String? _flyingItemId;
  bool _correctByDrag = false;
  Offset? _dropPosition;
  DateTime? _trialStartAt;
  bool _shakeDone = false;
  bool _replayDone = false;
  bool _disposed = false;
  int _generation = 0;
  GameTimer? _timer;
  final List<GameEvent> _roundEvents = [];
  final List<GameTimer> _demoTimers = [];
  bool _demoActive = false;
  G2Prompt? _demoPrompt;
  bool _demoShowGhost = false;
  int _demoGeneration = 0;
  int _demoGhostToken = 0;
  int _demoGhostStep = 0;

  G2State get state => _state;
  int get trial => _trial;
  G2Prompt? get prompt => _prompt;
  G2Prompt? get displayPrompt => _demoPrompt ?? _prompt;
  int get wrongCount => _wrongCount;
  bool get inGlow => _inGlow;
  int get seqStep => _seqStep;
  int get reboundToken => _reboundToken;
  int get shakeToken => _shakeToken;

  /// 本 trial 命中正确时实际点选/拖入的物品 id（S3 飞入动画使用）。
  String? get flyingItemId => _flyingItemId;

  /// 命中正确是否由拖拽入区触发：拖拽已把物品放到目标处，
  /// 不再从原位重播一遍飞入动画。
  bool get correctByDrag => _correctByDrag;

  /// 拖拽命中正确时的松手位置（设计坐标）；点选命中时为 null。
  Offset? get dropPosition => _dropPosition;
  bool get demoActive => _demoActive;
  bool get demoShowGhost => _demoShowGhost;
  int get demoGhostToken => _demoGhostToken;
  int get demoGhostStep => _demoGhostStep;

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
    _flyingItemId = null;
    _correctByDrag = false;
    _dropPosition = null;
    _trialStartAt = scheduler.now();
    _generation++;
    final generation = _generation;
    notifyListeners();
    unawaited(
      audio.playVoice(prompt.voiceRef, queue: false, interrupt: true).then((_) {
        if (_disposed ||
            generation != _generation ||
            _state != G2State.s1) {
          return;
        }
        _state = G2State.s2;
        notifyListeners();
      }),
    );
  }

  /// 点年糕重播当前指令一遍，不改变 prompt/wrongCount。
  void replayPrompt() {
    if (_state != G2State.s2 || _prompt == null) return;
    unawaited(
      audio.playVoice(_prompt!.voiceRef, queue: false, interrupt: true),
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
          _enterS3(itemId);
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
        _enterS3(itemId);
      } else {
        _enterS3b();
      }
      return;
    }
    if (itemId == p.targetIds.first) {
      _enterS3(itemId);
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
          _enterS3(itemId, byDrag: true, dropPosition: dropPosition);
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
        _enterS3(itemId, byDrag: true, dropPosition: dropPosition);
        return G2DropResult.accepted;
      }
      _enterS3b();
      return G2DropResult.wrong;
    }
    if (itemId == p.targetIds.first) {
      _enterS3(itemId, byDrag: true, dropPosition: dropPosition);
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

  void _enterS3(
    String itemId, {
    bool byDrag = false,
    Offset? dropPosition,
  }) {
    _generation++;
    final generation = _generation;
    _flyingItemId = itemId;
    _correctByDrag = byDrag;
    _dropPosition = byDrag ? dropPosition : null;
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
    _state = G2State.s3;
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
    final generation = ++_demoGeneration;
    final prompt = _builder.build(level, onIssue: _log);
    _demoPrompt = prompt;
    _demoShowGhost = false;
    _demoGhostStep = 0;
    notifyListeners();
    playDemoNarration(
      audio: audio,
      settings: settings,
      voiceRef: level.demoVoice,
      isCurrent: () => _isDemoCurrent(generation),
      onDone: () => _startDemoAnimation(generation, prompt, onDone),
    );
  }

  bool _isDemoCurrent(int generation) =>
      !_disposed && _demoActive && generation == _demoGeneration;

  void _startDemoAnimation(
    int generation,
    G2Prompt? prompt,
    VoidCallback onDone,
  ) {
    if (!_isDemoCurrent(generation)) return;
    void finish() {
      if (!_isDemoCurrent(generation)) return;
      cancelDemo();
      onDone();
    }

    if (prompt == null) {
      // 无题可演示时不显示幽灵手指，2 秒后结束。
      _demoTimers.add(scheduler.schedule(const Duration(seconds: 2), finish));
      return;
    }
    if (settings.demoVoiceEnabled) {
      // 指令播完后再演示动作，避免语音和示范同时抢注意力。
      unawaited(
        audio.playVoice(prompt.voiceRef, queue: false, interrupt: true).then((_) {
          if (!_isDemoCurrent(generation)) return;
          _beginGhost(generation, prompt, onDone);
        }),
      );
    } else {
      _demoTimers.add(scheduler.schedule(
        const Duration(milliseconds: 800),
        () => _beginGhost(generation, prompt, onDone),
      ));
    }
  }

  void _beginGhost(int generation, G2Prompt prompt, VoidCallback onDone) {
    if (!_isDemoCurrent(generation)) return;
    _demoShowGhost = true;
    _demoGhostToken++;
    _demoGhostStep = 0;
    notifyListeners();
    const dragMs = 1800;
    const tapMs = 1200;
    const holdMs = 600;
    const gapMs = 200;
    void finish() {
      if (!_isDemoCurrent(generation)) return;
      cancelDemo();
      onDone();
    }

    final twoStep =
        prompt.drag && prompt.action == 'seq' && prompt.targetIds.length >= 2;
    if (twoStep) {
      _demoTimers.add(scheduler.schedule(
        const Duration(milliseconds: dragMs + gapMs),
        () {
          if (!_isDemoCurrent(generation)) return;
          _demoGhostStep = 1;
          _demoGhostToken++;
          notifyListeners();
        },
      ));
      _demoTimers.add(scheduler.schedule(
        const Duration(milliseconds: dragMs + gapMs + dragMs + holdMs),
        finish,
      ));
      return;
    }
    final totalMs = (prompt.drag ? dragMs : tapMs) + holdMs;
    _demoTimers.add(scheduler.schedule(Duration(milliseconds: totalMs), finish));
  }

  void cancelDemo() {
    _demoGeneration++;
    for (final timer in _demoTimers) {
      timer.cancel();
    }
    _demoTimers.clear();
    if (!_demoActive) return;
    _demoActive = false;
    _demoPrompt = null;
    _demoShowGhost = false;
    _demoGhostStep = 0;
    audio.stopVoice();
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    for (final timer in _demoTimers) {
      timer.cancel();
    }
    _demoTimers.clear();
    super.dispose();
  }
}
