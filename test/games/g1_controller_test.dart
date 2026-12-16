import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/features/games/core/config/g1_config.dart';
import 'package:ai4asd/features/games/core/config/game_settings.dart';
import 'package:ai4asd/features/games/core/data/game_progress.dart';
import 'package:ai4asd/features/games/g1/g1_controller.dart';

import '../support/game_test_support.dart';

Future<G1Controller> _make(
  GameTestEnv env, {
  String levelId = 'L1',
  String? overrideText,
  GameSettings settings = const GameSettings(),
  void Function()? onFinished,
}) async {
  final config =
      await env.loadConfig('g1', overrideText: overrideText) as G1Config;
  final level = config.levelById(levelId);
  return G1Controller(
    config: config,
    level: level,
    initialProgress: GameProgress(levelId: level.id),
    scheduler: env.scheduler,
    audio: env.audio,
    dataStore: env.dataStore,
    progressStore: env.progressStore,
    settings: settings,
    random: Random(1),
    onRoundFinished: onFinished ?? () {},
  );
}

void main() {
  test('S1 播 askVoice，语音播完进入 S2', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env);
    addTearDown(c.dispose);
    c.startTrial();
    expect(c.state, G1State.s1);
    expect(env.audio.voiceLog, ['voice_g1_ask_01.wav']);
    env.audio.completeNextVoice();
    await flush();
    expect(c.state, G1State.s2);
    expect(c.options.length, 2);
    expect(c.options.every((o) => !o.isNo), isTrue);
  });

  test('S1–S6 全流程与事件 12 字段', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final c = await _make(env);
    addTearDown(c.dispose);
    c.startTrial();
    await flush();
    expect(c.state, G1State.s2);
    env.scheduler.advance(const Duration(seconds: 2));
    final option = c.options.firstWhere((o) => !o.isNo);
    c.tapOption(option);
    expect(c.durationMs, 2000);
    expect(c.state, G1State.s3);
    expect(env.audio.voiceLog.last, option.item.voice);
    await flush();
    expect(c.state, G1State.s5);
    expect(c.giver!.name, '妈妈');
    expect(env.audio.voiceLog.last, c.giver!.voice);
    c.continueFromS5();
    expect(c.state, G1State.s6);
    expect(env.audio.rewardLog, ['sfx_reward_jingle.wav']);
    final events = env.todayEvents;
    expect(events.length, 1);
    final event = events.single;
    expect(event.game, 'g1');
    expect(event.level, 'L1');
    expect(event.trial, 1);
    expect(event.stimulus, option.item.id);
    expect(event.result.name, 'independent');
    expect(event.prompt, 0);
    expect(event.vocal, isFalse);
    expect(event.vocalNote, '');
    expect(event.durationMs, 2000);
    expect(event.giver, '妈妈');
    expect(event.note, '');
    expect(event.toJson().keys.length, 12);
  });

  test('S3 高亮按当前语音时长推进（区分上一段语音时长与 2 秒兜底）', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.voiceDurations['voice_g1_ask_01.wav'] =
        const Duration(seconds: 6);
    final c = await _make(env);
    addTearDown(c.dispose);
    c.startTrial();
    env.audio.completeNextVoice();
    await flush();
    expect(c.state, G1State.s2);
    expect(env.audio.lastVoiceDuration, const Duration(seconds: 6));
    final option = c.options.firstWhere((o) => !o.isNo);
    env.audio.voiceDurations[option.item.voice] = const Duration(seconds: 4);
    c.tapOption(option);
    expect(c.state, G1State.s3);
    expect(c.highlightFraction, 0);
    env.scheduler.advance(const Duration(seconds: 1));
    await flush();
    // 当前语音 4s：1s 后应为 0.25（旧时长 6s 为 0.167，2s 兜底为 0.5）。
    expect(c.highlightFraction, closeTo(0.25, 0.03));
    env.scheduler.advance(const Duration(seconds: 1));
    await flush();
    expect(c.highlightFraction, closeTo(0.5, 0.03));
    env.audio.completeNextVoice();
    await flush();
  });

  test('一轮 4 题、兑现人轮换、streak 过关推进 L2', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    var finished = 0;
    final c = await _make(env, onFinished: () => finished++);
    addTearDown(c.dispose);
    c.startTrial();
    await flush();
    for (var i = 0; i < 4; i++) {
      expect(c.state, G1State.s2);
      expect(c.trial, i + 1);
      c.tapOption(c.options.firstWhere((o) => !o.isNo));
      await flush();
      expect(c.state, G1State.s5);
      c.continueFromS5();
      expect(c.state, G1State.s6);
      env.scheduler.advance(const Duration(seconds: 10));
      await flush();
    }
    expect(finished, 1);
    final events = env.todayEvents;
    expect(events.length, 4);
    expect(events.map((e) => e.giver).toList(),
        ['妈妈', '爸爸', '奶奶', '妈妈']);
    expect(env.audio.rewardLog.length, 4);
    final progress =
        await env.progressStore.load('g1', defaultLevelId: 'L1');
    expect(progress.levelId, 'L2');
    expect(progress.streak, 0);
  });

  test('L3 跨轮 streak 累计：首轮 4 记 streak=4，次轮继续过关 L4', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final config = await env.loadConfig('g1') as G1Config;
    final level = config.levelById('L3');

    Future<int> playRound(GameProgress initial) async {
      var finished = 0;
      final c = G1Controller(
        config: config,
        level: level,
        initialProgress: initial,
        scheduler: env.scheduler,
        audio: env.audio,
        dataStore: env.dataStore,
        progressStore: env.progressStore,
        settings: env.settings,
        random: Random(1),
        onRoundFinished: () => finished++,
      );
      c.startTrial();
      await flush();
      for (var i = 0; i < 4; i++) {
        c.tapOption(c.options.firstWhere((o) => !o.isNo));
        await flush();
        env.scheduler.advance(const Duration(seconds: 3));
        await flush();
        c.continueFromS5();
        env.scheduler.advance(const Duration(seconds: 10));
        await flush();
      }
      c.dispose();
      return finished;
    }

    expect(await playRound(const GameProgress(levelId: 'L3', streak: 0)), 1);
    var progress =
        await env.progressStore.load('g1', defaultLevelId: 'L1');
    expect(progress, const GameProgress(levelId: 'L3', streak: 4));

    expect(await playRound(progress), 1);
    progress = await env.progressStore.load('g1', defaultLevelId: 'L1');
    expect(progress.levelId, 'L4');
    expect(progress.streak, 0);
  });

  test('L4 S2W 沙漏等待不可跳过且 duration 不含等待', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final c = await _make(env, levelId: 'L4');
    addTearDown(c.dispose);
    c.startTrial();
    await flush();
    env.scheduler.advance(const Duration(seconds: 2));
    final option = c.options.firstWhere((o) => !o.isNo);
    c.tapOption(option);
    expect(c.state, G1State.s2w);
    expect(c.durationMs, 2000);
    expect(env.audio.voiceLog, contains('voice_g1_wait_01.wav'));
    c.tapOption(option);
    expect(c.state, G1State.s2w);
    env.scheduler.advance(const Duration(seconds: 4));
    await flush();
    expect(c.state, G1State.s2w);
    env.scheduler.advance(const Duration(seconds: 1));
    await flush();
    expect(c.state, G1State.s4);
    env.scheduler.advance(const Duration(seconds: 5));
    await flush();
    expect(c.state, G1State.s5);
    c.continueFromS5();
    expect(env.todayEvents.single.durationMs, 2000);
  });

  test('L5 「不要」卡重开 S1、不计 trial、不写事件', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final c = await _make(env, levelId: 'L5');
    addTearDown(c.dispose);
    c.startTrial();
    await flush();
    expect(c.state, G1State.s2);
    expect(c.options.length, 3);
    final no = c.options.firstWhere((o) => o.isNo);
    expect(no.item.id, 'no');
    env.scheduler.advance(const Duration(seconds: 1));
    c.tapOption(no);
    expect(c.state, G1State.s1);
    await flush();
    expect(c.state, G1State.s2);
    expect(c.trial, 1);
    expect(env.todayEvents, isEmpty);
    expect(env.audio.voiceLog, contains('voice_g1_no_01.wav'));
    env.scheduler.advance(const Duration(seconds: 1));
    final item = c.options.firstWhere((o) => !o.isNo);
    c.tapOption(item);
    await flush();
    expect(c.state, G1State.s4);
    env.scheduler.advance(const Duration(seconds: 3));
    await flush();
    expect(c.state, G1State.s5);
    c.continueFromS5();
    final event = env.todayEvents.single;
    expect(event.trial, 1);
    expect(event.stimulus, item.item.id);
    expect(event.durationMs, 2000);
  });

  test('D1 发声确认按钮开/关控制 vocal 记录', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final raw =
        jsonDecode(File('assets/games/config/g1.json').readAsStringSync())
            as Map<String, dynamic>;
    raw['vocalConfirmButton'] = true;
    final on = await _make(
      env,
      levelId: 'L2',
      overrideText: jsonEncode(raw),
    );
    addTearDown(on.dispose);
    env.audio.autoCompleteVoice = true;
    on.startTrial();
    await flush();
    on.tapOption(on.options.firstWhere((o) => !o.isNo));
    await flush();
    expect(on.state, G1State.s4);
    expect(on.config.vocalConfirmButton, isTrue);
    on.confirmVocal();
    expect(on.state, G1State.s5);
    expect(on.vocal, isTrue);
    expect(env.audio.voiceLog, contains('voice_g1_praise_01.wav'));
    on.continueFromS5();
    expect(env.todayEvents.last.vocal, isTrue);

    final env2 = GameTestEnv();
    addTearDown(env2.dispose);
    env2.audio.autoCompleteVoice = true;
    final off = await _make(env2, levelId: 'L2');
    addTearDown(off.dispose);
    off.startTrial();
    await flush();
    off.tapOption(off.options.firstWhere((o) => !o.isNo));
    await flush();
    expect(off.state, G1State.s4);
    off.confirmVocal();
    expect(off.state, G1State.s4);
    env2.scheduler.advance(const Duration(seconds: 3));
    await flush();
    expect(off.state, G1State.s5);
    expect(off.vocal, isFalse);
    off.continueFromS5();
    expect(env2.todayEvents.last.vocal, isFalse);
  });

  test('点灰灰重听不改变状态/事件字段', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env);
    addTearDown(c.dispose);
    c.startTrial();
    env.audio.completeNextVoice();
    await flush();
    expect(c.state, G1State.s2);
    final countBefore = env.audio.voiceLog.length;
    c.replayPrompt();
    expect(env.audio.voiceLog.length, countBefore + 1);
    expect(env.audio.voiceLog.last, 'voice_g1_ask_01.wav');
    expect(c.state, G1State.s2);
    expect(env.todayEvents, isEmpty);
    env.audio.completeAllVoices();
    await flush();
    expect(c.state, G1State.s2);
  });

  test('Demo：讲解→任务音→文字→结束，不写事件不改进度', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, levelId: 'L2');
    addTearDown(c.dispose);
    var done = 0;
    c.startDemo(() => done++);
    expect(c.demoActive, isTrue);
    expect(c.demoItemId, isNotNull);
    expect(env.audio.voiceLog, ['voice_g1_demo_say.wav']);
    expect(c.demoLabel, isNull);
    env.scheduler.advance(const Duration(seconds: 10));
    expect(done, 0);

    env.audio.completeNextVoice(); // 讲解播完 → 播 askVoice
    await flush();
    expect(env.audio.voiceLog.last, 'voice_g1_ask_01.wav');
    expect(c.demoLabel, isNull);

    env.audio.completeNextVoice(); // ask 播完 → 播物品音 + 显示文字
    await flush();
    expect(c.demoLabel, startsWith('我想要'));
    expect(env.audio.voiceLog.last, startsWith('voice_g1_want_'));

    env.audio.completeNextVoice(); // 物品音播完 → 停 800ms
    await flush();
    env.scheduler.advance(const Duration(milliseconds: 799));
    expect(done, 0);
    env.scheduler.advance(const Duration(milliseconds: 1));
    expect(done, 1);
    expect(c.demoActive, isFalse);
    expect(env.todayEvents, isEmpty);
    final progress = await env.progressStore.load('g1', defaultLevelId: 'L1');
    expect(progress.levelId, 'L1');
  });

  test('Demo L5 选项为 2 张随机物品卡 + 不要卡', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, levelId: 'L5');
    addTearDown(c.dispose);
    c.startDemo(() {});
    expect(c.demoOptions.length, 3);
    expect(c.demoOptions.where((o) => o.isNo).length, 1);
    expect(c.demoOptions.where((o) => !o.isNo).length, 2);
    expect(c.demoOptions.any((o) => o.item.id == c.demoItemId), isTrue);
  });

  test('Demo 语音关闭时不播音，动画立即按定时完成', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(
      env,
      levelId: 'L2',
      settings: const GameSettings(demoVoiceEnabled: false),
    );
    addTearDown(c.dispose);
    var done = 0;
    c.startDemo(() => done++);
    expect(env.audio.voiceLog, isEmpty);
    env.scheduler.advance(const Duration(milliseconds: 800));
    expect(c.demoLabel, startsWith('我想要'));
    env.scheduler.advance(const Duration(milliseconds: 2200));
    expect(done, 1);
    expect(env.audio.voiceLog, isEmpty);
  });

  test('Demo 讲解期间取消：迟到完成不启动动画、不回调', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, levelId: 'L2');
    addTearDown(c.dispose);
    var done = 0;
    c.startDemo(() => done++);
    c.cancelDemo();
    env.audio.completeAllVoices();
    await flush();
    env.scheduler.advance(const Duration(seconds: 10));
    expect(done, 0);
    expect(c.demoActive, isFalse);
    expect(c.demoLabel, isNull);
    expect(env.todayEvents, isEmpty);
  });
}
