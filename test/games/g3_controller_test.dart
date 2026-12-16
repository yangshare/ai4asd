import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/features/games/core/config/g3_config.dart';
import 'package:ai4asd/features/games/core/config/game_settings.dart';
import 'package:ai4asd/features/games/core/data/game_progress.dart';
import 'package:ai4asd/features/games/g3/g3_controller.dart';

import '../support/game_test_support.dart';

Future<G3Controller> _make(
  GameTestEnv env, {
  String levelId = 'L1',
  GameSettings settings = const GameSettings(),
  void Function()? onFinished,
}) async {
  final config = await env.loadConfig('g3') as G3Config;
  final level = config.levelById(levelId);
  return G3Controller(
    config: config,
    level: level,
    initialProgress: GameProgress(levelId: level.id),
    scheduler: env.scheduler,
    audio: env.audio,
    dataStore: env.dataStore,
    progressStore: env.progressStore,
    settings: settings,
    random: Random(3),
    onRoundFinished: onFinished ?? () {},
  );
}

void main() {
  test('出泡→稳定→有效戳事件字段；锁定期间点击只晃动无事件', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final c = await _make(env);
    addTearDown(c.dispose);
    c.startTrial();
    expect(c.state, G3State.spawning);
    expect(c.bubbleCenter, isNotNull);

    env.scheduler.advance(const Duration(milliseconds: 600));
    expect(c.state, G3State.spawning);
    c.tapAt(c.bubbleCenter!);
    expect(c.wobbleToken, 1);
    expect(c.count, 0);
    expect(env.todayEvents, isEmpty);

    env.scheduler.advance(const Duration(milliseconds: 100));
    expect(c.state, G3State.stable);
    expect(c.bubbleCenter!.dy, lessThanOrEqualTo(G3Layout.stableCenterY));
    env.scheduler.advance(const Duration(milliseconds: 200));
    final center = c.bubbleCenter!;
    c.tapAt(center + const Offset(183, 0));
    expect(c.state, G3State.popping);
    expect(c.count, 1);
    final event = env.todayEvents.single;
    expect(event.game, 'g3');
    expect(event.level, 'L1');
    expect(event.trial, 1);
    expect(event.stimulus, 'bubble');
    expect(event.result.name, 'independent');
    expect(event.prompt, 0);
    expect(event.vocal, isFalse);
    expect(event.durationMs, 200);
    expect(event.giver, '');

    c.tapAt(c.popPosition!);
    expect(c.wobbleToken, 2);
    expect(env.todayEvents.length, 1);

    env.scheduler.advance(const Duration(milliseconds: 300));
    await flush();
    expect(c.count, 1);
    expect(c.state, G3State.spawning);
    expect(c.playerIndex, 1);
    expect(env.audio.sfxLog.length, 1);
    expect(env.audio.sfxLog.single, startsWith('sfx_bubble_note_'));
  });

  test('10 个泡泡一轮、2 头像轮流、事件 10 条且过关 L3', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    var finished = 0;
    final c = await _make(env, levelId: 'L2', onFinished: () => finished++);
    addTearDown(c.dispose);
    c.startTrial();
    for (var i = 0; i < 10; i++) {
      expect(c.count, i);
      expect(c.currentPlayer!.name, ['宝宝', '妈妈'][i % 2]);
      env.scheduler.advance(const Duration(milliseconds: 500));
      expect(c.state, G3State.stable);
      c.tapAt(c.bubbleCenter!);
      expect(c.count, i + 1);
      env.scheduler.advance(const Duration(milliseconds: 300));
      await flush();
    }
    expect(finished, 1);
    final events = env.todayEvents;
    expect(events.length, 10);
    expect(events.map((e) => e.trial).toList(),
        [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]);
    expect(events.every((e) => e.stimulus == 'bubble'), isTrue);
    final notes = env.audio.sfxLog
        .where((ref) => ref.startsWith('sfx_bubble_note_'))
        .toList();
    expect(notes.length, 10);
    for (var i = 1; i < notes.length; i++) {
      expect(notes[i], isNot(notes[i - 1]));
    }
    expect(env.audio.sfxLog, contains('sfx_firework.wav'));
    final progress =
        await env.progressStore.load('g3', defaultLevelId: 'L1');
    expect(progress.levelId, 'L3');
  });

  test('L3 等待轮短歌锁输入，L4 三名头像依次轮换', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, levelId: 'L4');
    addTearDown(c.dispose);
    expect(c.activePlayers.map((p) => p.name).toList(),
        ['宝宝', '妈妈', '爸爸']);
    c.startTrial();
    expect(c.state, G3State.waitTurn);
    expect(env.audio.voiceLog.last, 'voice_g3_song.wav');
    env.scheduler.advance(const Duration(seconds: 3));
    await flush();
    expect(c.state, G3State.waitTurn);
    c.tapAt(const Offset(960, 600));
    expect(env.todayEvents, isEmpty);
    expect(c.count, 0);

    env.audio.completeNextVoice();
    await flush();
    expect(c.state, G3State.spawning);
    env.scheduler.advance(const Duration(milliseconds: 500));
    expect(c.state, G3State.stable);
    c.tapAt(c.bubbleCenter!);
    env.scheduler.advance(const Duration(milliseconds: 300));
    await flush();
    expect(c.playerIndex, 1);
    expect(c.state, G3State.waitTurn);

    env.scheduler.advance(const Duration(seconds: 1));
    env.audio.completeNextVoice();
    await flush();
    env.scheduler.advance(const Duration(milliseconds: 500));
    c.tapAt(c.bubbleCenter!);
    env.scheduler.advance(const Duration(milliseconds: 300));
    await flush();
    expect(c.playerIndex, 2);
    expect(c.currentPlayer!.name, '爸爸');
  });

  test('命中半径 184（184 命中，185 忽略）', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final c = await _make(env);
    addTearDown(c.dispose);
    c.startTrial();
    env.scheduler.advance(const Duration(milliseconds: 700));
    expect(c.state, G3State.stable);
    final center = c.bubbleCenter!;
    c.tapAt(center + const Offset(185, 0));
    expect(c.count, 0);
    expect(c.state, G3State.stable);
    c.tapAt(center + const Offset(184, 0));
    expect(c.count, 1);
    expect(c.state, G3State.popping);
  });

  test('家长暂停/恢复保持状态并调用音频暂停恢复', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final c = await _make(env);
    addTearDown(c.dispose);
    c.startTrial();
    env.scheduler.advance(const Duration(milliseconds: 700));
    expect(c.state, G3State.stable);
    c.pause();
    expect(c.paused, isTrue);
    expect(env.audio.pauseAllCalls, 1);
    final frozen = c.bubbleCenter;
    env.scheduler.advance(const Duration(seconds: 5));
    expect(c.bubbleCenter, frozen);
    expect(c.state, G3State.stable);
    c.resumeFromPause();
    expect(c.paused, isFalse);
    expect(env.audio.resumeAllCalls, 1);
    env.scheduler.advance(const Duration(milliseconds: 200));
    c.tapAt(c.bubbleCenter!);
    expect(c.count, 1);
  });

  test('点灰灰重听：等待轮重播短歌，turnVoice 为空忽略', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, levelId: 'L3');
    addTearDown(c.dispose);
    c.startTrial();
    expect(c.state, G3State.waitTurn);
    final before = env.audio.voiceLog.length;
    c.replayCurrentVoice();
    expect(env.audio.voiceLog.length, before + 1);
    expect(env.audio.voiceLog.last, 'voice_g3_song.wav');
    env.scheduler.advance(const Duration(seconds: 1));
    env.audio.completeAllVoices();
    await flush();
    expect(c.state, G3State.spawning);
    final afterSpawn = env.audio.voiceLog.length;
    c.replayCurrentVoice();
    expect(env.audio.voiceLog.length, afterSpawn);
  });

  test('等待轮中段重播短歌：旧短歌被打断不提前出泡，重播播完才进 T1', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, levelId: 'L3');
    addTearDown(c.dispose);
    c.startTrial();
    expect(c.state, G3State.waitTurn);
    env.scheduler.advance(const Duration(seconds: 1));

    final beforeReplay = env.audio.voiceLog.length;
    c.replayCurrentVoice();
    expect(env.audio.voiceLog.length, beforeReplay + 1);
    expect(env.audio.voiceLog.last, 'voice_g3_song.wav');

    // 模拟生产实现：重播以 interrupt 打断原短歌，原 future 立即完成。
    env.audio.completeNextVoice();
    await flush();
    // 推进到旧等待轮兜底计时（t=5s）到期后：旧代际兜底被忽略，仍在等待重播。
    env.scheduler.advance(const Duration(seconds: 4));
    await flush();
    expect(c.state, G3State.waitTurn);
    expect(c.count, 0);
    expect(env.todayEvents, isEmpty);

    env.audio.completeNextVoice();
    await flush();
    expect(c.state, G3State.spawning);
    env.scheduler.advance(const Duration(milliseconds: 500));
    expect(c.state, G3State.stable);
    c.tapAt(c.bubbleCenter!);
    expect(c.count, 1);
    expect(env.todayEvents.single.trial, 1);
  });

  test('等待轮开头 50ms 内重播：旧 future 完成不提前出泡，重播播完才进 T1', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, levelId: 'L3');
    addTearDown(c.dispose);
    c.startTrial();
    expect(c.state, G3State.waitTurn);
    final beforeReplay = env.audio.voiceLog.length;
    c.replayCurrentVoice();
    expect(env.audio.voiceLog.length, beforeReplay + 1);
    expect(env.audio.voiceLog.last, 'voice_g3_song.wav');

    // 原 future 在 50ms 内被中断完成，不应立即出泡。
    env.audio.completeNextVoice();
    await flush();
    env.scheduler.advance(const Duration(seconds: 1));
    await flush();
    expect(c.state, G3State.waitTurn);
    expect(c.count, 0);
    expect(env.todayEvents, isEmpty);

    env.audio.completeNextVoice();
    await flush();
    expect(c.state, G3State.spawning);
  });

  test('等待轮短歌 future 挂起时按 waitSongSeconds 兜底出泡', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, levelId: 'L3');
    addTearDown(c.dispose);
    c.startTrial();
    expect(c.state, G3State.waitTurn);
    env.scheduler.advance(const Duration(seconds: 4));
    await flush();
    expect(c.state, G3State.waitTurn);
    env.scheduler.advance(const Duration(seconds: 1));
    await flush();
    expect(c.state, G3State.spawning);
    expect(c.count, 0);
    expect(env.todayEvents, isEmpty);

    // 兜底出泡后迟到的 voice future 完成不应重复推进。
    env.audio.completeNextVoice();
    await flush();
    expect(c.state, G3State.spawning);
  });

  test('Demo：先播讲解再演示幽灵戳泡泡，3 秒后回调', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, levelId: 'L1');
    addTearDown(c.dispose);
    var done = 0;
    c.startDemo(() => done++);
    expect(c.demoActive, isTrue);
    expect(env.audio.voiceLog, ['voice_g3_demo_turn.wav']);
    env.scheduler.advance(const Duration(seconds: 2));
    expect(c.demoGhost, isFalse);

    env.audio.completeNextVoice();
    await flush();
    expect(c.demoGhost, isFalse);
    env.scheduler.advance(const Duration(milliseconds: 1000));
    expect(c.demoGhost, isTrue);
    expect(c.demoPopped, isFalse);
    env.scheduler.advance(const Duration(milliseconds: 800));
    expect(c.demoPopped, isTrue);
    env.scheduler.advance(const Duration(milliseconds: 1199));
    expect(done, 0);
    env.scheduler.advance(const Duration(milliseconds: 1));
    expect(done, 1);
    expect(c.demoActive, isFalse);
    expect(c.demoGhost, isFalse);
    expect(c.demoPopped, isFalse);
    expect(env.todayEvents, isEmpty);
  });

  test('Demo 语音关闭时立即播放动画且不播音', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(
      env,
      levelId: 'L3',
      settings: const GameSettings(demoVoiceEnabled: false),
    );
    addTearDown(c.dispose);
    var done = 0;
    c.startDemo(() => done++);
    expect(env.audio.voiceLog, isEmpty);
    env.scheduler.advance(const Duration(seconds: 1));
    expect(c.demoGhost, isTrue);
    env.scheduler.advance(const Duration(seconds: 2));
    expect(done, 1);
    expect(env.audio.voiceLog, isEmpty);
  });

  test('Demo 讲解期间取消不启动动画不回调', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, levelId: 'L3');
    addTearDown(c.dispose);
    var done = 0;
    c.startDemo(() => done++);
    expect(env.audio.voiceLog, ['voice_g3_demo_wait.wav']);
    c.cancelDemo();
    env.audio.completeAllVoices();
    await flush();
    env.scheduler.advance(const Duration(seconds: 5));
    expect(done, 0);
    expect(c.demoGhost, isFalse);
    expect(c.demoPopped, isFalse);
  });
}
