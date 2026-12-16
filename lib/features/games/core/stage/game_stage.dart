import 'package:material_ui/material_ui.dart';

/// 按矩形宽高的百分比向四周外扩（15%/20% 命中区判定共用）。
Rect inflateByPercent(Rect rect, double percent) {
  final dx = rect.width * percent;
  final dy = rect.height * percent;
  return Rect.fromLTRB(
    rect.left - dx,
    rect.top - dy,
    rect.right + dx,
    rect.bottom + dy,
  );
}

/// 动态宽度舞台：设计高度固定 1200，宽度按可用区域比例计算并等比铺满；
/// 舞台坐标空间为 `stageWidth × 1200`。
class GameStage extends StatelessWidget {
  const GameStage({super.key, required this.child});

  final Widget child;

  /// 内容安全区宽度与既有 1920 坐标基准。
  static const double designWidth = 1920;
  static const double designHeight = 1200;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final hasSize = constraints.hasBoundedWidth &&
            constraints.hasBoundedHeight &&
            constraints.maxWidth > 0 &&
            constraints.maxHeight > 0;
        final stageWidth = hasSize
            ? designHeight * constraints.maxWidth / constraints.maxHeight
            : designWidth;
        return FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: stageWidth,
            height: designHeight,
            child: child,
          ),
        );
      },
    );
  }
}
