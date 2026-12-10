import 'package:audioplayers/audioplayers.dart';

import 'audio_service.dart';

/// audioplayers 实现：BGM 单实例循环 + 音效单实例分道。
///
/// 设计要点（情报 01 §9 / 06 §6）：
/// - 小音效（点击/正误/掌声）走 sfx player，低延迟短促；
/// - 题干语音走 question player，按需加载、播新停旧（防叠音 stopAudio）；
/// - 资源路径为 null/空 或播放抛异常时静默降级，不打断训练。
class AudioplayersService implements AudioService {
  AudioplayersService();

  final AudioPlayer _bgmPlayer = AudioPlayer(playerId: 'ai4asd_bgm');
  final AudioPlayer _sfxPlayer = AudioPlayer(playerId: 'ai4asd_sfx');
  final AudioPlayer _questionPlayer = AudioPlayer(playerId: 'ai4asd_question');

  bool _bgmReleased = false;

  @override
  Future<void> playBgm(String? assetPath) async {
    if (_isBlank(assetPath) || _bgmReleased) return;
    try {
      await _bgmPlayer.setReleaseMode(ReleaseMode.loop);
      await _bgmPlayer.play(AssetSource(_assetKey(assetPath!)));
    } catch (_) {
      // 音频资源缺失/解码失败：静默降级。
    }
  }

  @override
  Future<void> stopBgm() async {
    try {
      await _bgmPlayer.stop();
    } catch (_) {}
  }

  @override
  Future<void> playQuestion(List<String?> assetPaths) async {
    final paths = assetPaths
        .whereType<String>()
        .where((p) => p.trim().isNotEmpty)
        .toList();
    if (paths.isEmpty) return;
    try {
      await _questionPlayer.stop();
      // 多段拼接语音：先播第一段（完整队列播放在素材齐备后演进）。
      await _questionPlayer.play(AssetSource(_assetKey(paths.first)));
    } catch (_) {}
  }

  @override
  Future<void> stopQuestion() async {
    try {
      await _questionPlayer.stop();
    } catch (_) {}
  }

  @override
  Future<void> playCorrect(String? assetPath) => _playSfx(assetPath);

  @override
  Future<void> playIncorrect(String? assetPath) => _playSfx(assetPath);

  @override
  Future<void> playApplause(String? assetPath) => _playSfx(assetPath);

  @override
  Future<void> playClick(String? assetPath) => _playSfx(assetPath);

  @override
  Future<void> playPraise(List<String?> assetPaths) async {
    final candidates = assetPaths.where((p) => !_isBlank(p)).toList();
    if (candidates.isEmpty) return;
    // praiseAudios 随机抽一条（避免每次相同）。
    candidates.shuffle();
    await _playSfx(candidates.first);
  }

  @override
  Future<void> pauseAll() async {
    try {
      await _bgmPlayer.pause();
      await _questionPlayer.pause();
      await _sfxPlayer.pause();
    } catch (_) {}
  }

  @override
  Future<void> resumeAll() async {
    try {
      await _bgmPlayer.resume();
      await _questionPlayer.resume();
      await _sfxPlayer.resume();
    } catch (_) {}
  }

  @override
  Future<void> disposeAll() async {
    try {
      await _bgmPlayer.stop();
      await _questionPlayer.stop();
      await _sfxPlayer.stop();
      await _bgmPlayer.release();
      _bgmReleased = true;
    } catch (_) {}
  }

  Future<void> _playSfx(String? assetPath) async {
    if (_isBlank(assetPath)) return;
    try {
      await _sfxPlayer.stop();
      await _sfxPlayer.play(AssetSource(_assetKey(assetPath!)),
          mode: PlayerMode.lowLatency);
    } catch (_) {}
  }

  /// 'assets/audio/click.mp3' 或 'audio/click.mp3' → audioplayers 需要的
  /// 相对 assets 根的 key（'audio/click.mp3'）。
  String _assetKey(String path) {
    var p = path;
    if (p.startsWith('assets/')) p = p.substring('assets/'.length);
    return p;
  }

  bool _isBlank(String? s) => s == null || s.trim().isEmpty;
}
