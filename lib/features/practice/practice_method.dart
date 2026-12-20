import 'practice_logic_template.dart';
import 'practice_template.dart';

/// 会话壳展示用练法描述（顶栏标题 / 卡片数切换 / 题干前缀 / 示范卡 / 听提示）。
class PracticeMethod {
  const PracticeMethod({
    required this.title,
    required this.supportsCardCount,
    required this.modePrefix,
    required this.teachCard,
    required this.listenPrompt,
  });

  factory PracticeMethod.fromTemplate(PracticeTemplate template) =>
      PracticeMethod(
        title: template.title,
        supportsCardCount: template.supportsCardCount,
        modePrefix: true,
        teachCard: template == PracticeTemplate.tapSelect ||
            template == PracticeTemplate.listenTap,
        listenPrompt: template == PracticeTemplate.listenTap,
      );

  factory PracticeMethod.fromLogic(LogicTemplate template) => PracticeMethod(
        title: template.title,
        supportsCardCount: template.supportsCardCount,
        modePrefix: false,
        teachCard: false,
        listenPrompt: false,
      );

  final String title;
  final bool supportsCardCount;
  final bool modePrefix;
  final bool teachCard;
  final bool listenPrompt;
}
