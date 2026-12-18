import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:ai4asd/features/games/core/assets/game_asset_resolver.dart';
import 'package:ai4asd/features/games/core/audio/audioplayers_game_audio.dart';
import 'package:ai4asd/features/games/core/audio/game_audio.dart';
import 'package:ai4asd/features/games/core/config/game_config_repository.dart';
import 'package:ai4asd/features/games/core/config/game_settings.dart';
import 'package:ai4asd/features/games/core/data/game_data_store.dart';
import 'package:ai4asd/features/games/core/data/game_event.dart';
import 'package:ai4asd/features/games/core/games_providers.dart';
import 'package:ai4asd/features/games/core/lifecycle/game_scheduler.dart';
import 'package:ai4asd/features/games/core/lifecycle/game_shell_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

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

  @override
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

class FakeGameAudioBackend implements GameAudioBackend {
  final Map<String, void Function()?> _callbacks = {};
  final List<Map<String, Object?>> played = [];
  final List<String> paused = [];
  final List<String> resumed = [];
  final List<String> stopped = [];
  final List<Map<String, Object?>> volumeCalls = [];
  final Map<String, double> lastRate = {};
  Duration? durationValue = const Duration(seconds: 2);
  bool failAll = false;
  final Set<String> failKeys = {};

  /// 按 assetKey 延迟 play 完成：测试异步平台通道时序。
  final Map<String, Completer<void>> playGates = {};

  void complete(String channel) => _callbacks[channel]?.call();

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
    if (failAll || failKeys.contains(assetKey)) {
      throw StateError('missing or broken asset $assetKey');
    }
    final gate = playGates[assetKey];
    if (gate != null) await gate.future;
    played.add({
      'channel': channel,
      'key': assetKey,
      'volume': volume,
      'rate': rate,
      'position': position,
    });
  }

  @override
  Future<Duration?> duration(String channel) async => durationValue;

  @override
  Future<void> stop(String channel) async => stopped.add(channel);

  @override
  Future<void> pause(String channel) async => paused.add(channel);

  @override
  Future<void> resume(String channel) async => resumed.add(channel);

  @override
  Future<void> setPlaybackRate(String channel, double rate) async {
    lastRate[channel] = rate;
  }

  @override
  Future<void> setVolume(String channel, double volume) async {
    volumeCalls.add({'channel': channel, 'volume': volume});
  }

  @override
  Future<void> dispose() async {}
}

/// 游戏控制器/界面测试用假音频：手动 complete 或 autoComplete 立即完成。
class FakeGameAudio implements GameAudio {
  bool autoCompleteVoice = false;
  bool autoCompleteSegments = false;
  bool sfxEnabled = true;
  int voiceVolume = 70;
  @override
  Duration? lastVoiceDuration = const Duration(seconds: 2);
  @override
  String? lastVoiceRef;

  /// 按 ref 配置该条语音的时长（未配置时沿用 [lastVoiceDuration]），
  /// 用于区分上一段语音与当前语音的时长。
  final Map<String, Duration?> voiceDurations = {};
  final List<String> voiceLog = [];
  final List<({String ref, bool queue, bool interrupt})> voiceCalls = [];
  final List<String> sfxLog = [];
  final List<String> rewardLog = [];
  final List<String> segmentLog = [];
  int stopVoiceCalls = 0;
  int stopAllCalls = 0;
  int pauseAllCalls = 0;
  int resumeAllCalls = 0;
  int replayVoiceCalls = 0;
  int replaySfxCalls = 0;
  final List<Completer<void>> _voicePending = [];
  final List<Completer<void>> _segmentPending = [];

  @override
  Future<void> playVoice(
    String ref, {
    bool queue = true,
    bool interrupt = false,
    void Function(Duration? duration)? onStarted,
  }) {
    voiceLog.add(ref);
    voiceCalls.add((ref: ref, queue: queue, interrupt: interrupt));
    lastVoiceRef = ref;
    final duration = voiceDurations.containsKey(ref)
        ? voiceDurations[ref]
        : lastVoiceDuration;
    lastVoiceDuration = duration;
    onStarted?.call(duration);
    if (autoCompleteVoice) return Future.value();
    final completer = Completer<void>();
    _voicePending.add(completer);
    return completer.future;
  }

  void completeNextVoice() {
    if (_voicePending.isNotEmpty) {
      final c = _voicePending.removeAt(0);
      if (!c.isCompleted) c.complete();
    }
  }

  void completeAllVoices() {
    for (final c in _voicePending) {
      if (!c.isCompleted) c.complete();
    }
    _voicePending.clear();
  }

  @override
  Future<void> playVoiceSegment(
    String ref, {
    required int startMs,
    int? endMs,
    double playbackRate = 1.0,
  }) {
    segmentLog.add('$ref:$startMs-${endMs ?? 'end'}@$playbackRate');
    if (autoCompleteSegments) return Future.value();
    final completer = Completer<void>();
    _segmentPending.add(completer);
    return completer.future;
  }

  void completeNextSegment() {
    if (_segmentPending.isNotEmpty) {
      final c = _segmentPending.removeAt(0);
      if (!c.isCompleted) c.complete();
    }
  }

