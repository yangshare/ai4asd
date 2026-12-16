import 'dart:io';

import 'package:flutter/foundation.dart';

/// 素材路径解析 + 缺素材日志（同一路径只写一次）。
class GameAssetResolver {
  GameAssetResolver({required this.gamesDir, this.onMissing}) {
    _loadLoggedRefs();
  }

  final Directory gamesDir;
  final void Function(String ref)? onMissing;
  final Set<String> _loggedMissing = {};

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
