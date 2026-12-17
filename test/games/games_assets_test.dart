import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _config(String id) =>
    jsonDecode(File('assets/games/config/$id.json').readAsStringSync())
        as Map<String, dynamic>;

String? _resolveRef(String ref) {
  if (ref.startsWith('assets/')) return ref;
  if (ref.contains('/')) return 'assets/games/$ref';
  if (ref.startsWith('voice_')) return 'assets/games/common/voice/$ref';
  if (ref.startsWith('sfx_')) return 'assets/games/common/sfx/$ref';
  if (ref.startsWith('ui_')) return 'assets/games/common/ui/$ref';
  return 'assets/games/$ref';
}

void _collectMedia(Object? node, List<String> out) {
  if (node is String) {
    if (node.endsWith('.png') ||
        node.endsWith('.jpg') ||
        node.endsWith('.wav')) {
      out.add(node);
    }
  } else if (node is List) {
    for (final item in node) {
      _collectMedia(item, out);
    }
  } else if (node is Map) {
    for (final value in node.values) {
      _collectMedia(value, out);
    }
  }
}

const _demoVoices = [
  'voice_g1_demo_pick.wav', 'voice_g1_demo_say.wav',
  'voice_g1_demo_wait.wav', 'voice_g1_demo_no.wav',
  'voice_g2_demo_tap.wav', 'voice_g2_demo_putin.wav',
  'voice_g2_demo_color.wav', 'voice_g2_demo_seq.wav',
  'voice_g2_demo_category.wav',
  'voice_g3_demo_turn.wav', 'voice_g3_demo_wait.wav',
  'voice_g4_demo_click.wav', 'voice_g4_demo_full.wav',
  'voice_g4_demo_choose.wav',
  'voice_g5_demo_animals.wav', 'voice_g5_demo_song.wav',
];

const _modeCards = [
  'g1_pick', 'g1_say', 'g1_wait', 'g1_no',
  'g2_tap', 'g2_putin', 'g2_color', 'g2_seq', 'g2_category',
  'g3_turn', 'g3_wait', 'g3_three',
  'g4_click', 'g4_full', 'g4_listen', 'g4_flow',
  'g5_animals', 'g5_song',
];

const _modeVoices = [
  'voice_mode_pick.wav', 'voice_mode_say.wav', 'voice_mode_wait.wav',
  'voice_mode_no.wav', 'voice_mode_tap.wav', 'voice_mode_putin.wav',
  'voice_mode_color.wav', 'voice_mode_seq.wav', 'voice_mode_category.wav',
  'voice_mode_turn.wav', 'voice_mode_three.wav', 'voice_mode_full.wav',
  'voice_mode_listen.wav', 'voice_mode_flow.wav', 'voice_mode_animals.wav',
  'voice_mode_song.wav',
];

