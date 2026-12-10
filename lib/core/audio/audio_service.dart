/// 音频服务抽象（对应原版 AudioMgr/AudioHelper）。
///
/// 音频类别还原自情报 01/02/06：
/// - playBgm        背景音乐（playGroundMusic，setMusicVolume 可调）
/// - playQuestion   题干语音（questionAudio，可多段拼接 → 本接口按顺序播）
/// - playCorrect    答对音（answerYAudio/correctAudio）
/// - playIncorrect  答错音（answerNAudio/incorrectAudio）
/// - playPraise     表扬语音（praiseAudios 随机抽一条）
/// - playApplause   掌声（playApplauseEffect，sound/zhangsheng）
/// - playClick      统一按钮点击音（BtnCommonSoundEventPlugin）
///
/// 资源缺失/为 null 时实现必须静默降级（no-op），绝不能抛异常打断训练流程。
abstract class AudioService {
  Future<void> playBgm(String? assetPath);
  Future<void> stopBgm();
  Future<void> playQuestion(List<String?> assetPaths);
  Future<void> stopQuestion();
  Future<void> playCorrect(String? assetPath);
  Future<void> playIncorrect(String? assetPath);
  Future<void> playPraise(List<String?> assetPaths);
  Future<void> playApplause(String? assetPath);
  Future<void> playClick(String? assetPath);

  /// 前后台切换：挂起/恢复所有音频（对应 pauseAll/resumeAll）。
  Future<void> pauseAll();
  Future<void> resumeAll();

  /// 释放资源（页面销毁时防叠音，对应 stopAll）。
  Future<void> disposeAll();
}
