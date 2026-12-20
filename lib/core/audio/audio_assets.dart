import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'audio_service.dart';

/// 音频资源路径常量（assets/audio/ 下）。
///
/// 路径统一带 `assets/` 前缀（与词库 JSON 的 audio 字段一致）；
/// `AudioplayersService` 播放时会去掉前缀转成 assets 根相对 key。
/// 资源缺失时实现静默降级（no-op），不打断训练。
class AudioAssets {
  AudioAssets._();

  static const click = 'assets/audio/click.wav';
  static const correct = 'assets/audio/correct.wav';
  static const incorrect = 'assets/audio/incorrect.wav';

  /// 掌声一期不做（规格 §5.2）：空串 → 播放器静默降级。
  static const applause = '';

  /// 认一认 / 听指令的通用问句音「这是什么？」。
  static const questionWhatIsThis = 'assets/audio/questions/what_is_this.mp3';

  /// 词音（认一认「给提示」的示范音）。
  static String word(String wordId) => 'assets/audio/words/$wordId.mp3';

  /// 听指令题音：steps=1「把X给妈妈」/ steps=2「先拿X，再给妈妈」。
  static String instruction(String wordId, int steps) =>
      'assets/audio/instructions/${wordId}_$steps.mp3';

  /// praiseAudios 通用表扬语音池（随机抽一条，避免每次相同）。
  ///
  /// 仅用于非开口题型：不含 praise_5「说得真好！」——点选 / 拖拽 / 放一放
  /// 等题孩子没有开口，表扬只能说「做得好」；开口题（sayWord）用 [praiseSpeak]。
  static const List<String> praise = [
    'assets/audio/praise_1.mp3',
    'assets/audio/praise_2.mp3',
    'assets/audio/praise_3.mp3',
    'assets/audio/praise_4.mp3',
  ];

  /// 开口表达题型（sayWord）表扬语音池：通用池 + praise_5「说得真好！」。
  static const List<String> praiseSpeak = [
    ...praise,
    'assets/audio/praise_5.mp3',
  ];
}

/// 全局音频服务 Provider（main.dart override 注入实现：
/// mock 阶段用 SilentAudioService，素材就位换 AudioplayersService）。
final audioServiceProvider = Provider<AudioService>((ref) {
  throw UnimplementedError('请在 main() 中 override audioServiceProvider');
});