void main() {
  test('assets/games 共 204 个文件且未复制 _tools', () {
    final root = Directory('assets/games');
    expect(root.existsSync(), isTrue);
    final files = root
        .listSync(recursive: true)
        .whereType<File>()
        .toList();
    expect(files.length, 204);
    for (final file in files) {
      expect(file.path.contains('_tools'), isFalse, reason: file.path);
    }
  });

  test('Demo 讲解语音 16 条齐全且与素材包副本一致', () {
    for (final name in _demoVoices) {
      final app = File('assets/games/common/voice/$name');
      final pkg = File(
        'docs/游戏模块/平板游戏素材包V1.0/assets/common/voice/$name',
      );
      expect(app.existsSync(), isTrue, reason: name);
      expect(pkg.existsSync(), isTrue, reason: name);
      expect(app.lengthSync(), greaterThan(10000), reason: name);
      expect(app.readAsBytesSync(), pkg.readAsBytesSync(), reason: name);
    }
  });

  test('模式卡片图 18 张齐全且与素材包副本一致', () {
    for (final name in _modeCards) {
      final file = 'ui_mode_$name@2x.png';
      final app = File('assets/games/common/ui/$file');
      final pkg = File('docs/游戏模块/平板游戏素材包V1.0/assets/common/ui/$file');
      expect(app.existsSync(), isTrue, reason: file);
      expect(pkg.existsSync(), isTrue, reason: file);
      // 纯数字卡（g1_wait 大数字 5）约 9 KB，其余复用素材卡更大。
      expect(app.lengthSync(), greaterThan(5000), reason: file);
      expect(app.readAsBytesSync(), pkg.readAsBytesSync(), reason: file);
    }
  });

  test('模式名语音 16 条齐全且与素材包副本一致', () {
    for (final name in _modeVoices) {
      final app = File('assets/games/common/voice/$name');
      final pkg = File('docs/游戏模块/平板游戏素材包V1.0/assets/common/voice/$name');
      expect(app.existsSync(), isTrue, reason: name);
      expect(pkg.existsSync(), isTrue, reason: name);
      expect(app.lengthSync(), greaterThan(10000), reason: name);
      expect(app.readAsBytesSync(), pkg.readAsBytesSync(), reason: name);
    }
  });

  test('五份配置每个模式字段齐全且 g1 全部开启 Demo', () {
    const titles = {
      'g1': '我想要',
      'g2': '听指令小管家',
      'g3': '泡泡轮流站',
      'g4': '照顾年糕',
      'g5': '年糕音乐会',
    };
    for (final gameId in ['g1', 'g2', 'g3', 'g4', 'g5']) {
      final data = _config(gameId);
      expect(data['title'], titles[gameId], reason: gameId);
      final modes = (data['modes'] as List).cast<Map>();
      expect(modes, isNotEmpty, reason: gameId);
      for (final mode in modes) {
        expect(mode['demoVoice'], isA<String>(), reason: '$gameId ${mode['id']}');
        expect((mode['demoVoice'] as String).isNotEmpty, isTrue,
            reason: '$gameId ${mode['id']}');
        for (final key in ['label', 'cardImage', 'voice']) {
          expect(mode[key], isA<String>(),
              reason: '$gameId ${mode['id']} $key');
          expect((mode[key] as String).isNotEmpty, isTrue,
              reason: '$gameId ${mode['id']} $key');
        }
      }
    }
    final g1Modes = (_config('g1')['modes'] as List).cast<Map>();
    for (final mode in g1Modes) {
      expect(mode['demo'], isTrue, reason: 'g1 ${mode['id']}');
    }
  });

  test('五份配置引用的图片/音频均存在', () {
    for (final gameId in ['g1', 'g2', 'g3', 'g4', 'g5']) {
      final refs = <String>[];
      _collectMedia(_config(gameId), refs);
      expect(refs, isNotEmpty, reason: gameId);
      for (final ref in refs) {
        final path = _resolveRef(ref)!;
        expect(File(path).existsSync(), isTrue,
            reason: '$gameId 引用不存在: $ref -> $path');
      }
    }
  });

  test('灰灰绑定图层齐全且旧序列帧已移除', () {
    const rigDir = 'assets/games/common/huihui/rig';
    for (final name in [
      'huihui_tail.png',
      'huihui_body.png',
      'huihui_foot_left.png',
      'huihui_foot_right.png',
      'huihui_arm_left.png',
      'huihui_arm_right.png',
      'huihui_head_normal.png',
      'huihui_head_happy.png',
      'huihui_head_sleepy.png',
      'huihui_spoon.png',
    ]) {
      expect(File('$rigDir/$name').existsSync(), isTrue, reason: name);
    }
    expect(File('assets/games/common/huihui/huihui_model_sheet.png').existsSync(),
        isFalse);
    expect(Directory('assets/games/common/huihui/huihui_idle').existsSync(), isFalse);
  });

  test('g2 配置补充字段完整', () {
    final data = _config('g2');
    expect(data['trialsPerRound'], 4);
    final askVoices = (data['askVoices'] as Map).keys.toSet();
    final askTexts = (data['askTexts'] as Map).keys.toSet();
    expect(data['askTexts'], isA<Map>());
    expect(askTexts, askVoices);
    expect(askTexts.length, 17);
    final items = (data['items'] as List).cast<Map>();
    for (final item in items) {
      expect(item['voiceKey'], isA<String>());
      expect((item['voiceKey'] as String).isNotEmpty, isTrue);
      expect(item['colorKey'], isA<String>());
      expect((item['colorKey'] as String).isNotEmpty, isTrue);
    }
  });

  test('g3 配置补充 bg 与各模式 sway', () {
    final data = _config('g3');
    expect(data['bg'], 'g3/bg_fallback_sky.jpg');
    expect(File('assets/games/g3/bg_fallback_sky.jpg').existsSync(), isTrue);
    final modes = (data['modes'] as List).cast<Map>();
    final sw = {for (final m in modes) m['id'] as String: m['sway']};
    expect(sw, {'turn': 60, 'wait': 70, 'three': 80});
  });

  test('g5 配置 gapPositions 与 charTimingsMs 合法', () {
    final data = _config('g5');
    final gapPositions = data['gapPositions'] as Map<String, dynamic>;
    expect(gapPositions.keys.toSet(), {'1', '2', '3'});
    expect(gapPositions['1'], [4]);
    expect(gapPositions['2'], [2, 4]);
    expect(gapPositions['3'], [2, 4, 5]);
    final songs = (data['songs'] as List).cast<Map>();
    expect(songs, isNotEmpty);
    for (final song in songs) {
      final lines = (song['lines'] as List).cast<Map>();
      for (final line in lines) {
        final text = line['text'] as String;
        final timings = (line['charTimingsMs'] as List).cast<int>();
        expect(timings.length, text.length + 1, reason: text);
        expect(timings.first, 0, reason: text);
        expect(timings.last, greaterThan(0), reason: text);
        for (var i = 1; i < timings.length; i++) {
          expect(timings[i], greaterThan(timings[i - 1]),
              reason: '$text 第 $i 项非严格递增');
        }
        for (final positions in gapPositions.values) {
          for (final p in (positions as List).cast<int>()) {
            expect(p, greaterThanOrEqualTo(1));
            expect(p, lessThan(text.length));
          }
        }
      }
    }
  });
}
