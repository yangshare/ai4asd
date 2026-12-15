/// 游戏音频三通道接口：voice（语音/动物叫声）、sfx、reward。
abstract class GameAudio {
  Duration? get lastVoiceDuration;
  String? get lastVoiceRef;

  Future<void> playVoice(
    String ref, {
    bool queue = true,
    bool interrupt = false,
  });

  Future<void> playVoiceSegment(
    String ref, {
    required int startMs,
    int? endMs,
    double playbackRate = 1.0,
  });

  Future<void> playSfx(String ref, {bool bypassDedupe = false});
  Future<void> playReward(String ref);
  void stopVoice();
  void stopAll();
  void replayLastVoice();
  Future<void> replayLastSfx();
  Future<void> pauseAll();
  Future<void> resumeAll();
  void setVoiceVolume(int volume);
  void setSfxEnabled(bool enabled);
  Future<void> dispose();
}
