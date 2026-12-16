import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/features/games/core/config/g5_config.dart';
import 'package:ai4asd/features/games/core/data/game_event.dart';
import 'package:ai4asd/features/games/core/data/game_progress.dart';
import 'package:ai4asd/features/games/g5/g5_controller.dart';

import '../support/game_test_support.dart';

Future<G5Controller> _make(
  GameTestEnv env, {
  String levelId = 'L1',
  String? overrideText,
  void Function()? onFinished,
}) async {
  final config =
      await env.loadConfig('g5', overrideText: overrideText) as G5Config;
  final level = config.levelById(levelId);
  return G5Controller(
    config: config,
    level: level,
    initialProgress: GameProgress(levelId: level.id),
    scheduler: env.scheduler,
    audio: env.audio,
    dataStore: env.dataStore,
    progressStore: env.progressStore,
    settings: env.settings,
    random: Random(3),
    onRoundFinished: onFinished ?? () {},
  );
}

void main() {
  test('A 模式：点动物→叫声→等待→确认→事件 independent/vocal=true', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, levelId: 'L1');
    addTearDown(c.dispose);
    c.startTrial();
    expect(c.state, G5State.a1);
    expect(c.activeAnimals.length, 4);
    c.tapAnimal('cat');
    expect(c.state, G5State.a2);
    expect(c.currentAnimal!.id, 'cat');
    expect(env.audio.voiceLog.last, c.currentAnimal!.callSound);
    env.scheduler.advance(const Duration(milliseconds: 500));
    env.audio.completeNextVoice();
    await flush();
    expect(c.state, G5State.a3);
    env.scheduler.advance(const Duration(seconds: 5));
    expect(c.showPraiseHint, isFalse);
    env.scheduler.advance(const Duration(seconds: 1));
    expect(c.showPraiseHint, isTrue);
    c.confirmYes();
    expect(c.state, G5State.a4);
    expect(env.audio.sfxLog, contains('sfx_correct.wav'));
    expect(env.audio.voiceLog, contains('voice_g5_yes_01.wav'));
    env.scheduler.advance(const Duration(seconds: 2));
    await flush();
    final event = env.todayEvents.single;
    expect(event.game, 'g5');
    expect(event.level, 'L1');
    expect(event.trial, 1);
    expect(event.stimulus, 'cat');
    expect(event.result, GameResult.independent);
    expect(event.prompt, 0);
    expect(event.vocal, isTrue);
    expect(event.durationMs, 6500);
    expect(c.completedAnimalIds, contains('cat'));
    expect(c.state, G5State.a1);
  });

  test('A 模式：叫声 future 挂起时 1200ms 兜底进入 A3', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, levelId: 'L1');
    addTearDown(c.dispose);
    c.startTrial();
    c.tapAnimal('cat');
    expect(c.state, G5State.a2);
    env.scheduler.advance(const Duration(milliseconds: 1199));
    expect(c.state, G5State.a2);
    env.scheduler.advance(const Duration(milliseconds: 1));
    expect(c.state, G5State.a3);
    // 迟到的 voice future 完成不应重复推进。
    env.audio.completeNextVoice();
    await flush();
    expect(c.state, G5State.a3);
  });

  test('A 模式：完成全部启用动物后进 Reward 回调并推进 L2', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    var finished = 0;
    final c = await _make(env, levelId: 'L1', onFinished: () => finished++);
    addTearDown(c.dispose);
    c.startTrial();
    for (final id in ['cat', 'dog', 'duck', 'sheep']) {
      c.tapAnimal(id);
      await flush();
      env.scheduler.advance(const Duration(milliseconds: 1200));
      await flush();
      expect(c.state, G5State.a3);
      c.confirmYes();
      env.scheduler.advance(const Duration(seconds: 2));
      await flush();
    }
    expect(finished, 1);
    expect(c.state, G5State.done);
    final events = env.todayEvents;
    expect(events.length, 4);
    expect(events.map((e) => e.trial).toList(), [1, 2, 3, 4]);
    expect(events.map((e) => e.stimulus).toList(),
        ['cat', 'dog', 'duck', 'sheep']);
    expect(events.every((e) => e.vocal), isTrue);
    final progress =
        await env.progressStore.load('g5', defaultLevelId: 'L1');
    expect(progress.levelId, 'L2');
  });

  test('A 模式超时兜底：10 秒未确认记 incorrect/vocal=false', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final c = await _make(env, levelId: 'L1');
    addTearDown(c.dispose);
    c.startTrial();
    c.tapAnimal('dog');
    await flush();
    env.scheduler.advance(const Duration(milliseconds: 1200));
    await flush();
    expect(c.state, G5State.a3);
    env.scheduler.advance(const Duration(seconds: 10));
    expect(c.state, G5State.a3Timeout);
    expect(env.audio.sfxLog, contains('sfx_ding.wav'));
    env.scheduler.advance(const Duration(seconds: 1));
    await flush();
    final event = env.todayEvents.single;
    expect(event.stimulus, 'dog');
    expect(event.result, GameResult.incorrect);
    expect(event.vocal, isFalse);
    expect(event.prompt, 0);
    expect(event.durationMs, 11200);
    expect(c.completedAnimalIds, contains('dog'));
    expect(c.state, G5State.a1);
  });

  test('A 模式全部 enabled=false 回退显示全部并记日志', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final raw =
        jsonDecode(File('assets/games/config/g5.json').readAsStringSync())
            as Map<String, dynamic>;
    for (final animal in (raw['animals'] as List).cast<Map<String, dynamic>>()) {
      animal['enabled'] = false;
    }
    final c = await _make(env, overrideText: jsonEncode(raw));
    addTearDown(c.dispose);
    c.startTrial();
    expect(c.activeAnimals.length, 4);
    expect(c.state, G5State.a1);
    final log = File('${env.gamesDir.path}/game_error.log').readAsStringSync();
    expect(log, contains('enabled=false'));
  });

  test('B 模式 L3：每句 1 个暂停点，确认后继续播完，6 句事件并推进 L4',
      () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    var finished = 0;
    final c = await _make(env, levelId: 'L3', onFinished: () => finished++);
    addTearDown(c.dispose);
    final song = c.config.songs.first;
    final firstLine = song.lines.first;
    final firstPauseMs = firstLine.charTimingsMs[4];
    c.startTrial();
    expect(c.state, G5State.bPlaying);
    expect(env.audio.segmentLog.first,
        '${firstLine.audio}:0-$firstPauseMs@1.0');
    for (var lineIdx = 0; lineIdx < 6; lineIdx++) {
      final currentLine = song.lines[lineIdx];
      final currentPauseMs = currentLine.charTimingsMs[4];
      env.audio.completeNextSegment();
      await flush();
      expect(c.state, G5State.bPaused);
      expect(c.gapIndex, 1);
      expect(c.highlightedChars, 4);
      expect(c.pausePositions, [4]);
      env.scheduler.advance(const Duration(seconds: 1));
      c.confirmYes();
      expect(c.state, G5State.bPlaying);
      expect(env.audio.segmentLog.last,
          startsWith('${currentLine.audio}:$currentPauseMs-'));
      env.audio.completeNextSegment();
      await flush();
      if (lineIdx < 5) {
        expect(c.state, G5State.bPlaying);
        expect(c.lineIndex, lineIdx + 1);
      }
    }
    expect(finished, 1);
    expect(c.state, G5State.done);
    final events = env.todayEvents;
    expect(events.length, 6);
    expect(events.map((e) => e.trial).toList(), [1, 2, 3, 4, 5, 6]);
    expect(events.map((e) => e.stimulus).toList(), [
      'star:L1:G1',
      'star:L2:G1',
      'star:L3:G1',
      'star:L4:G1',
      'star:L5:G1',
      'star:L6:G1',
    ]);
    expect(events.every((e) => e.result == GameResult.independent), isTrue);
    expect(events.every((e) => e.vocal), isTrue);
    expect(events.every((e) => e.prompt == 0), isTrue);
    expect(events.every((e) => e.durationMs == 1000), isTrue);
    final progress =
        await env.progressStore.load('g5', defaultLevelId: 'L1');
    expect(progress.levelId, 'L4');
  });

  test('B 模式 L4：暂停点 G1/G2；超时整句重播并跳过本句剩余暂停点', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, levelId: 'L4');
    addTearDown(c.dispose);
    final song = c.config.songs.first;
    final t2 = song.lines[1].charTimingsMs;
    c.startTrial();
    expect(c.state, G5State.bPlaying);
    env.audio.completeNextSegment();
    await flush();
    expect(c.state, G5State.bPaused);
    expect(c.gapIndex, 1);
    expect(c.pausePositions, [2, 4]);
    env.scheduler.advance(const Duration(seconds: 10));
    expect(c.state, G5State.bReplay);
    expect(env.audio.segmentLog.last,
        '${song.lines[0].audio}:0-end@0.8');
    final event = env.todayEvents.single;
    expect(event.trial, 1);
    expect(event.stimulus, 'star:L1:G1');
    expect(event.result, GameResult.prompted);
    expect(event.vocal, isFalse);
    expect(event.prompt, 1);
    expect(event.durationMs, 10000);

    env.audio.completeNextSegment();
    await flush();
    expect(c.lineIndex, 1);
    expect(c.state, G5State.bPlaying);
    expect(env.audio.segmentLog.last,
        '${song.lines[1].audio}:0-${t2[2]}@1.0');
    env.audio.completeNextSegment();
    await flush();
    expect(c.state, G5State.bPaused);
    expect(c.gapIndex, 1);
    c.confirmYes();
    expect(env.audio.segmentLog.last,
        '${song.lines[1].audio}:${t2[2]}-${t2[4]}@1.0');
    env.audio.completeNextSegment();
    await flush();
    expect(c.state, G5State.bPaused);
    expect(c.gapIndex, 2);
    c.confirmYes();
    expect(env.audio.segmentLog.last,
        '${song.lines[1].audio}:${t2[4]}-end@1.0');
    env.audio.completeNextSegment();
    await flush();
    expect(c.lineIndex, 2);
    expect(env.todayEvents.map((e) => e.stimulus).toList(), [
      'star:L1:G1',
      'star:L2:G1',
      'star:L2:G2',
    ]);
  });

  test('B 模式 charTimingsMs 非法时按字数比例估算并记日志', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final raw =
        jsonDecode(File('assets/games/config/g5.json').readAsStringSync())
            as Map<String, dynamic>;
    final song = (raw['songs'] as List).first as Map<String, dynamic>;
    final lines = song['lines'] as List;
    (lines.first as Map<String, dynamic>)['charTimingsMs'] = [];
    final c = await _make(env, levelId: 'L3', overrideText: jsonEncode(raw));
    addTearDown(c.dispose);
    c.startTrial();
    expect(env.audio.segmentLog.first,
        'g5/songs/star_l01.wav:0-1200@1.0');
    env.audio.completeNextSegment();
    await flush();
    expect(c.state, G5State.bPaused);
    c.confirmYes();
    expect(c.state, G5State.bPlaying);
    final log = File('${env.gamesDir.path}/game_error.log').readAsStringSync();
    final invalidLogs = log
        .split('\n')
        .where((line) => line.contains('charTimingsMs 非法'))
        .toList();
    expect(invalidLogs.length, 1);
  });
}
