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
    expect(c.levels.map((l) => l.id).toList(), ['L1', 'L2', 'L3', 'L4', 'L5']);
    final l4 = c.levelById('L4');
    expect(l4.choices, 3);
    expect(l4.demo, isTrue);
    expect(l4.wait, 5);
    expect(l4.special, 'wait_card');
    expect(l4.hourglass, 'ui_hourglass@2x.png');
    expect(l4.pass.type, 'parent_judge');
    expect(c.levelById('L1').pass.type, 'streak');
    expect(c.levelById('L1').pass.count, 3);
    expect(c.levelById('L2').pass.type, 'vocal_or_calm');
    expect(c.levelById('L5').special, 'no_option');
  });

  test('g2 解析全部字段', () async {
    final c = await loadShippedConfig('g2') as G2Config;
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
    expect(c.levelById('L1').template, 'tap');
    expect(c.levelById('L2').drag, isTrue);
    expect(c.levelById('L3').drag, isFalse);
    expect(c.levelById('L5').choices, 4);
  });

  test('g3 解析全部字段', () async {
    final c = await loadShippedConfig('g3') as G3Config;
    expect(c.bubblesPerRound, 10);
    expect(c.bg, 'g3/bg_fallback_sky.jpg');
    expect(c.avatars.players.length, 4);
    expect(c.avatars.players.first.photo, isNull);
    expect(c.avatars.players.first.turnVoice, isNull);
    expect(c.noteSfx.length, 5);
    expect(c.levelById('L1').sway, 40);
    expect(c.levelById('L4').sway, 80);
    expect(c.levelById('L3').waitTurn, 5);
    expect(c.levelById('L4').avatars, 3);
  });

  test('g4 解析全部字段', () async {
    final c = await loadShippedConfig('g4') as G4Config;
    expect(c.boilSeconds, 3);
    expect(c.blowHoldMs, 1500);
    expect(c.endVoice, 'voice_g4_end_01.wav');
    expect(c.foods.length, 4);
    expect(c.flowIcons.length, 5);
    expect(c.sfx['select'], 'sfx_ding.wav');
    expect(c.progress.ringFill, 'ui_progress_ring_fill@2x.png');
    expect(c.levelById('L1').mode, 'single_click_all');
    expect(c.levelById('L3').mode, 'listen_choose_step1');
    expect(c.levelById('L4').flowChart, 'half_then_off');
    expect(c.levelById('L4').step1Cue, isFalse);
    expect(c.levelById('L2').step1Cue, isTrue);
  });

  test('g5 解析全部字段', () async {
    final c = await loadShippedConfig('g5') as G5Config;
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
    expect(c.levelById('L1').mode, 'A');
    expect(c.levelById('L1').wait, 6);
    expect(c.levelById('L3').mode, 'B');
    expect(c.levelById('L5').gapPerLine, 3);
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
    expect(config.levels, isNotEmpty);
    expect(config.levels.first.id, 'L1');
    final log = File('${dir.path}/game_error.log').readAsStringSync();
    expect(log, contains('trialsPerRound'));
    expect(log, contains('levels'));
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
    expect(config.levels.first.id, 'L1');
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
  });

  test('g4 boilSeconds 夹在 1–8', () async {
    final config = G4Config.fromJson({
      'gameId': 'g4',
      'bg': 'g4/bg/g4_bg_kitchen.jpg',
      'boilSeconds': 99,
      'blowHoldMs': 1500,
      'endVoice': 'voice_g4_end_01.wav',
      'levels': [
        {'id': 'L1', 'mode': 'full_input'},
      ],
    });
    expect(config.boilSeconds, 8);
    expect(config.foods, isNotEmpty);
  });
}
