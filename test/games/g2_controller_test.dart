import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/features/games/core/config/g2_config.dart';
import 'package:ai4asd/features/games/core/data/game_event.dart';
import 'package:ai4asd/features/games/core/data/game_progress.dart';
import 'package:ai4asd/features/games/g2/g2_controller.dart';

import '../support/game_test_support.dart';

Future<G2Controller> _make(
  GameTestEnv env, {
  String levelId = 'L1',
  void Function()? onFinished,
}) async {
  final config = await env.loadConfig('g2') as G2Config;
  final level = config.levelById(levelId);
  return G2Controller(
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
  test('S1 指令播两遍（第二遍高亮）后进入 S2', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env);
    addTearDown(c.dispose);
    c.startTrial();
    expect(c.state, G2State.s1);
    expect(env.audio.voiceLog.length, 1);
    env.audio.completeNextVoice();
    await flush();
    expect(c.state, G2State.s1);
    expect(env.audio.voiceLog.length, 2);
    env.scheduler.advance(const Duration(milliseconds: 500));
    expect(c.highlightFraction, greaterThan(0));
    env.audio.completeNextVoice();
    await flush();
    expect(c.state, G2State.s2);
    expect(c.highlightFraction, 1);
  });

  test('选错连错 2 次进微光；事件 result/prompt 口径（0/1/2）', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final c = await _make(env);
    addTearDown(c.dispose);
    c.startTrial();
    await flush();
    expect(c.state, G2State.s2);
    final target = c.prompt!.targetIds.first;
    final wrong =
        c.prompt!.optionIds.firstWhere((id) => id != target);

    c.tapItem(wrong);
    expect(c.state, G2State.s3b);
    expect(c.wrongCount, 1);
    expect(c.inGlow, isFalse);
    await flush();
    expect(c.state, G2State.s3b);
    env.scheduler.advance(const Duration(seconds: 3));
    await flush();
    expect(c.state, G2State.s2);

    c.tapItem(wrong);
    expect(c.wrongCount, 2);
    expect(c.inGlow, isTrue);
    await flush();
    env.scheduler.advance(const Duration(seconds: 3));
    await flush();
    expect(c.state, G2State.s2);
    c.tapItem(target);
    expect(c.state, G2State.s3);
    final event = env.todayEvents.single;
    expect(event.result, GameResult.prompted);
    expect(event.prompt, 2);
    expect(event.vocal, isFalse);
    expect(event.stimulus, c.prompt!.key);
  });

  test('一次选错后做对：result=prompted、prompt=1', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final c = await _make(env);
    addTearDown(c.dispose);
    c.startTrial();
    await flush();
    final target = c.prompt!.targetIds.first;
    final wrong = c.prompt!.optionIds.firstWhere((id) => id != target);
    c.tapItem(wrong);
    await flush();
    env.scheduler.advance(const Duration(seconds: 3));
    await flush();
    c.tapItem(target);
    final event = env.todayEvents.single;
    expect(event.result, GameResult.prompted);
    expect(event.prompt, 1);
  });

  test('点灰灰重听不改变 prompt/wrongCount，后续事件仍为 independent', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env);
    addTearDown(c.dispose);
    c.startTrial();
    env.audio.completeNextVoice();
    await flush();
    env.audio.completeNextVoice();
    await flush();
    expect(c.state, G2State.s2);
    final before = env.audio.voiceLog.length;
    c.replayPrompt();
    expect(env.audio.voiceLog.length, before + 1);
    expect(c.state, G2State.s2);
    expect(c.wrongCount, 0);
    env.audio.completeAllVoices();
    await flush();
    c.tapItem(c.prompt!.targetIds.first);
    final event = env.todayEvents.single;
    expect(event.result, GameResult.independent);
    expect(event.prompt, 0);
  });

  test('L2 拖拽判定：未入区回弹不算错、放错/错区进 S3b、正确区命中', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final c = await _make(env, levelId: 'L2');
    addTearDown(c.dispose);
    c.startTrial();
    await flush();
    expect(c.state, G2State.s2);
    final p = c.prompt!;
    final target = p.targetIds.first;
    final wrong = p.optionIds.firstWhere((id) => id != target);
    final zoneRect =
        p.zone == 'basket' ? G2Layout.basketRect : G2Layout.huihuiRect;
    final otherRect =
        p.zone == 'basket' ? G2Layout.huihuiRect : G2Layout.basketRect;

    expect(c.dropItem(target, const Offset(700, 200)), G2DropResult.rebound);
    expect(c.state, G2State.s2);
    expect(c.wrongCount, 0);
    expect(c.reboundToken, 1);

    expect(c.dropItem(wrong, zoneRect.center), G2DropResult.wrong);
    expect(c.state, G2State.s3b);
    expect(c.wrongCount, 1);
    await flush();
    env.scheduler.advance(const Duration(seconds: 3));
    await flush();

    expect(c.dropItem(target, otherRect.center), G2DropResult.wrong);
    expect(c.state, G2State.s3b);
    expect(c.wrongCount, 2);
    expect(c.inGlow, isTrue);
    await flush();
    env.scheduler.advance(const Duration(seconds: 3));
    await flush();

    expect(c.dropItem(target, zoneRect.center), G2DropResult.accepted);
    expect(c.state, G2State.s3);
    expect(env.todayEvents.single.prompt, 2);
  });

  test('L2 拖拽正确入区直接命中', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final c = await _make(env, levelId: 'L2');
    addTearDown(c.dispose);
    c.startTrial();
    await flush();
    final p = c.prompt!;
    final zoneRect =
        p.zone == 'basket' ? G2Layout.basketRect : G2Layout.huihuiRect;
    expect(c.dropItem(p.targetIds.first, zoneRect.center),
        G2DropResult.accepted);
    expect(c.state, G2State.s3);
    expect(env.todayEvents.single.result, GameResult.independent);
  });

  test('L4 顺序：先放第二步物品进 S3b，按顺序放两步才正确', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final c = await _make(env, levelId: 'L4');
    addTearDown(c.dispose);
    c.startTrial();
    await flush();
    final p = c.prompt!;
    expect(p.targetIds.length, 2);
    final first = p.targetIds[0];
    final second = p.targetIds[1];
    final basket = G2Layout.basketRect.center;

    expect(c.dropItem(second, basket), G2DropResult.wrong);
    expect(c.state, G2State.s3b);
    await flush();
    env.scheduler.advance(const Duration(seconds: 3));
    await flush();
    expect(c.state, G2State.s2);

    expect(c.dropItem(first, basket), G2DropResult.placedFirst);
    expect(c.state, G2State.s2);
    expect(c.seqStep, 1);
    expect(c.dropItem(second, basket), G2DropResult.accepted);
    expect(c.state, G2State.s3);
    expect(env.todayEvents.single.stimulus, p.key);
  });

  test('L4 顺序：第一步已接受后再点击/拖放不触发 S3b、不增加 wrongCount', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final c = await _make(env, levelId: 'L4');
    addTearDown(c.dispose);
    c.startTrial();
    await flush();
    final p = c.prompt!;
    final first = p.targetIds[0];
    final second = p.targetIds[1];
    final basket = G2Layout.basketRect.center;

    expect(c.dropItem(first, basket), G2DropResult.placedFirst);
    expect(c.seqStep, 1);

    c.tapItem(first);
    expect(c.state, G2State.s2);
    expect(c.wrongCount, 0);
    expect(c.seqStep, 1);

    expect(c.dropItem(first, basket), G2DropResult.rebound);
    expect(c.state, G2State.s2);
    expect(c.wrongCount, 0);
    expect(c.seqStep, 1);

    expect(c.dropItem(first, G2Layout.huihuiRect.center), G2DropResult.rebound);
    expect(c.state, G2State.s2);
    expect(c.wrongCount, 0);

    expect(c.dropItem(second, basket), G2DropResult.accepted);
    expect(c.state, G2State.s3);
    final event = env.todayEvents.single;
    expect(event.result, GameResult.independent);
    expect(event.prompt, 0);
  });

  test('L5 类别题任一目标类别物品正确', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    final c = await _make(env, levelId: 'L5');
    addTearDown(c.dispose);
    c.startTrial();
    await flush();
    final p = c.prompt!;
    expect(p.action, 'category');
    expect(c.dropItem(p.targetIds.first, G2Layout.huihuiRect.center),
        G2DropResult.accepted);
    expect(c.state, G2State.s3);
  });

  test('一轮 4 题完成推进 L2 并写 4 条事件（duration 含等待）', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    env.audio.autoCompleteVoice = true;
    var finished = 0;
    final c = await _make(env, onFinished: () => finished++);
    addTearDown(c.dispose);
    c.startTrial();
    await flush();
    for (var i = 0; i < 4; i++) {
      expect(c.state, G2State.s2);
      env.scheduler.advance(const Duration(milliseconds: 1200));
      c.tapItem(c.prompt!.targetIds.first);
      expect(c.state, G2State.s3);
      env.scheduler.advance(const Duration(milliseconds: 1000));
      await flush();
    }
    expect(finished, 1);
    final events = env.todayEvents;
    expect(events.length, 4);
    expect(events.map((e) => e.trial).toList(), [1, 2, 3, 4]);
    expect(events.every((e) => e.durationMs == 1200), isTrue);
    final progress =
        await env.progressStore.load('g2', defaultLevelId: 'L1');
    expect(progress.levelId, 'L2');
  });
}
