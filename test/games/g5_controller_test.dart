import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/features/games/core/config/g5_config.dart';
import 'package:ai4asd/features/games/core/config/game_settings.dart';
import 'package:ai4asd/features/games/core/data/game_event.dart';
import 'package:ai4asd/features/games/g5/g5_controller.dart';

import '../support/game_test_support.dart';

Future<G5Controller> _make(
  GameTestEnv env, {
  String modeId = 'animals',
  String? overrideText,
  void Function()? onFinished,
  GameSettings settings = const GameSettings(),
}) async {
  final config =
      await env.loadConfig('g5', overrideText: overrideText) as G5Config;
  final mode = config.modeById(modeId);
  return G5Controller(
    config: config,
    mode: mode,
    scheduler: env.scheduler,
    audio: env.audio,
    dataStore: env.dataStore,
    settings: settings,
    random: Random(3),
    onRoundFinished: onFinished ?? () {},
  );
}

void main() {
  test('A 模式：点动物→叫声→等待→确认→事件 independent/vocal=true', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, modeId: 'animals');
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
    expect(event.level, 'animals');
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
    final c = await _make(env, modeId: 'animals');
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

  test('A 模式：完成全部启用动物后进 Reward 回调', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    var finished = 0;
    final c = await _make(env, modeId: 'animals', onFinished: () => finished++);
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
  });

  test('A 模式超时兜底：10 秒未确认记 incorrect/vocal=false', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final c = await _make(env, modeId: 'animals');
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

  test('B 模式 song：每句 1 个暂停点，确认后继续播完，6 句事件', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    var finished = 0;
    final c = await _make(env, modeId: 'song', onFinished: () => finished++);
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
  });

  test('B 模式 song：暂停点 G1/G2；超时整句重播并跳过本句剩余暂停点', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final raw =
        jsonDecode(File('assets/games/config/g5.json').readAsStringSync())
            as Map<String, dynamic>;
    final songMode = (raw['modes'] as List)
        .cast<Map<String, dynamic>>()
        .firstWhere((m) => m['id'] == 'song');
    songMode['gapPerLine'] = 2;
    final c = await _make(
      env,
      modeId: 'song',
      overrideText: jsonEncode(raw),
    );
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
    final c = await _make(env, modeId: 'song', overrideText: jsonEncode(raw));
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

  test('Demo A 模式：讲解播完才播动物叫声，2400ms 后回调', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, modeId: 'animals');
    addTearDown(c.dispose);
    var done = 0;
    c.startDemo(() => done++);
    expect(env.audio.voiceLog, ['voice_g5_demo_animals.wav']);
    env.scheduler.advance(const Duration(seconds: 5));
    expect(env.audio.voiceLog, ['voice_g5_demo_animals.wav']);
    expect(c.demoCallFrame, isFalse);

    env.audio.completeNextVoice();
    await flush();
    expect(env.audio.voiceLog.length, 2);
    expect(env.audio.voiceLog.last,
        startsWith('g5/animals/sounds/sfx_animal_'));
    env.scheduler.advance(const Duration(milliseconds: 500));
    expect(c.demoCallFrame, isTrue);
    env.scheduler.advance(const Duration(milliseconds: 600));
    expect(c.demoCallFrame, isFalse);
    env.scheduler.advance(const Duration(milliseconds: 1299));
    expect(done, 0);
    env.scheduler.advance(const Duration(milliseconds: 1));
    expect(done, 1);
    expect(c.demoActive, isFalse);
    expect(env.todayEvents, isEmpty);
  });

  test('Demo B 模式：提示图与答对了脉冲，讲解后 2400ms 回调', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, modeId: 'song');
    addTearDown(c.dispose);
    var done = 0;
    c.startDemo(() => done++);
    expect(env.audio.voiceLog, ['voice_g5_demo_song.wav']);
    expect(c.demoHintPulse, isTrue);
    expect(c.demoPraisePulse, isTrue);
    env.scheduler.advance(const Duration(seconds: 5));
    expect(done, 0);
    env.audio.completeNextVoice();
    await flush();
    env.scheduler.advance(const Duration(milliseconds: 2399));
    expect(done, 0);
    env.scheduler.advance(const Duration(milliseconds: 1));
    expect(done, 1);
    expect(c.demoActive, isFalse);
    expect(c.demoHintPulse, isFalse);
    expect(c.demoPraisePulse, isFalse);
  });

  test('Demo 语音关闭时立即播放且不播音', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(
      env,
      modeId: 'animals',
      settings: const GameSettings(demoVoiceEnabled: false),
    );
    addTearDown(c.dispose);
    var done = 0;
    c.startDemo(() => done++);
    expect(env.audio.voiceLog, isEmpty);
    env.scheduler.advance(const Duration(milliseconds: 500));
    expect(c.demoCallFrame, isTrue);
    env.scheduler.advance(const Duration(milliseconds: 1900));
    expect(done, 1);
    expect(env.audio.voiceLog, isEmpty);
  });

  test('Demo 讲解期间取消：迟到完成不启动动画不回调', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, modeId: 'animals');
    addTearDown(c.dispose);
    var done = 0;
    c.startDemo(() => done++);
    expect(env.audio.voiceLog, ['voice_g5_demo_animals.wav']);
    c.cancelDemo();
    env.audio.completeAllVoices();
    await flush();
    env.scheduler.advance(const Duration(seconds: 5));
    expect(done, 0);
    expect(c.demoActive, isFalse);
    expect(c.demoCallFrame, isFalse);
    expect(env.todayEvents, isEmpty);
  });

  test('Demo 重复 startDemo 只由最新代际触发一次回调', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, modeId: 'animals');
    addTearDown(c.dispose);
    var first = 0;
    var second = 0;
    c.startDemo(() => first++);
    c.startDemo(() => second++);
    expect(env.audio.voiceLog, [
      'voice_g5_demo_animals.wav',
      'voice_g5_demo_animals.wav',
    ]);
    env.audio.completeNextVoice();
    await flush();
    env.scheduler.advance(const Duration(seconds: 3));
    expect(first, 0);
    expect(second, 0);

    env.audio.completeNextVoice();
    await flush();
    env.scheduler.advance(const Duration(milliseconds: 2400));
    expect(first, 0);
    expect(second, 1);
    expect(c.demoActive, isFalse);
    expect(env.todayEvents, isEmpty);
  });

  test('A3 点当前动物重听叫声，不改事件且 duration_ms 仍从首次点中起算', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, modeId: 'animals');
    addTearDown(c.dispose);
    c.startTrial();
    c.tapAnimal('cat');
    final callSound = c.currentAnimal!.callSound;
    env.scheduler.advance(const Duration(milliseconds: 500));
    env.audio.completeNextVoice();
    await flush();
    expect(c.state, G5State.a3);
    expect(env.audio.voiceLog, [callSound]);

    env.scheduler.advance(const Duration(seconds: 4));
    c.tapAnimal('cat');
    expect(c.state, G5State.a3);
    expect(c.isReplayingCall, isTrue);
    expect(c.callFrameIndex, 0);
    expect(env.audio.voiceLog, [callSound, callSound]);
    expect(env.todayEvents, isEmpty);

    env.scheduler.advance(const Duration(milliseconds: 250));
    expect(c.callFrameIndex, 1);
    expect(c.showCallFrame, isTrue);
    env.scheduler.advance(const Duration(milliseconds: 250));
    expect(c.callFrameIndex, 0);
    env.scheduler.advance(const Duration(milliseconds: 100));
    env.audio.completeNextVoice();
    await flush();
    expect(c.isReplayingCall, isFalse);
    expect(c.callFrameIndex, 0);
    expect(c.showCallFrame, isFalse);

    c.confirmYes();
    expect(c.state, G5State.a4);
    env.scheduler.advance(const Duration(seconds: 2));
    await flush();
    final event = env.todayEvents.single;
    expect(event.result, GameResult.independent);
    expect(event.durationMs, 5100);
  });

  test('A3 重听重置呼吸提示与 10 秒超时计时', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, modeId: 'animals');
    addTearDown(c.dispose);
    c.startTrial();
    c.tapAnimal('cat');
    env.scheduler.advance(const Duration(milliseconds: 500));
    env.audio.completeNextVoice();
    await flush();
    expect(c.state, G5State.a3);

    env.scheduler.advance(const Duration(seconds: 4)); // t=4500
    c.tapAnimal('cat');
    env.scheduler.advance(const Duration(milliseconds: 600)); // t=5100
    env.audio.completeNextVoice();
    await flush();
    expect(c.isReplayingCall, isFalse);

    env.scheduler.advance(const Duration(seconds: 5)); // t=10100（距重听 5.6s）
    expect(c.showPraiseHint, isFalse);
    expect(c.state, G5State.a3);
    env.scheduler.advance(const Duration(seconds: 1)); // t=11100（距重听 6.6s）
    expect(c.showPraiseHint, isTrue);
    env.scheduler.advance(const Duration(milliseconds: 3399)); // t=14499
    expect(c.state, G5State.a3);
    env.scheduler.advance(const Duration(milliseconds: 1)); // t=14500（距重听 10s）
    expect(c.state, G5State.a3Timeout);
  });

  test('A3 点其它动物、A2 期间点动物、已完成动物均不重听', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final c = await _make(env, modeId: 'animals');
    addTearDown(c.dispose);
    c.startTrial();
    c.tapAnimal('cat');
    c.tapAnimal('cat');
    c.tapAnimal('dog');
    expect(c.state, G5State.a2);
    expect(env.audio.voiceLog.length, 1);
    await flush();
    env.scheduler.advance(const Duration(milliseconds: 1200));
    await flush();
    expect(c.state, G5State.a3);
    c.tapAnimal('dog');
    expect(c.isReplayingCall, isFalse);
    expect(env.audio.voiceLog.length, 1);
    expect(c.currentAnimal!.id, 'cat');
    c.confirmYes();
    env.scheduler.advance(const Duration(seconds: 2));
    await flush();
    expect(c.state, G5State.a1);
    expect(c.completedAnimalIds, contains('cat'));
    final before = env.audio.voiceLog.length;
    c.tapAnimal('cat');
    expect(c.state, G5State.a1);
    expect(c.isReplayingCall, isFalse);
    expect(env.audio.voiceLog.length, before);
  });

  test('重听期间再点同一动物：打断上一遍、旧完成不结束新一遍并重新计时', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, modeId: 'animals');
    addTearDown(c.dispose);
    c.startTrial();
    c.tapAnimal('cat');
    env.scheduler.advance(const Duration(milliseconds: 500));
    env.audio.completeNextVoice();
    await flush();
    expect(c.state, G5State.a3);

    env.scheduler.advance(const Duration(seconds: 4)); // t=4500
    c.tapAnimal('cat'); // 第一遍重听
    expect(env.audio.voiceLog.length, 2);
    env.scheduler.advance(const Duration(milliseconds: 300)); // t=4800
    c.tapAnimal('cat'); // 第二遍重听
    expect(env.audio.voiceLog.length, 3);
    expect(c.callFrameIndex, 0);
    env.scheduler.advance(const Duration(milliseconds: 300)); // t=5100
    env.audio.completeNextVoice(); // 第一遍的迟到完成
    await flush();
    expect(c.isReplayingCall, isTrue);
    env.scheduler.advance(const Duration(milliseconds: 300)); // t=5400
    env.audio.completeNextVoice(); // 第二遍完成
    await flush();
    expect(c.isReplayingCall, isFalse);

    env.scheduler.advance(const Duration(milliseconds: 5399)); // t=10799（距第二遍 5.999s）
    expect(c.showPraiseHint, isFalse);
    env.scheduler.advance(const Duration(milliseconds: 1)); // t=10800（距第二遍 6s）
    expect(c.showPraiseHint, isTrue);
  });

  test('重听期间点答对了正常进 A4；重听期间超时正常走 a3Timeout', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, modeId: 'animals');
    addTearDown(c.dispose);
    c.startTrial();
    c.tapAnimal('cat');
    env.scheduler.advance(const Duration(milliseconds: 500));
    env.audio.completeNextVoice();
    await flush();
    env.scheduler.advance(const Duration(seconds: 4)); // t=4500
    c.tapAnimal('cat');
    env.scheduler.advance(const Duration(milliseconds: 100)); // t=4600
    c.confirmYes();
    expect(c.state, G5State.a4);
    expect(c.isReplayingCall, isFalse);
    env.scheduler.advance(const Duration(seconds: 2));
    await flush();
    expect(env.todayEvents.single.durationMs, 4600);

    final raw =
        jsonDecode(File('assets/games/config/g5.json').readAsStringSync())
            as Map<String, dynamic>;
    raw['timeoutSeconds'] = 1;
    final env2 = GameTestEnv();
    addTearDown(env2.dispose);
    final c2 =
        await _make(env2, modeId: 'animals', overrideText: jsonEncode(raw));
    addTearDown(c2.dispose);
    c2.startTrial();
    c2.tapAnimal('cat');
    env2.scheduler.advance(const Duration(milliseconds: 500));
    env2.audio.completeNextVoice();
    await flush();
    expect(c2.state, G5State.a3); // t=500
    env2.scheduler.advance(const Duration(milliseconds: 800)); // t=1300
    c2.tapAnimal('cat');
    expect(c2.isReplayingCall, isTrue);
    env2.scheduler.advance(const Duration(milliseconds: 1000)); // t=2300 超时
    expect(c2.state, G5State.a3Timeout);
    expect(c2.isReplayingCall, isFalse);
    expect(c2.showCallFrame, isFalse);
    env2.scheduler.advance(const Duration(seconds: 1));
    await flush();
    final event = env2.todayEvents.single;
    expect(event.result, GameResult.incorrect);
    expect(event.durationMs, 2300);
  });

  test('关闭动物叫声或 callSound 为空时 A3 点动物不重听也不重置计时', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(
      env,
      modeId: 'animals',
      settings: const GameSettings(animalSoundsEnabled: false),
    );
    addTearDown(c.dispose);
    c.startTrial();
    c.tapAnimal('cat');
    env.scheduler.advance(const Duration(milliseconds: 1200)); // t=1200 → a3
    expect(c.state, G5State.a3);
    expect(env.audio.voiceLog, isEmpty);
    env.scheduler.advance(const Duration(seconds: 5)); // t=6200
    c.tapAnimal('cat');
    expect(c.isReplayingCall, isFalse);
    expect(env.audio.voiceLog, isEmpty);
    env.scheduler.advance(const Duration(seconds: 1)); // t=7200 = 进入 A3 后 wait=6s
    expect(c.showPraiseHint, isTrue);

    final raw =
        jsonDecode(File('assets/games/config/g5.json').readAsStringSync())
            as Map<String, dynamic>;
    ((raw['animals'] as List).first as Map<String, dynamic>)['callSound'] = '';
    final env2 = GameTestEnv();
    addTearDown(env2.dispose);
    final c2 =
        await _make(env2, modeId: 'animals', overrideText: jsonEncode(raw));
    addTearDown(c2.dispose);
    c2.startTrial();
    c2.tapAnimal('cat');
    env2.scheduler.advance(const Duration(milliseconds: 1200));
    expect(c2.state, G5State.a3);
    c2.tapAnimal('cat');
    expect(c2.isReplayingCall, isFalse);
    expect(env2.audio.voiceLog, isEmpty);
  });

  test('重听叫声在途时点答对了：立即打断重听并先播 yesVoice，再排队复播叫声', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, modeId: 'animals');
    addTearDown(c.dispose);
    c.startTrial();
    c.tapAnimal('cat');
    final callSound = c.currentAnimal!.callSound;
    env.scheduler.advance(const Duration(milliseconds: 500));
    env.audio.completeNextVoice();
    await flush();
    expect(c.state, G5State.a3);

    env.scheduler.advance(const Duration(seconds: 4)); // t=4500
    c.tapAnimal('cat'); // 重听，叫声在途
    expect(c.isReplayingCall, isTrue);
    env.scheduler.advance(const Duration(milliseconds: 100)); // t=4600
    c.confirmYes();
    expect(c.state, G5State.a4);

    final yesCall = env.audio.voiceCalls.lastWhere(
      (v) => v.ref == 'voice_g5_yes_01.wav',
    );
    expect(yesCall.queue, isTrue);
    expect(yesCall.interrupt, isTrue);
    final callCalls =
        env.audio.voiceCalls.where((v) => v.ref == callSound).toList();
    expect(callCalls.length, 3); // A2 + 重听 + A4 复播
    expect(callCalls.last.queue, isTrue);
    expect(callCalls.last.interrupt, isFalse);
    final yesIndex = env.audio.voiceLog.lastIndexOf('voice_g5_yes_01.wav');
    final a4CallIndex = env.audio.voiceLog.lastIndexOf(callSound);
    expect(yesIndex, lessThan(a4CallIndex));

    env.scheduler.advance(const Duration(seconds: 2));
    await flush();
    expect(env.todayEvents.single.durationMs, 4600);
  });
}
