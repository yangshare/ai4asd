import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/features/games/core/config/g4_config.dart';
import 'package:ai4asd/features/games/core/config/game_settings.dart';
import 'package:ai4asd/features/games/core/data/game_event.dart';
import 'package:ai4asd/features/games/core/data/game_progress.dart';
import 'package:ai4asd/features/games/g4/g4_controller.dart';

import '../support/game_test_support.dart';

Future<G4Controller> _make(
  GameTestEnv env, {
  String levelId = 'L1',
  GameSettings settings = const GameSettings(),
  void Function()? onFinished,
}) async {
  final config = await env.loadConfig('g4') as G4Config;
  final level = config.levelById(levelId);
  return G4Controller(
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

void _performCut(G4Controller c, {required int inBand, required int total}) {
  final center = G4Layout.foodCardRect.center;
  final x0 = center.dx - G4Layout.cutLineHalfLength;
  final x1 = center.dx + G4Layout.cutLineHalfLength;
  final points = <Offset>[];
  for (var i = 0; i < inBand; i++) {
    final t = inBand == 1 ? 0.5 : i / (inBand - 1);
    points.add(Offset(x0 + (x1 - x0) * t, center.dy));
  }
  for (var i = 0; i < total - inBand; i++) {
    points.add(Offset(x1, center.dy + (i.isEven ? 80 : -80)));
  }
  c.beginCutDrag(points.first);
  for (var i = 1; i < points.length; i++) {
    c.updateCutDrag(points[i]);
  }
  c.endCutDrag();
}

void _toCut(GameTestEnv env, G4Controller c) {
  c.startTrial();
  c.selectFood(c.config.foods.first.id);
  env.scheduler.advance(const Duration(milliseconds: 400));
  expect(c.step, G4Step.cut);
}

void _toCook(GameTestEnv env, G4Controller c) {
  _toCut(env, c);
  _performCut(c, inBand: 80, total: 100);
  expect(c.step, G4Step.cook);
}

void _toBlow(GameTestEnv env, G4Controller c) {
  _toCook(env, c);
  c.endPotDrop(G4Layout.stoveRect.center);
  env.scheduler.advance(const Duration(seconds: 3));
  expect(c.step, G4Step.blow);
}

void _toFeed(GameTestEnv env, G4Controller c) {
  _toBlow(env, c);
  c.startBlowHold();
  env.scheduler.advance(const Duration(milliseconds: 1500));
  expect(c.step, G4Step.feed);
}

void main() {
  test('L1 五步全单击，事件 5 条并推进 L2', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    var finished = 0;
    final c = await _make(env, levelId: 'L1', onFinished: () => finished++);
    addTearDown(c.dispose);
    c.startTrial();
    expect(c.step, G4Step.select);
    c.selectFood('fish');
    expect(c.step, G4Step.select);
    env.scheduler.advance(const Duration(milliseconds: 400));
    expect(c.step, G4Step.cut);
    c.singleTapStep();
    expect(c.step, G4Step.cook);
    c.singleTapStep();
    expect(c.step, G4Step.blow);
    c.singleTapStep();
    expect(c.step, G4Step.feed);
    c.singleTapStep();
    expect(c.step, G4Step.done);
    expect(finished, 1);
    final events = env.todayEvents;
    expect(events.length, 5);
    expect(events.map((e) => e.stimulus).toList(),
        ['select', 'cut', 'cook', 'blow', 'feed']);
    expect(events.map((e) => e.trial).toList(), [1, 2, 3, 4, 5]);
    expect(events.every((e) => e.result == GameResult.independent), isTrue);
    expect(events.every((e) => e.prompt == 0), isTrue);
    final progress =
        await env.progressStore.load('g4', defaultLevelId: 'L1');
    expect(progress.levelId, 'L2');
  });

  test('startTrial 前调用 selectFood 被忽略，不抛空断言', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, levelId: 'L2');
    addTearDown(c.dispose);
    c.selectFood('fish');
    expect(c.step, G4Step.select);
    expect(c.selectedFood, isNull);
    expect(env.todayEvents, isEmpty);
    c.startTrial();
    expect(c.step, G4Step.select);
    c.selectFood('fish');
    expect(c.selectedFood?.id, 'fish');
  });

  test('L2 切线：79% 带内失败、80% 带内成功且行程达标', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, levelId: 'L2');
    addTearDown(c.dispose);
    _toCut(env, c);
    _performCut(c, inBand: 79, total: 100);
    expect(c.step, G4Step.cut);
    expect(env.todayEvents.length, 1); // 只有 select 事件
    _performCut(c, inBand: 80, total: 100);
    expect(c.step, G4Step.cook);
    expect(env.todayEvents.length, 2);
    expect(env.todayEvents.last.stimulus, 'cut');
  });

  test('L2 拖锅：外扩 20% 外回弹不算错；命中后 boilSeconds 进度条完成', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, levelId: 'L2');
    addTearDown(c.dispose);
    _toCook(env, c);
    c.endPotDrop(const Offset(100, 100));
    expect(c.reboundToken, 1);
    expect(c.step, G4Step.cook);
    expect(c.cooking, isFalse);

    c.endPotDrop(G4Layout.stoveRect.center);
    expect(c.cooking, isTrue);
    env.scheduler.advance(const Duration(milliseconds: 1500));
    expect(c.boilProgress, closeTo(0.5, 0.001));
    env.scheduler.advance(const Duration(milliseconds: 1500));
    expect(c.step, G4Step.blow);
    expect(env.todayEvents.map((e) => e.stimulus).toList(),
        ['select', 'cut', 'cook']);
  });

  test('L2 吹气：长按 1500ms 填满；松手 0.5 倍回落不清零，再按继续', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, levelId: 'L2');
    addTearDown(c.dispose);
    _toBlow(env, c);
    c.startBlowHold();
    env.scheduler.advance(const Duration(milliseconds: 750));
    expect(c.blowProgress, closeTo(0.5, 0.01));
    c.stopBlowHold();
    env.scheduler.advance(const Duration(milliseconds: 500));
    expect(c.blowProgress, closeTo(0.3333, 0.01));
    expect(c.blowProgress, greaterThan(0));
    c.startBlowHold();
    env.scheduler.advance(const Duration(milliseconds: 1000));
    expect(c.step, G4Step.feed);
    expect(env.todayEvents.map((e) => e.stimulus).toList(),
        ['select', 'cut', 'cook', 'blow']);
  });

  test('L2 喂食：嘴部区域外回弹；命中完成流程并推进 L3', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    var finished = 0;
    final c = await _make(env, levelId: 'L2', onFinished: () => finished++);
    addTearDown(c.dispose);
    _toFeed(env, c);
    c.endFeedDrop(const Offset(100, 100));
    expect(c.reboundToken, 1);
    expect(c.step, G4Step.feed);
    c.endFeedDrop(G4Layout.huihuiMouthRect().center);
    expect(c.step, G4Step.done);
    expect(finished, 1);
    expect(c.feedCelebrating, isTrue);
    final events = env.todayEvents;
    expect(events.length, 5);
    expect(events.map((e) => e.stimulus).toList(),
        ['select', 'cut', 'cook', 'blow', 'feed']);
    final progress =
        await env.progressStore.load('g4', defaultLevelId: 'L1');
    expect(progress.levelId, 'L3');
    expect(env.audio.sfxLog, containsAll(['sfx_chomp.wav', 'sfx_purr.wav', 'sfx_heart.wav']));
  });

  test('L3 步骤 1 听指令选：错点仅晃动且 result/prompt 标记 prompted/1', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, levelId: 'L3');
    addTearDown(c.dispose);
    c.startTrial();
    expect(c.step1CueVisible, isTrue);
    final targetId = c.targetFoodId!;
    final wrong = c.config.foods.firstWhere((f) => f.id != targetId);
    c.selectFood(wrong.id);
    expect(c.step, G4Step.select);
    expect(c.step1WrongOccurred, isTrue);
    expect(c.wobbleTargetToken, 1);
    expect(env.todayEvents, isEmpty);
    c.tapHuihui();
    expect(c.step1HintToken, 1);
    expect(c.step1WrongOccurred, isTrue);
    c.selectFood(targetId);
    expect(c.step1WrongOccurred, isTrue);
    env.scheduler.advance(const Duration(milliseconds: 400));
    expect(c.step, G4Step.cut);
    _performCut(c, inBand: 80, total: 100);
    c.endPotDrop(G4Layout.stoveRect.center);
    env.scheduler.advance(const Duration(seconds: 3));
    c.startBlowHold();
    env.scheduler.advance(const Duration(milliseconds: 1500));
    c.endFeedDrop(G4Layout.huihuiMouthRect().center);
    final events = env.todayEvents;
    expect(events.length, 5);
    expect(events.first.trial, 1);
    expect(events.first.result, GameResult.prompted);
    expect(events.first.prompt, 1);
    expect(events.skip(1).every((e) => e.result == GameResult.independent), isTrue);
    expect(events.skip(1).every((e) => e.prompt == 0), isTrue);
  });

  test('L4 flowChart half_then_off：步骤 1–2 显示，步骤 3 起隐藏；step1Cue=false',
      () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, levelId: 'L4');
    addTearDown(c.dispose);
    c.startTrial();
    expect(c.step1CueVisible, isFalse);
    expect(c.showFlowChart, isTrue);
    c.selectFood('fish');
    env.scheduler.advance(const Duration(milliseconds: 400));
    expect(c.step, G4Step.cut);
    expect(c.showFlowChart, isTrue);
    _performCut(c, inBand: 80, total: 100);
    expect(c.step, G4Step.cook);
    expect(c.showFlowChart, isFalse);
    c.endPotDrop(G4Layout.stoveRect.center);
    env.scheduler.advance(const Duration(seconds: 3));
    c.startBlowHold();
    env.scheduler.advance(const Duration(milliseconds: 1500));
    c.endFeedDrop(G4Layout.huihuiMouthRect().center);
    expect(env.todayEvents.length, 5);
  });

  test('Demo：先播讲解再点亮流程图标与食物脉冲，4 秒后回调', () async {
    final env = GameTestEnv();
    addTearDown(env.dispose);
    final c = await _make(env, levelId: 'L2');
    addTearDown(c.dispose);
    var done = 0;
    c.startDemo(() => done++);
    expect(c.demoActive, isTrue);
    expect(env.audio.voiceLog, ['voice_g4_demo_full.wav']);
    env.scheduler.advance(const Duration(seconds: 5));
    expect(c.demoFlowIndex, 0);
    expect(c.demoFoodPulse, isFalse);

    env.audio.completeNextVoice();
    await flush();
    for (var i = 1; i <= 4; i++) {
      env.scheduler.advance(const Duration(milliseconds: 600));
      expect(c.demoFlowIndex, i);
    }
    expect(c.demoFoodPulse, isFalse);
    env.scheduler.advance(const Duration(milliseconds: 600));
    expect(c.demoFoodPulse, isTrue);
    env.scheduler.advance(const Duration(milliseconds: 999));
    expect(done, 0);
    env.scheduler.advance(const Duration(milliseconds: 1));
    expect(done, 1);
    expect(c.demoActive, isFalse);
    expect(c.demoFlowIndex, 0);
    expect(c.demoFoodPulse, isFalse);
    expect(env.todayEvents, isEmpty);
  });

  test('Demo 语音关闭时立即播放且不播音', () async {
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
    env.scheduler.advance(const Duration(milliseconds: 600));
    expect(c.demoFlowIndex, 1);
    env.scheduler.advance(const Duration(milliseconds: 3400));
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
    expect(env.audio.voiceLog, ['voice_g4_demo_choose.wav']);
    c.cancelDemo();
    env.audio.completeAllVoices();
    await flush();
    env.scheduler.advance(const Duration(seconds: 6));
    expect(done, 0);
    expect(c.demoFlowIndex, 0);
  });
}
