import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/audio/game_audio.dart';
import '../core/config/g4_config.dart';
import '../core/config/game_settings.dart';
import '../core/data/game_data_store.dart';
import '../core/data/game_event.dart';
import '../core/data/game_progress.dart';
import '../core/data/game_progress_store.dart';
import '../core/lifecycle/demo_narration.dart';
import '../core/lifecycle/game_scheduler.dart';
import '../core/stage/game_stage.dart';

enum G4Step { select, cut, cook, blow, feed, done }

/// g4 设计坐标布局与判定参数（表 15 参数量级）。
class G4Layout {
  static const Rect foodCardRect = Rect.fromLTWH(780, 360, 360, 360);
  static const Rect huihuiRect = Rect.fromLTWH(1392, 300, 480, 480);
  static const Rect potStartRect = Rect.fromLTWH(360, 560, 300, 300);
  static const Rect stoveRect = Rect.fromLTWH(1020, 560, 320, 320);
  static const double cutLineHalfLength = 144; // 卡宽 80% = 288
  static const double cutBandHalfWidth = 40;
  static const double minCutTravel = 230.4; // 288 × 0.8

  static Rect huihuiMouthRect() {
    final h = huihuiRect;
    final cx = h.center.dx;
    final base = Rect.fromLTRB(
      cx - h.width * 0.35,
      h.top + h.height * 0.10,
      cx + h.width * 0.35,
      h.top + h.height * 0.50,
    );
    return inflateByPercent(base, 0.20);
  }
}

/// g4 照顾年糕：五步固定流程 选食物→切食物→煮一煮→吹一吹→喂年糕。
class G4Controller extends ChangeNotifier {
  G4Controller({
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
  }) : random = random ?? Random();

  final G4Config config;
  final G4LevelConfig level;
  final GameProgress initialProgress;
  final GameScheduler scheduler;
  final GameAudio audio;
  final GameDataStore dataStore;
  final GameProgressStore progressStore;
  final GameSettings settings;
  final VoidCallback onRoundFinished;
  final Random random;

  G4Step _step = G4Step.select;
  G4Food? _selectedFood;
  G4Food? _targetFood;
  bool _step1Wrong = false;
  bool _transitioning = false;
  DateTime? _stepStartAt;
  final List<GameEvent> _roundEvents = [];
  bool _disposed = false;
  int _generation = 0;
  int _wobbleTargetToken = 0;
  int _reboundToken = 0;
  int _step1HintToken = 0;
  bool _cutting = false;
  final List<Offset> _cutSamples = [];
  double _cutTravel = 0;
  bool _cooking = false;
  bool _potSnapped = false;
  int _boilElapsedMs = 0;
  bool _blowing = false;
  int _blowMs = 0;
  bool _feedCelebrating = false;
  GameTimer? _transitionTimer;
  GameTimer? _boilTimer;
  GameTimer? _blowTimer;
  final List<GameTimer> _demoTimers = [];
  bool _demoActive = false;
  int _demoFlowIndex = 0;
  bool _demoFoodPulse = false;
  int _demoGeneration = 0;

  G4Step get step => _step;
  int get stepNumber => _step.index + 1;
  G4Food? get selectedFood => _selectedFood;
  String? get targetFoodId => _targetFood?.id;
  bool get step1WrongOccurred => _step1Wrong;
  bool get transitioning => _transitioning;
  bool get cutting => _cutting;
  bool get cooking => _cooking;
  bool get potSnapped => _potSnapped;
  double get boilProgress {
    final total = config.boilSeconds * 1000;
    if (total <= 0) return 1;
    return (_boilElapsedMs / total).clamp(0.0, 1.0).toDouble();
  }

  bool get blowing => _blowing;
  double get blowProgress {
    if (config.blowHoldMs <= 0) return 1;
    return (_blowMs / config.blowHoldMs).clamp(0.0, 1.0).toDouble();
  }

