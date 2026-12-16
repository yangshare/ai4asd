import 'dart:io';

import 'package:flutter/foundation.dart';

/// 素材路径解析 + 灰灰序列帧表 + 缺素材日志（同一路径只写一次）。
class GameAssetResolver {
  GameAssetResolver({required this.gamesDir, this.onMissing}) {
    _loadLoggedRefs();
  }

  final Directory gamesDir;
  final void Function(String ref)? onMissing;
  final Set<String> _loggedMissing = {};

  static const Map<String, int> huihuiFrameCounts = {
    'idle': 2,
    'walk': 8,
    'happy': 8,
    'encourage': 6,
    'clap': 6,
    'eat': 10,
    'sleepy': 8,
    'dance': 12,
  };

  static const Map<String, bool> huihuiLooping = {
    'idle': true,
    'walk': false,
    'happy': false,
    'encourage': false,
    'clap': false,
    'eat': false,
    'sleepy': false,
    'dance': true,
  };

  static const Duration huihuiDefaultFrameDuration =
      Duration(microseconds: 83333); // 12fps
  static const Duration huihuiIdleFrameDuration = Duration(seconds: 1);

  /// 灰灰动画帧间隔：idle 两帧呼吸循环为 1 秒/帧，其余动画 12fps。
  static Duration huihuiFrameDuration(String animId) =>
      normalizeAnimId(animId) == 'idle'
          ? huihuiIdleFrameDuration
          : huihuiDefaultFrameDuration;

  /// 配置引用 → 相对 `assets/` 根的 key（`Image.asset` 可用）。
  String resolve(String ref) {
    final value = ref.trim();
    if (value.startsWith('assets/')) return value;
    if (value.contains('/')) return 'assets/games/$value';
    if (value.startsWith('voice_')) {
      return 'assets/games/common/voice/$value';
    }
    if (value.startsWith('sfx_')) {
      return 'assets/games/common/sfx/$value';
    }
    if (value.startsWith('ui_')) {
      return 'assets/games/common/ui/$value';
    }
    return 'assets/games/$value';
  }

  /// audioplayers `AssetSource` 需要的相对 assets 根路径。
  String assetKey(String ref) {
    final path = resolve(ref);
    return path.startsWith('assets/') ? path.substring(7) : path;
  }

  static String normalizeAnimId(String animId) {
    final id = animId.trim();
    return id.startsWith('huihui_') ? id.substring(7) : id;
  }

  static bool isHuihuiLoop(String animId) =>
      huihuiLooping[normalizeAnimId(animId)] ?? false;

  List<String> huihuiFrames(String animId) {
    final name = normalizeAnimId(animId);
    final count = huihuiFrameCounts[name];
    if (count == null) {
      reportMissing('huihui_$name');
      return const [];
    }
    final dir = 'huihui_$name';
    return [
      for (var i = 1; i <= count; i++)
        'assets/games/common/huihui/$dir/${dir}_${i.toString().padLeft(4, '0')}.png',
    ];
  }

  void reportMissing(String ref) {
    if (!_loggedMissing.add(ref)) return;
    onMissing?.call(ref);
    debugPrint('缺失素材: $ref');
    try {
      gamesDir.createSync(recursive: true);
      final log = File(
        '${gamesDir.path}${Platform.pathSeparator}manifest_missing.log',
      );
      log.writeAsStringSync('缺失素材: $ref\n', mode: FileMode.append, flush: true);
    } catch (_) {
      // 日志写失败不影响游戏。
    }
  }

  void _loadLoggedRefs() {
    try {
      final log = File(
        '${gamesDir.path}${Platform.pathSeparator}manifest_missing.log',
      );
      if (!log.existsSync()) return;
      for (final line in log.readAsLinesSync()) {
        const prefix = '缺失素材: ';
        if (line.startsWith(prefix)) {
          _loggedMissing.add(line.substring(prefix.length));
        }
      }
    } catch (_) {
      // 历史日志不可读时忽略。
    }
  }
}
