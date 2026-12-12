import 'audio_service.dart';

/// 静默降级实现：所有播放均为 no-op。
///
/// 用途：mock 阶段无音频资源、或资源加载异常时兜底——
/// 保证训练流程在任何资源缺失情况下不中断（情报风险#5 的兜底设计）。
class SilentAudioService implements AudioService {
  @override
  Future<void> playBgm(String? assetPath) async {}

  @override
  Future<void> stopBgm() async {}

  @override
  Future<void> playQuestion(List<String?> assetPaths) async {}

  @override
  Future<void> stopQuestion() async {}

  @override
  Future<void> playCorrect(String? assetPath) async {}

  @override
  Future<void> playIncorrect(String? assetPath) async {}

  @override
  Future<void> playPraise(List<String?> assetPaths) async {}

  @override
  Future<void> playApplause(String? assetPath) async {}

  @override
  Future<void> playClick(String? assetPath) async {}

  @override
  Future<void> pauseAll() async {}

  @override
  Future<void> resumeAll() async {}

  @override
  Future<void> disposeAll() async {}
}
