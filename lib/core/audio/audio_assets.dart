import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'audio_service.dart';

/// 音频资源路径常量（assets/audio/ 下）。
///
/// 素材未到位期间路径不存在 → AudioService 静默降级 no-op；
/// 素材补齐后此处零改动生效。命名沿用原版证据串
/// （sound/zhangsheng=掌声、sound/click 等，见情报 05 §9.3）。
class AudioAssets {
  AudioAssets._();

  static const bgm = 'audio/bgm.mp3';
  static const click = 'audio/click.mp3';
  static const correct = 'audio/correct.mp3';
  static const incorrect = 'audio/incorrect.mp3';
  static const applause = 'audio/zhangsheng.mp3';

  /// praiseAudios 表扬语音池（随机抽一条，避免每次相同）。
  static const List<String> praise = [
    'audio/praise_1.mp3',
    'audio/praise_2.mp3',
    'audio/praise_3.mp3',
    'audio/praise_4.mp3',
    'audio/praise_5.mp3',
  ];
}

/// 全局音频服务 Provider（main.dart override 注入实现：
/// mock 阶段用 SilentAudioService，素材就位换 AudioplayersService）。
final audioServiceProvider = Provider<AudioService>((ref) {
  throw UnimplementedError('请在 main() 中 override audioServiceProvider');
});
