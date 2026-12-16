import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';

import '../../../core/clock.dart';
import 'assets/game_asset_resolver.dart';
import 'audio/audioplayers_game_audio.dart';
import 'audio/game_audio.dart';
import 'config/game_config_repository.dart';
import 'config/game_settings.dart';
import 'data/game_data_store.dart';
import 'data/game_progress_store.dart';
import 'lifecycle/game_scheduler.dart';

/// 游戏模块数据根目录 `documents/games/`，在 main.dart override 注入。
final gameDocumentsDirProvider = Provider<Directory>((ref) {
  throw UnimplementedError('请在 main() 中 override gameDocumentsDirProvider');
});

final gameAssetLoaderProvider =
    Provider<AssetTextLoader>((ref) => rootBundle.loadString);

final gameSchedulerProvider = Provider<GameScheduler>((ref) {
  final scheduler = TimerGameScheduler(now: ref.watch(nowProvider));
  ref.onDispose(scheduler.dispose);
  return scheduler;
});

final gameSettingsProvider =
    Provider<GameSettings>((ref) => const GameSettings());

final gameConfigRepositoryProvider = Provider<GameConfigRepository>((ref) {
  return GameConfigRepository(
    gamesDir: ref.watch(gameDocumentsDirProvider),
    assetLoader: ref.watch(gameAssetLoaderProvider),
  );
});

final gameRandomProvider = Provider<Random>((ref) => Random());

final gameAssetResolverProvider = Provider<GameAssetResolver>((ref) {
  return GameAssetResolver(gamesDir: ref.watch(gameDocumentsDirProvider));
});

final gameAudioProvider = Provider<GameAudio>((ref) {
  final audio = AudioplayersGameAudio(
    resolver: ref.watch(gameAssetResolverProvider),
    scheduler: ref.watch(gameSchedulerProvider),
    settings: ref.watch(gameSettingsProvider),
  );
  ref.onDispose(() => unawaited(audio.dispose()));
  return audio;
});

final gameDataStoreProvider = Provider<GameDataStore>((ref) {
  return GameDataStore(gamesDir: ref.watch(gameDocumentsDirProvider));
});

final gameProgressStoreProvider = Provider<GameProgressStore>((ref) {
  return GameProgressStore(
    gamesDir: ref.watch(gameDocumentsDirProvider),
    onError: ref.watch(gameDataStoreProvider).logError,
  );
});
