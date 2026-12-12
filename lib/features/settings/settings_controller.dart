import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/prefs_service.dart';
import '../../core/storage/storage_keys.dart';

/// 全局设置状态（对应原版 LocalSetting 单例，即时持久化无保存按钮）。
class AppSettings {
  const AppSettings({
    this.music = true,
    this.effect = true,
    this.autoHint = true,
    this.answerConfirm = false,
    this.autoClock = false,
  });

  final bool music;
  final bool effect;
  final bool autoHint;
  final bool answerConfirm;
  final bool autoClock;
}

class SettingsController extends Notifier<AppSettings> {
  @override
  AppSettings build() {
    final prefs = ref.read(sharedPrefsProvider);
    ref.keepAlive();
    return AppSettings(
      music: prefs.getBool(StorageKeys.settingsMusic, fallback: true),
      effect: prefs.getBool(StorageKeys.settingsEffect, fallback: true),
      autoHint: prefs.getBool(StorageKeys.settingsAutoHint, fallback: true),
      answerConfirm:
          prefs.getBool(StorageKeys.settingsAnswerConfirm, fallback: false),
      autoClock: prefs.getBool(StorageKeys.settingsAutoClock, fallback: false),
    );
  }

  void setMusic(bool v) {
    state = AppSettings(
      music: v,
      effect: state.effect,
      autoHint: state.autoHint,
      answerConfirm: state.answerConfirm,
      autoClock: state.autoClock,
    );
    ref.read(sharedPrefsProvider).setBool(StorageKeys.settingsMusic, v);
  }

  void setEffect(bool v) {
    state = AppSettings(
      music: state.music,
      effect: v,
      autoHint: state.autoHint,
      answerConfirm: state.answerConfirm,
      autoClock: state.autoClock,
    );
    ref.read(sharedPrefsProvider).setBool(StorageKeys.settingsEffect, v);
  }

  void setAutoHint(bool v) {
    state = AppSettings(
      music: state.music,
      effect: state.effect,
      autoHint: v,
      answerConfirm: state.answerConfirm,
      autoClock: state.autoClock,
    );
    ref.read(sharedPrefsProvider).setBool(StorageKeys.settingsAutoHint, v);
  }

  void setAnswerConfirm(bool v) {
    state = AppSettings(
      music: state.music,
      effect: state.effect,
      autoHint: state.autoHint,
      answerConfirm: v,
      autoClock: state.autoClock,
    );
    ref.read(sharedPrefsProvider).setBool(StorageKeys.settingsAnswerConfirm, v);
  }

  void setAutoClock(bool v) {
    state = AppSettings(
      music: state.music,
      effect: state.effect,
      autoHint: state.autoHint,
      answerConfirm: state.answerConfirm,
      autoClock: v,
    );
    ref.read(sharedPrefsProvider).setBool(StorageKeys.settingsAutoClock, v);
  }
}

final settingsProvider =
    NotifierProvider<SettingsController, AppSettings>(SettingsController.new);
