import 'package:material_ui/material_ui.dart';

/// 练习练法枚举：id 对应模板注册表键，title 用于会话顶栏。
enum PracticeTemplate {
  sayWord(
    id: 'sayWord',
    title: '认一认',
    description: '看图说词，家长按「说对 / 提示后说对 / 没说」判定',
    icon: Icons.record_voice_over,
  ),
  listenTap(
    id: 'listenTap',
    title: '听一听',
    description: '听词语，点对应的图片（可重播）',
    icon: Icons.hearing,
  ),
  tapSelect(
    id: 'tapSelect',
    title: '找一找',
    description: '听问句「哪个是 X？」，点对应的图片',
    icon: Icons.search,
  ),
  dragDrop(
    id: 'dragDrop',
    title: '拖一拖',
    description: '把图片拖到对应的位置',
    icon: Icons.open_with,
  );

  const PracticeTemplate({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
  });

  final String id;
  final String title;
  final String description;
  final IconData icon;

  /// 进入题型所需的最少可用词数（拖拽成组、点选需要干扰项）。
  static const int minWords = 2;

  /// 会话顶栏是否显示「2张 / 3张 / 4张」候选卡数切换。
  bool get supportsCardCount =>
      this == PracticeTemplate.tapSelect || this == PracticeTemplate.listenTap;
}