  bool get feedCelebrating => _feedCelebrating;
  int get wobbleTargetToken => _wobbleTargetToken;
  int get reboundToken => _reboundToken;
  int get step1HintToken => _step1HintToken;
  bool get step1CueVisible =>
      level.mode == 'listen_choose_step1' && level.step1Cue;
  bool get showFlowChart =>
      level.flowChart == 'on' ||
      (level.flowChart == 'half_then_off' && _step.index <= 1);
  bool get demoActive => _demoActive;
  int get demoFlowIndex => _demoFlowIndex;
  bool get demoFoodPulse => _demoFoodPulse;

  void startTrial() {
    _roundEvents.clear();
    _selectedFood = null;
    _step1Wrong = false;
    _feedCelebrating = false;
    _targetFood = level.mode == 'listen_choose_step1' && config.foods.isNotEmpty
        ? config.foods[random.nextInt(config.foods.length)]
        : null;
    _step = G4Step.select;
    _enterStep();
  }

  void _enterStep() {
    _generation++;
    _stepStartAt = scheduler.now();
    _transitioning = false;
    _cutting = false;
    _cutSamples.clear();
    _cutTravel = 0;
    _boilTimer?.cancel();
    _boilTimer = null;
    _boilElapsedMs = 0;
    _potSnapped = false;
    _cooking = false;
    _blowTimer?.cancel();
    _blowTimer = null;
    _blowMs = 0;
    _blowing = false;
    notifyListeners();
  }

  void selectFood(String foodId) {
    if (_stepStartAt == null) return;
    if (_transitioning || _step != G4Step.select) return;
    final food = config.foodById(foodId);
    if (food == null) return;
    if (level.mode == 'listen_choose_step1' &&
        _targetFood != null &&
        food.id != _targetFood!.id) {
      _step1Wrong = true;
      _wobbleTargetToken++;
      notifyListeners();
      return;
    }
    _selectedFood = food;
    unawaited(audio.playSfx(config.sfx['select'] ?? 'sfx_ding.wav'));
    final prompted = level.mode == 'listen_choose_step1' && _step1Wrong;
    _completeStep(prompted: prompted, promptLevel: prompted ? 1 : 0);
  }

  /// L1 单步简化：步骤 2–5 点主目标区域即完成。
  void singleTapStep() {
    if (level.mode != 'single_click_all' || _transitioning) return;
    switch (_step) {
      case G4Step.select:
        break;
      case G4Step.cut:
        unawaited(audio.playSfx(config.sfx['cut'] ?? 'sfx_cut.wav'));
        _completeStep();
        break;
      case G4Step.cook:
        unawaited(audio.playSfx(config.sfx['boil'] ?? 'sfx_boil.wav'));
        _completeStep();
        break;
      case G4Step.blow:
        unawaited(audio.playSfx(config.sfx['blow'] ?? 'sfx_blow.wav'));
        _completeStep();
        break;
      case G4Step.feed:
        _completeStep();
        break;
      case G4Step.done:
        break;
    }
  }

  void beginCutDrag(Offset point) {
    if (_transitioning ||
        _step != G4Step.cut ||
        level.mode == 'single_click_all') {
      return;
    }
    _cutting = true;
    _cutSamples.clear();
    _cutTravel = 0;
    _cutSamples.add(point);
    notifyListeners();
  }

  void updateCutDrag(Offset point) {
    if (!_cutting || _transitioning || _step != G4Step.cut) return;
    if (_cutSamples.isNotEmpty) {
      _cutTravel += (point - _cutSamples.last).distance;
    }
    _cutSamples.add(point);
    notifyListeners();
  }

  void endCutDrag() {
    if (!_cutting || _transitioning || _step != G4Step.cut) return;
    _cutting = false;
    final success = _cutCriteriaMet();
    _cutSamples.clear();
    _cutTravel = 0;
    if (success) {
      unawaited(audio.playSfx(config.sfx['cut'] ?? 'sfx_cut.wav'));
      _completeStep();
    } else {
      notifyListeners();
    }
  }

