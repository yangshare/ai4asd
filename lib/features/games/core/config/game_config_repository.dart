import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'g1_config.dart';
import 'g2_config.dart';
import 'g3_config.dart';
import 'g4_config.dart';
import 'g5_config.dart';
import 'game_settings.dart';

typedef AssetTextLoader = Future<String> Function(String key);

/// 配置加载：覆盖层优先 → bundled → 解析失败使用内置默认。
///
/// 覆盖层：`documents/games/config/{gameId}.json`（本期只读，不主动写入）。
/// 所有缺失/损坏写入 `documents/games/game_error.log` 并 debugPrint。
class GameConfigRepository {
  GameConfigRepository({
    required this.gamesDir,
    AssetTextLoader? assetLoader,
  }) : assetLoader = assetLoader ?? rootBundle.loadString;

  final Directory gamesDir;
  final AssetTextLoader assetLoader;

  Future<GameConfig> load(String gameId) async {
    final override = File(
      '${gamesDir.path}${Platform.pathSeparator}config'
      '${Platform.pathSeparator}$gameId.json',
    );
    if (override.existsSync()) {
      try {
        final raw = override.readAsStringSync();
        final parsed = _parseText(raw, gameId, source: 'override');
        if (parsed != null) return parsed;
        _logError('$gameId 覆盖层配置不可解析，回退 bundled');
      } catch (e) {
        _logError('$gameId 覆盖层配置读取失败: $e');
      }
    }
    try {
      final raw = await assetLoader('assets/games/config/$gameId.json');
      final parsed = _parseText(raw, gameId, source: 'bundled');
      if (parsed != null) return parsed;
    } catch (e) {
      _logError('assets/games/config/$gameId.json 读取失败: $e');
    }
    _logError('$gameId 配置不可用，使用内置默认配置');
    return _fallback(gameId);
  }

  GameConfig? _parseText(
    String raw,
    String gameId, {
    required String source,
  }) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('配置根节点不是对象');
      }
      final issues = <String>[];
      final config = _parseMap(gameId, decoded, issues);
      for (final issue in issues) {
        debugPrint('游戏配置[$gameId/$source]: $issue');
        _logError('$gameId[$source]: $issue');
      }
      return config;
    } catch (e) {
      _logError('$gameId[$source] 解析失败: $e');
      return null;
    }
  }

  GameConfig _parseMap(
    String gameId,
    Map<String, dynamic> map,
    List<String> issues,
  ) {
    switch (gameId) {
      case 'g1':
        return G1Config.fromJson(map, issues: issues);
      case 'g2':
        return G2Config.fromJson(map, issues: issues);
      case 'g3':
        return G3Config.fromJson(map, issues: issues);
      case 'g4':
        return G4Config.fromJson(map, issues: issues);
      case 'g5':
        return G5Config.fromJson(map, issues: issues);
      default:
        throw ArgumentError.value(gameId, 'gameId', '未知游戏');
    }
  }

  GameConfig _fallback(String gameId) {
    switch (gameId) {
      case 'g1':
        return G1Config.fallback();
      case 'g2':
        return G2Config.fallback();
      case 'g3':
        return G3Config.fallback();
      case 'g4':
        return G4Config.fallback();
      case 'g5':
        return G5Config.fallback();
      default:
        throw ArgumentError.value(gameId, 'gameId', '未知游戏');
    }
  }

  void _logError(String message) {
    debugPrint('游戏配置错误: $message');
    try {
      gamesDir.createSync(recursive: true);
      final log = File(
        '${gamesDir.path}${Platform.pathSeparator}game_error.log',
      );
      log.writeAsStringSync('$message\n', mode: FileMode.append, flush: true);
    } catch (_) {
      // 日志写失败不影响加载。
    }
  }
}
