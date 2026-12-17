import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/features/games/core/config/game_config_repository.dart';
import 'package:ai4asd/features/games/core/config/game_settings.dart';
import 'package:ai4asd/features/games/core/games_providers.dart';
import 'package:ai4asd/features/games/home/game_mode_select_screen.dart';

import '../support/game_test_support.dart';

class _ControllableConfigRepository extends GameConfigRepository {
  _ControllableConfigRepository(Directory dir) : super(gamesDir: dir);

  final Completer<GameConfig> completer = Completer<GameConfig>();

  @override
  Future<GameConfig> load(String gameId) => completer.future;
}

/// 当前栈顶匹配路径（兼容 context.go 与 context.push）。
String _currentPath(GoRouter router) =>
    router.routerDelegate.currentConfiguration.matches.last.matchedLocation;

/// pump 模式选择页：/games 桩、/games/:gameId 选择页、/games/:gameId/:modeId 桩。
Future<GoRouter> _pumpPicker(
  WidgetTester tester,
  GameTestEnv env,
  String gameId, {
  GameConfigRepository? configRepository,
}) async {
  tester.view.physicalSize = const Size(1920, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  final router = GoRouter(
    initialLocation: '/games/$gameId',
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
        builder: (_, state) =>
            GameModeSelectScreen(gameId: state.pathParameters['gameId'] ?? ''),
      ),
      GoRoute(
        path: '/games/:gameId/:modeId',
        builder: (_, state) => Scaffold(
          body: Text(
            'shell-${state.pathParameters['gameId']}-'
            '${state.pathParameters['modeId']}',
          ),
        ),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        gameDocumentsDirProvider.overrideWithValue(env.gamesDir),
        gameConfigRepositoryProvider.overrideWithValue(
          configRepository ??
              GameConfigRepository(
                gamesDir: env.gamesDir,
                assetLoader: (key) async => File(key).readAsStringSync(),
              ),
        ),
        gameSchedulerProvider.overrideWithValue(env.scheduler),
        gameAudioProvider.overrideWithValue(env.audio),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pump();
  await flush();
  await tester.pump();
  await flush();
  await tester.pump(const Duration(milliseconds: 50));
  return router;
}

void main() {
  testWidgets('五个游戏卡片数量、名称顺序与 key 与配置一致', (tester) async {
    const expected = <String, List<(String, String)>>{
      'g1': [('pick', '选一选'), ('say', '说一说'), ('wait', '等一等'), ('no', '不要')],
      'g2': [
        ('tap', '点一点'),
        ('putin', '放一放'),
        ('color', '看颜色'),
        ('seq', '按顺序'),
        ('category', '分分类'),
      ],
      'g3': [('turn', '轮流戳泡泡'), ('wait', '等一等'), ('three', '三个人轮流')],
      'g4': [
        ('click', '点一点'),
        ('full', '做一做'),
        ('listen', '听指令'),
        ('flow', '记流程'),
      ],
      'g5': [('animals', '动物叫声'), ('song', '儿歌填词')],
    };
    for (final entry in expected.entries) {
      final gameId = entry.key;
      final env = GameTestEnv();
      addTearDown(env.dispose);
      final router = await _pumpPicker(tester, env, gameId);
      expect(_currentPath(router), '/games/$gameId');
      expect(find.byKey(const ValueKey('game-mode-back')), findsOneWidget);
      var lastX = double.negativeInfinity;
      for (final (modeId, label) in entry.value) {
        final card = find.byKey(ValueKey('game-mode-$gameId-$modeId'));
        expect(card, findsOneWidget, reason: '$gameId/$modeId');
        expect(
          find.descendant(of: card, matching: find.text(label)),
          findsOneWidget,
          reason: '$gameId/$modeId 名称',
        );
        final x = tester.getCenter(card).dx;
        expect(x, greaterThan(lastX), reason: '$gameId/$modeId 顺序');
        lastX = x;
      }
      final cards = find.byWidgetPredicate((w) {
        final key = w.key;
        return key is ValueKey<String> &&
            key.value.startsWith('game-mode-$gameId-');
      });
      expect(cards, findsNWidgets(entry.value.length), reason: gameId);
      await tester.pumpWidget(const SizedBox());
      await flush();
    }
  });

  testWidgets('点卡片播模式语音，语音播完后进入对应模式', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final router = await _pumpPicker(tester, env, 'g5');
    await tester.tap(find.byKey(const ValueKey('game-mode-g5-animals')));
    await tester.pump();
    expect(env.audio.voiceLog.last, 'voice_mode_animals.wav');
    expect(_currentPath(router), '/games/g5');
    // 语音已播 100ms（≥50ms 视为播完，而非资源缺失）。
    env.scheduler.advance(const Duration(milliseconds: 100));
    expect(_currentPath(router), '/games/g5');
    env.audio.completeNextVoice();
    await flush();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(_currentPath(router), '/games/g5/animals');
    expect(find.text('shell-g5-animals'), findsOneWidget);
  });

  testWidgets('语音未完成时切换卡片：只导航到最终选中的模式一次', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final router = await _pumpPicker(tester, env, 'g5');
    await tester.tap(find.byKey(const ValueKey('game-mode-g5-animals')));
    await tester.pump();
    expect(env.audio.voiceLog.last, 'voice_mode_animals.wav');
    expect(_currentPath(router), '/games/g5');
    env.scheduler.advance(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const ValueKey('game-mode-g5-song')));
    await tester.pump();
    expect(env.audio.voiceLog.last, 'voice_mode_song.wav');
    expect(_currentPath(router), '/games/g5');
    env.scheduler.advance(const Duration(milliseconds: 100));
    env.audio.completeAllVoices();
    await flush();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(_currentPath(router), '/games/g5/song');
    expect(find.text('shell-g5-song'), findsOneWidget);
    expect(
      router.routerDelegate.currentConfiguration.matches.length,
      2,
      reason: '只应 push 一次',
    );
  });

  testWidgets('同一卡片连点两次：语音完成后只导航一次', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final router = await _pumpPicker(tester, env, 'g5');
    final card = find.byKey(const ValueKey('game-mode-g5-animals'));
    await tester.tap(card);
    await tester.pump();
    env.scheduler.advance(const Duration(milliseconds: 100));
    await tester.tap(card);
    await tester.pump();
    expect(env.audio.voiceLog.last, 'voice_mode_animals.wav');
    expect(_currentPath(router), '/games/g5');
    env.scheduler.advance(const Duration(milliseconds: 100));
    env.audio.completeAllVoices();
    await flush();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(_currentPath(router), '/games/g5/animals');
    expect(find.text('shell-g5-animals'), findsOneWidget);
    expect(
      router.routerDelegate.currentConfiguration.matches.length,
      2,
      reason: '只应 push 一次',
    );
  });

  testWidgets('模式语音缺失（立即完成）：不立即导航，1.5 秒兜底后进入', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final router = await _pumpPicker(tester, env, 'g5');
    await tester.tap(find.byKey(const ValueKey('game-mode-g5-animals')));
    await tester.pump();
    await flush();
    await tester.pump();
    expect(_currentPath(router), '/games/g5');
    expect(find.text('shell-g5-animals'), findsNothing);
    env.scheduler.advance(const Duration(milliseconds: 1500));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(_currentPath(router), '/games/g5/animals');
    expect(find.text('shell-g5-animals'), findsOneWidget);
  });

  testWidgets('模式语音永不完成：1.5 秒兜底计时到点才导航', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final router = await _pumpPicker(tester, env, 'g5');
    await tester.tap(find.byKey(const ValueKey('game-mode-g5-animals')));
    await tester.pump();
    env.scheduler.advance(const Duration(milliseconds: 1499));
    await tester.pump();
    expect(_currentPath(router), '/games/g5');
    expect(find.byKey(const ValueKey('game-mode-g5-animals')), findsOneWidget);
    env.scheduler.advance(const Duration(milliseconds: 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(_currentPath(router), '/games/g5/animals');
    expect(find.text('shell-g5-animals'), findsOneWidget);
  });

  testWidgets('语音播放中点返回：回 /games，迟到语音完成不再导航', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final router = await _pumpPicker(tester, env, 'g5');
    await tester.tap(find.byKey(const ValueKey('game-mode-g5-animals')));
    await tester.pump();
    env.scheduler.advance(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const ValueKey('game-mode-back')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(_currentPath(router), '/games');
    expect(find.text('games-home-stub'), findsOneWidget);
    expect(env.audio.stopVoiceCalls, greaterThanOrEqualTo(1));
    env.audio.completeAllVoices();
    await flush();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(_currentPath(router), '/games');
    expect(find.text('games-home-stub'), findsOneWidget);
    expect(find.text('shell-g5-animals'), findsNothing);
  });

  testWidgets('未知 gameId：回 /games 不崩溃并写日志', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final router = await _pumpPicker(tester, env, 'unknown');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);
    expect(_currentPath(router), '/games');
    expect(find.text('games-home-stub'), findsOneWidget);
    final log = File('${env.gamesDir.path}/game_error.log');
    expect(log.existsSync(), isTrue);
    expect(log.readAsStringSync(), contains('未知游戏模式选择(unknown)'));
  });

  testWidgets('旧覆盖层配置缺 modes：回退单模式不崩溃', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final raw = jsonDecode(
      File('assets/games/config/g1.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    raw.remove('modes');
    raw['levels'] = [
      {'id': 'L1'},
    ];
    final cfgDir = Directory('${env.gamesDir.path}/config')
      ..createSync(recursive: true);
    File('${cfgDir.path}/g1.json').writeAsStringSync(jsonEncode(raw));
    final router = await _pumpPicker(tester, env, 'g1');
    expect(tester.takeException(), isNull);
    expect(_currentPath(router), '/games/g1');
    final card = find.byKey(const ValueKey('game-mode-g1-pick'));
    expect(card, findsOneWidget);
    expect(
      find.descendant(of: card, matching: find.text('选一选')),
      findsOneWidget,
    );
    final log = File('${env.gamesDir.path}/game_error.log').readAsStringSync();
    expect(log, contains('modes'));
  });

  testWidgets('加载抛异常：回 /games 不崩溃并写装配失败日志', (tester) async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final repo = _ControllableConfigRepository(env.gamesDir);
    final router = await _pumpPicker(tester, env, 'g1', configRepository: repo);
    expect(_currentPath(router), '/games/g1');
    expect(tester.binding.hasScheduledFrame, isFalse);
    // 首帧之后加载失败：必须由 catch 调度新帧，post-frame 跳转才会执行。
    repo.completer.completeError(StateError('picker boom'));
    await flush();
    expect(tester.takeException(), isNull);
    expect(
      tester.binding.hasScheduledFrame,
      isTrue,
      reason: '加载异常后必须调度新帧以执行 post-frame 跳转',
    );
    await tester.pump();
    await flush();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(_currentPath(router), '/games');
    expect(find.text('games-home-stub'), findsOneWidget);
    final log = File('${env.gamesDir.path}/game_error.log');
    expect(log.existsSync(), isTrue);
    expect(log.readAsStringSync(), contains('模式选择装配失败(g1)'));
  });
}