  bool _cutCriteriaMet() {
    if (_cutSamples.length < 2) return false;
    if (_cutTravel < G4Layout.minCutTravel) return false;
    final center = G4Layout.foodCardRect.center;
    final x0 = center.dx - G4Layout.cutLineHalfLength;
    final x1 = center.dx + G4Layout.cutLineHalfLength;
    var inBand = 0;
    for (final sample in _cutSamples) {
      final inRange = sample.dx >= x0 && sample.dx <= x1;
      final vertical =
          (sample.dy - center.dy).abs() <= G4Layout.cutBandHalfWidth;
      if (inRange && vertical) inBand++;
    }
    return inBand * 5 >= _cutSamples.length * 4; // ≥80%
  }

  void endPotDrop(Offset center) {
    if (_transitioning ||
        _step != G4Step.cook ||
        level.mode == 'single_click_all' ||
        _cooking) {
      return;
    }
    if (!inflateByPercent(G4Layout.stoveRect, 0.20).contains(center)) {
      _reboundToken++;
      notifyListeners();
      return;
    }
    _potSnapped = true;
    _cooking = true;
    _boilElapsedMs = 0;
    notifyListeners();
    _startBoilTicker();
  }

  void _startBoilTicker() {
    _generation++;
    final generation = _generation;
    _boilTimer?.cancel();
    const tickMs = 50;
    void tick() {
      if (_disposed ||
          generation != _generation ||
          _step != G4Step.cook ||
          !_cooking) {
        return;
      }
      _boilElapsedMs += tickMs;
      final totalMs = config.boilSeconds * 1000;
      if (_boilElapsedMs >= totalMs) {
        _boilElapsedMs = totalMs;
        unawaited(audio.playSfx(config.sfx['boil'] ?? 'sfx_boil.wav'));
        _completeStep();
        return;
      }
      notifyListeners();
      _boilTimer =
          scheduler.schedule(const Duration(milliseconds: tickMs), tick);
    }

    _boilTimer =
        scheduler.schedule(const Duration(milliseconds: tickMs), tick);
  }

  void startBlowHold() {
    if (_transitioning ||
        _step != G4Step.blow ||
        level.mode == 'single_click_all' ||
        _blowing) {
      return;
    }
    _blowing = true;
    notifyListeners();
    _blowTimer?.cancel();
    _blowTimer =
        scheduler.schedule(const Duration(milliseconds: 50), _onBlowTick);
  }

  void stopBlowHold() {
    if (!_blowing) return;
    _blowing = false;
    notifyListeners();
  }

  void _onBlowTick() {
    if (_disposed || _step != G4Step.blow || _transitioning) return;
    const tickMs = 50;
    if (_blowing) {
      _blowMs += tickMs;
      if (_blowMs >= config.blowHoldMs) {
        _blowMs = config.blowHoldMs;
        _blowing = false;
        notifyListeners();
        unawaited(audio.playSfx(config.sfx['blow'] ?? 'sfx_blow.wav'));
        _completeStep();
        return;
      }
    } else {
      _blowMs -= tickMs ~/ 2; // 0.5 倍速度回落
      if (_blowMs < 0) _blowMs = 0;
    }
    notifyListeners();
    if (_blowing || _blowMs > 0) {
      _blowTimer = scheduler.schedule(
        const Duration(milliseconds: tickMs),
        _onBlowTick,
      );
    }
  }

  void endFeedDrop(Offset center) {
    if (_transitioning ||
        _step != G4Step.feed ||
        level.mode == 'single_click_all') {
      return;
    }
    if (!G4Layout.huihuiMouthRect().contains(center)) {
      _reboundToken++;
      notifyListeners();
      return;
    }
    _completeStep();
  }

  void tapHuihui() {
    if (level.mode == 'listen_choose_step1' && _step == G4Step.select) {
      _wobbleTargetToken++;
      _step1HintToken++;
      notifyListeners();
    }
  }