  void completeAllSegments() {
    for (final c in _segmentPending) {
      if (!c.isCompleted) c.complete();
    }
    _segmentPending.clear();
  }

  @override
  Future<void> playSfx(String ref, {bool bypassDedupe = false}) async {
    if (!sfxEnabled) return;
    sfxLog.add(ref);
  }

  @override
  Future<void> playReward(String ref) async => rewardLog.add(ref);

  @override
  void stopVoice() => stopVoiceCalls++;

  @override
  void stopAll() => stopAllCalls++;

  @override
  void replayLastVoice() {
    replayVoiceCalls++;
    final ref = lastVoiceRef;
    if (ref != null) {
      playVoice(ref, queue: false, interrupt: true);
    }
  }

  @override
  Future<void> replayLastSfx() async => replaySfxCalls++;

  @override
  Future<void> pauseAll() async => pauseAllCalls++;

  @override
  Future<void> resumeAll() async => resumeAllCalls++;

  @override
  void setVoiceVolume(int volume) => voiceVolume = volume;

  @override
  void setSfxEnabled(bool enabled) => sfxEnabled = enabled;

  @override
  Future<void> dispose() async {}
}

/// 控制器/Widget 测试公共环境：临时目录 + 手动调度器 + 假音频 + 随机种子。
class GameTestEnv {
  GameTestEnv({DateTime? start}) {
    gamesDir = Directory.systemTemp.createTempSync('ai4asd_games_env_');
    scheduler = ManualGameScheduler(start: start);
    audio = FakeGameAudio();
  }

  late final Directory gamesDir;
  late final ManualGameScheduler scheduler;
  late final FakeGameAudio audio;
  final Random random = Random(7);
  final GameSettings settings = const GameSettings();
  late final GameAssetResolver resolver = GameAssetResolver(gamesDir: gamesDir);
  late final GameDataStore dataStore = GameDataStore(gamesDir: gamesDir);

  Future<GameConfig> loadConfig(String gameId, {String? overrideText}) async {
    if (overrideText != null) {
      final cfgDir = Directory('${gamesDir.path}${Platform.pathSeparator}config')
        ..createSync(recursive: true);
      File('${cfgDir.path}${Platform.pathSeparator}$gameId.json')
          .writeAsStringSync(overrideText);
    }
    final repo = GameConfigRepository(
      gamesDir: gamesDir,
      assetLoader: (key) async => File(key).readAsStringSync(),
    );
    return repo.load(gameId);
  }

  List<GameEvent> readEvents(DateTime day) {
    final file = File(
      '${gamesDir.path}${Platform.pathSeparator}events'
      '${Platform.pathSeparator}${_dayString(day)}.json',
    );
    if (!file.existsSync()) return const [];
    final decoded = jsonDecode(file.readAsStringSync()) as List;
    return decoded
        .cast<Map<String, dynamic>>()
        .map(GameEvent.fromJson)
        .toList();
  }

  List<GameEvent> get todayEvents => readEvents(scheduler.now());

  String _dayString(DateTime time) =>
      '${time.year.toString().padLeft(4, '0')}-'
      '${time.month.toString().padLeft(2, '0')}-'
      '${time.day.toString().padLeft(2, '0')}';

  void dispose() {
    scheduler.dispose();
    try {
      gamesDir.deleteSync(recursive: true);
    } catch (_) {}
  }
}

Future<GoRouter> pumpGameShell(
  WidgetTester tester, {
  required String initialLocation,
  required Directory gamesDir,
  required GameScheduler scheduler,
  required GameAudio audio,
  required AssetTextLoader assetLoader,
  Random? random,
  GoRouter? router,
  GameConfigRepository? configRepository,
}) async {
  final appRouter = router ??
      GoRouter(
        initialLocation: initialLocation,
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(body: Text('training-home')),
          ),
          GoRoute(
            path: '/games',
            builder: (_, _) => const Scaffold(body: Text('games-home-stub')),
          ),
          GoRoute(
            path: '/games/:gameId',
            builder: (_, state) => Scaffold(
              body: Text(
                'mode-select-stub-${state.pathParameters['gameId']}',
              ),
            ),
          ),
          GoRoute(
            path: '/games/:gameId/:modeId',
            builder: (_, state) => GameShellScreen(
              gameId: state.pathParameters['gameId'] ?? '',
              modeId: state.pathParameters['modeId'] ?? '',
            ),
          ),
        ],
      );
  await tester.pumpWidget(ProviderScope(
    overrides: [
      gameDocumentsDirProvider.overrideWithValue(gamesDir),
      gameConfigRepositoryProvider.overrideWithValue(
        configRepository ??
            GameConfigRepository(gamesDir: gamesDir, assetLoader: assetLoader),
      ),
      gameSchedulerProvider.overrideWithValue(scheduler),
      gameAudioProvider.overrideWithValue(audio),
      gameRandomProvider.overrideWithValue(random ?? Random(1)),
    ],
    child: MaterialApp.router(routerConfig: appRouter),
  ));
  await tester.pump();
  await flush();
  await tester.pump();
  await flush();
  await tester.pump(const Duration(milliseconds: 50));
  return appRouter;
}
