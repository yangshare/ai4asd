import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'prompt_level.dart';

/// 语音判定抽象（规格 §10.1）。识别结果永不作为最终判定者：
/// - 一期 ManualSpeechJudge 永远返回 null → 家长点按；
/// - 二期 ASR 命中目标词/别名时返回 P（仅省点击），不匹配仍问家长。
abstract class SpeechJudge {
  Future<PromptLevel?> judge({
    required String targetWord,
    required List<String> aliases,
  });
}

class ManualSpeechJudge implements SpeechJudge {
  const ManualSpeechJudge();

  @override
  Future<PromptLevel?> judge({
    required String targetWord,
    required List<String> aliases,
  }) async =>
      null;
}

final speechJudgeProvider = Provider<SpeechJudge>(
  (ref) => const ManualSpeechJudge(),
);