  void _completeStep({bool prompted = false, int promptLevel = 0}) {
    if (_transitioning) return;
    final completed = _step;
    if (completed == G4Step.done) return;
    final now = scheduler.now();
    _writeStepEvent(
      completed,
      now,
      prompted: prompted,
      promptLevel: promptLevel,
    );
    _transitioning = true;
    _generation++;
    final generation = _generation;
    if (completed == G4Step.feed) {
      _feedCelebrating = true;
      unawaited(audio.playSfx(config.sfx['chomp'] ?? 'sfx_chomp.wav'));
      unawaited(audio.playSfx(config.sfx['purr'] ?? 'sfx_purr.wav'));
      unawaited(audio.playSfx(config.sfx['heartBubble'] ?? 'sfx_heart.wav'));
      _step = G4Step.done;
      _transitioning = false;
      notifyListeners();
      _finishRound();
      return;
    }
    final next = G4Step.values[completed.index + 1];
    if (completed == G4Step.select) {
      _transitionTimer?.cancel();
      _transitionTimer = scheduler.schedule(
        const Duration(milliseconds: 400),
        () {
          if (_disposed || generation != _generation) return;
          _transitioning = false;
          _step = next;
          _enterStep();
        },
      );
      notifyListeners();
    } else {
      _transitioning = false;
      _step = next;
      _enterStep();
    }
  }

  void _writeStepEvent(
    G4Step step,
    DateTime now, {
    required bool prompted,
    required int promptLevel,
  }) {
    final event = GameEvent(
      ts: formatGameTimestamp(now),
      game: 'g4',
      level: level.id,
      trial: step.index + 1,
      stimulus: _stimulusFor(step),
      result: prompted ? GameResult.prompted : GameResult.independent,
      prompt: promptLevel,
      vocal: false,
      vocalNote: '',
      durationMs: now.difference(_stepStartAt!).inMilliseconds,
      giver: '',
      note: '',
    );
    _roundEvents.add(event);
    unawaited(dataStore.appendEvent(event));
  }

  String _stimulusFor(G4Step step) {
    switch (step) {
      case G4Step.select:
        return 'select';
      case G4Step.cut:
        return 'cut';
      case G4Step.cook:
        return 'cook';
      case G4Step.blow:
        return 'blow';
      case G4Step.feed:
        return 'feed';
      case G4Step.done:
        return '';
    }
  }

  void _finishRound() {
    _generation++;
    final updated = settleRoundProgress(
      levelIds: config.levelIds,
      current: GameProgress(
        levelId: level.id,
        streak: initialProgress.streak,
      ),
      roundCompleted: true,
    );
    unawaited(progressStore.save('g4', updated));
    onRoundFinished();
  }

  void startDemo(VoidCallback onDone) {
    cancelDemo();
    _demoActive = true;
    final generation = ++_demoGeneration;
    _demoFlowIndex = 0;
    _demoFoodPulse = false;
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

    for (var i = 1; i < 5; i++) {
      _demoTimers.add(scheduler.schedule(Duration(milliseconds: 600 * i), () {
        if (!_isDemoCurrent(generation)) return;
        _demoFlowIndex = i;
        notifyListeners();
      }));
    }
    _demoTimers.add(scheduler.schedule(const Duration(milliseconds: 3000), () {
      if (!_isDemoCurrent(generation)) return;
      _demoFoodPulse = true;
      notifyListeners();
    }));
    _demoTimers.add(scheduler.schedule(const Duration(milliseconds: 4000), finish));
  }

  void cancelDemo() {
    _demoGeneration++;
    for (final timer in _demoTimers) {
      timer.cancel();
    }
    _demoTimers.clear();
    if (!_demoActive) return;
    _demoActive = false;
    _demoFlowIndex = 0;
    _demoFoodPulse = false;
    audio.stopVoice();
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _transitionTimer?.cancel();
    _boilTimer?.cancel();
    _blowTimer?.cancel();
    for (final timer in _demoTimers) {
      timer.cancel();
    }
    _demoTimers.clear();
    super.dispose();
  }
}
