import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/features/games/core/data/game_event.dart';
import 'package:ai4asd/features/games/core/data/game_progress.dart';
import 'package:ai4asd/features/games/core/data/game_progress_store.dart';

GameEvent _event({
  GameResult result = GameResult.independent,
  bool vocal = false,
}) {
  return GameEvent(
    ts: '2026-12-20T15:30:21',
    game: 'g1',
    level: 'L1',
    trial: 1,
    stimulus: 'bubble',
    result: result,
    prompt: 0,
    vocal: vocal,
    durationMs: 1000,
  );
}

void main() {
  late Directory dir;
  late GameProgressStore store;
  final errors = <String>[];

  setUp(() {
    errors.clear();
    dir = Directory.systemTemp.createTempSync('ai4asd_progress_');
    store = GameProgressStore(gamesDir: dir, onError: errors.add);
  });

  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('默认进度与读写 round-trip', () async {
    final initial = await store.load('g1', defaultLevelId: 'L1');
    expect(initial, const GameProgress(levelId: 'L1', streak: 0));
    await store.save('g1', const GameProgress(levelId: 'L2', streak: 2));
    await store.save('g2', const GameProgress(levelId: 'L3'));
    expect(await store.load('g1', defaultLevelId: 'L1'),
        const GameProgress(levelId: 'L2', streak: 2));
    expect(await store.load('g2', defaultLevelId: 'L1'),
        const GameProgress(levelId: 'L3', streak: 0));
  });

  test('损坏文件回退默认并回调错误', () async {
    File('${dir.path}/progress.json').writeAsStringSync('{broken');
    final p = await store.load('g1', defaultLevelId: 'L1');
    expect(p, const GameProgress(levelId: 'L1'));
    expect(errors, isNotEmpty);
  });

  test('g1 streak 过关与跨轮累计', () {
    final pass = settleRoundProgress(
      levelIds: ['L1', 'L2', 'L3', 'L4', 'L5'],
      current: const GameProgress(levelId: 'L1', streak: 0),
      roundCompleted: true,
      passType: 'streak',
      passCount: 3,
      roundEvents: [_event(), _event(), _event(), _event()],
    );
    expect(pass, const GameProgress(levelId: 'L2'));

    final fail = settleRoundProgress(
      levelIds: ['L1', 'L2', 'L3', 'L4', 'L5'],
      current: const GameProgress(levelId: 'L3', streak: 3),
      roundCompleted: true,
      passType: 'streak',
      passCount: 5,
      roundEvents: [_event()],
    );
    expect(fail, const GameProgress(levelId: 'L3', streak: 4));

    final reset = settleRoundProgress(
      levelIds: ['L1', 'L2', 'L3', 'L4', 'L5'],
      current: const GameProgress(levelId: 'L3', streak: 4),
      roundCompleted: true,
      passType: 'streak',
      passCount: 5,
      roundEvents: [
        _event(),
        _event(result: GameResult.prompted),
        _event(),
      ],
    );
    expect(reset, const GameProgress(levelId: 'L3', streak: 1));

    final crossRound = settleRoundProgress(
      levelIds: ['L1', 'L2', 'L3', 'L4', 'L5'],
      current: const GameProgress(levelId: 'L3', streak: 4),
      roundCompleted: true,
      passType: 'streak',
      passCount: 5,
      roundEvents: [_event()],
    );
    expect(crossRound, const GameProgress(levelId: 'L4', streak: 0));
  });

  test('g1 vocal_or_calm 与 parent_judge 过关规则', () {
    final vocalPass = settleRoundProgress(
      levelIds: ['L1', 'L2', 'L3'],
      current: const GameProgress(levelId: 'L2'),
      roundCompleted: true,
      passType: 'vocal_or_calm',
      roundEvents: [_event(vocal: true)],
    );
    expect(vocalPass.levelId, 'L3');

    final calmPass = settleRoundProgress(
      levelIds: ['L1', 'L2', 'L3'],
      current: const GameProgress(levelId: 'L2'),
      roundCompleted: true,
      passType: 'vocal_or_calm',
      trialsPerRound: 4,
      roundEvents: [_event(), _event(), _event(), _event()],
    );
    expect(calmPass.levelId, 'L3');

    final judgePass = settleRoundProgress(
      levelIds: ['L1', 'L2', 'L3', 'L4', 'L5'],
      current: const GameProgress(levelId: 'L4'),
      roundCompleted: true,
      passType: 'parent_judge',
      roundEvents: [_event()],
    );
    expect(judgePass, const GameProgress(levelId: 'L5'));
  });

  test('中途退出不结算；g2–g5 完成一轮即过关且末关封顶', () {
    final unchanged = settleRoundProgress(
      levelIds: ['L1', 'L2'],
      current: const GameProgress(levelId: 'L1', streak: 2),
      roundCompleted: false,
    );
    expect(unchanged, const GameProgress(levelId: 'L1', streak: 2));

    final g2 = settleRoundProgress(
      levelIds: ['L1', 'L2', 'L3'],
      current: const GameProgress(levelId: 'L1'),
      roundCompleted: true,
    );
    expect(g2.levelId, 'L2');

    final capped = settleRoundProgress(
      levelIds: ['L1', 'L2'],
      current: const GameProgress(levelId: 'L2'),
      roundCompleted: true,
    );
    expect(capped.levelId, 'L2');
  });
}
