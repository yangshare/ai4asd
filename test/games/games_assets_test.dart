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

void main() {
  test('assets/games 共 154 个文件且未复制 _tools', () {
    final root = Directory('assets/games');
    expect(root.existsSync(), isTrue);
    final files = root
        .listSync(recursive: true)
        .whereType<File>()
        .toList();
    expect(files.length, 154);
    for (final file in files) {
      expect(file.path.contains('_tools'), isFalse, reason: file.path);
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

  test('g3 配置补充 bg 与各关 sway', () {
    final data = _config('g3');
    expect(data['bg'], 'g3/bg_fallback_sky.jpg');
    expect(File('assets/games/g3/bg_fallback_sky.jpg').existsSync(), isTrue);
    final levels = (data['levels'] as List).cast<Map>();
    final sw = {for (final l in levels) l['id'] as String: l['sway']};
    expect(sw, {'L1': 40, 'L2': 60, 'L3': 70, 'L4': 80});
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
