import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/features/games/core/config/g1_config.dart';
import 'package:ai4asd/features/games/core/config/g2_config.dart';
import 'package:ai4asd/features/games/core/config/g3_config.dart';
import 'package:ai4asd/features/games/core/config/g4_config.dart';
import 'package:ai4asd/features/games/core/config/g5_config.dart';
import 'package:ai4asd/features/games/core/config/game_config_repository.dart';

import '../support/game_test_support.dart';

void main() {
  test('g1 解析全部字段', () async {
    final c = await loadShippedConfig('g1') as G1Config;
    expect(c.trialsPerRound, 4);
    expect(c.waitSeconds, 3);
    expect(c.vocalConfirmButton, isFalse);
    expect(c.givers.map((g) => g.name).toList(), ['妈妈', '爸爸', '奶奶']);
    expect(c.items.map((i) => i.id).toList(), ['bubble', 'yogurt', 'cookie']);
    expect(c.noCard.id, 'no');
    expect(c.title, '我想要');
    expect(c.modes.map((m) => m.id).toList(), ['pick', 'say', 'wait', 'no']);
    expect(c.modes.map((m) => m.label).toList(), ['选一选', '说一说', '等一等', '不要']);
    expect(c.modes.map((m) => m.cardImage).toList(), [
      'ui_mode_g1_pick@2x.png', 'ui_mode_g1_say@2x.png',
      'ui_mode_g1_wait@2x.png', 'ui_mode_g1_no@2x.png',
    ]);
    expect(c.modeById('wait').choices, 3);
    expect(c.modeById('wait').wait, 5);
    expect(c.modeById('wait').special, 'wait_card');
    expect(c.modeById('wait').hourglass, isNotEmpty);
    expect(c.modeById('no').special, 'no_option');
    expect(c.modeById('pick').demo, isTrue);
    expect(c.modeById('missing').id, 'pick');
    expect(c.modes.map((m) => m.demoVoice).toList(), [
      'voice_g1_demo_pick.wav', 'voice_g1_demo_say.wav',
      'voice_g1_demo_wait.wav', 'voice_g1_demo_no.wav',
    ]);
    expect(c.modeCards.length, 4);
    expect(c.modeCards.first.voice, 'voice_mode_pick.wav');
  });

  test('g2 解析全部字段', () async {
    final c = await loadShippedConfig('g2') as G2Config;
    expect(c.title, '听指令小管家');
    expect(c.trialsPerRound, 4);
    expect(c.askVoices.length, 17);
    expect(c.askTexts.length, 17);
    expect(c.items.length, 6);
    expect(c.huihuiTarget.label, '年糕');
    expect(c.askTexts['give_car'], '把小汽车给年糕');
    expect(c.askTexts['cat_toy'], '把玩的东西给年糕');
    expect(c.askTexts.values.any((t) => t.contains('灰灰')), isFalse);
    final apple = c.itemById('apple_red')!;
    expect(apple.voiceKey, 'apple');
    expect(apple.colorKey, 'red');
    expect(c.modes.map((m) => m.id).toList(),
        ['tap', 'putin', 'color', 'seq', 'category']);
    expect(c.modeById('tap').template, 'tap');
    expect(c.modeById('putin').drag, isTrue);
    expect(c.modeById('color').drag, isFalse);
    expect(c.modeById('category').choices, 4);
    expect(c.modes.map((m) => m.demoVoice).toList(), [
      'voice_g2_demo_tap.wav', 'voice_g2_demo_putin.wav', 'voice_g2_demo_color.wav',
      'voice_g2_demo_seq.wav', 'voice_g2_demo_category.wav',
    ]);
  });

  test('g3 解析全部字段', () async {
    final c = await loadShippedConfig('g3') as G3Config;
    expect(c.title, '泡泡轮流站');
    expect(c.bubblesPerRound, 10);
    expect(c.bg, 'g3/bg_fallback_sky.jpg');
    expect(c.avatars.players.length, 4);
    expect(c.avatars.players.first.photo, isNull);
    expect(c.avatars.players.first.turnVoice, isNull);
    expect(c.noteSfx.length, 5);
    expect(c.modes.map((m) => m.id).toList(), ['turn', 'wait', 'three']);
    expect(c.modeById('turn').sway, 60);
    expect(c.modeById('three').sway, 80);
    expect(c.modeById('wait').waitTurn, 5);
    expect(c.modeById('three').avatars, 3);
    expect(c.modes.map((m) => m.demoVoice).toList(), [
      'voice_g3_demo_turn.wav', 'voice_g3_demo_wait.wav', 'voice_g3_demo_wait.wav',
    ]);
  });

  test('g4 解析全部字段', () async {
    final c = await loadShippedConfig('g4') as G4Config;
    expect(c.title, '照顾年糕');
    expect(c.boilSeconds, 3);
    expect(c.blowHoldMs, 1500);
    expect(c.endVoice, 'voice_g4_end_01.wav');
    expect(c.foods.length, 4);
    expect(c.flowIcons.length, 5);
    expect(c.sfx['select'], 'sfx_ding.wav');
    expect(c.progress.ringFill, 'ui_progress_ring_fill@2x.png');
    expect(c.modes.map((m) => m.id).toList(), ['click', 'full', 'listen', 'flow']);
    expect(c.modeById('click').kind, 'single_click_all');
    expect(c.modeById('listen').kind, 'listen_choose_step1');
    expect(c.modeById('flow').flowChart, 'half_then_off');
    expect(c.modeById('flow').step1Cue, isFalse);
    expect(c.modeById('full').step1Cue, isTrue);
    expect(c.modes.map((m) => m.demoVoice).toList(), [
      'voice_g4_demo_click.wav', 'voice_g4_demo_full.wav',
      'voice_g4_demo_choose.wav', 'voice_g4_demo_full.wav',
    ]);
  });

  test('g5 解析全部字段', () async {
    final c = await loadShippedConfig('g5') as G5Config;
    expect(c.title, '年糕音乐会');
    expect(c.timeoutSeconds, 10);
    expect(c.animals.length, 4);
    expect(c.animals.every((a) => a.enabled), isTrue);
    expect(c.songs.length, 1);
    final song = c.songs.first;
    expect(song.songId, 'star');
    expect(song.lines.length, 6);
    expect(song.lines.first.charTimingsMs.length, 8);
    expect(song.lines.last.hint, isNull);
    expect(c.gapPositionsFor(1), [4]);
    expect(c.gapPositionsFor(3), [2, 4, 5]);
    expect(c.modes.map((m) => m.id).toList(), ['animals', 'song']);
    expect(c.modeById('animals').kind, 'A');
    expect(c.modeById('animals').wait, 6);
    expect(c.modeById('song').kind, 'B');
    expect(c.modeById('song').gapPerLine, 1);
    expect(c.modes.map((m) => m.demoVoice).toList(), [
      'voice_g5_demo_animals.wav', 'voice_g5_demo_song.wav',
    ]);
  });

  test('demoVoice 缺省为空串且 fallback 带讲解', () {
    expect(G1ModeConfig.fromJson({'id': 'pick'}).demoVoice, '');
    expect(G2ModeConfig.fromJson({'id': 'tap'}).demoVoice, '');
    expect(G3ModeConfig.fromJson({'id': 'turn'}).demoVoice, '');
    expect(G4ModeConfig.fromJson({'id': 'click'}).demoVoice, '');
    expect(G5ModeConfig.fromJson({'id': 'animals'}).demoVoice, '');
    expect(G1Config.fallback().modes.first.demo, isTrue);
    expect(G1Config.fallback().modes.first.demoVoice, 'voice_g1_demo_pick.wav');
    expect(G2Config.fallback().modes.first.demoVoice, 'voice_g2_demo_tap.wav');
    expect(G3Config.fallback().modes.first.demoVoice, 'voice_g3_demo_turn.wav');
    expect(G4Config.fallback().modes.first.demoVoice, 'voice_g4_demo_click.wav');
    expect(G5Config.fallback().modes.first.demoVoice, 'voice_g5_demo_animals.wav');
  });

  test('缺失字段使用默认值并写日志', () async {
    final dir = Directory.systemTemp.createTempSync('ai4asd_cfg_missing_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final repo = GameConfigRepository(
      gamesDir: dir,
      assetLoader: (key) async => '{}',
    );
    final config = await repo.load('g2') as G2Config;
    expect(config.trialsPerRound, 4);
    expect(config.huihuiTarget.label, '年糕');
    expect(config.modes, isNotEmpty);
    expect(config.modes.first.id, 'tap');
    final log = File('${dir.path}/game_error.log').readAsStringSync();
    expect(log, contains('trialsPerRound'));
    expect(log, contains('modes'));
  });

  test('损坏 JSON 回退内置默认并写日志', () async {
    final dir = Directory.systemTemp.createTempSync('ai4asd_cfg_bad_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final repo = GameConfigRepository(
      gamesDir: dir,
      assetLoader: (key) async => '{not json',
    );
    final config = await repo.load('g1') as G1Config;
    expect(config.gameId, 'g1');
    expect(config.modes.first.id, 'pick');
    expect(config.items, isNotEmpty);
    final log = File('${dir.path}/game_error.log').readAsStringSync();
    expect(log, contains('解析失败'));
    expect(log, contains('内置默认配置'));
  });

  test('覆盖层 documents/games/config 优先读取', () async {
    final dir = Directory.systemTemp.createTempSync('ai4asd_cfg_override_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final override = jsonEncode({
      'gameId': 'g1',
      'trialsPerRound': 9,
    });
    final config = await loadShippedConfig(
      'g1',
      gamesDir: dir,
      overrideText: override,
    ) as G1Config;
    expect(config.trialsPerRound, 9);
    expect(config.items, isNotEmpty);
    expect(config.modes.first.id, 'pick');
    final log = File('${dir.path}/game_error.log').readAsStringSync();
    expect(log, contains('modes'));
  });

  test('g4 boilSeconds 夹在 1–8', () async {
    final config = G4Config.fromJson({
      'gameId': 'g4',
      'bg': 'g4/bg/g4_bg_kitchen.jpg',
      'boilSeconds': 99,
      'blowHoldMs': 1500,
      'endVoice': 'voice_g4_end_01.wav',
      'modes': [
        {'id': 'full', 'kind': 'full_input'},
      ],
    });
    expect(config.boilSeconds, 8);
    expect(config.foods, isNotEmpty);
  });
}
